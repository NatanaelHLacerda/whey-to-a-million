"""As páginas do site. Tudo que vem de fora passa por e(), que tira o poder de código do texto."""
import os
import time
from datetime import datetime
from html import escape as e

import loja

VERSAO, NOVIDADES, MARCA = {}, [], {}
MESES = "janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro".split()
BENEFICIOS = [("Nome dourado com coroa", "Em cima do seu personagem, para todo mundo ver nas visitas."),
              ("Moldura dourada na lista", "A sua fazenda se destaca para quem procura onde visitar.")]
CHEGANDO = "Placa com o nome da fazenda, cores para a cerca, os telhados e o caminhão, e 6 enfeites."
AVISOS = {"comprar": "Pedido criado. Pague o Pix abaixo para o VIP começar.", "devolver": "Devolução pedida. O dinheiro volta pela mesma conta que pagou o Pix.",
          "resgatar": "Pronto. O VIP agora está neste jogador.", "simular": "Pagamento de teste confirmado."}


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


def codigo(n):
    return "-".join(n[i:i + 4] for i in range(0, len(n), 4))


def foto(nome, texto, larg=1280, alt=720, logo=False):
    return f'<img src="{est("img/" + nome + ".webp")}" alt="{e(texto)}" width="{larg}" height="{alt}"' + ('>' if logo else ' loading="lazy">')


def pagina(titulo, corpo, onde="", descricao="Jogo de fazenda em primeira pessoa: comece com uma vaca, monte a sua fábrica de whey e fature o primeiro milhão. Baixe o beta grátis."):
    menu = "".join(f'<a href="{u}"{" aria-current=page" if u == onde else ""}>{t}</a>' for u, t in (("/novidades", "Novidades"), ("/vip", "VIP"), ("/ajuda", "Ajuda")))
    vendedor, contato = os.environ.get("VENDEDOR", ""), os.environ.get("CONTATO", "")
    quem = (f"<p>{e(vendedor)}</p>" if vendedor else "") + (f'<p>Contato: <a href="mailto:{e(contato)}">{e(contato)}</a></p>' if contato else "")
    return f"""<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{e(titulo)}</title><meta name="description" content="{e(descricao)}"><meta name="theme-color" content="#ffffff">
<link rel="icon" href="{est('img/vaca.svg')}"><link rel="preload" href="{est('fontes/bowlby-one-latin-400-normal.woff2')}" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="{est('estilo.css')}"><script src="{est('site.js')}" defer></script></head><body>
<a class="pular" href="#conteudo">Pular para o conteúdo</a>
<header class="topo"><a class="marca" href="/"><img src="{est('img/vaca.svg')}" alt="" width="44" height="44">Whey to a Million</a><nav aria-label="Páginas">{menu}</nav><a class="botao pequeno" href="/baixar">Baixar</a></header>
<main id="conteudo">{corpo}</main>
<footer class="pe"><div><a href="/termos">Termos de uso</a><a href="/privacidade">Privacidade</a><a href="/ajuda">Ajuda</a></div>{quem}<p>Jogo independente, em beta. Whey to a Million é uma obra de ficção.</p></footer>
</body></html>"""


def recado(titulo, texto):
    return pagina(titulo, f'<section class="folha"><h1>{e(titulo)}</h1><p>{e(texto)}</p><p><a class="botao" href="/">Voltar para o começo</a></p></section>')


MANCHA = '<svg width="0" height="0" aria-hidden="true" focusable="false"><clipPath id="mancha" clipPathUnits="objectBoundingBox"><path d="M.07.33C.12.13.3.1.42.07.6.02.76-.01.88.1c.13.11.13.3.09.43-.03.1.03.2-.05.31-.1.14-.27.12-.4.13-.14.01-.24.05-.36-.03C.04.86.02.74.04.62.05.52.04.43.07.33z"/></clipPath></svg>'


def _botoes():
    l = VERSAO.get("lancador")
    if not l:
        return '<p class="nota">O primeiro beta está sendo preparado. Volte em alguns minutos.</p>'
    return f"""<div class="baixe"><a class="botao grande" data-sistema="windows" href="/baixar/windows">Baixar para Windows</a><a class="botao grande claro" data-sistema="linux" href="/baixar/linux">Baixar para Linux</a></div>
<p class="nota">Grátis durante o beta. Windows {mb(l["windows"]["tamanho"])}, Linux {mb(l["linux"]["tamanho"])}.</p>"""


