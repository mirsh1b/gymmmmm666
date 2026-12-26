#!/usr/bin/env python3
"""Pair numeric results from the unchanged #664 and narrow UI candidate."""
import json,sys,hashlib
from pathlib import Path
base,after=map(Path,sys.argv[1:3]);A=json.loads(base.read_text());B=json.loads(after.read_text());assert A['failed_harness']==0 and B['failed_harness']==0
def stats(J):
 a=J['graphics'];w=[x for x in J['panel_bounds'] if x['tag'].startswith('walking')];r=[x for x in J['rows'] if x['stage'].startswith('walking')]
 return {'graphics':len(a),'graphics_deficits':sum(x['need_px']>x['available_px']+.5 for x in a),'graphics_not_selected':sum(not x['selected_actual'] for x in a),'graphics_outside':sum(not x['enclosed_by_frame'] for x in a),'min_value_margin_px':min(x['available_px']-x['need_px'] for x in a),'walking_panels':len(w),'walking_under11':sum('font_under11' in x['flags'] for x in r),'walking_flags':sum(bool(x['flags']) for x in r),'walking_overscreen':sum(not x['enclosed'] for x in w),'walking_overlap_count':sum(x['overlap_px2']>0 for x in w),'minimum_gap_px':min(x['tops_gap_px'] for x in w)}
key=lambda x:(x['size'],x['text_scale'],x['text'],x['type']);cols=['font_px','width_px','height_px','natural_text_px','available_text_px','label_lines','visible_lines'];a={key(x):x for x in A['rows'] if x['stage']=='mounted-ui-only'};b={key(x):x for x in B['rows'] if x['stage']=='mounted-ui-only'};assert set(a)==set(b) and len(a)==228
diff=[(k,c) for k in a for c in cols if abs(a[k][c]-b[k][c])>.03];pa=[x for x in A['panel_bounds'] if x['tag']=='mounted-ui-only'];pb=[x for x in B['panel_bounds'] if x['tag']=='mounted-ui-only'];assert not diff and pa==pb
s={'baseline':stats(A),'candidate':stats(B),'mounted_control_count':len(a),'mounted_changed_metrics':len(diff),'mounted_identical_panel_bounds':pa==pb,'mounted_preexisting_overlap':[r for r in pa if r['overlap_px2']>0]}
assert s['candidate']['graphics_deficits']==s['candidate']['graphics_not_selected']==s['candidate']['graphics_outside']==s['candidate']['walking_flags']==s['candidate']['walking_overscreen']==s['candidate']['walking_overlap_count']==0
for p,j in [(base,A),(after,B)]:
 if j.get('images'):
  assert j['os']=='Windows' and j['renderer']=='forward_plus' and j['display']!='headless' and len(j['images'])==24
  from PIL import Image
  for r in j['images']:
   f=p.parent/r['file'];assert hashlib.sha256(f.read_bytes()).hexdigest()==r['sha256']
   with Image.open(f) as im:assert list(im.size)==r['size'] and im.format=='PNG'
print(json.dumps(s,ensure_ascii=False,indent=2))
if len(sys.argv)>3:Path(sys.argv[3]).write_text(json.dumps(s,ensure_ascii=False,indent=2))
