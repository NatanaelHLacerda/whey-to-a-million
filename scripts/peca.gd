class_name Peca
extends StaticBody3D
## Uma peça da fábrica: cercado, posto, receptor, máquina, embaladora, esteira, tubo, alimentador ou vaga de caminhão.
## A frente da peça aponta para -Z quando giro = 0; é por ela que os produtos saem.

enum Luz { ESPERA, TRABALHA, PARADA, SOLTA }

const COR_LUZ := [Color("e0a52e"), Color("2e9e63"), Color("d0392e"), Color("8b959a")]
const SIMBOLO := ["II", "OK", "!", "SEM ENCAIXE"]       # símbolo junto da cor, para daltônicos
# Ligados pelo cano, mas as máquinas dele já atendem outros dois:
const SEM_MAQUINA := "mais uma máquina ao cano de leite: cada uma puxa de até 2 receptores"
const SEM_WHEY := "mais uma máquina ao cano de whey: cada uma alimenta até 2 embaladoras"
const ALTURA := {"cercado": 1.2, "posto": 2.0, "receptor": 2.4, "maquina": 2.4, "embaladora": 2.0, "esteira": 0.6, "rapida": 0.6, "tubo": 0.5, "cruzamento": 0.8, "alimentador": 2.1, "vaga": 2.5}
const ALTURA_TUBO := 0.35      # o centro do tubo: passa por baixo da esteira e dá para pular por cima
const RAIO_TUBO := 0.11
const ALTURA_CIMA := 0.68      # no cruzamento, o cano que passa por cima
const DIRECOES: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]

var tipo := ""
var celula := Vector2i.ZERO
var giro := 0
var mundo: Node3D

var estoque := 0.0          # receptor: litros; demais: potes
var ciclo := 0.0
var racao := Dados.COCHO_S  # só cercado
var vacas: Array[Vaca] = [] # só cercado
var fontes: Array[Peca] = []   # de onde esta peça puxa
var destinos: Array[Peca] = [] # receptores do posto, cercados do alimentador ou embaladoras da máquina
var falta := ""                # o que falta encaixar. Com algo aqui, a máquina não opera
var caminhao: Caminhao = null  # só vaga
var quebrada := false
var conserto := 0.0
var luz := Luz.ESPERA

var _ativo := 0.0
var _lampada: MeshInstance3D
var _simbolo: Label3D
var _marca: Label3D     # aparece através das outras peças enquanto esta estiver quebrada
var _trava: Node3D      # só esteira que termina num caminhão: a barra vermelha enquanto ele não volta
var _nivel: MeshInstance3D
var _cano: Node3D       # só tubo: o desenho, refeito quando a vizinhança muda
var _forma := []
var ramos := -1         # só tubo e cruzamento: com quais vizinhos ele se liga, um bit por lado (+x, −x, +z, −z). −1 = ainda não disse
var lote := 0.0          # só máquina: leite que ela já puxou e ainda está virando whey
var _litros := 0.0       # leite que passou por aqui neste passo
var _vazao := 0.0        # a média disso, em litros por segundo, para a dica na tela
var _racao_malha: MeshInstance3D


static func criar(t: String) -> Peca:
	var p := Peca.new()
	p.tipo = t
	p._montar()
	return p


## Largura x profundidade no terreno, já considerando o giro.
static func tamanho(t: String, g: int) -> Vector2i:
	var s: Vector2i = Dados.PECAS[t].tam
	return Vector2i(s.y, s.x) if g % 2 == 1 else s


func area() -> Rect2i:
	return Rect2i(celula, tamanho(tipo, giro))


func frente() -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.UP, -giro * PI / 2.0)


func posicionar(cel: Vector2i, g: int) -> void:
	celula = cel
	giro = g % 4
	var s := tamanho(tipo, giro)
	position = Vector3(cel.x + s.x / 2.0, 0, cel.y + s.y / 2.0)
	rotation = Vector3(0, -giro * PI / 2.0, 0)
	if tipo in Dados.ESTEIRAS:
		constant_linear_velocity = frente() * Dados.ESTEIRAS[tipo]


## Ponto onde o produto sai, no centro de uma célula, para cair certo na esteira.
func saida() -> Vector3:
	var s: Vector2i = Dados.PECAS[tipo].tam
	return to_global(Vector3(coluna(tipo), 0, -s.y / 2.0 - 0.5))


func nome() -> String:
	return Dados.PECAS[tipo].nome


