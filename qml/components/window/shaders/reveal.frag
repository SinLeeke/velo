#version 440
#extension GL_GOOGLE_include_directive : require
// Light ↔ dark (ThemeReveal.qml): a photo of the old theme lies over the live new one, and a
// liquid that is born in the button eats it away. Ink towards dark: heavy, it drips. Dawn towards
// light: a smooth edge that lights up what it has not reached yet.
// One quad, one texture. Pixels far from the edge leave early: the plain photo, or nothing.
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
// Gradient noise, about -0.7..0.7.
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

// Negative inside the liquid. Roughly pixels; main() divides by the slope.
float field(vec2 q)
{
    float r = max(length(q), 1e-3);
    vec2 n = q / r;
    float down = max(n.y, 0.0);
    float m = r * (1.0 - 0.20 * (1.0 - dawn) * down * down);
    float unit = rim / 34.0;
    // Big lobes turn with the front: round heads and tight creases between them (ink), or one
    // long swell (dawn). Small ones stay where they are and the front rolls over them.
    float big = noise(n * mix(2.3, 1.5, dawn) + vec2(seed * 31.0, light.z * 0.9));
    float round_ = sqrt(big * big + 0.004) * 2.6 - 0.62;
    float lobe = mix(round_, big * 1.7, dawn);
    float small = noise(q / (150.0 * unit) + vec2(-light.z * 1.6, seed * 17.0 + light.z));
    float f = m - front.x - front.y * lobe - 26.0 * unit * light.w * small * mix(1.0, 0.55, dawn);
    // Fingers that hang from the ink's lower side.
    float hang = noise(vec2(q.x / (64.0 * unit), seed * 23.0 + light.z * 0.5));
    float finger = smoothstep(0.02, 0.62, hang);
    f -= front.z * finger * finger * smoothstep(0.12, 0.75, down);
    float k = 3.0 * drop;
    if (drop0.z > 0.0) f = melt(f, length(q - drop0.xy) - drop0.z, k);
    if (drop1.z > 0.0) f = melt(f, length(q - drop1.xy) - drop1.z, k);
    if (drop2.z > 0.0) f = melt(f, length(q - drop2.xy) - drop2.z, k);
    return f;
}

vec3 picture(vec2 px)
{
    vec4 c = texture(photo, clamp(px / size, vec2(0.0005), vec2(0.9995)));
    return c.rgb + ground.rgb * (1.0 - c.a);
}

