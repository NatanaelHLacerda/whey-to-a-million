class_name Vaca
extends RigidBody3D
## Vaca. Só dá leite em uma plataforma de ordenha com ração e com a saída ligada a um posto.

var raca := "gir"
var leite := 0.0
var cercado: Peca = null
var segurado := false
var postos := 0          # quantos postos ainda vão tirar leite dela neste passo
var _anima: AnimationPlayer
var sem_racao := 0.0     # há quanto tempo o cocho está vazio


static func criar(r: String) -> Vaca:
	var v := Vaca.new()
	v.raca = r
	v.mass = 60.0
	v.lock_rotation = true
	v.collision_layer = 4
	v.collision_mask = 1 | 4 | 16
	v._anima = Malhas.vaca(v, r)
	Malhas.colisao(v, Vector3(0.7, 1.4, 2.0), Vector3(0, 0.72, -0.05))
	return v


func nome() -> String:
	return Dados.RACAS[raca].nome


func produzindo() -> bool:
	return cercado != null and cercado.falta == "" and not segurado and (cercado.racao > 0.0 or sem_racao < Dados.RACAS[raca].extra_s)


func passo(dt: float) -> void:
	var gesto := "Armature|Walk" if segurado else "Armature|Idle"
	if _anima.current_animation != gesto:
		_anima.play(gesto, 0.3)
	produzir(dt)


## Só a conta do leite, sem o desenho: serve também para a fazenda que anda sem ninguém olhando.
func produzir(dt: float) -> void:
	if cercado and cercado.racao > 0.0:
		sem_racao = 0.0
	elif cercado and cercado.falta == "":
		sem_racao += dt
	if produzindo():
		leite = minf(Dados.UBERE_L, leite + Dados.RACAS[raca].lps * Partida.leite() * dt)


## Tira até 'litros' de leite e paga água + ração. Devolve quanto saiu.
func tirar(litros: float) -> float:
	var l := minf(leite, litros)
	leite -= l
	Partida.gastar(l / 50.0 * Dados.RACAS[raca].racao, "Ração")
	return l
