import tempfile
import time
import unittest
from pathlib import Path
from host import World, ARENA_LEASE, valid_height, clean_motion, valid_save

class ArenaTest(unittest.TestCase):
    def test_height_validation(self):
        for value in (167, 178, 195):
            self.assertTrue(valid_height(value))
            self.assertEqual(clean_motion({"height_cm":value})["height_cm"],value)
            self.assertTrue(valid_save({"strength":[30]*6,"endurance":[30]*6,"height_cm":value}))
        for value in (166, 196, 170.5, None, "180", float("nan"), True):
            self.assertFalse(valid_height(value))
            self.assertNotIn("height_cm",clean_motion({"height_cm":value}))
            self.assertFalse(valid_save({"strength":[30]*6,"endurance":[30]*6,"height_cm":value}))

    def test_capacity_identity_frames_and_expiry(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            w=World(root/"data",root/"builds")
            w.npc_members.update(("host","guest"))
            w.npc_owner="host"
            now=time.monotonic()
            self.assertEqual(w.arena_claim("host","npc",[1,2],now,"ranked"),0)
            self.assertEqual(w.arena_packet()["slots"][0]["mode"],"ranked")
            first_revision = w.arena_packet()["revision"]
            self.assertGreater(first_revision,0)
            self.assertEqual(w.arena_claim("guest","player",[1],now),-1)
            self.assertEqual(w.arena_claim("guest","player",[3],now),1)
            self.assertEqual(w.arena_claim("host","player",[4],now),-1)
            s=w.arena_slots[1]
            frame=[[-1,0,51.5,0,1,[0]*30,[0]*6,0,[0]*4],[3,1,51.5,0,1,[0]*30,[0]*6,0,[0]*4]]
            data={"slot":1,"token":s["token"],"frame":frame,"event":1}
            self.assertFalse(w.arena_frame("host",data,now))
            self.assertTrue(w.arena_frame("guest",data,now))
            self.assertEqual(w.arena_packet()["slots"][1]["pulse"],1)
            impact=[0.0,0.7,51.5,0.0,0.8,0.6,1,0,0,2]
            data["impact"]=impact
            self.assertTrue(w.arena_frame("guest",data,now))
            self.assertEqual(w.arena_packet()["slots"][1]["impact"],impact)
            bad_impact=impact.copy()
            bad_impact[0]=4.0
            data["impact"]=bad_impact
            self.assertFalse(w.arena_frame("guest",data,now))
            bad_impact=impact.copy()
            bad_impact[6]=2
            data["impact"]=bad_impact
            self.assertFalse(w.arena_frame("guest",data,now))
            data["impact"]=impact
            frame[0][6]=[1.6]*6
            frame[1][6]=[1.25]*6
            self.assertTrue(w.arena_frame("guest",data,now))
            self.assertEqual(w.arena_packet()["slots"][1]["frame"][0][6],[1.6]*6)
            frame[0][6]=[1.61]*6
            self.assertFalse(w.arena_frame("guest",data,now))
            frame[0][6]=[1.6]*6
            for size in (54,63):
                frame[0][5]=[0.1]*size
                frame[1][5]=[0.2]*size
                self.assertTrue(w.arena_frame("guest",data,now))
                self.assertEqual(w.arena_packet()["slots"][1]["frame"][0][5],[0.1]*size)
            frame[0].append([0.2]*8)
            frame[1].append([0.7]*8)
            self.assertTrue(w.arena_frame("guest",data,now))
            self.assertEqual(w.arena_packet()["slots"][1]["frame"][1][9],[0.7]*8)
            frame[1][9]=[1.1]*8
            self.assertFalse(w.arena_frame("guest",data,now))
            frame[1][9]=[0.7]*8
            frame[0][5]=[0]*62
            self.assertFalse(w.arena_frame("guest",data,now))
            self.assertFalse(w.arena_release("host",1,s["token"]))
            self.assertTrue(w.arena_release("guest",1,s["token"]))
            self.assertTrue(w.arena_expire(now+ARENA_LEASE+1))
            self.assertEqual(w.arena_slots,[{},{}])
            self.assertGreater(w.arena_packet()["revision"],first_revision)

    def test_gang_and_arena_cannot_reserve_same_npc(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            w=World(root/"data",root/"builds")
            w.npc_members.update(("host","guest"))
            w.npc_owner="host"
            now=time.monotonic()
            w.npc_checkpoint=[{} for _ in range(30)]
            w.npc_checkpoint[0]["gang_state"]={"kind":"gather","ids":[7,10,11,12,21,22,23,24,25,26]}
            self.assertEqual(w.arena_claim("guest","player",[21],now),-1)
            self.assertEqual(w.arena_claim("host","npc",[7,8],now),-1)
            self.assertEqual(w.arena_claim("host","npc",[3,4],now),0)
            w.npc_checkpoint[0]["gang_state"]={"kind":"","ids":[]}
            self.assertEqual(w.arena_claim("guest","player",[21],now),1)
