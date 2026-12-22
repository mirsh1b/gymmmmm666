"""WebSocket entry point for the private two-player world."""
from __future__ import annotations
import asyncio
import json
import re
import secrets
import shutil
import time
from aiohttp import web, WSMsgType

from host_contest import CONTEST_MODES, CONTEST_EXERCISES, ContestReferee, contest_location
from host_protocol import (
    PROTOCOL, WORLD_SYNC, SAVE_SLOT_COUNT, MAX_WIRE_BYTES, NPC_COUNT, STATION_TYPES,
    EXERCISE_COUNT, MAX_SAVE_BYTES, number, decode_npc_packet, clean_outfit, valid_save,
    clean_plates, clean_state, valid_npcs, plates_for, station_for, clean_motion,
    valid_checkpoint,
)
from host_storage import (
    read_profile, write_profile, same_profile,
)


class WorldSocketMixin:
    """Authenticated WebSocket lifecycle and packet dispatch for the host world."""

    async def socket(self, request: web.Request) -> web.WebSocketResponse:
        ws = web.WebSocketResponse(heartbeat=30, max_msg_size=MAX_WIRE_BYTES, compress=False)
        await ws.prepare(request)
        role = None
        claimed = False
        try:
            first = await asyncio.wait_for(ws.receive(), 8)
            if first.type != WSMsgType.TEXT:
                return ws
            hello = json.loads(first.data)
            if not isinstance(hello, dict):
                return ws
            role = self.role_for(hello.get("key"))
            if not role or hello.get("type") != "hello" or hello.get("protocol") != PROTOCOL:
                await ws.send_json({"type": "error", "message": "Неверная ссылка или версия клиента."})
                return ws
            if role in self.peers:
                await ws.send_json({"type": "error", "message": "Этот профиль уже подключён. Закрой предыдущую вкладку."})
                return ws
            if not self.current or hello.get("build") != self.current:
                message = "Несовместимая ПК-сборка. Используй ту же версию, что хозяин сервера." if self.native_revision else "Обновление игры. Открой исходную ссылку снова."
                await ws.send_json({"type": "error", "message": message})
                return ws
            try:
                profiles = self.profiles(role)
            except (OSError, ValueError):
                await ws.send_json({"type": "error", "message": "Ошибка чтения серверного сохранения. Обратись к хозяину."})
                return ws
            session = hello.get("save_session")
            if session is not None and (not isinstance(session, str) or not re.fullmatch(r"[a-f0-9]{32}", session)):
                await ws.send_json({"type":"error","message":"Неверный идентификатор сессии сохранения."})
                return ws
            if session is None:
                # Legacy clients get ordering for their current socket only.
                session = secrets.token_hex(16)
            if role not in self.save_sessions or self.save_sessions[role][0] != session:
                self.save_sessions[role] = (session, {})
            save_marks = self.save_sessions[role][1]
            self.meet_time()
            self.peers[role] = ws
            if hello.get("compressed_world") is True:
                self.compressed_peers.add(role)
            if hello.get("npc_ack") is True:
                self.npc_ack_peers.add(role)
            if request.transport is not None:
                self.peer_transports[role] = request.transport
            claimed = True
            await ws.send_json({"type": "welcome", "role": role, "saves": profiles, "save_states": self.save_states(role),
                                "players": self.states, "outfits": self.outfits, "player_plates": self.player_plates,
                                "player_stations":self.player_stations,"player_motion":self.player_motion,"player_sample_ms":self.player_sample_ms,
                                "meet_clock":self.meet_time(),"meet_key":self.meet_key,"world_sync":WORLD_SYNC,"heartbeat":True,"compressed_world":True,"npc_ack":role in self.npc_ack_peers,"weather":self.weather,"racks":self.rack_stacks,"count": len(self.peers),
                                "player_revision":self.player_revision,"rack_revision":self.rack_revision,
                                "weather_revision":self.weather_revision,"weather_state":self.weather_state()})
            await self.broadcast({"type": "count", "count": len(self.peers)})
            await self.send_record_board(role)
            other_role = "guest" if role == "host" else "host"
            if other_role in self.peers:
                await self.send_record_board(other_role)
            last_state = 0.0
            last_social = 0.0
            last_duel = 0.0
            referee = None
            last_talk = 0.0
            last_world_error = 0.0
            last_ping = 0.0
            async for msg in ws:
                if msg.type != WSMsgType.TEXT:
                    if msg.type in (WSMsgType.CLOSE, WSMsgType.ERROR):
                        break
                    continue
                data = None
                try:
                    data = json.loads(msg.data)
                    if not isinstance(data, dict):
                        continue
                    if data.get("type") == "npc_zip":
                        if role not in self.compressed_peers or role != self.npc_owner or role not in self.npc_members:
                            continue
                        data = decode_npc_packet(data)
                    kind = data.get("type")
                    # Reject actions queued for a previous authority epoch.
                    # Legacy clients omitted epoch; exact-build native clients stamp it.
                    if kind in ("npc_talk_action","npc_talk_reply","npc_duel_action","npc_duel_reply","npc_social_event","npc_population_request","npc_meet_request") and data.get("epoch", self.npc_epoch) != self.npc_epoch:
                        continue
                    if kind == "ping":
                        now = time.monotonic()
                        if now - last_ping >= 0.5:
                            last_ping = now
                            pong = {"type":"pong","weather_state":self.weather_state()}
                            echo = data.get("echo_ms")
                            if number(echo, 0, 1e15) and int(echo) == echo:
                                pong["echo_ms"] = int(echo)
                            await ws.send_json(pong)
                            await self.maintain_world(role, now)
                    elif kind == "npc_alive":
                        if role in self.npc_ack_peers and role == self.npc_owner and role in self.npc_members and data.get("epoch")==self.npc_epoch:
                            self.npc_alive_at = time.monotonic()
                    elif kind == "state":
                        now = time.monotonic()
                        if now - last_state < 0.035:
                            continue
                        state = clean_state(data.get("state"))
                        if state is not None:
                            last_state = now
                            self.player_last_state[role] = now
                            await self.expire_player_states(role,now)
                            await self.refresh_authority(role,now)
                            station = station_for(state,data.get("station"))
                            prior_station = self.player_stations.get(role,-1)
                            contest=self.npc_checkpoint[0].get("duel_state",{}) if len(self.npc_checkpoint)==NPC_COUNT else {}
                            reserved=contest.get("phase") in ("ready","player") and contest.get("station")==station and contest.get("role")!=role
                            if station >= 0 and (reserved or station in (sid for other,sid in self.player_stations.items() if other != role) or (station != self.player_stations.get(role,-1) and station in self.npc_stations)):
                                # A rejected switch must release the previous apparatus.
                                if self.player_stations.get(role,-1)>=0 and self.player_stations[role]!=station:
                                    await self.broadcast(self.forget_player(role), role)
                                await ws.send_json({"type":"station_denied","station":station})
                                continue
                            self.player_stations[role] = station
                            self.player_motion[role] = clean_motion(data.get("motion"))
                            self.states[role] = state
                            if referee is not None and referee.epoch == self.npc_epoch:
                                referee.observe(state, station, now)
                            plates = clean_plates(data.get("plates"), state[9], int(state[5])) if state[4] == 1 else None
                            if plates is None:
                                self.player_plates.pop(role, None)
                            else:
                                self.player_plates[role] = plates
                                if station in (2,5,8):
                                    self.set_rack(station//3, plates)
                            self.outfits[role] = clean_outfit(data.get("outfit"))
                            self.player_revision[role] += 1
                            self.player_sample_ms[role] = self.sample_stamp(data)
                            packet = {"type": "state", "role": role, "sample_ms":self.player_sample_ms[role], "revision":self.player_revision[role], "rack_revision":self.rack_revision, "state": state, "plates": plates, "outfit": self.outfits[role], "station":station,"motion":self.player_motion[role],"racks":self.rack_stacks}
                            if prior_station == station:
                                self.queue_snapshot(packet, skip=role)
                            else:
                                await self.broadcast(packet, skip=role)
                    elif kind == "record_board":
                        await self.send_record_board(role)
                    elif kind == "npc_duel_action" and role in self.npc_members and role != self.npc_owner:
                        action=data.get("action")
                        now=time.monotonic()
                        state=self.states.get(role)
                        packet={"type":"npc_duel_action","epoch":self.npc_epoch,"role":role,"action":action,"pos":state[:3] if state else []}
                        valid=False
                        if action=="request":
                            ident,ex,kg=data.get("id"),data.get("ex"),data.get("kg")
                            valid=type(ident) is int and 0<=ident<NPC_COUNT and type(ex) is int and ex in CONTEST_MODES and number(kg,0,300) and type(data.get("shared",False)) is bool and state is not None
                            packet.update(id=ident,ex=ex,kg=kg,shared=data.get("shared",False))
                        elif action=="begin":
                            station=data.get("station")
                            duel = self.npc_checkpoint[0].get("duel_state", {}) if len(self.npc_checkpoint) == NPC_COUNT else {}
                            valid=(type(station) is int and -1<=station<len(STATION_TYPES) and state is not None
                                   and duel.get("phase")=="ready" and duel.get("role")==role and contest_location(duel,station,state))
                            if valid:
                                referee=ContestReferee(duel,self.npc_epoch,now)
                            packet["station"]=station
                        elif action=="submit":
                            ex,kg,grip,reps,hold=(data.get(k) for k in ("ex","kg","grip","reps","hold"))
                            valid=type(ex) is int and ex in CONTEST_EXERCISES and number(kg,0,300) and type(grip) is int and 0<=grip<=2 and type(reps) is int and 0<=reps<=100000 and number(hold,0,100000)
                            if valid and referee is not None and referee.epoch == self.npc_epoch:
                                reps,hold=referee.certify(ex,kg,grip,reps,hold,now)
                                referee=None
                            else:
                                valid=False
                            packet.update(ex=ex,kg=kg,grip=grip,reps=reps,hold=hold)
                        elif action in ("cancel","dismiss","next"):
                            referee=None
                            valid=True
                        if valid and (action!="request" or now-last_duel>=0.5):
                            last_duel=now
                            leader=self.peers.get(self.npc_owner)
                            if leader and not leader.closed:
                                await self.send_to(self.npc_owner, packet)
                    elif kind == "npc_duel_reply" and role == self.npc_owner:
                        recipient=data.get("recipient")
                        error=data.get("error")
                        duel=data.get("duel")
                        if recipient in self.npc_members and recipient!=role and isinstance(error,str) and len(error)<=240 and isinstance(duel,dict) and len(json.dumps(duel, ensure_ascii=False))<3000:
                            peer=self.peers.get(recipient)
                            if peer and not peer.closed:
                                await self.send_to(recipient, {"type":"npc_duel_reply","epoch":self.npc_epoch,"error":error,"duel":duel})
                    elif kind == "npc_meet_request":
                        routed=self.route_meet(role,data)
                        if routed:await self.send_to(*routed)
                    elif kind == "npc_population_request":
                        routed=self.route_population(role,data)
                        if routed:await self.send_to(*routed)
                    elif kind == "npc_talk_action" and role in self.npc_members and role != self.npc_owner:
                        action,ident=data.get("action"),data.get("id")
                        now=time.monotonic()
                        state=self.states.get(role)
                        if (action in ("begin","keep","end") and type(ident) is int and 0<=ident<NPC_COUNT
                                and state is not None
                                and (action in ("keep","end") or now-last_talk>=0.25)):
                            if action=="begin":
                                last_talk=now
                            leader=self.peers.get(self.npc_owner)
                            if leader and not leader.closed:
                                await self.send_to(self.npc_owner, {"type":"npc_talk_action","epoch":self.npc_epoch,"role":role,"action":action,"id":ident,"pos":state[:3]})
                    elif kind == "npc_talk_reply" and role == self.npc_owner:
                        recipient,ident,error=data.get("recipient"),data.get("id"),data.get("error")
                        if recipient in self.npc_members and recipient!=role and type(ident) is int and 0<=ident<NPC_COUNT and isinstance(error,str) and len(error)<=240:
                            target=self.peers.get(recipient)
                            if target and not target.closed:
                                await self.send_to(recipient, {"type":"npc_talk_reply","epoch":self.npc_epoch,"id":ident,"error":error})
                    elif kind == "npc_social_event" and role in self.npc_members:
                        event_kind=data.get("kind")
                        state=self.states.get(role)
                        fields=[data.get(k) for k in ("id","ex","kg","grip","value")]
                        now=time.monotonic()
                        if now-last_social>=0.5 and event_kind in ("hello","record","fall","collision") and state and all(number(v,lo,hi) for v,(lo,hi) in zip(fields,((-1,NPC_COUNT-1),(0,EXERCISE_COUNT-1),(0,300),(0,2),(0,1e7)))) and all(int(fields[i])==fields[i] for i in (0,1,3)):
                            last_social=now
                            leader=self.peers.get(self.npc_owner)
                            if leader and not leader.closed:
                                await self.send_to(self.npc_owner, {"type":"npc_social_event","epoch":self.npc_epoch,"role":role,"kind":event_kind,"pos":state[:3],**dict(zip(("id","ex","kg","grip","value"),fields))})
                    elif kind == "npc_join":
                        await self.npc_join(role)
                    elif kind == "npc_update" and role == self.npc_owner and role in self.npc_members:
                        profiles, states = data.get("profiles"), data.get("states")
                        checkpoint = data.get("checkpoint")
                        seq = data.get("sequence")
                        if data.get("epoch") != self.npc_epoch or not number(seq,1,1e12) or int(seq)!=seq or seq<=self.npc_sequence:
                            continue
                        profiles_ok = valid_npcs(profiles)
                        states_ok = isinstance(states,list) and len(states)==NPC_COUNT and all(clean_state(s) is not None for s in states)
                        checkpoint_ok = valid_checkpoint(checkpoint)
                        if profiles_ok and states_ok and checkpoint_ok:
                            self.npc_profiles, self.npc_states = profiles, states
                            self.npc_checkpoint = checkpoint
                            self.npc_sequence = int(seq)
                            self.npc_sample_ms = self.sample_stamp(data)
                            self.npc_last_update = time.monotonic()
                            self.npc_stations = sorted({int(a["station"]) for a in checkpoint if number(a["station"],0,len(STATION_TYPES)-1) and a["phase"] in ("mount","train","exit","failed","fall")})
                            for a,state in zip(checkpoint,states):
                                sid=int(a["station"])
                                if sid in (2,5,8) and sid in self.npc_stations and sid not in self.player_stations.values() and int(state[5])==6:
                                    self.set_rack(sid//3, plates_for(state[9]))
                            if time.monotonic() - self.npc_saved_at >= 5.0:
                                try:
                                    self.save_npcs()
                                except OSError as exc:
                                    # Storage failure must not stop live world delivery.
                                    self.npc_saved_at = time.monotonic()
                                    print("World checkpoint save failed:", exc, flush=True)
                            # The simulator already has the full world locally. Echo only
                            # an acknowledgement and authoritative equipment revisions.
                            if role in self.npc_ack_peers:
                                self.queue_snapshot(self.npc_packet(), skip=role)
                                self.queue_snapshot({"type":"npc_ack","epoch":self.npc_epoch,"sequence":self.npc_sequence,"rack_revision":self.rack_revision,"racks":self.rack_stacks}, skip="guest" if role=="host" else "host")
                            else:
                                self.queue_snapshot(self.npc_packet())
                        elif time.monotonic()-last_world_error>=5.0:
                            last_world_error=time.monotonic()
                            parts = ", ".join(label for label, ok in (("profiles", profiles_ok), ("states", states_ok), ("checkpoint", checkpoint_ok)) if not ok)
                            print("Rejected NPC snapshot:", role, "epoch", self.npc_epoch, "fields", parts, flush=True)
                            await ws.send_json({"type":"world_error","message":"Сервер отклонил состояние NPC: "+parts+". Проверь версии игры и сервера."})
                    elif kind == "weather":
                        await self.change_weather(role, data)
                    elif kind == "leave_world":
                        left = self.forget_player(role)
                        await self.npc_leave(role)
                        await self.broadcast(left, role)
                    elif kind in ("save", "delete"):
                        slot = data.get("slot")
                        if type(slot) is not int or not 0 <= slot < SAVE_SLOT_COUNT:
                            await ws.send_json({"type":"save_error","op":data.get("op"),"slot":slot,"message":"Неверный слот."})
                            continue
                        op = data.get("op")
                        if op is not None and (type(op) is not int or not 1 <= op <= 2**53-1):
                            await ws.send_json({"type":"save_error","op":op,"slot":slot,"message":"Неверный номер операции."})
                            continue
                        if op is not None and op <= save_marks.get(slot, 0):
                            # A later full-slot write/delete already supersedes this one.
                            # Acknowledge without touching either primary or backup.
                            await ws.send_json({"type":"saved","slot":slot,"op":op})
                            continue
                        path = self.profile_path(role, slot)
                        state = self.save_state(role,slot)
                        try:
                            current = None if state["deleted"] else read_profile(path)
                        except (OSError,ValueError):
                            current = None
                        if kind == "save":
                            snapshot = data.get("data")
                            if len(msg.data.encode("utf-8")) > MAX_SAVE_BYTES or not valid_save(snapshot):
                                print("Rejected save:", role, "slot", slot, "bytes", len(msg.data.encode("utf-8")), flush=True)
                                await ws.send_json({"type": "save_error", "op":data.get("op"),"slot":slot,"save_state":state,"save":current,"message": "Сейв отклонён сервером: неверные данные или размер."})
                                continue
                            requested = snapshot.get("_coop_revision")
                            if requested is not None and (type(requested) is not int or not 0 <= requested <= 2**53-1):
                                await ws.send_json({"type":"save_error","op":op,"slot":slot,"save_state":state,"save":current,"message":"Неверная версия локального сохранения."})
                                continue
                            if same_profile(current,snapshot) and not state["deleted"]:
                                revision = state["revision"]
                            else:
                                if requested is not None and requested <= state["revision"]:
                                    await ws.send_json({"type":"save_error","op":op,"slot":slot,"save_state":state,"save":current,"message":"На сервере уже есть более новая версия. Локальная копия оставлена на этом компьютере."})
                                    continue
                                revision = requested if requested is not None else state["revision"]+1
                                if path.exists() and current is None:
                                    damaged=path.with_name(f"{path.stem}.corrupt-{time.time_ns()}.json")
                                    shutil.copy2(path,damaged)
                                await asyncio.to_thread(write_profile, path, snapshot)
                                await asyncio.to_thread(self.write_save_state, role, slot, revision, False)
                        else:
                            requested = data.get("revision")
                            if requested is not None and (type(requested) is not int or not 0 <= requested <= 2**53-1):
                                await ws.send_json({"type":"save_error","op":op,"slot":slot,"save_state":state,"save":current,"message":"Неверная версия удаления."})
                                continue
                            revision = requested if requested is not None else state["revision"]+1
                            if revision < state["revision"] or (revision == state["revision"] and not state["deleted"]):
                                await ws.send_json({"type":"save_error","op":op,"slot":slot,"save_state":state,"save":current,"message":"На сервере уже есть более новая версия. Локальная копия оставлена на этом компьютере."})
                                continue
                            if revision > state["revision"]:
                                await asyncio.to_thread(self.write_save_state, role, slot, revision, True)
                            # Tombstone is durable before removing both profile copies.
                            path.with_suffix(".json.bak").unlink(missing_ok=True)
                            path.unlink(missing_ok=True)
                            path.with_suffix(".json.tmp").unlink(missing_ok=True)
                        if op is not None:
                            save_marks[slot] = op
                        await ws.send_json({"type": "saved", "slot": slot, "op": op, "revision":revision, "deleted":kind=="delete"})
                        other_role = "guest" if role == "host" else "host"
                        if other_role in self.peers:
                            await self.send_record_board(other_role)
                except (ValueError, TypeError, OSError, OverflowError) as exc:
                    print("Rejected message:",role,type(exc).__name__,flush=True)
                    if isinstance(data,dict) and data.get("type") in ("save","delete"):
                        await ws.send_json({"type":"save_error","op":data.get("op"),"slot":data.get("slot"),"message":"Сервер не смог записать сохранение."})
        except (asyncio.TimeoutError, ValueError, ConnectionError):
            pass
        finally:
            if claimed and self.peers.get(role) is ws:
                await self.stop_snapshots(role)
                self.compressed_peers.discard(role)
                self.npc_ack_peers.discard(role)
                # Reserve the role until its old socket has released all leases.
                left = self.forget_player(role)
                try:
                    await self.npc_leave(role)
                    await self.broadcast(left, role)
                finally:
                    self.peers.pop(role, None)
                    self.peer_transports.pop(role, None)
                await self.broadcast({"type": "count", "count": len(self.peers)})
            await ws.close()
        return ws
