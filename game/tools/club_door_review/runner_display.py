"""Use an already advertised Win32 mode on this disposable CI display only.
Do not install a driver, change the registry or synthesize a captured image."""
import ctypes as C, os,sys
from ctypes import wintypes as W
assert os.environ.get('GITHUB_ACTIONS')=='true' and os.environ.get('RUNNER_OS')=='Windows'
u=C.WinDLL('user32',use_last_error=True)
class Mode(C.Structure):
    _fields_=[('dmDeviceName',W.WCHAR*32),('dmSpecVersion',W.WORD),('dmDriverVersion',W.WORD),('dmSize',W.WORD),('dmDriverExtra',W.WORD),('dmFields',W.DWORD),
              ('dmPosition',W.POINT),('dmDisplayOrientation',W.DWORD),('dmDisplayFixedOutput',W.DWORD),
              ('dmColor',C.c_short),('dmDuplex',C.c_short),('dmYResolution',C.c_short),('dmTTOption',C.c_short),('dmCollate',C.c_short),('dmFormName',W.WCHAR*32),('dmLogPixels',W.WORD),
              ('dmBitsPerPel',W.DWORD),('dmPelsWidth',W.DWORD),('dmPelsHeight',W.DWORD),('dmDisplayFlags',W.DWORD),('dmDisplayFrequency',W.DWORD),
              ('dmICMMethod',W.DWORD),('dmICMIntent',W.DWORD),('dmMediaType',W.DWORD),('dmDitherType',W.DWORD),('dmReserved1',W.DWORD),('dmReserved2',W.DWORD),('dmPanningWidth',W.DWORD),('dmPanningHeight',W.DWORD)]
assert C.sizeof(Mode)==220
u.EnumDisplaySettingsW.argtypes=[W.LPCWSTR,W.DWORD,C.POINTER(Mode)]
u.ChangeDisplaySettingsW.argtypes=[C.POINTER(Mode),W.DWORD]
def mode(i):
    m=Mode();m.dmSize=C.sizeof(m)
    return m if u.EnumDisplaySettingsW(None,i,C.byref(m)) else None
def dims(m):return None if m is None else (m.dmPelsWidth,m.dmPelsHeight,m.dmBitsPerPel)
u.SetProcessDPIAware()
print('CLUB_MONITOR current',dims(mode(-1)),flush=True)
if sys.argv[1]=='restore':
    print('CLUB_MONITOR restore',u.ChangeDisplaySettingsW(None,0),flush=True);sys.exit()
modes=[];i=0
while (m:=mode(i)) is not None:
    modes.append(m);i+=1
print('CLUB_MONITOR advertised',sorted(set(dims(m) for m in modes)),flush=True)
for target in sorted([m for m in modes if m.dmPelsWidth>=1920 and m.dmPelsHeight>=1080 and m.dmBitsPerPel>=24],key=lambda m:(m.dmPelsWidth*m.dmPelsHeight, abs(m.dmDisplayFrequency-60))):
    if u.ChangeDisplaySettingsW(C.byref(target),2)!=0:continue # CDS_TEST
    result=u.ChangeDisplaySettingsW(C.byref(target),0)
    print('CLUB_MONITOR apply',dims(target),result,'actual',dims(mode(-1)),flush=True)
    if result==0:break
else:
    print('CLUB_MONITOR no usable Full-HD mode; exact-size witnesses still required',flush=True)