def inicio():
    nova = NOVIDADES[0] if NOVIDADES else None
    passos = [("Ordenhe", "Prenda a vaca na plataforma. O leite sai pelo tubo."), ("Ligue os tubos", "Cada máquina tem um bocal certo. Sem encaixe, nada anda."),
              ("Faça o whey", "A máquina enche os potes e a embaladora fecha."), ("Despache", "A esteira empilha tudo no caminhão. Ele sai e você recebe.")]
    corpo = f"""{MANCHA}<section class="abre"><div class="diz"><h1>Comece com uma vaca. Fature um milhão.</h1>
<p>Um jogo de fazenda em primeira pessoa. Você ordenha, liga os tubos, monta a sua fábrica de whey do tamanho que quiser e enche o caminhão.</p>{_botoes()}</div>
<div class="janela"><div class="furo">{foto("fabrica", "A fábrica de whey vista por dentro do jogo, com tubos azuis, máquinas e vacas", logo=True)}</div>
<div class="brinco"><span>beta</span><b>{e(VERSAO.get("versao", "em breve"))}</b></div></div></section>
<section class="cano"><h2>Do pasto ao caminhão</h2><ol>{"".join(f"<li><h3>{t}</h3><p>{d}</p></li>" for t, d in passos)}</ol></section>
<section class="par"><div>{foto("visita", "Personagens de vários jogadores conversando em uma fazenda")}</div><div><h2>Visite a fazenda dos outros</h2><p>Aperte V e escolha uma fazenda da lista. Vocês se veem como personagens e conversam por voz quando estão a até 10 metros.</p><p>A visita só anda e olha. Ninguém mexe no que é seu.</p></div></section>
<section class="par vira"><div>{foto("portao", "O portão da fazenda de um milhão, no fim da tarde")}</div><div><h2>Suba de patente e mude a fazenda</h2><p>Bronze, Prata, Ouro e Diamante. No primeiro milhão, a cerca de madeira dá lugar a uma moderna. Depois vêm a sede, o celeiro e a estrada.</p><p>No caminho há 16 missões, e cada uma deixa um enfeite.</p></div></section>
<section class="gente"><h2>Fazendas abertas para visita</h2><div id="fazendas" data-vazio="Nenhuma fazenda aberta agora. Baixe o jogo e abra a primeira."><p>Procurando fazendas...</p></div></section>
<section class="chama"><img src="{est('img/coroa.svg')}" alt="" width="96" height="72"><div><h2>Fazenda VIP</h2><p>Nome dourado com coroa por {reais(loja.preco())} por mês. É só aparência: quem não paga joga igual.</p></div><a class="botao" href="/vip">Ver o VIP</a></section>"""
    if nova:
        corpo += f'<section class="folha"><h2>O que mudou na {e(nova["versao"])}</h2><ul>{"".join(f"<li>{e(i)}</li>" for i in nova["itens"])}</ul><p><a href="/novidades">Ver todas as versões</a></p></section>'
    return pagina("Whey to a Million: monte a sua fábrica de whey", corpo, "/")


def baixar():
    l = VERSAO.get("lancador", {})
    somas = "".join(f"<dt>{t}</dt><dd><code>{e(l[k]['sha256'])}</code></dd>" for k, t in (("windows", "Windows"), ("linux", "Linux")) if k in l)
    corpo = f"""<section class="folha"><h1>Baixar o beta</h1><p>Você baixa o lançador uma vez. Ele instala o jogo e, sempre que sai uma versão nova, atualiza antes de abrir.{f' Versão de hoje: {e(VERSAO["versao"])}.' if VERSAO else ''}</p>{_botoes()}</section>
<section class="duas"><div><h2>No Windows</h2><ol><li>Abra o arquivo baixado e extraia o lançador para uma pasta sua.</li><li>Clique duas vezes na vaquinha.</li><li>Se aparecer “O Windows protegeu o computador”, clique em Mais informações e depois em Executar assim mesmo. O aviso aparece porque o jogo é novo e ainda não tem assinatura digital.</li><li>Clique em Jogar.</li></ol></div>
<div><h2>No Linux</h2><ol><li>Extraia a pasta.</li><li>Clique com o botão direito em <code>WheyToAMillion-Lancador.x86_64</code> e escolha Executar como um programa.</li><li>No lançador, Criar atalho põe a vaquinha no menu do sistema.</li><li>Clique em Jogar.</li></ol></div></section>
<section class="folha"><h2>O computador precisa ter</h2><ul><li>Windows 10 ou mais novo, ou Linux, de 64 bits.</li><li>Placa de vídeo com OpenGL 3.3. A maioria dos computadores dos últimos 10 anos tem.</li><li>Cerca de 300 MB livres.</li><li>Internet para atualizar, visitar fazendas e entrar no ranking. A partida funciona sem internet.</li></ul>
{f'<details><summary>Conferir o arquivo (SHA-256)</summary><dl>{somas}</dl></details>' if somas else ''}</section>"""
    return pagina("Baixar Whey to a Million", corpo, "/baixar")