func descricao() -> String:
	if quebrada:
		return nome() + ": quebrada. Use a chave inglesa [2]"
	if falta != "":
		return "%s sem operar: %s" % [nome(), falta]
	match tipo:
		"cercado":
			return "%s: %s, %s" % [nome(), "vazia" if vacas.is_empty() else vacas[0].nome(), "ração automática" if mundo.tem_alimentador(self) else "SEM RAÇÃO" if racao <= 0.0 else "ração para %d min" % ceili(racao / 60.0)]
		"alimentador":
			return "%s: cuida de %d de %d vacas" % [nome(), n_vacas(), Dados.VACAS_ALIMENTADOR]
		"receptor":
			return "%s: %d L de leite   •   %s   •   cada pote usa %d L" % [nome(), floori(estoque + 0.001), "sem leite chegando" if _vazao < 0.05 else "+%s L por segundo" % _numero(_vazao), roundi(Partida.litros_pote())]
		"posto":
			var perto: Array = vacas_ligadas()
			if perto.is_empty():
				return nome() + ": nenhuma vaca nas plataformas ligadas"
			if destinos.all(func(r: Peca) -> bool: return r.falta != ""):
				return nome() + (": o receptor precisa de mais uma máquina de whey" if destinos.any(func(r: Peca) -> bool: return r.falta.ends_with(SEM_MAQUINA)) else ": esperando o receptor, que está sem encaixe")
			if _vazao < 0.05:
				return nome() + (": o receptor está cheio" if destinos.all(func(r: Peca) -> bool: return r.estoque >= Dados.RECEPTOR_L - 0.1) else ": esperando leite")
			return "%s: tirando %s L por segundo de %d %s" % [nome(), _numero(_vazao), perto.size(), "vaca" if perto.size() == 1 else "vacas"]
		"maquina":
			return nome() + (": fazendo whey" if lote > 0.0 else ": esperando %d L no receptor" % roundi(Partida.litros_pote()))
		"embaladora":
			return nome() + (": embalando 1 pote" if ciclo > 0.0 else ": esperando whey da máquina" if estoque < 0.01 else ": próximo pote %d%%" % int(minf(estoque, 1.0) * 100.0))
		"tubo", "cruzamento":
			var nao: String = mundo.por_que_nao(celula)
			return nome() + ": " + (nao if nao != "" else mundo.o_que_liga(self))
	return nome()


static func _numero(v: float) -> String:
	return ("%.1f" % v).trim_suffix(".0").replace(".", ",")


## Vacas nas plataformas ligadas a este posto.
func vacas_ligadas() -> Array[Vaca]:
	var l: Array[Vaca] = []
	for c in fontes:
		l.append_array(c.vacas)
	return l


## Vacas nas plataformas que o alimentador abastece.
func n_vacas() -> int:
	return destinos.reduce(func(n: int, c: Peca) -> int: return n + c.vacas.size(), 0)


func vagas_para(raca: String) -> int:
	if tipo != "cercado":
		return 0
	if vacas.is_empty():
		return 1
	if vacas[0].raca != raca:
		return 0
	return Dados.RACAS[raca].por_cercado - vacas.size()


# ------------------------------------------------------------------ produção

func passo(dt: float) -> void:
	var fez := false
	if not parada() and falta == "":
		match tipo:
			"cercado":
				if not vacas.is_empty():
					racao = maxf(0.0, racao - dt)
				fez = vacas.any(func(v: Vaca) -> bool: return v.produzindo() and v.leite < Dados.UBERE_L)
			"alimentador":
				for c in destinos:
					c.racao = Dados.COCHO_S
					fez = true
			"posto": fez = _passo_posto(dt)
			"maquina": fez = _passo_maquina(dt)
			"embaladora": fez = _passo_embaladora(dt)
	_ativo = 1.0 if fez else maxf(0.0, _ativo - dt)
	_vazao = lerpf(_vazao, _litros / dt, minf(1.0, dt * 2.0))
	_litros = 0.0
	if tipo == "receptor":
		_ativo = 1.0 if estoque > 0.0 else 0.0
		_nivel.scale.y = maxf(0.02, estoque / Dados.RECEPTOR_L)
	elif tipo == "cercado":
		_racao_malha.scale.y = maxf(0.03, racao / Dados.COCHO_S)
	if _lampada:
		_mudar_luz(Luz.PARADA if parada() else Luz.SOLTA if falta != "" else (Luz.TRABALHA if _ativo > 0.0 else Luz.ESPERA))


func _litros_por_s() -> float:
	return Partida.ppm(tipo) * Partida.litros_pote() / 60.0


