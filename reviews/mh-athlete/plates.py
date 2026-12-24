from pathlib import Path
from PIL import Image,ImageDraw,ImageFont,ImageChops,ImageStat
from math import ceil
import json,sys
p=Path(sys.argv[1]);font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';big=ImageFont.truetype(font,30);small=ImageFont.truetype(font,18);med=ImageFont.truetype(font,22)
def o(place,view,k=100,f=12,clip='AthleteIdle',t=.4):return p/f'{place}_{view}_{clip}_{k}_{f}_{t:.1f}.png'
def sheet(n,title,items,foot,cols=3):
 w,h=380,452;gap=10;rows=ceil(len(items)/cols);im=Image.new('RGB',(cols*w+gap*(cols+1),110+rows*(h+42)+30),'#18232b');d=ImageDraw.Draw(im);d.text((16,12),'ДВОР  /  MAKEHUMAN · V2  /  GODOT FORWARD+',font=small,fill='#a2d1bd');d.text((16,46),title,font=big,fill='#f4efe6')
 for j,(file,cap) in enumerate(items):
  c,r=j%cols,j//cols;a=Image.open(file).convert('RGB');assert a.size==(640,760);a=a.resize((w,h),Image.Resampling.LANCZOS);x=gap+(w+gap)*c;y=99+(h+42)*r;im.paste(a,(x,y));d.text((x+4,y+h+6),cap,font=med,fill='#f2cc98')
 d.text((16,im.height-29),foot,font=small,fill='#c0cbc7');im.save(p/n)
foot='Оригинальная топология MakeHuman. Масса и жир — параметры игровой модели; рост тела 178 см.'
for place,name in [('studio','Студия'),('yard','Двор DVOR')]:
 sheet(place+'_weights.png',name+'  /  три веса при 12% жира',[(o(place,'three_quarter',k),f'{k} кг · 12% · 35°') for k in (50,100,130)],foot)
 sheet(place+'_details.png',name+'  /  лицо, грудь и ноги',[(o(place,'face'),'100 кг · лицо'),(o(place,'chest',130),'130 кг · грудь и руки'),(o(place,'legs',130),'130 кг · ноги / одежда')],foot)
 sheet(place+'_motion.png',name+'  /  проверка скелетной анимации',[(o(place,'motion',clip='ArmCurlCheck',t=t),cap) for t,cap in [(0.,'Исходная стойка'),(.6,'Сгибание рук'),(1.3,'Верхняя точка')]],'Та же сетка и 163 кости, без замены фотографий. Это тест рига, не готовое упражнение из карьеры.')
sheet('studio_fat.png','100 кг  /  четыре варианта жира в профиль',[(o('studio','side',100,f),f'100 кг · {f}% · профиль') for f in (5,9,12,26)],foot,4)
def diff(a,b):
 d=ImageChops.difference(Image.open(a).convert('RGB'),Image.open(b).convert('RGB'));return sum(ImageStat.Stat(d).mean)
d0=diff(o('studio','three_quarter',50),o('studio','three_quarter',130));d1=diff(o('studio','side',100,9),o('studio','side',100,26));d2=diff(o('yard','motion',clip='ArmCurlCheck',t=0.),o('yard','motion',clip='ArmCurlCheck',t=1.3));assert min(d0,d1,d2)>1.0;print('Visual review controls mass/fat/rig:',d0,d1,d2)

sheet('v2-front.png','Анфас  /  одинаковые свет, поза и жир 12%',[(o('studio','front',k),f'{k} кг · анфас') for k in (50,100,130)],foot)
sheet('v2-back.png','Со спины  /  одинаковые свет, поза и жир 12%',[(o('studio','rear',k),f'{k} кг · сзади') for k in (50,100,130)],foot)
sheet('v2-back-arm.png','100 кг  /  спина и плечо на одном ракурсе',[(o('studio','lat',100,f),f'{f}% жира · задний ¾') for f in (5,9,12,26)],foot,4)
sheet('v2-arms.png','100 кг  /  один и тот же верх тела',[(o('studio','arm',100,f),f'{f}% жира · плечо и предплечье') for f in (5,9,12,26)],foot,4)
sheet('v2-details.png','Новый материал, спина и открытое бедро',[(o('studio','face'),'100 кг · лицо'),(o('studio','lat'),'100 кг · широчайшие'),(o('studio','thigh',130),'130 кг · ноги / трико')],foot)
