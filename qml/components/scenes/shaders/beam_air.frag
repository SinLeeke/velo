#version 440
#extension GL_GOOGLE_include_directive : require
// The air of the room: the light of the slide crossing the haze, gathered along each line of sight
// and along its reflection on the floor. Drawn small, with an ordered jitter that beam_clean.frag
// averages away. rgb = light; a = how much of the beam is the shadow of the art's dark parts.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
#include "beam.glsl"
layout(binding = 1) uniform sampler2D slide;
layout(binding = 2) uniform sampler2D noise;

const int STEPS = 26;
const float REACH = 0.86;       // of the way to the camera
const float THICK = 11.0;       // how fast lit haze hides what is behind it

float bayer(vec2 p) {
    vec2 a = mod(p, 2.0), b = mod(floor(p * 0.5), 2.0);
    float lo = 2.0 * a.x + 3.0 * a.y - 4.0 * a.x * a.y;
    float hi = 2.0 * b.x + 3.0 * b.y - 4.0 * b.x * b.y;
    return (4.0 * lo + hi + 0.5) / 16.0;
}

// The stretch of the line from + along * q (q in lo..hi) that crosses the art.
vec2 crossing(vec2 from, vec2 along, float lo, float hi) {
    vec2 d = mix(vec2(-1.0), vec2(1.0), step(0.0, along)) * max(abs(along), 1e-3);
    vec2 a = (cover.xy - 3.0 - from) / d, b = (cover.xy + cover.zw + 3.0 - from) / d;
    vec2 first = min(a, b), last = max(a, b);
    lo = max(lo, max(first.x, first.y));
    hi = min(hi, min(last.x, last.y));
    return vec2(lo, max(lo, hi));
}

void main() {
    vec2 px = qt_TexCoord0 * room.xy;
    float u = cover.w, floorY = room.z, behind = lamp.z, eye = lamp.w;
    vec2 mid = cover.xy + 0.5 * cover.zw;

    // With q = lamp / (lamp + z), the point of the slide that lights each point of the line of sight
    // moves in a straight line: only the stretch that crosses the art is marched, in even steps.
    float r = behind / eye;
    vec2 v = px - cam.xy;
    vec2 from = lamp.xy - v * r, along = cam.xy - lamp.xy + v * (1.0 + r);
    float qEnd = behind / (behind + eye * REACH), qHit = 1.0;

    // Below the floor line the line of sight comes from the wall, off the water.
    vec2 from2 = from, along2 = along;
    float mirror = 0.0;
    if (px.y > floorY) {
        float hit = eye * (1.0 - (floorY - cam.y) / v.y);
        qHit = max(qEnd, behind / (behind + hit));
        vec2 g = vec2(cam.x + v.x * (1.0 - hit / eye) - mid.x, hit) / u;
        vec2 wave = textureLod(noise, g * vec2(0.55, 2.6) + vec2(0.04, 0.55) * flow, 0.0).rg - 0.5;
        mirror = mix(0.25, 0.75, smoothstep(0.38, 0.60, textureLod(noise, g * 0.31 + 0.4, 0.0).r));
        from2.y = lamp.y + v.y * r;
        along2.y = 2.0 * floorY - lamp.y - cam.y - v.y * (1.0 + r);
        along2 += wave * vec2(0.10, 0.50) * (px.y - floorY + 0.03 * u);
    }
    vec2 far = crossing(from2, along2, qHit, 1.0), near = crossing(from, along, qEnd, qHit);
    float farLong = far.y - far.x, whole = farLong + near.y - near.x;
    if (whole <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }

    // Beats: a crest of light runs out along the beam from where each one struck the rim.
    float turnAt = atan(px.x - mid.x, mid.y - px.y) / 6.2831853;
    vec3 side;
    for (int k = 0; k < 3; ++k) {
        float d = abs(fract(turnAt - spots[k] + 0.5) - 0.5);
        side[k] = (0.35 + 0.65 * exp(-d * d * 40.0)) * (1.0 - waves[k]) * (1.0 - waves[k]) * wake;
    }

    float jitter = bayer(floor(gl_FragCoord.xy));
    float push = 1.0 - 0.10 * pulse.z - 0.05 * pulse.x;      // the bass shoves the haze outwards
    float dq = whole / float(STEPS);
    vec3 sum = vec3(0.0);
    float dull = 0.0, shade = 0.0, hidden = 0.0;
    bool wasFar = farLong > 0.0;
    for (int i = 0; i < STEPS; ++i) {
        float gone = (float(i) + jitter) * dq;
        bool isFar = gone < farLong;
        float q = isFar ? far.y - gone : near.y - (gone - farLong);
        if (wasFar && !isFar)
            hidden = 0.0;
        wasFar = isFar;
        vec2 s = isFar ? from2 + along2 * q : from + along * q;
        float z = behind / q - behind;
        float stride = length(isFar ? along2 : along) * dq / u;
        vec2 at = lamp.xy + (s - lamp.xy) / q;               // where in the room
        float w = smoothstep(0.1, 0.45, 1.0 - z / eye) * (isFar ? mirror : 1.0);

        vec2 h = (at - mid) / u * push;
        float deep = z / u;
        float a = textureLod(noise, h * 0.21 + vec2(0.11 * deep + 0.23 * flow, 0.17 * deep + 0.06 * flow), 0.0).r;
        float b = textureLod(noise, h * 0.62 + vec2(0.10 * flow - 0.23 * deep, 0.31 * deep + 0.21 * flow) + 0.22 * a, 0.0).g;
        float haze = 0.30 + 1.25 * smoothstep(0.34, 0.74, 0.62 * a + 0.38 * b);
        haze *= 1.0 + 0.8 * exp(-max(floorY - at.y, 0.0) / (0.4 * u));

        // Lit haze hides what is behind it: a line of sight stops at the first bright part of the
        // slide it meets, so a shaft keeps the drawing of that part instead of the average of the
        // whole picture. Dark parts do not stop it: they are the gaps between shafts.
        vec2 uv = (s - cover.xy) / cover.zw;
        float open = gate(uv, 2.0);
        vec3 lit = textureLod(slide, uv, 0.8 + 1.2 * (1.0 - q)).rgb * open;
        float bright = lumOf(lit);
        vec3 front = (vec3(z) - eye * 0.8 * waves.xyz) / (0.28 * u);
        float thin = q * q * sqrt(q);
        float amount = exp(-hidden) * w * haze * thin * stride * (1.0 + 5.0 * dot(side, exp(-front * front)));
        hidden += smoothstep(0.15, 1.1, bright) * stride * THICK;
        sum += lit * amount;
        dull += lumOf(textureLod(slide, uv, 5.0).rgb) * open * amount;
        shade += (1.0 - smoothstep(0.0, 0.5, bright)) * open * exp(-hidden) * w * thin * stride;
    }
    // What the drawing adds over its own blur is what the eye reads as a shaft.
    float shaft = lumOf(sum) / (dull + 0.004);
    fragColor = vec4(sum * min(shaft * shaft, 3.0), shade);
}
