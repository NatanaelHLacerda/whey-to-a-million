class_name Ceu
extends Node3D
## Sol, lua, estrelas e cores do céu. Só visual: não muda a produção.
## O sol nasce às 6h e se põe às 18h; 1 minuto real = 1 hora no jogo.

const DIA := {"topo": Color("4f97cf"), "horizonte": Color("cfe6ee"), "luz": Color("fff4d8")}
const OURO := {"topo": Color("5a5f98"), "horizonte": Color("ffb06a"), "luz": Color("ffb877")}
const NOITE := {"topo": Color("0a1831"), "horizonte": Color("2c4a72"), "luz": Color("9db8ea")}

var _sol := DirectionalLight3D.new()
var _lua_luz := DirectionalLight3D.new()
var _ceu := ProceduralSkyMaterial.new()
var _amb := Environment.new()
var _lua: MeshInstance3D
var _estrelas: MultiMeshInstance3D
var _mat_estrela: StandardMaterial3D


func _init() -> void:
	_sol.shadow_enabled = true
	_sol.directional_shadow_max_distance = 70.0
	_sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS   # metade do custo de 4
	_lua_luz.light_energy = 0.35
	_lua_luz.light_color = NOITE.luz
	_lua_luz.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_sol)
	add_child(_lua_luz)
	var s := Sky.new()
	s.sky_material = _ceu
	s.radiance_size = Sky.RADIANCE_SIZE_64
	_ceu.sun_angle_max = 8.0
	_amb.background_mode = Environment.BG_SKY
	_amb.sky = s
	_amb.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_amb.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_amb.fog_enabled = true
	_amb.fog_density = 0.0007
	_amb.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _amb
	add_child(we)
	_lua = Malhas.esfera(self, 32.0, Vector3.ZERO, Color("f3f1de"))
	_lua.material_override = Malhas.material(Color("f3f1de"), 0.0, true)
	_lua.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_montar_estrelas()


func _montar_estrelas() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var e := SphereMesh.new()
	e.radius = 1.6
	e.height = 3.2
	e.radial_segments = 6
	e.rings = 3
	mm.mesh = e
	mm.instance_count = 260
	for i in mm.instance_count:
		var d := Vector3(r.randf_range(-1, 1), r.randf_range(0.12, 1), r.randf_range(-1, 1)).normalized()
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * r.randf_range(0.6, 1.5)), d * 1500.0))
	_mat_estrela = StandardMaterial3D.new()
	_mat_estrela.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_estrela.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_estrela.disable_fog = true
	_estrelas = MultiMeshInstance3D.new()
	_estrelas.multimesh = mm
	_estrelas.material_override = _mat_estrela
	_estrelas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_estrelas)


## 1 = noite fechada, 0 = dia.
static func escuro(hora: float) -> float:
	var altura := sin((hora - 6.0) / 12.0 * PI)
	return clampf(0.3 - altura * 3.5, 0.0, 1.0)


func atualizar(hora: float) -> void:
	var ang := (hora - 6.0) / 12.0 * PI            # 0 = nascer (leste), PI = pôr (oeste)
	var altura := sin(ang)
	var noite := escuro(hora)
	var ouro := clampf(1.0 - absf(altura) * 3.0, 0.0, 1.0)
	var dir := Vector3(cos(ang), altura, 0.45).normalized()
	_sol.look_at_from_position(dir * 10.0, Vector3.ZERO, Vector3(0, 0, 1))
	_sol.visible = altura > -0.05
	_sol.light_energy = clampf(altura * 3.0 + 0.15, 0.0, lerpf(0.56, 0.34, maxf(altura, 0.0)))      # mais fraco com o sol a pino, para a cor não estourar
	_sol.light_color = DIA.luz.lerp(OURO.luz, ouro)
	_lua_luz.visible = noite > 0.05
	_lua_luz.light_energy = 0.42 * noite
	var dl := Vector3(-dir.x, -dir.y, 0.45).normalized()
	_lua_luz.look_at_from_position(dl * 10.0, Vector3.ZERO, Vector3(0, 0, 1))
	_lua.position = Vector3(-dir.x, -dir.y, -0.55).normalized() * 1300.0
	_lua.visible = -altura > -0.1
	_mat_estrela.albedo_color = Color(1, 1, 1, noite)
	_estrelas.visible = noite > 0.05
	_ceu.sky_top_color = DIA.topo.lerp(OURO.topo, ouro * 0.7).lerp(NOITE.topo, noite)
	_ceu.sky_horizon_color = DIA.horizonte.lerp(OURO.horizonte, ouro).lerp(NOITE.horizonte, noite)
	_ceu.ground_horizon_color = _ceu.sky_horizon_color
	_ceu.ground_bottom_color = _ceu.sky_horizon_color.darkened(0.3)
	_amb.ambient_light_color = Color("dfe9ee").lerp(Color("7d97c9"), noite)
	_amb.ambient_light_energy = lerpf(0.32, 0.4, noite)
	_amb.fog_light_color = _ceu.sky_horizon_color
