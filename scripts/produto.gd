class_name Produto
extends RigidBody3D
## Pote ou caixa de whey, com física.

const BATE := 1 | 4 | 16

var potes := 1
var segurado := false
var da_mao := false      # último a mover foi o jogador; esteira apaga isto


var giro_esteira := -1   # sentido da última esteira, para saber quando fez uma curva
var queda := Vector3.ZERO   # para onde vai cair, se escorregar na curva
var pulo := Vector3.INF     # cercado de peças na curva: cai pulando até este ponto de chão livre
var passou: Array[int] = []   # encaixotadoras por onde já passou sem entrar
var caindo := false      # escorregou: nem esteira nem máquina o pegam até o jogador recolher


static func criar(eh_caixa: bool) -> Produto:
	var p := Produto.new()
	p.collision_layer = 4
	p.collision_mask = BATE
	p.can_sleep = true
	var c := CollisionShape3D.new()
	if eh_caixa:
		p.potes = Dados.POTES_CAIXA
		p.mass = 8.0
		var b := BoxShape3D.new()
		b.size = Vector3(0.7, 0.5, 0.6)
		c.shape = b
		Malhas.caixa(p, b.size, Vector3.ZERO, Color("c99a63"))
		Malhas.caixa(p, Vector3(0.12, 0.51, 0.61), Vector3.ZERO, Color("0b7e86"))
	else:
		p.mass = 1.0
		var s := CylinderShape3D.new()
		s.radius = 0.17
		s.height = 0.42
		c.shape = s
		Malhas.cilindro(p, 0.17, 0.34, Vector3(0, -0.04, 0), Color("f7f7f4"))
		Malhas.cilindro(p, 0.173, 0.16, Vector3(0, -0.05, 0), Color("0b7e86"))
		Malhas.cilindro(p, 0.175, 0.08, Vector3(0, 0.17, 0), Color("142b38"))
	p.add_child(c)
	return p


func eh_caixa() -> bool:
	return potes > 1


func nome() -> String:
	return "Caixa com 20 potes" if eh_caixa() else "Pote de whey"


## Pinta de vermelho o pote que está travando a máquina.
func destacar(sim: bool) -> void:
	for n in get_children():
		if n is MeshInstance3D:
			n.material_overlay = Malhas.material(Color(0.95, 0.15, 0.1, 0.6), 1.0, true) if sim else null
