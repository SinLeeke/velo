#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 sourceRect;
    float spectrumBase;
    float maxHeight;
    float gain;
    float bars;
    float glass;
    float flow;
    vec4 colorA;
    vec4 colorB;
    vec4 pop;
    vec4 bins0;
    vec4 bins1;
    vec4 bins2;
    vec4 bins3;
    vec4 bins4;
    vec4 bins5;
    vec4 bins6;
    vec4 bins7;
    vec4 bins8;
    vec4 bins9;
    vec4 bins10;
    vec4 bins11;
};
layout(binding = 1) uniform sampler2D source;

float band(int index)
{
    int i = clamp(index, 0, 47);
    int group = i / 4;
    vec4 values;
    if (group < 4) {
        if (group < 2)
            values = group == 0 ? bins0 : bins1;
        else
            values = group == 2 ? bins2 : bins3;
    } else if (group < 8) {
        if (group < 6)
            values = group == 4 ? bins4 : bins5;
        else
            values = group == 6 ? bins6 : bins7;
    } else {
        if (group < 10)
            values = group == 8 ? bins8 : bins9;
        else
            values = group == 10 ? bins10 : bins11;
    }
    return max(0.0, values[i - group * 4]);
}

float heightFor(float level)
{
    // Drawn as is up to 0.7; above, it bends toward the top (loud passages keep their shape
    // instead of a flat plateau).
    float l = level * gain;
    l = l < 0.7 ? l : 0.7 + 0.3 * (1.0 - exp((0.7 - l) / 0.3));
    return max(3.0, l * maxHeight);
}

float gaussian(float distance, float radius)
{
    float t = distance / radius;
    return max(0.0, (exp(-4.5 * t * t) - 0.011109) / 0.988891);
}

// Two colours of the cover melt along the band; what climbs past the calm range takes the third.
vec3 tint(float x, float climb)
{
    vec3 blend = mix(colorA.rgb, colorB.rgb, 0.5 + 0.5 * sin(6.2831853 * (x / itemSize.x * 1.5 - flow)));
    return mix(blend, pop.rgb, smoothstep(0.50, 0.92, climb));
}

vec3 picture(vec2 at)
{
    vec2 uv = (at - sourceRect.xy) / sourceRect.zw;
    return texture(source, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
}

// Match the existing glass lens: the bend peaks on the rim, with a slight RGB split.
vec4 lens(vec2 px, vec2 normal, float distance, float bevel, float pull)
{
    float edge = 1.0 - smoothstep(0.0, bevel, max(0.0, -distance));
    vec2 bend = -normal * pull * pow(edge, 1.6);
    const float split = 0.12 * 0.35;
    vec3 color = vec3(picture(px + bend * (1.0 + split)).r,
                      picture(px + bend).g,
                      picture(px + bend * (1.0 - split)).b);

    float facing = dot(normal, vec2(-0.543, -0.839));
    float rim = 0.55 * edge * edge * facing * facing;
    color = mix(color, vec3(facing >= 0.0 ? 1.0 : 0.0), rim);
    return vec4(color, 1.0);
}

vec4 drawWave(vec2 px)
{
    float p = px.x * 47.0 / itemSize.x;
    int i = int(floor(p));
    float angle = fract(p) * 3.14159265;
    float a = heightFor(band(i));
    float b = heightFor(band(i + 1));
    float crest = spectrumBase - mix(a, b, 0.5 - 0.5 * cos(angle));
    float slope = (a - b) * sin(angle) * (0.5 * 3.14159265 * 47.0 / itemSize.x);
    vec2 normal = normalize(vec2(slope, -1.0));
    float depth = px.y - crest;
    float distance = depth * -normal.y;
    float line = clamp(1.5 - abs(distance), 0.0, 1.0);
    float tail = clamp(1.0 - depth / 40.0, 0.0, 1.0)
               * clamp(spectrumBase + 0.5 - px.y, 0.0, 1.0);

    if (glass > 0.5) {
        float cover = max(line, clamp(distance + 0.5, 0.0, 1.0) * tail);
        if (cover > 0.0)
            return lens(px, normal, -abs(distance), 9.0, 13.0) * cover;
        return vec4(0.0);
    }

    float halo = 0.35 * gaussian(abs(distance), 10.0);
    float fill = 0.18 * tail * clamp(depth + 0.5, 0.0, 1.0);
    float alpha = 1.0 - (1.0 - 0.90 * line) * (1.0 - halo) * (1.0 - fill);
    return vec4(tint(px.x, (spectrumBase - crest) / maxHeight) * alpha, alpha);
}

vec2 capsuleOffset(vec2 px, float centerX, float xOrigin, float count)
{
    float bandPosition = centerX / max(1.0, count - 1.0) * 47.0;
    int i = int(floor(bandPosition));
    float height = heightFor(mix(band(i), band(i + 1), fract(bandPosition)));
    float topCap = spectrumBase - height + 1.5;
    return vec2(px.x - (xOrigin + 6.0 * centerX),
                px.y - clamp(px.y, topCap, spectrumBase - 1.5));
}

vec4 drawBars(vec2 px)
{
    float count = max(1.0, floor(itemSize.x / 6.0));
    float origin = (itemSize.x - (count - 1.0) * 6.0) * 0.5;
    float i = clamp(floor((px.x - origin) / 6.0 + 0.5), 0.0, count - 1.0);
    float below = px.y - spectrumBase;
    if (below > 0.0) {
        vec2 reflected = vec2(px.x, spectrumBase - below);
        float d = length(capsuleOffset(reflected, i, origin, count)) - 1.5;
        float fade = max(0.0, 1.0 - below / (itemSize.y - spectrumBase));
        float alpha = clamp(0.5 - d, 0.0, 1.0) * fade * 0.20;
        return glass > 0.5 ? vec4(alpha) : vec4(tint(px.x, 0.0) * alpha, alpha);
    }

    vec2 offset = capsuleOffset(px, i, origin, count);
    float distance = length(offset) - 1.5;
    float cover = clamp(0.5 - distance, 0.0, 1.0);
    if (glass > 0.5) {
        if (cover <= 0.0)
            return vec4(0.0);
        vec2 normal = offset / max(0.001, length(offset));
        return lens(px, normal, distance, 1.5, 5.0) * cover;
    }

    // The neighbouring capsules can light the gap even when the nearest bar is short.
    float left = length(capsuleOffset(px, max(i - 1.0, 0.0), origin, count)) - 1.5;
    float right = length(capsuleOffset(px, min(i + 1.0, count - 1.0), origin, count)) - 1.5;
    float glow = 0.30 * gaussian(max(0.0, min(distance, min(left, right))), 6.0);
    float alpha = 0.82 * cover + glow * (1.0 - cover);
    return vec4(tint(px.x, -below / maxHeight) * alpha, alpha);
}

void main()
{
    vec2 px = qt_TexCoord0 * itemSize;
    fragColor = (bars > 0.5 ? drawBars(px) : drawWave(px)) * qt_Opacity;
}
