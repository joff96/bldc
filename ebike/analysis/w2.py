import pandas as pd,numpy as np
d=pd.read_pickle('/tmp/simt/w.pkl')
for a,b in((296.3,299.4),(315.8,319),(327.4,330.3),(494.7,497.7),(401,408)):
  print(d[(d.t>a)&(d.t<b)][['t','k','q','duty_cycle','g']].round(1).to_string(index=False,header=False).replace('\n',' | ') );print()
def ana(d,name):
  d=d.reset_index(drop=True);k=d.k.values;q=d.q.values;t=d.t.values;n=len(d)
  true=false=0;F=[];TR=[]
  i=4;last=-9
  while i<n-6:
    pre=q[i-2:i].min()
    if q[i-1]<-40 and q[i]>0.65*q[i-1] and k[i]>4.5 and t[i]-last>.25:
      # still braking afterwards?
      post=q[i+1:i+7].min()
      if post<-35:
        hi=k[max(0,i-4):i+1].max();lo=k[i-1:i+3].min();aft=k[i:i+6].max()
        drop=(hi-lo)/hi;reb=(aft-lo)/hi
        sl=(reb>.12) or drop>.35
        (TR if sl else F).append((round(t[i],1),round(hi,1),round(lo,1),round(aft,1),round(q[i-1]),round(q[i:i+3].max())))
        last=t[i]
    i+=1
  B=(q<-3)&(k>5);dur=(np.diff(t,prepend=t[0])*B).sum()
  full=B&(q<-70);print(name,"brake s>5kmh",round(dur,1),"slip cuts",len(TR),"no-visible-slip cuts",len(F),"per s",round(len(F)/max(dur,1),2),"share at>=70A",round((full.sum()/max(B.sum(),1)),2))
  return TR,F
T,F=ana(d,"v7 today");print("slips",T);print("no slip",F)
import glob
for f,n in((glob.glob('/mnt/user-data/uploads/db440620*')[0],"v6"),(glob.glob('/mnt/user-data/uploads/3fa8ce11*')[0],"v5")):
  x=pd.read_csv(f,sep=';');x['t']=x.ms_today/1000-x.ms_today.iloc[0]/1000;x['k']=x.erpm/177.526;x['q']=x.q_axis_current;ana(x,n)
lo=np.array([a[2] for a in T]);hi=np.array([a[1] for a in T]);print("lowest wheel/bike median",np.median(lo/hi).round(2),"near lock (<25%)",(lo/hi<.25).sum(),"of",len(T))
# full-brake decel by wheel over runs with no slip
s=(d.q<-70);g=(s!=s.shift()).cumsum();A=[]
for _,x in d[s].groupby(g[s]):
  if len(x)>8 and x.k.min()>4: A.append(-np.polyfit(x.t,x.k/3.6,1)[0])
print("grip decel at >=70A m/s2",np.round(A,2))
fu=(d.q>20)&(d.k>14);print("drive iin at full",d.current_in[fu].quantile([.5,.9,.99]).round(1).tolist(),"V<45",(d.input_voltage<45).mean().round(3))
co=(d.q>.2)&(d.q<2.5)&(d.k>9);print("coast A",d.q[co].median(),"at",d.k[co].median())
