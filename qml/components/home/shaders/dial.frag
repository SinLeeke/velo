#version 440
// The dial of «Radios para ti»: a scale drawn on a long arc, a needle, and the waves of the station
// it is on, crossing the whole room in that station's two colours. `ripple` is the wave that leaves
// when the needle locks. `phase` runs 0..2pi, whole turns only. One quad across the page.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float beat;
    float ripple;     // 0 = just locked, 1 = gone
    float signal_;    // how well tuned, 0-1
    float dark;
    float unit;       // px of one design px
    float drawn;      // the scale draws itself, 0-1
    vec2 itemSize;
    vec4 arc;         // middle x, y of the discs there, drop at the ends, half width
    vec4 scale;       // under the discs, first station x, pitch, how many
    vec4 at;          // the needle x, its disc's y, its radius, foot of the needle
    vec4 lightA;
    vec4 lightB;
    vec4 pop;
    vec4 ink;
};
float gauss(float x, float s) { x /= s; return exp(-x * x); }
vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    float u = unit, off = (p.x - arc.x) / arc.w;
    float bow = arc.z * off * off;
    float side = smoothstep(1.10, 0.98, abs(off));
    // The waves. They leave the disc, spread and thin out; never a hard end.
    vec2 c = vec2(at.x, at.y), v = p - c;
    float r = length(v) - at.z, ends = smoothstep(0.0, 60.0 * u, p.y) * smoothstep(0.0, 90.0 * u, itemSize.y - p.y);
    float far = max(r, 0.0) / (300.0 * u);
    float turn = r * 6.2831853 / (31.0 * u) * (1.0 - 0.16 * min(far, 2.0));
    float crest = pow(0.5 + 0.5 * sin(turn - 3.0 * phase), 5.0);
    // They are broken by the air: some arcs louder than others.
    float ang = atan(v.y, v.x);
    float air = 0.62 + 0.38 * sin(ang * 2.0 + 0.7 + r / (170.0 * u) - phase) * sin(ang * 3.0 - r / (110.0 * u) + 2.0 * phase + 1.3);
    float fall = exp(-1.35 * far) * smoothstep(-2.0, 10.0 * u, r);
    float push = gauss(r - ripple * 760.0 * u, (46.0 + 60.0 * ripple) * u) * (1.0 - ripple) * (1.0 - ripple);
    float wave = crest * air * fall * (0.42 + 0.34 * beat) * mix(0.35, 1.0, signal_) + push * (0.30 + 0.70 * crest) * 0.85;
    float mist = exp(-2.6 * far) * smoothstep(-2.0, 6.0 * u, r) * (0.20 + 0.16 * beat) * signal_;
    vec3 tone = mix(lightA.rgb, lightB.rgb, 0.5 + 0.5 * sin(r / (95.0 * u) - phase + ang));
    float lit = (wave + mist) * ends;
    vec4 col = vec4(tone * lit, lit * (1.0 - dark));

    // The scale: a line on the arc and its marks, that rise as the needle comes by.
    float y = p.y - (arc.y + bow + scale.x);
    float shown = smoothstep(0.0, 0.12, drawn * 1.12 - (off * 0.5 + 0.5)) * side;
    float near = gauss(p.x - at.x, scale.z * 0.34);
    float g = (p.x - scale.y) / scale.z * 10.0, k = floor(g + 0.5), dx = abs(g - k) * scale.z / 10.0;
    float major = step(abs(mod(k + 0.5, 10.0) - 0.5), 0.25), mid = step(abs(mod(k + 5.5, 10.0) - 0.5), 0.25);
    float tall = (8.0 + 6.0 * mid + 11.0 * major) * u * (1.0 + 0.9 * near);
    float mark = (1.0 - smoothstep(0.35, 1.15, dx / max(u, 0.8))) * smoothstep(-0.6, 0.6, y) * (1.0 - smoothstep(tall - 1.0, tall + 1.0, y));
    float line = 1.0 - smoothstep(0.3, 1.2, abs(y) / max(u, 0.8));
    float s = max(mark * (0.34 + 0.30 * major), line * 0.26) * shown;
    s = clamp(s * (1.0 + 1.5 * near), 0.0, 1.0);
    vec3 sc = mix(ink.rgb, mix(lightA.rgb, ink.rgb, 0.45), near);
    col = over(vec4(sc * s, s), col);

    // The needle: the one thing in the colour that stands out.
    float nx = abs(p.x - at.x), foot = at.w + bow;
    float along = smoothstep(4.0 * u, 26.0 * u, p.y) * (1.0 - smoothstep(foot - 1.0, foot + 1.0, p.y));
    float n = (1.0 - smoothstep(0.7 * u, 1.3 * u + 0.5, nx)) * along * drawn;
    float halo = exp(-nx / (7.0 * u)) * 0.30 * along * drawn * dark;
    float bead = 1.0 - smoothstep(-0.7, 0.7, length(p - vec2(at.x, foot)) - 4.5 * u);
    n = max(n, bead * drawn);
    col.rgb += pop.rgb * halo;
    col = over(vec4(pop.rgb * n, n), col);
    fragColor = col * qt_Opacity;
}
