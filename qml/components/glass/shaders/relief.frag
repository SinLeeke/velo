#version 440
// The body of a button: one piece with volume, in two finishes. `glass` = 1: a clear lens, lit on
// its top edge, dark under its shoulder, the song's light pooling at its lower rim. `glass` = 0: a
// satin piece with the same relief: a soft gradient, a lit top edge, a short coloured shadow.
// Under the pointer the song's light gathers inside it and along the nearest edge; pressed, the
// relief turns inside out and the piece sinks. `well` keeps it sunk (what is on, inside a capsule).
// A light cast from the top left; the shape is a rounded box measured by its distance.
// One quad, no texture. All lengths are item pixels; the item is larger than the piece (`halfSize`)
// to hold its shadow and its swell. Compile with scripts/build_shaders.ps1.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec2 halfSize;
    vec4 fillA;       // left / right of the fill (premultiplied, as Qt hands colours over)
    vec4 fillB;
    vec4 lightA;      // the song's two lights
    vec4 lightB;
    vec4 shade;       // the shadow it casts
    vec2 pointer;     // where the light gathers (item pixels)
    vec2 drop;        // the shadow's fall and softness
    float radius;
    float glass;      // 1 = glass, 0 = satin
    float dark;       // 1 = dark theme
    float hot;        // 0-1: pointed at
    float press;      // 0-1: held
    float well;       // 0-1: sunk at rest
    float burst;      // 0-1: a wave of light crossing the piece once (a thing just turned on)
    float depth;      // 0-1: how marked the relief is
    float glow;       // 0-1: how lit the song's side of it is while nobody touches it
};

float roundBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
// Straight colour `c` at strength `a` over the premultiplied `under`.
vec4 lay(vec4 under, vec3 c, float a) { a = clamp(a, 0.0, 1.0); return vec4(c * a, a) + under * (1.0 - a); }

