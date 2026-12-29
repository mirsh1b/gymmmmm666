"""World authority, equipment, weather and lease integration cases."""
import asyncio
import json
from host import World, WORLD_SYNC, clean_state, valid_checkpoint, clean_motion
from coop_test_support import (
    until,
)


class CoopWorldCases:
    async def test_live_ez_sleeve_state_and_rejoin(self):
        from host import STATION_CENTERS
        host,_=await self.join("host")
        guest,_=await self.join("guest")
        x,z=STATION_CENTERS[16]
        state=[x,0,z,0,1,23,.4,.1,1,0,0,0,1,[0]*6,2,-1,0,0,0]
        for stack in ([1.25]*9,[15.,15.,15.,15.,10.]):
            state[9]=8+2*sum(stack)
            await host.send_json({"type":"state","state":state,"station":16,"plates":stack})
            arrived=await until(guest,"state")
            self.assertEqual((arrived["station"],arrived["state"][9],arrived["plates"]),(16,state[9],stack))
            await asyncio.sleep(.06)
        await guest.close()
        guest,welcome=await self.join("guest")
        self.assertEqual(welcome["player_plates"]["host"],stack)
        await guest.close();await host.close()

    async def test_heartbeat_releases_idle_world_leases(self):
        import time
        from host import PLAYER_LEASE_SECONDS
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        self.world.npc_members.update(("host","guest"))
        self.world.npc_owner = "host"
        now = time.monotonic()
        self.world.player_last_state["host"] = now - PLAYER_LEASE_SECONDS - 1
        self.world.player_stations["host"] = 0
        await guest.send_json({"type":"ping"})
        await until(guest,"pong")
        left = await until(guest,"left")
        self.assertEqual(left["role"],"host")
        self.assertGreater(left["revision"],0)
        self.assertNotIn("host",self.world.player_stations)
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
        for value,ident in ((epoch-1,2),(epoch,3)):
            await guest.send_json({"type":"npc_talk_action","action":"keep","id":ident,"epoch":value,"line":"retired free text"})
        packet = await until(host,"npc_talk_action")
        self.assertEqual(packet["id"],3)  # A relabelled stale keep-alive would target 2.
        self.assertNotIn("line",packet)   # The live invitation never forwards arbitrary dialogue.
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
        # Use the server sample, not the machine's scheduling latency, to check
        # the simulated hour (60 real seconds per in-game hour).
        anchor = self.world.weather_clock_anchor
        def expected_hour(sample, advanced=0.0):
            return (23.0 + (sample - anchor + advanced) / 60.0) % 24.0
        self.assertAlmostEqual(auto["hour"], expected_hour(auto["sample"]))
        self.world.weather_clock_anchor -= 120.0
        await host.send_json({"type":"ping","echo_ms":123})
        pong = await until(host, "pong")
        self.assertEqual(pong["echo_ms"],123)
        self.assertEqual(pong["weather_state"]["revision"],auto["revision"])
        self.assertAlmostEqual(pong["weather_state"]["hour"], expected_hour(pong["weather_state"]["sample"], 120.0))
        await guest.close()
        guest, welcome = await self.join("guest")
        self.assertEqual(welcome["weather_state"]["mode"],2)
        self.assertAlmostEqual(welcome["weather_state"]["hour"], expected_hour(welcome["weather_state"]["sample"], 120.0))
        self.world.save_npcs()
        restored = World(self.world.data,self.world.builds)
        self.assertEqual(restored.weather,2)
        self.assertEqual(restored.weather_time_mode,0)
        persisted = json.loads((self.world.data / "world_sync.json").read_text(encoding="utf-8"))
        self.assertAlmostEqual(restored.weather_hour(restored.weather_clock_anchor), persisted["weather_hour"])
        self.assertGreaterEqual(persisted["weather_hour"], welcome["weather_state"]["hour"])
        await host.close()
        await guest.close()

    async def test_automatic_weather_front_and_surface_water_on_both_clients(self):
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        for peer in (host, guest):
            await peer.send_json({"type":"npc_join"})
            await until(peer, "npc_roster")
        await host.send_json({"type":"weather","mode":7,"time_mode":4})
        front = await until(host, "weather")
        self.assertEqual(front, await until(guest, "weather"))
        self.assertEqual(front["mode"], 7)
        self.world.climate_anchor -= 240.  # 40 s into the deterministic rain front.
        await guest.send_json({"type":"ping"})
        rain = (await until(guest, "pong"))["weather_state"]
        self.assertGreater(rain["wetness"], .7)
        self.assertEqual(rain["hour"], 23.)
        await guest.send_json({"type":"weather","mode":6})
        wind = await until(host, "weather")
        self.assertEqual(wind, await until(guest, "weather"))
        self.assertAlmostEqual(wind["wetness"], rain["wetness"], delta=.04)
        self.world.climate_anchor -= 24.
        snapshot = self.world.weather_state()
        self.assertLess(snapshot["wetness"], wind["wetness"])
        self.assertGreater(snapshot["wetness"], .3)
        self.world.save_npcs()
        restored = World(self.world.data, self.world.builds)
        self.assertEqual(restored.weather, 6)
        self.assertAlmostEqual(restored.water_anchor, snapshot["wetness"], delta=.02)
        self.assertAlmostEqual(restored.climate_age_anchor, snapshot["climate_age"], delta=.25)
        await guest.close()
        guest, welcome = await self.join("guest")
        water = welcome["weather_state"]
        self.assertEqual(water["mode"], 6)
        self.assertAlmostEqual(water["wetness"], snapshot["wetness"], delta=.02)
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
        profiles[0]["face_damage"]=[0.4]*8
        checkpoint[3].update({"phase":"social","station":-1,"social_kind":"stretch","social_target":-1})
        checkpoint[2].update({"phase":"social","station":-1,"social_kind":"watch","collision_fall":0.45,"collision_direction":[0.0,0.0,-1.0],"collision_heavy":True,"collision_cooldown":1.2})
        checkpoint[0]["district_event"]={"serial":4,"kind":"record","stage":"sets","left":240.0,"ids":[0,1,2,3],"scores":[1,-1,-1,-1],"line":"Серия подходов"}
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

    async def test_third_station_row(self):
        from host import station_for
        for sid, (x, z, ex) in enumerate(((7.5,0,0),(11,0,5),(-3.7,-12.4,6)), start=6):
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

    async def test_physical_full_bar_stacks(self):
        from coop_test_support import sample
        from host_protocol import valid_bar_weight
        host, _ = await self.join("host")
        guest, _ = await self.join("guest")
        thin=[1.25]*26
        heavy=[50]*5+[2.5]
        state=[-3.7,0,-12.4,0,1,6,.4,.1,1,85,0,0,1,[0]*6,2,-1,0,3,0]
        await host.send_json({"type":"state","state":state,"station":8,"plates":thin})
        packet=await until(guest,"state")
        self.assertEqual(packet["plates"],thin)
        self.assertEqual(packet["racks"][2],thin)
        await asyncio.sleep(.06)
        state[0],state[2],state[5],state[9]=9.4,-11,22,525
        await host.send_json({"type":"state","state":state,"station":10,"plates":heavy})
        packet=await until(guest,"state")
        self.assertEqual(packet["state"][9],525)
        self.assertEqual(packet["plates"],heavy)
        self.assertEqual(packet["station"],10)
        await host.send_json({"type":"save","slot":0,"data":{**sample(44),"bench_weight":85,"bench_plates":thin,"squat_weight":525,"squat_plates":heavy},"op":1})
        await until(host,"saved")
        stored=self.world.profiles("host")[0]
        self.assertEqual(stored["bench_plates"],thin)
        self.assertEqual(stored["squat_plates"],heavy)
        self.assertEqual(stored["squat_weight"],525)
        self.assertFalse(valid_bar_weight(497.5))
        self.world.save_npcs()
        restored=World(self.world.data,self.world.builds)
        self.assertEqual(restored.rack_stacks[2],thin)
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
