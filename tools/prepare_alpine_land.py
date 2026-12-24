import math
import os
import re
import struct
import subprocess
import sys

import numpy as np
from scipy import ndimage

WORK, CATALOG, OUT = sys.argv[1:4]
PEAK = 980
CELL, SIDE = 4.0, 2048

SOURCE = r"""
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>
#include <dispatch/dispatch.h>
typedef float F;
static double hsh(int x,int y,int s){unsigned v=(unsigned)x*374761393u+(unsigned)y*668265263u+(unsigned)s*1274126177u;v=(v^(v>>13))*1274126177u;return ((v^(v>>16))&0xFFFFFF)/16777215.0;}
static double val(double x,double y,int s){double fx=floor(x),fy=floor(y);int ix=fx,iy=fy;double tx=x-fx,ty=y-fy;double sx=tx*tx*tx*(tx*(tx*6-15)+10),sy=ty*ty*ty*(ty*(ty*6-15)+10);
 double a=hsh(ix,iy,s),b=hsh(ix+1,iy,s),c=hsh(ix,iy+1,s),d=hsh(ix+1,iy+1,s);double l=a+(b-a)*sx,h=c+(d-c)*sx;return (l+(h-l)*sy)*2-1;}
static double fbm(double x,double y,int o,int s){double t=0,w=.5,f=1;for(int i=0;i<o;i++){t+=val(x*f,y*f,s+i*17)*w;w*=.5;f*=2.03;}return t;}
static double ridge(double x,double y,int o,int s){double t=0,w=.5,f=1,p=1;for(int i=0;i<o;i++){double n=1-fabs(val(x*f,y*f,s+i*17));n*=n;t+=n*w*p;p=n;w*=.5;f*=2.07;}return t;}
static double ss(double a,double b,double v){double t=(v-a)/(b-a);t=t<0?0:t>1?1:t;return t*t*(3-2*t);}
static double mix(double a,double b,double t){return a+(b-a)*t;}
static int LN;static double *lx,*ly,*lh,*la,*lfx,*lfy;static double LEN;
typedef struct{double d,a,s,h,w;}Near;
static Near nearest(double x,double y){Near n;double b=1e18;int bi=0;double sw=0,sh=0;for(int i=0;i<LN;i++){double dx=lx[i]-x,dy=ly[i]-y,q=dx*dx+dy*dy;if(q<b){b=q;bi=i;}double k=1/(q+9);k=k*k*k;sw+=k;sh+=k*lh[i];}
 n.d=sqrt(b);n.a=la[bi];n.h=lh[bi];n.w=sh/sw;double rx=lfy[bi],ry=-lfx[bi];n.s=((x-lx[bi])*rx+(y-ly[bi])*ry)>=0?1:-1;return n;}
static double tab(const double *t,int n,double a){for(int i=0;i<n-1;i++){if(a>=t[i*2]&&a<=t[i*2+2]){double u=(a-t[i*2])/(t[i*2+2]-t[i*2]);u=u*u*(3-2*u);return mix(t[i*2+1],t[i*2+3],u);}}return t[n*2-1];}
static const double outT[]={0,-.3, 140,-.3, 200,1.2, 232,3, 385,3, 400,.6, 455,.6, 475,2, 560,0, 580,-13, 612,-12, 634,-6, 654,2, 676,9, 700,12, 742,12, 772,3.5, 790,3.5, 818,11, 872,13, 905,8, 945,3.6, 985,4.2, 1040,7, 1090,10.5, 1128,12, 1268,13, 1296,7, 1322,-3, 1346,-12, 1410,-12, 1440,1.5, 1492,1.5, 1515,-7, 1610,-5, 1650,-.6, 1840,-.3};
static const double inT[]={0,-.4, 140,-.4, 225,-2.2, 250,-5.5, 375,-6.5, 400,-1, 460,-1, 480,0, 640,0, 700,-6, 760,-13, 800,-19, 868,-19, 900,-11, 940,-12, 985,-15, 1110,-15, 1135,-17, 1260,-17, 1300,-13, 1345,-10, 1400,-9, 1430,-3, 1490,-4, 1520,-6, 1610,-4, 1650,-1.2, 1840,-.4};
static double lakeD(double x,double y){double ang=atan2(y+92,x+38);double r=1+.22*val(cos(ang)*1.7+9,sin(ang)*1.7+3,5)+.10*val(cos(ang)*4,sin(ang)*4,8);double ex=(x+38)/(118*r),ey=(y+92)/(60*r);double q=sqrt(ex*ex+ey*ey);return (q-1)*70;}
static double cascade(double x,double y){return y-(99+9*val(x/21.,1.7,3)+4*val(x/8.5,8.7,4)+.22*(x-150)*(x>150?1:-.35)+5*exp(-(x-150)*(x-150)/60.));}
static double design(double x,double y,double far,Near *out){
 Near n=nearest(x,y);if(out)*out=n;
 int inside=n.s<0;double cut=inside?tab(inT,sizeof inT/16,n.a):tab(outT,sizeof outT/16,n.a);
 double base=n.w;
 double H;
 double wob=fbm(x/38,y/38,4,31);
 if(inside){
  double dl=lakeD(x,y);
  double t=n.d/(n.d+fmax(dl,0.01));
  double p=pow(1-t,base>22?2.5:1.7+.8*ss(12,22,base));
  double valley=-2.6+(base+2.6)*p + wob*5*ss(20,60,n.d)*ss(0,40,dl);
  if(dl<0)valley=-2.6+dl*.10;
  if(x>98&&y>48&&y<166){
   double c=cascade(x,y);double floor_=13.6+(y-58)*.055+ (x-150)*.02 - ss(125,96,x)*6;double fy=y-(y-cascade(150,y)-11.5);floor_-=1.9*exp(-((x-150)*(x-150)/62.+(fy)*(fy)/30.));double lip=33.0+(y-105)*.10+(x-150)*.03+5.5*val(x/13.,4.4,9)+2.*val(x/5.,2.4,19)-3.2*exp(-(x-150)*(x-150)/22.);
   double g=mix(floor_,lip,ss(-2.6,2.2,c));g+=wob*3*ss(20,40,n.d);
   double w=ss(98,128,x)*ss(48,64,y);valley=mix(valley,g,w);
  }
  double near=base+cut;
  H=mix(near,valley,ss(20,62,n.d));
  if(x>98&&y>48&&y<166) H=mix(H,valley,ss(98,128,x)*ss(50,70,y)*ss(16,30,n.d));
 }else{
  double e=-1e9;
  double qe=(x-232)*(1+.3*fbm(x/120,y/120,3,61));double me=24+58*(1-exp(-fmax(0,qe)*.62/58))+.10*fmax(0,qe);me*=ss(-150,-20,y+ (x-300)*.25);me=mix(-.3,me,ss(-175,-70,y+(x-300)*.25));
  double qn=(y-192)*(1+.3*fbm(x/120,y/120,3,67));double mn=40+62*(1-exp(-fmax(0,qn)*.72/62))+.10*fmax(0,qn);mn=mix(-.3,mn,ss(-330,-140,x-(y-190)*.30));
  double hill=-.3+ (6+22*ss(250,420,-y))*ss(210,330,-y)*(.6+.8*fmax(0,fbm(x/110,y/110,3,71)+.35));
  double west=-.3+ 3*fmax(0,wob+.2) + 14*ss(-400,-470,x)*fmax(0,fbm(x/90,y/90,3,73)+.4);
  e=-.3; if(x>150||y>-140) { if(x>215&&me>e)e=me; }
  if(y>165&&mn>e)e=mn;
  double low=y<-190?hill:(x<-200?west:-.3);
  if(low>e)e=low;
  if(x>225&&y>170)e=fmax(e,fmin(me,mn)+.35*fmin(me-20>0?me-20:0,mn-36>0?mn-36:0));
  e+=wob*7*ss(24,90,n.d)*(e>4?1:.18);
  double near=base+cut;
  double open=ss(19,64,n.d);
  H=mix(near,e,open);
  if(n.a>225&&n.a<580&&x<215&&n.d<45){H=mix(base+(n.a<470?fmin(cut,3):0)*0,e<base?base:base,1);
    if(y<-60)H=mix(H,mix(base,1.5+ (x-150)*.02,ss(18,60,n.d)),ss(-60,-120,y));}
 }
 return H;
}

static double seg(double x,double y,const double*p,int n){double b=1e18;for(int i=0;i<n-1;i++){double ax=p[i*2],ay=p[i*2+1],bx=p[i*2+2],by=p[i*2+3],dx=bx-ax,dy=by-ay,t=((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy);t=t<0?0:t>1?1:t;double qx=ax+dx*t-x,qy=ay+dy*t-y,q=qx*qx+qy*qy;if(q<b)b=q;}return sqrt(b);}
static const double valW[]={-420,-60,-900,-240,-1500,-640,-2400,-900,-4200,-1500};
static const double valS[]={-60,-430,500,-820,1300,-1500,2300,-2300,4200,-3300};
static double spine(double x,double y,const double*p,int n,double w){double b=0;for(int i=0;i<n-1;i++){double ax=p[i*3],ay=p[i*3+1],dx=p[i*3+3]-ax,dy=p[i*3+4]-ay,t=((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy);t=t<0?0:t>1?1:t;double qx=ax+dx*t-x,qy=ay+dy*t-y,h=mix(p[i*3+2],p[i*3+5],t),q=(qx*qx+qy*qy)/(w*w*(.45+.55*h));b=fmax(b,h*exp(-q));}return b;}
static const double east[]={1500,1050,.42,1780,760,.80,1950,380,1.42,2080,-60,.95,2200,-420,.55};
static const double north[]={420,1980,.62,900,1720,.72,1250,1450,1.12,1560,1360,.70};
static const double crown[]={-1180,1560,.40,-820,1720,.86,-520,1800,.58,-120,1700,.46,330,1500,.44};
static const double west[]={-2350,900,.62,-2280,480,.95,-2050,80,.70,-1900,-420,.42};
static const double massif[]={-2250,-1500,.70,-1700,-1720,1.30,-1250,-1930,1.02,-820,-1900,.62,-420,-2150,.48};
static const double south[]={350,-2750,.58,980,-2800,.88,1500,-2620,.66,2300,-1900,.50,2500,-1250,.62};
static const double foot[]={-1550,-820,.14,-1050,-1180,.17,-520,-1420,.13,60,-1500,.12};
static double uplift(double x,double y){
 double vx=x+260*fbm(x/900,y/900,3,201),vy=y+260*fbm(x/900,y/900,3,207);
 double v=fmin(seg(vx,vy,valW,5),seg(vx,vy,valS,5));
 double r=sqrt(x*x+(y+15)*(y+15));
 double u=ss(140,900,v)*ss(520,1500,r);
 double ne=ss(-.55,.5,(x*.62+y*.78)/fmax(r,1));
 u*=mix(.34,1.0,ne);
 u*=.62+1.5*fmax(-.3,fbm(x/900,y/900,4,211));
 double qx=x+130*fbm(x/420,y/420,3,221),qy=y+130*fbm(x/420,y/420,3,227);
 double peaks=fmax(spine(qx,qy,east,5,470),fmax(spine(qx,qy,north,4,400),fmax(spine(qx,qy,crown,5,360),fmax(spine(qx,qy,west,4,420),fmax(spine(qx,qy,massif,5,470),fmax(spine(qx,qy,south,5,430),spine(qx,qy,foot,4,240)))))));
 u=(fmax(u*.75,0)+peaks*1.02)*ss(520,1080,r);
 return fmax(0,u);
}
static F cubic(const F*g,int N,double fx,double fy){int ix=floor(fx),iy=floor(fy);double tx=fx-ix,ty=fy-iy,r=0;for(int j=-1;j<3;j++){double wy=j==-1?((-.5*ty+1)*ty-.5)*ty:j==0?((1.5*ty-2.5)*ty*ty+1):j==1?((-1.5*ty+2)*ty+.5)*ty:(.5*ty-.5)*ty*ty;int yy=iy+j;yy=yy<0?0:yy>N-1?N-1:yy;for(int i=-1;i<3;i++){double wx=i==-1?((-.5*tx+1)*tx-.5)*tx:i==0?((1.5*tx-2.5)*tx*tx+1):i==1?((-1.5*tx+2)*tx+.5)*tx:(.5*tx-.5)*tx*tx;int xx=ix+i;xx=xx<0?0:xx>N-1?N-1:xx;r+=wx*wy*g[yy*N+xx];}}return r;}
static F*hard;
static void fastscape(F*z,const F*U,const unsigned char*fix,int N,double cell,int steps,double K,double m,double dt,double Kd){
 int M=N*N;int*rec=malloc(M*4),*nd=malloc((M+1)*4),*don=malloc(M*4),*st=malloc(M*4);F*A=malloc(M*4),*len=malloc(M*4),*q=malloc(M*4);
 static const int di[8]={1,1,0,-1,-1,-1,0,1},dj[8]={0,1,1,1,0,-1,-1,-1};
 for(int s=0;s<steps;s++){
  dispatch_apply(N,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<N;i++){int k=j*N+i;rec[k]=k;len[k]=1;if(fix[k])continue;double best=0;for(int d=0;d<8;d++){int a=i+di[d],b=(int)j+dj[d];if(a<0||b<0||a>=N||b>=N)continue;double L=cell*((d&1)?1.41421356:1),g=(z[k]-z[b*N+a])/L;if(g>best){best=g;rec[k]=b*N+a;len[k]=L;}}}});
  memset(nd,0,(M+1)*4);for(int k=0;k<M;k++)if(rec[k]!=k)nd[rec[k]+1]++;for(int k=0;k<M;k++)nd[k+1]+=nd[k];
  int*pos=malloc(M*4);memcpy(pos,nd,M*4);for(int k=0;k<M;k++)if(rec[k]!=k)don[pos[rec[k]]++]=k;free(pos);
  int c=0,h=0;for(int k=0;k<M;k++)if(rec[k]==k)st[c++]=k;while(h<c){int k=st[h++];for(int d=nd[k];d<nd[k+1];d++)st[c++]=don[d];}
  for(int k=0;k<M;k++)A[k]=cell*cell;for(int t=M-1;t>=0;t--){int k=st[t];if(rec[k]!=k)A[rec[k]]+=A[k];}
  for(int t=0;t<M;t++){int k=st[t];if(fix[k])continue;z[k]+=U[k]*dt;int r=rec[k];if(r!=k){double f=K*hard[k]*dt*pow(A[k],m)/len[k];z[k]=(z[k]+f*z[r])/(1+f);}}
  dispatch_apply(N,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<N;i++){int k=j*N+i;q[k]=z[k];if(fix[k]||i<1||(int)j<1||i>N-2||(int)j>N-2)continue;double l=z[k-1]+z[k+1]+z[k-N]+z[k+N]-4*z[k];q[k]=z[k]+Kd*l;}});
  memcpy(z,q,M*4);
 }
 free(rec);free(nd);free(don);free(st);free(A);free(len);free(q);
}
static void thermal(F*z,const unsigned char*fix,int N,double cell,int n,double T){
 F*q=malloc(N*N*4);static const int di[8]={1,1,0,-1,-1,-1,0,1},dj[8]={0,1,1,1,0,-1,-1,-1};
 for(int s=0;s<n;s++){dispatch_apply(N,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<N;i++){int k=j*N+i;double g=0;if(i>0&&(int)j>0&&i<N-1&&(int)j<N-1&&!fix[k]){double t=T*(.82+.5*hsh(i/40,(int)j/40,0)*0+.36*hard[k]/(1+hard[k]));for(int d=0;d<8;d++){double L=cell*((d&1)?1.41421356:1),h=z[k+di[d]+dj[d]*N]-z[k];if(h>t*L)g+=(h-t*L)*.09;else if(h<-t*L)g+=(h+t*L)*.09;}}q[k]=z[k]+g;}});memcpy(z,q,N*N*4);}
 free(q);}
static double box(double x,double y){double a=fmax(fmax(-223.4-x,x-223.4),fmax(-199.5-y,y-199.5));return a;}
static void droplets(F*z,const F*soft,int N,int count,int life,double cap,double er,double dep,int seed){
 unsigned long long st=seed*0x9E3779B97F4A7C15ull+1;
 #define RND ({st^=st<<13;st^=st>>7;st^=st<<17;(double)(st>>11)/9007199254740992.0;})
 for(int c=0;c<count;c++){double x=RND*(N-3)+1,y=RND*(N-3)+1,dx=0,dy=0,v=1,w=1,s=0;for(int l=0;l<life;l++){int ix=x,iy=y;double u=x-ix,t=y-iy;int k=iy*N+ix;double a=z[k],b=z[k+1],e=z[k+N],d=z[k+N+1];double gx=(b-a)*(1-t)+(d-e)*t,gy=(e-a)*(1-u)+(d-b)*u,h=a*(1-u)*(1-t)+b*u*(1-t)+e*(1-u)*t+d*u*t;dx=dx*.05-gx*.95;dy=dy*.05-gy*.95;double q=sqrt(dx*dx+dy*dy);if(q<1e-5)break;dx/=q;dy/=q;x+=dx;y+=dy;if(x<1||y<1||x>N-3||y>N-3)break;int jx=x,jy=y;double u2=x-jx,t2=y-jy;int k2=jy*N+jx;double h2=z[k2]*(1-u2)*(1-t2)+z[k2+1]*u2*(1-t2)+z[k2+N]*(1-u2)*t2+z[k2+N+1]*u2*t2,dh=h2-h;double C=fmax(-dh,.01)*v*w*cap;double am;if(s>C||dh>0){am=dh>0?fmin(dh,s):(s-C)*dep;s-=am;}else{am=-fmin((C-s)*er,-dh);am*=soft[k];s-=am;}
  z[k]+=am*(1-u)*(1-t);z[k+1]+=am*u*(1-t);z[k+N]+=am*(1-u)*t;z[k+N+1]+=am*u*t;v=sqrt(fmax(.01,v*v-dh*4));w*=.985;}}
}
static void relax(F*z,const F*keep,int N,int n){F*q=malloc(N*N*4);for(int s=0;s<n;s++){dispatch_apply(N,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<N;i++){int k=j*N+i;q[k]=z[k];if(i<1||(int)j<1||i>N-2||(int)j>N-2)continue;double l=(z[k-1]+z[k+1]+z[k-N]+z[k+N])*.25-z[k];q[k]=z[k]+l*.8*(1-keep[k]);}});memcpy(z,q,N*N*4);}free(q);}
int main(int argc,char**argv){
 FILE*f=fopen("lap.bin","rb");fread(&LN,4,1,f);double*b=malloc(LN*6*8);fread(b,8,LN*6,f);fclose(f);
 lx=malloc(LN*8);ly=malloc(LN*8);lh=malloc(LN*8);la=malloc(LN*8);lfx=malloc(LN*8);lfy=malloc(LN*8);
 for(int i=0;i<LN;i++){lx[i]=b[i*6];ly[i]=b[i*6+1];lh[i]=b[i*6+2];la[i]=b[i*6+3];lfx[i]=b[i*6+4];lfy[i]=b[i*6+5];}
 int old=argc>2;F*prev=0;int W=2048;double cw=4;F*Z=malloc(W*W*4);
 if(old){prev=malloc(1024*1024*4);f=fopen("design.f32","rb");fread(prev,4,1024*1024,f);fclose(f);f=fopen("world.f32","rb");fread(Z,4,W*W,f);fclose(f);}else{
 F*U=malloc(W*W*4),*G=malloc(W*W*4);unsigned char*X=calloc(W*W,1);
 dispatch_apply(W,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<W;i++){double x=(i+.5-W/2)*cw,y=((int)j+.5-W/2)*cw;int k=j*W+i;double bx=box(x,y);
   double v=fmin(seg(x,y,valW,5),seg(x,y,valS,5));
   double rr=sqrt(x*x+y*y),nn=ss(-.15,.45,(x*.62+y*.78)/fmax(rr,1));double base=-.3+ .02*fmax(0,v-120)+ 70*nn*ss(100,500,v)*ss(1600,500,rr)+ (6+30*ss(300,900,v))*fabs(fbm(x/300,y/300,5,91))*ss(60,300,v);
   double g=bx<330?design(x,y,0,0):0;G[k]=g;
   Z[k]=bx<330?mix(g,base,ss(200,330,bx)):base;U[k]=uplift(x,y);
   if((bx<150&&(y<120||x<-200)&&x<380)||v<70+30*fbm(x/200,y/200,2,5)||i<2||(int)j<2||i>W-3||(int)j>W-3){X[k]=1;if(bx>=330||v<70)Z[k]=bx<330?Z[k]:-.3;}
 }});
 hard=malloc(W*W*4);dispatch_apply(W,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<W;i++){double x=(i+.5-W/2)*cw,y=((int)j+.5-W/2)*cw;hard[j*W+i]=exp(2.4*fbm(x/420,y/420,5,401));}});
 fastscape(Z,U,X,W,cw,340,2.1e-2,.52,1.0,.11);
 double mx=0;for(int k=0;k<W*W;k++)if(Z[k]>mx)mx=Z[k];printf("raw peak %.1f\n",mx);
 double gain=argc>1?atof(argv[1])/mx:1;
 dispatch_apply(W*W/4096,DISPATCH_APPLY_AUTO,^(size_t c){for(int k=c*4096;k<(int)(c+1)*4096;k++){Z[k]=Z[k]<=0?Z[k]:Z[k]*gain;}});
 thermal(Z,X,W,cw,90,1.02);
 F*soft=malloc(W*W*4);for(int k=0;k<W*W;k++)soft[k]=X[k]?.0:1;
 droplets(Z,soft,W,3000000,60,4,.25,.25,3);
 dispatch_apply(W,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<W;i++){int k=j*W+i;double x=(i+.5-W/2)*cw,y=((int)j+.5-W/2)*cw,bx=box(x,y);if(bx<330)Z[k]=mix(G[k],Z[k],ss(150,330,bx));}});
 }
 int N=1024;F*H=malloc(N*N*4),*D=malloc(N*N*4),*keep=malloc(N*N*4),*sf=malloc(N*N*4);
 dispatch_apply(N,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<N;i++){double x=-512+i+.5,y=-512+(int)j+.5;Near n;int k=j*N+i;double g=design(x,y,0,&n);double bx=box(x,y);double w=prev?prev[k]:cubic(Z,W,x/cw+W/2-.5,y/cw+W/2-.5);H[k]=mix(g,w,prev?ss(90,130,bx):ss(130,240,bx));D[k]=n.d*n.s;keep[k]=1-.97*ss(11,40,n.d);if(x>98&&x<206&&y>60&&y<130)keep[k]=1;sf[k]=ss(13,34,n.d)*(lakeD(x,y)<2?0:1)*.8*(x>98&&x<206&&y>60&&y<130?0:1);}});
 relax(H,keep,N,60);
 dispatch_apply(N,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<N;i++){double x=i-511.5,y=(int)j-511.5;int k=j*N+i;double a=fabs(D[k]);double s=ss(14,40,a);double r=ridge(x/34,y/34,4,301)-.45;double slope=0;if(i>1&&i<N-2&&(int)j>1&&(int)j<N-2){double gx=H[k+1]-H[k-1],gy=H[k+N]-H[k-N];slope=sqrt(gx*gx+gy*gy)*.5;}keep[k]=r*s*(1.2+7*ss(.25,.9,slope))*(lakeD(x,y)<4?.1:1)*(x>98&&x<206&&y>60&&y<130?.12:1)*(old?1-ss(110,150,box(x,y)):1);}});
 for(int k=0;k<N*N;k++)H[k]+=keep[k];
 droplets(H,sf,N,900000,70,3,.22,.3,9);
 f=fopen("design.f32","wb");fwrite(H,4,N*N,f);fwrite(D,4,N*N,f);fclose(f);
 dispatch_apply(W,DISPATCH_APPLY_AUTO,^(size_t j){for(int i=0;i<W;i++){double x=(i+.5-W/2)*cw,y=((int)j+.5-W/2)*cw;if(fabs(x)<500&&fabs(y)<500)Z[j*W+i]=cubic(H,N,x+511.5,y+511.5);}});
 f=fopen("world.f32","wb");fwrite(Z,4,W*W,f);fclose(f);
 return 0;}
"""


