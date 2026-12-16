"""Bundle an offline Three.js study with the same 35-wave table as UE."""
import json,math,random,sys
from pathlib import Path
here=Path(__file__).resolve().parent
three=Path(sys.argv[1]) if len(sys.argv)>1 else here.parent/'node_modules/three'
rng=random.Random(77);waves=[]
for i in range(35):
 length=61*.798**i if i<8 else 12*.909**(i-8)
 theta=math.radians(145+rng.uniform(-1,1)*(34 if i<8 else 63))
 waves.append([math.sin(theta),math.cos(theta),math.tau/length,.108-.006*i if i<8 else .061-.0009*(i-8)])
src=(here/'viewer.html').read_text(encoding='utf-8-sig')
bundle=(three/'build/three.cjs').read_text().replace('</script','<\\/script')
src=src.replace('/*THREE*/',bundle).replace('/*LICENSE*/',(three/'LICENSE').read_text()).replace('/*PROFILES*/',(here.parent/'profiles.json').read_text(encoding='utf-8-sig')).replace('/*WAVES*/',json.dumps(waves))
vendor=here/'vendor'
sea=(vendor/'sea.js').read_text().replace("import * as THREE from 'three';","").replace('export function createSea','function createSea')
fft=(here/'fft.js').read_text(encoding='utf-8-sig').replace('/*SEA_SOURCE*/',sea)
src=src.replace('/*FFT*/','/*'+(vendor/'ultra-water.txt').read_text()+'*/\n'+fft)
(here.parent/'index.html').write_text(src,encoding='utf-8',newline='\n')
# The dive uses the same FFT and surface materials up to camera initialization.
dive=src[:src.index('const U=water.uniforms')]
dive=dive.replace('Any Water — Three.js','Any Water — Dive').replace('LIVE OCEAN','UNDER THE SURFACE')
dive=dive.replace('new vec(.213,.102,-.972)','new vec(.27,.62,-1.)')
dive=dive.replace('<a href="Dive.html">Dive</a>','<a href="index.html">Ocean</a>')
dive=dive[:dive.index('<footer>')]+'''<footer><button id="ride">Restart</button><input id="time" type="range" aria-label="Time in seconds" value="0" min="0" max="12" step="0.01" style="flex:1;min-width:80px;accent-color:#c3eeee;pointer-events:auto"><span id="info" style="min-width:86px"></span></footer>
'''+dive[dive.index('<script>/* LICENSE'):]
dive+=(here/'dive.js').read_text(encoding='utf-8-sig')
dive+="\noceanViewer()\n}else document.querySelector('small').textContent='WebGL 2 floating point support required'\n</script></html>\n"
(here.parent/'Dive.html').write_text(dive,encoding='utf-8',newline='\n')
