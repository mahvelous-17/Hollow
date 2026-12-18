# Hollow - hand-authored cel VFX flipbooks for Marrow Lash.
import numpy as np, math, random, sys
from PIL import Image, ImageFilter, ImageDraw
OUT = sys.argv[1]
CELL = 256; SS = 2; N = CELL*SS
WHITE=(255,250,246); PINK=(255,128,146); CRIM=(232,28,56); DEEP=(120,4,26); OUTL=(52,0,12)

def noise(seed, res=8, size=N):
    rng = np.random.default_rng(seed)
    a = rng.random((res,res)).astype(np.float32)
    im = Image.fromarray((a*255).astype(np.uint8)).resize((size,size), Image.BICUBIC)
    b = rng.random((res*3,res*3)).astype(np.float32)
    im2 = Image.fromarray((b*255).astype(np.uint8)).resize((size,size), Image.BICUBIC)
    return (np.asarray(im,np.float32)*0.65+np.asarray(im2,np.float32)*0.35)/255

yy, xx = np.mgrid[0:N,0:N].astype(np.float32)
X = (xx+0.5)/N; Y = 1-(yy+0.5)/N   # 0..1, y up

def compose(layers, outline_px=0, outline_col=OUTL):
    """layers: list of (mask bool/float array, rgb). later layers on top. returns RGBA cell."""
    rgb = np.zeros((N,N,3),np.float32); a = np.zeros((N,N),np.float32)
    for m,c in layers:
        m = m.astype(np.float32)
        rgb = rgb*(1-m[...,None]) + np.array(c,np.float32)*m[...,None]
        a = np.maximum(a,m)
    if outline_px>0:
        am = Image.fromarray((a*255).astype(np.uint8))
        dil = np.asarray(am.filter(ImageFilter.MaxFilter(outline_px*2+1)),np.float32)/255
        ring = np.clip(dil-a,0,1)
        rgb = rgb*(1-ring[...,None]) + np.array(outline_col,np.float32)*ring[...,None]
        a = np.maximum(a,dil)
    img = np.dstack([np.clip(rgb,0,255), a*255]).astype(np.uint8)
    im = Image.fromarray(img,'RGBA')
    # premultiply-safe downsample: bleed colour under transparent pixels
    return im.resize((CELL,CELL), Image.LANCZOS)

