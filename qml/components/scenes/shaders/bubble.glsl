// «Cristal» (GlassScene.qml): liquid glass one can touch. Shared by glass.vert, glass_sea.frag (the
// light behind, small) and glass_body.frag (the glass, sharp). The same names as glass.glsl («Materia»)
// so that glass_light.glsl and glass_optics.glsl serve both, plus the bodies GlassScene steps.
//
// Units: px of the scene, y down. `h` below is half the cover's side: the scale of everything.
#define PI 3.14159265
#define TAU 6.28318531

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    // Sixteen shapes, one per column: at = head xy, tail xy; as = head radius, tail radius, hue, pop.
    mat4 atA;
    mat4 atB;
    mat4 atC;
    mat4 atD;
    mat4 asA;
    mat4 asB;
    mat4 asC;
    mat4 asD;
    float qt_Opacity;
    float unit;          // device pixels per px
    float corner;        // of the cover, px
    float flow;          // turns: the light's drift
    float wake;          // 0 still, 1 following the music
    float dark;
    float turn;          // 0..1 while one cover becomes the next
    float hasArt;
    float quietLum;
    float plain;         // 0..1: a cover without colour of its own
    vec2 area;           // px of the scene
    vec4 cover;          // x, y, w, h of the art
    vec4 music;          // jelly (a spring pulled by the bass), voice, treble, swell
    vec4 beat;           // kick, bass, loudness, spark (turns)
    vec4 waves;          // age 0..1 of the last three beats ...
    vec4 spots;          // ... and where on the rim each struck, turns from the top
    vec4 hand;           // x, y of the pointer, how much it is here 0..1, pressed 0..1
    vec4 ring;           // x, y of its last ripple, age 0..1, height
    vec4 quietA;
    vec4 quietB;
    vec4 quietC;
    vec4 quietD;
    vec4 ground;
    vec4 colorA;
    vec4 colorB;
    vec4 pop;
};

float halfSide() { return 0.5 * max(cover.z, 1.0); }
vec2 centre() { return cover.xy + 0.5 * cover.zw; }

// Point of the cover's rim at `t` turns from the top, clockwise.
vec2 rimAt(float t)
{
    float a = TAU * t;
    vec2 dir = vec2(sin(a), -cos(a));
    float square = 1.0 / max(abs(dir.x), abs(dir.y));
    float round0 = clamp(corner / halfSide(), 0.0, 1.0);
    return centre() + dir * halfSide() * mix(square, 1.0, round0 * round0);
}

// Where the big picture on the far wall is, 0..1: the cover, larger than the window.
vec2 wallUv(vec2 p)
{
    return 0.5 + (p - 0.5 * area) / (1.06 * max(area.x, area.y));
}
vec2 fold(vec2 uv) { return 1.0 - abs(1.0 - mod(uv, 2.0)); }   // past an edge the picture is mirrored
// The glass stands off the wall: where its shadow falls, x half the cover's side.
const vec2 FALL = vec2(0.13, 0.24);
