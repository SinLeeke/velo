#version 440
#extension GL_GOOGLE_include_directive : require

// «Materia» (MatterScene.qml), the room: darker than in «Cristal», with the light the shards throw
// on the wall. Two uses: small (`stage` 0), the light itself, linear; and full size (`stage` 1),
// the finished picture under the shards.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 fragColor;
#include "glass.glsl"
#include "room.glsl"
layout(binding = 1) uniform sampler2D artNow;
layout(binding = 2) uniform sampler2D artBefore;
layout(binding = 3) uniform sampler2D sea;
#include "glass_light.glsl"
#include "glass_optics.glsl"

void main()
{
    vec2 p = at;
    if (stage > 0.5) {
        fragColor = vec4(finish(p, seaAt(p), vec3(0.0), 0.0, calm(p)), 1.0) * qt_Opacity;
        return;
    }
    float h = halfSide(), bass = beat.y * wake, treble = music.z * wake;
    vec3 light;
    vec3 room = roomLight(p, light);
    float away = max(roundBox(p - centre(), vec2(h), corner), 0.0) / h;
    // Sparks of light from cut glass: threads that thin out away from the cover.
    float t = TAU * flow;
    float threads = web((p - centre()) / h * 2.6, t * 1.3) * web((p - centre()) / h * 1.1 + 3.0, -t * 0.7);
    room *= dark > 0.5 ? 0.62 : 0.94;
    room += threads * exp(-0.55 * away) * (0.5 + 0.9 * bass + 0.5 * treble) * (dark > 0.5 ? 0.9 : 0.3) * light;
    fragColor = vec4(room, 1.0);
}
