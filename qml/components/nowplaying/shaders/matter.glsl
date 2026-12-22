// The album made of matter (CoverAura.qml, CoverSleeve.qml). Shared by matter.vert, matter.frag
// and sleeve.frag: the sleeve must open a hole exactly where a fragment has left, so all three
// ask the same closed functions. No state per fragment: everything follows from its home, its
// random numbers and the music (Theme.v6), so the matter is always where it should be.
//
// Units: home `h` is in halves of the art's side, y down: the sleeve spans -1..1.
#define PI 3.14159265
#define TAU 6.28318531

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float artHalf;       // px
    float corner;        // px; == artHalf: round sleeve
    float grid;          // fragments per side
    float sheet;         // 0 behind the sleeve, 1 in front of it, 2 the dust around
    float count;         // fragments in the mesh
    float flow;          // Theme.v6.flow, turns
    float wake;          // 0 whole sleeve, 1 following the music
    float dark;
    float turn;          // 0..1 while one cover becomes the next, 1 at rest
    float reach;         // how far matter travels, px
    float below;         // room under the sleeve before the title, px
    float unit;          // device pixels per px
    vec2 aim;            // pointer tilt, -1..1
    vec4 tones;          // bass, voice, treble (each its own envelope), loudness
    vec4 pulse;          // swell (slow energy), kick, bass pulse, flow's speed (turns/s)
    vec4 waves;          // age 0..1 of the last three beats
    vec4 spots;          // where on the outline each of them struck, turns
    vec4 colorA;
    vec4 colorB;
    vec4 pop;
};

vec3 hash3(vec2 p)
{
    vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yxz + 33.33);
    return fract((q.xxy + q.yzz) * q.zyx);
}

float noise(vec2 p)
{
    vec2 i = floor(p), f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash3(i).x, hash3(i + vec2(1.0, 0.0)).x, f.x),
               mix(hash3(i + vec2(0.0, 1.0)).x, hash3(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

// Where the fragment of cell `c` sits, in cells. Off-centre, so the cracks are shards, not a mosaic.
vec2 seedOf(vec2 c) { return c + 0.5 + (hash3(c + 3.7).xy - 0.5) * 0.62; }
vec2 homeOf(vec2 g) { return g / grid * 2.0 - 1.0; }

// Signed distance to the sleeve's outline (negative inside).
float outline(vec2 h)
{
    float rc = corner / artHalf;
    vec2 q = abs(h) - (1.0 - rc);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rc;
}

// The way out of the sleeve, smooth across the square's diagonals.
vec2 outward(vec2 h)
{
    float power = mix(2.0, 0.0, corner / artHalf);
    vec2 v = h * pow(max(abs(h), vec2(0.001)), vec2(power));
    return v / max(0.0001, length(v));
}

// The point of the outline a beat strikes, given in turns.
vec2 strike(float spot)
{
    vec2 v = vec2(sin(spot * TAU), -cos(spot * TAU));
    float square = 1.0 / max(abs(v.x), abs(v.y));
    return v * mix(min(square, 1.24), 1.0, step(0.999, corner / artHalf));
}

// A blow: out at once, back slowly.
float blow(float age)
{
    float rise = 1.0 - pow(1.0 - min(age / 0.16, 1.0), 3.0);
    float fall = 1.0 - smoothstep(0.16, 1.0, age);
    return rise * fall;
}

// How hard one beat throws what sits at `h`; r is this fragment's own reach.
float hit(vec2 h, float age, float spot, float r, float rough)
{
    if (age >= 1.0)
        return 0.0;
    return blow(age) * (1.0 - smoothstep(0.25 * r, r, length(h - strike(spot) * 0.98) * rough));
}

struct Flight {
    float lift;          // 0 at home, 1 fully in the air
    float gate;          // how loose this part of the sleeve is
    float phase;         // 0..1 along its loop
    vec3 hits;           // how much each beat throws it
    float blown;         // the strongest of them
};

// In a calm passage the sleeve is whole; energy eats into it and each beat a little more.
float erosion() { return 0.23 * smoothstep(0.12, 0.95, pulse.x) + 0.05 * pulse.x * pulse.z; }

// Nothing can have left from `h` (most of the picture): saves the whole question.
bool untouched(vec2 h)
{
    if (wake <= 0.0)
        return true;
    if (turn < 1.0 || -outline(h) < erosion() * 1.85)
        return false;
    vec3 far = vec3(length(h - strike(spots.x) * 0.98), length(h - strike(spots.y) * 0.98),
                    length(h - strike(spots.z) * 0.98)) + step(vec3(1.0), waves.xyz) * 9.0;
    return min(far.x, min(far.y, far.z)) > 0.63;
}

// How far fragment `rnd` of home `h` is from home, `ago` seconds back, without saying where.
// Cheap on purpose: the sleeve asks it for every pixel.
Flight flightOf(vec2 h, vec3 rnd, float ago)
{
    Flight f;
    float depth = -outline(h);
    float around = atan(h.x, -h.y) / TAU;
    float when = flow - ago * pulse.w;

    // The rim erodes in uneven bites that wander; energy sets how deep.
    float bite = noise(h * 1.9 + vec2(when * 1.7, -when * 1.3) + 11.0);
    float fine = noise(h * 8.0 + 31.0);
    float change = 1.0 - abs(2.0 * turn - 1.0);
    float deep = erosion() * (0.10 + 1.45 * smoothstep(0.25, 0.85, bite) + 0.30 * fine) + 0.6 * change;
    f.gate = deep > 0.012 ? wake * (1.0 - smoothstep(0.35 * deep, deep, depth + 0.05 * rnd.y)) : 0.0;

    // Every fragment goes round a closed loop. Neighbours share it and leave one after another,
    // which strings them into ribbons; three crests run along the outline, and between them the
    // rim is whole again.
    f.phase = fract(when * 3.0 + around * 3.0 + 1.1 * noise(h * 1.5 + 5.0) + 0.26 * rnd.x);
    f.phase = clamp((f.phase - 0.30) / 0.68, 0.0, 1.0);
    float air = smoothstep(0.0, 0.28, f.phase) * (1.0 - smoothstep(0.66, 1.0, f.phase));

    float r = 0.24 + 0.26 * rnd.z;
    float rough = 0.80 + 0.5 * fine;
    vec3 age = min(vec3(1.0), max(vec3(0.0), waves.xyz - ago / 0.95));
    f.hits = vec3(hit(h, age.x, spots.x, r, rough), hit(h, age.y, spots.y, r, rough),
                  hit(h, age.z, spots.z, r, rough)) * wake;
    f.blown = max(f.hits.x, max(f.hits.y, f.hits.z));
    f.lift = max(f.gate * air, f.blown);
    return f;
}
