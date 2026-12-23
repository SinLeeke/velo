#version 440
// A door of «Hecho para ti». Shut, it is a slit of its cover. Open, the cover stands at the right and
// its near edge comes apart into its own light, where its record has rolled out. Its foot is the
// polished floor giving it all back. Every tone comes from the cover: the low levels of its mipmap.
// `phase` and `spin` run 0..2pi, whole turns only. Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float open;       // 0 = a slit, 1 = the poster (a spring: it may pass)
    float hot;        // pointed at, 0-1
    float spin;
    float phase;
    float beat;       // the music's bass, only where it plays
    float hasArt;
    float gone;       // its cover is travelling (or it has none: the DJ)
    float disc;       // 1 = with its record
    float radius;
    float tall;       // px of the door; below it, its reflection
    float dense;      // log2 of the picture's side, texels
    float dark;
    float dpr;
    vec2 itemSize;
    vec2 point;       // the pointer, px
    vec4 toneA;       // without a cover
    vec4 toneB;
};
layout(binding = 1) uniform sampler2D source;

float roundBox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
vec3 vivid(vec3 c, float k) { return max(mix(vec3(luma(c)), c, k), 0.0); }
vec3 blur(vec2 uv, float lod) {
    vec2 m = 1.0 - abs(mod(uv, 2.0) - 1.0);            // past its edges the picture goes on, mirrored
    return textureLod(source, m, lod).rgb;
}
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float ripple(float x) { float i = floor(x), f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }

// The cover's own light, folded like silk.
vec3 field(vec2 uv) {
    float t = phase;
    vec2 w = uv + 0.13 * vec2(sin(uv.y * 3.3 + t + 0.6), cos(uv.x * 2.7 - t));
    w += 0.06 * vec2(sin(w.y * 7.1 - 2.0 * t + 1.7), cos(w.x * 6.3 + 2.0 * t));
    float lod = max(dense - 2.9, 0.0);
    vec3 c = 0.30 * blur(w, lod);
    c += 0.175 * (blur(w + vec2(0.11, 0.05), lod) + blur(w - vec2(0.11, 0.05), lod)
                + blur(w + vec2(-0.05, 0.11), lod) + blur(w + vec2(0.05, -0.11), lod));
    return mix(mix(toneA.rgb, toneB.rgb, 0.5 + 0.5 * sin(w.x * 2.4 + 1.6 * sin(w.y * 2.2))), vivid(c, 1.45), hasArt);
}
// Its record: black lacquer that takes the room's light in fans, its label the cover.
vec4 record(vec2 q, float px, vec3 A, vec3 B) {
    float u = length(q), ang = atan(q.y, q.x);
    float in_ = clamp(0.5 + (1.0 - u) / px, 0.0, 1.0);
    if (in_ <= 0.0) return vec4(0.0);
    float press = 0.82 + 0.18 * sin(ang * 3.0 - spin * 3.0 + u * 5.0);
    float grain = mix(0.5, ripple(u * 0.72 / px), 0.75);
    float gap = smoothstep(0.012, 0.0, abs(u - 0.56)) + smoothstep(0.010, 0.0, abs(u - 0.74)) + smoothstep(0.010, 0.0, abs(u - 0.87));
    float f1 = pow(abs(cos(ang + 0.95)), 12.0), f2 = pow(abs(cos(ang - 0.55)), 9.0), f3 = pow(abs(cos(ang + 0.95)), 80.0);
    float groove = (0.5 + 0.5 * grain) * (1.0 - 0.65 * gap) * press;
    vec3 c = vec3(0.010) + 0.05 * A;
    c += (A * f1 * 0.85 + B * f2 * 0.60 + vec3(f3 * 0.34)) * groove * (0.80 + 0.5 * beat);
    c += (0.22 + 0.3 * beat) * mix(B, vec3(1.0), 0.25) * smoothstep(0.965, 0.992, u);
    const float L = 0.37;
    float cs = cos(spin), sn = sin(spin);
    vec2 g = mat2(cs, -sn, sn, cs) * q / L * 0.5 + 0.5;
    vec3 lab = mix(mix(A, B, g.y), textureLod(source, clamp(g, 0.0, 1.0), max(dense - 7.2, 0.0)).rgb, hasArt) * 0.92;
    c = mix(c, lab, clamp(0.5 + (L - u) / px, 0.0, 1.0));
    c *= 1.0 - 0.5 * smoothstep(1.8 * px, 0.0, abs(u - L));
    c = mix(vec3(0.015), c, clamp(0.5 + (u - 0.032) / px, 0.0, 1.0));
    return vec4(c, 1.0) * in_;
}

