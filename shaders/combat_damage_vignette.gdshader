shader_type canvas_item;

// The screen remains readable in the middle; red grows stronger at the edges.
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    vec2 p = (UV - vec2(0.5)) * vec2(1.45, 1.0);
    float vignette = smoothstep(0.12, 0.68, length(p));
    float opacity = intensity * mix(0.15, 0.92, vignette);
    COLOR = vec4(0.86, 0.028, 0.045, opacity);
}
