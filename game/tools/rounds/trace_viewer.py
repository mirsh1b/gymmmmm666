"""Generate one portable offline diagnostic HTML from two observed (not authored) traces."""
from pathlib import Path
import argparse,json
def encode(path):
    t=json.loads(Path(path).read_text());words=[];frames=[]
    def word(s):
        if s not in words:words.append(s)
        return words.index(s)
    for frame in t['frames']:
        frames.append([[round(x*100),round(z*100),word(phase),word(kind),word(tag),round(yaw*100)] for x,z,phase,kind,tag,yaw in frame])
    assert len(frames)==225 and all(len(frame)==20 for frame in frames) and len(t['names'])==20
    return {'names':t['names'],'words':words,'rows':frames}
def metrics(file):
    return json.loads(next(line[10:] for line in Path(file).read_text().splitlines() if line.startswith('ROUND_OBS ')))
def render(before,after,m0,m1):
    assert before['names']==after['names']
    template=Path(__file__).with_name('trace_viewer.template.html').read_text()
    return template.replace('__DATA__',json.dumps([before,after],ensure_ascii=False,separators=(',',':')).replace('</','<\\/')).replace('__COUNTS__',json.dumps([{'stops':sum(m['face_visits'].values()),'id':len(m['face_visits']),'returns':m['completed_returns'],'place':len(m['seen_places'])} for m in (m0,m1)],separators=(',',':')))
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('before');p.add_argument('after');p.add_argument('before_log');p.add_argument('after_log');p.add_argument('output')
    a=p.parse_args()
    Path(a.output).write_text(render(encode(a.before),encode(a.after),metrics(a.before_log),metrics(a.after_log)),encoding='utf-8')
