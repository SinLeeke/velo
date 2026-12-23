#version 440
#extension GL_GOOGLE_include_directive : require

// One crystal of quartz, clear at the tip and milky at the foot. The eye's ray is bent by the face it
// enters (three along it, three on its tip), crosses the prism and meets one of the faces behind:
// there it leaves, bent again, or is turned back inside. So every face shows the others through it,
// each with another piece of the cover or of the studio, from black to white as it turns. Light
// climbs inside it from the foot, as high as its part of the music is loud.
layout(location = 0) in vec2 at;
layout(location = 1) in vec2 body;
layout(location = 2) in vec4 ridges;
layout(location = 3) in vec4 shoulders;
layout(location = 4) in vec4 build;
layout(location = 5) in vec4 axis;
layout(location = 6) in vec4 state;
layout(location = 7) in vec4 struck;
layout(location = 8) in vec4 sparks;
layout(location = 9) in vec4 inner;
layout(location = 0) out vec4 fragColor;
#define MATTER
#include "glass.glsl"
#include "room.glsl"
#include "glass_tone.glsl"
layout(binding = 1) uniform sampler2D artNow;
layout(binding = 2) uniform sampler2D artBefore;
layout(binding = 3) uniform sampler2D sea;
#include "glass_optics.glsl"

const float QUARTZ = 1.54;

