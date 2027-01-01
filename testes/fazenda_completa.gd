extends Node
## A fazenda completa, para jogar à mão: 17 linhas de produção ligadas, potes rodando nas esteiras e dinheiro de sobra.
##   godot --path . res://testes/fazenda_completa.tscn
## Não é teste automático nem aparece no jogo. Não usa a internet nem a partida salva neste computador. Cada vez que abre, começa de novo.

const LINHAS := 17          # lado a lado, com espaço para andar entre elas
const DE_LINHA_EM_LINHA := 5
const VOLTAS := [20, 26, -18, -24]      # onde ficam as voltas de esteira, com corredor entre elas
const LARGO := 40
const POTES := 240          # nas voltas: longe do limite do jogo (400), que pararia as embaladoras

var m: Node3D
var _espera := 0.0


func _ready() -> void:
	Salvo.arquivo = "user://fazenda_completa.save"
	Rede.servidor = ""
	Rede.exige_conta = false
	Rede.arquivo = "user://fazenda_completa.cfg"
	Rede.pasta = "user://fazenda_completa_enviar"
	Rede.conta_em = "user://fazenda_completa_conta.json"
	Rede.carregar()
	Rede.sabe_modos = true
	Rede.modo = "livre"
	Rede.entrada = false      # senão o jogo leva para o começo, como faz com quem ainda não vendeu nada
	Salvo.arquivo = Salvo.caminho("livre")
	Salvo.apagar()
	_trocar.call_deferred()


## A fazenda vira a cena principal, para a pausa e o menu funcionarem como no jogo.
func _trocar() -> void:
	var raiz := get_tree().root
	m = load("res://principal.tscn").instantiate()
	raiz.add_child(m)
	get_tree().current_scene = m
	raiz.remove_child(self)
	m.add_child(self)
	Partida.saldo = 1e9
	Partida.skills.assign(["firme", "coleta"])
	_linhas()
	_voltas()
	m.recalcular()
	_encher_cochos()
	m.hud.continuar()
	m.hud.avisar("Fazenda completa de teste: nada daqui vai para a sua partida")
	_contar()


func _linhas() -> void:
	for i in range(1, LINHAS):      # a do meio já vem com a fazenda
		var x := (i + 1) / 2 * DE_LINHA_EM_LINHA * (1 if i % 2 else -1)
		for q: Array in [["receptor", 4], ["maquina", 1], ["embaladora", -1], ["posto", 6], ["tubo", 8], ["tubo", 9]]:
			m.por_peca(q[0], Vector2i(x, q[1]), 0)
		m.prender_vaca(m.chegar_vaca("holandesa"), m.por_peca("cercado", Vector2i(x - 1, 10), 0))
		for z in [-2, -3]:
			m.por_peca("esteira", Vector2i(x, z), 0)
	var ponta := LINHAS / 2 * DE_LINHA_EM_LINHA
	for x in range(-ponta, ponta + 1):
		m.por_peca("rapida", Vector2i(x, -4), 1 if x < 0 else 3 if x > 0 else 0)
	for z in [-2, -3]:
		m.por_peca("esteira", Vector2i(0, z), 0)
	for z in [-5, -6, -7]:
		m.por_peca("rapida", Vector2i(0, z), 0)


func _voltas() -> void:
	var inicios := []
	for z: int in VOLTAS:
		for x0: int in [-46, 6]:
			for x in LARGO:
				m.por_peca("esteira", Vector2i(x0 + x, z), 1 if x < LARGO - 1 else 2)
				m.por_peca("esteira", Vector2i(x0 + x, z + 1), 3 if x > 0 else 0)
			inicios.append(Vector2i(x0, z))
	m.recalcular()
	var n := POTES / inicios.size()
	for v: Vector2i in inicios:
		for k in n:
			m.criar_produto(Vector3(v.x + 1.0 + k * (LARGO - 2.0) / n, 0.84, v.y + 0.5))


func _encher_cochos() -> void:
	for p: Peca in m.pecas:
		if p.tipo == "cercado":
			p.racao = Dados.COCHO_S


func _process(dt: float) -> void:
	_espera += dt
	if m and _espera > 20.0:
		_espera = 0.0
		_encher_cochos()
		_contar()


func _contar() -> void:
	var soam: Array = m.pecas.filter(func(p: Peca) -> bool: return p.tipo in m.SOAM)
	print("FAZENDA %d peças, %d canos, %d potes, %d no chão, %d vendidos, %d de %d máquinas trabalhando, %d FPS" % [m.pecas.size(), m.canos.size(), m.produtos.size(), m.no_chao, Partida.potes_vendidos,
		soam.filter(func(p: Peca) -> bool: return p._ativo > 0.0).size(), soam.size(), Engine.get_frames_per_second()])
