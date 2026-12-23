from rt import *
from PIL import Image,ImageDraw
def rig(kind):
    if kind=='human':
        c=dict(Root=((0,-.95,0),(0,-.191,0)),Waist=((0,.191,0),(0,-.915,0)),Neck=((0,.915,0),(0,-.552,0)),Shoulder=((.77,.644,0),(-.427,.452,0)),Elbow=((0,-.383,0),(0,.297,0)),Hip=((.419,-.191,0),(0,.56,0)),Knee=((0,-.534,0),(0,.468,0)),Ankle=((0,-.676,0),(0,.11,0)))
        z=dict(Root=(1.67,.38,.86),Waist=(1.54,1.83,.86),Neck=(1.07,1.13,1.07),Shoulder=(.85,1.34,.85),Elbow=(.85,1.5,.85),Hip=(.83,1.62,.77),Knee=(.83,1.47,.77),Ankle=(.83,.29,.95)); return c,z,2.238,3.46
    c=dict(Root=((0,-1,0),(0,-.2,0)),Waist=((0,.2,0),(0,-.8,0)),Neck=((0,.8,0),(0,-.586,0)),Shoulder=((1,.563,0),(-.5,.394,0)),Elbow=((0,-.334,0),(0,.259,0)),Hip=((.5,-.2,0),(0,.421,0)),Knee=((0,-.401,0),(0,.379,0)),Ankle=((0,-.547,0),(0,.102,0)))
    z=dict(Root=(2,.4,1),Waist=(2,1.6,1),Neck=(1.2,1.2,1.2),Shoulder=(1,1.17,1),Elbow=(1,1.3,1),Hip=(1,1.22,1),Knee=(1,1.19,1),Ankle=(1,.3,1)); return c,z,1.748,3.0
PAR=dict(Root=None,Waist='Root',Neck='Waist',Shoulder='Waist',Elbow='Shoulder',Hip='Root',Knee='Hip',Ankle='Knee')
def pose(rows,ph,rg):
    c,z,L,st=rg; out={}
    def loc(j,ph): return R.from_rotvec((basisF(np.array([ph]))@rows[j])[0])
    pel=(basisF(np.array([ph]))@rows['Pelvis'])[0]
    for key in ['Root','Waist','Neck']+[s+k for s in('Right','Left') for k in('Shoulder','Elbow','Hip','Knee','Ankle')]:
        side='Left' if key.startswith('Left') else 'Right' if key.startswith('Right') else ''
        k=key[len(side):]; c0,c1=map(np.array,c[k]); 
        if side=='Left':
            c0=c0*[-1,1,1]; c1=c1*[-1,1,1]; r=R.from_rotvec(loc('Right'+k,ph+.5).as_rotvec()*[1,-1,-1])
        else: r=loc(key,ph)
        if k=='Root': PR,PP=R.identity(),np.zeros(3); c0=c0+pel*L
        else: PR,PP=out[(side if PAR[k] in('Shoulder','Hip','Knee') else '')+PAR[k]]
        G=PR*r; out[key]=(G,PP+PR.apply(c0)-G.apply(c1))
    return out
def draw(d,out,rg,cx,cy,sc,yaw):
    c,z,L,st=rg; V=R.from_euler('XY',[ .12,yaw]); F=[]
    li=U(np.array([.35,.8,.5]))
    for key,(G,P) in out.items():
        k=key.replace('Right','').replace('Left',''); s=np.array(z[k])/2
        col=np.array([235,120,65] if key[:5]=='Right' else [75,135,235] if key[:4]=='Left' else [215,215,222])
        for ax in range(3):
            for sg in(1,-1):
                n=np.zeros(3); n[ax]=sg; a,b=[i for i in range(3) if i!=ax]; q=[]
                for u,v in((1,1),(1,-1),(-1,-1),(-1,1)):
                    w=n*s; w[a]=u*s[a]; w[b]=v*s[b]; q.append(w)
                q=V.apply(P+G.apply(np.array(q))); nn=V.apply(G.apply(n))
                if nn[2]>0: F.append((q[:,2].mean(),q,col*(.45+.55*max(0,nn@li))))
    for _,q,co in sorted(F,key=lambda f:f[0]): d.polygon([(cx+x*sc,cy-y*sc) for x,y,_ in q],fill=tuple(int(v) for v in co),outline=(30,32,40))
def strip(clips,kind,fn,yaws=(np.pi/2,.35),N=10,sc=26):
    rg=rig(kind); im=Image.new('RGB',(N*165+40,len(clips)*len(yaws)*200),'#22252e'); d=ImageDraw.Draw(im); y=0
    for n,rows in clips:
        for yw in yaws:
            d.line([(0,y+118+rg[3]*sc*.0+80),(im.width,y+198)],fill='#555')
            for i in range(N): draw(d,pose(rows,i/N,rg),rg,100+i*165,y+198-rg[3]*sc,sc,yw)
            d.text((4,y+4),n,fill='white'); y+=200
    im.save(fn)
if __name__=='__main__':
    strip([(n,fit(n)[0]) for n in ['CMU_009_06','CMU_016_46','CMU_127_08','CMU_127_07','CMU_008_01']],'human','v.png')
