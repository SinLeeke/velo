#version 440
// The light behind the window: the song's two colours as big soft lamps that drift, melt into one
// another and fall to the ground, breathing with the music's bass (`pulse`). It is added in linear
// light, as light is, so a colour stays pure down to black instead of turning into a murky fill.
// `phase` runs 0..2pi and every motion is a whole number of turns of it: the loop is seamless.
// Drawn into a small half-float layer (1/8 of the window: the low resolution is the blur) that
// shaders/lavafinish.frag scales up and dithers.
// Text keeps >= 4.5:1: the luminance bends softly towards a bound (a ceiling in dark mode, a floor
// in light), `lum` under the page (`page`, uv rect) and `open` where only glass lies over it.
// Compile with scripts/build_shaders.ps1.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;      // 0..2pi, animated on the render thread (UniformAnimator)
    float aspect;     // width / height
    float dark;       // 1 = dark theme, 0 = light
    float lum;        // luminance bound under the page
    float open;       // luminance bound everywhere else
    float amount;     // how much light (0-1)
    float gold;       // 0-1: how much the light is a yellow (see below)
    float pulse;      // the music's bass, smoothed (0-1): the lamps swell and brighten
    vec4 page;        // x, y, w, h of the page in uv; w = 0: `lum` everywhere
    vec4 ground;
    vec4 c0;
    vec4 c1;
};

