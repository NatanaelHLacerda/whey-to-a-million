extends Node
## Testes automáticos das regras do GDD.
## Rodar tudo:     godot --headless --fixed-fps 60 res://testes/teste.tscn
## Rodar um grupo: godot --headless --fixed-fps 60 res://testes/teste.tscn -- economia
## Grupos: som, registro, casa, semquebra, quadrados, mira, leite, ausente, economia, manual, linha, terreno, falhas, cronometro, compra, curvas, skills, quedas, docas, salvamento, reabrir, alimentador, rapida, caminhoes, brechas, duplas, missoes, ranking, visitas, vizinha, consertos, janelas, codigo, conta, contas, nuvem, modos, modosnuvem, voz
## Os grupos registro, ranking, visitas, vizinha, codigo, conta, contas, nuvem, modosnuvem e voz sobem o servidor local: precisam de Python com boto3, moto e websockets (variável PYTHON, se não for python3).

var _falhas := 0
var _total := 0
var m: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var grupos := {"prototipo": _prototipo, "ceu": _ceu_novo, "som": _som, "agrupado": _agrupado, "qualidade": _qualidade, "registro": _registro, "aovivo": _ao_vivo, "economia": _economia, "manual": _primeira_venda, "mouse": _mouse, "canos": _canos, "cruzamento": _cruzamento, "ponta": _ponta_na_entrada, "lotes": _lotes, "encaixes": _encaixes, "linha": _linha_automatica, "terreno": _limites, "falhas": _falhas_e_meta, "atualizar": _atualizar, "vista": _vista, "longe": _longe, "menu": _menu, "porta": _porta, "cronometro": _cronometro, "compra": _compra, "curvas": _curvas, "skills": _skills, "quedas": _quedas, "docas": _docas, "salvamento": _salvamento, "reabrir": _reabrir_e_produzir, "alimentador": _alimentador, "rapida": _rapida, "caminhoes": _caminhoes, "brechas": _brechas, "duplas": _duplas, "missoes": _missoes, "ranking": _ranking, "visitas": _visitas, "vizinha": _vizinha, "voz": _voz, "consertos": _consertos, "janelas": _janelas, "codigo": _codigo, "conta": _conta, "contas": _contas, "nuvem": _nuvem, "modos": _modos, "modosnuvem": _modos_na_conta, "ausente": _ausente, "leite": _leite, "mira": _mira, "quadrados": _quadrados, "semquebra": _sem_quebra, "casa": _casa_na_cerca, "mapa": _mini_mapa, "porta_casa": _por_dentro_da_casa, "praca": _pracinha}
	Salvo.arquivo = "user://teste_%d.save" % OS.get_process_id()      # nunca toca na partida de verdade
	Rede.servidor = ""
	Rede.exige_conta = false      # o grupo da conta liga
	Rede.arquivo = "user://teste_%d.cfg" % OS.get_process_id()
	Rede.pasta = "user://teste_%d_enviar" % OS.get_process_id()
	Rede.conta_em = "user://teste_%d_conta.json" % OS.get_process_id()
	Rede.carregar()
	var pedidos := OS.get_cmdline_user_args()
	for g: String in grupos:
		if pedidos.is_empty() or g in pedidos:
			await grupos[g].call()
	if is_instance_valid(m):
		m.free()
	Salvo.apagar()
	print("\n%d de %d verificações passaram" % [_total - _falhas, _total])
	get_tree().quit(1 if _falhas else 0)


func ok(cond: bool, nome: String) -> void:
	_total += 1
	if not cond:
		_falhas += 1
	print(("  ok     " if cond else "  FALHOU ") + nome)


func perto(a: float, b: float, tol: float, nome: String) -> void:
	ok(absf(a - b) <= tol, "%s (esperado %s, veio %s)" % [nome, b, snappedf(a, 0.01)])


func passos(seg: float) -> void:
	for i in roundi(seg * 60.0):
		await get_tree().physics_frame


## sem_leite: a vaca do começo sai da plataforma, para a fábrica ficar parada enquanto se testa outra coisa.
func novo_mundo(sem_leite := false) -> void:
	if is_instance_valid(m):
		m.free()
	Salvo.apagar()
	_abrir_jogo()
	m.hud.continuar()
	if sem_leite:
		m.soltar_vaca(m.vacas[0])
		m.vacas[0].position = m.ENTRADA
	await passos(0.1)


var _modo_dos_testes := "corrida"      # o que a pessoa escolheria na tela de início. O grupo dos modos escolhe ele mesmo


func _abrir_jogo() -> void:
	if Rede.sabe_modos and Rede.modo == "" and Rede.visita.is_empty():
		Rede.modo = _modo_dos_testes
	m = load("res://principal.tscn").instantiate()
	add_child(m)


## Fecha e abre o jogo. Ele volta em pausa, na tela inicial.
func _reabrir(salvar := true) -> void:
	if salvar:
		m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	m.free()
	_abrir_jogo()


func _economia() -> void:
	print("Economia")
	Partida.reiniciar()
	perto(Partida.saldo, 4000, 0, "saldo inicial: os $ 7.000 menos o posto, que já vem montado")
	perto(Partida.preco("posto"), 3150, 0, "o posto do começo conta no aumento de 5%")
	perto(Partida.preco("cercado"), 2300, 0, "primeiro cercado no preço de tabela")
	Partida.comprar("cercado")
	perto(Partida.preco("cercado"), 2415, 0, "segundo cercado custa 5% a mais")
	perto(Partida.preco("gir"), 800, 0, "cada tipo tem seu próprio aumento")
	perto(Partida.preco_metros("esteira", 25), 1000, 0, "20 m grátis, depois $ 200 por metro")
	Partida.saldo = -10
	ok(not Partida.comprar("gir"), "saldo negativo bloqueia compra")
	Partida.vender(20)
	perto(Partida.faturamento, 2600, 0, "20 potes faturam $ 2.600")
	perto(Partida.saldo, -10 + 2600 - 100, 0, "frete de $ 100 sai do saldo, não do faturamento")
	Partida.reiniciar()
	var hora := Partida.hora()
	Rede.desvio += 60.0
	perto(fposmod(Partida.hora() - hora, 24.0), 1.0, 0.01, "1 minuto real = 1 hora no jogo")
	Rede.desvio -= 60.0
	ok(Dados.dinheiro(-1234567) == "-$\u00a01.234.567", "formato do dinheiro, com o $ preso ao número")
	await get_tree().physics_frame


func _primeira_venda() -> void:
	print("Começo manual")
	await novo_mundo()
	ok(m.vacas[0].cercado == m.pecas[0], "a primeira vaca já começa na plataforma")
	await novo_mundo(true)
	var v: Vaca = m.vacas[0]
	await passos(3)
	perto(v.leite, 0, 0, "vaca fora do cercado não dá leite")
	var j: Jogador = m.jogador
	j.pegar(v)
	v.global_position = Vector3(0.5, 0.8, 11.5)
	j.largar()
	ok(v.cercado == m.pecas[0], "vaca solta dentro do cercado fica presa")
	await passos(5)
	perto(v.leite, 0, 0.5, "o posto do começo tira o leite sozinho")
	ok(m.pecas[4].descricao() == "Posto de coleta: tirando 5 L por segundo de 1 vaca", "a tela mostra o posto coletando (%s)" % m.pecas[4].descricao())
	ok(m.pecas[1].descricao() == "Receptor: 25 L de leite   •   +5 L por segundo   •   cada pote usa 150 L", "o receptor mostra o leite que está juntando (%s)" % m.pecas[1].descricao())
	ok("esperando 150 L" in m.pecas[2].descricao() and m.pecas[2].luz == Peca.Luz.TRABALHA, "a máquina espera juntar o leite de 1 pote, com a luz verde")
	var antes := Partida.saldo
	await passos(10)
	perto(antes - Partida.saldo, 7, 0.2, "50 L custam $ 2 de ração e $ 5 de ordenha")
	ok(Partida.custo_min("Ordenha") > 20.0 and is_equal_approx(Partida.custo_min("Ordenha") / Partida.custo_min("Ração"), 2.5), "a tela mostra quanto a ordenha e a ração tiram do saldo por minuto")
	await passos(30)
	perto(m.pecas[1].estoque, 75, 1.5, "o leite que virou whey saiu do contador: 225 L entraram, 150 foram usados")
	ok(m.produtos.size() == 1, "1 vaca enche o primeiro pote em menos de 1 minuto (%d)" % m.produtos.size())
	var posto: Peca = m.pecas[4]
	var receptor: Peca = m.pecas[1]
	m.retirar(posto)
	v.leite = 0.0
	var racao: float = m.pecas[0].racao
	await passos(12)
	ok(v.leite == 0.0 and m.pecas[0].racao == racao, "sem o tubo até um posto, a plataforma não ordenha nem gasta ração")
	ok(m.gargalo() == "encaixe" and m.pecas[0].luz == Peca.Luz.SOLTA, "e o gargalo mostra o encaixe")
	ok(m.pecas[0].descricao() == "Plataforma de ordenha sem operar: ligue a SAÍDA a um posto de coleta", "ela diz o que falta (%s)" % m.pecas[0].descricao())
	ok(m.pecas[1].descricao() == "Receptor sem operar: ligue a ENTRADA a um posto", "o receptor avisa o que falta (%s)" % m.pecas[1].descricao())
	m.fixar(posto, Vector2i(0, 6), 0)
	m.retirar(receptor)
	await passos(12)
	perto(v.leite, 50, 0.01, "com o posto esperando, a vaca guarda até 50 L")
	ok(m.gargalo() == "coleta", "e o gargalo mostra a coleta")
	m.fixar(receptor, Vector2i(0, 4), 0)
	var longe: Peca = m.colocar("posto", Vector2i(30, 30), 0)
	ok(longe.falta == "ligue a ENTRADA a uma plataforma de ordenha e a SAÍDA a um receptor", "posto solto pede os dois encaixes")
	m.colocar("cercado", Vector2i(29, 32), 0)
	m.colocar("receptor", Vector2i(30, 28), 0)
	ok("nenhuma vaca" in longe.descricao(), "posto ligado a uma plataforma vazia avisa (%s)" % longe.descricao())
	if m.produtos.is_empty():
		return
	await _vender_a_mao(m.produtos[0])
	ok(m.caminhao.potes == 1, "pote levado à mão entra no caminhão")
	antes = Partida.saldo
	ok(m.caminhao.despachar(), "caminhão despachado antes de encher")
	perto(Partida.saldo - antes, 30, 0.01, "1 pote: $ 130 menos $ 100 de frete")
	await passos(29)
	ok(m.caminhao.fora, "caminhão ainda fora aos 29 s")
	await passos(1.2)
	ok(not m.caminhao.fora, "caminhão volta em 30 s")
	# 100 potes enchem a viagem, também à mão
	m.caminhao.recarregar(98)
	m.criar_produto(Vector3(-2, 1.6, -9))
	await passos(1.5)
	ok(m.caminhao.potes == 99 and not m.caminhao.fora, "com 99 potes, ainda espera")
	m.criar_produto(Vector3(-1, 1.6, -9))
	await passos(1.5)
	ok(m.caminhao.fora and Partida.potes_vendidos == 101, "sai sozinho com 100 potes")


func _vender_a_mao(p: Produto) -> void:
	m.jogador.pegar(p)
	p.global_position = Vector3(0, 1.6, -9)
	m.jogador.largar()
	await passos(0.5)


## Só opera a máquina com ENTRADA e SAÍDA encaixadas.
func _encaixes() -> void:
	print("Encaixes")
	await novo_mundo()
	ok(m.pecas.all(func(q: Peca) -> bool: return q.falta == ""), "a fábrica do começo vem toda encaixada")
	m.prender_vaca(m.vacas[0], m.pecas[0])
	await passos(35)
	# máquina virada: entrada e saída trocadas
	var maq: Peca = m.pecas[2]
	m.retirar(maq)
	m.fixar(maq, Vector2i(0, 1), 2)
	ok(maq.falta == "ligue a ENTRADA a um receptor e a SAÍDA a uma embaladora", "máquina virada ao contrário não liga (%s)" % maq.falta)
	var rec: Peca = m.pecas[1]
	var litros := rec.estoque
	var saldo := Partida.saldo
	var potes: int = m.produtos.size()
	await passos(40)
	ok(m.pecas.filter(func(q: Peca) -> bool: return q.luz == Peca.Luz.SOLTA).size() == 3, "receptor, máquina e embaladora ficam com a luz de SEM ENCAIXE")
	perto(rec.estoque, litros, 0.01, "nada entra nem sai do receptor desligado")
	ok(m.produtos.size() == potes and Partida.saldo > saldo - 3.0, "nenhum pote sai, e a coleta não cobra salário")
	ok("receptor, que está sem encaixe" in m.pecas.filter(func(q: Peca) -> bool: return q.tipo == "posto")[0].descricao(), "o posto diz por que espera")
	m.retirar(maq)
	m.fixar(maq, Vector2i(0, 1), 0)
	await passos(40)
	ok(m.pecas.all(func(q: Peca) -> bool: return q.falta == "") and m.produtos.size() > potes, "desvirando, volta a operar")
	# a mesma linha nos quatro giros, e o bocal desenhado no lugar em que ele liga
	for g in 4:
		await novo_mundo()
		var linha: Array[Peca] = []
		var ponta := Vector2(20, 20)      # canto de trás do posto; cada peça começa onde a anterior termina
		var f := Vector2(0, -1).rotated(g * PI / 2.0).round()
		var l := -f.orthogonal().round()
		for t: String in ["cercado", "posto", "receptor", "maquina", "embaladora"]:
			var tam: Vector2i = Dados.PECAS[t].tam
			var a := ponta - (l if t == "cercado" else Vector2.ZERO)      # 3 m de largura, com a saída no meio
			var b := a + f * tam.y + l * tam.x
			linha.append(m.colocar(t, Vector2i(a.min(b).round()), g))
			ponta += f * tam.y
		ok(linha.all(func(q: Peca) -> bool: return q.falta == ""), "linha encostada liga no giro %d %s" % [g, linha.map(func(q: Peca) -> String: return q.falta)])
		var certo := true
		for q in linha:
			for e in q.encaixes():
				var d := q.to_local(Vector3(e.fora.x + 0.5, 0, e.fora.y + 0.5))
				var tam: Vector2i = Dados.PECAS[q.tipo].tam
				certo = certo and absf(d.z - (-1.0 if e.sai else 1.0) * (tam.y / 2.0 + 0.5)) < 0.01 and absf(d.x - Peca.coluna(q.tipo)) < 0.01 and q.area().has_point(e.dentro) and not q.area().has_point(e.fora)
		ok(certo and linha.all(func(q: Peca) -> bool: return q.encaixes().size() == Dados.ENCAIXES[q.tipo].size()), "uma saída na frente e uma entrada atrás no giro %d" % g)
	# duas máquinas lado a lado: um tubo só reparte o leite e outro junta o whey
	await novo_mundo()
	m.retirar(m.pecas[3])
	m.retirar(m.pecas[2])
	m.colocar("maquina", Vector2i(-1, 0), 0)
	m.colocar("maquina", Vector2i(1, 0), 0)
	var emb2: Peca = m.colocar("embaladora", Vector2i(0, -3), 0)
	ok(m.pecas.filter(func(q: Peca) -> bool: return q.tipo == "maquina" and q.falta != "").size() == 2, "sem tubo, as duas ficam sem encaixe")
	for x in [-1, 0, 1]:
		m.colocar("tubo", Vector2i(x, 3), 0)
		m.colocar("tubo", Vector2i(x, -1), 0)
	ok(m.pecas.all(func(q: Peca) -> bool: return q.falta == "") and emb2.fontes.size() == 2, "3 tubos atrás e 3 na frente ligam as duas à mesma embaladora")
	# de lado não liga, nem encostado nem pelo tubo
	await novo_mundo()
	var lado: Peca = m.colocar("posto", Vector2i(-1, 4), 0)
	ok(lado.destinos.is_empty(), "posto encostado do lado do receptor não liga")
	m.colocar("tubo", Vector2i(-1, 3), 0)
	ok(lado.destinos.is_empty() and m.canos[Vector2i(-1, 3)]._forma[0] == [0, 0, 2, 0], "o tubo encaixa na saída do posto, mas não no lado da máquina")
	ok(m.canos[Vector2i(-1, 3)].descricao() == "Tubo: não liga nada: falta chegar à ENTRADA do receptor", "e diz o que falta (%s)" % m.canos[Vector2i(-1, 3)].descricao())
	for c: Vector2i in [Vector2i(-2, 3), Vector2i(-2, 4), Vector2i(-2, 5), Vector2i(-2, 6), Vector2i(-1, 6)]:
		m.colocar("tubo", c, 0)
	m.retirar(m.pecas[4])
	m.colocar("tubo", Vector2i(0, 6), 0)
	ok(not "SAÍDA" in lado.falta and lado.destinos == ([m.pecas[1]] as Array[Peca]), "dando a volta até a ENTRADA, o tubo liga")
	var direto: Peca = m.colocar("posto", Vector2i(20, 23), 0)
	m.colocar("maquina", Vector2i(20, 20), 0)
	ok(direto.falta != "" and m.pecas[-1].fontes.is_empty(), "posto não liga direto na máquina: precisa do receptor")


## 4 Gir e 1 Holandesa (35 L por segundo) em um tubo com 2 postos de 25.
func _dois_postos() -> void:
	await novo_mundo()
	var ps: Array[Peca] = [m.colocar("posto", Vector2i(20, 22), 0), m.colocar("posto", Vector2i(24, 22), 0)]
	m.colocar("receptor", Vector2i(20, 18), 0)
	for x in range(20, 33):
		m.colocar("tubo", Vector2i(x, 24), 0)
	for x in range(20, 25):
		m.colocar("tubo", Vector2i(x, 21), 0)
	m.colocar("tubo", Vector2i(20, 20), 0)
	for i in 5:
		m.prender_vaca(m.chegar_vaca("gir" if i < 4 else "holandesa"), m.colocar("cercado", Vector2i(19 + 3 * i, 25), 0))
	m.colocar("maquina", Vector2i(20, 15), 0)
	m.colocar("embaladora", Vector2i(20, 13), 0)
	var r: Peca = m.chao[Vector2i(20, 18)]
	var total := 0.0
	for i in 60 * 10:
		await get_tree().physics_frame
		total += r.estoque
		r.estoque = 0.0
	perto(ps[0]._vazao, 17.5, 0.2, "2 postos nas mesmas vacas: o primeiro tira metade")
	perto(ps[1]._vazao, 17.5, 0.2, "e o segundo, a outra metade")
	perto(total / 10.0, 35, 1.5, "juntos tiram todo o leite")
	ps[0].falta = "teste"
	total = 0.0
	for i in 60 * 10:
		await get_tree().physics_frame
		total += r.estoque
		r.estoque = 0.0
	perto(ps[1]._vazao, 25, 0.2, "se um para, o outro vai até o limite dele")
	ps[0].falta = ""


## O espaço que cada item ocupa: na loja, antes de comprar, e no chão, com a peça na mão.
func _quadrados() -> void:
	print("Quadrados do terreno")
	await novo_mundo()
	Partida.saldo = 1e6
	m.hud._pintar_loja()
	var errados := []
	for id: String in m.hud._botoes:
		var t: Vector2i = Dados.PECAS["cercado" if Dados.RACAS.has(id) else id].tam
		var quer := "1 quadrado por metro" if id in Dados.POR_METRO else "Ocupa 1 quadrado" if t == Vector2i.ONE else "Ocupa %d × %d quadrados" % [t.x, t.y]
		var q: Quadrados = m.hud._botoes[id].b.find_children("*", "Quadrados", true, false)[0]
		if m.hud._botoes[id].ocupa.text != quer or q.tam.x * q.tam.y != t.x * t.y:
			errados.append([id, m.hud._botoes[id].ocupa.text])
	ok(errados.is_empty() and m.hud._botoes.size() == 16, "os %d itens da loja dizem quanto ocupam %s" % [m.hud._botoes.size(), errados])
	Partida.saldo = 0.0      # sem dinheiro, o preço ganha uma linha: é quando o cartão fica mais cheio
	_na_loja()
	var vazou := []
	for a: String in Dados.ABAS:
		m.hud._trocar_aba(a)
		m.hud._pintar_loja()
		for i in 3:
			await get_tree().process_frame
		for id: String in Dados.ABAS[a]:
			var b: Button = m.hud._botoes[id].b
			var fim: Rect2 = m.hud._botoes[id].preco.get_global_rect()
			if b.visible and fim.end.y > b.get_global_rect().end.y:
				vazou.append([id, fim.end.y - b.get_global_rect().end.y])
	m.hud.abrir_loja(false)
	Partida.saldo = 1e6
	ok(vazou.is_empty(), "tudo cabe dentro do cartão, mesmo com o texto mais comprido %s" % [vazou])
	m.soltar_vaca(m.vacas[0])
	m.hud._aba = "VACAS"
	m.hud._pintar_loja()
	ok(m.hud._botoes.gir.ocupa.text == "Usa a plataforma livre", "com plataforma livre, a vaca não ocupa espaço novo")
	var j: Jogador = m.jogador
	var cores := func() -> Array:
		return j._quadros_de.map(func(q: Array) -> bool: return q[1])
	var olhar := func(x: float, z: float) -> void:
		var o := j.camera.global_position
		j.rotation.y = atan2(o.x - x, o.z - z)
		j.camera.rotation.x = atan2(-o.y, Vector2(x - o.x, z - o.z).length())
		j._mostrar_molde()
	j.global_position = Vector3(20, 0, 24)
	await passos(0.1)
	j.por_na_mao("maquina")
	olhar.call(20.0, 21.0)
	ok(j._quadros.visible and cores.call() == [true, true, true, true, true, true] and "ocupa 2 × 3 quadrados" in j.dica(), "máquina na mão: 6 quadrados verdes no chão (%s)" % j.dica())
	var antes := j._quadros_de.map(func(q: Array) -> Vector2i: return q[0])
	j._girar()
	j._mostrar_molde()
	ok(j._quadros_de.map(func(q: Array) -> Vector2i: return q[0]) != antes and cores.call().size() == 6, "girar com R muda o desenho")
	j._girar()
	var c := j.celula
	m.por_peca("posto", c + Vector2i(1, 2), 0)
	olhar.call(20.0, 21.0)
	ok(cores.call().count(false) == 1 and "Não cabe: aqui já há: Posto de coleta" in j.dica(), "um quadrado ocupado fica vermelho, e a tela diz por quê (%s)" % j.dica())
	j.cancelar()
	j._mostrar_molde()
	ok(not j._quadros.visible, "sem nada na mão, somem")
	j.global_position = Vector3(49, 0, 30)
	await passos(0.1)
	j.por_na_mao("receptor")
	olhar.call(50.2, 28.0)
	ok(false in cores.call() and "passa da cerca" in j.dica(), "na cerca, diz que passa dela (%s)" % j.dica())
	j.cancelar()
	j.global_position = Vector3(20, 0, -4)
	await passos(0.1)
	j.por_na_mao("receptor")
	olhar.call(20.0, -7.5)
	ok("rua do caminhão" in j.dica(), "na rua, também (%s)" % j.dica())
	j.cancelar()
	j.global_position = Vector3(30, 0, 24)
	await passos(0.1)
	j.por_na_mao("esteira")
	olhar.call(30.5, 21.5)
	ok(cores.call() == [true], "a esteira começa com 1 quadrado")
	j._traco.comecar()
	olhar.call(33.5, 21.5)
	ok(cores.call().size() == 4 and not false in cores.call(), "e mostra um por metro do trecho (%d)" % cores.call().size())
	j.cancelar()


## A pistola pega o pote que se vê por baixo ou por trás da esteira, e não a esteira.
func _mira() -> void:
	print("Mira no pote perto da esteira")
	await novo_mundo(true)
	Partida.saldo = 1e6
	var j: Jogador = m.jogador
	j.trocar(1)
	for x in range(30, 36):
		m.por_peca("esteira", Vector2i(x, 30), 1)
	for x in range(20, 26):
		m.por_peca("rapida", Vector2i(x, 30), 1)
	m.recalcular()
	var olhar := func(a: Vector3) -> void:
		var o := j.camera.global_position
		j.rotation.y = atan2(o.x - a.x, o.z - a.z)
		j.camera.rotation.x = atan2(a.y - o.y, Vector2(a.x - o.x, a.z - o.z).length())
	for linha: Array in [["esteira", 33.0], ["esteira rápida", 23.0]]:
		for deitado in [false, true]:
			var errou := []
			for z in [31.35, 30.85, 30.5, 29.75, 29.2]:
				for dist in [1.5, 2.5, 3.5]:
					if Vector2(31.0 + dist - z, 1.41).length() > Dados.ALCANCE_MAO:      # longe demais para a mão
						continue
					var p: Produto = m.criar_produto(Vector3(linha[1], 0.21, z))
					p.freeze = true
					if deitado:
						p.rotation.z = PI / 2.0
					j.global_position = Vector3(linha[1], 0.0, 31.0 + dist)
					j.velocity = Vector3.ZERO
					await passos(0.04)
					olhar.call(p.global_position)
					if j.mirar() != p:
						errou.append([z, dist])
					m.produtos.erase(p)
					p.free()
			ok(errou.is_empty(), "%s, pote %s: na frente, embaixo e atrás, sempre o pote %s" % [linha[0], "deitado" if deitado else "de pé", errou])
	# sem pote por perto, a esteira
	j.global_position = Vector3(33, 0, 33)
	await passos(0.05)
	olhar.call(Vector3(33.0, 0.5, 30.5))
	var e: Object = j.mirar()
	ok(e is Peca and e.tipo == "esteira", "sem pote por perto, a mira pega a esteira")
	var longe: Produto = m.criar_produto(Vector3(34.0, 0.21, 30.5))
	longe.freeze = true
	await passos(0.05)
	ok(j.mirar() == e, "e com um pote a 1 metro da mira também")
	m.produtos.erase(longe)
	longe.free()
	# dois potes: o mais perto do centro
	var a: Produto = m.criar_produto(Vector3(32.8, 0.21, 29.7))
	var b: Produto = m.criar_produto(Vector3(33.25, 0.21, 29.7))
	a.freeze = true
	b.freeze = true
	await passos(0.05)
	olhar.call(b.global_position + Vector3(-0.05, 0, 0))
	ok(j.mirar() == b, "com dois potes juntos, vem o mais perto do centro")
	olhar.call(a.global_position)
	ok(j.mirar() == a, "e o outro, ao mirar nele")
	m.produtos.erase(b)
	b.free()
	# aceso antes do clique, e chega à mão
	j.alvo = j.mirar()
	j._process(0.0)
	var malha: MeshInstance3D = a.find_children("*", "MeshInstance3D", true, false)[0]
	ok(malha.material_overlay != null, "o pote na mira acende antes do clique")
	a.freeze = false
	a.global_position = Vector3(33.0, 0.21, 29.72)
	await passos(0.05)
	olhar.call(a.global_position)
	j.pegar(j.mirar())
	ok(j.segurando == a, "o clique pega o pote de trás da esteira")
	j._process(0.0)
	ok(malha.material_overlay == null, "na mão, ele apaga")
	await passos(0.8)
	var mao := j.camera.global_position - j.camera.global_basis.z * j.distancia
	ok(a.global_position.distance_to(mao) < 0.3 or a.global_position.y <= 0.3, "e ele chega à mão sem emperrar (a %.2f m)" % a.global_position.distance_to(mao))
	olhar.call(Vector3(33.0, 1.5, 30.5))
	await passos(0.6)
	ok(a.collision_mask == Produto.BATE and a.global_position.y > 1.0, "fora da esteira, ele volta a bater nas peças")
	j.largar()
	# solto dentro da esteira: fica em cima dela
	a.global_position = Vector3(32.5, 0.3, 30.5)
	a.collision_mask = Jogador.ATRAVESSA
	j.segurando = a
	a.segurado = true
	j.largar()
	ok(a.global_position.y > 0.8 and a.collision_mask == Produto.BATE, "solto dentro da esteira, fica em cima dela")
	m.produtos.erase(a)
	a.free()
	# através de máquina, não
	var maq: Peca = m.por_peca("maquina", Vector2i(30, 24), 0)
	var atras: Produto = m.criar_produto(Vector3(31.0, 0.21, 23.5))
	atras.freeze = true
	j.global_position = Vector3(31.0, 0, 28.0)
	await passos(0.05)
	olhar.call(atras.global_position)
	ok(j.mirar() == maq, "não dá para pegar um pote através de uma máquina")


## A casa fica na cerca, com 30% para dentro, e a loja só abre perto dela.
## Anda em linha reta, com as colisões, por tantos segundos.
func _andar_reto(quem: CharacterBody3D, dir: Vector3, seg: float) -> void:
	for i in roundi(seg * 60.0):
		quem.velocity = dir * 5.0 + Vector3(0, -2, 0)
		quem.move_and_slide()


func _por_dentro_da_casa() -> void:
	print("A casa por dentro")
	await novo_mundo(true)
	var j: Jogador = m.jogador
	var ps: Paisagem = m.paisagem
	for n in 4:
		ps.promover(n)
		j.set_physics_process(false)
		j.global_position = ps.porta() + Vector3(0, 0.1, 1.2)
		j.rotation.y = PI
		ok(not j.na_porta(), "patente %d: de costas para a porta, nada" % n)
		j.rotation.y = 0.0
		j.alvo = null
		ok(j.na_porta() and "Entrar em casa" in j.dica(), "de frente, a dica aparece")
		j.interagir()
		var corpo: Rect2 = Interior.CORPO[n]
		var sala := Rect2(corpo.position + Vector2(ps._casa.position.x, ps._casa.position.z), corpo.size)
		var onde := func() -> Vector2: return Vector2(j.global_position.x, j.global_position.z)
		ok(ps.dentro and sala.has_point(onde.call()) and not ps._casa.get_child(0).visible, "o E entra, e o modelo de fora sai da frente")
		await passos(0.1)
		var fugiu := []
		var de := j.global_position
		for a in 12:
			j.global_position = de
			_andar_reto(j, Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 12.0), 6.0)
			_andar_reto(j, Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 12.0 + 1.9), 6.0)
			if not sala.has_point(onde.call()) or absf(j.global_position.y - Interior.PISO[n]) > 0.15:
				fugiu.append([a, j.global_position])
		ok(fugiu.is_empty(), "ninguém atravessa as paredes, o piso nem sobe nos móveis %s" % [fugiu])
		# dá para chegar aos três cômodos
		var x_quarto: float = Interior.DIVISAS[n][0] + ps._casa.position.x - 0.8
		j.global_position = de
		_andar_reto(j, Vector3.LEFT, 4.0)
		var quarto: bool = j.global_position.x < x_quarto
		j.global_position = de
		_andar_reto(j, Vector3.RIGHT, 4.0)
		ok(quarto and j.global_position.x > Interior.COZINHA[n] + ps._casa.position.x + 0.3, "o quarto e a cozinha têm passagem")
		ok(m.na_loja(), "a loja abre de dentro de casa")
		j.global_position = de
		j.rotation.y = 0.0
		ok(not j.na_porta(), "olhando para a sala, o E não sai")
		j.rotation.y = PI
		ok("Sair de casa" in j.dica(), "de frente para a porta, a dica é sair")
		j.interagir()
		ok(not ps.dentro and ps._interior == null and ps._casa.get_child(0).visible and not Paisagem.casa_em(n).has_point(onde.call()) and j.global_position.z < Paisagem.casa_em(n).end.y + 1.5, "o E sai na frente da porta, e a casa volta a ser a de fora")
		await passos(0.05)
	# de mãos ocupadas
	j.rotation.y = 0.0
	j.construindo = "maquina"
	ok(not j.na_porta(), "com uma peça na mão, o E não entra")
	j.construindo = ""
	# a casa cresce com o jogador dentro
	await novo_mundo(true)
	j = m.jogador
	ps = m.paisagem
	ps.passar_porta(j, "Ana")
	ok("Fazenda de\nAna" in ps._interior.find_children("*", "Label3D", true, false).map(func(l: Label3D) -> String: return l.text), "o quadro da sala tem o nome do dono")
	ps.promover(2)
	m._sair_da_casa()
	ok(not ps.dentro and not Paisagem.casa_em(2).has_point(Vector2(j.position.x, j.position.z)), "se a casa muda de patente, quem está dentro vai para a frente dela")
	# salvar lá dentro
	await novo_mundo(true)
	m.paisagem.passar_porta(m.jogador)
	m.salvar()
	m.free()
	_abrir_jogo()
	m.hud.continuar()
	await passos(0.1)
	ok(not m.paisagem.dentro and not Paisagem.casa_em(0).has_point(Vector2(m.jogador.position.x, m.jogador.position.z)), "quem salva dentro de casa volta na frente da porta")
	m.free()
	# no começo do jogo
	var p := Prototipo.new()
	p.robo = true
	add_child(p)
	await passos(0.1)
	p.jogador.global_position = p.paisagem.porta() + Vector3(0, 0.1, 1.0)
	p.jogador.rotation.y = 0.0
	p._mirar()
	ok(p.alvo == "porta" and p.telas._comandos() == [["E", "Entrar em casa"]], "no começo do jogo, a porta também abre")
	p.usar()
	p._mirar()
	ok(p.paisagem.dentro and p.alvo == "", "e o E entra")
	var salvo := Guardado.fotografar(p)
	p.jogador.rotation.y = PI
	p._mirar()
	ok(p.telas._comandos() == [["E", "Sair de casa"]], "e sai")
	p.usar()
	ok(not p.paisagem.dentro, "pela mesma porta")
	Guardado.por(p, salvo)
	ok(not Paisagem.casa_em(0).has_point(Vector2(p.jogador.position.x, p.jogador.position.z)), "quem salvou lá dentro volta do lado de fora")
	p.jogador.global_position = Vector3(0, 0.1, -42)
	_andar_reto(p.jogador, Vector3.FORWARD, 5.0)
	ok(p.jogador.global_position.z > Paisagem.casa_em(0).end.y - 0.1, "e ninguém atravessa a casa por fora")
	p.free()


func _pracinha() -> void:
	print("Pracinha")
	await novo_mundo(true)
	var ps: Paisagem = m.paisagem
	var j: Jogador = m.jogador
	var viu := []
	for n in 4:
		ps.promover(n)
		var pr := ps.praca
		pr.conferir()
		viu.append([pr.enfeites.size(), pr.find_children("*", "MeshInstance3D", true, false).size()])
		ok(pr.patente == n and pr.enfeites.all(func(e: StaticBody3D) -> bool: return e.visible), "patente %d: a praça muda e aparece inteira com a fábrica do começo" % n)
		ok(m.pecas.all(func(p: Peca) -> bool: return Rect2(p.area()).get_center().distance_to(Vector2(Praca.CENTRO.x, Praca.CENTRO.z)) > Praca.RAIOS[n]), "sem encostar nas máquinas")
		await passos(0.05)
		j.global_position = Praca.CENTRO + Vector3(0, 0.1, Praca.RAIOS[n] * 0.62)
		_andar_reto(j, Vector3.FORWARD, 3.0)
		ok(absf(j.global_position.z) > 0.4 or absf(j.global_position.x - Praca.CENTRO.x) > 0.4, "e o jogador não atravessa o meio dela")
	ok(viu[0][1] < viu[1][1] and viu[1][1] < viu[2][1] and viu[2][1] < viu[3][1], "cada patente tem mais que a anterior %s" % [viu])
	# construir em cima
	j.global_position = Vector3(20, 0.1, 20)
	Partida.saldo = 1e6
	var cel := Vector2i(roundi(Praca.CENTRO.x) - 1, -1)
	ok(m.pode_colocar("maquina", cel, 0), "dá para construir em cima da praça")
	var antes: int = m.pecas.size()
	var maq: Peca = m.colocar("maquina", cel, 0)
	ps.praca.conferir()
	var some := ps.praca.enfeites.filter(func(e: StaticBody3D) -> bool: return not e.visible)
	ok(m.pecas.size() == antes + 1 and some == [ps.praca.enfeites[0]] and some[0].collision_layer == 0, "a fonte sai da frente da máquina, e o resto fica")
	m.demolir(maq) if m.has_method("demolir") else m._tirar_do_mapa(maq)
	j.global_position = Praca.CENTRO + Vector3(0, 0.1, 0)
	ps.praca.conferir()
	ok(not some[0].visible, "sem a máquina, a fonte não volta em cima do jogador")
	j.global_position = Vector3(20, 0.1, 20)
	ps.praca.conferir()
	ok(some[0].visible and some[0].collision_layer == Praca.CAMADA, "e volta quando ele sai")
	ok(Produto.BATE & Praca.CAMADA == 0 and m.vacas[0].collision_mask & Praca.CAMADA == 0, "os potes e as vacas passam por ela")
	m.free()
	var p := Prototipo.new()
	p.robo = true
	add_child(p)
	await passos(0.1)
	p.paisagem.praca.conferir()
	ok(p.paisagem.praca.patente == 0 and p.paisagem.praca.enfeites.all(func(e: StaticBody3D) -> bool: return e.visible), "no começo do jogo, ela é a mais simples")
	p._curral.position = Praca.CENTRO
	p.paisagem.praca.conferir()
	ok(not p.paisagem.praca.enfeites[0].visible, "e abre espaço para a vaca")
	p.free()


## Cada som sai do lugar dele, some com a distância e nunca passa do limite.
func _som() -> void:
	print("Sons")
	await novo_mundo(true)
	var s := Som.eu()
	await passos(0.3)
	for n: String in Som.SONS:
		ok(Som.SONS[n].arquivos.all(func(a: String) -> bool: return s._abrir(a) != null), "os arquivos de \"%s\" existem" % n)
	ok(Som.FUNDO.keys().all(func(n: String) -> bool: return s._abrir(n + ".ogg").loop), "os sons de fundo repetem")
	var calar := func() -> void:
		for t in s._vozes:
			t.stop()
		s._ultimo.clear()
	var o := s._ouvido()
	for n: String in ["vaca", "jato", "moeda", "partida"]:
		var a: float = Som.SONS[n].alcance
		calar.call()
		var longe := Som.aqui(n, o + Vector3(a + 0.5, 0, 0))
		var perto := Som.aqui(n, o + Vector3(a - 0.5, 0, 0))
		ok(not longe and perto, "\"%s\" só toca a menos de %d m" % [n, a])
	ok(s._vozes.all(func(t: AudioStreamPlayer3D) -> bool: return not t.playing or t.max_distance > 0.0), "todo som do mundo tem um alcance")
	calar.call()
	for i in 50:
		s._ultimo.clear()
		for n: String in ["jato", "por", "tirar", "vaca", "passo", "moeda", "despejar", "partida"]:
			Som.aqui(n, o)
	var t := s.tocando()
	ok(t.size() <= Som.VOZES and t.count("vaca") == 1 and t.count("jato") <= 2, "400 pedidos de uma vez: %d sons, uma vaca só" % t.size())
	ok("moeda" in t, "com tudo ocupado, o som importante entra no lugar do passo")
	calar.call()
	ok(Som.aqui("vaca", o) and not Som.aqui("vaca", o), "a mesma coisa não repete colada")
	for par: Array in [["posto", "ordenha"], ["maquina", "maquina"], ["embaladora", "embaladora"]]:
		var q: Peca = m.por_peca(par[0], Vector2i(40, 40), 0)
		var f: Array = s._fontes[par[1]][-1]
		q._ativo = 0.0
		var quieta: bool = not f[1].call()
		q._ativo = 1.0
		ok(f[0] == q and quieta and f[1].call(), "%s só faz barulho trabalhando" % q.nome())
		m.demolir(q)
	calar.call()
	# a volta contínua: 200 esteiras são um som só, o da mais perto
	calar.call()
	var fila: Array[Node3D] = []
	for i in 200:
		var e := Node3D.new()
		m.add_child(e)
		e.global_position = o + Vector3(4.0 + i, 0, 0)
		fila.append(e)
		Som.fonte(e, "esteira")
	await passos(0.6)
	ok(s.tocando().count("esteira") == 1 and s._voltas.esteira[0][1] == fila[0], "200 esteiras: um som, na mais perto")
	var t0 := Time.get_ticks_usec()
	for i in 20:
		s._escolher()
	var ms := (Time.get_ticks_usec() - t0) / 20000.0
	ok(ms < 1.0, "escolher entre 200 esteiras leva %.2f ms, 5 vezes por segundo" % ms)
	for e in fila:
		e.global_position.x += 30.0
	await passos(1.2)
	ok(s.tocando().count("esteira") == 0, "longe de todas, a esteira para")
	for e in fila:
		e.free()
	await passos(0.4)
	ok(s._fontes.esteira.all(func(f: Array) -> bool: return is_instance_valid(f[0])), "o que foi demolido sai da lista")
	# o caminhão
	m.caminhao.potes = 10
	m.jogador.position = m.caminhao.position + Vector3(0, 0.1, 6)
	await passos(0.3)
	calar.call()
	m.caminhao.despachar()
	await passos(0.6)
	ok("partida" in s.tocando() and "motor" in s.tocando(), "o caminhão que sai liga o motor")
	await passos(6.0)
	ok(not "motor" in s.tocando(), "e some na estrada")
	# o fundo
	Som.ambiente(12.0)
	s._passar_fundo(5.0)
	ok(s._fundo.passaros.volume_linear > 0.0 and s._fundo.grilos.volume_linear == 0.0, "de dia, pássaros")
	Som.ambiente(0.0)
	s._passar_fundo(5.0)
	ok(s._fundo.passaros.volume_linear == 0.0 and s._fundo.grilos.volume_linear > 0.0, "de noite, grilos")
	var fora: float = s._fundo.vento.volume_linear
	Som.ambiente(0.0, true)
	s._passar_fundo(5.0)
	ok(s._fundo.vento.volume_linear < fora * 0.5, "dentro de casa, o fundo fica baixo")
	# o volume
	var antes: float = Rede.volume_sons
	Rede.volume_sons = 0.0
	s._volumes(0.1)
	ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("Sons")), "com o volume em zero, nada soa")
	Rede.volume_sons = 0.35
	Rede.gravar()
	Rede.volume_sons = 1.0
	Rede.carregar()
	ok(is_equal_approx(Rede.volume_sons, 0.35), "o volume escolhido fica salvo")
	Rede.volume_sons = antes
	Rede.gravar()
	var b := Button.new()
	for i in 3:
		Estilo.botao(b, Color.RED)
	ok(b.pressed.get_connections().size() == 1, "o botão repintado clica uma vez só")
	b.free()


func _ceu_novo() -> void:
	print("Céu")
	await novo_mundo(true)
	var c := m.ceu as CeuMelhorado
	ok(c != null and c._amb.sky.sky_material == c._mat, "a fábrica usa o céu com nuvens")
	var v := func(nome: String) -> Variant: return c._mat.get_shader_parameter(nome)
	for h: float in [0.0, 6.0, 9.0, 12.0, 17.5, 18.0, 21.0]:
		c.atualizar(h)
		ok(v.call("dir_sol").dot(c._sol.global_basis.z) > 0.999, "%sh: o sol aparece de onde vem a luz dele" % h)
		ok(v.call("nuvem").get_luminance() > v.call("nuvem_sombra").get_luminance(), "e a nuvem é mais clara do lado do sol")
	c.atualizar(17.5)
	ok(v.call("cor_sol").get_luminance() > 0.5 and v.call("brilho") > 0.3, "no fim da tarde o sol é claro e brilha")
	c.atualizar(12.0)
	ok(v.call("brilho") == 0.0, "e ao meio-dia o brilho do horizonte some")
	c.atualizar(0.0)
	var cedo: Vector2 = v.call("vento")
	c.atualizar(24.0)
	var volta: Vector2 = v.call("vento") - cedo
	ok(volta.is_equal_approx(volta.round()), "as nuvens não pulam à meia-noite")


func _agrupado() -> void:
	print("Desenho agrupado")
	await novo_mundo(true)
	var g: Agrupado = m.agrupado
	# quantas cópias são desenhadas junto, e quantas partes cada peça ainda desenha sozinha
	var juntas := func() -> int: return g.get_children().reduce(func(n: int, c: MultiMeshInstance3D) -> int: return n + (0 if c.is_queued_for_deletion() else c.multimesh.instance_count), 0)
	var partes := func() -> int: return m.pecas.reduce(func(n: int, p: Peca) -> int: return n + p.fixas.size(), 0)
	await get_tree().process_frame
	ok(juntas.call() == partes.call() and m.pecas.all(func(p: Peca) -> bool: return p.fixas.all(func(x: MeshInstance3D) -> bool: return not x.visible)), "cada parte parada é desenhada uma vez só (%d)" % juntas.call())
	for i in 20:
		for z in [28, 29, 30]:
			m.por_peca("esteira", Vector2i(20 + i, z), 1)
	for i in 6:
		m.por_peca("tubo", Vector2i(20 + i, 34), 1)
	m.recalcular()
	await get_tree().process_frame
	ok(juntas.call() == partes.call(), "peça nova entra no desenho")
	ok(g.get_children().size() < partes.call() / 2, "em bem menos desenhos do que peças (%d para %d)" % [g.get_children().size(), partes.call()])
	var e: Peca = m.chao[Vector2i(25, 30)]
	var onde := e.fixas[0].global_position
	ok(g.get_children().any(func(c: MultiMeshInstance3D) -> bool: return c.multimesh.mesh == e.fixas[0].mesh and c.custom_aabb.has_point(onde + Vector3(0, 0.1, 0))), "no lugar dela")
	m.jogador.process_mode = Node.PROCESS_MODE_DISABLED      # senão a mira dele troca o destaque
	m.jogador._realcar(e)
	await get_tree().process_frame
	ok(e.fixas[0].visible and juntas.call() == partes.call() - e.fixas.size(), "a peça na mira se desenha sozinha, para acender")
	m.jogador._realcar(null)
	await get_tree().process_frame
	ok(not e.fixas[0].visible and juntas.call() == partes.call(), "e volta para o grupo")
	m.jogador.process_mode = Node.PROCESS_MODE_INHERIT
	m.retirar(e)
	await get_tree().process_frame
	ok(juntas.call() == partes.call(), "a peça na mão sai do desenho")
	m.fixar(e, Vector2i(25, 36), 0)
	m.recalcular()
	await get_tree().process_frame
	ok(juntas.call() == partes.call() and not e.fixas[0].visible, "e volta no lugar novo")
	m.demolir(m.chao[Vector2i(22, 30)])
	await get_tree().process_frame
	await get_tree().process_frame
	ok(juntas.call() == partes.call(), "a peça vendida some")


func _qualidade() -> void:
	print("Qualidade da imagem")
	await novo_mundo(true)
	var v: Viewport = m.get_viewport()
	var sol: DirectionalLight3D = m.ceu._sol
	ok(Rede.qualidade == Qualidade.MEDIA and v.msaa_3d == Viewport.MSAA_2X and v.scaling_3d_scale == 1.0 and sol.directional_shadow_max_distance == 70.0 and sol.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "o jogo abre na Média, com a imagem de sempre")
	m.hud.abrir_preferencias(true)
	var tp: TelaPreferencias = m.hud._prefs
	await get_tree().process_frame
	var tela := tp.fundo.get_viewport_rect()
	ok(tp.fundo.find_children("*", "Control", true, false).all(func(c: Control) -> bool: return not c.is_visible_in_tree() or c is Label or tela.encloses(c.get_global_rect()) or c.get_parent() is ScrollContainer or c.find_parent("*Scroll*") != null), "as preferências cabem na tela")
	for n in [Qualidade.BAIXA, Qualidade.ALTA]:
		tp._qualidade.item_selected.emit(n)
		var q: Dictionary = Qualidade.NIVEIS[n]
		var capim: MultiMeshInstance3D = m.paisagem.gramado._blocos[0][0]
		ok(v.msaa_3d == q.msaa and v.scaling_3d_scale == q.escala and sol.shadow_enabled and sol.directional_shadow_max_distance == q.sombra and capim.material_override.get_shader_parameter("some") == q.grama[1], "%s muda a imagem, sem tirar a sombra" % Qualidade.NOMES[n])
	m.por_peca("maquina", Vector2i(30, 30), 0)
	m.recalcular()
	await passos(1.0)
	ok(m.paisagem.gramado._materiais.values().all(func(x: ShaderMaterial) -> bool: return x.get_shader_parameter("some") in [null, 60.0]), "e as plantas novas nascem no mesmo nível")
	tp._limite.item_selected.emit(2)
	ok(Engine.max_fps == 60, "o limite de imagens vale na hora")
	Hud.longe = false
	m.hud.afastar()
	ok(Engine.max_fps == 30, "em outra janela, continua em 30")
	m.hud.chegar()
	ok(Engine.max_fps == 60, "e, na volta, o limite escolhido")
	Rede.qualidade = Qualidade.MEDIA
	Rede.limite_fps = 0
	Rede.carregar()
	ok(Rede.qualidade == Qualidade.ALTA and Rede.limite_fps == 60, "a escolha fica salva")
	tp._limite.item_selected.emit(0)
	tp._qualidade.item_selected.emit(Qualidade.MEDIA)
	ok(Engine.max_fps == 0 and v.msaa_3d == Viewport.MSAA_2X, "e dá para voltar ao de sempre")
	_tecla(KEY_F11)
	ok(Rede.tela_cheia and tp._cheia.text.begins_with("Sair"), "F11 liga a tela cheia")
	_tecla(KEY_F11)
	ok(not Rede.tela_cheia, "e desliga")
	m.hud.abrir_preferencias(false)


func _mini_mapa() -> void:
	print("Mini mapa")
	await novo_mundo(true)
	await passos(0.1)
	var j: Jogador = m.jogador
	var mapa: MiniMapa = m.hud._mapa
	var tela := mapa.get_viewport_rect().size
	var q := mapa.get_global_rect()
	ok(mapa.is_visible_in_tree() and q.end.x <= tela.x and q.end.y <= tela.y and q.position.x > tela.x * 0.75 and q.position.y > tela.y * 0.6, "fica inteiro no canto de baixo, à direita")
	ok(not q.intersects(m.hud._barra_f.get_global_rect()), "sem cobrir as ferramentas")
	j.global_position = Vector3(0, 0.1, 10)
	# para onde se olha -> onde o N aparece na borda
	for c: Array in [["norte", 0.0, Vector2.UP], ["oeste", 90.0, Vector2.RIGHT], ["sul", 180.0, Vector2.DOWN], ["leste", -90.0, Vector2.LEFT]]:
		j.rotation.y = deg_to_rad(c[1])
		ok((mapa.norte() / MiniMapa.RAIO).is_equal_approx(c[2]), "olhando para o %s, o N vai para o lado certo" % c[0])
		ok((mapa.no_mapa(j.global_position - j.global_basis.z * 10.0) / MiniMapa.ESCALA).distance_to(Vector2(0, -10)) < 0.01, "e o que está 10 m à frente fica para cima")
		ok((mapa.no_mapa(j.global_position + j.global_basis.x * 10.0) / MiniMapa.ESCALA).distance_to(Vector2(10, 0)) < 0.01, "e o que está à direita, à direita")
	j.rotation.y = 0.7
	mapa._process(0.0)
	var ponto := Vector3(7, 0, -3)
	ok((mapa._chao.transform * Vector2(ponto.x, ponto.z)).distance_to(mapa._meio() + mapa.no_mapa(ponto)) < 0.01, "o chão e as marcas giram juntos")
	var marcas: Array = mapa.marcas.call()
	ok(marcas.map(func(i: Dictionary) -> String: return i.icone) == ["loja", "caminhao"], "mostra a loja e o caminhão")
	m.caminhao.fora = true
	ok(mapa.marcas.call().size() == 1, "e o caminhão some enquanto está na estrada")
	m.caminhao.fora = false
	ok(mapa.pecas.call().size() == m.pecas.size() and not m.pecas.is_empty(), "mostra as peças da fazenda")
	m.hud.abrir_menu()
	ok(not mapa.is_visible_in_tree(), "e some com o menu aberto")
	m.free()
	var p := Prototipo.new()
	p.robo = true
	add_child(p)
	await passos(0.2)
	var b: Bussola = p.telas._bussola      # no começo, o mini mapa deu lugar à bússola do Pedro
	ok(b.is_visible_in_tree() and b.quem == p.jogador and b.alvo.call() == p.destino(), "no começo do jogo há uma bússola, com o destino da vez")
	perto(b.angulo(p.jogador.position - p.jogador.global_basis.z * 5.0), 0.0, 0.01, "o que está em frente fica no meio dela")
	ok(b.marcas.call().map(func(i: Dictionary) -> String: return i.icone) == ["venda", "vaca"], "com a vaca e a venda")
	p.tem["panela"] = true
	ok(b.marcas.call().size() == 3, "e a cozinha, depois da panela")
	p.free()


func _casa_na_cerca() -> void:
	print("Casa na cerca e loja")
	await novo_mundo(true)
	var j: Jogador = m.jogador
	var tecla := func(k: Key) -> void:
		_tecla(k)
		await passos(0.05)
	for n in 4:
		m.paisagem.promover(n)
		m._sair_da_casa()
		await passos(0.05)
		# a medida sai do modelo, e não da tabela
		var chao := Rect2()
		for g: MeshInstance3D in m.paisagem._casa.get_child(0).find_children("*", "MeshInstance3D", true, false) + ([m.paisagem._casa.get_child(0)] if m.paisagem._casa.get_child(0) is MeshInstance3D else []):
			var c: AABB = g.global_transform * g.get_aabb()
			var r := Rect2(c.position.x, c.position.z, c.size.x, c.size.z)
			chao = r if chao.size == Vector2.ZERO else chao.merge(r)
		var r := Paisagem.casa_em(n)
		var dentro: float = (chao.end.y + Paisagem.CERCA) / chao.size.y
		ok(absf(dentro - 0.3) < 0.02 and absf(chao.get_center().x) < 0.2 and chao.position.distance_to(r.position) < 0.15 and chao.end.distance_to(r.end) < 0.15, "%s: %.0f%% da casa por dentro da cerca, no meio do lado (%.1f × %.1f m)" % [Dados.PATENTES[n].nome, dentro * 100.0, chao.size.x, chao.size.y])
		ok(Rect2(m.CASA).grow(0.01).encloses(r.intersection(Rect2(-50, -50, 100, 100))), "e cabe no lugar guardado")
		var errou := []
		for lado: Array in [["frente", Vector3(0, 0, r.end.y), Vector3(0, 0, 1)], ["canto", Vector3(r.end.x, 0, r.end.y), Vector3(1, 0, 1).normalized()], ["direita", Vector3(r.end.x, 0, -48), Vector3(1, 0, 0)], ["esquerda", Vector3(r.position.x, 0, -48), Vector3(-1, 0, 0)]]:
			for d: float in [0.6, 4.9, 5.1, 30.0]:
				j.global_position = lado[1] + lado[2] * d
				j.velocity = Vector3.ZERO
				await tecla.call(KEY_B)
				m.hud._process(0.0)
				if m.hud._loja.visible != (d < 5.0):
					errou.append([lado[0], d])
				m.hud.abrir_loja(false)
				m.hud._process(0.0)
				if m.hud._perto_loja.visible != (d < 5.0):
					errou.append([lado[0], d, "aviso"])
		ok(errou.is_empty(), "a loja abre a 4,9 m da parede e não abre a 5,1 m, pela frente e pelos lados %s" % [errou])
		# ninguém atravessa
		var passou := []
		for x: float in [-20.0, -r.size.x / 2.0 - 0.2, -5.0, 0.0, 5.0, r.size.x / 2.0 + 0.2, 20.0]:
			j.global_position = Vector3(x, 0.1, -40)
			for i in 200:
				j.velocity = Vector3(0, 0, -5)
				j.move_and_slide()
			if j.global_position.z < -50.0 or r.has_point(Vector2(j.global_position.x, j.global_position.z)):
				passou.append(j.global_position)
		ok(passou.is_empty(), "ninguém atravessa a casa nem sai da fazenda %s" % [passou])
	# de longe
	j.global_position = Vector3(0, 0.1, 10)
	j.rotation.y = 0.0
	m.hud._avisos.clear()
	m.hud._aviso_t = 0.0
	await tecla.call(KEY_B)
	m.hud._process(0.01)
	ok(not m.hud._loja.visible and "A loja fica na casa da fazenda, a " in m.hud._aviso.text and "à frente" in m.hud._aviso.text, "de longe, o B diz para onde ir: " + m.hud._aviso.text)
	j.ultima_compra = "maquina"
	j.repetir_compra()
	ok(j.construindo == "", "o Q segue a mesma regra")
	j.global_position = Vector3(0, 0.1, -42)
	j.repetir_compra()
	ok(j.construindo == "maquina", "e funciona perto da casa")
	j.global_position = Vector3(0, 0.1, 10)
	await passos(0.05)
	ok(j.construindo == "maquina", "o que já está na mão vai para qualquer lugar")
	j.cancelar()
	j.global_position = Vector3(0, 0.1, -42)
	m.hud.abrir_loja(true)
	j.global_position = Vector3(0, 0.1, -30)
	m.hud._process(0.0)
	ok(not m.hud._loja.visible, "quem se afasta com a loja aberta a fecha")
	# o lugar guardado
	ok(m.por_que_nao_cabe("maquina", Vector2i(0, -48), 0) == "aqui é o lugar da casa" and not m.pode_colocar("tubo", Vector2i(16, -46), 0) and m.pode_colocar("maquina", Vector2i(0, -45), 0) and m.pode_colocar("maquina", Vector2i(17, -50), 0), "no lugar da casa não se constrói, e em volta sim")
	# a casa cresce com o jogador na porta
	await novo_mundo(true)
	j = m.jogador
	j.global_position = Vector3(12, 0.1, -48)
	var pote: Produto = m.criar_produto(Vector3(-13, 0.3, -47))
	m.paisagem.promover(2)
	m._sair_da_casa()
	ok(not Paisagem.casa_em(2).has_point(Vector2(j.position.x, j.position.z)) and not Paisagem.casa_em(2).has_point(Vector2(pote.position.x, pote.position.z)), "quando a casa cresce, quem está no lugar dela vai para a frente")
	# partida antiga, com peças onde agora fica a casa
	await novo_mundo()
	Partida.saldo = 1e5
	var antes := Partida.saldo
	var cerc: Peca = m.colocar("cercado", Vector2i(0, -40), 0)
	Partida.comprar("cercado")
	Partida.comprar("gir")
	m.prender_vaca(m.chegar_vaca("gir"), cerc)
	Partida.comprar("maquina")
	m.colocar("maquina", Vector2i(-6, -40), 0)
	Partida.comprar("esteira", 25)
	for x in 25:
		m.por_peca("esteira", Vector2i(-12 + x, -36), 1)
	m.recalcular()
	var gastou := antes - Partida.saldo - Partida.preco("gir", -1)
	var d := Salvo.fotografar(m)
	for q: Dictionary in d.pecas:
		if q.celula.y <= -36:
			q.celula.y -= 9
			if q.tipo == "esteira":
				q.celula.y -= 1
	var saldo := Partida.saldo
	Salvo.guardar(d, true)
	_reabrir(false)
	m.hud.continuar()
	ok(m.pecas.all(func(p: Peca) -> bool: return not m.CASA.intersects(p.area())) and m.vacas.size() == 2, "partida antiga: as peças no lugar da casa saem, e a vaca fica")
	perto(Partida.saldo - saldo, gastou, 1.0, "e o preço inteiro delas volta")
	ok(Partida.metros_gratis == Dados.METROS_GRATIS, "com os metros grátis também")
	ok("A casa agora fica na cerca" in m.hud._aviso.text or m.hud._avisos.any(func(a: String) -> bool: return "A casa agora fica na cerca. 27 peças" in a), "e a tela avisa (%s)" % m.hud._aviso.text)
	saldo = Partida.saldo
	m.salvar()
	_reabrir()
	ok(is_equal_approx(Partida.saldo, saldo), "uma vez só")


## Partida de antes da 0.29: a máquina quebrada volta a trabalhar, e o ponto da Manutenção volta uma vez só.
func _sem_quebra() -> void:
	print("Fim da quebra")
	await _fabrica()
	Partida.faturamento = 1.2e5
	Partida.pontos_ganhos = 4
	Partida.skills.assign(["coleta", "firme", "concentrado"])
	await passos(5)
	var d := Salvo.fotografar(m)
	d.partida.skills = ["coleta", "firme", "manutencao", "concentrado"]
	d.partida.consertos = 3
	d.partida.versao = "0.15.0"
	d.jogador.ferramenta = 2
	for q: Dictionary in d.pecas:
		q.quebrada = q.tipo == "maquina"
		q.conserto = 1.0
	Salvo.guardar(d, true)
	_reabrir(false)
	ok(Partida.skills == (["coleta", "firme", "concentrado"] as Array[String]) and Partida.pontos_livres() == 1, "a Manutenção sai e o ponto volta (%d)" % Partida.pontos_livres())
	ok("Manutenção" in m.hud._aviso.text or m.hud._avisos.any(func(a: String) -> bool: return "Manutenção" in a), "e a tela avisa")
	ok(Partida.mudou_versao and m.jogador.ferramenta == 1, "fica fora do ranking novo, com a pistola na mão")
	m.hud.continuar()
	await passos(70)
	ok(Partida.potes_por_minuto() > 0, "a máquina que estava quebrada trabalha")
	m.salvar()
	_reabrir()
	ok(Partida.pontos_livres() == 1, "abrir de novo não dá outro ponto")
	# o que vai para o servidor
	ok(Partida.skills_na_rede(true) == ["coleta", "firme", "concentrado"] and Partida.skills_na_rede(false) == ["coleta", "firme", "manutencao", "concentrado"], "o servidor de antes recebe a lista como ele a conhece")
	Partida.skills.assign(["pasto", "coleta", "reguladas", "firme", "lote", "concentrado", "negociador", "transporte"])
	ok(Partida.skills_na_rede(false).size() == 8 and not "transporte" in Partida.skills_na_rede(false) and Partida.skills.size() == 8, "e nunca mais de 8")
	ok(Dados.SKILLS["OPERAÇÃO"].size() == 3 and Barra.FERRAMENTAS.size() == 2, "sobram 3 skills em OPERAÇÃO e 2 ferramentas")


## O registro das ações: faz cada uma pelo mesmo caminho do jogador, e lê as frases na tela do dono do jogo.
func _registro() -> void:
	print("Registro das ações")
	var pid := await _subir_servidor()
	if pid <= 0:
		return
	await novo_mundo()
	Rede.nome = "Ana Teste"
	Rede.respondeu = true
	await Rede._pedir("/nome", {"chave": Rede.chave, "nome": "Ana Teste"})
	await Rede._ver_versao()
	_reabrir()
	ok(Rede.sabe_passos and m.hud._passos.visible and not Rede.passos, "a pergunta aparece na tela de início, e nada vem ligado")
	m.hud.continuar()
	ok(not Partida.jogando, "o jogo espera a resposta")
	m.hud._passos.responder(false)
	m.hud.continuar()
	await passos(0.2)
	m.jogador.global_position = PORTA
	m.hud.abrir_loja(true)
	m.hud.abrir_loja(false)
	await Rede._mandar_passos()
	ok(Registro.fila.is_empty() and Registro.lote.is_empty() and not FileAccess.file_exists(Registro._arquivo()) and (await _frases()).is_empty(), "quem não aceita não registra nem envia nada")
	_reabrir()
	ok(not m.hud._passos.visible, "e a pergunta não volta")

	# aceita e joga
	Rede.definir_passos(true)
	Salvo.apagar()
	m._apagada = true
	m.free()
	_abrir_jogo()
	m.hud.continuar()
	await passos(0.2)
	var j: Jogador = m.jogador
	Partida.saldo = 1e6
	j.global_position = Vector3(0, 0.1, 10)
	_tecla(KEY_B)
	j.global_position = PORTA
	_tecla(KEY_B)
	ok(m.hud._loja.visible, "a loja abriu")
	m.hud.abrir_loja(false)
	m.hud.abrir_skills(true)
	m.hud.abrir_skills(false)
	m.hud.abrir_ranking(true)
	m.hud.abrir_ranking(false)
	# máquina: compra, gira, muda, vende, demole, sem dinheiro e sem espaço
	var q: Peca = m.construir("maquina", Vector2i(30, 20), 0)
	var mudar := func(p: Peca, cel: Vector2i, g: int) -> void:
		j.mover_peca(p)
		j.celula = cel
		j.giro = g
		j.fixar()
	mudar.call(q, Vector2i(30, 20), 1)
	mudar.call(q, Vector2i(34, 20), 1)
	j.mover_peca(q)
	j.cancelar()
	j.mover_peca(q)
	j.vender()
	m.demolir(m.construir("maquina", Vector2i(30, 20), 0))
	m.construir("maquina", Vector2i(0, -48), 0)
	Partida.saldo = 10.0
	m.construir("maquina", Vector2i(30, 20), 0)
	Partida.saldo = 1e6
	# vaca com a plataforma, um posto ligado a ela, e desligado
	m.construir_vaca("girolando", Vector2i(30, 30), 0)
	var c: Peca = m.pecas[-1]
	var posto: Peca = null
	var e: Dictionary = c.encaixes()[0]
	for g in 4:
		for x in range(-3, 6):
			for z in range(-3, 6):
				var cel := Vector2i(30 + x, 30 + z)
				if not posto and m.pode_colocar("posto", cel, g):
					posto = m.colocar("posto", cel, g)
					if not c in posto.fontes:
						m._tirar_do_mapa(posto)
						posto.free()
						posto = null
	ok(posto != null, "um posto encostado na plataforma (%s)" % [e.fora])
	await passos(0.1)
	m.demolir(posto)
	await passos(0.1)
	m.por_esteiras("esteira", [] as Array[Vector2i], [] as Array[int])
	Partida.metros_gratis = 0
	Partida.comprar("esteira", 7)
	Partida.comprar("esteira", 5)
	# potes, cocho e caminhão
	var pote: Produto = m.criar_produto(j.global_position + Vector3(0, 1, 2))
	j.pegar(pote)
	j.largar()
	j.pegar(pote)
	j.lancar()
	j.alvo = c
	j.interagir()
	m.caminhao.potes = 40
	j.alvo = m.caminhao
	j.interagir()
	# o progresso
	Partida.pontos_ganhos = 2
	Partida.aprender("pasto")
	Partida.missao_feita.emit(3)
	Partida.promovido.emit(1)      # a patente é do Modo livre, e este teste corre
	Partida.faturamento = Dados.META - 100.0
	Partida.vender(1)
	m.hud.continuar()
	# as pessoas
	m.sala.falar(1)
	m.hud.trocar_microfone()
	m.hud.trocar_microfone()
	m.sala._receber([{"jogador": "a".repeat(24), "nome": "Beto Visita", "cara": 0, "vez": 0, "fala": 0, "t": 0, "passos": [0, 0, 0, 0, 0]}], 0.0)
	Registro.anotar("visitou")
	Registro.anotar("voltou")

	# sem internet
	var certo := Rede.servidor
	Rede.servidor = "http://127.0.0.1:9"
	var antes := Registro.fila.size()
	await Rede._mandar_passos()
	var preso: String = Registro.lote.get("lote", "")
	ok(preso != "" and Registro.lote.passos.size() == antes and FileAccess.file_exists(Registro._arquivo()), "sem internet, as ações ficam guardadas no computador (%d)" % antes)
	_reabrir()
	Registro.abrir()
	ok(Registro.lote.get("lote", "") == preso, "e continuam lá depois de fechar o jogo")
	Rede.servidor = certo
	Registro.entrou_em = Time.get_ticks_msec()
	Registro.sair()
	await Rede._mandar_passos()
	ok(Registro.fila.is_empty() and Registro.lote.is_empty() and not FileAccess.file_exists(Registro._arquivo()), "com a internet de volta, vai tudo")

	var frases := await _frases()
	var vistas := {}
	for f: Dictionary in frases:
		vistas[f.acao] = vistas.get(f.acao, []) + [f.frase.get_slice(") ", 1) if not "(" in f.frase.substr(20) else f.frase.substr(f.frase.find(") ") + 2)]
	var exemplos: Array = JSON.parse_string(FileAccess.get_file_as_string("res://testes/passos.json"))
	var falta := exemplos.filter(func(x: Dictionary) -> bool: return not vistas.has(x.a)).map(func(x: Dictionary) -> String: return x.a)
	ok(falta.is_empty(), "cada ação da lista deixou a sua frase %s" % [falta])
	for x: Array in [["entrou", "entrou no jogo"], ["comecou", "começou uma partida nova"], ["longe", "tentou abrir a loja longe da casa"], ["abriu", "abriu a loja"], ["girou", "girou 1 máquina de whey"], ["moveu", "mudou 1 máquina de whey de lugar"],
			["sem_espaco", "tentou colocar 1 máquina de whey, mas não cabia"], ["sem_dinheiro", "tentou comprar 1 máquina de whey, mas faltou dinheiro"], ["ligou", "ligou uma plataforma de ordenha a um posto de coleta"], ["desligou", "desligou uma plataforma de ordenha de um posto de coleta"],
			["cocho", "encheu o cocho"], ["pegou", "pegou 2 potes de whey"], ["largou", "largou 1 pote de whey"], ["lancou", "lançou 1 pote de whey"], ["caminhao", "despachou o caminhão com 40 potes"], ["skill", "fez uma melhoria: Pasto melhor"], ["missao", "cumpriu a missão: Primeira skill"],
			["patente", "subiu para a patente Prata"], ["chat", "conversou no chat: \"Que fazenda bonita!\""], ["microfone", "desligou o microfone"], ["recebeu", "recebeu uma visita"]]:
		ok(x[1] in vistas.get(x[0], []), "%s: %s" % [x[0], vistas.get(x[0], [])])
	ok(vistas.get("comprou", []).any(func(t: String) -> bool: return t.begins_with("comprou e colocou 1 vaca Girolando com a plataforma por $ ")) and vistas.get("comprou", []).any(func(t: String) -> bool: return t.begins_with("comprou e colocou 12 metros de esteira por $ ")), "compras com o valor, e os metros somados em uma linha: %s" % [vistas.get("comprou", [])])
	ok(vistas.moveu.size() == 1 and vistas.girou.size() == 1, "pegar e desistir não conta como mudança")
	ok(not "Ana" in str(frases) and not "Beto" in str(frases), "nenhum nome aparece")
	for f: Dictionary in frases.slice(0, 4):
		print("         ", f.quando, "  ", f.frase)

	# limites e custo
	for i in 5000:
		Registro.anotar("abriu", {"k": ["loja", "skills", "ranking", "prefs"][i % 4]})
	ok(Registro.fila.size() == 4, "quem repete a mesma coisa sem parar não enche a lista")
	for i in 4000:
		Registro.fila.append({"a": "cocho", "q": i, "n": 1})
	Registro.anotar("cocho")
	ok(Registro.fila.size() == Registro.FILA_MAX and Registro.fila[-1].q > 5000, "sem internet por muito tempo, ficam só as 3.000 mais novas")
	var t0 := Time.get_ticks_usec()
	for i in 1000:
		Registro.anotar("cocho", {"k": str(i)})
	ok(Time.get_ticks_usec() - t0 < 200_000, "anotar é instantâneo (%.3f ms cada)" % ((Time.get_ticks_usec() - t0) / 1e6))
	# desligar
	Rede.definir_passos(false)
	await Rede._mandar_passos()
	ok(Registro.fila.is_empty() and not Rede.tirar_passos and (await _frases()).is_empty(), "desligar apaga o que já foi para o servidor")
	Rede.sabe_passos = false
	Rede.soube_passos = false
	_baixar_servidor(pid)


## O que a tela do dono do jogo mostra.
func _frases() -> Array:
	var d := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - 3 * 3600)
	var r := await Rede._pedir("/painel/passos", {"senha": "senha-de-teste", "de": d, "ate": d, "id": "", "acao": ""})
	ok(r.codigo == 200, "a tela do dono do jogo responde")
	return r.dados.get("passos", [])


## Cada vaca diz quanto está dando. O posto tira o leite na hora: o guardado fica em zero, e era só ele que a tela mostrava.
func _leite() -> void:
	print("Quanto cada vaca dá")
	await novo_mundo()
	Partida.saldo = 1e6
	var j: Jogador = m.jogador
	var posto: Peca = m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "posto")[0]
	var receptor: Peca = m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "receptor")[0]
	var diz := func(v: Vaca) -> String:
		j.alvo = v
		return j.dica()
	# a fábrica do Pedro: duas plataformas no mesmo cano, uma Gir e uma Girolando
	m.vacas[0].cercado.racao = Dados.COCHO_S
	var gir: Vaca = m.vacas[0]
	m.soltar_vaca(gir)
	m.retirar(m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "cercado")[0])
	var a: Peca = m.por_peca("cercado", Vector2i(-3, 13), 0)
	var b: Peca = m.por_peca("cercado", Vector2i(-6, 13), 0)
	for x in range(-5, 1):
		if not m.canos.has(Vector2i(x, 10)):
			m.por_peca("tubo", Vector2i(x, 10), 0)
	for c in [Vector2i(-2, 11), Vector2i(-2, 12), Vector2i(-5, 11), Vector2i(-5, 12)]:
		if not m.canos.has(c):
			m.por_peca("tubo", c, 0)
	m.prender_vaca(gir, a)
	var nova: Vaca = m.chegar_vaca("girolando")
	m.prender_vaca(nova, b)
	m.recalcular()
	ok(a.falta == "" and b.falta == "" and posto.fontes.size() == 2, "preparo: as duas ligadas ao mesmo posto (%s | %s)" % [a.falta, b.falta])
	await passos(5)
	ok(int(nova.leite) == 0 and diz.call(nova) == "Girolando: dando 7,5 L por segundo", "com o posto tirando tudo na hora, a vaca mostra o que dá: " + diz.call(nova))
	ok(diz.call(gir) == "Gir Leiteiro: dando 5 L por segundo", "e a outra, o dela: " + diz.call(gir))
	perto(gir.ritmo() + nova.ritmo(), posto._vazao, 0.1, "a soma é o que o posto diz que tira")
	ok("Girolando dando 7,5 L por segundo, ração para" in b.descricao(), "a plataforma também diz: " + b.descricao())
	receptor.estoque = Dados.RECEPTOR_L
	for p in m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "maquina"):
		p.lote = 1e6
	await passos(14)
	ok(diz.call(nova) == "Girolando: úbere cheio, esperando o posto   •   50 L guardados", "receptor cheio: " + diz.call(nova))
	ok("úbere cheio" in b.descricao(), "e a plataforma: " + b.descricao())
	receptor.estoque = 0.0
	await passos(12)
	ok(diz.call(nova) == "Girolando: dando 7,5 L por segundo", "o receptor abriu lugar: volta a dar tudo")
	b.racao = 0.0
	await passos(1)
	ok(diz.call(nova) == "Girolando: parada, sem ração" and "SEM RAÇÃO" in b.descricao() and diz.call(gir) == "Gir Leiteiro: dando 5 L por segundo", "sem ração, diz o motivo: " + diz.call(nova))
	b.racao = Dados.COCHO_S
	m.retirar(m.canos[Vector2i(-5, 11)])
	await passos(1)
	ok("ligue a SAÍDA a um posto de coleta" in diz.call(nova) and diz.call(nova).begins_with("Girolando: parada"), "sem cano, diz o que ligar: " + diz.call(nova))
	m.soltar_vaca(nova)
	ok(diz.call(nova) == "Girolando: leve para uma plataforma de ordenha", "fora da plataforma: " + diz.call(nova))
	Partida.skills.append("pasto")
	await passos(1)
	ok(diz.call(gir) == "Gir Leiteiro: dando 6 L por segundo", "com a skill Pasto melhor, o número acompanha: " + diz.call(gir))
	Partida.skills.clear()
	for raca: String in Dados.RACAS:
		while not a.vacas.is_empty():
			m.soltar_vaca(a.vacas[0])
		var n: int = Dados.RACAS[raca].por_cercado
		for i in n:
			m.prender_vaca(m.chegar_vaca(raca), a)
		a.racao = Dados.COCHO_S
		await passos(3)
		perto(a.vacas.reduce(func(s: float, v: Vaca) -> float: return s + v.ritmo(), 0.0), posto._vazao, 0.15, "%s: a tela da vaca e a do posto combinam" % Dados.RACAS[raca].nome)
		ok(("%d vacas Jersey dando 20 L" % n if n == 2 else Dados.RACAS[raca].nome + " dando") in a.descricao(), "a plataforma: " + a.descricao())
	# salvar, fechar e abrir: as ligações ficam
	m.por_peca("tubo", Vector2i(-5, 11), 0)
	m.recalcular()
	var ligadas: int = posto.fontes.size()
	_reabrir()
	m.hud.continuar()
	await passos(1)
	ok(ligadas == 2 and m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "posto")[0].fontes.size() == 2, "ao reabrir, as duas plataformas continuam ligadas")


## Puxar o leite de pote em pote não pode reduzir a produção.
func _lotes() -> void:
	print("Leite em lotes")
	await _dois_postos()
	for caso: Array in [[8, 200.0, 80.0], [8, 100.0, 40.0], [3, 40.0, 16.0], [1, 5.0, 2.0]]:      # máquinas, L/s que chegam, potes/min
		await novo_mundo()
		var r: Peca = m.por_peca("receptor", Vector2i(20, 20), 0)
		m.por_peca("posto", Vector2i(20, 22), 0)
		for x in range(20, 38):
			m.por_peca("tubo", Vector2i(x, 19), 0)
		var ms: Array[Peca] = []
		for i in caso[0]:
			ms.append(m.por_peca("maquina", Vector2i(20 + 2 * i, 16), 0))
			m.por_peca("embaladora", Vector2i(20 + 2 * i, 14), 0)
		m.recalcular()
		for p: Peca in m.pecas:      # encaixada, mas parada: não puxa o whey, quem conta é o teste
			if p.tipo == "embaladora":
				p.falta = "teste"
		var feito := 0.0
		var perdido := 0.0
		for i in 60 * 150:
			perdido += maxf(0.0, r.estoque + caso[1] / 60.0 - Dados.RECEPTOR_L)
			r.estoque = minf(Dados.RECEPTOR_L, r.estoque + caso[1] / 60.0)
			await get_tree().physics_frame
			for q in ms:
				if i >= 60 * 30:      # os primeiros 30 s são para encher
					feito += q.estoque
				q.estoque = 0.0
		perto(feito / 2.0, caso[2], maxf(0.6, caso[2] * 0.02), "%d máquinas com %d L/s fazem %d potes/min" % [caso[0], caso[1], caso[2]])
		ok(perdido < 0.01, "e o receptor não transborda (%d L)" % perdido)


## Canos só se ligam quando o jogador liga, e quando faz sentido.
func _canos() -> void:
	print("Canos")
	await novo_mundo()
	Partida.saldo = 1000000
	var avisos: Array[String] = []
	Partida.aviso.connect(func(t: String) -> void: avisos.append(t))
	var ligado := func(a: Vector2i, b: Vector2i) -> bool: return m.juntos(a, b)
	ok(ligado.call(Vector2i(0, 8), Vector2i(0, 9)) and m.pecas.all(func(q: Peca) -> bool: return q.falta == ""), "a fábrica do começo já vem ligada")
	# receptor > máquina > embaladora, com os dois canos lado a lado
	var r: Peca = m.colocar("receptor", Vector2i(20, 20), 0)      # SAÍDA em (20, 19)
	var q: Peca = m.colocar("maquina", Vector2i(24, 10), 0)       # ENTRADA em (24, 13), SAÍDA em (24, 9)
	var e: Peca = m.colocar("embaladora", Vector2i(30, 20), 2)    # ENTRADA em (31, 19)
	var bocais := {}
	for p: Peca in [r, q, e]:
		for b in p.encaixes():
			bocais[[p, b.sai]] = b.fora
	var sr: Vector2i = bocais[[r, true]]
	var eq: Vector2i = bocais[[q, false]]
	var sq: Vector2i = bocais[[q, true]]
	var ee: Vector2i = bocais[[e, false]]
	var t := Traco.new(m, "tubo")
	t.mirar(sr, 0)
	t.comecar()
	t.mirar(Vector2i(sr.x, eq.y), 0)
	ok(t.construir() and not t.chegou(), "um trecho que ainda não chegou em nada continua")
	t.mirar(eq + Vector2i(0, -1), 0)      # em cima da máquina
	ok(t.cels[-1] == eq and t.cabe(), "mirando na máquina, o cano para na frente da ENTRADA")
	ok(t.construir() and t.chegou() and q.fontes == ([r] as Array[Peca]), "e a construção termina quando encaixa")
	# o cano de whey passa colado no de leite
	var lado := Vector2i(sr.x + 1, eq.y + 2)
	ok(_reta("tubo", lado, lado + Vector2i(0, 3), 0), "um cano passa colado em outro")
	ok(not ligado.call(lado, lado + Vector2i(-1, 0)) and m._rede_de[lado] != m._rede_de[sr], "e eles não se juntam")
	ok(m.canos[lado]._forma[0][1] == 0 and m.canos[lado + Vector2i(-1, 0)]._forma[0][0] == 0, "nem no desenho")
	# sem sentido
	var w := Traco.new(m, "tubo")
	w.mirar(sq, 0)
	w.comecar()
	w.mirar(sq + Vector2i(3, 0), 0)
	w.construir()
	var saldo := Partida.saldo
	var n: int = m.canos.size()
	w.mirar(sr + Vector2i(0, -3), 0)
	ok(not w.cabe() and not w.construir() and "whey" in avisos[-1] and "leite do receptor" in avisos[-1] and m.canos.size() == n and Partida.saldo == saldo, "whey não liga no cano de leite, e nada é cobrado (%s)" % avisos[-1])
	w.mirar(ee, 0)
	ok(w.construir() and w.chegou() and e.fontes == ([q] as Array[Peca]), "mas liga na embaladora")
	ok(m.o_que_liga(m.canos[sr]) == "leva leite do receptor para a máquina" and m.o_que_liga(m.canos[ee]) == "leva whey da máquina para a embaladora", "cada cano leva um produto só")
	# ramo e ponta com ponta
	var q2: Peca = m.colocar("maquina", Vector2i(16, 10), 0)
	var eq2: Vector2i = q2.encaixes().filter(func(b: Dictionary) -> bool: return not b.sai)[0].fora
	var ramo := Traco.new(m, "tubo")
	ramo.mirar(eq2, 0)
	ramo.comecar()
	ramo.mirar(Vector2i(sr.x, eq2.y), 0)
	ok(ramo.cabe() and ramo.novas().size() == sr.x - eq2.x and ramo.construir() and ramo.chegou() and q2.fontes == ([r] as Array[Peca]), "clicando no cano, o ramo liga nele")
	_reta("tubo", Vector2i(-30, 30), Vector2i(-27, 30), 0)
	_reta("tubo", Vector2i(-26, 30), Vector2i(-24, 30), 0)
	ok(ligado.call(Vector2i(-27, 30), Vector2i(-26, 30)), "ponta de frente para ponta: continua o mesmo cano")
	_reta("tubo", Vector2i(-30, 31), Vector2i(-24, 31), 0)
	ok(range(-30, -23).all(func(x: int) -> bool: return not ligado.call(Vector2i(x, 30), Vector2i(x, 31))), "dois canos em paralelo, sete metros: nenhuma ligação")
	saldo = Partida.saldo
	ok(_reta("tubo", Vector2i(-24, 30), Vector2i(-24, 31), 0) and ligado.call(Vector2i(-24, 30), Vector2i(-24, 31)) and Partida.saldo == saldo, "de um cano para o vizinho: liga sem gastar tubo")
	# mover
	var p: Peca = m.canos[Vector2i(-28, 30)]
	m.retirar(p)
	ok(m._rede_de[Vector2i(-29, 30)] != m._rede_de[Vector2i(-27, 30)] and m.canos[Vector2i(-29, 30)]._forma[0][0] == 0, "tirar um pedaço abre o cano")
	m.fixar(p, Vector2i(-28, 30), 1)
	ok(p.ramos == 3 and m._rede_de[Vector2i(-29, 30)] == m._rede_de[Vector2i(-27, 30)] and not ligado.call(Vector2i(-28, 30), Vector2i(-28, 31)), "no mesmo lugar, liga como antes")
	m.retirar(p)
	m.fixar(p, Vector2i(-35, 30), 1)
	m.retirar(p)
	m.fixar(p, Vector2i(-28, 30), 1)
	ok(p.ramos == 3, "vindo de outro lugar, tapa o buraco e não liga no de baixo")
	var meio: Peca = m.canos[eq + Vector2i(-1, 0)]      # um pedaço do cano de leite
	_reta("tubo", sq + Vector2i(1, 0), sq + Vector2i(1, -4), 0)
	m.retirar(meio)
	var livre := sq + Vector2i(1, -5)
	m.fixar(meio, livre, 0)
	ok(ligado.call(livre, livre + Vector2i(0, 1)), "um pedaço posto na ponta solta emenda nela")
	m.retirar(meio)
	m.fixar(meio, eq + Vector2i(-1, 0), 0)
	ok(q.fontes == ([r] as Array[Peca]), "e de volta ao buraco, a máquina volta a receber leite")
	# pontas abertas
	var longe := Vector2i(-40, -30)
	_reta("tubo", longe, longe + Vector2i(0, 6), 0)
	_reta("tubo", longe + Vector2i(1, 3), longe + Vector2i(1, 3), 1)
	ok(ligado.call(longe + Vector2i(0, 3), longe + Vector2i(1, 3)), "um metro solto, com a ponta no meio de outro cano, liga nele")
	_reta("tubo", longe + Vector2i(5, 1), longe + Vector2i(1, 1), 0)
	ok(ligado.call(longe + Vector2i(0, 1), longe + Vector2i(1, 1)), "e a ponta de um trecho também")
	_reta("tubo", longe + Vector2i(-1, 0), longe + Vector2i(-1, 5), 0)
	ok(range(0, 6).all(func(z: int) -> bool: return not ligado.call(longe + Vector2i(-1, z), longe + Vector2i(0, z))), "mas quem só passa do lado continua separado")
	var e3: Peca = m.colocar("embaladora", Vector2i(38, 0), 0)
	var ee3: Vector2i = e3.encaixes()[0].fora
	_reta("tubo", ee3, ee3, 0)
	_reta("tubo", Vector2i(ee.x, ee.y), Vector2i(ee.x, ee.y - 3), 0)
	var y := Traco.new(m, "tubo")
	y.mirar(Vector2i(ee.x, ee.y - 3), 0)
	y.comecar()
	y.mirar(Vector2i(ee3.x + 1, ee.y - 3), 0)
	y.construir()
	y.mirar(Vector2i(ee3.x + 1, ee3.y), 0)
	ok(y.construir() and y.chegou() and e3.fontes == ([q] as Array[Peca]), "em esquina, o cano de whey liga na ENTRADA que ainda não o recebia")
	avisos.clear()
	_reta("tubo", sq + Vector2i(1, -4), sq + Vector2i(1, -8), 0)
	var dw := sq + Vector2i(1, -8)
	_reta("tubo", dw + Vector2i(-6, -1), dw + Vector2i(6, -1), 0)
	ok(m._rede_de[dw] == m._rede_de[dw + Vector2i(0, -1)], "um cano que ainda não leva nada aceita qualquer produto")
	var r5: Peca = m.colocar("receptor", Vector2i(sq.x - 4, sq.y), 0)
	var s5: Vector2i = r5.encaixes().filter(func(b: Dictionary) -> bool: return b.sai)[0].fora
	_reta("tubo", s5, Vector2i(s5.x, dw.y), 0)
	var topo := Vector2i(s5.x, dw.y)
	ok(m.canos.has(topo + Vector2i(0, -1)) and not ligado.call(topo, topo + Vector2i(0, -1)) and "Não dá para ligar" in avisos[-1] and "Não dá para ligar" in m.canos[topo].descricao(), "leite com a ponta no cano de whey não liga, e o jogo diz por quê")
	# salvar e visitar
	var ramos := {}
	for c: Vector2i in m.canos:
		ramos[c] = m.canos[c].ramos
	var foto := Salvo.fotografar(m)
	var planta: Array = m.planta()
	_reabrir()
	ok(ramos.keys().all(func(c: Vector2i) -> bool: return m.canos[c].ramos == ramos[c]), "salvar e abrir mantém as ligações")
	m.aplicar_fazenda({"skills": [], "fat": 0.0, "missao": 0, "planta": planta, "vacas": []})
	ok(ramos.keys().all(func(c: Vector2i) -> bool: return m.canos[c].ramos == ramos[c]), "e quem visita vê os canos iguais")
	var onde2 := Vector2i(16, 10)
	# partida de antes do 0.16.7: os paralelos se soltam e nenhuma máquina para
	await novo_mundo()
	for x: Dictionary in foto.pecas:
		x.erase("ramos")
	Salvo.guardar(foto, true)
	_reabrir(false)
	ok(range(-30, -23).all(func(x: int) -> bool: return not ligado.call(Vector2i(x, 30), Vector2i(x, 31))) and ligado.call(Vector2i(-30, 30), Vector2i(-29, 30)), "partida antiga: os canos em paralelo se soltam")
	var parou: Array = m.pecas.filter(func(k: Peca) -> bool: return k.falta != "" and not (k.tipo == "receptor" and "ENTRADA" in k.falta) and k.celula != onde2)
	ok(m.pecas.any(func(k: Peca) -> bool: return k.celula == onde2 and "SAÍDA" in k.falta) and parou.is_empty(), "e nenhuma máquina para " + str(parou.map(func(k: Peca) -> String: return k.tipo + ": " + k.falta)))

	# partida antiga em que o leite só passava pela lateral, em uma volta em U: aqui a ligação fica
	await novo_mundo()
	var r3: Peca = m.colocar("receptor", Vector2i(20, 30), 0)
	var q3: Peca = m.colocar("maquina", Vector2i(18, 34), 2)
	var de: Vector2i = r3.encaixes().filter(func(b: Dictionary) -> bool: return b.sai)[0].fora
	var ate: Vector2i = q3.encaixes().filter(func(b: Dictionary) -> bool: return not b.sai)[0].fora
	for z in range(de.y - 5, de.y + 1):
		m.por_peca("tubo", Vector2i(de.x, z), 0)
	for z in range(de.y - 5, ate.y + 1):
		if m.pode_colocar("tubo", Vector2i(ate.x, z), 0):
			m.por_peca("tubo", Vector2i(ate.x, z), 2)
	m.recalcular()
	ok(q3.fontes == ([r3] as Array[Peca]), "preparo: a volta em U liga")
	var velha := Salvo.fotografar(m)
	for x: Dictionary in velha.pecas:
		x.erase("ramos")
	Salvo.guardar(velha, true)
	_reabrir(false)
	var q4: Peca = m.pecas.filter(func(k: Peca) -> bool: return k.celula == Vector2i(18, 34))[0]
	ok(q4.fontes.size() == 1, "a máquina que dependia da lateral não para")


## A cena da foto de 28/12: 1 m na ENTRADA da máquina, e a ponta de outro cano chegando pelo lado dele.
func _ponta_na_entrada() -> void:
	print("Ponta na entrada")
	for produto: String in ["receptor", "maquina", "posto"]:
		for ordem in 2:
			for metros in [1, 2]:
				await novo_mundo()
				Partida.saldo = 1000000
				var q: Peca = m.colocar("maquina", Vector2i(20, 10), 0)
				var ent: Vector2i = q.encaixes().filter(func(b: Dictionary) -> bool: return not b.sai)[0].fora
				var alto := ent + Vector2i(0, metros - 1)
				var o: Peca = m.colocar(produto, Vector2i(34, 30), 0)
				var sai: Vector2i = o.encaixes().filter(func(b: Dictionary) -> bool: return b.sai)[0].fora
				var canto := Vector2i(sai.x, ent.y)
				var faz := [func() -> bool: return _reta("tubo", ent, alto, 0),
					func() -> bool: return _reta("tubo", sai, canto, 0) and _reta("tubo", canto, ent + Vector2i(1, 0), 0)]
				if ordem:
					faz.reverse()
				ok(faz[0].call() and faz[1].call(), "preparo: %s, ordem %d, %d m" % [produto, ordem, metros])
				var ligou: bool = m.juntos(ent, ent + Vector2i(1, 0))
				if produto == "receptor":
					ok(ligou and q.fontes == ([o] as Array[Peca]), "leite do receptor: liga, e a máquina recebe")
				else:
					ok(not ligou and "Não dá para ligar" in m.canos[ent].descricao() and "Não dá para ligar" in m.canos[ent + Vector2i(1, 0)].descricao(), "produto errado: não liga, e os dois canos dizem por quê (%s)" % m.canos[ent].descricao())
				_reabrir()
				ok(m.juntos(ent, ent + Vector2i(1, 0)) == ligou, "e abrindo a partida continua igual")


## Dois canos se cruzam sem misturar.
func _cruzamento() -> void:
	print("Cruzamento")
	await novo_mundo()
	Partida.saldo = 1000000
	var avisos: Array[String] = []
	Partida.aviso.connect(func(t: String) -> void: avisos.append(t))
	var bocal := func(p: Peca, sai: bool) -> Vector2i: return p.encaixes().filter(func(b: Dictionary) -> bool: return b.sai == sai)[0].fora
	# leite de baixo para cima, whey da direita para a esquerda
	var r: Peca = m.colocar("receptor", Vector2i(20, 30), 0)
	var q: Peca = m.colocar("maquina", Vector2i(20, 10), 0)
	var q2: Peca = m.colocar("maquina", Vector2i(28, 20), 3)
	var e: Peca = m.colocar("embaladora", Vector2i(10, 20), 3)
	var lx: int = bocal.call(r, true).x
	ok(_reta("tubo", bocal.call(r, true), bocal.call(q, false), 0) and q.fontes == ([r] as Array[Peca]), "preparo: o cano de leite")
	var s: Vector2i = bocal.call(q2, true)
	var ent: Vector2i = bocal.call(e, false)
	ok(s.y == ent.y, "preparo: a SAÍDA e a ENTRADA do whey na mesma linha")
	var t := Traco.new(m, "tubo")
	t.mirar(s, 0)
	t.comecar()
	t.mirar(ent, 0)
	ok(not t.cabe() and "cruzamento" in t.motivo, "sem a peça, o jogo diz o que falta")
	var x := Vector2i(lx, s.y)
	var curva: Vector2i = bocal.call(r, true) + Vector2i(-8, 0)
	_reta("tubo", curva, curva + Vector2i(3, -3), 0)
	ok(m.construir("cruzamento", curva + Vector2i(3, 0), 0) == null and "curva" in avisos[-1], "na curva ele não entra, e o jogo diz por quê")
	var saldo := Partida.saldo
	ok(m.construir("cruzamento", x, 1) != null and saldo - Partida.saldo == 400.0 and m.construir("cruzamento", x, 1) == null, "entra em cima do cano, uma vez, por $ 400")
	ok(q.fontes == ([r] as Array[Peca]) and m.canos[x].ramos == 12, "e o leite continua passando")
	ok(m.canos[x]._forma[0] == [0, 0, 1, 1], "os dois lados livres ficam com a tampa laranja")
	saldo = Partida.saldo
	Partida.metros_gratis = 0
	t.mirar(ent, 0)
	ok(t.cabe() and t.novas().size() == s.x - ent.x and t.construir() and t.chegou(), "o cano de whey atravessa em um clique só")
	ok(saldo - Partida.saldo == (s.x - ent.x) * 200.0, "e o metro do cruzamento não é cobrado de novo")
	ok(e.fontes == ([q2] as Array[Peca]) and q.fontes == ([r] as Array[Peca]) and q2.fontes.is_empty(), "o whey chega na embaladora e o leite na máquina, sem misturar")
	ok(m.o_que_liga(m.canos[x]) == "por cima, leva whey da máquina para a embaladora   •   por baixo, leva leite do receptor para a máquina", "a tela diz o que passa em cada um (%s)" % m.o_que_liga(m.canos[x]))
	ok(m.canos[x].collision_layer == 1 and not m.pode_colocar("esteira", x, 0) and not m.pode_colocar("cercado", x, 0) and not m.pode_colocar("tubo", x, 0), "nada entra em cima dele")
	# parar no cruzamento e seguir do outro lado
	await novo_mundo()
	Partida.saldo = 1000000
	_reta("tubo", Vector2i(30, 20), Vector2i(30, 30), 0)
	m.construir("cruzamento", Vector2i(30, 25), 1)
	var a := Traco.new(m, "tubo")
	a.mirar(Vector2i(25, 25), 0)
	a.comecar()
	a.mirar(Vector2i(30, 25), 0)
	ok(a.construir() and a.chegou() and m.juntos(Vector2i(29, 25), Vector2i(30, 25)), "mirando no cruzamento, o cano encaixa nele")
	ok(_reta("tubo", Vector2i(30, 25), Vector2i(35, 25), 0) and m._rede(Vector2i(25, 25), Vector2i.LEFT) == m._rede(Vector2i(35, 25), Vector2i.LEFT) and m._rede_de[Vector2i(25, 25)] == m._rede_de[Vector2i(35, 25)] and m._rede_de[Vector2i(30, 20)] != m._rede_de[Vector2i(25, 25)], "e clicando nele, segue do outro lado, sem ligar no cano de baixo")
	# em uma junção antiga, separa os dois
	_reta("tubo", Vector2i(-30, 20), Vector2i(-30, 30), 0)
	_reta("tubo", Vector2i(-35, 25), Vector2i(-31, 25), 0)
	_reta("tubo", Vector2i(-25, 25), Vector2i(-29, 25), 0)
	ok(m._rede_de[Vector2i(-35, 25)] == m._rede_de[Vector2i(-30, 20)] and m._rede_de[Vector2i(-25, 25)] == m._rede_de[Vector2i(-30, 20)], "preparo: quatro canos em uma junção")
	m.construir("cruzamento", Vector2i(-30, 25), 0)
	ok(m._rede_de[Vector2i(-35, 25)] == m._rede_de[Vector2i(-25, 25)] and m._rede_de[Vector2i(-35, 25)] != m._rede_de[Vector2i(-30, 20)], "o cruzamento separa os dois")
	# mudar de lugar
	var c: Peca = m.canos[Vector2i(-30, 25)]
	m.retirar(c)
	ok(m._rede_de[Vector2i(-35, 25)] != m._rede_de[Vector2i(-25, 25)], "tirando a peça, os dois canos abrem")
	m.fixar(c, Vector2i(-30, 25), 1)
	ok(c.ramos == 15 and m._rede_de[Vector2i(-35, 25)] == m._rede_de[Vector2i(-25, 25)] and c.giro == 1, "de volta ao lugar, liga de novo")
	m.retirar(c)
	m.fixar(c, Vector2i(30, 22), 0)
	ok(c.ramos == 12 and m._rede_de[Vector2i(30, 20)] == m._rede_de[Vector2i(30, 30)], "em outro cano, entra no lugar do metro que estava ali")
	# salvar e visitar
	var foto := {}
	for k: Vector2i in m.canos:
		foto[k] = [m.canos[k].tipo, m.canos[k].ramos, m.canos[k]._forma[0]]
	var de_cima: int = m.canos[Vector2i(30, 25)].giro % 2
	var igual := func() -> bool: return m.canos.size() == foto.size() and foto.keys().all(func(k: Vector2i) -> bool: return [m.canos[k].tipo, m.canos[k].ramos, m.canos[k]._forma[0]] == foto[k]) and m.canos[Vector2i(30, 25)].giro % 2 == de_cima
	var planta: Array = m.planta()
	_reabrir()
	ok(igual.call(), "salvar e abrir mantém os cruzamentos")
	for i in 2:
		m.aplicar_fazenda({"skills": [], "fat": 0.0, "missao": 0, "planta": planta, "vacas": []})
	var em_ordem := func(l: Array) -> Array:      # a peça trocada vai para o fim da lista
		var o := range(0, l.size(), 4).map(func(i: int) -> Array: return l.slice(i, i + 4))
		o.sort()
		return o
	ok(igual.call(), "e quem visita vê igual")
	ok(em_ordem.call(m.planta()) == em_ordem.call(planta), "com a mesma planta")


## Um trecho de esteira ou tubo, como o jogador faz.
func _reta(tipo: String, a: Vector2i, b: Vector2i, giro: int) -> bool:
	var t := Traco.new(m, tipo)
	t.mirar(a, giro)
	if not t.comecar():
		return false
	t.mirar(b, giro)
	return t.construir()


## Esquerdo compra e segura; soltar coloca; direito cancela.
func _mouse() -> void:
	print("Botões do mouse")
	await novo_mundo(true)
	var avisos: Array[String] = []
	Partida.aviso.connect(func(t: String) -> void: avisos.append(t))
	Partida.saldo = 100000
	var j: Jogador = m.jogador
	var olhar := func(x: float, z: float) -> void:
		var o := j.camera.global_position
		j.rotation.y = atan2(o.x - x, o.z - z)
		j.camera.rotation.x = atan2(-o.y, Vector2(x - o.x, z - o.z).length())
		j._mostrar_molde()
	var clique := func() -> void:
		j._botao_esquerdo(true)
		j._botao_esquerdo(false)
	j.global_position = Vector3(20, 0.0, 24)
	await passos(0.2)
	# comprar
	j.por_na_mao("receptor")
	olhar.call(20.0, 21.0)
	j._botao_direito(true)
	ok(j.construindo == "" and Partida.saldo == 100000.0, "comprar: o direito cancela sem cobrar")
	j.por_na_mao("receptor")
	olhar.call(20.0, 21.0)
	j._botao_esquerdo(true)
	j._botao_esquerdo(false)
	var r: Peca = m.pecas[-1]
	ok(r.tipo == "receptor" and r.celula == Vector2i(19, 20) and j.construindo == "" and Partida.saldo == 97000.0, "comprar: o esquerdo coloca e cobra uma vez")
	j.por_na_mao("receptor")
	olhar.call(20.0, 21.0)
	j._botao_esquerdo(true)
	j._botao_esquerdo(false)
	ok(j.construindo == "receptor" and Partida.saldo == 97000.0, "não cabe: a peça continua na mão")
	j.cancelar()
	# esteira
	j.por_na_mao("esteira")
	olhar.call(22.5, 23.5)
	j._botao_esquerdo(true)
	olhar.call(22.5, 20.5)
	j._botao_esquerdo(false)
	ok(m.chao.has(Vector2i(22, 23)) and m.chao.has(Vector2i(22, 20)) and Partida.metros_gratis == 16 and j.construindo == "esteira", "esteira: segura o esquerdo, arrasta e solta. Ela continua na mão")
	olhar.call(24.5, 20.5)
	clique.call()
	ok(m.chao.has(Vector2i(24, 20)) and m.chao[Vector2i(22, 20)].giro == 1 and Partida.metros_gratis == 14, "e o próximo clique continua da ponta, que vira para o lado novo")
	j._botao_direito(true)
	ok(j.construindo == "" and m.chao.has(Vector2i(24, 20)), "o direito termina, e o que foi construído fica")
	# cruzamento, mirando no próprio cano
	var como_estava := [Partida.saldo, Partida.metros_gratis, j.giro]
	_reta("tubo", Vector2i(17, 20), Vector2i(17, 23), 0)
	var antes := Partida.saldo
	j.por_na_mao("cruzamento")
	j._girar()
	olhar.call(17.5, 21.5)
	clique.call()
	ok(m.canos[Vector2i(17, 21)].tipo == "cruzamento" and m.canos[Vector2i(17, 21)].giro % 2 == 1 and j.construindo == "" and antes - Partida.saldo == 400.0, "cruzamento: um clique em cima do cano coloca, e o [R] escolhe quem passa por cima")
	for z in range(20, 24):
		m._tirar_do_mapa(m.canos[Vector2i(17, z)])
	m.recalcular()
	Partida.saldo = como_estava[0]
	Partida.metros_gratis = como_estava[1]
	j.giro = como_estava[2]
	j.por_na_mao("esteira")
	olhar.call(17.5, 23.5)
	j._botao_esquerdo(true)
	olhar.call(17.5, 21.5)
	j._botao_direito(true)
	j._botao_esquerdo(false)
	ok(j.construindo == "" and Partida.metros_gratis == 14 and not m.chao.has(Vector2i(17, 23)), "esteira: o direito cancela no meio do arrasto")
	j.por_na_mao("esteira")
	olhar.call(17.5, 23.5)
	clique.call()
	ok(j.construindo == "esteira" and not m.chao.has(Vector2i(17, 23)), "o primeiro clique só marca o começo, sem cobrar")
	olhar.call(18.5, 23.5)
	olhar.call(18.5, 21.5)
	ok(j._molde2.visible and j._traco.cels.size() == 4 and j._traco.cels[1] == Vector2i(18, 23), "o molde faz a esquina, para o lado em que a mira saiu")
	j._girar()
	j._mostrar_molde()
	ok(j._traco.cels[1] == Vector2i(17, 22), "R troca o lado da esquina")
	clique.call()
	ok(m.chao.has(Vector2i(17, 21)) and m.chao.has(Vector2i(18, 21)) and m.chao[Vector2i(17, 23)].giro == 0 and m.chao[Vector2i(17, 21)].giro == 1 and Partida.metros_gratis == 10, "um clique constrói os dois lados da esquina")
	j.cancelar()
	for c: Vector2i in [Vector2i(17, 23), Vector2i(17, 22), Vector2i(17, 21), Vector2i(18, 21)]:
		m.retirar(m.chao[c])
	# mover
	avisos.clear()
	olhar.call(20.0, 21.5)
	j.alvo = r
	j._botao_esquerdo(true)
	j._botao_esquerdo(false)
	ok(r.celula == Vector2i(19, 20) and r in m.pecas and avisos.is_empty(), "um clique rápido na peça não muda ela de lugar")
	j.alvo = r
	j._botao_esquerdo(true)
	j._mostrar_molde()
	ok(j.movendo == r and j.celula == r.celula, "pegar a peça não faz ela pular")
	olhar.call(18.0, 21.5)
	j._botao_esquerdo(false)
	ok(j.movendo == null and r.celula == Vector2i(17, 20) and r in m.pecas and m.chao.get(Vector2i(17, 20)) == r and not m.chao.has(Vector2i(20, 20)), "soltar coloca a peça no lugar novo %s" % r.celula)
	j.alvo = r
	j._botao_esquerdo(true)
	olhar.call(16.0, 21.5)
	j._botao_direito(true)
	j._botao_esquerdo(false)
	ok(j.movendo == null and r.celula == Vector2i(17, 20) and r in m.pecas, "o direito cancela a mudança")
	olhar.call(18.0, 21.5)
	j.alvo = r
	j._botao_esquerdo(true)
	olhar.call(22.0, 21.5)
	j._botao_esquerdo(false)
	ok(r.celula == Vector2i(17, 20) and r in m.pecas and avisos.any(func(t: String) -> bool: return "voltou" in t), "soltar onde não cabe: volta para onde estava e avisa")
	# produto
	var p: Produto = m.criar_produto(Vector3(20, 1.5, 26))
	j.pegar(p)
	j._botao_direito(true)
	ok(j.segurando == null and p.linear_velocity.length() > 5.0, "o direito ainda lança o pote")
	# caminhão extra
	j.global_position = Vector3(24, 0.0, 2)
	var vaga: Peca = m.colocar("vaga", Vector2i(20, -7), 0)
	olhar.call(22.0, -3.0)
	j.alvo = vaga
	j._botao_esquerdo(true)
	j._mostrar_molde()
	j._botao_esquerdo(false)
	ok(vaga.celula == Vector2i(20, -7) and vaga.giro == 0 and vaga in m.pecas, "um clique rápido na vaga também não a muda de lugar")


func _linha_automatica() -> void:
	print("Linha automática")
	await novo_mundo()
	Partida.saldo = 100000
	m.jogador.pegar(m.vacas[0])
	m.vacas[0].global_position = Vector3(0.5, 0.8, 11.5)
	m.jogador.largar()
	var posto: Peca = m.pecas[4]
	ok(posto.tipo == "posto" and posto.destinos.size() == 1, "posto encostado no receptor se liga sozinho")
	ok(posto.vacas_ligadas().size() == 1, "o posto recebe da plataforma ligada pelo tubo")
	# troca a Gir por vacas fortes para encher o posto (10 potes/min = 1500 L/min)
	for i in 2:
		var c: Peca = m.colocar("cercado", Vector2i(2 + i * 3, 8), 0)
		m.prender_vaca(m.chegar_vaca("holandesa"), c)
	for c: Vector2i in [Vector2i(1, 8), Vector2i(1, 7), Vector2i(2, 7), Vector2i(3, 7), Vector2i(4, 7), Vector2i(5, 7), Vector2i(6, 7)]:
		m.colocar("tubo", c, 0)
	ok(posto.vacas_ligadas().size() == 3, "um tubo só junta o leite de 3 plataformas")
	# esteira da embaladora até o caminhão
	m.retirar(m.pecas[3])
	var emb: Peca = m.colocar("embaladora", Vector2i(3, -1), 1)
	ok(emb.fontes.is_empty() and m.pecas[2].falta != "", "embaladora longe: a máquina fica sem operar")
	for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, -1)]:
		m.colocar("tubo", c, 0)
	ok(emb.fontes.size() == 1 and m.pecas[2].falta == "", "o tubo leva o whey da máquina até ela")
	var s := emb.saida()
	var cel := Vector2i(floori(s.x), floori(s.z))
	ok(_reta("esteira", cel, cel + Vector2i(3, 0), 0), "esteira criada arrastando")
	ok(Partida.metros_gratis == 16, "usa os metros grátis primeiro")
	ok(_reta("esteira", cel + Vector2i(4, 0), Vector2i(cel.x + 4, -7), 0), "e vira a esquina até a rua")
	ok(m.docas.is_empty(), "longe do caminhão, a esteira não entrega")
	m.colocar("vaga", Vector2i(cel.x + 3, -19), 2)
	ok(m.docas.is_empty(), "nem do outro lado da rua")
	var perto_dele := Vector2i(1, -7)
	for x in range(cel.x + 3, 1, -1):
		m.colocar("esteira", Vector2i(x, -6), 3)
	m.retirar(m.chao[Vector2i(cel.x + 4, -7)])
	m.retirar(m.chao[Vector2i(cel.x + 4, -6)])
	m.colocar("esteira", Vector2i(cel.x + 4, -6), 3)
	m.colocar("esteira", Vector2i(1, -6), 0)
	var ponta: Peca = m.colocar("esteira", perto_dele, 0)
	ok(m.docas == {ponta: m.caminhao}, "encostada na rua, em frente ao caminhão, entrega nele")
	_aprender(["coleta", "firme"])
	var antes := Partida.saldo
	await passos(60)
	await passos(60)
	perto(Partida.potes_por_minuto(), 10, 1, "1 posto e 1 máquina fazem 10 potes/min")
	ok(antes - Partida.saldo > 20, "posto cobra salário e ração")
	ok(m.caminhao.potes >= 8, "os potes da esteira se empilham sozinhos no caminhão (%d)" % m.caminhao.potes)
	ok(m.gargalo() in ["coleta", "máquinas"], "gargalo: " + m.gargalo())
	m.caminhao.recarregar(99 - m.caminhao.potes)
	var vendidos := Partida.potes_vendidos
	await passos(8)
	ok(m.caminhao.fora and Partida.potes_vendidos - vendidos == 100, "com 100 potes, o caminhão sai sozinho")
	# tubo leva leite para longe
	var r2: Peca = m.colocar("receptor", Vector2i(20, 20), 1)
	var m2: Peca = m.colocar("maquina", Vector2i(28, 20), 1)
	ok(m2.fontes.is_empty(), "peças longe não se ligam")
	_reta("tubo", Vector2i(22, 20), Vector2i(27, 20), 0)
	ok(m2.fontes == ([r2] as Array[Peca]), "tubo liga receptor e máquina")
	var t0: Peca = m.canos[Vector2i(22, 20)]
	ok(t0.descricao() == "Tubo: leva leite do receptor para a máquina", "a tela diz o que o tubo leva (%s)" % t0.descricao())
	ok(t0._forma[0] == [1, 2, 0, 0] and m.canos[Vector2i(27, 20)]._forma[0] == [2, 1, 0, 0], "as duas pontas encaixam nas peças")
	m.retirar(m2)
	ok(m.canos[Vector2i(27, 20)]._forma[0] == [0, 1, 0, 0] and "não liga nada" in t0.descricao(), "sem a máquina, a ponta fica solta e a tela avisa")
	m.fixar(m2, Vector2i(28, 20), 1)
	ok(m2.fontes == ([r2] as Array[Peca]), "devolvendo a máquina, liga de novo")
	# posto longe: o leite só chega pelo tubo, que passa por baixo de uma esteira e de um cercado
	await novo_mundo()
	var coleta: Peca = m.pecas[4]
	m.retirar(coleta)
	m.fixar(coleta, Vector2i(-9, 6), 1)
	m.colocar("esteira", Vector2i(-6, 6), 0)
	m.prender_vaca(m.vacas[0], m.colocar("cercado", Vector2i(-5, 5), 0))
	_reta("tubo", Vector2i(-4, 4), Vector2i(-10, 4), 0)      # da saída da plataforma, dando a volta, até a entrada do posto
	_reta("tubo", Vector2i(-10, 4), Vector2i(-10, 6), 0)
	ok(m.canos[Vector2i(-6, 4)].descricao().begins_with("Tubo: leva leite da plataforma de ordenha para o posto"), "o tubo diz que leva o leite da plataforma")
	ok(_reta("tubo", Vector2i(-7, 6), Vector2i(0, 6), 0), "tubo passa sob a esteira e o cercado")
	var tubos := range(-7, 1).map(func(x: int) -> Peca: return m.canos[Vector2i(x, 6)])
	ok(tubos.map(func(q: Peca) -> bool: return q._forma[1]) == [false, false, true, true, true, false, false, false], "e vai por baixo da terra só no cercado")
	ok(tubos.map(func(q: Peca) -> int: return q.collision_layer) == [1, 8, 8, 8, 8, 1, 1, 1], "onde ele aparece, é sólido")
	ok(tubos.all(func(q: Peca) -> bool: return q._cano.get_child_count() > 0 and q.position.y == 0.0 and Peca.ALTURA_TUBO < 0.5), "o tubo fica perto do chão")
	await passos(10)
	perto(m.pecas[1].estoque, 50, 1, "o leite chega ao receptor só pelo tubo")
	ok(tubos[0].descricao() == "Tubo: leva leite do posto para o receptor (5 L por segundo)", "e o tubo mostra o leite passando (%s)" % tubos[0].descricao())


## Os potes não podem cair nas curvas da esteira.
func _curvas() -> void:
	for lado: int in [1, -1]:
		await novo_mundo()
		# reta de 5 m, curva, reta de 5 m, curva, reta de 5 m
		for i in 5:
			m.colocar("esteira", Vector2i(20 + i * lado, 20), 1 if lado > 0 else 3)
		for i in 5:
			m.colocar("esteira", Vector2i(20 + 5 * lado, 20 - i), 0)
		for i in 5:
			m.colocar("esteira", Vector2i(20 + (5 + i) * lado, 15), 1 if lado > 0 else 3)
		var ps: Array = []
		for i in 6:
			var p: Produto = m.criar_produto(Vector3(20.5, 1.0, 20.5))
			p.rotation.y = i * 0.5
			ps.append(p)
			await passos(1.5)
		await passos(1.0)
		var caidos := 0
		var chegaram := 0
		for i in 20 * 60:
			await get_tree().physics_frame
			for p: Produto in ps:
				if p.freeze:
					continue
				var chegou := (p.global_position.x - 20.5) * lado > 8.0
				if chegou or p.global_position.y < 0.7:
					chegaram += int(chegou)
					caidos += int(not chegou)
					p.freeze = true      # recolhe, como faria a máquina no fim da esteira
					p.global_position = Vector3(20, 9, 30 + ps.find(p) * 2)
		ok(chegaram == 6, "6 produtos passam por 2 curvas para %s (%d caíram)" % ["a direita" if lado > 0 else "a esquerda", caidos])


func _limites() -> void:
	print("Terreno")
	await novo_mundo()
	ok(not m.pode_colocar("maquina", Vector2i(49, 0), 0), "não constrói para fora da cerca")
	ok(not m.pode_colocar("maquina", Vector2i(10, -10), 0), "não constrói na rua do caminhão")
	ok(not m.pode_colocar("receptor", Vector2i(0, 2), 0), "não constrói em cima de outra peça")
	var j: Jogador = m.jogador
	for alvo: Vector3 in [Vector3(48, 0.2, 20), Vector3(-48, 0.2, 0), Vector3(15, 0.2, 48), Vector3(48, 3.0, -9)]:
		j.global_position = alvo
		for i in 90:
			j.velocity = Vector3(signf(alvo.x) if absf(alvo.x) > 40 else 0.0, 0, signf(alvo.z) if absf(alvo.z) > 40 else 0.0) * 12.0
			j.move_and_slide()
			await get_tree().physics_frame
		ok(absf(j.global_position.x) < 50.0 and absf(j.global_position.z) < 50.0, "parede segura o jogador em %s" % str(j.global_position.round()))
	var p: Produto = m.criar_produto(Vector3(70, 1, 0))
	await passos(0.2)
	ok(p.position.distance_to(m.ENTRADA) < 3.0, "objeto perdido volta para a entrada")
	var maq: Peca = m.pecas[2]
	j.mover_peca(maq)
	ok(m.pecas[2].tipo != "maquina" and m.pecas[2].fontes.is_empty(), "peça na mão para de produzir")
	j.cancelar()
	ok(maq.celula == Vector2i(0, 1) and maq.fontes.size() == 1, "soltar devolve a peça ao lugar")


func _falhas_e_meta() -> void:
	print("Falhas e meta")
	await novo_mundo()
	Partida.vender(385)      # passa de $ 50.000
	await passos(0.2)
	ok(m.pecas.all(func(p: Peca) -> bool: return p.tipo in Dados.CANOS or p.falta == ""), "passar de $ 50.000 não para nenhuma máquina")
	Partida.tempo = 7500.0
	Rede.relogio = _relogio
	Partida.inicio = _relogio() - 9000.0
	Partida.vender(7400)
	perto(Partida.tempo_final, 9000.0, 0.1, "cronômetro para em $ 1.000.000, com o tempo de verdade e não o de fazenda andando")
	ok(Partida.jogando and not get_tree().paused and "2:30:00" in m.hud._t_texto.text, "tela de vitória aparece com o tempo, e a fábrica continua")
	m.hud.continuar()
	_pulo += 500.0
	var antes := Partida.faturamento
	await passos(2)
	Partida.vender(10)
	ok(Partida.jogando and Partida.faturamento > antes and is_equal_approx(Partida.cronometro(), Partida.tempo_final) and m.hud._crono_t.text == "META BATIDA EM", "a partida continua, com o tempo da meta parado na tela")


## O cronômetro da corrida: nem o menu nem fechar o jogo segura.
func _cronometro() -> void:
	print("Cronômetro")
	Rede.relogio = _relogio
	await novo_mundo()
	await passos(3)
	perto(Partida.cronometro(), Partida.tempo, 0.1, "jogando, anda junto com a fazenda")
	m.hud.abrir_menu()
	var fazenda := Partida.tempo
	var na_tela: String = m.hud._t_crono.text
	_pulo += 600.0
	await _em_dia()
	perto(Partida.cronometro() - fazenda, 600.0, 0.5, "com o menu aberto ele continua")
	perto(Partida.tempo - fazenda, 600.0, 0.5, "e a fazenda anda junto: o tempo é um só")
	ok(m.hud._t_crono.is_visible_in_tree() and m.hud._t_crono.text != na_tela and "0:10:0" in m.hud._t_crono.text, "e aparece andando no menu")
	m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	m.free()
	_pulo += 86400.0
	_abrir_jogo()
	perto(Partida.cronometro() - fazenda, 87000.0, 0.8, "fechar o jogo por um dia conta o dia inteiro")
	m.hud.continuar()
	await _em_dia()
	await passos(1)
	perto(Partida.tempo - fazenda, 87001.0, 1.5, "e a fazenda andou esse dia junto")
	var d := Salvo.fotografar(m)
	d.partida.erase("inicio")
	d.partida.tempo = 5000.0
	Salvo.guardar(d, true)
	_reabrir(false)
	perto(Partida.cronometro(), 5000.0, 0.5, "partida de antes do cronômetro ao vivo: ele segue do tempo que ela tinha")
	await novo_mundo()
	ok(Partida.cronometro() < 1.0, "partida nova começa do zero")


## Vaca e plataforma compradas juntas.
func _compra() -> void:
	print("Vaca com plataforma")
	await novo_mundo()
	Partida.saldo = 100000.0
	perto(Partida.preco_vaca("holandesa", 1), 6200 + 2300, 0, "o preço é a soma da vaca e da plataforma")
	perto(Partida.preco_vaca("jersey", 2), 4600 + 4830 + 2300, 0, "Jersey: a plataforma e as duas vacas dela")
	var c: Peca = m.construir_vaca("holandesa", Vector2i(20, 20), 1)
	ok(c.tipo == "cercado" and c.giro == 1 and c.vacas.size() == 1 and c.vacas[0].raca == "holandesa" and Partida.saldo == 91500.0, "as duas chegam juntas, no lugar escolhido")
	perto(Partida.preco_vaca("holandesa", 1), 6510 + 2415, 0, "a próxima custa 5% a mais, a vaca e a plataforma")
	ok(m.construir_vaca("gir", Vector2i(21, 21), 0) == null and Partida.saldo == 91500.0, "onde não cabe, não cobra")
	var antes := Partida.saldo
	c = m.construir_vaca("jersey", Vector2i(30, 20), 0)
	ok(c.vacas.size() == 2 and antes - Partida.saldo == 4600.0 + 4830.0 + 2415.0, "a Jersey vem com as duas")
	var vazia: Peca = m.colocar("cercado", Vector2i(20, 30), 0)
	antes = Partida.saldo
	ok(m.construir_vaca("gir", Vector2i(20, 30), 0) == vazia and vazia.vacas.size() == 1 and antes - Partida.saldo == 800.0, "mirando uma plataforma vazia, vem só a vaca")
	Partida.saldo = 3000.0
	var quantas: int = m.pecas.size()
	ok(m.construir_vaca("gir", Vector2i(35, 30), 0) == null and m.pecas.size() == quantas and Partida.saldo == 3000.0, "sem dinheiro para as duas, não vem nenhuma")
	# pela mão do jogador
	Partida.saldo = 50000.0
	var j: Jogador = m.jogador
	j.por_na_mao("girolando")
	j.celula = Vector2i(-20, 20)
	ok("Girolando com plataforma por " + Dados.dinheiro(4436) in j.dica(), "a dica diz o preço das duas (%s)" % j.dica())
	j.fixar()
	var g: Peca = m.pecas[-1]
	ok(g.vacas.size() == 1 and j.construindo == "", "o clique coloca")
	# mudar de lugar com a vaca dentro
	var v: Vaca = g.vacas[0]
	j.mover_peca(g)
	ok(j.movendo == g and not v.visible and not v.produzindo(), "a plataforma sai do lugar com a vaca")
	var d := Salvo.fotografar(m)
	ok(d.pecas[-1].vacas.size() == 1 and d.pecas[-1].celula == Vector2i(-20, 20), "fechar o jogo nessa hora não perde a vaca")
	j.celula = Vector2i(-30, 30)
	j.fixar()
	ok(v.cercado == g and v.visible and not v.segurado and v.collision_layer == 4 and v.global_position.distance_to(g.global_position) < 0.6 and g.celula == Vector2i(-30, 30), "e chega ao lugar novo com ela")
	j.mover_peca(g)
	j.cancelar()
	ok(v.visible and g.celula == Vector2i(-30, 30), "cancelar devolve as duas")
	# loja
	_na_loja()
	m.hud._trocar_aba("ORDENHA")
	m.hud._pintar_loja()
	ok(not m.hud._botoes["cercado"].b.visible, "a loja não vende a plataforma sozinha")
	m.hud._trocar_aba("VACAS")
	m.hud._pintar_loja()
	ok(m.hud._botoes["pardo"].preco.text == Dados.dinheiro(Partida.preco_vaca("pardo", 1)), "e o cartão da vaca mostra a soma")
	m.chegar_vaca("gir")
	m.hud._trocar_aba("ORDENHA")
	m.hud._pintar_loja()
	ok(m.hud._botoes["cercado"].b.visible, "vaca solta de partida antiga: a plataforma aparece para ela")
	m.hud.abrir_loja(false)


func _aprender(ids: Array) -> void:
	Partida.pontos_ganhos = 99
	for id: String in ids:
		if not Partida.aprender(id):
			ok(false, "aprender " + id)


func _skills() -> void:
	print("Skills")
	await novo_mundo()
	# pontos
	Partida.vender(38)
	ok(Partida.pontos_ganhos == 0, "$ 4.940 ainda não dá ponto")
	Partida.vender(1)
	ok(Partida.pontos_livres() == 1, "$ 5 mil dão o 1º ponto")
	Partida.vender(1)
	ok(Partida.pontos_ganhos == 1, "o mesmo ponto não chega duas vezes")
	var certos := true
	for i in range(1, 8):
		var antes := ceili((Dados.PONTOS_EM[i] - Partida.faturamento) / Dados.PRECO_POTE) - 1
		Partida.vender(antes)
		certos = certos and Partida.pontos_ganhos == i
		Partida.vender(1)
		certos = certos and Partida.pontos_ganhos == i + 1
	ok(certos, "os outros 7 pontos chegam em 20, 50, 100, 175, 275, 400 e 550 mil")
	Partida.vender(3000)
	ok(Partida.pontos_ganhos == 8, "são no máximo 8 pontos")
	# ordem
	ok(not Partida.aprender("negociador"), "não pula a ordem do ramo")
	ok(Partida.aprender("pasto") and Partida.aprender("negociador"), "aprende na ordem")
	ok(not Partida.aprender("pasto"), "não aprende a mesma duas vezes")
	for id: String in ["obra", "rebanho", "reguladas", "lote", "transporte", "maxima"]:
		Partida.aprender(id)
	ok(Partida.skills.size() == 8 and not Partida.aprender("coleta"), "sem ponto livre, não aprende")
	Partida.reiniciar()
	ok(Partida.skills.is_empty() and Partida.pontos_ganhos == 0 and Partida.preco("gir") == 800.0, "nova partida zera tudo")
	await novo_mundo()
	m.pecas[4].falta = "teste"      # com o posto parado, dá para medir o leite na vaca
	# efeito de cada uma
	_aprender(["pasto"])
	perto(Partida.leite(), 1.2, 0.0001, "Pasto melhor: +20% de leite")
	var v: Vaca = m.vacas[0]
	m.prender_vaca(v, m.pecas[0])
	v.leite = 0.0
	await passos(5)
	perto(v.leite, 30, 0.6, "a Gir passa a dar 6 L por segundo")
	_aprender(["negociador"])
	perto(Partida.preco("holandesa"), 4650, 0, "Bom negociador: Holandesa cai de 6.200 para 4.650")
	Partida.saldo = 1e6
	Partida.comprar("holandesa")
	perto(Partida.preco("holandesa"), 4883, 0, "o aumento de 5% continua valendo")
	_aprender(["obra"])
	perto(Partida.preco("cercado"), 1380, 0, "Obra barata: cercado cai de 2.300 para 1.380")
	_aprender(["rebanho"])
	perto(Partida.leite(), 1.44, 0.0001, "Rebanho forte: mais 20% sobre os 20%")
	_aprender(["reguladas"])
	perto(Partida.ppm("maquina"), 12.5, 0.001, "Máquinas reguladas: máquina vai de 10 para 12,5")
	_aprender(["lote"])
	perto(Partida.preco("maquina"), 4550, 0, "Compra em lote: máquina cai de 6.500 para 4.550")
	perto(Partida.preco("cercado"), 1380, 0, "Compra em lote não muda o cercado")
	_aprender(["transporte"])
	perto(Partida.preco("esteira"), 100, 0, "Transporte barato: esteira cai de 200 para 100")
	_aprender(["maxima"])
	perto(Partida.ppm("embaladora"), 23.4375, 0.001, "Produção máxima: mais 25% sobre os 25%")
	_aprender(["coleta"])
	perto(Partida.salario(), 1, 0, "Coleta automática: salário de $ 1")
	_aprender(["firme"])
	for q in m.pecas:
		q.falta = "teste" if q.tipo == "posto" else ""
	_aprender(["concentrado"])
	perto(Partida.litros_pote(), 120, 0, "Whey concentrado: 120 L por pote")
	# na fábrica de verdade: 120 L fazem 1 pote
	var antes_de: int = m.produtos.size()
	m.pecas[1].estoque = 120.0
	await passos(25)
	ok(m.produtos.size() == antes_de + 1, "120 L fazem exatamente 1 pote na fábrica")
	ok(Partida.nota("maquina") == "15,6 potes/min", "a loja mostra a capacidade nova: " + Partida.nota("maquina"))
	# tela
	await novo_mundo(true)
	Partida.pontos_ganhos = 1
	await get_tree().process_frame
	await get_tree().process_frame
	ok(m.hud._chama.visible and "SKILL" in m.hud._chama_t.text, "ponto livre: o aviso grande fica na tela")
	m.hud.abrir_skills(true)
	m.hud._sk_botoes["pasto"][0].pressed.emit()
	ok(not Partida.tem("pasto"), "o primeiro clique só escolhe")
	m.hud._sk_botoes["pasto"][0].pressed.emit()
	ok(Partida.tem("pasto") and m.hud._sk_botoes["negociador"][0].disabled, "o segundo confirma, e sem ponto a próxima fica bloqueada")
	var t := Partida.tempo
	await passos(1)
	ok(Partida.tempo > t + 0.9, "o relógio não para com a tela aberta")
	ok(not m.hud._chama.visible, "depois de abrir as skills, o aviso grande some")
	_na_loja()
	m.hud._trocar_aba("TRANSPORTE")
	await get_tree().process_frame
	await get_tree().process_frame
	ok(m.hud._botoes.size() == Dados.RACAS.size() + Dados.PECAS.size() and m.hud._botoes["tubo"].b.visible and not m.hud._botoes["gir"].b.visible, "a loja tem todos os itens, separados por aba")
	ok(m.hud._botoes["vaga"].b.disabled and "faltam " + Dados.dinheiro(11000) in m.hud._botoes["vaga"].preco.text, "item caro: mostra quanto falta")
	m.hud._botoes["esteira"].b.pressed.emit()
	ok(not m.hud._loja.visible and m.jogador.construindo == "esteira", "clicar no cartão fecha a loja e põe a peça na mão")
	m.jogador.cancelar()
	await _patentes()


func _patentes() -> void:
	ok(Partida.patente() == 0 and not m.paisagem.moderna and "BRONZE" in m.hud._patente.text, "começa no Bronze, com cerca de madeira")
	m.hud.abrir_patentes(true)
	ok(m.hud._patentes.visible and m.hud._cartoes_p[0][2].text == "SUA PATENTE" and "Faltam" in m.hud._cartoes_p[1][2].text, "a tela de patentes diz qual é a sua e quanto falta para a próxima")
	m.hud.abrir_patentes(false)
	var nomes := ["", "PRATA", "OURO", "DIAMANTE"]
	for i in [1, 2, 3]:
		var casa: Node3D = m.paisagem._casa
		var celeiro: Node3D = m.paisagem._celeiro
		Partida.faturamento = Dados.PATENTES[i].meta - 130.0
		ok(Partida.patente() == i - 1, "$ 130 antes da meta, a patente ainda é a anterior (%s)" % nomes[i])
		Partida.vender(1)
		ok(Partida.patente() == i and m.paisagem.patente == i and m.hud._tela.visible and nomes[i] in m.hud._t_titulo.text, "ao bater a meta, vira " + nomes[i])
		ok(not is_instance_valid(casa) and not is_instance_valid(celeiro) and (m.paisagem._estrada != null) == (i == 3), "a casa e o celeiro mudam em toda patente; o asfalto, só no Diamante: " + nomes[i])
		m.hud._t_botao.pressed.emit()
		ok(m.hud._passeio != null and Partida.jogando and not get_tree().paused and not m.jogador.livre(), "a câmera mostra o prêmio, e a fábrica continua")
		if i == 2:      # menu no meio do passeio
			await get_tree().create_timer(0.5).timeout
			m.hud.abrir_menu()
			ok(m.hud._passeio == null and m.hud._t_titulo.text == "MENU", "abrir o menu no meio do passeio encerra o passeio")
		m.hud.continuar()
		ok(m.hud._passeio == null and m.jogador.camera.current and not get_tree().paused, "depois a câmera volta para o jogador")
		await passos(4)
		ok(is_zero_approx(m.paisagem._casa.position.y) and is_zero_approx(m.paisagem._celeiro.position.y) and is_zero_approx(m.paisagem._da_cerca.position.y), "e o prêmio fica no nível do chão")
		ok(Partida.jogando and nomes[i] in m.hud._patente.text, "a partida continua, com a patente nova na tela")
	ok(m.hud._de_quanto.text == "Patente máxima" and is_equal_approx(m.hud._barra.value, m.hud._barra.max_value), "no Diamante, a barra fica cheia")
	_reabrir()
	ok(m.paisagem.patente == 3 and m.paisagem._estrada != null and not m.hud._t_titulo.text.begins_with("PATENTE"), "ao reabrir, a fazenda continua Diamante, sem repetir o aviso")


## Esteira em L: produtos passam um a um e saem de cena no fim.
func _passar_na_curva(n: int) -> int:
	var caidos := 0
	for i in n:
		var p: Produto = m.criar_produto(Vector3(20.5, 0.9, 20.5))
		for k in 8 * 60:
			await get_tree().physics_frame
			if p.global_position.y < 0.5 or p.global_position.z < 16.4:
				break
		caidos += int(p.global_position.y < 0.5)
		m.produtos.erase(p)
		p.free()
	return caidos


func _curva_em_l() -> void:
	await novo_mundo()
	for i in 2:
		m.colocar("esteira", Vector2i(20 + i, 20), 1)
	for i in 5:
		m.colocar("esteira", Vector2i(22, 20 - i), 0)


func _quedas() -> void:
	print("Quedas na curva")
	await _curva_em_l()
	var antes: int = await _passar_na_curva(19)
	ok(antes == 0, "os 19 primeiros passam pela curva")
	ok(await _passar_na_curva(1) == 1, "o 20º cai no chão")
	Partida.curvas = 0
	ok(await _passar_na_curva(3) == 0, "depois da queda, a conta recomeça")
	# lados ocupados: a vez passa para o próximo, sem produto preso
	m.colocar("receptor", Vector2i(23, 20), 0)
	m.colocar("receptor", Vector2i(21, 21), 0)
	Partida.curvas = 19
	ok(await _passar_na_curva(1) == 1 and Partida.curvas == 0, "sem lado livre, cai do mesmo jeito: pula por cima das peças")
	await _curva_em_l()
	_aprender(["coleta", "firme"])
	Partida.curvas = 19
	ok(await _passar_na_curva(3) == 0, "com a Esteira firme, nada cai")
	# linha reta
	await novo_mundo()
	for i in 6:
		m.colocar("esteira", Vector2i(22, 20 - i), 0)
	Partida.curvas = 19
	var p: Produto = m.criar_produto(Vector3(22.5, 0.9, 20.5))
	await passos(4)
	ok(p.global_position.y > 0.65 and Partida.curvas == 19, "linha reta não derruba nada")
	# queda bem na frente do caminhão: só o jogador recolhe
	await novo_mundo()
	for x in [2, 1]:
		m.colocar("esteira", Vector2i(x, -7), 3)
	m.colocar("esteira", Vector2i(0, -7), 0)
	Partida.curvas = 19
	var q: Produto = m.criar_produto(Vector3(2.5, 0.85, -6.5))
	await passos(6)
	ok(m.caminhao.potes == 0 and is_instance_valid(q) and q.global_position.y < 0.5, "pote caído na frente do caminhão fica no chão")
	m.jogador.pegar(q)
	await passos(0.1)
	m.jogador.largar()
	q.global_position = Vector3(1.5, 0.85, -6.5)
	q.linear_velocity = Vector3.ZERO
	await passos(3)
	ok(m.caminhao.potes == 1, "recolhido e posto na esteira, volta a valer")
	# em fila apertada, a queda também acontece: 60 potes, 3 quedas
	await _curva_em_l()
	var caidos := 0
	for i in 60:
		m.criar_produto(Vector3(20.3, 0.85, 20.5))
		await passos(1.0)
		for x: Produto in m.produtos.duplicate():
			if x.global_position.y < 0.5 or x.global_position.z < 16.4:
				caidos += int(x.global_position.y < 0.5 and x.global_position.z > 17.0)
				m.produtos.erase(x)
				x.free()
	await passos(1.0)
	ok(caidos == 2 or caidos == 3, "fila apertada: 1 em cada 20 cai (%d quedas)" % caidos)
	# pote alinhado batia na quina da esteira seguinte e emperrava
	await _curva_em_l()
	var no_prazo := 0
	for i in 8:
		Partida.curvas = 0
		var c: Produto = m.criar_produto(Vector3(20.5, 0.9, 20.38 + i * 0.03))
		await passos(9)
		no_prazo += int(c.global_position.z < 16.6)
		m.produtos.erase(c)
		c.free()
	ok(no_prazo == 8, "pote alinhado não emperra na curva (%d de 8)" % no_prazo)


## Uma esteira com curva até o caminhão, alimentada no ritmo pedido. Devolve quantos potes foram ao chão.
func _alimentar(tipo: String, por_min: int, seg: float) -> int:
	await novo_mundo(true)
	_aprender(["coleta", "firme"])
	for x in range(-14, -2):
		m.por_peca(tipo, Vector2i(x, -4), 1)
	for z in range(-4, -8, -1):
		m.por_peca(tipo, Vector2i(-2, z), 0)
	m.recalcular()
	var de := Vector3(-13.5, 0.83, -3.5)
	var no_chao := {}
	for i in roundi(seg * 60.0):
		if i % (3600 / por_min) == 0 and m._livre(de, Dados.VAO_POTE):
			m.criar_produto(de).linear_velocity = m.chao[Vector2i(-14, -4)].constant_linear_velocity
		await get_tree().physics_frame
		for p: Produto in m.produtos:
			if p.global_position.y < 0.5:
				no_chao[p] = true
	return no_chao.size()


func _docas() -> void:
	print("Esteira até o caminhão")
	for caso: Array in [["esteira", 60, 230.0], ["esteira", 120, 160.0], ["rapida", 240, 110.0]]:
		var caidos: int = await _alimentar(caso[0], caso[1], caso[2])
		ok(caidos == 0, "%s a %d potes/min: nenhum pote cai, nem com o caminhão fora (%d)" % [caso[0], caso[1], caidos])
		ok(Partida.potes_vendidos >= 200 and Partida.potes_vendidos % 100 == 0, "e as viagens saem sempre com 100 (%d viagens)" % (Partida.potes_vendidos / 100))
	# a trava fecha enquanto ele está fora, e só na esteira que entrega nele
	await novo_mundo()
	var ponta: Peca = m.colocar("esteira", Vector2i(0, -7), 0)
	var outra: Peca = m.colocar("esteira", Vector2i(-10, -7), 0)
	ok(m.docas == {ponta: m.caminhao}, "só a esteira em frente ao caminhão é ponta de carga")
	m.caminhao.recarregar(5)
	m.caminhao.despachar()
	await passos(1)
	m.criar_produto(Vector3(0.5, 0.85, -6.2))
	await passos(5)
	ok(ponta._trava.visible and outra._trava == null and m.produtos[0].global_position.y > 0.65, "com o caminhão fora, o pote espera na ponta")
	await passos(26)
	ok(not ponta._trava.visible and m.caminhao.potes == 1, "quando ele volta, o pote entra")


# ------------------------------------------------------------------ salvamento

## Diferenças entre duas fotografias da partida, para o teste dizer o que mudou.
func _diferencas(a, b, onde := "") -> Array:
	if a is Dictionary and b is Dictionary:
		var l := []
		for k in a.merged(b):
			l.append_array(_diferencas(a.get(k), b.get(k), "%s.%s" % [onde, k]))
		return l
	if a is Array and b is Array and a.size() == b.size():
		var l := []
		for i in a.size():
			l.append_array(_diferencas(a[i], b[i], "%s[%d]" % [onde, i]))
		return l
	return [] if typeof(a) == typeof(b) and (a.is_equal_approx(b) if a is Vector3 or a is Transform3D else a == b) else ["%s: %s -> %s" % [onde, a, b]]


func _sem_diferencas(antes: Dictionary, nome: String) -> void:
	var l := _diferencas(antes, Salvo.fotografar(m))
	ok(l.is_empty(), nome + ("" if l.is_empty() else " " + str(l.slice(0, 5))))


## Quatro vacas, e a esteira da embaladora até o caminhão.
func _fabrica() -> void:
	await novo_mundo()
	Partida.saldo = 1e6
	m.prender_vaca(m.vacas[0], m.pecas[0])
	for z in range(-2, -8, -1):
		m.colocar("esteira", Vector2i(0, z), 0)
	for x in range(-3, 7):
		if x != 0:
			m.colocar("tubo", Vector2i(x, 9), 0)
	for x in [-4, 2, 5]:
		m.prender_vaca(m.chegar_vaca("holandesa"), m.colocar("cercado", Vector2i(x, 10), 0))


func _salvamento() -> void:
	print("Salvamento")
	await novo_mundo()
	var grupos := {"partida": [Partida, Salvo.PARTIDA], "peca": [m.pecas[0], Salvo.PECA], "vaca": [m.vacas[0], Salvo.VACA], "produto": [m.criar_produto(Vector3(20, 1, 20)), Salvo.PRODUTO], "caminhao": [m.caminhao, Salvo.CAMINHAO], "jogador": [m.jogador, Salvo.JOGADOR]}
	var esquecidas := []
	for g: String in grupos:
		for p: Dictionary in grupos[g][0].get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in grupos[g][1] and not p.name in Salvo.FORA[g]:
				esquecidas.append(g + "." + p.name)
	ok(esquecidas.is_empty(), "nenhuma variável do jogo ficou fora do salvamento " + str(esquecidas))

	# um pouco de tudo: potes esperando o caminhão, pote caído, skills, ração no meio
	await _fabrica()
	_aprender(["pasto", "coleta"])
	m.construir("cercado", Vector2i(20, 30), 1)
	_reta("tubo", Vector2i(30, 30), Vector2i(34, 30), 0)
	await passos(100)
	ok(m.caminhao.potes > 0, "preparo: a esteira carregou o caminhão")
	m.caminhao.despachar()
	await passos(15)
	Partida.curvas = 13
	m.criar_produto(Vector3(25, 0.3, 25)).caindo = true
	m.vacas[1].sem_racao = 12.5
	m.jogador.position = Vector3(7, 0.1, -20)
	m.jogador.rotation.y = 2.0
	m.jogador.camera.rotation.x = -0.4
	await passos(1)
	ok(m.caminhao.fora and m.produtos.size() > 2, "preparo: caminhão fora e potes na esteira (%d)" % m.produtos.size())
	m.hud.abrir_menu()
	var foto := Salvo.fotografar(m)
	_reabrir()
	_sem_diferencas(foto, "fechar e abrir: partida, fábrica e fazenda voltam iguais")
	ok(m.hud._tela.visible and get_tree().paused and "Partida salva" in m.hud._t_texto.text, "abre na tela de início, com o terreno escondido")
	var t := Partida.tempo
	await passos(2)
	ok(Partida.tempo == t, "o cronômetro espera o clique")
	m.hud.continuar()
	await passos(2)
	ok(m.docas.size() == 1 and m.docas.keys()[0]._trava.visible, "a trava da esteira continua fechada")
	perto(Partida.tempo - t, 2, 0.05, "depois do clique o cronômetro anda")

	# caminhão na estrada, e venda salva no mesmo instante
	await passos(20)
	Salvo.apagar()
	m.jogador.alvo = m.caminhao
	m.caminhao.despachar()
	await passos(0.1)
	var fat := Partida.faturamento
	_reabrir(false)
	ok(fat > 0 and Partida.faturamento == fat and m.caminhao.fora and m.caminhao.potes == 0, "venda salva na hora, sem vender duas vezes")
	m.hud.continuar()
	await passos(32)
	ok(not m.caminhao.fora and m.caminhao.collision_layer == 1 and m.caminhao.position == Caminhao.VAGA, "o caminhão termina a viagem")

	# compra e skill salvas na hora; o resto a cada 10 s
	for caso in ["compra", "skill", "10 segundos"]:
		await novo_mundo()
		Partida.pontos_ganhos = 1
		match caso:
			"compra": m.construir("cercado", Vector2i(20, 20), 0)
			"skill": Partida.aprender("pasto")
			_: await passos(10.1)
		await passos(0.1)
		var pecas: int = m.pecas.size()
		var skills := Partida.skills.duplicate()
		_reabrir(false)
		ok(Partida.tempo > 0.0 and m.pecas.size() == pecas and Partida.skills == skills, "salva sozinho: " + caso)

	# coisas na mão
	await novo_mundo()
	m.jogador.pegar(m.vacas[0])
	m.vacas[0].global_position = Vector3(0.5, 0.8, 11.5)
	m.salvar()
	_reabrir(false)
	ok(m.vacas[0].cercado == m.pecas[0], "vaca na mão, em cima do cercado: entra nele")
	await novo_mundo()
	var pote: Produto = m.criar_produto(Vector3(20, 1.5, 20))
	m.jogador.pegar(pote)
	m.jogador.mover_peca(m.pecas[2])
	m.salvar()
	_reabrir(false)
	ok(m.produtos.size() == 1 and not m.produtos[0].segurado and m.produtos[0].position.distance_to(Vector3(20, 1.5, 20)) < 0.01, "pote na mão fica solto no mesmo lugar")
	ok(m.pecas.size() == 7 and m.chao.has(Vector2i(0, 1)) and m.chao[Vector2i(0, 1)].tipo == "maquina", "peça na mão volta para onde estava")
	ok(m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "embaladora")[0].fontes.size() == 1, "as ligações são refeitas")

	# abrir e fechar sem jogar não estraga nada
	foto = Salvo.fotografar(m)
	_reabrir()
	_reabrir()
	_sem_diferencas(foto, "abrir e fechar sem jogar não muda nada")

	# arquivo estragado
	m.hud.continuar()
	await passos(1)
	m.salvar()
	var certo := Partida.tempo
	await passos(1)
	m.salvar()
	var f := FileAccess.open(Salvo.arquivo, FileAccess.READ_WRITE)
	f.seek(200)
	f.store_32(12345)
	f.close()
	_reabrir(false)
	ok(Partida.tempo == certo, "arquivo estragado: usa a cópia anterior")
	for fim in ["", ".copia"]:
		FileAccess.open(Salvo.arquivo + fim, FileAccess.WRITE).store_string("lixo")
	_reabrir(false)
	ok(Partida.tempo == 0.0 and m.pecas.size() == 7 and "defeito" in m.hud._t_texto.text, "os dois estragados: avisa e abre uma partida nova")
	ok(FileAccess.file_exists(Salvo.arquivo + ".defeito") and not Salvo.existe(), "o arquivo com defeito é guardado à parte")
	DirAccess.remove_absolute(Salvo.arquivo + ".defeito")

	# atualização do jogo no meio da partida
	await novo_mundo()
	m.salvar()
	_reabrir(false)
	ok(not Partida.mudou_versao, "mesma versão: vale para o ranking")
	var v: String = ProjectSettings.get_setting("application/config/version")
	ProjectSettings.set_setting("application/config/version", "9.9.9")
	_reabrir()
	ok(not Partida.mudou_versao, "versão nova do jogo com as mesmas regras: continua valendo")
	ProjectSettings.set_setting("application/config/version", v)
	Partida.versao = "0.1.0"
	_reabrir()
	ok(Partida.mudou_versao and Partida.versao == "0.1.0" and "atualizado" in m.hud._t_texto.text, "regras novas: abre, mas fica marcada fora do ranking")
	_reabrir()
	ok(Partida.mudou_versao, "a marca não sai mais")

	# nova partida, pelos botões
	m.free()
	Salvo.apagar()
	m = load("res://principal.tscn").instantiate()
	get_tree().root.add_child(m)
	get_tree().current_scene = m
	ok(not m.hud._t_nova.visible and m.hud._t_botao.text == "Começar", "sem partida salva, só aparece Começar")
	m.hud._t_botao.pressed.emit()
	m.colocar("cercado", Vector2i(20, 20), 0)
	await passos(1)
	m.hud.abrir_menu()
	m.hud._t_nova.pressed.emit()
	ok(Salvo.existe() and "NOVA" in m.hud._t_titulo.text, "Nova partida pede confirmação antes de apagar")
	m.hud._t_botao.pressed.emit()
	ok(m.hud._t_titulo.text == "MENU" and Salvo.existe(), "Voltar cancela e nada é apagado")
	m.hud._t_nova.pressed.emit()
	m.hud._t_nova.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	m = get_tree().current_scene
	ok(not Salvo.existe() and Partida.tempo == 0.0 and m.pecas.size() == 7 and m.hud._tela.visible, "confirmar apaga e volta ao começo")


## A mesma fábrica, com e sem fechar o jogo no meio, tem que produzir o mesmo.
func _reabrir_e_produzir() -> void:
	print("Reabrir e produzir")
	var saldos := []
	var potes := []
	for fecha in [false, true]:
		await _fabrica()
		m.caminhao.recarregar(60)      # para haver uma venda no meio
		for i in 8:
			await passos(45.3)
			if fecha:
				_reabrir()
				m.hud.continuar()
		potes.append(Partida.potes_vendidos + m.produtos.size() + m.caminhao.potes)
		saldos.append(Partida.saldo)
	ok(Partida.potes_vendidos == 100, "a fábrica produziu e vendeu (%d potes)" % potes[0])
	perto(potes[1], potes[0], 1, "fechar e abrir 8 vezes não muda a produção")
	perto(saldos[1], saldos[0], 10, "nem o dinheiro")
	# partida da versão 0.5, com encaixotadoras e caixas
	await novo_mundo(true)
	Partida.saldo = 500.0
	var velha := Salvo.fotografar(m)
	var pote := {"giro_esteira": -1, "queda": Vector3.ZERO, "pulo": Vector3.INF, "caindo": false, "onde": Transform3D(Basis(), Vector3(25, 0.3, 25)), "vel": Vector3.ZERO, "vel_giro": Vector3.ZERO, "da_mao": false}
	velha.produtos = [pote.merged({"potes": 1}), pote.merged({"potes": 20}), pote.merged({"potes": 20})]
	for i in 2:
		velha.pecas.append({"tipo": "encaixotadora", "celula": Vector2i(20, 20 + 5 * i), "giro": 0, "estoque": 7.0, "travada": true, "fila": 60.0, "presos": [0]})
	velha.partida.compradas["encaixotadora"] = 2
	velha.caminhao.erase("potes")
	velha.caminhao.merge({"caixas": 3, "avulsos": 5}, true)
	Salvo.guardar(velha, true)
	_reabrir(false)
	m.hud.continuar()
	await passos(2)
	ok(not m.pecas.any(func(p: Peca) -> bool: return p.tipo == "encaixotadora") and Partida.saldo == 500.0 + 3000.0 + 3150.0, "partida antiga: as encaixotadoras saem e o dinheiro delas volta ($ %d)" % Partida.saldo)
	ok(m.caminhao.potes == 99 and m.produtos.size() == 1 + 65 + 54 - 99, "e nenhum pote das caixas se perde (%d no caminhão, %d fora)" % [m.caminhao.potes, m.produtos.size()])
	ok(m.produtos.all(func(p: Produto) -> bool: return p.global_position.y < 0.5 and p.global_basis.y.y > 0.9), "os que não couberam esperam em pé perto da porteira")
	# partida salva na versão 0.2, que tinha balde e não tinha posto
	await novo_mundo()
	var antiga := Salvo.fotografar(m)
	antiga.pecas = antiga.pecas.filter(func(q: Dictionary) -> bool: return q.tipo != "posto")
	antiga.partida.saldo = 12.0
	antiga.partida.versao = "0.2.0"
	antiga.jogador.merge({"ferramenta": 3, "balde": 17.0}, true)
	Salvo.guardar(antiga, true)
	_reabrir(false)
	m.hud.continuar()
	ok(m.quantas("posto") == 1 and Partida.saldo == 12.0 and m.jogador.ferramenta == 1 and Partida.mudou_versao, "partida antiga, com balde: abre, ganha o posto e não fica presa")
	m.prender_vaca(m.vacas[0], m.pecas[0])
	await passos(50)
	ok(m.produtos.size() == 1, "e volta a produzir")


# ------------------------------------------------------------------ alimentador, esteira rápida e caminhão extra

func _alimentador() -> void:
	print("Alimentador")
	await novo_mundo()
	Partida.saldo = 1e6
	perto(Partida.preco("alimentador"), 2000, 0, "custa $ 2.000")
	# 7 cercados em fila: o alimentador fica na ponta, e o sétimo é o mais longe
	var cs: Array[Peca] = []
	for i in 7:
		var c: Peca = m.colocar("cercado", Vector2i(20 + (i % 4) * 3, 20 if i < 4 else 25), 0)
		m.prender_vaca(m.chegar_vaca("gir"), c)
		cs.append(c)
	for x in range(21, 31):      # as 4 da frente ligadas a um posto
		m.colocar("tubo", Vector2i(x, 19), 0)
	m.colocar("posto", Vector2i(25, 17), 0)
	var a: Peca = m.construir("alimentador", Vector2i(22, 23), 0)
	ok(a != null and a.n_vacas() == 6, "cuida de 6 vacas e não mais (%d)" % a.n_vacas())
	perto(Partida.preco("alimentador"), 2100, 0, "o segundo custa 5% a mais")
	var fora: Array = cs.filter(func(c: Peca) -> bool: return not m.tem_alimentador(c))
	ok(fora.size() == 1 and fora[0] == cs[3], "quem fica de fora é a mais distante")
	for c in cs:
		c.racao = 5.0
	await passos(6)
	ok(cs.all(func(c: Peca) -> bool: return c == cs[3] or c.racao > Dados.COCHO_S - 1.0), "os 6 cochos ficam cheios sozinhos")
	ok(cs[3].racao == 0.0 and not cs[3].vacas[0].produzindo() and cs[0].vacas[0].produzindo(), "a sétima fica sem ração e para de dar leite")
	# avisos: quando faltam 2 minutos e quando acaba, juntando as plataformas
	var avisos: Array[String] = []
	var ouvir := func(t: String) -> void: avisos.append(t)
	Partida.aviso.connect(ouvir)
	m.jogador.alvo = cs[3]
	m.jogador.interagir()
	await passos(12)
	avisos.clear()
	cs[3].racao = Dados.COCHO_AVISO_S + 1.0
	await passos(15)
	ok(avisos == (["A ração está acabando em 1 plataforma de ordenha: aperte [E] nela"] as Array[String]), "avisa uma vez quando faltam 2 minutos %s" % [avisos])
	avisos.clear()
	cs[3].racao = 1.0
	await passos(15)
	ok(avisos == (["A ração acabou em 1 plataforma de ordenha: aperte [E] nela"] as Array[String]) and "SEM RAÇÃO" in cs[3].descricao(), "e outra vez quando acaba %s" % [avisos])
	Partida.aviso.disconnect(ouvir)
	# 25 minutos sem encher cocho nenhum
	for i in 1500:
		cs[0].passo(1.0)
		a.passo(1.0)
	ok(cs[0].vacas[0].produzindo(), "25 minutos depois, as 6 ainda dão leite")
	var b: Peca = m.colocar("alimentador", Vector2i(27, 23), 0)
	ok(m.tem_alimentador(cs[3]) and a.n_vacas() + b.n_vacas() == 7, "um segundo alimentador pega a que sobrou, sem repetir")
	m.jogador.pegar(cs[0].vacas[0])
	ok(a.n_vacas() + b.n_vacas() == 6, "vaca retirada deixa de contar")
	m.jogador.segurando.global_position = Vector3(-20, 1, 30)
	m.jogador.largar()
	m.retirar(b)
	m.retirar(a)
	ok(not m.tem_alimentador(cs[1]), "alimentador retirado deixa de abastecer")
	m.fixar(a, Vector2i(-30, 30), 0)
	ok(a.n_vacas() == 0, "longe das vacas, não abastece ninguém")
	# Jersey: 2 por cercado, então são 3 cercados
	await novo_mundo()
	for i in 4:
		var c: Peca = m.colocar("cercado", Vector2i(20 + i * 3, 20), 0)
		for j in 2:
			m.prender_vaca(m.chegar_vaca("jersey"), c)
	a = m.colocar("alimentador", Vector2i(25, 23), 0)
	ok(a.n_vacas() == 6 and a.destinos.size() == 3, "com Jersey, 6 vacas são 3 cercados")
	_reabrir()
	ok(m.pecas[-1].n_vacas() == 6, "volta ligado depois de fechar e abrir")


func _rapida() -> void:
	print("Esteira rápida")
	await novo_mundo()
	Partida.saldo = 1e6
	perto(Partida.preco_metros("rapida", 10), 3000, 0, "custa $ 300 por metro, sem usar os metros grátis")
	_reta("esteira", Vector2i(20, 20), Vector2i(29, 20), 0)
	var antes := Partida.saldo
	var n: int = m.pecas.size()
	ok(_reta("rapida", Vector2i(22, 20), Vector2i(26, 20), 0), "arrastar por cima troca a esteira normal")
	perto(antes - Partida.saldo, 1500, 0, "a troca custa o preço cheio")
	ok(m.pecas.size() == n and m.chao[Vector2i(22, 20)].tipo == "rapida" and m.chao[Vector2i(21, 20)].tipo == "esteira" and Partida.metros_gratis == 10, "a antiga sai, sem devolução")
	_reta("rapida", Vector2i(28, 20), Vector2i(28, 20), 0)
	ok(m.chao[Vector2i(28, 20)].giro == 1, "trocar 1 metro só mantém o sentido")
	ok(not _reta("esteira", Vector2i(22, 20), Vector2i(23, 20), 0) and not _reta("rapida", Vector2i(0, 1), Vector2i(1, 1), 0), "não ocupa o lugar de outra peça")
	m.jogador.mover_peca(m.chao[Vector2i(28, 20)])
	ok(not m.pode_colocar("rapida", Vector2i(20, 20), 0), "mover uma rápida para cima de outra esteira não apaga nada")
	m.jogador.cancelar()
	_aprender(["reguladas", "lote", "transporte"])
	perto(Partida.preco("rapida"), 150, 0, "Transporte barato: metade do preço")
	# vazão, com curva: 4 bocas soltando sempre que cabe
	for tipo: String in ["esteira", "rapida"]:
		await novo_mundo()
		_aprender(["coleta", "firme"])
		for i in 5:
			m.colocar(tipo, Vector2i(20 + i, 20), 1)
		for i in 6:
			m.colocar(tipo, Vector2i(25, 20 - i), 0)
		var chegaram := 0
		var fora := 0
		for i in 1800:
			for b in 4:
				if m._livre(Vector3(20.5 + b, 0.83, 20.5), Dados.VAO_POTE):
					m.criar_produto(Vector3(20.5 + b, 0.83, 20.5)).linear_velocity = m.chao[Vector2i(20, 20)].constant_linear_velocity
			await get_tree().physics_frame
			for p: Produto in m.produtos.duplicate():
				var fim := p.global_position.z < 15.3
				if fim or p.global_position.y < 0.5:
					fora += int(not fim)
					chegaram += int(fim and i >= 600)
					m.produtos.erase(p)
					p.free()
		var cabe: float = Dados.PECAS[tipo].ppm
		ok(absf(chegaram * 3 - cabe) <= cabe * 0.05 and fora == 0, "%s leva %d potes/min (%d medidos)" % [Dados.PECAS[tipo].nome, cabe, chegaram * 3])
	# potes nas curvas, e a queda de 1 em 20
	for modo: Array in [["rapida", "rapida"], ["esteira", "rapida"], ["rapida", "esteira"]]:
		await novo_mundo()
		for i in 3:
			m.colocar(modo[0], Vector2i(20 + i, 20), 1)
		for i in 5:
			m.colocar(modo[1], Vector2i(23, 20 - i), 0)
		var passou := 0
		for i in 10:
			Partida.curvas = 0
			var p: Produto = m.criar_produto(Vector3(20.5, 0.87, 20.38 + i * 0.03))
			for t in 8 * 60:
				await get_tree().physics_frame
				if p.global_position.z < 16.6:
					break
			passou += int(p.global_position.z < 16.6 and p.global_basis.y.y > 0.8)
			m.produtos.erase(p)
			p.free()
		ok(passou == 10, "%s → %s: nada emperra nem tomba na curva (%d de 10)" % [modo[0], modo[1], passou])
		Partida.curvas = 19
		var q: Produto = m.criar_produto(Vector3(20.5, 0.85, 20.5))
		await passos(7)
		ok(q.global_position.y < 0.5, "%s → %s: o 20º cai" % modo)


func _caminhoes() -> void:
	print("Caminhão extra")
	await novo_mundo(true)
	Partida.saldo = 1e6
	perto(Partida.preco("vaga"), 15000, 0, "custa $ 15.000")
	ok(not m.pode_colocar("vaga", Vector2i(20, 5), 0) and not m.pode_colocar("vaga", Vector2i(20, -7), 2) and not m.pode_colocar("vaga", Vector2i(20, -6), 0), "só cabe encostado na rua e de frente para ela")
	var cabem := 0
	for x in range(-50, 50):
		cabem += int(m.pode_colocar("vaga", Vector2i(x, -19), 2))
	ok(cabem == 52, "vale qualquer ponto da rua (%d posições de um lado)" % cabem)
	var a: Peca = m.construir("vaga", Vector2i(20, -7), 0)
	var b: Peca = m.construir("vaga", Vector2i(26, -19), 2)
	ok(a and b and m.caminhoes.size() == 3, "dois extras, um de cada lado")
	perto(1e6 - Partida.saldo, 15000 + 15750, 0, "o segundo custa 5% a mais")
	# potes pela esteira, pela traseira
	for z in [4, 3, 2, 1]:
		m.colocar("esteira", Vector2i(21, z), 0)
	m.criar_produto(Vector3(21.5, 0.85, 3.5))
	m.criar_produto(Vector3(21.5, 0.85, 4.5))
	await passos(7)
	ok(a.caminhao.potes == 2 and m.docas.values() == [a.caminhao], "a esteira carrega o caminhão extra pela traseira")
	# um cheio e outro despachado à mão: saem juntos, cada venda conta uma vez
	a.caminhao.recarregar(97)
	m.criar_produto(Vector3(21.5, 1.6, -2))
	b.caminhao.recarregar(40)
	var antes := Partida.saldo
	m.jogador.alvo = b.caminhao
	m.jogador.interagir()
	await passos(1.5)
	ok(a.caminhao.fora and b.caminhao.fora and not m.caminhao.fora, "os dois extras saem, o primeiro fica")
	ok(Partida.potes_vendidos == 140, "cada venda conta uma única vez (%d potes)" % Partida.potes_vendidos)
	perto(Partida.saldo - antes, 140 * 130 - 200, 0, "cada um paga seu frete de $ 100")
	await passos(1)
	ok(a.caminhao.position.z < -7.0 and b.caminhao.position.z > -13.0, "saem pela rua")
	m.jogador.mover_peca(a)
	ok(m.jogador.movendo == null, "não dá para mover com o caminhão na estrada")
	# salva no meio da viagem
	var foto := Salvo.fotografar(m)
	_reabrir()
	_sem_diferencas(foto, "fechar e abrir com os caminhões na estrada")
	m.hud.continuar()
	a = m.chao[Vector2i(20, -7)]
	b = m.chao[Vector2i(26, -19)]
	await passos(30)
	ok(not a.caminhao.fora and not b.caminhao.fora and a.caminhao.position == a.position and a.caminhao.collision_layer == 1, "voltam para a própria vaga em 30 s")
	# mudar de lugar
	m.jogador.mover_peca(a)
	ok(m.jogador.movendo == a and m.caminhoes.size() == 2 and not a.caminhao.visible, "vazio e parado, dá para mover")
	m.jogador.celula = Vector2i(30, -7)
	m.jogador.fixar()
	ok(a.celula == Vector2i(30, -7) and a.caminhao.position == a.position and m.caminhoes.size() == 3, "o caminhão vai junto com a vaga")
	_aprender(["reguladas", "lote", "transporte"])
	perto(Partida.preco("vaga"), roundf(15000 * 0.5 * 1.05 * 1.05), 0, "Transporte barato: metade do preço")


# ------------------------------------------------------------------ brechas fechadas (ficha 04)

func _brechas() -> void:
	print("Brechas fechadas")
	# a brecha 1 era a fila da encaixotadora, que saiu do jogo
	# 2. curva cercada de peças: o produto cai do mesmo jeito, no chão livre mais próximo
	for cercas: Array in [[["esteira", Vector2i(23, 20), 3], ["esteira", Vector2i(22, 21), 0]], [["maquina", Vector2i(23, 18), 0], ["receptor", Vector2i(21, 21), 0]]]:
		await _curva_em_l()
		for c: Array in cercas:
			m.colocar(c[0], c[1], c[2])
		Partida.curvas = 19
		var p: Produto = m.criar_produto(Vector3(20.5, 0.9, 20.5))
		await passos(7)
		var cel := Vector2i(floori(p.global_position.x), floori(p.global_position.z))
		ok(p.caindo and p.global_position.y < 0.5 and not m.chao.has(cel) and p.collision_mask == Produto.BATE and Partida.curvas == 0, "curva cercada por %s: o pote cai no chão livre, a %.1f m" % [cercas[0][0], p.global_position.distance_to(Vector3(22.5, 0.2, 20.5))])
	# junção de duas esteiras de frente uma para a outra
	await novo_mundo()
	for z in range(24, 15, -1):
		m.colocar("esteira", Vector2i(23, z), 0)
	for i in 3:
		m.colocar("esteira", Vector2i(20 + i, 20), 1)
		m.colocar("esteira", Vector2i(26 - i, 20), 3)
	Partida.curvas = 19
	var pj: Produto = m.criar_produto(Vector3(20.5, 0.85, 20.5))
	await passos(7)
	ok(pj.caindo and pj.global_position.y < 0.5, "junção dupla também derruba o 20º")
	Partida.curvas = 19
	_aprender(["coleta", "firme"])
	pj = m.criar_produto(Vector3(20.5, 0.85, 20.5))
	await passos(7)
	ok(not pj.caindo and pj.global_position.z < 17.0, "com a Esteira firme, continua sem cair")

	# 3. limite: 200 no chão param as embaladoras, com aviso; o que anda na esteira não conta
	await novo_mundo()
	var avisos: Array[String] = []
	Partida.aviso.connect(func(t: String) -> void: avisos.append(t))
	m.prender_vaca(m.vacas[0], m.pecas[0])
	for x in range(-50, 50):
		m.por_peca("esteira", Vector2i(x, 40), 1)
	for i in 150:
		m.criar_produto(Vector3(-49.7 + i * 0.46, 0.83, 40.5)).freeze = true
	var emb: Peca = m.pecas[3]
	emb.estoque = 100
	await passos(9)
	ok(m.no_chao == 2 and m.produtos.size() == 152, "150 potes nas esteiras não contam como chão, e a embaladora trabalha (%d no chão)" % m.no_chao)
	for i in 198:
		m.criar_produto(Vector3(30 + (i % 20) * 0.5, 0.22, 20 + (i / 20) * 0.5)).caindo = true
	await passos(15)
	ok(m.no_chao == 200 and m.produtos.size() == 350, "com 200 no chão, a embaladora para")
	ok(avisos.any(func(t: String) -> bool: return t.begins_with("200 objetos no chão")) and m.gargalo() == "chão cheio", "e o jogador é avisado")
	for i in 2:
		var um: Produto = m.produtos[160]
		m.produtos.erase(um)
		um.free()
	await passos(6)
	ok(m.no_chao == 200 and m.produtos.size() == 350, "recolhendo objetos do chão, a embaladora volta até o limite de novo")
	avisos.clear()
	for i in 10:
		var um: Produto = m.produtos[160]
		m.produtos.erase(um)
		um.free()
	for i in 60:
		m.criar_produto(Vector3(20.0 + i * 0.46, 0.83, 40.5)).freeze = true
	await passos(30)
	ok(m.no_chao == 190 and m.produtos.size() == 400 and avisos.any(func(t: String) -> bool: return t.begins_with("400 potes nas esteiras")), "400 produtos soltos no total também param as embaladoras (%d no chão, %d ao todo)" % [m.no_chao, m.produtos.size()])

	# 4. dois receptores no mesmo tubo: 8 máquinas em cada um
	await novo_mundo()
	var r1: Peca = m.por_peca("receptor", Vector2i(20, 20), 0)
	var r2: Peca = m.por_peca("receptor", Vector2i(22, 20), 0)
	for x in range(20, 58):
		m.por_peca("tubo", Vector2i(x, 19), 0)
	var ms: Array[Peca] = []
	for i in 17:
		ms.append(m.por_peca("maquina", Vector2i(24 + 2 * i, 16), 0))
	m.recalcular()
	var em1: int = ms.filter(func(q: Peca) -> bool: return q.fontes == ([r1] as Array[Peca])).size()
	var em2: int = ms.filter(func(q: Peca) -> bool: return q.fontes == ([r2] as Array[Peca])).size()
	ok(em1 == 8 and em2 == 8, "2 receptores no mesmo tubo ligam 16 máquinas, 8 em cada (%d e %d)" % [em1, em2])
	ok(ms[16].fontes.is_empty(), "a 17ª fica sem receptor: o limite de 8 por receptor continua")


## Cada máquina de whey atende até 2 receptores e até 2 embaladoras.
func _duplas() -> void:
	print("Duas de cada por máquina")
	await novo_mundo()
	Partida.saldo = 1000000.0
	var rs: Array[Peca] = []
	var es: Array[Peca] = []
	for x: int in [20, 22, 24]:
		rs.append(m.colocar("receptor", Vector2i(x, 20), 0))
		es.append(m.colocar("embaladora", Vector2i(x, 12), 0))
	var posto: Peca = m.colocar("posto", Vector2i(24, 22), 0)
	m.construir_vaca("gir", Vector2i(23, 24), 0)
	var q: Peca = m.colocar("maquina", Vector2i(24, 16), 0)
	await passos(0.1)
	ok(rs[2].falta == "ligue a SAÍDA a uma máquina" and rs[2]._simbolo.text == "SEM ENCAIXE" and "sem encaixe" in posto.descricao(), "sem o cano, falta mesmo o encaixe (%s)" % posto.descricao())
	for x in range(20, 25):
		m.colocar("tubo", Vector2i(x, 19), 0)
		m.colocar("tubo", Vector2i(x, 14), 0)
	m.colocar("tubo", Vector2i(24, 15), 0)
	await passos(0.1)
	ok(q.fontes == ([rs[0], rs[1]] as Array[Peca]) and q.falta == "", "a máquina puxa de 2 receptores")
	ok(q.destinos == ([es[0], es[1]] as Array[Peca]) and es[0].fontes == ([q] as Array[Peca]) and es[1].fontes == ([q] as Array[Peca]), "e alimenta 2 embaladoras")
	ok(rs[2].descricao() == "Receptor sem operar: ligue mais uma máquina ao cano de leite: cada uma puxa de até 2 receptores", "o terceiro receptor pede outra máquina (%s)" % rs[2].descricao())
	ok(posto.descricao() == "Posto de coleta: o receptor precisa de mais uma máquina de whey", "o posto dele também (%s)" % posto.descricao())
	ok(es[2].falta == "ligue mais uma máquina ao cano de whey: cada uma alimenta até 2 embaladoras" and es[2]._simbolo.text == "FALTA MÁQUINA" and rs[2]._simbolo.text == "FALTA MÁQUINA", "e a terceira embaladora (%s)" % es[2].descricao())
	# os dois receptores esvaziam juntos, e as duas embaladoras recebem partes iguais
	for r in rs:
		r.falta = ""      # sem posto: o leite é posto pelo teste
	rs[0].estoque = 600.0
	rs[1].estoque = 600.0
	var potes := await _embalados(es, 30.0)
	perto(rs[0].estoque, rs[1].estoque, 150.0, "os dois receptores esvaziam por igual")
	ok(rs[0].estoque < 400.0 and rs[1].estoque < 400.0, "e os dois mandam leite (%d e %d L)" % [rs[0].estoque, rs[1].estoque])
	ok(potes[0] >= 2 and absi(potes[0] - potes[1]) <= 1 and potes[2] == 0, "as duas embaladoras trabalham por igual " + str(potes))
	rs[0].estoque = 600.0
	rs[1].estoque = 600.0
	es[0].falta = "teste"
	potes = await _embalados(es, 42.0)      # 7 potes no ritmo cheio da máquina
	ok(potes[0] == 0 and potes[1] >= 6, "se uma para, a outra embala tudo " + str(potes))
	es[0].falta = ""
	# a segunda máquina atende quem sobrou
	m.colocar("tubo", Vector2i(25, 19), 0)
	m.colocar("tubo", Vector2i(26, 19), 0)
	for c: Vector2i in [Vector2i(26, 15), Vector2i(26, 14), Vector2i(25, 14)]:
		m.colocar("tubo", c, 0)
	m.colocar("maquina", Vector2i(26, 16), 0)
	await passos(0.1)
	ok(rs[2].falta == "" and es[2].falta == "" and not "receptor precisa" in posto.descricao(), "com a segunda máquina, os avisos somem (%s)" % posto.descricao())
	ok(m.pecas.all(func(p: Peca) -> bool: return p.tipo != "maquina" or (p.fontes.size() <= 2 and p.destinos.size() <= 2)), "e nenhuma passa de 2 de cada")
	# muitas em um cano só: 8 máquinas e 6 embaladoras embalam os 80 potes por minuto
	await novo_mundo()
	Partida.saldo = 1000000.0
	es.clear()
	var ms: Array[Peca] = []
	for i in 6:
		es.append(m.por_peca("embaladora", Vector2i(20 + 2 * i, 12), 0))
	for i in 8:
		ms.append(m.por_peca("maquina", Vector2i(20 + 2 * i, 15), 0))
	for x in range(20, 36):
		m.por_peca("tubo", Vector2i(x, 14), 0)
	m.recalcular()
	ok(es.all(func(e: Peca) -> bool: return e.fontes.size() in [2, 3]), "8 máquinas se espalham pelas 6 embaladoras " + str(es.map(func(e: Peca) -> int: return e.fontes.size())))
	potes = await _embalados(es, 90.0, ms)
	var soma: int = potes.reduce(func(a: int, b: int) -> int: return a + b, 0)
	perto(soma / 1.5, 80.0, 4.0, "e embalam tudo o que elas fazem")


## Quantos potes cada embaladora começa a embalar nesse tempo. ms: máquinas que fazem whey no ritmo cheio, sem leite de verdade.
func _embalados(es: Array[Peca], seg: float, ms: Array[Peca] = []) -> Array[int]:
	var n: Array[int] = []
	var antes: Array[float] = []
	for e in es:
		n.append(0)
		antes.append(e.ciclo)
	for i in roundi(seg * 60.0):
		for q in ms:
			q.estoque = minf(3.0, q.estoque + 10.0 / 3600.0)
		await get_tree().physics_frame
		for k in es.size():
			if es[k].ciclo > antes[k]:
				n[k] += 1
			antes[k] = es[k].ciclo
	return n


# ------------------------------------------------------------------ ranking mundial (ficha 05)

var _pulo := 0.0

## O relógio do servidor anda junto com o do teste, que é mais rápido que o de verdade.
func _relogio() -> float:
	return 1.8e9 + Engine.get_physics_frames() / 60.0 + _pulo


## Anda a partida em saltos de 4 segundos, esperando cada sinal chegar.
func _mapa_agora() -> void:
	Rede._espera_mapa = 0.0
	for i in 3:
		await get_tree().process_frame
	while Rede._mapa_indo:
		await get_tree().process_frame


func _mapas_do_mentor() -> void:
	var quantos := func() -> int: return int((await Rede._pedir("/painel/dados", {"senha": "senha-de-teste"})).dados.mapas)
	await _mapa_agora()
	var r := await Rede._pedir("/parecidas", {"chave": Rede.chave})
	ok(await quantos.call() == 1 and r.codigo == 200 and r.dados.eu.gargalo == m.gargalo() and int(r.dados.eu.pecas.maquina) == m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "maquina").size(), "o mapa chega ao servidor com a fábrica certa")
	perto(Rede._espera_mapa, 3600.0, 5.0, "o próximo vai em 1 hora")
	Rede.carregar()
	_pulo += 1200.0
	Rede.abriu(m, true)
	perto(Rede._espera_mapa, 2400.0, 5.0, "fechar e abrir o jogo não adianta o envio")
	_pulo += 9000.0
	Rede.abriu(m, true)
	perto(Rede._espera_mapa, 180.0, 0.1, "depois de mais de 1 hora, vai 3 minutos após abrir")
	m.hud.abrir_preferencias(true)
	ok(m.hud._prefs._mapa.text == "LIGADO", "Preferências mostra o mapa ligado")
	m.hud._prefs._mapa.pressed.emit()
	await _mapa_agora()
	ok(m.hud._prefs._mapa.text == "DESLIGADO" and await quantos.call() == 0 and not Rede.tirar_mapa, "desligar apaga o mapa do servidor")
	await _mapa_agora()
	ok(await quantos.call() == 0, "e ele não volta sozinho")
	m.hud._prefs._mapa.pressed.emit()
	m.hud.abrir_preferencias(false)
	await _mapa_agora()
	ok(await quantos.call() == 1, "ligar manda de novo")
	var certo := Rede.servidor
	Rede.servidor = "http://127.0.0.1:1"
	Rede.definir_mapa(false)
	await _mapa_agora()
	Rede.carregar()
	ok(Rede.tirar_mapa and not Rede.mapa, "sem internet, o pedido de apagar fica guardado")
	Rede.servidor = certo
	await _mapa_agora()
	ok(not Rede.tirar_mapa and await quantos.call() == 0, "e é feito quando ela volta")
	Rede.definir_mapa(true)
	Rede.soube_mapa = false
	await _mapa_agora()
	ok(await quantos.call() == 0, "quem já jogava antes só envia depois de ser avisado")
	Rede.soube_mapa = true
	await _em_dia()      # o relógio pulou 2h50 aqui em cima, e a fazenda anda esse tempo


func _avancar(seg: float, por_s := 0.0) -> void:
	var ate := Partida.tempo + seg
	while Partida.tempo < ate:
		var s := minf(4.0, ate - Partida.tempo)
		Partida.tempo += s
		Partida.em += s      # a fazenda andou junto com o relógio
		_pulo += s
		Partida.faturamento += roundf(por_s * s / 130.0) * 130.0
		await get_tree().process_frame
		while Rede._ocupado:
			await get_tree().process_frame


## Fábrica de quem chega a $ 1 milhão: o servidor confere se a enviada daria conta do faturamento.
func _crescer() -> void:
	for i in 6:
		m.por_peca("posto", Vector2i(-40 + i * 3, -30), 0)
		m.por_peca("maquina", Vector2i(-40 + i * 3, -36), 0)
		m.por_peca("embaladora", Vector2i(-40 + i * 3, -42), 0)
	m.recalcular()


func _sinal_agora() -> void:
	while Rede._ocupado:
		await get_tree().process_frame
	Rede._espera = 0.0
	for i in 3:
		await get_tree().process_frame
	while Rede._ocupado:
		await get_tree().process_frame


const PORTA := Vector3(0, 0.1, -43)      # na frente da casa, onde a loja abre

func _na_loja() -> void:
	m.jogador.global_position = PORTA
	m.hud.abrir_loja(true)


func _tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	m.hud._input(e)


func _ranking() -> void:
	print("Ranking mundial")
	# desligado: o jogo é o mesmo de antes
	await novo_mundo()
	ok(not m.hud._jogador.visible and not m.hud._t_dados.visible and not Rede._envia(), "sem servidor, o jogo não pergunta nada e não usa a internet")
	_tecla(KEY_TAB)
	ok(m.hud._ranking.visible and "não está ligado" in m.hud._ranking._estado.text, "TAB abre o ranking e avisa que ele está desligado")
	var t := Partida.tempo
	await passos(1)
	perto(Partida.tempo - t, 1.0, 0.05, "com o ranking aberto, o relógio continua")
	_tecla(KEY_TAB)
	ok(not m.hud._ranking.visible, "TAB de novo fecha")

	Rede.relogio = _relogio
	var pid := await _subir_servidor()
	if pid > 0:
		await _ranking_com_servidor(int(Rede.servidor.split(":")[-1]))
	_baixar_servidor(pid)


## Servidor local numa porta livre. Devolve o processo, ou -1 se ele não respondeu.
func _subir_servidor() -> int:
	var livre := TCPServer.new()
	livre.listen(0, "127.0.0.1")
	var porta := livre.get_local_port()
	livre.stop()
	var py := OS.get_environment("PYTHON") if OS.has_environment("PYTHON") else "python3"
	OS.set_environment("EXIGE", Rede.versao())      # como no ar: pedido sem a versão é recusado
	var pid := OS.create_process(py, [ProjectSettings.globalize_path("res://servidor/local.py"), str(porta)])
	Rede.limite = 0.0
	Rede.servidor = "http://127.0.0.1:%d" % porta
	var de_pe := false
	for i in 200:
		if not (await Rede.ranking()).is_empty():
			de_pe = true
			break
		OS.delay_msec(100)
	ok(de_pe, "servidor local de pé" + ("" if de_pe else ": falta Python com boto3, moto e websockets? (variável PYTHON)"))
	if not de_pe:
		OS.kill(pid)
	Rede._viu_site = false
	Rede._espera_versao = 0.0
	if de_pe:
		await _ate(func() -> bool: return Rede._viu_site, 14.0)
	Rede.sabe_passos = false      # a pergunta do registro é só do grupo dele
	return pid if de_pe else -1


func _baixar_servidor(pid: int) -> void:
	if pid > 0:
		OS.kill(pid)
	Rede.servidor = ""
	for f in DirAccess.get_files_at(Rede.pasta) if DirAccess.dir_exists_absolute(Rede.pasta) else PackedStringArray():
		DirAccess.remove_absolute(Rede.pasta.path_join(f))
	DirAccess.remove_absolute(Rede.pasta)
	DirAccess.remove_absolute(Rede.arquivo)


func _ranking_com_servidor(porta: int) -> void:
	# primeira vez
	m.free()
	Salvo.apagar()
	_abrir_jogo()
	Rede.soube_passos = true      # a pergunta do registro tem o grupo dela
	var tj: TelaJogador = m.hud._jogador
	ok(tj.visible and not tj._aceito.button_pressed, "na primeira vez, o jogo pergunta; a caixa dos dados vem desmarcada")
	_tecla(KEY_ESCAPE)
	ok(tj.visible, "a pergunta não some sem resposta")
	tj._nome.text = "a!"
	await tj._confirmar()
	ok(tj.visible and "3 a 16" in tj._erro.text, "nome inválido: explica o motivo")
	tj._nome.text = "Zé do Whey"
	tj._aceito.button_pressed = true
	await tj._confirmar()
	ok(not tj.visible and Rede.nome == "Zé do Whey" and Rede.metrica, "nome aceito")
	Rede.carregar()
	ok(Rede.nome == "Zé do Whey" and Rede.respondeu and Rede.chave.length() == 64, "nome e chave ficam no computador, fora da partida")

	ok(Rede.mapa and Rede.soube_mapa and "sem o seu nome" in TelaJogador.MAPA, "o mapa vai por padrão, e a primeira tela conta isso")

	# partida inteira: 3h20, com skills e uma fábrica de verdade
	await _fabrica()
	await _mapas_do_mentor()
	ok(not m.hud._jogador.visible, "na segunda vez, não pergunta mais")
	_aprender([])
	var ordem := ["pasto", "reguladas", "coleta", "lote"]
	for i in 4:
		await _avancar(1500, 6.0)
		if Partida.pontos_livres() == 0:
			Partida.pontos_ganhos += 1
		Partida.aprender(ordem[i])
	ok(Partida.fora == "", "um sinal por minuto, e a partida vale (%s, ausente %d s, fazenda %d s)" % [Partida.fora, Partida.ausente, Partida.tempo])
	ok(Partida.tempo > 16000.0 and Partida.ausente > 10000.0 and Partida.fora == "", "as 2h50 com o jogo fechado entram no tempo da fazenda, e o servidor aceita")
	for e: Array in [[18200, 110_000.0], [20200, 420_000.0], [22200, 999_000.0]]:      # cresce como uma fábrica: o servidor recusa um salto
		await _avancar(e[0] - Partida.tempo, (e[1] - Partida.faturamento) / (e[0] - Partida.tempo))
	Partida.faturamento = 999_960.0
	_crescer()
	var fabrica: Array = m.planta()
	Partida.vender(1)
	var final := Partida.tempo_final
	perto(final, 12000.0 + 10200.0, 60.0, "o tempo final inclui as 2h50 com o jogo fechado")
	perto(Partida.tempo, final, 60.0, "e a fazenda andou o mesmo tempo que o cronômetro")
	await get_tree().process_frame
	ok(m.hud._t_titulo.text == TelaModos.FIM and not Partida.jogando and "Enviando" in m.hud._t_texto.text, "ao bater a meta, avisa que está enviando")
	while Rede._enviando or "Enviando" in Rede.resultado:
		await get_tree().process_frame
	ok("1º lugar no mundo" in m.hud._t_texto.text, "e mostra o lugar no mundo")
	var r := await Rede.ranking()
	perto(r.lista[0].tempo / 1000.0, final, 0.001, "o tempo no ranking é o do cronômetro")
	var reg := await Rede.registro(r.lista[0].reg)
	ok(reg.skills == ordem, "skills na ordem em que foram escolhidas")
	ok(reg.planta.map(func(n: float) -> int: return int(n)) == fabrica and fabrica.size() == m.pecas.size() * 4, "a planta é igual à fábrica (%d peças)" % m.pecas.size())
	var v: Dictionary = (await Rede._pedir("/painel/dados", {"senha": "senha-de-teste"})).dados.versoes[0].soma
	ok(v.comecou >= 1 and v.terminou == 1 and v.s_lote == 1 and v.keys().any(func(k: String) -> bool: return k in ["f0", "f1", "f2"]), "as métricas chegam à página do dono do jogo")

	# a tela, que abre por cima da do fim da corrida
	_tecla(KEY_TAB)
	for i in 600:
		await get_tree().process_frame
		if not m.hud._ranking._planta._pecas.is_empty():
			break
	var tr: TelaRanking = m.hud._ranking
	ok(tr._lista.get_child_count() == 1 and tr._planta._pecas.size() == m.pecas.size() and "Pasto melhor  >  Máquinas reguladas" in tr._skills.text, "TAB mostra a lista, a planta e as skills")
	ok(Dados.relogio(final) in tr._meu.text, "e o seu melhor tempo")
	_tecla(KEY_ESCAPE)
	ok(not tr.visible and m.hud._t_titulo.text == TelaModos.FIM and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "ESC fecha o ranking e volta para o fim da corrida")

	# nova partida não apaga o ranking; arquivo alterado e volta no tempo
	await novo_mundo()
	ok((await Rede.ranking()).lista.size() == 1, "nova partida não apaga o tempo")
	await _avancar(600)
	m.salvar()
	var antigo := FileAccess.get_file_as_bytes(Salvo.arquivo)
	await passos(9)
	await _sinal_agora()
	_reabrir(false)
	m.hud.continuar()
	await _sinal_agora()
	ok(Partida.fora == "" and Rede.resultado == "", "queda de luz: volta 9 segundos e continua valendo")
	await _avancar(120)
	await _sinal_agora()
	var numero := Partida.numero
	_reabrir()
	ok(Partida.numero == numero, "fechar e abrir mantém a mesma partida")
	m.free()
	var d: Dictionary = bytes_to_var(antigo.slice(32))
	d.partida.faturamento = 999_000.0
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(d))
	for fim: String in ["", ".copia"]:
		var f := FileAccess.open(Salvo.arquivo + fim, FileAccess.WRITE)
		f.store_buffer(h.finish() if fim == "" else antigo.slice(0, 32))
		f.store_buffer(var_to_bytes(d))
		f.close()
	_abrir_jogo()
	ok(Partida.faturamento == 0.0 and Partida.tempo == 0.0, "arquivo alterado por fora não abre")
	m.free()
	Salvo.apagar()
	var f2 := FileAccess.open(Salvo.arquivo, FileAccess.WRITE)
	f2.store_buffer(antigo)
	f2.close()
	var avisos: Array[String] = []
	var ouvir := func(x: String) -> void: avisos.append(x)
	Partida.aviso.connect(ouvir)
	_abrir_jogo()
	m.hud.continuar()
	await _sinal_agora()
	ok(Partida.fora == "voltou" and avisos.any(func(x: String) -> bool: return "voltou no tempo" in x), "arquivo antigo copiado de volta: abre, avisa e sai do ranking")
	var t := Partida.tempo
	await passos(1)
	ok(Partida.tempo > t, "e a partida continua")
	_reabrir()
	ok(Partida.fora == "voltou" and "fora do ranking" in m.hud._modos._status.corrida.text, "a marca fica salva")

	# internet que cai
	await novo_mundo()
	_crescer()
	for e: Array in [[1500, 3.0], [1500, 20.0], [2000, 60.0], [3000, 250.0]]:
		await _avancar(e[0], e[1])
	Rede.servidor = "http://127.0.0.1:1"
	avisos.clear()
	await _avancar(300, 60.0)
	ok(avisos.filter(func(x: String) -> bool: return "Sem internet" in x).size() == 1 and Partida.fora == "", "sem internet: avisa uma vez e a partida segue")
	Partida.faturamento = 999_960.0
	Partida.vender(1)
	for i in 30:
		await get_tree().process_frame
	while Rede._enviando:
		await get_tree().process_frame
	ok("guardado" in m.hud._t_texto.text and DirAccess.get_files_at(Rede.pasta).size() == 1, "bater a meta sem internet guarda o tempo")
	var caminho: String = Rede.pasta.path_join(DirAccess.get_files_at(Rede.pasta)[0])
	var melhor := Partida.tempo_final
	await novo_mundo()
	Rede.servidor = "http://127.0.0.1:%d" % porta
	_pulo += 3600.0
	Rede._espera_envio = 0.0
	for i in 5:
		await get_tree().process_frame
	while Rede._enviando:
		await get_tree().process_frame
	r = await Rede.ranking()
	ok(not FileAccess.file_exists(caminho) and r.lista.size() == 1 and absf(r.lista[0].tempo / 1000.0 - melhor) < 0.001, "a internet volta e o tempo é enviado, mesmo com outra partida aberta")
	DirAccess.make_dir_recursive_absolute(Rede.pasta)
	var falso := FileAccess.open(Rede.pasta.path_join("x"), FileAccess.WRITE)
	falso.store_buffer(var_to_bytes({"chave": Rede.chave, "tempo": 1}))
	falso.close()
	await Rede._enviar_guardados()
	ok(DirAccess.get_files_at(Rede.pasta).is_empty(), "um tempo guardado e alterado por fora é jogado fora")

	# servidor que aceita a ligação e nunca responde
	var mudo := TCPServer.new()
	mudo.listen(0, "127.0.0.1")
	Rede.servidor = "http://127.0.0.1:%d" % mudo.get_local_port()
	Rede._espera = 0.0
	var pior := 0
	t = Partida.tempo
	for i in 600:
		var a := Time.get_ticks_usec()
		await get_tree().process_frame
		pior = maxi(pior, Time.get_ticks_usec() - a)
	ok(Rede._ocupado and Partida.tempo - t > 9.0 and pior < 60_000, "servidor mudo não segura o jogo (pior imagem: %d ms)" % (pior / 1000))
	mudo.stop()
	while Rede._ocupado:
		await get_tree().process_frame
	Rede.servidor = "http://127.0.0.1:%d" % porta

	# quem não quer
	ok(await Rede.apagar_dados() == "" and Rede.nome == "" and (await Rede.ranking()).lista.is_empty(), "apagar meus dados tira tudo do ranking")
	Rede.sem_ranking(false)
	await novo_mundo()
	await _avancar(200)
	ok(not Rede._envia() and Rede._salto == false and Rede._espera <= 0.0, "sem nome e sem aceitar os dados, nada é enviado")
	m.hud.abrir_menu()
	ok("Métricas desligadas" in m.hud._t_texto.text, "o menu diz que as métricas estão desligadas")

	# partida começada em outra versão: métricas sim, ranking não
	await Rede._pedir("/painel/senha", {"codigo": "codigo-de-teste", "nova": "senha-de-teste-1"})
	Rede.sem_ranking(true)
	Rede.servidor = ""
	await novo_mundo()
	Rede.servidor = "http://127.0.0.1:%d" % porta
	Partida.versao = "0.6.0"
	Partida.mudou_versao = true
	Partida.tempo = 4500.0
	Partida.faturamento = 45_110.0
	Rede._salto = true
	await _avancar(50)
	m.hud.abrir_menu()
	ok("ainda não enviadas" in m.hud._t_texto.text, "o menu avisa que as métricas ainda não foram")
	m.hud.continuar()
	await _avancar(150)
	m.hud.abrir_menu()
	ok("Último envio" in m.hud._t_texto.text and Partida.fora == "", "e depois diz que foram enviadas")
	m.hud.continuar()
	var pv: Array = (await Rede._pedir("/painel/dados", {"senha": "senha-de-teste-1"})).dados.versoes.filter(func(x: Dictionary) -> bool: return x.versao == "0.6.0")
	ok(pv.size() == 1 and pv[0].soma.comecou == 1.0 and not pv[0].soma.has("p0_n"), "partida antiga aparece na página, sem contar os pontos que já tinha")
	Partida.faturamento = 999_960.0
	Partida.vender(1)
	for i in 30:
		await get_tree().process_frame
	ok(Partida.tempo_final > 0.0 and not Rede._enviando and (await Rede._pedir("/ranking?versao=0.6.0")).dados.lista.is_empty(), "e não entra no ranking")
	Partida.aviso.disconnect(ouvir)


# ------------------------------------------------------------------ missões

## Joga até a missão i ser cumprida e confere se só ela foi.
func _cumpriu(i: int, o_que: String) -> void:
	await passos(0.6)
	ok(Partida.missao == i + 1 and m.paisagem.enfeites.size() == i + 1, "missão %d: %s" % [i + 1, o_que])
	m._missao_espera = 0.0      # não espera o respiro entre uma e outra


func _missoes() -> void:
	print("Missões")
	await novo_mundo(true)
	var saldo := Partida.saldo
	await passos(1.2)
	m.hud.abrir_missoes(true)
	ok(Partida.missao == 0 and "1 DE 16" in m.hud._mi_num.text and m.hud._mi_nome.text == "Primeiro pote" and "tubo" in m.hud._mi_como.text and m.hud._mi_num.is_visible_in_tree(), "começa na missão 1, e a tecla M diz como fazer")
	m.hud.abrir_missoes(false)
	ok(not m.hud._mi_num.is_visible_in_tree(), "com a tela fechada, a missão não ocupa lugar")
	m.prender_vaca(m.vacas[0], m.pecas[0])
	m.jogador.pegar(m.criar_produto(Vector3(7, 1, 15)))
	m._missao_espera = 0.0
	await _cumpriu(0, "um pote na mão")
	m.jogador.largar()
	await get_tree().process_frame
	ok(m.hud._feita.visible and "Canteiros" in m.hud._feita_premio.text, "o aviso diz o prêmio")
	ok(Partida.saldo <= saldo, "missão não dá dinheiro")
	await passos(1)
	ok(Partida.missao == 1, "a segunda espera a venda")
	Partida.vender(1)
	m._missao_espera = 0.0
	await _cumpriu(1, "primeira venda")
	_reta("esteira", Vector2i(10, 0), Vector2i(10, -6), 0)
	await passos(1)
	ok(Partida.missao == 2, "esteira longe da embaladora não vale")
	_reta("esteira", Vector2i(0, -2), Vector2i(0, -7), 0)
	_reta("esteira", Vector2i(1, -2), Vector2i(1, -7), 0)
	await _cumpriu(2, "esteira da embaladora até o caminhão")
	await passos(1)
	ok(Partida.missao == 3, "a quarta espera uma skill")
	Partida.pontos_ganhos = 4
	Partida.aprender("pasto")
	m._missao_espera = 0.0
	await _cumpriu(3, "primeira skill")
	for i in 9:
		var c: Peca = m.por_peca("cercado", Vector2i(-40 + i * 4, 30), 0)
		var v: Vaca = m.chegar_vaca("gir")
		if i == 0:
			m.prender_vaca(v, c)
	m.recalcular()
	m._missao_espera = 0.0
	await _cumpriu(4, "segunda vaca")
	await passos(1)
	ok(Partida.missao == 5, "outra Gir não vale como raça nova")
	var plataformas: Array = m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "cercado" and p.vacas.is_empty())
	m.prender_vaca(m.chegar_vaca("jersey"), plataformas.pop_front())
	m._missao_espera = 0.0
	await _cumpriu(5, "raça nova")
	Partida.potes_vendidos = 99
	await passos(1)
	m.hud._pintar_missao()
	ok(Partida.missao == 6 and is_equal_approx(m.hud._mi_barra.value, 99.0) and "99 de 100" in m.hud._mi_premio.text, "a barra mostra 99 de 100 potes")
	Partida.potes_vendidos = 100
	m._missao_espera = 0.0
	await _cumpriu(6, "100 potes vendidos")
	for i in 10:
		Partida.registrar_pote()
	m._missao_espera = 0.0
	await _cumpriu(7, "10 potes por minuto")
	m.colocar("alimentador", Vector2i(20, 30), 0)
	await passos(1)
	ok(Partida.missao == 8, "alimentador longe das vacas não vale")
	m.colocar("alimentador", Vector2i(-41, 28), 0)
	m._missao_espera = 0.0
	await _cumpriu(8, "alimentador cuidando de uma vaca")
	var solta: Peca = m.colocar("maquina", Vector2i(20, 40), 0)
	await passos(1)
	ok(Partida.missao == 9 and Missoes.progresso(m, 9) == [m.quantas("maquina"), 2], "máquina solta não vale")
	solta.falta = ""      # como se estivesse ligada
	m._missao_espera = 0.0
	await _cumpriu(9, "2 máquinas de whey ligadas")
	# fecha e abre no meio
	_reabrir()
	ok(Partida.missao == 10 and m.paisagem.enfeites.size() == 10, "ao reabrir, a missão e os enfeites continuam")
	m.hud.continuar()
	for p: Peca in m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "cercado" and p.vacas.is_empty()):
		m.prender_vaca(m.chegar_vaca("gir"), p)
	m._missao_espera = 0.0
	await _cumpriu(10, "10 vacas")
	for i in 30:
		Partida.registrar_pote()
	m._missao_espera = 0.0
	await _cumpriu(11, "30 potes por minuto")
	for s in ["negociador", "obra", "rebanho"]:
		Partida.aprender(s)
	m._missao_espera = 0.0
	await _cumpriu(12, "4 skills")
	for i in 60:
		Partida.registrar_pote()
	m._missao_espera = 0.0
	await _cumpriu(13, "60 potes por minuto")
	m.colocar("vaga", Vector2i(20, -7), 0)
	m._missao_espera = 0.0
	await _cumpriu(14, "segundo caminhão")
	for i in 40:
		m.prender_vaca(m.chegar_vaca("gir"), m.por_peca("cercado", Vector2i(-45 + (i % 20) * 4, 36 + (i / 20) * 4), 0))
	m.recalcular()
	m._missao_espera = 0.0
	await _cumpriu(15, "50 vacas")
	await passos(1)
	m.hud._pintar_missao()
	ok(m.hud._mi_nome.text == "Todas cumpridas!", "no fim, a tela diz que todas foram cumpridas")
	# tela das missões e passeio até o prêmio
	m.hud.abrir_missoes(true)
	ok(m.hud._missoes.visible and "CUMPRIDA" in m.hud._cartoes_m[15][1].text, "a tela lista as missões cumpridas")
	m.hud._cartoes_m[1][0].pressed.emit()
	ok(m.hud._passeio != null and not get_tree().paused and not m.hud._missoes.visible, "clicar em uma cumprida leva a câmera ao prêmio")
	m.hud.continuar()
	ok(m.jogador.camera.current and Partida.jogando, "e depois volta ao jogo")
	# partida salva antes de existirem missões
	var d := Salvo.fotografar(m)
	d.partida.erase("missao")
	Salvo.guardar(d, true)
	_reabrir(false)
	ok(Partida.missao == 9 and m.paisagem.enfeites.size() == 9 and "9 missões" in m.hud._aviso.text, "partida antiga: as que já estavam feitas contam")
	await novo_mundo()
	ok(Partida.missao == 0 and m.paisagem.enfeites.is_empty(), "partida nova recomeça as missões")


# ------------------------------------------------------------------ visitas

## Espera de verdade: a conversa com o servidor usa o relógio do computador, e o teste anda mais rápido que ele.
func _ate(cond: Callable, seg := 12.0) -> bool:
	var fim := Time.get_ticks_msec() + seg * 1000.0
	while Time.get_ticks_msec() < fim:
		if await cond.call():
			return true
		await get_tree().process_frame
		OS.delay_msec(2)
	return false


## O outro jogador: fala direto com o servidor, como faria o jogo dele.
func _outro(chave: String, dono: String, x: float, mais := {}) -> Dictionary:
	return (await Rede._pedir("/sala", {"chave": chave, "dono": dono, "passos": [200, roundi(x * 100.0) - 100, 0, 3000, 0, 0, roundi(x * 100.0), 0, 3000, 0], "cara": 13, "fala": 0, "vez": 0, "v": 0}.merged(mais, true))).dados


func _visitas() -> void:
	print("Visitas")
	await novo_mundo()
	_tecla(KEY_V)
	ok(m.hud._fazendas.fundo.visible and "não está ligado" in m.hud._fazendas._estado.text, "V abre o navegador e avisa que o modo online está desligado")
	_tecla(KEY_V)
	ok(not m.hud._fazendas.fundo.visible and not m.sala.dentro and not m.hud._gente.visible, "sem servidor, ninguém entra e nada aparece")
	var pid := await _subir_servidor()
	if pid > 0:
		await _visitas_com_servidor()
	Rede.visita = {}
	Rede.voltou = false
	Rede.recarregar = func() -> void: get_tree().reload_current_scene()
	if is_instance_valid(m):
		m.free()
	_baixar_servidor(pid)


func _visitas_com_servidor() -> void:
	Rede.recarregar = func() -> void: _recarregou = true
	var ana := "a".repeat(64)
	var ana_id := ana.sha256_text().left(24)
	var planta := [0, -1, 10, 0, 3, 0, 4, 0, 4, 0, 1, 0, 5, 0, -1, 0, 2, 0, 6, 0, 9, 0, 8, 0, 9, 0, 9, 0, 0, 5, 20, 0, 0, 9, 20, 0]
	var dela := {"chave": ana, "aberta": true, "planta": planta, "vacas": [0, 4, 7, 2, 7, 2], "skills": ["pasto"], "fat": 3_200_000, "missao": 6}
	await Rede._pedir("/nome", {"chave": ana, "nome": "Ana"})
	await Rede._pedir("/fazenda", dela)

	# sem nome
	var tf: TelaFazendas = m.hud._fazendas
	_tecla(KEY_V)
	ok(await _ate(func() -> bool: return tf._dados.size() == 1) and "Fazenda de Ana" in _textos(tf._lista) and "Ouro" in _textos(tf._lista), "a lista mostra a fazenda da Ana, com a patente")
	await tf.entrar(tf._dados[0])
	ok(m.hud._jogador.visible and Rede.visita.is_empty(), "sem nome, o jogo pede um antes da visita")
	m.hud._jogador.fechar()
	ok(await Rede.escolher("Beto", false) == "" and Rede.porta == 0, "com nome, a fazenda já nasce aberta para todos")
	ok(await _ate(func() -> bool: return m.sala.dentro, 14.0) and (await Rede.fazendas()).lista.size() == 2 and Rede.soube_porta and "aberta para visitas" in m.hud._aviso.text, "aparece na lista sozinha, e o jogo avisa uma vez")
	var da_lista: Array = (await Rede.fazendas("Beto")).lista
	ok(da_lista.size() == 1 and da_lista[0].gente == 1 and da_lista[0].dono, "o servidor conta o dono dentro da própria fazenda")
	await tf.atualizar()
	ok("1/12" in _textos(tf._lista), "e a lista mostra 1/12 nela")
	tf._procura.text = "ninguém"
	tf.atualizar()
	ok(await _ate(func() -> bool: return "com este nome" in tf._estado.text), "procurar um nome que não existe")
	tf._procura.text = "ana"
	tf.atualizar()
	ok(await _ate(func() -> bool: return tf._dados.size() == 1), "procurar pelo nome")
	tf._procura.text = ""
	tf._procura.grab_focus()
	_tecla(KEY_K)
	ok(tf.fundo.visible and not m.hud._skills.visible, "escrever o nome não abre outras janelas")
	tf._procura.release_focus()

	var certo := Rede.servidor
	Rede.servidor = "http://127.0.0.1:9"
	ok(await Rede.definir_porta(1) != "" and Rede.porta == 0, "sem internet, a porta não muda e o jogo diz por quê")
	ok("ainda não tem as visitas" in Rede.ou_erro({"codigo": 404, "dados": {"erro": "não existe"}}, "").erro, "com o servidor antigo, o aviso explica")
	Rede.servidor = certo

	# visitar
	await passos(5)
	Partida.saldo = 1234.0
	var numero := Partida.numero
	var eram: int = m.pecas.size()
	await tf.entrar(tf._dados[0])
	ok(_recarregou and Rede.visita.nome == "Ana", "Entrar guarda a partida e troca de fazenda")
	var arquivo := FileAccess.get_file_as_bytes(Salvo.arquivo)
	m.free()
	_abrir_jogo()
	ok(m.visitando and Partida.jogando and not m.hud._tela.visible, "a visita começa direto, sem tela de início")
	ok(m.planta() == planta and m.vacas.size() == 3 and m.vacas[0].raca == "holandesa" and m.pecas[7].vacas.size() == 2, "a fazenda é igual à da Ana: peças e vacas")
	ok(Partida.patente() == 2 and m.paisagem.patente == 2 and m.paisagem.enfeites.size() == 6 and Partida.tem("pasto"), "com a patente, os enfeites e as skills dela")
	await passos(40)
	ok(m.produtos.size() + m.caminhao.potes > 0, "a fábrica dela funciona diante da visita (%d potes)" % m.produtos.size())
	Partida.vender(50_000)
	perto(Partida.faturamento, 3_200_000, 0, "mas nada é vendido, nem conta para ninguém")
	for k in [KEY_B, KEY_K, KEY_P, KEY_M]:
		_tecla(k)
	ok(not m.hud._janela_aberta(), "loja, skills, patentes e missões ficam na fazenda de cada um")
	m.jogador.position = Vector3(-2.5, 0.1, 1.5)
	m.jogador.rotation.y = -PI / 2.0
	m.jogador.camera.rotation.x = -0.4
	await passos(0.2)
	ok(m.jogador.mirar() is Peca and m.jogador.alvo == null and m.jogador.dica() == "", "a visita olha para as máquinas, mas não pega nada")
	ok(not m.salvar() and not Rede._envia(), "a visita não salva e não conta para o ranking")

	# ver e ser visto
	ok(await _ate(func() -> bool: return m.sala.dentro), "o servidor põe o Beto na sala")
	var r := await _outro(ana, ana_id, 5.0)
	ok(r.gente.size() == 1 and r.gente[0].nome == "Beto", "a Ana vê o Beto")
	ok(await _ate(func() -> bool: return m.sala.gente.has(ana_id)), "o Beto vê a Ana")
	var v: Visitante = m.sala.gente[ana_id]
	ok(v.nome == "Ana" and v.cara == 13 and "Ana" in m.hud._gente_n.text and v._placa.text == "Ana", "com o nome em cima e o personagem que ela escolheu")
	m.jogador.position = Vector3(20, 0.1, 30)
	var chegou := false
	for i in 8:
		r = await _outro(ana, ana_id, 5.0 + i + 1.0, {"fala": 1, "vez": 1})
		await _ate(func() -> bool: return false, 0.9)
		chegou = chegou or v._anima.current_animation in ["walk", "sprint"]
	var passo_dele: Array = r.gente[0].passos
	perto(passo_dele[-4] / 100.0, 20.0, 0.1, "a Ana recebe por onde o Beto anda")
	ok(v.position.x > 9.0 and v.position.x <= 13.1 and chegou, "e o personagem dela caminha até onde ela está (x = %.1f)" % v.position.x)
	ok("Ana:  Oi!" in m.hud._ouvi.text and v._balao.text == "Oi!", "a fala dela aparece")
	_tecla(KEY_C)
	ok(m.hud._falas.visible, "C abre as falas prontas")
	_tecla(KEY_2)
	ok(not m.hud._falas.visible and m.jogador.ferramenta == 1, "o número escolhe a fala")
	await _ate(func() -> bool: return false, 0.5)
	r = await _outro(ana, ana_id, 13.0)
	ok(r.gente[0].fala == 2, "e ela chega à Ana")

	# a dona mexe na fábrica
	var velha: Peca = m.pecas[0]
	var v2: int = (await Rede._pedir("/fazenda", dela.merged({"planta": planta.slice(0, 28) + [7, 0, -2, 1], "vacas": [0, 4]}, true))).dados.v
	await _outro(ana, ana_id, 13.0, {"v": v2})
	ok(await _ate(func() -> bool: return m.pecas.size() == 8) and m.pecas[0] == velha and m.vacas.size() == 1 and m.pecas[7].tipo == "esteira", "o que a dona muda aparece para a visita, sem remontar o resto")
	await _outro(ana, ana_id, 0, {"sair": true})
	ok(await _ate(func() -> bool: return m.sala.gente.is_empty()) and "foi embora" in m.hud._aviso.text, "quem sai some")

	# fim da visita
	_tecla(KEY_ESCAPE)
	ok(m.hud._t_titulo.text == "VISITA" and "Voltar" in m.hud._t_nova.text, "ESC oferece a volta")
	m.hud.continuar()
	await Rede._pedir("/fazenda", {"chave": ana, "aberta": false})
	ok(await _ate(func() -> bool: return m.hud._t_titulo.text == "FIM DA VISITA") and "fechada" in m.hud._t_texto.text, "se a dona fecha a fazenda, a visita acaba com um aviso")
	m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_recarregou = false
	Rede.voltar()
	ok(_recarregou and FileAccess.get_file_as_bytes(Salvo.arquivo) == arquivo, "a partida salva não mudou durante a visita")
	m.free()
	_abrir_jogo()
	ok(not m.visitando and Partida.jogando and Partida.numero == numero and m.pecas.size() == eram, "e continua de onde parou")
	perto(Partida.saldo, 1234, 1, "com o mesmo saldo")
	ok(Rede.mudou.get_connections().all(func(l: Dictionary) -> bool: return l.callable.get_object() is Node), "e a tela da partida que fechou não é mais chamada")

	# a minha fazenda aberta
	tf = m.hud._fazendas
	_tecla(KEY_V)
	tf.trocar(2)
	ok(tf._situacao.text == "ABERTA PARA TODOS" and "mesmo quando você não está jogando" in tf.AVISO and not tf._trava.visible, "MINHA FAZENDA explica o que os outros veem")
	tf._caras[7].pressed.emit()
	_tecla(KEY_V)
	ok(await _ate(func() -> bool: return m.sala.dentro), "a fazenda vai para o servidor")
	var minha := Rede.jogador()
	var d := await Rede.ver_fazenda(minha)
	ok(d.nome == "Beto" and d.planta == m.planta(), "igual à do jogo")
	await _outro(ana, minha, 3.0)
	ok(await _ate(func() -> bool: return m.sala.gente.size() == 1) and m.hud._gente.visible, "o dono vê a visita chegar em até 6 segundos")
	r = await _outro(ana, minha, 3.0)
	ok(r.gente[0].cara == 7, "e a visita vê o personagem que ele escolheu")
	Partida.saldo = 90_000.0
	m.construir("alimentador", Vector2i(20, 20), 0)
	ok(await _ate(func() -> bool: return m.sala._v > d.v and (await Rede.ver_fazenda(minha)).planta == m.planta(), 14.0), "o que o dono constrói chega às visitas em segundos")
	Rede.carregar()
	ok(Rede.cara == 7, "a escolha fica guardada no computador")


# ------------------------------------------------------------------ a produção da fazenda visitada

func _vizinha() -> void:
	print("Produção na fazenda do vizinho")
	await novo_mundo()
	var pid := await _subir_servidor()
	if pid > 0:
		await _vizinha_com_servidor()
	Rede.visita = {}
	Rede.vistas.clear()
	Rede.voltou = false
	Rede.recarregar = func() -> void: get_tree().reload_current_scene()
	if is_instance_valid(m):
		m.free()
	_baixar_servidor(pid)


## Os potes que existem, em qualquer lugar da fazenda.
func _potes_aqui() -> int:
	return m.produtos.size() + m.caminhoes.reduce(func(n: int, c: Caminhao) -> int: return n + c.potes, 0)


func _da(tipo: String) -> Peca:
	return m.pecas.filter(func(p: Peca) -> bool: return p.tipo == tipo)[0]


## Troca de mundo, como o jogo faz ao visitar e ao voltar.
func _ir(quem: String) -> String:
	var e := await Rede.visitar(quem)
	if e == "":
		m.free()
		_abrir_jogo()
	return e


func _casa() -> void:
	Rede.voltar()
	m.free()
	_abrir_jogo()


func _vizinha_com_servidor() -> void:
	Rede.recarregar = func() -> void: _recarregou = true
	var ana := "a".repeat(64)
	var ana_id := ana.sha256_text().left(24)
	var carol := "c".repeat(64)
	var carol_id := carol.sha256_text().left(24)
	for x: Array in [[ana, "Ana"], [carol, "Carol"]]:
		await Rede._pedir("/nome", {"chave": x[0], "nome": x[1]})
	await Rede._pedir("/fazenda", {"chave": carol, "aberta": true, "planta": [0, -1, 10, 0], "vacas": [0, 4], "skills": [], "fat": 0, "missao": 0})
	await Rede.escolher("Beto", false)
	var beto := Rede.chave
	var beto_id := Rede.jogador()
	ok(await _ate(func() -> bool: return m.sala.dentro, 14.0), "a fazenda do Beto está no ar")

	# o Beto produz, e sai para visitar a Carol
	m.criar_produto(Vector3(12.5, 0.3, 20.5))
	for i in 7:
		m.caminhao._empilhar()
	var emb := _da("embaladora")      # solta e com whey: a contagem não muda enquanto as visitas olham
	var lugar := emb.celula
	m.retirar(emb)
	emb.free()
	m.colocar("embaladora", Vector2i(30, 30), 0).estoque = 1.5
	await passos(70)
	var potes := _potes_aqui()
	var leite: float = _da("receptor").estoque
	var whey: float = _da("embaladora").estoque
	var hora := Partida.tempo
	ok(potes >= 8 and leite + whey > 1.0, "o Beto tem produção: %d potes, %d L no receptor" % [potes, leite])
	ok(await _ir(carol_id) == "" and m.visitando, "ele vai visitar a Carol")

	# a Ana visita o Beto, que não está lá
	Rede.chave = ana
	Rede.nome = "Ana"
	Rede.vistas.clear()
	ok(await _ir(beto_id) == "", "a Ana entra na fazenda do Beto")
	perto(_potes_aqui(), potes, 0, "e vê os potes que ele deixou, no chão e no caminhão")
	ok(m.produtos.any(func(p: Produto) -> bool: return Vector2(p.position.x - 12.5, p.position.z - 20.5).length() < 0.6), "cada um no seu lugar")
	perto(_da("receptor").estoque, leite, 12.0, "o leite do receptor")
	perto(_da("embaladora").estoque, whey, 0.2, "o whey da embaladora")
	ok(_da("embaladora").falta != "", "a máquina solta continua solta")
	perto(Partida.tempo, hora, 3.0, "e a hora do dia é a da fazenda dele")

	# ela sai e volta: a produção não some
	await passos(60)
	potes = _potes_aqui()
	leite = _da("receptor").estoque
	ok(await _ir(carol_id) == "" and await _ir(beto_id) == "", "ela passa na Carol e volta ao Beto")
	perto(_potes_aqui(), potes, 0, "a produção continua lá")
	perto(_da("receptor").estoque, leite, 12.0, "com o mesmo leite")

	# o Beto em casa: a partida dele é a que ele deixou, e a visita acompanha o que ele faz
	Rede.chave = beto
	Rede.nome = "Beto"
	_casa()
	ok(not m.visitando and _potes_aqui() >= 8, "em casa, o Beto acha a produção dele como deixou")
	emb = _da("embaladora")      # ele liga a embaladora de volta
	m.retirar(emb)
	emb.free()
	m.colocar("embaladora", lugar, 0)
	ok(await _ate(func() -> bool: return m.sala.dentro, 14.0), "e volta para o ar")
	await _outro(ana, beto_id, 3.0)
	ok(await _ate(func() -> bool: return m.sala.gente.has(ana_id), 9.0), "a Ana chega")
	var antes: int = m.sala._v
	m.caminhao._empilhar()
	ok(await _ate(func() -> bool:
		await _outro(ana, beto_id, 3.0)
		return m.sala._v > antes, 14.0), "sem construir nada, a produção dele segue indo para a visita")
	var d := await Rede.ver_fazenda(beto_id)
	ok(d.has("vivo") and absi(int(d.vivo.caminhoes[0]) - m.caminhao.potes) <= 3, "com o caminhão como está agora")

	# a visita que já está lá recebe a novidade sem ver tudo piscar
	Rede.chave = ana
	Rede.nome = "Ana"
	Rede.visita = d
	m.free()
	_abrir_jogo()
	await passos(1)
	var pote: Produto = m.produtos[0]
	var vaca: Vaca = m.vacas[0]
	var leite_dela := vaca.leite
	m.aplicar_fazenda(d)
	ok(m.produtos.has(pote) and is_instance_valid(vaca) and m.vacas[0] == vaca, "os potes e as vacas que já estavam ficam os mesmos")
	perto(vaca.leite, leite_dela, 6.0, "e a vaca não perde o leite")
	var mais: Dictionary = d.duplicate(true)
	mais.fat = 6_000
	mais.vivo.potes.append_array([1450, 21, 2050, 0, 0])
	m.aplicar_fazenda(mais)
	await get_tree().process_frame
	await get_tree().process_frame
	ok(m.produtos.size() == d.vivo.potes.size() / 5 + 1, "um pote novo aparece")
	ok(Dados.dinheiro(6_000) in _textos(m.hud._gente), "e o faturamento no painel acompanha")
	m.aplicar_fazenda(d)
	ok(m.produtos.size() == d.vivo.potes.size() / 5, "e o que ele levou some")

	# o dono constrói onde a visita está
	m.jogador.position = Vector3(20.5, 0.1, 20.5)
	mais = d.duplicate(true)
	mais.planta.append_array([Dados.PLANTA.find("maquina"), 20, 20, 0])
	m.aplicar_fazenda(mais)
	ok(not m.chao.has(Vector2i(floori(m.jogador.position.x), floori(m.jogador.position.z))), "a visita não fica presa dentro da máquina nova")

	# o dono saiu há 5 minutos: a fazenda dele não parou, e a visita a encontra como ela está agora
	var parada: Dictionary = await Rede.ver_fazenda(beto_id)
	Rede.vistas.clear()
	Rede.visita = parada.duplicate(true)
	m.free()
	_abrir_jogo()
	var na_hora := _potes_aqui()
	var era := Partida.tempo
	perto(Partida.hora(), fmod(Rede.agora() / 60.0, 24.0), 0.05, "na fazenda do vizinho, a hora do dia é a mesma de todo mundo")
	Rede.visita = parada.duplicate(true)
	Rede.visita.vivo_em -= 300.0
	m.free()
	_abrir_jogo()
	ok(_potes_aqui() >= na_hora + 6, "dono fora há 5 minutos: a fábrica dele fez os potes desses 5 minutos (%d, eram %d)" % [_potes_aqui(), na_hora])
	perto(Partida.tempo - era, 300.0, 8.0, "e o tempo da fazenda dele andou junto")
	ok(not Partida.pondo_em_dia and Partida.faturamento == float(parada.fat), "sem mexer no dinheiro de ninguém")
	var cocho := _da("cercado").racao
	Rede.visita = parada.duplicate(true)
	Rede.visita.vivo_em -= 3000.0
	m.free()
	_abrir_jogo()
	ok(cocho > 0.0 and _da("cercado").racao <= 0.0 and m.vacas.all(func(v: Vaca) -> bool: return not v.produzindo()), "dono fora há 50 minutos, sem alimentador: a ração dele acabou, e a visita vê as vacas paradas")
	await passos(1)
	Rede.lembrar_visita()
	ok(absf(Rede.vistas[beto_id].quando - Rede.agora()) < 2.0, "o que a visita viu fica guardado com a hora em que ela saiu")

	# servidor de antes desta versão: não manda a produção
	var velho := d.duplicate(true)
	velho.erase("vivo")
	Rede.vistas.clear()
	Rede.visita = velho
	m.free()
	_abrir_jogo()
	ok(_da("receptor").estoque > 0.0, "sem a produção na resposta, a fábrica já começa com leite")
	await passos(60)
	potes = _potes_aqui()
	Rede.lembrar_visita()
	Rede.visita = Rede.com_o_que_vi(velho)
	m.free()
	_abrir_jogo()
	ok(potes > 0 and _potes_aqui() == potes, "e quem volta acha o que tinha visto (%d potes)" % potes)

	# fazenda guardada por um jogo de antes da 0.25, sem a produção, e o dono nunca mais voltou
	Rede.vistas.clear()
	Rede.visita = velho.duplicate(true)
	Rede.visita.vivo_em = Rede.agora() - 300.0
	m.free()
	_abrir_jogo()
	ok(_potes_aqui() >= 6 and absf(Partida.tempo - 300.0) < 8.0, "sem a produção guardada e com o dono fora há 5 minutos: a fazenda fez os potes desses 5 minutos (%d), em vez de recomeçar do zero" % _potes_aqui())
	ok("saiu há 5 min" in m.chegada and "seguiu trabalhando sozinha" in m.chegada and m.chegada in m.hud._aviso.text + " ".join(m.hud._avisos), "e quem chega é avisado: " + m.chegada)
	var contas := []
	for vez in 2:
		Rede.vistas.clear()
		Rede.visita = velho.duplicate(true)
		Rede.visita.vivo_em = Rede.agora() - 61000.0 - vez * 40.0
		m.free()
		_abrir_jogo()
		contas.append(_potes_aqui())
	ok(contas[0] >= 30 and contas[0] == contas[1] and _da("cercado").racao <= 0.0 and m.vacas.all(func(v: Vaca) -> bool: return not v.produzindo()), "dono fora há 17 horas: a ração acabou, e toda visita acha a mesma fazenda parada, com os mesmos %d potes" % contas[0])
	ok("saiu há 16 h 5" in m.chegada and "até parar: as vacas estão sem ração" in m.chegada, "e o aviso diz por que ela parou: " + m.chegada)
	Rede.visita = d.duplicate(true)
	m.free()
	_abrir_jogo()
	ok(m.chegada == "", "com o dono por perto, não há aviso de ausência")
	Rede.visita = {}
	ok(not Rede._envia(), "saindo da visita, a fazenda do vizinho que ainda está na memória não vai para o servidor como se fosse minha")
	Rede.visita = d.duplicate(true)


# ------------------------------------------------------------------ a fazenda que não para

## Espera a fazenda alcançar o relógio.
func _em_dia() -> void:
	await passos(0.1)
	while m.ausente.ativo:
		await get_tree().process_frame
	await passos(0.1)


## Fecha o jogo, deixa o tempo passar e abre de novo.
func _fechar_por(seg: float) -> void:
	m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	m.free()
	_pulo += seg
	_abrir_jogo()


func _ausente() -> void:
	print("A fazenda não para")
	Rede.relogio = _relogio
	await novo_mundo(true)
	perto(Partida.hora(), fmod(_relogio() / 60.0, 24.0), 0.01, "a hora do dia sai do relógio, e não da partida")
	var hora := Partida.hora()
	var ate_aqui := Partida.tempo
	Partida.tempo = 5000.0
	perto(Partida.hora(), hora, 0.01, "duas fazendas de idades diferentes veem o mesmo sol")
	Partida.tempo = Dados.DIA_S * 2.0
	ok(Partida.dia() == 3, "o dia conta desde o começo da fazenda (dia %d)" % Partida.dia())
	Partida.tempo = ate_aqui
	ok(Partida.dia() == 1, "e a fazenda nova está no dia 1")

	# a mesma fábrica, 5 minutos: com o jogo aberto e com ele fechado
	var fez := []
	for fechado in [false, true]:
		await _fabrica()
		m.caminhao.recarregar(70)
		await passos(2)
		if fechado:
			_fechar_por(300.0)
			perto(Partida.tempo, 2.0, 0.3, "na tela de início a partida ainda é a do arquivo")
			m.hud.continuar()
			await _em_dia()
		else:
			await passos(300)
		fez.append([Partida.potes_vendidos + _potes_aqui(), Partida.saldo, Partida.tempo])
	ok(fez[0][0] >= 110, "em 5 minutos jogando, a fábrica faz uns 50 potes (%d com os 70 do caminhão)" % fez[0][0])
	perto(fez[1][0], fez[0][0], 4, "com o jogo fechado pelos mesmos 5 minutos, ela faz o mesmo")
	perto(fez[1][1], fez[0][1], 250, "e o dinheiro é o mesmo: venda, frete, ordenha e ração")
	perto(fez[1][2], fez[0][2], 1.0, "o tempo da fazenda também")
	ok("Você ficou 5 min fora" in m.hud._aviso.text and "vendeu 100 potes" in m.hud._aviso.text, "ao voltar, a tela conta o que aconteceu: " + m.hud._aviso.text)
	perto(Partida.cronometro(), Partida.tempo, 1.5, "e o cronômetro da corrida segue junto")
	perto(Partida.ausente, 300.0, 1.0, "o servidor vai saber que esse tempo foi sem o jogador")

	# uma hora fora, sem alimentador: a ração dura 20 minutos
	await _fabrica()
	await passos(2)
	var antes := Partida.tempo
	_fechar_por(3600.0)
	m.ausente.fatia_ms = 0      # um passo por quadro, para dar tempo de olhar
	m.hud.continuar()
	await passos(0.1)
	ok(m.ausente.ativo and m.hud._em_dia.visible and get_tree().paused, "muito tempo fora: as contas são feitas aos poucos, com o aviso na tela")
	ok(m.salvar(), "fechar o jogo no meio das contas salva o que já foi feito")
	m.ausente.fatia_ms = 10
	await _em_dia()
	ok(not m.ausente.ativo and not m.hud._em_dia.visible and not get_tree().paused, "e depois o jogo volta")
	perto(Partida.tempo - antes, 3600.0, 3.0, "a fazenda andou a hora inteira")
	ok(m.pecas.all(func(p: Peca) -> bool: return p.tipo != "cercado" or p.racao <= 0.0), "a ração acabou no meio, como acabaria com o jogo aberto")
	ok(Partida.potes_vendidos >= 100 and Partida.potes_vendidos <= 300, "então ela vendeu só o que deu até ali (%d potes)" % Partida.potes_vendidos)
	ok("1 h 00 min" in m.hud._aviso.text and "a ração acabou" in m.hud._aviso.text, "e o resumo avisa: " + m.hud._aviso.text)
	var vendidos := Partida.potes_vendidos
	await passos(30)
	ok(Partida.potes_vendidos == vendidos and Partida.potes_por_minuto() == 0, "de volta, a fábrica segue parada até alguém pôr ração")

	# um dia inteiro fora, com alimentador: passa de $ 1 milhão e nada para no caminho
	await _fabrica()
	for x in [-3, 3]:
		m.colocar("alimentador", Vector2i(x, 13), 0)
	ok(m.pecas.all(func(p: Peca) -> bool: return p.tipo != "cercado" or m.tem_alimentador(p)), "as 4 plataformas têm alimentador")
	await passos(2)
	_fechar_por(86400.0)
	m.hud.continuar()
	await _em_dia()
	ok(Partida.faturamento >= 1e6 and "quebr" not in m.hud._aviso.text and "parada" not in m.hud._aviso.text, "com o jogo fechado, ela passa de $ 1 milhão sem parar (%d potes): %s" % [Partida.potes_vendidos, m.hud._aviso.text])
	await passos(40)
	ok(Partida.potes_por_minuto() > 0, "e segue produzindo")

	# o caminhão sai no meio: os potes esperam na ponta da esteira, e nenhum se perde
	await _fabrica()
	m.caminhao.recarregar(96)
	await passos(2)
	var havia := Partida.potes_vendidos + _potes_aqui()
	_fechar_por(52.0)
	m.hud.continuar()
	await _em_dia()
	var agora := Partida.potes_vendidos + _potes_aqui()
	ok(Partida.potes_vendidos == 100 and m.caminhao.fora, "o caminhão encheu e saiu enquanto o jogo estava fechado")
	ok(agora - havia >= 6 and m.produtos.any(func(p: Produto) -> bool: return p.position.y > 0.65 and p.position.z < -5.0), "os potes feitos depois esperam na ponta da esteira (%d novos)" % (agora - havia))
	await passos(45)
	ok(m.caminhao.potes >= 3 and not m.caminhao.fora and m.no_chao == 0, "e sobem quando ele volta (%d no caminhão, %d no chão)" % [m.caminhao.potes, m.no_chao])

	# curvas: 1 pote em cada 20 passagens escorrega, também com o jogo fechado
	for firme in [false, true]:
		await _fabrica()
		for z in range(-5, -8, -1):
			m.retirar(m.chao[Vector2i(0, z)])
		for c: Array in [[0, -5, 1], [1, -5, 1], [2, -5, 0], [2, -6, 0], [2, -7, 0]]:
			m.colocar("esteira", Vector2i(c[0], c[1]), c[2])
		for x in [-3, 3]:
			m.colocar("alimentador", Vector2i(x, 13), 0)
		ok(m.docas.size() == 1, "a esteira com duas curvas entrega no caminhão")
		if firme:
			_aprender(["coleta", "firme"])
		await passos(2)
		_fechar_por(600.0)
		m.hud.continuar()
		await _em_dia()
		var no_chao: int = m.produtos.filter(func(p: Produto) -> bool: return p.position.y < 0.65).size()
		if firme:
			ok(no_chao == 0 and Partida.potes_vendidos + m.caminhao.potes >= 95, "com a skill Esteira firme, nenhum cai")
		else:
			ok(no_chao >= 8 and no_chao <= 11 and m.produtos.all(func(p: Produto) -> bool: return p.position.y > 0.65 or p.caindo), "em 100 potes e 2 curvas, 10 escorregam para o chão (%d)" % no_chao)
			ok(Partida.potes_vendidos + m.caminhao.potes >= 85, "e os outros chegam ao caminhão (%d)" % (Partida.potes_vendidos + m.caminhao.potes))

	# sem esteira, os potes se empilham na saída até não caber mais
	await novo_mundo()
	m.prender_vaca(m.vacas[0], m.pecas[0])
	await passos(2)
	_fechar_por(900.0)
	m.hud.continuar()
	await _em_dia()
	ok(m.produtos.size() >= 25 and m.caminhao.potes == 0 and Partida.potes_vendidos == 0, "fábrica do começo, sem esteira: os potes ficam empilhados na saída (%d)" % m.produtos.size())
	ok("A fazenda fez %d potes. Eles estão na saída da embaladora" % m.produtos.size() in m.hud._aviso.text, "e o resumo diz onde eles estão: " + m.hud._aviso.text)
	m.soltar_vaca(m.vacas[0])
	m.vacas[0].position = m.ENTRADA
	await passos(40)
	_fechar_por(300.0)
	m.hud.continuar()
	await _em_dia()
	ok("A fazenda ficou parada: não há vaca dando leite" in m.hud._aviso.text, "fábrica parada: o resumo diz por quê (%s)" % m.hud._aviso.text)

	# voltar de uma visita é como abrir o jogo: a fábrica andou o tempo da visita
	await _fabrica()
	await passos(2)
	havia = Partida.potes_vendidos + _potes_aqui()
	m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	m.free()
	_pulo += 180.0
	Rede.voltou = true
	_abrir_jogo()
	await _em_dia()
	ok(Partida.jogando and Partida.potes_vendidos + _potes_aqui() - havia >= 25, "na volta de 3 minutos de visita, a fábrica fez os potes desses 3 minutos (%d)" % (Partida.potes_vendidos + _potes_aqui() - havia))
	ok("Você ficou 3 min fora" in m.hud._aviso.text, "e o aviso da volta conta isso: " + m.hud._aviso.text)

	# o computador dormiu com o jogo aberto, ou o jogo travou por um instante
	antes = Partida.tempo
	_pulo += 40.0
	await _em_dia()
	perto(Partida.tempo - antes, 40.2, 0.5, "o relógio pulou com o jogo aberto: a fazenda alcança")
	_pulo -= 3000.0
	await passos(1)
	antes = Partida.tempo
	_pulo += 30.0
	await _em_dia()
	perto(Partida.tempo - antes, 30.2, 0.5, "relógio do computador acertado para trás não trava a fazenda")

	# partida salva antes desta versão: não tem a hora em que parou
	var velha := Salvo.fotografar(m)
	velha.partida.erase("em")
	velha.partida.erase("ausente")
	Salvo.guardar(velha, true)
	antes = Partida.tempo
	m.free()
	_pulo += 500.0
	_abrir_jogo()
	m.hud.continuar()
	await _em_dia()
	perto(Partida.tempo - antes, 0.2, 0.3, "partida de antes desta versão, com o relógio dos testes: segue de onde parou")

	# na corrida do ranking, só com o servidor que sabe conferir. Até lá, o tempo fica guardado
	Rede.servidor = "http://127.0.0.1:9"
	Rede._espera_versao = 1e9
	Rede.sabe_ausente = false
	antes = Partida.tempo
	_fechar_por(400.0)
	m.hud.continuar()
	await _em_dia()
	perto(Partida.tempo - antes, 0.2, 0.3, "servidor antigo: a fazenda espera, para a partida não sair do ranking")
	await passos(9)
	ok("O tempo que você ficou fora está guardado" in m.hud._aviso.text + " ".join(m.hud._avisos), "e a tela explica que o tempo está guardado")
	antes += 9.0
	Rede.sabe_ausente = true
	await _em_dia()
	perto(Partida.tempo - antes, 400.5, 1.5, "quando o servidor passa a aceitar, ela anda tudo o que ficou guardado")
	Rede.sabe_ausente = false
	Partida.fora = "internet"
	antes = Partida.tempo
	_pulo += 100.0
	await _em_dia()
	perto(Partida.tempo - antes, 100.2, 0.5, "fora do ranking, não há o que esperar")
	Rede.servidor = ""
	Rede.relogio = Time.get_unix_time_from_system


# ------------------------------------------------------------------ a porta da fazenda

func _porta() -> void:
	print("Campainha e senha")
	await novo_mundo()
	var pid := await _subir_servidor()
	if pid > 0:
		await _porta_com_servidor()
	Rede.visita = {}
	Rede.voltou = false
	Rede.recarregar = func() -> void: get_tree().reload_current_scene()
	if is_instance_valid(m):
		m.free()
	_baixar_servidor(pid)


func _porta_com_servidor() -> void:
	Rede.recarregar = func() -> void: _recarregou = true
	var ana := "a".repeat(64)
	var ana_id := ana.sha256_text().left(24)
	await Rede._pedir("/nome", {"chave": ana, "nome": "Ana"})
	await Rede.escolher("Beto", false)
	var minha := Rede.jogador()
	var tf: TelaFazendas = m.hud._fazendas
	ok(await _ate(func() -> bool: return m.sala.dentro, 14.0), "a fazenda do Beto está no ar")

	# o Beto é o dono: campainha
	_tecla(KEY_V)
	tf.trocar(2)
	await tf.escolher_porta(1)
	ok(Rede.porta == 1 and tf._situacao.text == "COM CAMPAINHA" and "toca e espera" in tf._porta_t.text, "um clique põe a campainha")
	_tecla(KEY_V)
	var bate := func(senha := "") -> Dictionary: return await Rede._pedir("/entrar", {"chave": ana, "dono": minha}.merged({"senha": senha} if senha != "" else {}))
	ok((await bate.call()).dados.get("toca", false), "a Ana toca")
	ok(await _ate(func() -> bool: return not m.sala.tocando.is_empty(), 9.0), "o Beto ouve em até 6 segundos")
	await get_tree().process_frame
	await get_tree().process_frame
	ok(m.hud._porta.visible and "Ana tocou" in m.hud._porta_t.text, "e vê quem é")
	await bate.call()
	_tecla(KEY_X)
	ok(await _ate(func() -> bool: return "não abriu" in str((await bate.call()).dados.get("erro", ""))) and m.sala.tocando.is_empty(), "X não abre")
	await Rede._pedir("/nome", {"chave": "c".repeat(64), "nome": "Caio"})
	await Rede._pedir("/entrar", {"chave": "c".repeat(64), "dono": minha})
	ok(await _ate(func() -> bool: return not m.sala.tocando.is_empty(), 9.0), "outro toca")
	_tecla(KEY_Z)
	ok(await _ate(func() -> bool: return (await Rede._pedir("/entrar", {"chave": "c".repeat(64), "dono": minha})).dados.has("planta")), "Z abre")

	# senha
	_tecla(KEY_V)
	tf.trocar(2)
	await tf.escolher_porta(2)
	ok(tf._trava.visible and Rede.porta == 1, "a senha só vale depois de guardada")
	tf._trava_campo.text = "ab"
	await tf._guardar_porta(2)
	ok(Rede.porta == 1 and "5 a 20" in tf._erro.text, "senha curta é recusada")
	tf._trava_campo.text = "leite"
	await tf._guardar_porta(2)
	ok(Rede.porta == 2 and Rede.senha_foi and tf._situacao.text == "COM SENHA", "com 5 letras, vale")
	ok((await bate.call("errada")).dados.get("erro", "") == "Senha errada" and (await bate.call("leite")).dados.has("planta"), "a Ana só entra com a senha certa")
	Rede.porta = 0
	Rede.carregar()
	ok(Rede.porta == 2 and Rede.senha_porta == "leite", "a escolha fica guardada no computador")

	# o Beto visita
	var dela := {"chave": ana, "aberta": true, "planta": [0, -1, 10, 0], "vacas": [0, 4], "skills": [], "fat": 10, "missao": 1, "porta": 2, "senha": "queijo"}
	await Rede._pedir("/fazenda", dela)
	tf.trocar(0)
	ok(await _ate(func() -> bool: return tf._dados.size() == 2) and "SENHA" in _textos(tf._lista), "a lista mostra quem tem senha")
	var f: Dictionary = tf._dados.filter(func(x: Dictionary) -> bool: return x.nome == "Ana")[0]
	await tf.entrar(f)
	ok(tf._pede.visible and "Ana" in tf._pede_t.text and not _recarregou, "Entrar pede a senha")
	await tf.entrar(f, "doce")
	ok(not _recarregou and tf._pede_erro.visible and tf._pede_erro.text == "Senha errada" and tf._pede.visible, "errada, o aviso sai junto do campo e dá para tentar de novo")
	await tf.entrar(f, "queijo")
	ok(_recarregou and Rede.visita.nome == "Ana", "certa, a visita começa")
	_recarregou = false
	Rede.visita = {}
	var davi := "d".repeat(64)      # outro dono: na da Ana, o Beto já foi aceito
	var davi_id := davi.sha256_text().left(24)
	await Rede._pedir("/nome", {"chave": davi, "nome": "Davi"})
	await Rede._pedir("/fazenda", dela.merged({"chave": davi, "porta": 1}, true))
	await _outro(davi, davi_id, 3.0)
	f = (await Rede.fazendas("Davi")).lista[0]
	tf._dados = [f]
	tf.entrar(f)
	ok(await _ate(func() -> bool: return Rede.batendo == davi_id and not (await _outro(davi, davi_id, 3.0, {"porta": 1})).get("toca", []).is_empty()), "o Beto toca na porta do Davi")
	ok("Tocando a campainha de Davi" in tf._estado.text and "CAMPAINHA" in _textos(tf._lista) and not _recarregou, "e a tela mostra que ele está esperando")
	await Rede._pedir("/atender", {"chave": davi, "jogador": minha, "deixa": true})
	ok(await _ate(func() -> bool: return _recarregou, 8.0) and Rede.visita.nome == "Davi" and Rede.batendo == "", "ele abre e o Beto entra")


# ------------------------------------------------------------------ atualização obrigatória

func _atualizar() -> void:
	print("Atualização obrigatória")
	var minha := Rede.versao()
	await novo_mundo()
	var pid := await _subir_servidor()
	if pid > 0:
		await _atualizar_com_servidor(minha)
	ProjectSettings.set_setting("application/config/version", minha)
	Rede.minima = ""
	Rede.site = ""
	get_tree().paused = false
	if is_instance_valid(m):
		m.free()
	_baixar_servidor(pid)


func _atualizar_com_servidor(minha: String) -> void:
	var t: TelaAtualizar = m.hud._atualize
	Rede._espera_versao = 0.0
	ok(await _ate(func() -> bool: return Rede.minima == minha) and not t.visible and Rede.site == "https://site.exemplo", "na versão certa, nada muda")
	ok((await Rede._pedir("/fazendas")).codigo == 200, "e o servidor responde")

	ProjectSettings.set_setting("application/config/version", "0.0.9")
	Rede.minima = ""
	m.hud.continuar()
	Partida.tempo = maxf(Partida.tempo, 60.0)
	_na_loja()
	Salvo.apagar()
	ok((await Rede._pedir("/fazendas")).codigo == 426, "com o jogo antigo, o servidor recusa")
	ok(t.visible and get_tree().paused and not Partida.jogando, "o jogo para na hora, mesmo com uma janela aberta")
	Salvo.esperar()
	ok(Salvo.existe() and "está salva" in t._texto.text and minha in t._texto.text and "0.0.9" in t._texto.text, "a partida é salva, e a tela diz as duas versões")
	Rede._exigir("77.0.0")
	ok(t.visible and "77.0.0" in t._texto.text and not minha in t._texto.text, "se sai outra versão com a tela aberta, o número acompanha")
	Rede._exigir(minha)
	_tecla(KEY_ESCAPE)
	_tecla(KEY_B)
	_tecla(KEY_V)
	await get_tree().process_frame
	ok(t.visible and not Partida.jogando and get_tree().paused, "nenhuma tecla escapa da tela")
	ok(t._atualizar.text == "Atualizar agora" and not t._pede.visible, "o botão é de atualizar, mesmo sem o lançador")
	await _atualizar_sozinho(t)
	ok((await Rede._pedir("/fazendas")).codigo == 0, "o jogo antigo não insiste com o servidor")
	Rede.minima = ""
	Rede.carregar()
	ok(Rede.velha(), "a exigência fica guardada: abrir sem internet não adianta")
	await novo_mundo()
	await get_tree().process_frame
	ok(m.hud._atualize.visible, "e ao abrir de novo, a tela já aparece")
	ProjectSettings.set_setting("application/config/version", "99.0.0")
	ok(not Rede.velha(), "uma versão mais nova que a do site joga normalmente")
	Rede._ver_versao()
	Rede.gravar()
	ok(not m.hud._atualize.visible and m.hud._tela.visible, "e a tela sai se o servidor deixar de exigir")


## O jogo troca os próprios arquivos. Aqui, dois arquivos de mentira no lugar dele.
func _atualizar_sozinho(t: TelaAtualizar) -> void:
	var a := t._dentro
	ok(await a.atualizar() != "" and not a.pode, "no editor, o jogo não troca nada")
	var livre := TCPServer.new()
	livre.listen(0, "127.0.0.1")
	var porta := livre.get_local_port()
	livre.stop()
	var pid := OS.create_process(OS.get_environment("PYTHON") if OS.has_environment("PYTHON") else "python3", [ProjectSettings.globalize_path("res://testes/site_falso.py"), str(porta), Rede.minima])
	a.pode = true
	a.site = "http://127.0.0.1:%d" % porta
	a.ficha = ProjectSettings.globalize_path("user://teste_ficha.json")
	a.exe = ProjectSettings.globalize_path("user://teste_troca/Jogo.x86_64")
	Rede.compra = ""
	DirAccess.make_dir_recursive_absolute(a.exe.get_base_dir())
	var por := func(c: String, texto: String) -> void: FileAccess.open(c, FileAccess.WRITE).store_string(texto)
	var tem := func(c: String) -> String: return FileAccess.get_file_as_bytes(c).slice(0, 10).get_string_from_utf8()
	var arquivos := func() -> int: return DirAccess.get_files_at(a.exe.get_base_dir()).size()
	por.call(a.exe, "motor velho")
	por.call(a.pck(), "jogo velho")
	ok(await _ate(func() -> bool: return (await a._pedir(a.site + "/versao.json")).codigo == 200), "site de mentira de pé")

	await t._ir()
	ok(t._pede.visible and "Cole o seu cupom" in t._erro.text and not t._atualizar.disabled, "sem cupom, a tela pede o cupom")
	t._campo.text = "ABCD"
	await t._usou_cupom()
	ok("16 letras" in t._erro.text and Rede.compra == "", "cupom curto nem sai daqui")
	ok(a.usar_cupom("zzzz-2345-efgh-6789") and await a.atualizar() == Atualizador.SEM_CUPOM and "não vale" in a.recusa and Rede.compra == "", "cupom errado é esquecido")
	ok(tem.call(a.exe) == "motor velh" and tem.call(a.pck()) == "jogo velho" and arquivos.call() == 2, "e nada foi trocado")

	por.call(a.ficha, JSON.stringify({"chave": "ABCD2345EFGH6789"}))
	a.recusa = ""
	await a._pedir(a.site + "/torto")
	ok("estragado" in await a.atualizar() and tem.call(a.pck()) == "jogo velho" and arquivos.call() == 2, "arquivo estragado não entra, e não sobra lixo")
	await a._pedir(a.site + "/certo")
	ok(a._trocar([a.pck(), a.exe]) != "" and tem.call(a.exe) == "motor velh" and tem.call(a.pck()) == "jogo velho", "se a troca falha, volta tudo ao que era")
	var partes := []
	a.andou.connect(func(_t: String, p: float) -> void: partes.append(p))
	ok(await a.atualizar() == "" and tem.call(a.exe) == "motor novo" and tem.call(a.pck()) == "jogo novoj" and arquivos.call() == 2, "com o cupom que o lançador guardou, troca os dois arquivos")
	ok(partes[-1] == 1.0 and partes.min() >= 0.0 and partes.max() <= 1.0, "a barra anda até o fim")
	ok(OS.get_name() != "Linux" or FileAccess.get_unix_permissions(a.exe) & 0x40, "o programa novo pode ser executado")
	var site_antes := Rede.site
	Rede.site = a.site
	await Rede._avisar_site("/api/sair", {"acesso": "9".repeat(64)})
	Rede.site = site_antes
	ok((await a._pedir(a.site + "/pedidos")).dados.saiu == ["9".repeat(64)], "ao sair da conta, o jogo avisa o site")
	por.call(a.pck(), "jogo velho")
	DirAccess.remove_absolute(a.ficha)
	ok(a.usar_cupom("abcd-2345-efgh-6789") and await a.atualizar() == "", "o cupom digitado também serve")
	ok((await a._pedir(a.site + "/pedidos")).dados.pedidos.slice(-1) == ["jogo.pck"] and (await a._pedir(a.site + "/pedidos")).dados.pedidos.count("motor.gz") == 1, "o que não mudou não é baixado de novo")
	Rede.compra = ""
	Rede.carregar()
	ok(Rede.compra == "ABCD2345EFGH6789", "e ele fica guardado para a próxima")
	OS.kill(pid)
	OS.delay_msec(200)
	ok("internet" in await a.atualizar(), "site fora do ar: avisa e deixa tentar de novo")
	Rede.compra = ""
	Rede.gravar()
	for c: String in DirAccess.get_files_at(a.exe.get_base_dir()):
		DirAccess.remove_absolute(a.exe.get_base_dir().path_join(c))
	DirAccess.remove_absolute(a.exe.get_base_dir())
	await get_tree().process_frame


# ------------------------------------------------------------------ ver o próprio personagem

func _longe() -> void:
	print("Minimizado ou atrás de outra janela")
	await novo_mundo()
	var j: Jogador = m.jogador
	await passos(20)
	var potes: int = m.produtos.size() + m.caminhao.potes
	var tempo := Partida.tempo
	m.hud.afastar()
	ok(Hud.longe and Partida.jogando and not get_tree().paused and not m.hud._tela.visible, "ao minimizar, o jogo não pausa")
	ok(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not j.livre() and Engine.max_fps == 30, "o mouse fica solto, e o jogo desenha menos")
	await passos(40)
	perto(Partida.tempo - tempo, 40.0, 0.1, "o tempo da fábrica anda igual")
	ok(m.produtos.size() + m.caminhao.potes > potes, "e saem potes novos (de %d para %d)" % [potes, m.produtos.size() + m.caminhao.potes])
	var visto: int = m.sala._visto
	await get_tree().process_frame
	await get_tree().process_frame
	ok(m.sala._visto == visto, "longe por 10 minutos, a fazenda fecha para visitas, como no menu")
	Partida.faturamento = Dados.PATENTES[1].meta - 130.0
	Partida.vender(1)
	ok(Partida.patente() == 1 and Partida.tempo_final > 0.0 and Partida.jogando and not get_tree().paused, "a patente ganha longe não para a fábrica")
	m.hud.chegar()
	ok(not Hud.longe and Engine.max_fps == 0 and m.hud._tela.visible and "PRATA" in m.hud._t_titulo.text, "e a tela dela está lá quando o jogador volta")
	m.hud.continuar()
	ok(Partida.jogando, "depois dela, o jogo segue")
	m.hud.afastar()
	m.hud.chegar()
	ok(Partida.jogando and not m.hud._tela.visible, "sem prêmio, voltar não mostra nada")
	_na_loja()
	m.hud.afastar()
	m.hud.chegar()
	ok(m.hud._loja.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "com a loja aberta, ela continua aberta e o mouse, solto")
	m.hud.abrir_loja(false)
	m.hud.abrir_menu()
	m.hud.afastar()
	m.hud.chegar()
	ok(m.hud._tela.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "com o menu aberto, ele continua aberto ao voltar")
	m.hud.continuar()


## O jogo é online: nada do que se abre no meio da partida para a fábrica.
func _menu() -> void:
	print("Menu sem pausa")
	await novo_mundo()
	await passos(20)
	var telas := {
		"o menu": func() -> void: m.hud.abrir_menu(),
		"a confirmação de nova partida": func() -> void: m.hud._confirmar_nova(),
		"a tela de patente": func() -> void: m.hud._promover(1),
		"o passeio até o prêmio": func() -> void: m.hud._passear(),
	}
	for nome: String in telas:
		telas[nome].call()
		var tempo := Partida.tempo
		var potes: int = m.produtos.size() + m.caminhao.potes
		var onde: Vector3 = m.jogador.position
		await passos(3)
		var solto: bool = m.jogador.livre() or m.hud.presente() or get_tree().paused      # o passeio dura 7 s
		await passos(27)
		ok(not get_tree().paused and absf(Partida.tempo - tempo - 30.0) < 0.1 and m.produtos.size() + m.caminhao.potes > potes, "%s não para a fábrica (de %d para %d potes)" % [nome, potes, m.produtos.size() + m.caminhao.potes])
		ok(not solto and m.jogador.position.distance_to(onde) < 0.1, "e o personagem fica parado")
	m.hud.abrir_menu()
	var visto: int = m.sala._visto
	await get_tree().process_frame
	await get_tree().process_frame
	ok(m.sala._visto == visto, "10 minutos no menu, a fazenda fecha para visitas, como antes")
	ok(get_viewport().disable_3d, "atrás do menu, a fazenda não é desenhada")
	_tecla(KEY_B)
	_tecla(KEY_K)
	await get_tree().process_frame
	ok(m.hud._tela.visible and not m.hud._janela_aberta(), "com o menu aberto, as teclas da loja e das skills não fazem nada")
	Partida.vender(1)
	_tecla(KEY_ESCAPE)
	await get_tree().process_frame
	await get_tree().process_frame
	ok(not get_viewport().disable_3d and not m.hud._tela.visible and m.hud.presente() and Partida.jogando, "Esc de novo volta para a fazenda")


func _vista() -> void:
	print("Terceira pessoa")
	await novo_mundo()
	var j: Jogador = m.jogador
	Rede.cara = 4
	j.position = Vector3(20, 0.1, 40)
	j.camera.rotation.x = -0.1
	await passos(0.3)
	ok(j.vista == 0 and j.camera.current and not j.corpo.visible and j._modelos[1].visible, "começa em primeira pessoa")
	j.trocar_vista()
	await passos(0.1)
	var olho := j.camera.global_position
	var frente := -j.camera.global_basis.z
	ok(j._fora.current and j.corpo.visible and j.corpo.cara == 4 and not j._modelos[1].visible, "F5 mostra o personagem escolhido")
	ok((j._fora.global_position - olho).dot(frente) < -3.0 and (-j._fora.global_basis.z).dot(frente) > 0.95, "de costas")
	var mira := j.mirar()
	j.velocity = Vector3(5, 0, 0)
	j.corpo._mexer(5.0, 0.0)
	ok(j.corpo._anima.current_animation == "sprint", "ele corre quando o jogador corre")
	j.trocar_vista()
	await passos(0.1)
	ok((j._fora.global_position - j.camera.global_position).dot(frente) > 3.0, "de novo, de frente")
	ok(j.mirar() == mira, "a mira continua saindo dos olhos")
	j.trocar_vista()
	ok(j.camera.current and not j.corpo.visible and j._modelos[1].visible, "e de novo, volta à primeira pessoa")
	j.trocar_vista()
	j.camera.rotation.x = 1.4
	await passos(0.1)
	ok(j._fora.global_position.y >= 0.2, "a câmera não entra no chão")
	j.camera.rotation.x = 0.0
	j.position = Vector3(20, 0.1, 49.2)
	j.rotation.y = 0.0
	await passos(0.2)
	ok(j._fora.global_position.distance_to(j.camera.global_position) < 3.9, "e chega mais perto quando há algo no meio")


# ------------------------------------------------------------------ voz

func _tom(s: float, volume: float, grave := 300.0) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(int(s * Voz.TAXA))
	for i in r.size():
		r[i] = volume * (0.6 * sin(TAU * grave * i / Voz.TAXA) + 0.4 * sin(TAU * grave * 4.3 * i / Voz.TAXA))
	return r


func _voz() -> void:
	print("Voz")
	var som := _tom(0.2, 0.5)
	var b := Voz.codificar(som)
	var volta := Voz.decodificar(b)
	var erro := 0.0
	var forca := 0.0
	for i in som.size():
		erro += pow(som[i] - volta[i], 2.0)
		forca += som[i] * som[i]
	ok(volta.size() == som.size() and 10.0 * log(forca / erro) / log(10.0) > 20.0, "o som chega quase igual (%.0f dB) em %d letras" % [10.0 * log(forca / erro) / log(10.0), Marshalls.raw_to_base64(b).length()])
	ok(Marshalls.raw_to_base64(b).length() < 4000 and Voz.decodificar(PackedByteArray()).is_empty() and Voz.decodificar(PackedByteArray([1, 2, 200, 255])).size() == 2, "cabe no servidor, e um pedaço torto não derruba o jogo")
	await novo_mundo()
	ok(not Rede.voz and m.voz.sem_mic == false and not m.voz._mic, "sem visita, o microfone fica fechado")
	var pid := await _subir_servidor()
	if pid > 0:
		await _voz_com_servidor()
	Rede.visita = {}
	Rede.voltou = false
	Rede.recarregar = func() -> void: get_tree().reload_current_scene()
	if is_instance_valid(m):
		m.free()
	_baixar_servidor(pid)


func _voz_com_servidor() -> void:
	Rede.recarregar = func() -> void: _recarregou = true
	var ana := "a".repeat(64)
	var ana_id := ana.sha256_text().left(24)
	await Rede._pedir("/nome", {"chave": ana, "nome": "Ana"})
	await Rede.escolher("Beto", false)
	await passos(3)
	ok(await _ate(func() -> bool: return m.sala.dentro, 14.0), "a fazenda do Beto está no ar")
	var beto := Rede.jogador()
	m.jogador.position = Vector3(10, 0.1, 30)
	await _outro(ana, beto, 4.0)      # a Ana fica em x = 4, z = 30: a 6 metros
	ok(await _ate(func() -> bool: return m.hud._pergunta_voz.visible) and not m.voz._mic, "na primeira visita, o jogo pergunta a idade, com o microfone fechado")
	_tecla(KEY_2)
	ok(not Rede.voz and Rede.respondeu_voz and m.jogador.ferramenta == 1, "o menor de idade fica com a voz desligada")
	await _ate(func() -> bool: return false, 0.3)
	ok(not m.hud._pergunta_voz.visible and "VOZ DESLIGADA" in m.hud._mic.text and m.voz._ws == null, "e a pergunta não volta")

	# quem liga
	var hora := [Time.get_ticks_msec()]
	var volume := [0.0]
	m.voz.fonte = func() -> PackedFloat32Array:
		var t := Time.get_ticks_msec()
		var r := _tom((t - hora[0]) / 1000.0, volume[0])
		for i in r.size():
			r[i] += randf_range(-0.002, 0.002)
		hora[0] = t
		return r
	Rede.definir_voz(true)
	ok(await _ate(func() -> bool: return m.voz.na_voz), "ligada, a voz entra sozinha")
	var dela := WebSocketPeer.new()
	dela.connect_to_url(m.sala.endereco_voz)
	var ouviu := []
	var sinal := [0]
	var lendo := func() -> bool:
		if Time.get_ticks_msec() > sinal[0]:      # a Ana continua na fazenda
			sinal[0] = Time.get_ticks_msec() + 3000
			_outro(ana, beto, 4.0)
		dela.poll()
		while dela.get_available_packet_count() > 0:
			ouviu.append(JSON.parse_string(dela.get_packet().get_string_from_utf8()))
		return false
	await _ate(func() -> bool: return lendo.call() or dela.get_ready_state() == WebSocketPeer.STATE_OPEN)
	dela.send_text(JSON.stringify({"dono": beto, "chave": ana}))
	await _ate(func() -> bool: return lendo.call() or not ouviu.is_empty())
	ok(ouviu == [{"voz": 1.0}], "a Ana entra na voz")
	ouviu.clear()
	await _ate(lendo, 1.2)
	ok(m.voz._mic and ouviu.is_empty() and m.voz.enviados == 0 and "MICROFONE ABERTO" in m.hud._mic.text, "em silêncio, o microfone aberto não envia nada")
	volume[0] = 0.2
	await _ate(func() -> bool: return lendo.call() or ouviu.size() >= 3)
	ok(ouviu.size() >= 3 and ouviu[0].j == beto and ouviu[2].n == ouviu[0].n + 2 and "OUVINDO VOCÊ" in m.hud._mic.text, "Beto fala e a Ana ouve, sem apertar nada")
	ok(Voz.decodificar(Marshalls.base64_to_raw(ouviu[1].a)).size() == Voz.PACOTE, "em pedaços de 0,2 segundo")
	volume[0] = 0.0
	await _ate(lendo, 1.2)
	var n: int = m.voz.enviados
	await _ate(lendo, 0.8)
	ok(m.voz.enviados == n and not m.voz.falando, "calou, parou de enviar")
	_tecla(KEY_N)
	volume[0] = 0.2
	await _ate(lendo, 0.8)
	ok(m.voz.enviados == n and not m.voz._mic and "MICROFONE DESLIGADO" in m.hud._mic.text, "N fecha só o microfone")

	# ouvir
	var v: Visitante = m.sala.gente[ana_id]
	var pedaco := Marshalls.raw_to_base64(Voz.codificar(_tom(0.2, 0.4)))
	for i in [1, 3, 2, 4]:
		dela.send_text(JSON.stringify({"dono": beto, "n": i, "a": pedaco}))
	ok(await _ate(func() -> bool: return lendo.call() or v.boca.recebidos == 4) and v.boca.falando(), "mesmo sem microfone, Beto ouve a Ana, na ordem certa")
	await _ate(lendo, 0.1)
	ok("Ana (falando)" in m.hud._gente_n.text and v.boca.max_distance == 10.0 and v.boca.bus == "Voz", "o nome mostra quem fala, e a voz some aos 10 metros")
	_tecla(KEY_N)
	_tecla(KEY_O)
	var tp: TelaPreferencias = m.hud._prefs
	ok(tp.fundo.visible and "Ana" in _textos(tp._lista), "O abre as preferências, com quem está na fazenda")
	m.sala.silenciar(ana_id, "Ana", true)
	await _ate(lendo, 0.4)
	dela.send_text(JSON.stringify({"dono": beto, "n": 5, "a": pedaco}))
	await _ate(lendo, 1.0)
	ok(v.boca.recebidos == 4 and "Silenciado" in _textos(tp._lista), "silenciar cala só a Ana")
	Rede.carregar()
	ok(Rede.mudos == {ana_id: "Ana"} and Rede.voz and Rede.microfone, "a escolha fica guardada no computador")
	m.sala.silenciar(ana_id, "Ana", false)
	await _ate(lendo, 1.2)
	dela.send_text(JSON.stringify({"dono": beto, "n": 6, "a": pedaco}))
	ok(await _ate(func() -> bool: return lendo.call() or v.boca.recebidos == 5), "voltar a ouvir funciona")
	_tecla(KEY_ESCAPE)
	ok(not tp.fundo.visible and not m.hud._tela.visible, "ESC fecha as preferências sem pausar")

	# longe, em pausa e desligada
	n = m.voz.enviados
	m.jogador.position = Vector3(30, 0.1, 30)
	await _ate(lendo, 0.5)
	n = m.voz.enviados
	await _ate(lendo, 1.0)
	ok(m.voz.enviados == n, "longe de todos, nada sai do computador")
	m.jogador.position = Vector3(10, 0.1, 30)
	ok(await _ate(func() -> bool: return lendo.call() or m.voz.enviados > n), "perto de novo, volta")
	_tecla(KEY_ESCAPE)
	await _ate(lendo, 0.3)
	n = m.voz.enviados
	await _ate(lendo, 0.8)
	ok(m.hud._tela.visible and m.voz.enviados == n and not m.voz._mic, "em pausa, o microfone fecha")
	m.hud._t_prefs.pressed.emit()
	ok(tp.fundo.visible and m.hud._tela.visible, "a pausa também leva às preferências")
	tp._voz.pressed.emit()
	await _ate(lendo, 0.3)
	ok(not Rede.voz and m.voz._ws == null and not m.voz._mic, "a voz geral desligada fecha tudo")
	m.hud.continuar()
	ok(not tp.fundo.visible or m.hud._tela.visible == false, "e o jogo continua")
	dela.close()


var _recarregou := false


func _textos(n: Node) -> String:
	return "\n".join(n.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))


# ------------------------------------------------------------------ correções da auditoria de dezembro de 2026

func _consertos() -> void:
	print("Potes embaixo de máquina")
	await novo_mundo(true)
	for i in 12:
		m.criar_produto(Vector3(20.3 + (i % 4) * 0.45, 0.23, 20.4 + (i / 4) * 0.6))
	await passos(1)
	Partida.saldo = 1e6
	var maq: Peca = m.construir("maquina", Vector2i(20, 20), 0)
	await passos(2)
	var fora := func(q: Peca) -> bool: return m.produtos.all(func(o: Produto) -> bool: return not Rect2(q.area()).has_point(Vector2(o.position.x, o.position.z)) and o.position.y < 0.4)
	ok(m.produtos.size() == 12 and fora.call(maq), "construir em cima de 12 potes leva todos para o chão ao lado")
	m.jogador.mover_peca(maq)
	m.fixar(maq, Vector2i(24, 20), 0)
	m.jogador.movendo = null
	m.jogador.construindo = ""
	await passos(1)
	ok(fora.call(maq), "mudar uma máquina para cima deles também")

	print("Vender uma peça")
	await novo_mundo(true)
	Partida.saldo = 20000.0
	var antes := Partida.saldo
	var nova: Peca = m.construir("maquina", Vector2i(20, 20), 0)
	var j: Jogador = m.jogador
	j.mover_peca(nova)
	ok("[G] vende por " + Dados.dinheiro(3250) in j.dica(), "a dica diz quanto volta (%s)" % j.dica())
	_tecla_no_jogador(KEY_G)
	await passos(0.2)
	ok(antes - Partida.saldo == 3250.0 and m.pecas.size() == 7 and j.movendo == null and j.construindo == "" and Partida.preco("maquina") == 6500.0, "G vende por metade, e o preço da próxima volta ao que era")
	j.mover_peca(m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "maquina")[0])
	ok("[G]" not in j.dica() and not m.vender(j.movendo) and Partida.saldo == antes - 3250.0, "a única máquina não é vendida")
	j.cancelar()
	antes = Partida.saldo
	m.construir("maquina", Vector2i(20, 20), 0)
	var gasto := antes - Partida.saldo
	j.mover_peca(m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "maquina")[0])      # a do começo
	j.vender()
	ok(antes - Partida.saldo == gasto / 2.0 and Partida.revenda("maquina") == 0.0, "vender a que veio de graça não dá mais do que metade do que foi pago")
	_reta("esteira", Vector2i(30, 30), Vector2i(30, 35), 0)
	antes = Partida.saldo
	ok(Partida.metros_gratis == 14 and m.vender(_tirar(m.chao[Vector2i(30, 33)])) and Partida.saldo == antes and Partida.metros_gratis == 15, "metro grátis volta a ser grátis, e não vira dinheiro")
	_reta("esteira", Vector2i(35, 20), Vector2i(35, 39), 0)
	antes = Partida.saldo
	ok(Partida.metros_gratis == 0 and Partida.compradas.esteira == 5 and m.vender(_tirar(m.chao[Vector2i(35, 25)])) and Partida.saldo == antes + 100.0, "metro pago volta pela metade")
	Partida.saldo = 1e6
	var c: Peca = m.construir_vaca("jersey", Vector2i(30, 5), 0)
	antes = Partida.saldo
	var vale: float = m.valor_de_venda(c)
	ok(vale == 1150.0 + 2300.0 + 2415.0 and m.vender(_tirar(c)) and Partida.saldo == antes + vale and m.vacas.size() == 1 and not Partida.compradas.jersey, "a plataforma sai com as 2 vacas dela")
	j.pegar(m.vacas[0])
	ok(not m.vender(m.vacas[0]) and "[G]" not in j.dica(), "a única vaca não é vendida")
	j.largar()
	await passos(1)
	await _martelo()

	print("Avisos e números")
	m.hud._avisos.clear()
	m.hud._aviso_t = 0.0
	Partida.aviso.emit("primeiro")
	Partida.aviso.emit("segundo")
	ok(m.hud._aviso.text == "primeiro" and m.hud._avisos == (["segundo"] as Array[String]), "um aviso novo espera a vez")
	m.hud._passar_avisos(1.0)
	ok(m.hud._aviso.text == "primeiro", "o primeiro fica pelo menos 1,8 segundo")
	m.hud._passar_avisos(0.9)
	ok(m.hud._aviso.text == "segundo" and m.hud._aviso.visible, "e depois vem o outro")
	m.hud._avisos.clear()
	m.hud._aviso_t = 0.0
	Partida.aviso.emit("Venda: 1")
	Partida.aviso.emit("importante")
	for i in 20:      # uma venda a cada meio segundo
		Partida.aviso.emit("Venda: %d" % i)
		m.hud._passar_avisos(0.5)
		if m.hud._aviso.text == "importante":
			break
	ok(m.hud._aviso.text == "importante", "vendas seguidas não escondem um aviso importante")
	m.caminhao.recarregar(50)
	await get_tree().process_frame
	await get_tree().process_frame
	ok(m.hud._custos["No caminhão"].text == "+" + Dados.dinheiro(6400), "o caminhão mostra o que entra de verdade, sem o frete (%s)" % m.hud._custos["No caminhão"].text)
	antes = Partida.saldo
	m.caminhao.despachar()
	ok(Partida.saldo - antes == 6400.0, "e é isso que entra")
	for i in 395:
		m.criar_produto(Vector3(-40 + (i % 60) * 0.5, 0.83, 40)).freeze = true
	m.no_chao = 0
	m.prender_vaca(m.vacas[0], m.pecas[0])
	m.vacas[0].leite = 10.0
	ok(m.gargalo() == "esteiras cheias", "com 395 potes nas esteiras, o gargalo é esse (%s)" % m.gargalo())

	print("Loja e teclas")
	await novo_mundo(true)
	Partida.saldo = 1000.0
	_na_loja()
	m.hud._trocar_aba("VACAS")
	m.hud._pintar_loja()
	var gir: Dictionary = m.hud._botoes["gir"]
	ok(not gir.b.disabled and gir.preco.text == Dados.dinheiro(800) and "há plataforma livre" in gir.nota.text, "com uma plataforma livre, a loja cobra só a vaca")
	m.prender_vaca(m.vacas[0], m.pecas[0])
	m.hud._pintar_loja()
	ok(gir.b.disabled and Dados.dinheiro(3100) in gir.preco.text, "sem plataforma livre, cobra as duas")
	m.hud.abrir_loja(false)
	j = m.jogador
	j.ultima_compra = "maquina"
	m.jogador.global_position = PORTA
	_tecla_no_jogador(KEY_Q)
	ok(j.construindo == "maquina", "Q repete a compra")
	j.cancelar()


## Olha para a peça e segura o botão.
func _bater(p: Object, s: float) -> void:
	for i in roundi(s * 60.0):
		if p != null and not is_instance_valid(p):
			return
		m.jogador.alvo = p
		m.jogador.usar(1.0 / 60.0)


func _martelo() -> void:
	print("Martelo e barra de ferramentas")
	await novo_mundo(true)
	var j: Jogador = m.jogador
	m.hud._process(0.0)
	var b: Barra = m.hud._barra_f
	ok(b.is_visible_in_tree() and b.lugares.size() == 9 and b.lugares[0].get_theme_stylebox("panel") == b._escolhido and b.nome.text == "Pistola de manuseio", "a barra tem 9 lugares e começa na pistola")
	var escrito := "\n".join(m.hud._jogo.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.is_visible_in_tree()).map(func(l: Label) -> String: return l.text))
	ok(["PRODUÇÃO", "GARGALO", "SKILLS", "Próxima skill", "MISSÃO 1", "Loja", "Patentes", "Fazendas"].all(func(x: String) -> bool: return not x in escrito), "os quadros e os atalhos saíram da tela")
	j._rodar(1)
	m.hud._process(0.1)
	ok(j.ferramenta == 2 and j._modelos[2].visible and not j._modelos[1].visible and b.lugares[1].get_theme_stylebox("panel") == b._escolhido and b.lugares[0].get_theme_stylebox("panel") == b._vazio, "a roda passa para o martelo")
	j._rodar(1)
	ok(j.ferramenta == 1, "depois do último, volta ao primeiro")
	j._rodar(-1)
	ok(j.ferramenta == 2, "e anda para trás")
	j.trocar(1)
	j.pegar(m.criar_produto(Vector3(7, 1, 15)))
	var antes_d := j.distancia
	j._rodar(1)
	ok(j.ferramenta == 1 and j.distancia < antes_d and j.segurando != null, "com um pote na mão, a roda só aproxima")
	j.largar()
	j.por_na_mao("maquina")
	j._rodar(1)
	ok(j.construindo == "maquina" and j.ferramenta == 1, "e não derruba a compra")
	j.cancelar()

	Partida.saldo = 20000.0
	var nova: Peca = m.construir("maquina", Vector2i(20, 20), 0)
	var pago := Partida.saldo
	j.trocar(2)
	j.alvo = nova
	ok(Dados.dinheiro(2600) in j.dica() and "Segure" in j.dica(), "a dica diz quanto volta: " + j.dica())
	_bater(nova, 0.5)
	j.alvo = nova
	ok(is_instance_valid(nova) and "Demolindo: " in j.dica() and Partida.saldo == pago, "meio segundo ainda não derruba")
	j._parar_marreta()
	_bater(nova, 0.6)
	ok(Partida.saldo == pago, "soltar no meio começa de novo")
	_bater(nova, 0.5)
	ok(Partida.saldo == pago + 2600.0 and not nova in m.pecas and nova.is_queued_for_deletion() and Partida.preco("maquina") == 6500.0, "demolir devolve 60% menos que o preço, e a próxima volta a custar o que custava")
	var outra: Peca = m.construir("maquina", Vector2i(20, 20), 0)
	_bater(outra, 3.0)
	ok(is_instance_valid(outra) and outra in m.pecas, "sem soltar o botão, a máquina seguinte não cai")
	j._parar_marreta()
	_bater(outra, 1.1)
	var unica: Peca = m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "maquina")[0]
	j._parar_marreta()
	_bater(unica, 3.0)
	j.alvo = unica
	ok(unica in m.pecas and "não dá para demolir" in j.dica(), "a única máquina não cai: " + j.dica())
	j._parar_marreta()
	_bater(m.vacas[0], 3.0)
	_bater(m.caminhao, 3.0)
	_bater(null, 1.0)
	ok(m.vacas.size() == 1 and is_instance_valid(m.caminhao) and m.caminhao in m.caminhoes, "vaca solta e o primeiro caminhão não levam martelada")

	Partida.metros_gratis = 0
	_reta("esteira", Vector2i(35, 20), Vector2i(35, 24), 0)
	pago = Partida.saldo
	j._parar_marreta()
	for z in range(20, 25):
		_bater(m.chao[Vector2i(35, z)], 0.35)
	ok(range(20, 25).all(func(z: int) -> bool: return not m.chao.has(Vector2i(35, z))) and Partida.saldo == pago + 5 * floorf(Partida.preco("esteira") * 0.4), "segurando, uma linha de esteira sai inteira, metro a metro")
	Partida.saldo = 1e6
	m.construir_vaca("jersey", Vector2i(30, 5), 0)
	var c: Peca = m.pecas[-1]
	j._parar_marreta()
	j.alvo = c
	var vale: float = m.valor_de_venda(c, 0.4)
	ok("com as 2 vacas" in j.dica() and Dados.dinheiro(vale) in j.dica(), "a dica avisa das vacas: " + j.dica())
	pago = Partida.saldo
	_bater(c, 1.1)
	ok(Partida.saldo == pago + vale and m.vacas.size() == 1, "e a plataforma leva as 2")
	var vaga: Peca = m.construir("vaga", Vector2i(20, -7), 0)
	var extra: Caminhao = vaga.caminhao
	extra.recarregar(5)
	j._parar_marreta()
	_bater(extra, 1.5)
	j.alvo = extra
	ok(is_instance_valid(vaga) and vaga in m.pecas and "vazio" in j.dica(), "caminhão extra com potes não cai")
	extra.potes = 0
	j._parar_marreta()
	_bater(extra, 1.1)
	ok(not vaga in m.pecas and not extra in m.caminhoes, "vazio, cai")
	j.alvo = null
	await passos(1)
	ok(m.salvar(), "a partida continua salvando")
	_reabrir(false)
	m.hud.continuar()
	ok(m.jogador.ferramenta == 1 and m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "maquina").size() == 1, "ao reabrir, o que caiu não volta, e a mão começa com a pistola")


func _tirar(p: Peca) -> Peca:
	m.retirar(p)
	return p


## Sem janela, o mouse nunca fica preso, e o jogador ignoraria a tecla.
func _tecla_no_jogador(k: Key) -> void:
	match k:
		KEY_Q: m.jogador.repetir_compra()
		KEY_G: m.jogador.vender()


func _janelas() -> void:
	print("Duas janelas e arquivos")
	await novo_mundo()
	await passos(1)
	m.salvar()
	var abriu := Salvo._conhece
	# a outra janela joga e salva
	Partida.faturamento = 600_000.0
	m.salvar()
	var boa := FileAccess.get_file_as_bytes(Salvo.arquivo)
	# esta ficou parada desde antes
	Salvo._conhece = abriu
	Partida.faturamento = 0.0
	m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	ok(FileAccess.get_file_as_bytes(Salvo.arquivo) == boa and m.hud._aberto.visible and get_tree().paused, "a janela parada não passa por cima da partida mais nova, e avisa")
	m.hud.continuar()
	ok(m.hud._aberto.visible and not Partida.jogando, "e não continua")
	_reabrir(false)
	m.hud.continuar()
	ok(Partida.faturamento == 600_000.0 and m.salvar(), "abrindo de novo, vem a partida mais nova, e ela salva")
	var a := FileAccess.open(TelaAberto._arquivo(), FileAccess.WRITE)
	a.store_string("outrajanela %.1f" % Time.get_unix_time_from_system())
	a.close()
	ok(TelaAberto.outra(), "outra janela viva é percebida")
	a = FileAccess.open(TelaAberto._arquivo(), FileAccess.WRITE)
	a.store_string("outrajanela %.1f" % (Time.get_unix_time_from_system() - 20.0))
	a.close()
	ok(not TelaAberto.outra(), "uma que travou há 20 segundos não segura ninguém")
	TelaAberto.marcar()
	ok(not TelaAberto.outra(), "a marca desta não vale contra ela mesma")
	DirAccess.remove_absolute(TelaAberto._arquivo())

	Rede.nome = "Zé"
	Rede.gravar()
	Rede.gravar()
	var chave := Rede.chave
	var inteiro := FileAccess.get_file_as_string(Rede.arquivo)
	var certos := true
	for corte in [0, 5, 40, 90, 120, inteiro.length() / 2, inteiro.length() - 8]:
		var f := FileAccess.open(Rede.arquivo, FileAccess.WRITE)
		f.store_string(inteiro.left(corte))
		f.close()
		Rede.carregar()
		certos = certos and Rede.chave == chave and Rede.nome == "Zé" and not Rede.perdeu
	ok(certos, "arquivo do jogador cortado em qualquer ponto: a cópia devolve o nome")
	Rede.gravar()
	ok(Rede._ler_jogador(Rede.arquivo)[1] == 2 and Rede._ler_jogador(Rede.arquivo + ".copia")[1] == 2, "e o arquivo fica bom de novo")
	for fim in ["", ".copia"]:
		var f := FileAccess.open(Rede.arquivo + fim, FileAccess.WRITE)
		f.store_string("lixo")
		f.close()
	Rede.carregar()
	ok(Rede.perdeu and Rede.nome == "" and Rede.chave.length() == 64 and FileAccess.file_exists(Rede.arquivo + ".defeito"), "com os dois estragados, o jogo sabe que perdeu o nome")
	var velho := FileAccess.open(Rede.arquivo, FileAccess.WRITE)
	velho.store_string('[jogador]\n\nchave="%s"\nnome="Antigo"\n' % chave)
	velho.close()
	Rede.carregar()
	ok(Rede.nome == "Antigo" and Rede.chave == chave and not Rede.perdeu, "arquivo de antes da 0.18 abre normal")
	for fim in ["", ".copia", ".defeito", ".novo"]:
		if FileAccess.file_exists(Rede.arquivo + fim):
			DirAccess.remove_absolute(Rede.arquivo + fim)
	Rede.carregar()


## O que fica fora do jogo pronto não pode fazer falta: aqui os testes rodam com todos os arquivos, e o jogador não.
func _pacote() -> void:
	print("Pacote")
	var c := ConfigFile.new()
	c.load("res://ferramentas/exportar/jogo.cfg")
	for alvo in ["preset.0", "preset.1"]:
		var fora: PackedStringArray = str(c.get_value(alvo, "exclude_filter")).split(", ")
		var faltam := []
		for t: String in Dados.PECAS:
			if not t in Dados.CANOS:
				for f in fora:
					if ("modelos/fazenda/pecas/%s_1.glb" % t).match(f):
						faltam.append(t)
		ok(fora.size() > 7 and faltam.is_empty(), "todas as peças da loja vão no jogo de %s %s" % [c.get_value(alvo, "name"), faltam])


func _conta() -> void:
	print("Conta: o jogo usa o acesso que o lançador deixou")
	await novo_mundo()
	var pid := await _subir_servidor()
	Rede.nuvem.set_process(false)      # a partida na conta tem o grupo dela
	if pid > 0:
		await _conta_com_servidor()
	Rede.nuvem.set_process(true)
	if is_instance_valid(m):
		m.free()
	DirAccess.remove_absolute(Rede.conta_em)
	_baixar_servidor(pid)
	Rede.carregar()


## O que o site e o lançador fazem: criam o acesso, ou tiram, e o arquivo some.
func _entrar_na_conta(qual: String, acesso: String) -> void:
	await Rede._pedir("/teste/acesso", {"acesso": acesso, "conta": qual})
	var f := FileAccess.open(Rede.conta_em, FileAccess.WRITE)
	f.store_string(JSON.stringify({"acesso": acesso, "email": qual + "@exemplo.com"}))
	f.close()


## Fecha o jogo e abre de novo, lendo tudo do disco.
func _abrir_com_conta() -> void:
	m.free()
	Rede.carregar()
	_abrir_jogo()
	await _ate(func() -> bool: return not Rede._falta_conta() and not Rede._ligando, 14.0)


func _conta_com_servidor() -> void:
	await Rede.escolher("Rita", false)
	var chave := Rede.chave
	var numero := Rede.jogador()
	Partida.tempo = 1800.0
	m.salvar()
	var partida := Partida.numero

	var a1 := "1".repeat(64)
	await _entrar_na_conta("rita", a1)
	await _abrir_com_conta()
	ok(Rede.na_conta() and Rede.jogador() == numero and Rede.nome == "Rita", "o jogador deste computador passa a ser o da conta, com o nome")
	ok(Partida.numero == partida and Partida.tempo >= 1800.0, "e a partida é a mesma")
	ok(not m.hud._conta.visible and not m.hud._jogador.visible, "sem pergunta nenhuma")
	ok(not a1 in FileAccess.get_file_as_string(Rede.arquivo), "o acesso não é copiado para o arquivo do jogador")
	m.hud._jogador.abrir()
	ok(not m.hud._jogador._codigo.visible and "na sua conta" in m.hud._jogador._convite.text, "quem tem conta não vê o código antigo")
	m.hud._jogador.fechar()
	ok(await Rede.escolher("Rita Maria", false) == "" and Rede.nome == "Rita Maria", "o nome muda pela conta")
	m.hud.continuar()
	ok(await _ate(func() -> bool: return m.sala.dentro and m.sala.dono() == numero, 14.0), "a fazenda entra no ar pela conta")
	Partida.numero = "ab".repeat(16)
	await Rede._sinal()
	ok(not Rede._caiu and Rede.presa == "", "o sinal da corrida chega pela conta")

	# sem o acesso, a chave antiga não serve
	Rede.acesso = ""
	Rede.conta = ""
	ok("é de uma conta" in await Rede.escolher("Ladra", false) or "é de uma conta" in Rede.presa, "a chave antiga não abre mais este jogador")
	ok("é de uma conta" in await Rede.escolher("Ladra", false) and Rede.nome == "Rita Maria", "e o jogo explica por quê")
	m.hud._jogador.abrir()
	ok(m.hud._jogador._codigo.visible and "outro jogador" in m.hud._jogador._codigo.text, "dá para começar outro jogador")
	m.hud._jogador.fechar()

	# um tempo terminado sem internet espera o dono
	Rede.carregar()
	Rede.conta = numero
	DirAccess.make_dir_recursive_absolute(Rede.pasta)
	var f := FileAccess.open(Rede.pasta.path_join("x"), FileAccess.WRITE)
	f.store_buffer(Salvo.selar({"chave": chave, "conta": "f".repeat(24), "partida": "cd".repeat(16)}))
	f.close()
	await Rede._enviar_guardados()
	ok(FileAccess.file_exists(Rede.pasta.path_join("x")), "o tempo guardado de outra conta espera por ela")
	DirAccess.remove_absolute(Rede.pasta.path_join("x"))

	# outro computador, com outro jogador
	DirAccess.remove_absolute(Rede.conta_em)
	Rede.carregar()
	Rede.novo_jogador()
	ok(await Rede.escolher("Beto", false) == "", "outro computador, com o Beto")
	var beto := Rede.chave
	var a2 := "2".repeat(64)
	await _entrar_na_conta("rita", a2)
	await _abrir_com_conta()
	await get_tree().process_frame
	ok(Rede.nome == "Rita Maria" and Rede.jogador() == numero and m.hud._conta.visible and "Beto" in m.hud._conta._texto.text and "Rita Maria" in m.hud._conta._texto.text, "a conta já tinha a Rita: o jogo mostra os dois e pergunta")
	m.hud.continuar()
	ok(m.hud._conta.visible and not Partida.jogando, "e espera a resposta")
	await m.hud._conta._escolher(false)
	ok(not m.hud._conta.visible and Rede.nome == "Rita Maria", "escolher a da conta fica com ela")
	await _abrir_com_conta()
	ok(not m.hud._conta.visible and Rede.nome == "Rita Maria", "e a pergunta não volta")

	# saiu pelo lançador
	DirAccess.remove_absolute(Rede.conta_em)
	await _abrir_com_conta()
	ok(Rede.conta == "" and Rede.nome == "Beto" and Rede.chave == beto, "saindo da conta, volta o Beto")
	await _entrar_na_conta("rita", a2)
	await _abrir_com_conta()
	await m.hud._conta._escolher(true)
	ok(Rede.nome == "Beto" and Rede.jogador() == beto.sha256_text().left(24) and Rede.outro == "", "a pessoa pode ficar com o Beto na conta")
	DirAccess.remove_absolute(Rede.conta_em)
	await _abrir_com_conta()
	ok(Rede.conta == "" and Rede.nome == "" and Rede.chave != beto and not Rede.respondeu, "saindo agora, o Beto é da conta, e começa um jogador novo")

	# desconectado pela página da conta, com o jogo aberto
	await _entrar_na_conta("rita", a2)
	await _abrir_com_conta()
	ok(Rede.nome == "Beto" and Rede.respondeu and not m.hud._jogador.visible, "entrando de novo, volta o nome, e a pergunta da primeira vez se fecha sozinha")
	await Rede._pedir("/teste/acesso", {"acesso": a2})
	var e := await Rede.escolher("Beto Novo", false)
	ok("saiu da" in e and Rede.nome == "Beto" and not FileAccess.file_exists(Rede.conta_em), "computador desconectado não muda mais nada: " + e)
	ok((await Rede._pedir("/sinal", Rede._corpo())).codigo == 0 and Partida.numero != "", "nada mais vai em nome da conta, e a partida segue")

	# sem conta, ninguém joga
	Rede.exige_conta = true
	DirAccess.remove_absolute(Rede.conta_em)
	m.free()
	Rede.carregar()
	_abrir_jogo()
	await get_tree().process_frame
	m.hud.continuar()
	_tecla(KEY_ESCAPE)
	_tecla(KEY_B)
	ok(m.hud._entre.visible and not Partida.jogando and get_tree().paused and not m.hud._jogador.visible and not m.hud._loja.visible, "sem entrar na conta, o jogo não começa, e nenhuma tecla passa")
	ok("Baixar o lançador" in m.hud._entre._ir.text and "guardada" in m.hud._entre._texto.text, "a tela diz o que fazer, e que a partida está guardada")
	Rede.servidor += "0"
	await _entrar_na_conta("rita", "8".repeat(64))
	m.free()
	Rede.carregar()
	_abrir_jogo()
	await get_tree().process_frame
	m.hud.continuar()
	ok(not m.hud._entre.visible and Partida.jogando, "quem já entrou joga até sem internet")
	Rede.servidor = Rede.servidor.trim_suffix("0")
	Rede.exige_conta = false

	# servidor que ainda não conhece as contas
	DirAccess.remove_absolute(Rede.conta_em)
	Rede.conta = ""
	Rede.novo_jogador()
	await Rede.escolher("Caio", false)
	Rede.acesso = "3".repeat(64)
	ok(Rede.parada(), "enquanto a conta não responde, nada vai pela metade")
	Rede._sem_contas = true
	ok(not Rede.parada() and await Rede.escolher("Caio Novo", false) == "", "com o servidor antigo, tudo segue como antes")


## Várias pessoas no mesmo computador: nenhuma conta vê, joga ou muda o que é da outra.
func _contas() -> void:
	print("Várias contas no mesmo computador")
	await novo_mundo()
	var pid := await _subir_servidor()
	var antes := [Rede.arquivo, Salvo.arquivo, Rede.pasta, Rede.conta_em]
	Rede.recarregar = func() -> void: _recarregou = true
	if pid > 0:
		await _contas_com_servidor()
	if is_instance_valid(m):
		m.free()
	Rede.exige_conta = false
	Rede.recarregar = func() -> void: get_tree().reload_current_scene()
	_limpar_pasta(_pc)
	DirAccess.remove_absolute(Rede.conta_em)
	Rede.carregar()
	Rede.arquivo = antes[0]
	Salvo.arquivo = antes[1]
	Rede.pasta = antes[2]
	Rede.conta_em = antes[3]
	_baixar_servidor(pid)
	Rede.carregar()


var _pc := "user://pc_%d" % OS.get_process_id()


func _limpar_pasta(p: String) -> void:
	for d in DirAccess.get_directories_at(p):
		_limpar_pasta(p.path_join(d))
	for f in DirAccess.get_files_at(p):
		DirAccess.remove_absolute(p.path_join(f))
	DirAccess.remove_absolute(p)


## O lançador entra na conta e abre o jogo. Vazio: ninguém entrou.
func _abrir_como(usuario: String, acesso := "") -> void:
	if usuario != "":
		var f := FileAccess.open(Rede.conta_em, FileAccess.WRITE)
		f.store_string(JSON.stringify({"acesso": acesso, "usuario": usuario}))
		f.close()
	elif FileAccess.file_exists(Rede.conta_em):
		DirAccess.remove_absolute(Rede.conta_em)
	await _abrir_de_novo()


func _abrir_de_novo() -> void:
	m.free()
	Rede.nuvem._quem = ""
	Rede.nuvem._viu = false
	Rede.nuvem.da_conta = {}
	_recarregou = false
	Rede.carregar()
	_abrir_jogo()
	await _assentar()


func _assentar() -> void:
	await _ate(func() -> bool: return _recarregou or not m.hud._entre._esperando, 14.0)
	while _recarregou:
		_recarregou = false
		m.free()
		_abrir_jogo()
		await _ate(func() -> bool: return _recarregou or not m.hud._entre._esperando, 14.0)
	await get_tree().process_frame


func _responder(minha: bool) -> void:
	await m.hud._conta._escolher(not minha)
	await _assentar()


func _contas_com_servidor() -> void:
	var a := {}
	for n: String in ["natan", "natanael", "bia", "caio"]:
		a[n] = n.sha256_text()
		await Rede._pedir("/teste/acesso", {"acesso": a[n], "conta": n})
	# o computador de quem jogava antes das contas, e em que a 0.23 deu tudo à primeira conta que entrou
	m.free()
	DirAccess.make_dir_recursive_absolute(_pc)
	Rede.arquivo = _pc + "/jogador.cfg"
	Salvo.arquivo = _pc + "/partida.save"
	Rede.pasta = _pc + "/enviar"
	Rede.conta_em = _pc + "/conta.json"
	Rede.exige_conta = false
	Rede.carregar()
	_abrir_jogo()
	await Rede.escolher("Natanael", false)
	Rede.mudos = {"f".repeat(24): "Chato"}
	Partida.tempo = 2000.0
	Partida.faturamento = 4321.0
	m._apagada = false
	m.salvar()
	var fazenda := Partida.numero
	var chave := Rede.chave
	var natanael := Rede.jogador()
	await Rede._pedir("/conta", {"acesso": a.natan, "chave": chave})
	Rede.conta = natanael
	Rede.acesso_de = str(a.natan).sha256_text()
	Rede.gravar()
	Rede.exige_conta = true

	# ninguém entrou
	await _abrir_como("")
	ok(m.hud._entre.visible and Rede.parada() and Rede.chave == chave and (await Rede._pedir("/nome", {"chave": chave, "nome": "X Y Z"})).codigo == 0, "sem entrar, nada sai em nome de quem jogava aqui")
	var foto := FileAccess.get_sha256(Salvo.arquivo)
	m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	ok(FileAccess.get_sha256(Salvo.arquivo) == foto, "e a partida guardada não muda")

	# o caso do dia 29/12: o natan caiu na fazenda do Natanael
	await _abrir_como("natan", a.natan)
	var tc: TelaConta = m.hud._conta
	ok(tc.visible and tc._titulo.text == TelaConta.ACHADA and "Natanael" in tc._texto.text and "natan" in tc._texto.text and "4.321" in tc._texto.text, "o jogo pergunta de quem é a fazenda que já estava aqui")
	ok(Partida.numero != fazenda and Partida.faturamento == 0.0, "e ela não aparece atrás da pergunta")
	m.hud.continuar()
	ok(not Partida.jogando, "sem resposta, ninguém joga")
	await _abrir_de_novo()
	ok(m.hud._conta.visible, "fechar o jogo sem responder não decide nada")
	await _responder(false)
	ok(Rede.na_conta() and Rede.jogador() != natanael and Rede.nome == "" and Rede.mudos.is_empty() and Partida.numero != fazenda and Partida.tempo <= 0.0, "quem diz que não é dele ganha um jogador novo e uma fazenda vazia")
	ok(m.hud._jogador.visible and m.hud._jogador._nome.text == "natan", "e escolhe o próprio nome, com o usuário já escrito")
	ok(await Rede.escolher("Natan", false) == "", "o Natan tem o nome dele")
	m.hud._jogador.fechar()
	m.hud.continuar()
	var natan := Rede.jogador()
	Partida.tempo = 100.0
	Partida.faturamento = 77.0
	Partida.saldo = 555.0
	await Rede.definir_porta(2, "queijo")
	m.salvar()
	var do_natan := Partida.numero
	ok(Partida.jogando and await _ate(func() -> bool: return m.sala.dentro and m.sala.dono() == natan, 14.0), "e a fazenda dele entra no ar")
	ok(await _mandar_ja(), "a partida dele vai para a conta dele")

	# a dona da fazenda entra na conta dela
	await _abrir_como("natanael", a.natanael)
	ok(m.hud._conta.visible and "Natanael" in m.hud._conta._texto.text and "Você entrou como:  natanael" in m.hud._conta._texto.text and Rede.porta == 0, "a outra conta também é perguntada, e não vê nada do Natan")
	await _responder(true)
	ok(Rede.jogador() == natanael and Rede.nome == "Natanael" and Partida.numero == fazenda and Partida.faturamento == 4321.0 and Rede.mudos.size() == 1, "e recebe o nome, a fazenda e as preferências dela")
	ok(not m.hud._conta.visible and not m.hud._entre.visible and not m.hud._jogador.visible, "sem mais perguntas")
	ok(not FileAccess.file_exists(_pc + "/partida.save") and not FileAccess.file_exists(_pc + "/jogador.cfg"), "nada dela fica solto no computador")
	m.hud.continuar()
	await passos(1)
	m.salvar()
	ok(await _mandar_ja(), "a partida dela vai para a conta dela")
	ok(await _ate(func() -> bool: return m.sala.dentro, 14.0), "a fazenda dela entra no ar")
	var lista: Array = (await Rede._pedir("/fazendas")).dados.lista
	var nomes := lista.map(func(x: Dictionary) -> String: return x.nome)
	ok("Natan" in nomes and "Natanael" in nomes and lista.size() == 2, "na lista aparecem duas fazendas, uma de cada: %s" % [nomes])

	# trocando de conta, cada um volta para a sua
	await _abrir_como("natan", a.natan)
	ok(Rede.jogador() == natan and Rede.nome == "Natan" and Partida.numero == do_natan and Partida.faturamento == 77.0 and Rede.porta == 2 and Rede.mudos.is_empty() and not m.hud._conta.visible, "o Natan volta para a fazenda dele, com a porta dele")
	var srv := Rede.servidor
	Rede.servidor = "http://127.0.0.1:9"
	Rede.limite = 1.0
	await _abrir_como("natanael", a.natanael)
	ok(Rede.nome == "Natanael" and Partida.numero == fazenda and not m.hud._entre.visible, "sem internet, a troca também abre a fazenda certa")
	await _abrir_como("caio", a.caio)
	m.hud.continuar()
	ok(m.hud._entre.visible and "CAIO" in m.hud._entre._titulo.text and not Partida.jogando and Partida.faturamento == 0.0, "e a primeira vez de uma conta espera a internet, sem mostrar a fazenda de ninguém")
	Rede.servidor = srv
	Rede.limite = 0.0
	Rede._espera_conta = 0.0
	await _assentar()
	ok(not m.hud._entre.visible and not m.hud._conta.visible and m.hud._jogador.visible and Rede.nome == "", "quando ela volta, a conta nova começa do zero, sem pergunta nenhuma")

	# o lançador entra em outra conta com o jogo aberto
	await _abrir_como("natan", a.natan)
	var f := FileAccess.open(Rede.conta_em, FileAccess.WRITE)
	f.store_string(JSON.stringify({"acesso": a.natanael, "usuario": "natanael"}))
	f.close()
	ok(Rede.usuario() == "natan", "o jogo aberto continua sendo de quem abriu")
	await Rede._pedir("/teste/acesso", {"acesso": a.natan})
	await Rede.escolher("Natan Dois", false)
	ok(Rede.presa != "" and "natanael" in FileAccess.get_file_as_string(Rede.conta_em), "e perder o acesso não tira a outra conta do lançador")
	m.hud._jogador.abrir()
	ok(not m.hud._jogador._codigo.visible, "nem deixa começar um jogador sem conta")
	m.hud._jogador.fechar()
	await Rede._pedir("/teste/acesso", {"acesso": a.natan, "conta": "natan"})

	# sair pelo menu
	await _abrir_como("natanael", a.natanael)
	m.hud.continuar()
	await passos(1)
	m.hud.abrir_menu()
	await m.hud._sair_da_conta()
	await _assentar()
	ok(m.hud._entre.visible and Rede.nome == "" and Partida.faturamento == 0.0 and not FileAccess.file_exists(Rede.conta_em), "sair fecha a fazenda, e o próximo não vê nada dela")

	# a conta já tem jogador e o computador tem uma fazenda sem dono
	Rede.exige_conta = false
	await Rede.escolher("Visitante", false)
	m._apagada = false
	Partida.tempo = 50.0
	Partida.faturamento = 9.0
	m.salvar()
	var solta := Partida.numero
	Rede.exige_conta = true
	await Rede._pedir("/conta", {"acesso": a.bia, "chave": "b".repeat(64)})
	await Rede._pedir("/teste/acesso", {"acesso": a.bia, "conta": "bia"})
	await _abrir_como("bia", a.bia)
	ok(m.hud._conta.visible and "É minha" == m.hud._conta._da_conta.text and "Visitante" in m.hud._conta._texto.text, "uma fazenda sem dono é oferecida")
	await _responder(true)
	ok(Rede.nome == "Visitante" and Partida.numero == solta, "e fica com quem disse que é dela")

	# arquivos que a versão anterior guardou à parte, com o número do jogador
	m.free()
	var j := Rede.jogador()
	var g := Rede.gaveta
	DirAccess.rename_absolute(Salvo.arquivo, _pc + "/partida.save." + j)
	for fim: String in [".copia", ".nuvem"]:
		if FileAccess.file_exists(Salvo.arquivo + fim):
			DirAccess.remove_absolute(Salvo.arquivo + fim)
	_abrir_jogo()
	await _abrir_de_novo()
	ok(Partida.numero == solta and Rede.gaveta == g and not FileAccess.file_exists(_pc + "/partida.save." + j), "a partida que a versão anterior deixou à parte também volta para a dona")


func _nuvem() -> void:
	print("Partida na conta")
	await novo_mundo()
	var pid := await _subir_servidor()
	Rede.recarregar = func() -> void: _recarregou = true
	if pid > 0:
		await _nuvem_com_servidor()
	if is_instance_valid(m):
		m.free()
	Rede.recarregar = func() -> void: get_tree().reload_current_scene()
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with(Salvo.arquivo.get_file()) or f.begins_with("outro_%d" % OS.get_process_id()):
			DirAccess.remove_absolute("user://" + f)
	DirAccess.remove_absolute(Rede.conta_em)
	_baixar_servidor(pid)
	Rede.carregar()


## Cada computador tem os seus arquivos. Fecha o jogo, muda de computador e abre.
func _computador(qual: String, abrir := true) -> void:
	if is_instance_valid(m):
		m.free()
	Salvo.esperar()
	var base := "user://outro_%d_%s" % [OS.get_process_id(), qual]
	Salvo.arquivo = base + ".save"
	Rede.arquivo = base + ".cfg"
	Rede.conta_em = base + "_conta.json"
	Rede.carregar()
	Rede.nuvem._quem = ""
	Rede.nuvem._viu = false
	Rede.nuvem.da_conta = {}
	Rede.nuvem.trouxe = false
	_recarregou = false
	if abrir:
		_abrir_jogo()


## Abre, espera a conta responder e, se a partida veio de lá, abre a fazenda com ela, como o jogo faz.
func _abrir_e_sincronizar() -> void:
	await _ate(func() -> bool: return _recarregou or Rede.nuvem._viu and not Rede.nuvem._ocupada or m.hud._conta.visible, 14.0)
	while _recarregou:
		_recarregou = false
		m.free()
		_abrir_jogo()
		await _ate(func() -> bool: return _recarregou or Rede.nuvem._viu and not Rede.nuvem._ocupada or m.hud._conta.visible, 14.0)


func _mandar_ja() -> bool:
	Rede.nuvem._espera = 0.0
	return await _ate(func() -> bool:
		if Rede.nuvem._ocupada or Rede.nuvem._mesma_de_antes() or not Rede.nuvem.da_conta.is_empty():
			return not Rede.nuvem._ocupada
		Rede.nuvem._espera = 0.0
		return false, 14.0)


func _nuvem_com_servidor() -> void:
	_computador("a")
	await Rede.escolher("Lia", false)
	await _entrar_na_conta("lia", "4".repeat(64))
	_computador("a")
	await _ate(func() -> bool: return Rede.na_conta(), 14.0)
	m.hud.continuar()
	ok(Rede.nuvem.vale() and Rede.nuvem.estado() != "", "com conta, a partida vai para ela")
	ok(m.construir("cercado", Vector2i(20, 30), 1) or m.pecas.size() > 0, "preparo: uma peça a mais")
	Partida.saldo = 54321.0
	await passos(3)
	m.salvar()
	ok(await _mandar_ja() and Rede.nuvem._em > 0.0, "a cópia chega ao servidor")
	var planta: Array = m.planta()
	var numero := Partida.numero
	var salva: Dictionary = Salvo.abrir_selo(Salvo.bytes()).partida      # o que foi mandado: a fábrica já andou mais um pouco
	var arq := FileAccess.get_sha256(Salvo.arquivo)

	_computador("b")
	await _entrar_na_conta("lia", "5".repeat(64))
	_computador("b")
	await _abrir_e_sincronizar()
	ok(Partida.numero == numero and m.planta() == planta and Partida.saldo == salva.saldo and Partida.tempo == salva.tempo and salva.saldo > 54000.0, "em outro computador, a fazenda volta igual: peças, dinheiro e tempo")
	ok(FileAccess.get_sha256(Salvo.arquivo) == arq, "é o mesmo arquivo, byte por byte")
	ok("partida da sua conta" in m.hud._t_texto.text and not m.hud._conta.visible, "o jogo diz de onde ela veio, sem perguntar nada")
	m.hud.continuar()
	await passos(5)
	Partida.saldo = 60000.0
	m.salvar()
	ok(await _mandar_ja() and Rede.nuvem.da_conta.is_empty(), "o que foi jogado aqui volta para a conta")

	_computador("a")
	await _abrir_e_sincronizar()
	ok(absf(Partida.saldo - 60000.0) < 900.0 and FileAccess.file_exists(Salvo.arquivo + ".antes_da_nuvem"), "o primeiro computador continua de onde o segundo parou, e guarda o arquivo de antes")

	# os dois andaram
	m.hud.continuar()
	Rede.nuvem._espera = INF      # sem internet
	await passos(4)
	Partida.saldo = 70000.0
	m.salvar()
	m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	var parada_a := Partida.tempo
	_computador("b")
	await _abrir_e_sincronizar()
	m.hud.continuar()
	await passos(40)
	Partida.saldo = 80000.0
	m.salvar()
	await _mandar_ja()
	var tempo_b: float = Salvo.abrir_selo(Salvo.bytes()).partida.tempo
	_computador("a")
	await _abrir_e_sincronizar()
	ok(m.hud._conta.visible and m.hud._conta._titulo.text == TelaConta.PARTIDA and absf(Partida.saldo - 70000.0) < 900.0 and not _recarregou, "se os dois jogaram, o jogo mostra as duas e nada muda sozinho")
	ok("tira o tempo dela do ranking" in m.hud._conta._texto.text and "Neste computador" in m.hud._conta._texto.text, "e avisa sobre o ranking")
	var b0 := FileAccess.get_sha256(Salvo.arquivo)
	Rede.limite = 1.0
	var srv := Rede.servidor
	Rede.servidor = "http://127.0.0.1:9"
	await m.hud._conta._escolher(false)
	ok(m.hud._conta.visible and m.hud._conta._erro.text != "" and FileAccess.get_sha256(Salvo.arquivo) == b0 and not m._apagada, "sem internet na hora de trazer, nada se perde: " + m.hud._conta._erro.text)
	Rede.servidor = srv
	Rede.limite = 0.0
	await m.hud._conta._escolher(false)
	await _abrir_e_sincronizar()
	ok(absf(Partida.saldo - 80000.0) < 900.0 and Partida.tempo == tempo_b and tempo_b > parada_a, "escolher a da conta abre a dela")

	# de novo, e desta vez fica a do computador
	m.hud.continuar()
	Rede.nuvem._espera = INF      # sem internet
	await passos(2)
	Partida.saldo = 90000.0
	m.salvar()
	_computador("b")
	await _abrir_e_sincronizar()
	m.hud.continuar()
	await passos(2)
	Partida.saldo = 11111.0
	Partida.faturamento += 1.0
	m.salvar()
	await _mandar_ja()
	_computador("a")
	await _abrir_e_sincronizar()
	ok(m.hud._conta.visible, "preparo: outra vez as duas")
	await m.hud._conta._escolher(true)
	ok(not m.hud._conta.visible and await _mandar_ja() and absf(Partida.saldo - 90000.0) < 900.0, "escolher a do computador manda ela para a conta")

	# o outro computador percebe com o jogo aberto
	_computador("b")
	await _abrir_e_sincronizar()
	ok(absf(Partida.saldo - 90000.0) < 900.0, "e o outro computador a recebe")
	m.hud.continuar()
	await passos(2)
	m.salvar()
	Rede.nuvem._anotar(1, "", -1.0)
	await _mandar_ja()
	ok(not Rede.nuvem.da_conta.is_empty() and not m.hud._conta.visible and Partida.jogando, "com o jogo andando, a pergunta espera o menu")
	m.hud.abrir_menu()
	ok(m.hud._conta.visible, "e aparece nele")
	await m.hud._conta._escolher(true)
	await _mandar_ja()

	# partida nova: a antiga sai só do computador
	m._apagada = true
	Salvo.apagar()
	m.free()
	_abrir_jogo()
	await _abrir_e_sincronizar()
	ok(Partida.tempo <= 0.0 and Partida.numero != numero and not m.hud._conta.visible, "começar outra partida não traz a antiga de volta")
	m.hud.continuar()
	await passos(2)
	m.salvar()
	ok(await _mandar_ja() and Rede.nuvem.da_conta.is_empty(), "e a nova vai para a conta")
	var da_lia := Partida.numero

	# outra pessoa entra na conta dela, neste computador
	await _entrar_na_conta("zeca", "6".repeat(64))
	_computador("b")
	await _abrir_e_sincronizar()
	ok(Partida.numero != da_lia and Partida.tempo <= 0.0, "outra conta no mesmo computador não recebe a fazenda da primeira")
	m.hud.continuar()
	await passos(2)
	m.salvar()
	await _mandar_ja()
	var do_zeca := Partida.numero
	await _entrar_na_conta("lia", "5".repeat(64))
	_computador("b")
	await _abrir_e_sincronizar()
	ok(Partida.numero == da_lia, "a primeira volta e encontra a dela")
	await _entrar_na_conta("zeca", "6".repeat(64))
	_computador("b")
	await _abrir_e_sincronizar()
	ok(Partida.numero == do_zeca, "e a segunda também")

	# sair pelo menu do jogo
	m.hud.continuar()
	await passos(2)
	Partida.saldo = 77777.0
	m.hud.abrir_menu()
	ok(m.hud._t_sair.is_visible_in_tree(), "com conta, o menu tem o botão de sair")
	m.hud._t_sair.pressed.emit()
	ok(m.hud._t_titulo.text == Hud.SAIR and FileAccess.file_exists(Rede.conta_em), "ele pergunta antes")
	m.hud._voltar()
	ok(m.hud._t_titulo.text == "MENU" and Rede.na_conta(), "voltar não sai")
	m.hud._t_sair.pressed.emit()
	_recarregou = false
	m.hud._t_nova.pressed.emit()
	ok(await _ate(func() -> bool: return _recarregou, 14.0) and not FileAccess.file_exists(Rede.conta_em) and Rede.acesso == "" and not Rede.na_conta() and Partida.numero == do_zeca, "confirmar sai da conta, sem apagar a partida")
	_computador("d")
	await _entrar_na_conta("zeca", "7".repeat(64))
	_computador("d")
	await _abrir_e_sincronizar()
	ok(Partida.numero == do_zeca and absf(Partida.saldo - 77777.0) < 900.0, "a última cópia foi para a conta antes de sair (%s)" % Partida.saldo)
	Rede.nuvem._falhou = "sem internet"
	m.hud.abrir_menu()
	m.hud._t_sair.pressed.emit()
	ok("neste computador" in m.hud._t_texto.text, "sem internet, a pergunta avisa que a partida só está aqui")
	Rede.nuvem._falhou = ""

	# sair da conta de dentro da fazenda de um vizinho
	m.hud._voltar()
	m.hud.continuar()
	await passos(2)
	Partida.saldo = 55555.0
	var carol := "c".repeat(64)
	await Rede._pedir("/nome", {"chave": carol, "nome": "Carol"})
	await Rede._pedir("/fazenda", {"chave": carol, "aberta": true, "planta": [0, -1, 10, 0], "vacas": [0, 4], "skills": [], "fat": 0, "missao": 0})
	await Rede.escolher("Zeca", false)
	var foi := await _ir(carol.sha256_text().left(24))
	ok(foi == "" and m.visitando, "com conta, ele vai visitar a Carol (%s)" % foi)
	m.hud.abrir_menu()
	ok(m.hud._t_titulo.text == "VISITA" and m.hud._t_sair.is_visible_in_tree(), "na fazenda do vizinho, o menu também tem o botão de sair")
	m.hud._t_sair.pressed.emit()
	ok(m.hud._t_titulo.text == Hud.SAIR and m.hud._t_nova.text == "Sair da conta", "ele pergunta antes")
	m.hud._t_botao.pressed.emit()
	ok(m.hud._t_titulo.text == "VISITA" and m.hud._t_nova.text == "Voltar para a minha fazenda" and m.visitando and Rede.na_conta(), "voltar não sai da conta nem da visita")
	m.hud._t_sair.pressed.emit()
	_recarregou = false
	m.hud._t_nova.pressed.emit()
	ok(await _ate(func() -> bool: return _recarregou, 14.0) and not FileAccess.file_exists(Rede.conta_em) and Rede.acesso == "" and not Rede.na_conta() and Rede.visita.is_empty(), "confirmar sai da conta, e não só da visita")
	_computador("e")
	await _entrar_na_conta("zeca", "8".repeat(64))
	_computador("e")
	await _abrir_e_sincronizar()
	ok(Partida.numero == do_zeca and absf(Partida.saldo - 55555.0) < 900.0 and not m.visitando, "e a partida dele estava guardada na conta como ele a deixou ao sair para a visita (%s)" % Partida.saldo)

	# sem conta e com servidor antigo
	Rede.nuvem._sem = true
	ok(not Rede.nuvem.vale() and Rede.nuvem.estado() == "", "com o servidor antigo, nada disso aparece")
	Rede.nuvem._sem = false
	DirAccess.remove_absolute(Rede.conta_em)
	_computador("c")
	await get_tree().process_frame
	await get_tree().process_frame
	ok(not Rede.nuvem.vale() and get_tree().auto_accept_quit, "sem conta, o jogo fecha e salva como sempre")


func _codigo() -> void:
	await _pacote()
	print("Código do jogador, falas e cronômetro na visita")
	await novo_mundo()
	var pid := await _subir_servidor()
	if pid > 0:
		await _codigo_com_servidor()
	Rede.visita = {}
	Rede.meu_inicio = 0.0
	Rede.voltou = false
	Rede.recarregar = func() -> void: get_tree().reload_current_scene()
	if is_instance_valid(m):
		m.free()
	_baixar_servidor(pid)


func _codigo_com_servidor() -> void:
	Rede.recarregar = func() -> void: _recarregou = true
	await Rede.escolher("Rita", false)
	var codigo := Rede.codigo()
	var chave := Rede.chave
	ok(await _ate(func() -> bool: return m.sala.dentro, 14.0), "a fazenda da Rita está no ar")
	await Rede.definir_porta(2, "queijo")
	# outro computador
	Rede.chave = "b".repeat(64)
	Rede.nome = ""
	Rede.porta = 0
	Rede.gravar()
	ok("incompleto" in await Rede.recuperar("WHEY-123") and "nenhum jogador" in await Rede.recuperar("WHEY-" + "c".repeat(64)) and Rede.chave == "b".repeat(64), "código errado não muda nada")
	var tj: TelaJogador = m.hud._jogador
	tj.abrir()
	tj._pedir_codigo(true)
	tj._campo.text = "  " + codigo.to_lower() + " \n"
	await tj._confirmar()
	ok(not tj.visible and Rede.nome == "Rita" and Rede.chave == chave and Rede.porta == 2 and Rede.senha_foi, "o código devolve o nome, e a fazenda continua com senha")
	ok(await _ate(func() -> bool: return m.sala.dentro and m.sala.dono() == Rede.jogador(), 14.0), "e a fazenda volta ao ar")

	# falas em sequência
	var ana := "a".repeat(64)
	await Rede._pedir("/nome", {"chave": ana, "nome": "Ana"})
	await Rede.definir_porta(0)
	var ouviu := []
	var ver := func() -> Dictionary: return (await Rede._pedir("/sala", {"chave": ana, "dono": Rede.jogador(), "passos": [0, 0, 0, 0, 0], "cara": 1, "fala": 0, "vez": 1, "v": 0})).dados
	await ver.call()
	for n in [1, 2, 3]:
		m.sala.falar(n)
	await _ate(func() -> bool:
		var d: Dictionary = await ver.call()
		for g: Dictionary in d.get("gente", []):
			if int(g.fala) > 0 and (ouviu.is_empty() or ouviu[-1] != int(g.fala)):
				ouviu.append(int(g.fala))
		OS.delay_msec(300)
		return ouviu.size() >= 3, 14.0)
	ok(ouviu == [1, 2, 3], "três falas seguidas chegam as três, na ordem %s" % [ouviu])

	# a visita e o cronômetro
	await Rede._pedir("/fazenda", {"chave": ana, "aberta": true, "planta": [0, -1, 10, 0], "vacas": [0, 4], "skills": [], "fat": 10, "missao": 1, "porta": 0})
	Partida.inicio = Rede.relogio.call() - 3600.0
	Partida.tempo = 1800.0
	var tf: TelaFazendas = m.hud._fazendas
	m.hud.abrir_fazendas(true)
	await tf.atualizar()
	ok("continua trabalhando" in tf._estado.text and "o cronômetro da corrida também" in tf._estado.text, "a lista avisa que a fábrica e o cronômetro não param (%s)" % tf._estado.text)
	m.hud.abrir_fazendas(false)
	ok(await Rede.visitar(ana.sha256_text().left(24)) == "" and _recarregou, "a Rita vai até a Ana")
	m.free()
	_abrir_jogo()
	await get_tree().process_frame
	await get_tree().process_frame
	ok(m.visitando and m.hud._crono.is_visible_in_tree() and m.hud._crono.text.begins_with("1:00:"), "na visita, o cronômetro da minha partida continua à vista (%s)" % m.hud._crono.text)
	m.hud.abrir_menu()
	ok("continua trabalhando" in m.hud._t_texto.text and "o cronômetro da corrida também" in m.hud._t_texto.text, "e o menu lembra disso")


# ------------------------------------------------------------------ os dois modos (ficha 10)

func _limpar_modos() -> void:
	Rede.recarregar = func() -> void: get_tree().reload_current_scene()
	Rede.relogio = Time.get_unix_time_from_system
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with("teste_%d" % OS.get_process_id()) or f.begins_with("outro_%d" % OS.get_process_id()):
			DirAccess.remove_absolute("user://" + f)
	_modo_dos_testes = "corrida"
	Rede.sabe_modos = false
	Rede.com_modos = false
	Rede.modo = ""
	Rede.direto = false


## O que o jogo faz quando pede para abrir de novo.
func _reabriu() -> bool:
	var sim: bool = await _ate(func() -> bool: return _recarregou, 5.0)
	while _recarregou:
		_recarregou = false
		m.free()
		_abrir_jogo()
		await get_tree().process_frame
	return sim


## Fecha o jogo e abre de novo, lendo tudo do disco.
func _fechar_e_abrir(depois := 0.0) -> void:
	m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	m.free()
	Salvo.esperar()
	_pulo += depois
	Rede.carregar()
	_abrir_jogo()
	await get_tree().process_frame


func _no_menu(modo: String) -> bool:
	m.hud.abrir_menu()
	m.hud._t_modo.pressed.emit()
	(m.hud._modos.get_child(1 if modo == "livre" else 2) as Button).pressed.emit()
	return await _reabriu()


func _modos() -> void:
	print("Dois modos")
	Rede.relogio = _relogio
	Rede.recarregar = func() -> void: _recarregou = true
	_modo_dos_testes = ""
	m = null
	Salvo.apagar()
	Rede.sabe_modos = true
	Rede.modo = ""
	Rede.gravar()
	_abrir_jogo()
	var h: Hud = m.hud
	ok(h._modos.is_visible_in_tree() and not h._t_botao.visible and not h._t_nova.visible and h._modos._tag.visible and h._modos._status.livre.text == "Começar", "quem é novo escolhe o modo, e o Modo livre aparece como bom para começar")
	h.continuar()
	_tecla(KEY_ESCAPE)
	ok(h._tela.visible and not Partida.jogando, "sem escolher, a partida não começa")

	# Modo livre
	h._modos.escolher("livre")
	ok(await _reabriu() and Rede.modo == "livre" and Partida.modo == "livre" and Partida.jogando and not m.hud._tela.visible, "escolher abre a fazenda, sem outra pergunta")
	ok(not m.hud._crono.visible and m.hud._medalha.visible, "no Modo livre não há cronômetro, e a patente aparece")
	Partida.vender(5000)
	Partida.faturamento = 999_900.0
	Partida.vender(1)
	await get_tree().process_frame
	ok(Partida.tempo_final == 0.0 and Partida.patente() == 1 and m.hud._t_titulo.text == "PATENTE PRATA" and not "corrida" in m.hud._t_texto.text and not "ranking" in m.hud._t_texto.text, "passar de $ 1 milhão dá a patente Prata, sem falar de corrida nem de ranking")
	ok(Partida.jogando and not get_tree().paused, "e a fazenda continua")
	m.hud.continuar()
	await passos(1)
	_tecla(KEY_P)
	ok(m.hud._patentes.visible, "P abre as patentes")
	_tecla(KEY_P)
	m.hud.abrir_menu()
	ok(m.hud._t_modo.visible and not m.hud._t_crono.visible and not "ranking" in m.hud._t_texto.text.to_lower().replace("ranking e dados", ""), "o menu tem o botão de trocar de modo e não mostra cronômetro")

	# troca para o Speed run
	var fat_livre := Partida.faturamento
	var tempo_livre := Partida.tempo
	ok(await _no_menu("corrida") and Partida.modo == "corrida" and Partida.faturamento == 0.0 and Partida.saldo <= Dados.SALDO_INICIAL and Partida.jogando, "trocar de modo abre outra fazenda, do zero")
	await get_tree().process_frame
	ok(m.hud._crono.visible and not m.hud._medalha.visible, "no Speed run o cronômetro aparece, e a patente não")
	ok(m.hud._patente.text == "SPEED RUN" and m.hud._de_quanto.text.begins_with("Meta:"), "o painel diz o modo e a meta")
	_tecla(KEY_P)
	ok(not m.hud._patentes.visible and "Modo livre" in m.hud._aviso.text, "P explica que as patentes são do outro modo")
	await passos(2)
	Partida.vender(1000)
	var inicio := Partida.inicio
	_pulo += 3600.0
	m.hud.abrir_menu()
	await _em_dia()
	ok(await _no_menu("livre"), "volta ao Modo livre")
	await _em_dia()
	ok(Partida.faturamento >= fat_livre and Partida.tempo - tempo_livre > 3600.0 and Partida.patente() == 1, "a fazenda do outro modo estava lá e trabalhou nesse tempo (%.0f s)" % (Partida.tempo - tempo_livre))
	var saldo_livre := Partida.saldo
	_pulo += 100.0
	ok(await _no_menu("corrida"), "e de novo ao Speed run")
	await _em_dia()
	perto(Partida.inicio, inicio, 0.01, "o cronômetro da corrida é o mesmo")
	ok(Partida.cronometro() > 3700.0 and Partida.faturamento >= 130_000.0, "e contou o tempo todo")

	# fechar e abrir: os cartões mostram as duas
	await _fechar_e_abrir()
	h = m.hud
	ok(h._modos.is_visible_in_tree() and not h._modos._tag.visible and "Prata" in h._modos._status.livre.text and "1:0" in h._modos._status.corrida.text and "130.000" in h._modos._status.corrida.text, "ao abrir, cada cartão mostra a fazenda dele (%s | %s)" % [h._modos._status.livre.text, h._modos._status.corrida.text])
	ok(Partida.modo == "corrida" and not Partida.jogando, "e nada anda até escolher")
	h._modos.escolher("corrida")
	ok(Partida.jogando and not _recarregou, "continuar no mesmo modo é na hora")

	# a corrida acaba na meta
	Partida.faturamento = 999_900.0
	Partida.vender(1)
	await get_tree().process_frame
	await get_tree().process_frame
	h = m.hud
	var final := Partida.tempo_final
	ok(h._t_titulo.text == TelaModos.FIM and Dados.relogio(final) in h._t_texto.text and not Partida.jogando and get_tree().paused and Partida.patente() == 0, "bater a meta acaba a corrida, sem patente")
	h.continuar()
	_tecla(KEY_ESCAPE)
	ok(h._t_titulo.text == TelaModos.FIM and h._tela.visible and not Partida.jogando, "não dá para seguir jogando a corrida que acabou")
	await _fechar_e_abrir(500.0)
	h = m.hud
	ok(Partida.tempo_final == final and "meta batida em " + Dados.relogio(final) in h._modos._status.corrida.text, "fechar o jogo não perde o fim da corrida")
	h._modos.escolher("corrida")
	ok(h._t_titulo.text == TelaModos.FIM and get_tree().paused, "abrir a corrida que acabou volta à escolha")
	h._t_modo.pressed.emit()
	ok(h._modos.visible and not h._t_modo.visible, "dali dá para trocar de modo")
	h._t_botao.pressed.emit()
	ok(h._t_titulo.text == TelaModos.FIM, "e voltar")

	# correr de novo
	h._t_nova.pressed.emit()
	ok(h._t_titulo.text == "CORRER DE NOVO?", "correr de novo pede confirmação")
	_tecla(KEY_ESCAPE)
	ok(h._t_titulo.text == TelaModos.FIM and Salvo.existe(), "ESC volta, sem apagar nada")
	h._t_nova.pressed.emit()
	h._t_nova.pressed.emit()
	ok(await _reabriu() and Partida.modo == "corrida" and Partida.jogando and Partida.faturamento == 0.0 and Partida.tempo_final == 0.0 and Partida.cronometro() < 5.0, "confirmar começa outra corrida na hora")
	ok(is_equal_approx(Rede.fazenda_em("livre").fat, fat_livre) or Rede.fazenda_em("livre").fat > fat_livre, "a fazenda do Modo livre não muda")

	# a corrida acaba com as duas: a pessoa escolhe qual fica
	await passos(1)
	Partida.faturamento = 999_900.0
	Partida.vender(1)
	await get_tree().process_frame
	await get_tree().process_frame
	h = m.hud
	h._t_botao.pressed.emit()
	ok(h._t_titulo.text == "QUAL FAZENDA FICA?" and h._t_nova.visible and "Prata" in h._t_texto.text, "se o Modo livre já tem fazenda, o jogo mostra as duas")
	h._t_modo.pressed.emit()
	ok(h._t_titulo.text == TelaModos.FIM, "dá para voltar sem escolher")
	h._t_botao.pressed.emit()
	h._t_nova.pressed.emit()
	ok(await _reabriu() and Partida.modo == "livre" and absf(Partida.saldo - saldo_livre) < 60_000.0 and Partida.patente() == 1 and Rede.fazenda_em("corrida").is_empty(), "ficar com a do Modo livre apaga só a da corrida")

	# no meio da corrida: vai para o Modo livre, e a de lá sai
	await _no_menu("corrida")
	await passos(1)
	Partida.vender(2500)
	Partida.saldo = 77_777.0
	var numero := Partida.numero
	m.hud.abrir_menu()
	m.hud._t_modo.pressed.emit()
	h = m.hud
	ok(h._t_modo.visible and "Levar" in h._t_modo.text, "no meio da corrida, dá para levar a fazenda para o Modo livre")
	h._t_modo.pressed.emit()
	ok(h._t_titulo.text == "QUAL FAZENDA FICA?" and not h._t_nova.visible and not h._t_modo.text.begins_with("Levar"), "o jogo pergunta antes")
	_tecla(KEY_ESCAPE)
	ok(h._t_titulo.text == TelaModos.TROCAR and Partida.modo == "corrida", "ESC volta")
	h._t_modo.pressed.emit()
	h._t_botao.pressed.emit()
	ok(await _reabriu() and Partida.modo == "livre" and Partida.numero == numero and absf(Partida.saldo - 77_777.0) < 500.0 and Partida.jogando, "a fazenda da corrida passa para o Modo livre, com o dinheiro dela")
	ok(Rede.fazenda_em("corrida").is_empty() and not Salvo._abrir(Salvo.caminho("livre") + ".antes").is_empty(), "o Speed run fica vazio, e a que saiu fica guardada à parte no computador")
	ok(not Rede._envia() and Partida.tempo_final == 0.0, "e ela não vale mais para o ranking")

	# nova partida, no Modo livre
	await _no_menu("corrida")
	await passos(1)
	Partida.vender(100)
	await _no_menu("livre")
	m.hud.abrir_menu()
	m.hud._t_nova.pressed.emit()
	ok("Modo livre" in m.hud._t_texto.text, "nova partida diz de que modo é a fazenda que sai")
	m.hud._t_nova.pressed.emit()
	ok(await _reabriu() and Partida.modo == "livre" and Partida.jogando and Partida.faturamento == 0.0 and Rede.fazenda_em("corrida").fat >= 13_000.0, "e apaga só ela")

	# a meta batida com o jogo fechado: a fazenda para ali
	await _no_menu("corrida")
	await _fabrica()
	Partida.modo = "corrida"
	Partida.faturamento = 990_000.0
	await passos(2)
	await _fechar_e_abrir(20_000.0)
	m.hud._modos.escolher("corrida")
	await _em_dia()
	await get_tree().process_frame
	await get_tree().process_frame
	ok(Partida.tempo_final > 0.0 and Partida.faturamento < 1_030_000.0 and m.hud._t_titulo.text == TelaModos.FIM and get_tree().paused and not Partida.jogando, "a corrida que bate a meta com o jogo fechado acaba na meta (%s)" % Dados.dinheiro(Partida.faturamento))
	ok(Partida.atraso() > 1000.0, "o resto do tempo fica guardado")
	var tempo_na_meta := Partida.tempo
	h = m.hud
	h._t_botao.pressed.emit()
	h._t_botao.pressed.emit()
	ok(await _reabriu() and Partida.modo == "livre" and Partida.patente() == 1 and m.paisagem.patente == 1, "ela chega ao Modo livre já com a patente Prata, e a casa também")
	await _em_dia()
	ok(Partida.tempo > tempo_na_meta + 1000.0 and Partida.atraso() < 60.0, "e lá trabalha o tempo que faltava")

	await _quem_ja_jogava()
	# a pergunta do registro das ações chega enquanto a fazenda do outro modo abre
	Rede.respondeu = true
	Rede.sabe_passos = true
	Rede.soube_passos = false
	await _fechar_e_abrir()
	Rede.respondeu = true
	Rede.soube_passos = false
	m.hud._perguntar_passos()
	Rede.direto = true
	m.hud.entrar_direto()
	ok(m.hud._passos.visible and not Partida.jogando, "a fazenda espera a resposta da pergunta do registro")
	m.hud._passos.responder(false)
	ok(Partida.jogando and not Rede.passos, "e abre logo depois dela")
	Rede.sabe_passos = false
	m.free()
	_limpar_modos()


## A partida salva por uma versão de antes dos modos.
func _partida_antiga(fat: float, final: float) -> Dictionary:
	m.free()
	for modo: String in Rede.MODOS:
		Salvo.arquivo = Salvo.caminho(modo)
		Salvo.apagar()
	Rede.sabe_modos = false
	Rede.modo = ""
	Rede.gravar()
	Rede.carregar()
	_abrir_jogo()
	m.hud.continuar()
	ok(Partida.modo == "" and Partida.jogando and m.hud._crono.visible and m.hud._medalha.visible, "enquanto o servidor não conhece os modos, o jogo é o de sempre")
	await passos(1)
	Partida.faturamento = fat
	Partida.tempo_final = final
	Partida.saldo = 4321.0
	var d := Salvo.fotografar(m)
	d.partida.erase("modo")
	m._apagada = true
	Salvo.guardar(d, true)
	m.free()
	Rede.sabe_modos = true
	Rede.gravar()
	_abrir_jogo()
	return d


func _quem_ja_jogava() -> void:
	var d := await _partida_antiga(400_000.0, 0.0)
	ok(Partida.modo == "corrida" and Partida.faturamento == 400_000.0 and Partida.inicio == d.partida.inicio and Partida.numero == d.partida.numero, "quem ainda corria até a meta segue no Speed run, com o mesmo cronômetro")
	ok("Speed run" in m.hud._t_texto.text and "dois modos" in m.hud._t_texto.text, "e o jogo conta a novidade")
	await _fechar_e_abrir()
	ok(not "Novidade" in m.hud._t_texto.text and Partida.faturamento == 400_000.0, "uma vez só")
	d = await _partida_antiga(3_500_000.0, 9000.0)
	ok(Partida.modo == "livre" and Partida.faturamento == 3_500_000.0 and Partida.patente() == 2 and m.paisagem.patente == 2 and Partida.saldo == 4321.0, "quem já tinha batido a meta passa para o Modo livre, com a mesma patente")
	ok(Rede.fazenda_em("corrida").is_empty() and Salvo.arquivo.ends_with("_livre.save") and "Modo livre" in m.hud._t_texto.text, "e o Speed run fica livre para uma corrida")
	m.hud._modos.escolher("livre")
	ok(Partida.jogando and not m.hud._crono.visible, "a fazenda continua")
	await _fechar_e_abrir()
	ok(Partida.faturamento >= 3_500_000.0 and Partida.modo == "livre", "e abre no mesmo lugar da próxima vez")
	# o jogo só soube dos modos com a tela de início aberta
	Rede.sabe_modos = false
	d = await _partida_antiga(5000.0, 0.0)
	ok(Partida.modo == "corrida", "a que mal tinha começado também segue")


func _modos_na_conta() -> void:
	print("Dois modos na conta")
	await novo_mundo()
	var pid := await _subir_servidor()
	Rede.recarregar = func() -> void: _recarregou = true
	if pid > 0:
		await _modos_com_servidor()
	if is_instance_valid(m):
		m.free()
	_limpar_modos()
	_baixar_servidor(pid)
	Rede.carregar()


## Abre o jogo em um computador e espera a conta responder.
func _no_computador(qual: String) -> void:
	if is_instance_valid(m):
		m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
		await Rede.nuvem._ultima()      # como ao fechar o jogo
	_computador(qual)
	await _sincronizou()


func _sincronizou() -> void:
	await _ate(func() -> bool: return _recarregou or Rede.nuvem.vale() and Rede.nuvem._viu and Rede.nuvem._quem == Rede.nuvem.de_agora() and not Rede.nuvem._ocupada and not m.hud._entre.visible, 14.0)
	while _recarregou:
		_recarregou = false
		m.free()
		_abrir_jogo()
		await _ate(func() -> bool: return _recarregou or Rede.nuvem._viu and Rede.nuvem._quem == Rede.nuvem.de_agora() and not Rede.nuvem._ocupada and not m.hud._entre.visible, 14.0)
	await get_tree().process_frame


func _escolher(modo: String) -> void:
	m.hud._modos.escolher(modo)
	await _ate(func() -> bool: return _recarregou or Partida.jogando, 9.0)
	await _sincronizou()


func _conta_tem(modo: String) -> Dictionary:
	return (await Rede._pedir("/nuvem", {"chave": Rede.chave, "modo": modo})).dados.tem


func _jogar(potes: int, dinheiro: float) -> void:
	await passos(1.5)
	Partida.vender(potes)
	Partida.saldo = dinheiro
	m.salvar()
	await _mandar_ja()


func _modos_com_servidor() -> void:
	ok(Rede.sabe_modos, "o servidor diz que conhece os modos")
	_modo_dos_testes = ""
	_computador("a")
	await Rede.escolher("Lia", false)
	await _entrar_na_conta("lia", "4".repeat(64))
	await _no_computador("a")
	ok(Rede.modo == "" and m.hud._modos.is_visible_in_tree() and Rede.nuvem._viu, "conta nova: escolhe o modo")
	await _escolher("livre")
	ok(Partida.jogando and Partida.modo == "livre", "a fazenda abre depois que a conta responde")
	await _jogar(2000, 50_000.0)
	ok((await _conta_tem("livre")).fat == 260_000.0, "a do Modo livre vai para a vaga dela")
	await _no_menu("corrida")
	await _sincronizou()
	ok(Partida.modo == "corrida" and Partida.jogando, "e a do Speed run começa")
	await _jogar(1000, 30_000.0)
	ok((await _conta_tem("corrida")).fat == 130_000.0 and (await _conta_tem("livre")).fat == 260_000.0, "cada uma na sua")
	var num_corrida := Partida.numero

	await _entrar_na_conta("lia", "4".repeat(64))
	_computador("b", false)
	await _entrar_na_conta("lia", "5".repeat(64))
	await _no_computador("b")
	ok(Rede.modo == "" and "260.000" in m.hud._modos._status.livre.text and "130.000" in m.hud._modos._status.corrida.text, "em outro computador, os cartões mostram as duas da conta (%s | %s)" % [m.hud._modos._status.livre.text, m.hud._modos._status.corrida.text])
	await _escolher("livre")
	ok(Partida.modo == "livre" and Partida.faturamento == 260_000.0 and Partida.jogando and absf(Partida.saldo - 50_000.0) < 500.0, "escolher o Modo livre traz a dele e já entra")
	await _no_menu("corrida")
	await _sincronizou()
	ok(Partida.modo == "corrida" and Partida.numero == num_corrida and Partida.faturamento == 130_000.0, "e o Speed run, a dele")

	# neste computador a corrida vai para o Modo livre
	await _jogar(100, 31_000.0)
	m.hud.abrir_menu()
	m.hud._t_modo.pressed.emit()
	m.hud._t_modo.pressed.emit()
	m.hud._t_botao.pressed.emit()
	await _reabriu()
	await _sincronizou()
	ok(Partida.modo == "livre" and Partida.numero == num_corrida, "a corrida passa para o Modo livre")
	await _jogar(10, 32_000.0)
	await _ate(func() -> bool: return (await _conta_tem("corrida")).get("vazia", false), 14.0)
	ok((await _conta_tem("corrida")).get("vazia", false) and (await _conta_tem("livre")).partida == num_corrida, "a conta fica igual: Speed run vazio, e a fazenda no Modo livre")

	await _no_computador("a")
	await _sincronizou()
	ok(Rede.fazenda_em("corrida").is_empty() and not m.hud._conta.visible, "no primeiro computador, a cópia velha da corrida sai sozinha")
	await _escolher("livre")
	ok(Partida.numero == num_corrida and Partida.faturamento == 144_300.0 and not m.hud._conta.visible, "e o Modo livre abre a que chegou da corrida")

	# nova corrida aqui, e nova partida
	await _no_menu("corrida")
	await _sincronizou()
	await _jogar(50, 9000.0)
	ok((await _conta_tem("corrida")).fat == 6500.0, "uma corrida nova ocupa a vaga vazia")
	m.hud.abrir_menu()
	m.hud._t_nova.pressed.emit()
	m.hud._t_nova.pressed.emit()
	await _reabriu()
	await _sincronizou()
	await _ate(func() -> bool: return (await _conta_tem("corrida")).get("vazia", false), 14.0)
	ok((await _conta_tem("corrida")).get("vazia", false) and (await _conta_tem("livre")).partida == num_corrida, "nova partida esvazia só a vaga do modo")

	# quem já jogava: a única partida da conta, com a meta batida, em um computador que nunca a viu
	_computador("c", false)
	await _entrar_na_conta("rui", "6".repeat(64))
	_computador("c")
	await _ate(func() -> bool: return Rede.na_conta(), 14.0)
	await Rede.escolher("Rui", false)
	Partida.faturamento = 3_200_000.0
	Partida.tempo = 9000.0
	Partida.tempo_final = 8000.0
	var d := Salvo.fotografar(m)
	d.partida.erase("modo")
	var z := Salvo.selar(d).compress(FileAccess.COMPRESSION_GZIP)
	var r := await Rede._pedir("/nuvem", {"chave": Rede.chave, "guardar": Marshalls.raw_to_base64(z), "antes": 0, "partida": Partida.numero, "tempo": 9000.0, "fat": 3_200_000, "fim": true})
	ok(r.codigo == 200, "preparo: a partida que um jogo antigo guardou na conta")
	var numero := Partida.numero
	m._apagada = true
	await _no_computador("c")
	ok("Ouro" in m.hud._modos._status.livre.text and m.hud._modos._status.corrida.text == "Começar", "a fazenda que já tinha batido a meta aparece no Modo livre (%s)" % m.hud._modos._status.livre.text)
	await _escolher("livre")
	ok(Partida.numero == numero and Partida.patente() == 2 and Partida.modo == "livre" and Partida.jogando, "e abre lá, com a mesma patente")

	# as visitas veem o modo
	await _ate(func() -> bool: return not (await Rede.fazendas()).get("lista", []).is_empty(), 14.0)
	var f: Dictionary = (await Rede.fazendas("Rui")).lista[0]
	ok(f.modo == "livre", "a lista de fazendas diz o modo")
	m.hud._fazendas._linha(f)
	var linha: Node = m.hud._fazendas._lista.get_child(-1)
	ok("MODO LIVRE" in _textos(linha) and "Ouro" in _textos(linha), "e a tela mostra")
	m.hud._fazendas._linha(f.merged({"modo": "corrida"}, true))
	linha = m.hud._fazendas._lista.get_child(-1)
	ok("SPEED RUN" in _textos(linha) and not "Ouro" in _textos(linha), "a do Speed run aparece sem patente")
	await _entrada_com_servidor()


## O jogo abre sem passar pelo menu, com a conta e o servidor respondendo.
func _entrada_com_servidor() -> void:
	var cenas := []
	var de_antes := Rede.abrir_cena
	Rede.abrir_cena = func(c: String) -> void: cenas.append(c)
	_computador("d")
	await Rede.escolher("Ivo", false)
	await _entrar_na_conta("ivo", "7".repeat(64))
	await _abrir_entrando("d", cenas)
	ok(cenas == ["res://prototipo/jogo.tscn"] and Rede.na_conta() and Rede.comeco_de == Rede.jogador(), "conta sem fazenda: o jogo abre no começo")
	Rede.no_prototipo = false
	cenas.clear()
	await _no_computador("d")
	await _escolher("livre")
	await _jogar(300, 9_000.0)
	ok((await _conta_tem("livre")).fat > 0.0, "preparo: a conta passa a ter uma fazenda")
	var numero := Partida.numero
	_computador("e", false)
	await _entrar_na_conta("ivo", "8".repeat(64))
	await _abrir_entrando("e", cenas)
	ok(cenas.is_empty() and Partida.jogando and Partida.modo == "livre" and Partida.numero == numero and not m.hud._entrada.visible, "em outro computador, quem tem fazenda na conta cai nela")
	Rede.abrir_cena = de_antes


func _abrir_entrando(qual: String, cenas: Array) -> void:
	_computador(qual, false)
	Rede.entrada = true
	_recarregou = false
	_abrir_jogo()
	m.hud._entrada.visible = true
	var ate := Time.get_ticks_msec() + 20_000
	while Time.get_ticks_msec() < ate and cenas.is_empty() and not Partida.jogando:
		if _recarregou:
			_recarregou = false
			m.free()
			_abrir_jogo()
			m.hud._entrada.visible = Rede.entrada
		await get_tree().process_frame


# ------------------------------------------------------------------ a fazenda direto do dono, pelo repetidor

func _ficha(segredo: String, dono: String, jogador: String) -> String:
	var b := dono.hex_decode() + jogador.hex_decode()
	b.resize(28)
	var ate := int(Time.get_unix_time_from_system()) + 45
	for i in 4:
		b[24 + i] = ate >> (24 - i * 8) & 255
	return (b + Crypto.new().hmac_digest(HashingContext.HASH_SHA256, segredo.to_utf8_buffer(), b).slice(0, 16)).hex_encode()


func _ao_vivo() -> void:
	print("Fazenda ao vivo")
	await novo_mundo()
	for i in 90:
		m.colocar("esteira", Vector2i(-45 + i, 40), 0)
	for i in 600:
		m.criar_produto(Vector3(-44.5 + i % 88, 0.3, -30.5 + i / 88))
	await passos(0.2)
	var foto := func() -> Dictionary: return m.sala._agora().merged({"fat": roundi(Partida.faturamento)})
	var t := Time.get_ticks_usec()
	var d: Dictionary = foto.call()
	var p := Vivo.embalar(d)
	var bytes := var_to_bytes(p).compress(FileAccess.COMPRESSION_DEFLATE).size()
	t = Time.get_ticks_usec() - t
	ok(t < 12_000 and bytes < AoVivo.PEDACO * 12, "fotografar uma fazenda com 600 potes: %.1f ms, %d bytes" % [t / 1000.0, bytes])
	var volta := Vivo.desembalar(p)
	ok(volta.planta == d.planta and volta.vacas == d.vacas and volta.vivo.potes == d.vivo.potes and volta.vivo.leite == d.vivo.leite and volta.skills == d.skills, "o que chega é igual ao que saiu")

	ok(Vivo.desembalar(p.merged({"modo": "corrida"}, true)).modo == "corrida" and Vivo.desembalar(p.merged({"modo": "x"}, true)).modo == "" and volta.modo == "", "e o modo dela vai junto")
	var tortas := [{}, p.merged({"planta": [1, 2, 3, 4]}, true), p.merged({"planta": PackedInt32Array([99, 0, 0, 0])}, true), p.merged({"planta": PackedInt32Array([0, 900, 0, 0])}, true), p.merged({"vacas": PackedInt32Array([500, 0])}, true),
			p.merged({"vacas": PackedInt32Array([0, 77])}, true), p.merged({"fat": "muito"}, true), p.merged({"missao": 999}, true), p.merged({"vivo": {}}, true), p.merged({"vivo": p.vivo.merged({"pecas": PackedInt32Array([5000, 0, 0, 0, 0])}, true)}, true),
			p.merged({"vivo": p.vivo.merged({"soltas": PackedInt32Array([50, 0, 0, 0, 0])}, true)}, true), p.merged({"vivo": p.vivo.merged({"potes": PackedInt32Array([1])}, true)}, true)]
	ok(tortas.all(func(x: Dictionary) -> bool: return Vivo.desembalar(x).is_empty()), "fazenda torta, de um jogo mexido, é recusada")

	# uma visita que já está montada: só a produção anda
	m.visitando = true
	m.aplicar_ao_vivo(volta)
	var antes: Array = m.pecas.duplicate()
	t = Time.get_ticks_usec()
	m.aplicar_ao_vivo(volta)
	t = Time.get_ticks_usec() - t
	ok(m.pecas == antes and m.produtos.size() == 600 and t < 16_000, "montar de novo a mesma fazenda não troca nada, em %.1f ms" % (t / 1000.0))
	var outra := volta.duplicate(true)
	outra.vivo.potes = outra.vivo.potes.slice(5)
	outra.fat = 77_000
	m.aplicar_ao_vivo(outra)
	ok(m.produtos.size() == 599 and Partida.faturamento == 77_000.0, "o pote que o dono pegou some, e o faturamento acompanha")
	outra.planta = outra.planta + [1, 20, 25, 0]
	m.aplicar_ao_vivo(outra)
	ok(m.pecas.size() == antes.size() + 1 and m.chao[Vector2i(20, 25)].tipo == "alimentador", "a peça que o dono pôs aparece")
	outra.planta = volta.planta
	m.aplicar_ao_vivo(outra)
	ok(m.pecas.size() == antes.size() and not m.chao.has(Vector2i(20, 25)), "e a que ele tirou some")

	m.visitando = false

	# de verdade, pela rede deste computador
	var livre := TCPServer.new()
	livre.listen(0, "127.0.0.1")
	var porta := livre.get_local_port()
	livre.stop()
	OS.set_environment("AOVIVO_SEGREDO", "teste")
	var pid := OS.create_process(OS.get_environment("PYTHON") if OS.has_environment("PYTHON") else "python3", [ProjectSettings.globalize_path("res://servidor/ao_vivo.py"), str(porta)])
	await _seg(0.6)
	var dono := "d".repeat(24)
	var dona := AoVivo.new()
	var visita := AoVivo.new()
	add_child(dona)
	add_child(visita)
	var chegaram := []
	visita.fazenda.connect(func(x: Dictionary) -> void: chegaram.append(x))
	dona.usar("127.0.0.1:%d" % porta, _ficha("teste", dono, dono))
	visita.usar("127.0.0.1:%d" % porta, _ficha("teste", dono, "a".repeat(24)))
	var os_dois := func() -> void:
		for a: AoVivo in [dona, visita]:
			a.passo(Time.get_ticks_msec(), Vector3.ZERO, 0.0)
	var fim := Time.get_ticks_msec() + 5000
	while not (dona.ligado() and visita.ligado()) and Time.get_ticks_msec() < fim:
		os_dois.call()
		await get_tree().process_frame
	ok(dona.ligado() and visita.ligado(), "os dois entram no repetidor")
	# o medidor do atraso: cada um mede a sua ida e volta até o repetidor e conta ao outro
	var contou := {}
	var zeros := [0]
	visita.ping_de.connect(func(j: String, ms: int) -> void: contou[j] = ms)
	visita.andou.connect(func(_j: String, l: Array) -> void: zeros[0] += l.filter(func(x: Array) -> bool: return x[0] == 0.0).size())
	fim = Time.get_ticks_msec() + 5000
	while (dona.ping() < 0 or visita.ping() < 0 or contou.is_empty()) and Time.get_ticks_msec() < fim:
		os_dois.call()
		await get_tree().process_frame
	ok(dona.ping() >= 0 and dona.ping() < 60 and visita.ping() >= 0 and visita.ping() < 60, "cada um mede a ida e a volta até o repetidor (%d e %d ms, neste computador)" % [dona.ping(), visita.ping()])
	ok(contou.keys() == [dono] and absi(contou[dono] - dona.ping()) < 40, "e a visita recebe a medida da dona")
	ok(zeros[0] == 0, "o recado da medida não vira uma posição")
	var boneco := Visitante.criar(m, "Ana", 0, false)
	var t0 := float(Time.get_ticks_msec())
	ok(boneco.atraso_ms(t0, 20) == -1, "sem notícia do outro, o medidor não inventa um número")
	boneco.ao_vivo([[1000.0, Vector3.ZERO, 0.0], [1033.0, Vector3.ONE, 0.0]], t0)
	ok(boneco.atraso_ms(t0, 20) == -1 and boneco.atraso_ms(t0, -1) == -1, "nem enquanto falta a medida de um dos dois")
	boneco.ping = 40
	ok(boneco.atraso_ms(t0, 20) == 30 + roundi(boneco._folga), "ao vivo: metade da ida e volta de cada um, mais a espera que alisa o movimento (%d ms)" % boneco.atraso_ms(t0, 20))
	boneco.chegar(5000.0, [0, 0, 0, 0, 0], 5000.0)
	ok(boneco.atraso_ms(t0 + Visitante.CAIU_MS + 1.0, 20) == roundi(boneco._atraso), "pelo caminho reserva: o atraso com que o boneco é desenhado")
	ok(Visitante.texto_atraso(96, true) == "96 ms" and Visitante.texto_atraso(2140, false) == "2,1 s (sem o ao vivo)" and Visitante.texto_atraso(-1, true) == "", "e a tela escreve a medida em ms, ou em segundos pelo caminho reserva")
	boneco.queue_free()
	dona.mandar_fazenda(p)
	fim = Time.get_ticks_msec() + 2000
	while chegaram.is_empty() and Time.get_ticks_msec() < fim:
		os_dois.call()
		await get_tree().process_frame
	ok(chegaram.size() == 1 and Vivo.desembalar(chegaram[0]).vivo.potes == d.vivo.potes, "a fazenda de 600 potes chega inteira, em pedaços")
	visita.mandar_fazenda(p)
	await _seg(0.2)
	dona._ouvir()
	ok(dona._vista == -1, "visita não consegue mandar uma fazenda para o dono")
	# pedaços fora de ordem, repetidos ou faltando
	chegaram.clear()
	var b := var_to_bytes(p).compress(FileAccess.COMPRESSION_DEFLATE)
	var pedaco := func(q: int, i: int) -> PackedByteArray:
		var c := PackedByteArray([70, 0, 0, i, ceili(b.size() / float(AoVivo.PEDACO))])
		c.encode_u16(1, q)
		return c + b.slice(i * AoVivo.PEDACO, (i + 1) * AoVivo.PEDACO)
	var n := ceili(b.size() / float(AoVivo.PEDACO))
	for i in range(1, n):
		visita._juntar(pedaco.call(50, i))
	ok(n > 1 and chegaram.is_empty(), "com um pedaço perdido, espera a próxima")
	for i in range(n - 1, -1, -1):
		visita._juntar(pedaco.call(51, i))
		visita._juntar(pedaco.call(51, i))
	ok(chegaram.size() == 1, "fora de ordem e repetidos, monta uma vez só")
	visita._juntar(pedaco.call(50, 0))
	for i in n:
		visita._juntar(pedaco.call(49, i))
	visita._juntar(PackedByteArray([70, 1, 1, 0, 1, 9, 9, 9, 9, 9, 9, 9, 9, 9]))
	ok(chegaram.size() == 1, "a antiga e a estragada são ignoradas")
	dona.fechar()
	visita.fechar()
	dona.queue_free()
	visita.queue_free()
	OS.kill(pid)


func _seg(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


## O protótipo dos 15 minutos (pasta prototipo) abre pelo menu dos modos e não toca na fazenda, no relógio nem no dinheiro do jogo.
## A fábrica inteira do começo do jogo, nas 5 partidas prontas: fecha, abre e continua igual.
func _comeco_fabrica() -> void:
	for de: String in Prototipo.PARTIDAS:
		var p := Prototipo.new()
		add_child(p)
		p.partir_de(de)
		p.telas.fechar()
		await passos(3.0)
		if de == "ordenhadeira":      # comprado e ainda sem lugar
			p.dinheiro = 5000.0
			p.comprar("galinheiro")
		if de == "envasadora":
			p.e2._partir()
			await passos(1.0)
		if de == "exporta":
			p.dinheiro = 400000.0
			p.direto = true
			ok(p.comprar("conteiner") and p.comprar("doca2"), "compra os dois contêineres")
			await passos(0.1)
			ok(p.linhas.ligar("esteira", "envasadora", "conteiner") == "" and p.exporta.aceitar(0), "liga a esteira e aceita uma encomenda")
			await passos(4.0)
		var antes := p.linhas.linhas.map(func(l: Dictionary) -> Array: return l.trilho)
		p.telas._abrir("pausa", "Parado", 100)
		await passos(0.1)
		var foto := Guardado.fotografar(p)
		p.free()
		var t0 := Time.get_ticks_msec()
		p = Prototipo.new()
		add_child(p)
		var abriu := Time.get_ticks_msec() - t0
		var volta := Guardado.fotografar(p)
		var difere := foto.keys().filter(func(k: String) -> bool: return str(foto[k]) != str(volta[k]))
		ok(difere.is_empty(), "salva e volta igual: %s, em %d ms %s" % [de, abriu, difere])
		for k: String in difere:
			print("      ", k, "\n      ", str(foto[k]).left(600), "\n      ", str(volta[k]).left(600))
		ok(str(antes) == str(p.linhas.linhas.map(func(l: Dictionary) -> Array: return l.trilho)), "com %d ligações no mesmo caminho" % antes.size())
		var tinha := p.potes_feitos
		await passos(25.0 if antes else 0.5)
		ok(antes.is_empty() or p.potes_feitos > tinha, "e a fábrica continua fazendo potes (%d)" % (p.potes_feitos - tinha))
		p._pronto = false
		p.free()
		Guardado.apagar()
	ok(is_equal_approx(get_window().content_scale_factor, 1.0), "ao sair, o tamanho da tela volta ao da fábrica")

	# quem vem da 0.38.0
	DirAccess.remove_absolute(Guardado.arquivo() + ".antes")
	var velho := {"formato": 1, "diario": [], "lugar": Vector3(4, 0.1, -30), "giro": 0.5, "vaca": Transform3D(Basis(), Vector3(10, 0, -20)), "dinheiro": 321.0, "vendido": 2000.0,
		"cargas": {"balde": 3.0, "carrinho": 12.0}, "potes": 2, "potes_balcao": 1, "ferramenta": "caixa", "na_panela": 0.0, "mexido": 0.0, "tanque": 9.0,
		"tem": {"mao": true, "balde": true, "carrinho": true, "banco": true, "panela": true, "panelao": true, "ordenhadeira": true}, "loja_aberta": true, "tempo": 700.0,
		"diamantes": 0, "ingrediente": "ovo", "fim": true, "apertadas": 10, "viagens": 3, "metros": 50.0, "potes_feitos": 9, "renda": [[10.0, 5.0]], "sensibilidade": 1.25}
	var f := FileAccess.open(Guardado.arquivo_antigo(), FileAccess.WRITE)
	f.store_buffer(Salvo.selar(velho))
	f.close()
	var original := FileAccess.get_file_as_bytes(Guardado.arquivo_antigo())
	var p := Prototipo.new()
	add_child(p)
	ok(p.dinheiro == 321.0 and p.potes == 2 and p.potes_balcao == 1 and p.valor_na_mao() == 100.0 and p._maquina != null and not p.fim, "o progresso da 0.38.0 continua, com os potes e a ordenhadeira")
	ok(p.telas._qual == "" and p.vaca_em().is_equal_approx(Vector3(10, 0, -20)) and p.proxima().get("id") == "galinheiro", "e a próxima compra é o galinheiro")
	p.free()
	ok(FileAccess.get_file_as_bytes(Guardado.arquivo_antigo()) == original and FileAccess.file_exists(Guardado.arquivo()), "o arquivo da 0.38.0 fica como estava")
	Guardado.apagar()
	ok(Guardado.ler().is_empty(), "e recomeçar não traz ele de volta")

	# quem vem da 0.39.0: arquivos gravados por ela (testes/partidas_039), um de cada altura do começo
	for de: String in ["ordenhadeira", "envasadora", "fabrica", "cento", "exporta", "na_venda"]:
		for fim: String in ["", ".copia", ".antes"]:
			DirAccess.remove_absolute(Guardado.arquivo() + fim)
		var bytes := FileAccess.get_file_as_bytes("res://testes/partidas_039/%s.save" % de)
		f = FileAccess.open(Guardado.arquivo_da_039(), FileAccess.WRITE)
		f.store_buffer(bytes)
		f.close()
		var d := Salvo.abrir_selo(bytes)
		var leite: float = d.cargas.balde + d.cargas.carrinho
		p = Prototipo.new()
		add_child(p)
		ok(p.dinheiro == d.dinheiro and p.tem.keys().all(func(k: String) -> bool: return k in d.tem) and p.tem.size() == d.tem.size() and p.cargas.leite == minf(leite, p.cabe_em("leite")), "0.39.0, %s: o dinheiro, as compras e o leite continuam" % de)
		ok(p.linhas.linhas.size() == d.ligacoes.size() and p.potes == d.na_caixa.size() and p.e2.carga.size() == d.e2.carga.size(), "com as %d ligações, os potes e a carga" % d.ligacoes.size())
		if p.telas._qual != "":
			p.telas.fechar()
		await passos(1.0)
		ok(not p.preparando and not p.movendo and p.linhas.linhas.size() == d.ligacoes.size(), "nada fica na mão nem se desliga ao abrir")
		var venda := Rect2(Prototipo.VENDA.x - 2.5, Prototipo.VENDA.z - 1.5, 5.0, 2.9)
		ok(p.linhas.pecas.values().all(func(n: Node3D) -> bool: return not venda.has_point(Vector2(n.position.x, n.position.z))) and (p.sem_vaca or not venda.has_point(Vector2(p._curral.position.x, p._curral.position.z))), "nada fica dentro da venda, que mudou de lugar")
		var feitos := p.potes_feitos
		await passos(30.0 if "fabrica" in d.tem else 0.2)
		ok(not "fabrica" in d.tem or p.potes_feitos > feitos, "a fábrica continua fazendo potes (%d)" % (p.potes_feitos - feitos))
		p.tempo += 1.0
		p.free()
		ok(FileAccess.get_file_as_bytes(Guardado.arquivo_da_039()) == bytes and FileAccess.file_exists(Guardado.arquivo()) and Guardado.ler().dinheiro >= 0.0, "o arquivo da 0.39.0 fica como estava, e o novo foi gravado")
	DirAccess.remove_absolute(Guardado.arquivo_da_039())
	for fim: String in ["", ".copia", ".antes"]:
		DirAccess.remove_absolute(Guardado.arquivo() + fim)


func _prototipo() -> void:
	print("Protótipo dos 15 minutos")
	await novo_mundo()
	var cenas := []
	var de_antes := Rede.abrir_cena
	var relogio := Rede.relogio
	Rede.abrir_cena = func(c: String) -> void: cenas.append(c)
	m.hud.continuar()
	await passos(1)
	var saldo := Partida.saldo
	m.hud.abrir_menu()
	m.hud._t_modo.pressed.emit()
	var b := m.hud._modos.get_child(0) as Button
	ok(b != null and b.text == "JOGAR", "o menu começa pelo jogo, antes dos dois modos")
	b.pressed.emit()
	ok(await _ate(func() -> bool: return not cenas.is_empty(), 5.0) and cenas == ["res://prototipo/jogo.tscn"], "o botão abre o protótipo")
	ok(Rede.no_prototipo and not Rede.ligada() and m._apagada and FileAccess.file_exists(Salvo.arquivo), "com a fazenda guardada, sem gravar por cima, e a rede parada")
	m.free()
	var p := Prototipo.new()
	ok(p.ceu is CeuMelhorado, "o começo do jogo usa o mesmo céu da fábrica")
	p.robo = true
	add_child(p)
	await passos(0.2)
	ok(Rede.relogio == relogio, "o protótipo não mexe no relógio do jogo")
	perto(Partida.hora(), 8.5, 0.1, "o dia do teste começa de manhã, seja qual for a hora da fazenda")
	p.leite = 5.0
	p.alvo = "venda"
	p.usar()
	ok(p.dinheiro == 5.0 and p.vendido == 5.0 and Partida.saldo == saldo and Partida.faturamento == 0.0, "o dinheiro do teste não é o da fazenda")
	ok(not Partida.jogando, "e a fazenda não anda nem manda sinal enquanto o teste está aberto")
	p.sair()
	ok(cenas == ["res://prototipo/jogo.tscn", "res://principal.tscn"] and not Rede.no_prototipo and not Rede.entrada and not Rede.direto, "sair abre o menu, e ele não volta sozinho para o jogo")
	p.free()
	await get_tree().process_frame
	ok(Partida.hora_do_teste < 0.0, "e o sol volta a ser o do servidor")
	get_tree().paused = true      # aberto pela tela de início, que para o jogo
	get_viewport().disable_3d = true      # ou pelo menu, no meio da fazenda, que desliga a imagem
	p = Prototipo.new()
	p.process_mode = Node.PROCESS_MODE_PAUSABLE      # como na cena de verdade: aqui ele herdaria o modo do teste, que nunca para
	add_child(p)
	await passos(0.2)
	var comecar := p.telas._janela.find_children("*", "Button", true, false).filter(func(x: Button) -> bool: return x.text == "Começar")
	ok(not get_tree().paused and comecar.size() == 1 and comecar[0].can_process() and p.telas._meta.text != "", "aberto pela tela de início, o teste não fica parado")
	ok(not get_viewport().disable_3d, "nem sem imagem, aberto pelo menu da fazenda")
	comecar[0].pressed.emit()
	ok(not p.parado, "e o Começar começa")
	p.free()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# o progresso salvo
	p = Prototipo.new()
	add_child(p)
	p.telas.fechar()
	p.loja_aberta = true
	for id: String in ["mao", "balde", "carrinho", "banco", "panela"]:
		p.dinheiro = 1000.0
		ok(p.comprar(id), "compra: " + id)
	p.dinheiro = 77.5
	p.vendido = 300.0
	p.tempo = 321.0
	p.cargas = {"leite": 12.0}
	p.na_caixa.assign(p.e2.potes_de(2, 1, 0.1, false))
	p.no_balcao.assign(p.e2.potes_de(1, 0, 0.0, false))
	p.na_panela = 10.0
	p.jogador.position = Vector3(4, 0.1, -30)
	p._curral.position = Vector3(10, 0, -20)
	p.pegar("corda")
	p.soltar_vaca()
	p.jogador.position = Vector3(6, 0.1, -10)
	p._levar_vaca()
	var foto := Guardado.fotografar(p)
	p.free()      # fechar a janela salva
	p = Prototipo.new()
	add_child(p)
	var volta := Guardado.fotografar(p)
	ok(not p.parado and p.telas._qual == "", "quem volta cai direto no jogo, sem nenhuma tela")
	var difere := foto.keys().filter(func(k: String) -> bool: return str(foto[k]) != str(volta[k]))
	ok(difere.is_empty(), "e tudo está como ficou %s" % str(difere))
	ok(p.vaca_em().is_equal_approx(Vector3(10, 0, -20)) and not p.movendo, "a vaca que estava na corda volta para o lugar dela")
	ok(p._panela != null and p._maquina == null and p.telas._faixa.visible == false, "o que foi comprado está no lugar, sem repetir a festa")
	var esquecidas := []
	for v: Dictionary in p.get_script().get_script_property_list():
		if v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and v.type in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_DICTIONARY, TYPE_ARRAY] \
				and not str(v.name).begins_with("_") and not v.name in Guardado.CAMPOS + ["tem", "leite", "potes", "potes_balcao", "parado", "robo", "alvo", "ritmo", "movendo", "levando", "pondo", "segurando", "cabe_aqui", "quer_correr", "pega_ja", "preparando", "direto", "livre", "cego"]:
			esquecidas.append(v.name)
	for parte: String in Guardado.PARTES:
		for v: Dictionary in p.get(parte).get_script().get_script_property_list():
			if v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and v.type in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_DICTIONARY, TYPE_ARRAY] \
					and not str(v.name).begins_with("_") and not v.name in Guardado.PARTES[parte] + ["pecas", "corpos", "linhas", "vacas", "rota", "moendo", "prensando", "carregando", "mudancas", "custo_da_mudanca"]:
				esquecidas.append(parte + "." + v.name)
	ok(esquecidas.is_empty(), "nenhuma variável do começo ficou fora do salvamento %s" % str(esquecidas))
	p.dinheiro = 5000.0
	p.tem.panelao = true
	p.comprar("ordenhadeira")
	p.free()
	p = Prototipo.new()
	add_child(p)
	ok(p.telas._qual == "ingrediente" and p._maquina != null, "quem fechou antes de escolher o ingrediente volta para a escolha")
	p.escolher("ovo")
	p.free()
	var arq := FileAccess.open(Guardado.arquivo(), FileAccess.WRITE)
	arq.store_string("estragado")
	arq.close()
	ok("ordenhadeira" in Guardado.ler().get("tem", []), "com o arquivo estragado, vale a cópia")
	Guardado.apagar()
	ok(Guardado.ler().is_empty() and FileAccess.file_exists(Guardado.arquivo() + ".antes"), "recomeçar guarda o de antes à parte")

	await _comeco_fabrica()

	# onde o jogo abre
	await novo_mundo()
	var modos_de_antes := [Rede.com_modos, Rede.modo, Rede.comeco_de]
	Rede.comeco_de = ""
	Rede.com_modos = true
	Rede.modo = "livre"
	Partida.tempo = 60.0
	Partida.faturamento = 0.0
	ok(Rede.destino() == "comeco", "quem não faturou nada começa pelo começo")
	Partida.faturamento = 500.0
	ok(Rede.destino() == "livre", "quem já tem uma fazenda cai nela")
	Rede.comeco_de = Rede.jogador()
	ok(Rede.destino() == "comeco", "quem jogou o começo por último volta para ele")
	m.hud.continuar()
	ok(Rede.comeco_de == "" and Rede.destino() == "livre", "e quem abriu a fazenda depois volta para ela")
	Rede.com_modos = modos_de_antes[0]
	Rede.modo = modos_de_antes[1]
	Rede.comeco_de = modos_de_antes[2]
	cenas.clear()
	Partida.faturamento = 0.0
	Partida.jogando = false
	Rede.entrada = true
	m.hud.mostrar_tela(Hud.INICIO, "", "Continuar")
	m.hud._entrada.visible = true
	ok(await _ate(func() -> bool: return not cenas.is_empty(), 8.0) and cenas == ["res://prototipo/jogo.tscn"] and not Rede.entrada, "ao abrir, o jogo cai no começo sem ninguém clicar")
	Rede.no_prototipo = false
	Rede.comeco_de = ""
	m.free()
	Rede.abrir_cena = de_antes
	Rede.direto = false