## Postos ligados às mesmas vacas dividem o leite por igual. O que um não consegue tirar fica para os outros.
func _passo_posto(dt: float) -> bool:
	var resta := _litros_por_s() * dt
	var fez := false
	for v in vacas_ligadas():
		var cota := v.leite / maxi(1, v.postos)
		v.postos -= 1
		for r in destinos:
			if r.falta != "":
				continue
			var l := v.tirar(minf(minf(resta, cota), Dados.RECEPTOR_L - r.estoque))
			if l > 0.0:
				r.estoque += l
				r._litros += l
				_litros += l
				resta -= l
				cota -= l
				Partida.gastar(l / 50.0 * Partida.salario(), "Ordenha")
				fez = true
	return fez


func _passo_maquina(dt: float) -> bool:
	if estoque >= 3.0:
		return false
	var resta := _litros_por_s() * dt
	var fez := false
	while resta > 0.0:
		if lote <= 0.0:
			lote = _puxar_lote()
			if lote <= 0.0:
				break
		var l := minf(resta, lote)
		lote -= l
		resta -= l
		estoque += l / Partida.litros_pote()
		fez = true
	# juntando leite para o próximo lote também é trabalho: a luz segue verde
	return fez or fontes.any(func(r: Peca) -> bool: return r._vazao > 0.05)


## O leite de 1 pote, de uma vez. Assim o receptor enche e esvazia à vista do jogador.
func _puxar_lote() -> float:
	var l := Partida.litros_pote()
	var cheio: Peca = null      # dos receptores dela, o que tem mais leite
	for r in fontes:
		if r.falta == "" and r.estoque >= l - 0.001 and (cheio == null or r.estoque > cheio.estoque):
			cheio = r
	if cheio == null:
		return 0.0
	cheio.estoque = maxf(0.0, cheio.estoque - l)
	return l


func _passo_embaladora(dt: float) -> bool:
	for m in fontes:
		if m.estoque > 0.0:
			m._repartir_whey()
	if ciclo <= 0.0 and estoque >= 0.9999:
		estoque -= 1.0
		ciclo = 60.0 / Partida.ppm(tipo)
	if ciclo <= 0.0:
		return false
	ciclo -= dt
	if ciclo <= 0.0 and not mundo.soltar_produto(self):
		ciclo = 0.0001      # sem espaço: tenta de novo no próximo passo
		return false
	return true


## O whey da máquina vai em partes iguais para as embaladoras dela. A que está quebrada ou cheia não tira a parte da outra.
func _repartir_whey() -> void:
	var abertas := destinos.filter(func(e: Peca) -> bool: return e.falta == "" and not e.parada() and e.estoque < 3.0)
	for e in abertas:
		e.estoque += estoque / abertas.size()
	if abertas:
		estoque = 0.0


func parada() -> bool:
	return quebrada


## A chave inglesa conserta a quebra.
func usar_chave(dt: float) -> void:
	conserto += dt
	if conserto >= Dados.CONSERTO_S:
		conserto = 0.0
		Partida.consertos += 1
		quebrada = false
		Partida.aviso.emit("Conserto pronto: " + nome())


## A barra na ponta da esteira que termina num caminhão. Quem segura os potes é o mundo.
func travar_ponta(fechar: bool) -> void:
	if not _trava:
		if not fechar:
			return
		_trava = Node3D.new()
		Malhas.caixa(_trava, Vector3(0.96, 0.07, 0.05), Vector3(0, 0.85, -0.47), Color("d0392e"))
		for x in [-0.47, 0.47]:
			Malhas.caixa(_trava, Vector3(0.05, 0.3, 0.05), Vector3(x, 0.74, -0.47), Color("26343b"))
		add_child(_trava)
	_trava.visible = fechar


# ------------------------------------------------------------------ aparência

func _mudar_luz(nova: Luz) -> void:
	var texto: String = "FALTA MÁQUINA" if nova == Luz.SOLTA and falta in ["ligue " + SEM_MAQUINA, "ligue " + SEM_WHEY] else SIMBOLO[nova]
	if nova == luz and _simbolo.text == texto:
		return
	luz = nova
	_lampada.material_override = Malhas.material(COR_LUZ[luz], 1.2)
	if luz == Luz.PARADA and not _marca:
		_marca = Malhas.texto(self, "CONSERTAR", Vector3(0, ALTURA[tipo] + 1.3, 0), 30, Color.WHITE)
		_marca.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_marca.fixed_size = true
		_marca.pixel_size = 0.0011
		_marca.no_depth_test = true
		_marca.render_priority = 10
		_marca.outline_render_priority = 9
		_marca.outline_size = 14
		_marca.outline_modulate = Color("c0281c")
	if _marca:
		_marca.visible = luz == Luz.PARADA
	_simbolo.text = texto


