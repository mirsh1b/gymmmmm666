import asyncio
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import AsyncMock, Mock, patch

from aiohttp.test_utils import TestClient, TestServer
from host import encode_npc_packet, decode_npc_packet, MAX_WIRE_BYTES, SNAPSHOT_BACKLOG_BYTES, World, WORLD_SYNC, clean_plates, clean_state, clean_outfit, valid_checkpoint, valid_physique, valid_physique_packet, clean_motion, clean_public_profile, valid_save, body_mass_from_growth, fresh_gang_treasury, valid_gang, valid_gang_treasury

BUILD = "a" * 40


def sample(value):
    return {"strength": [value]*6, "endurance": [32]*6, "records": {"0:0:0": value}}


async def until(ws, kind):
    for _ in range(10):
        data = await ws.receive_json(timeout=3)
        if data.get("type") == kind:
            return data
    raise AssertionError(f"Missing message: {kind}")


class WorldCompressionTest(unittest.TestCase):
    def test_body_mass_mirrors_training_balance(self):
        self.assertEqual(body_mass_from_growth([0]*6),50.0)
        self.assertEqual(body_mass_from_growth([1.0]*6),100.0)
        self.assertEqual(body_mass_from_growth([1.6]*6),130.0)
        self.assertEqual(body_mass_from_growth(None),50.0)

    def test_roundtrip_and_bounded_inflate(self):
        data={"type":"npc_update","profiles":[{"name":"Атлет","value":[0]*500} for _ in range(30)]}
        source=json.dumps(data, ensure_ascii=False)
        packed=encode_npc_packet(source)
        self.assertLess(len(packed.encode()),len(source.encode())//3)
        self.assertEqual(decode_npc_packet(json.loads(packed)),data)
        import gzip, base64
        huge=base64.b64encode(gzip.compress(b"x"*(MAX_WIRE_BYTES+1))).decode()
        with self.assertRaises(ValueError):
            decode_npc_packet({"payload":huge})
        with self.assertRaises(ValueError):
            decode_npc_packet({"payload":"!"})
        wrong=base64.b64encode(gzip.compress(b'{"type":"save"}')).decode()
        with self.assertRaises(ValueError):
            decode_npc_packet({"payload":wrong})


class GangTreasuryValidationTest(unittest.TestCase):
    def sample_gang(self):
        return {
            "control":[-60.0,0.0,60.0],"members":{"host":{"team":0,"rep":80.0,"sessions":4,"wins":2}},
            "leaders":["host",""],"next":300.0,"serial":0,"kind":"","left":0.0,"zone":1,
            "ids":[],"scores":[],"line":"","request":"","request_team":-1
        }

    def test_legacy_and_treasury_checkpoints_are_validated(self):
        legacy=self.sample_gang()
        self.assertTrue(valid_gang(legacy))
        upgraded={**legacy,"treasury":[120,0],"treasury_ledger":[],"treasury_bonus":[0.0,0.0,0.0],
                  "treasury_support":[False,False],"treasury_revision":3,"treasury_processed":["evt-1"]}
        self.assertTrue(valid_gang(upgraded))
        upgraded["treasury"][0]=-1
        self.assertFalse(valid_gang(upgraded))
        self.assertTrue(valid_gang_treasury(fresh_gang_treasury()))
        corrupt=fresh_gang_treasury()
        corrupt["balances"]=[-10,0]
        self.assertFalse(valid_gang_treasury(corrupt))


class GangTreasuryServerTest(unittest.TestCase):
    def sample_gang(self):
        return {
            "control":[-60.0,0.0,60.0],"members":{"host":{"team":0,"rep":80.0,"sessions":4,"wins":2}},
            "leaders":["host",""],"next":300.0,"serial":0,"kind":"","left":0.0,"zone":1,
            "ids":[],"scores":[],"line":"","request":"","request_team":-1
        }

    def make_world(self,path):
        world=World(path/"data",path/"builds")
        world.npc_members.add("host")
        world.npc_owner="host"
        world.npc_checkpoint=[{"gang_state":self.sample_gang()}]
        return world

    def test_server_checks_leader_and_ignores_client_supplied_amount_or_team(self):
        with tempfile.TemporaryDirectory() as temp:
            path=Path(temp)
            world=self.make_world(path)
            world.gang_treasury["balances"]=[100,0]
            reply,changed=world.apply_gang_treasury_action("host",{
                "type":"gang_treasury_action","action":"support","request_id":"a"*32,"team":1,"amount":999999
            })
            self.assertTrue(reply["ok"])
            self.assertTrue(changed)
            self.assertEqual(world.gang_treasury["balances"],[20,0])
            self.assertEqual(world.gang_treasury["pending_support"],[True,False])
            duplicate,changed=world.apply_gang_treasury_action("host",{
                "type":"gang_treasury_action","action":"support","request_id":"a"*32,"team":1,"amount":999999
            })
            self.assertTrue(duplicate["ok"])
            self.assertFalse(changed)
            self.assertEqual(world.gang_treasury["balances"],[20,0])
            world.npc_checkpoint[0]["gang_state"]["leaders"][0]=""
            denied,changed=world.apply_gang_treasury_action("host",{
                "type":"gang_treasury_action","action":"support","request_id":"b"*32
            })
            self.assertFalse(denied["ok"])
            self.assertIn("только лидер",denied["message"].lower())
            self.assertFalse(changed)
            self.assertEqual(world.gang_treasury["balances"],[20,0])
            restored=World(path/"data",path/"builds")
            self.assertEqual(restored.gang_treasury["balances"],[20,0])
            self.assertEqual(restored.gang_treasury["pending_support"],[True,False])

    def test_treasury_replay_after_receipt_eviction(self):
        with tempfile.TemporaryDirectory() as temp:
            world=self.make_world(Path(temp))
            world.gang_treasury["balances"]=[200,0]
            request={"action":"support","request_id":"a"*32}
            self.assertTrue(world.apply_gang_treasury_action("host",request)[0]["ok"])
            world.gang_treasury["receipts"].clear()
            world.gang_treasury["pending_support"][0]=False
            reply,changed=world.apply_gang_treasury_action("host",request)
            self.assertFalse(reply["ok"])
            self.assertFalse(changed)
            self.assertEqual(world.gang_treasury["balances"],[120,0])
            self.assertFalse(world.gang_treasury["pending_support"][0])

    def test_abandoned_request_clears_pending_event(self):
        with tempfile.TemporaryDirectory() as temp:
            world=self.make_world(Path(temp))
            requested=self.sample_gang()
            requested.update({"request":"training","request_team":0})
            world.observe_gang_checkpoint([{"gang_state":requested}])
            self.assertTrue(world.observe_gang_checkpoint([{"gang_state":self.sample_gang()}]))
            self.assertFalse(world.gang_treasury["pending_event"])
            self.assertEqual(world.gang_treasury["balances"],[0,0])

    def test_each_member_only_receives_their_own_treasury_balance_and_ledger(self):
        with tempfile.TemporaryDirectory() as temp:
            world=self.make_world(Path(temp))
            gang=world.npc_checkpoint[0]["gang_state"]
            gang["members"]["guest"]={"team":1,"rep":80.0,"sessions":4,"wins":2}
            gang["leaders"][1]="guest"
            world.gang_treasury["balances"]=[125,40]
            world.gang_treasury["ledger"]=[
                {"id":"west-1","team":0,"amount":125,"kind":"event_training","reason":"Командная тренировка","actor":"system","balance":125,"at":1},
                {"id":"east-1","team":1,"amount":40,"kind":"event_contest","reason":"Территориальный бой","actor":"system","balance":40,"at":2},
            ]
            west=world.gang_treasury_public("host")
            east=world.gang_treasury_public("guest")
            self.assertEqual((west["team"],west["balance"]),(0,125))
            self.assertEqual((east["team"],east["balance"]),(1,40))
            self.assertEqual([row["id"] for row in west["ledger"]],["west-1"])
            self.assertEqual([row["id"] for row in east["ledger"]],["east-1"])
            self.assertNotIn("balances",west)
            checkpoint=[{"gang_state":{**gang,"treasury":[125,40],"treasury_ledger":[],"treasury_bonus":[0.0,0.0,0.0],"treasury_support":[False,False],"treasury_revision":1,"treasury_processed":[]}}]
            world.strip_gang_treasury(checkpoint)
            self.assertNotIn("treasury",checkpoint[0]["gang_state"])

    def test_requested_events_pay_once_and_support_adds_influence_only_on_victory(self):
        with tempfile.TemporaryDirectory() as temp:
            world=self.make_world(Path(temp))
            world.gang_treasury["pending_support"][0]=True
            requested=self.sample_gang()
            requested.update({"request":"contest","request_team":0})
            self.assertTrue(world.observe_gang_checkpoint([{"gang_state":requested}]))
            started=self.sample_gang()
            started.update({"kind":"gather","zone":1})
            self.assertTrue(world.observe_gang_checkpoint([{"gang_state":started}]))
            battle=self.sample_gang()
            battle.update({"kind":"battle","zone":1})
            self.assertFalse(world.observe_gang_checkpoint([{"gang_state":battle}]))
            result=self.sample_gang()
            result["line"]="Запад выиграл командный бой · Южная улица"
            self.assertTrue(world.observe_gang_checkpoint([{"gang_state":result}]))
            self.assertEqual(world.gang_treasury["balances"],[65,0])
            self.assertEqual(world.gang_treasury["influence_bonus"],[0.0,-8.0,0.0])
            self.assertEqual(world.gang_treasury["pending_support"],[False,False])
            self.assertFalse(world.gang_treasury["pending_event"])
            self.assertFalse(world.observe_gang_checkpoint([{"gang_state":result}]))
            training_request=self.sample_gang()
            training_request.update({"request":"training","request_team":0})
            world.observe_gang_checkpoint([{"gang_state":training_request}])
            training_started=self.sample_gang()
            training_started["kind"]="training"
            world.observe_gang_checkpoint([{"gang_state":training_started}])
            training_result=self.sample_gang()
            training_result["line"]="Командная тренировка · Запад 12 : 9 Восток"
            world.observe_gang_checkpoint([{"gang_state":training_result}])
            self.assertEqual(world.gang_treasury["balances"],[85,0])
            self.assertEqual(len(world.gang_treasury["ledger"]),2)
            restored=World(Path(temp)/"data",Path(temp)/"builds")
            self.assertEqual(restored.gang_treasury["balances"],[85,0])
            self.assertEqual(restored.gang_treasury["influence_bonus"],[0.0,-8.0,0.0])


class OutfitTest(unittest.TestCase):
    def test_expanded_catalog(self):
        self.assertEqual(clean_outfit([9, 8, 7, 6]), [9, 8, 7, 6])
        self.assertEqual(clean_outfit([10, -1, True, 4.5]), [0, 0, 0, 0])
        self.assertEqual(clean_outfit([2, 1, 3, 0]), [2, 1, 3, 0])
        self.assertEqual(clean_outfit([8]), [0, 0, 0, 0])


class PublicPlayerProfileTest(unittest.TestCase):
    def profile(self, nickname="Миша"):
        return {
            "nickname":nickname,"height_cm":178,
            "strength":[40]*6,"endurance":[35]*6,"growth":[0.2]*6,"fatigue":[0]*6,
            "grip":50,"grip_endurance":40,"grip_fatigue":0,"power":45,"power_fatigue":0,
            "deaths":0,"mastery":[0]*22
        }

    def test_public_profile_is_validated_and_keeps_unicode_nickname(self):
        profile=self.profile()
        cleaned=clean_public_profile(profile)
        self.assertIsNotNone(cleaned)
        self.assertEqual(cleaned["nickname"],"Миша")
        self.assertEqual(cleaned["role"],"Игрок")
        self.assertEqual(clean_motion({"profile":profile})["profile"],cleaned)
        self.assertIsNone(clean_public_profile(self.profile("../bad")))
        self.assertNotIn("profile",clean_motion({"profile":self.profile("../bad")}))
        self.assertFalse(valid_save({**sample(40),"nickname":"../bad"}))
        self.assertEqual(WORLD_SYNC,14)


class PlateTest(unittest.TestCase):
    def test_symmetric_load(self):
        self.assertEqual(clean_plates([10, 5], 50), [10, 5])
        self.assertEqual(clean_plates([], 20), [])
        self.assertIsNone(clean_plates([10, 5], 60))
        self.assertIsNone(clean_plates([5]*6, 80))
        self.assertIsNone(clean_plates([True], 22))


class DistrictBoundsTest(unittest.TestCase):
    def test_expanded_district_bounds(self):
        state = [0,0,0,0,0,1,0,0,1,0,0,0,0,[0]*6,0,-1,0,0,0]
        for x,z in [(-38,-32),(38,60),(23,25),(-22,48)]:
            state[0], state[2] = x,z
            self.assertEqual(clean_state(state), state)
        for x,z in [(-38.1,0),(38.1,0),(0,-32.1),(0,60.1)]:
            state[0], state[2] = x,z
            self.assertIsNone(clean_state(state))


class CoopTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.temp = tempfile.TemporaryDirectory()
        path = Path(self.temp.name)
        self.world = World(path / "data", path / "builds")
        self.world.current = BUILD
        build = self.world.builds / BUILD
        build.mkdir()
        (build / "index.html").write_text("game")
        self.client = TestClient(TestServer(self.world.app()))
        await self.client.start_server()

    async def asyncTearDown(self):
        await self.client.close()
        self.temp.cleanup()

    async def join(self, role, key=None, build=BUILD, session=None, npc_ack=False):
        ws = await self.client.ws_connect("/ws")
        hello = {"type":"hello","protocol":1,"key":key or self.world.keys[role],"build":build}
        if session is not None:
            hello["save_session"] = session
        if npc_ack:
            hello["npc_ack"] = True
        await ws.send_json(hello)
        return ws, await ws.receive_json(timeout=3)

    async def test_heartbeat_releases_idle_world_leases(self):
        import time
        from host import ARENA_LEASE, PLAYER_LEASE_SECONDS
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        self.world.npc_members.update(("host","guest"))
        self.world.npc_owner = "host"
        now = time.monotonic()
        self.world.player_last_state["host"] = now - PLAYER_LEASE_SECONDS - 1
        self.world.player_stations["host"] = 0
        self.assertEqual(self.world.arena_claim("host","npc",[1,2],now-ARENA_LEASE-1),0)
        revision = self.world.arena_revision
        await guest.send_json({"type":"ping"})
        await until(guest,"pong")
        left = await until(guest,"left")
        self.assertEqual(left["role"],"host")
        self.assertGreater(left["revision"],0)
        arena = await until(guest,"arena_state")
        self.assertGreater(arena["revision"],revision)
        self.assertEqual(arena["slots"],[{},{}])
        self.assertNotIn("host",self.world.player_stations)
        await host.close()
        await guest.close()

    async def test_public_player_name_and_stats_reach_partner(self):
        host, _ = await self.join("host")
        profile = {
            "nickname":"Миша","height_cm":178,
            "strength":[42]*6,"endurance":[36]*6,"growth":[0.2]*6,"fatigue":[3]*6,
            "grip":52,"grip_endurance":41,"grip_fatigue":2,"power":46,"power_fatigue":1,
            "deaths":0,"mastery":[0]*22
        }
        state = [0,0,0,0,0,0,.4,.1,1,50,0,0,1,[0]*6,2,-1,0,0,0]
        await host.send_json({"type":"state","state":state,"motion":{"profile":profile}})
        await asyncio.sleep(.06)
        guest, welcome = await self.join("guest")
        self.assertEqual(welcome["player_motion"]["host"]["profile"]["nickname"],"Миша")
        self.assertEqual(welcome["player_motion"]["host"]["profile"]["strength"],[42.0]*6)
        profile["nickname"]="Атлет"
        await host.send_json({"type":"state","state":state,"motion":{"profile":profile}})
        packet = await until(guest,"state")
        self.assertEqual(packet["motion"]["profile"]["nickname"],"Атлет")
        self.assertEqual(packet["motion"]["profile"]["grip"],52.0)
        await host.close()
        await guest.close()

    async def test_player_station_transition_is_revisioned(self):
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        state = [0,0,0,0,1,0,.4,.1,1,0,0,0,1,[0]*6,2,-1,0,3,0]
        await host.send_json({"type":"state","state":state,"station":0})
        first = await until(guest,"state")
        await asyncio.sleep(.06)
        state[4] = 0
        await host.send_json({"type":"state","state":state,"station":-1})
        second = await until(guest,"state")
        self.assertGreater(second["revision"], first["revision"])
        self.assertEqual(second["station"],-1)
        await host.close()
        left = await until(guest,"left")
        self.assertGreater(left["revision"],second["revision"])
        await guest.close()

    async def test_out_of_order_save_replay_and_delete(self):
        session = "b" * 32
        host, _ = await self.join("host", session=session)
        for op, slot, value in ((1,0,40),(2,0,55),(3,1,42)):
            await host.send_json({"type":"save","slot":slot,"op":op,"data":sample(value)})
            await until(host,"saved")
        await host.send_json({"type":"save","slot":0,"op":1,"data":sample(40)})
        await until(host,"saved")
        self.assertEqual(self.world.profiles("host")[:2], [sample(55),sample(42)])
        await host.send_json({"type":"delete","slot":0,"op":4})
        await until(host,"saved")
        await host.close()
        for _ in range(100):
            if "host" not in self.world.peers:
                break
            await asyncio.sleep(.01)
        host, welcome = await self.join("host", session=session)
        self.assertEqual(welcome["type"],"welcome")
        await host.send_json({"type":"save","slot":0,"op":2,"data":sample(55)})
        await until(host,"saved")
        self.assertIsNone(self.world.profiles("host")[0])
        await host.send_json({"type":"save","slot":0,"op":5,"data":sample(60)})
        await until(host,"saved")
        self.assertEqual(self.world.profiles("host")[0],sample(60))
        await host.close()
        for _ in range(100):
            if "host" not in self.world.peers:
                break
            await asyncio.sleep(.01)
        host, welcome = await self.join("host", session="c"*32)
        self.assertEqual(welcome["type"],"welcome")
        await host.send_json({"type":"save","slot":0,"op":1,"data":sample(65)})
        await until(host,"saved")
        self.assertEqual(self.world.profiles("host")[0],sample(65))
        await host.close()

    async def test_fourth_character_slot_roundtrip_and_partner_board(self):
        host, welcome = await self.join("host")
        guest, guest_welcome = await self.join("guest")
        for _ in range(2):
            await until(host,"record_board")
        await until(guest,"record_board")
        self.assertEqual(len(welcome["saves"]), 4)
        self.assertEqual(len(guest_welcome["saves"]), 4)
        snapshot = sample(74)
        await host.send_json({"type":"save","slot":3,"op":1,"data":snapshot})
        self.assertEqual((await until(host,"saved"))["slot"],3)
        self.assertEqual(len(self.world.profiles("host")),4)
        self.assertEqual(self.world.profiles("host")[3],snapshot)
        # The partner receives the public record board automatically after a save.
        board = await until(guest,"record_board")
        self.assertEqual(len(board["entries"]),1)
        self.assertIn("слот 4",board["entries"][0]["name"])
        self.assertEqual(board["entries"][0]["records"],snapshot["records"])
        self.assertEqual(board["entries"][0]["mass"],50.0)
        self.assertTrue(board["entries"][0]["human"])
        self.assertEqual(set(board["entries"][0]),{"name","records","mass","human"})
        await host.send_json({"type":"delete","slot":3,"op":2})
        self.assertEqual((await until(host,"saved"))["slot"],3)
        self.assertIsNone(self.world.profiles("host")[3])
        self.assertEqual((await until(guest,"record_board"))["entries"],[])
        await host.send_json({"type":"save","slot":4,"op":3,"data":sample(99)})
        error = await until(host,"save_error")
        self.assertEqual((error["slot"],error["op"]),(4,3))
        self.assertIsNone(self.world.profiles("host")[3])
        await host.close()
        await guest.close()

    async def test_revisioned_saves_and_delete_tombstones_survive_restart(self):
        host, welcome = await self.join("host", session="d"*32)
        self.assertEqual(welcome["save_states"][0], {"revision":0,"deleted":False})
        first = sample(41)
        first["_coop_revision"] = 1
        await host.send_json({"type":"save","slot":0,"op":1,"data":first})
        ack = await until(host,"saved")
        self.assertEqual((ack["revision"],ack["deleted"]),(1,False))
        self.assertEqual(self.world.profiles("host")[0],first)
        stale = sample(22)
        stale["_coop_revision"] = 1
        await host.send_json({"type":"save","slot":0,"op":2,"data":stale})
        rejected = await until(host,"save_error")
        self.assertEqual(rejected["save_state"],{"revision":1,"deleted":False})
        self.assertEqual(self.world.profiles("host")[0],first)
        second = sample(52)
        second["_coop_revision"] = 2
        await host.send_json({"type":"save","slot":0,"op":3,"data":second})
        ack = await until(host,"saved")
        self.assertEqual(ack["revision"],2)
        await host.send_json({"type":"delete","slot":0,"op":4,"revision":3})
        ack = await until(host,"saved")
        self.assertEqual((ack["revision"],ack["deleted"]),(3,True))
        self.assertIsNone(self.world.profiles("host")[0])
        self.assertEqual(self.world.save_states("host")[0],{"revision":3,"deleted":True})
        await host.close()
        for _ in range(100):
            if "host" not in self.world.peers:
                break
            await asyncio.sleep(.01)
        restored = World(self.world.data,self.world.builds)
        self.assertEqual(restored.save_states("host")[0],{"revision":3,"deleted":True})
        self.assertIsNone(restored.profiles("host")[0])
        state_path=restored.save_state_path("host",0)
        state_path.write_text("{broken",encoding="utf-8")
        self.assertEqual(restored.save_state("host",0),{"revision":3,"deleted":True})
        host, welcome = await self.join("host",session="e"*32)
        self.assertIsNone(welcome["saves"][0])
        self.assertEqual(welcome["save_states"][0],{"revision":3,"deleted":True})
        await host.send_json({"type":"save","slot":0,"op":1,"data":second})
        rejected = await until(host,"save_error")
        self.assertEqual(rejected["save_state"],{"revision":3,"deleted":True})
        recovered = sample(64)
        recovered["_coop_revision"] = 4
        await host.send_json({"type":"save","slot":0,"op":2,"data":recovered})
        ack = await until(host,"saved")
        self.assertEqual(ack["revision"],4)
        self.assertEqual(self.world.profiles("host")[0],recovered)
        await host.close()

    async def test_delete_tombstone_wins_if_process_crashes_between_backup_and_primary(self):
        host, _ = await self.join("host")
        profile=sample(58)
        profile["_coop_revision"]=7
        path=self.world.profile_path("host",0)
        from host import atomic_json
        atomic_json(path,profile)
        state_path=self.world.save_state_path("host",0)
        atomic_json(state_path,{"revision":7,"deleted":False})
        # Exact crash window: new deletion tombstone reached .bak, but the
        # previous valid primary manifest was not yet replaced.
        atomic_json(state_path.with_suffix(state_path.suffix+".bak"),{"revision":8,"deleted":True})
        restored=World(self.world.data,self.world.builds)
        self.assertEqual(restored.save_state("host",0),{"revision":8,"deleted":True})
        self.assertIsNone(restored.profiles("host")[0])
        await host.close()

    async def test_profile_revision_recovers_manifest_write_crash(self):
        host, _ = await self.join("host", session="f"*32)
        self.world.write_save_state("host",0,4,False)
        snapshot = sample(77)
        snapshot["_coop_revision"] = 5
        # Simulate a process crash after the profile's atomic replace but
        # before the separate revision manifest is advanced.
        self.world.profile_path("host",0).write_text(json.dumps(snapshot),encoding="utf-8")
        self.assertEqual(self.world.save_state("host",0),{"revision":5,"deleted":False})
        await host.close()

    async def test_old_epoch_actions_are_not_relabelled(self):
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        await host.send_json({"type":"npc_join"})
        await until(host,"npc_roster")
        await guest.send_json({"type":"npc_join"})
        roster = await until(guest,"npc_roster")
        epoch = roster["epoch"]
        state = [0,0,0,0,0,0,0,0,1,0,0,0,0,[0]*6,0,-1,0,0,0]
        await guest.send_json({"type":"state","state":state})
        await until(host,"state")
        # A stale and a fresh action arrive in TCP order. Only the fresh
        # action may reach the authority, even after a role is reused.
        for value in (epoch-1, epoch):
            await guest.send_json({"type":"npc_talk_action","action":"keep","id":2,"epoch":value,"line":str(value)})
        packet = await until(host,"npc_talk_action")
        self.assertEqual(packet["line"],str(epoch))
        self.assertEqual(packet["epoch"],epoch)
        self.assertEqual(clean_motion({"gait_fatigue":.8}),{"gait_fatigue":.8})
        self.assertEqual(clean_motion({"gait_fatigue":1.1}),{})
        collision=clean_motion({"collision_fall":0.65,"collision_direction":[0.6,0.8],"collision_heavy":True})
        self.assertEqual(collision["collision_fall"],0.65)
        self.assertEqual(collision["collision_direction"],[0.6,0.8])
        self.assertTrue(collision["collision_heavy"])
        self.assertNotIn("collision_fall",clean_motion({"collision_fall":4.0}))
        self.assertNotIn("collision_direction",clean_motion({"collision_direction":[2.0,0.0]}))
        await guest.close()
        await host.close()

    async def test_heartbeat_roundtrip(self):
        host, response = await self.join("host")
        self.assertEqual(response["type"], "welcome")
        await host.send_json({"type":"ping"})
        self.assertEqual((await until(host, "pong"))["type"], "pong")
        await host.close()

    async def test_slow_peer_drops_only_replaceable_frames(self):
        slow, fast = Mock(closed=False), Mock(closed=False)
        slow.send_str, fast.send_str = AsyncMock(), AsyncMock()
        congested, clear = Mock(), Mock()
        congested.is_closing.return_value = clear.is_closing.return_value = False
        congested.get_write_buffer_size.return_value = SNAPSHOT_BACKLOG_BYTES
        clear.get_write_buffer_size.return_value = 0
        self.world.peers.update(host=slow, guest=fast)
        self.world.peer_transports.update(host=congested, guest=clear)
        try:
            await self.world.broadcast({"type":"state"}, replaceable=True)
            slow.send_str.assert_not_awaited()
            fast.send_str.assert_awaited_once()
            await self.world.broadcast({"type":"arena_state"})
            slow.send_str.assert_awaited_once()
            self.assertEqual(fast.send_str.await_count, 2)
        finally:
            self.world.peers.clear()
            self.world.peer_transports.clear()

    async def test_snapshot_mailbox_coalesces_slow_peer_without_blocking_fast_peer(self):
        slow, fast = Mock(closed=False), Mock(closed=False)
        release = asyncio.Event()
        async def blocked_send(payload):
            await release.wait()
        slow.send_str = AsyncMock(side_effect=blocked_send)
        fast.send_str = AsyncMock()
        self.world.peers.update(host=slow, guest=fast)
        try:
            self.world.queue_snapshot({"type":"state","role":"guest","revision":1})
            await asyncio.sleep(.01)
            for revision in range(2, 40):
                self.world.queue_snapshot({"type":"state","role":"guest","revision":revision})
            await asyncio.sleep(.02)
            self.assertEqual(json.loads(fast.send_str.await_args.args[0])["revision"],39)
            self.assertEqual(len(self.world.snapshot_pending["host"]),1)
            release.set()
            await asyncio.sleep(.02)
            self.assertEqual(json.loads(slow.send_str.await_args.args[0])["revision"],39)
            self.assertLessEqual(slow.send_str.await_count,2)
        finally:
            release.set()
            await self.world.stop_snapshots("host")
            await self.world.stop_snapshots("guest")
            self.world.peers.clear()

    async def test_delayed_snapshot_does_not_disconnect_guest(self):
        slow = Mock(closed=False)
        slow.send_str = AsyncMock(side_effect=asyncio.TimeoutError)
        transport = Mock()
        transport.is_closing.return_value = False
        transport.get_write_buffer_size.return_value = 0
        self.world.peers["guest"] = slow
        self.world.peer_transports["guest"] = transport
        try:
            await self.world.broadcast({"type":"npc_roster"}, replaceable=True)
            transport.abort.assert_not_called()
            self.assertIs(self.world.peers["guest"], slow)
            slow.send_str.side_effect = None
            await self.world.send_to("guest", {"type":"saved","slot":0,"op":7})
            self.assertEqual(json.loads(slow.send_str.await_args.args[0])["op"], 7)
        finally:
            self.world.peers.clear()
            self.world.peer_transports.clear()

    async def test_guest_save_replay_with_live_host(self):
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        snapshot = sample(47)
        snapshot["progress_history"] = [[float(i)]*38 for i in range(180)]
        await guest.send_json({"type":"save","slot":0,"op":1,"data":snapshot})
        self.assertEqual((await until(guest,"saved"))["op"],1)
        await guest.send_json({"type":"save","slot":0,"op":1,"data":snapshot})
        self.assertEqual((await until(guest,"saved"))["op"],1)
        await guest.send_json({"type":"ping"})
        await until(guest,"pong")
        self.assertEqual(self.world.profiles("guest")[0],snapshot)
        self.assertIsNone(self.world.profiles("host")[0])
        self.assertEqual(len(self.world.peers),2)
        await guest.close()
        guest, reply = await self.join("guest")
        self.assertEqual(reply["saves"][0],snapshot)
        await host.close()
        await guest.close()

    async def test_gang_checkpoint_validation(self):
        from host import valid_gang
        state={"control":[-60,0,60],"members":{"host":{"team":0,"rep":80,"sessions":4,"wins":2}},"leaders":["host",""],"next":35,"serial":0,"kind":"","left":0,"zone":1,"ids":[],"scores":[],"line":"","request":"","request_team":-1}
        self.assertTrue(valid_gang(state))
        state["leaders"]=["","host"]
        self.assertFalse(valid_gang(state))
        state["leaders"]=["host",""]
        state["kind"]="contest"
        state["ids"]=[21,22,24,25]
        state["scores"]=[0,-1]
        self.assertTrue(valid_gang(state))
        state["ids"]=[21,21,24,25]
        self.assertFalse(valid_gang(state))
        state["kind"]="battle"
        state["ids"]=[21,22,23,10,12,24,25,26,11,7]
        state["scores"]=[]
        self.assertTrue(valid_gang(state))
        state["ids"].pop()
        self.assertFalse(valid_gang(state))

    async def test_single_world_two_private_profiles(self):
        invalid, response = await self.join("host", "bad")
        self.assertEqual(response["type"], "error")
        await invalid.close()
        host, response = await self.join("host")
        self.assertEqual(response["type"], "welcome")
        guest, response = await self.join("guest")
        self.assertEqual(response["count"], 2)
        duplicate, response = await self.join("host")
        self.assertEqual(response["type"], "error")
        await duplicate.close()
        self.assertEqual(len(self.world.peers), 2)
        state = [1,0,2,0,1,0,.4,.1,1,0,0,0,1,[0]*6,2,-1,0,3,0]
        await host.send_json({"type":"state","state":state,"outfit":[5,8,7,4]})
        received = await until(guest, "state")
        self.assertEqual(received["state"], state)
        self.assertEqual(received["outfit"], [5,8,7,4])
        self.assertEqual(received["role"], "host")
        # Respect the server 35 ms packet rate limit.
        await asyncio.sleep(.06)
        state[0], state[2] = 23.0, 25.0
        await host.send_json({"type":"state","state":state})
        self.assertEqual((await until(guest, "state"))["state"], state)
        await asyncio.sleep(.06)
        state[5], state[9] = 6, 50
        await host.send_json({"type":"state","state":state,"plates":[10,5]})
        self.assertEqual((await until(guest,"state"))["plates"],[10,5])
        await host.send_json({"type":"save","slot":0,"data":sample(45),"op":1})
        await until(host,"saved")
        await guest.send_json({"type":"save","slot":0,"data":sample(32),"op":2})
        await until(guest,"saved")
        self.assertEqual(self.world.profiles("host")[0]["strength"][0],45)
        self.assertEqual(self.world.profiles("guest")[0]["strength"][0],32)
        await host.send_json({"type":"leave_world"})
        self.assertEqual((await until(guest,"left"))["role"],"host")
        await host.close()
        await guest.close()
        for _ in range(50):
            if not self.world.peers:
                break
            await asyncio.sleep(.02)
        host, response = await self.join("host")
        self.assertEqual(response["saves"][0]["strength"][0],45)
        await host.send_json({"type":"delete","slot":0,"op":3})
        await until(host,"saved")
        self.assertIsNone(self.world.profiles("host")[0])
        self.assertIsNotNone(self.world.profiles("guest")[0])
        await host.close()

    async def test_shared_weather_clock_and_reconnect(self):
        host, welcome = await self.join("host")
        self.assertEqual(welcome["weather_state"]["mode"], 0)
        self.assertEqual(welcome["weather_state"]["time_mode"], 0)
        # Menu users cannot change the active world.
        await host.send_json({"type":"weather","mode":2})
        self.assertEqual((await until(host, "weather"))["mode"], 0)
        await host.send_json({"type":"npc_join"})
        await until(host, "npc_roster")
        guest, welcome = await self.join("guest")
        await guest.send_json({"type":"npc_join"})
        await until(guest, "npc_roster")
        await until(host, "npc_roster")
        await host.send_json({"type":"weather","mode":1,"time_mode":4})
        night = await until(host, "weather")
        self.assertEqual(night, await until(guest, "weather"))
        self.assertEqual((night["mode"],night["time_mode"],night["hour"]), (1,4,23.0))
        await guest.send_json({"type":"weather","mode":2})
        snow = await until(guest, "weather")
        self.assertEqual(snow, await until(host, "weather"))
        self.assertEqual((snow["mode"],snow["hour"]), (2,23.0))
        self.assertGreater(snow["revision"], night["revision"])
        # Invalid requests do not mutate the shared state.
        await guest.send_json({"type":"weather","mode":True,"time_mode":99})
        self.assertEqual((await until(guest, "weather"))["revision"],snow["revision"])
        await guest.send_json({"type":"weather","time_mode":0})
        auto = await until(guest, "weather")
        self.assertEqual(auto, await until(host, "weather"))
        self.assertAlmostEqual(auto["hour"],23.0,places=2)
        self.world.weather_clock_anchor -= 120.0
        await host.send_json({"type":"ping","echo_ms":123})
        pong = await until(host, "pong")
        self.assertEqual(pong["echo_ms"],123)
        self.assertEqual(pong["weather_state"]["revision"],auto["revision"])
        self.assertAlmostEqual(pong["weather_state"]["hour"],1.0,places=2)
        await guest.close()
        guest, welcome = await self.join("guest")
        self.assertEqual(welcome["weather_state"]["mode"],2)
        self.assertAlmostEqual(welcome["weather_state"]["hour"],1.0,places=2)
        self.world.save_npcs()
        restored = World(self.world.data,self.world.builds)
        self.assertEqual(restored.weather,2)
        self.assertEqual(restored.weather_time_mode,0)
        self.assertAlmostEqual(restored.weather_hour(),1.0,places=2)
        await host.close()
        await guest.close()

    async def test_npc_authority_and_persistence(self):
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        await guest.send_json({"type":"npc_join"})
        self.assertEqual((await until(guest,"npc_roster"))["owner"],"guest")
        self.assertEqual((await until(host,"npc_roster"))["owner"],"guest")
        await host.send_json({"type":"npc_join"})
        await until(host,"npc_roster")
        await until(guest,"npc_roster")
        profiles = [{"name":f"NPC {i}","style":i%5,"hair":i%10,"strength":[32]*6,"endurance":[32]*6,
                     "growth":[0]*6,"fatigue":[0]*6,"recent":[0]*6,"grip":78,"grip_endurance":32,
                     "grip_fatigue":0,"power":32,"training":0,"cursor":0,"sets":0,"records":{}} for i in range(30)]
        state = [1,0,2,0,0,1,0,0,1,0,0,0,0,[0]*6,2,-1,0,0,0]
        epoch = self.world.npc_epoch
        checkpoint = [{"pos":[1,0,2],"exit_from":[0,0,0],"exit_to":[0,0,0],"collision_velocity":[0,0,0],"path":[[2,0,3]],"phase":"walk","yaw":0,"timer":4,"station":0,"ex":1,"kg":0,"reps":3,"hold":0,"height":0,"air":-1,"blend":0,"speed":1,"intensity":1,"grip":0,"target":8,**{k:[0]*6 for k in ("pending_s","pending_e","pending_g","earned_s","earned_e","earned_g")}} for _ in range(30)]
        checkpoint[0].update({"phase":"social","station":-1,"social_kind":"water","social_time":1.0,"social_duration":4.0,"visit_left":140.0,"away":False,"speech":"Привет!","speech_left":3.0})
        profiles[0]["relations"]={"host":{"trust":2.0},"guest":{"trust":5.0}}
        checkpoint[0]["life"]={"rng":7919,"attempts":2,"breaks":3,"last_kind":"chat","last_partner":29,"chat_turn":1,"chat_count":2,"notice_left":12,"look_left":0,"look_role":"","elapsed":100,"observed":-1,"next_comment":0,"leisure_left":1,"training_left":123.0}
        checkpoint[0]["social_kind"]="chat"
        checkpoint[0]["social_target"]=29
        profiles[0]["neighbors"]={"29":2}
        profiles[0]["arena_skill"]=[2.5,1.0,0.8]
        profiles[0]["face_damage"]=[0.4]*8
        profiles[0]["arena_relations"]={"29":{"wins":1,"losses":0,"draws":0,"respect":2.0,"rivalry":4.0,"arguments":2,"grudge":12.0,"last_dispute":3}}
        checkpoint[0]["arena_cooldown"]=75.0
        checkpoint[3].update({"phase":"social","station":-1,"social_kind":"argument","social_target":4,"conflict_cooldown":100.0})
        checkpoint[1].update({"phase":"social_walk","station":-1,"social_kind":"arena_prepare","social_duration":60.0})
        checkpoint[2].update({"phase":"social","station":-1,"social_kind":"watch","arena_ring":1,"arena_seat":3,"arena_pulse":4,"arena_emote":"clap","arena_emote_left":1.5,"collision_fall":0.45,"collision_direction":[0.0,0.0,-1.0],"collision_heavy":True,"collision_cooldown":1.2})
        checkpoint[0]["district_event"]={"serial":4,"kind":"cup","stage":"cup","left":380.0,"ids":[0,1,2,3],"scores":[1,-1,-1],"line":"Полуфинал"}
        checkpoint[0]["effort_mode"]="failure"
        checkpoint[0]["walk_stall"]=2.5
        self.assertTrue(valid_checkpoint(checkpoint))
        invalid_effort=[dict(a) for a in checkpoint]
        invalid_effort[0]["effort_mode"]="invented"
        self.assertFalse(valid_checkpoint(invalid_effort))
        invalid_stall=[dict(a) for a in checkpoint]
        invalid_stall[0]["walk_stall"]=-1.0
        self.assertFalse(valid_checkpoint(invalid_stall))
        invalid=json.loads(json.dumps(checkpoint))
        invalid[0]["district_event"]["ids"]=[0,0,2,3]
        self.assertFalse(valid_checkpoint(invalid))
        invalid=json.loads(json.dumps(checkpoint))
        invalid[0]["district_event"]["scores"]=[99,-1,-1]
        self.assertFalse(valid_checkpoint(invalid))
        invalid=json.loads(json.dumps(checkpoint))
        invalid[2]["collision_direction"]=[0.0,0.0]
        self.assertFalse(valid_checkpoint(invalid))
        invalid=json.loads(json.dumps(checkpoint))
        invalid[2]["collision_velocity"]=[0.0,0.0]
        self.assertFalse(valid_checkpoint(invalid))
        invalid=json.loads(json.dumps(checkpoint))
        invalid[2]["collision_velocity"]=[0.0,0.0,2.0]
        self.assertFalse(valid_checkpoint(invalid))
        update = {"type":"npc_update","epoch":epoch,"sequence":1,"profiles":profiles,"states":[state]*30,"checkpoint":checkpoint}
        await guest.send_json(update)
        packet = await until(host,"npc_roster")
        self.assertEqual(packet["profiles"],profiles)
        self.assertEqual(packet["checkpoint"],checkpoint)
        self.assertEqual((await until(guest,"npc_roster"))["states"],packet["states"])
        await host.send_json({"type":"state","state":state,"station":-1})
        await until(guest,"state")
        await host.send_json({"type":"npc_social_event","kind":"hello","id":0,"ex":0,"kg":0,"grip":0,"value":0})
        event=await until(guest,"npc_social_event")
        self.assertEqual(event["role"],"host")
        self.assertEqual(event["pos"],state[:3])
        await asyncio.sleep(0.55)
        await host.send_json({"type":"npc_social_event","kind":"collision","id":2,"ex":0,"kg":90.0,"grip":0,"value":3.9})
        collision_event=await until(guest,"npc_social_event")
        self.assertEqual(collision_event["kind"],"collision")
        self.assertEqual(collision_event["kg"],90.0)
        self.assertEqual(collision_event["value"],3.9)
        await host.send_json({"type":"npc_duel_action","action":"request","id":29,"ex":0,"kg":0,"shared":True})
        action=await until(guest,"npc_duel_action")
        self.assertEqual(action["role"],"host")
        self.assertEqual(action["id"],29)
        self.assertTrue(action["shared"])
        await guest.send_json({"type":"npc_duel_reply","recipient":"host","error":"","duel":{"phase":"npc"}})
        self.assertEqual((await until(host,"npc_duel_reply"))["duel"],{"phase":"npc"})
        await host.send_json({**update,"sequence":99}) # follower cannot publish
        await guest.send_json({**update,"sequence":1,"states":[[0,0,*state[2:]]]*30}) # stale frame
        await guest.send_json({**update,"sequence":2,"checkpoint":[]})
        self.assertEqual((await until(guest,"world_error"))["type"],"world_error")
        await guest.send_json({"type":"weather","mode":2})
        self.assertEqual((await until(host,"weather"))["mode"],2)
        self.assertEqual((await until(guest,"weather"))["mode"],2)
        self.assertEqual(self.world.npc_sequence,1)
        self.assertEqual(self.world.npc_states,[state]*30)
        await guest.send_json({"type":"leave_world"})
        packet = await until(host,"npc_roster")
        self.assertEqual(packet["owner"],"host")
        self.assertEqual(packet["profiles"],profiles)
        self.assertEqual(packet["checkpoint"],checkpoint)
        self.assertGreater(packet["epoch"],epoch)
        self.assertEqual(json.loads((self.world.data/"npc_profiles.json").read_text()),profiles)
        restored=World(self.world.data,self.world.builds)
        self.assertEqual(restored.npc_checkpoint,checkpoint)
        self.assertEqual(restored.weather,2)
        profile_path = self.world.data / "npc_profiles.json"
        world_path = self.world.data / "world_sync.json"
        profile_path.write_text("{broken", encoding="utf-8")
        recovered = World(self.world.data, self.world.builds)
        self.assertEqual(recovered.npc_checkpoint, checkpoint)
        self.assertTrue(list(self.world.data.glob("npc_profiles.corrupt-*.json")))
        profile_path.write_text(json.dumps(profiles), encoding="utf-8")
        world_path.write_text("{broken", encoding="utf-8")
        recovered = World(self.world.data, self.world.builds)
        self.assertEqual(recovered.npc_profiles, profiles)
        self.assertTrue(list(self.world.data.glob("world_sync.corrupt-*.json")))
        profile_path.write_text("{broken", encoding="utf-8")
        with self.assertRaises(ValueError):
            World(self.world.data, self.world.builds)
        await host.close()
        await guest.close()

    async def test_congested_live_owner_keeps_lease_but_stalled_owner_expires(self):
        import time
        host, welcome = await self.join("host", npc_ack=True)
        guest, _ = await self.join("guest")
        self.assertTrue(welcome["npc_ack"])
        await host.send_json({"type":"npc_join"})
        await until(host,"npc_roster")
        await until(guest,"npc_roster")
        await guest.send_json({"type":"npc_join"})
        await until(host,"npc_roster")
        await until(guest,"npc_roster")
        epoch = self.world.npc_epoch
        await host.send_json({"type":"npc_alive","epoch":epoch})
        await host.send_json({"type":"ping"})
        await until(host,"pong")
        self.world.npc_last_update = time.monotonic()-15
        await self.world.refresh_authority("guest",time.monotonic())
        self.assertEqual(self.world.npc_owner,"host")
        self.assertEqual(self.world.npc_epoch,epoch)
        self.world.npc_last_update = time.monotonic()-41
        await self.world.refresh_authority("guest",time.monotonic())
        self.assertEqual(self.world.npc_owner,"guest")
        self.assertGreater(self.world.npc_epoch,epoch)
        await host.close()
        await guest.close()

    async def test_stalled_leader_handoff(self):
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        await host.send_json({"type":"npc_join"})
        await until(host,"npc_roster")
        await until(guest,"npc_roster")
        await guest.send_json({"type":"npc_join"})
        await until(host,"npc_roster")
        await until(guest,"npc_roster")
        previous=self.world.npc_epoch
        self.world.npc_last_update-=20
        state=[1,0,2,0,0,1,0,0,1,0,0,0,0,[0]*6,2,-1,0,0,0]
        await guest.send_json({"type":"state","state":state})
        packet=await until(host,"npc_roster")
        self.assertEqual(packet["owner"],"guest")
        self.assertGreater(packet["epoch"],previous)
        self.assertEqual((await until(guest,"npc_roster"))["owner"],"guest")
        await host.close()
        await guest.close()

    async def test_large_save_and_rejected_operation(self):
        host, _ = await self.join("host")
        data=sample(45)
        data["progress_history"]=[[i+0.123456789012345 for i in range(38)] for _ in range(180)]
        self.assertGreater(len(json.dumps(data)),90000)
        await host.send_json({"type":"save","slot":0,"data":data,"op":1})
        self.assertEqual((await until(host,"saved"))["op"],1)
        await host.send_json({"type":"save","slot":0,"data":{"strength":[]},"op":2})
        error=await until(host,"save_error")
        self.assertEqual((error["op"],error["slot"]),(2,0))
        self.assertEqual(self.world.profiles("host")[0],data)
        await host.close()

    async def test_backup_recovery_preserves_league_and_delete(self):
        host, _ = await self.join("host")
        first=sample(45)
        first["fight_league"]={"rating":1016,"skills":[.123456,2.4,3.5],"rival_skills":[[.4,0,0] for _ in range(30)]}
        second=sample(49)
        second["fight_league"]={"rating":1032,"skills":[.7,2.8,4.0],"rival_skills":[[.8,0,0] for _ in range(30)]}
        for op, data in enumerate((first,second),1):
            await host.send_json({"type":"save","slot":0,"data":data,"op":op})
            await until(host,"saved")
        path=self.world.profile_path("host",0)
        # Simulate the same operation replayed after its reply was lost.
        await host.send_json({"type":"save","slot":0,"data":second,"op":2})
        await until(host,"saved")
        self.assertEqual(json.loads(path.with_suffix(".json.bak").read_text()),first)
        self.assertEqual(self.world.profiles("host")[0],second)
        path.write_text("{broken",encoding="utf-8")
        self.assertEqual(self.world.profiles("host")[0],first)
        self.assertIsNone(self.world.profiles("guest")[0])
        await host.send_json({"type":"delete","slot":0,"op":3})
        await until(host,"saved")
        self.assertIsNone(self.world.profiles("host")[0])
        self.assertFalse(path.with_suffix(".json.bak").exists())
        await host.close()

    async def test_third_station_row(self):
        from host import station_for
        for sid, (x, z, ex) in enumerate(((0,-13,0),(2.75,-13,5),(-3.7,-12.4,6)), start=6):
            state = [x,0,z,0,1,ex]
            self.assertEqual(station_for(state,sid),sid)
            self.assertEqual(station_for(state),sid)

    async def test_third_rack_sync_and_exclusivity(self):
        host, hello = await self.join("host")
        self.assertEqual(len(hello["racks"]), 3)
        guest, _ = await self.join("guest")
        state = [-3.7,0,-12.4,0,1,6,.4,.1,1,50,0,0,1,[0]*6,2,-1,0,3,0]
        await host.send_json({"type":"state","state":state,"station":8,"plates":[10,5]})
        packet = await until(guest,"state")
        self.assertEqual(packet["station"],8)
        self.assertEqual(packet["racks"],[[15],[15],[10,5]])
        await guest.send_json({"type":"state","state":state,"station":8,"plates":[15]})
        self.assertEqual((await until(guest,"station_denied"))["station"],8)
        await host.close()
        await guest.close()

    async def test_squat_station_exclusivity(self):
        from host import station_for
        for sid, z in enumerate((-7.5,-11,-14.5),start=9):
            state=[9.4,0,z,0,1,22,1,0,1,20,0,0,1,[0]*6,2,-1,0,0,0]
            self.assertIsNotNone(clean_state(state))
            self.assertEqual(station_for(state,sid),sid)
            self.assertEqual(station_for(state),sid)
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        state=[9.4,0,-11,0,1,22,1,0,1,20,0,0,1,[0]*6,2,-1,0,0,0]
        await host.send_json({"type":"state","state":state,"station":10})
        self.assertEqual((await until(guest,"state"))["station"],10)
        await guest.send_json({"type":"state","state":state,"station":10})
        self.assertEqual((await until(guest,"station_denied"))["station"],10)
        await host.close()
        await guest.close()

    async def test_exclusive_station_and_motion(self):
        host, hello = await self.join("host")
        self.assertEqual(hello["world_sync"],WORLD_SYNC)
        guest, _ = await self.join("guest")
        state = [0,0,0,0,1,0,.4,.1,1,0,0,0,1,[0]*6,2,-1,0,3,0]
        await host.send_json({"type":"state","state":state,"station":0,"motion":{"walk_phase":.3,"walk_style":4,"run_style":3,"equipment_entry_style":3,"bench_entry_style":2,"strength_ratio":1.12,"gait_direction":[0,1],"face_damage":[0.4]*8}})
        packet=await until(guest,"state")
        self.assertEqual(packet["station"],0)
        self.assertEqual(packet["motion"]["walk_phase"],.3)
        self.assertEqual(packet["motion"]["gait_direction"],[0.0,1.0])
        await asyncio.sleep(0.05)  # Match the production state rate limit (35 ms).
        await host.send_json({"type":"state","state":state,"station":0,"motion":{"collision_fall":0.7,"collision_direction":[0.6,0.8],"collision_heavy":True}})
        collision_packet=await until(guest,"state")
        self.assertEqual(collision_packet["motion"]["collision_fall"],0.7)
        self.assertEqual(collision_packet["motion"]["collision_direction"],[0.6,0.8])
        self.assertTrue(collision_packet["motion"]["collision_heavy"])
        self.assertNotIn("gait_direction",clean_motion({"gait_direction":[0,0]}))
        self.assertNotIn("gait_direction",clean_motion({"gait_direction":[2,0]}))
        self.assertEqual(clean_motion({"gait_direction":[0.6,0.8]})["gait_direction"],[0.6,0.8])
        self.assertEqual(packet["motion"]["strength_ratio"],1.12)
        self.assertNotIn("strength_ratio",clean_motion({"strength_ratio":5}))
        self.assertEqual(packet["motion"]["walk_style"],4)
        self.assertEqual(packet["motion"]["run_style"],3)
        self.assertEqual(packet["motion"]["equipment_entry_style"],3)
        self.assertEqual(packet["motion"]["bench_entry_style"],2)
        self.assertNotIn("equipment_entry_style",clean_motion({"equipment_entry_style":4}))
        self.assertNotIn("bench_entry_style",clean_motion({"bench_entry_style":-1}))
        self.assertEqual(packet["motion"]["face_damage"],[0.4]*8)
        await guest.send_json({"type":"state","state":state,"station":0})
        self.assertEqual((await until(guest,"station_denied"))["station"],0)
        await host.send_json({"type":"leave_world"})
        await until(guest,"left")
        await asyncio.sleep(.06)
        await guest.send_json({"type":"state","state":state,"station":0})
        self.assertEqual((await until(host,"state"))["station"],0)
        await host.close()
        await guest.close()

    async def test_record_board_pushes_public_records_and_body_mass(self):
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        for _ in range(2):
            await until(host,"record_board")
        await until(guest,"record_board")
        data = sample(45)
        data["growth"] = [1.0]*6
        data["economy"] = {"cash": 999999}
        data["mastery"] = [0]*22
        data["record_details"] = {"0": {"reps": 5, "quality": 0.9}}
        data["progress_history"] = [[0]*38]
        data["record_history"] = [[0,0,0,0,5]]
        await guest.send_json({"type":"save","slot":1,"data":data,"op":1})
        await until(guest,"saved")
        result = await until(host,"record_board")
        self.assertEqual(len(result["entries"]),1)
        self.assertEqual(result["entries"][0]["records"],data["records"])
        self.assertEqual(set(result["entries"][0]),{"name","records","mass","human"})
        self.assertAlmostEqual(result["entries"][0]["mass"],100.0)
        self.assertTrue(result["entries"][0]["human"])
        await host.send_json({"type":"record_board"})
        refreshed = await until(host,"record_board")
        self.assertEqual(refreshed["entries"],result["entries"])
        await host.close()
        await guest.close()

    async def test_static_and_version(self):
        response = await self.client.get("/")
        self.assertEqual(await response.text(),"game")
        old, response = await self.join("host", build="b"*40)
        self.assertEqual(response["type"],"error")
        await old.close()
        response = await self.client.get("/build/"+BUILD+"/keys.json")
        self.assertEqual(response.status,404)


if __name__ == "__main__":
    unittest.main()


class PhysiqueWireTest(unittest.TestCase):
    def test_physique_validation(self):
        profile={"tone":6,"fat":15.0,"groups":[.3]*16}
        packet=[6,15.0]+[.3]*16+[.5]*6+[.7]
        self.assertTrue(valid_physique(profile))
        self.assertTrue(valid_physique_packet(packet))
        self.assertEqual(clean_motion({"physique":packet})["physique"],packet)
        self.assertFalse(valid_physique_packet(packet[:-1]))
        self.assertFalse(valid_physique_packet([8]+packet[1:]))
        self.assertNotIn("physique",clean_motion({"physique":packet[:-1]}))
        save={"strength":[32]*6,"endurance":[32]*6,"physique":profile}
        self.assertTrue(valid_save(save))
        save["physique"]["groups"]=[.3]*15
        self.assertFalse(valid_save(save))
