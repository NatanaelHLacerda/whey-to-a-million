class_name Hud
extends CanvasLayer
## Tela do jogo: cronômetro, faturamento, saldo, produção, loja, pausa e fim.

const NAVY := Color("142b38")
const TEAL := Color("0b7e86")
const CLARO := Color("a9d3d3")

var mundo: Node3D
var _jogo := Control.new()
var _fat: Label
var _barra: ProgressBar
var _saldo: Label
var _tempo: Label
var _hora: Label
var _prod: Label
var _garg: Label
var _dica: Label
var _aviso: Label
var _aviso_t := 0.0
var _slots: Array[PanelContainer] = []
var _loja: Control
var _botoes := {}
var _skills: Control
var _sk_botoes := {}
var _sk_topo: Label
var _sk_escolha := ""          # skill clicada uma vez, à espera da confirmação
var _pontos: Label
var _tela: Control
var _t_titulo: Label
var _t_texto: Label
var _t_botao: Button
var _t_nova: Button
var _t_dados: Button
var _ranking: TelaRanking
var _jogador: TelaJogador
var _na_vitoria := false
var _antes := []               # tela para onde o "Voltar" leva


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_jogo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_jogo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_jogo)
	_montar_jogo()
	_montar_loja()
	_montar_skills()
	_ranking = TelaRanking.new(self)
	add_child(_ranking)
	_montar_tela()
	_jogador = TelaJogador.new(self)
	add_child(_jogador)
	Rede.mudou.connect(_pintar_vitoria)
	Partida.aviso.connect(avisar)
	Partida.vendeu.connect(func(n: int) -> void: avisar("Venda: %d %s por %s" % [n, "pote" if n == 1 else "potes", Dados.dinheiro(n * Dados.PRECO_POTE)]))
	Partida.ganhou_ponto.connect(func() -> void:
		avisar("Você ganhou 1 ponto de skill! Aperte [K]")
		_pintar_skills())
	Partida.venceu.connect(_vitoria)
	if Partida.tempo > 0.0:
		mostrar_tela("WHEY TO A MILLION", "Partida salva:  %s\n\n%s" % [_resumo(), _comandos()], "Continuar", true)
	else:
		mostrar_tela("WHEY TO A MILLION", "Fature $ 1.000.000 no menor tempo.\n\n" + _comandos(), "Começar")
	if Rede.ligada() and not Rede.respondeu:
		_jogador.abrir()


func nota_inicial(t: String) -> void:
	_t_texto.text = t + "\n\n" + _t_texto.text


func _resumo() -> String:
	var fim := Partida.tempo_final > 0.0
	return "%s %s   •   faturamento %s" % ["meta batida em" if fim else "tempo", Dados.relogio(Partida.tempo_final if fim else Partida.tempo), Dados.dinheiro(Partida.faturamento)] + ("\nO jogo foi atualizado desde o começo desta partida. O tempo dela não valerá para o ranking." if Partida.mudou_versao else "\nEsta partida está fora do ranking: %s." % Rede.MOTIVOS.get(Partida.fora, "") if Partida.fora != "" and Rede.nome != "" else "")


func _comandos() -> String:
	return "W A S D  andar        ESPAÇO  pular        1 2  ferramentas\nBotão esquerdo  segurar, usar ou colocar        Botão direito  lançar ou cancelar\nRODA  aproximar        R  girar        E  interagir\nB  loja        K  skills        TAB  ranking        SHIFT  repetir compra        ESC  pausar\n\nPrimeiros passos: segure a vaca e solte na plataforma de ordenha. O leite segue sozinho pelo tubo.\nDepois, leve os potes ao caminhão, na mão ou por esteira. Com 100 ele sai sozinho; [E] nele despacha antes.\nMáquinas só operam encaixadas: SAÍDA (amarelo) na ENTRADA (azul), encostadas ou por tubo."


# ------------------------------------------------------------------ montagem

