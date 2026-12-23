#version 440
#extension GL_GOOGLE_include_directive : require

// One crystal of quartz: three faces along it and three that close its tip, each turned its own way,
// so each one bends another piece of the cover and meets the studio's lamps at another moment. It is
// lit from behind, by the light that escapes from under the cover, and every beat runs along it.
layout(location = 0) in vec2 at;
layout(location = 1) in vec2 body;
layout(location = 2) in vec4 ridges;
layout(location = 3) in vec4 shoulders;
layout(location = 4) in vec4 build;
layout(location = 5) in vec4 axis;
layout(location = 6) in vec4 state;
layout(location = 7) in vec4 struck;
layout(location = 8) in vec4 sparks;
layout(location = 0) out vec4 fragColor;
#include "glass.glsl"
#include "room.glsl"
#include "glass_tone.glsl"
layout(binding = 1) uniform sampler2D artNow;
layout(binding = 2) uniform sampler2D artBefore;
layout(binding = 3) uniform sampler2D sea;
#include "glass_optics.glsl"

float rnd(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void main()
{
    float h = halfSide(), wide = build.x, len = build.y, seed = floor(axis.w + 0.5), blur = state.y;
    float wall = state.x, x = body.x, y = body.y, s = y / len;
    float under = roundBox(at - centre(), vec2(h), corner);
    if (under < -3.0)                       // the cover itself is drawn over this
        discard;

    // The edges at this height: straight along the prism, then they meet at the tip.
    float girth = wide * mix(1.0, build.w, clamp(s, 0.0, 1.0)) * (1.0 + 0.30 * sin(axis.z) * s);
    vec4 cone = max(len - shoulders, 1.0), up = clamp((y - shoulders) / cone, 0.0, 1.0);
    vec4 straight = sin(ridges) * girth, edge = mix(straight, vec4(build.z), up);
    // One device pixel, measured across each edge (its slope is known: no derivatives, no dots).
    vec4 slope = step(vec4(1e-4), up) * (build.z - straight) / cone;
    vec4 off = x - edge, px = sqrt(1.0 + slope * slope) / unit;
    float out0 = max(max(min(-off.x / px.x, -off.y / px.y), min(off.z / px.z, off.w / px.w)), (y - len) * unit);
    float solid = clamp(0.5 - out0 / blur, 0.0, 1.0);
    if (solid <= 0.0)
        discard;

    int face = x < edge.y ? 0 : x < edge.z ? 1 : 2;
    vec4 pick = face == 0 ? vec4(ridges.xy, edge.xy) : face == 1 ? vec4(ridges.yz, edge.yz) : vec4(ridges.zw, edge.zw);
    vec2 bends = face == 0 ? shoulders.xy : face == 1 ? shoulders.yz : shoulders.zw;
    float across = clamp((x - pick.z) / max(pick.w - pick.z, 0.5), 0.0, 1.0);
    float cutAt = y - mix(bends.x, bends.y, across), cutTilt = (bends.y - bends.x) / max(pick.w - pick.z, 0.5);
    float cutPx = sqrt(1.0 + cutTilt * cutTilt) / unit;
    float onTip = clamp(0.5 + cutAt / (cutPx * blur), 0.0, 1.0);

    // The face's own direction: on the crystal, leaning to the eye, and turned to where it points.
    float m0 = 0.5 * (pick.x + pick.y), close0 = 0.86 * onTip;
    vec3 n = vec3(sin(m0) * cos(close0), sin(close0), cos(m0) * cos(close0));
    n = vec3(n.x, n.y * cos(axis.z) - n.z * sin(axis.z), n.y * sin(axis.z) + n.z * cos(axis.z));
    n = normalize(vec3(n.x * vec2(-axis.y, axis.x) + n.y * axis.xy, max(n.z, 0.12)));
    float own0 = rnd(seed * 3.1 + float(face) + 7.0 * onTip);

    // What is behind, bent; the colours come a little apart.
    vec3 through = refract(vec3(0.0, 0.0, -1.0), n, 1.0 / 1.54);
    vec2 bend = through.xy / max(-through.z, 0.2) * (0.40 * h + 1.3 * wide);
    const float split = 0.05;
    vec3 light = seaAt(at + bend);
    vec3 lamp = vivid(light / max(lumOf(light), 0.004), dark > 0.5 ? 1.2 : 1.35);
    float q = calm(at);
    vec3 pic = lamp * 0.5;
    if (hasArt > 0.5) {
        // The cover goes on into the crystal, broken by its faces.
        vec2 uv = (at + bend * 0.75 - cover.xy) / cover.zw, d = bend * split / cover.zw;
        float soft = 0.4 + 0.5 * blur;
        pic = vec3(artAt(uv - d, soft).r, artAt(uv, soft).g, artAt(uv + d, soft).b);
        pic = mix(tinted(max(mix(vec3(lumOf(pic)), pic, 1.3), 0.0), lamp), lumOf(pic) * lamp, 0.55 * q);
    }

    float away = max(under, 0.0) / h;
    float back = exp(-2.1 * away), bass = beat.y * wake;
    // The crown takes the studio's lamp; the walls, the light of the cover they look at.
    vec2 from = mix(KEY, normalize(centre() - at), wall);
    float key = max(dot(n, normalize(vec3(from * 0.9, 0.55))), 0.0);
    float shade = (0.10 + 1.45 * key * key * key) * (0.55 + 0.90 * own0) * mix(0.75, 1.05, struck.w);
    vec3 col;
    if (dark > 0.5) {
        float level = 0.16 + 1.10 * back * (0.62 + 0.85 * bass) + 0.55 * lumOf(light) + 0.30 * state.w + 0.35 * state.z + 0.22 * wall * (1.0 - 0.6 * q);
        col = (pic * 1.55 + lamp * 0.07) * level * shade + light * 0.16;
    } else {
        col = mix(light, light * (0.18 + 1.5 * mix(pic, lamp * 0.6, 0.35)), 0.80) * (0.62 + 0.55 * shade) + 0.10 * back * lamp;
    }
    float fres = 0.05 + 0.95 * pow(1.0 - n.z, 3.5);
    col = mix(col, seaAt(at + n.xy * 2.4 * h) * 1.6, min(fres, 0.8));

    // The studio crosses each face as a crisp band; the edges are polished to a hair.
    vec2 m = facing(n) + vec2(0.12 * x / wide, 0.55 * (s - 0.62));
    float e = 0.02 + 0.03 * blur;
    float flash = studioWindow(m * vec2(0.55, 1.0), e) + 0.35 * box(m - vec2(0.05, -0.72), vec2(0.6, 0.05), e);
    vec4 hair = 1.0 - smoothstep(vec4(0.0), vec4(1.3), abs(off / px + vec4(-1.0, 0.0, 0.0, 1.0)) / blur);
    float rimLine = max(hair.x, hair.w), ridge = max(hair.y, hair.z);
    ridge = max(ridge, (1.0 - smoothstep(0.0, 1.3, abs(cutAt / cutPx) / blur)) * step(0.02, across) * step(across, 0.98));
    float lit = 0.30 + 0.70 * max(dot(vec2(-axis.y, axis.x) * sign(x), KEY), 0.0);
    float fine = 1.0 / blur;
    vec3 white = mix(vec3(1.0), lamp, mix(0.40, 0.90, q));
    vec3 shine = white * (1.0 - 0.6 * wall) * (1.0 - 0.4 * q) * (0.70 * flash * (1.0 - 0.85 * onTip) + (0.60 * rimLine * lit * lit + 0.16 * ridge) * (0.35 + 0.65 * back + 0.35 * s) * fine);

    // Each beat runs from the foot to the tip, in the colour that stands out.
    vec3 run = (vec3(s) - 0.25 - 1.7 * waves.xyz) / 0.17;
    float pulse = dot(exp(-run * run) * (1.0 - waves.xyz), struck.xyz);
    float tipGlow = smoothstep(0.55, 1.0, s) * dot(struck.xyz, vec3(1.0));
    vec2 toA = (sparks.xy - at) / h, toB = (sparks.zw - at) / h;
    float glint = (exp(-dot(toA, toA) * 5.0) + exp(-dot(toB, toB) * 5.0)) * music.z * wake;
    shine += toLinear(pop.rgb) * ((rimLine + ridge) * (2.6 * pulse + 1.3 * glint) + 0.55 * pulse * (0.4 + own0) + 0.30 * tipGlow * onTip) * fine * (1.0 - 0.7 * q);

    fragColor = vec4(finish(at, col, shine, 1.0, q), 1.0) * solid * qt_Opacity;
}