def sheet(frames, gx=4, gy=4):
    S = Image.new('RGBA',(CELL*gx,CELL*gy),(0,0,0,0))
    for i,f in enumerate(frames):
        S.paste(f,((i%gx)*CELL,(i//gx)*CELL))
    return S

def eo(x): return 1-(1-min(max(x,0),1))**3
def ei(x): x=min(max(x,0),1); return x*x

# ---------------------------------------------------------------- crescent slash
def slash():
    cx, cy, R = 0.5, 0.36, 0.31
    dx, dy = X-cx, Y-cy
    r = np.sqrt(dx*dx+dy*dy); th = np.degrees(np.arctan2(dy,dx))
    th = np.where(th < -60, th+360, th)  # arc runs ~200deg -> -20deg
    nz = noise(11, 10); nz2 = noise(12, 22)
    frames=[]
    for f in range(16):
        t = f/15
        head = 200 - 220*eo(t/0.3)            # head sweeps fast
        tail = 200 - 220*eo(max(t-0.12,0)/0.55)  # tail chases
        span = max(head - tail, 1e-3) if False else max(200-tail - (200-head),1e-3)
        # u: 0 at head, 1 at tail
        u = (th - head)/max(tail-head,1e-3)
        inarc = (u>=0)&(u<=1)
        W = 0.125*(1-0.55*ei((t-0.35)/0.65))
        prof = np.clip(u,0,1)**0.45*np.clip(1-u,0,1)**1.3*2.6
        w = W*prof + 1e-4
        d = (r-R)/w   # 0 inner edge .. 1 outer
        body = inarc&(d>=0)&(d<=1)
        # dissolve late: noise erosion from the tail
        ero = ei((t-0.45)/0.55)
        keep = (nz*0.7+nz2*0.3) > ero*1.05 - 0.1*(1-np.clip(u,0,1))
        body &= keep if ero>0 else body
        core = body&(d<0.38); pink = body&(d>=0.38)&(d<0.62); crim = body&(d>=0.62)
        # speed streaks just outside the outer edge, early frames
        layers=[(crim,CRIM),(pink,PINK),(core,WHITE)]
        if t<0.7:
            rng = random.Random(f)
            st = np.zeros((N,N),bool)
            for k in range(7):
                ua = rng.uniform(0.15,0.95); off = rng.uniform(0.02,0.07)
                rr = R + W*2.6*ua**0.45*(1-ua)**1.3 + off
                l = rng.uniform(0.08,0.22)*(1-t)
                thk = 0.004+0.004*rng.random()
                tha = head + (tail-head)*ua
                st |= (np.abs(r-rr)<thk)&(th>=tha)&(th<=tha+math.degrees(l/rr))&(u>=0)
            layers.insert(0,(st,PINK))
        frames.append(compose(layers, outline_px=5 if t<0.85 else 3, outline_col=DEEP))
    return sheet(frames)

# ---------------------------------------------------------------- impact burst
def burst():
    dx, dy = X-0.5, Y-0.5
    r = np.sqrt(dx*dx+dy*dy); ph = np.arctan2(dy,dx)
    rng = random.Random(7)
    K=14
    spikes=[(i/K*2*math.pi+rng.uniform(-0.15,0.15), rng.uniform(0.55,1.0)*(1.25 if i%3==0 else 1), rng.uniform(0.7,1.2)) for i in range(K)]
    sparks=[(rng.uniform(0,2*math.pi), rng.uniform(0.6,1.1), rng.uniform(0.5,1.0)) for _ in range(18)]
    frames=[]
    for f in range(16):
        t=f/15
        s = eo(t/0.22)*0.46                       # spike reach
        thin = 1-0.8*ei((t-0.2)/0.6)
        hole = 0.16*eo((t-0.12)/0.5)              # centre hollows into a ring
        fill = np.zeros((N,N),bool)
        tipcol = np.zeros((N,N),bool)
        for a,L,wb in spikes:
            Lk = s*L
            if Lk<=0.005: continue
            dphi = np.angle(np.exp(1j*(ph-a)))
            hw = 0.045*wb*thin*(1-r/Lk)
            m = (r<Lk)&(np.abs(dphi)*np.maximum(r,1e-3) < np.maximum(hw,0))
            fill |= m
        core_r = 0.13*eo(t/0.15)*(1-ei((t-0.3)/0.4))
        fill |= r<core_r
        if t>0.85: fill[:]=False
        fill &= r>hole
        whitez = fill&(r< (0.42*s+hole*0.6))
        pinkz = fill&(r>=0.42*s+hole*0.6)&(r<0.75*s)
        crimz = fill&(r>=0.75*s)
        # ring line
        ringR = 0.12+0.33*eo(t/0.5); ringW=0.018*(1-ei((t-0.1)/0.7))
        dash = np.sin(ph*7+1.3)+0.6*np.sin(ph*13+0.4)
        ring = (np.abs(r-ringR)<ringW)&(dash>-0.2+1.6*ei(t))&(t<0.7)
        # flying sparks (dashes) after the burst
        sp = np.zeros((N,N),bool)
        if t>0.1:
            for a,spd,ln in sparks:
                d0 = 0.08+spd*0.42*eo((t-0.1)/0.75); l = 0.07*ln*(1-ei(t))
                dphi = np.angle(np.exp(1j*(ph-a)))
                sp |= (r>d0-l)&(r<d0)&(np.abs(dphi)*r<0.006+0.004*(1-t))
        layers=[(ring,PINK),(sp,PINK),(crimz,CRIM),(pinkz,PINK),(whitez,WHITE)]
        frames.append(compose(layers, outline_px=5 if t<0.6 else 3, outline_col=DEEP))
    return sheet(frames)

# ---------------------------------------------------------------- toon smoke puff
def smoke():
    rng = random.Random(3)
    blobs=[(rng.uniform(-0.17,0.17), rng.uniform(-0.1,0.12), rng.uniform(0.09,0.16)) for _ in range(8)]
    blobs.append((0,0,0.18))
    nz=noise(41,7)
    L=(238,232,228); M=(176,168,164); D=(118,110,108); O=(56,50,52)
    frames=[]
    for f in range(16):
        t=f/15
        g = 0.45+0.75*eo(t/0.5)
        rise = 0.12*eo(t)
        lit=np.zeros((N,N),bool); mid=np.zeros((N,N),bool); dark=np.zeros((N,N),bool)
        for bx,by,br in blobs:
            cx=0.5+bx*g*1.3; cy=0.42+by*g+rise; rr=br*g*(1-0.35*ei((t-0.5)/0.5))
            dd=np.sqrt((X-cx)**2+(Y-cy)**2)
            inside=dd<rr
            dl=np.sqrt((X-cx+0.3*rr)**2+(Y-cy-0.32*rr)**2)
            ds=np.sqrt((X-cx-0.25*rr)**2+(Y-cy+0.3*rr)**2)
            dark|=inside; 
            mid|=inside&(ds>rr*0.78)
            lit|=inside&(dl<rr*0.62)
        ero=ei((t-0.35)/0.65)
        if ero>0:
            keep = nz>ero*1.02
            dark&=keep; mid&=keep; lit&=keep
        frames.append(compose([(dark,D),(mid&dark,M),(lit&dark,L)], outline_px=4, outline_col=O))
    return sheet(frames)

# ---------------------------------------------------------------- shock ring
def ring():
    dx, dy = X-0.5, Y-0.5; r=np.sqrt(dx*dx+dy*dy)
    nz=noise(51,9)
    frames=[]
    for f in range(16):
        t=f/15
        R=0.06+0.38*eo(t/0.7); W=0.055*(1-ei(t))+0.004
        band=np.abs(r-R)<W
        band&= nz>(-0.1+1.0*ei((t-0.3)/0.7))
        inner=band&(r<R-W*0.2); outer=band&(r>R+W*0.45)
        frames.append(compose([(band,PINK),(inner,WHITE),(outer,CRIM)], outline_px=3, outline_col=DEEP))
    return sheet(frames)

# ---------------------------------------------------------------- ground cracks (single)
def cracks():
    S=2048; im=Image.new('RGBA',(S,S),(0,0,0,0)); dr=ImageDraw.Draw(im)
    rng=random.Random(9)
    paths=[]
    def walk(x,y,a,length,w,depth):
        pts=[(x,y)]
        steps=int(length/64)
        a0=a
        for i in range(steps):
            a=a0+rng.uniform(-0.38,0.38)
            x+=math.cos(a)*64; y+=math.sin(a)*64
            pts.append((x,y))
            if depth<1 and rng.random()<0.16:
                walk(x,y,a+rng.choice([-1,1])*rng.uniform(0.5,1.0),length*rng.uniform(0.3,0.5),w*0.6,depth+1)
        paths.append((pts,w))
    for k in range(9):
        a=k/11*2*math.pi+rng.uniform(-0.2,0.2)
        walk(S/2+math.cos(a)*60,S/2+math.sin(a)*60,a,rng.uniform(480,800),rng.uniform(26,40),0)
    # dark gouge, then hot core
    dr.ellipse((S/2-170,S/2-170,S/2+170,S/2+170),fill=(24,6,8,235))
    for pts,w in paths:
        n=len(pts)
        for i in range(n-1):
            ww=w*(1-i/n)+4
            dr.line([pts[i],pts[i+1]],fill=(28,6,9,255),width=int(ww)); 
            dr.ellipse((pts[i+1][0]-ww/2,pts[i+1][1]-ww/2,pts[i+1][0]+ww/2,pts[i+1][1]+ww/2),fill=(28,6,9,255))
    for pts,w in paths:
        n=len(pts)
        for i in range(n-1):
            ww=max(w*0.32*(1-i/n),2)
            if w<20: col=(170,16,38,255)
            else: col=(255,214,204,255) if i<n*0.18 else ((255,70,88,255) if i<n*0.6 else (190,20,44,255))
            dr.line([pts[i],pts[i+1]],fill=col,width=int(ww))
    dr.ellipse((S/2-70,S/2-70,S/2+70,S/2+70),fill=(255,120,132,255))
    dr.ellipse((S/2-38,S/2-38,S/2+38,S/2+38),fill=(255,236,228,255))
    return im.resize((1024,1024),Image.LANCZOS)

for name,fn in [('marrow_slash',slash),('marrow_burst',burst),('marrow_smoke',smoke),('marrow_ring',ring),('marrow_cracks',cracks)]:
    im=fn(); im.save(f'{OUT}/{name}.png', optimize=True); print(name, im.size)
