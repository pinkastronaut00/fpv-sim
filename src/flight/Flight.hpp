#pragma once

// Standalone five-inch plant. One call is one millisecond, irrespective of render timing.
// SI, right handed. Body +X right, +Y up, -Z forward. Motor order RR, FR, RL, FL.
// Pilot triples (rates/settings) are roll right, pitch forward, yaw right, in that order.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

namespace flight {

inline constexpr double dt = 0.001;
inline constexpr double gravity = 9.80665;
inline constexpr double pi = 3.14159265358979323846;
inline constexpr double degToRad = pi / 180.0;
inline constexpr double radToDeg = 180.0 / pi;

inline double bounded(double v, double low, double high) {
    return v >= low ? (v <= high ? v : high) : low;
}
inline double unit(double v) { return bounded(v, 0.0, 1.0); }
inline double sq(double v) { return v * v; }

struct Vec3 {
    double x{}, y{}, z{};
    double& operator[](int i) { return i == 0 ? x : i == 1 ? y : z; }
    double operator[](int i) const { return i == 0 ? x : i == 1 ? y : z; }
    Vec3 operator+(Vec3 v) const { return {x + v.x, y + v.y, z + v.z}; }
    Vec3 operator-(Vec3 v) const { return {x - v.x, y - v.y, z - v.z}; }
    Vec3 operator-() const { return {-x, -y, -z}; }
    Vec3 operator*(double a) const { return {x * a, y * a, z * a}; }
    Vec3 operator/(double a) const { return *this * (1.0 / a); }
    Vec3& operator+=(Vec3 v) { return *this = *this + v; }
    Vec3& operator-=(Vec3 v) { return *this = *this - v; }
    Vec3& operator*=(double a) { return *this = *this * a; }
    Vec3& operator/=(double a) { return *this = *this / a; }
    double dot(Vec3 v) const { return x * v.x + y * v.y + z * v.z; }
    Vec3 cross(Vec3 v) const { return {y * v.z - z * v.y, z * v.x - x * v.z, x * v.y - y * v.x}; }
    double lengthSq() const { return dot(*this); }
    double length() const { return std::sqrt(lengthSq()); }
    Vec3 normalized() const { const double n = length(); return n > 1e-12 ? *this / n : Vec3{}; }
};
inline Vec3 operator*(double a, Vec3 v) { return v * a; }

struct Quat {
    double w{1.0}, x{}, y{}, z{};
    static Quat yaw(double rightRadians) {
        return {std::cos(rightRadians * 0.5), 0, -std::sin(rightRadians * 0.5), 0};
    }
    static Quat axisAngle(Vec3 unitAxis, double radians) {
        const Vec3 v = unitAxis * std::sin(radians * 0.5);
        return {std::cos(radians * 0.5), v.x, v.y, v.z};
    }
    Quat operator*(Quat q) const {
        return {w*q.w - x*q.x - y*q.y - z*q.z, w*q.x + x*q.w + y*q.z - z*q.y,
                w*q.y - x*q.z + y*q.w + z*q.x, w*q.z + x*q.y - y*q.x + z*q.w};
    }
    Quat conjugate() const { return {w, -x, -y, -z}; }
    Quat normalized() const {
        const double a = 1.0 / std::sqrt(w*w + x*x + y*y + z*z);
        return {w*a, x*a, y*a, z*a};
    }
    Vec3 rotate(Vec3 v) const {
        const Vec3 u{x,y,z};
        const Vec3 t = 2.0 * u.cross(v);
        return v + w*t + u.cross(t);
    }
    Vec3 inverseRotate(Vec3 v) const { return conjugate().rotate(v); }
};

struct Controls {
    double roll{}, pitch{}, yaw{}, throttle{};
    bool armed{};
};

struct Environment {
    Vec3 wind{};                     // world m/s
    double heightAboveSurface{100};  // metres below rotor plane, large when no hit
    double turbulence{};             // gust amplitude, m/s
};

enum class RateType { Actual, Betaflight };
using Motors = std::array<double, 4>;

struct Config {
    // All defaults are estimates, unrelated to any particular pilot's hardware.
    double massKg{0.670};
    Vec3 inertia{0.00170, 0.00295, 0.00145}; // principal moments kg m^2, pitch/yaw/roll
    Vec3 cg{};                               // relative to motor square centre, body m
    double wheelbaseM{0.225};
    double kv{1850};                         // mechanical RPM per volt
    double propInches{5.1}, pitchInches{4.3};
    int blades{3}, cells{6};
    double capacityMah{1300}, resistanceOhm{0.024}; // pack and leads
    double escAmps{50};
    double windingOhm{0.16};                 // effective drive resistance, not line-to-line
    double rotorInertia{0.0000055};          // bell + prop, kg m^2 per motor
    double idle{0.055};                      // minimum normalized ESC command while armed
    double avionicsWatts{8.0};
    Vec3 dragArea{0.012, 0.036, 0.009};      // Cd x projected area, m^2
    double airDensity{1.225};
    double initialSoc{1.0};
    bool infiniteBattery{};
    bool propsOut{};
    bool whoop{};
    double thrustScale{1.0}, loadScale{1.0};
    double partialDriveEfficiency{0.94}, partialDriveKnee{};

