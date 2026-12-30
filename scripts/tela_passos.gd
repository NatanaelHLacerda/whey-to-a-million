class_name TelaPassos
extends ColorRect
## Pergunta, uma vez, se o jogador aceita o registro das ações dele. Sem resposta, nada é registrado.

const TITULO := "PODEMOS REGISTRAR O QUE VOCÊ FAZ NO JOGO?"
const TEXTO := "Queremos estudar como as pessoas jogam, para melhorar o jogo. Se você aceitar, o servidor guarda as suas ações: comprar, mover e vender peças, pegar potes, abrir a loja, escolher skills, visitar fazendas e usar as frases prontas do chat.\n\nVai com um número no lugar do seu nome. A sua voz nunca é gravada. Cada registro é apagado em 90 dias.\n\nO jogo é igual para quem não aceita. Você pode mudar de ideia quando quiser: tecla O, Registro de ações. Desligar apaga o que já foi guardado.\n\nTem menos de 18 anos? Chame um responsável para escolher com você."

var hud: Hud


func _init(h: Hud) -> void:
	hud = h


func _ready() -> void:
	color = Hud.NAVY
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 820
	v.add_theme_constant_override("separation", 26)
	c.add_child(v)
	hud._rotulo(v, TITULO, 30, Estilo.OURO, HORIZONTAL_ALIGNMENT_CENTER).add_theme_font_override("font", Estilo.forte())
	hud._rotulo(v, TEXTO, 19, Color.WHITE).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	for aceita: bool in [true, false]:      # os dois iguais: nenhum empurra a resposta
		var b := hud._botao_grande(h, Color("2f4c5a"))
		b.text = "Aceito" if aceita else "Não aceito"
		b.pressed.connect(responder.bind(aceita))
	visible = false


func responder(aceita: bool) -> void:
	Rede.definir_passos(aceita)
	visible = false
	hud.entrar_direto()      # se a pergunta apareceu enquanto a fazenda do outro modo abria
