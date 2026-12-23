// Polished glass of «Cristal»: what it mirrors, and how it keeps quiet where there is text without going
// flat. Needs bubble.glsl, room.glsl, glass_tone.glsl and the samplers sea, artNow and artBefore.
vec3 seaAt(vec2 p) { return texture(sea, clamp(p / area, vec2(0.002), vec2(0.998))).rgb; }
vec3 artAt(vec2 uv, float blur)
{
    uv = fold(uv);
    vec3 c = textureLod(artNow, uv, blur).rgb;
    if (turn < 1.0)
        c = mix(textureLod(artBefore, uv, blur).rgb, c, turn);
    return toLinear(c);
}
// A soft box in the space of the normals: crisp edges, as the lamps of a studio.
float box(vec2 m, vec2 half0, float edge)
{
    vec2 q = smoothstep(half0 + edge, half0 - edge, abs(m));
    return q.x * q.y;
}
// The studio it stands in, looked up by where the surface faces: a window up on the left and a long
// strip low on the right. `e`: softness of their edges.
const vec2 KEY = normalize(vec2(-0.55, -0.83));
vec2 facing(vec3 n) { return vec2(dot(n.xy, vec2(-KEY.y, KEY.x)), dot(n.xy, KEY)); }
float studioWindow(vec2 m, float e)
{
    return box(m - vec2(-0.13, 0.74), vec2(0.20, 0.075), e) + box(m - vec2(0.25, 0.74), vec2(0.14, 0.075), e);
}
float studioStrip(vec2 m, float e) { return box(m - vec2(0.05, -0.90), vec2(0.45, 0.03), e); }

// The finished light. Under text the wall and the glass are drawn again inside what the text allows:
// a longer curve for the glass, so its lights and darks stay apart instead of piling up at the limit,
// and room above it for its edges (`shine`), which are held to the limit exactly.
vec3 finish(vec2 p, vec3 col, vec3 shine, float solid, float q)
{
    if (dark > 0.5) {
        // No light on the wall is so strong that a white icon would be lost on it.
        float L = max(lumOf(col), 1e-5), knee = mix(0.15, 0.24, solid);
        if (L > knee)
            col *= (knee + (L - knee) / (1.0 + (L - knee) / knee)) / L;
        L = max(lumOf(col), 1e-5);
        col = vivid(col, 1.0 + 0.4 * q);           // less light there, so a little more colour
        float limit = inkLum(col, quietLum, dark);
        float glassy = 0.92 * limit * (0.10 + 0.90 * (1.0 - exp(-6.0 * L)));
        float still = limit * (1.0 - exp(-0.22 * L / quietLum)) * 0.85;
        col *= mix(1.0, mix(still, glassy, solid) / L, q);
    }
    col += shine;
    // Nothing clips harshly: the brightest light rolls off to white (before the text's
    // limit, which is the last word).
    col = min(col / (1.0 + max(col - 0.8, 0.0)), 1.0);
    float limit = inkLum(col, quietLum, dark);
    if (dark < 0.5) {
        // By day shadows under the text are lifted, not cut, and by more light and not by white:
        // their drawing and their colour stay.
        float L = max(lumOf(col), 1e-3), x = L / limit;
        if (x < 1.3333)
            col = mix(col, min(col * limit * (1.0 + 0.1055 * x * x * x * x) / L, 1.0), q);
    }
    col = settle(col, q, limit, dark);
    col = settle(col, quiet(p, quietD, 24.0), mix(0.34, 0.20, dark), dark);   // the icon there needs 3:1
    float grain = fract(52.9829189 * fract(dot(p * unit, vec2(0.06711056, 0.00583715)))) - 0.5;
    return toSrgb(clamp(col, 0.0, 1.0)) + grain / 255.0;
}