func _fundo(cor := Color(NAVY, 0.86), raio := 9, margem := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = cor
	s.set_corner_radius_all(raio)
	s.set_content_margin_all(margem)
	return s


func _painel(pai: Control, ancora: int, desloc: Vector2, tam: Vector2) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _fundo())
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = tam
	pai.add_child(p)
	p.set_anchors_and_offsets_preset(ancora, Control.PRESET_MODE_MINSIZE)
	p.position += desloc
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	return v


func _rotulo(pai: Node, t: String, tam: int, cor := Color.WHITE, alinha := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", cor)
	l.horizontal_alignment = alinha
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pai.add_child(l)
	return l


func _linha(pai: Node, nome: String, tam: int, cor := Color.WHITE) -> Label:
	var h := HBoxContainer.new()
	pai.add_child(h)
	var n := _rotulo(h, nome, 13, CLARO)
	n.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return _rotulo(h, "", tam, cor, HORIZONTAL_ALIGNMENT_RIGHT)


func _montar_jogo() -> void:
	var a := _painel(_jogo, Control.PRESET_TOP_LEFT, Vector2(18, 18), Vector2(300, 0))
	_rotulo(a, "FATURAMENTO", 13, CLARO)
	_fat = _rotulo(a, "", 26)
	_barra = ProgressBar.new()
	_barra.max_value = Dados.META
	_barra.step = 1.0
	_barra.show_percentage = false
	_barra.custom_minimum_size.y = 10
	_barra.add_theme_stylebox_override("background", _fundo(Color("38505c"), 5, 0))
	_barra.add_theme_stylebox_override("fill", _fundo(Color("35c4c0"), 5, 0))
	a.add_child(_barra)
	_rotulo(a, "de $ 1.000.000", 12, Color("c3dcdc"), HORIZONTAL_ALIGNMENT_RIGHT)
	var b := _painel(_jogo, Control.PRESET_TOP_LEFT, Vector2(18, 152), Vector2(300, 0))
	_saldo = _linha(b, "SALDO", 21)
	var c := _painel(_jogo, Control.PRESET_CENTER_TOP, Vector2(-90, 18), Vector2(180, 0))
	_tempo = _rotulo(c, "", 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_hora = _rotulo(c, "", 13, CLARO, HORIZONTAL_ALIGNMENT_CENTER)
	var d := _painel(_jogo, Control.PRESET_TOP_RIGHT, Vector2(-288, 18), Vector2(270, 0))
	_prod = _linha(d, "PRODUÇÃO", 20)
	_garg = _linha(d, "GARGALO", 16, Color("ffc46b"))
	_pontos = _linha(d, "SKILLS [K]", 16)
	# ferramentas
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_jogo.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 18)
	h.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for t: String in ["1  Manuseio", "2  Chave", "B  Loja"]:
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(112, 46)
		h.add_child(p)
		_rotulo(p, t, 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		_slots.append(p)
	# mira, dica e aviso
	var m := Panel.new()
	m.add_theme_stylebox_override("panel", _fundo(Color(1, 1, 1, 0.85), 3, 0))
	m.custom_minimum_size = Vector2(6, 6)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jogo.add_child(m)
	m.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_dica = _faixa(0.63, 16, Color(NAVY, 0.8))
	_aviso = _faixa(0.24, 18, Color(TEAL, 0.92))


func _faixa(altura: float, tam: int, cor: Color) -> Label:
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.anchor_right = 1.0
	c.anchor_top = altura
	c.anchor_bottom = altura
	_jogo.add_child(c)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_stylebox_override("normal", _fundo(cor, 8, 9))
	c.add_child(l)
	return l


func _montar_loja() -> void:
	_loja = CenterContainer.new()
	_loja.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_loja)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _fundo(Color(NAVY, 0.96), 12, 22))
	_loja.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	_rotulo(v, "LOJA", 24)
	var g := HBoxContainer.new()
	g.add_theme_constant_override("separation", 22)
	v.add_child(g)
	for grupo: Array in [["VACAS", Dados.RACAS], ["PEÇAS", Dados.PECAS]]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		g.add_child(col)
		_rotulo(col, grupo[0], 14, CLARO)
		for id: String in grupo[1]:
			var b := Button.new()
			b.custom_minimum_size = Vector2(450, 40)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 16)
			b.add_theme_stylebox_override("normal", _fundo(Color("24404e"), 7, 10))
			b.add_theme_stylebox_override("hover", _fundo(TEAL, 7, 10))
			b.add_theme_stylebox_override("pressed", _fundo(TEAL.darkened(0.2), 7, 10))
			b.add_theme_stylebox_override("disabled", _fundo(Color("1c323d"), 7, 10))
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.pressed.connect(func() -> void:
				abrir_loja(false)
				mundo.jogador.por_na_mao(id))
			col.add_child(b)
			var pr := Label.new()
			pr.add_theme_font_size_override("font_size", 16)
			pr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
			pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			pr.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(pr)
			b.text = "%s  –  %s" % [grupo[1][id].nome, grupo[1][id].nota]
			_botoes[id] = [b, pr]
	_rotulo(v, "Cada unidade custa 5% a mais que a anterior. Esteiras e tubo têm preço fixo.   [B] fecha", 13, CLARO)
	_loja.visible = false


