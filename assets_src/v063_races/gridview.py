import sys
from PIL import Image, ImageDraw
S='/tmp/claude-0/-home-user/419f8244-33ea-59c0-8177-3813d2824d9c/scratchpad/'
Z=int(sys.argv[3]) if len(sys.argv)>3 else 6
race, hero = sys.argv[1], sys.argv[2]
ims=[Image.open(f'small/{race}_{hero}_{v}.png') for v in ['front','back']]
W=sum(i.width for i in ims)+12; H=max(i.height for i in ims)+3
c=Image.new('RGBA',(W*Z,H*Z),(110,130,110,255)); x=0
d=ImageDraw.Draw(c)
for i in ims:
  c.alpha_composite(i.resize((i.width*Z,i.height*Z),Image.NEAREST),(x*Z,0))
  for gx in range(0,i.width+1,10): d.line([((x+gx)*Z,0),((x+gx)*Z,H*Z)],fill=(255,0,0,255))
  for gy in range(0,H+1,10): d.line([(x*Z,gy*Z),((x+i.width)*Z,gy*Z)],fill=(255,0,0,255))
  for gx in range(0,i.width+1,1): d.line([((x+gx)*Z,(H-1)*Z),((x+gx)*Z,H*Z-(0 if gx%5 else 6))],fill=(0,0,0,255))
  for gy in range(0,H,10): d.text((x*Z+2,gy*Z+1),str(gy),fill=(255,255,0,255))
  for gx in range(0,i.width,10): d.text(((x+gx)*Z+2,(H-2)*Z-4),str(gx),fill=(255,255,0,255))
  x+=i.width+12
c.convert('RGB').save(S+f'grid_{race}_{hero}.png')
