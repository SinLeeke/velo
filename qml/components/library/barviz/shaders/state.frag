#version 440
// What the bar's reactives remember between frames, along its width (256 x 2, half floats).
//   row 0: level now, level slow, height of the crest, speed of the crest
//   row 1: wave running right, wave running left (their sum is the water), hits running back from
//          the thumb, heat of a crest just thrown
// `memory` is this same picture one step ago. Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float dt;
    float fresh;       // 1: start over from what sounds now
    float gain;
    vec4 rail;         // x0, x1, thumb, all 0..1 of the width; w: width in design px
    vec4 push;         // hit, speed of the thumb (widths/s), bass, treble
    mat4 low;          // the 48 bands, row by row
    mat4 mid;
    mat4 high;
};
layout(binding = 1) uniform sampler2D memory;

float band(int i) {
    i = clamp(i, 0, 47);
    int k = i % 16;
    return i < 16 ? low[k % 4][k / 4] : i < 32 ? mid[k % 4][k / 4] : high[k % 4][k / 4];
}
float heard(float s) {
    float f = clamp(s, 0.0, 1.0) * 47.0, k = fract(f);
    int i = int(floor(f));
    float a = band(i - 1), b = band(i), c = band(i + 1), d = band(i + 2);
    float v = b + 0.5 * k * (c - a + k * (2.0 * a - 5.0 * b + 4.0 * c - d + k * (3.0 * (b - c) + d - a)));
    v = max(v, 0.0) * gain;
    v = 1.0 - exp(-1.9 * v * (0.35 + v));            // quiet stays low, loud does not pile up at the top
    // It dies out just past the ends of the rail.
    float out_ = max(max(-s, s - 1.0), 0.0);
    return v * exp(-out_ * 26.0);
}
float settle(float v, float to, float tau) { return to + (v - to) * exp(-dt / tau); }
float bump(float x, float w) { return exp(-x * x / (w * w)); }

void main() {
    float u = qt_TexCoord0.x, wide = max(rail.w, 1.0);
    float s = (u - rail.x) / max(rail.y - rail.x, 1e-4);
    float kept = 1.0 - fresh;
    vec4 was = kept * texture(memory, vec2(u, 0.25));
    float to = heard(s), now = settle(was.x, to, to > was.x ? 0.022 : 0.13);
    float rise = max(now - was.x, 0.0);
    if (qt_TexCoord0.y < 0.5) {
        float slow = settle(was.y, to, to > was.y ? 0.16 : 0.75);
        float crest = was.z, speed = was.w;
        if (now >= crest) {
            speed = min(rise / max(dt, 0.004) * 0.16, 1.5);        // thrown by the hit under it
            crest = now;
        }
        speed -= 3.4 * dt;
        crest += speed * dt;
        if (crest < now) { crest = now; speed = 0.0; }
        fragColor = vec4(now, slow, crest, speed);
        return;
    }
    if (fresh > 0.5) { fragColor = vec4(0.0); return; }
    vec4 past = texture(memory, vec2(u, 0.75));
    float step_ = 330.0 * dt / wide;
    // The walls of the glass send each wave back as the other one.
    float a = u - step_, b = u + step_;
    vec2 wa = texture(memory, vec2(abs(a), 0.75)).xy, wb = texture(memory, vec2(1.0 - abs(1.0 - b), 0.75)).xy;
    float right = a < 0.0 ? wa.y : wa.x, left = b > 1.0 ? wb.x : wb.y;
    float from = (u - rail.z) * wide;
    float src = (now - was.x) * 0.34
              + push.x * 0.42 * bump(from, 24.0)
              - push.y * dt * 16.0 * (from / 22.0) * bump(from, 26.0);
    float keep = exp(-dt / 0.85);
    right = clamp(right * keep + src, -1.6, 1.6);
    left = clamp(left * keep + src, -1.6, 1.6);
    // Hits run down the tail and thin out on the way.
    float ride = texture(memory, vec2(min(u + 270.0 * dt / wide, 1.0), 0.75)).z * exp(-dt / 1.1);
    ride = max(ride, push.x * bump(from, 9.0));
    float heat = max(past.w * exp(-dt / 0.26), smoothstep(0.035, 0.16, rise) * step(was.z, now));
    fragColor = vec4(right, left, ride, heat);
}
