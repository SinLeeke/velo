#version 440
#extension GL_GOOGLE_include_directive : require
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 at;
#define MATTER
#include "glass.glsl"
void main()
{
    at = qt_MultiTexCoord0 * area;
    gl_Position = qt_Matrix * qt_Vertex;
}
