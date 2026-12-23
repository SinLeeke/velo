#version 440
#extension GL_GOOGLE_include_directive : require
// The frame: the projector's lens at the rim of the cover and its beam, sharp; behind them the air
// (beam_air.frag) upscaled; the polished floor with what falls on it and what it mirrors; dust; film.
// Dark: a cinema, wet black floor. Light: a white studio, daylight through the art, marble.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
#include "beam.glsl"
layout(binding = 1) uniform sampler2D slide;
layout(binding = 2) uniform sampler2D noise;
layout(binding = 3) uniform sampler2D air;
layout(binding = 4) uniform sampler2D slotA;
layout(binding = 5) uniform sampler2D slotB;

const float TAU = 6.2831853;
const float LENS = 0.135;       // radius of the lens, sides of the cover
const float FLAT = 0.46;        // it is seen from the side: its circle is an oval this thin
const float MOUTH = 0.050;      // half the beam where it leaves the glass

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

// How loud the note of this place of the beam is: the bass on one side of it, the treble on the other.
float heardAt(float t) {
    float note = 11.0 * clamp(t, 0.0, 1.0);
    vec4 s = vec4(0.0, 1.0, 2.0, 3.0);
    return dot(max(1.0 - abs(note - s), 0.0), low) + dot(max(1.0 - abs(note - s - 4.0), 0.0), middle)
         + dot(max(1.0 - abs(note - s - 8.0), 0.0), high);
}

// Where a point is in the beam: across (-1..1 inside), along (sides of the cover from the lens).
vec2 inBeam(vec2 p, out float wide) {
    vec2 ax = vec2(sin(lens.z), -cos(lens.z)), d = (p - lens.xy) / cover.w;
    float along = dot(d, ax);
    wide = MOUTH + max(along, 0.0) * fan.x;
    return vec2(dot(d, vec2(-ax.y, ax.x)) / wide, along);
}

// The beam. Every thread keeps to its angle, so it is a hair at the lens and wide and soft far away.
// `hush`: 1 where there is text, and it keeps its voice down. `tone`: its colour there at full light; `body`: how much beam there is before threads and smoke.
vec3 beam(vec2 p, float sharp, float hush, out vec3 tone, out float body) {
    float u = cover.w, wide;
    vec2 at = inBeam(p, wide);
    body = 0.0;
    tone = vec3(1.0);
    float far = max(at.y, 0.0), soft = 0.03 + 0.42 * far / (1.2 + far);
    float inside = (1.0 - smoothstep(1.0 - soft, 1.0 + 0.6 * soft, abs(at.x))) * smoothstep(-0.015, 0.03, at.y);
    if (inside <= 0.0)
        return vec3(0.0);
    float t = 0.5 + 0.5 * at.x, lod = 1.5 + 1.2 * far;

    // Two strips of the art, one for each half of the depth of the beam.
    vec4 one = textureLod(slide, vec2(0.06 + 0.88 * t, 0.34), lod), two = textureLod(slide, vec2(0.94 - 0.88 * t, 0.66), lod);
    tone = textureLod(slide, vec2(0.06 + 0.88 * t, 0.34), 3.5).rgb + 0.6 * textureLod(slide, vec2(0.94 - 0.88 * t, 0.66), 3.5).rgb;
    tone /= max(lumOf(tone), 0.02);
    float print = 0.12 + 0.62 * one.a + 0.38 * two.a;

    // Threads: what the film's grain and scratches cut the light into, sliding across it.
    float a = textureLod(noise, vec2(t * 0.83 + 0.05 * sin(TAU * flow), 0.13 + 0.9 * flow), 0.0).r;
    float b = textureLod(noise, vec2(t * 1.9 - 0.4 * flow, 0.57 + 1.7 * flow), 0.0).b;
    float thread = smoothstep(0.36, 0.72, 0.5 * a + 0.5 * b);
    thread = mix(0.55, 0.10 + 2.3 * thread * thread, sharp * smoothstep(0.02, 0.30, far));

    float play = mix(0.80, 0.20 + 1.45 * pow(min(heardAt(t), 1.1), 1.7), wake);
    // Smoke crosses it, dragged by the pointer.
    vec2 off = (p - hand.xy) / u;
    vec2 s = (p - 0.9 * hand.zw * exp(-3.2 * dot(off, off))) / u;
    float c = textureLod(noise, s * 0.42 + vec2(-0.35, 0.10) * flow, 0.0).r;
    float d = textureLod(noise, s * 1.15 + 0.30 * c + vec2(-0.55, 0.26) * flow, 0.0).g;
    float smoke = 0.22 + 1.75 * smoothstep(0.36, 0.70, 0.55 * c + 0.45 * d);

    body = inside * fan.y / (0.13 + 1.15 * far + 0.22 * far * far);
    vec3 lit = tone * print * thread * play * smoke;

    // Beats: a crest of light runs out along it, in the colour that stands out.
    float r = length(p - lens.xy) / u;
    vec3 run = vec3(r) - 3.2 * waves.xyz, left = (1.0 - waves.xyz) * (1.0 - waves.xyz) * wake * smoothstep(0.05, 0.35, r);
    vec3 wash = max(run, -0.5 * run) / 0.10, line = run / (0.007 + 0.006 * r);
    lit += tone * dot(exp(-wash * wash) * left, vec3(1.0)) * (0.3 + 1.1 * thread) * (0.8 - 0.5 * hush)
         + toLinear(pop.rgb) * dot(exp(-line * line) * left * left, vec3(1.0)) * (0.8 + 1.6 * thread) * 5.0 * sharp * (1.0 - hush) * (1.0 - hush);
    return lit * body;
}