## Esteira, tubo e vaga não fazem nada a cada passo.
func tem_passo() -> bool:
	return not (tipo in Dados.POR_METRO or tipo in Dados.CANOS or tipo == "vaga")


## A vaga e o tubo enterrado ou sob a esteira só servem para mirar: ninguém bate neles.
func camada() -> int:
	return 8 if tipo == "vaga" or (tipo == "tubo" and _forma and (_forma[1] or _forma[2])) else 1


func _montar() -> void:
	collision_layer = camada()
	collision_mask = 0
	var t: Vector2i = Dados.PECAS[tipo].tam
	var a: float = ALTURA[tipo]
	var navy := Color("142b38")
	var teal := Color("0b7e86")
	if tipo in Dados.ENCAIXES:
		_montar_encaixes()
	match tipo:
		"cercado":
			_montar_cercado()
			_montar_lampada(2.1)
			return
		"tubo", "cruzamento":
			return      # quem desenha é desenhar_tubo() ou desenhar_cruzamento(), que precisam conhecer os vizinhos
		"vaga":
			Malhas.caixa(self, Vector3(3, 0.02, 8), Vector3(0, 0.01, 0), Color("8d8f8c"))
			for x in [-1.42, 1.42]:
				Malhas.caixa(self, Vector3(0.12, 0.012, 8), Vector3(x, 0.022, 0), Color("f1c84b"))
			Malhas.caixa(self, Vector3(3, 0.012, 0.12), Vector3(0, 0.022, 3.94), Color("f1c84b"))
			Malhas.colisao(self, Vector3(3, 0.04, 8), Vector3(0, 0.02, 0))
			return
		"esteira", "rapida":
			var rapida := tipo == "rapida"
			Malhas.caixa(self, Vector3(0.96, 0.12, 1.0), Vector3(0, 0.54, 0), Color("37474f"))
			for x in [-0.47, 0.47]:
				Malhas.caixa(self, Vector3(0.06, 0.2, 1.0), Vector3(x, 0.53, 0), Color("d8743a") if rapida else teal)
				Malhas.caixa(self, Vector3(0.07, 0.45, 0.07), Vector3(x, 0.22, 0), navy)
			for z in ([-0.22, 0.22] if rapida else [0.0]):   # setas mostrando o sentido: duas na rápida
				for s in [-0.18, 0.18]:
					Malhas.caixa(self, Vector3(0.09, 0.012, 0.42), Vector3(s * 0.75, 0.604, z), Color("ffc46b"), Vector3(0, 45.0 * signf(s), 0))
			# bordas chanfradas: sem isto, o pote bate na quina da esteira seguinte e emperra
			var forma := ConvexPolygonShape3D.new()
			var pts := PackedVector3Array()
			for x in [-1, 1]:
				for z in [-1, 1]:
					pts.append(Vector3(x * 0.5, 0, z * 0.5))
					pts.append(Vector3(x * 0.5, a - 0.05, z * 0.5))
					pts.append(Vector3(x * 0.35, a, z * 0.35))
			forma.points = pts
			var col := CollisionShape3D.new()
			col.shape = forma
			add_child(col)
			physics_material_override = PhysicsMaterial.new()
			physics_material_override.friction = 1.0
			return
		"alimentador":
			Malhas.caixa(self, Vector3(0.9, 0.12, 1.9), Vector3(0, 0.06, 0), navy)
			for x in [-0.36, 0.36]:
				for z in [-0.75, 0.75]:
					Malhas.caixa(self, Vector3(0.08, 1.0, 0.08), Vector3(x, 0.55, z), Color("c3ccd0"))
			Malhas.caixa(self, Vector3(0.88, 0.75, 1.7), Vector3(0, 1.4, 0), Color("9fae4a"))
			Malhas.caixa(self, Vector3(0.94, 0.1, 1.8), Vector3(0, 1.82, 0), teal)
			Malhas.cilindro(self, 0.14, 0.7, Vector3(0, 0.75, 0), Color("dfe8ea"), Vector3.ZERO, 0.38)
			Malhas.cilindro(self, 0.09, 1.7, Vector3(0, 0.36, 0), Color("dfe8ea"), Vector3(90, 0, 0))
		"posto":
			Malhas.caixa(self, Vector3(0.9, 0.15, 1.9), Vector3(0, 0.08, 0), navy)
			Malhas.cilindro(self, 0.36, 1.0, Vector3(0, 0.7, 0.4), Color("dfe8ea"))
			Malhas.caixa(self, Vector3(0.5, 1.7, 0.4), Vector3(0, 0.95, -0.55), teal)
			for x in [-0.18, 0.18]:
				Malhas.cilindro(self, 0.05, 0.5, Vector3(x, 0.85, -0.8), Color("c3ccd0"), Vector3(35, 0, 0))
		"receptor":
			Malhas.cilindro(self, 0.92, 2.0, Vector3(0, 1.2, 0), Color("dfe8ea"))
			Malhas.cilindro(self, 0.94, 0.12, Vector3(0, 2.25, 0), teal)
			for x in [-0.6, 0.6]:
				Malhas.caixa(self, Vector3(0.12, 0.3, 0.12), Vector3(x * 1.2, 0.15, 0), navy)
				Malhas.caixa(self, Vector3(0.12, 0.3, 0.12), Vector3(0, 0.15, x * 1.2), navy)
			for g in 4:           # visor de nível nos quatro lados
				var v := Node3D.new()
				v.rotation_degrees.y = g * 90
				add_child(v)
				Malhas.caixa(v, Vector3(0.24, 1.5, 0.05), Vector3(0, 1.2, -0.92), navy)
			_nivel = Malhas.por(self, _malha_nivel(0.7), Vector3(0, 0.5, 0), Color("f7fbff"))
		"maquina":
			Malhas.caixa(self, Vector3(1.9, 1.7, 2.9), Vector3(0, 0.95, 0), Color("bcdcd8"))
			Malhas.caixa(self, Vector3(1.94, 0.18, 2.94), Vector3(0, 0.12, 0), navy)
			Malhas.cilindro(self, 0.55, 0.7, Vector3(0, 2.1, 0.6), Color("dfe8ea"))
			Malhas.cilindro(self, 0.35, 0.6, Vector3(0, 2.05, -0.7), teal, Vector3.ZERO, 0.2)
			for x in [-0.96, 0.96]:   # janela com as três etapas: separar, filtrar e secar
				for i in 3:
					Malhas.caixa(self, Vector3(0.04, 0.55, 0.7), Vector3(x, 1.15, 0.9 - i * 0.9), [Color("f7fbff"), Color("9fd0dc"), Color("f0dca8")][i])
		"embaladora":
			Malhas.caixa(self, Vector3(1.9, 1.5, 1.9), Vector3(0, 0.85, 0), Color("f1dfb4"))
			Malhas.caixa(self, Vector3(1.94, 0.18, 1.94), Vector3(0, 0.12, 0), navy)
			Malhas.cilindro(self, 0.3, 0.5, Vector3(0, 1.8, 0.3), teal, Vector3.ZERO, 0.6)
			Malhas.caixa(self, Vector3(0.7, 0.7, 0.05), Vector3(-0.5, 0.95, -0.95), Color("26343b"))
	Malhas.colisao(self, Vector3(t.x, a, t.y), Vector3(0, a / 2, 0))
	var titulo := {"alimentador": "RAÇÃO", "posto": "POSTO", "receptor": "RECEPTOR", "maquina": "MÁQUINA", "embaladora": "EMBALADORA"}[tipo] as String
	if tipo in ["maquina", "embaladora"]:
		for l in [-1, 1]:
			Malhas.texto(self, titulo, Vector3(l * (t.x / 2.0 - 0.02), 1.6 if tipo == "maquina" else 1.4, 0), 40, navy, Vector3(0, 90.0 * l, 0))
	if tipo == "alimentador":
		for l in [-1, 1]:
			Malhas.texto(self, titulo, Vector3(l * 0.445, 1.42, 0), 40, navy, Vector3(0, 90.0 * l, 0))
	_montar_lampada(a + 0.28)


