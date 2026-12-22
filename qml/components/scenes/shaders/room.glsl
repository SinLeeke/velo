// Shared by the scenes of Now Playing. Functions only: each shader declares its own uniforms.

// The exact sRGB transfer (the same as Theme.g5.relLum and scripts/check_contrast.py).
vec3 toLinear(vec3 c) {
    return mix(c / 12.92, pow((max(c, 0.0) + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
vec3 toSrgb(vec3 l) {
    return mix(l * 12.92, 1.055 * pow(max(l, 0.0), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), l));
}
float lumOf(vec3 lin) { return dot(lin, vec3(0.2126, 0.7152, 0.0722)); }

float roundBox(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// 1 inside a quiet zone (x, y, w, h in px), 0 past `soft` px around it.
float quiet(vec2 px, vec4 zone, float soft) {
    if (zone.z <= 0.0 || zone.w <= 0.0)
        return 0.0;
    float d = roundBox(px - zone.xy - 0.5 * zone.zw, 0.5 * zone.zw, min(24.0, 0.5 * min(zone.z, zone.w)));
    return 1.0 - smoothstep(0.0, soft, d);
}

// Linear light, held to the luminance the text needs where `q` is 1: at most `lum` in the dark
// theme, at least `lum` in the light one. Hue and chroma stay; outside the zones nothing changes.
vec3 settle(vec3 lin, float q, float lum, float dark) {
    float L = max(lumOf(lin), 1e-5);
    vec3 held = lin;
    if (dark > 0.5 && L > lum)
        held = lin * (lum / L);
    else if (dark < 0.5 && L < lum)
        held = lin + (lum - L) / max(1.0 - L, 1e-4) * (vec3(1.0) - lin);
    return mix(lin, held, q);
}