// Motes that run out along the beam: they exist only where its light is.
float motes(vec2 p, float rows, float seed) {
    float u = cover.w, wide;
    vec2 at = inBeam(p, wide);
    if (abs(at.x) > 1.0 || at.y < 0.05)
        return 0.0;
    float r = at.y + 0.06;
    vec2 cell = vec2((0.5 + 0.5 * at.x) * rows, log2(r) * 3.6 - flow * (13.0 + 4.0 * seed) + seed * 7.7);
    vec2 id = floor(cell);
    float h1 = hash(id + seed), h2 = hash(id + seed + 41.7), h3 = hash(id + seed + 83.1);
    if (h3 < 0.30)
        return 0.0;
    vec2 d = (cell - id - 0.2 - 0.6 * vec2(h1, h2)) * vec2(2.0 * wide / rows, r * 0.1925) * u;
    d.y *= mix(0.62, 0.24, pulse.y);                               // a beat stretches them along the light
    float size = 0.55 + 1.5 * h3 * h3 * (0.6 + 0.5 * r);
    float glint = 0.5 + 0.5 * sin(TAU * (h1 + flow * (9.0 + 8.0 * h2)));
    return smoothstep(size + 0.7, size - 0.7, length(d)) * (0.35 + 1.65 * glint * glint * glint);
}

// Dust that hangs in the room, lit by what light reaches it; the pointer sweeps it along and raises more.
float dust(vec2 p, float cell, float radius, float seed, vec2 wind) {
    vec2 off = (p - hand.xy) / cover.w;
    float by = exp(-5.0 * dot(off, off));
    p -= hand.zw * by * (0.7 + 0.5 * seed);
    vec2 c = p / cell + wind + seed * 17.3, id = floor(c);
    float r1 = hash(id + seed), r2 = hash(id + seed + 41.7), r3 = hash(id + seed + 83.1);
    if (r3 < 0.55 - 0.45 * by * min(1.0, 2.0 * fan.z))
        return 0.0;
    vec2 home = 0.5 + 0.28 * vec2(sin(TAU * (r1 + flow * (0.5 + r2))), cos(TAU * (r2 + flow * (0.4 + r1))));
    float size = radius * (0.4 + r3), dist = length((c - id - home) * cell);
    float disc = smoothstep(size + 0.7, size - 0.7, dist);
    if (radius > 3.0)
        disc *= 0.45 + 0.55 * smoothstep(0.5 * size, size, dist);  // out of focus: a ring of bokeh
    return disc * (0.55 + 0.45 * sin(TAU * (r1 + flow * 3.0))) * (1.0 + 2.5 * by * fan.z);
}

