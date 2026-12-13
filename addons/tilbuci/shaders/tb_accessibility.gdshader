// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

shader_type canvas_item;
render_mode blend_mix, unshaded;

// Accessibility filters ported from the TilBuci player.
// mode: 0 none, 1 grayscale, 2 contrast, 3 deuteranopia, 4 protanopia,
//       5 tritanopia, 6 unfocus (brightness fallback)
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform int mode : hint_range(0, 6) = 0;
uniform float contrast_amount = 1.8;

void fragment() {
	vec4 source = texture(screen_texture, SCREEN_UV);
	vec3 color = source.rgb;
	if (mode == 1) {
		float gray = dot(color, vec3(0.299, 0.587, 0.114));
		color = vec3(gray);
	} else if (mode == 2) {
		color = clamp((color - 0.5) * contrast_amount + 0.5, 0.0, 1.0);
	} else if (mode == 3) {
		float l = dot(color, vec3(0.43, 0.42, 0.15));
		color = vec3(l + color.r * 0.2, l, l * 0.85 + color.b * 0.15);
	} else if (mode == 4) {
		float l = dot(color, vec3(0.35, 0.45, 0.2));
		color = vec3(l, l * 0.9 + color.g * 0.1, l);
	} else if (mode == 5) {
		float l = dot(color, vec3(0.25, 0.55, 0.2));
		color = vec3(l * 0.9 + color.r * 0.1, l, l);
	} else if (mode == 6) {
		color = color * 0.55;
	}
	COLOR = vec4(color, source.a);
}
