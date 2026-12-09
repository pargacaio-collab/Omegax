"""Gera as fotos de grupo da Sunny em imagens_grupo/ (Pillow). Uso: python3 tools/gerar_foto_grupo.py"""
import math
from PIL import Image, ImageDraw, ImageFilter, ImageFont
R='/home/user/Omegax/'
T=1024
fonte=ImageFont.truetype(R+'fontes/Nunito-ExtraBold.ttf', 92)

def fundo(c1, c2, raios):
    im=Image.new('RGBA',(T,T),c2)
    d=ImageDraw.Draw(im)
    for r in range(T//2+300,0,-6):  # gradiente radial
        t=r/(T/2+300)
        cor=tuple(int(c1[i]*(1-t)+c2[i]*t) for i in range(3))+(255,)
        d.ellipse((T/2-r,T*0.42-r,T/2+r,T*0.42+r),fill=cor)
    raio=Image.new('RGBA',(T,T),(0,0,0,0)); dr=ImageDraw.Draw(raio)
    cx,cy=T/2,T*0.42
    for k in range(16):
        a=k*math.tau/16; w=math.tau/64
        p=[(cx,cy),(cx+1400*math.cos(a-w),cy+1400*math.sin(a-w)),(cx+1400*math.cos(a+w),cy+1400*math.sin(a+w))]
        dr.polygon(p,fill=raios)
    return Image.alpha_composite(im,raio)

def sunny(pose, escala, dy):
    s=Image.open(R+f'assets/sunny/{pose}.png')
    bb=s.getbbox(); s=s.crop(bb)
    s=s.resize((int(s.width*escala),int(s.height*escala)),Image.LANCZOS)
    return s, dy

def contorno(s, cor, raio=10):
    a=s.split()[3].filter(ImageFilter.MaxFilter(raio*2+1))
    o=Image.new('RGBA',s.size,cor); o.putalpha(a)
    return Image.alpha_composite(o,s)

def montar(nome, pose, c1, c2, raios, escala, texto=None):
    im=fundo(c1,c2,raios)
    s,_=sunny(pose,escala,0)
    s=contorno(s,(255,240,220,255),8)
    x=(T-s.width)//2; y=T-s.height+ (0 if not texto else 40)
    im.alpha_composite(s,(x,max(y,40)))
    if texto:
        d=ImageDraw.Draw(im)
        w=d.textlength(texto,font=fonte)
        d.text(((T-w)/2,T*0.80),texto,font=fonte,fill=(255,255,255,255),stroke_width=10,stroke_fill=(27,16,10,255))
    im.convert('RGB').save(R+f'imagens_grupo/{nome}.png')
    # prévia do recorte redondo
    m=Image.new('L',(T,T),0); ImageDraw.Draw(m).ellipse((0,0,T,T),fill=255)
    pv=Image.new('RGBA',(T,T),(240,240,240,255)); pv.paste(im,(0,0),m)
    return pv.resize((300,300))

prev=[]
prev.append(montar('sunny_descolada_laranja','sunny_descolada',(255,190,60),(255,110,0),(255,230,150,70),1.35))
prev.append(montar('sunny_risada_escuro','sunny_risada',(255,122,0),(27,16,10),(255,170,60,55),1.35))
prev.append(montar('sunny_falando_sun_time','sunny_falando',(255,200,80),(255,122,0),(255,235,170,70),1.15,'SUN TIME'))
prev.append(montar('sunny_chapeu_ceu','sunny_dica_chapeu',(130,210,255),(20,110,200),(255,255,255,45),1.45))
o=Image.new('RGB',(1240,320),(255,255,255))
for i,p in enumerate(prev): o.paste(p,(10+i*310,10),p)
o.save(R+'imagens_grupo/previa_recorte_redondo.png')
