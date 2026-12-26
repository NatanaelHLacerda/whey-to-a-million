extends Node3D
## Monta a fazenda, guarda o mapa da fábrica e faz tudo andar em ritmo fixo.

const ENTRADA := Vector3(15, 0.2, 44)      # onde chegam as vacas e os objetos perdidos
const VIA := Rect2i(-4, -11, 54, 4)        # rua do caminhão: não dá para construir

var pecas: Array[Peca] = []
var vacas: Array[Vaca] = []
var produtos: Array[Produto] = []
var chao := {}        # célula -> peça no chão
var alto := {}        # célula -> tubo
var caminhao: Caminhao
var jogador: Jogador
var ceu: Ceu
var hud: Hud
var _perto := {}      # posto -> vacas ao alcance
var _sem_salvar := 0.0
var _vai_salvar := false
var _apagada := false       # partida descartada: não salva mais


func _ready() -> void:
	Partida.reiniciar()
	Partida.quebrou.connect(_quebrar)
	ceu = Ceu.new()
	add_child(ceu)
	_montar_terreno()
	add_child(Paisagem.new())
	caminhao = Caminhao.new()
	caminhao.mundo = self
	add_child(caminhao)
	var salvo := Salvo.ler()
	if salvo.is_empty():
		_montar_inicio()
	jogador = Jogador.new()
	jogador.mundo = self
	jogador.position = Vector3(16.5, 0.1, 48.2)
	add_child(jogador)
	if not salvo.is_empty():
		Salvo.restaurar(self, salvo)
	Partida.mudou.connect(_pedir_salvar)
	hud = Hud.new()
	hud.mundo = self
	add_child(hud)
	if salvo.is_empty() and Salvo.existe():
		Salvo.separar_defeituoso()
		hud.nota_inicial("O arquivo da partida salva está com defeito e não abriu. Ele foi guardado à parte.")
	ceu.atualizar(Partida.hora())


func _montar_terreno() -> void:
	var piso := StaticBody3D.new()
	piso.collision_layer = 1
	Malhas.colisao(piso, Vector3(400, 2, 400), Vector3(0, -1, 0))
	add_child(piso)
	# parede invisível: segura o jogador e os objetos dentro da cerca
	var parede := StaticBody3D.new()
	parede.collision_layer = 16
	for g in 4:
		var d := Vector3(0, 20, -51).rotated(Vector3.UP, g * PI / 2.0)
		Malhas.colisao(parede, Vector3(104, 44, 2) if g % 2 == 0 else Vector3(2, 44, 104), d)
	add_child(parede)


## Começo manual: tudo igual para todos os jogadores.
func _montar_inicio() -> void:
	colocar("cercado", Vector2i(-1, 10), 0)
	colocar("receptor", Vector2i(0, 4), 0)
	colocar("maquina", Vector2i(0, 1), 0)
	colocar("embaladora", Vector2i(0, -1), 0)
	chegar_vaca("gir")


func _physics_process(dt: float) -> void:
	if not Partida.jogando:
		return
	Partida.passo(dt)
	for v in vacas:
		v.passo(dt)
	for p in pecas:
		p.passo(dt)
	_centralizar_na_esteira()
	caminhao.passo(dt)
	_recolher_perdidos()
	ceu.atualizar(Partida.hora())
	_sem_salvar += dt
	if _sem_salvar >= Dados.SALVAR_A_CADA:
		_pedir_salvar()


# ------------------------------------------------------------------ salvamento

## Salva no fim do passo, quando a compra ou a venda já terminou por inteiro.
func _pedir_salvar() -> void:
	if not _vai_salvar:
		_vai_salvar = true
		salvar.call_deferred(false)


func salvar(agora := true) -> bool:
	_vai_salvar = false
	if _apagada or Partida.tempo <= 0.0:
		return false
	_sem_salvar = 0.0
	Salvo.esperar()
	if not Salvo.deu_certo:       # resultado da gravação anterior, feita em segundo plano
		Partida.aviso.emit("Não consegui salvar. Veja se há espaço no disco")
	Salvo.guardar(Salvo.fotografar(self), agora)
	return not agora or Salvo.deu_certo


## Apaga a partida atual e volta ao começo.
func nova_partida() -> void:
	_apagada = true
	Salvo.apagar()
	get_tree().reload_current_scene()


func _notification(o: int) -> void:
	if o == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready():
		salvar()
	elif o == NOTIFICATION_EXIT_TREE:
		Salvo.esperar()


# ------------------------------------------------------------------ esteiras e perdidos