void main() {
    vec2 px = qt_TexCoord0 * itemSize;
    vec2 p = px - itemSize * 0.5;
    float r = min(radius, min(halfSize.x, halfSize.y));
    float d = roundBox(p, halfSize, r);
    float cover = clamp(0.5 - d, 0.0, 1.0);
    float sunk = max(well, press);

    // Shadow: short, tinted, only outside the piece; it closes in when the piece sinks.
    float fall = drop.x * (1.0 - 0.8 * sunk), soft = max(drop.y * (1.0 - 0.5 * sunk), 0.5);
    float ds = roundBox(p - vec2(0.0, fall), halfSize - 0.5, r);
    float s = 1.0 - smoothstep(-soft, soft, ds);
    vec4 outside = shade * (s * s * (1.0 - cover) * (1.0 - well));
    if (cover <= 0.0) {
        fragColor = outside * qt_Opacity;
        return;
    }

    float side = 2.0 * min(halfSize.x, halfSize.y);
    float bevel = clamp(side * 0.42, 5.0, 18.0);
    // On a square corner the bevel would crease along the diagonal: it follows a rounder box.
    float rf = min(max(r, bevel), min(halfSize.x, halfSize.y));
    vec2 e = vec2(0.75, 0.0);
    float fd = roundBox(p, halfSize, rf);
    vec2 n = vec2(roundBox(p + e.xy, halfSize, rf) - roundBox(p - e.xy, halfSize, rf),
                  roundBox(p + e.yx, halfSize, rf) - roundBox(p - e.yx, halfSize, rf));
    n = normalize(n + 1e-5);
    float t = clamp(-min(fd, d) / bevel, 0.0, 1.0);     // 0 on the edge, 1 on the flat top
    float slope = (1.0 - t) * (1.0 - t);
    float facing = dot(n, normalize(vec2(-0.32, -0.95)));
    float up = max(facing, 0.0), down = max(-facing, 0.0);
    float v = p.y / halfSize.y;                          // -1 top, 1 bottom
    float across = clamp(0.5 + 0.5 * (p.x / halfSize.x) + 0.18 * v, 0.0, 1.0);

    vec4 col = mix(fillA, fillB, smoothstep(0.0, 1.0, across));
    vec3 song = mix(lightA.rgb, lightB.rgb, across);
    vec3 white = vec3(1.0), black = vec3(0.0);
    float raised = depth * (1.0 - sunk), pressed = depth * sunk;

    // The curve of the piece: lighter towards the sky, darker below.
    float sky = 0.5 - 0.5 * v;
    col = lay(col, white, raised * mix(0.10, 0.07, glass) * sky * sky * mix(1.6, 1.0, dark));
    col = lay(col, black, raised * mix(0.13, 0.05, glass) * (1.0 - sky) * (1.0 - sky) * mix(0.45, 1.0, dark));
    // The shoulder: light where it looks up, shade under it. Glass is thin in the middle and thick at the rim.
    col = lay(col, white, raised * slope * up * mix(0.13, 0.20, glass) * mix(2.0, 1.0, dark));
    col = lay(col, black, raised * slope * down * mix(0.16, 0.24, glass) * mix(0.30, 1.0, dark));
    // Sunk: the shade falls from the top edge instead and the floor catches the light.
    col = lay(col, black, pressed * mix(0.13, 0.42, dark) * (slope * up + 0.22 * sky));
    col = lay(col, song, pressed * slope * down * mix(0.30, 0.34, dark));

    // The song's light through the glass: it pools at the far rim (a caustic), as in a real lens.
    // At rest it is an ember; the pointer, a turned-on state and the primary piece light it (`glow`).
    float burn = mix(glow, 1.0, hot);
    float pool = slope * down * smoothstep(-0.2, 1.0, v);
    col = lay(col, song, raised * pool * mix(0.16, 0.62, glass) * mix(0.75, 1.0, dark) * burn);

    // Under the pointer: the light gathers inside and runs along the nearest edge.
    float far = length((px - pointer) / max(side, 1.0));
    float near = exp(-far * far * 1.5);
    col = lay(col, mix(song, white, 0.25), hot * near * mix(0.20, 0.26, dark) * (0.55 + 0.45 * (1.0 - t)));

    // The edge itself: a hairline of light, bright on top, coloured below, brightest by the pointer.
    float line = 1.0 - smoothstep(0.35, 1.25, abs(d + 0.75));
    float lit = up * up * mix(0.42, 0.62, glass) * mix(1.5, 1.0, dark) * mix(0.62, 1.0, burn);
    // A sunk piece shows its far lip instead: an unlit one (a field) is found by it.
    col = lay(col, white, line * (raised * lit + pressed * down * mix(0.44, 0.20, burn) * mix(1.6, 1.0, dark)));
    col = lay(col, song * 0.30, line * (1.0 - dark) * well * (1.0 - glow) * (0.20 + 0.62 * up));
    col = lay(col, song, line * raised * down * down * mix(0.30, 0.75, glass) * mix(0.8, 1.0, dark) * burn);
    // On paper light does not cut a piece out: a fine shade where it touches the page does (>= 3:1).
    col = lay(col, song * 0.30, line * (1.0 - dark) * (1.0 - well) * (0.09 + 0.52 * pow(down, 1.4)) * mix(1.0, 0.45, sunk));
    col = lay(col, mix(song, white, 0.55), line * hot * exp(-far * far * 0.7) * 0.75);

    // A thing just turned on: one ring of light crosses the piece and leaves.
    if (burst > 0.0 && burst < 1.0) {
        float reach = length(halfSize) * 1.15 * (1.0 - (1.0 - burst) * (1.0 - burst));
        float ring = exp(-pow((length(p) - reach) / (side * 0.16), 2.0));
        col = lay(col, mix(song, white, 0.35), ring * 0.65 * (1.0 - burst));
    }
    fragColor = (col * cover + outside * (1.0 - col.a * cover)) * qt_Opacity;
}
