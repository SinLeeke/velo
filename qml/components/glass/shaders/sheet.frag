#version 440
// The light on a sheet of the frame (sidebar, right panel, player bar, menus), laid over its tint.
// `glass` = 1: the rim catches the light at the top left and lets the song's colour out at the
// bottom right; the rest of the edge barely shows. `glass` = 0: the same volume in satin, a soft
// gradient with the same lit edge. No outline drawn all the way round, so sheets do not read as boxes.
// One quad, no texture. All lengths are item pixels. Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 lightA;
    vec4 lightB;
    float radius;
    float glass;
    float dark;
    float strength;
};
float roundBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
vec4 lay(vec4 under, vec3 c, float a) { a = clamp(a, 0.0, 1.0); return vec4(c * a, a) + under * (1.0 - a); }

void main() {
    vec2 px = qt_TexCoord0 * itemSize;
    vec2 h = itemSize * 0.5, p = px - h;
    float r = min(radius, min(h.x, h.y));
    float d = roundBox(p, h, r);
    float cover = clamp(0.5 - d, 0.0, 1.0);
    if (cover <= 0.0) { fragColor = vec4(0.0); return; }
    vec2 e = vec2(0.75, 0.0);
    vec2 n = normalize(vec2(roundBox(p + e.xy, h, r) - roundBox(p - e.xy, h, r), roundBox(p + e.yx, h, r) - roundBox(p - e.yx, h, r)) + 1e-5);
    float facing = dot(n, normalize(vec2(-0.45, -0.90)));
    float up = max(facing, 0.0), down = max(-facing, 0.0);
    // The light rakes the sheet: along the top edge it dies out to the right, along the bottom to the left.
    float along = px.x / itemSize.x, fall = px.y / itemSize.y;
    float rake = mix(1.0, 0.30, smoothstep(0.0, 1.0, along)) * mix(1.0, 0.45, fall);
    float back = mix(0.25, 1.0, along) * mix(0.35, 1.0, fall);
    vec3 white = vec3(1.0);
    vec4 col = vec4(0.0);

    // Volume: a breath of light at the top, the song's light rising from the bottom edge.
    float top = exp(-px.y / 46.0), low = exp(-(itemSize.y - px.y) / 34.0);
    col = lay(col, white, top * rake * mix(0.045, 0.055, glass) * mix(4.0, 1.0, dark));
    col = lay(col, mix(lightA.rgb, lightB.rgb, along), low * back * mix(0.05, 0.10, glass) * mix(0.8, 1.0, dark));
    if (glass < 0.5) {
        col = lay(col, white, 0.030 * (1.0 - fall) * mix(6.0, 1.0, dark));
        col = lay(col, vec3(0.0), 0.10 * fall * mix(0.22, 1.0, dark));
    }
    // The thickness of the pane: a second, softer line just inside.
    float inner = exp(-pow((d + 3.2) / 1.9, 2.0));
    col = lay(col, white, inner * up * rake * 0.07 * glass * mix(3.0, 1.0, dark));
    // The edge.
    float line = 1.0 - smoothstep(0.30, 1.20, abs(d + 0.70));
    col = lay(col, white, line * (0.055 + up * up * rake * mix(0.26, 0.46, glass)) * mix(1.9, 1.0, dark));
    col = lay(col, mix(lightA.rgb, lightB.rgb, along), line * down * down * back * mix(0.22, 0.60, glass));
    // On paper the light alone does not cut the sheet out: a thin shade below does.
    col = lay(col, lightA.rgb * 0.35, line * (1.0 - dark) * (0.10 + 0.14 * down));
    fragColor = col * (cover * strength * qt_Opacity);
}
