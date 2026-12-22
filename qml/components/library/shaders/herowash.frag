#version 440
// Wash behind a page header: the cover reduced to two texels, so its own colours melt into each
// other across the panel, fading to nothing towards the songs. Without a cover, the theme's blend.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float strength;
    float art;          // 1 = sample the cover, 0 = the theme's blend
    float radius;
    float hold;         // share of the height at full strength
    float sides;        // share of the width that fades in at each side (0 = a panel with edges)
    vec2 size;
    vec4 colorA;
    vec4 colorB;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 uv = qt_TexCoord0;
    float t = smoothstep(0.0, 1.0, uv.x + (uv.y - 0.5) * 0.25);
    vec3 blend = mix(colorA.rgb, colorB.rgb, t);
    vec3 cover = mix(texture(source, vec2(0.25, 0.5)).rgb, texture(source, vec2(0.75, 0.5)).rgb, t);
    float grey = dot(cover, vec3(0.299, 0.587, 0.114));
    cover = clamp(mix(vec3(grey), cover, 1.45), 0.0, 1.0);   // averaging a cover greys it; give the hue back
    vec3 c = mix(blend, cover, art);
    vec2 q = abs((uv - 0.5) * size) - size * 0.5 + radius;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float a = strength * clamp(0.5 - edge, 0.0, 1.0) * (1.0 - smoothstep(hold, 1.0, uv.y));
    if (sides > 0.0) a *= smoothstep(0.0, sides, uv.x) * smoothstep(0.0, sides, 1.0 - uv.x);
    // Dither: a wide, faint gradient bands on 8-bit screens.
    a += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0 * step(0.004, a);
    fragColor = vec4(c, 1.0) * a * qt_Opacity;
}
