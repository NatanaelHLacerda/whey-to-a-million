class_name Salvo
## Salvamento único e automático. O arquivo novo só substitui o anterior depois de pronto,
## e o anterior fica como cópia para o caso de o principal estragar.

const FORMATO := 2
# Assinatura: um arquivo alterado por fora não abre. Só atrapalha: quem desmontar o jogo acha a chave.
const SELO := "4b4fc1669edb040790f885f576f4c51faed7243d4274da3447b5d927356742ec"
# O que é salvo de cada coisa. O teste "salvamento" acusa qualquer variável que não esteja aqui nem em FORA.
const PARTIDA := ["saldo", "faturamento", "tempo", "tempo_final", "compradas", "metros_gratis", "potes_vendidos", "skills", "pontos_ganhos", "curvas", "_produzidos", "versao", "mudou_versao", "numero", "fora"]
const PECA := ["tipo", "celula", "giro", "estoque", "ciclo", "racao", "quebrada", "conserto", "travada", "fila", "lote", "_ativo", "_sem_fila", "_sobra"]
const PECA_SIMPLES := ["tipo", "celula", "giro"]      # esteira e tubo não guardam mais nada
const VACA := ["raca", "leite", "sem_racao"]
const PRODUTO := ["potes", "da_mao", "giro_esteira", "queda", "pulo", "caindo"]
const CAMINHAO := ["caixas", "avulsos", "fora", "relogio", "position", "rotation"]
const JOGADOR := ["ferramenta", "distancia", "giro", "ultima_compra", "position", "rotation", "velocity"]
# Ligações, salvas de outra forma ou refeitas ao abrir, e partes só visuais.
const FORA := {
	"partida": ["jogando"],
	"peca": ["mundo", "vacas", "presos", "fontes", "destinos", "caminhao", "luz", "_dentro", "_lampada", "_simbolo", "_entrada", "_nivel", "_racao_malha", "_litros", "_vazao", "_cano", "_forma", "falta"],
	"vaca": ["cercado", "segurado", "_anima"],
	"produto": ["segurado", "passou"],
	"caminhao": ["mundo", "vaga", "_rota", "_bau", "_carga", "_placa", "_avisou"],
	"jogador": ["mundo", "camera", "alvo", "segurando", "construindo", "movendo", "celula", "_arrasto", "_orig", "_pega", "_molde", "_seta", "_raio", "_modelos"],
}

static var arquivo := "user://partida.save"
static var deu_certo := true       # resultado da última gravação
static var _tarefa := -1


# ------------------------------------------------------------------ arquivo

## agora = false grava em segundo plano, para não dar engasgo na imagem.
static func guardar(dados: Dictionary, agora: bool) -> void:
	esperar()
	if agora:
		_gravar(dados)
	else:
		_tarefa = WorkerThreadPool.add_task(_gravar.bind(dados))


static func esperar() -> void:
	if _tarefa >= 0:
		WorkerThreadPool.wait_for_task_completion(_tarefa)
		_tarefa = -1


static func _gravar(dados: Dictionary) -> void:
	deu_certo = false
	var novo := arquivo + ".novo"
	var f := FileAccess.open(novo, FileAccess.WRITE)
	if not f:
		return
	f.store_buffer(selar(dados))
	f.flush()
	var erro := f.get_error()
	f.close()
	if erro != OK or _abrir(novo).is_empty():
		return
	if not _abrir(arquivo).is_empty():       # um arquivo estragado não toma o lugar da cópia boa
		DirAccess.rename_absolute(arquivo, arquivo + ".copia")
	deu_certo = DirAccess.rename_absolute(novo, arquivo) == OK


static func _assinatura(bytes: PackedByteArray) -> PackedByteArray:
	var h := HMACContext.new()
	h.start(HashingContext.HASH_SHA256, SELO.hex_decode())
	h.update(bytes)
	return h.finish()


