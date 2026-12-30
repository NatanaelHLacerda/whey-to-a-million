class_name Ausente
extends Node
## A fazenda andando sem ninguém olhando: com o jogo fechado, com o dono em visita, ou a fazenda vizinha com o dono fora.
## As máquinas fazem as contas de sempre, em passos maiores. Os potes não rolam na esteira: cada um vai direto para onde
## ela o levaria (o caminhão, o chão no fim da linha ou a queda na curva), respeitando o que cabe na esteira e a fila
## de quando o caminhão está na estrada. No fim, o que ficou no caminho volta a ser pote de verdade.

enum { PILHA, PRESO, CHAO, CAMINHAO }

const POR_METRO := 2         # potes parados que cabem em cada metro de esteira
const CONFERE_A_CADA := 10   # passos entre uma conferência e outra de que ainda há algo andando

var mundo: Node3D
var ativo := false           # pondo em dia aos poucos, com o jogo parado e o aviso na tela
var fatia_ms := 10           # aos poucos: quanto de cada quadro vai para as contas
var total := 0.0
var feito := 0.0
var _dt := 1.0
var _rotas := {}             # embaladora -> {tipo, doca, pontos, curvas, fim}
var _filas := {}             # última esteira da linha -> potes esperando nela
var _cabem := {}             # última esteira da linha -> quantos cabem esperando
var _caminho := {}           # última esteira da linha -> as células até ela, da ponta para trás
var _vaza := {}              # célula -> potes por segundo que passam por ela
var _credito := {}           # célula -> potes que ainda passam por ela agora
var _locais := {}            # célula -> [chão livre em volta, quantos já caíram ali]
var _n := 0
var _marca := NAN
var _antes := {}
var _carga := {}             # caminhão -> [potes, fora] como estão desenhados
var _feitos := 0             # potes que saíram das embaladoras


func _init(m: Node3D) -> void:
	mundo = m
	process_mode = Node.PROCESS_MODE_ALWAYS


# ------------------------------------------------------------------ quem chama

## Põe a fazenda em dia com o relógio. Pouco atraso sai na hora. Muito, aos poucos: o jogo fica parado e a tela mostra o andamento.
func por_em_dia() -> void:
	var seg := Partida.atraso()
	if seg <= Dados.EM_DIA_CURTO_S:
		andar(seg)
		return
	_comecar(seg)
	ativo = true
	get_tree().paused = true
	mundo.hud.em_dia(0.0)


## De uma vez só: 'seg' segundos de fazenda.
func andar(seg: float) -> void:
	_comecar(seg)
	while feito < total:
		_um_passo()
	_terminar()


func _process(_d: float) -> void:
	if not ativo:
		return
	if Partida.jogando:
		get_tree().paused = true      # se alguma tela soltou o jogo no meio, os potes rolariam sem ninguém cuidar
	var ate := Time.get_ticks_msec() + fatia_ms
	while feito < total:
		_um_passo()
		if Time.get_ticks_msec() >= ate:
			break
	mundo.hud.em_dia(feito / total)
	if feito >= total:
		ativo = false
		_terminar()
		mundo.hud.em_dia(-1.0)
		if Partida.jogando:
			get_tree().paused = false


## Antes de salvar no meio do caminho: nada pode ficar só na conta.
func arrumar() -> void:
	for e: Peca in _filas:
		_por_fila(e)
	for c: Caminhao in mundo.caminhoes:
		if _carga.get(c) != [c.potes, c.fora]:      # só o que mudou: refazer a carga à toa faria a imagem piscar
			c.refazer()
			_carga[c] = [c.potes, c.fora]


# ------------------------------------------------------------------ o preparo

