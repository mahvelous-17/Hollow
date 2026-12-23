import h5py,numpy as np,re,os,dm_control
from scipy.spatial.transform import Rotation as R
XML=os.path.join(os.path.dirname(dm_control.__file__),'locomotion/walkers/assets/humanoid_CMU_V2020.xml')
X=open(XML).read()
B=[b for b in re.findall(r'<body name="([^"]+)"',X)]
F=h5py.File(os.environ.get('CMU_H5','cmu.h5'),'r')
import mujoco
_m=mujoco.MjModel.from_xml_path(XML)
def load(n):
    w=F[n]['walkers/walker_0']; jo=w['joints'][:].T; pos=w['position'][:].T; q=w['quaternion'][:].T
    d=mujoco.MjData(_m); P=[];Q=[]
    for t in range(len(jo)):
        d.qpos[:]=jo[t]; mujoco.mj_kinematics(_m,d); r0=R.from_quat(d.xquat[1][[1,2,3,0]]); g=R.from_quat(q[t][[1,2,3,0]])*r0.inv()
        P.append(g.apply(d.xpos[1:]-d.xpos[1])+pos[t]); Q.append((g*R.from_quat(d.xquat[1:][:,[1,2,3,0]])).as_quat())
    P=np.array(P);Q=np.array(Q)
    return {b:P[:,i] for i,b in enumerate(B)},{b:R.from_quat(Q[:,i]) for i,b in enumerate(B)},float(F[n].attrs['dt'])
