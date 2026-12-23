#version 440
// «Fluido»: the face of the ink. Its load is read as relief under a raking light: a thick, wet
// liquid. The hits are glowing threads on the fronts they push. The cover floats on it: it dents
// the surface (meniscus), is mirrored in it and drops a shadow that breathes.
#extension GL_GOOGLE_include_directive : require

layout(location = 0) in vec2 uv;
layout(location = 1) in vec3 labA;
layout(location = 2) in vec3 labB;
layout(location = 3) in vec3 labPop;
layout(location = 4) in vec3 oldA;
layout(location = 5) in vec3 oldB;
layout(location = 0) out vec4 fragColor;

#include "fluid_face.glsl"
#include "room.glsl"
#include "fluid.glsl"

layout(binding = 1) uniform sampler2D inkMap;
layout(binding = 2) uniform sampler2D skinMap;
layout(binding = 3) uniform sampler2D art;

const vec3 KEY = vec3(-0.462, -0.725, 0.511);      // raking light, from the top left

// The blend's colour at lightness l; chroma follows it as in real pigment: deep in the shade,
// full in the middle, washed out only in the last lights.
vec3 tone(vec3 lab, float l) {
    float c = smoothstep(0.0, 0.42, l) * (1.0 - 0.70 * smoothstep(0.66, 1.0, l));
    vec3 lin = fromLab(vec3(l, lab.yz * c * 1.2));
    float g = max(lumOf(lin), 0.0);
    float low = min(lin.r, min(lin.g, lin.b));
    return max(low < 0.0 ? mix(vec3(g), lin, g / max(g - low, 1e-5)) : lin, 0.0);
}
// A long lamp over the liquid, seen in the slopes that face it: a thin line along every crest.
float lamp(vec2 r, float height, float wide, vec2 span) {
    float y = (r.y - height) / wide;
    return exp(-y * y) * smoothstep(span.x - 0.25, span.x + 0.1, r.x) * (1.0 - smoothstep(span.y - 0.1, span.y + 0.25, r.x));
}

// Distance (px) to the text: the controls and the lyrics, joined smoothly.
float bay(vec2 px) {
    const float r = 60.0, grow = 18.0;       // the corners of the zones stay inside the round shape
    float a = quietA.z > 0.0 ? roundBox(px - quietA.xy - 0.5 * quietA.zw, 0.5 * quietA.zw + grow, r) : 1e4;
    float b = quietB.z > 0.0 ? roundBox(px - quietB.xy - 0.5 * quietB.zw, 0.5 * quietB.zw + grow, r) : 1e4;
    float h = max(110.0 - abs(a - b), 0.0) / 110.0;
    return min(a, b) - h * h * 27.5;
}

