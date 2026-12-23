#version 440
// The arm of the turntable: a pivot of turned metal, a counterweight, a tube and the head with its
// needle. `angle` is where it points (radians, y down); `lift` raises it off the record and its
// shadow walks away. `unit` = one cover, px. Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float angle;
    float lift;       // 0 = the needle is in the groove, 1 = up
    float unit;
    float pulse;
    float reach;      // from the pivot to the needle, in units
    vec2 itemSize;
    vec2 pivot;
    vec4 lightA;
    vec4 lightB;
    vec4 pop;
};
float seg(vec2 p, vec2 a, vec2 b, float r0, float r1, out float side) {
    vec2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0), r = mix(r0, r1, h);
    side = (pa.x * ba.y - pa.y * ba.x) / length(ba) / r;
    return length(pa - ba * h) - r;
}
float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
const vec2 ELBOW = vec2(0.83, 0.050);      // where the tube bends, in reaches along and across
float whole(vec2 l) {
    float s, k = reach;
    float d = seg(l, vec2(0.0), ELBOW * k, 0.0105, 0.0080, s);
    d = min(d, seg(l, ELBOW * k, vec2(k, 0.0), 0.0190, 0.0170, s));
    d = min(d, box(l - vec2(-0.085, 0.0), vec2(0.038, 0.029), 0.010));
    return min(d, length(l) - 0.050);
}
vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }
// Turned metal: a cylinder seen from the side, `s` across it (-1..1), `look` = its axis to the lamp.
vec3 metal(float s, float look) {
    float n = clamp(s, -1.0, 1.0), up = 0.5 - 0.5 * n * look;
    vec3 c = mix(vec3(0.10), vec3(0.62), up * up);
    c += vec3(0.95) * exp(-pow((n * look + 0.42) * 4.2, 2.0));
    c += lightB.rgb * 0.45 * exp(-pow((n * look - 0.72) * 4.5, 2.0));
    return c * mix(vec3(1.0), lightA.rgb + 0.35, 0.22);
}
void main() {
    vec2 p = (qt_TexCoord0 * itemSize - pivot) / unit;
    float px = 1.0 / unit;
    p.y += 0.010 * lift;                   // room -> arm: `l.x` runs along it
    vec2 l = vec2(p.x * cos(angle) + p.y * sin(angle), -p.x * sin(angle) + p.y * cos(angle));
    // Its shadow on the record, close when the needle is down.
    vec2 off = vec2(-0.012, 0.020) - vec2(0.018, -0.040) * lift, o = p - off;
    float ds = whole(vec2(o.x * cos(angle) + o.y * sin(angle), -o.x * sin(angle) + o.y * cos(angle)));
    float soft = 0.012 + 0.030 * lift;
    vec4 col = vec4(0.0, 0.0, 0.0, (1.0 - smoothstep(-soft, soft, ds)) * (0.62 - 0.24 * lift));
    float look = sign(cos(angle) * 0.55 - sin(angle) * 0.35 + 1e-3), s, d;

    // The plate it turns on: rings of a lathe, two fans of light.
    float r = length(p), a = atan(p.y, p.x);
    d = r - 0.060;
    float fan = pow(abs(cos(a + 0.9)), 6.0);
    vec3 plate = vec3(0.09) + lightA.rgb * 0.05 + (0.34 + 0.05 * sin(r * unit * 2.2)) * fan * mix(vec3(1.0), lightA.rgb, 0.3);
    plate += 0.7 * smoothstep(1.5 * px, 0.0, abs(d + 1.5 * px)) * smoothstep(0.02, -0.05, p.y);
    col = over(vec4(plate, 1.0) * clamp(0.5 - d / px, 0.0, 1.0), col);
    // Counterweight and its rod.
    d = seg(l, vec2(0.0), vec2(-0.10, 0.0), 0.0085, 0.0085, s);
    col = over(vec4(metal(s, look), 1.0) * clamp(0.5 - d / px, 0.0, 1.0), col);
    d = box(l - vec2(-0.085, 0.0), vec2(0.038, 0.029), 0.010);
    float knurl = 0.86 + 0.14 * sin(l.x * unit * 1.9);
    col = over(vec4(metal(-l.y / 0.029, look) * 0.62 * knurl, 1.0) * clamp(0.5 - d / px, 0.0, 1.0), col);
    // Tube.
    d = seg(l, vec2(0.0), ELBOW * reach, 0.0105, 0.0080, s);
    col = over(vec4(metal(s, look), 1.0) * clamp(0.5 - d / px, 0.0, 1.0), col);
    // Head: dark lacquer, a lit edge and the needle's lamp.
    d = seg(l, ELBOW * reach * vec2(0.985, 1.0), vec2(reach, 0.0), 0.0190, 0.0170, s);
    vec3 head = vec3(0.035) + lightA.rgb * 0.06 + 0.55 * exp(-pow((s * look + 0.55) * 5.0, 2.0));
    head += 0.55 * smoothstep(1.4 * px, 0.0, abs(d + 1.2 * px)) * (0.25 + 0.75 * step(s * look, 0.0));
    float along = (l.x / reach - ELBOW.x) / (1.0 - ELBOW.x);
    float mark = smoothstep(0.22, 0.10, abs(s)) * smoothstep(0.10, 0.20, along) * smoothstep(0.62, 0.52, along);
    head = mix(head, pop.rgb, mark * 0.95);
    col = over(vec4(head, 1.0) * clamp(0.5 - d / px, 0.0, 1.0), col);
    // Cap of the pivot.
    d = r - 0.030;
    vec3 cap = metal(p.x / 0.030 * 0.5 + p.y / 0.030 * 0.8, 1.0) * 0.8;
    col = over(vec4(cap, 1.0) * clamp(0.5 - d / px, 0.0, 1.0), col);
    // Where it touches the groove there is light.
    float tip = length(l - vec2(reach, 0.0));
    float spark = (exp(-tip * tip * 5200.0) * 0.9 + exp(-tip * 34.0) * (0.34 + 0.5 * pulse)) * (1.0 - lift);
    col += vec4(mix(pop.rgb, vec3(1.0), exp(-tip * tip * 9000.0)) * spark, 0.0);
    fragColor = col * qt_Opacity;
}
