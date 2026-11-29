shader_type canvas_item;
render_mode unshaded, blend_mix;

// 1:1 native-pixel modular GPU port of patch-gg/pixelfx weather/aurora.js (MIT).
// Evaluates all 3 folding curtains, tiling 256x128 FBM field (field_tex),
// exact PROF(v) burning hem + 3px skirt, 5px soft bloom, 7-step posterized
// Green->Mid->Violet palette, 4x4 Bayer dithering, and bright vertical ray
// strands at exact 1:1 viewport pixel resolution with zero per-frame CPU cost.

uniform sampler2D field_tex : filter_linear, repeat_enable;
uniform vec2 view_size = vec2(754.0, 496.0);
uniform float time_sec = 0.0;
uniform float cam_x = 0.0;
uniform float max_curtain_y = 350.0;
uniform float intensity = 1.0;

const float LOOP_D = 12.0;
const float CURTAIN_PARALLAX = 0.09;

// Exact aurora.js Green palette G[0..6]
const vec3 G0 = vec3(0.0314, 0.1020, 0.1176); // #081a1e
const vec3 G1 = vec3(0.0510, 0.2275, 0.2118); // #0d3a36
const vec3 G2 = vec3(0.0745, 0.4000, 0.3059); // #13664e
const vec3 G3 = vec3(0.1216, 0.6275, 0.4157); // #1fa06a
const vec3 G4 = vec3(0.2471, 0.8471, 0.5569); // #3fd88e
const vec3 G5 = vec3(0.6039, 0.9686, 0.7490); // #9af7bf
const vec3 G6 = vec3(0.9020, 1.0000, 0.9412); // #e6fff0

// Exact aurora.js Upper Violet palette U[0..6]
const vec3 U0 = vec3(0.0706, 0.0431, 0.1647); // #120b2a
const vec3 U1 = vec3(0.1490, 0.0863, 0.3098); // #26164f
const vec3 U2 = vec3(0.2549, 0.1255, 0.5412); // #41208a
const vec3 U3 = vec3(0.4157, 0.2039, 0.7529); // #6a34c0
const vec3 U4 = vec3(0.6118, 0.3843, 0.9098); // #9c62e8
const vec3 U5 = vec3(0.8235, 0.7059, 1.0000); // #d2b4ff
const vec3 U6 = vec3(0.9647, 0.9333, 1.0000); // #f6eeff

float bayer4(vec2 px) {
	int x = int(px.x) & 3;
	int y = int(px.y) & 3;
	int idx = (y << 2) | x;
	int v = 0;
	if (idx == 0) v = 0;
	else if (idx == 1) v = 8;
	else if (idx == 2) v = 2;
	else if (idx == 3) v = 10;
	else if (idx == 4) v = 12;
	else if (idx == 5) v = 4;
	else if (idx == 6) v = 14;
	else if (idx == 7) v = 6;
	else if (idx == 8) v = 3;
	else if (idx == 9) v = 11;
	else if (idx == 10) v = 1;
	else if (idx == 11) v = 9;
	else if (idx == 12) v = 15;
	else if (idx == 13) v = 7;
	else if (idx == 14) v = 13;
	else v = 5;
	return (float(v) + 0.5) / 16.0;
}

vec3 pick_g(int lv) {
	if (lv <= 0) return G0;
	if (lv == 1) return G1;
	if (lv == 2) return G2;
	if (lv == 3) return G3;
	if (lv == 4) return G4;
	if (lv == 5) return G5;
	return G6;
}

vec3 pick_u(int lv) {
	if (lv <= 0) return U0;
	if (lv == 1) return U1;
	if (lv == 2) return U2;
	if (lv == 3) return U3;
	if (lv == 4) return U4;
	if (lv == 5) return U5;
	return U6;
}

float sample_field(float u, float v) {
	// Hardware bilinear tiling over exact baked 256x128 FBM field
	return texture(field_tex, vec2((u + 0.5) / 256.0, (v + 0.5) / 128.0)).r;
}

// Exact aurora.js PROF(v) + below-hem 3px glow skirt
float eval_prof(float v, float h) {
	if (v < 0.0) {
		return max(0.0, 0.45 + v * h * 0.16);
	}
	if (v > 1.0) {
		return 0.0;
	}
	if (v < 0.035) {
		return 2.6;
	}
	if (v < 0.22) {
		return 1.15 - v;
	}
	return pow(1.0 - v, 1.5) * 0.9;
}

float cyc(float t, float cycles, float ph) {
	return (TAU * cycles * t) / LOOP_D + ph;
}

