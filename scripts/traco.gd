class_name Traco
extends RefCounted
## Construção contínua de esteira e tubo: um clique marca o começo, e cada clique seguinte faz um trecho, reto ou com esquina.
## O trecho novo sai da ponta do anterior, até encaixar em algo ou o jogador parar.

var mundo: Node3D
var tipo: String
var inicio = null                     # célula de onde sai o próximo trecho. Nada = falta marcar o começo
var ponta := false                    # no começo já existe uma peça: ela não é cobrada de novo
var de_outra := false                 # a obra começou na ponta de algo que já existia
var feito: Array[Vector2i] = []       # as células desta obra
var cels: Array[Vector2i] = []        # o trecho mirado agora, com o começo
var giros: Array[int] = []
var juntas: Array[Array] = []         # só tubo: pares de células em que o trecho se liga a um cano que já existe
var no_bocal := false                 # só tubo: mirou em cima de uma máquina
var motivo := ""                      # só tubo: por que essa ligação não tem sentido
var eixo := -1                        # por onde o trecho começa: 0 pelo x, 1 pelo z
var travado := false                  # o jogador escolheu o lado da esquina com R


func _init(m: Node3D, t: String) -> void:
	mundo = m
	tipo = t


## Primeiro por um eixo, depois pelo outro.
static func caminho(a: Vector2i, b: Vector2i, por_x: bool) -> Array[Vector2i]:
	var meio := Vector2i(b.x, a.y) if por_x else Vector2i(a.x, b.y)
	var l: Array[Vector2i] = [a]
	for fim: Vector2i in [meio, b]:
		var passo := (fim - l[-1]).sign()
		while l[-1] != fim:
			l.append(l[-1] + passo)
	return l


## Cada peça aponta para a seguinte, e a última segue reto.
static func giros_de(l: Array[Vector2i], sozinha: int) -> Array[int]:
	var g: Array[int] = []
	for i in l.size() - 1:
		g.append([Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT].find(l[i + 1] - l[i]))
	g.append(g[-1] if g else sozinha)
	return g


static func frente(g: int) -> Vector2i:
	return [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT][g]


func mirar(cel: Vector2i, giro: int) -> void:
	juntas.clear()
	no_bocal = false
	motivo = ""
	if inicio == null:
		cels = [cel]
		giros = [_giro_sozinha(cel, giro)]
		return
	var d: Vector2i = cel - inicio
	if not travado:      # vira para o lado em que a mira saiu do começo, e não fica pulando de um lado para o outro
		if d == Vector2i.ZERO:
			eixo = -1
		elif d.x == 0 or d.y == 0:
			eixo = 0 if d.y == 0 else 1
		elif eixo < 0:
			eixo = 0 if absi(d.x) >= absi(d.y) else 1
	cels = caminho(inicio, cel, eixo == 0)
	giros = giros_de(cels, _giro_sozinha(cel, giro))
	_aparar()
	if tipo == "tubo":
		_emendar()
		motivo = mundo.sem_sentido(novas(), _de_onde(), juntas, no_bocal)
		for i in range(1, cels.size() - 1):
			if motivo == "" and mundo.canos.has(cels[i]) and not _cabe_em(i, cels.size()):
				motivo = "Tem um cano no caminho: para passar, ponha nele um cruzamento (loja, TRANSPORTE)"


## Ao trocar um metro só, a rápida segue o sentido da esteira que estava ali.
func _giro_sozinha(cel: Vector2i, giro: int) -> int:
	var velha: Peca = mundo.chao.get(cel)
	return velha.giro if velha and velha.tipo in Dados.ESTEIRAS else giro


func tem_esquina() -> bool:
	return cels[0].x != cels[-1].x and cels[0].y != cels[-1].y


func virar() -> void:
	travado = true
	eixo = 1 - eixo


## Mirou em cima da máquina, da esteira ou do cano onde quer chegar: o trecho para logo antes, se ali ele encaixa.
func _aparar() -> void:
	var n := cels.size()
	while n > 1 and not _cabe_em(n - 1, n):
		n -= 1
	if n == cels.size():
		return
	var fim := cels[n - 1]
	var bateu := cels[n]
	if tipo == "tubo" and mundo.canos.has(bateu):
		if bateu in feito or (ponta and n == 1 and mundo.juntos(fim, bateu)):
			return
		juntas.append([fim, bateu])
	elif ponta and n == 1:
		return
	elif not (mundo.tem_bocal(fim) if tipo == "tubo" else _entrega(fim, giros[n - 1])):
		return
	else:
		no_bocal = tipo == "tubo"
	cels = cels.slice(0, n)
	giros = giros.slice(0, n)