def novidades():
    c = "".join(f'<article><h2>{e(n["versao"])}</h2><p class="nota">{dia(datetime.fromisoformat(n["data"] + "T12:00:00-03:00").timestamp())}</p><ul>{"".join(f"<li>{e(i)}</li>" for i in n["itens"])}</ul></article>' for n in NOVIDADES)
    return pagina("Novidades de Whey to a Million", f'<section class="folha"><h1>Novidades</h1><p>O que entrou em cada versão do beta.</p>{c}</section>', "/novidades")


# ------------------------------------------------------------------ VIP

def _aviso(texto, ruim=False):
    return f'<p class="aviso{" ruim" if ruim else ""}" role="{"alert" if ruim else "status"}">{e(texto)}</p>' if texto else ""


def vip(eu, pedidos, aviso="", ruim=False, antes=None):
    texto = aviso if ruim else AVISOS.get(aviso, "")
    teste = loja.em_teste()
    dura = "1 dia, só para testar" if teste else "30 dias"
    corpo = f"""<section class="folha vip"><img src="{est('img/coroa.svg')}" alt="" width="128" height="96"><h1>Fazenda VIP</h1>
<p class="preco"><b>{reais(loja.preco())}</b> por mês</p><p>Cada pagamento vale {dura}. Não renova sozinho: quando acabar, você decide se quer de novo.</p>
<ul class="da">{"".join(f"<li><b>{t}</b>{d}</li>" for t, d in BENEFICIOS)}</ul>
<p><b>Chegando nas próximas versões:</b> {CHEGANDO}</p><p>O VIP é só aparência. Não dá dinheiro, velocidade, skill nem lugar no ranking, e nada é sorteado.</p></section>"""
    if teste:
        corpo += '<section class="folha"><p class="aviso">A loja está em modo de teste. Nenhum pagamento aqui é de verdade.</p></section>'
    if not eu:
        corpo += f"""<section class="folha" id="entrar"><h2>Entre com o seu jogador</h2>{_aviso(texto, ruim)}
<p>No jogo, aperte ESC, clique em VIP e depois em Ir para o site. Esta página abre com o seu nome, sem senha.</p>
<form method="post" action="/vip/entrar" class="linha"><label for="codigo">Ou digite o código que aparece no jogo</label><input id="codigo" name="codigo" required maxlength="12" autocomplete="off" autocapitalize="characters" spellcheck="false" placeholder="ABCD-2345"><button class="botao">Entrar</button></form>
<p class="nota">Ainda não tem o jogo? <a href="/baixar">Baixe o beta grátis</a>.</p></section>"""
        return pagina("Fazenda VIP de Whey to a Million", corpo, "/vip")
    t = time.time() if loja.agora is time.time else loja.agora()
    resta = eu["vip"] > t
    corpo += f"""<section class="folha" id="conta">{_aviso(texto, ruim)}<div class="conta"><h2>Olá, {e(eu["nome"])}</h2><form method="post" action="/vip/sair"><button class="liga">Sair</button></form></div>
<p>{f"Você é VIP até <b>{dia(eu['vip'], True)}</b>." if resta else "Você ainda não é VIP."}</p>"""
    aberto = next((p for p in pedidos if p["estado"] == "aberto"), None)
    if aberto:
        corpo += _pix(aberto, teste)
    elif loja.aberta():
        corpo += _comprar(antes or {}, resta)
    else:
        corpo += '<p class="aviso">A loja ainda não está aberta. O seu nome já está certo: volte quando ela abrir.</p>'
    corpo += "</section>"
    feitos = [p for p in pedidos if p["estado"] in ("pago", "devolvido")]
    if feitos:
        corpo += '<section class="folha"><h2>As suas compras</h2><p>Guarde o código de cada compra. Ele leva o VIP para outro computador, então não mostre para ninguém.</p>' + "".join(map(_compra, feitos)) + "</section>"
    corpo += """<section class="folha"><details><summary>Comprei em outro computador</summary><form method="post" action="/vip/resgatar" class="linha"><label for="resgate">Código da compra</label><input id="resgate" name="codigo" required maxlength="24" autocomplete="off" autocapitalize="characters" spellcheck="false" placeholder="XXXX-XXXX-XXXX-XXXX"><button class="botao">Trazer o VIP para cá</button></form><p class="nota">O VIP sai do outro jogador e passa para este.</p></details></section>"""
    return pagina("A sua conta VIP", corpo, "/vip")


