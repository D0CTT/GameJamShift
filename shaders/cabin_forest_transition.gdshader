shader_type spatial;
render_mode diffuse_burley;

// +Z goes from the cabin toward the level-1 forest. Begin the dark tunnel
// before the level-2 boundary so it is clearly visible at the arrival point.
uniform vec4 base_color : source_color = vec4(0.63, 0.73, 0.82, 1.0);
varying float world_z;

void vertex() {
    world_z = (MODEL_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
    float darkness = smoothstep(2.1, 11.0, world_z);
    vec3 cold = mix(vec3(1.0), vec3(0.64, 0.75, 0.93), darkness);
    ALBEDO = base_color.rgb * cold * mix(1.0, 0.11, darkness);
    ROUGHNESS = 1.0;
    METALLIC = 0.0;
    SPECULAR = 0.20;
}
