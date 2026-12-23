from load import *
import mujoco,json
m=mujoco.MjModel.from_xml_path(XML)
d=mujoco.MjData(m); mujoco.mj_kinematics(m,d)
rest={}; restp={}
for b in B:
    i=mujoco.mj_name2id(m,mujoco.mjtObj.mjOBJ_BODY,b); q=d.xquat[i]; rest[b]=R.from_quat(q[[1,2,3,0]]); restp[b]=d.xpos[i].copy()
J=['Root','Waist','Neck','RightShoulder','RightElbow','LeftShoulder','LeftElbow','RightHip','RightKnee','RightAnkle','LeftHip','LeftKnee','LeftAnkle']
U=lambda v:v/np.linalg.norm(v,axis=-1,keepdims=True)
def basis(f): # world->roblox rows: right, up, back
    f=U(np.array([f[0],f[1],0.])); r=np.cross(f,[0,0,1]); return np.stack([r,[0,0,1],-f])
M0=np.array([[-1.,0,0],[0,1,0],[0,0,-1]])
def frame(x,y):
    y=U(y); x=U(x-(x*y).sum(-1,keepdims=True)*y); return R.from_matrix(np.stack([x,y,np.cross(x,y)],-1))
def extract(n,a=0,b=None):
    P,Q,dt=load(n); P={k:v[a:b] for k,v in P.items()}; Q={k:v[a:b] for k,v in Q.items()}
    v=P['root'][-1]-P['root'][0]; M=basis(v)
    T=len(P['root']); p={k:(P[k]@M.T) for k in P}
    MR=R.from_matrix(M)
    def delta(k): # world orientation relative to rest, both in roblox axes
        return MR*Q[k]*(R.from_matrix(M0)*rest[k]).inv()
    G={}; G['Root']=delta('root')
    mid=(p['rfemur']-p['lfemur']); 
    up=delta('thorax'); G['Waist']=up; G['Neck']=delta('head')
    for s,l in(('Right','r'),('Left','l')):
        ref=up.apply([1,0,0])
        u=U(p[l+'radius']-p[l+'humerus']); f=U(p[l+'wrist']-p[l+'radius']); h=np.cross(u,f); x=U(h+.15*ref)
        G[s+'Shoulder']=frame(x,-u); G[s+'Elbow']=frame(x,-f)
        ref=G['Root'].apply([1,0,0])
        u=U(p[l+'tibia']-p[l+'femur']); f=U(p[l+'foot']-p[l+'tibia']); h=-np.cross(u,f); x=U(np.clip((h*ref).sum(-1,keepdims=True),0,1)*h+.35*ref)
        G[s+'Hip']=frame(x,-u); G[s+'Knee']=frame(x,-f); t=U(p[l+'toes']-p[l+'foot']); lo=p[l+'foot'][:,1]; flat=np.median(np.arcsin(t[:,1])[lo<np.percentile(lo,30)])
        pit=np.arcsin(np.clip(t[:,1],-1,1))-flat; yaw=np.arctan2(-t[:,0],-t[:,2])
        G[s+'Ankle']=R.from_euler('YX',np.stack([np.clip(yaw,-.6,.6)*.5,pit],1))
    par={'Root':None,'Waist':'Root','Neck':'Waist'}
    for s in('Right','Left'): par.update({s+'Shoulder':'Waist',s+'Elbow':s+'Shoulder',s+'Hip':'Root',s+'Knee':s+'Hip',s+'Ankle':s+'Knee'})
    loc={j:(G[j] if par[j] is None else G[par[j]].inv()*G[j]) for j in J}
    leg=np.median(np.linalg.norm(p['rfemur']-p['rtibia'],axis=1)+np.linalg.norm(p['rfoot']-p['rtibia'],axis=1))
    hips=(p['rfemur']+p['lfemur'])/2
    fl=np.percentile(np.minimum(p['rfoot'][:,1],p['lfoot'][:,1]),8)
    t=np.arange(T); lat=hips[:,0]-np.polyval(np.polyfit(t,hips[:,0],1),t)
    z=hips[:,2]; z=z-np.polyval(np.polyfit(t,z,2),t)
    off=np.stack([lat/leg,(hips[:,1]-fl)/leg-1,z/leg],1)
    rel=((p['rfoot']-p['lfoot'])[:,2])/leg
    spd=np.linalg.norm(v[:2])/((T-1)*dt)/leg # leg lengths per second
    return dict(loc=loc,off=off,rel=rel,spd=spd,dt=dt,T=T,leg=leg,G=G)
H=6
def basisF(ph,H=H):
    return np.stack([np.ones_like(ph)]+[g(2*np.pi*h*ph) for h in range(1,H+1) for g in(np.cos,np.sin)],1)
def period(rel):
    best=None
    for T in np.arange(14,min(len(rel)*1.05,60),.1):
        ph=np.arange(len(rel))/T; A=basisF(ph,2)[:,[1,2]]; A=np.concatenate([A,basisF(ph,3)[:,[5,6]]],1) # odd harmonics
        c,res,_,_=np.linalg.lstsq(A,rel-0,rcond=None); e=((A@c-rel)**2).mean()+1e-6*T
        if best is None or e<best[0]: best=(e,T,c)
    return best
def fit(n,a=0,b=None,verbose=True):
    e=extract(n,a,b); er,T,c=period(e['rel']); 
    g=np.linspace(0,1,400,endpoint=False); Bf=basisF(g,3); r=Bf[:,[1,2]]@c[:2]+Bf[:,[5,6]]@c[2:]
    ph0=g[r.argmin()] # right foot furthest in front (-z)
    ph=(np.arange(e['T'])/T-ph0)
    mir={'Root':'Root','Waist':'Waist','Neck':'Neck'}
    for s,o in(('Right','Left'),('Left','Right')):
        for k in('Shoulder','Elbow','Hip','Knee','Ankle'): mir[s+k]=o+k
    rows={}
    A=np.concatenate([basisF(ph),basisF(ph+.5)]); lam=np.diag([0]+[2e-4*h**4*e['T']/20 for h in range(1,H+1) for _ in(0,1)])
    sol=lambda y:np.linalg.solve(A.T@A+lam,A.T@y)
    for j in J:
        if j.startswith('Left'): continue
        y=e['loc'][j].as_rotvec(); y2=e['loc'][mir[j]].as_rotvec()*[1,-1,-1]
        rows[j]=sol(np.concatenate([y,y2]))
    o=e['off']; rows['Pelvis']=sol(np.concatenate([o,o*[-1,1,1]]))
    if verbose: print(n,'T%.1f cyc %.3fs err%.4f spd %.2f leg/s stride %.2f legs/cycle leg %.3f'%(T,T*e['dt'],er,e['spd'],e['spd']*T*e['dt'],e['leg']))
    return rows,dict(cycle=T*e['dt'],stride=e['spd']*T*e['dt'])
if __name__=='__main__':
    for n in ['CMU_127_08','CMU_127_07','CMU_016_46','CMU_009_06','CMU_009_01','CMU_016_55','CMU_035_22','CMU_143_01','CMU_007_01','CMU_008_01','CMU_016_47']: fit(n)
