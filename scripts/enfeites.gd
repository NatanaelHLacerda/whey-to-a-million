class_name Enfeites
## Os prêmios das missões: enfeites fora da cerca, na mesma ordem de Missoes.LISTA. Não mudam a produção.

## Onde fica cada um, e a que distância a câmera para ao mostrar.
const ONDE := [
	[Vector3(15, 0, 53), 13.0], [Vector3(-56, 0, 6), 8.0], [Vector3(56, 0, -17), 17.0], [Vector3(-27, 0, -75), 11.0],
	[Vector3(-56, 0, -20), 11.0], [Vector3(25.5, 0, -76), 14.0], [Vector3(-56.5, 0, 26), 11.0], [Vector3(-29, 0, 58), 18.0],
	[Vector3(26, 0, -61), 12.0], [Vector3(45, 0, -77), 20.0], [Vector3(36, 0, 58), 17.0], [Vector3(57, 0, -63), 17.0],
	[Vector3(-25, 0, -60), 11.0], [Vector3(64, 0, 0), 20.0], [Vector3(-4, 34, -120), 46.0], [Vector3(24, 0, 55), 11.0]]
const MODELO := ["flores", "espantalho", "bandeira", "poco", "feno", "horta", "trator", "pomar", "galinheiro", "caixa", "estufa", "barco", "carroca", "outdoor", "balao", "estatua"]


static func criar(pai: Node3D, i: int) -> Node3D:
	var n := Fazenda3D.por(pai, "premios/%02d_%s" % [i, MODELO[i]], ONDE[i][0])
	if MODELO[i] == "outdoor":
		n.rotation_degrees.y = -62      # virado para a fazenda
	return n
