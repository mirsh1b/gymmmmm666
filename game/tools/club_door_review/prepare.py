"""Only the update transport is substituted, in a NEW temp project. No change
to the Windows platform guard, actual first scene, menu or graphics sources."""
import sys,shutil
from pathlib import Path
src,dst=map(lambda x:Path(x).resolve(),sys.argv[1:]);assert not dst.exists() and src not in dst.parents
shutil.copytree(src,dst,ignore=shutil.ignore_patterns('.git','.godot','build'))
p=dst/'startup.gd';s=p.read_text(encoding='utf-8');line='const DesktopUpdate = preload("res://desktop_update.gd")';assert s.count(line)==1 and 'if Desktop.native_display() and OS.has_feature("windows") and not smoke_save:' in s
p.write_text(s.replace(line,'const DesktopUpdate = preload("res://club_entrance_witness/offline_capture.gd")'),encoding='utf-8')
h=dst/'club_entrance_witness';h.mkdir();shutil.copyfile(Path(__file__).with_name('offline_capture.gd'),h/'offline_capture.gd')
