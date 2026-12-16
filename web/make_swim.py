"""Build Swim.html from swim.html template, same bundling as make_web.py."""
import json,math,random,sys
from pathlib import Path
here=Path(__file__).resolve().parent
three=Path(sys.argv[1]) if len(sys.argv)>1 else here.parent/'node_modules/three'
rng=random.Random(77);waves=[]
for i in range(35):
 length=61*.798**i if i<8 else 12*.909**(i-8)
 theta=math.radians(145+rng.uniform(-1,1)*(34 if i<8 else 63))
 waves.append([math.sin(theta),math.cos(theta),math.tau/length,.108-.006*i if i<8 else .061-.0009*(i-8)])
src=(here/'swim.html').read_text(encoding='utf-8-sig')
bundle=(three/'build/three.cjs').read_text().replace('</script','<\\/script')
src=src.replace('/*THREE*/',bundle).replace('/*LICENSE*/',(three/'LICENSE').read_text()).replace('/*PROFILES*/',(here.parent/'profiles.json').read_text(encoding='utf-8-sig')).replace('/*WAVES*/',json.dumps(waves))
skin=(here.parent/'film/encounter/orca_skin.glsl').read_text()
src=src.replace('/*SKIN*/',skin)
(here.parent/'Swim.html').write_text(src,encoding='utf-8',newline='\n')
print('wrote Swim.html')
