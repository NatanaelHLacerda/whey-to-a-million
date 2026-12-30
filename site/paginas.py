"""As páginas do site. Tudo que vem de fora passa por e(), que tira o poder de código do texto."""
import os
import time
from datetime import datetime
from html import escape as e
from urllib.parse import quote

import conta
import loja

VERSAO, NOVIDADES, MARCA = {}, [], {}
MESES = "janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro".split()
AVISOS = {"cupom": "Cupom aceito. O jogo é seu: já pode baixar.",
          "devolver": "Devolução pedida. O dinheiro volta pela mesma conta que pagou o Pix.", "simular": "Pagamento de teste confirmado."}


def est(caminho):
    c = "/estatico/" + caminho
    return f"{c}?v={MARCA.get(c, '')}"


def reais(v):
    return f"R$ {float(v):.2f}".replace(".", ",")


def mb(n):
    return f"{n / 1_000_000:.0f} MB"


def dia(t, hora=False):
    d = datetime.fromtimestamp(int(t), loja.BRASILIA)
    return f"{d.day} de {MESES[d.month - 1]} de {d.year}" + (f", {d:%H:%M}" if hora else "")


def foto(nome, texto, larg=1280, alt=720, logo=False):
    return f'<img src="{est("img/" + nome + ".webp")}" alt="{e(texto)}" width="{larg}" height="{alt}"' + ('>' if logo else ' loading="lazy">')


def pagina(titulo, corpo, onde="", descricao="Jogo de fazenda em primeira pessoa: comece com uma vaca, monte a sua fábrica de whey e bata o seu tempo até o primeiro milhão."):
    menu = "".join(f'<a href="{u}"{" aria-current=page" if u == onde else ""}>{t}</a>' for u, t in (("/novidades", "Novidades"), ("/baixar", "Baixar"), ("/ajuda", "Ajuda"), *([("/conta", "Conta")] if conta.ligada() else [])))
    vendedor, contato = os.environ.get("VENDEDOR", ""), os.environ.get("CONTATO", "")
    quem = (f"<p>{e(vendedor)}</p>" if vendedor else "") + (f'<p>Contato: <a href="mailto:{e(contato)}">{e(contato)}</a></p>' if contato else "")
    return f"""<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{e(titulo)}</title><meta name="description" content="{e(descricao)}"><meta name="theme-color" content="#f6eedb">
<link rel="icon" href="{est('img/vaca.svg')}"><link rel="preload" href="{est('fontes/bowlby-one-latin-400-normal.woff2')}" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="{est('estilo.css')}"><script src="{est('site.js')}" defer></script></head><body>
<a class="pular" href="#conteudo">Pular para o conteúdo</a>
<header class="topo"><a class="marca" href="/"><img src="{est('img/vaca.svg')}" alt="" width="44" height="44">Whey to a Million</a><nav aria-label="Páginas">{menu}</nav><a class="botao pequeno" href="/comprar">Comprar</a></header>
<main id="conteudo">{corpo}</main>
<footer class="pe"><div><a href="/termos">Termos de uso</a><a href="/privacidade">Privacidade</a><a href="/ajuda">Ajuda</a></div>{quem}<p>Jogo independente, em beta. Whey to a Million é uma obra de ficção.</p></footer>
</body></html>"""


def recado(titulo, texto):
    return pagina(titulo, f'<section class="folha"><h1>{e(titulo)}</h1><p>{e(texto)}</p><p><a class="botao" href="/">Voltar para o começo</a></p></section>')


MANCHA = '<svg width="0" height="0" aria-hidden="true" focusable="false"><clipPath id="mancha" clipPathUnits="objectBoundingBox"><path d="M.07.33C.12.13.3.1.42.07.6.02.76-.01.88.1c.13.11.13.3.09.43-.03.1.03.2-.05.31-.1.14-.27.12-.4.13-.14.01-.24.05-.36-.03C.04.86.02.74.04.62.05.52.04.43.07.33z"/></clipPath></svg>'


def _compre():
    if not loja.aberta():
        return '<p class="nota">A venda ainda não abriu. Já tem um cupom? <a href="/baixar">Baixe aqui</a>.</p>'
    return f"""<div class="baixe"><a class="botao grande" href="/comprar">Comprar por {reais(loja.preco())}</a><a class="botao grande claro" href="/baixar">Tenho um cupom</a></div>
<p class="nota">Pagamento único, por Pix. Para Windows e Linux. O download abre assim que o pagamento é aprovado.</p>"""


