#version 440
#extension GL_GOOGLE_include_directive : require

// One quad per fragment. The mesh is a ribbon two vertices wide (GridMesh 1 x n): rows 2j and
// 2j + 1 are fragment j, and the strip between two fragments is culled or thrown away.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;

layout(location = 0) out vec3 at;       // px from the fragment's centre; z: strip marker
layout(location = 1) out vec4 cell;     // cell id, its seat
layout(location = 2) out vec4 turnBack; // screen px -> cells (inverse 2x2)
layout(location = 3) out vec4 shade;    // light, glint, looseness, blur px
layout(location = 4) out vec4 extra;    // shadow offset px, pop, alpha

#include "matter.glsl"

vec2 swirl(vec2 p, float t)
{
    vec2 q = p;
    float a = 0.50, f = 1.7;
    for (int i = 0; i < 4; ++i) {
        q += a * sin(f * q.yx + vec2(t, -t) + float(i) * vec2(1.7, 2.9));
        a *= 0.60;
        f *= 1.8;
    }
    return q - p;
}

// Below there is a title: the same flight in less height, so the lower rim is as alive as the rest.
vec2 settle(vec2 p)
{
    p.y = p.y > 1.0 ? 1.0 + (p.y - 1.0) * below / reach * 1.15 : p.y;
    return p;
}

// What is left of a fragment out there: it fades with distance, and sooner near the title.
// `pad` is its own half size: what has to stay clear of the text is its edge, not its centre.
float fading(vec2 p, float pad)
{
    float out0 = outline(p) * artHalf + pad;
    return (1.0 - smoothstep(reach * 0.65, reach * 1.18, out0))
         * (1.0 - smoothstep(0.40, 1.0, ((p.y - 1.0) * artHalf + pad) / below));
}

// Away from the inside of the blow; a few fragments go far, most stay close.
vec2 thrown(vec2 h, vec2 n, vec3 more, float force, float spot)
{
    vec2 way = normalize(h - strike(spot) * 0.70 + n * 0.30 + (more.yz - 0.5) * 0.40);
    return way * force * (reach / artHalf) * (0.12 + 0.95 * more.x * more.x * more.x) * (0.7 + 0.5 * pulse.y);
}

// Where a fragment is (xy in halves of the art, z towards the viewer).
vec3 place(vec2 h, vec3 rnd, vec3 more, Flight f, float ago)
{
    vec2 n = outward(h);
    vec2 t = vec2(-n.y, n.x);
    float far = reach / artHalf;
    float s = f.phase;
    float go = sin(PI * s);
    go *= go * f.gate;
    // Amplitude belongs to the place, not to the fragment: the flock keeps its shape and folds
    // like cloth; only a little of it is each one's own.
    float own = mix(noise(h * 2.6 + 47.0), more.x * more.x, 0.40);
    vec2 d = n * go * far * (0.10 + 0.95 * own) * (0.60 + 0.40 * pulse.z);
    d += t * go * sin(TAU * s) * far * (0.22 + 0.70 * tones.y) * (0.6 + 0.8 * own);
    d += swirl(h * 1.1 + d * 0.9, (flow - ago * pulse.w) * TAU) * go * far * (0.34 + 0.30 * tones.y);
    d += thrown(h, n, more, f.hits.x, spots.x) + thrown(h, n, more, f.hits.y, spots.y)
       + thrown(h, n, more, f.hits.z, spots.z);
    float z = ((more.z - 0.42) * 1.3 + 0.25 * f.blown) * f.lift;
    return vec3(settle(h + d), z);
}

// The dust: mica that never settles, thicker near the rim, with a few motes out of focus.
void dust(float j, vec2 side)
{
    vec3 a = hash3(vec2(j, 3.1)), b = hash3(vec2(j, 57.9));
    float far = reach / artHalf;
    vec2 rim = strike(a.x + flow * (b.x < 0.5 ? 0.25 : 0.5));
    vec2 n = outward(rim);
    float out0 = pow(a.y, 2.4);
    vec2 d = n * (out0 * 1.15 - 0.10) * far;
    d += swirl(rim * 1.2 + d * 1.4 + (b.xy - 0.5) * 0.25, flow * TAU) * far * (0.12 + 0.55 * out0) * (0.6 + 0.4 * tones.y);
    vec3 away = vec3(length(rim - strike(spots.x)), length(rim - strike(spots.y)), length(rim - strike(spots.z)));
    vec3 push = vec3(blow(waves.x), blow(waves.y), blow(waves.z)) * exp(-away * away * 5.0) * wake;
    float shove = push.x + push.y + push.z;
    d += n * shove * far * (0.10 + 0.45 * b.y * b.y);
    vec2 p = settle(rim + d);

    bool mote = b.z > 0.975;
    float r = mote ? 2.5 + 6.0 * a.z : 0.45 + 0.75 * a.z * a.z;
    float twinkle = 0.5 + 0.5 * sin(TAU * (flow * floor(6.0 + 14.0 * a.z) + b.y));
    twinkle *= twinkle * twinkle;
    float edge = outline(p) * artHalf;
    float alpha = mote ? 0.16 : 0.30 + 0.70 * twinkle * (0.35 + 0.65 * tones.z);
    alpha *= wake * (0.6 + 0.4 * tones.w) * fading(p, r);
    // It gathers in drifts, with air between them.
    alpha *= mix(smoothstep(0.25, 0.75, noise(p * 2.4 + vec2(-flow, flow * 1.4) + 23.0)), 1.0, 0.18);
    alpha *= smoothstep(-0.10 * artHalf, 0.02 * artHalf, edge);
    cell = vec4(r, b.x, twinkle, mote ? 1.0 : 0.0);
    shade = vec4(1.0, 0.0, 1.0, mote ? r * 0.35 : 0.0);
    extra = vec4(0.0, 0.0, b.z < 0.03 ? 1.0 : 0.0, alpha);
    at.xy = side * (r + 1.0);
    gl_Position = qt_Matrix * vec4(p * artHalf + at.xy, 0.0, 1.0);
}

