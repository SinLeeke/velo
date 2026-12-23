// Shared by the passes of the «Fluido» scene (FluidScene.qml). Functions only.
// Space: P = uv * (aspect, 1), so one unit is the height of the room; y grows downwards.
// flow texture: velocity xy (heights per second), vorticity z, pressure w (both in cells).
// ink texture:  pigment of the first blend x, of the second y, heat of the hits z, light w.

const float TURN = 6.2831853;

float hash12(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// Gradient noise (-1..1) whose gradients turn with `spin` (in turns): it boils in place and loops
// at every whole turn, so the music's clock can wrap around without a jump.
float grad(vec2 i, vec2 f, float spin) {
    float a = TURN * (hash12(i) + spin);
    return dot(vec2(cos(a), sin(a)), f);
}
float boil(vec2 p, float spin) {
    vec2 i = floor(p), f = p - i;
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return 1.5 * mix(mix(grad(i, f, spin), grad(i + vec2(1, 0), f - vec2(1, 0), spin), u.x),
                     mix(grad(i + vec2(0, 1), f - vec2(0, 1), spin), grad(i + vec2(1, 1), f - vec2(1, 1), spin), u.x), u.y);
}
// Divergence-free push from the same noise.
vec2 swirl(vec2 p, float spin) {
    const float e = 0.08;
    float n = boil(p, spin);
    return vec2(boil(p + vec2(0, e), spin) - n, n - boil(p + vec2(e, 0), spin)) / e;
}

// Distance to the cover's outline (negative under it). cover: centre xy, half size zw.
float rim(vec2 p, vec4 cover, float corner) {
    vec2 q = abs(p - cover.xy) - cover.zw + corner;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - corner;
}
vec2 rimNormal(vec2 p, vec4 cover, float corner) {
    vec2 d = p - cover.xy, q = abs(d) - cover.zw + corner;
    vec2 out_ = vec2(d.x < 0.0 ? -1.0 : 1.0, d.y < 0.0 ? -1.0 : 1.0);
    if (min(q.x, q.y) > 0.0)
        return out_ * q / max(length(q), 1e-6);
    return q.x > q.y ? vec2(out_.x, 0.0) : vec2(0.0, out_.y);
}

// The cover breathes ink out: the speed of a spring under it, gentler the farther it gets.
vec2 spring(vec2 p, vec4 cover, float strength) {
    vec2 d = p - cover.xy;
    float r2 = dot(d, d), core = cover.z * cover.z;
    return strength * d / max(r2, core) * smoothstep(0.0, core, r2);
}

// Cubic B-spline in four bilinear reads: a low-resolution field without its grid.
vec4 smoothRead(sampler2D tex, vec2 uv, vec2 cell) {
    vec2 at = uv / cell - 0.5;
    vec2 i = floor(at), f = at - i;
    vec2 f2 = f * f, f3 = f2 * f;
    vec2 w0 = (1.0 - 3.0 * f + 3.0 * f2 - f3) / 6.0;
    vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
    vec2 w3 = f3 / 6.0;
    vec2 w2 = 1.0 - w0 - w1 - w3;
    vec2 g0 = w0 + w1, g1 = w2 + w3;
    vec2 lo = (i - 0.5 + w1 / g0) * cell, hi = (i + 1.5 + w3 / g1) * cell;
    return g0.y * (g0.x * texture(tex, lo) + g1.x * texture(tex, vec2(hi.x, lo.y)))
         + g1.y * (g0.x * texture(tex, vec2(lo.x, hi.y)) + g1.x * texture(tex, hi));
}

// Catmull-Rom in five bilinear reads: carries the ink without blurring it away.
vec4 sharpRead(sampler2D tex, vec2 uv, vec2 cell) {
    vec2 at = uv / cell;
    vec2 c = floor(at - 0.5) + 0.5, f = at - c;
    vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
    vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
    vec2 w3 = f * f * (-0.5 + 0.5 * f);
    vec2 w12 = w1 + w2;
    vec2 p0 = (c - 1.0) * cell, p12 = (c + w2 / w12) * cell, p3 = (c + 2.0) * cell;
    vec4 sum = texture(tex, p12) * (w12.x * w12.y)
             + texture(tex, vec2(p12.x, p0.y)) * (w12.x * w0.y)
             + texture(tex, vec2(p0.x, p12.y)) * (w0.x * w12.y)
             + texture(tex, vec2(p3.x, p12.y)) * (w3.x * w12.y)
             + texture(tex, vec2(p12.x, p3.y)) * (w12.x * w3.y);
    float w = w12.x * w12.y + w12.x * w0.y + w0.x * w12.y + w3.x * w12.y + w12.x * w3.y;
    return max(sum / w, 0.0);
}

vec3 toLab(vec3 lin) {
    vec3 lms = vec3(dot(lin, vec3(0.4122214708, 0.5363325363, 0.0514459929)),
                    dot(lin, vec3(0.2119034982, 0.6806995451, 0.1073969566)),
                    dot(lin, vec3(0.0883024619, 0.2817188376, 0.6299787005)));
    lms = pow(max(lms, 0.0), vec3(1.0 / 3.0));
    return vec3(dot(lms, vec3(0.2104542553, 0.7936177850, -0.0040720468)),
                dot(lms, vec3(1.9779984951, -2.4285922050, 0.4505937099)),
                dot(lms, vec3(0.0259040371, 0.7827717662, -0.8086757660)));
}
vec3 fromLab(vec3 lab) {
    vec3 lms = vec3(lab.x + dot(lab.yz, vec2(0.3963377774, 0.2158037573)),
                    lab.x - dot(lab.yz, vec2(0.1055613458, 0.0638541728)),
                    lab.x - dot(lab.yz, vec2(0.0894841775, 1.2914855480)));
    lms = lms * lms * lms;
    return vec3(dot(lms, vec3(4.0767416621, -3.3077115913, 0.2309699292)),
                dot(lms, vec3(-1.2684380046, 2.6097574011, -0.3413193965)),
                dot(lms, vec3(-0.0041960863, -0.7034186147, 1.7076147010)));
}
