#version 440
// One frame of a strip, with the two things the strips leave open: the mouth (from the atlas, over
// skin only, so a wing or a mic in front hides it) and the key colours, painted with the song's.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cell;         // side of a frame, px
    float frames;
    float frame;
    float mirror;       // 1 = facing left
    vec4 mouth;         // x, y of its top middle in the frame; column, row in the atlas (x < 0 = none)
    vec4 lips;          // atlas cell w, h; columns, rows
    vec4 pop;
    vec4 popDeep;
    vec4 popLight;
};
layout(binding = 1) uniform sampler2D strip;
layout(binding = 2) uniform sampler2D mouths;

bool is(vec3 c, float r, float g, float b) { return all(lessThan(abs(c - vec3(r, g, b) / 255.0), vec3(0.006))); }

void main() {
    vec2 p = min(floor(qt_TexCoord0 * cell), cell - 1.0);
    if (mirror > 0.5)
        p.x = cell - 1.0 - p.x;
    vec4 c = texture(strip, vec2((frame * cell + p.x + 0.5) / (frames * cell), (p.y + 0.5) / cell));
    if (c.a > 0.5) {
        vec2 m = p - vec2(mouth.x - floor(lips.x * 0.5), mouth.y);
        if (mouth.x >= 0.0 && m.x >= 0.0 && m.y >= 0.0 && m.x < lips.x && m.y < lips.y
                && (is(c.rgb, 185.0, 235.0, 255.0) || is(c.rgb, 237.0, 249.0, 255.0)
                    || is(c.rgb, 140.0, 205.0, 235.0) || is(c.rgb, 205.0, 234.0, 247.0))) {
            vec4 k = texture(mouths, (mouth.zw * lips.xy + m + 0.5) / (lips.xy * lips.zw));
            c = mix(c, k, step(0.5, k.a));
        } else if (is(c.rgb, 255.0, 0.0, 255.0))
            c = pop;
        else if (is(c.rgb, 160.0, 0.0, 160.0))
            c = popDeep;
        else if (is(c.rgb, 255.0, 160.0, 255.0))
            c = popLight;
    }
    fragColor = c * qt_Opacity;
}
