extends Node
## O começo do lançador. Se o site já entregou um lançador mais novo que o instalado, é ele que abre. Este arquivo é o único que
## só muda com o instalador: por isso faz pouco. Se o novo não abrir duas vezes, é posto de lado e volta o que veio instalado.

const NOVO := "user://lancador.pck"
const FICHA := "user://lancador.json"      # versao, sha256 e tentou, que o lançador zera quando abre direito


func _ready() -> void:
	var versao := int(str(ProjectSettings.get_setting("application/config/version")))
	var d := _ler()
	if FileAccess.file_exists(NOVO) and int(d.get("versao", 0)) > versao:
		if FileAccess.get_sha256(NOVO) != str(d.get("sha256", "")):      # estragou no disco: é baixado de novo
			_recusar(0)
		elif int(d.get("tentou", 0)) >= 2:
			_recusar(int(d.versao))
		else:
			d.tentou = int(d.get("tentou", 0)) + 1
			_gravar(d)
			if ProjectSettings.load_resource_pack(NOVO):
				versao = int(d.versao)
	Engine.set_meta("lancador", versao)
	print("lancador: versao ", versao)
	get_tree().change_scene_to_file.call_deferred("res://lancador.tscn")


## ruim: a versão que não abre. Ela não é baixada de novo, só uma mais nova.
func _recusar(ruim: int) -> void:
	DirAccess.remove_absolute(NOVO)
	_gravar({"versao": 0, "ruim": ruim})


func _ler() -> Dictionary:
	var j := JSON.new()
	if FileAccess.file_exists(FICHA) and j.parse(FileAccess.get_file_as_string(FICHA)) == OK and j.data is Dictionary:
		return j.data
	return {}


func _gravar(d: Dictionary) -> void:
	var f := FileAccess.open(FICHA, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