    double ductRadius() const { return whoop ? propInches*.0127+.0018 : 0.; }
    double skidDepth() const { return whoop ? ductRadius()+.002 : .065; }
    double padOffset() const {
        return whoop ? skidDepth()+cg.y+.007 : .072+(std::max)(0.,cg.y);
    }
    bool groundEffect{true}, propwash{true};
    bool xing5140Fit{};                       // specific 24 V motor/prop test pairing only

    RateType rateType{RateType::Actual};
    Vec3 centerDps{140, 140, 120}, maxDps{700, 700, 560};
    Vec3 rcRate{1, 1, 1}, superRate{0.70, 0.70, 0.65};
    Vec3 expo{0.25, 0.25, 0.20}, rateLimitDps{1998, 1998, 1998};
};

// Static setpoint curves. No smoothing, receiver shaping, or firmware processing.
inline Vec3 commandDps(const Config& cfg, Controls in) {
    Vec3 out{in.roll, in.pitch, in.yaw};
    for (int i = 0; i < 3; ++i) {
        const double x = std::isfinite(out[i]) ? bounded(out[i], -1, 1) : 0;
        const double u = std::abs(x), e = unit(cfg.expo[i]);
        const double limit = bounded(cfg.rateLimitDps[i], 0, 1998);
        double gain;
        if (cfg.rateType == RateType::Actual) {
            const double center = cfg.centerDps[i];
            const double span = (std::max)(0.0, cfg.maxDps[i] - center);
            gain = center + span * u * (1 + e * (sq(x*x) - 1));
        } else {
            const double base = cfg.rcRate[i] + 14.54 * (std::max)(0.0, cfg.rcRate[i] - 2.0);
            gain = 200 * base * (1 + e * (u*u*u - 1)) / bounded(1 - cfg.superRate[i]*u, 0.01, 1.0);
        }
        out[i] = bounded(x * gain, -limit, limit);
    }
    return out;
}

struct State {
    Vec3 position{}, velocity{};               // world, at centre of mass
    Quat attitude{};                           // body to world
    Vec3 omega{};                              // body rad/s around +X,+Y,+Z
    Vec3 specificForce{0, gravity, 0};          // ideal accelerometer, body m/s^2
    Vec3 targetDps{};                          // pilot axes, local controller only
    Motors motor{}, rpm{}, thrustN{}, phaseA{};
    double voltage{25.2}, current{}, usedMah{}, soc{1};
    std::uint64_t tick{};
    double wash{}, groundGain{1};
    bool saturated{};

