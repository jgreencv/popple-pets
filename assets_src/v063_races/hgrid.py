import sys
from PIL import Image, ImageDraw
S='/tmp/claude-0/-home-user/419f8244-33ea-59c0-8177-3813d2824d9c/scratchpad/'
n=sys.argv[1]; x0,y0,x1,y1=map(int,sys.argv[2:6]); z=float(sys.argv[6]) if len(sys.argv)>6 else 1
im=Image.open(f'cut/{n}.png'); bg=Image.new('RGBA',im.size,(40,90,60,255)); bg.alpha_composite(im)
bg=bg.crop((x0,y0,x1,y1)); bg=bg.resize((int(bg.width*z),int(bg.height*z)),Image.NEAREST); d=ImageDraw.Draw(bg)
for x in range((x0//20+1)*20,x1,20): d.line([((x-x0)*z,0),((x-x0)*z,bg.height)],fill=(255,0,0,255) if x%100==0 else (0,0,0,110))
for y in range((y0//20+1)*20,y1,20): d.line([(0,(y-y0)*z),(bg.width,(y-y0)*z)],fill=(255,0,0,255) if y%100==0 else (0,0,0,110))
for x in range((x0//100+1)*100,x1,100): d.text(((x-x0)*z+2,2),str(x),fill=(255,255,0,255))
for y in range((y0//100+1)*100,y1,100): d.text((2,(y-y0)*z+2),str(y),fill=(255,255,0,255))
bg.convert('RGB').save(S+f'h_{n}.png')
