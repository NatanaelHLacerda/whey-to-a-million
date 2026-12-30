class_name TelaModos
extends VBoxContainer
## Os dois modos (ficha 10): o cartão de cada um no menu, o fim da corrida e a passagem da fazenda para o Modo livre.
## Usa a tela do menu (Hud.mostrar_tela). Cada modo tem a sua fazenda, e as duas continuam trabalhando.

const TROCAR := "MODO DE JOGO"
const FIM := "META BATIDA!"
const TEXTOS := {
	"livre": "Sem cronômetro e sem fim. Suba de patente no seu ritmo.",
	"corrida": "Fature $ 1 milhão no menor tempo. Vale para o ranking.",
}

var hud: Hud
var _status := {}      # modo -> como está a fazenda dele
var _cartoes := {}     # modo -> o botão dele
var _tag: Label
var _trocando := false


func _init(h: Hud) -> void:
	hud = h


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	for m: String in Rede.MODOS:
		var cor: Color = Estilo.VERDE if m == "livre" else Color("8a4b10")
		var b := Button.new()
		b.custom_minimum_size = Vector2(480, 112)
		Estilo.botao(b, cor, 21, 12)
		b.pressed.connect(escolher.bind(m))
		add_child(b)
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 2)
		b.add_child(v)
		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(h)
		Estilo.texto(h, Rede.MODOS[m].to_upper(), 23, Color.WHITE, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if m == "livre":
			_tag = Estilo.etiqueta(h, "BOM PARA COMEÇAR", 13, Estilo.OURO, Estilo.TINTA)
		Estilo.texto(v, TEXTOS[m], 15, Color("f3ecd9"), false, true)
		_status[m] = Estilo.texto(v, "", 16, Color("ffe9a8"), true)
		_cartoes[m] = b
	# o jogo de verdade: vem antes dos dois modos
	var t := Button.new()
	t.text = "JOGAR"
	t.custom_minimum_size = Vector2(480, 76)
	Estilo.botao(t, Estilo.VERDE, 28, 12)
	t.pressed.connect(func() -> void: _fazer(Rede.abrir_prototipo, "Abrindo a sua fazenda..."))
	add_child(t)
	move_child(t, 0)
	Rede.mudou.connect(pintar)


func pintar() -> void:
	if not visible or not is_inside_tree():
		return
	var tem := false
	for m: String in _status:
		var f := Rede.fazenda_em(m)
		tem = tem or not f.is_empty()
		_status[m].text = "Começar" if f.is_empty() else ("Ver o resultado:  " if m == "corrida" and f.get("fim", false) else "Continuar:  ") + resumo(m, f)
	_tag.visible = not tem
	_cartoes.livre.visible = Rede.modo == "livre" or not Rede.fazenda_em("livre").is_empty()      # a fábrica de antes, só para quem já a tem


## Uma linha sobre a fazenda de um modo.
static func resumo(m: String, f: Dictionary) -> String:
	var fat := Dados.dinheiro(float(f.fat)) + " faturados"
	if m == "livre":
		return "patente %s, %s" % [Dados.PATENTES[Partida.patente_de(float(f.fat))].nome, fat]
	return ("meta batida" if f.get("fim", false) else fat) + (" em " + Dados.relogio(f.cronometro) if f.has("cronometro") else "") \
			+ (", fora do ranking" if f.get("fora", false) and Rede.nome != "" else "")      # a que só está na conta não diz a hora em que começou


func escolher(m: String) -> void:
	if m == Rede.modo:
		hud.continuar()
	else:
		_fazer(Rede.trocar_modo.bind(m), "Abrindo a fazenda...")


## Uma coisa por vez: enquanto a fazenda é guardada, os botões não respondem.
func _fazer(o_que: Callable, enquanto: String) -> void:
	if _trocando or hud._saindo:
		return
	_trocando = true
	var texto := hud._t_texto.text
	hud._t_texto.text = enquanto
	var e = await o_que.call()
	if not is_inside_tree():      # a outra fazenda já abriu
		return
	_trocando = false
	hud._t_texto.text = texto + "\n\n" + e if e is String and e != "" else texto


func ocupada() -> bool:
	return _trocando


# ------------------------------------------------------------------ telas

## Pelo menu, no meio do jogo.
func trocar() -> void:
	hud.mostrar_tela(TROCAR, "Cada modo tem a sua fazenda. Elas não se misturam, e a que você deixa continua trabalhando.", "Voltar")
	hud.acoes = {"botao": hud.abrir_menu, "voltar": hud.abrir_menu, "modo": levar}
	hud._t_modo.text = "Levar esta fazenda para o Modo livre"
	hud._t_modo.visible = Rede.modo == "corrida" and Partida.tempo > 0.0 and not Partida.acabou()


## O Speed run acaba na meta. A pessoa escolhe o que fazer com a fazenda.
func fim() -> void:
	hud.mostrar_tela(FIM, "", "Levar para o Modo livre", true)
	hud._t_nova.text = "Correr de novo"
	hud._t_visitar.text = "Ver o ranking"
	hud._t_visitar.visible = Rede.ligada()
	hud._t_dados.visible = false
	hud._t_modo.text = "Trocar de modo"
	hud._t_modo.visible = true
	hud.acoes = {"botao": levar, "nova": de_novo, "modo": trocar_do_fim, "visitar": hud.abrir_ranking.bind(true), "voltar": fim}
	pintar_fim()


## O lugar no ranking chega depois, com a tela já aberta.
func pintar_fim() -> void:
	if hud._t_titulo.text != FIM or _trocando:
		return
	var t := "Você faturou $ 1 milhão em %s!" % Dados.relogio(Partida.tempo_final)
	if Partida.mudou_versao and Rede.nome != "":
		t += "\n\nO jogo foi atualizado durante a corrida, e o tempo não entra no ranking."
	elif Partida.fora != "" and Rede.nome != "":
		t += "\n\nEsta corrida está fora do ranking: %s." % Rede.MOTIVOS.get(Partida.fora, "")
	elif Rede.resultado != "":
		t += "\n\n" + Rede.resultado
	hud._t_texto.text = t + "\n\nA corrida acabou. A fazenda pode continuar no Modo livre, com o dinheiro e as skills dela."


func trocar_do_fim() -> void:
	trocar()
	hud.acoes.botao = fim
	hud.acoes.voltar = fim


func de_novo() -> void:
	var antes := _voltar()
	hud.mostrar_tela("CORRER DE NOVO?", "Isto apaga a fazenda desta corrida e começa outra do zero. O tempo que você fez continua valendo no ranking.\n\nNão dá para desfazer.", "Voltar", true)
	hud._t_nova.text = "Apagar e correr de novo"
	hud._t_dados.visible = false
	hud.acoes = {"botao": antes, "voltar": antes, "nova": func() -> void: _fazer(Rede.apagar_fazenda, "Começando...")}


func _voltar() -> Callable:
	return fim if Partida.acabou() else trocar


func levar() -> void:
	var la := Rede.fazenda_em("livre")
	var antes := _voltar()
	var vai := func() -> void: _fazer(Rede.levar_ao_livre, "Levando a fazenda...")
	if la.is_empty() and Partida.acabou():
		vai.call()
	elif la.is_empty():
		hud.mostrar_tela("LEVAR PARA O MODO LIVRE?", "A fazenda, o dinheiro e as skills vão junto, e a corrida acaba aqui, sem tempo no ranking.\n\nNão dá para desfazer.", "Voltar", true)
		hud._t_nova.text = "Levar a fazenda"
		hud.acoes = {"botao": antes, "voltar": antes, "nova": vai}
	else:
		hud.mostrar_tela("QUAL FAZENDA FICA?", "O Modo livre já tem uma fazenda, e só cabe uma.\n\nA do Modo livre:  %s\nA da corrida:  %s\n\nA que você não escolher é apagada. Não dá para desfazer." % [resumo("livre", la), Dados.dinheiro(Partida.faturamento) + " faturados"], "Ficar com a da corrida", true)
		hud._t_nova.text = "Ficar com a do Modo livre"
		hud._t_nova.visible = Partida.acabou()      # a que ainda corre não precisa sair: basta voltar
		hud._t_modo.text = "Voltar"
		hud._t_modo.visible = true
		hud.acoes = {"botao": vai, "voltar": antes, "modo": antes, "nova": func() -> void: _fazer(Rede.apagar_fazenda.bind("livre"), "Abrindo a fazenda...")}
	hud._t_dados.visible = false
