#version 440
// The crate of «Tus playlists»: two walls of smoked acrylic that meet at the corner nearest to you, in
// front of the foot of the sleeves; lit from inside, so the light runs along its edges. What a wall
// is at `x` follows the row's own perspective (SceneCrate.along). Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float dark;
    float glow;       // where the raised one is, its light falls on the wall (x, px)
    float drawn;      // 0-1, it draws itself from the corner
    vec2 itemSize;
    vec4 row;         // the vanishing x, the corner x, the left end x, the right end x
    vec4 wall;        // floor y, how much the floor rises to the back, the wall's height, size at the left end
    vec4 lightA;
    vec4 lightB;
    vec4 ground;
};
vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }
void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    float corner = row.y, long_ = step(corner, p.x);
    float k = mix(mix(wall.w, 1.0, clamp((p.x - row.z) / (corner - row.z), 0.0, 1.0)), (row.x - p.x) / (row.x - corner), long_);
    if (k <= 0.02) { fragColor = vec4(0.0); return; }
    float foot = wall.x - wall.y * (1.0 - k), high = wall.z * k;
    float reach = mix((corner - p.x) / max(corner - row.z, 1.0), (p.x - corner) / max(row.w - corner, 1.0), long_);
    float ends = smoothstep(row.z - 0.7, row.z + 0.7, p.x) * (1.0 - smoothstep(row.w - 0.7, row.w + 0.7, p.x)) * smoothstep(0.0, 0.06, drawn * 1.06 - reach);
    float v = (foot - p.y) / high;                     // 0 at the floor, 1 at its lip
    // The lit edges: the lip, the corner, the foot.
    vec3 A = mix(lightA.rgb, vec3(1.0), 0.35), B = mix(lightB.rgb, vec3(1.0), 0.20);
    float lamp = 0.42 + 0.58 * exp(-pow((p.x - glow) / (itemSize.x * 0.20), 2.0));
    float lip = 1.0 - smoothstep(0.5, 1.7, abs(p.y - (foot - high)));
    float base = 1.0 - smoothstep(0.4, 1.4, abs(p.y - foot + 1.0));
    float post = 1.0 - smoothstep(0.4, 1.8, abs(p.x - corner));
    float in_ = smoothstep(-0.02, 0.0, v) * (1.0 - smoothstep(0.995, 1.01, v)) * ends;
    vec4 col = vec4(0.0);
    if (v < 0.0) {                                     // the floor gives it back
        float deep = -v;
        float a = exp(-3.2 * deep) * ends * 0.16 * step(deep, 1.0) * mix(0.6, 1.0, dark);
        col = vec4(mix(A, B, deep) * a * lamp, a * lamp * (1.0 - dark));
        col += vec4(A * (1.0 - smoothstep(0.0, 3.0, abs(deep * high - high))) * 0.10 * ends * lamp, 0.0) * dark;
    }
    float body = mix(0.62, 0.40, v) * mix(0.86, 1.0, dark);
    vec3 tint = mix(ground.rgb, mix(lightA.rgb, lightB.rgb, reach), mix(0.10, 0.16, lamp) * mix(1.6, 1.0, dark));
    // A long pane of light lies across the acrylic.
    float sheen = smoothstep(0.35, 0.0, abs(fract((p.x + p.y * 0.55) / (itemSize.x * 0.36)) - 0.5) - 0.06) * 0.045 + 0.10 * pow(v, 3.0) * step(0.0, v);
    vec4 pane = vec4(tint * body + A * sheen * lamp, body) * in_;
    col = over(pane, col);
    float e = clamp(lip * 0.92 + base * 0.30, 0.0, 1.0) * ends;
    e = max(e, post * 0.75 * smoothstep(-0.02, 0.0, v) * (1.0 - smoothstep(0.98, 1.0, v)) * step(0.02, drawn));
    e *= mix(0.55, 1.0, lamp);
    vec3 edge = mix(A, B, reach);
    col = over(vec4(edge * e, e), col);
    // Its halo in the dark.
    float haze = exp(-abs(p.y - (foot - high)) / (7.0 * k)) * 0.22 * ends * lamp * dark;
    col.rgb += edge * haze;
    fragColor = col * qt_Opacity;
}
