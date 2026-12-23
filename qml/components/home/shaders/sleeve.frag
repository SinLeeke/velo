#version 440
// A sleeve standing behind others in the crate: only its upper part, the light on its edge and the
// shade it throws on the next. The same face as glass/shaders/record.frag, at a fraction of its cost.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float shade;
    float gloss;
    float hasArt;
    float dark;
    vec2 itemSize;
    vec2 glossAt;
    vec4 art;
    vec4 colorA;
    vec4 colorB;
};
layout(binding = 1) uniform sampler2D source;
float roundBox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
void main() {
    vec2 px = qt_TexCoord0 * itemSize, h = art.zw * 0.5, p = px - art.xy - h;
    float d = roundBox(p, h, radius), cover = clamp(0.5 - d, 0.0, 1.0);
    vec4 col = vec4(0.0);
    if (cover < 1.0) {
        float ds = roundBox(p - vec2(0.0, art.w * 0.055), h - art.w * 0.02, radius);
        float s = 1.0 - smoothstep(-art.w * 0.04, art.w * 0.13, ds);
        vec2 m = min(px, itemSize - px) / art.xy;
        col = vec4(0.0, 0.0, 0.0, s * s * smoothstep(0.0, 1.0, min(m.x, 1.0)) * mix(0.26, 0.66, dark));
    }
    if (cover > 0.0) {
        vec2 uv = p / art.zw + 0.5;
        vec3 plain = mix(colorA.rgb, colorB.rgb, smoothstep(0.0, 1.0, uv.x * 0.35 + uv.y * 0.65));
        vec3 face = mix(plain, texture(source, clamp(uv, vec2(0.002), vec2(0.998))).rgb, hasArt);
        face *= 1.0 - shade * mix(0.72, 0.92, uv.y);
        vec2 g = (uv - glossAt) * vec2(1.0, 0.8);
        face += gloss * 0.20 * exp(-dot(g, g) * 5.0);
        float line = 1.0 - smoothstep(0.4, 1.3, abs(d + 0.8)), upper = clamp((-p.y / h.y - 0.55) * 2.2, 0.0, 1.0);
        face = mix(face, vec3(1.0), line * (0.05 + 0.30 * upper) * (1.0 - 0.8 * shade));
        col = vec4(face, 1.0) * cover + col * (1.0 - cover);
    }
    fragColor = col * qt_Opacity;
}