func _comecar(seg: float) -> void:
	total = maxf(0.0, seg)
	feito = 0.0
	_dt = 1.0 if total <= 120.0 else 2.0
	_n = 0
	_feitos = 0
	_marca = NAN
	_antes = {"fat": Partida.faturamento, "potes": Partida.potes_vendidos, "quebradas": mundo.quebradas().size(), "secos": _secos()}
	_rotas.clear()
	_filas.clear()
	_cabem.clear()
	_caminho.clear()
	_vaza.clear()
	_credito.clear()
	_locais.clear()
	_carga.clear()
	for c: Caminhao in mundo.caminhoes:
		_carga[c] = [c.potes, c.fora]
	mundo.no_chao = 0
	for o: Produto in mundo.produtos:
		var e: Peca = mundo.chao.get(Vector2i(floori(o.position.x), floori(o.position.z)))
		if not o.segurado and (o.caindo or o.position.y < 0.65 or o.position.y > 1.1 or not e or not e.tipo in Dados.ESTEIRAS):
			mundo.no_chao += 1
	var passam := {}             # célula -> quantas linhas passam por ela
	for e: Peca in mundo.pecas:
		if e.tipo == "embaladora":
			var r := _tracar(e)
			_rotas[e] = r
			for c: Vector2i in r.get("celulas", []):
				passam[c] = passam.get(c, 0) + 1
	for e: Peca in _rotas:
		var r: Dictionary = _rotas[e]
		var cs: Array = r.get("celulas", [])
		r.pontos = []
		for i in cs.size():
			_vaza[cs[i]] = Dados.ESTEIRAS[mundo.chao[cs[i]].tipo] / Dados.VAO_POTE
			_credito[cs[i]] = 1.0
			var ultima: bool = r.tipo == CAMINHAO and i == cs.size() - 1
			if not ultima and (i == 0 or passam[cs[i]] > passam[cs[i - 1]] or _vaza[cs[i]] < _vaza[cs[i - 1]]):
				r.pontos.append(cs[i])      # só onde a esteira pode apertar: a entrada, os encontros e a troca por uma mais lenta
		if r.tipo == CAMINHAO:
			var l: Array = _caminho.get_or_add(r.doca, [])
			for i in range(cs.size() - 1, -1, -1):
				if cs[i] not in l:
					l.append(cs[i])
			_filas[r.doca] = 0
			_cabem[r.doca] = l.size() * POR_METRO
	Partida.pondo_em_dia = true


## Para onde vai o pote que sai desta embaladora.
func _tracar(e: Peca) -> Dictionary:
	var s := e.saida()
	var c := Vector2i(floori(s.x), floori(s.z))
	var q: Peca = mundo.chao.get(c)
	if not q or not q.tipo in Dados.ESTEIRAS:
		return {"tipo": PILHA}
	var celulas: Array[Vector2i] = []
	var curvas := []             # [célula da curva, de onde o pote vinha]
	var vinha := -1
	while true:
		if c in celulas:
			return {"tipo": PRESO}      # a esteira dá a volta em si mesma
		celulas.append(c)
		if vinha >= 0 and (vinha + q.giro) % 2 == 1:
			curvas.append([c, vinha])
		vinha = q.giro
		var f := q.frente()
		var n := c + Vector2i(roundi(f.x), roundi(f.z))
		var prox: Peca = mundo.chao.get(n)
		if prox and prox.tipo in Dados.ESTEIRAS:
			if (prox.giro + 2) % 4 == q.giro:
				return {"tipo": PRESO}      # uma de frente para a outra
			q = prox
			c = n
			continue
		if mundo.docas.has(q):
			return {"tipo": CAMINHAO, "doca": q, "celulas": celulas, "curvas": curvas}
		return {"tipo": CHAO, "fim": n, "celulas": celulas, "curvas": curvas}
	return {}


# ------------------------------------------------------------------ o passo

func _um_passo() -> void:
	var dt := minf(_dt, total - feito)
	if dt <= 0.0:
		feito = total
		return
	feito += dt
	Partida.passo(dt)
	for c: Vector2i in _credito:
		_credito[c] = minf(_credito[c] + _vaza[c] * dt, maxf(1.0, _vaza[c] * dt))
	for c: Caminhao in mundo.caminhoes:
		if c.fora:
			c.relogio += dt
			c.fora = c.relogio < Dados.VOLTA_CAMINHAO
	for e: Peca in _filas:
		_escoar(e)
	for v: Vaca in mundo.vacas:
		v.produzir(dt)
		v.postos = 0
	for p: Peca in mundo._com_passo:
		if p.tipo == "posto" and p.falta == "" and not p.parada():
			for v in p.vacas_ligadas():
				v.postos += 1
	for p: Peca in mundo._com_passo:
		if mundo.visitando and not p.has_meta("racao_do_dono"):
			p.racao = 0.0 if p.has_meta("cocho_vazio") else Dados.COCHO_S
		p.trabalhar(dt, false)
		if p.tipo == "embaladora" and not p.parada() and p.falta == "":
			_embalar(p, dt)
	_n += 1
	if _n % CONFERE_A_CADA == 0:
		var m := _retrato()
		if m == _marca:      # nada mudou em vários passos: a fazenda parou, e o resto do tempo passa sem mais contas
			Partida.passo(total - feito)
			feito = total
		_marca = m


## A embaladora do passo grande: o que sobra de um pote já conta para o seguinte.
func _embalar(e: Peca, dt: float) -> void:
	for m in e.fontes:
		if m.estoque > 0.0:
			m._repartir_whey()
	var resta := dt
	while resta > 0.0:
		if e.ciclo <= 0.0:
			if e.estoque < 0.9999:
				return
			e.estoque -= 1.0
			e.ciclo = 60.0 / Partida.ppm(e.tipo)
		var t := minf(resta, e.ciclo)
		e.ciclo -= t
		resta -= t
		if e.ciclo <= 0.0:
			e._ativo = 1.0
			if not mundo.soltar_produto(e):
				e.ciclo = 0.0001      # sem espaço: tenta de novo no próximo passo
				return