void main()
{
    if (cover < 0.5) {
        fragColor = vec4(0.0);
        return;
    }
    vec2 px = uv * size;
    vec2 q = px - origin;
    if (front.x < 0.01) {          // nothing has started: the photo, untouched
        fragColor = vec4(picture(px), 1.0) * qt_Opacity;
        return;
    }
    float f = field(q);
    float w = front.w;
    float tail = glow * 1.7;
    // The slope of the field is at most ~3 at the side of a finger.
    if (f > glow * 5.0) {
        fragColor = vec4(picture(px), 1.0) * qt_Opacity;
        return;
    }
    if (f < -(tail + w) * 3.0) {
        fragColor = vec4(0.0);
        return;
    }
    vec2 g = vec2(field(q + vec2(1.5, 0.0)) - f, field(q + vec2(0.0, 1.5)) - f) / 1.5;
    float slope = max(length(g), 0.35);
    vec2 n = g / max(length(g), 1e-3);        // outwards, to the old theme
    float d = f / max(slope, 1.0);
    float strength = mix(0.35, 1.0, light.x) * smoothstep(0.0, 1.0, front.x / max(bud, 1.0));

    // Two colours that run into each other along the edge, one that sparks on it.
    float flow = noise(q / (210.0 * rim / 34.0) + vec2(light.z * 2.4, seed * 9.0 - light.z));
    vec3 tone = mix(toneA.rgb, toneB.rgb, smoothstep(-0.28, 0.28, flow));
    float popDrop = drop0.z > 0.0 ? 1.0 - smoothstep(drop0.z * 0.7, drop0.z * 2.0, length(q - drop0.xy)) : 0.0;
    float spark = smoothstep(0.26, 0.46, noise(q / (120.0 * rim / 34.0) + vec2(seed * 13.0, light.z * 3.0)));
    tone = mix(tone, tonePop.rgb, popDrop);

    vec2 sun = normalize(vec2(-0.5, -0.86));
    float facing = dot(n, sun);

    if (d >= 0.0) {
        // Ahead of the edge: the interface is shoved outwards, in a wave that dies away.
        float ripple = push * exp(-d / (push * 2.6)) + push * 0.22 * sin(d / (push * 0.95)) * exp(-d / (push * 5.0));
        vec3 c = picture(px - n * ripple * strength);
        // The liquid stands above the page: contact shadow.
        c *= 1.0 - mix(0.34, 0.20, dawn) * exp(-d / (rim * 0.42)) * strength;
        // Dawn: light runs ahead over the dark, in soft rays from the button.
        float ray = 0.62 + 0.9 * noise(q / max(length(q), 1.0) * 5.5 + vec2(seed * 5.0, light.z * 0.8));
        float reach = glow * (0.55 + ray);
        float halo = exp(-d / reach) * light.y * strength;
        c += tone * halo * mix(0.10, 0.62, dawn) * (1.0 - 0.55 * c);
        // Antialiased meeting with the liquid (below draws the inside half).
        fragColor = vec4(c, 1.0) * qt_Opacity;
        if (d > 0.75)
            return;
    }

    // The rounded edge of the liquid: a lens over the photo, that clears into the new theme.
    float in_ = max(-d, 0.0);
    float u = clamp(in_ / max(w, 1.0), 0.0, 1.0);
    float edge = pow(1.0 - u, 1.7);
    vec2 pull = -n * (push * strength + bend * edge * strength);
    vec3 lens = vec3(picture(px + pull * 1.10).r, picture(px + pull).g, picture(px + pull * 0.90).b);
    float thick = sqrt(max(1.0 - (1.0 - u) * (1.0 - u), 0.0));
    vec3 ink = mix(lens * mix(vec3(1.0), tone, 0.86 * thick), tone * 0.30, smoothstep(0.35, 1.0, u) * 0.9);
    vec3 dawnBody = mix(lens + tone * (0.35 + 0.5 * thick), mix(tone, vec3(1.0), 0.62), smoothstep(0.2, 0.9, u));
    vec3 body = mix(lens, mix(ink, dawnBody, dawn), strength);

    // Light on the edge: a thin line where it faces up and left, its echo on the other side, and
    // the third colour sparking in a few places.
    float line = 1.0 - smoothstep(0.0, 1.5, abs(in_ - 1.6));
    float gloss = smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.16, 0.46, u));
    float lit = max(facing, 0.0), echo = max(-facing, 0.0);
    float shine = (line * (0.30 + 0.70 * lit + 0.45 * echo) + gloss * (0.55 * lit * lit + 0.22 * echo * echo)) * strength;
    vec3 shineTone = mix(mix(vec3(1.0), tone, 0.25), tonePop.rgb, spark * 0.9);
    body = mix(body, shineTone, clamp(shine + spark * gloss * 0.7 * strength, 0.0, 1.0));

    // Opaque at the rim, open at its foot; behind it the new theme keeps some of the colour.
    float open = light.x * smoothstep(0.42, 1.0, u);
    float wake = exp(-max(in_ - w * 0.7, 0.0) / (tail * 0.42)) * light.y * mix(0.42, 0.50, dawn);
    vec3 wakeTone = mix(tone * 0.85, mix(tone, vec3(1.0), 0.35), dawn);
    vec4 inside = vec4(wakeTone, 1.0) * wake;
    vec4 c = mix(vec4(body, 1.0), inside, open);
    // A trace of noise: long soft gradients would band.
    c.rgb += (hash2(px).x) * 0.006 * c.a;

    fragColor = mix(vec4(c) * qt_Opacity, d >= 0.0 ? fragColor : c * qt_Opacity, d >= 0.0 ? smoothstep(0.0, 0.75, d) : 0.0);
}