    // Include all integrator/filter state so snapshots can be replayed.
    Motors duty{}, motorC{25,25,25,25};
    Vec3 integral{}, previousRates{}, filteredSlope{};
    double polarization{}, yawDemand{};
    bool reversing{};                          // sim recovery only, includes rotor rundown
};

class Model {
public:
    Config config{};
    State state{};

    Model() = default;
    explicit Model(const Config& c) : config(c) { reset(); }

    void reset(Vec3 position = {}, double yawRadians = 0) {
        state = State{};
        state.position = position;
        state.attitude = Quat::yaw(yawRadians);
        state.soc = unit(config.initialSoc);
        state.voltage = openCircuit();
    }

    Vec3 ratesDps() const {
        return Vec3{-state.omega.z, -state.omega.x, -state.omega.y} * radToDeg;
    }

    double openCircuit() const {
        const double f = state.soc;
        const double cell = f < 0.10 ? 3.25 + 3.5*f : f < 0.80 ? 3.60 + (f-0.10)*0.45
                                                          : 3.915 + (f-0.80)*1.425;
        return (cell + (config.whoop ? .15*f : 0.)) * config.cells;
    }

    // Host applies contact impulse to velocity and position after its sweep.
    // Pass just the resulting change in world velocity here for the virtual IMU.
    void contact(Vec3 deltaVelocityWorld) {
        state.specificForce += state.attitude.inverseRotate(deltaVelocityWorld / dt);
    }

    // After the normal impulse, before rigid sliding friction. The host passes
    // one shared friction budget in N s and applies at most the remainder.
    // worldNormal is the unit contact normal pointing away from the obstacle.
    double rotorContact(int motor, Vec3 worldNormal, double frictionBudgetNs) {
        State& s = state;
        const Config& c = config;
        if (motor < 0 || motor >= 4 || s.rpm[motor] <= 0 || frictionBudgetNs <= 0)
            return frictionBudgetNs;

        // The collision proxy is a sphere. Only its equator can hit a blade.
        // The catalog's largest 5-inch prop envelope is 7 mm thick.
        const Vec3 rim = s.attitude.inverseRotate(worldNormal) * (-0.0127*c.propInches);
        constexpr double halfThicknessM = 0.0035;
        const double overlap = 1 - sq(rim.y/halfThicknessM);
        if (overlap <= 0) return frictionBudgetNs;
        const Vec3 tangent = Vec3{0,1,0}.cross(rim);
        const double radius = tangent.length();
        if (radius <= 0) return frictionBudgetNs;
        const Vec3 direction = tangent * (spin(motor)/radius);

        // The hub transmits force and bending moment to the frame. The part
        // of the rim moment about the spindle slows the rotor.
        const Vec3 hub = motorLocation(motor) - c.cg;
        Vec3 moment = (hub + rim).cross(direction);
        moment.y = hub.cross(direction).y;
        Vec3 angular;
        for (int j = 0; j < 3; ++j) angular[j] = moment[j]/c.inertia[j];
        const double omega = s.rpm[motor]*(2*pi/60);
        const double slip = s.attitude.inverseRotate(s.velocity).dot(direction)
                          + s.omega.dot(moment) + radius*omega;
        if (slip <= 0) return frictionBudgetNs;

        const double inverseMass = 1/c.massKg + moment.dot(angular) + sq(radius)/c.rotorInertia;
        const double stop = omega*c.rotorInertia/radius;
        const double impulse = (std::min)({frictionBudgetNs*overlap, slip/inverseMass, stop});
        s.velocity -= s.attitude.rotate(direction)*(impulse/c.massKg);
        s.omega -= angular*impulse;
        s.rpm[motor] *= (std::max)(0.0, 1 - impulse/stop);
        return frictionBudgetNs - impulse;
    }

