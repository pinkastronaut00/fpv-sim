#pragma once
#include "flight/Flight.hpp"

namespace kiln {

// Opt in at a deliberate pad reset only. The solver still runs every tick,
// so loss of support, power use, telemetry and real collisions stay live.
class PadRest {
    using Vec = flight::Vec3;
    using Rot = flight::Quat;
    enum class Phase { Off, New, Waiting, Held };
    Phase phase = Phase::Off;
    unsigned quiet = 0;
    double floorY = 0.;
    Vec launch{}, point{};
    Rot rotation{};

    // Require the same flat support under the centre and all four hubs.
    // The actual contact comes from resolve, independent of proxy radii.
    template<class Site>
    bool level(const Site& site, const flight::Model& m) const {
        const auto& s = m.state;
        for (int i = -1; i < 4; ++i) {
            const auto p = i < 0 ? s.position :
                s.position + s.attitude.rotate(m.motorLocation(i) - m.config.cg);
            const auto h = site.cast(p, p - Vec{0,.16,0}, 0.);
            if (!h.valid() || h.normal.x != 0 || h.normal.z != 0 ||
                !(h.normal.y > .999999 &&
                    std::abs(p.y - .16*h.t - floorY) < .000025)) return false;
        }
        return true;
    }

public:
    void reset(bool onPad = false) {
        phase = onPad ? Phase::New : Phase::Off;
        quiet = 0;
    }
    bool resting() const { return phase == Phase::Held; }
    bool enabled() const { return phase != Phase::Off; }

    // After measuring the ordinary ground-effect height, before Model::step.
    // Include the raw request, even if the controller has not armed yet.
    void beforeStep(const flight::Model& m, const flight::Environment& air, bool armRequested) {
        if (!enabled()) return;
        const auto& s = m.state;
        if (armRequested || air.wind.lengthSq() != 0 || air.turbulence != 0 ||
            !(s.soc > 0)) return reset();
        if (phase == Phase::New) {
            // Only Kiln's cold, upright pad start. A drop test
            // or a reset in open air never becomes eligible on landing.
            const double height = m.config.padOffset();
            if (s.tick != 0 || s.velocity.lengthSq() != 0 || s.omega.lengthSq() != 0 ||
                !(s.attitude.rotate({0,1,0}).y > .99999999 &&
                  std::abs(air.heightAboveSurface - height) < .0001)) return reset();
            launch = s.position;
            floorY = launch.y - air.heightAboveSurface;
            phase = Phase::Waiting;
        }
        if (!(std::abs(s.position.y - air.heightAboveSurface - floorY) < .000025)) return reset();
        for (int i = 0; i < 4; ++i)
            if (s.motor[i] != 0 || s.rpm[i] != 0 || s.duty[i] != 0) return reset();

        // Once held, even a small externally injected movement wakes the body.
        if (resting() && (s.velocity.lengthSq() != 0 || s.omega.lengthSq() != 0 ||
            (s.position-point).lengthSq() != 0 || s.attitude.w != rotation.w ||
            s.attitude.x != rotation.x || s.attitude.y != rotation.y || s.attitude.z != rotation.z))
            reset();
    }

    // After World::resolve, before recording history. Return true only when
    // the just-resolved tick projects back to the settled pose.
    template<class Site>
    bool afterStep(flight::Model& m, const Site& site, double impact) {
        if (!enabled() || phase == Phase::New) return false;
        auto& s = m.state;
        if (!resting()) {
            const auto delta = s.position - launch;
            if (!(s.tick <= 3000 && impact < .5 &&
                  delta.x*delta.x + delta.z*delta.z < flight::sq(.0035))) {
                reset();
                return false;
            }
            if (s.tick <= 250) return false;
        }
        // Reject unsupported motion, substantial impulses or tilt. Instant
        // contact jitter can exceed the final capture speeds for one tick.
        if (!(impact > 0 && impact < .035 && s.velocity.lengthSq() < flight::sq(.026) &&
              s.omega.lengthSq() < flight::sq(.30) && s.attitude.rotate({0,1,0}).y > .99965)) {
            reset();
            return false;
        }
        if (!resting()) {
            if (quiet++ == 0) { point = s.position; rotation = s.attitude; }
            const auto d = s.position - point;
            const auto q = rotation.conjugate() * s.attitude;
            if (!(d.lengthSq() < flight::sq(.00035) && std::abs(d.y) < .000025 &&
                  q.x*q.x + q.y*q.y + q.z*q.z < flight::sq(.001))) {
                quiet = 0;
                return false;
            }
            // 250 supported ticks inside the small pose window. Capture the
            // settled pose, never teleport the body back to its spawn point.
            if (quiet < 250 || s.velocity.lengthSq() > flight::sq(.007) ||
                s.omega.lengthSq() > flight::sq(.07) || impact > .017) return false;
            point = s.position;
            rotation = s.attitude;
        }
        // A new side obstacle can push the body away even if the reported
        // approach speed is zero. Never undo a real depenetration.
        if (!((s.position-point).lengthSq() < flight::sq(.000012)) || !level(site,m)) {
            reset();
            return false;
        }
        phase = Phase::Held;
        s.position = point;
        s.attitude = rotation;
        s.velocity = {};
        s.omega = {};
        // Disarmed step normally seeds these from the prior rate sample.
        // Keep them consistent with the held gyro on an immediate arm.
        s.previousRates = {};
        s.yawDemand = 0.;
        s.specificForce = rotation.inverseRotate({0,flight::gravity,0});
        return true;
    }
};
} // namespace kiln