// Accumulates one modular folding curtain into (raw_I, raw_HV, bloom_BL, ray_alpha/rgb)
void eval_curtain(
	vec2 px,
	float t,
	float breath,
	float fast,
	float slow,
	float scroll_x,
	int n,
	float base_y,
	float long_amp,
	float long_lam,
	float long_ph,
	float amp,
	float lam,
	float fold_amp,
	float flam,
	float c_height,
	float c_k,
	float rip,
	float c0,
	float c1,
	float c2,
	float hue_off,
	int ds_range,
	inout float sum_i,
	inout float sum_hv,
	inout float sum_bl,
	inout vec3 ray_col,
	inout float ray_a,
	inout bool hit_hem_spark
) {
	// Fast vertical bounding reject
	float y_low = base_y + long_amp + amp + rip + 10.0;
	float y_high = base_y - long_amp - amp - rip - c_height * 1.55 - 10.0;
	if (px.y > y_low || px.y < y_high) {
		return;
	}

	float fn = float(n);
	float ph0 = cyc(t, c0, fn * 2.0);
	float ph1 = cyc(t, c1, fn * 1.7);
	float ph2 = cyc(t, c2, fn);
	float ph_rip = cyc(t, 7.0, fn);
	float row_r1 = 10.0 + fn * 30.0;
	float row_r2 = 50.0 + fn * 13.0;
	float row_p  = 80.0 + fn * 9.0;

	for (int dsi = -29; dsi <= 29; dsi++) {
		if (dsi < -ds_range || dsi > ds_range) {
			continue;
		}
		float s = px.x + float(dsi);
		float sw = s + scroll_x;
		float sx = s + fold_amp * sin((TAU * sw) / flam + ph0) + 5.0 * sin((TAU * sw) / 64.0 + ph2);
		float dx = abs(sx - px.x);
		if (dx >= 5.5) {
			continue;
		}

		float hem = (
			base_y
			+ long_amp * sin((TAU * sw) / long_lam + long_ph)
			+ amp * sin((TAU * sw) / lam + ph1)
			+ rip * sin((TAU * sw) / 23.0 - ph_rip)
		);
		if (px.y > hem + 8.5 || px.y < hem - c_height * 1.55 - 6.0) {
			continue;
		}

		float r1 = clamp((sample_field(sw * 5.0 - fast + fn * 40.0, row_r1) - 0.42) * 3.1, 0.0, 1.0);
		float patch = sample_field(sw * 0.7 + slow + fn * 17.0, row_p);
		// Natural drifting sky gaps so ribbons part instead of forming one solid wall
		float ribbon_env = smoothstep(-0.22, 0.48, sin(sw * 0.0082 + fn * 2.35));
		float patch_env = smoothstep(0.36, 0.74, patch);
		float k = c_k * breath * ribbon_env * (0.16 + 0.84 * r1) * (0.12 + 1.55 * patch_env);
		if (k < 0.012) {
			continue;
		}

		float r2 = clamp((sample_field(sw * 4.3 + fast * 0.7 + fn * 90.0, row_r2) - 0.35) * 3.0, 0.0, 1.0);
		float h = c_height * (0.45 + 0.75 * r2) * (0.75 + 0.5 * patch);
		float inv_h = 1.0 / max(h, 1.0);
		float v = (hem - px.y - 0.5) * inv_h;

		// Center pixel contribution (exact linear splat matching aurora.js 0.5-step integral)
		if (dx < 1.0) {
			float wc = 1.0 - dx;
			float pr = eval_prof(v, h);
			if (pr > 0.0) {
				float val = k * wc * pr;
				sum_i += val;
				sum_hv += val * clamp(v + hue_off, 0.0, 1.0);
			}

			// Bright vertical ray strand peak (exact aurora.js lines 98-105 & 125)
			if (dx < 0.55 && r1 > 0.75 && k > 0.25) {
				float r1_l = clamp((sample_field((sw - 1.0) * 5.0 - fast + fn * 40.0, row_r1) - 0.38) * 3.2, 0.0, 1.0);
				float r1_r = clamp((sample_field((sw + 1.0) * 5.0 - fast + fn * 40.0, row_r1) - 0.38) * 3.2, 0.0, 1.0);
				if (r1 >= r1_l && r1 >= r1_r) {
					float r_hem = floor(hem - 1.0);
					float r_h = h * 0.9;
					float r_k = min(0.85, k * 0.9);
					if (abs(px.y - r_hem) < 0.5) {
						hit_hem_spark = true;
					} else if (px.y < r_hem && px.y > r_hem - r_h) {
						float u_ray = (r_hem - px.y) / max(r_h, 1.0);
						vec3 rc = u_ray < 0.35 ? G5 : (u_ray < 0.6 ? mix(G5, U5, 0.5) : U5);
						float ra = clamp(r_k * pow(1.0 - u_ray, 1.3), 0.0, 1.0);
						float na = ra + ray_a * (1.0 - ra);
						if (na > 0.001) {
							ray_col = (rc * ra + ray_col * ray_a * (1.0 - ra)) / na;
							ray_a = na;
						}
					}
				}
			}
		}

		// Soft 5px box-bloom contribution (horizontal box [-5..5] x 3-tap vertical [-4, 0, +4])
		float pr_b = (
			eval_prof((hem - (px.y - 4.0) - 0.5) * inv_h, h) +
			eval_prof(v, h) * 2.0 +
			eval_prof((hem - (px.y + 4.0) - 0.5) * inv_h, h)
		) * 0.25;
		sum_bl += (k * pr_b) / 11.0;
	}
}

