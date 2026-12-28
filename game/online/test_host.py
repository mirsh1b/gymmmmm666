import asyncio
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import AsyncMock, Mock, patch

from aiohttp.test_utils import TestClient, TestServer
from host import encode_npc_packet, decode_npc_packet, MAX_WIRE_BYTES, SNAPSHOT_BACKLOG_BYTES, World, WORLD_SYNC, clean_plates, clean_state, clean_outfit, valid_checkpoint, valid_physique, valid_physique_packet, clean_motion, clean_public_profile, valid_save, body_mass_from_growth

from coop_test_support import BUILD, sample, until
from coop_test_saves import CoopSaveCases
from coop_test_world import CoopWorldCases


class PopulationSettingsTest(unittest.TestCase):
    def test_only_host_can_direct_current_guest_simulation(self):
        class Lease:
            npc_members={"host","guest"}
            npc_owner="guest"
            npc_epoch=9
        lease=Lease()
        request={"epoch":9,"count":11}
        self.assertEqual(World.route_population(lease,"host",request),("guest",{"type":"npc_population_request",**request}))
        for invalid in ({"count":11,"epoch":8},{"count":0,"epoch":9},{"count":31,"epoch":9},{"count":True,"epoch":9},{"count":3.5,"epoch":9}):
            self.assertIsNone(World.route_population(lease,"host",invalid))
        self.assertIsNone(World.route_population(lease,"guest",request))
        lease.npc_owner="host"
        self.assertIsNone(World.route_population(lease,"host",request))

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
        self.assertEqual(clean_plates([5]*6, 80), [5]*6)
        self.assertEqual(clean_plates([1.25]*26, 85), [1.25]*26)
        self.assertIsNone(clean_plates([1.25]*27, 87.5))
        self.assertEqual(clean_plates([50]*5+[2.5],525),[50]*5+[2.5])
        self.assertEqual(clean_plates([50]*5+[2.5],525,22),[50]*5+[2.5])
        self.assertIsNone(clean_plates([50]*6,620))
        self.assertIsNone(clean_plates([True], 22))


    def test_width_derived_weights_exhaustive(self):
        from host_protocol import PLATE_GAP_MM, PLATE_SLEEVE_MM, PLATE_VALUES, PLATE_WIDTH_MM, MAX_PLATE_TOTAL, plate_used_mm, plates_for, valid_bar_weight
        cap=PLATE_SLEEVE_MM+PLATE_GAP_MM
        reachable=[set() for _ in range(cap+1)]
        reachable[0].add(0)
        for at in range(1,cap+1):
            for v,w in zip(PLATE_VALUES,PLATE_WIDTH_MM):
                prior=at-w-PLATE_GAP_MM
                if prior>=0:reachable[at].update(n+int(v/1.25) for n in reachable[prior])
        totals=set().union(*reachable)
        self.assertEqual(20+2.5*max(totals),MAX_PLATE_TOTAL)
        self.assertEqual(len(totals),198)
        for n in range(max(totals)+1):
            kg=20+2.5*n
            self.assertEqual(valid_bar_weight(kg),n in totals)
            if n in totals:
                stack=plates_for(kg)
                self.assertEqual(clean_plates(stack,kg),stack)
                self.assertEqual(clean_plates(stack,kg,22),stack)
                self.assertLessEqual(plate_used_mm(stack),PLATE_SLEEVE_MM)


class DistrictBoundsTest(unittest.TestCase):
    def test_expanded_district_bounds(self):
        state = [0,0,0,0,0,1,0,0,1,0,0,0,0,[0]*6,0,-1,0,0,0]
        for x,z in [(-38,-32),(38,36),(23,25),(-22,34)]:
            state[0], state[2] = x,z
            self.assertEqual(clean_state(state), state)
        for x,z in [(-38.1,0),(38.1,0),(0,-32.1),(0,36.1)]:
            state[0], state[2] = x,z
            self.assertIsNone(clean_state(state))