## A esteira puxa o produto para o meio dela. Nas curvas, 1 em cada 20 escorrega e cai.
func _centralizar_na_esteira() -> void:
	for p in produtos:
		var pos := p.global_position
		if p.segurado or pos.y < 0.65:
			p.giro_esteira = -1
			p.queda = Vector3.ZERO
			if p.segurado and p.caindo:      # recolhido pelo jogador: volta a valer
				p.caindo = false
				p.linear_damp = 0.0
				p.angular_damp = 0.0
			elif p.caindo and p.linear_damp == 0.0:      # no chão, para perto da esteira em vez de rolar
				p.linear_damp = 2.0
				p.angular_damp = 6.0
			continue
		if p.caindo or p.sleeping or pos.y > 1.1:
			continue
		var e: Peca = chao.get(Vector2i(floori(pos.x), floori(pos.z)))
		if not e or e.tipo != "esteira":
			continue
		if p.giro_esteira != e.giro:
			if p.giro_esteira >= 0 and (p.giro_esteira + e.giro) % 2 == 1:
				_passou_na_curva(p, e)
			p.giro_esteira = e.giro
		if p.queda != Vector3.ZERO:
			if (pos - e.global_position).dot(p.queda) > -0.15:      # escorrega ao chegar no meio
				p.linear_velocity = p.queda * 2.6 + Vector3(0, 2.2, 0)
				p.caindo = true
			else:
				p.linear_velocity += p.queda * (1.3 - p.linear_velocity.dot(p.queda))
			continue
		var lado := e.frente().cross(Vector3.UP)
		var falta := (e.global_position - pos).dot(lado)
		p.linear_velocity += lado * (clampf(falta * 5.0, -1.2, 1.2) - p.linear_velocity.dot(lado))


## Contagem igual para todos, sem sorteio. Cai para um lado livre; se não houver, a vez passa para o próximo.
func _passou_na_curva(p: Produto, e: Peca) -> void:
	Partida.curvas += 1
	if Partida.tem("firme") or Partida.curvas < Dados.QUEDA_A_CADA:
		return
	var vinha := Vector3(0, 0, -1).rotated(Vector3.UP, -p.giro_esteira * PI / 2.0)
	for d: Vector3 in [vinha, -e.frente()]:
		var c := e.celula + Vector2i(roundi(d.x), roundi(d.z))
		if not chao.has(c) and Rect2i(-50, -50, 100, 100).has_point(c):
			p.queda = d
			Partida.curvas = 0
			return


func _recolher_perdidos() -> void:
	var lim := Dados.LADO / 2.0 + 0.6
	for lista: Array in [produtos, vacas]:
		for o: RigidBody3D in lista:
			if o.position.y < -1.0 or absf(o.position.x) > lim or absf(o.position.z) > lim:
				o.position = ENTRADA + Vector3(0, 1, 0)
				o.linear_velocity = Vector3.ZERO


# ------------------------------------------------------------------ vacas

func comprar_vaca(raca: String) -> bool:
	if not Partida.comprar(raca):
		return false
	chegar_vaca(raca)
	return true


func chegar_vaca(raca: String) -> Vaca:
	var v := Vaca.criar(raca)
	v.position = ENTRADA + Vector3([0.0, 1.8, -1.8, 3.6, -3.6][vacas.size() % 5], 0, 0)
	vacas.append(v)
	add_child(v)
	return v


## Cercado embaixo da vaca ou a até 1,5 m dela, de preferência com vaga.
func cercado_em(pos: Vector3, raca: String) -> Peca:
	var melhor: Peca = null
	var nota := 1.5
	for p in pecas:
		if p.tipo == "cercado":
			var a := Rect2(p.area())
			var q := Vector2(pos.x, pos.z)
			var d := q.distance_to(q.clamp(a.position, a.end)) + (0.0 if p.vagas_para(raca) > 0 else 1.4)
			if d < nota:
				nota = d
				melhor = p
	return melhor


func prender_vaca(v: Vaca, c: Peca) -> bool:
	if c.vagas_para(v.raca) <= 0:
		return false
	c.vacas.append(v)
	v.cercado = c
	v.freeze = true
	_arrumar_cercado(c)
	_perto.clear()
	return true


func soltar_vaca(v: Vaca) -> void:
	if v.cercado:
		var c := v.cercado
		c.vacas.erase(v)
		v.cercado = null
		_arrumar_cercado(c)
		_perto.clear()
	v.freeze = false


func _arrumar_cercado(c: Peca) -> void:
	for i in c.vacas.size():
		var x := 0.0 if c.vacas.size() == 1 else (-0.6 if i == 0 else 0.6)
		c.vacas[i].global_position = c.to_global(Vector3(x, 0.05, 0.35))
		c.vacas[i].rotation = c.rotation