def lap():
    text = open(CATALOG).read()
    text = text[text.index("id: 1, name"):text.index("id: 2, name")]
    text = text[text.index("controls:"):]
    points = np.array([[float(v) for v in m] for m in re.findall(r"\[(-?[\d.]+), (-?[\d.]+), (-?[\d.]+)\]", text)])
    count = len(points)
    spans = [math.hypot(*(points[(i + 1) % count] - points[i])[:2]) for i in range(count)]
    tangents = [((points[i] - points[i - 1]) / spans[i - 1] * spans[i] + (points[(i + 1) % count] - points[i]) / spans[i] * spans[i - 1]) / (spans[i - 1] + spans[i]) for i in range(count)]
    line = []
    for i in range(count):
        j, steps = (i + 1) % count, max(2, int(spans[i]))
        for step in range(steps):
            t = step / steps
            line.append(points[i] * (2 * t ** 3 - 3 * t * t + 1) + tangents[i] * spans[i] * (t ** 3 - 2 * t * t + t) + points[j] * (3 * t * t - 2 * t ** 3) + tangents[j] * spans[i] * (t ** 3 - t * t))
    line = np.array(line + line[:1])
    along = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(line[:, :2], axis=0).T))])
    length = along[-1]

    def at(distance):
        return np.array([np.interp(distance % length, along, line[:, k]) for k in range(3)])
    rows = []
    for metre in range(int(length)):
        here, way = at(metre), at(metre + 2) - at(metre - 2)
        rows.append([*here, metre, way[0] / math.hypot(way[0], way[1]), way[1] / math.hypot(way[0], way[1])])
    return struct.pack("<i", len(rows)) + np.array(rows, "<f8").tobytes()


