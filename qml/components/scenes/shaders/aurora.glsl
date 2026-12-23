// What the two passes of the aurora share (AuroraScene.qml): its uniforms. Lengths of the sky are in
// heights of the room, measured up from the water line.

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float flow;        // turns; the clock of everything that drifts
    float wake;        // 0 = the still frame, 1 = following the music
    float dark;
    vec4 cover;        // the art: x, y, width, height
    vec4 room;         // width, height, water line, corner radius of the art
    vec4 cam;          // presence, turn (one cover to the next), how far past the edges the folds are kept, dpr
    vec4 tones;        // bass, voice, treble, loudness
    vec4 pulse;        // swell, kick, bass, how stirred the air is
    vec4 low;          // the spectrum in twelve steps, bass to treble, slowed down
    vec4 middle;
    vec4 high;
    vec4 waves;        // the last hits: how far each has run, 0..1
    vec4 hand;         // the pointer: x, y (px), how much it is here, how far it drags the cloth (px)
    vec4 quietA;
    vec4 quietB;
    vec4 quietC;
    vec4 colorA;
    vec4 colorB;
    vec4 pop;
    vec4 ground;
    float quietLum;
};

const float TAU = 6.2831853;
const int SHEETS = 4;
const int TURNS = 5;   // how many times one line of sight may cross the same curtain
