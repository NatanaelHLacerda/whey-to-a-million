class_name Salvo
## Salvamento único e automático. O arquivo novo só substitui o anterior depois de pronto,
## e o anterior fica como cópia para o caso de o principal estragar.

const FORMATO := 2
# Assinatura: um arquivo alterado por fora não abre. Só atrapalha: quem desmontar o jogo acha a chave.
const SELO := "4b4fc1669edb040790f885f576f4c51faed7243d4274da3447b5d927356742ec"
# O que é salvo de cada coisa. O teste "salvamento" acusa qualquer variável que não esteja aqui nem em FORA.
const PARTIDA := ["saldo", "faturamento", "tempo", "inicio", "tempo_final", "em", "ausente", "compradas", "metros_gratis", "potes_vendidos", "skills", "pontos_ganhos", "curvas", "_produzidos", "versao", "mudou_versao", "modo", "numero", "fora", "missao"]
const PECA := ["tipo", "celula", "giro", "estoque", "ciclo", "racao", "lote", "_ativo", "ramos"]
const PECA_SIMPLES := ["tipo", "celula", "giro", "ramos"]      # esteira e tubo não guardam mais nada
const VACA := ["raca", "leite", "sem_racao"]
const PRODUTO := ["giro_esteira", "queda", "pulo", "caindo"]
const CAMINHAO := ["potes", "fora", "relogio", "position", "rotation"]
const JOGADOR := ["ferramenta", "distancia", "giro", "ultima_compra", "position", "rotation", "velocity"]
# Ligações, salvas de outra forma ou refeitas ao abrir, e partes só visuais.
const FORA := {
	"partida": ["jogando", "visitando", "pondo_em_dia", "hora_do_teste", "_gastos", "_gasto_t"],
	"peca": ["mundo", "vacas", "fontes", "destinos", "caminhao", "luz", "_trava", "_lampada", "_simbolo", "nivel", "_modelo", "_niveis", "_volante", "_racao_malha", "_litros", "_vazao", "_cano", "_forma", "falta", "_bocais", "_bocais_em", "_frente", "_frente_giro", "fixas", "realcada", "_canos_prontos"],
	"vaca": ["cercado", "segurado", "postos", "_anima", "_ritmo"],
	"produto": ["segurado", "espera", "trilho", "onde", "anda"],
	"caminhao": ["mundo", "vaga", "_rota", "_bau", "_carga", "_placa"],
	"jogador": ["mundo", "camera", "alvo", "segurando", "construindo", "movendo", "celula", "_traco", "_apertou", "_orig", "_pega", "_molde", "_molde2", "_seta", "_raio", "_modelos", "_na_marreta", "_realce", "_quadros", "_quadros_de", "_golpes", "_derrubou", "vista", "corpo", "_fora"],
}

static var arquivo := "user://partida.save"
static var deu_certo := true       # resultado da última gravação
static var _tarefa := -1
static var tomada := false         # outra janela do jogo gravou por cima do que esta conhecia: esta não grava mais
static var _conhece := PackedByteArray()      # o começo do último arquivo que esta janela leu ou gravou


# ------------------------------------------------------------------ arquivo

## Cada modo tem a sua fazenda (ficha 10). A do Speed run fica no arquivo que já existia.
static func caminho(modo: String) -> String:
	return arquivo.get_basename().trim_suffix("_livre") + ("_livre." if modo == "livre" else ".") + arquivo.get_extension()


## A fazenda do Speed run passa para o Modo livre. A que estava lá fica guardada à parte. Falso se não deu, e então nada mudou.
static func levar_ao_livre() -> bool:
	esperar()
	var de := caminho("corrida")
	var para := caminho("livre")
	var boa := de if not _abrir(de).is_empty() else de + ".copia"
	if _abrir(boa).is_empty():
		return false
	var antiga := do_disco(para)
	if not antiga.is_empty():
		var f := FileAccess.open(para + ".antes", FileAccess.WRITE)
		if not f or not f.store_buffer(antiga):
			return false
		f.close()
	if boa == de and FileAccess.file_exists(de + ".copia"):      # antes: se a luz cair no meio, a fazenda não pode aparecer nos dois modos
		DirAccess.remove_absolute(de + ".copia")
	if DirAccess.rename_absolute(boa, para) != OK:
		return false
	for resto: String in [para + ".copia", de]:
		if FileAccess.file_exists(resto):
			DirAccess.remove_absolute(resto)
	return true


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
	if _comeco() != _conhece and not _abrir(arquivo).is_empty():      # a partida do disco não é a que esta janela abriu
		tomada = true
		return
	var agora := _comeco(novo)
	if not _abrir(arquivo).is_empty():       # um arquivo estragado não toma o lugar da cópia boa
		DirAccess.rename_absolute(arquivo, arquivo + ".copia")
	deu_certo = DirAccess.rename_absolute(novo, arquivo) == OK
	if deu_certo:
		_conhece = agora


