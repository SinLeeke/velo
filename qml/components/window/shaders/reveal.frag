#version 440
#extension GL_GOOGLE_include_directive : require
// Light ↔ dark (ThemeReveal.qml): a photo of the old theme lies over the live new one, and a wave
// of colour that is born in the button runs over it. Ink towards dark: heavy, glossy, it drips.
// Dawn towards light: a smooth edge that lights up what it has not reached yet. The wave carries
// the two colours that blend, marbled into each other, and thins out into the new theme.
// One quad, one texture. Pixels far from the wave leave early: the plain photo, or nothing.
// Compile with scripts/build_shaders.ps1.
#include "reveal.glsl"

layout(location = 0) in vec2 uv;
layout(location = 1) in vec4 front;
layout(location = 2) in vec4 drop0;
layout(location = 3) in vec4 drop1;
layout(location = 4) in vec4 drop2;
layout(location = 5) in vec4 light;
layout(location = 0) out vec4 fragColor;
layout(binding = 1) uniform sampler2D photo;

vec2 hash2(vec2 p)
{
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy) * 2.0 - 1.0;
}
// Gradient noise, about -0.7..0.7: value and slope.
vec3 noised(vec2 p)
{
    vec2 i = floor(p), f = p - i;
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
    vec2 ga = hash2(i), gb = hash2(i + vec2(1.0, 0.0)), gc = hash2(i + vec2(0.0, 1.0)), gd = hash2(i + vec2(1.0, 1.0));
    float a = dot(ga, f), b = dot(gb, f - vec2(1.0, 0.0)), c = dot(gc, f - vec2(0.0, 1.0)), d = dot(gd, f - vec2(1.0, 1.0));
    return vec3(a + u.x * (b - a) + u.y * (c - a) + u.x * u.y * (a - b - c + d),
                ga + u.x * (gb - ga) + u.y * (gc - ga) + u.x * u.y * (ga - gb - gc + gd)
                + du * (u.yx * (a - b - c + d) + vec2(b, c) - a));
}
float noise(vec2 p)
{
    vec2 i = floor(p), f = p - i;
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(dot(hash2(i), f), dot(hash2(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0)), u.x),
               mix(dot(hash2(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0)), dot(hash2(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0)), u.x), u.y);
}
// Union with a neck between the two: surface tension.
float melt(float a, float b, float k)
{
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * h * k / 6.0;
}

// Negative inside the liquid. Roughly pixels; main() divides by the slope. `core` is the same
// without lobes or drips: the depth the wave thins out by (theirs would streak it).
float field(vec2 q, out float core)
{
    float r = max(length(q), 1e-3);
    vec2 n = q / r;
    float down = max(n.y, 0.0);
    float unit = rim / 34.0;
    core = r * (1.0 - 0.20 * (1.0 - dawn) * down * down) - front.x;
    // Big lobes turn with the front: round heads and tight creases between them (ink), or one
    // long swell (dawn). Small ones stay where they are and the front rolls over them.
    float big = noise(n * mix(2.3, 1.5, dawn) + vec2(seed * 31.0, t * 0.9));
    float round_ = sqrt(big * big + 0.006) * 2.6 - 0.62;
    float lobe = mix(round_, big * 1.7, dawn);
    float small = noise(q / (170.0 * unit) + vec2(-t * 1.6, seed * 17.0 + t));
    lobe *= smoothstep(0.10, 0.65, r / max(front.x, 1.0));      // calm in the middle: they would crease it
    float f = core - front.y * lobe - 30.0 * unit * light.w * small * mix(1.0, 0.55, dawn);
    // Heavy fingers that hang from the ink's lower side.
    if (front.z > 0.0) {
        float hang = noise(vec2(q.x / (130.0 * unit), seed * 23.0 + t * 0.6));
        f -= front.z * smoothstep(-0.12, 0.46, hang) * smoothstep(0.15, 0.80, down);
    }
    float k = 3.2 * drop;
    if (drop0.z > 0.0) f = melt(f, length(q - drop0.xy) - drop0.z, k);
    if (drop1.z > 0.0) f = melt(f, length(q - drop1.xy) - drop1.z, k);
    if (drop2.z > 0.0) f = melt(f, length(q - drop2.xy) - drop2.z, k);
    return f;
}

// Explicit level: no derivatives, so the early exits below stay real branches.
vec3 picture(vec2 at)
{
    vec4 c = textureLod(photo, clamp(at / size, vec2(0.0005), vec2(0.9995)), 0.0);
    return c.rgb + ground.rgb * (1.0 - c.a);
}

