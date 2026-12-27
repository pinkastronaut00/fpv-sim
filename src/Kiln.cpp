#include <godot_cpp/godot.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/utility_functions.hpp>
#include <optional>
#include <utility>
#include "flight/Flight.hpp"
#include "flight/Whoop.hpp"
#include "world/Collision.hpp"
#include "Sound.hpp"
#include "FlightHistory.hpp"
#include "flight/PadRest.hpp"
#include "flight/Turtle.hpp"
#include "ProfileLock.hpp"
#ifdef KILN_BF
#include "ControllerModule.hpp"
#include "ControllerProfile.hpp"
#endif
#include "radio/Radio.hpp"

namespace godot {
static flight::Vec3 si(Vector3 x){return {x.x,x.y,x.z};}
static Vector3 view(flight::Vec3 v){return Vector3(float(v.x),float(v.y),float(v.z));}
static Quaternion view(flight::Quat q){return Quaternion(float(q.x),float(q.y),float(q.z),float(q.w));}
static Vector4 view(flight::Motors m){return Vector4(float(m[0]),float(m[1]),float(m[2]),float(m[3]));}
static String text(const std::string& s){return String::utf8(s.c_str());}
static std::string raw_text(const String& s){return s.utf8().get_data();}
class KilnCore final : public RefCounted {
    GDCLASS(KilnCore, RefCounted)
    kiln::ProfileLock profile_lock;
    flight::Model craft;
    kiln::World site;
    // A location switch builds its own tree. Flight, video-link rays and
    // ground height continue to see the last verified location until commit.
    std::optional<kiln::World> pending_site;
    int pending_count{};
    kiln::World& build_target(){return pending_site ? *pending_site : site;}
    kiln::Rotors rotors;
    kiln::FlightHistory history;
    kiln::PadRest rest;
    kiln::Turtle turtle;
    double last_contact{};
    bool turtle_on{},turtle_off{true},turtle_selected{},turtle_cut{};
    void clear_turtle(){
        turtle.reset();
        turtle_on=turtle_selected=turtle_cut=false;
        turtle_off=true;
    }
    bool turtle_ready() const{
        #ifdef KILN_BF
        if(bf_active && (brain.armed || brain.failsafe || !fc_message.is_empty()))return false;
        #endif
        return !powered && !practice_blocked && kiln::Turtle::eligible(craft,air,last_contact);
    }
    fpv::radio::Radio radio;
    fpv::radio::Interlock gate;
    flight::Environment air;
    double fraction{},impact{},peak{},elapsed{},cooldown{};
    int drops{},bumps{};
    bool powered{},bf_active{},practice_blocked{};
    String fc_message;
    double ground=0.;
    Vector3 requested;
    flight::Motors drives;
    double motor_scale=1.;
    int selected_mode=-1; // -1 retains the controller's own configuration
    #ifdef KILN_BF
    kiln::ControllerModule bf;
    kiln::ControllerProfile profile;
    bf_output brain{};
    bf_canvas previous_osd{};
    bool have_osd=false;
    #endif
#define KILN_BIND(name) ClassDB::bind_method(D_METHOD(#name), &KilnCore::name)
protected:
    static void _bind_methods() {
        KILN_BIND(surface); KILN_BIND(vertex_data); KILN_BIND(bake); KILN_BIND(clear_site); KILN_BIND(sweep);
        KILN_BIND(begin_site); KILN_BIND(probe_site); KILN_BIND(finish_site);
        KILN_BIND(configure); KILN_BIND(reset); KILN_BIND(reset_pad); KILN_BIND(tick); KILN_BIND(telemetry);
        KILN_BIND(receiver); KILN_BIND(sample); KILN_BIND(sample_udp); KILN_BIND(interrupt); KILN_BIND(audio);
        KILN_BIND(turtle_switch);
        KILN_BIND(controller); KILN_BIND(firmware_state); KILN_BIND(osd);
        KILN_BIND(osd_delta); KILN_BIND(osd_cells); KILN_BIND(lock_profile);
        KILN_BIND(past_pose); KILN_BIND(select_mode); KILN_BIND(reset_practice);
    }
public:
    KilnCore(){
        #ifdef KILN_BF
        if(bf.acquire()!=BF_OK)fc_message=String::utf8(bf.reason());
        #endif
    }
    ~KilnCore(){
        #ifdef KILN_BF
        if(bf.ready() && bf.release()!=BF_OK)
            UtilityFunctions::printerr("Virtual controller shutdown failed. Restart Kiln.");
        #endif
    }
    String lock_profile(String path){return text(profile_lock.acquire(raw_text(path)));}
    void clear_site(){rest.reset(false);pending_site.reset();site.clear();}
    void begin_site(){pending_site.emplace();pending_count=0;}
    bool finish_site(bool valid){
        const bool install=valid && pending_site && pending_count>0;
        if(install){rest.reset(false);site=std::move(*pending_site);}
        pending_site.reset();
        pending_count=0;
        return install;
    }
    bool vertex_data(const PackedVector3Array& normal,const PackedVector2Array& uv,const PackedColorArray& color,int n)const{
        if(n<=0 || normal.size()!=n || uv.size()!=n || color.size()!=n)return false;
        const auto* normals=normal.ptr();
        const auto* coordinates=uv.ptr();
        const auto* colors=color.ptr();
        for(int i=0;i<n;++i){
            if(!normals[i].is_finite() || !coordinates[i].is_finite())return false;
            const auto& c=colors[i];
            if(!std::isfinite(c.r) || !std::isfinite(c.g) || !std::isfinite(c.b) || !std::isfinite(c.a))return false;
        }
        return true;
    }
    bool surface(const PackedVector3Array& vertices,const PackedInt32Array& index,int n){
        pending_count=0;
        const Vector3* p=vertices.ptr();const int32_t* idx=index.ptr();
        const unsigned int count=static_cast<unsigned int>(vertices.size());
        if(n<0 || n>index.size() || n%3 || index.size()%3)return false;
        // Validate decorative indices as well, before sending data to the GPU.
        for(unsigned int k=0;k<count;++k)if(!p[k].is_finite())return false;
        for(int64_t k=0;k<index.size();++k)if(static_cast<unsigned>(idx[k])>=count)return false;
        auto& dst=build_target();
        for(int k=0;k<n;k+=3)dst.add(si(p[idx[k]]),si(p[idx[k+1]]),si(p[idx[k+2]]));
        return true;
    }
    int bake(){
        if(!pending_site)rest.reset(false);
        const int count=build_target().bake();
        if(pending_site)pending_count=count;
        return count;
    }
    double probe_site(Vector3 p,Vector3 q,double r)const{
        if(!pending_site || !pending_count)return -1.;
        auto h=pending_site->cast(si(p),si(q),r);return h.valid()?h.t:-1.;
    }
    double sweep(Vector3 p,Vector3 q,double r) const {
        auto h=site.cast(si(p),si(q),r);return h.valid()?h.t:-1.;
    }
    void configure(const Dictionary& d){
        rest.reset(false);
        const bool whoop=bool(d.get("whoop",false));
        const auto id=String(d.get("craft_id","")).utf8();
        auto& c=craft.config;c=whoop ? flight::whoopDefaults(id.get_data()) : flight::Config{};
        auto num=[&](const char* key,double base,double lo,double hi){
            auto value=double(d.get(key,base));return std::isfinite(value)?std::clamp(value,lo,hi):base;
        };
        auto v=[&](const char* key,flight::Vec3 base,double lo,double hi){
            auto value=si(Vector3(d.get(key,view(base))));
            for(int i=0;i<3;i++)value[i]=std::isfinite(value[i])?std::clamp(value[i],lo,hi):base[i];
            return value;
        };
        if (whoop) {
            const double referenceCapacity=c.capacityMah;
            c.massKg=num("mass_kg",c.massKg,.014,.085);
            c.cg=v("cg",c.cg,-.014,.014);
            c.wheelbaseM=num("wheelbase_m",c.wheelbaseM,.055,.11);
            c.kv=num("kv",c.kv,14000,45000);
            c.propInches=num("prop_inches",c.propInches,1.,2.2);
            c.pitchInches=num("pitch_inches",c.pitchInches,.4,2.2);
            c.blades=int(num("blades",c.blades,2.,5.));
            c.capacityMah=num("capacity_mah",c.capacityMah,180,900);
            c.escAmps=num("esc_amps",c.escAmps,3,18);
            flight::whoopScale(c,referenceCapacity);
        } else {
            c.massKg=num("mass_kg",c.massKg,.10,2.5);
            c.cg=v("cg",{},-.08,.08);c.inertia=v("inertia",c.inertia,.00005,.05);
            c.dragArea=v("drag_area",c.dragArea,.001,.20);
            c.wheelbaseM=num("wheelbase_m",c.wheelbaseM,.10,.40);
            c.kv=num("kv",c.kv,800,5500);
            c.propInches=num("prop_inches",c.propInches,2.5,8.);
            c.pitchInches=num("pitch_inches",c.pitchInches,1.5,6.);
            c.blades=int(num("blades",c.blades,2.,5.));c.cells=int(num("cells",c.cells,4.,6.));
            c.capacityMah=num("capacity_mah",c.capacityMah,300,6000);
            c.resistanceOhm=num("resistance_ohm",c.resistanceOhm,.003,.25);
            c.escAmps=num("esc_amps",c.escAmps,15,100);
            c.windingOhm=num("winding_ohm",c.windingOhm,.04,.6);
            c.rotorInertia=num("rotor_inertia",c.rotorInertia,1e-7,6e-5);
            c.avionicsWatts=num("avionics_watts",c.avionicsWatts,0,40);
            c.xing5140Fit=bool(d.get("xing_5140_fit",false));
        }
        c.initialSoc=num("soc",c.initialSoc,.01,1.);
        const Variant infinite=d.get("infinite_battery",false);
        c.infiniteBattery=infinite.get_type()==Variant::BOOL && bool(infinite);
        motor_scale=num("motor_limit",100.,50.,100.)*.01;
        c.rateType=String(d.get("rate_type","ACTUAL"))=="BETAFLIGHT"?flight::RateType::Betaflight:flight::RateType::Actual;
        c.centerDps=v("center_dps",c.centerDps,0.,1998.);
        c.maxDps=v("max_dps",c.maxDps,0.,1998.);
        c.rcRate=v("rc_rate",c.rcRate,0.,2.55);
        c.superRate=v("super_rate",c.superRate,0.,1.);
        c.rateLimitDps=v("rate_limit",c.rateLimitDps,0.,1998.);
        c.expo=v("expo",c.expo,0.,1.);
        c.propsOut=bool(d.get("props_out",false));
        air.wind=v("wind",{},-18.,18.);air.turbulence=num("gust",0,0,4);
        history.configure(int(std::round(num("camera_lag",0,0,120))),int(std::round(num("control_lag",0,0,120))));
    }
    void reset_pad(Vector3 p,double yaw){
        reset(p,yaw);
        rest.reset(true);
    }
    void reset(Vector3 p,double yaw){
        clear_turtle();last_contact=0;
        rest.reset(false);
        selected_mode=-1;
        gate.reset();craft.reset(si(p),yaw);
        history.reset(craft.state);
        rotors.reset();fraction=impact=peak=elapsed=cooldown=0;
        drops=bumps=0;powered=false;ground=site.height(si(p),500.);
        requested=Vector3();drives.fill(0);
        #ifdef KILN_BF
        if(bf_active){
            brain={};
            have_osd=false;
            // A warm pad reset cannot repair or acknowledge an invalid
            // profile. Preserve the diagnostic until a verified reset or open.
            if(!practice_blocked)
                fc_message=bf.bf_reset()==BF_OK?String():String::utf8(bf.bf_last_error());
        }
        #endif
    }
    void interrupt(){
        clear_turtle();
        gate.reset();fraction=0;rotors.reset();
        history.interrupt();
    }
    bool select_mode(int64_t mode){
        selected_mode=-1;
        #if defined(KILN_BF) && defined(BF_HAS_VIRTUAL_MODES)
        if(!practice_blocked && bf_active && !bf.bf_port() && mode>=0 && mode<=2){
            selected_mode=int(mode);
            return true;
        }
        #endif
        return mode==-1;
    }
    Dictionary receiver(String action,String detail,int64_t value){
        bool ok=true;
        if(action=="scan")ok=radio.refresh(reinterpret_cast<void*>(value));
        else if(action=="cycle")ok=radio.cycle(int(value));
        else if(action=="load")ok=radio.load(raw_text(detail));
        else if(action=="cancel")radio.cancel();
        else if(action=="center_cancel")radio.cancelCenterCheck();
        else if(action=="mode_cancel")radio.cancelMode();
        else if(action=="turtle_cancel")radio.cancelTurtle();
        else if(action=="unbind")radio.clearArm();
        else if(action=="deadband")ok=radio.setDeadband(float(value)*.001f);
        if(!action.is_empty())gate.reset();
        const bool fresh=action!="snapshot" && radio.poll();
        if(action=="off")ok=fresh && radio.markArmOff();
        else if(action=="bind")ok=fresh && radio.bindArm();
        else if(action=="mode_low")ok=fresh && radio.markModeLow();
        else if(action=="mode_high")ok=fresh && radio.bindMode();
        else if(action=="mode_clear")ok=fresh && radio.clearMode();
        else if(action=="turtle_low")ok=fresh && radio.markTurtleLow();
        else if(action=="turtle_high")ok=fresh && radio.bindTurtle();
        else if(action=="turtle_clear")ok=fresh && radio.clearTurtle();
        else if(action=="calibrate")ok=radio.startCalibration();
        else if(action=="center")ok=radio.startCenterCheck();
        else if(action=="center_tick")ok=radio.advanceCenterCheck();
        else if(action=="hold")ok=radio.advanceHold();
        else if(action=="capture")ok=radio.capture();
        Dictionary d;
        d["ok"]=ok;d["name"]=text(radio.name());d["count"]=radio.count();
        d["connected"]=radio.connected();d["calibrated"]=radio.calibrated();
        d["calibrating"]=radio.calibrating();
        d["held"]=radio.heldSeconds();d["hold_time"]=radio.holdSeconds;
        d["status"]=text(radio.status());d["prompt"]=String::utf8(radio.prompt());
        d["step"]=radio.step();d["mapping"]=text(radio.mapping());d["mask"]=int(radio.raw().mask);
        d["preset"]=text(radio.save());d["deadband"]=radio.deadband();
        d["checking"]=radio.centerChecking();d["checked"]=radio.centerComplete();
        d["center_time"]=radio.centerSeconds();d["center_hint"]=String::utf8(radio.centerHint());
        d["center_peak"]=radio.centerPeak();d["suggestion"]=radio.centerSuggestion();
        d["center_axes"]=Vector3(radio.centerRoll(),radio.centerPitch(),radio.centerYaw());
        PackedFloat32Array raw;
        for(auto x:radio.raw().axes)raw.push_back(x);
        d["axes"]=raw;
        fpv::radio::Sticks stick{};radio.read(stick);
        d["sticks"]=Vector4(stick.roll,stick.pitch,stick.yaw,stick.throttle);
        d["bound"]=stick.armBound;d["on"]=stick.armOn;d["safe"]=stick.armSafe;
        d["mode_bound"]=radio.modeBound();d["mode_pending"]=radio.modePending();
        d["mode_mapping"]=text(radio.modeMapping());d["mode_us"]=stick.modeUs;
        d["turtle_bound"]=radio.turtleBound();d["turtle_pending"]=radio.turtlePending();
        d["turtle_mapping"]=text(radio.turtleMapping());
        d["turtle_on"]=stick.turtleOn;d["turtle_safe"]=stick.turtleSafe;
        return d;
    }
    // U or Wi-Fi supplies the selector. A mapped USB switch takes priority.
    void turtle_switch(bool on,bool off){
        turtle_on=on && !off;
        turtle_off=off && !on;
    }
    Dictionary sample(double seconds,bool use_radio,Vector4 channels,bool arm_edge){
        fpv::radio::Sticks s{};bool ok=true;
        if(use_radio)ok=radio.poll() && radio.read(s);
        else{s.roll=channels.x;s.pitch=channels.y;s.yaw=channels.z;s.throttle=channels.w;}
        return sample_input(seconds,s,ok,arm_edge);
    }
    Dictionary sample_udp(double seconds,Vector4 channels,bool arm_edge,bool bound,bool on,bool safe,int64_t packet_ms){
        fpv::radio::Sticks s{};
        s.roll=channels.x;s.pitch=channels.y;s.yaw=channels.z;s.throttle=channels.w;
        s.armBound=bound;s.armOn=bound && on;s.armSafe=!bound || safe;
        // Zero denotes unstamped keyboard input. Offset even the first packet
        // so repeated render frames cannot accrue fresh centering time.
        s.timestamp=1.+double(packet_ms)*.001;
        return sample_input(seconds,s,packet_ms>=0 && !(bound && on && safe),arm_edge);
    }
    Dictionary sample_input(double seconds,const fpv::radio::Sticks& s,bool ok,bool arm_edge){
        const bool empty=craft.state.soc<=0;
        if(s.turtleBound)turtle_switch(s.turtleOn,s.turtleSafe);
        if(!ok || empty || practice_blocked){gate.reset();clear_turtle();}
        // Latch the drive direction at arm. Never cross from reverse to
        // forward while armed, even if the selector is moved through MID.
        const char* block=nullptr;
        if(!gate.armed()){
            if(turtle_selected!=turtle_on){
                gate.reset();
                history.interrupt();
                turtle_selected=turtle_on;
            }
            if(!turtle_on && !turtle_off)block="Set Turtle switch ON or OFF.";
            else if(craft.state.reversing)block="Waiting for motors to stop.";
            else if(turtle_selected && !turtle_ready())block="Turtle needs a settled, inverted quad.";
            if(block)gate.reset();
        }
        Dictionary d;
        const bool armed=ok && !empty && !practice_blocked && !block && gate.update(s,seconds,arm_edge);
        if(!armed){turtle.reset();turtle_cut=false;}
        else if(turtle_selected && (!turtle_on || s.throttle>.05f))turtle_cut=true;
        d["ok"]=ok;d["armed"]=armed;
        d["turtle"]=turtle_selected;
        d["ready"]=gate.ready();d["bound"]=s.armBound;d["safe"]=s.armSafe;
        d["mode_us"]=ok?s.modeUs:0;
        d["status"]=practice_blocked?fc_message:!ok?String("Radio lost. Reconnect and rescan."):
            (empty?String("Battery empty. Press R to reset."):String::utf8(block?block:gate.status()));
        d["sticks"]=Vector4(s.roll,s.pitch,s.yaw,s.throttle);
        return d;
    }
    PackedVector2Array audio(int n,int hz,bool on){
        PackedVector2Array a;if(n<1 || n>32768 || hz<16000)return a;
        a.resize(n);auto* ptr=a.ptrw();
        for(int i=0;i<n;i++){
            auto mix=rotors.next(craft,hz,on);ptr[i]=Vector2(mix[0],mix[1]);
        }
        return a;
    }
    void tick(double seconds,Vector4 channels,bool arm,bool stationary){
        if(practice_blocked || !std::isfinite(seconds) || seconds<=0.)return;
        fraction+=std::min(3600.,seconds)*1000.;
        int count=int(std::floor(fraction+1e-8));fraction-=count;
        if(count>100){drops+=count-100;count=100;}
        auto& s=craft.state;
        for(int k=0;k<count;k++){
            flight::Controls rc{channels.x,channels.y,channels.z,channels.w,arm&&!stationary};
            // The last powered tick can spend the remaining charge. On the next
            // tick disarm upstream of both the delayed input queue and mixer.
            if(s.soc<=0){rc={};gate.reset();}
            // The virtual FC stays disarmed throughout simulated recovery.
            // Keep advancing the camera clock with neutral flight commands.
            if(turtle_selected || s.reversing)rc={};
            if(stationary)rc={};
            else rc=history.command(rc);
            #ifdef KILN_BF
            if(bf_active)firmware_step(rc);
            if(turtle_selected && bf_active && (brain.armed || brain.failsafe || !fc_message.is_empty()))
                turtle_cut=true;
            #endif
            powered=rc.armed && s.soc>0;
            if(stationary)continue;
            const auto start=s.position;
            const auto before=s.attitude;
            air.heightAboveSurface=site.height(s.position,.65);
            rest.beforeStep(craft,air,arm || rc.armed);
            if(turtle_selected && gate.armed() && arm && !turtle_cut){
                turtle.step(craft,air,channels.x,channels.y,last_contact);
                turtle_cut=turtle.stopped();
            }else craft.step(rc,air,bf_active?&drives:nullptr);
            if(!bf_active){requested=view(s.targetDps);drives.fill(0);}
            const double contact=site.resolve(craft,start,before);
            last_contact=contact;
            rest.afterStep(craft,site,contact);
            history.record(s);
            impact=std::max(impact*.988,contact);
            peak=std::max(peak,contact);
            cooldown-=flight::dt;
            if(contact>1.0 && cooldown<=0){
                ++bumps;rotors.strike(contact);cooldown=.22;
            }
            if(powered)elapsed+=flight::dt;
        }
        if(!stationary)ground=site.height(s.position,500.);
    }
    Transform3D past_pose(int ms) const{
        const auto& p=history.pose(std::clamp(ms,0,120));
        return Transform3D(Basis(view(p.attitude)),view(p.position));
    }
    Dictionary telemetry() const{
        const auto& s=craft.state;Dictionary d;
        d["p"]=view(s.position);d["q"]=view(s.attitude);d["v"]=view(s.velocity);
        d["camera_p"]=view(history.camera().position);d["camera_q"]=view(history.camera().attitude);
        d["camera_lag"]=history.videoMs();d["control_lag"]=history.radioMs();
        d["target"]=requested;d["rates"]=view(craft.ratesDps());
        d["tick"]=int64_t(s.tick);d["drops"]=drops;d["elapsed"]=elapsed;
        d["rpm"]=view(s.rpm);d["motor"]=view(s.motor);d["impact"]=impact;
        d["contacts"]=bumps;d["peak"]=peak;d["volts"]=s.voltage;
        d["amps"]=s.current;d["mah"]=s.usedMah;d["soc"]=s.soc;d["ground"]=ground;
        d["hover"]=craft.hoverThrottle();d["armed"]=powered;
        d["turtle"]=turtle_selected;d["turtle_armed"]=turtle_selected && gate.armed();
        d["turtle_cut"]=turtle_cut;d["can_turtle"]=turtle_ready();
        d["firmware"]=bf_active;d["status"]=fc_message;
        d["motor_limit"]=bf_active?motor_scale*100.:100.;
        d["modes"]=0;
        #ifdef KILN_BF
        if(bf_active)d["modes"]=int(brain.modes & 3);
        #endif
        d["drive"]=view(drives);
        d["pad_offset"]=craft.config.padOffset();
        d["cells"]=craft.config.cells;
        d["mass_kg"]=craft.config.massKg;
        d["duct_radius_m"]=craft.config.ductRadius();
        return d;
    }
    #include "Firmware.inc"
};
static void initialize_kiln(ModuleInitializationLevel level) {
    if(level == MODULE_INITIALIZATION_LEVEL_SCENE) GDREGISTER_CLASS(KilnCore);
}
static void shutdown_kiln(ModuleInitializationLevel) {}
}
extern "C" GDExtensionBool GDE_EXPORT kiln_init(GDExtensionInterfaceGetProcAddress get_proc,
  GDExtensionClassLibraryPtr library, GDExtensionInitialization *initialization) {
    godot::GDExtensionBinding::InitObject init(get_proc,library,initialization);
    init.register_initializer(godot::initialize_kiln);
    init.register_terminator(godot::shutdown_kiln);
    init.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
