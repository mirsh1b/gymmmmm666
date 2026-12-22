import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from host import World


class MeetClockTest(unittest.TestCase):
    def test_idle_world_never_skips_an_event_and_room_id_survives_reload(self):
        with tempfile.TemporaryDirectory() as folder, patch("host.time.monotonic",return_value=10) as now:
            root=Path(folder)
            w=World(root/"data",root/"builds")
            now.return_value=2000
            self.assertEqual(w.meet_time(),0)
            w.peers["host"]=object()
            now.return_value=2030
            self.assertEqual(w.meet_time(),30)
            w.save_npcs()
            restored=World(root/"data",root/"builds")
            self.assertEqual(restored.meet_key,w.meet_key)
            now.return_value=3030
            self.assertEqual(restored.meet_time(),30)

    def test_partner_entry_uses_actual_board_and_current_resident_owner(self):
        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder);w=World(root/"data",root/"builds")
            w.npc_members={"host","guest"};w.npc_owner="guest";w.npc_epoch=3
            w.states["host"]=[15.9,0,4,0,0]
            cmd={"type":"npc_meet_request","epoch":3,"id":1,"tier":0,"exercise":0,"kg":0,"station":6}
            self.assertEqual(w.route_meet("host",cmd)[0],"guest")
            self.assertIsNone(w.route_meet("guest",cmd))
            self.assertIsNone(w.route_meet("host",{**cmd,"station":5}))
            self.assertIsNone(w.route_meet("host",{**cmd,"id":2}))
            w.states["host"][0]=0
            self.assertIsNone(w.route_meet("host",cmd))
