shader_type spatial;
render_mode cull_disabled;

// The low-poly trunk mesh is built only at level startup. Punches modify
// uniforms instead of reconstructing thousands of vertices on the CPU.
uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform float impact_angle = 0.0;

varying float exposed_wood;

void vertex() {
    float angle = atan(VERTEX.z, VERTEX.x);
    float angle_delta = angle - impact_angle;
    float angle_distance = abs(atan(sin(angle_delta), cos(angle_delta)));
    float height = VERTEX.y + 0.775;
    float angular_span = mix(0.32, 0.92, wear);
    float vertical_span = mix(0.115, 0.19, wear);
    float angular = 1.0 - clamp(angle_distance / angular_span, 0.0, 1.0);
    float vertical = 1.0 - clamp(abs(height - 0.22) / vertical_span, 0.0, 1.0);
    float influence = smoothstep(0.0, 1.0, angular) * smoothstep(0.0, 1.0, vertical);
    float indentation = mix(0.11, 0.37, wear) * sqrt(wear) * influence;
    VERTEX.xz *= 1.0 - indentation;
    exposed_wood = clamp(influence * wear * 2.0, 0.0, 1.0);
}

void fragment() {
    vec3 bark = vec3(0.19, 0.12, 0.085);
    vec3 wood = vec3(0.77, 0.49, 0.27);
    ALBEDO = mix(bark, wood, exposed_wood);
    ROUGHNESS = 1.0;
}
