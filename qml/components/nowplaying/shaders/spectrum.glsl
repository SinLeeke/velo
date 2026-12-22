// The band of matter at the bottom of Now Playing (VisualizerBand.Spectrum), shared by
// spectrum.vert and spectrum.frag.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 sourceRect;
    float spectrumBase;
    float maxHeight;
    float gain;
    float bars;
    float glass;
    float flow;
    float dark;
    float unit;
    float across;        // fragments along the band
    float deep;          // fragments per column
    float rows;          // stacks behind stacks (bars)
    float slab;          // px between slabs (bars)
    float count;
    vec4 pulse;          // swell, kick, bass pulse, treble
    vec4 colorA;
    vec4 colorB;
    vec4 pop;
    vec4 bins0;
    vec4 bins1;
    vec4 bins2;
    vec4 bins3;
    vec4 bins4;
    vec4 bins5;
    vec4 bins6;
    vec4 bins7;
    vec4 bins8;
    vec4 bins9;
    vec4 bins10;
    vec4 bins11;
};
