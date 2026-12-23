from rt import *
W=[('WALK','CMU_008_01','a relaxed, purposeful walk'),('RUN','CMU_016_46','a steady run'),('DASH','CMU_127_08','a hard run, leaning into it')]
o=[]
for name,clip,c in W:
    rows,i=fit(clip)
    # landing: right foot stops moving forward and is low
    o.append(f"local {name}: Rows = {{ -- {c} ({clip})")
    for k in ['Root','Waist','Neck','RightShoulder','RightElbow','RightHip','RightKnee','RightAnkle','Pelvis']:
        v=np.round(rows[k]*1000).astype(int)  # (13,3)
        o.append(f"\t{k} = {{ "+", ".join(str(x) for x in v.T.reshape(-1))+" },")
    o.append("}")
open('rows.txt','w').write("\n".join(o)+"\n"); print(len("\n".join(o)))