def _comprar(d, resta):
    return f"""<h3>{"Somar mais um mês" if resta else "Comprar com Pix"}</h3><form method="post" action="/vip/comprar" class="ficha">
<label for="nome">Nome completo de quem vai pagar</label><input id="nome" name="nome" required maxlength="100" autocomplete="name" value="{e(d.get("nome", "")[:100])}">
<label for="cpf">CPF de quem vai pagar</label><input id="cpf" name="cpf" required maxlength="14" inputmode="numeric" autocomplete="off" placeholder="000.000.000-00">
<p class="nota">O nome e o CPF vão para o Asaas, a instituição que recebe o Pix. O site não guarda nenhum dos dois.</p>
<label class="caixa"><input type="checkbox" name="aceito" value="sim" required><span>Tenho 18 anos ou mais, ou sou o responsável por quem joga, e aceito os <a href="/termos">termos</a>.</span></label>
<button class="botao grande">Gerar Pix de {reais(loja.preco())}</button></form>"""


def _pix(p, teste):
    return f"""<div class="pix" id="pix"><img src="data:image/png;base64,{e(p["qr"])}" alt="QR Code do Pix" width="240" height="240"><div><h3>Pague {reais(p["valor"])} com Pix</h3><ol><li>Abra o aplicativo do seu banco e escolha pagar com Pix.</li><li>Aponte a câmera para o QR Code ou cole o código abaixo.</li><li>Espere nesta página. Ela muda sozinha quando o pagamento chegar.</li></ol></div></div>
<label for="copia">Pix copia e cola</label><div class="linha"><textarea id="copia" readonly rows="3">{e(p["copia"])}</textarea><button class="botao" type="button" id="copiar">Copiar código</button></div>
<p id="espera" role="status">Esperando o pagamento...</p>""" + ('<form method="post" action="/vip/simular"><button class="botao claro">Simular o pagamento (modo de teste)</button></form>' if teste else "")


def _compra(p):
    c = f'<article class="compra"><p><b>{reais(p["valor"])}</b>, {dia(p["pago_em"])}. {"Dinheiro devolvido." if p["estado"] == "devolvido" else "Pago."}{" Compra de teste." if p["teste"] else ""}</p>'
    if p["estado"] == "pago":
        c += f'<p>Código da compra: <code>{codigo(p["n"])}</code></p>'
        if loja.pode_devolver(p):
            c += f"""<details><summary>Desistir da compra</summary><form method="post" action="/vip/devolver"><input type="hidden" name="n" value="{p["n"]}"><p>Você pode desistir até {dia(int(p["pago_em"]) + loja.ARREPENDER, True)}. O valor inteiro volta para a conta que pagou, e o VIP desta compra acaba na hora.</p><label class="caixa"><input type="checkbox" name="certeza" value="sim" required><span>Quero o dinheiro de volta.</span></label><button class="botao claro">Devolver o dinheiro</button></form></details>"""
    return c + "</article>"


# ------------------------------------------------------------------ textos

def ajuda():
    contato = os.environ.get("CONTATO", "")
    qs = [("O jogo é grátis?", "Sim, durante o beta. O VIP é opcional e só muda a aparência."),
          ("Como o jogo se atualiza?", "O lançador procura uma versão nova cada vez que abre. Se houver, ele baixa e depois libera o botão Jogar. A sua partida continua salva."),
          ("O lançador não consegue atualizar. E agora?", "Feche o jogo, confira a internet e abra o lançador de novo. Se você já tem o jogo instalado, dá para jogar mesmo sem internet."),
          ("Paguei e o VIP não apareceu.", "O Pix costuma ser confirmado em segundos. Deixe a página do VIP aberta e, no jogo, abra ESC e VIP. Se passar de 1 hora, escreva para nós com o código do pedido."),
          ("Troquei de computador. Perdi o VIP?", "Não. Entre na página do VIP pelo jogo novo e use Comprei em outro computador, com o código da compra."),
          ("Posso desistir da compra?", "Sim, em até 7 dias. Na página do VIP, em As suas compras, escolha Desistir da compra."),
          ("Como desligo a voz?", "No jogo, aperte O. Dá para desligar a voz geral, o seu microfone ou silenciar só uma pessoa."),
          ("Alguém está incomodando.", "Aperte O e silencie a pessoa, ou feche a sua fazenda em V, Minha fazenda." + (f" Se for grave, escreva para {contato}." if contato else "")),
          ("Como apago os meus dados?", "No jogo, aperte ESC, clique em Ranking e dados e depois em Apagar meus dados.")]
    return pagina("Ajuda de Whey to a Million", '<section class="folha"><h1>Ajuda</h1>' + "".join(f"<details><summary>{q}</summary><p>{e(r)}</p></details>" for q, r in qs) + (f'<h2>Fale com a gente</h2><p><a href="mailto:{e(contato)}">{e(contato)}</a></p>' if contato else "") + "</section>", "/ajuda")