// The lens itself: a barrel of black metal that comes out from behind the cover, a red-ring kind of
// line in the colour that stands out, coated glass and the seven blades of its iris round the lamp.
// rgb = its light, a = how much it covers.
vec4 projector(vec2 p, vec3 tone) {
    float R = LENS * cover.w;
    vec2 ax = vec2(sin(lens.z), -cos(lens.z)), d = (p - lens.xy) / R;
    vec2 q = vec2(dot(d, ax), dot(d, vec2(-ax.y, ax.x)));          // along where it looks, across
    if (abs(q.y) > 1.1 || q.x > 0.7 || q.x < -2.4)
        return vec4(0.0);
    float px = 1.0 / (R * pulse.w), bulge = FLAT * sqrt(max(1.0 - q.y * q.y, 0.0));
    float mask = smoothstep(px, -px, abs(q.y) - 1.0) * smoothstep(px, -px, q.x - bulge) * smoothstep(-px, px, q.x + 1.55 + bulge);
    if (mask <= 0.0)
        return vec4(0.0);
    vec3 accent = toLinear(pop.rgb), glassTone = mix(vec3(1.0), tone, 0.6);

    // The barrel: a cylinder under two soft lamps, a knurled grip, a coloured line.
    float back = bulge - q.x, up = q.y * sign(ax.x + 1e-3);
    float metal = 0.016 + 0.55 * exp(-pow((up + 0.62) / 0.13, 2.0)) + 0.10 * exp(-pow((up - 0.05) / 0.35, 2.0)) + 0.22 * exp(-pow((up - 0.86) / 0.06, 2.0));
    float grip = smoothstep(0.42, 0.46, back) * smoothstep(1.02, 0.98, back);
    metal *= mix(1.0, 0.30 + 0.95 * smoothstep(0.35, 0.65, abs(fract(asin(clamp(q.y, -1.0, 1.0)) * 9.0) - 0.5) * 2.0), grip);
    metal *= 1.0 - 0.8 * smoothstep(0.03, 0.0, abs(back - 0.44)) - 0.8 * smoothstep(0.03, 0.0, abs(back - 1.0));
    vec3 col = glassTone * metal * 0.55 * mix(1.0, 0.25, smoothstep(0.9, 2.2, back));
    float line = smoothstep(0.065, 0.045, abs(back - 0.24));
    col = mix(col, accent * (0.60 + 1.6 * metal + 3.0 * pulse.y), line);

    // Its face.
    vec2 f = vec2(q.x / FLAT, q.y);
    float r = length(f), fpx = px / FLAT;
    float face = smoothstep(1.0 + fpx, 1.0 - fpx, r);
    float ring = 0.05 + 0.75 * pow(0.5 + 0.5 * dot(normalize(f + 1e-4), normalize(vec2(-0.35, -sign(ax.x + 1e-3)))), 5.0);
    ring += 0.6 * smoothstep(0.03, 0.0, abs(r - 0.97)) + 0.35 * smoothstep(0.03, 0.0, abs(r - 0.86));
    vec3 disc = glassTone * ring * 0.45;
    float glass0 = smoothstep(0.84 + fpx, 0.84 - fpx, r);
    // Behind the glass, the blades: seven straight edges that turn as they open.
    float open = mix(0.20, 0.72, clamp(lens.w, 0.0, 1.0)), turnBy = 0.9 * lens.w + 0.3;
    float ang = atan(f.y, f.x) + turnBy, seg = TAU / 7.0;
    float blade = mod(ang, seg) - 0.5 * seg, edge = r * cos(blade) / cos(0.5 * seg);
    float hole = smoothstep(open + 1.5 * fpx, open - 1.5 * fpx, edge);
    float leaf = 0.5 + 0.5 * sin(floor(ang / seg) * 2.4);
    vec3 inner = tone * (0.006 + 0.022 * leaf + 0.55 * exp(-(edge - open) / 0.045) * (0.3 + 0.7 * leaf));
    // The coating of the glass answers in the two colours of the song.
    float arcA = smoothstep(0.05, 0.0, abs(length(f - vec2(0.10, 0.16)) - 0.66)) * smoothstep(0.1, 0.9, -f.y);
    float arcB = smoothstep(0.07, 0.0, abs(length(f + vec2(0.06, 0.20)) - 0.52)) * smoothstep(0.1, 0.8, f.y);
    inner += toLinear(colorA.rgb) * arcA * 0.55 + toLinear(colorB.rgb) * arcB * 0.40;
    vec3 lamp0 = mix(tone, vec3(1.0), 0.55 + 0.45 * exp(-2.5 * edge / open)) * (4.0 + 14.0 * exp(-2.2 * edge / open));
    inner = mix(inner, lamp0, hole);
    disc = mix(disc, inner, glass0);
    return vec4(mix(col, disc, face), 1.0) * mask;
}

