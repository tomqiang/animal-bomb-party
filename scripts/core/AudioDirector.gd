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

const MIX_RATE := 22050
const SFX_VOICES := 8
const MELODY: Array[float] = [261.63, 329.63, 392.0, 523.25, 392.0, 329.63]
const MELODY_STEP_SECONDS := 0.72

## Every sound is rendered once into a small PCM clip and then replayed.
## The old version synthesised every sample in GDScript each frame, which is
## costly on the single-threaded web build and could make the music stutter.
var music_player: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
var next_sfx_voice := 0
var clip_cache: Dictionary = {}
var pending_tones: Array[Tone] = []
var is_available := false
var prewarming := false

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	for _voice in SFX_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.volume_db = -12.0
		add_child(voice)
		sfx_players.append(voice)
	music_player = AudioStreamPlayer.new()
	music_player.volume_db = -12.0
	music_player.stream = render_music_loop()
	add_child(music_player)
	music_player.play()
	is_available = true
	# Render every effect once while the menu loads, so the first explosion of
	# a round does not pause the game to build its clip.
	prewarming = true
	for effect in [play_place_bomb, play_pickup, play_defeat, play_victory, play_round_win, play_bubble_trap, play_shield_block, play_sudden_death]:
		effect.call()
	play_explosion(false)
	play_explosion(true)
	prewarming = false

func _exit_tree() -> void:
	if music_player != null:
		music_player.stop()
	for voice in sfx_players:
		voice.stop()
	clip_cache.clear()
	pending_tones.clear()
	is_available = false

func render_music_loop() -> AudioStreamWAV:
	var tones: Array[Tone] = []
	for index in MELODY.size():
		tones.append(Tone.new(MELODY[index], 0.22, 0.035, 0.985, -1.0, Waveform.SINE, 0.0, MELODY_STEP_SECONDS * index))
	var clip := render_tones(tones, MELODY_STEP_SECONDS * MELODY.size())
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_begin = 0
	clip.loop_end = int(MELODY_STEP_SECONDS * MELODY.size() * MIX_RATE)
	return clip

