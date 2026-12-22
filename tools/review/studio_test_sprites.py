from PIL import Image
FROG_PAL={'.':None,'O':'#1f3a2c','G':'#5fbf98','g':'#3f9475','L':'#9be6c4','C':'#f3ead0','c':'#d4c296','Y':'#e8b53a','P':'#1a1820','W':'#ffffff','V':'#b98ad8','v':'#8a5bb0','U':'#ddbff2','B':'#6b3b26'}
FROG=[
"....OOO..OOOO..OOO......",
"...OUUUOOUUUUOOUUUOO....",
"..OUUVVUUUVVUUUUVVUUO...",
"..OUVVVVVVVVVVVVVVVVUO..",
".OUVVVVVVVVVVVVVVVVVVVO.",
".OVVVVVVVVVVVVVVVVVVvVO.",
".OvVVVVVVVVVVVVVVVVvvvO.",
"..OvvvVVVVVVVVVVVvvvvO..",
"..OOOOOvvvvvvvvvvvOOOOO.",
".OWYYYOOGGGGGGGGGOWYYYO.",
".OYPPYYOGGGGGGGGOYYPPYO.",
".OYPPYYGGGGGGGGGGYYPPYO.",
"..OYYYOGBGGGGGGGGOYYYO..",
"..OGGGGGGBGGGGGGGGGGGO..",
".OLGGGgggBggggggggGGGGO.",
".OLGGGGCCCCCCCCCCCGGGGO.",
"OLGGGGCCCCCCCCCCCCCGGGGO",
"OGGGGCCCCCCCCCCCCCCcGGGO",
"OgGGGCCCCCCCCCCCCCcGGGgO",
"OgGGGGcCCCCCCCCCccGGGggO",
".OgGGGGccccccccccGGGGgO.",
"OLLGgOOggggggggggOOgGLLO",
"OOOOO..OOOOOOOOOO..OOOOO",
]
NAMI_PAL={'.':None,'O':'#22203a','H':'#f4f1ea','h':'#c9c5d8','k':'#8f89aa','S':'#d9a47a','s':'#b07850','E':'#22203a','w':'#ffffff','b':'#9b95b5',
 'T':'#2f7f8f','t':'#1f5566','Q':'#62b6c2','R':'#efe2c0','r':'#cbb98f','Y':'#dba63c','y':'#a77822','M':'#d4e0ec','m':'#8597b0','D':'#3a2a2c','N':'#2b2f55','n':'#1d2040'}
NAMI=[
"........................",
"......OOOOO.............",
".....OHHHHHOO...........",
"....OHHHHhHHHO..........",
"....OHHhhHHHHHOO........",
"...OOHHHHHHHHhkkO.......",
"..OHHHHHHHHHHHHhkO......",
"..OHhHHHHHHHHHHhkkO.....",
"..OHhHHHHHHHHHHhHkO.....",
"..OHhSSSSSSSSShHOhkO....",
"..OHSkkkSSSSkkkShOhkO...",
"..OhSEHSSSSSSEHShOOhkO..",
"..OhSEESSSSSSEESkO.OhkO.",
"..OhSSSSSSSSSSSSkO.OhkO.",
"...OSSSSSSSSSSSSO..OhkO.",
"...OOSSSSSSSSSSOO..OkO..",
"..OQRRSSSSSSSSRRQO..OO..",
".OQTTRRRSSSSRRRTTQO.....",
"OQTTTTRRRRRRRRTTTTtO....",
"OTTTTTtRRRRRRtTTTTTtO...",
"OsTTTTTtRRRRtTTTTTTtO...",
"OSOTTTTTtRRtTTTTTTOSO...",
"OSOTTTYYYYYYYYYYTTOSYO..",
".OOTTTyYYYYYYYYyTTTOMO..",
"..OTTTTtRRRRtTTTTTtOMmO.",
"..OTTTTtRRRRtTTTTTtOMmO.",
"..OTTTTtRRRRtTTTTTtOMmO.",
"..OTTTTTtRRtTTTTTTtOMmO.",
"..OTTTTTTtRtTTTTTttOMmO.",
"..OtTTTTTTOTTTTTTttOOmO.",
"...OOtttOO.OOtttOOO..O..",
"....ONNNO...ONNNNO......",
"....ONNNO...ONNNNO......",
"...ODDDDO...ODDDDDO.....",
"...OOOOOO...OOOOOOO.....",
]
def check(g,name):
    w=max(len(r) for r in g)
    for i,r in enumerate(g):
        if len(r)!=w: print(name,'row',i,'len',len(r),'want',w)
    return w
def img(g,pal):
    w=check(g,'x'); im=Image.new('RGBA',(w,len(g)),(0,0,0,0))
    for y,r in enumerate(g):
        for x,ch in enumerate(r.ljust(w,'.')):
            c=pal[ch]
            if c: im.putpixel((x,y),tuple(int(c[i:i+2],16) for i in (1,3,5))+(255,))
    return im
check(FROG,'frog'); check(NAMI,'nami')
f=img(FROG,FROG_PAL); n=img(NAMI,NAMI_PAL)
f.save('froggle_new.png'); n.save('nami_new.png')
print('frog',f.size,'colours',len(set(c for c in FROG_PAL.values() if c)),'nami',n.size,len([c for c in NAMI_PAL.values() if c]))
S=10
can=Image.new('RGBA',(n.width*S+f.width*S+60,n.height*S+20),(16,19,43,255))
can.alpha_composite(n.resize((n.width*S,n.height*S),Image.NEAREST),(10,10))
can.alpha_composite(f.resize((f.width*S,f.height*S),Image.NEAREST),(n.width*S+40,n.height*S+10-f.height*S))
can.save('preview.png')
