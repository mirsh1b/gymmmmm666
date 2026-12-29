"""Persistent co-op profiles and operation ordering."""
import asyncio
import json
import os
from pathlib import Path
from host import World, valid_save, clean_motion, body_mass_from_growth
from coop_test_support import (
    sample, until,
)


class CoopSaveCases:
    async def test_real_nutrition_mirror_roundtrip(self):
        fixture = os.getenv("DVOR_NUTRITION_SLOT")
        if not fixture:
            self.skipTest("exact Godot nutrition fixture not supplied by witness")
        actual = json.loads(Path(fixture).read_text(encoding="utf-8"))
        slot = actual["slot"]
        self.assertTrue(valid_save(slot))
        self.assertEqual(len(clean_motion(actual["motion"])["physique"]), 25)
        self.assertAlmostEqual(body_mass_from_growth(slot["growth"]), actual["mass"], places=2)
        host, _ = await self.join("host", session="8"*32)
        guest, _ = await self.join("guest")
        for _ in range(2):
            await until(host,"record_board")
        await until(guest,"record_board")
        await host.send_json({"type":"save","slot":0,"op":1,"data":slot})
        await until(host,"saved")
        board=await until(guest,"record_board")
        self.assertAlmostEqual(board["entries"][0]["mass"], actual["mass"], places=2)
        self.assertEqual(set(board["entries"][0]),{"name","records","mass","human"})
        self.assertEqual(self.world.profiles("host")[0],slot)
        self.assertEqual(World(self.world.data,self.world.builds).profiles("host")[0],slot)
        self.assertIsNone(self.world.profiles("guest")[0])
        await host.close()
        await guest.close()

    async def test_height_composition_projection_roundtrip(self):
        # The optional compatibility projection is private career data. Same-build
        # storage preserves it; public body mass and stature still use old channels.
        host, _ = await self.join("host", session="7"*32)
        guest, _ = await self.join("guest")
        for _ in range(2):
            await until(host,"record_board")
        await until(guest,"record_board")
        initial = sample(70)
        initial.update({"height_cm":191,"growth":[1.0]*6,"physique":{"tone":3,"fat":17.0,"groups":[1.0]*16},"economy":{"balance":664,"stock":{"drink":2,"meal":1},"owned":{"1:1":True}},"_coop_revision":1})
        await host.send_json({"type":"save","slot":0,"op":1,"data":initial})
        self.assertEqual((await until(host,"saved"))["revision"],1)
        self.assertEqual((await until(guest,"record_board"))["entries"][0]["mass"],100.0)
        updated = json.loads(json.dumps(initial))
        updated["height_cm"] = 192
        updated["economy"]["balance"] = 164
        updated["_coop_revision"] = 2
        updated["composition_v1"] = {"version":1,"mode":"legacy_projection","frame_cm":191,"lean_kg":83.0,"fat_kg":17.0,"frame_kg":37.0197305607015,"paid_regions":[0.0]*8}
        await host.send_json({"type":"save","slot":0,"op":2,"data":updated})
        self.assertEqual((await until(host,"saved"))["revision"],2)
        board = await until(guest,"record_board")
        self.assertEqual(board["entries"][0]["mass"],100.0)
        self.assertEqual(set(board["entries"][0]),{"name","records","mass","human"})
        self.assertEqual(self.world.profiles("host")[0],updated)
        restored=World(self.world.data,self.world.builds)
        self.assertEqual(restored.profiles("host")[0],updated)
        self.assertIsNone(restored.profiles("guest")[0])
        await host.close()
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
