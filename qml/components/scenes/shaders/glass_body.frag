#version 440
#extension GL_GOOGLE_include_directive : require

// The glass: each mass is a lens, so what is behind it is seen bent, sharp and in its own colour. Its
// edges shine (Fresnel), mirror a studio's soft boxes and part the light into the song's own colours,
// never into a rainbow. It holds light on the side away from the lamp, as a marble does.
layout(location = 0) out vec4 fragColor;
#include "bubble.glsl"
#include "room.glsl"
#include "glass_tone.glsl"
layout(binding = 1) uniform sampler2D artNow;
layout(binding = 2) uniform sampler2D artBefore;
layout(binding = 3) uniform sampler2D sea;
#include "glass_light.glsl"
#include "glass_field.glsl"
#include "bubble_optics.glsl"

const float LOOK = 0.62;     // how far behind the wall is, x half the cover's side

// The picture through the glass at `p`: the cover's own near it, the big one on the wall farther away.
vec3 pictureAt(vec2 p, vec2 bend, float own)
{
    vec3 wallPic = artAt(wallUv(p + bend), 1.0);
    vec3 ownPic = artAt((p + bend * 1.15 - cover.xy) / cover.zw, 0.4);
    return mix(wallPic, ownPic, own);
}

void main()
{
    float h = halfSide();
    vec2 p = at;
    float q = calm(p, 1.0);
    vec3 wall = seaAt(p);
    vec3 col = wall, shine = vec3(0.0);
    float cover0 = 0.0;

    // The light's pass already knows, roughly, where there is glass: elsewhere there is nothing to do.
    vec2 look = (p + h * FALL) / area;
    bool may = look.x > 0.995 || look.y > 0.995 || texture(sea, look).a * h < 9.0;
    if (may) {
        Glass g = glassAt(p);
        float steep = max(length(g.g), 0.05);
        cover0 = clamp(0.5 - g.d / steep * unit, 0.0, 1.0);
        if (cover0 > 0.0) {
            float bevel = 0.42 * h;
            float t = clamp(-g.d / bevel, 0.0, 1.0), rest = 1.0 - t;
            float arc = sqrt(max(1.0 - rest * rest, 1e-4));
            float z = bevel * 0.9 * arc;
            vec3 n = normalize(vec3(g.g * 0.9 * rest / max(arc, 0.02), 1.0));
            vec2 m = facing(n);
            float lit = max(m.y, 0.0), under = max(-m.y, 0.0);
            vec3 dye = dyeOf(g.dye, q);
            vec3 tone = dye / max(lumOf(dye), 0.02);
            vec3 popL = toLinear(pop.rgb) * (1.0 - q);

            // A lens: clear in the middle, and towards its edge it gathers a wide piece of the room.
            vec3 through = refract(vec3(0.0, 0.0, -1.0), n, 1.0 / 1.50);
            vec2 bend = through.xy / max(-through.z, 0.2) * (z + LOOK * h);
            vec3 light = seaAt(p + bend);
            vec3 seen = light;
            float fringe = 0.0, fringe2 = 0.0;
            if (hasArt > 0.5) {
                float dc = roundBox(p - centre(), vec2(h), corner);
                float own = exp(-max(dc, 0.0) / (0.60 * h));
                vec3 pic = pictureAt(p, bend, own);
                // Where the picture has an edge, one of the song's colours comes loose on each side.
                float L = lumOf(pic);
                fringe = lumOf(pictureAt(p, bend * 0.92, own)) - L;
                fringe2 = lumOf(pictureAt(p, bend * 1.08, own)) - L;
                pic = tinted(pic, mix(light, dye, 0.35));
                pic = max(mix(vec3(lumOf(pic)), pic, 1.25), 0.0);
                float lamp0 = lumOf(light);
                seen = light * 0.55 + pic * (0.34 + 1.6 * lamp0);
                // Where there is text the picture is seen by the room's light: no white, no grey plates.
                vec3 lamp = vivid(light / max(lamp0, 0.004), dark > 0.5 ? 1.15 : 1.7);
                seen = mix(seen, lumOf(seen) * lamp, 0.45 * q);
            }
            // The path through it is longest near the edge: that is where it is dyed, and dark.
            float steepIn = rest * rest;
            float level = dark > 0.5 ? 1.0 : 0.55;
            vec3 body = seen * mix(vec3(1.0), tone, (0.22 + 0.45 * steepIn) * (1.0 - 0.3 * plain));
            body *= 1.0 - (dark > 0.5 ? 0.62 : 0.22) * steepIn * smoothstep(-0.55, 0.35, m.y);
            body += (max(fringe, 0.0) * tone + max(fringe2, 0.0) * mix(tone, popL * 1.6, 0.6 * (1.0 - q))) * 0.60;
            // Light held on the side away from the lamp, as in a marble: a crescent, and a sharper one in it.
            float held = smoothstep(0.02, 0.90, under) * steepIn;
            float core = exp(-0.5 * pow((under - 0.62) / 0.11, 2.0)) * smoothstep(0.10, 0.55, rest);
            float swellIn = 1.0 + 0.8 * music.x * wake;
            body += dye * level * (0.018 + (0.55 * held + 0.55 * core) * swellIn);

            float fres = 0.03 + 0.97 * pow(1.0 - n.z, 4.0);
            vec3 mirror = seaAt(p + n.xy * 2.2 * h) * 1.3 + dye * (0.03 + 0.12 * under) * level;
            col = mix(body, mirror, clamp(fres, 0.0, 1.0));

            // The edge itself: a bright hair where the light leaves, and just inside it the colours part.
            float deep = -g.d / steep;
            float line = 1.0 - smoothstep(0.0, 1.3, abs(deep - 1.0));
            float prism = exp(-0.5 * pow((deep - 4.4) / 1.5, 2.0));
            float turned = 0.5 + 0.5 * sin(2.0 * atan(n.y, n.x) + TAU * flow * 3.0 + 0.8);
            float e = 0.012 + 1.0 / (bevel * unit);
            // Held down to what the text allows, white is a dirty grey: there it takes the glass's own colour.
            vec3 white = mix(vec3(1.0), mix(light / max(lumOf(light), 0.02), tone, 0.5 * q), 0.12 + 0.75 * q);
            shine = white * (studioWindow(m, e) + 0.45 * studioStrip(m, e));
            shine += mix(white, tone, 0.50 * under) * line * (0.10 + 0.90 * lit * lit + 0.80 * under * under);
            shine += mix(tone * 0.5, popL * 1.3, turned * (1.0 - q)) * prism * (lit * lit + under * under) * 0.62 * level;

            // The hand's lamp: a glint that slides under it, and the light it leaves inside.
            vec3 toH = vec3(hand.xy - p, 0.55 * h);
            float hd = dot(toH.xy, toH.xy) / (h * h);
            float nh = max(dot(n, normalize(normalize(toH) + vec3(0.0, 0.0, 1.0))), 0.0);
            float gl = exp(-hd / 0.0016) * 0.55 + 0.12 * pow(nh, 160.0);      // a spark, and its bloom
            float at0 = hand.z * exp(-hd / 0.45);
            col += dye * at0 * (0.14 + 0.14 * hand.w) * (0.30 + 0.70 * rest) * level;
            shine += at0 * (mix(white, tone, 0.35) * gl + (tone * 0.6 + popL * 0.6) * line * 1.2) * mix(1.0, 0.55, q);

            // The treble: two lamps in the colour that stands out, seen only as glints on the edge.
            vec3 toA = vec3(sparks.xy - p, 0.45 * h), toB = vec3(sparks.zw - p, 0.45 * h);
            float fa = exp(-dot(toA.xy, toA.xy) / (0.30 * h * h)), fb = exp(-dot(toB.xy, toB.xy) / (0.30 * h * h));
            float ga = pow(max(dot(n, normalize(normalize(toA) + vec3(0.0, 0.0, 1.0))), 0.0), 900.0);
            float gb = pow(max(dot(n, normalize(normalize(toB) + vec3(0.0, 0.0, 1.0))), 0.0), 900.0);
            float r4 = rest * rest * rest * rest, edge = line * 2.4 + 0.40 * r4 * r4;
            shine += popL * (fa * (ga * rest * 5.0 + edge) + fb * (gb * rest * 5.0 + edge)) * music.z * wake;
            col = mix(wall, col, cover0);
            shine *= cover0;
        }
    }
    fragColor = vec4(finish(p, col, shine, cover0, mix(calm(p, 0.0), q, cover0)), 1.0) * qt_Opacity;
}
