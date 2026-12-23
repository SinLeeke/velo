#version 440
// Up to five drops of liquid glass that touch and melt into one body: circles joined by a smooth
// minimum. `d0`-`d4` are x, y, radius (px) and 1 = there is one. The faces go on top.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float join;       // px: how far the necks reach
    float dark;
    vec2 itemSize;
    vec4 d0;
    vec4 d1;
    vec4 d2;
    vec4 d3;
    vec4 d4;
    vec4 lightA;
    vec4 lightB;
};
float smin(float a, float b) { float h = max(join - abs(a - b), 0.0) / join; return min(a, b) - h * h * h * join / 6.0; }
float one(vec2 p, vec4 d) { return mix(1e4, length(p - d.xy) - d.z, step(0.5, d.w)); }
float field(vec2 p) { return smin(smin(smin(smin(one(p, d0), one(p, d1)), one(p, d2)), one(p, d3)), one(p, d4)); }
void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    float d = field(p);
    vec2 n = vec2(field(p + vec2(1.0, 0.0)) - d, field(p + vec2(0.0, 1.0)) - d);
    n /= max(length(n), 1e-3);
    float in_ = clamp(0.5 - d, 0.0, 1.0);
    float s = field(p - vec2(0.0, join * 0.55));
    vec4 col = vec4(0.0, 0.0, 0.0, (1.0 - smoothstep(-join * 0.4, join * 1.4, s)) * mix(0.16, 0.50, dark));
    vec3 song = mix(lightA.rgb, lightB.rgb, smoothstep(0.0, 1.0, qt_TexCoord0.x * 0.4 + qt_TexCoord0.y * 0.6));
    // A lens: clear in the middle, the light gathers at its rim, most where it faces the lamp.
    float deep = clamp(-d / (join * 0.9), 0.0, 1.0), rim = pow(1.0 - deep, 2.2);
    float faces = 0.5 - 0.5 * dot(n, normalize(vec2(0.35, 1.0)));
    vec3 glass = song * (0.20 + 0.62 * rim * (0.35 + 0.65 * (1.0 - faces)));
    glass += vec3(1.0) * smoothstep(1.6, 0.4, abs(d + 1.0)) * (0.08 + 0.55 * faces * faces);
    float a = mix(0.62, 0.42, dark) + 0.40 * rim;
    vec4 body = vec4(glass, min(1.0, a));
    fragColor = mix(col, body + col * (1.0 - body.a), in_) * qt_Opacity;
}
