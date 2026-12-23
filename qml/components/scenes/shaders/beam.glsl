// What the passes of the projector share (BeamScene.qml): its uniforms and the geometry of the room.
// Units are px on the plane of the cover (z = 0); z grows toward the viewer.

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float flow;        // turns; the clock of everything that drifts
    float wake;        // 0 = the still frame, 1 = following the music
    float dark;
    vec4 cover;        // the art: x, y, width, height
    vec4 room;         // width, height, floor line, corner radius of the art
    vec4 lamp;         // x, y of the lamp behind the art, its distance, camera distance
    vec4 cam;          // x, y of the vanishing point, presence, turn (one cover to the next)
    vec4 tones;        // bass, voice, treble, loudness
    vec4 pulse;        // swell, kick, bass, dpr
    vec4 low;          // the spectrum in twelve steps, bass to treble
    vec4 middle;
    vec4 high;
    vec4 waves;
    vec4 spots;
    vec4 quietA;
    vec4 quietB;
    vec4 quietC;
    vec4 colorA;
    vec4 colorB;
    vec4 pop;
    vec4 ground;
    vec4 lens;         // the projector's lens: x, y, where it aims (radians from the top), its iris 0..1
    vec4 fan;          // its beam: tangent of half its opening, strength, how stirred the air is, how far its picture is, px
    vec4 hand;         // the pointer: x, y, and how far it drags the air with it, px
    vec2 airStep;      // one texel of the air
    float quietLum;
};

#include "room.glsl"

// Where the light that crosses the air at (at, z) left the art, in its 0..1 coordinates.
vec2 slideAt(vec2 at, float z) {
    vec2 s = lamp.xy + (at - lamp.xy) * lamp.z / (lamp.z + z);
    return (s - cover.xy) / cover.zw;
}
// Light thins as the beam opens.
float thinning(float z) { float k = lamp.z / (lamp.z + z); return k * k; }
// 1 on the art, 0 outside; `soft` in px.
float gate(vec2 uv, float soft) {
    float d = roundBox((uv - 0.5) * cover.zw, 0.5 * cover.zw, room.w);
    return 1.0 - smoothstep(-soft, soft, d);
}

vec3 toLab(vec3 c) {
    vec3 q = pow(max(vec3(0.0), vec3(dot(c, vec3(0.4122214708, 0.5363325363, 0.0514459929)),
                                     dot(c, vec3(0.2119034982, 0.6806995451, 0.1073969566)),
                                     dot(c, vec3(0.0883024619, 0.2817188376, 0.6299787005)))), vec3(1.0 / 3.0));
    return vec3(dot(q, vec3(0.2104542553, 0.793617785, -0.0040720468)),
                dot(q, vec3(1.9779984951, -2.428592205, 0.4505937099)),
                dot(q, vec3(0.0259040371, 0.7827717662, -0.808675766)));
}
vec3 fromLab(vec3 o) {
    vec3 q = vec3(o.x + 0.3963377774 * o.y + 0.2158037573 * o.z,
                  o.x - 0.1055613458 * o.y - 0.0638541728 * o.z,
                  o.x - 0.0894841775 * o.y - 1.291485548 * o.z);
    q = q * q * q;
    return vec3(dot(q, vec3(4.0767416621, -3.3077115913, 0.2309699292)),
                dot(q, vec3(-1.2684380046, 2.6097574011, -0.3413193965)),
                dot(q, vec3(-0.0041960863, -0.7034186147, 1.707614701)));
}
