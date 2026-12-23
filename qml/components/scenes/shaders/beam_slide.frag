#version 440
#extension GL_GOOGLE_include_directive : require
// The slide in the projector: the cover as light. Its dark areas let nothing through, its colours
// leave at full purity, and every zone breathes with its own register of the music.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
#include "beam.glsl"
layout(binding = 1) uniform sampler2D slotA;
layout(binding = 2) uniform sampler2D slotB;
layout(binding = 3) uniform sampler2D noise;

vec3 meanOf(sampler2D slot) {
    return 0.25 * (toLinear(textureLod(slot, vec2(0.25, 0.25), 6.0).rgb) + toLinear(textureLod(slot, vec2(0.75, 0.25), 6.0).rgb)
                 + toLinear(textureLod(slot, vec2(0.25, 0.75), 6.0).rgb) + toLinear(textureLod(slot, vec2(0.75, 0.75), 6.0).rgb));
}

void main() {
    vec2 uv = qt_TexCoord0;
    float turn = cam.w;
    vec3 art = mix(toLinear(texture(slotA, uv).rgb), toLinear(texture(slotB, uv).rgb), turn);
    float mean = lumOf(mix(meanOf(slotA), meanOf(slotB), turn));

    // Exposed for this cover: a black one still lights the room, a white one keeps its drawing.
    float g = pow(lumOf(art) / (mean + 0.012), 1.5);
    float e = g / (1.0 + 0.45 * g);

    // Its own hue at the lightness of light; what has no hue takes the two that blend.
    vec3 lab = toLab(art);
    float c = length(lab.yz);
    vec2 own = lab.yz * 0.72 / max(lab.x, 0.2);
    own *= min(1.0, 0.2 / max(length(own), 1e-4));
    float drift = texture(noise, uv * 0.35 + vec2(0.31, -0.22) * flow).r;
    vec2 blend = mix(toLab(toLinear(colorA.rgb)).yz, toLab(toLinear(colorB.rgb)).yz, smoothstep(0.35, 0.65, drift));
    float plain = 1.0 - smoothstep(0.015, 0.075, c);
    vec3 light = max(fromLab(vec3(0.72, mix(own, blend * 1.2, 0.22 + 0.63 * plain))), 0.0);
    light /= max(lumOf(light), 0.05);

    // Every shaft plays its own note: the bass leaves by the foot of the art, the treble by its head.
    vec2 where = texture(noise, uv * 0.45 + vec2(-0.13, 0.17) * flow).gr;
    vec2 d = uv - 0.5;
    float note = 11.0 * (1.0 - abs(atan(d.x, -d.y)) / 3.1415927) + 7.0 * (where.x - 0.5);
    note = 11.0 - clamp(note, 0.0, 11.0);
    vec4 step0 = vec4(0.0, 1.0, 2.0, 3.0);
    float heard = dot(max(1.0 - abs(note - step0), 0.0), low) + dot(max(1.0 - abs(note - step0 - 4.0), 0.0), middle)
                + dot(max(1.0 - abs(note - step0 - 8.0), 0.0), high);
    float veil = smoothstep(0.28, 0.7, where.y);
    float gain = mix(0.85, 0.22 + 1.9 * pow(min(heard, 1.2), 1.25), wake) * mix(0.55, 1.35, veil);
    // Clouds in front of the lamp cut the light into shafts even where the art is one flat tone.
    vec2 cloud = texture(noise, uv * 1.5 + vec2(0.21, 0.12) * flow + 0.12 * (where - 0.5)).rg;
    float slit = texture(noise, uv * 4.3 - vec2(0.17, 0.26) * flow).g;
    gain *= (0.07 + 2.0 * smoothstep(0.42, 0.64, 0.6 * cloud.x + 0.4 * cloud.y)) * (0.22 + 1.5 * smoothstep(0.40, 0.62, slit));

    fragColor = vec4(light * e * gain, e);
}
