#pragma once
#include "flight/Flight.hpp"
#include <algorithm>
#include <vector>
#include <limits>

namespace kiln {
using flight::Vec3;
using flight::Quat;

struct Hit {
    double t{1.0000001}, depth{};
    Vec3 normal{};
    bool valid() const { return t<=1; }
};

struct Bounds {
    Vec3 lo{1e20,1e20,1e20},hi{-1e20,-1e20,-1e20};
    void grow(Vec3 a){
        for(int i=0; i<3; ++i){lo[i]=std::min(a[i],lo[i]); hi[i]=std::max(a[i],hi[i]);}
    }
    bool intersects(const Bounds& b) const {
        return lo.x<=b.hi.x && lo.y<=b.hi.y && lo.z<=b.hi.z &&
               hi.x>=b.lo.x && hi.y>=b.lo.y && hi.z>=b.lo.z;
    }
    bool line(Vec3 org,Vec3 d,double r,double t) const {
        double near_t=0,far_t=t;
        for(int i=0;i<3;i++){
            double l=lo[i]-r-org[i],h=hi[i]+r-org[i];
            if(std::abs(d[i])<1e-14){if(l>0 || h<0) return false; continue;}
            double inv=1/d[i]; l*=inv; h*=inv;
            if(l>h) std::swap(l,h);
            near_t=std::max(near_t,l); far_t=std::min(far_t,h);
            if(near_t>far_t) return false;
        }
        return true;
    }
};

struct Tri {
    Vec3 a,b,c,n;
    Vec3 center() const {return (a+b+c)*(1./3.);}
    bool inside(Vec3 p) const {
        return (b-a).cross(p-a).dot(n)>=-1e-10 &&
               (c-b).cross(p-b).dot(n)>=-1e-10 &&
               (a-c).cross(p-c).dot(n)>=-1e-10;
    }
    // Continuous edge / vertex contacts against a line-segment capsule.
    static void edge(Vec3 p,Vec3 v,Vec3 u,Vec3 w,double r,Hit& h) {
        const Vec3 e=w-u,s=p-u;
        const double len=e.lengthSq();
        if(len<1e-18) return;
        const double along=s.dot(e)/len, slope=v.dot(e)/len;
        auto solve=[&](Vec3 q,Vec3 dv,bool point) {
            double c0=q.lengthSq()-r*r, b0=q.dot(dv),a0=dv.lengthSq();
            if(c0<=0){
                if(!point && (along<0 || along>1)) return;
                double dl=q.length(),dep=r-dl;
                if((dep>1e-7 || b0< -1e-12) && (h.t>0 || dep>h.depth)){
                    h.t=0; h.depth=dep; h.normal=dl>1e-10?q/dl:(-v).normalized();
                }
                return;
            }
            if(b0>=0 || a0<1e-20) return;
            double disc=b0*b0-a0*c0;
            if(disc<0) return;
            const double t=c0/(-b0+std::sqrt(disc));
            if(t>=h.t || t>1) return;
            if(!point && (along+t*slope<0 || along+t*slope>1)) return;
            h={t,0,(q+dv*t).normalized()};
        };
        solve(s-e*along,v-e*slope,false);
        solve(s,v,true);
    }
    void sweep(Vec3 p,Vec3 v,double r,Hit& h) const {
        double dist=(p-a).dot(n), speed=v.dot(n);
        if(dist<0 || (dist==0 && speed>0)){dist=-dist;speed=-speed;}
        if(dist>r+1e-10 && (speed>=0 || dist+speed*h.t>r+1e-10)) return;
        Vec3 normal=((p-a).dot(n)<0 || ((p-a).dot(n)==0&&v.dot(n)>0)) ? -n : n;
        const double dep=r-dist;
        if(dep>=-1e-10){
            if(inside(p)){
                if((dep>1e-7 || speed< -1e-12) && (h.t>0 || dep>h.depth))
                    h={0,std::max(0.,dep),normal};
                return;
            }
        }else if(speed < -1e-14){
            const double t=dep/speed;
            if(t>=h.t || t>1) return;
            if(inside(p+v*t)){
                h={t,0,normal};return;
            }
        }
        if(r<=0) return;
        edge(p,v,a,b,r,h);edge(p,v,b,c,r,h);edge(p,v,c,a,r,h);
    }
};

class World {
    struct Node { Bounds bounds; int start{},end{},left{-1},right{-1}; };
    std::vector<Tri> faces;
    std::vector<Node> nodes;
    int partition(int l,int r) {
        const int id=int(nodes.size());
        nodes.emplace_back();
        Bounds bound,cent;
        for(int j=l;j<r;j++) {
            auto& f=faces[j];bound.grow(f.a);bound.grow(f.b);bound.grow(f.c);cent.grow(f.center());
        }
        nodes[id].bounds=bound;
        if(r-l<=8){nodes[id].start=l;nodes[id].end=r;return id;}
        Vec3 s=cent.hi-cent.lo;
        const int k=s.x>=s.y && s.x>=s.z ? 0: s.y>=s.z ? 1:2;
        const int m=(l+r)/2;
        std::nth_element(faces.begin()+l,faces.begin()+m,faces.begin()+r,[=](const Tri& a,const Tri& b){
            return a.center()[k]<b.center()[k];});
        int left=partition(l,m),right=partition(m,r);
        nodes[id].left=left;nodes[id].right=right;
        return id;
    }
    void visit(int i,const Bounds& path,Vec3 org,Vec3 d,double r,Hit& result,bool longRay) const {
        auto& node=nodes[i];
        if(!node.bounds.intersects(path) || (longRay && !node.bounds.line(org,d,r,result.t))) return;
        if(node.left<0) {
            for(int j=node.start;j<node.end;j++) faces[j].sweep(org,d,r,result);
        } else {
            visit(node.left,path,org,d,r,result,longRay);
            visit(node.right,path,org,d,r,result,longRay);
        }
    }
    struct Probe {Vec3 offset;double radius;int motor;};
    struct Hull {std::array<Probe,6> probes;int size;};
    static Hull collisionHull(const flight::Config& c) {
        const double axis=c.wheelbaseM*0.3535533905932738;
        const double prop=c.propInches*0.0127;
        // Preserve the stock skid and five legacy spheres. Long props get
        // the same lower sixth skid sphere as the original model.
        const double extra=(std::max)(0.,c.propInches-5.1)*.0127;
        const double duct=c.ductRadius();
        const double bodyRadius=duct>0. ? std::min(.017,duct*.93) : .073;
        const double skidCenter=duct>0. ? bodyRadius-c.skidDepth() : .008;
        const Vec3 centers[6]={{0,skidCenter,0},{axis,0,axis},{axis,0,-axis},
                               {-axis,0,axis},{-axis,0,-axis},{0,.008-extra,0}};
        Hull hull{};
        hull.size=extra>0. ? 6 : 5;
        for(int j=0;j<hull.size;j++) {
            const bool rotor=j>=1 && j<=4;
            hull.probes[j]={centers[j]-c.cg,rotor?(duct>0. ? duct : prop):bodyRadius,
                            rotor&&duct==0. ? j-1 : -1};
        }
        return hull;
    }
public:
    void clear(){faces.clear();nodes.clear();}
    void reserve(size_t count){faces.reserve(count);}
    void add(Vec3 a,Vec3 b,Vec3 c){
        Vec3 n=(b-a).cross(c-a);
        if(n.lengthSq()>1e-17)faces.push_back({a,b,c,n.normalized()});
    }
    int bake(){
        nodes.clear();nodes.reserve(faces.size()/3);
        if(!faces.empty())partition(0,int(faces.size()));
        return int(faces.size());
    }
    Hit cast(Vec3 from,Vec3 to,double r)const{
        Hit result;
        if(nodes.empty())return result;
        Bounds b;b.grow(from);b.grow(to);
        Vec3 extent{r+1e-8,r+1e-8,r+1e-8};b.lo-=extent;b.hi+=extent;
        visit(0,b,from,to-from,r,result,(to-from).lengthSq()>1.);
        return result;
    }
    double height(Vec3 p,double limit) const {
        auto h=cast(p,p-Vec3{0,limit,0},0);
        return h.valid()?limit*h.t:limit;
    }
    // Prop and body centres follow translation and rotation over this 1 ms step.
    double resolve(flight::Model& craft,Vec3 start,Quat before) const {
        auto& s=craft.state;
        const Vec3 initialVel=s.velocity;
        const auto hull=collisionHull(craft.config);
        double impact=0,remaining=flight::dt;
        Vec3 desired=s.position;
        for(int pass=0;pass<5;pass++){
            Hit best;
            Vec3 offset;
            double radius=0;
            int motor=-1;
            for(int j=0;j<hull.size;j++) {
                const auto& probe=hull.probes[j];
                const Vec3 a=before.rotate(probe.offset), b=s.attitude.rotate(probe.offset);
                auto hit=cast(start+a,desired+b,probe.radius);
                if(hit.t<best.t || (hit.t==best.t && hit.depth>best.depth)) {
                    best=hit;offset=b;radius=probe.radius;motor=probe.motor;
                }
            }
            if(!best.valid()){start=desired;break;}
            const Vec3 n=best.normal;
            // At rest gravity moves the craft only a few micrometres per
            // millisecond. A larger gap made supports unload every other
            // step, creating fictitious gyro impulses on a flat apron.
            const double separation=n.y>.82&&std::abs(s.velocity.dot(n))<.85?1.e-6:15.e-6;
            start+=(desired-start)*best.t+n*(best.depth+separation);
            remaining*=1-best.t;
            // Effective mass along a unit contact direction. The same impulse
            // must change translation and rotation, including a pure tip strike.
            const Vec3 arm=offset-n*radius;
            const double invMass=1./craft.config.massKg;
            auto velocity=[&](){return s.velocity+s.attitude.rotate(s.omega).cross(arm);};
            auto push=[&](Vec3 axisDir,double delta,double limit){
                const Vec3 moment=s.attitude.inverseRotate(arm.cross(axisDir));
                Vec3 angular;
                for(int j=0;j<3;j++)angular[j]=moment[j]/craft.config.inertia[j];
                const double impulse=std::min(limit,delta/(invMass+moment.dot(angular)));
                s.velocity+=axisDir*(impulse*invMass);
                s.omega+=angular*impulse;
                return impulse;
            };
            const double incoming=std::max(0.,-velocity().dot(n));
            if(incoming>0) {
                impact=std::max(impact,incoming);
                const double restitution=incoming>0.85?0.16:0;
                const double normalImpulse=push(n,incoming*(1.+restitution),1e5);
                // Open props share one friction limit with the frame. Ducts
                // meet the obstacle as frame surfaces. A normal
                // landing touches the bottom of the proxy, away from the rim.
                double friction=normalImpulse*.48;
                if(motor>=0)friction=craft.rotorContact(motor,n,friction);
                const Vec3 v=velocity();
                const Vec3 tangent=v-n*v.dot(n);
                if(tangent.lengthSq()>1e-15)push(-tangent.normalized(),tangent.length(),friction);
            }
            // Rotation has already been integrated. Settle any new overlap on
            // the next contact pass instead of advancing attitude a second time.
            before=s.attitude;
            desired=start+s.velocity*remaining;
        }
        s.position=start;
        craft.contact(s.velocity-initialVel);
        return impact;
    }
};
} // namespace kiln