void main()
{
    vec2 px = uv * size;
    vec2 q = px - origin;
    float core;
    float f = field(q, core);
    vec2 g = vec2(dFdx(f) / dFdx(px.x), dFdy(f) / dFdy(px.y));
    if (cover < 0.5) {
        fragColor = vec4(0.0);
        return;
    }
    // Screen derivatives are enough to tell who is far from the edge. They must take part in the
    // tests below: the compiler sinks them past the exits otherwise and the border reads garbage.
    float slope = length(g);
    float d = f / max(slope, 1.0);
    float w = front.w, wave_ = light.z;
    if (front.x < 0.01 || d > glow * 4.5) {
        fragColor = vec4(picture(px), 1.0) * qt_Opacity;
        return;
    }
    if (light.x > 0.99 && core < -wave_ * 1.32 && d < -w * 1.7) {
        fragColor = vec4(0.0);
        return;
    }
    // Close to it they show as 2x2 blocks: the real slope there, where the picture bends.
    if (d > -w * 1.8 && d < push * 7.0) {
        float skip;
        g = vec2(field(q + vec2(1.0, 0.0), skip), field(q + vec2(0.0, 1.0), skip)) - f;
        slope = length(g);
        d = f / max(slope, 1.0);
    }
    vec2 n = g / max(slope, 1e-3);            // outwards, to the old theme
    float strength = mix(0.80, 1.0, light.x) * smoothstep(0.0, 1.0, front.x / max(bud, 1.0));
    float unit = rim / 34.0;
    float reachIn = clamp(front.x / (rim * 2.5), 0.22, 1.0);   // a drop the size of a button bends less

    // The surface of the liquid: two layers of folds, one dragged by the other. They tilt the
    // light and they marble the two colours; nothing else sets a hue.
    vec3 s1 = noised(q / (250.0 * unit) + vec2(seed * 9.0 - t * 0.9, seed * 4.0 + t * 1.3));
    vec3 s2 = noised(q / (120.0 * unit) + s1.yz * 0.55 + vec2(t * 1.7, seed * 21.0 - t * 0.6));
    vec3 tone = mix(toneA.rgb, toneB.rgb, smoothstep(-0.30, 0.30, s1.x + 0.55 * s2.x));
    float popDrop = drop0.z > 0.0 ? 1.0 - smoothstep(drop0.z * 0.8, drop0.z * 1.7, length(q - drop0.xy)) : 0.0;
    popDrop *= drop0.w;
    float spark = smoothstep(0.16, 0.34, s2.x - 0.6 * s1.x) * light.w;
    tone = mix(tone, tonePop.rgb, popDrop);

    vec3 ahead = vec3(0.0);
    if (d >= 0.0) {
        // Ahead of the edge: the interface is shoved outwards, in a wave that dies away.
        float ripple = reachIn * push * exp(-d / (push * 2.6)) + push * 0.22 * sin(d / (push * 0.95)) * exp(-d / (push * 5.0));
        ahead = picture(px - n * ripple * strength);
        // The liquid stands above the page: contact shadow.
        ahead *= 1.0 - mix(0.40, 0.12, dawn) * exp(-d / (rim * 0.5)) * strength;
        // Dawn: light runs ahead over the dark, in soft rays from the button.
        float ray = 0.62 + 0.9 * noise(q / max(length(q), 1.0) * 5.5 + vec2(seed * 5.0, t * 0.8));
        float halo = exp(-d / (glow * (0.45 + ray))) * strength;
        ahead += tone * halo * mix(0.05, 0.80, dawn) * (1.0 - 0.6 * ahead);
        if (d > 0.75) {
            fragColor = vec4(ahead, 1.0) * qt_Opacity;
            return;
        }
    }

    // The rounded edge: a lens over the photo that fills up with colour.
    float in_ = max(-d, 0.0);
    float u = clamp(in_ / max(w, 1.0), 0.0, 1.0);
    float edge = pow(1.0 - u, 1.7);
    vec3 lens = picture(px - n * (push + bend * edge) * strength * reachIn);

    // Light from the upper left on folds and rim.
    vec3 N = normalize(vec3(-(s2.yz * 0.50 + s1.yz * 0.38) + n * edge * 1.5
                            + (q - drop0.xy) / max(drop0.z, 1.0) * popDrop * 1.1, 1.0));
    vec3 L = normalize(vec3(-0.50, -0.74, 0.62));
    float diffuse = max(dot(N, L), 0.0);
    float gleam = pow(max(dot(N, normalize(L + vec3(0.0, 0.0, 1.0))), 0.0), 38.0);
    float s = max(-core, 0.0) / wave_;        // 0 at the front, 1 where the wave ends

    vec3 ink = tone * (0.16 + 0.78 * diffuse) * mix(1.0, 0.55, clamp(s, 0.0, 1.0))
             + mix(tone, vec3(1.0), 0.55) * gleam * 0.60;
    vec3 pale = mix(tone, vec3(1.0), 0.16 + 0.62 * smoothstep(0.0, 0.85, s));
    vec3 day = pale * (0.80 + 0.28 * diffuse) + vec3(gleam * 0.45);
    vec3 body = mix(ink, day, dawn);
    vec3 glass = mix(lens * mix(vec3(1.0), tone, 0.55), lens + tone * 0.30, dawn);
    body = mix(mix(lens, glass, strength), body, smoothstep(0.04, mix(0.55, 0.80, dawn), u) * strength);

    // A thin line of light where the edge faces the light, its echo on the other side, and the
    // third colour sparking in a few places of it.
    float facing = dot(n, normalize(L.xy));
    float line = 1.0 - smoothstep(0.0, 1.6, abs(in_ - 1.7));
    float gloss = smoothstep(0.05, 0.22, u) * (1.0 - smoothstep(0.22, 0.55, u));
    float shine = line * (0.35 + 0.65 * max(facing, 0.0) + 0.40 * max(-facing, 0.0)) + gloss * 0.42 * facing * facing;
    vec3 shineTone = mix(mix(vec3(1.0), tone, 0.22), tonePop.rgb, spark);
    body = mix(body, shineTone, clamp(shine + spark * gloss * 0.75, 0.0, 1.0) * strength);

    // Behind, the wave thins out in wisps along its own folds, and the new theme is there.
    float thin = smoothstep(0.22, 1.0, s + 0.42 * s1.x + 0.30 * s2.x) * smoothstep(0.7, 1.6, in_ / max(w, 1.0));
    vec4 c = vec4(body, 1.0) * (1.0 - thin * light.x);
    // A trace of noise: long soft gradients would band.
    c.rgb += hash2(px).x * 0.006 * c.a;
    // Antialiased meeting with what lies ahead.
    fragColor = (d > 0.0 ? mix(c, vec4(ahead, 1.0), smoothstep(0.0, 0.75, d)) : c) * qt_Opacity;
}