    double hoverThrottle() const {
        const Prop p(config);
        const double n = std::sqrt(config.massKg * gravity / (4*p.kT));
        const double amps = (p.load(n) + p.friction(n)) / p.ktMotor;
        const double needed = 60*n/config.kv + amps*config.windingOhm;
        const double watts = 4*amps*needed/escEfficiency + config.avionicsWatts;
        const double v = openCircuit();
        auto busFor = [&](double draw) {
            return 0.5 * (v + std::sqrt((std::max)(0.0, v*v - 4*draw*config.resistanceOhm)));
        };
        double bus = busFor(watts);
        if (config.whoop) {
            for (int i=0; i<6; ++i)
                bus = busFor(4*amps*needed/driveEfficiency(needed/bus) + config.avionicsWatts);
        }
        const double command = config.xing5140Fit ? Bench5140::command(needed/bus) : needed/bus;
        return unit((command - config.idle) / (1 - config.idle));
    }

    // For static comparisons and airborne test starts only. Ordinary reset is cold.
    void primeHover() {
        const Prop p(config);
        const double n = std::sqrt(config.massKg * gravity / (4*p.kT));
        const double command = config.idle + (1 - config.idle)*hoverThrottle();
        state.rpm.fill(n*60);
        state.duty.fill(config.xing5140Fit ? Bench5140::drive(command) : command);
        state.motor.fill(command);
        state.thrustN.fill(config.massKg * gravity / 4);
    }

    // An external command is the final normalized ESC duty including armed idle.
    // Host must set armed false on failsafe. Host owns all contact and reset decisions.
    void step(Controls in, const Environment& env = {}, const Motors* externalMotors = nullptr) {
        integrate(in, env, externalMotors, false);
    }

