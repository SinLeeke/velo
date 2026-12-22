#version 440
#extension GL_GOOGLE_include_directive : require

// One quad per fragment, on the same two-vertex ribbon as matter.vert. Fragments are drawn from
// the far end to the near one, so the near ones cover.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;

layout(location = 0) out vec3 at;       // px from the fragment's centre; z: strip marker
layout(location = 1) out vec4 shape;    // half width, half height, cos, sin
layout(location = 2) out vec4 look;     // light, glint, pop, alpha
layout(location = 3) out vec4 seat;     // item px of the centre, blend 0..1, blur px

#include "spectrum.glsl"
#define TAU 6.28318531

vec3 hash3(vec2 p)
{
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yxz + 33.33);
    return fract((q.xxy + q.yzz) * q.zyx);
}
float noise(vec2 p)
{
    vec2 i = floor(p), f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash3(i).x, hash3(i + vec2(1.0, 0.0)).x, f.x),
               mix(hash3(i + vec2(0.0, 1.0)).x, hash3(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

float band(int index)
{
    int i = clamp(index, 0, 47);
    int group = i / 4;
    vec4 values;
    if (group < 4) {
        if (group < 2)
            values = group == 0 ? bins0 : bins1;
        else
            values = group == 2 ? bins2 : bins3;
    } else if (group < 8) {
        if (group < 6)
            values = group == 4 ? bins4 : bins5;
        else
            values = group == 6 ? bins6 : bins7;
    } else {
        if (group < 10)
            values = group == 8 ? bins8 : bins9;
        else
            values = group == 10 ? bins10 : bins11;
    }
    return max(0.0, values[i - group * 4]);
}

// Level at item x, 0..1. As is up to 0.7; above, it bends toward the top (loud passages keep
// their shape instead of a flat plateau).
float levelAt(float x)
{
    float p = clamp(x / itemSize.x, 0.0, 1.0) * 47.0;
    float i = floor(p), t = p - i;
    float l = mix(band(int(i)), band(int(i) + 1), t * t * (3.0 - 2.0 * t)) * gain;
    return l < 0.7 ? l : 0.7 + 0.3 * (1.0 - exp((0.7 - l) / 0.3));
}

// Nothing climbs past maxHeight: the volume and the lyrics' credit are right above.
float under(float rise)
{
    float knee = 0.62 * maxHeight, room = 0.34 * maxHeight;
    return rise < knee ? rise : knee + room * (1.0 - exp((knee - rise) / room));
}

// The dune's height (px) at x and depth z (0 near, 1 far). The near slope climbs from the ground to
// the crest, which carries the spectrum; behind it a second, softer ridge echoes it. A slow swell
// rolls through both and the wind draws ripples on the slope.
float dune(float x, float z)
{
    float wide = itemSize.x / 47.0 * (0.30 + 2.8 * z * z);
    float l = 0.5 * levelAt(x) + 0.25 * (levelAt(x - wide) + levelAt(x + wide));
    float roll = noise(vec2(x * 0.010 + z * 1.6, z * 1.5 - flow * 6.0));
    float bend = 0.10 * (noise(vec2(x * 0.018 - flow * 3.0, 4.0)) - 0.5);
    float face = smoothstep(0.0, 0.62 + bend, z);
    float back = 1.0 - 0.62 * smoothstep(0.62 + bend, 0.80 + bend, z) + 0.34 * smoothstep(0.80 + bend, 0.96, z);
    float ripple = sin((z * 9.0 + x * 0.020 + 2.4 * roll - flow * 5.0) * TAU * 0.5) * face * (1.0 - face) * 3.0;
    return maxHeight * (l * 0.90 + (0.10 + 0.22 * l) * roll) * face * back + ripple * 1.6;
}

void main()
{
    float row = floor(qt_MultiTexCoord0.y * (2.0 * count - 1.0) + 0.5);
    float j = floor(row / 2.0);
    vec2 side = vec2(qt_MultiTexCoord0.x * 2.0 - 1.0, 1.0 - (row - 2.0 * j) * 2.0);
    float column = floor(j / deep);
    float k = j - column * deep;
    vec3 a = hash3(vec2(column, k)), b = hash3(vec2(column + 41.0, k + 7.0));
    at = vec3(0.0, 0.0, mod(j, 2.0));
    vec2 centre;
    float turn, size, near;

    float tide;

    if (bars < 0.5) {
        float z = 1.0 - (k + a.x) / deep;
        float x = itemSize.x * (0.5 + ((column + b.x) / across - 0.5) * mix(1.12, 1.0, z));
        float h = dune(x, z);
        float slopeX = (dune(x + 4.0, z) - h) / 4.0;
        float slopeZ = (dune(x, z + 0.04) - h) / 4.0;
        vec3 normal = normalize(vec3(-slopeX * 0.9, 0.9, -slopeZ * 0.8));
        float l = clamp(h / maxHeight, 0.0, 1.0);
        float crest = smoothstep(0.30, 0.60, z) * (1.0 - smoothstep(0.66, 0.78, z));

        // Grains the wind takes off the crest: each one rides its own arc downwind and is back on
        // the crest when it starts again. The beat blows harder, the voice carries them further.
        float loose = step(0.80, b.y) * smoothstep(0.34, 0.50, z);
        float ride = fract(flow * floor(5.0 + 5.0 * a.z) + b.z);
        float arc = sin(3.14159265 * ride);
        float gust = loose * smoothstep(0.08, 0.45, l) * (0.30 + 0.45 * pulse.x + 0.55 * pulse.y);
        x += loose * ride * (16.0 + 54.0 * a.x) * (0.4 + 0.6 * pulse.x);
        float up = gust * arc * (6.0 + 30.0 * a.z * a.y);
        centre = vec2(x, spectrumBase + mix(8.0, 0.0, z) - under(h + 8.0 * z + up));
        near = 1.0 - z;
        // Fine grain combed along the slope, so the dune reads as cloth and not as gravel.
        size = (0.62 + 0.62 * a.z * a.z + 0.15 * loose) * clamp(itemSize.x / across / 3.2, 1.0, 1.5);
        shape.xy = size * vec2(1.7 + 1.5 * a.y, 0.72);
        turn = atan(-slopeX) + (b.z - 0.5) * 0.35 - loose * (0.5 - ride) * gust * 1.2;
        float lit = max(0.0, dot(normal, normalize(vec3(-0.62, 0.62, 0.48))));
        float glint = pow(0.5 + 0.5 * sin(TAU * (flow * floor(5.0 + 9.0 * a.y) + b.z)), 12.0) * step(0.86, b.x);
        // The slope thins out grain by grain towards the ground: no edge anywhere.
        float dense = smoothstep(0.02, 0.60, z) * (1.0 - 0.62 * smoothstep(0.68, 0.84, z));
        dense = max(dense * dense, 0.05);
        float stays = smoothstep(-0.06, 0.06, dense - a.y * 0.96);
        look = vec4(0.66 + 0.46 * lit + 0.24 * crest, glint * (0.25 + 0.75 * pulse.w),
                    smoothstep(0.42, 0.74, l + 0.26 * (a.y - 0.5)) * crest * step(0.55, b.x),
                    mix(stays * (0.55 + 0.45 * smoothstep(0.1, 0.6, z)), smoothstep(0.0, 0.25, arc) * smoothstep(0.02, 0.2, gust), loose));
        tide = 0.55 * crest;
    } else {
        float perStack = deep / rows;
        float echo = rows - 1.0 - floor(k / perStack);       // the far stacks first
        float n = k - floor(k / perStack) * perStack;        // slab, from the ground up
        float pitch = itemSize.x / across;
        float x = (column + 0.5 + 0.45 * echo) * pitch;
        float l = levelAt(x + echo * pitch * 1.5) * (1.0 - 0.16 * echo);
        float top = max(1.0, l * (maxHeight - 10.0) / slab);
        float here = clamp(top - n, 0.0, 1.0);               // the last slab grows in
        float crown = smoothstep(5.0, 0.0, top - n) * step(1.5, top);
        // The upper slabs come loose with the beat, the last one the most, and fall back in place.
        float own = hash3(vec2(column, 9.0)).x;
        float jump = crown * crown * (2.0 + 15.0 * pulse.y * (0.30 + 0.70 * own)) * smoothstep(0.05, 0.45, l);
        centre = vec2(x + (a.x - 0.5) * (0.6 + 3.2 * crown), spectrumBase - 1.0 - under(n * slab + jump + echo * 4.0));
        turn = (a.y - 0.5) * (0.05 + crown * crown * (0.7 + 1.6 * pulse.y));
        // Thin plates of mica: wide and firm at the ground, small and loose at the top.
        shape.xy = vec2(pitch * (0.38 + 0.04 * a.z) * (1.0 - 0.34 * crown), slab * 0.38) * here * (1.0 - 0.15 * echo);
        near = 1.0 - 0.5 * echo;
        float climb = clamp(n / max(2.0, top), 0.0, 1.0);
        float glint = pow(0.5 + 0.5 * sin(TAU * (flow * floor(5.0 + 9.0 * a.y) + b.z)), 14.0) * step(0.75, b.x);
        look = vec4(mix(0.72, 1.04, dark) + 0.26 * climb + 0.12 * (b.y - 0.5), glint * (0.2 + 0.8 * pulse.w),
                    smoothstep(0.24, 0.50, n * slab / maxHeight) * step(top - n, 2.2),
                    (0.70 + 0.30 * climb) * mix(1.0, 0.45, echo) * step(0.01, here));
        tide = 0.5 * climb;
    }

    shape.zw = vec2(cos(turn), sin(turn));
    seat = vec4(centre, 0.5 + 0.5 * sin(TAU * (centre.x / itemSize.x * 1.5 - flow) + (a.y - 0.5) * 0.9 + tide), 0.0);
    at.xy = look.w > 0.0 ? side * (length(shape.xy) + 2.2) : vec2(0.0);
    gl_Position = qt_Matrix * vec4(centre + at.xy, 0.0, 1.0);
}