## Chamado pelo mundo no lugar de pôr o pote na esteira. Falso = sem espaço.
func soltar(e: Peca) -> bool:
	var deu := _soltar(e)
	_feitos += int(deu)
	return deu


func _soltar(e: Peca) -> bool:
	var r: Dictionary = _rotas.get(e, {"tipo": PRESO})
	if r.tipo == PILHA or r.tipo == PRESO:
		return mundo.por_na_saida(e)
	for c: Vector2i in r.pontos:
		if _credito[c] < 1.0:
			return false
	var cai := Vector2i.MAX
	var contou := Partida.curvas
	if not Partida.tem("firme"):
		for k: Array in r.curvas:
			contou += 1
			if contou >= Dados.QUEDA_A_CADA and not _livres(_ao_lado(k)).is_empty():
				cai = _ao_lado(k)
				contou = 0
				break
	if cai == Vector2i.MAX and r.tipo == CAMINHAO:
		var c: Caminhao = mundo.docas[r.doca]
		var espera: bool = c.fora or _filas[r.doca] > 0 or _credito[r.doca.celula] < 1.0
		if espera and (_filas[r.doca] >= _cabem[r.doca] or mundo.produtos.size() + _na_fila() >= Dados.LIMITE_TOTAL):
			return false
		if espera:
			_filas[r.doca] += 1
		else:
			_credito[r.doca.celula] -= 1.0
			_carregar(c)
	elif not _cair(cai if cai != Vector2i.MAX else r.fim, cai != Vector2i.MAX):
		return false
	Partida.curvas = contou
	for c: Vector2i in r.pontos:
		_credito[c] -= 1.0
	Partida.registrar_pote()
	return true


func _na_fila() -> int:
	var n := 0
	for e: Peca in _filas:
		n += _filas[e]
	return n


## Os potes que esperavam na ponta sobem no caminhão, no ritmo em que a esteira os leva.
func _escoar(e: Peca) -> void:
	var c: Caminhao = mundo.docas.get(e)
	if not c or c.fora or _filas[e] <= 0:
		return
	var n := mini(mini(_filas[e], floori(_credito[e.celula])), Dados.POTES_CAMINHAO - c.potes)
	_filas[e] -= n
	_credito[e.celula] -= n
	for i in n:
		_carregar(c)


func _carregar(c: Caminhao) -> void:
	c.potes += 1
	if c.potes >= Dados.POTES_CAMINHAO:
		Partida.vender(c.potes)
		c.potes = 0
		c.fora = true
		c.relogio = 0.0


## O chão ao lado da curva para onde o pote escorrega: em frente ao rumo de onde ele vinha.
func _ao_lado(k: Array) -> Vector2i:
	var d := Vector3(0, 0, -1).rotated(Vector3.UP, -k[1] * PI / 2.0)
	return k[0] + Vector2i(roundi(d.x), roundi(d.z))


## Chão livre perto de uma célula, do mais próximo para o mais distante.
func _livres(perto: Vector2i) -> Array:
	if not _locais.has(perto):
		var l := []
		for d: Vector2i in [Vector2i.ZERO] + mundo._por_perto():
			var c := perto + d
			if mundo._chao_livre(c) and not mundo.canos.has(c) and not mundo.VIA.has_point(c):
				l.append(c)
				if l.size() >= 16:
					break
		_locais[perto] = [l, 0]
	return _locais[perto][0]


## O pote que caiu vira pote de verdade no chão: 16 por metro, em pé, sem um encostar no outro.
func _cair(perto: Vector2i, escorregou: bool) -> bool:
	var l := _livres(perto)
	if l.is_empty():
		return false
	for tentativa in 40:
		var k: int = _locais[perto][1]
		_locais[perto][1] += 1
		var c: Vector2i = l[(k / 16) % l.size()]
		var pos := Vector3(c.x + 0.155 + (k % 4) * 0.23, 0.22 + (k / (16 * l.size())) * 0.43, c.y + 0.155 + (k / 4 % 4) * 0.23)
		if mundo._livre(pos, 0.2):
			var o: Produto = mundo.criar_produto(pos)
			o.caindo = escorregou
			mundo.no_chao += 1
			return true
	return false


