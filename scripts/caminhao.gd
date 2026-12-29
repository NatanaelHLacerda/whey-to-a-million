class_name Caminhao
extends AnimatableBody3D
## Empilha os potes que chegam pela esteira ou pela mão, sai para vender com 100 e volta em 30 segundos.
## O primeiro fica na rua; os extras, cada um na sua vaga encostada nela.

const VAGA := Vector3(1, 0, -9)
const FORA := Vector3(120, 0, -9)
const VIAGEM := 5.0          # segundos visíveis na ida e na volta

var potes := 0
var fora := false
var relogio := 0.0
var mundo: Node3D
var vaga: Peca = null       # só nos extras
var _rota: Curve3D = null    # só nos extras: da vaga até a rua e dela para fora

var _bau: Area3D
var _carga: Node3D
var _placa: Label3D


func _init() -> void:
	position = VAGA
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	var teal := Color("0b7e86")
	Malhas.caixa(self, Vector3(5.6, 0.2, 2.6), Vector3(-1.1, 0.75, 0), Color("dfe6e8"))
	for z in [-1.28, 1.28]:
		Malhas.caixa(self, Vector3(5.6, 0.45, 0.08), Vector3(-1.1, 1.05, z), Color.WHITE)
		Malhas.texto(self, "WHEY TO A MILLION", Vector3(-1.1, 1.05, z * 1.04), 64, teal, Vector3(0, 0 if z > 0 else 180, 0))
	for x in [-3.88, 1.68]:
		Malhas.caixa(self, Vector3(0.08, 0.45 if x < 0 else 1.6, 2.6), Vector3(x, 1.05 if x < 0 else 1.6, 0), Color.WHITE)
	Malhas.caixa(self, Vector3(1.9, 1.9, 2.4), Vector3(2.8, 1.5, 0), teal)
	Malhas.caixa(self, Vector3(0.06, 0.8, 2.1), Vector3(3.76, 1.95, 0), Color("cfe6ee"))
	for z in [-1.21, 1.21]:
		Malhas.caixa(self, Vector3(1.0, 0.7, 0.05), Vector3(2.95, 1.95, z), Color("cfe6ee"))
	for x in [-3.0, -1.8, 2.7]:
		for z in [-1.1, 1.1]:
			Malhas.cilindro(self, 0.45, 0.35, Vector3(x, 0.45, z), Color("26343b"), Vector3(90, 0, 0))
			Malhas.cilindro(self, 0.18, 0.37, Vector3(x, 0.45, z), Color("c3ccd0"), Vector3(90, 0, 0))
	Malhas.colisao(self, Vector3(5.6, 0.85, 2.6), Vector3(-1.1, 0.42, 0))
	Malhas.colisao(self, Vector3(2.0, 2.45, 2.6), Vector3(2.75, 1.22, 0))
	_bau = Area3D.new()
	_bau.collision_layer = 0
	_bau.collision_mask = 4
	Malhas.colisao(_bau, Vector3(6.2, 2.2, 3.6), Vector3(-1.2, 1.7, 0))
	add_child(_bau)
	_carga = Node3D.new()
	add_child(_carga)
	_placa = Malhas.texto(self, "", Vector3(-1.1, 2.9, 0), 72)
	_placa.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_placa.outline_size = 18
	_placa.outline_modulate = Color("142b38")


## Estaciona o caminhão extra na vaga, de frente para a rua.
func estacionar(p: Peca) -> void:
	vaga = p
	var f := p.frente()
	position = p.position
	rotation = Vector3(0, atan2(-f.z, f.x), 0)
	_rota = Curve3D.new()
	_rota.add_point(p.position, Vector3.ZERO, f * 6.0)
	_rota.add_point(Vector3(p.position.x + 7.0, 0, VAGA.z), Vector3(-5, 0, 0), Vector3(5, 0, 0))
	_rota.add_point(FORA)