float rnd(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
// From the crystal (across, along, to the eye) to the scene: it leans, and points somewhere.
vec3 toScene(vec3 v)
{
    v = vec3(v.x, v.y * cos(axis.z) - v.z * sin(axis.z), v.y * sin(axis.z) + v.z * cos(axis.z));
    return vec3(v.x * vec2(-axis.y, axis.x) + v.y * axis.xy, v.z);
}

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

    // The face the ray enters. Quartz is ruled across, finely: it breaks what it mirrors into steps.
    float m0 = 0.5 * (pick.x + pick.y), close0 = 0.86 * onTip, own0 = rnd(seed * 3.1 + float(face) + 7.0 * onTip);
    float t = y / h, ruled = (0.6 * sin(61.0 * t + seed) + 0.4 * sin(143.0 * t + 2.1 * seed) + 0.3 * sin(23.0 * t)) * (1.0 - onTip) * step(0.35, own0) / blur;
    close0 += 0.055 * ruled;
    vec3 nl = vec3(sin(m0) * cos(close0), sin(close0), cos(m0) * cos(close0));
    vec3 n = toScene(nl);
    n = normalize(vec3(n.xy, max(n.z, 0.12)));

    // Through the prism to the faces behind.
    vec3 in0 = refract(vec3(0.0, -sin(axis.z), -cos(axis.z)), nl, 1.0 / QUARTZ);
    float shut = mix(1.0, 1.0 - 0.25 * (up.x + up.y + up.z + up.w), onTip);
    float deep = (mix(cos(pick.x), cos(pick.y), across) + 0.80) * girth * max(shut, 0.05);
    float xb = x + in0.x / max(-in0.z, 0.25) * deep;
    vec4 behind = mix(-straight.wzyx, vec4(build.z), up.wzyx);         // left to right
    int back0 = xb < behind.y ? 0 : xb < behind.z ? 1 : 2;
    float mb = PI + 0.5 * (back0 == 0 ? ridges.w + ridges.z : back0 == 1 ? ridges.z + ridges.y : ridges.y + ridges.x);
    vec3 nb = xb < behind.x ? vec3(-1.0, 0.0, 0.0) : xb > behind.w ? vec3(1.0, 0.0, 0.0) : vec3(sin(mb), 0.55 * onTip, cos(mb));
    nb = normalize(nb);
    float side0 = xb < behind.x || xb > behind.w ? 3.0 : float(back0);
    vec3 leave = refract(in0, -nb, QUARTZ);
    float turned = step(dot(leave, leave), 0.01);                      // it cannot leave: turned back inside
    if (turned > 0.5)
        leave = reflect(in0, nb);
    vec3 o = toScene(leave);
    float own1 = rnd(seed * 1.7 + 5.0 * float(face) + 11.0 * side0 + 3.0 * onTip);

    // What it finds on its way: a window up on the left, a strip low on the right, the light at its foot.
    float away = max(under, 0.0) / h, bass = beat.y * wake;
    float back = exp(-1.5 * away);
    float lampA = smoothstep(0.60, 0.72, dot(o, normalize(vec3(KEY, -0.30)))), lampB = smoothstep(0.74, 0.84, dot(o, normalize(vec3(-KEY.x, 0.35, -0.45))));
    float fromFoot = max(dot(o, normalize(vec3(-axis.xy, -0.40))), 0.0);
    float studio = 0.015 + (1.25 * lampA + 0.60 * lampB) * (1.0 - 0.45 * wall) + (0.30 + 0.5 * bass) * back * fromFoot * fromFoot;

    vec2 bend = o.xy / max(abs(o.z), 0.45) * (0.34 * h + 1.2 * wide);
    vec3 light = seaAt(at + bend);
    vec3 lamp = vivid(light / max(lumOf(light), 0.004), dark > 0.5 ? 1.2 : 1.35);
    float q = calm(at);
    vec3 pic = lamp * 0.5;
    if (hasArt > 0.5) {
        // The cover goes on into the crystal, broken by its faces; its colours come a little apart.
        vec2 uv = (at + bend * 1.1 - cover.xy) / cover.zw, d = bend * 0.05 / cover.zw;
        float soft = 0.2 + 0.7 * blur;
        pic = artAt(uv, soft);
        float most = max(pic.r, max(pic.g, pic.b)), least = min(pic.r, min(pic.g, pic.b));
        // A grey cover has no colours to part: there it would only invent a rainbow.
        pic = mix(pic, vec3(artAt(uv - d, soft).r, pic.g, artAt(uv + d, soft).b), smoothstep(0.10, 0.45, (most - least) / max(most, 0.01)));
        pic = mix(tinted(max(mix(vec3(lumOf(pic)), pic, 1.35), 0.0), lamp), lumOf(pic) * lamp, 0.35 * q);
    }

    // The light that climbs: up to `inner.x` of what is seen of it, densest along its core.
    float v = clamp((y - inner.w) / max(len - inner.w, 1.0), -0.2, 1.0), core = 1.0 - (x / max(girth, 1.0)) * (x / max(girth, 1.0));
    float climbed = smoothstep(inner.x + 0.06, inner.x - 0.42, v), front = (v - inner.x + 0.10) / 0.055;
    float rise = climbed * (0.22 + 0.78 * core * core) * (0.55 + 0.45 * own0);
    float crest = exp(-front * front) * core * step(0.02, inner.x);
    float milk = smoothstep(0.62, 0.0, v) * (0.75 + 0.25 * sin(19.0 * t + 6.0 * x / wide + seed));

    vec3 col;
    float power = (0.52 + 0.20 * wake * music.w) * (1.0 - 0.45 * wall);
    if (dark > 0.5) {
        col = light * 0.55 * (1.0 - 0.5 * turned)
            + pic * (0.10 + 0.85 * studio + 0.95 * rise * power) * (0.45 + 1.10 * own1)
            + lamp * (0.42 * studio * (0.35 + 0.9 * own1) + 0.26 * milk * back + 0.42 * rise * rise * power)
            + mix(lamp * 0.5, toLinear(pop.rgb), mix(step(0.80, rnd(seed)), 1.0, wake)) * crest * (0.30 + 0.30 * wake) * (1.0 - 0.6 * wall) * (1.0 - 0.6 * q);
    } else {
        col = mix(light, light * (0.20 + 1.4 * mix(pic, lamp * 0.6, 0.35)), 0.85) * (0.40 + 0.55 * own1 + 0.60 * studio) + (0.16 * rise + 0.10 * back) * lamp;
    }
    col *= 1.0 + 0.8 * inner.y;
    if (dark > 0.5)
        col *= mix(1.0, 0.42, q);           // under the text's limit there is still room for light and shadow
    float fres = 0.04 + 0.96 * pow(1.0 - n.z, 3.5);
    col = mix(col, seaAt(at + n.xy * 2.4 * h) * 1.8 + 0.10 * lamp * back, min(fres, 0.8));

    // The studio crosses each face as a crisp band; the edges are polished to a hair, and light that
    // travels inside leaves by them. The edges behind are seen through, finer.
    vec2 m = facing(n) + vec2(0.12 * x / wide, 0.55 * (s - 0.62));
    float e = 0.02 + 0.03 * blur;
    float flash = studioWindow(m * vec2(0.55, 1.0), e) + 0.35 * box(m - vec2(0.05, -0.72), vec2(0.6, 0.05), e);
    vec4 hair = 1.0 - smoothstep(vec4(0.0), vec4(1.3), abs(off / px + vec4(-1.0, 0.0, 0.0, 1.0)) / blur);
    float rimLine = max(hair.x, hair.w), ridge = max(hair.y, hair.z);
    ridge = max(ridge, (1.0 - smoothstep(0.0, 1.3, abs(cutAt / cutPx) / blur)) * step(0.02, across) * step(across, 0.98));
    float seen = min(min(abs(xb - behind.x), abs(xb - behind.y)), min(abs(xb - behind.z), abs(xb - behind.w))) * unit;
    float inside0 = (1.0 - smoothstep(0.0, 1.6 * blur, seen)) * (1.0 - 0.6 * milk);
    float lit = 0.25 + 0.75 * max(dot(vec2(-axis.y, axis.x) * sign(x), KEY), 0.0);
    float fine = 1.0 / blur, hot = 0.8 * climbed * power + 0.9 * inner.y;
    vec3 white = mix(vec3(1.0), lamp, mix(0.35, 0.90, q));
    vec3 shine = white * (1.0 - 0.55 * wall) * (1.0 - 0.4 * q)
        * (0.75 * flash * (1.0 - 0.85 * onTip) * (0.4 + 0.6 * own0)
           + (rimLine * (0.75 * lit * lit + 0.45 * hot) + ridge * (0.14 + 0.55 * hot) + inside0 * (0.07 + 0.20 * hot)) * (0.35 + 0.65 * back + 0.35 * s) * fine);

    // Each beat runs from the foot to the tip, in the colour that stands out; what the pointer touches
    // keeps some of it at its tip.
    vec3 run = (vec3(s) - 0.25 - 1.7 * waves.xyz) / 0.13;
    float pulse = dot(exp(-run * run) * (1.0 - waves.xyz), struck.xyz);
    float tipGlow = smoothstep(0.55, 1.0, s) * (dot(struck.xyz, vec3(1.0)) + 0.55 * inner.y);
    vec2 toA = (sparks.xy - at) / h, toB = (sparks.zw - at) / h;
    float glint = (exp(-dot(toA, toA) * 5.0) + exp(-dot(toB, toB) * 5.0)) * music.z * wake;
    shine += toLinear(pop.rgb) * ((rimLine + ridge + 0.5 * inside0) * (2.8 * pulse + 1.3 * glint + 0.8 * tipGlow) + 0.60 * pulse * (0.3 + own1) + 0.26 * tipGlow * onTip) * fine * (1.0 - 0.9 * q) * (1.0 - 0.5 * wall);

    if (dark < 0.5)                         // by day a clear edge is drawn by its shadow, too
        col *= 1.0 - 0.30 * inside0 - 0.22 * ridge - 0.30 * rimLine * (1.0 - lit);

    // Clear where nothing lights it: the ones behind are seen through.
    float dense = clamp(0.60 + 0.5 * milk + 0.6 * lumOf(col) + 0.4 * climbed, 0.0, 1.0);
    dense = max(mix(dense, 1.0, max(rimLine, ridge) * fine), 1.0 - dark);
    fragColor = vec4(finish(at, col, shine, 1.0, q), 1.0) * solid * dense * qt_Opacity;
}
