"""Cold proof with the unmodified export: record the first engine movie frames
and, independently, try to catch the anonymous native OS window BEFORE Godot's
first scene is presented. A missed OS splash stays 'not witnessed'. No capture
of the desktop, other windows, or audio in the delivered artifacts."""
import os,sys,subprocess,time,json,ctypes,hashlib,threading,shutil
from ctypes import wintypes as W
from pathlib import Path
from PIL import Image,ImageGrab,ImageStat
exe,path,wenv=Path(sys.argv[1]).resolve(),Path(sys.argv[2]).resolve(),sys.argv[3:]
path.mkdir();mov=path/'raw';mov.mkdir();colduser=path/'user-private';colduser.mkdir()
env=os.environ.copy();env['APPDATA']=str(colduser);env['LOCALAPPDATA']=str(colduser)
p=subprocess.Popen([str(exe),'--audio-driver','Dummy','--log-file',str(path/'engine.log'),'--write-movie',str(mov/'cold.png'),'--fixed-fps','30','--quit-after','12']+wenv,env=env)
u=ctypes.windll.user32;u.SetProcessDPIAware()
CALL=ctypes.WINFUNCTYPE(ctypes.c_bool,W.HWND,W.LPARAM)
u.WindowFromPoint.argtypes=[W.POINT];u.WindowFromPoint.restype=W.HWND
u.GetAncestor.argtypes=[W.HWND,W.UINT];u.GetAncestor.restype=W.HWND
def ow():
 out=[]
 @CALL
 def visit(h,l):
  pid=W.DWORD();u.GetWindowThreadProcessId(h,ctypes.byref(pid))
  if pid.value==p.pid and u.IsWindowVisible(h):out.append(h)
  return True
 u.EnumWindows(visit,0);return out
def now():return time.perf_counter()
start=now();first=[];hash0=''
while p.poll() is None and now()-start<90:
 for h in ow()[:1]:
  try:
   rec=W.RECT();u.GetClientRect(h,ctypes.byref(rec));pt=W.POINT();u.ClientToScreen(h,ctypes.byref(pt))
   wf,hf=rec.right,rec.bottom
   if wf<100 or hf<100:continue
   # This API asks Win32 to paint only this HWND (Pillow ≥11.2.1).
   # No desktop grab / monitor crop is permitted even if a GPU returns black.
   full=ImageGrab.grab(window=h);outside=W.RECT();u.GetWindowRect(h,ctypes.byref(outside))
   if full.size==(wf,hf):img=full
   else:
    x,y=pt.x-outside.left,pt.y-outside.top
    if x<0 or y<0 or x+wf>full.width or y+hf>full.height:continue
    img=full.crop((x,y,x+wf,y+hf))
   if img.size!=(wf,hf) or max(ImageStat.Stat(img.resize((48,27))).var)<4:continue
   digest=hashlib.sha256(img.resize((32,18)).tobytes()).hexdigest()
   if digest==hash0:continue
   if len(first)<3:
    img.save(path/f"os_visible_{len(first):02d}.png");first.append({'ms_from_creation':round((now()-start)*1000,1),'client_pixels':[wf,hf]});hash0=digest
  except (OSError,ValueError):pass
 time.sleep(.014 if len(first)<3 else .07)
if p.poll() is None:p.kill();raise SystemExit('Cold real executable timed out')
if p.returncode:raise SystemExit('Cold export failed: '+str(p.returncode))
frames=sorted(mov.glob('*.png'));assert len(frames)>=3,'Missing native engine frames'
for i in [0,len(frames)//2,len(frames)-1]:
 with Image.open(frames[i]) as im:
  assert max(ImageStat.Stat(im.convert('RGB').resize((48,27))).var)>2,'Blank cold frame';im.save(path/f'cold_engine_{i:03}.png')
(path/'cold.json').write_text(json.dumps({'binary':exe.name,'sha256_exe':hashlib.sha256(exe.read_bytes()).hexdigest(),'sha256_pack':hashlib.sha256(exe.with_suffix('.pck').read_bytes()).hexdigest(),'first_engine_frames':len(frames),'observed_OS_client_only':first,'hardware_or_software':'See native engine log; absence of OS frames does not prove first pre-scene image.','production':True,'network':'runner outbound firewall denied','helper':'not installed or supplied'},indent=2))
# Temporary movie output (including its unused audio stream) and private save
# directory never leave the runner; artifact whitelist is PNG/JSON/engine.log.
