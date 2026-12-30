extends Node
## Joga sozinho, pelas mesmas regras e com o mesmo passo, para medir o tempo. Uso: rodar robo.tscn com -- ritmo=0.9 pensa=2.0
## ritmo: segundos entre apertadas. pensa: segundos perdidos em cada parada. loja: segundos em cada compra.

var j: Prototipo
var ritmo := 0.75
var pensa := 1.5
var loja := 6.0
var foto := ""
var _espera := 0.0
var _botao := 1
var _fotos := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			set(a.get_slice("=", 0), a.get_slice("=", 1) if a.begins_with("foto") else a.get_slice("=", 1).to_float())
	j = Prototipo.new()
	j.robo = true
	add_child(j)


func _physics_process(dt: float) -> void:
	j.quer_andar = Vector2.ZERO
	j.quer_segurar = false
	_espera -= dt
	if j.fim or j.tempo > 3600.0:
		print("ritmo %.2f pensa %.1f loja %.0f" % [ritmo, pensa, loja])
		print(j.relatorio())
		get_tree().quit()
		return
	if _espera > 0.0:
		return
	var cheio := j.leite >= j.cabe()
	var onde := "vaca"
	if j.na_panela > 0.0 or (j.tem.has("panela") and j.leite >= 10.0 and (cheio or j.potes > 0)):
		onde = "fogao"
	elif cheio or j.potes > 0:
		onde = "venda"
	elif j.loja_aberta and j.proxima() and j.dinheiro >= j.proxima().preco:
		j.comprar(j.proxima().id)
		_espera = loja
		return
	if not _ir(onde):
		return
	match onde:
		"vaca":
			if j.apertar(_botao):
				_botao = 3 - _botao
				_espera = ritmo if not (j.leite >= j.cabe()) else pensa
		"venda":
			j.usar()
			_espera = pensa
		"fogao":
			if j.na_panela > 0.0:
				j.quer_segurar = true
			else:
				j.usar()
				_espera = 0.4


## Anda até o lugar, olhando para ele. Verdadeiro quando já dá para usar.
func _ir(onde: String) -> bool:
	var p: Vector3 = {"vaca": Prototipo.VACA + Vector3(1.4, 0, 0.6), "venda": Prototipo.VENDA + Vector3(0, 0, 2.6), "fogao": Prototipo.FOGAO + Vector3(-0.3, 0, 1.9)}[onde]
	var olha: Vector3 = {"vaca": Prototipo.UBERE, "venda": Prototipo.VENDA + Vector3(0, 1.1, 0.6), "fogao": Prototipo.FOGAO + Vector3(-0.3, 0.9, 0)}[onde]
	var d := p - j.jogador.position
	d.y = 0.0
	if d.length() > 0.5:
		j.jogador.rotation.y = atan2(-d.x, -d.z)
		j.camera.rotation.x = 0.0
		j.quer_andar = Vector2(0, -1)
		return false
	var v := olha - j.camera.global_position
	j.jogador.rotation.y = atan2(-v.x, -v.z)
	j.camera.rotation.x = atan2(v.y, Vector2(v.x, v.z).length())
	return j.alvo == onde
