#pragma once
#include "flight/Flight.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

namespace kiln {

// Onboard near-field impression. Mechanical RPM drives every pitched component.
// Levels and microphone colour are relative artistic estimates. See docs/Audio.md.
class Rotors {
    struct Voice {
        double phase, rpm{}, slope{}, current{}, average{}, load{};
        double wander{}, mid{}, high{}, spray{};
    };
    std::array<Voice,4> voice{{{.718}, {.256}, {.927}, {.697}}};
    std::uint32_t rng{0x80952ee1u};
    std::uint64_t previous{};
    int remaining{};
    double volume{}, air{}, wake{}, puff{}, pressure{}, rush{}, edge{};
    double knock{}, ring{}, grit{}, dcL{}, dcR{};
    double rate{}, dt{}, fade{}, drive{}, memory{}, wind{}, flow{};
    double flutter{}, low{}, mid{}, high{}, dc{}, decay{};
    double flutterGain{}, lowGain{}, midGain{}, highGain{};

    double noise() {
        rng ^= rng << 13;
        rng ^= rng >> 17;
        rng ^= rng << 5;
        return double(rng) / 2147483648. - 1.;
    }
    static double filter(double& y, double x, double a) {
        y += a * (x - y);
        if (std::abs(y) < 1.e-18) y = 0.;
        return y;
    }
    // Unit RMS for one-pole-filtered, independent uniform samples in [-1, 1].
    static double normalize(double a) { return std::sqrt(3. * (2. - a) / a); }
    void tune(double hz) {
        rate = hz;
        dt = 1. / rate;
        auto pole = [this](double perSecond) { return 1. - std::exp(-dt * perSecond); };
        fade = pole(150.);
        drive = pole(380.);
        memory = pole(24.);
        wind = pole(32.);
        flow = pole(85.);
        flutter = pole(2. * flight::pi * 14.);
        low = pole(2. * flight::pi * 148.);
        mid = pole(2. * flight::pi * 810.);
        high = pole(2. * flight::pi * 5150.);
        dc = pole(2. * flight::pi * 29.);
        decay = 1. - pole(19.);
        flutterGain = normalize(flutter);
        lowGain = normalize(low);
        midGain = normalize(mid);
        highGain = normalize(high);
    }
    // Positive phase in cycles. Fold to a quarter wave before evaluating sine.
    static double wave(double turns) {
        const double x = (std::abs(turns - int(turns) - .5) - .25) * (2. * flight::pi);
        const double z = x * x;
        return x * (1. + z * (-1./6 + z * (1./120 + z * (-1./5040 + z/362880))));
    }
    static double order(double turns, double cyclesPerSample) {
        // Taper high orders before Nyquist, including for 16 kHz callers.
        return wave(turns) * flight::unit((.46 - cyclesPerSample) * 10.);
    }
    float output(double x, double& baseline) const {
        // Simulate a small mic's low cut. The soft knee leaves quiet passages alone.
        x -= filter(baseline, x, dc);
        const double over = std::abs(x) - .60;
        if (over > 0) x = std::copysign(.60 + over / (1. + 3. * over), x);
        return float(x * volume);
    }

public:
    void reset() { *this = Rotors{}; }
    void strike(double amount) {
        if (amount > 0 && std::isfinite(amount)) {
            knock = (std::max)(knock, flight::unit(amount / 9.));
            ring = 0;
        }
    }
    std::array<float,2> next(const flight::Model& model, double hz, bool audible) {
        if (!std::isfinite(hz) || hz < 16000 || hz > 768000) return {};
        const auto& s = model.state;
        if (hz != rate || previous != s.tick) {
            // The host can submit a full render frame against one physics endpoint.
            // Interpolate RPM across that gap, with a cap for long frames.
            if (hz != rate) tune(hz);
            const auto ticks = s.tick >= previous ? s.tick - previous : 0;
            previous = s.tick;
            remaining = int(hz * flight::bounded(double(ticks), 1., 20.) * .001 + .5);
            for (int j = 0; j < 4; ++j) {
                const double target = flight::bounded(s.rpm[j], 0., 100000.);
                voice[j].slope = (target - voice[j].rpm) / remaining;
            }
        }
        filter(volume, double(audible), fade);
        if (!audible && volume < 1.e-8) volume = 0.;
        filter(air, flight::unit(s.velocity.length() / 42.), wind);
        filter(wake, flight::unit(s.wash), flow);

        const auto& c = model.config;
        const int blades = std::clamp(c.blades, 2, 5);
        const double diameter = (c.whoop ? flight::bounded(c.propInches, 1., 2.20)
                                        : flight::bounded(c.propInches, 4., 6.)) / 5.1;
        const double pitch = (c.whoop ? flight::bounded(c.pitchInches, .4, 2.20)
                                     : flight::bounded(c.pitchInches, 2., 6.)) / 4.3;
        // Relative drive load and mic distance are acoustic estimates. The
        // smaller drives operate on a few phase amps and fractions of a
        // newton. RPM and the actual tip path still determine the sound.
        const double currentReference = c.whoop ? 6.*flight::sq(diameter/(1.8/5.1)) : 32.;
        const double thrustReference = c.whoop ? 1.10*c.massKg*flight::gravity : 13.;
        const double micProximity = c.whoop ?
            flight::bounded(std::sqrt(.225/c.wheelbaseM), 1., 1.55) : 1.;
        double left = 0., right = 0., induced = 0.;
        for (int j = 0; j < 4; ++j) {
            auto& v = voice[j];
            if (remaining > 1) v.rpm += v.slope;
            else v.rpm = flight::bounded(s.rpm[j], 0., 100000.);
            const double amps = flight::bounded(s.phaseA[j] / currentReference, -1., 1.);
            filter(v.current, amps, drive);
            filter(v.average, v.current, memory);
            filter(v.load, flight::unit(s.thrustN[j] / thrustReference), flow);
            const double attack = flight::unit(std::abs(v.current - v.average));
            const double braking = (std::max)(0., -v.current);
            const double motor = std::abs(v.current);
            const double tip = flight::bounded(v.rpm * diameter / 32000., 0., 1.25);
            const double level = std::sqrt(tip) * (.31 + .56 * tip + .13 * v.load);
            induced += level * .25;

            const double hiss = noise();
            const double gust = flight::bounded(filter(v.wander, hiss, flutter) * flutterGain, -3., 3.);
            const double body = filter(v.mid, hiss, mid);
            const double rough = filter(v.high, hiss, high) - body;
            const double band = filter(v.spray, rough, high * (.48 + .38 * tip)) * highGain * 1.75;
            const double step = v.rpm * (dt / 60.) * (1. + (.0022 + .009 * wake) * gust);
            v.phase += step;
            if (v.phase >= 1.) v.phase -= 1.;
            const double p = v.phase;
            const double blade = blades * p;
            const double b = blades * step;
            const double crossing = order(blade, b);
            const double rasp = .18 * pitch + .060 * tip + .27 * attack + .32 * wake;
            const double flutterLevel = .06 + .20 * wake;
            // Shaft imbalance, blade passages at each arm and current-sensitive
            // electrical orders. Seven pole pairs are an estimate for this class.
            const double pulse = .52 * crossing
                + .25 * order(2. * blade + .06, 2. * b)
                + .14 * order(3. * blade + .98, 3. * b)
                + .075 * order(4. * blade + .05, 4. * b);
            const double whine = (.045 + .085 * motor + .065 * attack) * order(7. * p + .12, 7. * step)
                + (.016 + .067 * motor + .050 * braking) * order(14. * p + .05, 14. * step);
            const double sound = level * (.24 * wave(p) + whine
                + pulse * (1. + flutterLevel * gust + .23 * attack)
                + (.082 + .28 * wake) * body * midGain
                + band * rasp * (1. + .46 * crossing + flutterLevel * gust));
            const double nearby = ((j & 1) ? .167 : .143) * micProximity;
            left += sound * (j < 2 ? .82 : 1.18) * nearby;
            right += sound * (j < 2 ? 1.18 : .82) * nearby;
        }
        if (remaining > 0) --remaining;

        // Air passing the mic and intermittent pressure in a powered descent.
        const double windNoise = noise();
        const double burst = flight::bounded(filter(puff, windNoise, flutter) * flutterGain, -2., 2.);
        const double buffeting = filter(pressure, windNoise, low) * lowGain;
        const double body = (filter(rush, windNoise, mid) - pressure) * midGain;
        const double spray = (filter(edge, windNoise, high) - rush) * highGain;
        const double breeze = air * (.36 + .64 * air);
        const double windLevel = breeze * .077 + induced * (.024 + .116 * wake);
        double common = windLevel * (1. + (.24 + .16 * wake) * burst) * (.80 * buffeting + .36 * body + .17 * spray);

        if (knock > 1.e-7) {
            // Short broadband contact, a falling frame mode and irregular grit.
            ring += dt * (61. + 82. * knock);
            if (ring >= 1.) ring -= 1.;
            const double scratch = filter(grit, noise(), high) * highGain;
            common += knock * (.39 * wave(ring + .75)
                + knock * (.15 * wave(5. * ring + .10) + .13 * wave(11. * ring + .80))
                + (.064 + .12 * knock) * scratch * (.45 + .55 * std::abs(burst))
                + .13 * knock * knock * spray);
            knock *= decay;
        }
        return {output(left + common, dcL), output(right + common, dcR)};
    }
};
} // namespace kiln
