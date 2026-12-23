extends Node

const RATE := 22050
const CUES := {
	"start": [165.0, 330.0, 0.31, 0.03],
	"swing": [240.0, 110.0, 0.15, 0.58],
	"strike": [165.0, 72.0, 0.15, 0.54],
	"hit": [115.0, 48.0, 0.21, 0.38],
	"parry_tell": [945.0, 1180.0, 0.075, 0.01],
	"dodge_tell": [175.0, 85.0, 0.14, 0.15],
	"parry": [535.0, 355.0, 0.18, 0.22],
	"perfect": [485.0, 975.0, 0.33, 0.09],
	"cut": [248.0, 62.0, 0.44, 0.33],
	"heal": [345.0, 535.0, 0.40, 0.02],
	"clear": [260.0, 520.0, 0.48, 0.03],
}

var samples := {}
var voices: Array[AudioStreamPlayer] = []
var voice_index := 0

func _ready() -> void:
	for cue: String in CUES:
		samples[cue] = synthesize(CUES[cue])
	for i in range(8):
		var voice := AudioStreamPlayer.new()
		voice.volume_db = -10.0
		add_child(voice)
		voices.append(voice)

func play(cue: String) -> void:
	var voice := voices[voice_index]
	voice_index = (voice_index + 1) % voices.size()
	voice.stream = samples[cue]
	voice.play()

func synthesize(settings: Array) -> AudioStreamWAV:
	var length := int(settings[2] * RATE)
	var bytes := PackedByteArray()
	bytes.resize(length * 2)
	var phase := 0.0
	var noise := RandomNumberGenerator.new()
	noise.seed = 387321
	for i in range(length):
		var progress := float(i) / length
		var frequency := lerpf(settings[0], settings[1], progress)
		phase += frequency * TAU / RATE
		var envelope := minf(1.0, float(i) / 115.0) * pow(1.0 - progress, 2.5)
		var tone := sin(phase) + sin(phase * 2.11) * 0.31 + sin(phase * 3.67) * 0.15
		var sample: float = envelope * (tone * 0.36 + noise.randf_range(-1.0, 1.0) * settings[3])
		bytes.encode_s16(i * 2, roundi(clampf(sample, -1.0, 1.0) * 32767))
	var audio := AudioStreamWAV.new()
	audio.mix_rate = RATE
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.data = bytes
	return audio

