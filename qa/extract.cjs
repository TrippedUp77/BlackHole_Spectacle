// Offline migration helper for the exact approved source only.
const fs = require('fs'), vm=require('vm'), crypto=require('crypto');
const html=fs.readFileSync(process.argv[2],'utf8');
if(crypto.createHash('sha256').update(html).digest('hex')!=='3e00f48a27b9d2715365973e71d7438bb2d5adec79667ad3161e7170168b003b') throw Error('Wrong reference');
const js=[...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m=>m[1]);
let w={};vm.runInNewContext(js[0]+js[1].replace('root.EventHorizonParticles = {','root.collect=[buildPointData(1,0x0e0e7b02),buildStreakData(1,0x0e0e7b02)]; root.EventHorizonParticles = {'),{window:w});
fs.mkdirSync('tmp',{recursive:true});
for (const [name,src] of Object.entries({disk:w.EHBackdrop.frag,...w.EventHorizonParticles.SHADERS}))fs.writeFileSync('tmp/'+name+'.glsl',src);
for (let [i,obj] of w.collect.entries()){
 console.log(i,obj.total,obj.data.length,obj.counts);
 fs.writeFileSync('tmp/'+i+'.bin', Buffer.from(obj.data.buffer));
}
