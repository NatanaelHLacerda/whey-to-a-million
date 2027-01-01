class_name Salvo
## A assinatura dos arquivos salvos e onde eles ficam. Quem salva a fazenda é prototipo/guardado.gd.
## As fazendas do Speed run e do Modo livre, que saíram do jogo, nunca são apagadas nem mudadas: só acompanham o dono quando ele entra na conta.

const FORMATO := 2
# Assinatura: um arquivo alterado por fora não abre. Só atrapalha: quem desmontar o jogo acha a chave.
const SELO := "4b4fc1669edb040790f885f576f4c51faed7243d4274da3447b5d927356742ec"

static var arquivo := "user://partida.save"


## O arquivo da fazenda antiga: a do Speed run ou a do Modo livre, que saíram do jogo. O da fazenda de hoje tem o mesmo começo.
static func caminho(modo: String) -> String:
	return arquivo.get_basename().trim_suffix("_livre") + ("_livre." if modo == "livre" else ".") + arquivo.get_extension()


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


static func do_disco(caminho: String) -> PackedByteArray:
	for c: String in [caminho, caminho + ".copia"]:
		if not _abrir(c).is_empty():
			return FileAccess.get_file_as_bytes(c)
	return PackedByteArray()


## Vazio se o arquivo não existe, está incompleto ou foi alterado.
static func _abrir(caminho: String) -> Dictionary:
	var d := abrir_selo(FileAccess.get_file_as_bytes(caminho)) if FileAccess.file_exists(caminho) else {}
	return d if d.get("formato", 0) == FORMATO else {}


## O que a fazenda antiga tinha, para a pessoa reconhecer. Vazio se não há.
static func resumo(onde: String) -> Dictionary:
	var d := abrir_selo(do_disco(onde))
	return {} if d.is_empty() else {"tempo": float(d.partida.tempo), "fat": float(d.partida.faturamento)}
