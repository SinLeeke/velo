// The light of the room in «Cristal» and «Materia»: the cover's picture, huge and out of focus,
// under two of its colours that flow into each other. Linear light.
// Needs glass.glsl, room.glsl, glass_tone.glsl and the samplers artNow and artBefore.
const mat3 toLms = mat3(0.4122214708, 0.2119034982, 0.0883024619, 0.5363325363, 0.6806995451, 0.2817188376, 0.0514459929, 0.1073969566, 0.6299787005);
const mat3 fromLms = mat3(4.0767416621, -1.2684380046, -0.0041960863, -3.3077115913, 2.6097574011, -0.7034186147, 0.2309699292, -0.3413193965, 1.707614701);
// Two colours meet without mud: the mix is made in the cone space OKLab is built on.
vec3 blend(vec3 a, vec3 b, float t)
{
    vec3 m = mix(pow(max(toLms * a, 0.0), vec3(1.0 / 3.0)), pow(max(toLms * b, 0.0), vec3(1.0 / 3.0)), t);
    return max(fromLms * (m * m * m), 0.0);
}

// Light through moving glass: a web of bright threads, where two folded waves meet.
float web(vec2 p, float t)
{
    p += 0.55 * sin(p.yx * 1.3 + vec2(t, -0.8 * t));
    p += 0.35 * sin(p.yx * 2.3 + vec2(-1.3 * t, t) + 1.7);
    float a = 1.0 - abs(sin(p.x + 0.7 * p.y)), b = 1.0 - abs(sin(1.3 * p.y - 0.6 * p.x + 2.0));
    float c = max(a, b) + 0.35 * a * b;
    return c * c * c * c * c;
}

// `light` is the colour that falls on this spot, whatever its level.
vec3 roomLight(vec2 p, out vec3 light)
{
    float h = halfSide();
    float swell = music.w * wake, voice = music.y * wake, bass = beat.y * wake;
    // Currents.
    vec2 q = (p - centre()) / h * 0.62;
    float t = TAU * flow;
    float amp = 0.62, f = 1.0;
    for (int i = 0; i < 4; ++i) {
        q += amp * sin(f * q.yx + vec2(t * (0.55 + 0.2 * float(i)), -t * 0.8) + float(i) * vec2(1.7, 2.9));
        amp *= 0.62;
        f *= 1.65;
    }
    float hue = 0.5 + 0.5 * sin(q.x * 1.1 + q.y * 0.5 + 0.8);
    float mass = 0.5 + 0.5 * sin(q.y * 1.35 - q.x * 0.4 + t * 0.5);
    float crest = 0.5 + 0.5 * sin(q.x * 2.2 + q.y * 1.6 - t);
    vec3 a = toLinear(colorA.rgb), b = toLinear(colorB.rgb);
    light = vivid(blend(a, b, smoothstep(0.12, 0.88, hue)), 1.2);

    vec2 uv = fold(wallUv(p));
    vec3 pic = hasArt > 0.5 ? vivid(toLinear(mix(textureLod(artBefore, uv, 4.5).rgb, textureLod(artNow, uv, 4.5).rgb, turn)), 1.5) : light;
    pic = tinted(pic, light);

    float near = exp(-max(roundBox(p - centre(), vec2(h), corner), 0.0) / (h * (0.75 + 0.7 * swell)));
    vec3 sea;
    if (dark > 0.5) {
        // A dark room: light only where the masses gather and around the cover.
        float level = 0.014 + (0.80 + 0.70 * swell) * mass * mass * mass + 1.05 * near * (0.40 + 0.9 * bass) * (0.4 + 0.6 * mass)
                    + 0.35 * voice * crest * crest * mass;
        sea = mix(light, pic * 1.6 + light * 0.25, 0.45) * level;
    } else {
        // Daylight on a wall is never neon, whatever the cover's veil is.
        vec3 paper = toLinear(mix(ground.rgb, vec3(1.0), 0.55));
        float top = max(paper.r, max(paper.g, paper.b)), low = min(paper.r, min(paper.g, paper.b));
        paper = vivid(paper, min(1.0, 0.42 * top / max(top - low, 0.01)));
        float level = 0.20 + (0.45 + 0.25 * swell) * mass + 0.25 * near * (0.4 + bass) + 0.2 * voice * crest;
        sea = mix(paper, paper * mix(light, pic, 0.35) * 1.5, clamp(level, 0.0, 1.0));
    }
    return sea;
}
