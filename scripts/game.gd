extends Node
# Builds the whole match at runtime: map, lighting, player, bots, HUD, shop.
const PLAYER = preload("res://scripts/player.gd")
const MAP = preload("res://scripts/map.gd")
const MATCH = preload("res://scripts/game_match.gd")
const HUD = preload("res://scripts/hud.gd")
const SHOP = preload("res://scripts/shop.gd")

var dbg: Label

func _step(t: String) -> void:
    if dbg: dbg.text += t + "\n"

func _ready() -> void:
    var cl := CanvasLayer.new()
    cl.layer = 100
    add_child(cl)
    dbg = Label.new()
    dbg.add_theme_font_size_override("font_size", 22)
    dbg.position = Vector2(300, 20)
    cl.add_child(dbg)
    get_tree().paused = false
    TC.reset()
    Sfx.play_music()
    var practice: bool = DB.mode == "PRACTICE"
    var map := MAP.build(self, DB.map_index, practice)
    # let the navigation map sync before anyone queries it
    _step("map ok")
    await get_tree().physics_frame
    await get_tree().physics_frame
    MAP.finalize(map)
    _step("nav ok")
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = map.sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = (map.sky * float(map.ambient) + Color(0.25, 0.25, 0.25))
    env.fog_enabled = true
    env.fog_light_color = map.sky
    env.fog_density = 0.004
    var we := WorldEnvironment.new()
    we.environment = env
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun.light_color = map.sun
    sun.light_energy = float(map.sun_energy)
    sun.shadow_enabled = int(Save.D.quality) > 0
    sun.directional_shadow_max_distance = [0.0, 25.0, 45.0, 70.0][clampi(int(Save.D.quality), 0, 3)]
    sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
    add_child(sun)
    var player = PLAYER.new()
    add_child(player)
    player.setup()
    _step("player ok")
    var mm = MATCH.new()
    add_child(mm)
    var hud = HUD.new()
    add_child(hud)
    var shop = SHOP.new()
    add_child(shop)
    _step("match created")
    shop.build(mm)
    _step("shop ok")
    mm.player = player
    mm.cfg = DB.eco
    mm.mode = DB.mode
    mm.map = map
    hud.build(player, mm)
    _step("hud ok")
    mm.init(player, map, hud, shop, self)
    _step("match started")
    await get_tree().create_timer(3.0).timeout
    cl.queue_free()