## Os potes que esperavam na ponta viram potes de verdade na esteira, da ponta para trás.
func _por_fila(e: Peca) -> void:
	var c: Caminhao = mundo.docas.get(e)
	for cel: Vector2i in _caminho.get(e, []):
		var q: Peca = mundo.chao.get(cel)
		if not q or not q.tipo in Dados.ESTEIRAS:
			continue
		for j in POR_METRO:
			if _filas[e] <= 0:
				return
			var pos := q.position + q.frente() * (0.25 - j * 0.5) + Vector3(0, 0.83, 0)
			if mundo._livre(pos, 0.3):
				var o: Produto = mundo.criar_produto(pos)
				o.rotation.y = q.rotation.y
				o.giro_esteira = q.giro
				o.linear_velocity = q.constant_linear_velocity
				_filas[e] -= 1
	while _filas[e] > 0 and c and not c.fora and c.potes < Dados.POTES_CAMINHAO - 1:      # não coube na esteira: sobe direto
		c.potes += 1
		_filas[e] -= 1
	_filas[e] = 0


## Um número que muda sempre que algo anda na fazenda.
func _retrato() -> float:
	var s: float = Partida.saldo + Partida.faturamento * 3.0 + Partida.curvas + mundo.no_chao * 7.0 + mundo.produtos.size() * 11.0
	for v: Vaca in mundo.vacas:
		s += v.leite
	for p: Peca in mundo._com_passo:
		s += p.estoque * 1.7 + p.ciclo * 2.3 + p.lote * 3.1 + (p.racao if p.tipo == "cercado" and not p.vacas.is_empty() else 0.0)
	for c: Caminhao in mundo.caminhoes:
		s += c.potes * 13.0 + (c.relogio if c.fora else 0.0)
	return s + _na_fila() * 17.0


func _secos() -> int:
	return mundo.pecas.filter(func(p: Peca) -> bool: return p.tipo == "cercado" and not p.vacas.is_empty() and p.falta == "" and p.racao <= 0.0).size()


# ------------------------------------------------------------------ o fim

func _terminar() -> void:
	arrumar()
	_filas.clear()
	Partida.pondo_em_dia = false
	if mundo.visitando:
		return
	mundo._pedir_salvar()
	if total >= Dados.EM_DIA_AVISO_S and mundo.hud:
		mundo.hud.avisar(resumo(), 9.0)


const PARADA := {"ração": "as vacas estão sem ração", "encaixe": "falta ligar as máquinas", "vacas": "não há vaca dando leite", "chão cheio": "há potes demais no chão", "esteiras cheias": "as esteiras estão cheias"}

## Para quem chega de visita com o dono fora: há quanto tempo ele saiu e como a fazenda dele está agora.
func resumo_visita(nome: String, seg: float) -> String:
	var t := "%s saiu há %s. " % [nome, _quanto(seg)]
	var motivo: String = PARADA.get(mundo.gargalo(), "há máquina quebrada" if not mundo.quebradas().is_empty() else "")
	if motivo != "":
		return t + "A fazenda trabalhou sozinha até parar: " + motivo
	if _feitos > 0 and seg <= Dados.EM_DIA_VISITA_S:
		return t + "A fazenda seguiu trabalhando sozinha e fez %s" % ("1 pote" if _feitos == 1 else Dados.milhar(_feitos) + " potes")
	return t + "A fazenda segue trabalhando sozinha"


## O que aconteceu enquanto o jogador não estava.
func resumo() -> String:
	var t := "Você ficou %s fora. " % _quanto(total)
	var potes: int = Partida.potes_vendidos - _antes.potes
	if potes > 0:
		t += "A fazenda vendeu %s potes: + %s" % [Dados.milhar(potes), Dados.dinheiro(Partida.faturamento - _antes.fat)]
	elif _feitos > 0:
		t += "A fazenda fez %s, que %s o caminhão encher" % ["1 pote" if _feitos == 1 else Dados.milhar(_feitos) + " potes", "espera" if _feitos == 1 else "esperam"] if not mundo.docas.is_empty() else "A fazenda fez %s. %s na saída da embaladora" % ["1 pote" if _feitos == 1 else Dados.milhar(_feitos) + " potes", "Ele está" if _feitos == 1 else "Eles estão"]
	else:
		var motivo: String = PARADA.get(mundo.gargalo(), "há máquina quebrada" if not mundo.quebradas().is_empty() else "")
		t += "A fazenda ficou parada" + (": " + motivo if motivo != "" else "")
	var q: int = mundo.quebradas().size() - _antes.quebradas
	if q > 0:
		t += "   •   %s" % ("1 máquina quebrou" if q == 1 else "%d máquinas quebraram" % q)
	if _secos() > _antes.secos:
		t += "   •   a ração acabou"
	return t


static func _quanto(seg: float) -> String:
	var m := roundi(seg / 60.0)
	if m < 1:
		return "%d s" % roundi(seg)
	if m < 60:
		return "%d min" % m
	if m < 2880:
		return "%d h %02d min" % [m / 60, m % 60]
	return "%d dias" % roundi(m / 1440.0)
