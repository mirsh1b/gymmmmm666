from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageChops,ImageStat
import sys
p=Path(sys.argv[1])
font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';big=ImageFont.truetype(font,29);small=ImageFont.truetype(font,18);med=ImageFont.truetype(font,24)
def assemble(mode,grid,title,file):
 w,h=375,469;head=104;tail=40
 sheet=Image.new('RGB',(3*w,head+len(grid)*(h+tail)+28),'#19232c');dr=ImageDraw.Draw(sheet);dr.text((20,13),'MAKEHUMAN  /  GODOT FORWARD+',font=small,fill='#98c3db');dr.text((20,41),title,font=big,fill='#f4f3ef')
 for r,line in enumerate(grid):
  for c,(key,label) in enumerate(line):
   original=Image.open(p/(mode+'_'+key+'.png')).convert('RGB');assert original.size==(512,640)
   image=original.resize((w,h),Image.Resampling.LANCZOS);x,y=c*w,head+r*(h+tail);sheet.paste(image,(x,y));dr.text((x+15,y+h+5),label,font=med,fill='#f1d6ac')
 dr.text((18,sheet.height-26),'Одна модель и камера. Килограммы и жир — игровые профили, не медицинское измерение.',font=small,fill='#b5c5ce');sheet.save(p/file)
kg=(50,100,130);fat=(9,14,26)
for mode in ('front','three_quarter','side','back'):
 assemble(mode,[[('kg%d_fat%d'%(k,f),'%d кг  /  %d%%'%(k,f)) for k in kg] for f in fat],'178 см  /  '+{'front':'анфас','three_quarter':'три четверти','side':'профиль','back':'спина'}[mode],mode+'_9.png')
assemble('three_quarter',[[('kg%d_fat14'%k,'%d кг  /  14%%'%k) for k in kg]],'178 см  /  три веса при одинаковом жире','01_weight.png')
assemble('three_quarter',[[('kg100_fat%d'%f,'100 кг  /  %d%%'%f) for f in fat]],'100 кг  /  одно тело при разном жире','02_fat.png')
q=lambda key:Image.open(p/('three_quarter_'+key+'.png')).convert('RGB')
for a,b in [('kg50_fat14','kg100_fat14'),('kg100_fat14','kg130_fat14'),('kg100_fat9','kg100_fat26')]:
 d=ImageChops.difference(q(a),q(b));m=ImageStat.Stat(d).mean;assert sum(m)>1.2,(a,b,m);print('Visible-difference control',a,b,m)
