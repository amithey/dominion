extends SceneTree
## Synthesises the ambience loops and the siren into res://audio/*.wav: filtered noise, swept sines and envelopes, no
## recordings. Guns, blasts and engines are made by tools/compose_battle.py, the score by tools/compose_score.py.
## Usage: godot --headless --path native/godot --script res://tools/make-sounds.gd

const RATE := 44100
var rng := RandomNumberGenerator.new()

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://audio")
	save("siren_short", siren_short())
	save("wind_loop", wind_loop())
	save("surf_loop", surf_loop())
	save("amb_nature", amb_nature())
	save("amb_city", amb_city())
	save("amb_war_room", amb_war_room())
	quit()

# ---------------------------------------------------------------- building blocks

func buffer(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b

func noise(seconds: float) -> PackedFloat32Array:
	var b := buffer(seconds)
	for i in range(b.size()):
		b[i] = rng.randf_range(-1.0, 1.0)
	return b

func lowpass(b: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var y := 0.0
	var out := PackedFloat32Array(b)
	for i in range(out.size()):
		y += a * (out[i] - y)
		out[i] = y
	return out

func highpass(b: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var low := lowpass(b, cutoff)
	var out := PackedFloat32Array(b)
	for i in range(out.size()):
		out[i] -= low[i]
	return out

func bandpass(b: PackedFloat32Array, low_hz: float, high_hz: float) -> PackedFloat32Array:
	return highpass(lowpass(b, high_hz), low_hz)

func normalise(b: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for v in b:
		m = maxf(m, absf(v))
	for i in range(b.size()):
		b[i] = b[i] / m * peak
	return b

func make_loop(b: PackedFloat32Array, fade: float) -> PackedFloat32Array:
	var n := int(fade * RATE)
	var out := b.slice(0, b.size() - n)
	for i in range(n):
		var k := float(i) / n
		out[i] = out[i] * k + b[b.size() - n + i] * (1.0 - k)
	return out

func save(name: String, samples: PackedFloat32Array) -> void:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if name.ends_with("_loop") or name.begins_with("amb_"):
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	wav.save_to_wav("res://audio/%s.wav" % name)
	var peak := 0.0
	for v in samples:
		peak = maxf(peak, absf(v))
	print("%s: %.2f s, peak %.2f" % [name, samples.size() / float(RATE), peak])

# ---------------------------------------------------------------- weapons & combat

## A 12.7 mm gun: five heavy knocks (Ordnance.GUNS.heavy_mg: 0.075 s apart).
## A 30 mm cannon: five separate thumps with a metal edge (0.11 s apart), rolling away.
## No powder: a whip-crack, the hum of the capacitors falling, the thunder of the slug.
## A shoulder-launched or salvo rocket: a pop, then a tearing rush that goes away.
## A mortar: a hollow thump out of the tube.
## Compressed air throws a torpedo out, and the water closes behind it.
## A heavy rifle: one hard crack and its echo.
## A shell coming down: a whistle that falls in pitch and swells until it lands (0.7 s).
## A round off a steel plate: a ping, and the whine of it tumbling away.
func siren_short() -> PackedFloat32Array:
	# Brief, clean 2-chirp emergency response tone (never an endless loop)
	var out := buffer(0.85)
	for i in range(out.size()):
		var t := float(i) / RATE
		var phase_t := fmod(t, 0.42)
		var env := smoothstep(0.0, 0.03, phase_t) * (1.0 - smoothstep(0.30, 0.42, phase_t))
		var freq := 640.0 if t < 0.42 else 510.0
		out[i] = (sin(TAU * freq * t) + 0.25 * sin(TAU * freq * 2.0 * t)) * env * 0.4
	return normalise(out, 0.55)

# ---------------------------------------------------------------- unit engine loops

func wind_loop() -> PackedFloat32Array:
	rng.seed = 600
	var seconds := 10.5
	var low_air := lowpass(lowpass(noise(seconds), 360.0), 320.0)
	var breeze := bandpass(noise(seconds), 380.0, 1200.0)
	var out := buffer(seconds)
	for i in range(out.size()):
		var t := float(i) / RATE
		var gust := 0.55 + 0.3 * sin(TAU * t / 4.8) + 0.15 * sin(TAU * t * 0.57)
		out[i] = (low_air[i] * 1.4 + breeze[i] * 0.32) * gust
	return normalise(make_loop(out, 0.8), 0.5)

func surf_loop() -> PackedFloat32Array:
	rng.seed = 700
	var seconds := 12.5
	var body := lowpass(noise(seconds), 620.0)
	var hiss := bandpass(noise(seconds), 1100.0, 3800.0)
	var out := buffer(seconds)
	for i in range(out.size()):
		var t := float(i) / RATE
		var swell := pow(0.5 + 0.5 * sin(TAU * t / 6.0 - 1.2), 3.0)
		var brk := pow(0.5 + 0.5 * sin(TAU * t / 6.0 - 0.3), 8.0)
		out[i] = body[i] * (0.25 + swell) * 2.4 + hiss[i] * brk * 1.3
	return normalise(make_loop(out, 0.8), 0.62)

func amb_nature() -> PackedFloat32Array:
	# Soft rustling leaves + sparse, gentle daytime birdsong chirps
	rng.seed = 750
	var seconds := 12.0
	var out := bandpass(noise(seconds), 280.0, 1600.0)
	for i in range(out.size()):
		var t := float(i) / RATE
		out[i] *= 0.28 * (0.7 + 0.3 * sin(TAU * t / 3.8))
	# Add sparse distant bird chirps (short FM whistles)
	for b in range(10):
		var start := rng.randf_range(0.5, seconds - 1.2)
		var base_f := rng.randf_range(2100.0, 3400.0)
		var notes := rng.randi_range(2, 4)
		for n in range(notes):
			var at := int((start + n * 0.13) * RATE)
			var dur := int(0.08 * RATE)
			var f0 := base_f + rng.randf_range(-250.0, 350.0)
			for k in range(dur):
				var j := posmod(at + k, out.size())
				var tk := float(k) / RATE
				var env := smoothstep(0.0, 0.012, tk) * (1.0 - smoothstep(0.04, 0.08, tk))
				out[j] += sin(TAU * (f0 + 450.0 * sin(TAU * 12.0 * tk)) * tk) * env * 0.045
	return normalise(make_loop(out, 0.8), 0.42)

func amb_city() -> PackedFloat32Array:
	# Natural distant urban life: gentle traffic air wash + subtle warm crowd murmur (no sine drone!)
	rng.seed = 780
	var seconds := 10.5
	var traffic := bandpass(noise(seconds), 140.0, 520.0)
	var murmur := bandpass(noise(seconds), 550.0, 1450.0)
	var out := buffer(seconds)
	for i in range(out.size()):
		var t := float(i) / RATE
		var ebb := 0.75 + 0.25 * sin(TAU * t / 5.0)
		var chatter := 0.65 + 0.35 * sin(TAU * t * 1.7 + sin(TAU * t * 0.4))
		out[i] = traffic[i] * 1.4 * ebb + murmur[i] * 0.45 * chatter
	return normalise(make_loop(out, 0.8), 0.45)

func amb_war_room() -> PackedFloat32Array:
	# Quiet, warm strategic command-room air tone (filtered pink-ish air, zero 880Hz beeps!)
	rng.seed = 840
	var seconds := 10.5
	var room_air := bandpass(noise(seconds), 90.0, 320.0)
	var out := buffer(seconds)
	for i in range(out.size()):
		var t := float(i) / RATE
		out[i] = room_air[i] * (0.85 + 0.15 * sin(TAU * t / 5.0))
	return normalise(make_loop(out, 0.8), 0.3)
