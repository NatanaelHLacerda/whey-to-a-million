class_name Vivo
## A produção de uma fazenda em um instante: leite, whey, potes, carga dos caminhões e a hora do dia.
## Vai junto da planta para quem visita. Só números inteiros, na ordem das peças e das vacas da mesma planta.

const POTES_MAX := 600
const SOLTAS_MAX := 200
const PERTO := 0.9             # metros. Até aqui, o pote que a visita vê e o que o dono tem são o mesmo
const COLADO := 0.34           # mais perto que isto, um pote empurraria o outro
# O 1 era a máquina quebrada, que saiu na 0.29. Versões antigas ainda mandam: não use de novo.
const SEM_RACAO := 2
const COM_RACAO := 4           # desde a 0.27: os segundos de ração que restam vêm junto, do 4º bit em diante
const LISTAS := {"pecas": [5, 100_000], "leite": [1, 40_000], "potes": [5, 3000], "soltas": [5, 1000], "caminhoes": [3, 60_000]}      # de quantos em quantos, e até quantos
const CAIU := 1
const DEITADO := 2


# ------------------------------------------------------------------ o dono

static func fotografar(mundo: Node3D) -> Dictionary:
	var d := {"tempo": roundi(Partida.tempo), "curvas": Partida.curvas, "pecas": [], "leite": [], "potes": [], "soltas": [], "caminhoes": []}
	d.caminhoes.append_array(_caminhao(mundo.caminhao))
	for i: int in mundo.pecas.size():
		var p: Peca = mundo.pecas[i]
		if p.tem_passo():
			# a embaladora que acaba de soltar um pote fica com o ciclo um pouco abaixo de zero, e o servidor não aceita
			d.pecas.append_array([i, _cem(p.estoque), _cem(p.ciclo), _cem(p.lote), (SEM_RACAO if p.tipo == "cercado" and p.racao <= 0.0 else 0) | (COM_RACAO | roundi(p.racao) << 3 if p.tipo == "cercado" else 0)])
		for v: Vaca in p.vacas:
			d.leite.append(maxi(0, roundi(v.leite * 10.0)))
		if p.caminhao:
			d.caminhoes.append_array(_caminhao(p.caminhao))
	for o: Produto in mundo.produtos:
		if d.potes.size() / 5 < POTES_MAX:
			d.potes.append_array(_cm(o.position) + [posmod(roundi(rad_to_deg(o.rotation.y)), 360), (CAIU if o.caindo else 0) | (DEITADO if o.global_basis.y.y < 0.5 else 0)])
	for v: Vaca in mundo.vacas:
		if v.cercado == null and d.soltas.size() / 5 < SOLTAS_MAX:
			d.soltas.append_array([Dados.RACAS.keys().find(v.raca)] + _cm(v.position) + [posmod(roundi(rad_to_deg(v.rotation.y)), 360)])
	return d


static func _cem(v: float) -> int:
	return maxi(0, roundi(v * 100.0))


static func _cm(v: Vector3) -> Array:
	return [roundi(v.x * 100.0), roundi(v.y * 100.0), roundi(v.z * 100.0)]


static func _caminhao(c: Caminhao) -> Array:
	return [c.potes, int(c.fora), roundi(c.relogio * 10.0)]


# ------------------------------------------------------------------ direto do dono

## Só números, para ocupar pouco na rede.
static func embalar(d: Dictionary) -> Dictionary:
	var v: Dictionary = d.vivo.duplicate()
	for k: String in LISTAS:
		v[k] = PackedInt32Array(v[k])
	return d.merged({"planta": PackedInt32Array(d.planta), "vacas": PackedInt32Array(d.vacas), "vivo": v}, true)


