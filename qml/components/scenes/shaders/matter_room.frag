#version 440
#extension GL_GOOGLE_include_directive : require

// «Materia» (MatterScene.qml), the room: darker than in «Cristal», with a light behind the cover. Two uses: small (`stage` 0), the light itself, linear; and full size (`stage` 1),
// the finished picture under the shards.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 fragColor;
#define MATTER
#include "glass.glsl"
#include "room.glsl"
#include "glass_tone.glsl"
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
    vec2 v = p - centre();
    float away = max(roundBox(v, vec2(h), corner), 0.0) / h;
    // The light that escapes from under the cover, combed into rays by the crystals it crosses.
    float t = TAU * flow, turn0 = atan(v.x, -v.y);
    float comb = 0.5 + 0.5 * sin(7.0 * turn0 + 1.5 * sin(3.0 * turn0 - t) + 0.6 * away);
    comb *= 0.5 + 0.5 * sin(17.0 * turn0 - 2.0 * sin(5.0 * turn0 + t) - 0.9 * away + 1.0);
    comb = 0.10 + 1.9 * comb * comb;
    float escape = 0.55 * exp(-4.0 * away) + 0.62 * comb * exp(-0.95 * away);
    room *= dark > 0.5 ? 0.11 : 0.90;          // dark: what shines is the quartz, not the wall
    room += escape * (0.42 + 0.55 * bass + 0.15 * treble) * (dark > 0.5 ? 0.62 : 0.16) * light;
    // The pointer carries a little light of its own.
    vec2 off = (p - hand.xy) / h;
    room += feel.x * (0.35 + 0.65 * feel.y) * exp(-3.0 * dot(off, off)) * (dark > 0.5 ? 0.16 : 0.08) * light;
    fragColor = vec4(room, 1.0);
}
