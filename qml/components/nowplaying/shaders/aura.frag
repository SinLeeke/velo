#version 440

// The light around the album (CoverAura.qml). One pass, one quad. The outline of the art is a
// rounded square or a circle (corner == artHalf) and every point outside it knows two things:
// how far along the outline it is (u, 0..1 clockwise from the top) and how far from it (d, px).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float artHalf;
    float corner;
    float reach;
    float gain;
    float bars;
    float flow;
    float energy;
    float strength;
    vec4 waves;
    vec4 colorA;
    vec4 colorB;
    vec4 pop;
    vec4 bins0;
    vec4 bins1;
    vec4 bins2;
    vec4 bins3;
    vec4 bins4;
    vec4 bins5;
    vec4 bins6;
    vec4 bins7;
    vec4 bins8;
    vec4 bins9;
    vec4 bins10;
    vec4 bins11;
};

const float PI = 3.14159265;

vec4 ink(vec3 color, float alpha)
{
    float a = clamp(alpha, 0.0, 1.0);
    return vec4(color * a, a);
}

void main()
{
    vec2 p = (qt_TexCoord0 - 0.5) * itemSize;

    // Turn the point into the top quadrant (k = quarter turns clockwise).
    float k;
    vec2 q;
    if (abs(p.x) <= -p.y)      { k = 0.0; q = p; }
    else if (p.x > abs(p.y))   { k = 1.0; q = vec2(p.y, -p.x); }
    else if (p.y >= abs(p.x))  { k = 2.0; q = -p; }
    else                       { k = 3.0; q = vec2(-p.y, p.x); }

    float side = artHalf - corner;
    float quarter = 2.0 * side + 0.5 * PI * corner;
    float along = abs(q.x);
    float d = -q.y - artHalf;
    if (along > side) {
        vec2 c = vec2(along - side, -q.y - side);
        float len = length(c);
        along = side + corner * atan(c.x, c.y);
        d = len - corner;
    }
    if (d < -5.0 || d > reach) {           // under the art, or out of reach
        fragColor = vec4(0.0);
        return;
    }
    float perimeter = 4.0 * quarter;
    float u = fract((k * quarter + sign(q.x) * along) / perimeter + 1.0);
    float edge = 1.0 - smoothstep(reach * 0.80, reach, d);
    float out0 = max(0.0, d);

    vec3 blend = mix(colorA.rgb, colorB.rgb, 0.5 + 0.5 * sin(2.0 * PI * (u * 2.0 + flow * 0.5)));

    // Light spilling from behind the sleeve.
    vec4 color = ink(blend, exp(-out0 / (reach * 0.40)) * (0.20 + 0.50 * energy));

    fragColor = color * edge * strength * qt_Opacity;
}