func render_tones(tones: Array[Tone], length_seconds: float = -1.0) -> AudioStreamWAV:
	var total_seconds := length_seconds
	if total_seconds <= 0.0:
		total_seconds = 0.0
		for tone in tones:
			total_seconds = maxf(total_seconds, tone.delay_remaining + tone.duration)
	var frame_count := maxi(1, int(total_seconds * MIX_RATE))
	var data := PackedByteArray()
	data.resize(frame_count * 4)
	for frame in frame_count:
		var sample := Vector2.ZERO
		for tone in tones:
			if tone.delay_remaining > 0.0:
				tone.delay_remaining -= 1.0 / MIX_RATE
				continue
			if tone.remaining > 0.0:
				var life_ratio := clampf(tone.remaining / maxf(tone.duration, 0.001), 0.0, 1.0)
				var envelope := pow(life_ratio, tone.decay)
				var amplitude := sample_waveform(tone) * tone.volume * envelope
				var left_gain := 1.0 - maxf(0.0, tone.pan) * 0.68
				var right_gain := 1.0 + minf(0.0, tone.pan) * 0.68
				sample += Vector2(amplitude * left_gain, amplitude * right_gain)
				var current_frequency := lerpf(tone.frequency, tone.end_frequency, 1.0 - life_ratio)
				tone.phase += TAU * current_frequency / MIX_RATE
				tone.remaining -= 1.0 / MIX_RATE
		data.encode_s16(frame * 4, int(clampf(sample.x, -1.0, 1.0) * 32767.0))
		data.encode_s16(frame * 4 + 2, int(clampf(sample.y, -1.0, 1.0) * 32767.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = MIX_RATE
	clip.stereo = true
	clip.data = data
	return clip

## Sounds are described by play_tone calls inside a named effect. The first
## call renders and caches the clip; later calls only replay it.
func play_effect(effect_name: String, build: Callable) -> void:
	if not is_available:
		return
	if not clip_cache.has(effect_name):
		pending_tones.clear()
		build.call()
		clip_cache[effect_name] = render_tones(pending_tones.duplicate())
		pending_tones.clear()
	if prewarming:
		return
	var voice := sfx_players[next_sfx_voice]
	next_sfx_voice = (next_sfx_voice + 1) % sfx_players.size()
	voice.stream = clip_cache[effect_name]
	voice.play()

func play_place_bomb() -> void:
	play_effect("place_bomb", func() -> void:
		play_tone(210.0, 0.07, 0.12, 0.92, 145.0, Waveform.TRIANGLE, -0.10)
		play_tone(520.0, 0.045, 0.055, 0.88, 340.0, Waveform.SINE, 0.12, 0.018)
	)

func play_explosion(empowered: bool = false) -> void:
	play_effect("explosion_strong" if empowered else "explosion", func() -> void:
		var power := 1.18 if empowered else 1.0
		play_tone(96.0 * power, 0.30, 0.20, 0.74, 38.0, Waveform.SINE, -0.08)
		play_tone(64.0 * power, 0.24, 0.13, 0.78, 31.0, Waveform.TRIANGLE, 0.10)
		play_tone(260.0, 0.075, 0.09, 0.58, 82.0, Waveform.SQUARE, 0.0)
		play_tone(110.0, 0.12, 0.065, 0.52, 110.0, Waveform.NOISE, 0.0)
		if empowered:
			play_tone(780.0, 0.24, 0.07, 0.92, 1180.0, Waveform.TRIANGLE, 0.18, 0.025)
	)

func play_pickup() -> void:
	play_effect("pickup", func() -> void:
		play_tone(580.0, 0.13, 0.11, 0.93, 820.0, Waveform.TRIANGLE, -0.12)
		play_tone(980.0, 0.10, 0.075, 0.96, 1240.0, Waveform.SINE, 0.14, 0.055)
	)

func play_defeat() -> void:
	play_effect("defeat", func() -> void:
		play_tone(190.0, 0.38, 0.14, 0.76, 72.0, Waveform.TRIANGLE, 0.0)
		play_tone(80.0, 0.22, 0.055, 0.62, 44.0, Waveform.NOISE, 0.0, 0.04)
	)

func play_victory() -> void:
	play_effect("victory", func() -> void:
		play_tone(523.25, 0.16, 0.11, 0.96, 523.25, Waveform.TRIANGLE, -0.18)
		play_tone(659.25, 0.18, 0.10, 0.96, 659.25, Waveform.TRIANGLE, 0.10, 0.075)
		play_tone(783.99, 0.26, 0.09, 0.97, 1046.5, Waveform.SINE, 0.0, 0.15)
	)

func play_round_win() -> void:
	play_effect("round_win", func() -> void:
		play_tone(392.0, 0.13, 0.11, 0.94, 523.25, Waveform.TRIANGLE, -0.20)
		play_tone(523.25, 0.16, 0.12, 0.95, 659.25, Waveform.TRIANGLE, 0.18, 0.065)
		play_tone(783.99, 0.28, 0.10, 0.97, 1046.5, Waveform.SINE, 0.0, 0.13)
		play_tone(98.0, 0.20, 0.065, 0.80, 58.0, Waveform.SINE, 0.0)
	)

func play_bubble_trap() -> void:
	play_effect("bubble_trap", func() -> void:
		play_tone(330.0, 0.14, 0.10, 0.90, 720.0, Waveform.TRIANGLE, -0.18)
		play_tone(620.0, 0.18, 0.085, 0.94, 980.0, Waveform.SINE, 0.18, 0.045)
		play_tone(1180.0, 0.08, 0.045, 0.88, 760.0, Waveform.SINE, 0.0, 0.10)
	)

func play_shield_block() -> void:
	play_effect("shield_block", func() -> void:
		play_tone(1180.0, 0.11, 0.095, 0.90, 620.0, Waveform.TRIANGLE, -0.12)
		play_tone(1540.0, 0.17, 0.065, 0.96, 1040.0, Waveform.SINE, 0.16, 0.025)
		play_tone(260.0, 0.055, 0.04, 0.62, 150.0, Waveform.NOISE, 0.0)
	)

func play_sudden_death() -> void:
	play_effect("sudden_death", func() -> void:
		play_tone(92.0, 0.28, 0.15, 0.78, 62.0, Waveform.SINE, -0.24)
		play_tone(138.0, 0.24, 0.10, 0.86, 92.0, Waveform.TRIANGLE, 0.24, 0.07)
		play_tone(46.0, 0.34, 0.07, 0.74, 34.0, Waveform.SINE, 0.0)
	)

func play_tone(frequency: float, duration: float, volume: float, decay: float, end_frequency: float = -1.0, waveform: int = Waveform.SINE, pan: float = 0.0, delay: float = 0.0) -> void:
	pending_tones.append(Tone.new(frequency, duration, volume, decay, end_frequency, waveform, pan, delay))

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