// The exact sRGB transfer (the same as Theme.g5.relLum and check_contrast.py).
vec3 toLinear(vec3 c) {
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
vec3 toSrgb(vec3 l) {
    return mix(l * 12.92, 1.055 * pow(max(l, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), l));
}
float luma(vec3 l) { return dot(l, vec3(0.2126, 0.7152, 0.0722)); }

// A lamp: a hot heart whose light dies well before the next one, so rich black lies between them.
float lamp(vec2 p, vec2 c, float r) {
    vec2 d = (p - c) / r;
    float k = 1.0 / (1.0 + 0.62 * dot(d, d));
    return k * k * k;
}

void main() {
    float a = aspect;
    vec2 p = vec2(qt_TexCoord0.x * a, qt_TexCoord0.y);
    float t = phase;
    // The air they shine through: two folds bend the lamps into lava, never into circles.
    vec2 w = p + 0.16 * vec2(sin(p.y * 3.1 + 2.0 * t + 0.7), cos(p.x * 2.6 - 3.0 * t));
    w += 0.075 * vec2(sin(w.y * 6.3 - 4.0 * t + 2.0), cos(w.x * 5.4 + 3.0 * t + 1.0));

    // They hang around the page, not on it: above, at the sides, below.
    vec2 p0 = vec2(a * (0.26 + 0.16 * sin(t + 0.4)),       -0.10 + 0.10 * cos(2.0 * t + 1.1));
    vec2 p1 = vec2(a * (0.92 + 0.07 * cos(t + 2.0)),        0.20 + 0.20 * sin(3.0 * t + 0.3));
    vec2 p2 = vec2(a * (0.52 + 0.24 * sin(2.0 * t + 4.0)),  1.12 + 0.08 * cos(t + 0.8));
    vec2 p3 = vec2(a * (-0.02 + 0.06 * cos(3.0 * t + 1.7)), 0.70 + 0.18 * sin(2.0 * t + 2.6));
    vec2 p4 = vec2(a * (1.00 + 0.07 * sin(3.0 * t + 5.1)),  0.92 + 0.12 * cos(2.0 * t + 0.2));
    float grow = 1.0 + 0.22 * pulse;
    float l0 = 1.25 * lamp(w, p0, grow * (0.36 + 0.05 * sin(2.0 * t)));
    float l1 = 1.10 * lamp(w, p1, grow * (0.30 + 0.05 * cos(3.0 * t + 1.0)));
    float l2 = 0.80 * lamp(w, p2, grow * (0.28 + 0.05 * sin(t + 2.0)));
    float l3 = 1.00 * lamp(w, p3, grow * (0.24 + 0.04 * cos(2.0 * t + 0.5)));
    float l4 = 0.85 * lamp(w, p4, grow * (0.26 + 0.04 * sin(3.0 * t + 2.2)));
    // Each lamp leans from one colour to the other as it drifts, so the two are always mixing.
    float m0 = 0.15 + 0.15 * sin(2.0 * t);
    float m2 = 0.50 + 0.35 * sin(3.0 * t + 1.0);
    vec3 A = toLinear(c0.rgb), B = toLinear(c1.rgb);
    vec3 light = l0 * mix(A, B, m0) + l1 * mix(B, A, 0.12) + l2 * mix(A, B, m2) + l3 * mix(B, A, 0.25) + l4 * mix(A, B, 0.20);
    float body = max(luma(A) * 0.5 + luma(B) * 0.5, 0.05);
    // The air falls off faster than the hearts. On paper it spreads instead: ink soaks.
    light *= pow(min(luma(light) / body, 1.6), dark > 0.5 ? 0.70 : 0.40) * amount * (1.0 + 0.45 * pulse);

    // Under the page the light holds back; behind the glass and in the seams it may burn.
    // A dim gold is brown wherever it lies flat: there it stays nearly out, around it burns more.
    float low = lum * mix(1.0, 0.36, gold * dark), high = open * mix(1.0, 1.70, gold * dark);
    float bound = lum;      // no page: a room lit all over (Reproduciendo ahora)
    if (page.z > 0.0) {
        vec2 q = qt_TexCoord0, far = page.xy + page.zw, soft = vec2(0.13 / a, 0.10);
        // The hard promise to the text: all of the page is under `low`.
        vec2 in0 = smoothstep(page.xy - soft, page.xy, q) * (1.0 - smoothstep(far, far + soft, q));
        bound = mix(high, low, in0.x * in0.y);
        if (dark > 0.5) {
            // And before that edge could show, the lamps have already died away: over a wide band
            // around it, and into a bowl of black in the lower half (the page is lit from above).
            vec2 wide = vec2(0.24 / a, 0.20);
            vec2 in1 = smoothstep(page.xy - wide, page.xy + wide, q) * (1.0 - smoothstep(far - wide, far + wide, q));
            vec2 b = (q - vec2(page.x + page.z * 0.5, page.y + page.w * 0.86)) / vec2(page.z * 0.70, page.w * 0.70);
            light *= mix(1.0, mix(0.52, 0.12, gold), in1.x * in1.y) * mix(1.0, 0.35, exp(-1.1 * dot(b, b)));
        }
    }

    vec3 g = toLinear(ground.rgb), col;
    if (dark > 0.5) {
        // Exposure: the hearts sit close to the bound, everything else falls away from it.
        vec3 lit = light * high * 2.3 / body;
        col = g + lit;
        float L = luma(col), G = luma(g);
        float room = max(bound - G, 1e-4);
        float part = 1.0 - exp(-(L - G) / room);
        // A dim yellow is brown to the eye. So a gold light is either lit or out: it drops to black
        // steeply, and what little is left of it there has hardly any colour.
        float to = G + room * mix(part, part * smoothstep(0.0, 0.85, part), gold * 0.75);
        vec3 near = g * (to / max(G, 1e-5));
        col *= to / max(L, 1e-5);
        col = mix(near, col, mix(1.0, smoothstep(high * 0.03, high * 0.36, to), gold * 0.72));
    } else {
        // Paper: the light tints it, as a wash of watercolour would.
        float k = min(1.0, luma(light) / body);
        vec3 tint = light / max(max(light.r, light.g), max(light.b, 1e-4));
        col = g * mix(vec3(1.0), tint, 0.85 * k);
        float L = luma(col), G = luma(g);
        float room = max(G - bound, 1e-4);
        float to = G - room * (1.0 - exp(-(G - L) / room));
        col += (to - L) / max(1.0 - L, 1e-4) * (vec3(1.0) - col);
    }
    fragColor = vec4(toSrgb(clamp(col, 0.0, 1.0)), 1.0) * qt_Opacity;
}
