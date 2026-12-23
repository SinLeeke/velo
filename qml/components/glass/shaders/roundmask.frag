#version 440
// Clips a layer to a rounded sheet, antialiased (Item.clip only cuts rectangles).
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    vec2 itemSize;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 h = itemSize * 0.5, q = abs(qt_TexCoord0 * itemSize - h) - h + radius;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    fragColor = texture(source, qt_TexCoord0) * clamp(0.5 - d, 0.0, 1.0) * qt_Opacity;
}
