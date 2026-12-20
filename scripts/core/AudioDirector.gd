class_name AudioDirector
extends Node
## Lightweight procedural soundscape so the prototype has responsive audio
## without committing the project to temporary commercial audio assets.

enum Waveform { SINE, TRIANGLE, SQUARE, NOISE }

class Tone:
	var frequency: float
	var remaining: float
	var duration: float
	var phase: float = 0.0
	var volume: float
	var decay: float
	var end_frequency: float
	var waveform: int
	var pan: float
	var delay_remaining: float
	var noise_state: int
	func _init(new_frequency: float, duration: float, new_volume: float, new_decay: float, new_end_frequency: float, new_waveform: int, new_pan: float, new_delay: float) -> void:
		frequency = new_frequency
		remaining = duration
		self.duration = duration
		volume = new_volume
		decay = new_decay
		end_frequency = new_frequency if new_end_frequency <= 0.0 else new_end_frequency
		waveform = new_waveform
		pan = clampf(new_pan, -1.0, 1.0)
		delay_remaining = maxf(0.0, new_delay)
		noise_state = 123457 + int(new_frequency * 97.0 + duration * 1009.0)

var player: AudioStreamPlayer
var generator: AudioStreamGenerator
var playback: AudioStreamGeneratorPlayback
var tones: Array[Tone] = []
var music_timer := 0.0
var melody_step := 0
var melody: Array[float] = [261.63, 329.63, 392.0, 523.25, 392.0, 329.63]
var is_available := false

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	player = AudioStreamPlayer.new()
	generator = AudioStreamGenerator.new()
	generator.mix_rate = 22050.0
	generator.buffer_length = 0.35
	player.stream = generator
	player.volume_db = -12.0
	add_child(player)
	player.play()
	playback = player.get_stream_playback() as AudioStreamGeneratorPlayback
	is_available = playback != null

func _exit_tree() -> void:
	# Release the generator playback explicitly so short headless runs and scene
	# changes do not retain its reference until engine shutdown.
	if player != null:
		player.stop()
		player.stream = null
	playback = null
	generator = null
	tones.clear()
	is_available = false

func play_place_bomb() -> void:
	play_tone(210.0, 0.07, 0.12, 0.92, 145.0, Waveform.TRIANGLE, -0.10)
	play_tone(520.0, 0.045, 0.055, 0.88, 340.0, Waveform.SINE, 0.12, 0.018)

func play_explosion(empowered: bool = false) -> void:
	var power := 1.18 if empowered else 1.0
	play_tone(96.0 * power, 0.30, 0.20, 0.74, 38.0, Waveform.SINE, -0.08)
	play_tone(64.0 * power, 0.24, 0.13, 0.78, 31.0, Waveform.TRIANGLE, 0.10)
	play_tone(260.0, 0.075, 0.09, 0.58, 82.0, Waveform.SQUARE, 0.0)
	play_tone(110.0, 0.12, 0.065, 0.52, 110.0, Waveform.NOISE, 0.0)
	if empowered:
		play_tone(780.0, 0.24, 0.07, 0.92, 1180.0, Waveform.TRIANGLE, 0.18, 0.025)

func play_pickup() -> void:
	play_tone(580.0, 0.13, 0.11, 0.93, 820.0, Waveform.TRIANGLE, -0.12)
	play_tone(980.0, 0.10, 0.075, 0.96, 1240.0, Waveform.SINE, 0.14, 0.055)

func play_defeat() -> void:
	play_tone(190.0, 0.38, 0.14, 0.76, 72.0, Waveform.TRIANGLE, 0.0)
	play_tone(80.0, 0.22, 0.055, 0.62, 44.0, Waveform.NOISE, 0.0, 0.04)

func play_victory() -> void:
	play_tone(523.25, 0.16, 0.11, 0.96, 523.25, Waveform.TRIANGLE, -0.18)
	play_tone(659.25, 0.18, 0.10, 0.96, 659.25, Waveform.TRIANGLE, 0.10, 0.075)
	play_tone(783.99, 0.26, 0.09, 0.97, 1046.5, Waveform.SINE, 0.0, 0.15)