    // Simulation-only reverse drive. Never route these commands through a flight controller.
    void stepReverse(const Environment& env, const Motors& reverse) {
        Controls demand{};
        demand.armed = true;
        integrate(demand, env, &reverse, true);
    }

private:
    void integrate(Controls in, const Environment& env, const Motors* externalMotors, bool reverse) {
        State& s = state;
        const Config& c = config;
        const Prop p(c);
        // Cut the command immediately, then brake residual reverse rotation
        // through the existing current limits before allowing forward drive.
        if (reverse) s.reversing = true;
        else if (s.reversing) {
            in.armed = false;
            s.duty.fill(0);
            if (*std::max_element(s.rpm.begin(),s.rpm.end()) < 1) s.reversing = false;
        }
        const bool powered = in.armed && s.soc > 0;
        s.saturated = false;
        if (!powered || externalMotors) {
            s.targetDps = {};
            s.integral = {};
            s.previousRates = ratesDps() * degToRad;
            s.yawDemand = s.previousRates.z;
            s.filteredSlope = {};
            for (int i = 0; i < 4; ++i)
                s.motor[i] = powered ? unit((*externalMotors)[i]) : 0;
        } else {
            s.targetDps = commandDps(c, in);
            runController(unit(in.throttle));
        }
        const Vec3 air = s.attitude.inverseRotate(s.velocity - windAtTick(env));
        updateWake(env, p, air);
        updateBus(powered || (s.reversing && s.soc > 0));

        Vec3 force{}, torque{};
        const double airspeed = air.length();
        for (int i = 0; i < 3; ++i) {
            force[i] = -0.5*c.airDensity*c.dragArea[i]*airspeed*air[i];
            const double damping = c.whoop ? c.inertia[i]/Vec3{.00170,.00295,.00145}[i] : 1.;
            torque[i] = -damping*(0.0007 + 0.00009*std::abs(s.omega[i]))*s.omega[i];
        }
        double spinMomentum = 0;
        for (int i = 0; i < 4; ++i) {
            const Vec3 arm = motorLocation(i) - c.cg;
            const Vec3 inflow = air + s.omega.cross(arm);
            const double n0 = s.rpm[i] / 60.0;
            const double axial = s.reversing ? -inflow.y : inflow.y;
            const double advance = bounded(axial /
                (n0*(axial > 0 ? p.axialLength : p.diameter) + 1.0), -0.55, 1.1);
            const double load = p.load(n0)*(1 - 0.46*advance) + p.friction(n0);
            const double drive = p.ktMotor*s.phaseA[i];
            const double n1 = (std::max)(0.0, n0 + dt*(drive - load)/(2*pi*c.rotorInertia));
            const double n = 0.5*(n0+n1);
            s.rpm[i] = 60*n1;
            const double lift = (std::max)(0.05, 1 - 0.94*advance);
            const double disturbed = s.wash > 0 ? 1 - s.wash*(0.095 + 0.075*std::sin(
                (86.0 + i*13.0)*dt*static_cast<double>(s.tick) + i*2.23)) : 1;
            s.thrustN[i] = p.kT*n*n*lift*disturbed*s.groundGain;
            const double h = -p.lateral*n;
            // Backwards props have reduced lift. Estimate only, unmeasured.
            if (s.reversing) s.thrustN[i] *= 0.55;
            const Vec3 rotorForce{h*inflow.x, s.reversing ? -s.thrustN[i] : s.thrustN[i], h*inflow.z};
            force += rotorForce;
            torque += arm.cross(rotorForce);
            // Stator reaction includes rotor acceleration and prop loading, exactly once.
            const double direction = spin(i);
            torque.y -= direction*(drive - p.friction(n0));
            spinMomentum += direction*2*pi*c.rotorInertia*n;
        }
        // Midpoint Euler equations limit energy drift during combined-axis tumbles.
        const Vec3 I = c.inertia;
        const auto alpha = [&](Vec3 w) {
            const Vec3 momentum{I.x*w.x, I.y*w.y + spinMomentum, I.z*w.z};
            const Vec3 rhs = torque - w.cross(momentum);
            return Vec3{rhs.x/I.x, rhs.y/I.y, rhs.z/I.z};
        };
        const Vec3 deltaW = dt * alpha(s.omega + (0.5*dt)*alpha(s.omega));
        const Vec3 rotation = (s.omega + 0.5*deltaW) * dt;
        s.omega += deltaW;
        const double angle = rotation.length();
        Quat mid = s.attitude;
        if (angle > 1e-15)
        {
            const Quat halfRotation = Quat::axisAngle(rotation/angle, 0.5*angle);
            mid = s.attitude * halfRotation;
            s.attitude = (mid * halfRotation).normalized();
        }

        s.specificForce = force/c.massKg;
        const Vec3 accel = mid.rotate(s.specificForce) - Vec3{0,gravity,0};
        s.position += dt * (s.velocity + 0.5*dt*accel);
        s.velocity += dt * accel;
        ++s.tick;
    }

public:
    Vec3 motorLocation(int i) const {
        const double arm = config.wheelbaseM * 0.3535533905932738;
        return {i < 2 ? arm : -arm, 0, (i & 1) ? -arm : arm};
    }

private:
    static constexpr double escEfficiency = 0.965;
    // Optional static bench fit derived in tests/flight/derive_fit.py.
    // RPM and effective PWM are inferred quantities. Neither was measured.
    struct Bench5140 {
        struct Point { double command, duty, rps, cp; };
        inline static constexpr Point knots[] = {
            {0.50, 0.6216183754, 396.425471, 0.0513598279},
            {0.60, 0.7104337913, 447.608915, 0.0496239365},
            {0.80, 0.8702239869, 520.889751, 0.0581658258},
            {1.00, 1.0000000000, 562.592588, 0.0722492355},
        };
        static constexpr double ct = 0.1289838821;
        static double interpolate(double x, double Point::*input, double Point::*output) {
            for (int i=1; i<4; ++i) {
                if (x <= knots[i].*input) {
                    const Point a=knots[i-1], b=knots[i];
                    const double t=unit((x - a.*input)/(b.*input - a.*input));
                    return a.*output + t*(b.*output - a.*output);
                }
            }
            return knots[3].*output;
        }
        // With no low-throttle data, smoothly reduce the inferred duty offset
        // towards zero. Solve the same relation backwards for hover estimates.
        static double drive(double x) {
            if (x < 0.5) return x + 4*(knots[0].duty - 0.5)*x*x;
            return interpolate(x, &Point::command, &Point::duty);
        }
        static double command(double d) {
            if (d < knots[0].duty) return 2*d / (1 + std::sqrt(1 + 16*(knots[0].duty - 0.5)*d));
            return interpolate(d, &Point::duty, &Point::command);
        }
    };
    struct Prop {
        double diameter, axialLength, lateral, kT, kQ, ktMotor, bearingDrag;
        bool fitted;
        explicit Prop(const Config& c) {
            diameter = 0.0254*c.propInches;
            fitted = c.xing5140Fit;
            const double ratio = (c.pitchInches/c.propInches) / (4.3/5.1);
            const double solidity = 1 + 0.21*(c.blades - 3);
            // Relative positive-advance trend from the UIUC APC Sport data
            // in docs/Flight.md. Keep the reference prop and descent unchanged.
            axialLength = diameter * (1 + 0.65*(ratio - 1));
            // First-order crossflow force scales with air density, blade area,
            // tip speed and transverse airspeed. Retain the stock coefficient.
            const double size = c.propInches/5.1;
            lateral = 0.000045*(c.airDensity/1.225)*solidity*size*size*size;
            const double scale = solidity*c.airDensity*sq(diameter*diameter);
            kT = scale * (fitted ? Bench5140::ct : 0.147*(0.48 + 0.52*ratio));
            kQ = scale * diameter / (2*pi) * (fitted ? 1.0 : 0.082*(0.15 + 0.85*ratio));
            ktMotor = 60/(2*pi*c.kv);
            if (c.whoop) {
                kT *= c.thrustScale;
                kQ *= c.loadScale;
            }
            bearingDrag = .000007 * (c.whoop ? size*size*size : 1.);
        }
        double load(double n) const {
            if (!fitted) return kQ*n*n;
            using P = Bench5140::Point;
            return kQ*n*n*Bench5140::interpolate(n, &P::rps, &P::cp);
        }
        double friction(double n) const { return bearingDrag*n; }
    };
    double spin(int i) const {
        return ((i == 1 || i == 2) != config.propsOut) ? 1.0 : -1.0;
    }
    Vec3 windAtTick(const Environment& env) const {
        if (env.turbulence <= 0) return env.wind;
        const double t = dt * static_cast<double>(state.tick);
        const Vec3 a = state.position;
        return env.wind + env.turbulence * Vec3{
            0.68*std::sin(2.7*t + 0.13*a.z) + 0.32*std::sin(8.0*t + 0.5*a.y),
            0.32*std::sin(4.1*t + 0.20*a.x),
            0.61*std::sin(3.0*t + 0.14*a.x) + 0.39*std::sin(7.1*t + 0.4*a.y)};
    }
    void updateWake(const Environment& env, const Prop& p, Vec3 air) {
        State& s = state;
        const double lateral2 = sq(air.x) + sq(air.z);
        const double level = unit(s.attitude.rotate({0,1,0}).y);
        const double h = (std::max)(0.0, env.heightAboveSurface) / p.diameter;
        s.groundGain = 1 + (config.groundEffect && h < 3 ?
            0.15*level*level*sq(1 - h/3) / ((1 + 4*h*h)*(1 + lateral2/64)) : 0);
        // Descent into a powered wake. Bound the disturbance and let oblique
        // translation clear it. An unpowered drop must not create its own wake.
        const double lift = s.thrustN[0] + s.thrustN[1] + s.thrustN[2] + s.thrustN[3];
        const double vi = std::sqrt(lift / (2 * config.airDensity * pi * sq(p.diameter)));
        const double descent = -air.y / (vi + 0.25);
        const double wake = config.propwash ? unit(vi/4) * unit((descent-0.18)/0.5) *
                            unit((2.4-descent)/0.8) / (1 + lateral2/12.0) : 0.0;
        s.wash += (wake - s.wash)*(wake > s.wash ? 0.021 : 0.012);
    }

