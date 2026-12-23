#version 440
// The room of the library: a dark stage and one lamp behind whatever stands on it (`focus`), made
// of the song's two colours, which drift, fold and melt into each other. Everything else falls to
// black; under `floorY` a polished floor gives the light back. It breathes with the bass (`pulse`).
// Light is added in linear light. `phase` runs 0..2pi and every motion is a whole number of turns
// of it: the loop is seamless. Drawn into a small half-float layer and scaled up by lavafinish.frag.
// Text keeps >= 4.5:1: the luminance bends softly under `lum` (a floor in light mode), and only
// around the focus, where covers stand and no small text lies, it may reach `open`.
// Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float aspect;     // width / height
    float dark;       // 1 = dark theme, 0 = light
    float lum;        // luminance bound under text
    float open;       // luminance bound at the heart of the lamp
    float amount;     // the dimmer (0-1)
    float gold;       // 0-1: how much the light is a yellow
    float pulse;      // the music's bass, smoothed (0-1)
    float floorY;     // the horizon, in uv
    float floorAmt;   // 0 = no floor
    float beam;       // the spotlights over the stage (0-1)
    float sway;       // they follow what comes to the front (window heights)
    vec4 spot;        // the lamp: centre (uv), half extents (in window heights)
    vec4 ground;
    vec4 c0;
    vec4 c1;
};
vec3 toLinear(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c)); }
vec3 toSrgb(vec3 l) { return mix(l * 12.92, 1.055 * pow(max(l, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), l)); }
float luma(vec3 l) { return dot(l, vec3(0.2126, 0.7152, 0.0722)); }
float lamp(vec2 d) { float k = 1.0 / (1.0 + dot(d, d)); return k * k; }

vec3 A, B;
// A spotlight from the rigging down to the front of the stage: a soft cone, brightest near its lamp.
float cone(vec2 p, vec2 from, vec2 to, float wide) {
    vec2 dir = normalize(to - from), v = p - from;
    float along = dot(v, dir), across = abs(v.x * dir.y - v.y * dir.x), w = wide * (0.25 + along);
    return exp(-across * across / (w * w)) * smoothstep(0.0, 0.25, along) * exp(-0.85 * along);
}
// xyz: the light at p; heart: how close to the middle of the lamp.
vec3 lightAt(vec2 p, out float heart) {
    float t = phase;
    vec2 w = p + 0.11 * vec2(sin(p.y * 3.4 + 2.0 * t + 0.7), cos(p.x * 2.9 - 3.0 * t));
    w += 0.055 * vec2(sin(w.y * 6.9 - 4.0 * t + 2.0), cos(w.x * 5.8 + 3.0 * t + 1.0));
    float grow = 1.0 + 0.16 * pulse;
    vec2 fc = vec2(spot.x * aspect, spot.y);
    vec2 d = (w - fc) / (spot.zw * grow);
    heart = exp(-0.85 * dot(d, d));
    // The two colours trade places inside the lamp, in slow folds.
    float fold = 0.5 + 0.5 * sin(d.x * 1.9 + 1.3 * sin(d.y * 1.7 - 2.0 * t) + 3.0 * t);
    vec3 light = 1.35 * lamp(d) * mix(A, B, smoothstep(0.12, 0.88, fold));
    // Two far lamps, dim: the room is never one flat hole of black.
    vec2 q0 = vec2(aspect * (0.90 + 0.08 * cos(t + 2.0)), 0.04 + 0.10 * sin(2.0 * t + 0.3));
    vec2 q1 = vec2(aspect * (0.10 + 0.08 * sin(2.0 * t + 4.0)), 0.98 + 0.06 * cos(t + 0.8));
    light += 0.34 * lamp((w - q0) / (0.36 * grow)) * mix(B, A, 0.15);
    light += 0.26 * lamp((w - q1) / (0.34 * grow)) * mix(A, B, 0.20);
    if (beam > 0.0) {
        vec2 to = vec2(fc.x + sway, spot.y + spot.w * 0.55);
        float b0 = cone(p, vec2(fc.x - 0.62 + 0.05 * sin(2.0 * t), -0.34), to + vec2(0.05, 0.0), 0.115);
        float b1 = cone(p, vec2(fc.x + 0.66 + 0.05 * cos(3.0 * t), -0.34), to - vec2(0.05, 0.0), 0.100);
        float b2 = cone(p, vec2(fc.x + 0.5 * sway, -0.45), to, 0.21);
        float all = beam * (1.0 + 0.4 * pulse);
        light += all * (1.05 * b0 * mix(A, B, 0.15) + 0.95 * b1 * mix(B, A, 0.15) + 0.55 * b2 * mix(A, B, 0.5));
        heart = max(heart, min(1.0, all * 0.50 * max(b0, b1)));
    }
    return light;
}

void main() {
    vec2 p = vec2(qt_TexCoord0.x * aspect, qt_TexCoord0.y);
    A = toLinear(c0.rgb); B = toLinear(c1.rgb);
    float body = max(luma(A) * 0.5 + luma(B) * 0.5, 0.05);
    float heart, h2;
    vec3 light = lightAt(p, heart);
    if (floorAmt > 0.0) {
        float down = p.y - floorY;
        vec3 back = lightAt(vec2(p.x, floorY - down * 1.5), h2) * 0.50 * exp(-max(down, 0.0) * 4.2);
        // Polished where the light falls; away from it the edge of the floor is lost in the dark.
        float aside = max(abs(p.x - spot.x * aspect) / spot.z - 0.9, 0.0);
        float under = smoothstep(-0.012, 0.030, down) * floorAmt * exp(-1.3 * aside * aside);
        light = mix(light, back, under);
        heart = mix(heart, h2 * 0.35, under);
    }
    light *= amount * (1.0 + 0.35 * pulse);
    float low = lum * mix(1.0, 0.55, gold * dark);
    float bound = mix(low, open, heart);
    vec3 g = toLinear(ground.rgb), col;
    if (dark > 0.5) {
        // Air and heart apart: the air dies quickly into black, the heart keeps its body. That
        // distance is the depth of the room.
        float k = luma(light) / body, G = luma(g);
        float air = max(low - G, 1e-4) * (1.0 - exp(-1.5 * pow(k, 1.7)));
        float core = max(open - low, 0.0) * pow(heart, 1.4) * min(k, 1.15);
        float to = G + air + core;
        col = mix(g, light, smoothstep(0.0, 0.25, k));
        col *= to / max(luma(col), 1e-5);
        // A yellow that dims in place turns to mud. A flame does not: as it cools it goes through
        // amber and ember to black, so that is the way down for a warm light.
        float cold = 1.0 - smoothstep(0.0, open * 0.75, to);
        vec3 ember = col * mix(vec3(1.0), vec3(1.22, 0.66, 0.20), cold);
        ember *= to * mix(1.0, 0.72, cold) / max(luma(ember), 1e-5);
        col = mix(col, ember, gold);
    } else {
        float k = min(1.0, luma(light) / body);
        vec3 tint = light / max(max(light.r, light.g), max(light.b, 1e-4));
        col = g * mix(vec3(1.0), tint, 0.85 * k);
        float L = luma(col), G = luma(g), room = max(G - bound, 1e-4);
        float to = G - room * (1.0 - exp(-(G - L) / room));
        col += (to - L) / max(1.0 - L, 1e-4) * (vec3(1.0) - col);
    }
    fragColor = vec4(toSrgb(clamp(col, 0.0, 1.0)), 1.0) * qt_Opacity;
}
