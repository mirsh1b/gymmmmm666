import unittest
from host_contest import ContestReferee, contest_location


class ContestTests(unittest.TestCase):
    def pose(self, ex, height, count=0, hold=0.0):
        return [0,0,0,0,1,ex,height,0,1,0,0,0,1,[0]*6,0,-1,0,count,hold]

    def test_completed_cycles_preserve_clean_counter(self):
        ref = ContestReferee({"ex":0,"station":0}, 4, 10.0)
        for i, h in enumerate((0,.3,.85,.98,.47,.16,0,.4,.9,.45,.12,0)):
            ref.observe(self.pose(0,h,1 if i>=6 else 0),0,10.0+i*.1)
        self.assertEqual(ref.certify(0,0,0,1,0,12),(1,0.))

    def test_dip_starts_at_lockout(self):
        ref = ContestReferee({"ex":5,"station":1}, 4, 10.0)
        for i,h in enumerate((1,.6,.1,.4,.86,1)):
            ref.observe(self.pose(5,h,int(i==5)),1,10.0+i*.15)
        self.assertEqual(ref.certify(5,0,0,1,0,12),(1,0.))

    def test_contiguous_hold_and_mat(self):
        d={"ex":1,"mode":100,"station":-1,"mat":[0.,0.,5.2]}
        self.assertTrue(contest_location(d,-1,[0,0,5.1]))
        ref=ContestReferee(d,4,0)
        for i in range(25):
            p=self.pose(1,1,hold=i*.1);p[2]=5.2
            ref.observe(p,-1,i*.1)
        self.assertEqual(ref.certify(1,0,0,0,2.4,2.5),(0,2.4))


if __name__=="__main__":
    unittest.main()

class ContestWireTest(unittest.IsolatedAsyncioTestCase):
    async def test_real_guest_submits_one_refereed_dip_to_owner(self):
        import asyncio
        import tempfile
        import time
        from pathlib import Path
        from aiohttp.test_utils import TestClient, TestServer
        from host import World
        from coop_test_support import BUILD, until

        with tempfile.TemporaryDirectory() as folder:
            root=Path(folder)
            w=World(root/"data",root/"builds",BUILD)
            async with TestClient(TestServer(w.app())) as client:
                clients={}
                for role in ("host","guest"):
                    sock=await client.ws_connect("/ws")
                    await sock.send_json({"type":"hello","protocol":1,"key":w.keys[role],"build":BUILD})
                    self.assertEqual((await sock.receive_json(timeout=4))["type"],"welcome")
                    clients[role]=sock
                h,g=clients["host"],clients["guest"]
                # A fixture begins at a legal handoff: the owner has finished
                # its NPC turn and reserved the same parallel bars for guest.
                w.npc_members={"host","guest"};w.npc_owner="host"
                w.npc_last_update=time.monotonic()
                w.npc_checkpoint=[{} for _ in range(30)]
                w.npc_checkpoint[0]["duel_state"]={"station":1,"id":2,"phase":"ready","ex":5,"kg":0,"role":"guest"}
                factory=ContestTests()
                standing=factory.pose(5,1.);standing[0]=2.75;standing[4]=0
                await g.send_json({"type":"state","state":standing,"station":-1})
                await asyncio.sleep(.075)
                await g.send_json({"type":"npc_duel_action","action":"begin","station":1})
                self.assertEqual((await until(h,"npc_duel_action"))["action"],"begin")
                for i,height in enumerate((1.,.55,.14,.05,.38,.76,.98,1.)):
                    state=factory.pose(5,height,int(i>=6));state[0]=2.75
                    await g.send_json({"type":"state","state":state,"station":1})
                    await asyncio.sleep(.085)
                await g.send_json({"type":"npc_duel_action","action":"submit","ex":5,"grip":0,"kg":0,"reps":1,"hold":0})
                packet=await until(h,"npc_duel_action")
                self.assertEqual((packet["role"],packet["action"],packet["reps"]),("guest","submit",1))
                await g.close();await h.close()
