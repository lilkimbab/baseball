class_name Settings
extends RefCounted
## The player's settings (docs/04 section 6), kept in user://settings.json and
## applied when the game starts and whenever they change.

const PATH := "user://settings.json"
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]

## Game.
static var innings := 9
static var pitch_clock := true
static var auto_changes := true
## Interventions in a managed quick game: 0, 3, 5 or −1 for no limit.
static var interventions := 3
## Career pitchers face every batter, not just the ones that matter.
static var pitch_all := false
## The player moves the fielder the ball is hit to himself (W A S D, Space to dive); off, the
## fielders field by themselves and the player only chooses the throw.
static var manual_fielding := false
## How the person's own fielder is seen while he moves him: "eyes" (through the fielder's own
## eyes) or "shoulder" (from just behind him).
static var fielding_view := "eyes"
## Screen.
static var fullscreen := false
static var resolution := 2
## 0 low, 1 medium, 2 high: shadows and anti-aliasing.
static var quality := 2
## Upscaling (AMD FSR 2, built into Godot): 0 off, 1 quality (88% of the pixels drawn; it was
## 77% until the players at the plate were seen to be drawn coarse: 72 fps against 85),
## 2 balanced (67%), 3 native (full size, for its anti-aliasing alone). FSR 2's temporal
## anti-aliasing also calms the shimmer of thin lines far off: seats, nets, chalk.
static var upscale := 1
## Dynamic resolution in the games (DynamicResolution): fewer pixels drawn in a heavy shot to
## hold the frame rate, with FSR 2 on.
static var dynamic_resolution := true
## Frames a second (0 no limit).
static var fps_limit := 0
## Sound: the whole, and each part of it (GameAudio's buses).
static var volume := 0.8
static var music_volume := 0.7
static var crowd_volume := 0.9
static var sfx_volume := 0.9
static var voice_volume := 0.9
## The umpire's calls and the announcer read aloud by the system's voice, where it has a
## Korean one.
static var voices := true
## What the match screen shows.
static var landing_spot := true
static var commentary := true
## The broadcast's moments between pitches (introduction, inning cards, batter cards, replays).
static var broadcast := true
## For the batter: a circle where the pitch will cross the plate, from the moment it is thrown.
static var pitch_marker := true
## Slow-motion close-ups of a crushed ball and of a catch in doubt (PlayHighlight).
static var highlights := true
## The menus' font family (UiTheme.MENU_FAMILIES).
static var menu_font := "nexon_lv2"
## How hard batting and pitching are for the person (Difficulty.IDS).
static var difficulty := "pro"
static var _loaded := false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	load_file()


static func load_file() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Dictionary:
		return
	var s: Dictionary = d
	innings = int(s.get("innings", innings))
	pitch_clock = bool(s.get("pitch_clock", pitch_clock))
	auto_changes = bool(s.get("auto_changes", auto_changes))
	interventions = int(s.get("interventions", interventions))
	pitch_all = bool(s.get("pitch_all", pitch_all))
	manual_fielding = bool(s.get("manual_fielding", manual_fielding))
	fielding_view = str(s.get("fielding_view", fielding_view))
	highlights = bool(s.get("highlights", highlights))
	fullscreen = bool(s.get("fullscreen", fullscreen))
	resolution = clampi(int(s.get("resolution", resolution)), 0, RESOLUTIONS.size() - 1)
	quality = clampi(int(s.get("quality", quality)), 0, 2)
	upscale = clampi(int(s.get("upscale", upscale)), 0, 3)
	dynamic_resolution = bool(s.get("dynamic_resolution", dynamic_resolution))
	fps_limit = int(s.get("fps_limit", fps_limit))
	volume = float(s.get("volume", volume))
	music_volume = float(s.get("music_volume", music_volume))
	crowd_volume = float(s.get("crowd_volume", crowd_volume))
	sfx_volume = float(s.get("sfx_volume", sfx_volume))
	voice_volume = float(s.get("voice_volume", voice_volume))
	voices = bool(s.get("voices", voices))
	broadcast = bool(s.get("broadcast", broadcast))
	landing_spot = bool(s.get("landing_spot", landing_spot))
	commentary = bool(s.get("commentary", commentary))
	pitch_marker = bool(s.get("pitch_marker", pitch_marker))
	# (Files from before format 2 kept the old default face; the game faces replace it.)
	if int(s.get("format", 1)) >= 2:
		menu_font = str(s.get("menu_font", menu_font))
	difficulty = str(s.get("difficulty", difficulty))
	UiTheme.set_menu_family(menu_font)


static func save_file() -> Error:
	var d := {
		"format": 2, "innings": innings, "pitch_clock": pitch_clock, "auto_changes": auto_changes,
		"interventions": interventions, "pitch_all": pitch_all, "manual_fielding": manual_fielding, "fielding_view": fielding_view,
		"highlights": highlights, "fullscreen": fullscreen,
		"resolution": resolution, "quality": quality, "upscale": upscale, "dynamic_resolution": dynamic_resolution, "fps_limit": fps_limit, "volume": volume,
		"music_volume": music_volume, "crowd_volume": crowd_volume, "sfx_volume": sfx_volume, "voice_volume": voice_volume, "voices": voices, "broadcast": broadcast,
		"landing_spot": landing_spot, "commentary": commentary, "pitch_marker": pitch_marker,
		"menu_font": menu_font, "difficulty": difficulty,
	}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(d, "  "))
	return OK


## Puts the screen settings into effect (not in headless runs).
static func apply(tree: SceneTree) -> void:
	cap_frames(false)
	if DisplayServer.get_name() == "headless":
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(RESOLUTIONS[resolution])
	apply_rendering(tree)


## Frames a second: the limit set for the games; the menus never more than 60 (their 3D figures
## and stages turning at a 120 Hz screen's rate only warmed a laptop up, as released games cap
## their menus).
static func cap_frames(in_game: bool) -> void:
	Engine.max_fps = fps_limit if in_game else (MENU_FPS if fps_limit <= 0 else mini(fps_limit, MENU_FPS))


const MENU_FPS := 60


## The 3D drawing settings alone (a scene started on its own, without the title screen).
static func apply_rendering(tree: SceneTree) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vp := tree.root
	if upscale > 0:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.scaling_3d_scale = [1.0, 0.88, 0.67, 1.0][upscale]
		# FSR 2 does its own anti-aliasing.
		vp.msaa_3d = Viewport.MSAA_DISABLED
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 1.0
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_ATLAS[quality], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(SHADOW_FILTER[quality] as RenderingServer.ShadowQuality)


## What each quality draws, weighed on an integrated GPU (Intel Arc 140V, 1080p, FSR 2 at 88%;
## tools/perf_probe.gd --ab, the change switched on and off every two seconds in one run,
## 2026-12-02). GPU time a frame each cost: contact shade (SSAO) 3.1 ms; the sun's shadows
## 4.0 ms, of which its soft filter at "high" 1.9 ms over "low" and the 4096 atlas 0.9 ms over
## 2048. High kept the look and came to 60 fps; medium and low give up the most for the least seen.
const SHADOW_FILTER: Array[int] = [1, 2, 3]
const SHADOW_ATLAS: Array[int] = [1024, 2048, 2048]


## Contact shade (SSAO) in the parks at this quality.
static func contact_shade() -> bool:
	return quality >= 2
