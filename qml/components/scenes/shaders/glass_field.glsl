// The body of glass as one smooth distance field: the cover's own shape, a little larger, and four
// drops, melted together (an exponential smooth minimum: no seams, order does not matter, and its
// gradient is the weighted mean of the gradients).
layout(location = 0) in vec2 at;            // px
layout(location = 1) in vec4 drop0;         // head xy, tail xy
layout(location = 2) in vec4 drop1;
layout(location = 3) in vec4 drop2;
layout(location = 4) in vec4 drop3;
layout(location = 5) in vec4 headR;
layout(location = 6) in vec4 tailR;
layout(location = 7) in vec4 sparks;        // two small lamps that run along the glass
layout(location = 8) in vec4 strikeAB;      // where the last three beats struck
layout(location = 9) in vec4 strikeC;       // xy; zw: how open the frame of glass is, softness px

struct Glass { float d; vec2 g; };          // distance (inside < 0) and its gradient (outwards)

// A drop between two centres with its own radius at each. The distance is rounded at the core
// (`soft`), so the thickest part of the glass is a dome and not a ridge.
void addDrop(vec2 p, vec4 seg, float ra, float rb, float k, inout float sum, inout vec2 way)
{
    vec2 ab = seg.zw - seg.xy, ap = p - seg.xy;
    float dr = rb - ra, l2 = dot(ab, ab), room = l2 - dr * dr;
    // The nearest point of a cone, not of the segment: without it a short drop breaks in a step.
    float t = room > 1.0 ? (dot(ap, ab) + dr * abs(ap.x * ab.y - ap.y * ab.x) * inversesqrt(room)) / l2 : (dr > 0.0 ? 1.0 : 0.0);
    t = clamp(t, 0.0, 1.0);
    vec2 q = ap - t * ab;
    float r = mix(ra, rb, t);
    float soft = 0.55 * r;
    float len = sqrt(dot(q, q) + soft * soft);
    float d = len - sqrt(r * r + soft * soft);
    float w = exp(-clamp(d / k, -30.0, 30.0));
    sum += w;
    way += w * q / len;
}

// One beat, as a wave that runs through jelly: it leaves the spot that was struck and dies out.
void addWave(vec2 p, vec2 from, float age, inout float lift, inout vec2 lean)
{
    float h = halfSide();
    vec2 v = (p - from) / h;
    float len = sqrt(dot(v, v) + 0.12);                    // round at the blow itself: no spike
    float r = len - 0.34;
    float t = age * 0.95;                                  // seconds (Theme.v6.waveLife)
    float die = exp(-4.6 * t) * exp(-0.75 * r) * (1.0 - age);
    float a = TAU * 3.6 * t - 2.6 * r;
    float on = smoothstep(-0.9, 0.5, a);
    lift += die * on * sin(a);
    lean += die * on * cos(a) * (-2.6 / h) * v / len;
}

Glass glassAt(vec2 p)
{
    float h = halfSide(), k = strikeC.w;
    // Slow undulation: glass has no straight sides.
    vec2 f = vec2(2.1, 2.7) / h;
    float a1 = f.x * (p.x + 0.6 * p.y) + TAU * flow, a2 = f.y * (p.y - 0.5 * p.x) - TAU * flow * 1.4;
    float wob = 0.045 * h;
    float lift = wob * (sin(a1) + sin(a2));
    vec2 lean = wob * (cos(a1) * f.x * vec2(1.0, 0.6) + cos(a2) * f.y * vec2(-0.5, 1.0));
    float beatLift = 0.0;
    vec2 beatLean = vec2(0.0);
    addWave(p, strikeAB.xy, waves.x, beatLift, beatLean);
    addWave(p, strikeAB.zw, waves.y, beatLift, beatLean);
    addWave(p, strikeC.xy, waves.z, beatLift, beatLean);
    float push = 0.13 * h * wake;

    // The drops, in a space that bends slowly: long ones curve like something poured.
    float bend = 0.17 * h, bf = 1.45 / h;
    vec2 b1 = bf * p.yx + TAU * flow * vec2(1.3, -1.0) + vec2(0.0, 1.9);
    vec2 pw = p + bend * sin(b1), jac = bend * bf * cos(b1);
    float sum = 0.0;
    vec2 way = vec2(0.0);
    addDrop(pw, drop0, headR.x, tailR.x, k, sum, way);
    addDrop(pw, drop1, headR.y, tailR.y, k, sum, way);
    addDrop(pw, drop2, headR.z, tailR.z, k, sum, way);
    addDrop(pw, drop3, headR.w, tailR.w, k, sum, way);
    way = vec2(way.x + way.y * jac.y, way.y + way.x * jac.x);

    // The frame around the cover.
    float r = clamp(corner, 1.0, h);
    vec2 q0 = p - centre(), q = abs(q0) - vec2(h) + r;
    float d = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r - strikeC.z;
    vec2 n = q.x > 0.0 && q.y > 0.0 ? normalize(q) : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
    float w = exp(-clamp(d / k, -30.0, 30.0));
    sum += w;
    way += w * n * sign(q0);

    Glass o;
    o.d = -k * log(max(sum, 1e-20)) - lift - push * beatLift;
    o.g = way / max(sum, 1e-20) - lean - push * beatLean;
    return o;
}
