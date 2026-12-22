#version 440
#extension GL_GOOGLE_include_directive : require

// The sleeve itself: the cover, minus the shards that are in the air. Under them its own ghost
// stays, thinner towards the rim, so the album is always read whole.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

#include "matter.glsl"
layout(binding = 1) uniform sampler2D art;

bool gone(vec2 id, vec2 seat)
{
    vec2 h = homeOf(seat);
    return outline(h) < 0.02 && flightOf(h, hash3(id), 0.0).lift > 0.002;
}

void main()
{
    vec2 h = qt_TexCoord0 * 2.0 - 1.0;
    float edge = outline(h);
    float body = clamp(0.5 - edge * artHalf * unit, 0.0, 1.0);
    vec3 color = texture(art, qt_TexCoord0).rgb;
    float stay = 1.0;

    if (edge < 0.02 && !untouched(h)) {
        vec2 g = qt_TexCoord0 * grid;
        vec2 c0 = floor(g);
        vec2 id = c0, id2 = c0;
        float d1 = 9.0, d2 = 9.0;
        for (int y = -1; y <= 1; ++y)
            for (int x = -1; x <= 1; ++x) {
                vec2 c = c0 + vec2(x, y);
                vec2 to = seedOf(c) - g;
                float d = dot(to, to);
                if (d < d1) { d2 = d1; id2 = id; d1 = d; id = c; }
                else if (d < d2) { d2 = d; id2 = c; }
            }
        vec2 s1 = seedOf(id), s2 = seedOf(id2);
        bool gone1 = gone(id, s1), gone2 = gone(id2, s2);
        float crack = dot(0.5 * (s1 + s2) - g, normalize(s2 - s1)) * 2.0 * artHalf / grid;   // px to the neighbour
        if (gone1)
            stay = gone2 ? 0.0 : clamp(0.5 - crack * unit, 0.0, 1.0);
        else if (gone2)
            stay = clamp(0.5 + crack * unit, 0.0, 1.0);
    }

    float ghost = 0.60 * smoothstep(0.0, 0.20, -edge + 0.03);
    vec3 pale = mix(color, mix(colorA.rgb, colorB.rgb, 0.5), 0.35);
    float alpha = body * mix(ghost, 1.0, stay);
    fragColor = vec4(mix(pale, color, stay) * alpha, alpha) * qt_Opacity;
}
