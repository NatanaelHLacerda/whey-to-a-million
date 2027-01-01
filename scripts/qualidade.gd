class_name Qualidade
## Quanto a imagem pesa. O Médio é o jogo como ele sempre foi; quem escolhe outro nível é o jogador, nas Preferências.

enum { BAIXA, MEDIA, ALTA }
const NOMES := ["Baixa", "Média", "Alta"]
const LIMITES := [0, 30, 60, 120, 144]      # imagens por segundo. 0: o que a tela aguentar
## escala: parte dos pontos da tela em que o mundo é desenhado. sombra: metros. grama: metros com todas as plantas, e até onde elas vão.
const NIVEIS := [
	{"msaa": Viewport.MSAA_DISABLED, "escala": 0.75, "sombra": 35.0, "modo": DirectionalLight3D.SHADOW_ORTHOGONAL, "grama": [5.0, 26.0]},
	{"msaa": Viewport.MSAA_2X, "escala": 1.0, "sombra": 70.0, "modo": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "grama": [Gramado.CHEIO, Gramado.SOME]},
	{"msaa": Viewport.MSAA_4X, "escala": 1.0, "sombra": 110.0, "modo": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "grama": [16.0, 60.0]},
]


static func aplicar(mundo: Node3D) -> void:
	var n: Dictionary = NIVEIS[Rede.qualidade]
	var v := mundo.get_viewport()
	v.msaa_3d = n.msaa
	v.scaling_3d_scale = n.escala
	mundo.ceu._sol.directional_shadow_max_distance = n.sombra
	mundo.ceu._sol.directional_shadow_mode = n.modo
	mundo.paisagem.gramado.alcancar(n.grama[0], n.grama[1])


## O limite de imagens e a tela cheia. Em outra janela, quem manda é Hud.afastar().
static func aplicar_tela() -> void:
	if not Hud.longe:
		Engine.max_fps = Rede.limite_fps
	if DisplayServer.get_name() == "headless":
		return
	var cheia := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if cheia != Rede.tela_cheia:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if Rede.tela_cheia else DisplayServer.WINDOW_MODE_MAXIMIZED)


static func definir_tela_cheia(liga: bool) -> void:
	Rede.tela_cheia = liga
	Rede.gravar()
	aplicar_tela()