def _botoes():
    l = VERSAO.get("lancador")
    if not l:
        return '<p class="nota">A versão de hoje está sendo preparada. Volte em alguns minutos.</p>'
    return f"""<div class="baixe"><a class="botao grande" data-sistema="windows" href="/baixar/windows">Baixar para Windows</a><a class="botao grande claro" data-sistema="linux" href="/baixar/linux">Baixar para Ubuntu</a></div>
<p class="nota">Versão {e(VERSAO["versao"])}. Windows {mb(l["windows"]["tamanho"])}, Ubuntu {mb(l["linux"]["tamanho"])}.{' Fedora, Arch ou outro Linux: <a href="/baixar/outro">baixe sem instalador</a>.' if "outro" in l else ""}</p>"""


def inicio():
    nova = NOVIDADES[0] if NOVIDADES else None
    passos = [("Ordenhe", "A vaca já vem com a plataforma. O leite sai pelo tubo."), ("Ligue os tubos", "Cada máquina tem um bocal certo. Sem encaixe, nada anda."),
              ("Faça o whey", "A máquina enche os potes e a embaladora fecha."), ("Despache", "A esteira empilha tudo no caminhão. Ele sai e você recebe.")]
    patentes = [("Bronze", "Casa de roça, paiol de tábua e cerca de arame", "Onde tudo começa: casa de roça, paiol de tábua e cerca de arame."),
                ("Prata", "Casa com varanda, celeiro branco e cerca de tábua", "$ 1 milhão. Casa com varanda, celeiro branco e cerca de tábua."),
                ("Ouro", "Casarão, laticínio com dois silos e cerca de muro", "$ 3 milhões. Casarão, laticínio com dois silos e cerca de muro."),
                ("Diamante", "Casarão de dois andares e fábrica acesa à noite", "$ 10 milhões. Casarão de dois andares, fábrica e estrada asfaltada.")]
    corpo = f"""{MANCHA}<section class="abre"><div class="diz"><h1>Comece com uma vaca. Fature um milhão.</h1>
<p>Um jogo de fazenda em primeira pessoa. O latão, a caixa-d'água e a roda do trator viram máquinas. Você ordenha, liga os tubos, monta a sua fábrica de whey do tamanho que quiser e enche o caminhão.</p>{_compre()}</div>
<div class="janela"><div class="furo">{foto("fabrica", "A fábrica de whey por dentro do jogo: latão, caixa-d'água e barracão de tábua ligados por tubos azuis", logo=True)}</div>
<div class="brinco"><span>beta</span><b>{e(VERSAO.get("versao", "em breve"))}</b></div></div></section>
<section class="cano"><h2>Do pasto ao caminhão</h2><ol>{"".join(f"<li><h3>{t}</h3><p>{d}</p></li>" for t, d in passos)}</ol></section>
<section class="par"><div>{foto("visita", "Personagens de vários jogadores conversando em uma fazenda")}</div><div><h2>Visite a fazenda dos outros</h2><p>Aperte V e escolha uma fazenda da lista. Vocês se veem como personagens e conversam por voz quando estão a até 10 metros.</p><p>A visita só anda e olha. Ninguém mexe no que é seu.</p></div></section>
<section class="patentes"><h2>Suba de patente e mude a fazenda</h2><p>A cerca, o portão, a casa e o celeiro mudam em toda patente. É o mesmo lugar, crescendo com você.</p><ol>{"".join(f"<li>{foto(n.lower(), t, 800, 600)}<h3>{n}</h3><p>{d}</p></li>" for n, t, d in patentes)}</ol><p>No caminho há 16 missões, e cada uma deixa um enfeite. O cronômetro corre até o milhão, e os mais rápidos entram no ranking mundial.</p></section>
<section class="gente"><h2>Fazendas para visitar</h2><div id="fazendas" data-vazio="Nenhuma fazenda ainda."><p>Procurando fazendas...</p></div></section>
<section class="chama"><img src="{est('img/vale.svg')}" alt="" width="104" height="91"><div><h2>Dê o jogo de presente</h2><p>Você compra um cupom e manda para quem quiser. A pessoa digita aqui no site e baixa sem pagar.</p></div><a class="botao" href="/comprar?para=presente">Comprar para presente</a></section>"""
    if nova:
        corpo += f'<section class="folha"><h2>O que mudou na {e(nova["versao"])}</h2><ul>{"".join(f"<li>{e(i)}</li>" for i in nova["itens"])}</ul><p><a href="/novidades">Ver todas as versões</a></p></section>'
    return pagina("Whey to a Million: monte a sua fábrica de whey", corpo, "/")


def _campo(rotulo):
    return f"""<form method="post" action="/baixar/codigo" class="linha"><label for="codigo">{rotulo}</label><input id="codigo" name="codigo" required maxlength="24" autocomplete="off" autocapitalize="characters" spellcheck="false" placeholder="ABCD-2345-EFGH-6789"><button class="botao">Usar cupom</button></form>"""