## Os dados com a assinatura na frente.
static func selar(dados: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(dados)
	return _assinatura(bytes) + bytes


## Vazio se o conteúdo está incompleto ou foi alterado.
static func abrir_selo(tudo: PackedByteArray) -> Dictionary:
	if tudo.size() <= 32 or _assinatura(tudo.slice(32)) != tudo.slice(0, 32):
		return {}
	var d = bytes_to_var(tudo.slice(32))
	return d if d is Dictionary else {}


## Vazio se o arquivo não existe, está incompleto ou foi alterado.
static func _abrir(caminho: String) -> Dictionary:
	var d := abrir_selo(FileAccess.get_file_as_bytes(caminho)) if FileAccess.file_exists(caminho) else {}
	return d if d.get("formato", 0) == FORMATO else {}


## A partida salva, ou vazio. Usa a cópia anterior se o arquivo principal estragou.
static func ler() -> Dictionary:
	esperar()
	var d := _abrir(arquivo)
	return d if not d.is_empty() else _abrir(arquivo + ".copia")


static func existe() -> bool:
	return FileAccess.file_exists(arquivo) or FileAccess.file_exists(arquivo + ".copia")


## Guarda à parte um arquivo que não abre, para a próxima partida não passar por cima dele.
static func separar_defeituoso() -> void:
	for fim in [".copia", ""]:
		if FileAccess.file_exists(arquivo + fim):
			DirAccess.rename_absolute(arquivo + fim, arquivo + ".defeito")


static func apagar() -> void:
	esperar()
	for fim in ["", ".copia", ".novo"]:
		if FileAccess.file_exists(arquivo + fim):
			DirAccess.remove_absolute(arquivo + fim)


# ------------------------------------------------------------------ fotografia da partida

static func _campos(o: Object, lista: Array) -> Dictionary:
	var d := {}
	for c: String in lista:
		var v = o.get(c)
		d[c] = v.duplicate() if v is Array or v is Dictionary else v
	return d


static func _por(o: Object, lista: Array, d: Dictionary) -> void:
	for c: String in lista:
		if d.has(c):
			var atual = o.get(c)
			if atual is Array:
				atual.assign(d[c])
			else:
				o.set(c, d[c])


static func _corpo(o: RigidBody3D) -> Dictionary:
	return {"onde": o.transform, "vel": o.linear_velocity, "vel_giro": o.angular_velocity}


static func fotografar(mundo: Node3D) -> Dictionary:
	var j: Jogador = mundo.jogador
	var d := {"formato": FORMATO, "partida": _campos(Partida, PARTIDA), "caminhao": _campos(mundo.caminhao, CAMINHAO), "jogador": _campos(j, JOGADOR), "olhar": j.camera.rotation.x}
	var ordem := {}      # pote ou vaca -> posição na lista
	d.produtos = []
	for p: Produto in mundo.produtos:
		ordem[p] = d.produtos.size()
		d.produtos.append(_campos(p, PRODUTO).merged(_corpo(p)))
	d.vacas = []
	for v: Vaca in mundo.vacas:
		ordem[v] = d.vacas.size()
		d.vacas.append(_campos(v, VACA).merged(_corpo(v)).merged({"na_mao": v.segurado}))
	d.pecas = []
	for p: Peca in mundo.pecas + ([j.movendo] if j.movendo else []):
		var q := _campos(p, PECA_SIMPLES if p.tipo in Dados.POR_METRO else PECA)
		if p == j.movendo:       # na mão do jogador: volta para onde estava
			q.celula = j._orig[0]
			q.giro = j._orig[1]
		if not p.vacas.is_empty():
			q.vacas = p.vacas.map(func(v: Vaca) -> int: return ordem[v])
		if not p.presos.is_empty():
			q.presos = p.presos.filter(func(o) -> bool: return is_instance_valid(o) and ordem.has(o)).map(func(o: Produto) -> int: return ordem[o])
		if p.caminhao:
			q.caminhao = _campos(p.caminhao, CAMINHAO)
		d.pecas.append(q)
	return d


## Põe a partida salva em um mundo recém-criado e vazio.
static func restaurar(mundo: Node3D, d: Dictionary) -> void:
	var versao_atual := Partida.versao
	_por(Partida, PARTIDA, d.partida)
	Partida.mudou_versao = Partida.mudou_versao or Partida.versao != versao_atual
	for q: Dictionary in d.produtos:
		var o: Produto = mundo.criar_produto(q.potes > 1, q.onde.origin)
		_por(o, PRODUTO, q)
		if o.caindo and o.pulo != Vector3.INF:
			o.collision_mask = 0      # salvo no meio do pulo por cima das peças
		_mover(o, q)
	for q: Dictionary in d.vacas:
		var v: Vaca = mundo.chegar_vaca(q.raca)
		_por(v, VACA, q)
		_mover(v, q)
	for q: Dictionary in d.pecas:
		var p: Peca = mundo.por_peca(q.tipo, q.celula, q.giro)
		_por(p, PECA, q)
		for i: int in q.get("vacas", []):
			mundo.prender_vaca(mundo.vacas[i], p)
		for i: int in q.get("presos", []):
			p.presos.append(mundo.produtos[i])
			mundo.produtos[i].destacar(true)
		if p.caminhao:
			_por_caminhao(p.caminhao, q.caminhao)
	# partida da versão 0.2, que tinha balde: ganha o posto que agora vem no começo
	if not mundo.pecas.any(func(p: Peca) -> bool: return p.tipo == "posto") and mundo.pode_colocar("posto", Vector2i(0, 6), 0):
		mundo.por_peca("posto", Vector2i(0, 6), 0)
		for z in [8, 9]:
			if mundo.pode_colocar("tubo", Vector2i(0, z), 0):
				mundo.por_peca("tubo", Vector2i(0, z), 0)
	mundo.recalcular()
	_por_caminhao(mundo.caminhao, d.caminhao)
	_por(mundo.jogador, JOGADOR, d.jogador)
	mundo.jogador.trocar(mini(mundo.jogador.ferramenta, 2))
	mundo.jogador.camera.rotation.x = d.olhar
	for i in d.vacas.size():     # a vaca que estava na mão em cima de um cercado entra nele, como ao soltar
		if d.vacas[i].na_mao:
			var c: Peca = mundo.cercado_em(mundo.vacas[i].global_position, mundo.vacas[i].raca)
			if c:
				mundo.prender_vaca(mundo.vacas[i], c)


static func _por_caminhao(c: Caminhao, d: Dictionary) -> void:
	c.recarregar(d.caixas, d.avulsos)
	_por(c, CAMINHAO, d)
	c.collision_layer = 0 if c.fora else 1


static func _mover(o: RigidBody3D, q: Dictionary) -> void:
	o.transform = q.onde
	o.linear_velocity = q.vel
	o.angular_velocity = q.vel_giro
