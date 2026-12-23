#version 440
#extension GL_GOOGLE_include_directive : require

// The sides of the block. They are what is left between its front and its back, which is drawn a
// little displaced (`back`): each pixel looks for where along that way the outline first covers it.
#include "cover_block.glsl"

void main()
{
    vec2 p = (qt_TexCoord0 - 0.5) * (side + 2.0 * pad);
    float half0 = 0.5 * side;
    vec2 n, m;
    float near = 1e6, at0 = 0.0, before = 1.0, hit = -1.0;
    for (int i = 0; i <= 14; ++i) {
        float t = float(i) / 14.0;
        float d = roundBox(p - back * t, half0, corner, m);
        if (d < near) { near = d; if (hit < 0.0) at0 = t; }
        if (hit < 0.0 && d <= 0.0)
            hit = i == 0 ? 0.0 : t - (d / min(d - before, -1e-4)) / 14.0;
        before = d;
    }
    float t = hit >= 0.0 ? clamp(hit, 0.0, 1.0) : at0;
    vec2 rim = p - back * t;
    roundBox(rim, half0, corner, n);
    float solid = clamp(0.5 - near * unit, 0.0, 1.0);

    float wide = max(abs(dot(back, n)), 0.5);                 // px of this side that show
    float lit = dot(n, KEY);
    // The print seen through the side, gathered and dimmed, and the room that enters by it.
    vec3 print0 = artAt(rim - n * (3.0 + 22.0 * t), 2.6);
    vec3 light = roomLight(rim + n * side * 0.16);
    vec3 dye = mix(colorA.rgb, colorB.rgb, 0.5 + 0.5 * sin(dot(rim, vec2(1.0, 0.6)) / side * 2.4 + TAU * flow));
    float gathers = 0.5 - 0.5 * lit;                          // light leaves by the side away from the lamp
    vec3 col = print0 * (0.26 + 0.24 * max(lit, 0.0)) + light * (0.24 + 0.20 * max(lit, 0.0));
    // Lit from within, as the edge of a thick sheet is: the light leaves towards the wall, uneven.
    float uneven = 0.72 + 0.28 * sin(dot(rim, vec2(n.y, -n.x)) / side * 9.0 + TAU * flow * 2.0);
    col += dye * (0.14 + 0.50 * gathers * uneven + 0.24 * bass) * smoothstep(-0.1, 1.0, t);
    col *= dark > 0.5 ? 1.0 : 1.15;
    // Its two arrises are polished: hairs of light.
    float front = t * wide, rear = (1.0 - t) * wide;
    col *= 1.0 - 0.35 * exp(-pow((front - 2.6) / 1.4, 2.0));
    col += (vec3(0.42) + 0.40 * light) * exp(-pow(front / 1.0, 2.0)) * (0.45 + 0.55 * abs(lit));
    col += (dye * 0.7 + light * 0.4 + 0.12) * exp(-pow(rear / 1.1, 2.0)) * (0.40 + 0.80 * gathers);
    col += pop.rgb * runners(rim) * (0.35 + 0.65 * exp(-pow(rear / 2.5, 2.0)));
    fragColor = vec4(min(col, 1.0), 1.0) * solid * qt_Opacity;
}
