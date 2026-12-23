// Colour of light in «Cristal» and «Materia». Needs room.glsl.
vec3 vivid(vec3 c, float k) { float L = lumOf(c); return max(vec3(L) + (c - L) * k, 0.0); }
// What has no colour of its own in the picture is seen by the light of the room: no grey fog. With a
// grey cover the light is silver too, and nothing changes.
vec3 tinted(vec3 pic, vec3 light)
{
    float top = max(pic.r, max(pic.g, pic.b)), low = min(pic.r, min(pic.g, pic.b));
    return mix(lumOf(pic) * light / max(lumOf(light), 0.004), pic, smoothstep(0.15, 0.60, (top - low) / max(top, 0.002)));
}
// The luminance text really asks of what is behind it. In the dark, the dim ink lets some of the
// background through, and over a pure colour it loses more than over a grey one; by day the limit is
// set by the controls' own colour (3:1), darker than the words.
float inkLum(vec3 c, float lum, float dark)
{
    float top = max(c.r, max(c.g, c.b)), low = min(c.r, min(c.g, c.b));
    return lum * (dark > 0.5 ? mix(0.92, 0.72, (top - low) / max(top, 1e-4)) : 2.1);
}
