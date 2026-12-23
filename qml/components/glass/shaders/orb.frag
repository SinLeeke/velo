#version 440
// The DJ: a sphere of light. Inside, the song's two colours fold into each other like a fluid under
// glass; round it, its own light. `awake` (it is on) opens it, `voice` makes it speak.
// `phase` runs 0..2pi, whole turns only: seamless. Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float awake;      // 0-1
    float voice;      // 0-1
    float hot;        // 0-1: pointed at
    float dark;
    float side;       // px
    vec4 lightA;
    vec4 lightB;
    vec4 pop;
};
const float R = 0.60;      // of the quad; the rest is its light
void main() {
    vec2 p = qt_TexCoord0 * 2.0 - 1.0;
    float t = phase, a = atan(p.y, p.x), r = length(p), px = 2.0 / side;
    // Its skin is never quite still, and moves when it talks.
    float body = R * (1.0 + (0.012 + 0.045 * voice) * sin(3.0 * a + 4.0 * t) + (0.008 + 0.035 * voice) * sin(5.0 * a - 6.0 * t) + 0.03 * hot);
    float in_ = clamp(0.5 + (body - r) / px, 0.0, 1.0);
    vec2 q = p / body;
    float z = sqrt(max(0.0, 1.0 - dot(q, q)));
    vec2 w = q / (0.55 + 0.45 * z);
    w += 0.42 * vec2(sin(w.y * 2.6 + 2.0 * t), cos(w.x * 2.3 - 3.0 * t));
    w += 0.22 * vec2(sin(w.y * 5.1 - 4.0 * t + 1.0), cos(w.x * 4.7 + 3.0 * t));
    float f = 0.5 + 0.5 * sin(w.x * 2.2 + 1.4 * sin(w.y * 1.8 + t));
    float g = 0.5 + 0.5 * sin(w.y * 3.0 - 2.0 * t + 2.0 * f);
    vec3 c = mix(lightA.rgb, lightB.rgb, smoothstep(0.15, 0.85, f));
    c = mix(c, pop.rgb, smoothstep(0.80, 1.0, g) * (0.35 + 0.45 * awake));
    float lum = mix(0.50, 0.88, awake) + 0.25 * voice + 0.12 * hot;
    c *= lum * (0.42 + 0.58 * smoothstep(0.0, 0.9, g * 0.55 + z * 0.65));
    // Glass over it: the edge gathers light, a lamp shines on its shoulder.
    float rim = pow(1.0 - z, 2.6);
    c += rim * mix(lightA.rgb, vec3(1.0), 0.45) * (0.42 + 0.30 * smoothstep(0.4, -0.8, q.y));
    c += 0.75 * exp(-dot(q - vec2(-0.34, -0.46), q - vec2(-0.34, -0.46)) * 26.0);
    float glow = exp(-max(r - body, 0.0) * mix(8.5, 6.0, awake)) * (0.34 + 0.24 * awake + 0.30 * voice + 0.10 * hot);
    glow *= smoothstep(1.0, 0.70, r);
    vec4 halo = vec4(mix(lightA.rgb, lightB.rgb, 0.5 + 0.5 * p.y) * glow, glow * mix(0.9, 0.0, dark));
    fragColor = mix(halo, vec4(c, 1.0), in_) * qt_Opacity;
}
