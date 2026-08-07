// Custom Ghostty Shader: applies
// light white overlay (#FFFFFF fill, 87% surface opacity)
// when unfocused
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 col = texture(iChannel0, fragCoord / iResolution.xy);
    if (iFocus == 0) {
        col.rgb = mix(col.rgb, vec3(1.0), 0.13);
    }
    fragColor = col;
}
