"""Freeze exactly the game source from the two reviewed commits; the test-only
tools folder is excluded from the shipping export by the project's preset."""
from pathlib import Path
import hashlib,subprocess,sys
repo,side=sys.argv[1:]
lines=subprocess.check_output(['git','-C',repo,'ls-tree','-r','--full-tree','HEAD','--','game']).splitlines(keepends=True)
raw=b''.join(line for line in lines if b'\tgame/tools/club_door_review/' not in line)
values={'baseline': '8917a049208d4b1ad8d40bcd3382f7ae59d6661ccf74a9e229ae6c717f3ff40c', 'candidate': 'b0a105b02d04d525e2e96c398e1ca5495ebd4c58500624f65801d94e35a3e398'}
assert hashlib.sha256(raw).hexdigest()==values[side], 'Unexpected shipping tree; stop'
