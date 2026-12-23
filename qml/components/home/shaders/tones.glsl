// The two lights of one picture, taken from its own smallest mips. The liveliest spots win outright
// instead of being averaged: red and blue must give red or blue, never a mauve the picture has not.
// A grey picture gives white light. `x` splits it: left tones, right tones; `lum`: how bright it is.
vec3 toneOf(vec3 c) {
    float top = max(c.r, max(c.g, c.b));
    vec3 hue = c / max(top, 0.02);
    return pow(hue, vec3(1.55));
}
void tonesOf(sampler2D pic, float lod, out vec3 a, out vec3 b, out float lum) {
    vec3 left = vec3(0.0), right = vec3(0.0);
    float wl = 0.0, wr = 0.0;
    lum = 0.0;
    for (int i = 0; i < 3; ++i)
        for (int j = 0; j < 3; ++j) {
            vec2 at = (vec2(float(i), float(j)) + 0.5) / 3.0;
            vec3 c = textureLod(pic, at, lod + 0.7).rgb;
            float top = max(c.r, max(c.g, c.b)), low = min(c.r, min(c.g, c.b));
            float w = 0.10 * top + (top - low);
            w *= w; w *= w;
            float side = 0.12 + 0.76 * at.x;
            left += c * w * (1.0 - side); wl += w * (1.0 - side);
            right += c * w * side; wr += w * side;
            lum += dot(c, vec3(0.299, 0.587, 0.114)) / 9.0;
        }
    a = toneOf(left / max(wl, 1e-7));
    b = toneOf(right / max(wr, 1e-7));
}
float grainAt(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))) - 0.5; }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float smoke(vec2 p) {
    float sum = 0.0, amp = 0.5;
    for (int k = 0; k < 3; ++k) {
        vec2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        sum += amp * mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
        p = p * 2.03 + 17.1; amp *= 0.5;
    }
    return sum;
}