def _entre():
    return 'Entre com o seu usuário e a sua senha e clique em Jogar. Se ainda não tem conta, <a href="/criar-conta">crie aqui</a>.' if conta.ligada() else "Cole o seu cupom e clique em Jogar."


def baixar(meu, aviso="", ruim=False):
    """Com um cupom que vale, os botões de baixar. Sem ele, o campo para digitar."""
    recado_ = _aviso(aviso if ruim else AVISOS.get(aviso, ""), ruim)
    cs, l = meu["chaves"], VERSAO.get("lancador", {})
    if cs:
        corpo = f"""<section class="folha" id="conta"><div class="conta"><h1>O jogo é seu</h1><form method="post" action="/baixar/sair"><button class="liga">Sair</button></form></div>{recado_}{_botoes()}
{"".join(_codigo("cupom" if len(cs) == 1 else f"cupom{i}", "O seu cupom", c.get("mostra", c["n"])) for i, c in enumerate(cs))}
<p>{"O cupom fica guardado na sua conta. Se o lançador pedir, cole este." if conta.ligada() else "O lançador pede este cupom na primeira vez."} Ele também serve para instalar de novo ou em outro computador seu. <b>Guarde em um lugar seguro e não mostre para ninguém.</b></p></section>
<section class="duas"><div><h2>No Windows</h2><ol><li>Abra o arquivo baixado e clique em Instalar. Não pede senha.</li><li>Se aparecer “O Windows protegeu o computador”, clique em Mais informações e depois em Executar assim mesmo. O aviso aparece porque o instalador é novo e ainda não tem assinatura digital.</li><li>O lançador abre sozinho. {_entre()}</li><li>Depois, é só clicar na vaquinha do menu Iniciar.</li></ol><p><b>Para desinstalar:</b> Configurações, Aplicativos, Whey to a Million. Ou o botão Desinstalar do lançador.</p></div>
<div><h2>No Ubuntu</h2><ol><li>Abra o arquivo baixado com dois cliques e clique em Instalar. O Ubuntu avisa que o pacote é de terceiros e pede a senha do computador.</li><li>Em Mostrar aplicativos, abra a vaquinha.</li><li>{_entre()}</li></ol><p><b>Para desinstalar:</b> o botão Desinstalar do lançador.</p><p>Serve também para Debian e Mint.</p></div></section>"""
    else:
        espera = any(p["estado"] == "aberto" for p in meu["pedidos"])
        corpo = f"""<section class="folha" id="entrar"><h1>Baixar o jogo</h1>{recado_}{'<p class="aviso">Você tem um Pix esperando pagamento. <a href="/comprar">Ver o Pix</a>.</p>' if espera else ''}
{_campo("Digite o seu cupom")}
<p class="nota">Quem compra recebe o cupom aqui no site, assim que o Pix é aprovado. Quem ganhou o jogo recebe o cupom de quem deu o presente.</p>
<p>Ainda não tem o jogo? <a href="/comprar">Compre por {reais(loja.preco())}</a>.</p></section>"""
    feitos = [p for p in meu["pedidos"] if p["estado"] in ("pago", "devolvido")]
    if feitos:
        corpo += '<section class="folha"><h2>As suas compras</h2>' + "".join(map(_compra, feitos)) + "</section>"
    if cs:
        corpo += f'<section class="folha"><details><summary>Tenho outro cupom</summary>{_campo("Digite o cupom")}</details></section>'
    somas = "".join(f"<dt>{t}</dt><dd><code>{e(l[k]['sha256'])}</code></dd>" for k, t in (("windows", "Windows"), ("linux", "Ubuntu"), ("outro", "Outro Linux")) if k in l)
    corpo += _precisa() + (f'<section class="folha"><details><summary>Conferir o arquivo (SHA-256)</summary><dl>{somas}</dl></details></section>' if somas and cs else "")
    return pagina("Baixar Whey to a Million", corpo, "/baixar")


def _precisa():
    return """<section class="folha"><h2>O computador precisa ter</h2><ul><li>Windows 10 ou mais novo, ou Linux, de 64 bits.</li><li>Placa de vídeo com OpenGL 3.3. A maioria dos computadores dos últimos 10 anos tem.</li><li>Cerca de 300 MB livres.</li><li>Internet para instalar, atualizar, visitar fazendas e entrar no ranking. A partida funciona sem internet.</li></ul></section>"""


def _codigo(id_, nome, n):
    return f'<label for="{id_}">{nome}</label><div class="linha guarda"><input id="{id_}" readonly value="{loja.bonito(n)}"><button class="botao" type="button" data-copia="{id_}">Copiar</button></div>'


