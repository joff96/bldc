import pandas as pd,numpy as np,sys
d=pd.read_csv(sys.argv[1],sep=';');d.columns=[c.strip() for c in d.columns];d=d.dropna(axis=1,how='all')
t=d['T'].values.astype(float);print(d.shape,"T",t[0],t[-1],"dt",np.unique(np.round(np.diff(t),7))[:5]);print(d.describe().T.round(3).to_string())
dt=np.median(np.diff(t));dt=dt if dt<0.01 else dt/1000;fs=1/dt;n=len(d);print("fs",fs,"span ms",n*dt*1000)
ph=np.unwrap(np.radians(d.Phase.values.astype(float)));f=np.polyfit(np.arange(n)*dt,ph,1)[0]/2/np.pi;print("elec Hz",f,"kmh",abs(f)*60/177.526)
I=[d.I1.values,d.I2.values,d.I3.values];I=[x.astype(float) for x in I];print("sum mean",np.mean(sum(I)),"sum rms",np.std(sum(I)),"offs",[x.mean().round(2) for x in I],"rms",[x.std().round(2) for x in I])
a=(2*I[0]-I[1]-I[2])/3;b=(I[1]-I[2])/np.sqrt(3)
c=a+1j*b
best=None
for s in(1,-1):
  z=c*np.exp(-1j*s*ph);print("dir",s,"mean dq",z.mean().round(2),"std",z.std().round(2))
  if best is None or abs(z.mean())>abs(best[1].mean()):best=(s,z)
s,z=best;D=z.real;Q=z.imag
w=np.hanning(n);fr=np.fft.rfftfreq(n,dt)
def peaks(x,name,k=14):
  X=np.abs(np.fft.rfft((x-np.polyval(np.polyfit(np.arange(n),x,2),np.arange(n)))*w))/w.sum()*2;P=[(X[i],fr[i]) for i in range(1,len(X)-1) if X[i]>X[i-1] and X[i]>=X[i+1]];P.sort(reverse=True)
  print(name,[(round(q,1),round(q/abs(f),2),round(m,2)) for m,q in P[:k]])
peaks(Q,"q: Hz, order, A");peaks(D,"d");peaks(I[0],"I1")
if 'I_tot' in d: peaks(d.I_tot.values.astype(float),"Itot")
# windows
for i in range(0,n,n//8):
  sl=slice(i,i+n//8);pf=np.polyfit(np.arange(n)[sl]*dt,ph[sl],1)[0]/2/np.pi;print(i,"Q",Q[sl].mean().round(1),"sd",Q[sl].std().round(1),"D",D[sl].mean().round(1),"sd",D[sl].std().round(1),"f",round(pf,1))
dp=np.diff(ph);print("phase step mean/sd/min/max deg",np.degrees([dp.mean(),dp.std(),dp.min(),dp.max()]).round(2))
st=d.Status.values.astype(int);print("hall seq",[int(x) for x in ((st>>3)&7)[:60]])
np.save('/tmp/simt/z.npy',np.c_[t,D,Q,ph])
import matplotlib;matplotlib.use('Agg');import matplotlib.pyplot as p
fig,ax=p.subplots(4,1,figsize=(14,13));T=np.arange(n)*dt*1000
for x in I:ax[0].plot(T,x,lw=.9)
ax[1].plot(T,Q,label='q');ax[1].plot(T,D,label='d');ax[1].legend()
ax[2].plot(T,np.degrees(ph-np.polyval(np.polyfit(T,ph,1),T)));ax[2].set_title('phase deviation deg')
X=np.abs(np.fft.rfft((Q-Q.mean())*w))/w.sum()*2;Y=np.abs(np.fft.rfft((D-D.mean())*w))/w.sum()*2;ax[3].plot(fr,X);ax[3].plot(fr,Y);p.tight_layout();p.savefig('/tmp/simt/s.png',dpi=70)
