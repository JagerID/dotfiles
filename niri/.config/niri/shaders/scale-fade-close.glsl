vec4 close_color(vec3 coords_geo, vec3 size_geo) {
	float progress = 1.0 - niri_clamped_progress;
	float scale = mix(0.92, 1.0, progress);

	vec2 center = vec2(0.5);
	vec2 scaled = (coords_geo.xy - center) / scale + center;

	if (scaled.x < 0.0 || scaled.y < 0.0 || scaled.x > 1.0 || scaled.y > 1.0) {
		return vec4(0.0);
	}

	vec3 coords_tex = niri_geo_to_tex * vec3(scaled, 1.0);
	vec4 color = texture2D(niri_tex, coords_tex.st);
	return color * progress;
}