func vacas_perto(posto: Peca) -> Array:
	if not _perto.has(posto):
		var l := []
		var a := Rect2(posto.area())
		for v in vacas:
			if v.cercado:
				var b := Rect2(v.cercado.area())
				var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
				var dz := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
				if Vector2(dx, dz).length() <= Dados.ALCANCE_POSTO:
					l.append(v)
		_perto[posto] = l
	return _perto[posto]


# ------------------------------------------------------------------ construção

func pode_colocar(tipo: String, cel: Vector2i, giro: int) -> bool:
	var r := Rect2i(cel, Peca.tamanho(tipo, giro))
	var m := Dados.LADO / 2
	if not Rect2i(-m, -m, Dados.LADO, Dados.LADO).encloses(r):
		return false
	if tipo != "tubo" and r.intersects(VIA):
		return false
	for x in range(r.position.x, r.end.x):
		for z in range(r.position.y, r.end.y):
			var c := Vector2i(x, z)
			var p: Peca = chao.get(c)
			if tipo == "tubo":
				if alto.has(c) or (p and not p.tipo in ["esteira", "cercado"]):
					return false
			elif p or (alto.has(c) and not tipo in ["esteira", "cercado"]):
				return false
	return true


func colocar(tipo: String, cel: Vector2i, giro: int) -> Peca:
	var p := por_peca(tipo, cel, giro)
	recalcular()
	return p


## Põe a peça no mapa sem refazer as ligações: quem chama deve usar recalcular() no fim.
func por_peca(tipo: String, cel: Vector2i, giro: int) -> Peca:
	var p := Peca.criar(tipo)
	p.mundo = self
	add_child(p)
	pecas.append(p)
	p.posicionar(cel, giro)
	_marcar(p, true)
	return p


func fixar(p: Peca, cel: Vector2i, giro: int) -> void:
	p.posicionar(cel, giro)
	p.visible = true
	p.collision_layer = 8 if p.tipo == "tubo" else 1
	if not p in pecas:
		pecas.append(p)
	_marcar(p, true)
	recalcular()


## Tira a peça do mapa enquanto o jogador a carrega. Ela para de produzir.
func retirar(p: Peca) -> void:
	_marcar(p, false)
	pecas.erase(p)
	p.visible = false
	p.collision_layer = 0
	recalcular()


func _marcar(p: Peca, por: bool) -> void:
	var mapa := alto if p.tipo == "tubo" else chao
	var r := p.area()
	for x in range(r.position.x, r.end.x):
		for z in range(r.position.y, r.end.y):
			if por:
				mapa[Vector2i(x, z)] = p
			else:
				mapa.erase(Vector2i(x, z))


