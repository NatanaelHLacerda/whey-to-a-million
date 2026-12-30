class_name Sala
extends Node
## Quem está nesta fazenda agora. Uma vez por segundo, conta ao servidor por onde este jogador andou
## e recebe o caminho dos outros. Também publica a fazenda do dono, para as visitas verem como ela está.

const GUARDA_MS := 2400        # quanto do caminho vai em cada notícia: sobra, para o caso de uma se perder
const LONGE_MAX_MS := 600_000

signal mudou                   # alguém chegou ou saiu

var mundo: Node3D
var gente := {}                # jogador -> Visitante
var dentro := false            # o servidor já me pôs na sala
var caiu := false
var tocando: Array = []        # quem está na campainha: [{jogador, nome}]
var endereco_voz := ""         # vazio enquanto não há com quem falar
var _linha := Linha.new()
var _ao_vivo := AoVivo.new()
var _sino := AudioStreamPlayer.new()
var _visita: bool
var _dono: String
var _passos: Array = []        # [ms, lugar, giro]
var _anota := 0
var _proxima := 0
var _publica := 0
var _publicando := false
var _ocupada := false
var _comecou := false
var _visto := 0                # última vez com o jogador diante da fazenda, fora do menu
var _ouviu := 0                # última resposta do servidor
var _desvio := 0.0             # hora do servidor menos a deste computador
var _ida := INF
var _v := 0                    # versão da fazenda que os outros veem, ou que eu estou vendo
var _marca := 0
var _atualizando := false
var _manda_fazenda := 0
var _fazenda_em := -10_000    # quando a fazenda chegou direto do dono pela última vez
var _fala := 0
var _vez := 0
var _falas: Array[int] = []    # esperam a anterior chegar a todos
var _fala_ate := 0

const FALA_MS := 1600          # os outros perguntam uma vez por segundo: menos que isto, uma fala passaria por cima da outra
const FALAS_MAX := 5


func _init(m: Node3D) -> void:
	mundo = m
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	add_child(_linha)
	add_child(_ao_vivo)
	_ao_vivo.andou.connect(func(j: String, l: Array) -> void:
		if gente.has(j):
			gente[j].ao_vivo(l, Time.get_ticks_msec()))
	_ao_vivo.fazenda.connect(_do_dono)
	_ao_vivo.ping_de.connect(func(j: String, ms: int) -> void:
		if gente.has(j):
			gente[j].ping = ms)
	_sino.stream = _ding_dong()
	add_child(_sino)
	_visita = mundo.visitando
	_dono = Rede.visita.jogador if _visita else Rede.jogador()
	if _visita:
		_v = Rede.visita.v
	else:
		Rede.mudou.connect(_ver_quem_sou)
	_vez = randi() % 1_000_000


## Apagou os dados ou usou o código de outro computador: a fazenda passa a ser a do novo jogador.
func _ver_quem_sou() -> void:
	if _dono != Rede.jogador():
		sair()
		_dono = Rede.jogador()
		_v = 0
		_marca = 0
		_publica = 0


## Quem tem nome recebe visitas. A fazenda só entra no ar depois que o dono aperta Continuar.
func _aberta() -> bool:
	return Rede.ligada() and Rede.nome != "" and _comecou and Time.get_ticks_msec() - _visto < LONGE_MAX_MS


func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec()
	if Partida.jogando:
		_comecou = true
		if mundo.hud.presente():
			_visto = t
	if t >= _anota:
		_anota = t + int(Dados.PASSO_S * 1000.0)
		_passos.append([t, mundo.jogador.global_position, mundo.jogador.rotation.y])
		while _passos[0][0] < t - GUARDA_MS:
			_passos.pop_front()
	if not _aberta():
		if dentro:
			sair()
		return
	if not _visita and t >= _publica and not _publicando:
		_publicar()
	if _falas and t >= _fala_ate and not _ocupada:
		_fala = _falas.pop_front()
		_vez += 1
		_fala_ate = t + FALA_MS
		_proxima = mini(_proxima, t)
	if t >= _proxima and not _ocupada and _v > 0:
		_trocar()
	if dentro and t - _ouviu > 12_000 and not caiu:
		caiu = true
		_esvaziar()
		mundo.hud.avisar("Sem internet: os outros não veem você agora")
	if dentro:
		_ao_vivo.passo(t, mundo.jogador.global_position, mundo.jogador.rotation.y)
		if not _visita and gente and t >= _manda_fazenda and _ao_vivo.ligado():
			_manda_fazenda = t + int(Dados.AO_VIVO_S * 1000.0)
			_ao_vivo.mandar_fazenda(Vivo.embalar(_agora().merged({"fat": roundi(Partida.faturamento), "modo": Partida.modo})))
	for v: Visitante in gente.values():
		v.andar(t + _desvio, t)


## O atraso com que este jogador aparece aqui, já escrito. "": ainda não dá para saber.
func atraso_de(v: Visitante) -> String:
	var t := float(Time.get_ticks_msec())
	return Visitante.texto_atraso(v.atraso_ms(t, _ao_vivo.ping()), v.vivo(t))