## A assinatura de um arquivo: muda a cada gravação.
static func _comeco(caminho := arquivo) -> PackedByteArray:
	var f := FileAccess.open(caminho, FileAccess.READ)
	return f.get_buffer(32) if f else PackedByteArray()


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


## O arquivo da partida como está no disco, ou a cópia se ele estragou.
static func bytes() -> PackedByteArray:
	esperar()
	return do_disco(arquivo)


static func do_disco(caminho: String) -> PackedByteArray:
	for c: String in [caminho, caminho + ".copia"]:
		if not _abrir(c).is_empty():
			return FileAccess.get_file_as_bytes(c)
	return PackedByteArray()


## Outra partida toma o lugar desta, que fica guardada à parte. Falso se não deu, e então nada mudou.
static func trocar(b: PackedByteArray) -> bool:
	esperar()
	var f := FileAccess.open(arquivo + ".novo", FileAccess.WRITE)
	if not f:
		return false
	f.store_buffer(b)
	f.flush()
	f.close()
	if _abrir(arquivo + ".novo").is_empty():
		return false
	if not _abrir(arquivo).is_empty() and DirAccess.copy_absolute(arquivo, arquivo + ".antes_da_nuvem") != OK:
		return false
	return DirAccess.rename_absolute(arquivo + ".novo", arquivo) == OK


## Vazio se o arquivo não existe, está incompleto ou foi alterado.
static func _abrir(caminho: String) -> Dictionary:
	var d := abrir_selo(FileAccess.get_file_as_bytes(caminho)) if FileAccess.file_exists(caminho) else {}
	return d if d.get("formato", 0) == FORMATO else {}


## A partida salva, ou vazio. Usa a cópia anterior se o arquivo principal estragou.
static func ler() -> Dictionary:
	esperar()
	_conhece = _comeco()
	tomada = false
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
	_conhece = PackedByteArray()
	tomada = false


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
		d.vacas.append(_campos(v, VACA).merged(_corpo(v)).merged({"na_mao": v.segurado and v.cercado == null}))
	d.pecas = []
	for p: Peca in mundo.pecas + ([j.movendo] if j.movendo else []):
		var q: Dictionary = {"tipo": p.tipo, "celula": p.celula, "giro": p.giro, "ramos": p.ramos} if p.tipo in Dados.POR_METRO else _campos(p, PECA)      # os de PECA_SIMPLES, na mesma ordem: são milhares
		if p == j.movendo:       # na mão do jogador: volta para onde estava
			q.celula = j._orig[0]
			q.giro = j._orig[1]
		if not p.vacas.is_empty():
			q.vacas = p.vacas.map(func(v: Vaca) -> int: return ordem[v])
		if p.caminhao:
			q.caminhao = _campos(p.caminhao, CAMINHAO)
		d.pecas.append(q)
	return d