    // Internal Acro fallback. Closed-loop on gyro rates only, no attitude correction.
    void runController(double throttle) {
        State& s = state;
        const Config& c = config;
        const Vec3 rates = ratesDps()*degToRad;
        Vec3 demand = s.targetDps*degToRad;
        s.yawDemand += 0.14*(demand.z - s.yawDemand);
        demand.z = s.yawDemand;
        const Vec3 error = demand - rates;
        s.filteredSlope += ((rates - s.previousRates)/dt - s.filteredSlope)*0.28;
        s.previousRates = rates;
        const double base = c.idle + throttle*(1-c.idle);
        const double scale = bounded(0.36 / (base + 0.09), 0.52, 1.6);
        // Approximate static load transfer, then let the integral remove residual
        // bias. No command here references world up or the current attitude.
        const double trim = base*(0.52 + 0.12*base)/(0.3535533905932738*c.wheelbaseM);
        const double ff = 0.00086*std::sqrt(scale);
        // A ducted 1S airframe reaches rate setpoints with smaller mixer
        // differences. Reduce the yaw correction separately from cyclic.
        const double cyclic = c.whoop ? .53 : 1.;
        const double yaw = c.whoop ? .36 : 1.;
        const double a = -trim*c.cg.x + cyclic*(ff*demand.x +
                         scale*(0.026*error.x - 0.00040*s.filteredSlope.x)) + s.integral.x;
        const double b = trim*c.cg.z + cyclic*(ff*demand.y +
                         scale*(0.028*error.y - 0.00044*s.filteredSlope.y)) + s.integral.y;
        const double y = yaw*(0.31*error.z + 0.0038*demand.z) + s.integral.z;

        double lo = 0, hi = 0;
        Motors mix{};
        for (int i = 0; i < 4; ++i) {
            mix[i] = (i < 2 ? -a : a) + ((i & 1) ? -b : b) + spin(i)*y;
            lo = (std::min)(lo, mix[i]);
            hi = (std::max)(hi, mix[i]);
        }
        const double span = hi - lo;
        const double k = span > 1 - c.idle ? (1 - c.idle)/span : 1;
        const double collective = bounded(base, c.idle - lo*k, 1 - hi*k);
        s.saturated = k < 1 || collective != base;
        for (int i = 0; i < 4; ++i) s.motor[i] = unit(collective + k*mix[i]);
        for (int i = 0; i < 3; ++i) {
            if (k == 1 || s.integral[i]*error[i] < 0) {
                const double gain = i == 2 ? yaw*1.85 : cyclic*0.14*scale/(1 + sq(0.08*s.filteredSlope[i]));
                s.integral[i] = bounded(s.integral[i] + gain*bounded(error[i], -0.60, 0.60)*dt, -0.12, 0.12);
            }
        }
    }

