#version 440
#extension GL_GOOGLE_include_directive : require

// What is the same for the whole picture: where the beats strike and the two lamps of the treble.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 at;
layout(location = 1) out vec4 sparks;
layout(location = 2) out vec4 strikeAB;
layout(location = 3) out vec4 strikeC;

#include "bubble.glsl"

void main()
{
    float h = halfSide();
    at = qt_MultiTexCoord0 * area;
    strikeAB = vec4(rimAt(spots.x), rimAt(spots.y));
    strikeC.xy = rimAt(spots.z);
    strikeC.z = h * (0.085 + 0.13 * music.x * wake + 0.04 * music.w * wake);
    strikeC.w = h * 0.115;
    sparks.xy = centre() + (rimAt(beat.w) - centre()) * 1.25;
    sparks.zw = centre() + (rimAt(0.5 - beat.w * 0.7) - centre()) * 1.6;
    gl_Position = qt_Matrix * qt_Vertex;
}
