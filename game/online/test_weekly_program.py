"""Private weekly program: exact prescriptions, progress prefix and storage."""
from copy import deepcopy
from pathlib import Path
import tempfile
import unittest

from host_protocol import (WEEKLY_KEY, clean_public_profile, valid_save,
    valid_weekly_program, weekly_load, weekly_recommend, weekly_row,
    weekly_template)
from host_storage import atomic_json, read_profile, write_profile


def career(program=None):
    value={"nickname":"Спортсмен","strength":[32]*6,"endurance":[32]*6,"records":{"1:0":4},"economy":{"balance":200}}
    if program is not None:value[WEEKLY_KEY]=program
    return value


def state(days=None,selected="balanced"):
    days=weekly_template(selected) if days is None else days
    return dict(version=1,selected=selected,cycle=1,session=0,phase="active",days=days,
                marks=[[[] for _ in day] for day in days],previous={})


def full(v):
    v=deepcopy(v)
    v.update(session=2,phase="complete",marks=[[[r["target"]]*int(r["sets"]) for r in d] for d in v["days"]])
    return v


class WeeklyProgramTest(unittest.TestCase):
    def test_exact_loads_and_presets(self):
        for name in ("balanced","gym","street"):
            value=state(selected=name)
            self.assertTrue(valid_weekly_program(value))
            self.assertTrue(valid_weekly_program(full(value)))
        for ex,kg in [(0,2.5),(1,50),(6,525),(22,20),(23,123),(23,128),(24,36),(29,60),(33,0)]:
            self.assertTrue(weekly_load(ex,kg),(ex,kg))
        for ex,kg in [(0,2.500001),(1,52.5),(6,497.5),(22,18),(23,125.5),(23,10.500001),(24,34),(29,0),(33,2.5),(7,True),(1,float("nan"))]:
            self.assertFalse(weekly_load(ex,kg),(ex,kg))
        rows=[[weekly_row(23,123,8,1)],[weekly_row(9,0,120,1)],[weekly_row(7,0,1,1)]]
        adv=weekly_recommend(rows)
        self.assertEqual((adv[0][0]["kg"],adv[0][0]["target"]),(128,6))
        self.assertEqual(adv[1][0]["target"],120)
        self.assertEqual(adv[2][0]["target"],1)

    def test_strict_prefix_and_cycle(self):
        good=state()
        for field,bad in [("version",True),("selected",[]),("cycle",10**999),("session",1),("phase","complete"),("days",None),("marks",[[],[],[]]),("previous",{"fake":1})]:
            v=deepcopy(good);v[field]=bad
            self.assertFalse(valid_weekly_program(v),field)
        for key,bad in [("ex",34),("kg",1.25),("target",5),("grip",1),("sets",0)]:
            v=deepcopy(good);v["days"][0][0][key]=bad
            self.assertFalse(valid_weekly_program(v),key)
        v=deepcopy(good);v["marks"][0][1].append(3)
        self.assertFalse(valid_weekly_program(v))
        v=deepcopy(good);v["marks"][1][0].append(5)
        self.assertFalse(valid_weekly_program(v))
        v=deepcopy(good);v["marks"][0][0].append(True)
        self.assertFalse(valid_weekly_program(v))
        v=deepcopy(good);v["marks"][0][0].append(7.5)
        self.assertFalse(valid_weekly_program(v))
        v["marks"][0][0]=[8]
        self.assertTrue(valid_weekly_program(v))
        before=full(good);v=state(weekly_recommend(before["days"]));v.update(cycle=2,previous={k:before[k] for k in ("cycle","days","marks")})
        self.assertTrue(valid_weekly_program(v))
        v["days"][0][0]["target"]+=4
        self.assertFalse(valid_weekly_program(v))
        custom=state([[weekly_row(7,0,1,1)],[weekly_row(1,0,1,1)],[weekly_row(9,0,2,1)]],"custom")
        custom["marks"][0][0]=[2];custom["phase"]="between"
        self.assertFalse(valid_weekly_program(custom))
        custom["marks"][0][0]=[1]
        self.assertTrue(valid_weekly_program(custom))
        custom["days"][1].append(dict(custom["days"][1][0]));custom["marks"][1].append([])
        self.assertFalse(valid_weekly_program(custom))

    def test_private_storage_and_corruption(self):
        profile=career(state())
        base=career()
        self.assertTrue(valid_save(profile))
        self.assertTrue(valid_save(base))
        public=clean_public_profile({"nickname":"Спортсмен","height_cm":178,"role":"Игрок","style":0,"strength":[32]*6,
          "endurance":[32]*6,"growth":[0]*6,"fatigue":[0.]*6,"grip":60,"grip_endurance":32,"grip_fatigue":0,
          "power":35,"power_fatigue":0,"deaths":0,"mastery":[0]*34,WEEKLY_KEY:state()})
        self.assertIsNotNone(public)
        self.assertNotIn(WEEKLY_KEY,public)
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/"profile.json"
            write_profile(p,profile)
            self.assertEqual(read_profile(p),profile)
            bad=deepcopy(profile);bad[WEEKLY_KEY]["phase"]="complete"
            self.assertFalse(valid_save(bad))
            before=p.read_bytes()
            with self.assertRaises(ValueError):write_profile(p,bad)
            self.assertEqual(p.read_bytes(),before)
            atomic_json(p,bad)
            bad_bytes=p.read_bytes()
            self.assertEqual(read_profile(p),base)
            self.assertEqual(p.read_bytes(),bad_bytes)
            write_profile(p,base)
            self.assertEqual(read_profile(p),base)
            self.assertNotIn(WEEKLY_KEY,read_profile(p.with_suffix(".json.bak")))
            atomic_json(p,{"strength":[]})
            self.assertEqual(read_profile(p),base)
            atomic_json(p.with_suffix(".json.bak"),{"strength":[]})
            with self.assertRaises(ValueError):read_profile(p)


if __name__=="__main__":unittest.main()
