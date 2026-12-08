import tempfile
import time
import unittest
from pathlib import Path
from host import World, ARENA_CENTERS, ARENA_LEASE
from aiohttp.test_utils import TestClient, TestServer

def player_state():
    return [0,0,0,0,0,0,0,0,1,0,0,0,0,[0]*6,0,-1,0,0,0]

def populate(w):
    w.npc_members.update(("host","guest"))
    w.npc_owner="host"
    w.npc_profiles=[{} for _ in range(30)]
    w.states={role:player_state() for role in ("host","guest")}
    w.player_last_state={role:time.monotonic() for role in ("host","guest")}

def input_packet(token,seq=1):
    return {"type":"party_input","token":token,"seq":seq,"move":[0,1],"attack":1,"guard":False,"target":0}

def frame_packet(s,slot=0,seq=1,winner=-2):
    split=s["split"]
    ids=s["participants"]
    return {"type":"arena_frame","slot":slot,"token":s["token"],"seq":seq,"winner":winner,
            "event":0,"frame":[[i,0,ARENA_CENTERS[slot],0,1,[0]*30,[0]*6,0,[0]*4] for i in ids],
            "status":[[1,split if j<split else 0,0] for j in range(len(ids))]}

class PartyTest(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        path=Path(self.temp.name)
        self.w=World(path/"data",path/"builds")
        populate(self.w)
        self.now=time.monotonic()
    def cmd(self,role,action,**kw):
        return self.w.party_command(role,{"action":action,**kw},self.now)[0]
    def group(self,mode="2v3"):
        self.assertTrue(self.cmd("host","invite"))
        self.assertFalse(self.cmd("host","accept"))
        self.assertTrue(self.cmd("guest","accept"))
        self.assertFalse(self.cmd("guest","mode",mode=mode))
        self.assertTrue(self.cmd("host","mode",mode=mode))
        self.assertTrue(self.cmd("host","ready",value=True))
        self.assertFalse(self.cmd("host","start",mode=mode,ids=[1,2,3][:3 if mode=="2v3" else 2]))
        self.assertTrue(self.cmd("guest","ready",value=True))
    def test_sizes_and_capacity(self):
        for mode,split,total in (("1v2",1,3),("2v2",2,4),("2v3",2,5),("3v3",3,6),("3v4",3,7),("4v4",4,8),("4v5",4,9),("5v5",5,10)):
            count=total-1
            self.assertTrue(self.cmd("host","start",mode=mode,ids=list(range(count))))
            s=self.w.arena_slots[0]
            self.assertEqual(s["split"],split)
            self.assertEqual(s["participants"],[-1]+list(range(count)))
            self.assertEqual(len(s["participants"]),total)
            self.assertEqual(self.w.arena_claim("guest","player",[0],self.now),-1)
            self.assertEqual(self.w.arena_claim("host","player",[20],self.now),-1)
            self.assertFalse(self.w.arena_release("guest",0,s["token"]))
            self.assertTrue(self.w.arena_release("host",0,s["token"]))
        self.group()
        self.assertFalse(self.cmd("guest","start",mode="2v3",ids=[1,2,3]))
        self.assertFalse(self.cmd("host","start",mode="2v3",ids=[1,1,2]))
        self.assertTrue(self.cmd("host","start",mode="2v3",ids=[1,2,3]))
        s=self.w.arena_slots[0]
        self.assertEqual(s["participants"],[-1,-2,1,2,3])
        self.assertEqual(s["split"],2)
        self.assertEqual(len(s["participants"]),5)
        self.assertEqual(s["members"],["host","guest"])
        self.assertEqual(self.w.arena_claim("guest","player",[20],self.now),-1)
        self.assertEqual(self.w.arena_claim("host","npc",[20,21],self.now),1)
    def test_full_five_by_five_party_capacity(self):
        self.group("5v5")
        self.assertFalse(self.cmd("guest","start",mode="5v5",ids=list(range(8))))
        self.assertFalse(self.cmd("host","mode",mode="1v2"))
        self.assertTrue(self.cmd("host","start",mode="5v5",ids=list(range(8))))
        match=self.w.arena_slots[0]
        self.assertEqual(match["split"],5)
        self.assertEqual(match["participants"],[-1,-2,*range(8)])
        self.assertEqual(len(match["participants"]),10)
        self.assertFalse(self.cmd("guest","start",mode="5v5",ids=list(range(8))))

    def test_authority_sequence_input_and_result(self):
        self.group()
        self.assertTrue(self.cmd("host","start",mode="2v3",ids=[1,2,3]))
        s=self.w.arena_slots[0]
        packet=input_packet(s["token"])
        self.assertIsNone(self.w.party_input("intruder",packet,self.now))
        self.assertIsNone(self.w.party_input("guest",{**packet,"token":"old"},self.now))
        accepted=self.w.party_input("guest",packet,self.now)
        self.assertEqual(accepted["role"],"guest")
        self.assertIsNone(self.w.party_input("guest",packet,self.now+0.05))
        self.assertIsNone(self.w.party_input("guest",{**packet,"seq":2,"move":[float("nan"),1]},self.now+0.1))
        self.assertIsNone(self.w.party_input("guest",{**packet,"seq":2,"attack":99},self.now+0.1))
        self.assertIsNone(self.w.party_input("guest",{**packet,"seq":2,"target":6},self.now+0.1))
        accepted_multi=self.w.party_input("guest",{**packet,"seq":2,"target":5},self.now+0.1)
        self.assertEqual(accepted_multi["target"],5)
        frame=frame_packet(s)
        self.assertFalse(self.w.arena_frame("guest",frame,self.now))
        self.assertTrue(self.w.arena_frame("host",frame,self.now))
        self.assertFalse(self.w.arena_frame("host",frame,self.now+0.1))
        wrong=frame_packet(s,seq=2)
        wrong["status"][0][1]=1
        self.assertFalse(self.w.arena_frame("host",wrong,self.now+0.1))
        wrong=frame_packet(s,seq=2)
        wrong["frame"][1][0]=-1
        self.assertFalse(self.w.arena_frame("host",wrong,self.now+0.1))
        self.assertTrue(self.w.arena_frame("host",frame_packet(s,seq=2,winner=0),self.now+0.1))
        self.assertFalse(self.w.arena_frame("host",frame_packet(s,seq=3,winner=1),self.now+0.2))
        self.assertIsNone(self.w.party_input("guest",{**packet,"seq":3},self.now+0.2))
        self.assertEqual(self.w.arena_packet()["slots"][0]["winner"],0)
        self.assertTrue(self.cmd("guest","cancel_bout",token=s["token"]))
        self.assertEqual(self.w.arena_slots,[{},{}])
        self.assertEqual(self.w.party["members"],["host","guest"])
        self.assertEqual(self.w.party_input_marks,{})
    def test_invite_decline_expiry_and_disconnect(self):
        self.assertTrue(self.cmd("guest","invite"))
        self.assertTrue(self.cmd("host","decline"))
        self.assertEqual(self.w.party["members"],[])
        self.assertTrue(self.cmd("guest","invite"))
        self.now+=31
        self.assertFalse(self.cmd("host","accept"))
        self.assertTrue(self.cmd("guest","leave"))
        self.group("2v2")
        self.w.states["guest"][4]=1
        self.assertFalse(self.cmd("host","start",mode="2v2",ids=[1,2]))
        self.w.states["guest"][4]=0
        self.assertTrue(self.cmd("host","start",mode="2v2",ids=[1,2]))
        s=self.w.arena_slots[0]
        self.w.npc_members.discard("guest")
        self.assertTrue(self.w.party_disconnect("guest"))
        self.assertTrue(self.w.arena_expire(self.now))
        self.assertFalse(self.w.arena_frame("host",frame_packet(s),self.now))
        self.assertEqual(self.w.party["members"],[])
        self.assertEqual(self.w.arena_slots,[{},{}])
    def test_busy_npc_and_lease(self):
        self.w.npc_checkpoint=[{"phase":"rest","station":-1} for _ in range(30)]
        self.w.npc_checkpoint[0]["gang_state"]={"kind":"gather","ids":[3]}
        self.assertFalse(self.cmd("host","start",mode="1v2",ids=[3,4]))
        self.w.npc_checkpoint[4]["phase"]="train"
        self.assertFalse(self.cmd("host","start",mode="1v2",ids=[4,5]))
        self.assertTrue(self.cmd("host","start",mode="1v2",ids=[5,6]))
        self.assertTrue(self.w.arena_expire(self.now+ARENA_LEASE+1))
        self.assertEqual(self.w.arena_slots,[{},{}])

async def receive(ws,kind,predicate=lambda x: True):
    for _ in range(40):
        item=await ws.receive_json(timeout=4)
        if item.get("type")==kind and predicate(item):
            return item
    raise AssertionError("Missing "+kind)

class PartySocketTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.temp=tempfile.TemporaryDirectory()
        path=Path(self.temp.name)
        self.w=World(path/"data",path/"builds")
        self.w.current="a"*40
        self.client=TestClient(TestServer(self.w.app()))
        await self.client.start_server()
    async def asyncTearDown(self):
        await self.client.close()
        self.temp.cleanup()
    async def join(self,role):
        ws=await self.client.ws_connect("/ws")
        await ws.send_json({"type":"hello","protocol":1,"key":self.w.keys[role],"build":self.w.current})
        welcome=await receive(ws,"welcome")
        self.assertTrue(welcome["party_supported"])
        return ws
    async def command(self,ws,action,predicate=lambda x: True,**kw):
        await ws.send_json({"type":"party_command","action":action,**kw})
        return await receive(ws,"party_state",predicate)
    async def test_real_two_socket_match(self):
        host=await self.join("host")
        guest=await self.join("guest")
        populate(self.w)
        await self.command(host,"invite",lambda x:x["invite"]=="guest")
        await receive(guest,"party_state",lambda x:x["invite"]=="guest")
        await self.command(guest,"accept",lambda x:len(x["members"])==2)
        await self.command(host,"mode",lambda x:x["mode"]=="5v5",mode="5v5")
        await self.command(host,"ready",lambda x:"host" in x["ready"],value=True)
        await self.command(guest,"ready",lambda x:len(x["ready"])==2,value=True)
        await self.command(host,"start",lambda x:not x["ready"],mode="5v5",ids=list(range(1,9)))
        state=await receive(guest,"arena_state",lambda x:bool(x["slots"][0]))
        s=state["slots"][0]
        self.assertEqual(s["participants"],[-1,-2,*range(1,9)])
        self.assertEqual(s["split"],5)
        self.assertEqual(len(s["participants"]),10)
        await guest.send_json(input_packet(s["token"]))
        relayed=await receive(host,"party_input")
        self.assertEqual(relayed["role"],"guest")
        await host.send_json(frame_packet(s))
        latest=await receive(guest,"arena_state",lambda x:bool(x["slots"][0].get("frame")))
        self.assertEqual(len(latest["slots"][0]["frame"]),10)
        self.assertEqual(latest["slots"][0]["frame"][1][0],-2)
        self.assertEqual(latest["slots"][0]["status"][1][1],5)
        await guest.close()
        await receive(host,"arena_state",lambda x:not x["slots"][0])
        self.assertEqual(self.w.arena_slots,[{},{}])
        await host.close()

if __name__=="__main__":
    unittest.main()
