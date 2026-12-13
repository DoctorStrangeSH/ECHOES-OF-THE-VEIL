shader_type canvas_item;
render_mode unshaded;
uniform float daylight : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec4 art = texture(TEXTURE, UV);
	vec3 day = clamp(pow(art.rgb, vec3(0.68)) * vec3(1.09, 1.035, 0.98)
		+ vec3(0.045, 0.049, 0.048), vec3(0.0), vec3(1.0));
	COLOR = vec4(mix(art.rgb, day, daylight), art.a);
}