# ------------------------------------------------------------------ a minha fazenda no ar

func _retrato() -> Dictionary:
	var vacas := []
	for i in mundo.pecas.size():
		for v: Vaca in mundo.pecas[i].vacas:
			vacas.append_array([i, Dados.RACAS.keys().find(v.raca)])
	return {"planta": mundo.planta(), "vacas": vacas, "skills": Partida.skills_na_rede(Rede.sem_manutencao), "missao": Partida.missao}


## O que a visita vê: a fazenda e a produção como está agora.
func _agora() -> Dictionary:
	return _retrato().merged({"vivo": Vivo.fotografar(mundo)})


func _publicar() -> void:
	var t := Time.get_ticks_msec()
	_publica = t + int((Dados.PUBLICAR_VISITA_S if gente else Dados.PUBLICAR_S) * 1000.0)
	var d := _agora()
	var marca := hash([d, Rede.porta, Partida.patente(), Partida.modo, t / 900_000])      # parada e sem mudança, só a cada 15 minutos
	if marca == _marca or d.planta.is_empty():
		return
	_publicando = true
	if await _enviar(d) == "":
		_marca = marca
	else:
		_publica = Time.get_ticks_msec() + 20_000
	_publicando = false


func _corpo(d: Dictionary) -> Dictionary:
	var c := d.merged({"chave": Rede.chave, "versao": Rede.versao(), "aberta": true, "fat": roundi(Partida.faturamento), "porta": Rede.porta})
	if Partida.modo != "":
		c.modo = Partida.modo
	if Rede.porta == 2 and not Rede.senha_foi:
		c.senha = Rede.senha_porta
	return c


## O dono vai sair: as visitas ficam com a fazenda como ele a deixou. Quem espera a resposta é Rede, que continua depois desta tela.
func despedir() -> void:
	if _visita or not _aberta() or Rede.parada():
		return
	var ate := Time.get_ticks_msec() + 3000
	while _publicando and Time.get_ticks_msec() < ate:      # senão a notícia antiga chegaria depois
		await get_tree().process_frame
	var d := _agora()
	if not d.planta.is_empty():
		_publicando = true
		Rede.despedida(_corpo(d))


func _enviar(d: Dictionary) -> String:
	var c := _corpo(d)
	var r := await Rede._pedir("/fazenda", c)
	if r.codigo == 400 and c.has("vivo"):      # a produção não passou na conferência: a fazenda abre sem ela
		c.erase("vivo")
		r = await Rede._pedir("/fazenda", c)
	if r.codigo == 200:
		_v = int(r.dados.v)
		if c.has("senha") and c.senha == Rede.senha_porta:
			Rede.senha_foi = true
			Rede.gravar()
		return ""
	if r.codigo == 409 and not c.has("senha"):      # o servidor perdeu a senha: vai de novo na próxima
		Rede.senha_foi = false
	return Rede.ou_erro(r, "Sem internet: não consegui abrir a fazenda").erro


## Quando o dono muda a porta: diz na hora se deu certo.
func publicar_agora() -> String:
	while _publicando:      # senão a notícia antiga poderia chegar depois e abrir a porta
		await get_tree().process_frame
	var d := _agora()
	if d.planta.is_empty():      # vai junto com a primeira peça
		return ""
	_publicando = true
	var e := await _enviar(d)
	_publicando = false
	return e


# ------------------------------------------------------------------ ao vivo

func _trocar() -> void:
	_ocupada = true
	var t := Time.get_ticks_msec()
	var passos := []
	for p: Array in _passos:
		passos.append_array([t - p[0], roundi(p[1].x * 100.0), roundi(p[1].y * 100.0), roundi(p[1].z * 100.0), posmod(roundi(rad_to_deg(p[2])), 360)])
	var r := await _linha.pedir("/sala", {"chave": Rede.chave, "dono": _dono, "passos": passos, "cara": Rede.cara, "fala": _fala, "vez": _vez, "v": 0 if _visita else _v, "porta": 0 if _visita else Rede.porta})
	_ocupada = false
	var fim := Time.get_ticks_msec()
	if not _aberta():
		return
	if r.codigo == 200:
		var ida := fim - t
		if ida <= _ida * 1.3:      # as respostas rápidas acertam melhor o relógio
			_ida = minf(ida, _ida) if dentro else float(ida)
			var novo: float = r.dados.agora - (t + fim) / 2.0
			_desvio = novo if not dentro else lerpf(_desvio, novo, 0.2)
		dentro = true
		caiu = false
		endereco_voz = r.dados.get("voz", "")
		var ao: Dictionary = r.dados.get("ao_vivo", {})
		_ao_vivo.usar(str(ao.get("onde", "")), str(ao.get("ficha", "")))
		_ouviu = fim
		_proxima = maxi(t + int(float(r.dados.espera) * 1000.0), fim + 50)
		_receber(r.dados.gente, fim + _desvio)
		if not _visita:
			_campainha(r.dados.get("toca", []))
			if not Rede.soube_porta:
				Rede.soube_porta = true
				Rede.gravar()
				mundo.hud.avisar("A sua fazenda está aberta para visitas. Para pôr campainha ou senha: tecla V")
		if _visita and int(r.dados.v) > _v:
			if fim - _fazenda_em < 3000:      # a que veio direto do dono é mais nova que a guardada no servidor
				_v = int(r.dados.v)
			else:
				_atualizar()
	elif r.codigo in [403, 404, 409] and _visita:
		mundo.hud.fim_da_visita(r.dados.get("erro", "A visita acabou"))
		_proxima = fim + 3_600_000
	else:
		if r.codigo == 404:      # o servidor não tem a minha fazenda: publica de novo
			_marca = 0
			_publica = 0
		_proxima = fim + 4000


