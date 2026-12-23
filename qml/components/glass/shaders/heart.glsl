// A blown heart seen from the front (Taubin's surface, solved for its cube root so that it stays
// smooth across its waist): x right, y up, about -1.2..1.2.
float cube3(float v) { return pow(max(v, 1e-6), 1.0 / 3.0); }
// Its outline: < 0 inside, in the same units.
float heartEdge(vec2 p) {
    float x = max(abs(p.x), 0.012), r = cube3(x * x);
    vec2 g = vec2(2.0 * x - 0.6667 * p.y * r / x, 2.0 * p.y - r);
    return (x * x + p.y * p.y - 1.0 - r * p.y) / max(length(g), 0.6);
}
// The normal of its face at p (inside): where the ray meets the surface.
vec3 heartNormal(vec2 p) {
    float a = dot(p, p) - 1.0, x2 = p.x * p.x, lo = 0.0, hi = 0.9;
    for (int i = 0; i < 12; ++i) {
        float w = 0.5 * (lo + hi);
        if (a + 2.25 * w - p.y * cube3(x2 + 0.1125 * w) < 0.0) lo = w; else hi = w;
    }
    float w = 0.5 * (lo + hi), z = sqrt(w), s = cube3(x2 + 0.1125 * w), t = p.y / (3.0 * s * s);
    return normalize(vec3(2.0 * p.x * (1.0 - t), 2.0 * p.y - s, z * (4.5 - 0.225 * t) + 1e-3));
}
