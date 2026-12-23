// The two lights of one picture, taken from its own smallest mips: vivid spots weigh more, so a dull
// background does not decide; a grey picture gives white light. `x` splits it: left tones, right tones.
vec3 toneOf(vec3 c) {
    float top = max(c.r, max(c.g, c.b));
    vec3 hue = c / max(top, 0.02);
    return pow(hue, vec3(1.55));
}
void tonesOf(sampler2D pic, float lod, out vec3 a, out vec3 b) {
    vec3 left = vec3(0.0), right = vec3(0.0);
    float wl = 0.0, wr = 0.0;
    for (int i = 0; i < 4; ++i)
        for (int j = 0; j < 4; ++j) {
            vec2 at = (vec2(float(i), float(j)) + 0.5) / 4.0;
            vec3 c = textureLod(pic, at, lod).rgb;
            float top = max(c.r, max(c.g, c.b)), low = min(c.r, min(c.g, c.b));
            float w = 0.02 + (top - low) * (top - low) * 6.0 + 0.05 * top;
            float side = smoothstep(0.2, 0.8, at.x);
            left += c * w * (1.0 - side); wl += w * (1.0 - side);
            right += c * w * side; wr += w * side;
        }
    a = toneOf(left / max(wl, 1e-4));
    b = toneOf(right / max(wr, 1e-4));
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
