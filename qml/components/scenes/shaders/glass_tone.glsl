// Colour of light in «Cristal» and «Materia». Needs room.glsl.
vec3 vivid(vec3 c, float k) { float L = lumOf(c); return max(vec3(L) + (c - L) * k, 0.0); }
// What has no colour of its own in the picture is seen by the light of the room: no grey fog. With a
// grey cover the light is silver too, and nothing changes.
vec3 tinted(vec3 pic, vec3 light)
{
    float top = max(pic.r, max(pic.g, pic.b)), low = min(pic.r, min(pic.g, pic.b));
    return mix(lumOf(pic) * light / max(lumOf(light), 0.004), pic, smoothstep(0.15, 0.60, (top - low) / max(top, 0.002)));
}
