#include <math.h>
#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif
/* the real firmware file, path set by build.sh */
#include "hall_speed.c"
static hall_speed_state HS;static int hs_init=0;static const uint8_t hs_tab[8]={27,57,91,126,163,197,255,255};static int hs_skip=0;
/* bike + separate wheel with tyre grip + 7.00 Hall/PLL */
static double P_v=0,P_w=0,P_x=0,P_i=0,P_m=110,P_th=0,P_slope=0,P_mu=0.8,P_mw=2.5,P_fsq=0,P_fl=0,P_fn=0;static float ah=0,ahr=0,dtn=1,dtl=1,plp=0,pls=0;static int hp=-1;static double HA=0,HB=0;static double cf=0,cfth=0,cft=0,cfs=1;static unsigned rs=1;static float vfast=0,plast=0;static long tach=0;static float interp=500;
static const int tabv[6]={27,57,91,126,163,197};
static float nrm(float a){while(a>M_PI)a-=2*M_PI;while(a<-M_PI)a+=2*M_PI;return a;}
/* one sensor's edges move by LS degrees at 90 A */
static double P_drag=0;/* magnetic drag of the wheel, in motor amps */
static double LS=0,LSn=0;static double es(int k){return k%3==1?LSn*200/360:0;}
static int sect(double th){double a=fmod(th,2*M_PI);if(a<0)a+=2*M_PI;double u=a/(2*M_PI)*200;for(int k=0;k<6;k++){double lo=(tabv[k]+tabv[(k+5)%6]-(k==0?200:0))/2.0+es((k+5)%6),hi=(tabv[k]+tabv[(k+1)%6]+(k==5?200:0))/2.0+es(k);if((u>=lo&&u<hi)||(u-200>=lo&&u-200<hi)||(u+200>=lo&&u+200<hi))return k;}return 0;}
static lbm_value ext_plant(lbm_value*a,lbm_uint n){(void)n;double iset=lbm_dec_as_double(a[0]),T=lbm_dec_as_double(a[1]);double dt=1.0/15000,k=2.0/0.68733;
 for(int c=0;c<(int)(T/dt+0.5);c++){double we=P_w*k*23;P_th+=we*dt;double me=P_th/23.0;double ther=P_th+(HA*(sin(P_th+0.7)+0.6*sin(2*P_th+2.1))+HB*(sin(3*me+1)+sin(7*me+2)+sin(P_th+5*me)))*M_PI/180;LSn=LS*P_i/90;int hsv=sect(ther);int q=tabv[hsv];if(!hs_init){hall_speed_reset(&HS);hs_init=1;}hall_speed_update(&HS,hsv,hs_tab,(float)dt,P_i>-5.0);dtn+=dt;float now=q/200.0*2*M_PI;
  cft+=dt;if(hp>=0&&q!=hp){rs=rs*1103515245u+12345u;double ne=(((rs>>16)&1023)/511.5-1)*2.5*M_PI/180;double dth=P_th-cfth;cf=(dth+ne)/cft;cfs=dth>0?1:-1;cfth=P_th;cft=0;}else{double mx=1.1/fmax(cft,1e-5);if(fabs(cf)>mx)cf=mx*cfs;}if(hp<0){hp=q;ah=now;}else if(q!=hp){int d=q-hp;if(d>100)d-=200;else if(d<-100)d+=200;tach+=d>0?1:-1;if((d>0)==(dtl>0))dtl=d>0?dtn:-dtn;else dtl=-dtl;dtn=0;int av=(hp+d/2)%200;ah=av/200.0*2*M_PI;}
  hp=q;float rps=(M_PI/3)/dtl;
  if((M_PI/3)/fmaxf(fabsf(dtn),fabsf(dtl))*9.5493f<interp)ah=now;else{float d=nrm(ah-now);if(fabsf(d)<M_PI/6||(d>0)!=(rps>0))ah+=rps*dt;else ah-=d*0.01f;}
  ah=nrm(ah);float st=fmaxf(fabsf(rps)*9.5493f,interp)/60*2*M_PI*dt*1.5f;float d=nrm(ah-ahr);if(fabsf(d)<st)ahr=ah;else ahr+=d>0?st:-st;ahr=nrm(ahr);
  float aobs=ahr;{float er=fabsf(vfast*9.5493f);float bl=(er-3500)/1000;if(bl<0)bl=0;if(bl>1)bl=1;aobs=nrm(ahr+bl*nrm((float)fmod(P_th,2*M_PI)-ahr));}
  {float df=nrm(aobs-plast);plast=aobs;if(df>1.0472f)df=1.0472f;if(df<-1.0472f)df=-1.0472f;vfast+=0.01f*(df/(float)dt-vfast);}
  float e=nrm(aobs-plp);plp=nrm(plp+(pls+2000*e)*dt);pls+=30000*e*dt;
  P_i+=(iset-P_i)*dt*1000;double it=P_i*cos(nrm(ahr-P_th));
  double F=0.885*(it-(P_w>0.05?P_drag:P_w<-0.05?-P_drag:0))/0.3437;double N=0.55*P_m*9.81;double s=P_v-P_w;double ref=0.06*fmax(fabs(P_v),0.8);double sl=s/ref;double mu=P_mu*(fabs(sl)<1?sl:(sl>0?1:-1)*fmax(0.75,1-0.03*(fabs(sl)-1)));double Fx=mu*N;
  P_w+=(F+Fx)/P_mw*dt; double ac=-Fx/P_m+P_slope;double fr=0.06*dt;double nv=P_v+ac*dt;if(P_m>5){if(fabs(nv)<fr)nv=0;else nv-=nv>0?fr:-fr;}P_v=nv;P_x+=P_v*dt;
  P_fl+=(Fx-P_fl)*dt*60; double hf=Fx-P_fl; if(fabs(P_v)<0.7&&fabs(P_v)>0.02){P_fsq+=hf*hf;P_fn++;}}
 return lbm_enc_float(pls*9.5493f);}