def novidades():
    c = "".join(f'<article><h2>{e(n["versao"])}</h2><p class="nota">{dia(datetime.fromisoformat(n["data"] + "T12:00:00-03:00").timestamp())}</p><ul>{"".join(f"<li>{e(i)}</li>" for i in n["itens"])}</ul></article>' for n in NOVIDADES)
    return pagina("Novidades de Whey to a Million", f'<section class="folha"><h1>Novidades</h1><p>O que entrou em cada versão do beta.</p>{c}</section>', "/novidades")


# ------------------------------------------------------------------ comprar

def _aviso(texto, ruim=False):
    return f'<p class="aviso{" ruim" if ruim else ""}" role="{"alert" if ruim else "status"}">{e(texto)}</p>' if texto else ""


def comprar(pedido, antes, erro="", entre=False):
    corpo = f"""<section class="folha compre"><img src="{est('img/vaca.svg')}" alt="" width="112" height="112"><h1>Comprar o jogo</h1>
<p class="preco"><b>{reais(loja.preco())}</b> uma vez só</p><p>Vale para Windows e Linux e inclui as atualizações. Não há mensalidade nem nada à venda dentro do jogo.</p>{_aviso(erro, True)}"""
    if loja.em_teste():
        corpo += '<p class="aviso">A loja está em modo de teste. Nenhum pagamento aqui é de verdade, e a compra de teste não libera o arquivo do jogo.</p>'
    if pedido:
        corpo += _pix(pedido)
    elif loja.aberta() and entre:
        volta = "/comprar?para=presente" if antes.get("tipo") == "presente" else "/comprar"
        corpo += f'<p>A compra fica guardada na sua conta, e você não perde o cupom.</p><div class="baixe"><a class="botao grande" href="/criar-conta?volta={quote(volta, "")}">Criar conta</a><a class="botao grande claro" href="/entrar?volta={quote(volta, "")}">Já tenho conta</a></div>'
    elif loja.aberta():
        corpo += _ficha(antes)
    else:
        corpo += '<p class="aviso">A venda ainda não abriu.</p><p>Já tem um cupom? <a href="/baixar">Use aqui</a>.</p>'
    return pagina("Comprar Whey to a Million", corpo + "</section>" + ("" if pedido else _precisa()), "/comprar")


def _ficha(d):
    presente = d.get("tipo") == "presente"
    return f"""<form method="post" action="/comprar" class="ficha"><fieldset class="para"><legend>Para quem é?</legend>
<label class="caixa"><input type="radio" name="tipo" value="jogo"{"" if presente else " checked"}><span><b>Para mim</b>Você recebe o seu cupom e baixa na hora.</span></label>
<label class="caixa"><input type="radio" name="tipo" value="presente"{" checked" if presente else ""}><span><b>Para presente</b>Você recebe um cupom para mandar a quem quiser. Serve uma vez.</span></label></fieldset>
<label for="nome">Nome completo de quem vai pagar</label><input id="nome" name="nome" required maxlength="100" autocomplete="name" value="{e(d.get("nome", "")[:100])}">
<label for="cpf">CPF de quem vai pagar</label><input id="cpf" name="cpf" required maxlength="14" inputmode="numeric" autocomplete="off" placeholder="000.000.000-00">
<p class="nota">O nome e o CPF vão para o Asaas, a instituição que recebe o Pix. O site não guarda nenhum dos dois.</p>
<label class="caixa"><input type="checkbox" name="aceito" value="sim" required><span>Tenho 18 anos ou mais, ou sou o responsável por quem joga, e aceito os <a href="/termos">termos</a>.</span></label>
<button class="botao grande">Gerar Pix de {reais(loja.preco())}</button></form>"""


def _pix(p):
    return f"""<div class="pix" id="pix"><img src="data:image/png;base64,{e(p["qr"])}" alt="QR Code do Pix" width="240" height="240"><div><h2>Pague {reais(p["valor"])} com Pix</h2><ol><li>Abra o aplicativo do seu banco e escolha pagar com Pix.</li><li>Aponte a câmera para o QR Code ou cole o código abaixo.</li><li>Espere nesta página. {"O cupom do presente" if p["tipo"] == "presente" else "O download"} aparece sozinho quando o pagamento chegar.</li></ol></div></div>
<label for="copia">Pix copia e cola</label><div class="linha"><textarea id="copia" readonly rows="3">{e(p["copia"])}</textarea><button class="botao" type="button" data-copia="copia">Copiar</button></div>
<p id="espera" role="status">Esperando o pagamento...</p>""" + ('<form method="post" action="/comprar/simular"><button class="botao claro">Simular o pagamento (modo de teste)</button></form>' if p["teste"] else "") + """
<form method="post" action="/comprar/cancelar"><button class="liga">Cancelar este Pix e escolher de novo</button></form>"""


