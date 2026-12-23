#version 440
// Scales the light (shaders/lava.frag, 1/8 of the window) up to the window and dithers it: a wide,
// dark gradient steps visibly on an 8-bit screen without it.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 texel;       // one texel of the small layer, in uv
};
layout(binding = 1) uniform sampler2D source;

float noise(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

void main() {
    // Four taps half a texel apart: bilinear alone shows the diamond of an 8x upscale.
    vec4 c = 0.25 * (texture(source, qt_TexCoord0 + texel * vec2(0.5, 0.5)) + texture(source, qt_TexCoord0 + texel * vec2(-0.5, 0.5))
                   + texture(source, qt_TexCoord0 + texel * vec2(0.5, -0.5)) + texture(source, qt_TexCoord0 + texel * vec2(-0.5, -0.5)));
    float n = noise(gl_FragCoord.xy) + noise(gl_FragCoord.yx + 47.0) - 1.0;
    fragColor = vec4(c.rgb + n / 255.0 * step(0.999, c.a), c.a) * qt_Opacity;
}
