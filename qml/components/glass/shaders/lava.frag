#version 440
// G5a-4: the window's lava lamp. Five soft blobs drift slowly over the ground and melt into one
// another (gaussian metaballs: no edge anywhere), coloured with up to four tones of the cover
// that plays, breathing with the music's bass (`pulse`). `phase` runs 0..2pi and every motion is a whole number of turns of it, so the loop
// is seamless. Drawn into a small layer (1/8 of the window) and scaled up with filtering: the
// low resolution is the blur. Luminance is clamped to a bound (`lum`) so the text over it keeps >= 4.5:1.
// Compile with scripts/build_shaders.ps1.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;      // 0..2pi, animated on the render thread (UniformAnimator)
    float aspect;     // width / height
    float dark;       // 1 = dark theme: luminance at most `lum`; 0 = light: at least `lum`
    float lum;        // the ambient luminance bound
    float amount;     // how much of the blobs shows over the ground (0-1)
    float pulse;      // the music's bass, smoothed (0-1): blobs swell, lift and push apart
    vec4 ground;
    vec4 c0;
    vec4 c1;
    vec4 c2;
    vec4 c3;
};

float blob(vec2 p, vec2 c, float r) {
    vec2 d = p - c;
    return exp(-dot(d, d) / (r * r));
}

// The exact sRGB transfer (the same as Theme.g5.relLum and check_contrast.py).
vec3 toLinear(vec3 c) {
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
vec3 toSrgb(vec3 l) {
    return mix(l * 12.92, 1.055 * pow(l, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), l));
}

void main() {
    vec2 p = vec2(qt_TexCoord0.x * aspect, qt_TexCoord0.y);
    float t = phase;
    float a = aspect;
    // Centres wander on Lissajous paths (whole-number frequencies of `phase`).
    vec2 p0 = vec2(a * (0.22 + 0.16 * sin(t + 0.4)),       0.30 + 0.20 * cos(2.0 * t + 1.1));
    vec2 p1 = vec2(a * (0.78 + 0.14 * cos(t + 2.0)),       0.28 + 0.18 * sin(t * 3.0 + 0.3));
    vec2 p2 = vec2(a * (0.50 + 0.26 * sin(2.0 * t + 4.0)), 0.78 + 0.16 * cos(t + 0.8));
    vec2 p3 = vec2(a * (0.15 + 0.12 * cos(3.0 * t + 1.7)), 0.82 + 0.12 * sin(2.0 * t + 2.6));
    vec2 p4 = vec2(a * (0.86 + 0.10 * sin(3.0 * t + 5.1)), 0.80 + 0.14 * cos(2.0 * t + 0.2));
    // The bass pushes every blob out from the middle a little.
    vec2 mid = vec2(0.5 * a, 0.5);
    float push = 0.05 * pulse;
    p0 += push * normalize(p0 - mid + 1e-3);
    p1 += push * normalize(p1 - mid + 1e-3);
    p2 += push * normalize(p2 - mid + 1e-3);
    p3 += push * normalize(p3 - mid + 1e-3);
    p4 += push * normalize(p4 - mid + 1e-3);
    // Radii breathe a little, so the blobs swell into each other and part again; the bass swells them.
    float grow = 1.0 + 0.30 * pulse;
    float w0 = blob(p, p0, grow * (0.42 + 0.06 * sin(2.0 * t)));
    float w1 = blob(p, p1, grow * (0.38 + 0.06 * cos(3.0 * t + 1.0)));
    float w2 = blob(p, p2, grow * (0.46 + 0.05 * sin(t + 2.0)));
    float w3 = blob(p, p3, grow * (0.30 + 0.05 * cos(2.0 * t + 0.5)));
    float w4 = blob(p, p4, grow * (0.32 + 0.05 * sin(3.0 * t + 2.2)));
    float field = w0 + w1 + w2 + w3 + w4;
    vec3 tone = (w0 * c0.rgb + w1 * c1.rgb + w2 * c2.rgb + w3 * c3.rgb + w4 * c0.rgb) / max(field, 1e-4);
    vec3 col = mix(ground.rgb, tone, min(1.0, amount * (1.0 + 0.35 * pulse)) * smoothstep(0.05, 0.9, field));

    // Keep the theme's luminance bound (in linear light, so the clamp is exact).
    vec3 lin = toLinear(clamp(col, 0.0, 1.0));
    float L = dot(lin, vec3(0.2126, 0.7152, 0.0722));
    if (dark > 0.5 && L > lum)
        lin *= lum / L;
    else if (dark < 0.5 && L < lum)
        lin += (lum - L) / max(1.0 - L, 1e-4) * (vec3(1.0) - lin);
    fragColor = vec4(toSrgb(lin), 1.0) * qt_Opacity;
}
