class_name Registro
extends RefCounted
## O que o jogador faz, para o dono do jogo estudar depois. Só de quem aceitou, e nunca com o nome.
## Todas as ações passam por anotar(). Daqui sai só o código da ação e os números: a frase em português quem monta
## é o servidor (ACOES em servidor/funcao.py). testes/passos.json tem um exemplo de cada uma, usado pelos testes dos dois lados.

const NO_LOTE := 200
const FILA_MAX := 3000          # sem internet, guarda estas e esquece as mais antigas
const JUNTA := 5                # a mesma ação, entre as últimas 5 e em menos de 1 minuto, soma na linha que já existe
const JUNTA_MS := 60_000

static var fila: Array = []
static var lote := {}           # saiu e ainda não teve resposta. Vai de novo igual, para o servidor não contar duas vezes
static var entrou_em := 0       # 0: fora do jogo
static var partida := ""        # a última que começou ou continuou aqui
static var _sujo := false


## campos: i e p são itens, n quantos, v dinheiro ou tempo, k qual delas.
static func anotar(acao: String, campos := {}) -> void:
	if not Rede.passos or not Rede.ligada() or Partida.pondo_em_dia:
		return
	var e := {"a": acao, "q": int(Rede.agora() * 1000.0), "n": 1}
	e.merge(campos, true)
	if e.has("v"):
		e.v = roundi(e.v)
	if Partida.jogando and not Partida.visitando and Partida.numero != "":
		e.j = Partida.numero.left(8)
	_sujo = true
	for i in range(fila.size() - 1, maxi(-1, fila.size() - 1 - JUNTA), -1):
		var f: Dictionary = fila[i]
		if e.q - f.q < JUNTA_MS and ["a", "i", "p", "k", "j"].all(func(c: String) -> bool: return e.get(c) == f.get(c)):
			f.n += e.n
			if e.has("v"):
				f.v += e.v
			return
	fila.append(e)
	while fila.size() > FILA_MAX:
		fila.pop_front()


## A cada passo do jogo, fora do menu: o que não é um clique.
static func olhar() -> void:
	if not Rede.passos:
		return
	if entrou_em == 0:
		entrou_em = Time.get_ticks_msec()
		anotar("entrou")
	if not Partida.visitando and partida != Partida.numero:
		partida = Partida.numero
		if Partida.tempo < 5.0:
			anotar("comecou")


static func sair() -> void:
	if entrou_em > 0:
		anotar("saiu", {"v": Time.get_ticks_msec() - entrou_em})
		entrou_em = 0
	guardar()


## O próximo pedido, ou nada. O que já saiu e não teve resposta vem primeiro.
static func proximo() -> Dictionary:
	if lote.is_empty() and not fila.is_empty():
		lote = {"lote": Crypto.new().generate_random_bytes(8).hex_encode(), "versao": Rede.versao(), "passos": fila.slice(0, NO_LOTE)}
		fila = fila.slice(NO_LOTE)
		_sujo = true
	return lote


static func chegou() -> void:
	lote = {}
	_sujo = true


# ------------------------------------------------------------------ no computador

static func _arquivo() -> String:
	return Rede.arquivo + ".passos"


## Se a gravação falhar, perde-se o registro e nada mais.
static func guardar() -> void:
	if not _sujo:
		return
	_sujo = false
	if fila.is_empty() and lote.is_empty():
		DirAccess.remove_absolute(_arquivo())
		return
	var f := FileAccess.open(_arquivo(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"fila": fila, "lote": lote}))


## Outro jogador neste computador: as ações de cada um ficam no arquivo dele.
static func abrir() -> void:
	fila = []
	lote = {}
	entrou_em = 0
	partida = ""
	_sujo = false
	var j := JSON.new()
	if FileAccess.file_exists(_arquivo()) and j.parse(FileAccess.get_file_as_string(_arquivo())) == OK and j.data is Dictionary:
		if j.data.get("fila") is Array:
			fila = j.data.fila.filter(func(e: Variant) -> bool: return e is Dictionary and e.has("a") and e.has("q") and e.has("n"))
		if j.data.get("lote") is Dictionary and j.data.lote.has("lote"):
			lote = j.data.lote


static func esquecer() -> void:
	fila = []
	lote = {}
	entrou_em = 0
	partida = ""
	_sujo = true
	guardar()