## Duas pontas soltas, uma de frente para a outra, continuam o mesmo cano. Canos que só passam do lado não se juntam.
func _emendar() -> void:
	var lados: Array[Array] = []      # de qual célula, para que lado
	if cels.size() == 1:
		if not ponta:
			for d: Vector2i in mundo.LADOS:
				lados.append([cels[0], d])
	else:
		if not ponta:
			lados.append([cels[0], -frente(giros[0])])
		if juntas.is_empty():
			lados.append([cels[-1], frente(giros[-1])])
	for l in lados:
		var par: Array = [l[0], l[0] + l[1]]
		if mundo.ponta_solta(par[1], -l[1]) and not par in juntas and not par[1] in feito and mundo.sem_sentido(novas(), _de_onde(), juntas + [par]) == "":
			juntas.append(par)


## A ponta de uma esteira que ainda não leva a outra peça pode continuar. De um cano, qualquer parte pode ganhar um ramo.
func _e_ponta(c: Vector2i) -> bool:
	if tipo == "tubo":
		return mundo.canos.has(c)
	var p: Peca = mundo.chao.get(c)
	return p != null and p.tipo == tipo and not mundo.chao.has(c + frente(p.giro))


## As células que o trecho vai ocupar. O começo que já existe e os cruzamentos do caminho não contam.
func novas() -> Array[Vector2i]:
	return cels.slice(int(ponta)).filter(func(c: Vector2i) -> bool: return tipo != "tubo" or not _cruza(c))


func _cruza(c: Vector2i) -> bool:
	return mundo.canos.has(c) and mundo.canos[c].tipo == "cruzamento"


## A peça número i de um trecho de n cabe no lugar dela? O cano atravessa um cruzamento reto, e não termina nele.
func _cabe_em(i: int, n: int) -> bool:
	if tipo == "tubo" and _cruza(cels[i]):
		return i > 0 and i < n - 1 and giros[i - 1] == giros[i]
	return mundo.pode_colocar(tipo, cels[i], giros[i], true)


## O nó da rede de onde o trecho sai: em um cruzamento, depende do lado.
func _de_onde() -> Vector2i:
	if not ponta or tipo != "tubo":
		return inicio
	var para: Vector2i = cels[1] if cels.size() > 1 else juntas[0][1] if juntas else inicio
	return mundo.no(inicio, mundo.LADOS.find(para - inicio)) if para != inicio else inicio


func cabe() -> bool:
	if inicio == null and _e_ponta(cels[0]):
		return true
	for i in range(int(ponta), cels.size()):
		if not _cabe_em(i, cels.size()):
			return false
	return motivo == ""


func comecar() -> bool:
	if not cabe():
		Registro.anotar("sem_espaco", {"i": tipo})
		Partida.aviso.emit("Não cabe aqui")
		return false
	inicio = cels[0]
	ponta = _e_ponta(inicio)
	de_outra = ponta
	if ponta:
		feito.append(inicio)
	return true


func construir() -> bool:
	var n := novas()
	if n.is_empty() and juntas.is_empty():
		return false
	if not cabe():
		Registro.anotar("sem_espaco", {"i": tipo})
		Partida.aviso.emit(motivo if motivo != "" else "Não cabe aqui")
		return false
	if not Partida.comprar(tipo, n.size()):
		return false
	if tipo == "tubo":
		mundo.por_canos(cels, giros, n, juntas)
	else:
		if ponta:
			mundo.chao[inicio].posicionar(inicio, giros[0])      # a ponta vira para o lado do trecho novo
		mundo.por_esteiras(tipo, n, giros.slice(int(ponta)))
	feito.append_array(n)
	inicio = cels[-1]
	ponta = true
	travado = false
	eixo = -1
	if tipo == "tubo" and mundo.por_que_nao(inicio) != "":
		Partida.aviso.emit(mundo.por_que_nao(inicio))
	return true


## O fim do que foi construído encaixou em algo que já existia?
func chegou() -> bool:
	if tipo != "tubo":
		return _entrega(cels[-1], giros[-1])
	var n: int = mundo.encaixes_do_cano(cels[-1], feito)
	return n >= (2 if feito.size() == 1 and not de_outra else 1)      # um metro só ainda está no começo: precisa ligar dos dois lados


## A esteira nesta célula leva a outra esteira ou ao caminhão?
func _entrega(c: Vector2i, g: int) -> bool:
	var f := c + frente(g)
	var q: Peca = mundo.chao.get(f)
	if q and q.tipo in Dados.ESTEIRAS:
		return not f in feito and not f in cels.slice(0, cels.find(c) + 1) and q.giro != (g + 2) % 4
	var p := Vector2(c) + Vector2(0.5, 0.5) + Vector2(frente(g)) * 0.8
	return mundo.caminhoes.any(func(k: Caminhao) -> bool: return k.alcanca(Vector3(p.x, 0, p.y)))