func play_round_win() -> void:
	play_tone(392.0, 0.13, 0.11, 0.94, 523.25, Waveform.TRIANGLE, -0.20)
	play_tone(523.25, 0.16, 0.12, 0.95, 659.25, Waveform.TRIANGLE, 0.18, 0.065)
	play_tone(783.99, 0.28, 0.10, 0.97, 1046.5, Waveform.SINE, 0.0, 0.13)
	play_tone(98.0, 0.20, 0.065, 0.80, 58.0, Waveform.SINE, 0.0)

func play_bubble_trap() -> void:
	play_tone(330.0, 0.14, 0.10, 0.90, 720.0, Waveform.TRIANGLE, -0.18)
	play_tone(620.0, 0.18, 0.085, 0.94, 980.0, Waveform.SINE, 0.18, 0.045)
	play_tone(1180.0, 0.08, 0.045, 0.88, 760.0, Waveform.SINE, 0.0, 0.10)

func play_shield_block() -> void:
	play_tone(1180.0, 0.11, 0.095, 0.90, 620.0, Waveform.TRIANGLE, -0.12)
	play_tone(1540.0, 0.17, 0.065, 0.96, 1040.0, Waveform.SINE, 0.16, 0.025)
	play_tone(260.0, 0.055, 0.04, 0.62, 150.0, Waveform.NOISE, 0.0)

func play_sudden_death() -> void:
	play_tone(92.0, 0.28, 0.15, 0.78, 62.0, Waveform.SINE, -0.24)
	play_tone(138.0, 0.24, 0.10, 0.86, 92.0, Waveform.TRIANGLE, 0.24, 0.07)
	play_tone(46.0, 0.34, 0.07, 0.74, 34.0, Waveform.SINE, 0.0)

func play_tone(frequency: float, duration: float, volume: float, decay: float, end_frequency: float = -1.0, waveform: int = Waveform.SINE, pan: float = 0.0, delay: float = 0.0) -> void:
	if not is_available:
		return
	tones.append(Tone.new(frequency, duration, volume, decay, end_frequency, waveform, pan, delay))

func _process(delta: float) -> void:
	music_timer -= delta
	if music_timer <= 0.0:
		music_timer = 0.72
		play_tone(melody[melody_step], 0.22, 0.035, 0.985)
		melody_step = (melody_step + 1) % melody.size()
	if playback == null:
		return
	var frame_count: int = playback.get_frames_available()
	for _frame in frame_count:
		var sample := Vector2.ZERO
		for tone in tones:
			if tone.delay_remaining > 0.0:
				tone.delay_remaining -= 1.0 / generator.mix_rate
				continue
			if tone.remaining > 0.0:
				var life_ratio := clampf(tone.remaining / maxf(tone.duration, 0.001), 0.0, 1.0)
				var envelope := pow(life_ratio, tone.decay)
				var wave_sample := sample_waveform(tone)
				var amplitude := wave_sample * tone.volume * envelope
				var left_gain := 1.0 - maxf(0.0, tone.pan) * 0.68
				var right_gain := 1.0 + minf(0.0, tone.pan) * 0.68
				sample += Vector2(amplitude * left_gain, amplitude * right_gain)
				var progress := 1.0 - life_ratio
				var current_frequency := lerpf(tone.frequency, tone.end_frequency, progress)
				tone.phase += TAU * current_frequency / generator.mix_rate
				tone.remaining -= 1.0 / generator.mix_rate
		sample.x = clampf(sample.x, -1.0, 1.0)
		sample.y = clampf(sample.y, -1.0, 1.0)
		playback.push_frame(sample)
	# Filtering once per process frame avoids allocating an array for every
	# generated audio sample (roughly 22,000 allocations per second before).
	tones = tones.filter(func(tone: Tone) -> bool: return tone.remaining > 0.0)

func sample_waveform(tone: Tone) -> float:
	match tone.waveform:
		Waveform.TRIANGLE:
			return asin(sin(tone.phase)) * 2.0 / PI
		Waveform.SQUARE:
			return 0.82 if sin(tone.phase) >= 0.0 else -0.82
		Waveform.NOISE:
			tone.noise_state = int((tone.noise_state * 1103515245 + 12345) & 0x7fffffff)
			return float(tone.noise_state) / 1073741824.0 - 1.0
		_:
			return sin(tone.phase)
