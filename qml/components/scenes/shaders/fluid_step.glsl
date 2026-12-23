// What the passes that listen to the music share: fluid_room (the slow currents), fluid_force (the
// water) and fluid_ink (what it carries). Filled by FluidScene's Step.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float dt;        // seconds this step covers
    float spin;      // the music's clock, in turns
    float aspect;
    float corner;    // the cover's corner radius, in heights
    float still;     // 0 flowing .. 1 as thick as honey (settling)
    float seed;      // 1: forget the past, pour the room again
    float hasArt;
    float tick;
    vec2 flowCell;   // one cell of the water's grid and of the ink's, in uv
    vec2 inkCell;
    vec4 cover;      // centre and half size, in heights
    vec4 tones;      // bass, voice, treble, loudness
    vec4 pulse;      // swell, kick, bass, flow speed
    vec4 waves;      // age of the last three hits, 1 = gone
    vec4 spots;      // where on the outline each one lands, in turns from the top
    vec4 stir;       // pointer: place xy and speed zw, in heights
    vec4 drag;       // speed of the cover xy (when it slides), pointer's strength z, flood w
    vec4 calmA;      // text zones: centre and half size, in heights
    vec4 calmB;
    vec4 calmC;
    vec4 tintA;      // the two blends
    vec4 tintB;
};

const float OUT = 0.045;    // the cover breathes ink out: strength of the spring under it ...
const float FLOOD = 0.30;   // ... with the bass, and when a new cover spills over the room
float breath() { return OUT * (0.25 + pulse.z) * (1.0 - still) + FLOOD * drag.w * drag.w; }

// 1 on the deep, calm water under the text.
float pool(vec2 p, vec4 z) {
    if (z.z <= 0.0) return 0.0;
    vec2 q = abs(p - z.xy) - z.zw;
    return 1.0 - smoothstep(-0.06, 0.10, max(q.x, q.y));
}
float calmAt(vec2 p) { return max(pool(p, calmA), max(pool(p, calmB), pool(p, calmC))); }
