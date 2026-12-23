#version 440
#extension GL_GOOGLE_include_directive : require
// «Aurora»: the night behind the cover. Curtains of light hang over dark water: each burns along its
// foot, where a beat runs in the third colour, and fades upwards in rays from one colour of the cover
// to the other. The water gives it all back, broken. The pointer lifts the cloth like a hand.
// Compile with scripts/build_shaders.ps1.
#include "aurora.glsl"

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(binding = 1) uniform sampler2D folds;
layout(binding = 2) uniform sampler2D slotA;
layout(binding = 3) uniform sampler2D slotB;

#include "room.glsl"

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float sat(vec3 c) { float M = max(c.r, max(c.g, c.b)); return (M - min(c.r, min(c.g, c.b))) / max(M, 1e-3); }
vec3 burning(vec3 c) {                 // the same hue, as light: brighter and purer than on paper
    c = max(mix(vec3(lumOf(c)), c, 1.7), 0.0);
    return c / max(max(c.r, max(c.g, c.b)), 0.04);
}

// The sky at (x, e): e = height over the water. x = light of the first colour, y = of the second,
// z = of the third, w = white heat. `soft` blurs it, for the water.
vec4 sky(float x, float e, float soft) {
    float H = room.y, aspect = room.x / H;
    vec2 hold = vec2((hand.x - 0.5 * room.x) / H, max((room.z - hand.y) / H, 0.03));
    float dx = x - hold.x, reach = exp(-dx * dx / 0.030), wide = exp(-dx * dx / 0.075);
    float dy = e - hold.y;
    x -= hand.w / H * exp(-(dx * dx + dy * dy) / 0.045);           // the cloth goes along with the hand
    float at = 0.5 + 0.5 * (x * (1.0 - 0.16 * e) + 0.012 * sin(9.0 * e + TAU * flow)) / (0.5 * aspect * cam.z);
    vec4 m = vec4(0.0);
    for (int i = 0; i < SHEETS * TURNS; ++i) {
        vec4 f = textureLod(folds, vec2(at, (float(i) + 0.5) / float(SHEETS * TURNS)), 0.0);
        if (f.z < 0.002)
            continue;
        float near = 1.0 - 0.22 * float(i / TURNS);
        f.x += (hold.y - 0.03 - f.x) * hand.z * reach * 0.62 * near;
        f.y *= 1.0 + 0.55 * hand.z * wide;
        f.z *= 1.0 + (0.55 + 0.9 * pulse.w) * hand.z * wide;
        float above = e - f.x, up = max(above, 0.0), edge = 0.007 + 0.035 * f.y + soft;
        float burn = smoothstep(-edge, edge, above) * exp(-up / (f.y + soft));
        float high = clamp(up / (f.y * 1.9), 0.0, 1.0);
        float hem = exp(-abs(above) / (0.006 + 0.5 * soft));
        m.xy += f.z * burn * vec2(1.0 - high, 0.18 + 0.95 * high);
        m.x += 0.045 * f.z * exp(-abs(above) / 0.09);               // the air it lights around it
        m.z += (0.22 * f.z + 1.5 * f.w) * (hem + 0.35 * burn) + 0.55 * f.z * burn * high * high;     // and its tips
        m.w += 0.11 * f.z * hem;
    }
    return m;
}

