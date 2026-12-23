// The body of glass as one smooth distance field: the cover's own shape, a little larger, and the
// sixteen shapes of bubbles.js (masses, the necks between them, droplets), melted together: an
// exponential smooth minimum has no seams, order does not matter, and its gradient is the weighted
// mean of the gradients. The same weights mix their colours, so two that join blend like dyes.
layout(location = 0) in vec2 at;            // px
layout(location = 1) in vec4 sparks;        // two small lamps that run along the glass
layout(location = 2) in vec4 strikeAB;      // where the last three beats struck
layout(location = 3) in vec4 strikeC;       // xy; zw: how open the frame of glass is, softness px

struct Glass { float d; vec2 g; vec2 dye; };   // distance (inside < 0), its gradient (outwards), hue and pop

// A shape between two centres with its own radius at each. The distance is rounded at the core
// (`soft`), so the thickest part of the glass is a dome and not a ridge.
void addShape(vec2 p, vec4 seg, vec4 as0, float k, inout vec3 sum, inout vec2 way)
{
    vec2 ab = seg.zw - seg.xy, ap = p - seg.xy;
    float dr = as0.y - as0.x, l2 = dot(ab, ab), room = l2 - dr * dr;
    // The nearest point of a cone, not of the segment: without it a short one breaks in a step.
    float t = room > 1.0 ? (dot(ap, ab) + dr * abs(ap.x * ab.y - ap.y * ab.x) * inversesqrt(room)) / l2 : (dr > 0.0 ? 1.0 : 0.0);
    t = clamp(t, 0.0, 1.0);
    vec2 q = ap - t * ab;
    float r = mix(as0.x, as0.y, t);
    float soft = 0.55 * r;
    float len = sqrt(dot(q, q) + soft * soft);
    float d = len - sqrt(r * r + soft * soft);
    // A thread keeps its own edge: melting is for what has body.
    float w = exp(-clamp(d / k, -30.0, 30.0)) * smoothstep(0.0, 0.35 * k, r);
    sum += w * vec3(1.0, as0.zw);
    way += w * q / max(len, 1e-3);
}
void addFour(vec2 p, mat4 at0, mat4 as0, float k, inout vec3 sum, inout vec2 way)
{
    addShape(p, at0[0], as0[0], k, sum, way);
    addShape(p, at0[1], as0[1], k, sum, way);
    addShape(p, at0[2], as0[2], k, sum, way);
    addShape(p, at0[3], as0[3], k, sum, way);
}

// A wave that runs through jelly: it leaves the spot that was struck and dies out. `n`: how tight.
void addWave(vec2 p, vec2 from, float age, float n, float amp, inout float lift, inout vec2 lean)
{
    if (age >= 1.0)
        return;
    float h = halfSide();
    vec2 v = (p - from) / h;
    float len = sqrt(dot(v, v) + 0.12 / (n * n));          // round at the blow itself: no spike
    float r = len - 0.34 / n;
    float t = age * 0.95;                                  // seconds (Theme.v6.waveLife)
    float die = amp * exp(-4.6 * t) * exp(-0.75 * n * r) * (1.0 - age);
    float a = TAU * 3.6 * t - 2.6 * n * r;
    float on = smoothstep(-0.9, 0.5, a);
    lift += die * on * sin(a);
    lean += die * on * cos(a) * (-2.6 * n / h) * v / len;
}

Glass glassAt(vec2 p)
{
    float h = halfSide(), k = strikeC.w;
    // Slow undulation: glass has no straight sides.
    vec2 f = vec2(2.1, 2.7) / h;
    float a1 = f.x * (p.x + 0.6 * p.y) + TAU * flow, a2 = f.y * (p.y - 0.5 * p.x) - TAU * flow * 1.4;
    float wob = 0.034 * h;
    float lift = wob * (sin(a1) + sin(a2));
    vec2 lean = wob * (cos(a1) * f.x * vec2(1.0, 0.6) + cos(a2) * f.y * vec2(-0.5, 1.0));
    float blow = 0.12 * h * wake;
    addWave(p, strikeAB.xy, waves.x, 1.0, blow, lift, lean);
    addWave(p, strikeAB.zw, waves.y, 1.0, blow, lift, lean);
    addWave(p, strikeC.xy, waves.z, 1.0, blow, lift, lean);
    addWave(p, ring.xy, ring.z, 2.1, ring.w * 0.20 * h, lift, lean);
    // The surface rises to the hand.
    vec2 m = (p - hand.xy) / (0.42 * h);
    float near = hand.z * (0.050 + 0.035 * hand.w) * h * exp(-dot(m, m));
    lift += near;
    lean -= near * 2.0 * m / (0.42 * h);

    vec3 sum = vec3(0.0);
    vec2 way = vec2(0.0);
    addFour(p, atA, asA, k, sum, way);
    addFour(p, atB, asB, k, sum, way);
    addFour(p, atC, asC, k, sum, way);
    addFour(p, atD, asD, k, sum, way);

    // The frame around the cover.
    float r = clamp(corner, 1.0, h);
    vec2 q0 = p - centre(), q = abs(q0) - vec2(h) + r;
    float d = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r - strikeC.z;
    vec2 n = q.x > 0.0 && q.y > 0.0 ? normalize(q) : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
    float w = exp(-clamp(d / k, -30.0, 30.0));
    sum += w * vec3(1.0, 0.5, 0.0);
    way += w * n * sign(q0);

    float all0 = max(sum.x, 1e-20);
    Glass o;
    o.d = -k * log(all0) - lift;
    o.g = way / all0 - lean;
    o.dye = sum.yz / all0;
    return o;
}

// The colour a spot of glass is dyed with: the two that blend, and the one that stands out in its own.
// `q`: in the dark of the text a gold is mud, and there the one that stands out gives way to the others.
vec3 dyeOf(vec2 dye, float q)
{
    dye.y *= 1.0 - 0.85 * q;
    vec3 c = blend(toLinear(colorA.rgb), toLinear(colorB.rgb), smoothstep(0.08, 0.92, dye.x));
    return vivid(blend(c, toLinear(pop.rgb), smoothstep(0.05, 0.85, dye.y)), 1.15);
}

// How much a spot belongs to the text. The wall darkens from far, so no panel is seen; the glass, which
// has edges of its own, only when it is there (`near` 1).
float calm(vec2 p, float near)
{
    vec2 soft = mix(vec2(210.0, 230.0), vec2(70.0, 80.0), near);
    return 1.0 - (1.0 - quiet(p, quietA, soft.x)) * (1.0 - quiet(p, quietB, soft.y)) * (1.0 - quiet(p, quietC, 60.0));
}
