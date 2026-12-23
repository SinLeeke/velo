#version 440
#extension GL_GOOGLE_include_directive : require
// Averages the 4x4 cells of the ordered jitter in beam_air.frag: every line of sight ends up with
// sixteen times its steps. Four taps on texel corners cover the sixteen texels exactly.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
#include "beam.glsl"
layout(binding = 1) uniform sampler2D raw;

void main() {
    fragColor = 0.25 * (texture(raw, qt_TexCoord0 + airStep * vec2(-1.5, -1.5)) + texture(raw, qt_TexCoord0 + airStep * vec2(0.5, -1.5))
                      + texture(raw, qt_TexCoord0 + airStep * vec2(-1.5, 0.5)) + texture(raw, qt_TexCoord0 + airStep * vec2(0.5, 0.5)));
}