func _receber(lista: Array, agora: float) -> void:
	var antes := gente.keys()
	for p: Dictionary in lista:
		var v: Visitante = gente.get(p.jogador)
		if not v:
			v = Visitante.criar(mundo, p.nome, int(p.cara), p.jogador == _dono)
			v.vez = int(p.vez)
			gente[p.jogador] = v
			if p.jogador != _dono:
				mundo.hud.avisar(p.nome + (" chegou" if _visita else " veio visitar a sua fazenda!"))
			if not _visita:
				Registro.anotar("recebeu")      # sem dizer quem: a outra pessoa pode não ter aceitado
				_publica = 0      # que a visita veja a fazenda como está agora
		antes.erase(p.jogador)
		v.cara = int(p.cara)
		v.chegar(p.t, p.passos, agora)
		if int(p.vez) != v.vez:
			v.vez = int(p.vez)
			v.falar(int(p.fala))
			mundo.hud.ouvir(p.nome, int(p.fala))
	for j: String in antes:
		mundo.hud.avisar(gente[j].nome + " foi embora")
		gente[j].queue_free()
		gente.erase(j)
	mudou.emit()


## O dono mexeu na fábrica: busca a fazenda de novo e troca só o que mudou.
func _atualizar() -> void:
	if _atualizando:
		return
	_atualizando = true
	var d := await Rede.ver_fazenda(_dono)
	_atualizando = false
	if d.has("planta"):
		_v = d.v
		mundo.aplicar_fazenda(d)


func _do_dono(d: Dictionary) -> void:
	if not _visita or not dentro:
		return
	var certa := Vivo.desembalar(d)
	if certa.is_empty():
		return
	_fazenda_em = Time.get_ticks_msec()
	mundo.aplicar_ao_vivo(certa)


func _campainha(lista: Array) -> void:
	var antes := tocando.map(func(p: Dictionary) -> String: return p.jogador)
	tocando = lista
	if lista.any(func(p: Dictionary) -> bool: return p.jogador not in antes):
		_sino.play()


## A resposta do dono para quem tocou primeiro.
func atender(deixa: bool) -> void:
	if tocando.is_empty():
		return
	var p: Dictionary = tocando.pop_front()
	var r := await Rede._pedir("/atender", {"chave": Rede.chave, "jogador": p.jogador, "deixa": deixa})
	if r.codigo != 200:
		mundo.hud.avisar(r.dados.get("erro", "Sem internet: não consegui abrir a porta"))
	elif deixa:
		mundo.hud.avisar("Você abriu a porta para " + p.nome)


## Ding-dong, feito aqui mesmo: duas notas que somem devagar.
static func _ding_dong() -> AudioStreamWAV:
	var taxa := 22050
	var b := PackedByteArray()
	b.resize(int(taxa * 1.5) * 2)
	for i in b.size() / 2:
		var t := i / float(taxa)
		var s := 0.0
		for n: Array in [[0.0, 659.3], [0.42, 523.3]]:
			if t >= n[0]:
				var h: float = t - n[0]
				s += exp(-h * 4.0) * minf(1.0, h * 200.0) * (sin(TAU * n[1] * h) + 0.35 * sin(TAU * n[1] * 2.76 * h))
		b.encode_s16(i * 2, int(clampf(s * 0.3, -1.0, 1.0) * 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = taxa
	w.data = b
	return w


func dono() -> String:
	return _dono


func silenciar(jogador: String, nome: String, cala: bool) -> void:
	if cala:
		Rede.mudos[jogador] = nome
		if gente.has(jogador):
			gente[jogador].boca.calar()
	else:
		Rede.mudos.erase(jogador)
	Rede.gravar()
	mundo.voz.apresentar()
	mudou.emit()


func falar(n: int) -> void:
	if _falas.size() >= FALAS_MAX:
		return
	_falas.append(n)
	Registro.anotar("chat", {"k": str(n)})
	mundo.hud.ouvir("Você", n)


func sair() -> void:
	_ao_vivo.fechar()
	if dentro:
		Rede._pedir("/sala", {"chave": Rede.chave, "dono": _dono, "sair": true})
	dentro = false
	tocando = []
	_esvaziar()


func _esvaziar() -> void:
	for v: Visitante in gente.values():
		v.queue_free()
	gente.clear()
	mudou.emit()