void main() {
    vec2 px = uv * roomSize, p = uv * vec2(aspect, 1.0);
    vec4 ink = sharpRead(inkMap, uv, inkCell);
    vec4 skin = smoothRead(skinMap, uv, inkCell);
    // Text rests on deep, calm water: less relief, less light, no sparkle. The shore is one bay
    // around all of it, and the ink's own: loaded ribbons lap closer, so no box shows.
    float shore = 1.45 - 0.75 * clamp(ink.w, 0.0, 1.0);
    float q = max(1.0 - smoothstep(0.0, 130.0 * shore, bay(px)),
                  max(quiet(px, quietC, 60.0), quiet(px, quietD, 70.0 * shore)));

    float edge = rim(p, cover, corner), away = max(edge, 0.0);
    vec2 n = rimNormal(p, cover, corner);

    vec2 lean = 9.0 * skin.xy * (1.0 - 0.65 * q);
    vec2 slope = lean / (1.0 + 0.5 * length(lean)) - 1.2 * n * exp(-away / 0.006);
    vec3 N = normalize(vec3(-slope, 1.0));

    float fold = smoothstep(0.28, 0.72, ink.y / max(ink.x + ink.y, 1e-3));
    vec3 lab = mix(labA, labB, fold);
    if (sweep < 1.0) {
        // The new cover's colours run out from it along the ink, not as a circle.
        float at = 2.3 * sweep - 0.16 - away - 0.22 * (ink.w - 0.5) - 0.10 * (fold - 0.5);
        lab = mix(mix(oldA, oldB, fold), lab, mix(sweep, smoothstep(-0.12, 0.12, at), spreads));
    }

    // The light comes from the music under the cover: full next to it, deeper in the corners.
    float reach = mix(1.10, 0.86, smoothstep(0.0, 1.0, away)) + 0.36 * pulse.z * exp(-away / 0.16) + 0.12 * pulse.x;
    float light = max(dot(N, KEY), 0.0) / KEY.z;        // 1 on flat water
    float load = 1.0 - exp(-1.7 * ink.w * sqrt(max(ink.w, 0.0)));
    float relief = clamp(0.8 * skin.w, -0.06, 0.12);
    // Thick and clear: the side away from the light glows from within, and the slopes that face
    // the room's ceiling mirror it, more the steeper they are.
    float inner = clamp(-dot(N.xy, KEY.xy) * 1.5, 0.0, 1.0) * load;
    float shine = 0.0, sheen = 0.0;
    if (q < 1.0) {
        vec3 W = normalize(vec3(-2.2 * lean, 1.0));
        vec2 R = 2.0 * W.z * W.xy;
        shine = (lamp(R, -0.66, 0.085, vec2(-0.85, 0.45)) + 0.35 * lamp(R.yx, 0.70, 0.07, vec2(-0.4, 0.6))) * (1.0 - q);
        float steep = 1.0 - W.z;
        sheen = steep * steep * smoothstep(0.05, -0.75, R.y) * (1.0 - q);
    }

    vec3 col;
    if (dark > 0.5) {
        float l = (0.07 + 0.68 * load * mix(1.0, 0.74, q)) * mix(0.34, 1.0, light) * reach + relief;
        l = mix(l, 0.92 * smoothstep(0.0, 0.92, l), 0.55);         // deep shades, clean lights
        l = max(l, 0.52 * inner * reach);
        col = tone(lab, clamp(l, 0.03, 0.90));
        col += tone(lab, 0.80) * sheen * 0.55 * reach;
        if (shine > 0.002)
            col += tone(lab, 0.90) * shine * (0.06 + 0.62 * load) * reach;
    } else {
        // By day: wet pigment on porcelain. More ink is more colour, not more light.
        float pig = clamp((0.10 + 0.95 * load) * reach * mix(1.0, 0.80, q), 0.0, 1.15);
        float l = 0.965 - 0.34 * pig;
        l *= mix(0.90, 1.0, smoothstep(0.2, 1.0, light)) + 0.05 * clamp(light - 1.0, 0.0, 1.0);
        l += 0.5 * relief;
        col = clamp(fromLab(vec3(min(l, 0.985), lab.yz * 1.15 * smoothstep(0.0, 0.75, pig))), 0.0, 1.0);
        col += (vec3(1.0) - col) * shine * 0.85;
    }

    // The cover's mirror image in the liquid next to it, bent by the relief.
    float near = exp(-away / (0.24 * cover.z)) * hasArt;
    near *= 1.0 - 0.75 * q;
    vec3 mirror = vec3(0.0);
    if (near > 0.004) {
        vec2 inner = p - 2.0 * n * away + 0.06 * N.xy;
        vec2 at = clamp((inner - cover.xy) / (2.0 * cover.zw) + 0.5, 0.01, 0.99);
        mirror = toLinear(textureLod(art, at, 2.5).rgb);
        col = dark > 0.5 ? col * (1.0 - 0.25 * near) + 0.34 * near * mirror : mix(col, mirror, 0.30 * near);
    }

    // A hit: a hot thread of light, white-hot in the middle, and the glow it throws on the liquid.
    // Behind the text it is only a hint: the letters rest on even water.
    float hot = ink.z, halo = (1.0 - exp(-2.6 * skin.z)) * (1.0 - 0.6 * q);
    if (halo + hot > 0.01) {
        float core = smoothstep(0.08, 0.28, hot) * (1.0 - 0.6 * q), white = smoothstep(0.70, 1.35, hot);
        vec3 ember = vec3(0.0, 1.35 * labPop.yz);
        vec3 glow = tone(ember, mix(0.62, 0.76, dark));
        vec3 lit = tone(ember, mix(mix(0.60, 0.79, dark), mix(0.74, 0.90, dark), white));
        col = mix(col, glow * (0.45 + 0.55 * light), 0.70 * halo * (0.40 + 0.60 * load)) + 0.24 * dark * halo * halo * glow;
        col = mix(col, lit, core);
    }

    // Shadow (it breathes with the bass) and the bead of light where the liquid climbs the sleeve.
    float sh = max(rim(p - vec2(0.0, 0.014 + 0.012 * pulse.z), cover, corner), 0.0);
    col *= 1.0 - mix(0.34, 0.60, dark) * exp(-sh / (0.026 + 0.022 * pulse.z));
    if (edge < 0.012) {
        float bead = exp(-pow((edge - 0.0035) / 0.0022, 2.0));
        col += (0.5 * mirror + 0.5 * tone(lab, 0.9)) * bead * (0.10 + 0.9 * max(dot(n, KEY.xy), 0.0)) * (0.7 + 0.8 * pulse.z);
    }
    col = clamp(col, 0.0, 1.0);

    // Luminance folds under the bound of the text (the relief stays): never cut flat.
    float L = max(lumOf(col), 1e-5);
    if (dark > 0.5) {
        float deep = quietLum * (1.0 - exp(-L / (1.4 * quietLum)));
        col = mix(col, col * deep / L, q);
    } else {
        float room = 1.0 - quietLum, high = 1.0 - room * tanh((1.0 - L) / room);     // by day there is room to spare
        col = mix(col, col + max(high - L, 0.0) / max(1.0 - L, 1e-4) * (vec3(1.0) - col), q);
    }
    col = settle(col, q, quietLum, dark);

    vec3 c = toSrgb(col);
    c += (hash12(px * unit) - 0.5) / 255.0;
    fragColor = vec4(c, 1.0) * qt_Opacity;
}
