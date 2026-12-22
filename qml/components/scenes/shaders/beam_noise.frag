#version 440
// Tileable noise for the projector's haze, floor and dust. Drawn once.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
};

vec2 hash(vec2 p, float seed) {
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973) + seed * 0.137);
    q += dot(q, q.yzx + 33.33);
    return fract((q.xx + q.yz) * q.zy);
}
float gradientNoise(vec2 p, float period, float seed) {
    vec2 i = floor(p), f = p - i;
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec4 v;
    for (int k = 0; k < 4; ++k) {
        vec2 o = vec2(k & 1, k >> 1);
        float a = 6.2831853 * hash(mod(i + o, period), seed).x;
        v[k] = dot(vec2(cos(a), sin(a)), f - o);
    }
    return mix(mix(v.x, v.y, u.x), mix(v.z, v.w, u.x), u.y);
}
float fbm(vec2 uv, float period, float seed, float keep) {
    float sum = 0.0, gain = 0.5;
    for (int i = 0; i < 6; ++i) {
        sum += gain * gradientNoise(uv * period, period, seed + float(i));
        period *= 2.0;
        gain *= keep;
    }
    return clamp(0.5 + sum * 0.95, 0.0, 1.0);
}
void main() {
    vec2 uv = qt_TexCoord0;
    fragColor = vec4(fbm(uv, 4.0, 1.0, 0.5), fbm(uv, 4.0, 11.0, 0.5),
                     fbm(uv, 8.0, 23.0, 0.62), hash(gl_FragCoord.xy, 5.0).x);
}
