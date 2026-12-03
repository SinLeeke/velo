#version 440
// G5a: Liquid Glass lens. A rounded rectangle of glass over a picture (`source`): the glass bends
// the picture inwards at its rim (most at the very edge, nothing past the bevel), magnifies the
// middle a little, splits the colours slightly along the bend, and catches light on the rim
// (top left, with a weaker echo bottom right) and, while pressed, around the press.
// Optics after liquid-glass's engine.ts (github.com/bilalgursen/liquid-glass, MIT): the rounded
// box distance, the bend -dir * refract * pow(edge, 1.6), the centre magnification and the
// three-sample colour split. Compile with scripts/build_shaders.ps1.
// All lengths are item pixels; the item may be larger than the glass (room to swell).

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;      // the ShaderEffect's size
    vec2 halfSize;      // the glass's current half extents, centred in the item
    vec4 sourceRect;    // where the source picture lies in the item: x, y, w, h
    float radius;       // corner radius (clamped to the half extents)
    float refraction;   // inward pull at the very rim
    float band;         // width of the bevel where the glass bends
    float magnify;      // centre magnification (0 = none)
    float dispersion;   // colour split, as a share of the pull
    float fill;         // 1 = the whole glass shows the picture; 0 = clear middle, only the rim bends
    float strength;     // how much of the bent rim shows over a clear middle (0 = nothing)
    float rimLight;     // light on the rim (0-1)
    float glow;         // light around the press (0-1)
    vec2 glowAt;        // where the press landed
    float glowRadius;
};
layout(binding = 1) uniform sampler2D source;

float roundBox(vec2 p, vec2 b, float r)
{
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec4 picture(vec2 px)
{
    vec2 uv = (px - sourceRect.xy) / sourceRect.zw;
    return texture(source, clamp(uv, vec2(0.001), vec2(0.999)));
}

void main()
{
    vec2 px = qt_TexCoord0 * itemSize;
    vec2 centre = itemSize * 0.5;
    vec2 p = px - centre;
    float r = min(radius, min(halfSize.x, halfSize.y));
    float d = roundBox(p, halfSize, r);
    float cover = clamp(0.5 - d, 0.0, 1.0);   // 1 px antialiased edge
    if (cover <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }

    // The bend follows a field whose corners are at least as round as the bevel is wide: on the
    // real shape a bevel deeper than the corner would bend along diagonal seams (engine.ts, uBand).
    float bw = max(band, 1.0);
    float rf = min(max(r, bw), min(halfSize.x, halfSize.y));
    float fd = roundBox(p, halfSize, rf);
    // Outward direction of the field (central differences of the distance).
    vec2 n = normalize(vec2(roundBox(p + vec2(1.0, 0.0), halfSize, rf) - roundBox(p - vec2(1.0, 0.0), halfSize, rf),
                            roundBox(p + vec2(0.0, 1.0), halfSize, rf) - roundBox(p - vec2(0.0, 1.0), halfSize, rf)) + 1e-6);
    float edge = 1.0 - smoothstep(0.0, bw, -fd);   // 1 on the rim, 0 past the bevel
    vec2 bend = -n * refraction * pow(edge, 1.6);
    vec2 at = centre + p / (1.0 + magnify * (1.0 - edge));
    float split = dispersion * 0.35;
    vec4 g = picture(at + bend);
    vec4 glass = vec4(picture(at + bend * (1.0 + split)).r, g.g, picture(at + bend * (1.0 - split)).b, g.a);

    // Clear glass keeps its middle clear (what is under the lens draws itself); the bent rim fades in.
    float seen = mix(edge * strength, 1.0, fill);
    vec4 col = glass * seen;

    // Rim light: a thin line just inside the edge, lit from the top left, echoed bottom right.
    vec2 lightDir = normalize(vec2(-0.55, -0.85));
    float facing = dot(n, lightDir);
    float lit = max(facing, 0.0);
    float echo = max(-facing, 0.0);
    float line = 1.0 - smoothstep(0.0, 1.6, abs(d + 1.1));
    float sheen = pow(edge, 3.0) * 0.35;
    float k = clamp(rimLight * (line * (lit * lit * 0.9 + echo * echo * 0.45) + sheen * lit), 0.0, 1.0);
    col = vec4(1.0) * k + col * (1.0 - k);

    // Press light: white over the glass, strongest where the press landed.
    float l = glow * (1.0 - smoothstep(0.0, max(glowRadius, 1.0), length(px - glowAt)));
    col = vec4(1.0) * l + col * (1.0 - l);

    fragColor = col * cover * qt_Opacity;
}