func _montar_skills() -> void:
	_skills = CenterContainer.new()
	_skills.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_skills)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _fundo(Color(NAVY, 0.96), 12, 22))
	_skills.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	_rotulo(v, "SKILLS", 24)
	_sk_topo = _rotulo(v, "", 16, Color("ffc46b"))
	var g := HBoxContainer.new()
	g.add_theme_constant_override("separation", 18)
	v.add_child(g)
	for ramo: String in Dados.SKILLS:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		g.add_child(col)
		_rotulo(col, ramo, 14, CLARO)
		for s: Dictionary in Dados.SKILLS[ramo]:
			var b := Button.new()
			b.custom_minimum_size = Vector2(300, 78)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 16)
			b.add_theme_stylebox_override("hover", _fundo(TEAL, 7, 10))
			b.add_theme_stylebox_override("pressed", _fundo(TEAL.darkened(0.2), 7, 10))
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.pressed.connect(func() -> void: _clicar_skill(s.id))
			col.add_child(b)
			_sk_botoes[s.id] = [b, s]
	_rotulo(v, "Em cada ramo, a ordem é de cima para baixo. A escolha não se desfaz.   [K] fecha", 13, CLARO)
	_skills.visible = false


## Primeiro clique escolhe, segundo confirma: a escolha não tem volta.
func _clicar_skill(id: String) -> void:
	if _sk_escolha != id:
		_sk_escolha = id
	elif Partida.aprender(id):
		_sk_escolha = ""
		avisar("Skill aprendida: " + _sk_botoes[id][1].nome)
	_pintar_skills()


func _pintar_skills() -> void:
	var livres := Partida.pontos_livres()
	var falta := "" if Partida.pontos_ganhos >= Dados.PONTOS_EM.size() else "      Próximo ponto ao faturar " + Dados.dinheiro(Dados.PONTOS_EM[Partida.pontos_ganhos])
	_sk_topo.text = _texto_pontos(livres) + falta
	for id: String in _sk_botoes:
		var b: Button = _sk_botoes[id][0]
		var s: Dictionary = _sk_botoes[id][1]
		var tem := Partida.tem(id)
		var pode := livres > 0 and Partida.liberada(id)
		b.disabled = not pode
		b.text = s.nome + ("   (aprendida)" if tem else "") + "\n" + ("Clique de novo para confirmar" if pode and _sk_escolha == id else s.nota)
		b.add_theme_stylebox_override("normal", _fundo(Color("b9791a") if _sk_escolha == id else Color("24404e"), 7, 10))
		b.add_theme_stylebox_override("disabled", _fundo(TEAL.darkened(0.25) if tem else Color("1c323d"), 7, 10))
		b.add_theme_color_override("font_disabled_color", Color.WHITE if tem else Color("8ba3ad"))


func _texto_pontos(n: int) -> String:
	return "%d %s" % [n, "ponto livre" if n == 1 else "pontos livres"]


