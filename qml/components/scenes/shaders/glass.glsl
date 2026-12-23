// «Cristal» (GlassScene.qml): a few big masses of liquid glass that grow out of the cover's rim,
// stretch, part and melt back. Shared by glass.vert (where the masses are), glass_sea.frag (the
// light behind them, small) and glass_body.frag (the glass itself, sharp).
//
// Units: px of the scene, y down. `h` below is half the cover's side: the scale of everything.
#define PI 3.14159265
#define TAU 6.28318531

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float unit;          // device pixels per px
    float corner;        // of the cover, px
    float roam;          // turns: where the masses are in their journey
    float flow;          // turns: the light's drift
    float wake;          // 0 still, 1 following the music
    float dark;
    float turn;          // 0..1 while one cover becomes the next
    float hasArt;
    float quietLum;
    float stage;         // «Materia»: 0 the light, small; 1 the finished room
    float shards;        // «Materia»: how many crystals
    vec2 area;           // px of the scene
    vec4 cover;          // x, y, w, h of the art
    vec4 music;          // jelly (a spring pulled by the bass), voice, treble, swell
    vec4 beat;           // kick, bass, loudness, spark (turns)
    vec4 waves;          // age 0..1 of the last three beats ...
    vec4 spots;          // ... and where on the rim each struck, turns from the top
    vec4 quietA;
    vec4 quietB;
    vec4 quietC;
    vec4 quietD;
    vec4 ground;
    vec4 colorA;
    vec4 colorB;
    vec4 pop;
#ifdef MATTER
    vec4 hand;           // the pointer: a light follower (x, y) and one that weighs (x, y)
    vec4 feel;           // it is in the room 0..1; how much it stirs it 0..1; how grown the crystals are 0..1
    vec4 touchA;         // its last three touches: x, y, age in seconds, strength
    vec4 touchB;
    vec4 touchC;
#endif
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
