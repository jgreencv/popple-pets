"""overlay the puppet specs on the reduced sprites for checking."""
import sys
from PIL import Image, ImageDraw
from specs import SPECS
S='/tmp/claude-0/-home-user/419f8244-33ea-59c0-8177-3813d2824d9c/scratchpad/'
Z=6
for race in (sys.argv[1:] or SPECS):
  tiles=[]
  for hero in ('boy','girl'):
    for v in ('front','back'):
      sp=SPECS[race][hero][v]
      im=Image.open(f'small/{race}_{hero}_{v}.png')
      c=Image.new('RGBA',(im.width*Z+40,im.height*Z+10),(110,130,110,255))
      c.alpha_composite(im.resize((im.width*Z,im.height*Z),Image.NEAREST),(20,0))
      d=ImageDraw.Draw(c)
      P=lambda p:(20+p[0]*Z+Z//2,p[1]*Z+Z//2)
      yt,(a0,a1),(b0,b1)=sp['legs']
      d.rectangle([20+a0*Z,yt*Z,20+(a1+1)*Z,im.height*Z],outline=(0,0,255,255),width=2)
      d.rectangle([20+b0*Z,yt*Z,20+(b1+1)*Z,im.height*Z],outline=(0,255,255,255),width=2)
      d.polygon([P(p) for p in sp['head'][0]],outline=(255,0,0,255),width=2)
      for k,col in (('arm',(255,0,255,255)),('tail',(255,255,0,255))):
        if k in sp:
          d.polygon([P(p) for p in sp[k][0]],outline=col,width=2)
          for p in sp[k][1:]: d.ellipse([P(p)[0]-4,P(p)[1]-4,P(p)[0]+4,P(p)[1]+4],fill=col)
      for k,col in (('hand',(255,128,0,255)),('chest',(0,0,0,255)),('hip',(255,255,255,255)),('shoulder',(0,128,255,255))):
        if k in sp: d.ellipse([P(sp[k])[0]-4,P(sp[k])[1]-4,P(sp[k])[0]+4,P(sp[k])[1]+4],fill=col)
      d.line([(20,sp['waist']*Z),(20+im.width*Z,sp['waist']*Z)],fill=(255,255,255,200))
      d.line([(20,sp['hem']*Z),(20+im.width*Z,sp['hem']*Z)],fill=(0,0,0,200))
      tiles.append(c)
  W=sum(t.width for t in tiles); H=max(t.height for t in tiles)
  out=Image.new('RGB',(W,H),(110,130,110)); x=0
  for t in tiles: out.paste(t,(x,0)); x+=t.width
  out.save(S+f'spec_{race}.png')