## Põe a partida salva em um mundo recém-criado e vazio. Devolve o que mudou nela e o jogador precisa saber.
static func restaurar(mundo: Node3D, d: Dictionary) -> Array[String]:
	var mudou: Array[String] = []
	var sobraram := _tirar_caixas(d)
	var versao_atual := Partida.versao
	_por(Partida, PARTIDA, d.partida)
	Partida.modo = Rede.modo if Rede.com_modos else ""      # quem manda é o arquivo em que ela está
	if Partida.inicio <= 0.0:      # partida de quando o cronômetro parava na pausa: segue de onde estava
		Partida.inicio = Rede.relogio.call() - Partida.tempo
	if Partida.em <= 0.0 and Partida.tempo > 0.0:      # partida de antes da 0.27, quando a fazenda parava com o jogo fechado: vale desde a última vez em que foi salva
		var agora: float = Rede.relogio.call()
		var gravado := float(FileAccess.get_modified_time(arquivo)) if Rede.relogio.get_object() == Time else 0.0
		Partida.em = minf(gravado, agora) if gravado > 0.0 else agora
	if Partida.tem("manutencao"):      # saiu na 0.29, com a quebra das máquinas. O ponto volta
		Partida.skills.erase("manutencao")
		mudou.append("As máquinas não quebram mais. O ponto da skill Manutenção voltou: aperte K para usar")
	Partida.mudou_versao = Partida.mudou_versao or Partida.versao != versao_atual
	for q: Dictionary in d.produtos:
		var o: Produto = mundo.criar_produto(q.onde.origin)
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
		if p.caminhao:
			_por_caminhao(p.caminhao, q.caminhao)
	# partida da versão 0.2, que tinha balde: ganha o posto que agora vem no começo
	if not mundo.pecas.any(func(p: Peca) -> bool: return p.tipo == "posto") and mundo.pode_colocar("posto", Vector2i(0, 6), 0):
		mundo.por_peca("posto", Vector2i(0, 6), 0)
		for z in [8, 9]:
			if mundo.pode_colocar("tubo", Vector2i(0, z), 0):
				mundo.por_peca("tubo", Vector2i(0, z), 0)
	mundo.casar_ramos()
	if d.pecas.any(func(q: Dictionary) -> bool: return not q.has("ramos")):
		mundo.separar_canos()
	mundo.recalcular()
	for p: Peca in mundo.pecas:      # antes da 0.18, dava para construir em cima dos potes
		mundo._tirar_de_baixo(p)
	if not Partida.compradas.has("tubo") and not Partida.compradas.has("esteira"):
		_contar_metros(mundo)
	_por_caminhao(mundo.caminhao, d.caminhao)
	for i in sobraram:      # em pé, perto da cerca
		mundo.criar_produto(mundo.ENTRADA + Vector3(-6.0 + (i % 24) * 0.5, 0.02 + (i / 96) * 0.43, 2.5 + (i / 24 % 4) * 0.5))
	_por(mundo.jogador, JOGADOR, d.jogador)
	mundo.paisagem.promover(Partida.patente())
	var saiu: Array = mundo.liberar_casa()
	if saiu[0] > 0:
		mudou.append("A casa agora fica na cerca. %s no lugar dela, e o preço inteiro voltou: %s" % ["1 peça estava" if saiu[0] == 1 else "%d peças estavam" % saiu[0], Dados.dinheiro(saiu[1])])
	mundo.jogador.trocar(1)      # ninguém abre a partida com o martelo na mão
	mundo.jogador.camera.rotation.x = d.olhar
	for i in d.vacas.size():     # a vaca que estava na mão em cima de um cercado entra nele, como ao soltar
		if d.vacas[i].na_mao:
			var c: Peca = mundo.cercado_em(mundo.vacas[i].global_position, mundo.vacas[i].raca)
			if c:
				mundo.prender_vaca(mundo.vacas[i], c)
	return mudou


## Partida de antes da 0.18, que não anotava os metros pagos: são os que passam dos grátis já usados e dos 2 tubos do começo.
static func _contar_metros(mundo: Node3D) -> void:
	var gratis: int = Dados.METROS_GRATIS - Partida.metros_gratis
	for t: String in ["esteira", "tubo", "rapida"]:
		var n: int = mundo.pecas.filter(func(p: Peca) -> bool: return p.tipo == t).size() - (2 if t == "tubo" else 0)
		var usa: int = clampi(gratis, 0, maxi(0, n)) if t in Dados.COM_METROS_GRATIS else 0
		gratis -= usa
		Partida.compradas[t] = maxi(0, n - usa)


## Partida de antes da versão 0.6: as encaixotadoras saem e o dinheiro delas volta; as caixas viram potes.
## Devolve quantos potes não couberam no caminhão.
static func _tirar_caixas(d: Dictionary) -> int:
	var potes := 0
	for q: Dictionary in d.produtos:
		potes += q.potes if q.get("potes", 1) > 1 else 0
	var enc: Array = d.pecas.filter(func(q: Dictionary) -> bool: return q.tipo == "encaixotadora")
	for i in enc.size():
		potes += int(enc[i].estoque)
		d.partida.saldo += roundf(3000.0 * pow(Dados.AUMENTO, i) * (Dados.SK_EQUIPAMENTOS if "lote" in d.partida.skills else 1.0))
	d.partida.compradas.erase("encaixotadora")
	d.produtos = d.produtos.filter(func(q: Dictionary) -> bool: return q.get("potes", 1) == 1)
	d.pecas = d.pecas.filter(func(q: Dictionary) -> bool: return q.tipo != "encaixotadora")
	for c: Dictionary in [d.caminhao] + d.pecas.filter(func(q: Dictionary) -> bool: return q.has("caminhao")).map(func(q: Dictionary) -> Dictionary: return q.caminhao):
		if not c.has("potes"):
			c.potes = c.caixas * 20 + c.avulsos
	var cabe: int = 0 if d.caminhao.fora else mini(potes, maxi(0, Dados.POTES_CAMINHAO - 1 - d.caminhao.potes))
	d.caminhao.potes += cabe
	return potes - cabe


static func _por_caminhao(c: Caminhao, d: Dictionary) -> void:
	c.recarregar(d.potes)
	_por(c, CAMINHAO, d)
	c.collision_layer = 0 if c.fora else 1


static func _mover(o: RigidBody3D, q: Dictionary) -> void:
	o.transform = q.onde
	o.linear_velocity = q.vel
	o.angular_velocity = q.vel_giro