void main() {
    vec2 px = qt_TexCoord0 * room.xy;
    float u = cover.w, floorY = room.z;
    vec2 mid = cover.xy + 0.5 * cover.zw;
    float q = 1.0 - (1.0 - quiet(px, quietA, 130.0)) * (1.0 - quiet(px, quietB, 130.0)) * (1.0 - quiet(px, quietC, 110.0));

    // beam_clean.frag leaves the air half a texel up and left. Its own blur is the glow of the room.
    vec2 uvAir = qt_TexCoord0 + 0.5 * airStep;
    vec4 beams = textureLod(air, uvAir, 0.0);
    vec3 glow = smoothLod(uvAir, 5.0) * 2.0;           // a whole level: between two, their texels show
    // The shafts of the air meet where the lamp behind the art is seen: fine rays on that point give
    // them back the edge that being drawn small took from them.
    vec2 meet = cam.xy + (lamp.xy - cam.xy) * lamp.w / (lamp.w + lamp.z);
    vec2 ray = px - meet;
    float turnAt = atan(ray.x, -ray.y) / TAU;
    float rays = textureLod(noise, vec2(turnAt * 5.0, 0.3 + 0.5 * flow), 0.0).b * 0.6 + textureLod(noise, vec2(turnAt * 13.0 + 0.2 * flow, 0.8), 0.0).g * 0.4;
    rays = mix(1.0, 0.25 + 1.9 * smoothstep(0.40, 0.66, rays), smoothstep(2.6, 0.7, length(ray) / u));
    vec3 light = beams.rgb * 3.6 * rays + glow * 0.75;

    float below = px.y - floorY, veins = 0.0;
    if (below > 0.0) {
        float z = lamp.w * (1.0 - (floorY - cam.y) / (px.y - cam.y));
        float fx = cam.x + (px.x - cam.x) * (1.0 - z / lamp.w);
        vec2 g = vec2(fx - mid.x, z) / u;
        vec2 wave = textureLod(noise, g * vec2(0.55, 2.6) + vec2(0.04, 0.55) * flow, 0.0).rg - 0.5;
        float pool = smoothstep(0.38, 0.60, textureLod(noise, g * 0.31 + 0.4, 0.0).r);
        float grit = texture(noise, g * 2.3).b;
        if (dark < 0.5) {
            veins = abs(texture(noise, g * vec2(0.34, 0.5) + 0.12 * texture(noise, g * 0.9).rg).r - 0.5);
            veins = exp(-veins / 0.012) * smoothstep(0.3, 0.7, grit);
        }
        // Each bass lands on the water: a ring opens on it.
        vec2 from = g - vec2((lens.x - mid.x) / u * 0.8, 0.55);
        float far = length(from);
        vec3 ring = (vec3(far) - 2.6 * waves.xyz) / (0.05 + 0.10 * waves.xyz);
        float swellAt = dot(exp(-ring * ring) * (1.0 - waves.xyz), vec3(1.0)) * wake;
        wave += from / max(far, 0.05) * swellAt * 0.9;

        // The slide thrown on the floor.
        vec2 spot = slideAt(vec2(fx, floorY), z);
        vec3 fall = textureLod(slide, spot, 1.0 + 1.5 * z / lamp.w).rgb * gate(spot, 20.0 + 0.08 * z) * thinning(z);
        light += fall * mix(mix(0.35, 0.9, grit), mix(0.9, 0.2, pool) * (0.2 + 1.6 * grit * grit), dark);

        // The art and the beam, mirrored: stretched and broken by the water.
        float reach = below / u;
        vec2 shake = wave * u * vec2(0.10, 0.42) * (0.1 + reach) * mix(0.35, 1.0, dark);
        vec2 up = vec2(px.x, 2.0 * floorY - px.y) + shake;
        vec3 mirrored = vec3(0.0);
        float sum = 0.0;
        for (int i = -1; i <= 1; ++i) {
            float part = exp(-0.8 * float(i * i));
            vec2 uv = (up + vec2(0.0, float(i) * u * (0.02 + 0.10 * reach)) - cover.xy) / cover.zw;
            mirrored += part * textureLod(slide, uv, 1.2 + 2.0 * reach).rgb * gate(uv, 2.0 + 30.0 * reach);
            sum += part;
        }
        vec3 tone2;
        float body2;
        mirrored = mirrored / sum + 0.9 * beam(up, 0.6, 1.0, tone2, body2);
        light += mirrored * mix(0.16, 0.7, pool) * exp(-0.9 * reach) * (1.0 + 1.6 * swellAt);
    }

    vec3 tone;
    float body;
    vec3 shot = beam(px, 1.0, q, tone, body);
    // Where the beam arrives the smoke is a screen: the picture of the cover comes up in it.
    vec2 ax = vec2(sin(lens.z), -cos(lens.z)), screen = lens.xy + ax * fan.w;
    float half0 = (MOUTH + fan.w / u * fan.x) * 0.92;
    vec2 seen = (px - screen) / (half0 * u);
    if (body > 0.0 && max(abs(seen.x), abs(seen.y)) < 1.2) {
        vec2 uv = 0.5 + 0.5 * seen, wob = 0.012 * (textureLod(noise, uv * 0.7 + 0.8 * flow, 0.0).rg - 0.5);
        vec3 pic = toLinear(mix(textureLod(slotA, uv + wob, 0.4 + 1.6 * q).rgb, textureLod(slotB, uv + wob, 0.4 + 1.6 * q).rgb, cam.w));
        float frame = 1.0 - smoothstep(0.62, 1.05, max(length(seen) * 0.86, max(abs(seen.x), abs(seen.y))));
        float L = lumOf(shot);
        shot = mix(shot, pic * (0.35 * tone + 0.65) * (0.45 * L + 0.42 * body), 0.80 * frame);
    }
    light += shot * 2.6;
    light += (mix(tone, vec3(1.0), 0.4) * (motes(px, 13.0, 1.0) + motes(px, 7.0, 2.0)) * body * 2.2) * (1.0 - 0.5 * q);

    float lit0 = lumOf(light);
    vec3 hue = light / max(lit0, 1e-3);
    light += hue * min(lit0, 1.2) * (3.0 * dust(px, 46.0, 1.0, 1.0, vec2(0.6, -0.35) * flow) + 0.8 * (1.0 - q) * dust(px, 190.0, 10.0, 3.0, vec2(0.35, -0.22) * flow));

    // The lens: its bloom, the star its blades draw and, on a beat, a streak as thin as a hair.
    vec2 off = px - lens.xy;
    float r = length(off) / u, blaze = 0.45 + 1.7 * lens.w * lens.w;
    float star = pow(abs(cos(3.5 * (atan(off.y, off.x) + 0.9 * lens.w))), 60.0);
    vec3 flare = mix(tone, vec3(1.0), 0.35) * blaze * (1.1 * exp(-r * 19.0) + 0.16 * exp(-r * 5.5) + 1.1 * star * exp(-r * 11.0));
    float hit = max(lens.w - 0.55, 0.0) * wake;
    float run = max(0.0, 1.0 - abs(off.x) / (1.25 * u));
    vec3 glints = flare + toLinear(pop.rgb) * hit * 5.0 * exp(-abs(off.y) / 0.9) * run * run * run;
    // The rim of the cover catches it: the light comes from behind.
    float out0 = roundBox(px - mid, 0.5 * cover.zw, room.w);
    glints += mix(tone, vec3(1.0), 0.3) * exp(-max(out0, 0.0) / 1.6) * step(-1.0, out0) * (1.1 * blaze * exp(-r * 3.4) + 0.05);

    // Film: corners fall off, highlights roll off by their brightest channel so hues survive. Near
    // the text the lens closes: the light is still there, under what the ink needs.
    vec2 v = qt_TexCoord0 - 0.5;
    light *= lumOf(light) / (lumOf(light) + 0.10);      // the toe: blacks stay black between shafts
    float loud = mix(0.8, 1.25, pulse.x) * (1.0 + 0.45 * pulse.y + 0.25 * pulse.z);
    light = (light * mix(loud, 0.75 + 0.20 * pulse.y, q) + glints) * cam.z;
    vec4 tool = projector(px, tone) * cam.z;
    vec3 lin;
    if (dark > 0.5) {
        light = mix(light, tool.rgb / max(tool.a, 1e-3) + 0.10 * flare * cam.z, tool.a);     // the glare crosses its own glass
        lin = (toLinear(ground.rgb) * 0.045 + light * mix(1.0, 0.50, q)) * (1.0 - 0.9 * dot(v, v));
        float top = max(max(lin.r, lin.g), max(lin.b, 1e-4));
        float rolled = top * (1.0 + top / 20.0) / (0.85 + top);
        lin = mix(lin * min(rolled, 1.0) / top, vec3(min(rolled, 1.0)), 0.18 * smoothstep(0.75, 1.0, rolled) * (1.0 - q));
        float L = lumOf(lin);
        vec3 calm = max(mix(vec3(L), lin, 1.5), 0.0);          // less light, so a little more colour
        lin = mix(lin, calm * quietLum * 1.05 * (1.0 - exp(-L / 0.26)) / max(L, 1e-4), q);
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
        lin = mix(lin, min(tool.rgb / max(tool.a, 1e-3), 1.0), tool.a);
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