def _compra(p):
    presente = p["tipo"] == "presente"
    c = f'<article class="compra"><p><b>{"Presente" if presente else "Jogo"}, {reais(p["valor"])}</b>, {dia(p["pago_em"])}. {"Dinheiro devolvido." if p["estado"] == "devolvido" else "Pago."}{" Compra de teste." if p["teste"] else ""}</p>'
    if p["estado"] == "pago":
        if presente:
            c += "<p>Este cupom já foi usado. O jogo é de quem ganhou.</p>" if p["usado"] else _codigo("presente" + p["n"][:4], "Cupom do presente", p["n"]) + "<p>Mande este cupom para quem vai ganhar o jogo. A pessoa entra neste site, clica em Baixar e digita o cupom. Guarde uma cópia até ele ser usado.</p>"
        if loja.pode_devolver(p):
            c += f"""<details><summary>Desistir da compra</summary><form method="post" action="/baixar/devolver"><input type="hidden" name="n" value="{p["n"]}"><p>Você pode desistir até {dia(int(p["pago_em"]) + loja.ARREPENDER, True)}. O valor inteiro volta para a conta que pagou, e o cupom deixa de valer na hora{", mesmo que alguém já tenha usado" if presente else ""}.</p><label class="caixa"><input type="checkbox" name="certeza" value="sim" required><span>Quero o dinheiro de volta.</span></label><button class="botao claro">Devolver o dinheiro</button></form></details>"""
    return c + "</article>"


# ------------------------------------------------------------------ conta

def _senha(nome, rotulo, nova):
    return f'<label for="{nome}">{rotulo}</label><input id="{nome}" name="{nome}" type="password" required maxlength="{conta.SENHA_MAX}" {f"""minlength="{conta.SENHA_MIN}" autocomplete="new-password\"""" if nova else 'autocomplete="current-password"'}>'


def _usuario(usuario):
    return f'<label for="usuario">Nome de usuário</label><input id="usuario" name="usuario" required maxlength="20" autocomplete="username" autocapitalize="none" spellcheck="false" value="{e(usuario)}">'


def entrar(criar=False, usuario="", erro="", volta=""):
    volta = volta if volta in conta.VOLTAS and volta != "/conta" else ""
    outra = f"?volta={quote(volta, '')}" if volta else ""
    onde, titulo = ("/criar-conta", "Criar conta") if criar else ("/entrar", "Entrar")
    diz = "A conta guarda as suas compras, os seus cupons e a sua partida. Não pedimos e-mail." if criar else "Use o mesmo nome de usuário e a mesma senha do lançador."
    dica = f'<p class="nota">Nome de usuário: de 3 a 20 letras sem acento e números. Não use o seu nome completo nem o seu e-mail.<br>Senha: {conta.SENHA_MIN} letras ou mais. É melhor não repetir a de outro site.</p>' if criar else ""
    caixa = '<label class="caixa"><input type="checkbox" name="aceito" value="sim" required><span>Tenho 18 anos ou mais, ou sou o responsável por quem joga, e aceito os <a href="/termos">termos</a> e a <a href="/privacidade">privacidade</a>.</span></label>' if criar else ""
    pe = f'Já tem conta? <a href="/entrar{outra}">Entre</a>.' if criar else f'Ainda não tem conta? <a href="/criar-conta{outra}">Crie a sua</a>. <a href="/entrar/senha">Esqueci a senha</a>.'
    return pagina(f"{titulo}: Whey to a Million", f"""<section class="folha"><h1>{titulo}</h1><p>{diz}</p>{_aviso(erro, True)}
<form method="post" action="{onde}" class="ficha"><input type="hidden" name="volta" value="{e(volta)}">{_usuario(usuario)}{_senha("senha", "Senha", criar)}{dica}
{caixa}<button class="botao grande">{titulo}</button></form><p>{pe}</p></section>""", "/conta")


def esqueci(usuario="", erro=""):
    contato = os.environ.get("CONTATO", "")
    return pagina("Esqueci a senha: Whey to a Million", f"""<section class="folha"><h1>Esqueci a senha</h1><p>Use o código de recuperação que apareceu quando você criou a conta ou trocou a senha.</p>{_aviso(erro, True)}
<form method="post" action="/entrar/senha" class="ficha">{_usuario(usuario)}<label for="codigo">Código de recuperação</label><input id="codigo" name="codigo" required maxlength="40" autocomplete="off" autocapitalize="characters" spellcheck="false" placeholder="CONTA-ABCD-2345-EFGH-6789">{_senha("senha", "Senha nova", True)}
<p class="nota">Por segurança, todos os computadores e navegadores saem da conta. Depois, é só entrar de novo com a senha nova.</p><button class="botao grande">Trocar a senha</button></form>
<p class="nota">Sem o código, não dá para recuperar a conta: não temos o seu e-mail para confirmar que é você. O cupom do jogo continua valendo no lançador.{f" Dúvidas: {e(contato)}." if contato else ""}</p></section>""", "/conta")


