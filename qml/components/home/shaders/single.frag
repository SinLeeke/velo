#version 440
// A station of the dial: a small record pressed in its cover's own colours, the cover for a label.
// Tuned (`near`), its lacquer lets the light through and it glows. The quad is 1.7 discs wide.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float near;       // 0-1
    float hot;
    float spin;
    float beat;
    float onAir;
    float hasArt;
    float side;       // px of the quad on screen
    float dense;      // log2 of the picture's side
    float dark;
    vec4 toneA;
    vec4 toneB;
    vec4 pop;
};
layout(binding = 1) uniform sampler2D source;
const float R = 1.0 / 1.7;
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
vec3 tone(vec2 uv, vec3 plain) {
    vec3 c = textureLod(source, uv, max(dense - 1.3, 0.0)).rgb;
    c = max(mix(vec3(luma(c)), c, 1.6), 0.0);
    return mix(plain, c / max(max(c.r, max(c.g, c.b)), 0.22) * 0.88, hasArt);
}
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float ripple(float x) { float i = floor(x), f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void main() {
    vec2 p = qt_TexCoord0 * 2.0 - 1.0, q = p / R;
    float t = length(q), px = 2.0 / (side * R), ang = atan(q.y, q.x);
    float in_ = clamp(0.5 + (1.0 - t) / px, 0.0, 1.0);
    vec3 A = tone(vec2(0.32, 0.30), toneA.rgb), B = tone(vec2(0.68, 0.72), toneB.rgb);
    // Round it: its light when it is tuned, its shadow always.
    float room = smoothstep(1.68, 1.25, t);
    float glow = exp(-max(t - 1.0, 0.0) * 5.0) * near * (0.50 + 0.30 * beat) * room;
    float shade = (1.0 - smoothstep(0.80, 1.45, length(q - vec2(0.0, 0.10)))) * mix(0.28, 0.60, dark);
    vec4 col = vec4(mix(A, B, 0.5 + 0.5 * q.y) * glow, glow * mix(0.8, 0.0, dark));
    col = col + vec4(0.0, 0.0, 0.0, shade) * (1.0 - col.a);
    if (in_ > 0.0) {
        const float L = 0.70;
        float press = 0.85 + 0.15 * sin(ang * 3.0 - spin * 3.0 + t * 5.0);
        float grain = mix(0.5, ripple(t * 0.8 / px), 0.7);
        float f1 = pow(abs(cos(ang + 0.95)), 8.0), f2 = pow(abs(cos(ang - 0.62)), 7.0), f3 = pow(abs(cos(ang + 0.95)), 60.0);
        vec3 wax = mix(A, B, smoothstep(-0.8, 0.8, q.x * 0.5 + q.y));
        vec3 c = wax * (0.10 + 0.34 * near) + vec3(0.012);
        c += (A * f1 * 0.70 + B * f2 * 0.5 + vec3(f3 * 0.45)) * (0.45 + 0.55 * grain) * press * (0.55 + 0.45 * near);
        c += (0.30 + 0.35 * near) * mix(wax, vec3(1.0), 0.35) * smoothstep(1.0 - 3.2 * px, 1.0 - 1.2 * px, t) * smoothstep(1.0, -0.6, q.y);
        float cs = cos(spin), sn = sin(spin);
        vec2 g = clamp(mat2(cs, -sn, sn, cs) * q / L * 0.5 + 0.5, 0.0, 1.0);
        vec3 lab = mix(mix(toneA.rgb, toneB.rgb, g.y) * 0.8, texture(source, g).rgb, hasArt);
        lab *= mix(0.72, 1.0, max(near, hot));
        c = mix(c, lab, clamp(0.5 + (L - t) / px, 0.0, 1.0));
        c *= 1.0 - 0.45 * smoothstep(2.0 * px, 0.0, abs(t - L));
        c = mix(vec3(0.012), c, clamp(0.5 + (t - 0.040) / px, 0.0, 1.0));
        // The one on the air wears a thread of the colour that stands out.
        float ring = 1.0 - smoothstep(0.6 * px, 1.8 * px, abs(t - 0.80));
        c = mix(c, pop.rgb, ring * onAir * 0.95);
        // Its glass: light on the shoulder.
        c += 0.10 * smoothstep(0.75, 0.0, length(q - vec2(-0.30, -0.52)));
        col = vec4(c, 1.0) * in_ + col * (1.0 - in_);
    }
    fragColor = col * qt_Opacity;
}