## Células de uma reta de esteira ou tubo, do início ao fim do arrasto.
static func reta(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var d := b - a
	var passo := Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
	var l: Array[Vector2i] = []
	for i in maxi(absi(d.x), absi(d.y)) + 1:
		l.append(a + passo * i)
	return l


## Giro que faz a esteira andar de a para b.
static func giro_da_reta(a: Vector2i, b: Vector2i, padrao: int) -> int:
	var d := b - a
	if d == Vector2i.ZERO:
		return padrao
	if absi(d.x) >= absi(d.y):
		return 1 if d.x > 0 else 3
	return 2 if d.y > 0 else 0


func construir(tipo: String, cel: Vector2i, giro: int) -> Peca:
	if not pode_colocar(tipo, cel, giro):
		Partida.aviso.emit("Não cabe aqui")
		return null
	if not Partida.comprar(tipo):
		return null
	return colocar(tipo, cel, giro)


func construir_reta(tipo: String, a: Vector2i, b: Vector2i, giro: int) -> bool:
	var cels := reta(a, b)
	var g := giro_da_reta(a, b, giro)
	for c in cels:
		if not pode_colocar(tipo, c, g):
			Partida.aviso.emit("Não cabe aqui")
			return false
	if not Partida.comprar(tipo, cels.size()):
		return false
	for c in cels:
		colocar(tipo, c, g)
	return true


# ------------------------------------------------------------------ ligações

## Refaz quem está ligado a quem. Peças encostadas se ligam sozinhas; tubos levam mais longe.
func recalcular() -> void:
	_perto.clear()
	var maquinas_no := {}
	for p in pecas:
		p.fontes.clear()
		p.destinos.clear()
	for p in pecas:
		match p.tipo:
			"posto":
				p.destinos = _alcancar(p, "receptor")
			"maquina":
				for r in _alcancar(p, "receptor"):
					if maquinas_no.get(r, 0) < 8:
						maquinas_no[r] = maquinas_no.get(r, 0) + 1
						p.fontes.append(r)
			"embaladora":
				p.fontes = _alcancar(p, "maquina")


func _alcancar(p: Peca, tipo: String) -> Array[Peca]:
	var achadas: Array[Peca] = []
	var vistos := {}
	var fila: Array[Vector2i] = _em_volta(p.area())
	while not fila.is_empty():
		var c: Vector2i = fila.pop_back()
		if vistos.has(c):
			continue
		vistos[c] = true
		var q: Peca = chao.get(c)
		if q and q != p and q.tipo == tipo and not q in achadas:
			achadas.append(q)
		if alto.has(c):
			fila.append_array(_em_volta(Rect2i(c, Vector2i.ONE)))
	return achadas


static func _em_volta(r: Rect2i) -> Array[Vector2i]:
	var l: Array[Vector2i] = []
	for x in range(r.position.x, r.end.x):
		l.append(Vector2i(x, r.position.y - 1))
		l.append(Vector2i(x, r.end.y))
	for z in range(r.position.y, r.end.y):
		l.append(Vector2i(r.position.x - 1, z))
		l.append(Vector2i(r.end.x, z))
	return l


# ------------------------------------------------------------------ produtos

func criar_produto(eh_caixa: bool, pos: Vector3) -> Produto:
	var o := Produto.criar(eh_caixa)
	o.position = pos
	produtos.append(o)
	add_child(o)
	return o


## Sai na esteira, se houver uma na saída; senão, empilha no chão. Falso = sem espaço.
func soltar_produto(p: Peca, eh_caixa: bool) -> bool:
	if produtos.size() >= Dados.LIMITE_SOLTOS:
		return false
	var s := p.saida()
	var cel := Vector2i(floori(s.x), floori(s.z))
	var q: Peca = chao.get(cel)
	var alt := 0.5 if eh_caixa else 0.42
	var pos := Vector3.INF
	if q and q.tipo == "esteira":
		var a := Vector3(s.x, 0.62 + alt / 2.0, s.z)
		if _livre(a, 0.75 if eh_caixa else 0.4):
			pos = a
	else:
		pos = _vaga_na_pilha(p, eh_caixa, alt)
	if pos == Vector3.INF:
		return false
	var o := criar_produto(eh_caixa, pos)
	o.rotation.y = p.rotation.y
	if not eh_caixa:
		Partida.registrar_pote()
	return true


func _vaga_na_pilha(p: Peca, eh_caixa: bool, alt: float) -> Vector3:
	var fundo: float = -Dados.PECAS[p.tipo].tam.y / 2.0
	var cols := 2 if eh_caixa else 4
	var lins := 3 if eh_caixa else 5
	var passo := 0.85 if eh_caixa else 0.42
	for k in (3 if eh_caixa else 5):
		for j in lins:
			for i in cols:
				var g := p.to_global(Vector3((i - (cols - 1) / 2.0) * passo, 0.01 + alt * (k + 0.5), fundo - 0.45 - j * passo))
				if chao.has(Vector2i(floori(g.x), floori(g.z))) or VIA.has_point(Vector2i(floori(g.x), floori(g.z))):
					continue
				if _livre(g, 0.3):
					return g
	return Vector3.INF


func _livre(pos: Vector3, raio: float) -> bool:
	for o in produtos:
		if o.global_position.distance_squared_to(pos) < raio * raio:
			return false
	return true


# ------------------------------------------------------------------ falhas e leitura

func _quebrar(numero: int) -> void:
	var l := pecas.filter(func(p: Peca) -> bool: return p.tipo in Dados.QUEBRAM and not p.quebrada)
	if l.is_empty():
		return
	var p: Peca = l[(numero * 7) % l.size()]
	p.quebrada = true
	p.conserto = 0.0
	Partida.aviso.emit(p.nome() + " quebrou! Use a chave inglesa [2]")


func quantas(tipo: String) -> int:
	return pecas.reduce(func(n: int, p: Peca) -> int: return n + int(p.tipo == tipo and not p.parada()), 0)


## Etapa que mais limita a produção agora.
func gargalo() -> String:
	var leite := 0.0
	for v in vacas:
		if v.produzindo():
			leite += Dados.RACAS[v.raca].lps * Partida.leite() * 60.0 / Partida.litros_pote()
	if leite <= 0.0:
		return "vacas"
	if quantas("posto") == 0:
		return "ordenha à mão"
	var caps := {"leite": leite, "coleta": quantas("posto") * Partida.ppm("posto"), "máquinas": quantas("maquina") * Partida.ppm("maquina"), "embaladoras": quantas("embaladora") * Partida.ppm("embaladora")}
	if quantas("encaixotadora") > 0:
		caps["encaixotadoras"] = quantas("encaixotadora") * Partida.ppm("encaixotadora")
	var menor := "leite"
	for k: String in caps:
		if caps[k] < caps[menor]:
			menor = k
	return menor