def guarde(codigo, titulo, volta="/conta"):
    """Mostrado uma vez só: o banco guarda o código embaralhado."""
    return pagina(f"{titulo}: Whey to a Million", f"""<section class="folha"><h1>{titulo}</h1><p>Guarde este código. Se você esquecer a senha, só ele devolve a sua conta.</p>
<label for="recuperar">Código de recuperação</label><div class="linha guarda"><input id="recuperar" readonly value="{e(codigo)}"><button class="botao" type="button" data-copia="recuperar">Copiar</button></div>
<p class="aviso">Ele aparece só agora. Anote em um lugar seguro e não mostre para ninguém.</p><p><a class="botao grande" href="{e(volta)}">Já guardei, continuar</a></p></section>""", "/conta")


def _computadores(eu):
    cs = conta.computadores(eu)
    if not cs:
        return '<p>Nenhum ainda. Abra o lançador do jogo e entre com o seu usuário e a sua senha. Se ele não tiver o botão Entrar na conta, <a href="/baixar">baixe o instalador novo</a>.</p>'
    return "".join(f"""<article class="compra"><p><b>{e(a["computador"])}</b>, desde {dia(a["criado"])}</p><form method="post" action="/conta/desconectar"><input type="hidden" name="n" value="{e(a["n"])}"><button class="liga">Desconectar</button></form></article>""" for a in cs) + '<p class="nota">Um computador desconectado perde o acesso em até 1 minuto. A partida salva nele não é apagada.</p>'


def minha_conta(eu, meu, aviso="", ruim=False):
    n = len(meu["chaves"])
    jogo = f'<p>{"O seu cupom está guardado" if n == 1 else f"Os seus {n} cupons estão guardados"} aqui.</p><p><a class="botao" href="/baixar">Baixar o jogo e ver os cupons</a></p>' if n else '<p>Esta conta ainda não tem o jogo.</p><div class="baixe"><a class="botao" href="/comprar">Comprar</a><a class="botao claro" href="/baixar">Tenho um cupom</a></div>'
    return pagina("Minha conta: Whey to a Million", f"""<section class="folha" id="conta"><div class="conta"><h1>Minha conta</h1><form method="post" action="/conta/sair"><button class="liga">Sair</button></form></div>{_aviso(aviso, True) if ruim else ""}
<p><b>{e(eu["email"])}</b></p><p class="nota">Conta criada em {dia(eu["criada"])}.</p>{jogo}</section>
<section class="folha"><h2>Computadores conectados</h2>{_computadores(eu)}</section>
<section class="folha"><h2>Segurança e dados</h2><details><summary>Trocar a senha</summary><form method="post" action="/conta/senha" class="ficha">{_senha("atual", "Senha atual", False)}{_senha("senha", "Senha nova", True)}<p class="nota">Os outros navegadores saem da conta. Você recebe um código de recuperação novo, e o antigo deixa de valer.</p><button class="botao claro">Trocar a senha</button></form></details><form method="post" action="/conta/sair-de-todos"><button class="botao claro">Sair de todos os navegadores</button></form><p><a href="/conta/dados">Baixar os meus dados</a></p>
<details><summary>Apagar a conta</summary><form method="post" action="/conta/apagar"><p>O nome de usuário e a conta somem do site, e não dá para desfazer. Anote os seus cupons antes: eles continuam valendo, mas não vão mais aparecer aqui. O registro das compras fica pelo prazo das regras de impostos.</p><p>O nome no ranking, os tempos e a fazenda aberta para visitas também somem. A cópia da partida que está na conta é apagada; a que está no seu computador fica.</p><label class="caixa"><input type="checkbox" name="certeza" value="sim" required><span>Já anotei os cupons e quero apagar a conta.</span></label><button class="botao claro">Apagar a conta</button></form></details></section>""", "/conta")


# ------------------------------------------------------------------ textos

