#version 440
// «Fluido»: the ink's surface. Thickness as relief: slope xy, height z, hollow or crest w.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float tick;
    vec2 inkCell;
};
layout(binding = 1) uniform sampler2D inkMap;

// Thick where there is ink, and thicker where it is loaded with light.
float height(vec2 o) {
    vec4 k = texture(inkMap, qt_TexCoord0 + o * inkCell);
    return 0.45 * (k.x + k.y) + 0.55 * k.w + 0.30 * k.z;
}
void main() {
    // Fine relief from the four diagonals, wide relief from a ring of eight.
    float a = height(vec2(-1.6, -1.6)), b = height(vec2(1.6, -1.6)), c = height(vec2(-1.6, 1.6)), d = height(vec2(1.6, 1.6));
    vec2 fine = vec2(b + d - a - c, c + d - a - b) / 6.4;
    float l = height(vec2(-7, 0)), r = height(vec2(7, 0)), u = height(vec2(0, -7)), v = height(vec2(0, 7));
    a = height(vec2(-7, -7)); b = height(vec2(7, -7)); c = height(vec2(-7, 7)); d = height(vec2(7, 7));
    vec2 wide = vec2(2.0 * (r - l) + b + d - a - c, 2.0 * (v - u) + c + d - a - b) / 56.0;
    float h = height(vec2(0));
    fragColor = vec4(0.5 * fine + 1.5 * wide, h, h - (2.0 * (l + r + u + v) + a + b + c + d) / 12.0);
}