def noise(x, y, size, octaves, seed):
    rng = np.random.default_rng(seed)
    total = np.zeros_like(x)
    for octave in range(octaves):
        table = rng.random((256, 256))
        u, v = np.mod(x / size * 2 ** octave, 256), np.mod(y / size * 2 ** octave, 256)
        c, r = u.astype(int), v.astype(int)
        d, e = (c + 1) % 256, (r + 1) % 256
        s, t = u - c, v - r
        s, t = s * s * (3 - 2 * s), t * t * (3 - 2 * t)
        total += (table[r, c] * (1 - s) * (1 - t) + table[r, d] * s * (1 - t) + table[e, c] * (1 - s) * t + table[e, d] * s * t - 0.5) * 0.5 ** octave
    return total


def carve():
    height = np.fromfile(f"{WORK}/world.f32", "<f4").reshape(SIDE, SIDE).astype(np.float32)
    axis = (np.arange(SIDE) + 0.5 - SIDE / 2) * CELL
    x, y = np.meshgrid(axis, axis)
    share = np.clip((np.hypot(x, y) - 330) / 420, 0, 1)
    height += (ndimage.gaussian_filter(height, 1.0) - height) * share
    for _ in range(60):
        bend = (np.roll(height, 1, 0) + np.roll(height, -1, 0) + np.roll(height, 1, 1) + np.roll(height, -1, 1)) / 4 - height
        height += np.where(bend > 0, bend * 0.9, bend * 0.03) * share
    height = height.astype(np.float32)
    form = ndimage.gaussian_filter(height, 3)
    gy, gx = np.gradient(form, CELL)
    steep = np.hypot(gx, gy)
    crest = np.clip((height - ndimage.gaussian_filter(height, 9)) / 16, -1, 1)
    spread = noise(x, y, 520, 4, 31)
    line = 215 + 190 * noise(x, y, 700, 4, 41)
    snow = np.clip((height - line) / 90, 0, 1)
    ribs = np.clip((steep - 1.10 + crest * 0.46 + spread * 0.36) / 0.16, 0, 1)
    np.save(f"{WORK}/form.npy", np.stack([height, snow * (1 - ribs), np.clip((height - line + 95) / 70, 0, 1)]).astype(np.float32))


