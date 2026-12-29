extends Node3D

class_name PaintSplash3D


var texture_size: int = 32
var image_gen_seed : int = 7
var use_body: bool = true
var use_lobes: bool = true
var use_spikes: bool = true
var use_droplets: bool = true
var body_radius: float = 0.3
var lobe_size: float = 4
var spike_size: float = 8
var spike_sharpness: float = 20
var droplet_size: float = 1.0
var use_colours: bool = true
var use_colour_noise: bool = true
var colours: Array[Color] = [
	Color("e63946"),
	Color("f1c40f"),
	Color("2a9d8f"),
]

var use_shading: bool = true
var use_gloss: bool = true
var collision_mask := 4
var decal_size := Vector3(15,15,15)

func create_splash(direction: Vector3, seed : int):
	var decal := Decal.new()
	add_child(decal)
	image_gen_seed = seed
	decal.look_at(direction,Vector3.UP)
	#decal.global_position += 8 * direction
	
	decal.size = decal_size
	decal.set_texture(Decal.TEXTURE_ALBEDO,_generate_image())
	
	
	
	
	

func _generate_image() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = image_gen_seed
	var k_count := maxi(colours.size(), 1)
	var half := texture_size * 0.5
	var pixel_count := texture_size * texture_size

	# ---- random parameters (always drawn so toggles and sizes don't reshuffle shapes) ----
	var lobes: Array = []
	for k in range(2, 10):
		lobes.append([k, rng.randf_range(0.02, 0.06) / k, rng.randf_range(0.0, TAU)])

	var spikes: Array = []
	for i in 2:
		spikes.append([rng.randi_range(6, 13), rng.randf_range(0.04, 0.12), rng.randf_range(0.0, TAU)])

	var noise: Array = []
	for i in 5:
		noise.append([
			rng.randf_range(1.5, 5.0), rng.randf_range(1.5, 5.0),
			rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU),
		])

	var drops: Array = []
	for i in 28:
		var a := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(0.62, 0.88)
		drops.append([d * cos(a), d * sin(a), rng.randf_range(0.008, 0.03)])

	# ---- pass 1: body outline and colour noise field ----
	var alpha := PackedFloat32Array()
	alpha.resize(pixel_count)
	var field := PackedFloat32Array()
	field.resize(pixel_count)
	var n_min := INF
	var n_max := -INF

	for y in texture_size:
		for x in texture_size:
			var idx := y * texture_size + x
			var dx := (x - half) / half
			var dy := (y - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var th := atan2(dy, dx)

			if use_body:
				var rad := body_radius
				if use_lobes:
					for l in lobes:
						rad += l[1] * lobe_size * cos(l[0] * th + l[2])
				if use_spikes:
					for s in spikes:
						rad += s[1] * spike_size * 0.6 * pow(absf(cos(s[0] * th * 0.5 + s[2])), spike_sharpness)
				alpha[idx] = _smooth(rad + 0.01, rad - 0.01, r)

			if use_colour_noise:
				var n := 0.0
				for t in noise:
					n += sin(t[0] * PI * dx + t[2]) * cos(t[1] * PI * dy + t[3])
				field[idx] = n
				n_min = minf(n_min, n)
				n_max = maxf(n_max, n)

	# ---- pass 2: satellite droplets (max-combined with body) ----
	if use_droplets:
		for d in drops:
			var px: float = d[0]
			var py: float = d[1]
			var rr: float = d[2] * droplet_size
			var reach := rr + 0.01
			var x0 := maxi(0, floori((px - reach + 1.0) * half))
			var x1 := mini(texture_size - 1, ceili((px + reach + 1.0) * half))
			var y0 := maxi(0, floori((py - reach + 1.0) * half))
			var y1 := mini(texture_size - 1, ceili((py + reach + 1.0) * half))
			for y in range(y0, y1 + 1):
				for x in range(x0, x1 + 1):
					var dx := (x - half) / half - px
					var dy := (y - half) / half - py
					var v := _smooth(rr + 0.005, rr - 0.005, sqrt(dx * dx + dy * dy))
					var idx := y * texture_size + x
					if v > alpha[idx]:
						alpha[idx] = v

	# ---- pass 3: colour, thickness, gloss ----
	var img := Image.create(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	var n_range := n_max - n_min + 0.000001
	for y in texture_size:
		for x in texture_size:
			var idx := y * texture_size + x
			var dx := (x - half) / half
			var dy := (y - half) / half
			var r := sqrt(dx * dx + dy * dy)

			var c := Color.WHITE
			if use_colours and colours.size() > 0:
				if use_colour_noise and colours.size() > 1:
					var t := (field[idx] - n_min) / n_range * (k_count - 1)
					var i0 := floori(t)
					var i1 := mini(i0 + 1, k_count - 1)
					var f := _smooth(0.3, 0.7, t - i0)
					c = colours[i0].lerp(colours[i1], f)
				else:
					c = colours[0]

			var shade := 1.0 - 0.18 * clampf(r / 0.9, 0.0, 1.0) if use_shading else 1.0
			var gloss := 0.0
			if use_gloss:
				var gx := dx + 0.15
				var gy := dy + 0.2
				gloss = 0.08 * exp(-(gx * gx + gy * gy) / 0.02)

			img.set_pixel(x, y, Color(
				clampf(c.r * shade + gloss, 0.0, 1.0),
				clampf(c.g * shade + gloss, 0.0, 1.0),
				clampf(c.b * shade + gloss, 0.0, 1.0),
				alpha[idx]
			))

	return ImageTexture.create_from_image(img)


func _smooth(e0: float, e1: float, v: float) -> float:
	var t := clampf((v - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