void main() {
    vec2 px = qt_TexCoord0 * room.xy;
    float H = room.y, u = cover.z, line = room.z;
    vec2 mid = cover.xy + 0.5 * cover.zw;
    float q = 1.0 - (1.0 - quiet(px, quietA, 130.0)) * (1.0 - quiet(px, quietB, 130.0)) * (1.0 - quiet(px, quietC, 110.0));

    // Two colours of the cover blend and the third stands out. A cover in black and white has only
    // that one: then the curtains are of it, and the greys are their silver tops.
    vec3 a = toLinear(colorA.rgb), b = toLinear(colorB.rgb), c = toLinear(pop.rgb);
    float grey = 1.0 - smoothstep(0.30, 0.72, max(sat(a), sat(b)));
    a = mix(burning(a), burning(c), 0.88 * grey);
    b = mix(burning(b), mix(burning(b), burning(c), 0.35), grey);
    c = burning(c);
    b = mix(b, 0.5 * (a + c), 0.62 * (1.0 - smoothstep(0.20, 0.60, sat(toLinear(colorB.rgb)))));   // a grey one is no light

    float x = (px.x - 0.5 * room.x) / H, e = (line - px.y) / H;
    vec3 light = vec3(0.0);
    float mass = 0.0;
    if (e >= 0.0) {
        vec4 m = sky(x, e, 0.0);
        light = m.x * a + m.y * b * 0.85 + m.z * c + m.w * vec3(1.0);
        mass = m.x + m.y;
        // Stars, where the light leaves room for them.
        vec2 g = px / 58.0, cell = floor(g);
        float pick = hash(cell);
        vec2 off = (g - cell - 0.2 - 0.6 * vec2(hash(cell + 7.0), hash(cell + 13.0))) * 58.0;
        float glint = 0.55 + 0.45 * sin(TAU * (flow * 4.0 + pick * 9.0)) * (0.5 + tones.z * wake);
        float star = step(0.52, pick) * exp(-dot(off, off) / (0.5 + 1.3 * fract(pick * 17.0))) * glint;
        light += star * (0.55 + 0.9 * fract(pick * 31.0)) * mix(vec3(1.0), b, 0.35) / (1.0 + 7.0 * mass) * smoothstep(0.02, 0.2, e) * (1.0 - 0.8 * q) * dark;
    } else {
        float below = -e, deep = 1.0 / (below + 0.035);
        vec2 g = vec2(x * deep * 0.55, deep * 1.15);
        vec2 wave = vec2(noise2(g * vec2(2.0, 3.0) + vec2(1.5 * sin(TAU * flow * 0.2), 12.0 * sin(TAU * flow * 0.1))),
                         noise2(g * vec2(4.5, 7.0) - vec2(1.0 * sin(TAU * flow * 0.3), 14.0 * sin(TAU * flow * 0.1)))) - 0.5;
        // Every hit lands on the water under the cover and opens a ring.
        vec2 from = vec2((px.x - mid.x) / H * deep * 0.16, (deep - 6.0) * 0.10);
        float far = length(from);
        vec3 ring = (vec3(far) - 1.9 * waves.xyz) / (0.05 + 0.10 * waves.xyz);
        float swell = dot(exp(-ring * ring) * (1.0 - waves.xyz), vec3(1.0)) * wake;
        float shake = (wave.x + 0.6 * wave.y) * (1.0 + 1.6 * swell);
        float up = below * 1.25 + shake * (0.03 + 0.30 * below);
        vec4 m = sky(x + shake * (0.010 + 0.10 * below), max(up, 0.0), 0.012 + 0.10 * below);
        light = (m.x * a + m.y * b * 0.85 + m.z * c * 0.8 + m.w) * mix(0.62, 0.24, smoothstep(0.0, 0.42, below));
        light *= 0.72 + 0.9 * smoothstep(-0.10, 0.42, wave.x + wave.y) + 0.9 * swell;
        // The cover, upside down.
        vec3 art = vec3(0.0);
        float sum = 0.0;
        for (int i = -2; i <= 2; ++i) {
            vec2 p = vec2(px.x + shake * H * (0.012 + 0.14 * below), 2.0 * line - px.y + H * (shake * (0.02 + 0.22 * below) + float(i) * (0.004 + 0.045 * below)));
            vec2 uv = (p - cover.xy) / cover.zw;
            float gate = 1.0 - smoothstep(-2.0, 4.0 + 90.0 * below, roundBox(p - mid, 0.5 * cover.zw, room.w));
            float part = exp(-0.45 * float(i * i));
            art += part * gate * toLinear(mix(textureLod(slotA, uv, 1.0 + 5.0 * below).rgb, textureLod(slotB, uv, 1.0 + 5.0 * below).rgb, cam.y));
            sum += part;
        }
        light = light + art / sum * 0.42 * exp(-below * 4.2);
        light += (a * 0.10 + b * 0.05) * exp(-below / 0.004);
        mass = m.x + m.y;
    }

    // The cover stands against the light: a thread of it runs round its rim.
    float out0 = roundBox(px - mid, 0.5 * cover.zw, room.w);
    light += (light * 0.9 + 0.12 * a) * exp(-max(out0, 0.0) / 2.0) * step(-1.0, out0);

    vec2 v = qt_TexCoord0 - 0.5;
    float loud = mix(0.9, 1.2, pulse.x * wake) * (1.0 + 0.22 * pulse.y * wake);
    light *= mix(loud, 0.9, q) * cam.x;
    float all = lumOf(light);
    light *= 1.25 * all / (all + 0.085);                          // between two rays it is night
    vec3 lin;
    if (dark > 0.5) {
        vec3 night = mix(toLinear(ground.rgb), a * 0.35 + b * 0.25, 0.35) * mix(0.050, 0.012, smoothstep(0.0, 0.6, abs(e)));
        lin = (night + light * mix(0.95, 0.60, q)) * (1.0 - 0.55 * dot(v, v));
        // Highlights roll off by their brightest channel, so that the hue survives.
        float top = max(max(lin.r, lin.g), max(lin.b, 1e-4)), rolled = 1.0 - exp(-1.25 * top);
        lin = mix(lin * rolled / top, vec3(rolled), 0.14 * smoothstep(0.80, 1.0, rolled) * (1.0 - q));
        float L = lumOf(lin);
        vec3 calm = max(mix(vec3(L), lin, 1.35), 0.0);
        lin = mix(lin, calm * quietLum * 1.05 * (1.0 - exp(-L / 0.42)) / max(L, 1e-4), q);
    } else {
        // By day the curtains are coloured gauze over a pale sky.
        vec3 paper = mix(vec3(1.0), toLinear(ground.rgb), 0.10) * (e < 0.0 ? 0.80 : 0.86) * (1.0 - 0.35 * dot(v, v));
        float top = max(max(light.r, light.g), max(light.b, 1e-4));
        vec3 tint = mix(light / top, vec3(1.0), 0.14);
        lin = mix(min(paper, 1.0), tint, (1.0 - exp(-1.15 * top)) * mix(0.90, 0.60, q));
    }
    float purest = max(lin.r, max(lin.g, lin.b)), least = min(lin.r, min(lin.g, lin.b));
    lin = settle(lin, q, quietLum * (dark > 0.5 ? mix(0.92, 0.74, (purest - least) / max(purest, 1e-4)) : 2.1), dark);

    vec3 srgb = toSrgb(lin);
    srgb += (hash(floor(px * cam.w) + floor(flow * 240.0) * 7.0) - 0.5) * mix(0.016, 0.010, q);
    fragColor = vec4(srgb, 1.0) * qt_Opacity;
}
