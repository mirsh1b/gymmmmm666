"""Persistent simulation state and host-migration rules for the two-player world."""
from __future__ import annotations
import math
import time
from host_protocol import (
    NPC_ALIVE_WINDOW, NPC_CONGESTION_GRACE, NPC_COUNT, NPC_LEASE_SECONDS,
    PLAYER_LEASE_SECONDS, ROLES, STATION_TYPES, WEATHER_SECONDS_PER_HOUR,
    WEATHER_TIME_HOURS, number, valid_npcs,
)
from host_climate import WEATHER_AUTO, climate_at
from host_storage import atomic_json


class WorldAuthorityMixin:
    """Synchronized world clock, equipment, player leases and NPC authority."""

    def npc_packet(self) -> dict:
        return {"type": "npc_roster", "owner": self.npc_owner,
                "profiles": self.npc_profiles, "states": self.npc_states,
                "epoch": self.npc_epoch, "sequence": self.npc_sequence, "sample_ms":self.npc_sample_ms,
                "checkpoint": self.npc_checkpoint, "stations": self.npc_stations, "racks":self.rack_stacks,
                "rack_revision":self.rack_revision}

    def weather_hour(self, now: float | None = None) -> float:
        if self.weather_time_mode:
            return WEATHER_TIME_HOURS[self.weather_time_mode]
        now = time.monotonic() if now is None else now
        return (self.weather_hour_anchor + max(0.0, now - self.weather_clock_anchor) / WEATHER_SECONDS_PER_HOUR) % 24.0

    def climate_now(self, now: float) -> tuple[float, float]:
        return climate_at(self.weather, self.climate_age_anchor, self.water_anchor, now - self.climate_anchor)

    def weather_state(self) -> dict:
        now = time.monotonic()
        age, wet = self.climate_now(now)
        return {"mode": self.weather, "wetness": wet, "climate_age": age, "revision": self.weather_revision,
                "time_mode": self.weather_time_mode, "hour": self.weather_hour(now), "sample": now}

    async def change_weather(self, role: str, data: dict) -> None:
        # Either athlete can change the common environment. Only the server
        # advances the clock; clients cannot submit arbitrary hours.
        mode = data.get("mode", self.weather)
        time_mode = data.get("time_mode", self.weather_time_mode)
        valid = (role in self.npc_members and ("mode" in data or "time_mode" in data)
                 and number(mode, 0, WEATHER_AUTO) and int(mode) == mode
                 and number(time_mode, 0, 4) and int(time_mode) == time_mode)
        if not valid or (mode == self.weather and time_mode == self.weather_time_mode):
            await self.send_to(role, {"type": "weather", **self.weather_state()})
            return
        now = time.monotonic()
        current_hour = self.weather_hour(now)
        age, self.water_anchor = self.climate_now(now)
        self.climate_age_anchor = age if mode == self.weather else 0.
        self.climate_anchor = now
        self.weather = int(mode)
        self.weather_time_mode = int(time_mode)
        self.weather_hour_anchor = WEATHER_TIME_HOURS[self.weather_time_mode] if self.weather_time_mode else current_hour
        self.weather_clock_anchor = now
        self.weather_revision += 1
        try:
            self.save_npcs()
        except OSError as exc:
            print("Weather checkpoint save failed:", exc, flush=True)
        await self.broadcast({"type": "weather", **self.weather_state()})

    def save_npcs(self) -> None:
        if valid_npcs(self.npc_profiles, True):
            atomic_json(self.data / "npc_profiles.json", self.npc_profiles)
            self.npc_saved_at = time.monotonic()
        age, wet = self.climate_now(time.monotonic())
        atomic_json(self.data / "world_sync.json", {"weather":self.weather,"wetness":wet,"climate_age":age,"weather_time_mode":self.weather_time_mode,
            "meet_clock":self.meet_time(),"meet_key":self.meet_key,"weather_hour":self.weather_hour(),"profiles":self.npc_profiles,
            "states":self.npc_states,"checkpoint":self.npc_checkpoint,"stations":self.npc_stations,"racks":self.rack_stacks})

    def set_rack(self, row: int, plates: list) -> None:
        if self.rack_stacks[row] != plates:
            self.rack_stacks[row] = plates.copy()
            self.rack_revision += 1

    def forget_player(self, role: str) -> dict:
        self.player_last_state.pop(role, None)
        self.player_sample_ms.pop(role, None)
        self.states.pop(role, None)
        self.outfits.pop(role, None)
        self.player_plates.pop(role, None)
        self.player_stations.pop(role, None)
        self.player_motion.pop(role, None)
        self.player_revision[role] += 1
        return {"type":"left", "role":role, "revision":self.player_revision[role]}

    async def expire_player_states(self, active_role: str, now: float) -> None:
        for role, seen in list(self.player_last_state.items()):
            # Recheck after a prior broadcast yielded to another socket.
            if role == active_role or now-self.player_last_state.get(role, now) < PLAYER_LEASE_SECONDS:
                continue
            await self.broadcast(self.forget_player(role), role)

    async def maintain_world(self, role: str, now: float) -> None:
        await self.expire_player_states("", now)
        if role in self.npc_members and now-self.player_last_state.get(role, -1e9) < PLAYER_LEASE_SECONDS:
            await self.refresh_authority(role, now)

    async def refresh_authority(self, active_role: str, now: float) -> None:
        if active_role not in self.npc_members or not self.npc_owner or active_role == self.npc_owner:
            return
        if now-self.npc_last_update < NPC_LEASE_SECONDS:
            return
        # A live simulator with a congested checkpoint channel gets a bounded
        # grace period, not an immediate world-authority migration.
        if self.npc_owner in self.npc_ack_peers and now-self.npc_alive_at < NPC_ALIVE_WINDOW and now-self.npc_last_update < NPC_CONGESTION_GRACE:
            return
        # The other tab is active but the leader stopped sending valid frames.
        # Preserve its last checkpoint; old epoch packets can never resume it.
        old = self.npc_owner
        self.npc_owner = active_role
        self.npc_epoch += 1
        self.npc_alive_at = -1e9
        self.npc_sequence = 0
        self.npc_sample_ms = -1
        self.npc_last_update = now
        print("NPC authority transferred after timeout:",old,"->",active_role,flush=True)
        await self.broadcast(self.npc_packet())

    def meet_time(self):
        now=time.monotonic()
        if self.peers:
            self.meet_seconds+=max(0.0,now-self.meet_stamp)
        self.meet_stamp=now
        return self.meet_seconds

    def route_meet(self,role,data):
        event,tier,ex,kg,sid=(data.get(k) for k in ("id","tier","exercise","kg","station"))
        pos=self.states.get(role)
        if role not in self.npc_members or not self.npc_owner or role==self.npc_owner or data.get("epoch")!=self.npc_epoch or not pos:
            return None
        clock=self.meet_time()
        if type(event) is not int or event!=1+int(clock//120) or type(tier) is not int or tier not in (0,1,2) or type(sid) is not int or not 0<=sid<len(STATION_TYPES):return None
        expected=6 if event%2==0 else 0
        if type(ex) is not int or ex!=expected or STATION_TYPES[sid]!=ex or not number(kg,0,120) or kg!=((35,70,120)[tier] if ex==6 else 0):return None
        if pos[4]!=0 or math.hypot(pos[0]-15.9,pos[2]-4)>1.65:return None
        return self.npc_owner,{"type":"npc_meet_request","epoch":self.npc_epoch,"id":event,"tier":tier,"exercise":ex,"kg":kg,"station":sid,"role":role}

    def route_population(self, role: str, data: dict):
        """Only the host can tell the current simulator to resize the courtyard."""
        n=data.get("count")
        if role=="host" and role in self.npc_members and self.npc_owner=="guest" and data.get("epoch")==self.npc_epoch and type(n) is int and 1<=n<=NPC_COUNT:
            return self.npc_owner,{"type":"npc_population_request","epoch":self.npc_epoch,"count":n}
        return None

    async def npc_join(self, role: str) -> None:
        self.npc_members.add(role)
        if not self.npc_owner:
            self.npc_owner = role
            self.npc_epoch += 1
            self.npc_alive_at = -1e9
            self.npc_sequence = 0
            self.npc_sample_ms = -1
            self.npc_last_update = time.monotonic()
        await self.broadcast(self.npc_packet())

    async def npc_leave(self, role: str) -> None:
        self.npc_members.discard(role)
        owner_changed = self.npc_owner == role
        if owner_changed:
            try:
                self.save_npcs()
            except OSError as exc:
                print("World checkpoint save failed:",exc,flush=True)
            self.npc_owner = next((r for r in ROLES if r in self.npc_members), "")
            self.npc_epoch += 1
            self.npc_alive_at = -1e9
            self.npc_sequence = 0
            self.npc_sample_ms = -1
            self.npc_last_update = time.monotonic()
        if owner_changed:
            await self.broadcast(self.npc_packet())