    // Lump accessory outside the drivetrain. The 1S drive uses an empirical
    // part-load loss curve for omitted motor and commutation effects, blending
    // into the existing full-drive efficiency at bench throttle.
    double driveEfficiency(double duty) const {
        if (!config.whoop) return escEfficiency;
        double blend = unit(duty);
        if (config.partialDriveKnee > 0.) {
            // Larger stators recover from the fitted low-duty loss region
            // before reaching the high-load part common to all the drives.
            blend = unit((duty-config.partialDriveKnee)/.34);
            blend = blend*blend*(3.-2.*blend);
        }
        return config.partialDriveEfficiency +
               (escEfficiency-config.partialDriveEfficiency)*blend;
    }

    // Solve the Thevenin pack and all four current-limited drives at the same voltage.
    void updateBus(bool powered) {
        State& s = state;
        const Config& c = config;
        Motors emf{}, conductance{}, limit{};
        for (int i = 0; i < 4; ++i) {
            const double requested = c.xing5140Fit ? Bench5140::drive(s.motor[i]) : s.motor[i];
            s.duty[i] = powered ? s.duty[i] + 0.55*(requested - s.duty[i]) : 0;
            emf[i] = s.rpm[i]/c.kv;
            conductance[i] = 1.0 / (c.windingOhm * (1 + 0.0039*(s.motorC[i] - 25)));
            limit[i] = c.escAmps * bounded((165 - s.motorC[i])/45, 0.25, 1);
        }
        const double r = c.resistanceOhm*(0.82 + 0.30*sq(1-s.soc));
        const double v0 = openCircuit() - s.polarization;
        const double accessory = s.soc > 0 ? c.avionicsWatts / (std::max)(1.0, v0) : 0;
        double low = 0.0, high = v0;
        double bus = bounded(s.voltage, low, high);
        double amps = 0;
        // Keep the normal Newton path. Near a current limit, its slope can
        // reverse and the last trial can be far from a solution. Finish such
        // steps by halving the sign bracket and recomputing every drive.
        // With the host's 25.2 V span and residual slope below 13 in
        // magnitude, 32 halvings bound the voltage residual below 1e-7 V.
        constexpr int fastTrials = 8, halvings = 32;
        for (int trial = 1; trial <= fastTrials + halvings; ++trial) {
            amps = accessory;
            double slope = 0;
            for (int i = 0; i < 4; ++i) {
                const double d = s.duty[i];
                const double efficiency = driveEfficiency(d);
                const double phase = (d*bus - emf[i])*conductance[i];
                s.phaseA[i] = powered ? bounded(phase, -0.55*limit[i], limit[i]) : 0;
                if (s.phaseA[i] > 0) {
                    if (phase < limit[i]) {
                        amps += d*s.phaseA[i]/efficiency;
                        slope += d*d*conductance[i]/efficiency;
                    } else {
                        // While current-limiting, effective duty is lower than the
                        // requested duty. Account only for delivered electrical power.
                        const double clampedA = (emf[i] + limit[i]/conductance[i])*limit[i]/(bus*efficiency);
                        amps += clampedA;
                        slope -= clampedA/bus;
                    }
                }
            }
            const double residual = bus + r*amps - v0;
            if (std::abs(residual) < 1e-7 || trial == fastTrials + halvings) break;
            if (residual > 0) high = bus; else low = bus;
            const double derivative = 1+r*slope;
            if (trial < fastTrials && derivative > 0) {
                const double next = bus - residual/derivative;
                if (next > low && next < high) {
                    bus = next;
                    continue;
                }
            }
            bus = (low+high)*0.5;
        }
        for (int i = 0; i < 4; ++i) {
            if (s.phaseA[i] >= limit[i] || s.phaseA[i] <= -0.55*limit[i]) s.saturated = true;
            const double loss = sq(s.phaseA[i])/conductance[i];
            s.motorC[i] += dt*(loss - (0.42 + s.rpm[i]*0.000029)*(s.motorC[i]-25))/13.0;
        }
        s.voltage = bus;
        s.current = amps;
        s.polarization += (0.18*c.resistanceOhm*s.current - s.polarization)*dt/0.18;
        // Testing holds the starting charge, not the loaded bus voltage.
        if (c.infiniteBattery) return;
        const double availableMah = c.capacityMah*unit(c.initialSoc);
        s.usedMah = (std::min)(availableMah, s.usedMah + s.current*dt/3.6);
        // A rounded divide can otherwise leave the last fraction of a charge
        // positive indefinitely once the mAh counter reaches its ceiling.
        s.soc = s.usedMah >= availableMah ? 0 : unit(unit(c.initialSoc) - s.usedMah/c.capacityMah);
    }
};

} // namespace flight
