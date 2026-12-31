class_name Guardado
## O progresso do começo do jogo (a pasta prototipo), salvo sozinho neste computador. Um arquivo por jogador, com a mesma assinatura da fazenda.
## As compras são refeitas em silêncio, na mesma ordem. Depois, cada número e cada lugar volta a ser o que era.

const FORMATO := 2
const A_CADA_S := 5.0
## O que é salvo de cada parte. O que está nos nós (lugares, vacas, linhas) vai à parte.
const CAMPOS := ["dinheiro", "vendido", "cargas", "capim", "na_caixa", "no_balcao", "ferramenta", "na_panela", "mexido", "tanque", "loja_aberta", "tempo",
	"diamantes", "ingrediente", "fim", "partiu", "apertadas", "viagens", "metros", "potes_feitos", "ocioso", "renda", "sensibilidade", "guardados", "sem_vaca", "diario"]
const PARTES := {
	"e2": ["ovos_ninho", "ovos_cesta", "ovos_panela", "ovos_usados", "carga", "caminhao", "entregas", "_saidas", "no_palete", "carga_auto", "_automatica", "_carrega", "_choca", "_s", "_fora", "mudou", "lado_da_vaca"],
	"linhas": ["leite", "ovos", "gratis", "do_curral", "lotes", "_vieram", "dobrou", "feitos", "_firme", "_choca", "lote_auto", "metros", "vira", "nivel", "somar", "_ultima"],
	"milho": ["graos", "primeiro", "cocho", "feitos", "total", "pronto", "_nutrida", "_po", "_firme", "_fase"],
	"exporta": ["ofertas", "ativas", "no_prazo", "atrasadas", "pronto"]}
## De cada linha, o que não é desenho.
const DA_LINHA := ["tipo", "de", "sai", "para", "pontos", "pago", "livres", "id", "ini", "fim", "frente", "opcoes"]


static func arquivo() -> String:
	return _nome("_comeco2_")


## O das versões até a 0.38.0, que paravam na ordenhadeira. É lido uma vez e nunca é mudado: a versão antiga continua abrindo.
static func arquivo_antigo() -> String:
	return _nome("_comeco_")


static func _nome(meio: String) -> String:
	return Salvo.caminho("corrida").get_basename() + "%s%s.save" % [meio, Rede.jogador()]


static func _copia(v: Variant) -> Variant:
	return v.duplicate(true) if v is Dictionary or v is Array else v


static func _tirar(de: Object, campos: Array) -> Dictionary:
	var d := {}
	for c: String in campos:
		d[c] = _copia(de.get(c))
	return d


static func _devolver(em: Object, campos: Array, d: Dictionary) -> void:
	for c: String in campos:
		if not d.has(c):
			continue
		if d[c] is Array:
			(em.get(c) as Array).assign(_copia(d[c]))      # as listas têm tipo
		else:
			em.set(c, _copia(d[c]))


static func fotografar(j: Prototipo) -> Dictionary:
	var d := _tirar(j, CAMPOS)
	d.merge({"formato": FORMATO, "tem": j.tem.keys(), "lugar": j.jogador.position, "giro": j.jogador.rotation.y, "vaca": j._curral.transform, "pecas": {}})
	for p: String in PARTES:
		d[p] = _tirar(j.get(p), PARTES[p])
	if j.e2.casa_das_galinhas():
		d.galinheiro = j.e2.casa_das_galinhas().transform
	if j.e2.envase():
		d.envasadora = j.e2.envase().transform
	for q: String in j.linhas.pecas:
		d.pecas[q] = j.linhas.pecas[q].transform
	if j.movendo and not j.pondo:      # na mão, ainda não tem lugar novo
		if j.levando in ["vaca", "galinheiro", "envasadora"]:
			d[j.levando] = j._volta
		else:
			d.pecas[j.levando] = j._volta
	d.vacas = j.linhas.vacas.duplicate()
	d.prefere = j.linhas.fluxo.prefere.duplicate()
	d.sorte = j.exporta._sorte.state
	d.ligacoes = j.linhas.linhas.map(func(l: Dictionary) -> Dictionary:
		var so := {}
		for c: String in DA_LINHA:
			if l.has(c):
				so[c] = _copia(l[c])
		return so)
	return d


