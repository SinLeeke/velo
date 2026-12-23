#version 440
#extension GL_GOOGLE_include_directive : require
// A number cast in thick glass, standing on the polished floor and lit by its song's cover: the cover's
// colours run through it, its bevels catch the light, the floor gives it back. `glyph` is the number's
// shape with mips: the coarse ones say how far the edge is. Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float hot;        // pointed at or sounding, 0..1
    float pulse;
    float hasArt;
    float dark;
    float lod;        // mip where the cover is about 8 texels wide
    float floorAt;    // where the number stands, 0..1 of the quad
    float bevel;      // mip levels of the glyph the bevel takes
    vec2 itemSize;
    vec2 glossAt;     // 0..1 of the number
    vec4 lightA;
    vec4 lightB;
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D glyph;
#include "tones.glsl"

float shape(vec2 g, float level) {
    vec2 inb = step(vec2(0.0), g) * step(g, vec2(1.0));
    return textureLod(glyph, clamp(g, 0.0, 1.0), level).a * inb.x * inb.y;
}
vec4 glass(vec2 g, vec3 ta, vec3 tb, float soft) {
    float a = soft <= 0.0 ? shape(g, 0.0) : shape(g, soft);
    if (a < 0.004) return vec4(0.0);
    vec2 box = vec2(itemSize.x, itemSize.y * floorAt), e = vec2(exp2(bevel) * 0.55) / box;
    float l1 = bevel, wide = bevel + 1.0;
    vec2 n = vec2(shape(g - vec2(e.x, 0.0), l1) - shape(g + vec2(e.x, 0.0), l1),
                  shape(g - vec2(0.0, e.y), l1) - shape(g + vec2(0.0, e.y), l1));
    float steep = clamp(length(n) * 1.15, 0.0, 1.0);
    vec2 dir = n / max(length(n), 1e-3);                       // points outwards
    float inner = shape(g, wide);
    // What is seen through it: the cover, blurred, bent by the bevel.
    vec2 look = clamp(mix(vec2(0.5), g, 0.85) + dir * steep * 0.30, 0.02, 0.98);
    vec3 plain = mix(ta, tb, look.y);
    vec3 pic = textureLod(source, look, max(lod - 1.1, 0.0)).rgb;
    float pl = max(pic.r, max(pic.g, pic.b));
    vec3 seen = mix(plain * 0.7, mix(pic, toneOf(pic) * (0.25 + 0.75 * pl), 0.55), hasArt);
    float down = g.y;
    float light = mix(1.05, 0.20, smoothstep(0.02, 1.0, down));
    light *= 1.0 + 0.55 * hot + 0.45 * pulse * hot;
    vec3 c = seen * light * mix(1.15, 0.86, dark) + mix(ta, tb, g.x) * (0.05 + 0.10 * hot) * light;
    c = mix(mix(vec3(0.90), c, 0.62), c, dark);
    c += seen * smoothstep(0.35, 1.0, inner) * 0.12 * light;
    // The bevels: white where they face the lamp, the song's second tone underneath.
    float up = max(dot(dir, normalize(vec2(-0.42, -0.90))), 0.0), low = max(dot(dir, normalize(vec2(0.55, 0.83))), 0.0);
    float edge = smoothstep(0.10, 0.75, steep);
    c += vec3(1.0) * pow(up, 2.2) * edge * mix(0.35, 0.62, dark) * mix(1.0, 0.45, down);
    c += tb * pow(low, 2.0) * edge * (0.30 + 0.35 * hot);
    vec2 q = (g - glossAt) * vec2(1.0, box.y / box.x);
    c += (0.30 * edge + 0.12) * hot * exp(-dot(q, q) * 7.0);
    float body = mix(0.90, 0.97, edge);
    return vec4(c, 1.0) * a * body;
}
void main() {
    vec2 uv = qt_TexCoord0;
    vec3 ta, tb;
    float lum;
    if (hasArt > 0.5) tonesOf(source, lod, ta, tb, lum);
    else { ta = toneOf(lightA.rgb); tb = toneOf(lightB.rgb); }
    vec4 col;
    if (uv.y <= floorAt) {
        col = glass(vec2(uv.x, uv.y / floorAt), ta, tb, 0.0);
    } else {
        float deep = (uv.y - floorAt) / (1.0 - floorAt);
        vec2 g = vec2(uv.x, 1.0 - (uv.y - floorAt) / floorAt);
        float fade = (1.0 - deep) * (1.0 - deep);
        col = glass(g, ta, tb, 1.0 + 2.5 * deep) * fade * mix(0.28, 0.40, dark);
    }
    col.rgb += grainAt(gl_FragCoord.xy) / 255.0 * col.a;
    fragColor = max(col, vec4(0.0)) * qt_Opacity;
}
