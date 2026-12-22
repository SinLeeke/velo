#version 440
#extension GL_GOOGLE_include_directive : require

// One fragment of the band: a lit chip in the cover's two blending colours (the third one on
// what stands out), or a chip of glass over the lava with the Glass theme.
layout(location = 0) in vec3 at;
layout(location = 1) in vec4 shape;
layout(location = 2) in vec4 look;
layout(location = 3) in vec4 seat;
layout(location = 0) out vec4 fragColor;

#include "spectrum.glsl"
layout(binding = 1) uniform sampler2D source;

float chip(vec2 p)
{
    vec2 q = vec2(shape.z * p.x + shape.w * p.y, shape.z * p.y - shape.w * p.x);
    float r = min(shape.x, shape.y) * mix(0.9, 0.4, bars);
    vec2 d = abs(q) - shape.xy + r;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

void main()
{
    if (abs(at.z - 0.5) < 0.4999)
        discard;
    float d = chip(at.xy);
    float cover = clamp(0.5 - d * unit, 0.0, 1.0);
    vec3 color = mix(mix(colorA.rgb, colorB.rgb, seat.z), pop.rgb, look.z);
    if (glass > 0.5) {
        vec2 uv = (seat.xy + at.xy * 2.4 - sourceRect.xy) / sourceRect.zw;
        vec3 behind = texture(source, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
        color = mix(behind, color, 0.55) + (at.y < 0.0 ? 0.16 : 0.0);
    }
    color = mix(vec3(dot(color, vec3(0.299, 0.587, 0.114))), color, mix(1.35, 1.0, dark)) * look.x;   // pigment on light
    // The upper edge of a chip catches the light.
    color += 0.16 * clamp(-at.y / max(0.5, shape.y), 0.0, 1.0);
    color = mix(color, vec3(1.0), 0.85 * look.y);
    float alpha = cover * look.w;
    float shadow = (1.0 - smoothstep(-0.5, 1.8, chip(at.xy - vec2(0.3, 1.1)))) * mix(0.13, 0.26, dark) * look.w;
    fragColor = vec4(clamp(color, 0.0, 1.0) * alpha, alpha + shadow * (1.0 - alpha)) * qt_Opacity;
}