## O que chega veio do computador de outra pessoa, sem passar pela conferência do servidor (vivo_certo, em funcao.py).
## Repete aqui a mesma conferência. Devolve {} se algo não fecha.
static func desembalar(d: Dictionary) -> Dictionary:
	if not (d.get("planta") is PackedInt32Array and d.get("vacas") is PackedInt32Array and d.get("vivo") is Dictionary and d.get("skills") is Array and d.get("fat") is int and d.get("missao") is int):
		return {}
	var p: PackedInt32Array = d.planta
	var n := p.size() / 4
	if n == 0 or p.size() > 80_000 or p.size() % 4 or d.fat < 0 or d.missao < 0 or d.missao > Missoes.LISTA.size():
		return {}
	for i in range(0, p.size(), 4):
		if p[i] < 0 or p[i] >= Dados.PLANTA.size() or absi(p[i + 1]) > 50 or absi(p[i + 2]) > 50 or p[i + 3] < 0 or p[i + 3] > 7:
			return {}
	var vacas: PackedInt32Array = d.vacas
	if vacas.size() % 2:
		return {}
	for i in range(0, vacas.size(), 2):
		if vacas[i] < 0 or vacas[i] >= n or p[vacas[i] * 4] != 0 or not _raca(vacas[i + 1]):
			return {}
	var v: Dictionary = d.vivo
	if not (v.get("tempo") is int and v.get("curvas") is int):
		return {}
	var r := {"tempo": v.tempo, "curvas": v.curvas}
	for k: String in LISTAS:
		if not v.get(k) is PackedInt32Array or v[k].size() % LISTAS[k][0] or v[k].size() > LISTAS[k][1]:
			return {}
		r[k] = Array(v[k])
	for i in range(0, r.pecas.size(), 5):
		if r.pecas[i] < 0 or r.pecas[i] >= n:
			return {}
	for i in range(0, r.soltas.size(), 5):
		if not _raca(r.soltas[i]):
			return {}
	return {"planta": Array(p), "vacas": Array(vacas), "vivo": r, "skills": d.skills.filter(func(s: Variant) -> bool: return s is String and Dados.SKILLS.has(s)), "fat": d.fat, "missao": d.missao, "modo": d.modo if d.get("modo") is String and Rede.MODOS.has(d.modo) else ""}


static func _raca(i: int) -> bool:
	return i >= 0 and i < Dados.RACAS.size()


# ------------------------------------------------------------------ a visita

## na_ordem: a peça deste mundo em cada lugar da planta a que d se refere, ou null. vacas: idem, uma por vaca.
static func aplicar(mundo: Node3D, d: Dictionary, na_ordem: Array, vacas: Array) -> void:
	if absf(Partida.tempo - float(d.tempo)) > 5.0:      # menos que isto é só o caminho da notícia
		Partida.tempo = float(d.tempo)
		Partida._produzidos.clear()
	Partida.curvas = int(d.curvas)
	var l: Array = d.pecas
	for i in range(0, l.size() - 4, 5):
		var p: Peca = na_ordem[int(l[i])] if int(l[i]) < na_ordem.size() else null
		if p == null:
			continue
		p.estoque = l[i + 1] / 100.0
		p.ciclo = l[i + 2] / 100.0
		p.lote = l[i + 3] / 100.0
		if int(l[i + 4]) & SEM_RACAO:
			p.set_meta("cocho_vazio", true)
		elif p.has_meta("cocho_vazio"):
			p.remove_meta("cocho_vazio")
		if int(l[i + 4]) & COM_RACAO:      # com a ração do dono, o cocho da visita esvazia como o dele
			p.racao = float(int(l[i + 4]) >> 3)
			p.set_meta("racao_do_dono", true)
		elif p.has_meta("racao_do_dono"):
			p.remove_meta("racao_do_dono")
	for i in mini(vacas.size(), d.leite.size()):
		if vacas[i]:
			vacas[i].leite = d.leite[i] / 10.0
	_por_caminhoes(mundo, d.caminhoes, na_ordem)
	_por_potes(mundo, d.potes)
	_por_soltas(mundo, d.soltas)


