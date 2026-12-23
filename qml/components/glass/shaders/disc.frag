#version 440
// A record out of its sleeve. The vinyl is pressed in the two colours of its own cover (`style`
// chooses the pressing: smoke, swirl, splatter, burst); its grooves turn the room's two lights into
// fans that stay in the room while the disc runs under them, wavering with its warp. Round it, its
// edge, the light it gives off (`halo`) and its reflection in the floor. The needle leaves a trail
// of light in the groove it reads. One quad, larger than the disc (`mid`, `rad` = the disc in it, px).
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float spin;       // radians
    float speed;      // turns to its normal one: over 1 the label smears
    float pulse;      // the music's bass
    float hasArt;
    float style;      // 0-3
    float seed;
    float halo;       // light it gives off (0-1)
    float mirror;     // strength of its reflection
    float floorY;     // px, in the quad
    float turnLight;  // radians the lights have moved round it
    float groove;     // radius the needle reads (0-1)
    float needle;     // where it stands, radians
    float trail;      // its light (0-1)
    float heart;      // 1 = a heart on the label instead of a cover
    float dark;
    float rad;
    vec2 itemSize;
    vec2 mid;
    vec4 toneA;
    vec4 toneB;
    vec4 pop;
};
layout(binding = 1) uniform sampler2D source;
const float L = 0.362;     // the label
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ripple(float x) { float i = floor(x), f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float cloud(vec2 p) { return 0.55 * noise(p) + 0.28 * noise(p * 2.03 + 7.1) + 0.17 * noise(p * 4.1 + 3.3); }
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float heartAt(vec2 p) {
    p.x = abs(p.x);
    if (p.y + p.x > 1.0) return sqrt(dot(p - vec2(0.25, 0.75), p - vec2(0.25, 0.75))) - sqrt(2.0) / 4.0;
    vec2 a = p - vec2(0.0, 1.0), b = p - 0.5 * max(p.x + p.y, 0.0);
    return sqrt(min(dot(a, a), dot(b, b))) * sign(p.x - p.y);
}

// What was pressed: x = how much vinyl colour there is (the rest is black), y = first or second.
vec2 pressing(vec2 g, float u) {
    vec2 s = vec2(seed * 31.0, seed * 17.0);
    float a = atan(g.y, g.x);
    if (style < 0.5) {                               // smoke: colour drifting in black
        vec2 w = rot(u * 1.6) * g;
        vec2 k = w * 1.9 + s;
        float n = cloud(k + 1.5 * vec2(cloud(k + 4.0), cloud(k + 9.0)));
        return vec2(0.10 + 0.90 * smoothstep(0.32, 0.66, n), smoothstep(0.34, 0.66, cloud(w * 1.3 + s + 20.0)));
    }
    if (style < 1.5) {                               // swirl: two colours poured together
        vec2 w = rot(u * 2.6) * g * 1.5;
        float n = cloud(w + s + 1.2 * cloud(w * 1.7 + s + 5.0));
        float m = 0.5 + 0.5 * sin(1.0 * a + u * 5.0 + 11.0 * n);
        return vec2(0.55 + 0.45 * smoothstep(0.0, 0.55, abs(m - 0.5) * 2.0), smoothstep(0.30, 0.70, m));
    }
    if (style < 2.5) {                               // splatter: drops flung from the middle
        float m = 0.0;
        for (int i = 0; i < 3; ++i) {
            float k = 13.0 + 9.0 * float(i);
            vec2 c = vec2((a / 6.28318 + 0.5) * k, u * (3.4 + 1.7 * float(i)) + hash(float(i) + seed));
            vec2 id = vec2(mod(floor(c.x), k), floor(c.y)), f = fract(c) - 0.5;
            float h = hash2(id + s + float(i) * 13.0);
            vec2 off = (vec2(hash2(id + 3.1), hash2(id + 8.7)) - 0.5) * 0.45;
            float r = 0.10 + 0.24 * hash2(id + 5.0);
            m = max(m, step(0.42, h) * smoothstep(r, r * 0.55, length((f - off) * vec2(1.0, 0.62))));
        }
        return vec2(0.50 + 0.50 * m + 0.20 * cloud(g * 3.0 + s), m);
    }
    float n = cloud(vec2(a * 1.2, u * 1.5) + s);     // burst: rays from the label outwards
    float ray = 0.5 + 0.5 * sin(a * 9.0 + 5.0 * n + 0.8 * sin(a * 4.0 + seed * 6.0));
    return vec2(0.40 + 0.60 * smoothstep(0.1, 0.9, ray), smoothstep(0.30, 0.95, u + 0.40 * (ray - 0.5)));
}

// The face of the disc at q (1 = its rim), lit.
vec3 face(vec2 q, float u, float px) {
    float ang = atan(q.y, q.x);
    vec2 g = rot(spin) * q;
    float ga = atan(g.y, g.x);
    vec3 A = toneA.rgb, B = toneB.rgb;
    // Its warp: the fans sway a little, once and twice a turn.
    float sway = 0.085 * sin(spin + 1.3) + 0.055 * sin(2.0 * spin + u * 4.5);
    float t1 = ang + 0.86 + turnLight + sway, t2 = ang - 0.66 + turnLight * 0.7 + sway * 0.8;
    float wide = pow(abs(cos(t1)), 5.0), f1 = pow(abs(cos(t1)), 20.0), core = pow(abs(cos(t1)), 150.0);
    float f2 = pow(abs(cos(t2)), 13.0);

    vec2 mix_ = pressing(g, u);
    vec3 dye = mix(A, B, mix_.y);
    // Songs: bands cut closer or wider, and the smooth gap between them.
    float song = floor((u - L) * 9.0 + hash(seed + 2.0) * 0.8);
    float gapAt = abs(fract((u - L) * 9.0 + hash(seed + 2.0) * 0.8) - 0.5) - 0.5;
    float gap = smoothstep(0.045, 0.0, -gapAt) * step(L + 0.07, u) * step(u, 0.95);
    float cut = 0.80 + 0.40 * hash(song + seed * 9.0);
    float fine = clamp(rad / 90.0, 0.35, 1.0);
    float grain = mix(0.55, 0.65 * ripple(u * rad * 0.72) + 0.35 * ripple(u * rad * 0.23 + 40.0), 0.85 * fine);
    // The groove of a loud passage is wider: it shows as slow rays that turn with the disc.
    float loud = 0.86 + 0.14 * sin(ga * 5.0 + 9.0 * hash(song)) + 0.07 * sin(ga * 13.0 + song * 2.0);
    float shine = (0.42 + 0.58 * grain) * loud * cut * (1.0 - 0.72 * gap);

    vec3 c = vec3(0.010) + 0.020 * A;
    c += dye * mix_.x * (0.36 + 0.30 * wide + 0.10 * f2) * (0.66 + 0.34 * grain) * (1.0 + 0.55 * halo * (0.6 + 0.4 * pulse));
    vec3 key = mix(A, vec3(1.0), 0.50), fill = mix(B, vec3(1.0), 0.22);
    c += (key * f1 * 0.62 + vec3(1.0) * core * 0.55 + fill * f2 * 0.36) * shine * (0.82 + 0.40 * pulse);
    // Dust in the grooves: it lights as it crosses a fan, more on the bass.
    float ring = floor(u * 46.0), cell = floor((ga / 6.28318 + 0.5) * ring * 3.0);
    float speck = hash2(vec2(ring, cell) + seed);
    vec2 in_ = vec2(fract(u * 46.0), fract((ga / 6.28318 + 0.5) * ring * 3.0)) - 0.5;
    c += vec3(1.0) * step(0.93, speck) * smoothstep(0.42, 0.0, length(in_)) * (0.05 + 1.3 * f1 + 0.8 * f2) * (0.10 + 0.90 * pulse) * fine;
    // The smooth wax round the label, and the lip of the rim.
    float wax = smoothstep(L + 0.075, L + 0.055, u);
    c = mix(c, dye * mix_.x * 0.26 + key * (0.30 * f1 + 0.5 * core) + fill * 0.24 * f2, wax);
    float lip = smoothstep(0.958, 0.976, u), look = dot(q / max(u, 1e-3), vec2(-0.46, -0.89));
    c = mix(c, dye * 0.30 + key * (0.10 + 0.85 * pow(max(look, 0.0), 3.0)) + fill * 0.35 * pow(max(-look, 0.0), 5.0), lip * 0.85);

    // The needle reads this groove: light that trails behind it and dies along the turn.
    if (trail > 0.0) {
        float behind = mod(ang - needle, 6.28318);
        float wide_ = max(0.0075, 1.6 / rad), at = (u - groove) / wide_;
        float line = exp(-at * at), air = exp(-at * at * 0.045);
        float tail = exp(-behind * 0.85);
        c += pop.rgb * trail * (line * (0.12 + 1.15 * tail) + air * tail * (0.16 + 0.30 * pulse));
    }

    // The label: paper, the cover on it, smeared while it runs too fast.
    if (u < L + 2.0 * px) {
        vec2 l = g / L;
        vec3 lab;
        if (hasArt > 0.5) {
            float smear = clamp(speed - 1.15, 0.0, 2.0) * 0.16;
            lab = textureLod(source, l * 0.5 + 0.5, 0.0).rgb;
            if (smear > 0.002) {
                for (int i = 1; i < 6; ++i) lab += textureLod(source, rot(-smear * float(i)) * l * 0.5 + 0.5, 1.0).rgb;
                lab /= 6.0;
            }
        } else {
            lab = mix(A, B, smoothstep(-0.8, 0.8, l.y + 0.3 * l.x));
            float h = heartAt(vec2(l.x, 0.46 - l.y) / 0.98);
            lab = mix(lab, mix(vec3(1.0), B, 0.10), heart * smoothstep(2.0 * px / L, -2.0 * px / L, h));
        }
        lab = lab * (0.80 + 0.10 * wide) + 0.05 * f1 + 0.035 * f2;
        float edge = smoothstep(L - 4.0 * px, L - 1.5 * px, u);
        lab = mix(lab, key * (0.35 + 0.35 * wide), edge * 0.5);
        c = mix(c, lab, clamp(0.5 + (L - u) / px, 0.0, 1.0));
        c *= 1.0 - 0.60 * smoothstep(2.2 * px, 0.0, abs(u - L - px));
        // The spindle.
        float hole = clamp(0.5 + (0.040 - u) / px, 0.0, 1.0), pin = length(q - vec2(-0.008, -0.010));
        c = mix(c, vec3(0.02), hole);
        c = mix(c, key * (0.25 + 0.75 * smoothstep(0.024, 0.0, pin)), clamp(0.5 + (0.026 - u) / px, 0.0, 1.0));
    }
    return c;
}

vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }

