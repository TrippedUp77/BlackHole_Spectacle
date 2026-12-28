from pathlib import Path
from PIL import Image,ImageFont,ImageDraw,ImageFilter
import numpy as np, json, csv
base=Path("tmp");web=base/'web';native=base/'native';report=Path("review");report.mkdir(exist_ok=True)
def read(key):
 a=np.asarray(Image.open(web/(key+'.png')).convert("L"))
 b=np.fromfile(native/(key+'.raw'),np.uint8).reshape(2400,3840)
 assert a.shape==b.shape and min(a.max(),b.max())>30
 return a,b
def cosine(a,b):
 a=a.astype('f');b=b.astype('f')
 return np.sum(a*b,dtype='d')/np.sqrt(np.sum(a*a,dtype='d')*np.sum(b*b,dtype='d'))
def flow(a,b):
 # Moving texture in a 350 x 146 px patch of the illuminated streak.
 def filtered(im):
  tile=Image.fromarray(im[808:1110,760:1210])
  return np.array(tile.filter(ImageFilter.GaussianBlur(2)),dtype='f')-np.array(tile.filter(ImageFilter.GaussianBlur(14)),dtype='f')
 a=filtered(a)[56:202,50:400]; b=filtered(b)
 return max((round(cosine(a,b[56+dy:202+dy,50+dx:400+dx]),5),dx,dy) for dy in range(-40,45) for dx in range(-12,13))
info=json.loads((web/'states.json').read_text())
log=list(csv.reader((native/'native.csv').read_text().splitlines()[1:]))
prev=None
with (report/'comparison.csv').open('w',newline='') as f:
 w=csv.writer(f);w.writerow(['label','seconds','phase','mean_abs_8bit','exact_percent','within_2_percent','luma_cosine','temporal_cosine','web_mean','native_mean','max_delta'])
 for key,t,stage,clock,trail,c,cloud,nova in log:
  state=info[key]
  for k,s in zip(['time','trail','collapse','cloud','nova'],[clock,trail,c,cloud,nova]):
   assert abs(float(s)-state[k])<1e-5,(key,k,s,state[k])
  a,b=read(key);d=np.abs(a.astype('i2')-b)
  temporal=''
  if prev:
   da=a.astype('i2')-prev[0];db=b.astype('i2')-prev[1]
   if key=='held':assert not da.any() and not db.any()
   else:temporal=round(cosine(da,db),6)
  row=[key,t,stage,round(d.mean(),5),round((d==0).mean()*100,4),round((d<=2).mean()*100,4),round(cosine(a,b),6),temporal,round(a.mean(),4),round(b.mean(),4),d.max()]
  w.writerow(row);print(*row)
  prev=a,b
for key in ['orbitA','orbitB','orbitC']:
 print(key,'best streak displacement (similarity, x, y)',[flow(x,y) for x,y in zip(read('idle'),read(key))])
def sheet(name,keys,w,h,box=None):
 canvas=Image.new("L",(2*w,len(keys)*(h+27)),0)
 draw=ImageDraw.Draw(canvas)
 font=ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf",15)
 for i,key in enumerate(keys):
  for j,a in enumerate(read(key)):
   im=Image.fromarray(a)
   if box:im=im.crop(box)
   y=i*(h+27);x=j*w
   draw.text((x+9,y+3),('WebGL    /    ' if not j else 'DX12    /    ')+key,font=font,fill=204)
   canvas.paste(im.resize((w,h),Image.Resampling.LANCZOS),(x,y+27))
 canvas.save(report/(name+'.png'))
sheet("impact",['implosion','hold','rays','shock','debris'],512,320)
sheet("orbit",['idle','orbitB','charge','recapture','restored'],512,320)
sheet('streak',['idle','orbitB','orbitC'],680,296,(660,795,1340,1091))