static func _por_caminhoes(mundo: Node3D, l: Array, na_ordem: Array) -> void:
	var cs: Array = [mundo.caminhao]
	for p: Peca in na_ordem.filter(func(p: Peca) -> bool: return p != null and p.tipo == "vaga"):
		cs.append(p.caminhao)
	if l.size() != cs.size() * 3:      # falta alguma vaga: a conta não fecha, e a próxima notícia acerta
		cs = [mundo.caminhao]
	for i in mini(cs.size(), l.size() / 3):
		cs[i].acertar(int(l[i * 3]), int(l[i * 3 + 1]) == 1, l[i * 3 + 2] / 10.0)


## Os potes que a visita já vê perto de onde o dono os tem ficam como estão, para nada piscar.
static func _por_potes(mundo: Node3D, l: Array) -> void:
	var quer: Array[Vector3] = []
	for i in range(0, l.size() - 4, 5):
		quer.append(Vector3(l[i], l[i + 1], l[i + 2]) / 100.0)
	var pares := _casar(mundo.produtos, quer)
	for o: Produto in mundo.produtos.filter(func(o: Produto) -> bool: return not pares[0].has(o)):
		mundo.produtos.erase(o)
		o.collision_layer = 0
		o.queue_free()
	var ficaram: Array = mundo.produtos.map(func(o: Produto) -> Vector3: return o.position)
	for i in quer.size():
		if pares[1].has(i) or ficaram.any(func(v: Vector3) -> bool: return v.distance_squared_to(quer[i]) < COLADO * COLADO):
			continue
		var o: Produto = mundo.criar_produto(quer[i])
		var jeito := int(l[i * 5 + 4])
		o.rotation = Vector3(PI / 2.0 if jeito & DEITADO else 0.0, deg_to_rad(l[i * 5 + 3]), 0)
		o.caindo = jeito & CAIU != 0
		var e: Peca = mundo.chao.get(Vector2i(floori(quer[i].x), floori(quer[i].z)))
		if e and e.tipo in Dados.ESTEIRAS and quer[i].y >= 0.65 and not o.caindo:
			o.giro_esteira = e.giro
			o.linear_velocity = e.constant_linear_velocity


static func _por_soltas(mundo: Node3D, l: Array) -> void:
	var soltas: Array = mundo.vacas.filter(func(v: Vaca) -> bool: return v.cercado == null)
	for i in range(0, l.size() - 4, 5):
		var raca: String = Dados.RACAS.keys()[int(l[i])]
		var onde := Vector3(l[i + 1], l[i + 2], l[i + 3]) / 100.0
		var tem := soltas.filter(func(v: Vaca) -> bool: return v.raca == raca)
		var v: Vaca = tem[0] if tem else mundo.chegar_vaca(raca)
		soltas.erase(v)
		if tem.is_empty() or v.position.distance_to(onde) > PERTO:
			v.position = onde
			v.rotation.y = deg_to_rad(l[i + 4])
	for v: Vaca in soltas:
		mundo.vacas.erase(v)
		v.queue_free()


## Junta cada objeto com o lugar mais próximo dele, dos pares mais colados para os mais distantes.
## Devolve [objeto -> lugar, lugar -> objeto].
static func _casar(objetos: Array, quer: Array[Vector3]) -> Array:
	var por_celula := {}
	for i in quer.size():
		por_celula.get_or_add(Vector2i(floori(quer[i].x), floori(quer[i].z)), []).append(i)
	var pares := []
	for o: Node3D in objetos:
		var c := Vector2i(floori(o.position.x), floori(o.position.z))
		for x in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				for i: int in por_celula.get(c + Vector2i(x, z), []):
					var dist: float = o.position.distance_to(quer[i])
					if dist <= PERTO:
						pares.append([dist, o, i])
	pares.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var de := {}
	var para := {}
	for p: Array in pares:
		if not de.has(p[1]) and not para.has(p[2]):
			de[p[1]] = p[2]
			para[p[2]] = p[1]
	return [de, para]
