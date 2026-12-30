extends Node
## Joga sozinho, pelas mesmas regras e com o mesmo passo, para medir o tempo. Uso: rodar robo.tscn com -- ritmo=0.9 pensa=2.0
## ritmo: segundos entre apertadas. pensa: segundos perdidos em cada parada. loja: segundos em cada compra. corre=0 só anda. muda=1 muda a vaca de lugar.

var j: Prototipo
var ritmo := 0.2
var pensa := 1.5
var loja := 6.0
var corre := 1.0      # 0 para só andar
var muda := 0.0       # 1 para levar a vaca para perto da venda no começo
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
	j.quer_correr = corre > 0.0
	_espera -= dt
	if j.fim or j.tempo > 3600.0:
		print("ritmo %.2f pensa %.1f loja %.0f" % [ritmo, pensa, loja])
		print(j.relatorio())
		get_tree().quit()
		return
	if _espera > 0.0:
		return
	if muda > 0.0:
		_mudar_vaca()
		return
	var leva := "carrinho" if j.tem.has("carrinho") else "balde"
	var tem_leite: float = j.cargas[leva]
	var cheio := tem_leite >= j.cabe_em(leva)
	var onde := "vaca"
	var com := leva
	if j.na_panela > 0.0:
		onde = "fogao"
	elif j.tem.has("panela") and tem_leite >= 10.0 and (cheio or j.potes > 0 or j.potes_balcao > 0) and j.potes_balcao < 4:
		onde = "fogao"
	elif j.potes_balcao > 0 and j.potes < Prototipo.CABE_CAIXA:
		onde = "fogao"
		com = "caixa"
	elif j.potes > 0:
		onde = "venda"
		com = "caixa"
	elif cheio:
		onde = "venda"
	elif j.loja_aberta and j.proxima() and j.dinheiro >= j.proxima().preco:
		j.comprar(j.proxima().id)
		_espera = loja
		return
	if j.ferramenta != com:
		j.pegar(com)
		_espera = 0.3
		return
	if not _ir(onde):
		return
	match onde:
		"vaca":
			if j.apertar(_botao):
				_botao = 3 - _botao
				_espera = pensa if j.cheio() else ritmo
		"venda":
			j.usar()
			_espera = pensa
		"fogao":
			if j.na_panela > 0.0:
				if j.apertar(_botao):
					_botao = 3 - _botao
					_espera = ritmo
			else:
				j.usar()
				_espera = 0.4


func _mudar_vaca() -> void:
	if j.ferramenta != "corda":
		j.pegar("corda")
	elif not j.movendo:
		if _ir("vaca"):
			j.usar()
	else:
		var d := Vector3(8, 0, -30) - j.jogador.position
		j.jogador.rotation.y = atan2(-d.x, -d.z)
		j.quer_andar = Vector2(0, -1)
		if Vector2(d.x, d.z).length() < 0.6 and j.por_vaca():
			print("vaca em ", j.vaca_em().snappedf(0.1), " no minuto ", Prototipo.relogio(j.tempo))
			muda = 0.0


## Anda até o lugar, olhando para ele. Verdadeiro quando já dá para usar.
func _ir(onde: String) -> bool:
	var p: Vector3 = {"vaca": j.vaca_em(Vector3(1.4, 0, 0.6)), "venda": Prototipo.VENDA + Vector3(0, 0, 2.6), "fogao": Prototipo.FOGAO + Vector3(-0.3, 0, 1.9)}[onde]
	var olha: Vector3 = {"vaca": j.vaca_em(Prototipo.UBERE), "venda": Prototipo.VENDA + Vector3(0, 1.1, 0.6), "fogao": Prototipo.FOGAO + Vector3(-0.3, 0.9, 0)}[onde]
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