class ApparatusContractTest(unittest.TestCase):
    def test_scott_manual_plates_do_not_change_bench_rules(self):
        for v,kg in [([],8),([15,10,5],68),([1.25,2.5],15.5),([15,15,15],98),([5]*5,58),([1.25]*9,30.5),([15]*4+[10],148)]:
            self.assertEqual(clean_plates(v,kg,23),v)
        for v,kg in [([True],10),([20],48),([15]*5,158),([1.25]*10,33),([5],20)]:
            self.assertIsNone(clean_plates(v,kg,23))
        self.assertEqual(clean_plates([10,5],50),[10,5])
        self.assertIsNone(clean_plates([5],30,25))

    def test_ez_physical_catalog(self):
        # Independent ordered-stack enumeration: do not call production to generate expectations.
        from host_protocol import valid_ez_weight,valid_ez_stack
        values=(1.25,2.5,5.,10.,15.)
        masses=set(); old_count=count=0
        def visit(stack,mm):
            nonlocal old_count,count
            kg=8+2*sum(stack);masses.add(kg);count+=1
            if len(stack)<=4 and kg<=68:old_count+=1
            self.assertEqual(clean_plates(stack,kg,23),stack)
            for v in values:
                nxt=stack+[v];used=mm+round(20+1.6*v)+(3 if stack else 0)
                if used<=228:visit(nxt,used)
                else:self.assertFalse(valid_ez_stack(nxt))
        visit([],0)
        self.assertEqual((count,old_count,len(masses)),(66561,539,52))
        self.assertEqual(max(masses),148)
        for half in range(321):
            self.assertEqual(valid_ez_weight(half/2),half/2 in masses)
        base=sample(35)
        self.assertTrue(valid_save(dict(base,scott_stack=[15,15,15,15,10])))
        self.assertTrue(valid_save(base))
        for bad in ([15]*5,[1.25]*10,[True],[2.75],None,""):
            self.assertFalse(valid_save(dict(base,scott_stack=bad)))

    def test_station_families_exact_and_distinct(self):
        from host import STATION_TYPES, STATION_CENTERS, station_for
        self.assertEqual(len(STATION_CENTERS),19)
        self.assertEqual(len(set(STATION_CENTERS)),19)
        for sid,(x,z) in enumerate(STATION_CENTERS):
            family=STATION_TYPES[sid]
            for ex in (range(24,28) if family==24 else range(28,34) if family==28 else [family]):
                state=[x,0,z,0,1,ex,.4,.1,1,20,0,0,1,[0]*6,2,-1,0,3,0]
                if ex==23:state[9]=8 # real empty EZ bar
                self.assertIsNotNone(clean_state(state))
                self.assertEqual(station_for(state,sid),sid)
                self.assertEqual(station_for(state),sid)
        self.assertIsNone(clean_state([0,0,0,0,1,34,0,0,1,0,0,0,1,[0]*6,0,-1,0,0,0]))


class CoopTest(CoopSaveCases, CoopWorldCases, unittest.IsolatedAsyncioTestCase):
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
            await self.world.broadcast({"type":"left"})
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


    async def test_current_production_history_save_and_restart(self):
        # Actual Godot #690 source: real F/Space push-ups, capture_progress
        # and SessionSave. Fixture contains two generated current rows, not
        # an arbitrarily manufactured width.
        actual = json.loads((Path(__file__).parent / "fixtures" / "current_progress_history_50.json").read_text(encoding="utf-8"))
        self.assertEqual(len(actual["progress_history"]), 2)
        self.assertTrue(all(len(row)==50 for row in actual["progress_history"]))
        self.assertGreater(actual["training"], 0)
        self.assertTrue(valid_save(actual))
        for width in (38, 39):
            older = {**actual, "progress_history": [row[:width] for row in actual["progress_history"]]}
            self.assertTrue(valid_save(older))
        for width in (0, 37, 40, 49, 51):
            invalid = {**actual, "progress_history": [[0]*width]}
            self.assertFalse(valid_save(invalid))
        for bad in (True, "1", -1, float("nan"), float("inf"), 1e9+1):
            row = actual["progress_history"][0].copy()
            row[-1] = bad
            self.assertFalse(valid_save({**actual, "progress_history": [row]}))
        self.assertFalse(valid_save({**actual, "progress_history":actual["progress_history"]*91}))
        self.assertFalse(valid_save({**actual, "record_history":[[0]*6]}))
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        older = {**actual, "progress_history": [actual["progress_history"][0][:38], actual["progress_history"][1][:39]]}
        for ws, role, slot, saved in ((host,"host",0,actual),(guest,"guest",0,actual),(guest,"guest",1,older)):
            await ws.send_json({"type":"save","slot":slot,"op":slot+1,"data":saved})
            acknowledgement = await until(ws,"saved")
            self.assertEqual(acknowledgement["revision"],1)
            self.assertEqual(self.world.profiles(role)[slot],saved)
        malformed = {**actual, "progress_history": [actual["progress_history"][0]+[0]]}
        await host.send_json({"type":"save","slot":0,"op":2,"data":malformed})
        await until(host,"save_error")
        self.assertEqual(self.world.profiles("host")[0],actual)
        await host.close(); await guest.close()
        await self.client.close()
        restored = World(self.world.data,self.world.builds)
        restored.current = BUILD
        self.world=restored
        self.client=TestClient(TestServer(restored.app()))
        await self.client.start_server()
        host, welcome = await self.join("host")
        self.assertEqual(welcome["saves"][0],actual)
        self.assertEqual(welcome["save_states"][0],{"revision":1,"deleted":False})
        guest, welcome = await self.join("guest")
        self.assertEqual(welcome["saves"][0],actual)
        self.assertEqual(welcome["saves"][1],older)
        self.assertEqual(welcome["save_states"][1],{"revision":1,"deleted":False})
        await host.close();await guest.close()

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


if __name__ == "__main__":
    unittest.main()