## Lugar no caminho: 0 é a vaga, 1 é fora da fazenda. Na volta, o caminhão vem de ré.
func _andar(k: float) -> void:
	if not _rota:
		position = VAGA.lerp(FORA, k)
		return
	var d := k * _rota.get_baked_length()
	position = _rota.sample_baked(d)
	var rumo := _rota.sample_baked(d + 0.3) - _rota.sample_baked(maxf(0.0, d - 0.3))
	if rumo.length() > 0.01:
		rotation.y = atan2(-rumo.z, rumo.x)


func cheio() -> bool:
	return potes >= Dados.POTES_CAMINHAO


func descricao() -> String:
	if potes == 0:
		return "Caminhão vazio: traga os potes pela esteira ou à mão"
	return "Caminhão com %d de %d potes: [E] despachar (frete %s)" % [potes, Dados.POTES_CAMINHAO, Dados.dinheiro(Dados.FRETE)]


func passo(dt: float) -> void:
	if fora:
		relogio += dt
		var volta := Dados.VOLTA_CAMINHAO - VIAGEM
		if relogio < VIAGEM:
			_andar(ease(relogio / VIAGEM, 1.8))
		elif relogio < volta:
			_andar(1.0)
		elif relogio < Dados.VOLTA_CAMINHAO:
			_andar(1.0 - ease((relogio - volta) / VIAGEM, 0.55))
		else:
			if vaga:
				estacionar(vaga)
			else:
				position = VAGA
			fora = false
			collision_layer = 1
	else:
		for c in _bau.get_overlapping_bodies():
			if c is Produto and aceita(c):
				_carregar(c)
				if cheio():
					despachar()
					break
	_placa.text = "volta em %d s" % ceili(Dados.VOLTA_CAMINHAO - relogio) if fora else ("%d de %d potes" % [potes, Dados.POTES_CAMINHAO] if potes > 0 else "")


func aceita(p: Produto) -> bool:
	return not fora and not p.segurado and not p.is_queued_for_deletion() and potes < Dados.POTES_CAMINHAO


func _carregar(p: Produto) -> void:
	_empilhar()
	mundo.produtos.erase(p)
	p.queue_free()


## Duas camadas de 50: 10 no comprimento, 5 na largura.
func _empilhar() -> void:
	var lugar := Vector3(-3.6 + (potes % 10) * 0.52, 1.06 + (potes / 50) * 0.42, -0.9 + (potes / 10 % 5) * 0.45)
	Malhas.cilindro(_carga, 0.17, 0.34, lugar + Vector3(0, -0.04, 0), Color("f7f7f4"))
	Malhas.cilindro(_carga, 0.173, 0.16, lugar + Vector3(0, -0.05, 0), Color("0b7e86"))
	Malhas.cilindro(_carga, 0.175, 0.08, lugar + Vector3(0, 0.17, 0), Color("142b38"))
	potes += 1


## Refaz a carga de uma partida salva.
func recarregar(n: int) -> void:
	for i in n:
		_empilhar()


## Uma esteira que termina neste ponto entrega aqui? Vale para o lugar dele parado, mesmo na estrada.
func alcanca(ponto: Vector3) -> bool:
	var casa := Transform3D(Basis.IDENTITY, VAGA)
	if vaga:
		var f := vaga.frente()
		casa = Transform3D(Basis(Vector3.UP, atan2(-f.z, f.x)), vaga.position)
	var d := casa.affine_inverse() * ponto
	return absf(d.x + 1.2) < 3.1 and absf(d.z) < 1.8


## O que entra no saldo se ele sair agora.
func rende() -> float:
	return potes * Dados.PRECO_POTE - Dados.FRETE if potes > 0 else 0.0


func despachar() -> bool:
	if fora or potes == 0:
		return false
	Partida.vender(potes)
	potes = 0
	for c in _carga.get_children():
		c.queue_free()
	fora = true
	relogio = 0.0
	collision_layer = 0      # não empurra ninguém no caminho
	return true
