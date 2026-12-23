#version 440
// A record out of its sleeve, seen from the front: black lacquer whose grooves turn the room's two
// lights into fans that stay put while the disc turns under them; its label is the cover.
// (From arena C's traced sleeve, flat: one quad, the disc fills it.)
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float spin;       // radians
    float pulse;      // the music's bass
    float hasArt;
    float side;       // px
    vec4 lightA;
    vec4 lightB;
};
layout(binding = 1) uniform sampler2D source;
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float ripple(float x) { float i = floor(x), f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void main() {
    vec2 q = qt_TexCoord0 * 2.0 - 1.0;
    float u = length(q), px = 2.0 / side, ang = atan(q.y, q.x);
    float disc = clamp(0.5 + (1.0 - px - u) / px, 0.0, 1.0);
    float press = 0.80 + 0.20 * sin(ang * 3.0 - spin * 3.0 + u * 5.0) + 0.10 * sin(ang * 7.0 - spin * 7.0);
    float grain = mix(0.5, ripple(u * side * 0.36), 0.8);
    float gap = smoothstep(0.012, 0.0, abs(u - 0.545)) + smoothstep(0.010, 0.0, abs(u - 0.70)) + smoothstep(0.010, 0.0, abs(u - 0.845));
    float f1 = pow(abs(cos(ang + 0.92)), 14.0), f2 = pow(abs(cos(ang - 0.62)), 9.0), f3 = pow(abs(cos(ang + 0.92)), 90.0);
    float groove = (0.55 + 0.45 * grain) * (1.0 - 0.65 * gap) * press;
    vec3 c = vec3(0.012) + 0.035 * lightA.rgb;
    c += (lightA.rgb * f1 * 0.72 + lightB.rgb * f2 * 0.50 + vec3(f3 * 0.40)) * groove * (0.75 + 0.45 * pulse);
    c += (0.18 + 0.25 * pulse) * lightB.rgb * smoothstep(0.955, 0.985, u);
    const float L = 0.365;
    float cs = cos(spin), sn = sin(spin);
    vec2 g = mat2(cs, -sn, sn, cs) * q / L * 0.5 + 0.5;
    vec3 lab = mix(mix(lightA.rgb, lightB.rgb, g.y) * 0.7, textureLod(source, clamp(g, 0.0, 1.0), 1.0).rgb, hasArt) * 0.88 + 0.05 * f1;
    c = mix(c, lab, clamp(0.5 + (L - u) / px, 0.0, 1.0));
    c *= 1.0 - 0.55 * smoothstep(1.6 * px, 0.0, abs(u - L));
    c = mix(vec3(0.02), c, clamp(0.5 + (u - 0.030) / px, 0.0, 1.0));
    fragColor = vec4(c, 1.0) * disc * qt_Opacity;
}
