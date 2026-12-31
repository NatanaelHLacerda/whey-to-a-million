class_name Guardado
## O progresso do começo do jogo (a pasta prototipo), salvo sozinho neste computador. Um arquivo por jogador, com a mesma assinatura da fazenda.

const FORMATO := 1
const A_CADA_S := 5.0
## O que é salvo do jogo. O que está nos nós (jogador, vaca) vai à parte.
const CAMPOS := ["dinheiro", "vendido", "cargas", "potes", "potes_balcao", "ferramenta", "na_panela", "mexido", "tanque", "tem", "loja_aberta", "tempo",
	"diamantes", "ingrediente", "fim", "apertadas", "viagens", "metros", "potes_feitos", "renda", "sensibilidade"]


static func arquivo() -> String:
	return Salvo.caminho("corrida").get_basename() + "_comeco_%s.save" % Rede.jogador()


static func fotografar(j: Prototipo) -> Dictionary:
	var d := {"formato": FORMATO, "diario": j.diario.duplicate(true), "lugar": j.jogador.position, "giro": j.jogador.rotation.y,
		"vaca": j._volta if j.movendo else j._curral.transform}      # na corda, ela ainda não tem lugar novo
	for c: String in CAMPOS:
		var v = j.get(c)
		d[c] = v.duplicate(true) if v is Dictionary or v is Array else v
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
	var d := _abrir(arquivo())
	return d if not d.is_empty() else _abrir(arquivo() + ".copia")


static func _abrir(a: String) -> Dictionary:
	var d := Salvo.abrir_selo(FileAccess.get_file_as_bytes(a)) if FileAccess.file_exists(a) else {}
	return d if d.get("formato", 0) == FORMATO else {}


## Recomeçar: o que havia fica à parte, em um arquivo só.
static func apagar() -> void:
	var a := arquivo()
	if not ler().is_empty():
		DirAccess.rename_absolute(a if not _abrir(a).is_empty() else a + ".copia", a + ".antes")
	for fim: String in ["", ".copia", ".novo"]:
		if FileAccess.file_exists(a + fim):
			DirAccess.remove_absolute(a + fim)


## Os números, antes de as telas abrirem.
static func por(j: Prototipo, d: Dictionary) -> void:
	for c: String in CAMPOS:
		if d.has(c):
			j.set(c, d[c].duplicate(true) if d[c] is Dictionary or d[c] is Array else d[c])
	j.diario.assign(d.get("diario", []))
	j.jogador.position = Paisagem.fora_da_casa(d.lugar)
	j.jogador.rotation.y = d.giro
	j._curral.transform = d.vaca
