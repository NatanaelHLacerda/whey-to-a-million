extends Node
## A hora da fazenda, para quem desenha o lugar: o céu, as luzes, a pracinha e os enfeites. O dinheiro e as compras ficam em prototipo/.

var jogando := false
var tempo := 0.0                 # segundos desde que o jogo abriu: move o que voa por cima da fazenda
var hora_do_teste := -1.0        # a fazenda tem o dia dela. Menor que zero: vale o do servidor


func _process(dt: float) -> void:
	tempo += dt


func hora() -> float:
	return hora_do_teste if hora_do_teste >= 0.0 else fmod(Rede.agora() / Dados.SEGUNDOS_POR_HORA, 24.0)
