"""Freeze exactly the game source from the two reviewed commits; the test-only
tools folder is excluded from the shipping export by the project's preset."""
from pathlib import Path
import hashlib,subprocess,sys
repo,side=sys.argv[1:]
lines=subprocess.check_output(['git','-C',repo,'ls-tree','-r','--full-tree','HEAD','--','game']).splitlines(keepends=True)
raw=b''.join(line for line in lines if b'\tgame/tools/club_door_review/' not in line)
values={'baseline': 'cc45ce4502939e1957522d4ef618cbe64dba9115550d38c689b2088354d832a2', 'candidate': '93813f1e4f0a3126059aff23f11159dfa4e8e9632d299c3c5f80f725e9e04432'}
assert hashlib.sha256(raw).hexdigest()==values[side], 'Unexpected shipping tree; stop'
