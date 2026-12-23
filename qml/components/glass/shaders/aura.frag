#version 440
// An artist has no sleeve: the portrait stands in a ring of the liquid that joins «Tus artistas».
// Drops leave the ring, go round it and melt back. `open` lets them out, `phase` runs 0..2pi (whole
// turns only: seamless), `floorY` mirrors it all in the floor. `rad` = the portrait's radius, px.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float open;       // 0-1 presented, up to 2 while it sounds
    float pulse;
    float dark;
    float rad;
    float floorY;     // px
    float mirror;
    vec2 itemSize;
    vec2 mid;
    vec4 toneA;
    vec4 toneB;
};
float smin(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * h * k / 6.0; }
float field(vec2 q) {
    float t = phase, wide = clamp(open, 0.0, 2.0);
    float a = atan(q.y, q.x);
    float d = length(q) - 1.0 - 0.050 * min(wide, 1.0) - 0.012 * wide * sin(3.0 * a + 2.0 * t) - 0.020 * pulse * wide;
    for (int i = 0; i < 5; ++i) {
        float k = float(i), way = i == 1 || i == 3 ? -1.0 : 1.0;
        float at = 1.2566 * k + 0.5 + way * t * (i == 2 ? 2.0 : 1.0) - 0.6 * (1.0 - min(wide, 1.0));
        float far = 1.0 + (0.105 + 0.075 * sin(2.0 * t + 1.9 * k)) * wide + 0.05 * pulse * max(wide - 1.0, 0.0);
        float r = (0.085 + 0.030 * sin(1.7 * k + 0.6)) * min(wide, 1.0) * (1.0 + 0.30 * pulse);
        d = smin(d, length(q - far * vec2(cos(at), sin(at))) - r, 0.20);
    }
    return d;
}
vec4 liquid(vec2 q, float px) {
    float d = field(q);
    if (d > 0.7) return vec4(0.0);
    float e = 0.012;
    vec2 n = vec2(field(q + vec2(e, 0.0)) - d, field(q + vec2(0.0, e)) - d);
    n /= max(length(n), 1e-4);
    float a = atan(q.y, q.x), f = 0.5 + 0.5 * sin(2.0 * a + phase + 1.4 * sin(a - 2.0 * phase));
    vec3 song = mix(toneA.rgb, toneB.rgb, smoothstep(0.12, 0.88, f));
    float glow = exp(-max(d, 0.0) * 8.0) * (0.30 + 0.25 * pulse) * min(open, 1.4) * smoothstep(0.42, 0.10, d);
    vec4 air = vec4(song * glow, glow * mix(0.7, 0.0, dark));
    float in_ = clamp(0.5 - d / px, 0.0, 1.0), k = clamp(-d / 0.075, 0.0, 1.0), rim = pow(1.0 - k, 1.7);
    float faces = 0.5 - 0.5 * dot(n, normalize(vec2(0.42, 1.0)));
    vec3 c = song * (0.52 + 0.55 * rim * (1.15 - faces));
    c += vec3(1.0) * (smoothstep(2.4 * px, 0.5 * px, abs(d + 2.0 * px)) * (0.10 + 0.75 * faces * faces) + 0.42 * pow(faces, 5.0) * smoothstep(0.012, 0.040, -d) * smoothstep(0.075, 0.040, -d));
    return mix(air, vec4(c, 1.0), in_);
}
void main() {
    vec2 at = qt_TexCoord0 * itemSize, q = (at - mid) / rad;
    float px = 1.0 / rad, below = at.y - floorY;
    vec4 col = liquid(q, px);
    if (mirror > 0.0 && below > 0.0) {
        float deep = below / (rad * 0.9);
        if (deep < 1.0) {
            vec4 m = liquid(vec2(q.x, (floorY - below - mid.y) / rad), px * (1.0 + 10.0 * deep));
            col = max(col, m * mirror * (1.0 - deep) * (1.0 - deep));
        }
    }
    vec2 margin = min(at, itemSize - at) / (rad * 0.10);
    fragColor = col * smoothstep(0.0, 1.0, min(margin.x, 1.0)) * smoothstep(0.0, 1.0, min(margin.y, 1.0)) * qt_Opacity;
}