func _montar_tela() -> void:
	_tela = ColorRect.new()
	(_tela as ColorRect).color = NAVY       # esconde o terreno durante a pausa
	_tela.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_tela)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tela.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 26)
	c.add_child(v)
	_t_titulo = _rotulo(v, "", 48, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_t_texto = _rotulo(v, "", 18, Color("cfe6ee"), HORIZONTAL_ALIGNMENT_CENTER)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_t_botao = _botao_grande(h, TEAL)
	_t_botao.pressed.connect(func() -> void:
		if _antes.is_empty():
			continuar()
		else:
			_voltar())
	_t_nova = _botao_grande(h, Color("2f4c5a"))
	_t_nova.pressed.connect(func() -> void:
		if _antes.is_empty():
			_confirmar_nova()
		else:
			mundo.nova_partida())
	_t_dados = _botao_grande(h, Color("2f4c5a"))
	_t_dados.text = "Ranking e dados"
	_t_dados.pressed.connect(func() -> void: _jogador.abrir())


func _botao_grande(pai: Control, cor: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(240, 56)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_stylebox_override("normal", _fundo(cor, 10, 10))
	b.add_theme_stylebox_override("hover", _fundo(cor.lightened(0.15), 10, 10))
	b.add_theme_stylebox_override("pressed", _fundo(cor.darkened(0.2), 10, 10))
	b.focus_mode = Control.FOCUS_NONE
	pai.add_child(b)
	return b


# ------------------------------------------------------------------ telas

func mostrar_tela(titulo: String, texto: String, botao: String, com_nova := false) -> void:
	_antes = []
	_t_nova.text = "Nova partida"
	_t_nova.visible = com_nova
	_t_dados.visible = Rede.ligada()
	_na_vitoria = false
	Partida.jogando = false
	get_tree().paused = true
	_loja.visible = false
	_skills.visible = false
	_ranking.visible = false
	_t_titulo.text = titulo
	_t_texto.text = texto
	_t_botao.text = botao
	_tela.visible = true
	_jogo.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Nova partida apaga a atual, então pede um segundo clique.
func _confirmar_nova() -> void:
	var volta := [_t_titulo.text, _t_texto.text, _t_botao.text, true]
	mostrar_tela("NOVA PARTIDA?", "Isto apaga a partida atual:  %s\n\nNão dá para desfazer." % _resumo(), "Voltar", true)
	_t_nova.text = "Apagar e começar"
	_t_dados.visible = false
	_antes = volta


func _voltar() -> void:
	mostrar_tela.callv(_antes)


func pausar(extra := "") -> void:
	var salvou: bool = mundo.salvar()
	mostrar_tela("PAUSA", "Cronômetro parado em %s\n%s%s" % [Dados.relogio(Partida.tempo), "Partida salva" if salvou else "ATENÇÃO: não consegui salvar. Veja se há espaço no disco", extra + ("\n" + Rede.estado_metricas() if Rede.ligada() else "")], "Continuar", true)


func continuar() -> void:
	_tela.visible = false
	_jogo.visible = true
	get_tree().paused = false
	Partida.jogando = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _vitoria() -> void:
	mostrar_tela("META BATIDA!", "", "Continuar", true)
	_na_vitoria = true
	_pintar_vitoria()


## O resultado do envio chega depois, com a tela já aberta.
func _pintar_vitoria() -> void:
	if _na_vitoria and _antes.is_empty():
		var fora := "\nEsta partida está fora do ranking: %s." % Rede.MOTIVOS.get(Partida.fora, "") if Partida.fora != "" and Rede.nome != "" else ""
		_t_texto.text = "Seu tempo: %s\n%s\nVocê pode continuar construindo sem cronômetro." % [Dados.relogio(Partida.tempo_final), "\n" + Rede.resultado + "\n" if Rede.resultado != "" and fora == "" else fora + "\n" if fora != "" else ""]


func abrir_loja(abrir: bool) -> void:
	_abrir(_loja, abrir)


func abrir_skills(abrir: bool) -> void:
	_sk_escolha = ""
	_pintar_skills()
	_abrir(_skills, abrir)


func abrir_ranking(abrir: bool) -> void:
	_abrir(_ranking, abrir)
	if abrir:
		_ranking.abrir()


## A loja, as skills e o ranking não param o relógio.
func _abrir(painel: Control, abrir: bool) -> void:
	if abrir:
		mundo.jogador.largar()
		mundo.jogador.cancelar()
	_loja.visible = abrir and painel == _loja
	_skills.visible = abrir and painel == _skills
	_ranking.visible = abrir and painel == _ranking
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if abrir else Input.MOUSE_MODE_CAPTURED


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if _jogador.visible:
		if e.physical_keycode == KEY_ESCAPE and Rede.respondeu:
			_jogador.fechar()
		return
	if e.physical_keycode == KEY_TAB and not _tela.visible:
		abrir_ranking(not _ranking.visible)
		get_viewport().set_input_as_handled()
	elif e.physical_keycode == KEY_B and not _tela.visible:
		abrir_loja(not _loja.visible)
	elif e.physical_keycode == KEY_K and not _tela.visible:
		abrir_skills(not _skills.visible)
	elif e.physical_keycode == KEY_ESCAPE:
		if _loja.visible or _skills.visible or _ranking.visible:
			abrir_loja(false)
		elif not _antes.is_empty():
			_voltar()
		elif _tela.visible and Partida.tempo > 0.0:
			continuar()
		elif not _tela.visible:
			pausar("\n\n" + _comandos())


func _notification(o: int) -> void:
	if o == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not _tela.visible and DisplayServer.get_name() != "headless":
		pausar()


func avisar(t: String) -> void:
	_aviso.text = t
	_aviso_t = 3.0


func _process(dt: float) -> void:
	if not _jogo.visible:
		return
	_fat.text = Dados.dinheiro(Partida.faturamento)
	_barra.value = Partida.faturamento
	_saldo.text = Dados.dinheiro(Partida.saldo)
	_saldo.add_theme_color_override("font_color", Color("ff9c8f") if Partida.saldo < 0 else Color.WHITE)
	_tempo.text = Dados.relogio(Partida.tempo_final if Partida.tempo_final > 0.0 else Partida.tempo)
	var h := Partida.hora()
	_hora.text = "%02d:%02d na fazenda" % [int(h), int(fmod(h, 1.0) * 60.0)]
	_prod.text = "%d potes/min" % Partida.potes_por_minuto()
	_garg.text = mundo.gargalo()
	_pontos.text = _texto_pontos(Partida.pontos_livres())
	_pontos.add_theme_color_override("font_color", Color("ffc46b") if Partida.pontos_livres() > 0 else Color.WHITE)
	for i in _slots.size():
		_slots[i].add_theme_stylebox_override("panel", _estilo_slot(mundo.jogador.ferramenta == i + 1))
	_dica.text = mundo.jogador.dica()
	_dica.visible = _dica.text != "" and not _loja.visible and not _skills.visible and not _ranking.visible
	_aviso_t -= dt
	_aviso.visible = _aviso_t > 0.0
	if _loja.visible:
		for id: String in _botoes:
			var preco := Partida.preco(id)
			_botoes[id][0].text = "%s  –  %s" % [(Dados.RACAS if Dados.RACAS.has(id) else Dados.PECAS)[id].nome, Partida.nota(id)]
			_botoes[id][1].text = Dados.dinheiro(preco) + ("/m" if id in Dados.POR_METRO else "")
			_botoes[id][0].disabled = not Partida.pode_pagar(preco) and not (id in Dados.COM_METROS_GRATIS and Partida.metros_gratis > 0)


var _estilos := {}
func _estilo_slot(ativo: bool) -> StyleBoxFlat:
	if not _estilos.has(ativo):
		var s := _fundo(Color(TEAL if ativo else NAVY, 0.92), 8, 8)
		if ativo:
			s.set_border_width_all(2)
			s.border_color = Color.WHITE
		_estilos[ativo] = s
	return _estilos[ativo]
