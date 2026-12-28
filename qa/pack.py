"""Create two independent flat Lively ZIPs from the approved local package."""
import sys,json,hashlib,zipfile,io
from pathlib import Path
source=Path(sys.argv[1]).read_bytes()
assert hashlib.sha256(source).hexdigest()=='73347acf9d085c21b179adcfc7e18d72d6572248683f4ba4650c3e21960f48a6'
dist=Path('release');dist.mkdir(exist_ok=True)
ref=zipfile.ZipFile(io.BytesIO(source))
exe=Path("target/release/EventHorizon.exe").read_bytes()
(dist/'EventHorizon.exe').write_bytes(exe)
html=ref.read('EventHorizon.html').decode()
# Only rate-limit GPU work. Still process every RAF timestamp so events
# and time integration see exactly the same elapsed seconds.
html=html.replace('  var renderedFrames = 0;','''  var renderedFrames = 0;
  var nextDraw = 0, lastStage = '', lastHold = false;''')
html=html.replace('    stopped = shouldPause;','    stopped = shouldPause; nextDraw = 0;')
html=html.replace('      var drawn = engine.render(simTime,interaction);','''      if (!fixed && mode === 'webgl2') {
        if (interaction.state === lastStage && lastHold === interaction.hold &&
            nowMs + 0.75 < nextDraw) { wake(); return; }
        nextDraw = (nextDraw > 0 && Math.abs(nowMs-nextDraw) < 8.0 ?
                    nextDraw : nowMs) + 1000/60;
        lastStage = interaction.state;
        lastHold = interaction.hold;
      }
      var drawn = engine.render(simTime,interaction);''')
# Both opaque fullscreen triangles cover their targets. Leave the startup clear alone.
a=html.index('    function render(t,f) {');b=html.index('    function resize(w, h)',a)
mid=html[a:b];assert mid.count('gl.clear(gl.COLOR_BUFFER_BIT)')==2
mid=mid.replace('      gl.clearColor(0.0, 0.0, 0.0, 1.0);\n      gl.clear(gl.COLOR_BUFFER_BIT);\n','')
assert 'gl.clear(' not in mid and 'nextDraw = (' in html
html=html[:a]+mid+html[b:]
for native in [True,False]:
 meta=json.loads(ref.read('LivelyInfo.json'))
 name='Native-DX12' if native else 'HTML-Optimized'
 meta['Title']+=' ('+('Native DX12' if native else 'HTML 60')+')'
 if native:meta.update(Type=0,FileName="EventHorizon.exe",Arguments='')
 p=dist/('EventHorizon-'+name+'-Lively.zip')
 with zipfile.ZipFile(p,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
    z.writestr('LivelyInfo.json',json.dumps(meta,indent=2))
    z.writestr(meta['FileName'],exe if native else html.encode())
    for n in ['LICENSE','thumbnail.jpg']:z.writestr(n,ref.read(n))
 with zipfile.ZipFile(p) as z:
    assert z.testzip() is None and len(z.namelist())==4
    assert z.read(meta['FileName'])==(exe if native else html.encode())
    print(p,p.stat().st_size)
    if not native:
        Path('tmp').mkdir(exist_ok=True)
        Path('tmp/optimized.html').write_bytes(z.read(meta['FileName']))
