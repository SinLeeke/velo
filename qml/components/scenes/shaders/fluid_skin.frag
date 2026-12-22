#version 440
// «Fluido»: the ink's surface. Thickness as relief: slope xy, hollow or crest w. And the glow the
// hot threads throw around them, z: it spreads a little further on every step.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float tick;
    vec2 inkCell;
};
layout(binding = 1) uniform sampler2D inkMap;
layout(binding = 2) uniform sampler2D skinMap;

// Thick where there is ink, and thicker where it is loaded with light; the heat of the hits.
vec2 height(vec2 o) {
    vec4 k = texture(inkMap, qt_TexCoord0 + o * inkCell);
    return vec2(0.45 * (k.x + k.y) + 0.55 * k.w + 0.16 * k.z, k.z);
}
float glow(vec2 o) { return texture(skinMap, qt_TexCoord0 + o * inkCell).z; }

void main() {
    // Fine relief from the four diagonals, wide relief from a ring of eight.
    vec2 a = height(vec2(-1.6, -1.6)), b = height(vec2(1.6, -1.6)), c = height(vec2(-1.6, 1.6)), d = height(vec2(1.6, 1.6));
    vec2 fine = vec2(b.x + d.x - a.x - c.x, c.x + d.x - a.x - b.x) / 6.4;
    float heat = 0.25 * (a.y + b.y + c.y + d.y), h = 0.25 * (a.x + b.x + c.x + d.x);
    vec2 l = height(vec2(-7, 0)), r = height(vec2(7, 0)), u = height(vec2(0, -7)), v = height(vec2(0, 7));
    a = height(vec2(-7, -7)); b = height(vec2(7, -7)); c = height(vec2(-7, 7)); d = height(vec2(7, 7));
    vec2 wide = vec2(2.0 * (r.x - l.x) + b.x + d.x - a.x - c.x, 2.0 * (v.x - u.x) + c.x + d.x - a.x - b.x) / 56.0;
    float around = (2.0 * (l.x + r.x + u.x + v.x) + a.x + b.x + c.x + d.x) / 12.0;
    float spread = 0.25 * (glow(vec2(-9, 4)) + glow(vec2(4, 9)) + glow(vec2(9, -4)) + glow(vec2(-4, -9)));
    float near = (heat + 0.125 * (l.y + r.y + u.y + v.y + a.y + b.y + c.y + d.y)) * 0.5;
    fragColor = vec4(0.5 * fine + 1.5 * wide, 0.80 * spread + 0.30 * near, h - around);
}
