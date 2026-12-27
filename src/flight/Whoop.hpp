#pragma once
#include "Flight.hpp"
#include <string_view>

namespace flight {

// Analog ready-to-fly estimates with the reference LAVA II pack. Measured
// catalog dimensions and mass stay separate from electrical fit parameters.
inline Config whoopDefaults(std::string_view id) {
    Config c;
    c.whoop = true;
    c.cells = 1;
    c.blades = 3;
    c.idle = .035;
    c.resistanceOhm = .058;
    c.avionicsWatts = .90;
    c.cg = {0,-.004,0};
    if (id == "meteor75_pro_ii") {
        c.massKg=.04208; c.wheelbaseM=.080; c.kv=21000;
        c.propInches=1.8; c.pitchInches=1.1; c.capacityMah=580; c.escAmps=12;
        c.windingOhm=.125; c.rotorInertia=4.8e-8;
        c.thrustScale=1.075; c.loadScale=.78; c.partialDriveEfficiency=.39; c.partialDriveKnee=.23;
    } else if (id == "air65_champion" || id == "air65_race") {
        const bool champion = id == "air65_champion";
        c.massKg=champion?.0248:.0259; c.wheelbaseM=.065; c.kv=champion?36000:30000;
        c.propInches=1.2; c.pitchInches=.7; c.capacityMah=320; c.escAmps=5;
        c.resistanceOhm=.095; c.windingOhm=champion?.23:.31; c.rotorInertia=1.7e-8;
        c.thrustScale=1.221; c.loadScale=.80; c.partialDriveEfficiency=.27;
    } else {
        const bool champion = id != "air75_race";
        c.massKg=champion?.0328:.0335; c.wheelbaseM=.075; c.kv=champion?28000:25000;
        c.propInches=1.6; c.pitchInches=1.4; c.capacityMah=480; c.escAmps=5;
        c.windingOhm=champion?.195:.225; c.rotorInertia=3.1e-8;
        c.thrustScale=1.090; c.loadScale=.76; c.partialDriveEfficiency=.27;
    }
    return c;
}

inline void whoopScale(Config& c, double referenceCapacity) {
    // Pack variants inform sag. Higher C ratings and transient pack behavior
    // need measured discharge data to distinguish cells of the same capacity.
    c.resistanceOhm *= referenceCapacity / c.capacityMah;
    const double mr2 = c.massKg * sq(c.wheelbaseM);
    c.inertia = Vec3{.115,.214,.12} * mr2;
    const double area = sq(c.wheelbaseM);
    c.dragArea = Vec3{.16,.88,.14} * area;
}

} // namespace flight