def ajuda():
    contato = os.environ.get("CONTATO", "")
    fale = f" Se passar de 1 hora, escreva para {contato} com o comprovante." if contato else ""
    fale_ = f" Se não resolver, escreva para {contato}." if contato else ""
    qs = [("Quanto custa?", f"{reais(loja.preco())}, uma vez só, por Pix. As atualizações estão incluídas e não há nada à venda dentro do jogo."),
          ("Paguei e o download não abriu.", "O Pix costuma ser aprovado em segundos. Deixe a página do Pix aberta: ela muda sozinha." + fale),
          ("Como uso um cupom?", "Clique em Baixar, digite o cupom e baixe o instalador. " + ("Quem usa o cupom dentro da conta não digita de novo no lançador." if conta.ligada() else "O lançador pede o mesmo cupom uma vez, e depois não pede mais. Se já tem o jogo ou o lançador, cole o cupom direto nele.")),
          ("Troquei de computador. Preciso comprar de novo?", "Não. Entre em Baixar e digite o seu cupom."),
          ("Perdi o meu cupom.", "Ele continua na página Baixar do navegador em que você comprou, por 30 dias." + (f" Se não achar, escreva para {contato} com o comprovante do Pix." if contato else "")),
          *([("Preciso de conta para jogar?", "Sim. Crie aqui no site, sem e-mail, e entre no lançador com o usuário e a senha. Ele só pede uma vez em cada computador, e depois dá para jogar até sem internet. A partida que você já tem continua a mesma."),
             ("Para que serve a conta?", "Ela guarda as compras, os cupons, o nome do ranking e a partida. Crie aqui no site e entre no lançador com o mesmo usuário e a mesma senha: em outro computador, a sua fazenda volta igual."),
             ("O meu lançador não tem o botão Entrar na conta.", "Ele é de uma versão anterior. Entre em Baixar e instale o lançador novo por cima. A sua partida não muda. Depois disso, ele se atualiza sozinho."),
             ("Esqueci a senha da conta.", "Em Conta, clique em Esqueci a senha e use o código de recuperação que apareceu no cadastro. Nós não temos como ver a sua senha." + fale_)] if conta.ligada() else []),
          ("Posso desistir da compra?", "Sim, em até 7 dias. Na página Baixar, em As suas compras, escolha Desistir da compra. O cupom deixa de valer."),
          ("Como o jogo se atualiza?", "Quando sai uma versão nova, o jogo salva a sua partida, para e pede para atualizar. Clique em Atualizar agora: ele baixa a versão nova e abre de novo. O lançador também procura versão nova toda vez que você o abre. Você não precisa baixar nada aqui no site outra vez. Não dá para continuar na versão antiga."),
          ("O lançador não consegue atualizar. E agora?", "Feche o jogo, confira a internet e abra o lançador de novo. Se continuar, clique na engrenagem e em Reparar: ele troca só o que estiver estragado, e a sua fazenda não muda. Sem internet, dá para jogar a versão instalada, a não ser que o jogo já saiba que saiu uma nova."),
          ("Como desinstalo?", "Abra o lançador, clique na engrenagem e em Desinstalar. No Windows, também dá por Configurações, Aplicativos. A sua partida e o cupom ficam guardados no computador, a não ser que você escolha apagar. Desinstalar não cancela a compra: com o mesmo cupom, você instala de novo quando quiser."),
          ("Como desligo a voz?", "No jogo, aperte O. Dá para desligar a voz geral, o seu microfone ou silenciar só uma pessoa."),
          ("Alguém está incomodando.", "Aperte O e silencie a pessoa, ou feche a sua fazenda em V, Minha fazenda." + (f" Se for grave, escreva para {contato}." if contato else "")),
          ("Como apago os meus dados?", "No jogo, aperte ESC, clique em Ranking e dados e depois em Apagar meus dados.")]
    return pagina("Ajuda de Whey to a Million", '<section class="folha"><h1>Ajuda</h1>' + "".join(f"<details><summary>{q}</summary><p>{e(r)}</p></details>" for q, r in qs) + (f'<h2>Fale com a gente</h2><p><a href="mailto:{e(contato)}">{e(contato)}</a></p>' if contato else "") + "</section>", "/ajuda")


