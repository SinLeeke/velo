// Uniforms and varyings shared by reveal.vert and reveal.frag (ThemeReveal.qml).
// Lengths are item pixels, already scaled by the interface zoom.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cover;      // 0 while the window is being photographed: draws nothing
    float gather;     // 0..1 the drop swells over the button, before it opens
    float t;          // 0..1 the clock of the opening (linear; the curves are in reveal.vert)
    float dawn;       // 0 ink (towards dark) · 1 dawn (towards light)
    float seed;       // a different edge every time
    float bud;        // radius of the button it is born from
    float rim;        // width of the liquid's rounded edge
    float push;       // how far the edge shoves the interface ahead
    float bend;       // how far the rim bends the picture
    float glow;       // reach of the light in front of the edge
    float drop;       // radius of the biggest loose drop
    float wave;       // longest the wave of colour gets, as a share of the way to the far corner
    vec2 size;
    vec2 origin;
    vec4 ground;      // window colour under the photo
    vec4 toneA;       // the two that blend…
    vec4 toneB;
    vec4 tonePop;     // …and the one that stands out
};
