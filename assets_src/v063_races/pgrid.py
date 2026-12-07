import sys
from PIL import Image, ImageDraw
S='/tmp/claude-0/-home-user/419f8244-33ea-59c0-8177-3813d2824d9c/scratchpad/'
rh=sys.argv[1]; ks=[int(k) for k in sys.argv[2].split(',')]; Z=int(sys.argv[3]) if len(sys.argv)>3 else 5
ims=[Image.open(f'small/pose_{rh}_{k}.png') for k in ks]
W=sum(i.width for i in ims)+12*len(ims); H=max(i.height for i in ims)+3
c=Image.new('RGBA',(W*Z,H*Z),(110,130,110,255)); x=0; d=ImageDraw.Draw(c)
for i in ims:
  oy=H-3-i.height
  c.alpha_composite(i.resize((i.width*Z,i.height*Z),Image.NEAREST),(x*Z,oy*Z))
  for gx in range(0,i.width+1,10): d.line([((x+gx)*Z,0),((x+gx)*Z,H*Z)],fill=(255,0,0,255))
  for gy in range(0,i.height+1,10): d.line([(x*Z,(oy+gy)*Z),((x+i.width)*Z,(oy+gy)*Z)],fill=(255,0,0,255))
  for gy in range(0,i.height,10): d.text((x*Z+2,(oy+gy)*Z+1),str(gy),fill=(255,255,0,255))
  for gx in range(0,i.width,10): d.text(((x+gx)*Z+2,(H-2)*Z-4),str(gx),fill=(255,255,0,255))
  x+=i.width+12
c.convert('RGB').save(S+f'pgrid.png'); print(c.size)
