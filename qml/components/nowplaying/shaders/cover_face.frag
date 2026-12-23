#version 440
#extension GL_GOOGLE_include_directive : require

// The varnish. The middle keeps the art as it is: only light is added, and a shade so slight that a white
// cover has something for the light to stand out from. The rim is a bevel: it bends the last px of
// the art inwards, mirrors the room and catches the lamp. Premultiplied: rgb is light, alpha shade.
#include "cover_block.glsl"

float box(vec2 q, vec2 half0, float e)
{
    vec2 s = smoothstep(half0 + e, half0 - e, abs(q));
    return s.x * s.y;
}

void main()
{
    vec2 p = (qt_TexCoord0 - 0.5) * side, n;
    float deep = -roundBox(p, 0.5 * side, corner, n);
    float solid = clamp(deep * unit + 0.5, 0.0, 1.0);
    vec2 u = p / side;
    float e = clamp(1.0 - deep / bevel, 0.0, 1.0);            // 1 at the very rim
    vec3 light = vec3(0.0);
    float shade = 0.0;

    // ---- the rim
    float lit = dot(n, KEY) * 0.85 - dot(n, aim) * 0.45;
    float up = max(lit, 0.0), down = max(-lit, 0.0);
    vec3 bent = artAt(p - n * e * e * bevel * 0.5, 0.3);    // no more, or it would fold over and repeat what is there
    float over = smoothstep(0.0, 0.12, e);
    vec3 mirror = roomLight(p + n * side * (0.05 + 0.20 * e));
    float fres = 0.07 + 0.42 * e * e * e;
    bent = mix(bent, mirror, fres);
    bent *= 1.0 - (0.10 + 0.34 * down) * e;
    light += (0.10 + 0.30 * up) * e * e * mix(vec3(1.0), mirror, 0.25) * over;
    // Polished arrises: the outer one all round, the inner one where the light comes out again.
    float outer = exp(-pow((deep - 0.8) / 0.75, 2.0)), inner = exp(-pow((deep - bevel) / 0.8, 2.0));
    light += outer * (0.12 + 0.62 * up * up + 0.36 * down * down) * mix(vec3(1.0), mirror, 0.35);
    light += inner * (0.05 + 0.20 * down) * mix(vec3(1.0), mirror, 0.5);
    shade += inner * 0.16 * up;
    light += pop.rgb * runners(p) * (outer * 0.85 + 0.45 * e * e);

    // ---- the face
    float flat0 = 1.0 - e;
    float slope = 0.5 - 0.5 * dot(u, KEY) * 1.42;             // 0 by the lamp, 1 away from it
    shade += flat0 * (0.012 + 0.060 * slope * slope + 0.042 * hover);
    // The room, faint and far away in the varnish.
    vec3 far = roomLight(-p * 0.9 - aim * side * 0.5);
    light += flat0 * far * (0.030 + 0.030 * hover + 0.030 * bass) * (1.2 - 0.7 * slope);
    // The lamp's window: it crosses the face as the block turns.
    vec2 w = vec2(dot(u, vec2(-KEY.y, KEY.x)), dot(u, KEY)) + vec2(-0.10, -0.40) + vec2(0.35, 1.05) * dot(aim, KEY)
           + vec2(0.0, 0.015 * sin(TAU * flow * 2.0));
    float pane = box(w, vec2(0.60, 0.075), 0.035) + 0.7 * box(w - vec2(0.0, -0.135), vec2(0.60, 0.018), 0.018);
    light += flat0 * pane * (0.040 + 0.055 * hover + 0.020 * bass) * mix(vec3(1.0), far, 0.35);

    // ---- under the pointer: the ink has relief, and the light grazes it
    vec2 to = spark - p;
    float r2 = dot(to, to) / (side * side);
    float px = side / 420.0;
    float gx = lumOf(artAt(p + vec2(1.6 * px, 0.0), 0.8)) - lumOf(artAt(p - vec2(1.6 * px, 0.0), 0.8));
    float gy = lumOf(artAt(p + vec2(0.0, 1.6 * px), 0.8)) - lumOf(artAt(p - vec2(0.0, 1.6 * px), 0.8));
    vec2 grad = vec2(gx, gy);
    vec2 from = mix(KEY, to / max(length(to), 1e-3), hover);
    float graze = dot(grad, from);
    float halo = exp(-r2 / 0.055), hot = exp(-r2 / 0.0030);
    float fine = 0.05 + 0.42 * hover * exp(-r2 / 0.09);
    light += flat0 * max(-graze, 0.0) * fine;
    shade += flat0 * max(graze, 0.0) * fine * 0.8;
    light += hover * (halo * 0.105 + hot * 0.26 * (1.0 - 2.0 * min(length(grad), 0.4))) * mix(vec3(1.0), far, 0.22);
    shade -= hover * halo * 0.055 * flat0;

    shade = clamp(shade, 0.0, 1.0);
    vec3 rgb = bent * over * (1.0 - shade) + light;
    float alpha = over + (1.0 - over) * shade;
    fragColor = vec4(rgb, alpha) * solid * qt_Opacity;
}