void fragment() {
	vec2 px = floor(UV * view_size);
	if (px.y > max_curtain_y) {
		COLOR = vec4(0.0);
	} else {
		float t = mod(time_sec, LOOP_D);
		float breath = 0.75 + 0.25 * sin(cyc(t, 1.0, -1.2));
		float fast = (256.0 * 2.0 * t) / LOOP_D;
		float slow = (256.0 * t) / LOOP_D;
		float scroll_x = cam_x * CURTAIN_PARALLAX;
		float k_scale = max(intensity, 0.35);

		float sum_i = 0.0;
		float sum_hv = 0.0;
		float sum_bl = 0.0;
		vec3 ray_col = vec3(0.0);
		float ray_a = 0.0;
		bool hit_hem_spark = false;

		// Curtain 0 (high violet-emerald back veil)
		eval_curtain(
			px, t, breath, fast, slow, scroll_x, 0,
			80.0, 15.0, 680.0, 0.4, 9.0, 210.0, 14.0, 150.0, 56.0, 0.52 * k_scale, 1.6,
			1.0, 1.0, 2.0, 0.35, 24,
			sum_i, sum_hv, sum_bl, ray_col, ray_a, hit_hem_spark
		);

		// Curtain 1 (main hero folding green-to-violet curtain)
		eval_curtain(
			px, t, breath, fast, slow, scroll_x, 1,
			164.0, 24.0, 760.0, 1.8, 13.0, 250.0, 19.0, 165.0, 102.0, 1.32 * k_scale, 2.4,
			1.0, 2.0, 3.0, 0.0, 29,
			sum_i, sum_hv, sum_bl, ray_col, ray_a, hit_hem_spark
		);

		// Curtain 2 (delicate low wisps above skyline)
		eval_curtain(
			px, t, breath, fast, slow, scroll_x, 2,
			236.0, 10.0, 560.0, 3.3, 6.0, 150.0, 10.0, 110.0, 28.0, 0.34 * k_scale, 1.4,
			2.0, 1.0, 3.0, 0.0, 20,
			sum_i, sum_hv, sum_bl, ray_col, ray_a, hit_hem_spark
		);

		float raw = sum_i;
		float k_light = sum_bl > 0.015 ? min(0.4, sum_bl * 0.6) : 0.0;
		vec3 light_col = G4;
		vec3 core_col = vec3(0.0);
		float core_a = 0.0;

		if (raw >= 0.03) {
			float e = (raw * 1.5) / (1.0 + raw * 1.5);
			float v = sum_hv / raw;
			float bay = bayer4(px);
			float th = e > 0.45 ? bay * 0.06 : 0.0;
			int lv = 1;
			if (e > 0.86 + th) lv = 6;
			else if (e > 0.72 + th) lv = 5;
			else if (e > 0.56 + th) lv = 4;
			else if (e > 0.40 + th) lv = 3;
			else if (e > 0.24) lv = 2;
			if (v > 0.35) {
				lv = min(lv, 5);
			}

			vec3 g_lv = pick_g(lv);
			vec3 u_lv = pick_u(lv);
			vec3 c_lv = v < 0.3 ? g_lv : (v < 0.5 ? mix(g_lv, u_lv, 0.5) : u_lv);

			if (lv >= 3) {
				float raw_a = clamp((e - 0.3) * 2.2, 0.0, 1.0);
				if (lv < 5) {
					core_col = c_lv;
					core_a = raw_a;
				} else if (raw_a >= 1.0 || raw_a > bay) {
					core_col = c_lv;
					core_a = 1.0;
				}
				light_col = v < 0.4 ? G4 : U4;
				k_light += e * 0.28;
			} else {
				light_col = v < 0.3 ? G4 : (v < 0.5 ? mix(G4, U4, 0.5) : U4);
				k_light += e * 0.72;
			}
		}

		// Composite posterized curtain core + soft bloom veil
		float out_a = clamp(core_a + k_light * 0.82, 0.0, 1.0);
		vec3 out_rgb = out_a > 0.001
			? clamp((core_col * core_a + light_col * k_light) / out_a, vec3(0.0), vec3(1.0))
			: vec3(0.0);

		// Composite fine vertical ray strands + G6 hem spark on top
		if (ray_a > 0.001) {
			float na = ray_a + out_a * (1.0 - ray_a);
			if (na > 0.001) {
				out_rgb = (ray_col * ray_a + out_rgb * out_a * (1.0 - ray_a)) / na;
				out_a = na;
			}
		}
		if (hit_hem_spark) {
			out_rgb = G6;
			out_a = 1.0;
		}

		COLOR = vec4(out_rgb, clamp(out_a * clamp(intensity, 0.25, 1.0), 0.0, 1.0));
	}
}