if __name__ == "__main__":
    os.makedirs(WORK, exist_ok=True)
    open(f"{WORK}/lap.bin", "wb").write(lap())
    open(f"{WORK}/land.c", "w").write(SOURCE)
    subprocess.run(["/usr/bin/clang", "-O3", "-ffast-math", "-fblocks", "-o", "land", "land.c"], cwd=WORK, check=True)
    subprocess.run(["./land", str(PEAK)], cwd=WORK, check=True)
    subprocess.run(["./land", str(PEAK), "local"], cwd=WORK, check=True)
    fine = np.fromfile(f"{WORK}/design.f32", "<f4").reshape(2, 1024, 1024)[0]
    away = np.abs(np.fromfile(f"{WORK}/design.f32", "<f4").reshape(2, 1024, 1024)[1])
    calm = np.clip((away - 16) / 30, 0, 1)
    calm[570:645, 608:722] *= 0.2
    fine = fine + (ndimage.gaussian_filter(fine, 4.0) - fine) * calm
    coarse = (fine[::2, ::2] + fine[1::2, ::2] + fine[::2, 1::2] + fine[1::2, 1::2]) / 4
    (np.clip((coarse + 16) / 256, 0, 1) * 65535 + 0.5).astype("<u2").tofile(f"{OUT}/alpine_land.bin")
    print("land", coarse.min(), coarse.max())
    carve()