def termos():
    vendedor, contato = os.environ.get("VENDEDOR", ""), os.environ.get("CONTATO", "")
    return pagina("Termos de uso", f"""<section class="folha texto"><h1>Termos de uso</h1><p>Valem para o jogo Whey to a Million, o lançador e este site.</p>
<h2>O beta</h2><p>O jogo está em desenvolvimento. Ele pode ter falhas, mudar ou ficar fora do ar. Partidas de uma versão continuam abrindo na seguinte, mas podem sair do ranking.</p>
<h2>Visitas e voz</h2><p>Trate bem quem joga com você. Não é permitido ofender, ameaçar, discriminar, fazer propaganda ou se passar por outra pessoa. Nomes ofensivos podem ser trocados.</p>
<h2>Fazenda VIP</h2><p>O VIP custa {reais(loja.preco())} e vale {loja.DIAS_VIP} dias por pagamento, sem renovação automática. Pagamentos feitos antes do fim somam {loja.DIAS_VIP} dias. Ele muda só a aparência e não pode ser vendido nem trocado por dinheiro.</p>
<p>O pagamento é por Pix e passa pelo Asaas. Só maiores de 18 anos podem comprar. Se quem joga é menor, o responsável faz a compra.</p>
<h2>Desistência</h2><p>Você pode desistir em até 7 dias depois do pagamento, sem explicar o motivo, na página do VIP. O valor inteiro volta para a conta que pagou.</p>
<h2>Quem vende</h2><p>{e(vendedor) if vendedor else "A loja ainda não vende de verdade. Os dados do vendedor entram aqui antes da abertura."}{f" Contato: {e(contato)}." if contato else ""}</p>
<p class="nota">Estes termos seguem as leis do Brasil.</p></section>""")


def privacidade():
    contato = os.environ.get("CONTATO", "")
    return pagina("Privacidade", f"""<section class="folha texto"><h1>Privacidade</h1><p>O jogo e o site guardam o mínimo para funcionar.</p>
<h2>No jogo</h2><ul><li>O nome que você escolheu, os seus tempos no ranking e, se você abrir a fazenda, o que os visitantes veem nela.</li><li>Dados de jogo somados aos de todos, sem o seu nome, só se você aceitar.</li><li>O mapa da sua fazenda: peças, vacas, skills, faturamento e ritmo de produção. Vai por padrão, para o futuro mentor do jogo aprender e comparar fazendas. Fica guardado com um número, sem o seu nome, por até 180 dias depois do último envio. Para desligar e apagar: tecla O, Mapa da fazenda.</li><li>A voz passa pelo servidor na hora e não é gravada.</li></ul>
<h2>No site</h2><ul><li>Um cookie que mantém você conectado por 1 dia. Não há cookies de propaganda nem de rastreio.</li><li>Dos seus pedidos: o valor, as datas e a situação. Ficam guardados pelo prazo das regras de impostos.</li></ul>
<h2>No pagamento</h2><p>O nome e o CPF que você digita vão direto para o Asaas, que recebe o Pix e guarda esses dados conforme as regras dele. O site não guarda nenhum dos dois.</p>
<h2>Onde fica</h2><p>Os servidores são da Amazon Web Services, em São Paulo.</p>
<h2>Os seus direitos</h2><p>Pela Lei Geral de Proteção de Dados, você pode ver, corrigir e apagar os seus dados. No jogo: ESC, Ranking e dados, Apagar meus dados.{f" Ou escreva para {e(contato)}." if contato else ""}</p></section>""")
