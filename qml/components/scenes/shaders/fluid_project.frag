#version 440
// «Fluido» 5/5: takes the pressure's push out of the speed. The result is this frame's water.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float tick;
    vec2 flowCell;
};
layout(binding = 1) uniform sampler2D waterMap;

vec4 at(float x, float y) { return texture(waterMap, qt_TexCoord0 + vec2(x, y) * flowCell); }

void main() {
    vec4 c = at(0, 0), l = at(-1, 0), r = at(1, 0), u = at(0, -1), d = at(0, 1);
    vec2 v = c.xy - 0.5 * vec2(r.z - l.z, d.z - u.z);
    fragColor = vec4(v, 0.5 * (r.y - l.y - d.x + u.x), c.z);
}
