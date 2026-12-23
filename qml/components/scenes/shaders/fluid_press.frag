#version 440
// «Fluido» 2-4/5: finds the pressure that keeps the water from piling up (Jacobi, starting from
// the last frame's). First pass: how much it piles up (w) and one round; the others, two rounds each.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float first;
    float tick;
    vec2 flowCell;
};
layout(binding = 1) uniform sampler2D waterMap;

vec4 at(float x, float y) { return texture(waterMap, qt_TexCoord0 + vec2(x, y) * flowCell); }

void main() {
    vec4 c = at(0, 0), l = at(-1, 0), r = at(1, 0), u = at(0, -1), d = at(0, 1);
    if (first > 0.5) {
        float pile = 0.5 * (r.x - l.x + d.y - u.y);
        fragColor = vec4(c.xy, 0.25 * (l.w + r.w + u.w + d.w - pile), pile);
        return;
    }
    float far = at(-2, 0).z + at(2, 0).z + at(0, -2).z + at(0, 2).z;
    float diag = at(-1, -1).z + at(1, -1).z + at(-1, 1).z + at(1, 1).z;
    float p = (far + 2.0 * diag + 4.0 * c.z - (l.w + r.w + u.w + d.w)) / 16.0 - 0.25 * c.w;
    fragColor = vec4(c.xy, p, c.w);
}