func _montar_lampada(y: float) -> void:
	_lampada = Malhas.esfera(self, 0.13, Vector3(0, y, 0), COR_LUZ[0])
	_simbolo = Malhas.texto(self, "", Vector3(0, y + 0.34, 0), 56, Color.WHITE)
	_simbolo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_simbolo.outline_size = 14
	_simbolo.outline_modulate = Color("142b38")


## Caixa com a base no zero, para o nível subir ao mudar a escala.
func _malha_nivel(meia: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	for g in 4:
		var b := BoxMesh.new()
		b.size = Vector3(0.16, meia * 2.0, 0.08)
		st.append_from(b, 0, Transform3D(Basis(Vector3.UP, g * PI / 2.0), Vector3(0, meia, 0)) * Transform3D(Basis(), Vector3(0, 0, -0.93)))
	return st.commit()


## Bocais: uma ENTRADA atrás, com anel azul, e uma SAÍDA na frente, com anel amarelo.
func _montar_encaixes() -> void:
	var t: Vector2i = Dados.PECAS[tipo].tam
	var x := coluna(tipo)
	for lado: String in Dados.ENCAIXES[tipo]:
		var s := 1.0 if lado == "entra" else -1.0
		var cor := Color("4aa3cf") if lado == "entra" else Color("f1c84b")
		Malhas.cilindro(self, 0.14, 0.4, Vector3(x, ALTURA_TUBO, s * (t.y / 2.0 - 0.21)), Color("c3ccd0"), Vector3(90, 0, 0))
		Malhas.cilindro(self, 0.2, 0.08, Vector3(x, ALTURA_TUBO, s * (t.y / 2.0 - 0.05)), cor, Vector3(90, 0, 0))
		Malhas.cilindro(self, 0.11, 0.02, Vector3(x, ALTURA_TUBO, s * (t.y / 2.0 - 0.005)), Color("142b38"), Vector3(90, 0, 0))
		var face: float = {"posto": 0.76, "receptor": 0.95}.get(tipo, t.y / 2.0 - 0.01)
		var texto := Malhas.texto(self, "ENTRADA" if lado == "entra" else "SAÍDA", Vector3(x, 0.75 if tipo in ["posto", "cercado"] else 0.68, s * face), 20, Color("ffffff"), Vector3(0, 0.0 if s > 0.0 else 180.0, 0))
		texto.outline_size = 8
		texto.outline_modulate = Color("142b38")


## Onde fica o bocal na largura da peça. Com 2 m de largura, no metro da esquerda de quem olha para a frente dela;
## com 1 ou 3 m, no meio.
static func coluna(t: String) -> float:
	return -0.5 if Dados.PECAS[t].tam.x == 2 else 0.0


## Cada bocal, no mapa: a célula da máquina, a célula de fora, o que passa e se sai ou entra.
func encaixes() -> Array[Dictionary]:
	var l: Array[Dictionary] = []
	var t: Vector2i = Dados.PECAS[tipo].tam
	var f := Vector2(0, -1).rotated(giro * PI / 2.0)
	var p := Vector2(celula) + Vector2(tamanho(tipo, giro)) / 2.0 - f.orthogonal() * coluna(tipo)
	for lado: String in Dados.ENCAIXES.get(tipo, {}):
		var s := -1.0 if lado == "entra" else 1.0
		l.append({"dentro": Vector2i((p + f * s * (t.y / 2.0 - 0.5)).floor()), "fora": Vector2i((p + f * s * (t.y / 2.0 + 0.5)).floor()), "sai": lado == "sai", "passa": Dados.ENCAIXES[tipo][lado]})
	return l


## Dois canos que não se misturam. O que segue a frente da peça passa por cima do outro.
## vizinhos: como em desenhar_tubo. uteis: se cada cano, o do eixo x e o do eixo z, liga alguma coisa.
func desenhar_cruzamento(vizinhos: Array[int], uteis: Array[bool]) -> void:
	var forma := [vizinhos, false, false, giro, uteis]
	if forma == _forma:
		return
	if _forma.is_empty():
		Malhas.colisao(self, Vector3(1, ALTURA_TUBO + RAIO_TUBO, 0.3), Vector3(0, (ALTURA_TUBO + RAIO_TUBO) / 2.0, 0))
		Malhas.colisao(self, Vector3(0.3, ALTURA_TUBO + RAIO_TUBO, 1), Vector3(0, (ALTURA_TUBO + RAIO_TUBO) / 2.0, 0))
		Malhas.colisao(self, Vector3(0.7, ALTURA_CIMA + RAIO_TUBO, 0.3) if giro % 2 == 1 else Vector3(0.3, ALTURA_CIMA + RAIO_TUBO, 0.7), Vector3(0, (ALTURA_CIMA + RAIO_TUBO) / 2.0, 0))
	_forma = forma
	if _cano:
		_cano.free()
	_cano = Node3D.new()
	add_child(_cano)
	_cano.rotation.y = -rotation.y
	var navy := Color("142b38")
	var baixo := Vector3(0, ALTURA_TUBO, 0)
	var sobe := Vector3(0, ALTURA_CIMA - ALTURA_TUBO, 0)
	for i in 4:
		var d := DIRECOES[i]
		var deitado := Vector3(0, 0, 90) if i < 2 else Vector3(90, 0, 0)
		var cor := Color("4aa3cf") if uteis[i / 2] else Color("9aa5aa")
		var por_cima := (i < 2) == (giro % 2 == 1)
		var de := 0.27 if por_cima else 0.0
		Malhas.cilindro(_cano, RAIO_TUBO, 0.5 - de, d * (0.5 + de) / 2.0 + baixo, cor, deitado)
		if por_cima:
			Malhas.esfera(_cano, RAIO_TUBO, d * de + baixo, cor)
			Malhas.cilindro(_cano, RAIO_TUBO, sobe.y, d * de + baixo + sobe / 2.0, cor)
			Malhas.esfera(_cano, RAIO_TUBO, d * de + baixo + sobe, cor)
			Malhas.cilindro(_cano, RAIO_TUBO, de, d * de / 2.0 + baixo + sobe, cor, deitado)
			Malhas.cilindro(_cano, RAIO_TUBO + 0.025, 0.07, d * de + baixo + sobe / 2.0, navy)
		match vizinhos[i]:
			0:
				Malhas.cilindro(_cano, 0.16, 0.08, d * 0.46 + baixo, Color("f08a24"), deitado)
			2:
				Malhas.cilindro(_cano, 0.2, 0.07, d * 0.47 + baixo, navy, deitado)
			3:
				Malhas.esfera(_cano, RAIO_TUBO, d * 0.5 + baixo, cor)
				Malhas.cilindro(_cano, RAIO_TUBO, ALTURA_TUBO, d * 0.5 + baixo / 2.0, cor)
	Malhas.caixa(_cano, Vector3(0.4, 0.04, 0.4), Vector3(0, 0.02, 0), navy)
	Malhas.caixa(_cano, Vector3(0.1, ALTURA_TUBO, 0.1), baixo / 2.0, navy)
	Malhas.cilindro(_cano, RAIO_TUBO + 0.025, 0.1, baixo, navy, Vector3(90, 0, 0) if giro % 2 == 1 else Vector3(0, 0, 90))


## vizinhos: 4 lados (+x, −x, +z, −z), 0 = nada, 1 = tubo, 2 = peça ligada, 3 = tubo enterrado. Ponta laranja = solta.
## Enterrado: na rua e dentro do cercado, ele passa por baixo da terra. Sob a esteira, passa entre os pés dela.
func desenhar_tubo(vizinhos: Array[int], enterrado: bool, sob_esteira: bool, util: bool) -> void:
	var forma := [vizinhos, enterrado, sob_esteira, giro, util]
	if forma == _forma:
		return
	_forma = forma
	if _cano:
		_cano.free()
	for c in find_children("*", "CollisionShape3D", false, false):
		c.free()
	_cano = Node3D.new()
	add_child(_cano)
	_cano.rotation.y = -rotation.y
	var azul := Color("4aa3cf") if util else Color("9aa5aa")      # cinza: não liga nada
	var navy := Color("142b38")
	var eixo := Vector3(0, ALTURA_TUBO, 0)
	collision_layer = camada()
	if enterrado:      # só uma tampa no piso, para saber por onde ele passa
		Malhas.colisao(self, Vector3(0.9, 0.1, 0.9), Vector3(0, 0.05, 0))
		for i in 4:
			if vizinhos[i] > 0:
				Malhas.caixa(_cano, Vector3(0.5, 0.03, 0.3) if i < 2 else Vector3(0.3, 0.03, 0.5), DIRECOES[i] * 0.25 + Vector3(0, 0.04, 0), navy)
		return
	var lados: Array[int] = []
	for i in 4:
		if vizinhos[i] > 0:
			lados.append(i)
	var soltos: Array[int] = []
	if lados.is_empty():
		soltos.assign([2, 3] if giro % 2 == 0 else [0, 1])
	elif lados.size() == 1:
		soltos.append(lados[0] ^ 1)
	for i: int in lados + soltos:
		var d := DIRECOES[i]
		var deitado := Vector3(0, 0, 90) if i < 2 else Vector3(90, 0, 0)
		var l := 0.35 if vizinhos[i] == 3 else 0.5
		Malhas.cilindro(_cano, RAIO_TUBO, l, d * l / 2.0 + eixo, azul, deitado)
		match vizinhos[i]:
			0:
				Malhas.cilindro(_cano, 0.16, 0.08, d * 0.46 + eixo, Color("f08a24"), deitado)
			2:      # flange que encosta no bocal da máquina
				Malhas.cilindro(_cano, 0.2, 0.07, d * 0.47 + eixo, navy, deitado)
			3:      # curva e desce para a terra
				Malhas.esfera(_cano, RAIO_TUBO, d * l + eixo, azul)
				Malhas.cilindro(_cano, RAIO_TUBO, ALTURA_TUBO, d * l + eixo / 2.0, azul)
		var b := basis.inverse()
		var caixa := CollisionShape3D.new()
		var forma_caixa := BoxShape3D.new()
		forma_caixa.size = Vector3(0.5, ALTURA_TUBO + RAIO_TUBO, 0.3) if i < 2 else Vector3(0.3, ALTURA_TUBO + RAIO_TUBO, 0.5)
		caixa.shape = forma_caixa
		caixa.transform = Transform3D(b, b * (d * 0.25 + Vector3(0, forma_caixa.size.y / 2.0, 0)))
		add_child(caixa)
	Malhas.esfera(_cano, RAIO_TUBO, eixo, azul)
	if not sob_esteira:      # suporte a cada metro: base, coluna e braçadeira
		var ao_longo_x: bool = (lados + soltos)[0] < 2
		Malhas.caixa(_cano, Vector3(0.36, 0.04, 0.36), Vector3(0, 0.02, 0), navy)
		Malhas.caixa(_cano, Vector3(0.1, ALTURA_TUBO, 0.1), eixo / 2.0, navy)
		Malhas.cilindro(_cano, RAIO_TUBO + 0.025, 0.1, eixo, navy, Vector3(0, 0, 90) if ao_longo_x else Vector3(90, 0, 0))


## Plataforma de ordenha: piso e grades de metal, cocho e a linha que leva o leite da teteira até a SAÍDA.
func _montar_cercado() -> void:
	var aco := Color("aeb9be")
	var navy := Color("142b38")
	var teal := Color("0b7e86")
	Malhas.caixa(self, Vector3(3, 0.05, 3), Vector3(0, 0.025, 0), Color("7f8c92"))
	for i in 5:      # ranhuras do piso
		Malhas.caixa(self, Vector3(2.7, 0.012, 0.05), Vector3(0, 0.054, -0.55 + i * 0.42), navy)
	for g in 4:
		var lado := Node3D.new()
		lado.rotation_degrees.y = g * 90
		add_child(lado)
		Malhas.cilindro(lado, 0.07, 1.25, Vector3(-1.42, 0.625, -1.42), navy)
		Malhas.cilindro(lado, 0.08, 0.05, Vector3(-1.42, 1.27, -1.42), teal)
		for y in [0.5, 1.0]:
			Malhas.cilindro(lado, 0.04, 2.84, Vector3(0, y, -1.42), aco, Vector3(0, 0, 90))
			var d := Vector3(0, y, -1.42).rotated(Vector3.UP, g * PI / 2.0)
			Malhas.colisao(self, Vector3(3, 0.1, 0.1) if g % 2 == 0 else Vector3(0.1, 0.1, 3), d)
	Malhas.caixa(self, Vector3(1.5, 0.45, 0.5), Vector3(0, 0.27, -1.05), aco)
	Malhas.colisao(self, Vector3(1.5, 0.5, 0.5), Vector3(0, 0.25, -1.05))
	# ordenhadeira: caixa do pulsador, mangueira até o úbere e linha de leite até o bocal
	var y := ALTURA_TUBO
	Malhas.caixa(self, Vector3(0.16, 0.5, 0.4), Vector3(1.27, 0.8, 0.55), teal)
	Malhas.cilindro(self, 0.05, 1.8, Vector3(1.27, y, -0.35), Color("4aa3cf"), Vector3(90, 0, 0))
	Malhas.cilindro(self, 0.05, 0.4, Vector3(1.27, y + 0.15, 0.55), Color("4aa3cf"))
	Malhas.cilindro(self, 0.05, 1.27, Vector3(0.635, y, -1.25), Color("4aa3cf"), Vector3(0, 0, 90))
	Malhas.esfera(self, 0.05, Vector3(1.27, y, -1.25), Color("4aa3cf"))
	Malhas.cilindro(self, 0.03, 1.2, Vector3(0.68, 0.6, 0.55), navy, Vector3(0, 0, -70))
	Malhas.cilindro(self, 0.09, 0.1, Vector3(0.12, 0.4, 0.55), aco)
	var b := BoxMesh.new()
	b.size = Vector3(1.35, 0.3, 0.4)
	var st := SurfaceTool.new()
	st.append_from(b, 0, Transform3D(Basis(), Vector3(0, 0.15, 0)))
	_racao_malha = Malhas.por(self, st.commit(), Vector3(0, 0.3, -1.05), Color("9fae4a"))
