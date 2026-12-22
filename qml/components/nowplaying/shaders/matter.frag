#version 440
#extension GL_GOOGLE_include_directive : require

// One fragment of the album: its own shard of the picture, lit, with a small shadow.
layout(location = 0) in vec3 at;
layout(location = 1) in vec4 cell;
layout(location = 2) in vec4 turnBack;
layout(location = 3) in vec4 shade;
layout(location = 4) in vec4 extra;
layout(location = 0) out vec4 fragColor;

#include "matter.glsl"
layout(binding = 1) uniform sampler2D art;
layout(binding = 2) uniform sampler2D artBefore;

// Distance (cells) from `g` to the border of the shard seated at cell.zw; positive inside.
float shard(vec2 g)
{
    float d = 9.0;
    for (int y = -1; y <= 1; ++y)
        for (int x = -1; x <= 1; ++x) {
            if (x == 0 && y == 0)
                continue;
            vec2 other = seedOf(cell.xy + vec2(x, y));
            vec2 way = other - cell.zw;
            d = min(d, dot(0.5 * (other + cell.zw) - g, way) / length(way));
        }
    return d;
}

void main()
{
    if (abs(at.z - 0.5) < 0.4999)
        discard;
    if (sheet > 1.5) {
        float soft = 0.5 / unit + shade.w;
        float disc = 1.0 - smoothstep(cell.x - soft, cell.x + soft, length(at.xy));
        vec3 mica = mix(mix(colorA.rgb, colorB.rgb, cell.y), pop.rgb, extra.z);
        mica = dark > 0.5 ? mix(mica, vec3(1.0), 0.45 * cell.z) : mica * (0.80 + 0.20 * cell.w);
        fragColor = vec4(mica, 1.0) * disc * extra.w * qt_Opacity;
        return;
    }
    mat2 back = mat2(turnBack.xy, turnBack.zw);
    float perCell = inversesqrt(abs(determinant(back)));     // px per cell, roughly
    vec2 g = cell.zw + back * at.xy;
    float loose = shade.z;
    float soft = 0.5 / unit + shade.w;
    float edge = shard(g) * perCell;
    float cover = smoothstep(-soft, soft, edge + (1.0 - loose) * 0.6);

    vec2 uv = clamp(g / grid, vec2(0.002), vec2(0.998));
    vec3 color = mix(texture(artBefore, uv).rgb, texture(art, uv).rgb, turn);
    vec2 h = homeOf(cell.zw);
    float lum = dot(color, vec3(0.299, 0.587, 0.114));
    vec3 blend = mix(colorA.rgb, colorB.rgb, 0.5 + 0.5 * sin(TAU * (h.x * 0.35 + h.y * 0.3 + flow)));
    // What would be lost against the room (dark on dark, pale on light) borrows the blend.
    float lend = dark > 0.5 ? 0.25 + 0.60 * (1.0 - smoothstep(0.10, 0.45, lum))
                            : 0.26 + 0.45 * smoothstep(0.55, 0.95, lum) + 0.46 * (1.0 - smoothstep(0.08, 0.35, lum));
    color = mix(color, blend, lend * loose);
    color *= mix(1.0, 0.66 + 0.62 * shade.x, loose);
    color = mix(color, pop.rgb * (0.9 + 0.35 * shade.x), extra.z);
    color += shade.y * (0.30 + 0.70 * tones.z) * mix(vec3(1.0), color, 0.25);

    float alpha = cover * extra.w;
    float shadow = 0.0;
    if (sheet > 0.5 && loose > 0.0) {
        float wide = 0.8 + shade.w + length(extra.xy) * 0.5;
        vec2 s = abs(back * (at.xy - extra.xy));      // a rounded box is enough for something this soft
        shadow = 1.0 - smoothstep(-wide, wide, (length(max(s - 0.25, 0.0)) - 0.25) * perCell);
        shadow *= mix(0.20, 0.42, dark) * loose * extra.w;
    }
    fragColor = vec4(clamp(color, 0.0, 1.0) * alpha, alpha + shadow * (1.0 - alpha)) * qt_Opacity;
}
