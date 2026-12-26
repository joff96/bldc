import numpy as np,pandas as pd,sys
exec(open('/tmp/simt/s.py').read().split("best=None")[0].replace("print(","(lambda *a:None)("))
k=np.arange(n)*dt
# refine freq + smooth angle: cubic trend
tr=np.polyfit(k,ph,3);th=np.polyval(tr,k);dev=np.degrees(ph-th)
H=lambda x,orders:dict(zip(orders,np.linalg.lstsq(np.exp(1j*np.outer(th,orders)),x,rcond=None)[0]))
o=list(range(-8,9))
h=H(dev.astype(complex),[m for m in o])
print("reported angle wobble deg (amp):",{m:round(2*abs(h[m]),2) for m in range(1,9)},"dc",h[0].real.round(2))
hc=H(c,list(range(-13,14)));print("current vector harmonics A:",{m:round(abs(v),2) for m,v in hc.items() if abs(v)>0.15})
z=c*np.exp(-1j*th);z*=np.exp(-1j*(np.angle(z.mean())-np.pi/2))
hq=H(z.imag.astype(complex),o);hd=H(z.real.astype(complex),o)
print("TRUE-frame q ripple A:",{m:round(2*abs(hq[m]),2) for m in range(1,9)},"mean",hq[0].real.round(2)," sd",z.imag.std().round(2))
print("TRUE-frame d ripple A:",{m:round(2*abs(hd[m]),2) for m in range(1,9)})
print("fw-frame mean angle vs q axis",np.degrees(np.angle((c*np.exp(-1j*ph)).mean())-np.pi/2).round(2))
off=[hc[0]];print("DC vector",hc[0].round(2),"-> phases",(hc[0].real).round(2),((-hc[0].real+np.sqrt(3)*hc[0].imag)/2).round(2),((-hc[0].real-np.sqrt(3)*hc[0].imag)/2).round(2))
ph1=np.degrees(np.angle(hq[1]));res=z.imag-sum((hq[m]*np.exp(1j*m*th)).real for m in o);print("non-harmonic q resid sd",res.std().round(2))
X=np.abs(np.fft.rfft((res-res.mean())*np.hanning(n)))/np.hanning(n).sum()*2;fr=np.fft.rfftfreq(n,dt);i=np.argsort(X)[::-1][:8];print("resid peaks",[(fr[j].round(0),X[j].round(2)) for j in i]);print("low freq <90Hz max",X[(fr>8)&(fr<90)].max().round(2))
# phase gain mismatch
for x,nm in zip(I,("I1","I2","I3")):
  hh=H(x.astype(complex),[-3,-2,-1,0,1,2,3]);print(nm,"dc",hh[0].real.round(2),"fund",(2*abs(hh[1])).round(2),"2nd",(2*abs(hh[2])).round(2))
print("speeds: 1x Hz at 30/36/40:",[round(v*177.526/60,0) for v in(30,36.1,40)])
