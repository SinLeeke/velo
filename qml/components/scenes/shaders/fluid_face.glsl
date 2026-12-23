// What the vertex and fragment stages of «Fluido»'s face share. Filled by FluidScene.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float aspect;
    float corner;      // the cover's corner radius, in heights
    float dark;
    float quietLum;
    float hasArt;
    float unit;        // device pixels per px
    vec2 inkCell;
    vec2 roomSize;     // px
    vec4 cover;        // centre and half size, in heights
    vec4 quietA;       // text zones, px
    vec4 quietB;
    vec4 quietC;
    vec4 quietD;
    vec4 tones;
    vec4 pulse;        // swell, kick, bass, flow speed
    vec4 tintA;
    vec4 tintB;
    vec4 tintPop;
    vec4 lastA;        // the colours of the cover that leaves ...
    vec4 lastB;
    vec4 lastPop;
    float sweep;       // ... and how far the new ones got, 0..1
    float spreads;     // 1: they spread from the cover, 0: a plain crossfade
};