## O arquivo novo só toma o lugar do anterior depois de pronto, e o anterior fica como cópia. Falso se não deu.
static func gravar(j: Prototipo) -> bool:
	var a := arquivo()
	var f := FileAccess.open(a + ".novo", FileAccess.WRITE)
	if not f:
		return false
	f.store_buffer(Salvo.selar(fotografar(j)))
	f.flush()
	var erro := f.get_error()
	f.close()
	if erro != OK or _abrir(a + ".novo").is_empty():
		return false
	if not _abrir(a).is_empty():
		DirAccess.rename_absolute(a, a + ".copia")
	return DirAccess.rename_absolute(a + ".novo", a) == OK


static func ler() -> Dictionary:
	for a: String in [arquivo(), arquivo() + ".copia"]:
		var d := _abrir(a)
		if not d.is_empty():
			return d
	if FileAccess.file_exists(arquivo() + ".antes"):      # já recomeçou nesta versão: o antigo não volta
		return {}
	for a: String in [arquivo_antigo(), arquivo_antigo() + ".copia"]:
		var d := _abrir(a, 1)
		if not d.is_empty():
			return _converter(d)
	return {}


static func _abrir(a: String, formato := FORMATO) -> Dictionary:
	var d := Salvo.abrir_selo(FileAccess.get_file_as_bytes(a)) if FileAccess.file_exists(a) else {}
	return d if d.get("formato", 0) == formato else {}


## Até a 0.38.0 os potes eram só um número, e "fim" era a ordenhadeira.
static func _converter(d: Dictionary) -> Dictionary:
	var potes := func(n: int) -> Array:
		var l := []
		for i in n:
			l.append({"ovo": false, "auto": false, "valor": Prototipo.WHEY})
		return l
	d.na_caixa = potes.call(d.get("potes", 0))
	d.no_balcao = potes.call(d.get("potes_balcao", 0))
	d.tem = (d.get("tem", {}) as Dictionary).keys()
	d.fim = false
	d.formato = FORMATO
	return d


## Recomeçar: o que havia fica à parte, em um arquivo só.
static func apagar() -> void:
	var a := arquivo()
	var d := ler()
	if not d.is_empty():
		var f := FileAccess.open(a + ".antes", FileAccess.WRITE)
		if not f:
			return
		f.store_buffer(Salvo.selar(d))
		f.close()
	for fim: String in ["", ".copia", ".novo"]:
		if FileAccess.file_exists(a + fim):
			DirAccess.remove_absolute(a + fim)


## Os números, antes de as telas abrirem.
static func por(j: Prototipo, d: Dictionary) -> void:
	_devolver(j, CAMPOS, d)
	j.jogador.position = Paisagem.fora_da_casa(d.lugar)
	j.jogador.rotation.y = d.giro


## As compras, os lugares e as ligações, com as telas e as partes já na cena.
static func montar(j: Prototipo, d: Dictionary) -> void:
	j.preparando = true
	j.e2.lado_da_vaca = d.get("e2", {}).get("lado_da_vaca", 0.0)
	j._curral.transform = d.vaca
	for id: String in d.tem:
		j._montar(id)
	_devolver(j, CAMPOS, d)      # montar mexe em alguns números
	for p: String in PARTES:
		_devolver(j.get(p), PARTES[p], d.get(p, {}))
	if d.has("galinheiro"):
		j.e2.casa_das_galinhas().transform = d.galinheiro
	if d.has("envasadora"):
		j.e2.por_envase(d.envasadora)
		j.e2._mostrar_palete()
	var li := j.linhas
	for q: String in d.get("pecas", {}):
		li.pecas[q].transform = d.pecas[q]
	for q: String in d.get("vacas", {}):
		while li.vacas[q] < d.vacas[q]:
			li._por_no_curral(q)
	li.fluxo.prefere = d.get("prefere", {}).duplicate()
	if d.has("sorte"):
		j.exporta._sorte.state = d.sorte
	li.linhas.clear()
	for l: Dictionary in d.get("ligacoes", []):
		var nova := l.duplicate(true)
		nova.merge({"nos": [], "partes": []})
		li.linhas.append(nova)
	if j.sem_vaca:
		j._curral.visible = false
		j._curral_corpo.collision_layer = 0
	if j.e2.caminhao != "":
		j.e2._carro_corpo.collision_layer = 1 if j.e2.caminhao == "parada" else 0
		j.e2._por_na_rota()
		j.e2._mostrar_carga()
	j.preparando = false
	li._desenhar_todas()