void main() {
    vec2 at = qt_TexCoord0 * itemSize, p = at;
    float w = itemSize.x, h = tall, seam = 3.0;
    float below = at.y - h - seam, deep = below / max(itemSize.y - h - seam, 1.0);
    if (at.y > h) p.y = h - below;                     // the floor
    vec2 half_ = vec2(w, h) * 0.5;
    float d = roundBox(p - half_, half_, min(radius, w * 0.5));
    float soft = at.y > h ? 0.6 + 4.0 * deep : 0.5;
    float in_ = 1.0 - smoothstep(-soft, soft, d);
    if (in_ <= 0.0 || (at.y > h && below < 0.0)) { fragColor = vec4(0.0); return; }

    float o = clamp(open, 0.0, 1.0);
    float x0 = mix((w - h) * 0.5, w - h, o);           // where the cover begins
    vec2 uv = vec2((p.x - x0) / h, p.y / h);
    vec3 A = vivid(blur(vec2(0.30, 0.28), max(dense - 1.2, 0.0)), 1.5), B = vivid(blur(vec2(0.70, 0.74), max(dense - 1.2, 0.0)), 1.5);
    A = mix(toneA.rgb, A / max(max(A.r, max(A.g, A.b)), 0.25) * 0.86, hasArt);
    B = mix(toneB.rgb, B / max(max(B.r, max(B.g, B.b)), 0.25) * 0.86, hasArt);

    vec3 col = vec3(0.0);
    float away = max(-uv.x, 0.0);
    if (o > 0.001 || gone > 0.001) {
        col = field(uv);
        // Brightest where it leaves the cover; it cools as it goes.
        float glow = 0.34 + 0.95 * exp(-away * 1.7) * (1.0 + 0.25 * beat);
        col *= glow * (1.0 - 0.35 * uv.y);
        float R = 0.445 * h, out_ = smoothstep(0.25, 1.0, o);
        vec2 c = vec2(x0 + (mix(0.50, 0.085, out_) - 0.030 * hot * out_) * h, 0.475 * h);
        vec2 q = (p - c) / R;
        // Its shadow first, on the light behind it.
        float ds = length(q - vec2(-0.03, 0.06));
        col *= 1.0 - 0.62 * disc * out_ * (1.0 - smoothstep(0.90, 1.22, ds));
        vec4 r = record(q, 1.0 / (R * dpr), A, B) * smoothstep(0.02, 0.3, o) * disc;
        col = r.rgb + col * (1.0 - r.a);
    }
    // The cover, coming apart at its near side in slow tongues.
    float tongues = 0.10 * sin(uv.y * 5.3 + phase + 0.8) + 0.055 * sin(uv.y * 12.7 - 2.0 * phase) + 0.03 * sin(uv.y * 27.0 + 2.0 * phase + 1.0);
    float melt = smoothstep(0.03, 0.56, uv.x + tongues * smoothstep(0.7, 0.1, uv.x));
    float there = mix(1.0, melt * melt * (3.0 - 2.0 * melt), smoothstep(0.0, 0.75, o)) * (1.0 - gone);
    vec3 plain = mix(toneA.rgb, toneB.rgb, smoothstep(0.0, 1.0, uv.x * 0.3 + uv.y * 0.7));
    vec3 art = mix(plain, at.y > h ? textureLod(source, clamp(uv, 0.002, 0.998), 2.0 + 2.0 * deep).rgb : texture(source, clamp(uv, 0.002, 0.998)).rgb, hasArt);
    col = mix(col, art, there * step(-0.001, uv.x + (1.0 - o)));

    if (disc < 0.5) col *= mix(0.40 - 0.16 * uv.y, 0.36 - 0.12 * uv.y, o);
    // Shut, it waits in the half-light, with a shade for its name.
    float shut = 1.0 - smoothstep(0.0, 0.7, o);
    col *= mix(1.0, mix(0.58, 1.0, hot), shut);
    float foot = smoothstep(0.26, 0.96, uv.y);
    col *= 1.0 - shut * 0.80 * foot;
    // Open, one for its words.
    float words = smoothstep(0.40, 0.92, uv.y) * smoothstep(1.02, 0.30, p.x / w);
    float L = luma(col), cap = 0.085;
    vec3 calm = col * min(1.0, cap / max(L, 1e-3));
    col = mix(col, calm * 0.9, (1.0 - shut) * words);
    col *= 1.0 - (1.0 - shut) * 0.30 * smoothstep(0.55, 1.0, uv.y);

    // The edge: lit where it looks up at the lamp, a thread at its sides.
    float line = 1.0 - smoothstep(0.3, 1.35, abs(d + 0.9));
    float up = clamp((half_.y - p.y) / half_.y * 2.0 - 0.9, 0.0, 1.0);
    col += line * (0.07 + (0.34 + 0.25 * hot) * up);
    // The pointer carries a light over it, all of it.
    vec2 g = (p - point) / (0.46 * h);
    col += hot * exp(-dot(g, g)) * (0.055 + 0.16 * col + 0.05 * A) * mix(0.8, 1.0, o);
    // And a sheet of light that lies across its top.
    col += 0.07 * (1.0 - smoothstep(0.0, 0.30, uv.y)) * smoothstep(0.0, 1.0, 1.0 - uv.y - p.x / w * 0.35);
    if (at.y > h) {
        float a = mix(0.20, 0.34, dark) * (1.0 - deep) * (1.0 - deep) * in_;
        fragColor = vec4(col * a, a) * qt_Opacity;
        return;
    }
    fragColor = vec4(col, 1.0) * in_ * qt_Opacity;
}