static lbm_value ext_pget(lbm_value*a,lbm_uint n){(void)n;int w=lbm_dec_as_i32(a[0]);return lbm_enc_float(w==0?P_v:w==1?tach*0.0156469:w==2?P_x:w==3?P_i:w==4?P_w:w==6?vfast*9.5493f:w==8?cf*9.5493f:sqrt(P_fsq/fmax(P_fn,1)));}
static double hall_err(double th){double me=th/23.0;return th+(HA*(sin(th+0.7)+0.6*sin(2*th+2.1))+HB*(sin(3*me+1)+sin(7*me+2)+sin(th+5*me)))*M_PI/180;}
/* learn the Hall steps at 10 km/h for x seconds */
static void prelearn(double x){double th=0.3;hall_speed_reset(&HS);hs_init=1;for(int i=0;i<x*15000;i++){th+=1775/60.0*2*M_PI/15000;hall_speed_update(&HS,sect(hall_err(th)),hs_tab,1.0f/15000,true);}HS.sector=-1;HS.hist_len=0;HS.dir=0;}
static lbm_value ext_rpm_hall(lbm_value*a,lbm_uint n){(void)a;(void)n;return HS.ready?lbm_enc_float(HS.speed*9.5493f):ENC_SYM_NIL;}
static lbm_value ext_hall_steps(lbm_value*a,lbm_uint n){(void)a;(void)n;lbm_value r=ENC_SYM_NIL;r=lbm_cons(lbm_enc_i(HALL_SPEED_VERSION),r);r=lbm_cons(lbm_enc_i(HS.skips),r);r=lbm_cons(lbm_enc_i(HS.learned[0]),r);r=lbm_cons(lbm_enc_float(HS.scatter*57.2958f),r);for(int i=5;i>=0;i--)r=lbm_cons(lbm_enc_float(HS.width[i]*57.2958f),r);return r;}
static lbm_value ext_pset(lbm_value*a,lbm_uint n){(void)n;int w=lbm_dec_as_i32(a[0]);double x=lbm_dec_as_double(a[1]);if(w==0)P_v=P_w=x;if(w==1)P_m=x;if(w==2)P_slope=x;if(w==3)interp=x;if(w==4)P_mu=x;if(w==5)P_w=x;if(w==6)HA=x;if(w==7)HB=x;if(w==10)LS=x;if(w==9)prelearn(x);if(w==11)P_mw=x;if(w==12)P_drag=x;return ENC_SYM_TRUE;}
