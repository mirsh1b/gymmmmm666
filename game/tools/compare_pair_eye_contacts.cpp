// Offline, read-only validator for npc_paired_eyes_geometry_witness.gd.
// c++ -std=c++17 -O3 compare_pair_eye_contacts.cpp -o check
// check before.bin after.bin [stride, default 1]. No physics or authority edits.
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <fstream>
#include <limits>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <vector>
#include <stdexcept>
using namespace std;
void req(bool ok,const char* why){if(!ok)throw runtime_error(why);}
struct V{double x=0,y=0,z=0;
 V operator+(V b)const{return {x+b.x,y+b.y,z+b.z};} V operator-(V b)const{return {x-b.x,y-b.y,z-b.z};}
 V operator*(double k)const{return {x*k,y*k,z*k};}
 double operator[](int a)const{return a==0?x:a==1?y:z;}};
double dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
V cross(V a,V b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
double len(V a){return sqrt(dot(a,a));}
struct Box{V lo,hi;};
Box box(V a,V b){return {{min(a.x,b.x),min(a.y,b.y),min(a.z,b.z)},{max(a.x,b.x),max(a.y,b.y),max(a.z,b.z)}};}
Box join(Box a,Box b){return {box(a.lo,b.lo).lo,box(a.hi,b.hi).hi};}
bool overlap(Box a,Box b){return a.hi.x>=b.lo.x&&b.hi.x>=a.lo.x&&a.hi.y>=b.lo.y&&b.hi.y>=a.lo.y&&a.hi.z>=b.lo.z&&b.hi.z>=a.lo.z;}
V mul(const float*m,V p){return {m[0]*p.x+m[1]*p.y+m[2]*p.z+m[3],m[4]*p.x+m[5]*p.y+m[6]*p.z+m[7],m[8]*p.x+m[9]*p.y+m[10]*p.z+m[11]};}
using Tri=array<int,3>;
struct Mesh{
 ifstream f;int n,nt,nb,ns,hdr;vector<V> base;vector<Tri> tri;vector<array<int,4>> ids;vector<array<float,4>> weights;vector<int> head;
 vector<float> shapes;
 template<class T> void read(T* p,size_t n){f.read((char*)p,sizeof(T)*n);req(bool(f),"truncated data");}
 Mesh(const char*path):f(path,ios::binary){
  req(bool(f),"cannot open file");int32_t v[6];read(v,6);hdr=v[0];req(hdr==300729||hdr==300730,"signature");n=v[1];nt=v[2]/3;nb=v[3];ns=v[4];req(n>0&&n<100000&&nt>0&&nt<300000&&nb>0&&nb<=100&&ns>0&&ns<180&&v[5]==4,"mesh bounds");
  vector<float> p(n*3);read(p.data(),p.size());for(int i=0;i<n;i++)base.push_back({p[3*i],p[3*i+1],p[3*i+2]});
  tri.resize(nt);read(tri.data(),nt);ids.resize(n);read(ids.data(),n);weights.resize(n);read(weights.data(),n);head.resize(nb);read(head.data(),nb);
  for(auto t:tri)for(int j:t)req(j>=0&&j<n,"tri index");for(auto s:ids)for(int j:s)req(j>=0&&j<nb,"bind index");
  shapes.resize(size_t(n)*ns*3);read(shapes.data(),shapes.size());
 }
 bool frame(int &id,vector<float>&m,vector<float>&q){
  f.read((char*)&id,sizeof(int32_t));if(!f){req(f.eof()&&f.gcount()==0,"truncated frame index");return false;}
  q.resize(ns);m.resize(nb*12);read(q.data(),q.size());read(m.data(),m.size());return true;
 }
};
struct TData{Tri ix,weld;int any;int pure;Box bbox;V mean;};
struct BVNode{int l=-1,r=-1,i,e;Box bbox;};
struct Check{
 Mesh&a; Mesh&b;vector<TData> td;vector<BVNode> nodes;vector<int> bidx,alist;vector<V> posedA,posedB,local;vector<float>lastq;
 size_t count=0,sampled=0,all=0,inherited=0,newhits=0,flips=0,broad=0;double minratio=1.;set<pair<int,int>>unique;int first=-1,minframe=-1,mintri=-1;bool verbose=false;
 Check(Mesh&A,Mesh&B):a(A),b(B){
  req(a.n==b.n&&a.nt==b.nt&&a.nb==b.nb&&a.ns==b.ns&&a.tri==b.tri&&a.head==b.head&&a.weights==b.weights&&a.ids==b.ids&&a.shapes==b.shapes,"mesh changed");
  req(!memcmp(a.base.data(),b.base.data(),a.n*sizeof(V)),"base vertices mismatch");
  map<array<long long,3>,int> wids;vector<int> weld(a.n);
  for(int j=0;j<a.n;j++){V v=a.base[j];array<long long,3>key={llround(v.x*1e6),llround(v.y*1e6),llround(v.z*1e6)};weld[j]=wids.emplace(key,int(wids.size())).first->second;}
  for(int j=0;j<a.nt;j++){
   auto ix=a.tri[j];int common=-1;bool same=true,any=false;
   for(int vid:ix){for(int k=0;k<4;k++)if(a.weights[vid][k]>0){int part=a.head[a.ids[vid][k]];any|=(part!=0);if(common<0)common=part;else if(part!=common)same=false;}}
   int pure=same?common:-1;V mean=(a.base[ix[0]]+a.base[ix[1]]+a.base[ix[2]])*(1./3.);
   td.push_back({ix,{weld[ix[0]],weld[ix[1]],weld[ix[2]]},any,pure,{},mean});if(any)alist.push_back(j);if(pure!=1)bidx.push_back(j);
  }
  int root=build(0,int(bidx.size()));req(root==0,"BVH root");posedA.resize(a.n);posedB.resize(a.n);
 }
 int build(int begin,int end){
  int ni=nodes.size();nodes.push_back({-1,-1,begin,end,{}});
  if(end-begin>8){
   Box q={td[bidx[begin]].mean,td[bidx[begin]].mean};for(int k=begin+1;k<end;k++){V v=td[bidx[k]].mean;q=join(q,{v,v});}
   V ext=q.hi-q.lo;int axis=(ext.y>ext.x)?1:0;if(ext.z>ext[axis])axis=2;
   int mid=begin+(end-begin)/2;nth_element(bidx.begin()+begin,bidx.begin()+mid,bidx.begin()+end,[&](int i,int j){return td[i].mean[axis]<td[j].mean[axis];});
   int l=build(begin,mid);int r=build(mid,end);nodes[ni].l=l;nodes[ni].r=r;
  }return ni;
 }
 void skin(const vector<float>&q,const vector<float>&ma,const vector<float>&mb){
  if(q!=lastq){lastq=q;local=a.base;for(int s=0;s<a.ns;s++)if(abs(q[s])>1.e-6f){
    const float*d=&a.shapes[size_t(s)*a.n*3];for(int j=0;j<a.n;j++)local[j]=local[j]+(V{d[3*j],d[3*j+1],d[3*j+2]}-a.base[j])*q[s];
  }}
  for(int j=0;j<a.n;j++){V x{},diff{};for(int k=0;k<4;k++){double w=a.weights[j][k];if(w==0.)continue;int n=a.ids[j][k];V xb=mul(&mb[12*n],local[j]);x=x+xb*w;if(a.head[n])diff=diff+(mul(&ma[12*n],local[j])-xb)*w;}
    posedB[j]=x;posedA[j]=x+diff;}
 }
 bool one(const Tri&x,const Tri&t,const vector<V>&p){
  V a=p[t[0]],b=p[t[1]],c=p[t[2]];V s[3]={p[x[0]],p[x[1]],p[x[2]]};V n=cross(b-a,c-a);double nn=dot(n,n);
  if(nn<=1.e-24)return false;
  double plane=sqrt(nn)*2e-5, d[3]={dot(n,s[0]-a),dot(n,s[1]-a),dot(n,s[2]-a)};
  if(min({d[0],d[1],d[2]})>=-plane||max({d[0],d[1],d[2]})<=plane)return false;
  V tt[3]={a,b,c};
  for(int k=0;k<3;k++){
   int l=(k+1)%3;if(!((d[k]>plane&&d[l]<-plane)||(d[l]>plane&&d[k]<-plane)))continue;
   V u=s[k]+(s[l]-s[k])*(d[k]/(d[k]-d[l]));bool ok=true;
   for(int z=0;z<3&&ok;z++){V e=tt[(z+1)%3]-tt[z];double side=dot(cross(e,u-tt[z]),n);ok=side>0&&side*side>(1.e-10*nn*dot(e,e));}
   if(ok)return true;
  }return false;
 }
 bool hit(int i,int j,const vector<V>&p){return one(td[i].ix,td[j].ix,p)||one(td[j].ix,td[i].ix,p);}
 void query(int i,int ni,int frame){
  const auto&t=td[i];const auto&node=nodes[ni];if(!overlap(t.bbox,node.bbox))return;
  if(node.l>=0){query(i,node.l,frame);query(i,node.r,frame);return;}
  for(int k=node.i;k<node.e;k++){
   int j=bidx[k];const auto&u=td[j];
   if(i==j||((t.pure!=1)&&u.any&&j<i)||(t.pure>=0&&t.pure==u.pure)||!overlap(t.bbox,u.bbox))continue;
   bool adjacent=false;for(int l:t.weld)for(int r:u.weld)adjacent|=(l==r);if(adjacent)continue;
   broad++;
   if(hit(i,j,posedA)){if(hit(i,j,posedB))inherited++;else{
     newhits++;unique.emplace(min(i,j),max(i,j));if(first<0){first=frame;cout<<"FIRST_NEW frame="<<frame<<" id="<<i<<","<<j<<"\n"<<flush;}
   }}
  }
 }
 void frame(int t,const vector<float>&q,const vector<float>&ma,const vector<float>&mb){
  sampled++;skin(q,ma,mb);
  for(int j=0;j<a.nt;j++){
   const auto&ix=td[j].ix;V p=posedA[ix[0]],s=posedA[ix[1]],r=posedA[ix[2]];td[j].bbox=join(box(p,s),{r,r});
   if(td[j].any&&td[j].pure<0){
    V n1=cross(s-p,r-p);V n0=cross(posedB[ix[1]]-posedB[ix[0]],posedB[ix[2]]-posedB[ix[0]]);
    double n02=dot(n0,n0);if(n02>1e-18){flips+=(dot(n0,n1)<=0);double ratio=sqrt(dot(n1,n1)/n02);if(ratio<minratio){minratio=ratio;minframe=t;mintri=j;}}
   }
  }
  for(int i=int(nodes.size())-1;i>=0;i--){
   auto&n=nodes[i];if(n.l>=0)n.bbox=join(nodes[n.l].bbox,nodes[n.r].bbox);else{n.bbox=td[bidx[n.i]].bbox;for(int k=n.i+1;k<n.e;k++)n.bbox=join(n.bbox,td[bidx[k]].bbox);}
  }
  for(int i:alist)query(i,0,t);
 }
};
int main(int argc,char**argv){
 try{
  req(argc==3||argc==4,"usage: before after [stride]");int stride=argc==4?stoi(argv[3]):1;req(stride>0,"stride");Mesh b(argv[1]),a(argv[2]);Check check(a,b);
  vector<float>ma,mb,qa,qb;int ti,tj;auto start=chrono::steady_clock::now();
  while(true){bool ha=a.frame(ti,ma,qa),hb=b.frame(tj,mb,qb);req(ha==hb,"frame count");if(!ha)break;
   req(ti==tj&&ti==int(check.all++)&&qa==qb,"frame/morph changed");bool changed=false;
   for(int j=0;j<a.nb;j++)if(memcmp(&ma[12*j],&mb[12*j],12*sizeof(float))!=0){req(a.head[j]!=0,"non-cervical bind transform changed");changed=true;}
   if(changed&&check.count++%stride==0)check.frame(ti,qa,ma,mb);
  }
  cout<<"CONTACT frames="<<check.all<<" changed="<<check.count<<" sampled="<<check.sampled<<" tri="<<a.nt<<" relevant="<<check.alist.size()<<" broad_pairs="<<check.broad<<" inherited="<<check.inherited<<" new_pairs="<<check.unique.size()<<" new_events="<<check.newhits<<" flips="<<check.flips<<" min_area_ratio="<<check.minratio<<" min_frame="<<check.minframe<<" min_triangle="<<check.mintri<<" seconds="<<chrono::duration<double>(chrono::steady_clock::now()-start).count()<<"\n";
  return ((check.newhits||check.flips||check.minratio<.25)?1:0);
 }catch(const exception&e){cerr<<e.what()<<"\n";return 2;}
}
