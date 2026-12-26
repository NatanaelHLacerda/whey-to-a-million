extends Node
## Estado da partida: dinheiro, meta, tempo e compras. Não conhece nada do 3D.

signal vendeu(potes: int)
signal quebrou(numero: int)
signal venceu
signal aviso(texto: String)

var saldo: float
var faturamento: float
var tempo: float
var tempo_final: float
var jogando: bool
var compradas: Dictionary          # quantas unidades de cada tipo já foram compradas
var metros_gratis: int
var potes_vendidos: int
var _produzidos: Array[float] = [] # instantes dos últimos potes, para o potes/min


func _init() -> void:
	reiniciar()


func reiniciar() -> void:
	saldo = Dados.SALDO_INICIAL
	faturamento = 0.0
	tempo = 0.0
	tempo_final = 0.0
	jogando = false
	compradas = {}
	metros_gratis = Dados.METROS_GRATIS
	potes_vendidos = 0
	_produzidos.clear()


func passo(dt: float) -> void:
	tempo += dt
	while _produzidos.size() > 0 and _produzidos[0] < tempo - 60.0:
		_produzidos.pop_front()


func hora() -> float:
	return fmod(Dados.HORA_INICIAL + tempo / Dados.SEGUNDOS_POR_HORA, 24.0)


func preco(tipo: String) -> float:
	var base: float = Dados.RACAS[tipo].preco if Dados.RACAS.has(tipo) else Dados.PECAS[tipo].preco
	if tipo in Dados.POR_METRO:
		return base
	return roundf(base * pow(Dados.AUMENTO, compradas.get(tipo, 0)))


## Custo de construir n metros, já descontando os metros grátis do início.
func preco_metros(tipo: String, n: int) -> float:
	return maxi(0, n - metros_gratis) * preco(tipo)


## Saldo negativo pode acontecer por causa dos custos, mas bloqueia compras.
func pode_pagar(valor: float) -> bool:
	return valor <= 0.0 or saldo >= valor


func comprar(tipo: String, n := 1) -> bool:
	var metro := tipo in Dados.POR_METRO
	var valor := preco_metros(tipo, n) if metro else preco(tipo)
	if not pode_pagar(valor):
		aviso.emit("Saldo negativo: compras bloqueadas" if saldo < 0 else "Falta dinheiro: custa " + Dados.dinheiro(valor))
		return false
	saldo -= valor
	if metro:
		metros_gratis = maxi(0, metros_gratis - n)
	else:
		compradas[tipo] = compradas.get(tipo, 0) + 1
	return true


func gastar(valor: float) -> void:
	saldo -= valor


func registrar_pote() -> void:
	_produzidos.append(tempo)


func potes_por_minuto() -> int:
	return _produzidos.size()


func vender(potes: int) -> void:
	var antes := faturamento
	faturamento += potes * Dados.PRECO_POTE
	saldo += potes * Dados.PRECO_POTE - Dados.FRETE
	potes_vendidos += potes
	vendeu.emit(potes)
	for i in range(int(antes / Dados.QUEBRA_A_CADA) + 1, int(faturamento / Dados.QUEBRA_A_CADA) + 1):
		quebrou.emit(i)
	if antes < Dados.META and faturamento >= Dados.META:
		tempo_final = tempo
		venceu.emit()
