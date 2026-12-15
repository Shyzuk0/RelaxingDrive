extends RefCounted
## Malé zvuky generované v kódu (žádné soubory): cvaknutí spouště, otočení stránky,
## cinknutí při sebrání věci. Vrací AudioStreamWAV.

const RATE := 22050


static func shutter() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := int(RATE * 0.16)
	var data := PackedFloat32Array()
	data.resize(n)
	for i in n:
		var t := float(i) / RATE
		# Dvě cvaknutí (závěrka se otevře a zavře) – krátké šumové impulzy.
		var e1 := exp(-t * 180.0)
		var e2 := exp(-maxf(t - 0.07, 0.0) * 160.0) * (1.0 if t > 0.07 else 0.0)
		data[i] = rng.randf_range(-1.0, 1.0) * (e1 + e2 * 0.8) * 0.6 \
				+ sin(t * TAU * 1800.0) * e1 * 0.2
	return _wav(data)


static func page() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var n := int(RATE * 0.35)
	var data := PackedFloat32Array()
	data.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.25
		data[i] = lp * sin(t * PI) * 0.5
	return _wav(data)


static func chime() -> AudioStreamWAV:
	var n := int(RATE * 1.2)
	var data := PackedFloat32Array()
	data.resize(n)
	var notes := [880.0, 1108.7, 1318.5]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in notes.size():
			var start: float = k * 0.09
			if t >= start:
				var tt := t - start
				v += sin(tt * TAU * notes[k]) * exp(-tt * 3.5) * 0.18
		data[i] = v
	return _wav(data)


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w


## Přehraje zvuk jednou (pomocný přehrávač se po dohrání sám smaže).
static func play(parent: Node, stream: AudioStream, volume_db := -6.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
