#version 440
#extension GL_GOOGLE_include_directive : require
// The frame: the air (beam_air.frag) upscaled, the polished floor with the light that falls on it
// and the art it mirrors, dust in and out of focus, hair-thin anamorphic glints, and the film.
// Dark: a cinema, wet black floor. Light: a white studio, daylight through the art, marble.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
#include "beam.glsl"
layout(binding = 1) uniform sampler2D slide;
layout(binding = 2) uniform sampler2D noise;
layout(binding = 3) uniform sampler2D air;

float hash(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// The air at a coarse level, through a cubic B-spline (four taps): no trace of its big texels.
vec3 smoothLod(vec2 uv, float lod) {
    vec2 texel = 1.0 / max(floor(1.0 / airStep * exp2(-lod) + 0.01), 1.0);
    vec2 at = uv / texel - 0.5, f = fract(at), i = at - f;
    vec2 a = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0, b = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
    vec2 d = f * f * f / 6.0, c = 1.0 - a - b - d;
    vec2 lo = a + b, hi = c + d;
    vec2 p = (i - 0.5 + b / lo) * texel, q = (i + 1.5 + d / hi) * texel;
    return (textureLod(air, p, lod).rgb * lo.x + textureLod(air, vec2(q.x, p.y), lod).rgb * hi.x) * lo.y
         + (textureLod(air, vec2(p.x, q.y), lod).rgb * lo.x + textureLod(air, q, lod).rgb * hi.x) * hi.y;
}

// One layer of dust: a mote per cell, lit only while it crosses the beam.
vec3 dust(vec2 px, float cell, float z, float radius, float seed, vec2 wind) {
    vec2 p = px / cell + wind + seed * 17.3;
    vec2 id = floor(p);
    float r3 = hash(id + seed + 83.1);
    if (r3 < 0.35)
        return vec3(0.0);
    float r1 = hash(id + seed), r2 = hash(id + seed + 41.7);
    vec2 home = 0.5 + 0.28 * vec2(sin(6.2831853 * (r1 + flow * (0.5 + r2))), cos(6.2831853 * (r2 + flow * (0.4 + r1))));
    vec2 d = (p - id - home) * cell;
    float size = radius * (0.5 + r3), dist = length(d);
    if (dist > size + 0.8)
        return vec3(0.0);
    vec2 uv = slideAt(cam.xy + (px - d - cam.xy) * (1.0 - z / lamp.w), z);
    vec3 lit = textureLod(slide, uv, 4.0).rgb * gate(uv, 10.0) * thinning(z);
    float disc = smoothstep(size + 0.7, size - 0.7, dist);
    if (radius > 3.0)
        disc *= 0.55 + 0.45 * smoothstep(0.4 * size, size, dist);      // out of focus: a ring of bokeh
    float spark = step(0.82, r2) * tones.z * wake;
    lit = mix(lit, toLinear(pop.rgb) * lumOf(lit) * 2.5, 0.8 * spark);
    return lit * disc * (0.6 + 0.4 * sin(6.2831853 * (r1 + flow * 3.0))) * (1.0 + 2.0 * spark);
}

void main() {
    vec2 px = qt_TexCoord0 * room.xy;
    float u = cover.w, floorY = room.z;
    vec2 mid = cover.xy + 0.5 * cover.zw;
    float q = 1.0 - (1.0 - quiet(px, quietA, 130.0)) * (1.0 - quiet(px, quietB, 130.0)) * (1.0 - quiet(px, quietC, 110.0));

    // beam_clean.frag leaves the air half a texel up and left. Its own blur is the glow of the room.
    vec2 uvAir = qt_TexCoord0 + 0.5 * airStep;
    vec4 beams = textureLod(air, uvAir, 0.0);
    vec3 glow = smoothLod(uvAir, 4.0) + smoothLod(uvAir, 5.0);
    vec3 light = beams.rgb * 5.0 + glow * 1.3;

    float below = px.y - floorY, veins = 0.0;
    vec3 mirrored = vec3(0.0);
    if (below > 0.0) {
        float z = lamp.w * (1.0 - (floorY - cam.y) / (px.y - cam.y));
        float fx = cam.x + (px.x - cam.x) * (1.0 - z / lamp.w);
        vec2 g = vec2(fx - mid.x, z) / u;
        vec2 wave = textureLod(noise, g * vec2(0.55, 2.6) + vec2(0.04, 0.55) * flow, 0.0).rg - 0.5;
        float pool = smoothstep(0.38, 0.60, textureLod(noise, g * 0.31 + 0.4, 0.0).r);
        float grit = texture(noise, g * 2.3).b;
        veins = abs(texture(noise, g * vec2(0.34, 0.5) + 0.12 * texture(noise, g * 0.9).rg).r - 0.5);
        veins = exp(-veins / 0.012) * smoothstep(0.3, 0.7, grit);

        // The slide thrown on the floor.
        vec2 spot = slideAt(vec2(fx, floorY), z);
        vec3 fall = textureLod(slide, spot, 1.0 + 1.5 * z / lamp.w).rgb * gate(spot, 20.0 + 0.08 * z) * thinning(z);
        light += fall * mix(mix(0.35, 0.9, grit), mix(0.9, 0.2, pool) * (0.2 + 1.6 * grit * grit), dark);

        // The art, mirrored: stretched and broken by the water.
        float reach = below / u;
        vec2 shake = wave * u * vec2(0.10, 0.42) * (0.1 + reach) * mix(0.35, 1.0, dark);
        float sum = 0.0;
        for (int i = -2; i <= 2; ++i) {
            float part = exp(-0.4 * float(i * i));
            vec2 at = vec2(px.x, 2.0 * floorY - px.y) + shake + vec2(0.0, float(i) * u * (0.01 + 0.06 * reach));
            vec2 uv = (at - cover.xy) / cover.zw;
            mirrored += part * textureLod(slide, uv, 0.8 + 2.0 * reach).rgb * gate(uv, 2.0 + 30.0 * reach);
            sum += part;
        }
        mirrored *= mix(0.16, 0.7, pool) * exp(-0.9 * reach) / sum;
        light += mirrored;
    }

    light += dust(px, 34.0, 0.35 * u, 0.8, 1.0, vec2(0.6, -0.35) * flow) * 3.0;
    light += dust(px, 61.0, 0.8 * u, 1.3, 2.0, vec2(-0.45, -0.3) * flow) * 4.0;
    light += dust(px, 97.0, 1.2 * u, 2.4, 4.0, vec2(0.25, -0.4) * flow) * 1.6 * (1.0 - 0.6 * q);
    light += dust(px, 210.0, 1.8 * u, 11.0, 3.0, vec2(0.35, -0.22) * flow) * 0.6 * (1.0 - q);

    // Anamorphic glints: where each beat strikes the rim, as thin as a hair.
    vec3 glints = vec3(0.0);
    for (int k = 0; k < 3; ++k) {
        float life = (1.0 - waves[k]) * (1.0 - waves[k]) * (0.25 + 0.75 * tones.z) * wake;
        if (life < 0.004)
            continue;
        float a = 6.2831853 * spots[k];
        vec2 dir = vec2(sin(a), -cos(a));
        float r = room.w > 0.48 * u ? 0.5 * u : 0.5 * u / max(abs(dir.x), abs(dir.y));
        vec2 d = px - mid - dir * min(r, 0.66 * u);
        float run = max(0.0, 1.0 - abs(d.x) / (0.9 * u));
        glints += toLinear(pop.rgb) * life * (1.3 * exp(-abs(d.y) / 0.9) * run * run * run + exp(-dot(d, d) / 24.0));
    }

    // Film: corners fall off, highlights roll off by their brightest channel so hues survive. Near
    // the text the lens closes: the light is still there, under what the ink needs.
    vec2 v = qt_TexCoord0 - 0.5;
    light *= lumOf(light) / (lumOf(light) + 0.10);      // the toe: blacks stay black between shafts
    light = (light * mix(0.7, 1.25, pulse.x) * (1.0 + 0.55 * pulse.y + 0.35 * pulse.z) + glints) * cam.z;
    vec3 lin;
    if (dark > 0.5) {
        lin = (toLinear(ground.rgb) * 0.045 + light * mix(1.0, 0.34, q)) * (1.0 - 0.9 * dot(v, v));
        float top = max(max(lin.r, lin.g), max(lin.b, 1e-4));
        float rolled = top * (1.0 + top / 20.0) / (0.85 + top);
        lin = mix(lin * min(rolled, 1.0) / top, vec3(min(rolled, 1.0)), 0.18 * smoothstep(0.75, 1.0, rolled) * (1.0 - q));
        float L = lumOf(lin);
        vec3 calm = max(mix(vec3(L), lin, 1.5), 0.0);          // less light, so a little more colour
        lin = mix(lin, calm * quietLum * 1.25 / (L + 1.4 * quietLum), q);
    } else {
        vec3 paper = mix(vec3(1.0), toLinear(ground.rgb), 0.08) * 0.83;
        paper *= below > 0.0 ? 0.95 - 0.16 * veins : 1.0;
        // Daylight: the room is lit already, so the beam shows as colour, as a brighter core and
        // as the soft shadow of what the art holds back.
        float day = lumOf(glow);
        paper *= 1.0 - 0.75 * (1.0 - exp(-2.2 * beams.a)) - 0.5 * dot(v, v) + 0.12 * min(day * 4.0, 1.0);
        float top = max(max(light.r, light.g), max(light.b, 1e-4));
        vec3 tint = mix(light / top, vec3(1.0), 0.16 + 0.62 * smoothstep(0.8, 5.0, top));
        lin = mix(min(paper, 1.0), tint, (1.0 - exp(-1.5 * top)) * mix(0.95, 0.7, q));
    }
    // The dim ink lets some of the background through, and a pure colour costs it more than a
    // grey; by day the limit is the controls' own colour (3:1), darker than the words.
    float purest = max(lin.r, max(lin.g, lin.b)), least = min(lin.r, min(lin.g, lin.b));
    lin = settle(lin, q, quietLum * (dark > 0.5 ? mix(0.92, 0.74, (purest - least) / max(purest, 1e-4)) : 2.1), dark);

    vec3 srgb = toSrgb(lin);
    float grain = hash(floor(px * pulse.w) + floor(flow * 240.0) * 7.0) - 0.5;
    srgb += grain * mix(0.022, 0.012, q);
    fragColor = vec4(srgb, 1.0) * qt_Opacity;
}