void main()
{
    float row = floor(qt_MultiTexCoord0.y * (2.0 * count - 1.0) + 0.5);
    float j = floor(row / 2.0);
    vec2 side = vec2(qt_MultiTexCoord0.x * 2.0 - 1.0, (row - 2.0 * j) * 2.0 - 1.0);

    at = vec3(0.0, 0.0, mod(j, 2.0));
    turnBack = vec4(1.0, 0.0, 0.0, 1.0);
    if (sheet > 1.5) {
        dust(j, side);
        return;
    }

    // Columns are walked upwards so the strip that joins two neighbours faces away.
    float column = floor(j / grid);
    vec2 c = vec2(column, grid - 1.0 - (j - column * grid));
    vec2 seat = seedOf(c);
    vec2 h = homeOf(seat);
    vec3 rnd = hash3(c);
    vec3 more = hash3(c + 71.3);

    cell = vec4(c, seat);
    shade = vec4(0.0);
    extra = vec4(0.0);
    vec2 centre = h * artHalf;

    Flight f;
    f.lift = 0.0;
    bool mine = (more.z > 0.42 ? 1.0 : 0.0) == sheet;
    if (mine && outline(h) < 0.02 && !untouched(h))
        f = flightOf(h, rnd, 0.0);
    if (f.lift > 0.002) {
        const float trail = 0.05;           // seconds of wake each fragment draws
        vec3 p = place(h, rnd, more, f, 0.0);
        vec3 was = place(h, rnd, more, flightOf(h, rnd, trail), trail);
        vec2 dash = (p.xy - was.xy) * artHalf;
        float loose = smoothstep(0.0, 0.4, f.lift);
        float cellPx = 2.0 * artHalf / grid;

        // Tumbling: three turns that unwind on the way home.
        vec3 spin = (hash3(c + 17.1) - 0.5) * loose;
        float roll = spin.x * (7.0 + 5.0 * f.phase);
        vec2 tilt = spin.yz * (6.0 + 9.0 * f.phase);
        vec3 normal = normalize(vec3(sin(tilt.x), sin(tilt.y), 0.35 + abs(cos(tilt.x) * cos(tilt.y))));
        vec2 squash = max(abs(cos(tilt)), vec2(0.34));

        float near = max(0.0, p.z - 0.35);
        float size = mix(1.0, 0.55 + 1.7 * pow(rnd.z, 4.0), loose) * (1.0 + 0.45 * p.z + 1.6 * near);
        float px = cellPx * size;
        float blur = 5.0 * near + 1.2 * max(0.0, -p.z - 0.25);

        // cells -> px is Stretch * Roll * Squash; the fragment shader needs the way back.
        float co = cos(roll), si = sin(roll);
        mat2 back = mat2(co / squash.x, -si / squash.y, si / squash.x, co / squash.y) * (1.0 / px);
        float speed = length(dash);
        float stretch = min(1.0 + speed / px * 0.8, 4.0);
        vec2 dir = speed > 0.01 ? dash / speed : vec2(1.0, 0.0);
        float thin = 1.0 / sqrt(sqrt(stretch));
        // Inverse of a stretch along `dir`: symmetric, eigenvalues 1/stretch and 1/thin.
        float e1 = 1.0 / stretch - 1.0 / thin;
        mat2 unstretch = mat2(1.0 / thin + e1 * dir.x * dir.x, e1 * dir.x * dir.y,
                              e1 * dir.x * dir.y, 1.0 / thin + e1 * dir.y * dir.y);
        back = back * unstretch;
        turnBack = vec4(back[0], back[1]);

        vec3 light = normalize(vec3(-0.45, -0.70, 0.62));
        float lit = dot(normal, light);
        float glint = pow(max(0.0, dot(normal, normalize(light + vec3(0.0, 0.0, 1.0)))), 26.0);
        shade = vec4(lit, glint * loose, loose, blur);

        float height = sheet > 0.5 ? loose * (1.2 + 5.0 * max(0.0, p.z)) : 0.0;
        extra.xy = vec2(0.35, 1.0) * height;
        extra.z = step(0.94, rnd.y) * smoothstep(0.1, 0.5, f.blown);
        extra.w = fading(p.xy, px * 0.7 + blur + height) / (1.0 + 0.10 * blur * blur);

        centre = p.xy * artHalf - dash * 0.4 + aim * p.z * 12.0;   // depth answers the pointer
        vec2 extent = vec2(px * 0.95) + abs(dir) * px * (stretch - 1.0) + 1.0 + height * 1.4 + blur;
        at.xy = side * extent;
    }
    gl_Position = qt_Matrix * vec4(centre + at.xy, 0.0, 1.0);
}
