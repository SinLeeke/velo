#version 440
// One mood of the DJ, drawn as the way its music moves: three ribbons of light over the theme's
// two blending colours. The same drawing makes them all; only the numbers of each mood change.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;        // advances while the tile is awake
    float lift;         // 0 at rest, 1 hovered or playing: brighter, wider swing
    float freq;         // waves across the tile
    float amp;          // swing, share of the height
    float sharp;        // 0 = sine, 1 = spikes
    float bounce;       // 0 = wave, 1 = a ball that bounces
    float tilt;         // the ribbons fall towards the right
    float spread;       // phase between ribbons
    float gap;          // height between ribbons
    float soft;         // width of the light
    float radius;
    float live;         // 1 = this mood is playing: the first ribbon takes the accent
    vec2 size;
    vec4 colorA;
    vec4 colorB;
    vec4 light;
    vec4 accent;
};

float shape(float x) {
    float s = sin(x);
    float spike = sign(s) * pow(abs(s), 3.0) * (0.75 + 0.25 * sin(x * 0.5 + 1.3));
    float ball = 1.0 - 2.0 * abs(sin(x * 0.5));
    return mix(mix(s, spike, sharp), ball, bounce);
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec2 px = uv * size;
    vec3 base = mix(colorA.rgb, colorB.rgb, smoothstep(0.0, 1.0, uv.x * 0.75 + uv.y * 0.35));
    vec3 c = base;
    float swing = amp * (0.8 + 0.35 * lift);
    for (int i = 0; i < 3; ++i) {
        float f = float(i);
        float x = uv.x * freq * 6.2832 * (1.0 + 0.07 * f) - phase * (1.0 - 0.18 * f) + f * spread;
        float ends = smoothstep(0.0, 0.22, uv.x) * smoothstep(0.0, 0.22, 1.0 - uv.x);
        float y = 0.36 + (f - 1.0) * gap + tilt * (uv.x - 0.5) + swing * ends * shape(x) * (1.0 - 0.25 * f);
        // Distance in pixels, corrected by the slope so steep parts do not get fat.
        float d = abs(px.y - y * size.y);
        float slope = max(1.0, abs(dFdx(y * size.y)) / max(abs(dFdx(px.x)), 1e-4));
        d /= sqrt(1.0 + slope * slope) * 0.7071;
        float core = 1.0 - smoothstep(0.35, 1.35, d);
        float halo = exp(-d * d / (soft * soft)) * 0.42;
        float power = (0.55 + 0.45 * lift) * (1.0 - 0.27 * f);
        vec3 ink = mix(light.rgb, accent.rgb, live * step(f, 0.5));
        c = mix(c, ink, clamp((core * 0.95 + halo) * power, 0.0, 1.0));
    }
    // The label's ground: the light fades out before the text.
    c = mix(c, base, smoothstep(0.52, 0.70, uv.y));
    vec2 q = abs((uv - 0.5) * size) - size * 0.5 + radius;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float a = clamp(0.5 - edge, 0.0, 1.0);
    c += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;
    fragColor = vec4(c, 1.0) * a * qt_Opacity;
}
