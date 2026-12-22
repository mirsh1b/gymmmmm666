import tempfile
import unittest
from pathlib import Path
from aiohttp.test_utils import TestClient, TestServer
from host import World
from test_host import until, BUILD

class ConversationTest(unittest.IsolatedAsyncioTestCase):
    async def test_authority_routing(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            w=World(root/"data",root/"builds")
            w.current=BUILD
            async with TestClient(TestServer(w.app())) as client:
                host=await client.ws_connect("/ws")
                guest=await client.ws_connect("/ws")
                for role,ws in (("host",host),("guest",guest)):
                    await ws.send_json({"type":"hello","protocol":1,"key":w.keys[role],"build":BUILD})
                    await until(ws,"welcome")
                await host.send_json({"type":"npc_join"})
                await until(host,"npc_roster")
                await guest.send_json({"type":"npc_join"})
                await until(guest,"npc_roster")
                state=[0,0,7,0,0,1,0,0,1,0,0,0,0,[0]*6,0,-1,0,0,0]
                await guest.send_json({"type":"state","state":state})
                await until(host,"state")
                await guest.send_json({"type":"npc_talk_action","action":"begin","id":3,"pos":[99,99,99]})
                packet=await until(host,"npc_talk_action")
                self.assertEqual(packet["pos"],state[:3])
                self.assertEqual(packet["role"],"guest")
                self.assertEqual(packet["id"],3)
                await host.send_json({"type":"npc_talk_reply","recipient":"guest","id":3,"error":"Занят"})
                reply=await until(guest,"npc_talk_reply")
                self.assertEqual(reply["error"],"Занят")
                await guest.send_json({"type":"npc_talk_action","action":"line","id":3,"line":"legacy text"})
                await guest.send_json({"type":"npc_talk_action","action":"end","id":3})
                self.assertEqual((await until(host,"npc_talk_action"))["action"],"end")
                await host.close()
                await guest.close()
