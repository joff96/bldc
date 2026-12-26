import pandas as pd,numpy as np
d=pd.read_pickle('/tmp/simt/w.pkl');dt=d.dt.fillna(.09).clip(upper=.2)
br=d.q<-3;e=br.copy()
for s in(1,2,3,-1,-2,-3): e|=br.shift(s,fill_value=False)
g=(e!=e.shift()).cumsum();R=[]
for _,x in d[e].groupby(g[e]):
  T=x.t.iloc[-1]-x.t.iloc[0]
  if T<1 or x.q.min()>-60 or x.k.iloc[0]<9 or x.k.iloc[0]>17: continue
  # bike speed: upper hull of wheel speed (monotone line through peaks)
  t=x.t.values;k=x.k.values;H=[]
  for i in range(len(t)):
    while len(H)>1 and (k[H[-1]]-k[H[-2]])*(t[i]-t[H[-2]])<=(k[i]-k[H[-2]])*(t[H[-1]]-t[H[-2]]): H.pop()
    H.append(i)
  v=np.interp(t,t[H],k[H]);m=v>4;s=np.where(m,1-k/np.maximum(v,1),0);w=dt.loc[x.index].values
  on=np.argmax(x.q.values<-10);full=np.argmax(x.q.values<-65)
  R.append((round(t[0],1),k[0].round(1),(w*m).sum().round(1),(100*(w*(s>.2)).sum()/(w*m).sum()).round(0),(100*(w*(s>.6)).sum()/(w*m).sum()).round(0),round(t[full]-t[on],2),x.q[x.k>4].mean().round(0)))
r=pd.DataFrame(R,columns=['t0','k0','sec','slip%','deep%','ramp_s','qmean']);print(r.to_string())
c=r.t0.between(296,337);print("cluster",r[c][['slip%','deep%','ramp_s','qmean']].mean().round(2).to_dict(),"others",r[~c][['slip%','deep%','ramp_s','qmean']].mean().round(2).to_dict())
print([c for c in d.columns if any(z in c.lower() for z in('roll','gyro','acc','head','yaw','pitch'))]);
for c_ in('roll','pitch','yaw'):
  if c_ in d: print(c_,d[c_].min(),d[c_].max())