void main() {
    vec2 at = qt_TexCoord0 * itemSize, q = (at - mid) / rad;
    float px = 1.0 / rad, u = length(q);
    vec4 col = vec4(0.0);
    float below = at.y - floorY, on = clamp(0.5 + (1.0 - u) / px, 0.0, 1.0);
    // The light it gives off, folding from one colour to the other round it.
    if (halo > 0.0 && on < 1.0) {
        vec2 margin = min(at, itemSize - at) / (rad * 0.34);
        float ends = smoothstep(0.0, 1.0, min(margin.x, 1.0)) * smoothstep(0.0, 1.0, min(margin.y, 1.0));
        float a = atan(q.y, q.x);
        float reach = 0.13 + 0.07 * pulse + 0.03 * sin(3.0 * a - spin);
        float glow = exp(-max(u - 1.0, 0.0) / reach) * smoothstep(1.36, 1.05, u) * halo * ends * (0.44 + 0.36 * pulse);
        vec3 tint = mix(toneA.rgb, toneB.rgb, 0.5 + 0.5 * sin(a + spin * 0.5));
        col = vec4(tint * glow, glow * mix(0.55, 0.0, dark));
    }
    // Upside down in the floor, softer and dimmer the deeper it looks.
    if (mirror > 0.0 && below > 0.0) {
        vec2 m = vec2(q.x, (floorY - below - mid.y) / rad);
        float mu = length(m), deep = below / (rad * 0.95), soft = px * (1.0 + 9.0 * deep);
        if (mu < 1.0 + soft && deep < 1.0) {
            float a = mirror * smoothstep(1.0 + soft, 1.0 - soft, mu) * (1.0 - deep) * (1.0 - deep);
            col = over(vec4(face(m, min(mu, 1.0), max(px, soft)) * a, a), col);
        }
    }
    // Its edge: the disc has a thickness, seen at the side away from the lamp.
    vec2 e = q - vec2(0.011, 0.016);
    float eu = length(e), edge = clamp(0.5 + (1.0 - eu) / px, 0.0, 1.0);
    if (edge > 0.0 && on < 1.0) {
        float lit = pow(max(dot(e / max(eu, 1e-3), vec2(0.88, 0.47)), 0.0), 6.0);
        vec3 c = toneB.rgb * (0.10 + 0.45 * lit) + 0.02;
        col = over(vec4(c * edge, edge), col);
    }
    if (on > 0.0) col = vec4(face(q, u, px), 1.0) * on + col * (1.0 - on);
    fragColor = col * qt_Opacity;
}
