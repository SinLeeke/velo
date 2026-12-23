// The big cover as a thing: the print under a thick block of polished acrylic (CoverArt.qml).
// cover_edge.frag draws its sides, under the art; cover_face.frag its varnish, over the art.
// sRGB throughout: the art is not touched, so what is laid on it speaks its own language.
//
// Units: px of the art, from its centre, y down.
#define TAU 6.28318531

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float unit;          // device pixels per px
    float side;          // of the art
    float pad;           // how much this quad goes past it
    float corner;
    float bevel;         // width of the polished rim
    float dark;
    float turn;          // 0..1 while one cover becomes the next
    float hasRoom;       // the scene behind can be mirrored
    float hover;         // 0..1
    float bass;
    float flow;          // turns
    vec2 back;           // where the back of the block shows, from its front
    vec2 aim;            // tilt, -1..1
    vec2 spark;          // the pointer
    vec4 roomAt;         // the art's centre in the room, 0..1; zw: 1 px in it
    vec4 waves;          // age 0..1 of the last three beats ...
    vec4 spots;          // ... and where on the rim each struck, turns from the top
    vec4 colorA;
    vec4 colorB;
    vec4 pop;
};
layout(binding = 1) uniform sampler2D artNow;
layout(binding = 2) uniform sampler2D artBefore;
layout(binding = 3) uniform sampler2D room;

const vec2 KEY = normalize(vec2(-0.55, -0.83));      // the same lamp as the glass of the scenes

float roundBox(vec2 p, float half0, float r, out vec2 n)
{
    vec2 q = abs(p) - half0 + r;
    vec2 e = max(q, 0.0);
    float l = length(e);
    n = (l > 1e-3 ? e / l : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0))) * vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
    return min(max(q.x, q.y), 0.0) + l - r;
}
vec3 artAt(vec2 p, float blur)
{
    vec2 uv = clamp(p / side + 0.5, 0.002, 0.998);
    vec3 c = textureLod(artNow, uv, blur).rgb;
    return turn < 1.0 ? mix(textureLod(artBefore, uv, blur).rgb, c, turn) : c;
}
float lumOf(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
// What the block mirrors from the spot `p` of the room: the scene itself, or the song's two colours.
vec3 roomLight(vec2 p)
{
    float t = 0.5 + 0.5 * sin(dot(p, vec2(0.9, 0.5)) / side * 3.0 + TAU * flow);
    vec3 own = mix(colorA.rgb, colorB.rgb, t) * mix(0.9, 0.75, dark);
    if (hasRoom < 0.5)
        return own;
    vec3 seen = texture(room, clamp(roomAt.xy + p * roomAt.zw, 0.01, 0.99)).rgb;
    return mix(own, seen, 0.72);
}
// A beat leaves two sparks where it struck; they run round the rim, one each way, and die.
float runners(vec2 p)
{
    float s = atan(p.x, -p.y) / TAU, light = 0.0;
    for (int k = 0; k < 3; ++k) {
        float age = waves[k];
        if (age >= 1.0)
            continue;
        float off = abs(fract(s - spots[k] + 0.5) - 0.5);
        float ran = (off - 0.40 * age) / (0.022 + 0.03 * age), born = off / 0.05;
        light += exp(-ran * ran) * pow(1.0 - age, 1.6) + 0.8 * exp(-born * born) * exp(-9.0 * age);
    }
    return min(light, 1.0);
}
