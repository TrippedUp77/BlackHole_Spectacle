// node qa/golden.cjs path/to/EventHorizon.html
const fs=require('node:fs'), {chromium}=require('playwright'), assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const out=process.argv[3]||'tmp/web';
fs.mkdirSync(out,{recursive:true});
let browser;
const watchdog=setTimeout(async()=>{console.error('capture deadline');setTimeout(()=>process.exit(2),3000).unref(); await browser?.close();process.exit(2)},115000);
(async()=>{
 browser=await chromium.launch({executablePath:'C:/Program Files/Google/Chrome/Application/chrome.exe',headless:true,timeout:12000,
 args:['--enable-gpu','--use-angle=d3d11','--disable-software-rasterizer','--disable-background-networking','--no-first-run']});
 const page=await browser.newPage({viewport:{width:3840,height:2400}});
 const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.addInitScript(()=>{
   const next=new Map();let id=0,stamp=1000;
   window.requestAnimationFrame=cb=>(next.set(++id,cb),id);
   window.cancelAnimationFrame=i=>next.delete(i);
   window.tick=(ms)=>{
     stamp+=ms;const tasks=Array.from(next.values());next.clear();
     if(!tasks.length)throw Error('No callback');
     tasks.forEach(cb=>cb(stamp))
   };
 });
 await page.goto(pathToFileURL(process.argv[2]).href);
 let info=await page.evaluate(()=>EventHorizon.getState());console.log(info.mode,info.renderer,info.points,info.streaks);
 assert(info.mode==='webgl2' && /Intel|AMD|NVIDIA|Radeon/i.test(info.renderer)&&!/swiftshader|warp|software|basic render/i.test(info.renderer));
 let last=0;let logs={};
 for(let line of fs.readFileSync('qa/sequence.txt','utf8').trim().split(/\r?\n/)){
   let [at,name]=line.split(' ');at=Number(at);
   let data=await page.evaluate(({at,name,last})=>{
     let ms=Math.round((at-last)*1000);
     while(ms>250){tick(250);ms-=250}
     tick(ms);
     const el=document.getElementById('horizon');
     function fire(type,x,y){if(!el.dispatchEvent(new MouseEvent(type,{clientX:x,clientY:y,bubbles:true,cancelable:true})))throw Error('input consumed')}
     if(['hover','repeat'].includes(name))fire('mousemove',2050,1090);
     if(['click','double'].includes(name))for(let j=0;j<(name==='click'?1:2);j++){fire('mousedown',600,600);fire('mouseup',600,600)}
     const s=EventHorizon.getState();
     if(s.contextLost||s.mode!=='webgl2'||s.width!==3840||s.height!==2400)throw Error('Invalid GPU path');
     return [s,el.toDataURL('image/png').split(',')[1]];
   },{at,name,last});
   last=at;logs[name]=data[0];fs.writeFileSync(out+'/'+name+'.png',Buffer.from(data[1],'base64'));
   if(['orbitC','trigger','hold','rays','finish'].includes(name))console.log(name,data[0].interaction,data[0].time);
 }
 fs.writeFileSync(out+'/states.json',JSON.stringify(logs,null,2));
 assert.deepEqual(errors,[]);
})().catch(e=>{console.error(e);process.exitCode=1}).finally(async()=>{await browser?.close();clearTimeout(watchdog)})
