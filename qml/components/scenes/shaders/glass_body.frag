#version 440
#extension GL_GOOGLE_include_directive : require

// The glass: it bends what is behind it (Snell, with the colours a little apart), shines at grazing
// angles (Fresnel), mirrors a studio's soft boxes, and two small lamps run along its edges with the
// treble. Outside it, the sea of light as it is.
layout(location = 0) out vec4 fragColor;
#include "glass.glsl"
#include "room.glsl"
#include "glass_tone.glsl"
#include "glass_field.glsl"
layout(binding = 1) uniform sampler2D artNow;
layout(binding = 2) uniform sampler2D artBefore;
layout(binding = 3) uniform sampler2D sea;
#include "glass_optics.glsl"

void main()
{
    float h = halfSide();
    vec2 p = at;
    Glass g = glassAt(p);
    float steep = max(length(g.g), 0.05);
    float cover0 = clamp(0.5 - g.d / steep * unit, 0.0, 1.0);
    vec3 wall = seaAt(p);
    vec3 col = wall, shine = vec3(0.0);

    float q = calm(p);

    if (cover0 > 0.0) {
        float bevel = 0.44 * h;
        float t = clamp(-g.d / bevel, 0.0, 1.0), rest = 1.0 - t;
        float arc = sqrt(max(1.0 - rest * rest, 1e-4));
        float z = bevel * 0.85 * arc;
        vec3 n = normalize(vec3(g.g * 0.85 * rest / max(arc, 0.02), 1.0));

        vec3 through = refract(vec3(0.0, 0.0, -1.0), n, 1.0 / 1.46);
        vec2 bend = through.xy / max(-through.z, 0.2) * (z + 0.62 * h);
        const float split = 0.055;
        vec2 pr = p + bend * (1.0 - split), pg = p + bend, pb = p + bend * (1.0 + split);
        vec3 light = vec3(seaAt(pr).r, seaAt(pg).g, seaAt(pb).b);
        vec3 seen = light;
        if (hasArt > 0.5) {
            float blur = 1.2;
            vec3 pic = vec3(artAt(wallUv(pr), blur).r, artAt(wallUv(pg), blur).g, artAt(wallUv(pb), blur).b);
            pic = tinted(pic, light);
            // Around the cover the glass carries the cover itself.
            float dc = roundBox(p - centre(), vec2(h), corner);
            float own = exp(-max(dc, 0.0) / (0.32 * h));
            vec2 cuv = (p + bend * 0.6 - cover.xy) / cover.zw;
            pic = mix(pic, artAt(cuv, 0.5), own);
            seen = light * 0.42 + mix(vec3(lumOf(pic)), pic, 1.25) * (0.38 + 1.4 * lumOf(light));
            // Where there is text the picture is seen by the room's light: no white, no grey plates.
            vec3 lamp = vivid(light / max(lumOf(light), 0.004), dark > 0.5 ? 1.15 : 1.35);
            seen = mix(max(seen, 0.0), lumOf(max(seen, 0.0)) * lamp, 0.75 * q);
        }
        // Thick glass holds a little of the colour it stands in.
        vec3 body = seen * mix(vec3(1.0), 0.6 + 0.8 * light / max(lumOf(light), 0.02) * 0.5, 0.3 * arc);

        float fres = 0.04 + 0.96 * pow(1.0 - n.z, 4.0);
        vec3 mirror = seaAt(p + n.xy * 2.2 * h) * 1.5;
        col = mix(body, mirror, clamp(fres, 0.0, 1.0));

        vec2 m = facing(n);
        float e = 0.012 + 1.0 / (bevel * unit);
        float line = 1.0 - smoothstep(0.0, 1.4, abs(g.d / steep + 1.1));
        float lit = max(m.y, 0.0), under = max(-m.y, 0.0);
        float glow = smoothstep(0.1, 0.95, under) * rest * rest;
        vec3 white = mix(vec3(1.0), light / max(lumOf(light), 0.02), 0.12);
        shine = white * (studioWindow(m, e) + 0.45 * studioStrip(m, e) + line * (0.06 + 0.75 * lit * lit + 0.40 * under * under));
        col += light * glow * 1.6;

        // The treble: two lamps in the colour that stands out, seen only as glints on the edge.
        vec3 toA = vec3(sparks.xy - p, 0.45 * h), toB = vec3(sparks.zw - p, 0.45 * h);
        float fa = exp(-dot(toA.xy, toA.xy) / (0.30 * h * h)), fb = exp(-dot(toB.xy, toB.xy) / (0.30 * h * h));
        float ga = pow(max(dot(n, normalize(normalize(toA) + vec3(0.0, 0.0, 1.0))), 0.0), 900.0);
        float gb = pow(max(dot(n, normalize(normalize(toB) + vec3(0.0, 0.0, 1.0))), 0.0), 900.0);
        float r4 = rest * rest * rest * rest, edge = line * 2.4 + 0.40 * r4 * r4;
        shine += toLinear(pop.rgb) * (fa * (ga * rest * 5.0 + edge) + fb * (gb * rest * 5.0 + edge)) * music.z * wake;
        col = mix(wall, col, cover0);
        shine *= cover0;
    }
    fragColor = vec4(finish(p, col, shine, cover0, q), 1.0) * qt_Opacity;
}