def termos():
    vendedor, contato = os.environ.get("VENDEDOR", ""), os.environ.get("CONTATO", "")
    return pagina("Termos de uso", f"""<section class="folha texto"><h1>Termos de uso</h1><p>Valem para o jogo Whey to a Million, o lançador e este site.</p>
<h2>O beta</h2><p>O jogo está em desenvolvimento. Ele pode ter falhas, mudar ou ficar fora do ar. Partidas de uma versão continuam abrindo na seguinte, mas podem sair do ranking.</p>
<h2>Visitas e voz</h2><p>Trate bem quem joga com você. Não é permitido ofender, ameaçar, discriminar, fazer propaganda ou se passar por outra pessoa. Nomes ofensivos podem ser trocados.</p>
<h2>A compra</h2><p>O jogo custa {reais(loja.preco())}, em pagamento único por Pix, que passa pelo Asaas. Só maiores de 18 anos podem comprar. Se quem joga é menor, o responsável faz a compra. O download abre quando o pagamento é aprovado.</p>
<h2>O cupom</h2><p>O cupom é pessoal: serve para você instalar e atualizar o jogo nos seus computadores. Não o publique nem revenda. Cada cupom baixa até {loja.BAIXAR_POR_CHAVE} arquivos grandes por mês, o bastante para umas 15 instalações.</p>
<h2>Presente</h2><p>O cupom de presente custa o mesmo que o jogo, vale para uma pessoa e não tem prazo. Ele é de quem ganhou e não pode ser trocado por dinheiro, fora a desistência em 7 dias de quem comprou.</p>
<h2>Desistência</h2><p>Quem comprou pode desistir em até 7 dias depois do pagamento, sem explicar o motivo, na página Baixar. O valor inteiro volta para a conta que pagou, e o cupom deixa de valer.</p>
<h2>Quem vende</h2><p>{e(vendedor) if vendedor else "A loja ainda não vende de verdade. Os dados do vendedor entram aqui antes da abertura."}{f" Contato: {e(contato)}." if contato else ""}</p>
<p class="nota">Estes termos seguem as leis do Brasil.</p></section>""")


def _privacidade_conta():
    if not conta.ligada():
        return ""
    return """<h2>Na conta</h2><ul><li>O seu nome de usuário, a senha embaralhada, que nem nós conseguimos ler, a data do cadastro, as compras, os cupons, o seu jogador, uma cópia da sua partida e o nome dos computadores que entraram pelo lançador. Ficam guardados até você apagar a conta.</li><li>A conta não pede e-mail, telefone nem nome verdadeiro.</li><li>Em Conta, você baixa os seus dados ou apaga a conta na hora.</li></ul>"""


def privacidade():
    contato = os.environ.get("CONTATO", "")
    return pagina("Privacidade", f"""<section class="folha texto"><h1>Privacidade</h1><p>O jogo e o site guardam o mínimo para funcionar.</p>
<h2>No jogo</h2><ul><li>O nome que você escolheu, os seus tempos no ranking e o que os visitantes veem na sua fazenda. Ela recebe visitas assim que você escolhe um nome.</li><li>Se você puser senha na fazenda, a senha fica embaralhada, e nem nós conseguimos ler. Quem toca a sua campainha aparece para você pelo nome.</li><li>Dados de jogo somados aos de todos, sem o seu nome, só se você aceitar.</li><li>As suas ações no jogo, só se você aceitar: entrar e sair, comprar, mover e vender peças, ligar canos, pegar potes, abrir telas, escolher skills, visitar fazendas, ligar o microfone e as frases prontas do chat. Servem para estudarmos como as pessoas jogam e melhorarmos o jogo. Ficam ligadas a um número, e não ao seu nome, por até 90 dias. Não vendemos nem passamos a ninguém. O jogo é igual para quem não aceita. Para desligar e apagar: tecla O, Registro de ações.</li><li>O mapa da sua fazenda: peças, vacas, skills, faturamento e ritmo de produção. Vai por padrão, para o futuro mentor do jogo aprender e comparar fazendas. Fica guardado com um número, sem o seu nome, por até 180 dias depois do último envio. Para desligar e apagar: tecla O, Mapa da fazenda.</li><li>A voz passa pelo servidor na hora e não é gravada.</li></ul>
<h2>Menores de 18 anos</h2><p>Peça a um responsável para escolher com você o que o jogo pode guardar. O registro de ações e a conversa por voz começam desligados.</p>
<h2>No site</h2><ul><li>Um cookie que lembra as suas compras e cupons por 30 dias neste navegador. Clique em Sair, na página Baixar, para apagar. Não há cookies de propaganda nem de rastreio.</li><li>Das compras: o valor, as datas, a situação e o código. Ficam guardados enquanto o cupom valer e pelo prazo das regras de impostos.</li><li>Um número embaralhado do seu endereço de internet, por 2 dias, para impedir pedidos em massa.</li></ul>
{_privacidade_conta()}<h2>No pagamento</h2><p>O nome e o CPF que você digita vão direto para o Asaas, que recebe o Pix e guarda esses dados conforme as regras dele. O site não guarda nenhum dos dois.</p>
<h2>Onde fica</h2><p>Os servidores são da Amazon Web Services, em São Paulo.</p>
<h2>Os seus direitos</h2><p>Pela Lei Geral de Proteção de Dados, você pode ver, corrigir e apagar os seus dados. No jogo: ESC, Ranking e dados, Apagar meus dados.{f" Ou escreva para {e(contato)}." if contato else ""}</p></section>""")
