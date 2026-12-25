"""Apply the G diagnostic changes only to the exact derived C asset; never overwrite source or output."""
from glbio import *
import sys
old,out=map(Path,sys.argv[1:]);assert not out.exists() and old.resolve()!=out.resolve();g=GLB(old);assert g.sha=="b3b39bc5f7cb9265827b9a72d014a35e57bb65ed363aa1c28c9e3a6bc1076755"
a=np.load(Path(__file__).parent/"G-weights.npz");k=a["indices"];g.atr("JOINTS_0")[k]=a["joints"];g.atr("WEIGHTS_0")[k]=a["weights"];g.save(out);assert hashlib.sha256(out.read_bytes()).hexdigest()=="3daced3b2a76b4889fb804b8334da7f055a411a7e65fb501ba943a34c1cda12b";print("Exact G asset restored.")
