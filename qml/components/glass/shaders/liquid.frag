#version 440
// Liquid Glass over the page (the island, the dock): a thick rounded pane. The light of the room
// (`room`, the whole window at low resolution) and what the page shows under it (`page`, a capture
// of the region with alpha and mipmaps) are bent inwards at the rim and frosted in the middle.
// The luminance of what comes through is bounded, so ink on it reads over a white cover too.
// Light catches the top left edge; the song's colours leave through the bottom. Nothing is drawn
// all the way round. One quad. All lengths are item pixels. Compile with scripts/build_shaders.ps1.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float band;        // width of the bevel
    float bend;        // pull at the very rim, px
    float blur;        // frost in the middle, px
    float dark;
    float cap;         // bound of what comes through (sRGB luma)
    float tintAlpha;
    float strength;    // of the light on the rim
    float hasPage;
    float lod;
    vec2 itemSize;
    vec4 inRoom;       // the pane in the room texture (uv x, y, w, h)
    vec4 inPage;       // the pane in the page texture
    vec4 tint;
    vec4 lightA;
    vec4 lightB;
    vec4 glint;        // x, y: where the pointer is; z: how much; w: its reach
};
layout(binding = 1) uniform sampler2D room;
layout(binding = 2) uniform sampler2D page;

float roundBox(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
vec3 lay(vec3 under, vec3 c, float a) { return mix(under, c, clamp(a, 0.0, 1.0)); }

vec3 through(vec2 px, float spread) {
    vec2 uv = px / itemSize;
    vec3 col = texture(room, clamp(inRoom.xy + uv * inRoom.zw, vec2(0.002), vec2(0.998))).rgb;
    if (hasPage < 0.5) return col;
    vec4 sum = vec4(0.0);
    float a = 0.6;
    for (int i = 0; i < 14; ++i) {
        a += 2.39996;
        float r = spread * sqrt((float(i) + 0.5) / 14.0);
        vec2 q = (px + r * vec2(cos(a), sin(a))) / itemSize;
        sum += textureLod(page, inPage.xy + q * inPage.zw, lod * clamp(spread / max(blur, 1.0), 0.0, 1.0));
    }
    sum /= 14.0;
    return sum.rgb + col * (1.0 - sum.a);
}

void main() {
    vec2 px = qt_TexCoord0 * itemSize, h = itemSize * 0.5, p = px - h;
    float r = min(radius, min(h.x, h.y));
    float d = roundBox(p, h, r);
    float cover = clamp(0.5 - d, 0.0, 1.0);
    if (cover <= 0.0) { fragColor = vec4(0.0); return; }
    vec2 e = vec2(1.0, 0.0);
    float rf = min(max(r, band), min(h.x, h.y));
    vec2 n = normalize(vec2(roundBox(p + e.xy, h, rf) - roundBox(p - e.xy, h, rf), roundBox(p + e.yx, h, rf) - roundBox(p - e.yx, h, rf)) + 1e-5);
    float edge = 1.0 - smoothstep(0.0, band, -d);
    // The bevel: it pulls the picture in, and there the glass is clear.
    vec2 pull = -n * bend * pow(edge, 1.7);
    float spread = mix(blur, 1.5, edge * edge);
    vec3 col = through(px + pull, spread);
    // The faint split of the colours along the bend.
    float split = 0.10 * edge;
    if (split > 0.01) {
        col.r = mix(col.r, through(px + pull * (1.0 + 2.2 * split), spread).r, 0.8);
        col.b = mix(col.b, through(px + pull * (1.0 - 2.2 * split), spread).b, 0.8);
    }
    float grey = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = max(mix(vec3(grey), col, 1.45), 0.0);
    // Bounded, softly: the middle carries the ink, the rim may show more.
    float bound = cap * (1.0 + 1.1 * edge * edge);
    float L = max(dot(col, vec3(0.2126, 0.7152, 0.0722)), 1e-4);
    if (dark > 0.5) col *= bound * (1.0 - exp(-L / bound)) / L;
    else col = vec3(1.0) - (vec3(1.0) - col) * (bound * (1.0 - exp(-(1.0 - L) / bound)) / max(1.0 - L, 1e-4));
    col = lay(col, tint.rgb, tintAlpha * mix(1.0, 0.55, edge));

    float along = px.x / itemSize.x, fall = px.y / itemSize.y;
    vec3 white = vec3(1.0), song = mix(lightA.rgb, lightB.rgb, along);
    float facing = dot(n, normalize(vec2(-0.42, -0.91)));
    float up = max(facing, 0.0), down = max(-facing, 0.0);
    // Volume: the sky on its upper half, the song's light rising through its foot.
    col = lay(col, white, exp(-px.y / 30.0) * mix(0.10, 0.045, dark) * strength);
    col = lay(col, song, exp(-(itemSize.y - px.y) / 26.0) * mix(0.10, 0.13, dark) * strength);
    // The thickness: a soft second reflection just inside the lit edge.
    col = lay(col, white, exp(-pow((d + 4.0) / 2.2, 2.0)) * up * up * mix(0.30, 0.10, dark) * strength);
    // Under the pointer the glass gathers light.
    float far = length(px - glint.xy) / max(glint.w, 1.0);
    col = lay(col, mix(song, white, 0.35), glint.z * exp(-far * far * 2.2) * mix(0.14, 0.10, dark));
    // The edge itself.
    float line = 1.0 - smoothstep(0.35, 1.25, abs(d + 0.75));
    float rake = mix(1.0, 0.35, smoothstep(0.0, 0.8, along));
    col = lay(col, white, line * (0.05 + up * up * rake * mix(0.70, 0.42, dark)) * strength);
    col = lay(col, song, line * down * down * mix(0.35, 0.40, dark) * mix(0.35, 1.0, along) * strength);
    if (dark < 0.5) col = lay(col, lightA.rgb * 0.35, line * (0.10 + 0.16 * down));
    fragColor = vec4(col, 1.0) * (cover * qt_Opacity);
}
