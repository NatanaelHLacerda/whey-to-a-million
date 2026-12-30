"""Servidor do ranking mundial e das métricas (ficha 05). Roda na AWS Lambda, com uma tabela DynamoDB.

Um arquivo só: servidor/montar.py coloca este código dentro de servidor/modelo.yaml.

O que fica na tabela (pk / sk):
  JOG#<jogador> / A              nome do jogador
  JOG#<jogador> / PAR#<partida>  até onde a partida chegou e se ainda vale para o ranking
  JOG#<jogador> / MEL#<versão>   melhor tempo do jogador naquela versão
  NOME#<nome>   / A              de quem é o nome. Um nome com I, l, 1 ou 0 ocupa também o que ele parece ser
  RANK#<versão> / <tempo...>     a lista em ordem de tempo
  REG#<registro>/ A              skills e planta da fábrica
  MET#<versão>  / A e B          somas das métricas, sem ligação com o jogador
  SENHA         / A              a senha da página de métricas, embaralhada
  JOG#<jogador> / FAZ e PLA      a fazenda aberta para visitas: o cartão da lista, e a planta com a produção como o dono a deixou
  FAZENDAS      / <hora...>      as fazendas abertas, das mais recentes para as mais antigas
  SALA#<dono>   / <jogador>      quem está na fazenda agora e por onde anda. Vale por segundos
  PORTA#<dono>  / <jogador>      quem tocou a campainha ou já pode entrar numa fazenda trancada. Vale por minutos
  GENTE         / <dono>         quantas pessoas há em cada fazenda agora
  LOTA#<dono>   / A              muda a cada entrada: duas pessoas não ocupam o mesmo lugar ao mesmo tempo
  VOZ#<dono>    / <jogador>      a ligação de voz de quem está na fazenda e quem ele silenciou
  VOZ           / <dia>          quantas mensagens de voz passaram no dia. A voz em si nunca é guardada
  SITE          / A              o endereço do site e a versão do jogo que está nele: é a que todos precisam ter
  JOG#<jogador> / MAPA           o número do mapa deste jogador. Serve para atualizar e para apagar
  MAPAS#<faixa> / <número>       a ficha da fazenda, sem nome, que o mentor compara (ficha 08)
  MAPA#<número> / A              a planta inteira, também sem nome

  PASSOS#<jogador> / <dia, hora> as ações de quem aceitou o registro, em lotes. Somem em 90 dias
  PASSOS#<dia>  / <jogador>      quem tem ações naquele dia

  JOG#<jogador> / NUV            a partida guardada na conta: qual é, até onde foi e o número da última cópia
  JOG#<jogador> / NUV#<0, 1, 2>  as 3 últimas cópias, como o jogo as gravou. NUV#antes é a que perdeu o lugar para outra partida
  JOG#<jogador> / CONTA          a conta dona deste jogador (ficha 09). Daí em diante, a chave do computador não o abre mais

O site (pasta site) guarda na mesma tabela SESSAO#, PEDIDO#, CHAVE#, VALE# e LIMITE#: veja site/loja.py. E CONTA#, EMAIL#, ENTRAR#
e ACESSO#: veja site/conta.py. Daqui, só se lê CONTA# e ACESSO#, para saber quem é o jogador, e se anota na conta qual é o dela.
"""
import base64
import bisect
import calendar
import functools
import hashlib
import hmac
import json
import math
import os
import random
import re
import secrets
import time
import unicodedata
import zlib
from concurrent.futures import ThreadPoolExecutor

import boto3
from boto3.dynamodb.conditions import Attr, ConditionExpressionBuilder, Key
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

PAINEL = None      # montar.py coloca aqui o conteúdo de painel.html

META = 1_000_000
POTE = 130
CAPITAL = 4000
PONTOS_EM = [5e3, 2e4, 5e4, 1e5, 1.75e5, 2.75e5, 4e5, 5.5e5]
RAMOS = [["pasto", "negociador", "obra", "rebanho"], ["reguladas", "lote", "transporte", "maxima"], ["coleta", "firme", "concentrado"]]
SKILLS = [s for r in RAMOS for s in r]
GARGALOS = ["vacas", "encaixe", "ração", "chão cheio", "leite", "coleta", "máquinas", "embaladoras", "caminhões", "esteiras cheias"]
# Igual a PLANTA em dados.gd. A encaixotadora saiu do jogo, mas o lugar dela na lista fica.
PECAS = ["cercado", "alimentador", "posto", "receptor", "maquina", "embaladora", "encaixotadora", "esteira", "rapida", "tubo", "vaga", "cruzamento"]
TAMANHO = {"cercado": (3, 3), "alimentador": (1, 2), "posto": (1, 2), "receptor": (2, 2), "maquina": (2, 3), "embaladora": (2, 2), "encaixotadora": (2, 2), "vaga": (3, 8)}      # as outras são 1 × 1

VOLTA_MS = 30_000            # voltar mais que isto é arquivo antigo copiado de volta
SEM_INTERNET_MS = 600_000    # soma dos trechos sem sinal que ainda vale
TRECHO_MS = 150_000          # até aqui é só um sinal que atrasou
ADIANTE_MS = 30_000
DIA = 86400

NA_SALA_MS = 15_000          # sem notícia por este tempo, a pessoa já saiu
DEIXA_MS = 120_000           # quem foi aceito numa fazenda trancada tem este tempo para entrar
TOCA_MS = 8_000              # a campainha toca enquanto a visita espera; parou de pedir, parou de tocar
RECUSA_MS = 60_000           # quem não foi aceito só toca de novo depois disto
CONTAR_MS = 20_000           # de quanto em quanto tempo a sala confere a porta e conta as pessoas
LOTACAO = 12                 # pessoas em uma fazenda, com o dono: o lugar dele fica guardado
SENHA_PORTA = 5              # letras, no mínimo. As mais curtas, de antes da 0.18, continuam valendo
VOZ_CM = 1200                # a voz vai a quem está a até 12 m. O jogo corta em 10: a folga é para quem está andando
VOZ_LETRAS = 4000            # 0,2 segundo de voz tem perto de 2.200
VOZ_POR_DIA = 300_000        # mensagens por dia em todas as fazendas: perto de 50 centavos de dólar
NUVEM_BYTES = 250_000        # a maior partida que cabe. Uma de 151 peças tem 3.000
NUVEM_POR_DIA = 2000         # cópias por jogador. O jogo manda uma a cada 2 minutos
NUVEM_ATRASO_MS = 180_000    # o último sinal pode estar isto à frente da última cópia, se o computador desligou sem avisar
NUVEM_VOLTAS = 5             # quantas vezes cada partida pode usar essa folga
VAGAS = {"corrida": "NUV", "livre": "NUL"}      # a partida guardada de cada modo (ficha 10). NUV é a única dos jogos de antes da 0.30
PARTIDA_MORTA_MS = 3_600_000 # a partida de um sinal só que não é a guardada na conta sai depois disto
LARGADO_MS = 12 * 3_600_000  # o jogador que a conta deixou de usar é apagado por inteiro depois disto
SEM_DONO_MS = 3_600_000      # a fazenda parada há mais que isto é conferida: ainda tem dono?
ACESSO_DIAS = 90              # o computador sai da conta depois deste tempo sem jogar
LEITE = [5, 7.5, 10, 12.5, 15]          # litros por segundo de cada raça, na ordem de RACAS em dados.gd
MAPA_CADA = 3000             # segundos entre dois mapas do mesmo jogador. O jogo manda de hora em hora
RACAS_VACA, FALAS, PERSONAGENS, MISSOES = 5, 9, 20, 16


class Erro(Exception):
    def __init__(self, codigo, texto, **mais):
        self.codigo, self.texto, self.mais = codigo, texto, mais


banco = boto3.resource("dynamodb")
tabela = banco.Table(os.environ["TABELA"])
agora = time.time


# ------------------------------------------------------------------ o máximo que uma fábrica pode vender

def _custos(tem):
    """Dinheiro mínimo para ter uma fábrica de n potes por minuto com estas skills. É folgado de propósito: não conta
    tubo, esteira, caminhão nem comida, então só acusa o que é impossível."""
    vacas = {"gir": (5, 800, 1), "girolando": (7.5, 1900, 1), "jersey": (10, 4600, 2), "pardo": (12.5, 4800, 1), "holandesa": (15, 6200, 1)}
    n = dict.fromkeys(vacas, 0)
    litro = 60 / (120 if "concentrado" in tem else 150) * 1.2 ** (("pasto" in tem) + ("rebanho" in tem))      # potes por minuto a cada litro por segundo
    cabe = 1.25 ** (("reguladas" in tem) + ("maxima" in tem))
    vaca, obra, lote = 0.75 if "negociador" in tem else 1, 0.6 if "obra" in tem else 1, 0.7 if "lote" in tem else 1
    leite, cercados, custo = 5 * litro, 0.0, 0.0      # a vaca, o posto, o receptor, a máquina e a embaladora do começo são grátis
    # potes por minuto, preço, quantas já aumentaram o preço
    linha = [[10 * cabe, 3000, 1], [80 * cabe, 3000, 0], [10 * cabe, 6500, 0], [15 * cabe, 4500, 0]]
    tenho = [x[0] for x in linha]
    custos = []
    for ppm in range(0, 1500):
        while leite < ppm:
            def preco(v):
                return vacas[v][1] * vaca * 1.05 ** n[v] + 2300 * obra * 1.05 ** cercados / vacas[v][2]
            v = min(vacas, key=lambda x: preco(x) / vacas[x][0])
            custo += preco(v)
            leite += vacas[v][0] * litro
            n[v] += 1
            cercados += 1 / vacas[v][2]
        for k, x in enumerate(linha):
            while tenho[k] < ppm:
                custo += x[1] * lote * 1.05 ** x[2]
                x[2] += 1
                tenho[k] += x[0]
        custos.append(custo)
        if custo > 3 * META:
            break
    return custos


@functools.lru_cache(None)
def _escolhas(pontos):
    """Os custos com cada jeito de gastar esses pontos. Um jeito que tem tudo o que outro tem dispensa o outro."""
    uteis = {"pasto", "negociador", "obra", "rebanho", "reguladas", "lote", "maxima", "concentrado"}      # as que mudam o custo
    jeitos = {frozenset(s for r, n in zip(RAMOS, (a, b, pontos - a - b)) for s in r[:n]) & uteis
              for a in range(5) for b in range(5) if 0 <= pontos - a - b <= 4}
    return [_custos(j) for j in jeitos if not any(j < outro for outro in jeitos)]


@functools.lru_cache(4096)
def _ppm(centenas, pontos):
    return max(bisect.bisect_right(c, centenas * 100) for c in _escolhas(pontos))


def ppm_maximo(dinheiro, pontos=len(PONTOS_EM)):
    """Potes por minuto da melhor fábrica possível com esse dinheiro e esses pontos de skill."""
    return _ppm(int(dinheiro) // 100 + 1, pontos)


def pontos_com(fat):
    return sum(fat >= x for x in PONTOS_EM)


def planta_possivel(planta, sk, dinheiro, media):
    """A fábrica enviada cabe no dinheiro que a partida deu e consegue fazer a média de potes por minuto dela?
    Uma peça de cada tipo a mais ou a menos é folga: pode estar na mão do jogador."""
    n = dict.fromkeys(PECAS, 0)
    for tipo in planta[::4]:
        n[PECAS[tipo]] += 1
    lote, custo = 0.7 if "lote" in sk else 1, 0
    for peca, preco, gratis in (("posto", 3000, 1), ("receptor", 3000, 1), ("maquina", 6500, 1), ("embaladora", 4500, 1), ("cercado", 2300 * 0.6, 1)):
        for k in range(max(0, n[peca] - gratis - 1)):
            custo += preco * (lote if peca != "cercado" else 1) * 1.05 ** k
    cabe = 1.25 ** (("reguladas" in sk) + ("maxima" in sk))
    teto = min((n["posto"] + 1) * 10, (n["maquina"] + 1) * 10, (n["embaladora"] + 1) * 15) * cabe
    return custo <= dinheiro and media <= teto


# ------------------------------------------------------------------ banco

def pegar(pk, sk="A", certo=True):
    return tabela.get_item(Key={"pk": pk, "sk": sk}, ConsistentRead=certo).get("Item")


def tudo_de(pk, **k):
    itens, k = [], {"KeyConditionExpression": Key("pk").eq(pk), **k}
    while True:
        r = tabela.query(**k)
        itens += r["Items"]
        if "LastEvaluatedKey" not in r:
            return itens
        k["ExclusiveStartKey"] = r["LastEvaluatedKey"]


def juntas(*acoes):
    """Grava tudo ou nada. Falso se alguma condição não valeu."""
    lista = []
    for tipo, a in acoes:
        a = {"TableName": tabela.name, **a}
        if "ConditionExpression" in a:       # aqui o boto3 não traduz a condição sozinho
            c = ConditionExpressionBuilder().build_expression(a["ConditionExpression"])
            a["ConditionExpression"], a["ExpressionAttributeNames"] = c.condition_expression, c.attribute_name_placeholders
            if c.attribute_value_placeholders:
                a["ExpressionAttributeValues"] = {**a.get("ExpressionAttributeValues", {}), **c.attribute_value_placeholders}
        lista.append({tipo: a})
    try:
        tabela.meta.client.transact_write_items(TransactItems=lista)
        return True
    except ClientError as e:
        if e.response["Error"]["Code"] in ("TransactionCanceledException", "TransactionConflictException"):
            return False
        raise


def somar(pk, sk, soma):
    soma = {k: v for k, v in soma.items() if v}
    if soma:
        nomes = {f"#{i}": k for i, k in enumerate(soma)}
        tabela.update_item(Key={"pk": pk, "sk": sk}, UpdateExpression="ADD " + ", ".join(f"#{i} :{i}" for i in range(len(soma))),
                           ExpressionAttributeNames=nomes, ExpressionAttributeValues={f":{i}": v for i, v in enumerate(soma.values())})


# ------------------------------------------------------------------ conferência do que chega

def inteiro(d, campo, minimo, maximo):
    v = d.get(campo)
    if isinstance(v, bool) or not isinstance(v, (int, float)) or not minimo <= v <= maximo:
        raise Erro(400, f"campo inválido: {campo}")
    return int(v)


def texto(d, campo, padrao):
    v = d.get(campo)
    if not isinstance(v, str) or not re.fullmatch(padrao, v):
        raise Erro(400, f"campo inválido: {campo}")
    return v


def quem(d, agora_mesmo=False):
    """Quem está falando. Sem conta, o jogador é o resumo da chave do computador, e a chave em si nunca é guardada.
    Com conta, vem o acesso que o lançador recebeu ao entrar, e a conta diz qual é o jogador dela.
    agora_mesmo: não usa a resposta lembrada. Quem acabou de trocar de jogador não pode mudar nada no de antes."""
    if "acesso" in d:
        r = resumo(d, "acesso")
        if agora_mesmo:
            _lembra.pop("a" + r, None)
        jog = lembrar("a" + r, lambda: conta_do(r).get("jogador"))
        if not jog:
            raise Erro(409, "Abra o jogo de novo para terminar de entrar na conta")
        return jog
    jog = resumo(d, "chave")[:24]
    if lembrar("j" + jog, lambda: bool(pegar("JOG#" + jog, "CONTA"))):
        raise Erro(401, "Este jogador é de uma conta. Entre nela pelo lançador", conta=True)
    return jog


def resumo(d, campo):
    return hashlib.sha256(texto(d, campo, r"[0-9a-f]{64}").encode()).hexdigest()


_lembra = {}


def lembrar(k, faz):
    """A sala pergunta duas vezes por segundo quem é a pessoa. Um computador desconectado perde o acesso em até 1 minuto."""
    t = time.monotonic()
    if k not in _lembra or t - _lembra[k][0] > 60:
        if len(_lembra) > 5000:
            _lembra.clear()
        _lembra[k] = (t, faz())
    return _lembra[k][1]


def conta_do(r):
    """A conta em que este computador entrou. Usar renova o prazo."""
    a, t = pegar("ACESSO#" + r), int(agora())
    c = pegar("CONTA#" + a["conta"]) if a and int(a["expira"]) > t else None
    if not c:
        raise Erro(401, "Este computador saiu da conta. Entre de novo pelo lançador", acesso=False)
    if t < int(a["expira"]) < t + (ACESSO_DIAS - 1) * DIA and "computador" in a:
        try:
            tabela.update_item(Key={"pk": a["pk"], "sk": "A"}, UpdateExpression="SET expira = :e", ExpressionAttributeValues={":e": t + ACESSO_DIAS * DIA}, ConditionExpression=Attr("pk").exists())
        except ClientError as e:
            if e.response["Error"]["Code"] != "ConditionalCheckFailedException":
                raise
    return c


def ligar(d):
    """O jogo abriu dentro de uma conta. Na primeira vez, o jogador deste computador passa a ser o dela. Se ela já tem outro,
    os dois continuam existindo, e só a pessoa decide trocar, com usar: "este"."""
    c = conta_do(resumo(d, "acesso"))
    conta, atual, daqui = c["pk"][6:], c.get("jogador"), resumo(d, "chave")[:24]
    dono = (pegar("JOG#" + daqui, "CONTA") or {}).get("conta")
    if not atual or d.get("usar") == "este" and atual != daqui:
        larga, antes = dono in (None, conta), []
        if d.get("usar") == "este" and not larga:      # a outra conta já joga com outro: quem tem a chave pode ficar com este
            c2 = pegar("CONTA#" + dono)
            larga = not c2 or c2.get("jogador") != daqui
            if c2 and larga:      # sai da lista dela: apagar aquela conta não pode levar o jogador desta
                antes = [("Update", {"Key": {"pk": c2["pk"], "sk": "A"}, "UpdateExpression": "DELETE jogadores :js", "ExpressionAttributeValues": {":js": {daqui}}, "ConditionExpression": Attr("jogador").ne(daqui)})]
        if not larga and atual:
            raise Erro(409, "Esta fazenda já é de outra conta. Entre com a conta certa, ou responda que não é sua")
        novo = daqui if larga else secrets.token_hex(12)
        if not juntas(*antes, ("Update", {"Key": {"pk": c["pk"], "sk": "A"}, "UpdateExpression": "SET jogador = :jog ADD jogadores :js", "ExpressionAttributeValues": {":jog": novo, ":js": {novo}},
                                  "ConditionExpression": Attr("jogador").eq(atual) if atual else Attr("email").exists() & Attr("jogador").not_exists()}),
                      ("Put", {"Item": {"pk": "JOG#" + novo, "sk": "CONTA", "conta": conta}, "ConditionExpression": Attr("pk").not_exists() | Attr("conta").eq(dono or conta)})):
            raise Erro(503, "tente de novo")
        if atual:      # a fazenda do jogador de antes fecha: ninguém mais a atualiza, e ela ficaria na lista parada para sempre
            fechar(atual)
            tabela.put_item(Item={"pk": "JOG#" + atual, "sk": "CONTA", "conta": conta, "largado": int(agora() * 1000)})
        atual = novo
    _lembra.clear()
    varrer_partidas(atual)
    varrer_jogadores(conta, atual)
    eu = pegar("JOG#" + atual) or {}
    outro = pegar("JOG#" + daqui) if daqui != atual and not dono else None
    return {"jogador": atual, "nome": eu.get("nome", ""), "porta": int((pegar("JOG#" + atual, "FAZ") or {}).get("porta", 0)), **({"outro": outro["nome"]} if outro else {})}


VERSAO = r"\d{1,3}\.\d{1,3}\.\d{1,3}"
PARTIDA = r"[0-9a-f]{32}"


def sem_velhas(d):
    """A skill Manutenção saiu do jogo na 0.29, mas os jogos de antes ainda a mandam."""
    for onde in (d, d.get("metrica")):
        if isinstance(onde, dict) and isinstance(onde.get("skills"), list):
            onde["skills"] = [s for s in onde["skills"] if s != "manutencao"]
    return d


def skills_certas(lista):
    if not isinstance(lista, list) or len(lista) > len(PONTOS_EM) or len(set(map(str, lista))) != len(lista):
        return False
    return all(s in SKILLS for s in lista) and all([s for s in lista if s in r] == r[:sum(s in r for s in lista)] for r in RAMOS)


def na_casa(p):
    """Há peça no lugar guardado para a casa? Ela foi para a cerca na 0.29. Igual a CASA em mundo.gd e a tam em dados.gd."""
    for i in range(0, len(p), 4):
        larga, funda = TAMANHO.get(PECAS[p[i]], (1, 1))[::1 if p[i + 3] % 2 == 0 or PECAS[p[i]] == "cruzamento" else -1]
        if p[i + 1] < 17 and p[i + 1] + larga > -17 and p[i + 2] < -45:
            return True
    return False


def planta_certa(p, d={}):
    """Lista corrida: tipo, x, z, giro, tipo, x, z, giro... No cruzamento, o giro vai até 7: as ligações e o lado de cima.
    d: o pedido, com a versão do jogo ou a das regras. As de antes da 0.29 ainda podem ter peças onde hoje fica a casa."""
    v = d.get("versao")
    nova = isinstance(v, str) and re.fullmatch(VERSAO, v) and em_ordem(v) >= em_ordem("0.29.0")
    return planta_escrita(p) and not (nova and na_casa(p))


def planta_escrita(p):
    return isinstance(p, list) and 0 < len(p) <= 80_000 and len(p) % 4 == 0 and all(type(n) is int for n in p) \
        and all(0 <= p[i] < len(PECAS) and -50 <= p[i + 1] < 50 and -50 <= p[i + 2] < 50 and 0 <= p[i + 3] < (8 if PECAS[p[i]] == "cruzamento" else 4) for i in range(0, len(p), 4))


# ------------------------------------------------------------------ andamento da partida

def conferir(par, versao, crono, tempo, fat, ms, ausente=0):
    """Compara o que o jogo diz com o que o servidor já sabia. Devolve a partida atualizada; `motivo`, se
    houver, tira a partida do ranking de vez.
    crono: o cronômetro do ranking, que não para na pausa nem com o jogo fechado. O início dele fica marcado aqui, no
    primeiro sinal, e dali em diante vale o relógio do servidor.
    tempo: quanto a fazenda já andou. Serve para conferir o faturamento e o tempo jogado sem internet.
    ausente: quanto desse tempo, desde o começo da partida, a fazenda andou sem o jogador (jogo fechado, visita). O que
    cresceu desde o último sinal não conta como jogo sem internet, mas só rende o que a fábrica daquele sinal conseguiria:
    ausente, ninguém constrói. Vem somado desde o começo para um sinal cuja resposta se perdeu não contar duas vezes."""
    p = dict(par) if par else {"versao": versao, "tempo": 0, "fat": 0, "visto": ms, "fora_ms": 0, "potes": 0, "motivo": "", "pts": 0, "sk_n": 0}
    andou = tempo - int(p["tempo"])
    real = ms - int(p["visto"])
    motivo = p["motivo"]
    fora = int(p["fora_ms"])
    inicio = int(p.get("inicio", ms - max(crono, tempo)))
    soma = max(ausente, int(p.get("ausente", 0)))
    ausente = soma - int(p.get("ausente", 0)) if par else 0
    if par:
        if versao != p["versao"]:
            motivo = motivo or "versao"
        elif andou < -VOLTA_MS or ausente > max(0, andou) + VOLTA_MS:
            # o arquivo antigo do jogo novo alcança o relógio, e o tempo dele não volta: quem entrega é a ausência, maior que o tempo desde o último sinal
            motivo = motivo or "voltou"
        elif andou > real + ADIANTE_MS and tempo > ms - inicio + ADIANTE_MS:      # a fazenda que ficou para trás pode alcançar o relógio da corrida, mas não passar dele
            motivo = motivo or "relogio"
    ausente = min(ausente, max(0, andou))
    perto = andou - ausente
    if perto > TRECHO_MS:
        fora += perto
    if fora > SEM_INTERNET_MS:
        motivo = motivo or "internet"
    antes = int(p["fat"])
    # o que deu para vender e investir entre o último sinal e a saída do jogador: no máximo, os 10 minutos que valem sem internet
    saida = min(max(fat, antes), antes + POTE * ppm_maximo(CAPITAL + antes, pontos_com(antes)) * SEM_INTERNET_MS // 60_000)
    potes = int(p["potes"]) + (ppm_maximo(CAPITAL + max(fat, antes), pontos_com(max(fat, antes))) * max(0, perto) + ppm_maximo(CAPITAL + saida, pontos_com(saida)) * ausente) // 60       # em milésimos de pote
    if fat > POTE * (potes / 1000 + 40):
        motivo = motivo or "faturamento"
    # sem internet no fim, o tempo que o jogo diz só vale até onde dá para conferir: o último sinal mais o que foi jogado depois
    crono = min(ms - inicio, max(crono, int(p["visto"]) - inicio + max(0, andou) - ADIANTE_MS if par else tempo))
    p.update(inicio=inicio, crono=crono, tempo=max(tempo, int(p["tempo"])), fat=max(fat, int(p["fat"])), visto=ms, fora_ms=fora, potes=potes, motivo=motivo, ausente=soma)
    return p


def gravar_partida(jog, partida, antes, depois):
    item = {**depois, "pk": "JOG#" + jog, "sk": "PAR#" + partida, "expira": int(agora()) + 180 * DIA, "vez": int(antes["vez"]) + 1 if antes else 1}
    try:
        tabela.put_item(Item=item, ConditionExpression=Attr("vez").eq(antes["vez"]) if antes else Attr("pk").not_exists())
        return True
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return False
        raise


def andamento(d, terminar=None):
    if d.get("modo") == "livre":      # no Modo livre não há corrida: nada dele entra no ranking
        raise Erro(400, "O Modo livre não vale para o ranking")
    jog, partida, versao = quem(d, True), texto(d, "partida", PARTIDA), texto(d, "versao", VERSAO)
    crono, fat = inteiro(d, "tempo", 0, 10 ** 12), inteiro(d, "fat", 0, 10 ** 9)
    tempo = inteiro(d, "jogo", 0, 10 ** 11) if "jogo" in d else crono      # antes da 0.15 os dois eram o mesmo
    for _ in range(4):
        antes = pegar("JOG#" + jog, "PAR#" + partida)
        if antes and antes.get("fim"):
            return jog, partida, antes, False
        ms = int(agora() * 1000)
        p = conferir(antes, versao, crono, tempo, fat, ms, inteiro(d, "ausente", 0, 10 ** 12) if "ausente" in d else 0)
        soma_a, soma_b = medir(p, d, antes)
        listar = bool(soma_a or soma_b) and not p.get("listada")      # dá para aceitar as métricas no meio da partida
        if listar:
            p["listada"] = True
        if terminar:
            terminar(p, soma_a)
        if gravar_partida(jog, partida, antes, p):
            if soma_a or soma_b:
                if listar:
                    tabela.update_item(Key={"pk": "VERSOES", "sk": "A"}, UpdateExpression="ADD v :v", ExpressionAttributeValues={":v": {p["versao"]}})
                somar("MET#" + p["versao"], "A", soma_a)
                somar("MET#" + p["versao"], "B", soma_b)
            return jog, partida, p, True
    raise Erro(503, "tente de novo")


def medir(p, d, antes):
    """Só para quem aceitou. Vira soma na hora: nada disso fica ligado ao jogador."""
    m = d.get("metrica")
    if not isinstance(m, dict):
        return {}, {}
    a, b = {}, {}
    if not p.get("metrica"):
        p["metrica"] = True
        a["comecou"] = 1
        p["pts"] = pontos_com(p["fat"]) if antes else 0
    pts = pontos_com(p["fat"])
    for i in range(int(p["pts"]), pts):
        a[f"p{i}_n"], a[f"p{i}_t"] = 1, p["tempo"] // 1000
    p["pts"] = max(pts, int(p["pts"]))
    sk = m.get("skills")
    if skills_certas(sk):
        for s in sk[int(p["sk_n"]):]:
            a["s_" + s] = 1
        p["sk_n"] = max(len(sk), int(p["sk_n"]))
    if m.get("gargalo") in GARGALOS:
        b["g_" + m["gargalo"]] = 1
    fps = m.get("fps")
    if isinstance(fps, (int, float)) and 0 < fps < 1000:
        cheio = "c" if isinstance(m.get("produtos"), int) and m["produtos"] >= 300 else "f"
        b[cheio + ("0" if fps < 30 else "1" if fps < 50 else "2")] = 1
    return a, b


def sinal(d):
    _, _, p, _ = andamento(d)
    return {"vale": not p["motivo"], "motivo": p["motivo"], "tempo": int(p["visto"]) - int(p["inicio"])}


def fim(d):
    sk, planta = d.get("skills"), d.get("planta")
    if not skills_certas(sk) or not planta_certa(planta, d):
        raise Erro(400, "registro inválido")

    def terminar(p, soma):
        if p["fat"] < META:
            raise Erro(400, "a meta ainda não foi batida")
        if not planta_possivel(planta, sk, CAPITAL + p["fat"], p["fat"] / POTE / max(1, p["tempo"] / 60_000)):
            p["motivo"] = p["motivo"] or "faturamento"
        p["fim"] = min(p["crono"], 10 ** 10 - 1)      # cabe nos 10 algarismos da ordem do ranking
        p["quando"] = int(agora() * 1000)
        if p.get("metrica"):
            soma["terminou"], soma["t_final"] = 1, p["tempo"] // 1000

    jog, partida, p, _ = andamento(d, terminar)
    if p["motivo"]:
        return {"vale": False, "motivo": p["motivo"]}
    eu = pegar("JOG#" + jog)
    if not eu:
        return {"vale": False, "motivo": "nome"}      # o jogo manda de novo quando houver um nome
    return por_no_ranking(jog, partida, p, eu["nome"], sk, planta)


def por_no_ranking(jog, partida, p, nome, sk, planta):
    versao, tempo, quando = p["versao"], int(p["fim"]), int(p["quando"])
    reg, lista = f"{jog}.{partida}", "RANK#" + p["versao"]
    ordem = f"{tempo:010d}#{quando:013d}#{jog}"       # no empate, quem fez primeiro
    for _ in range(4):
        mel = pegar("JOG#" + jog, "MEL#" + versao)
        if mel and int(mel["tempo"]) <= tempo:
            return {"vale": True, "melhor": mel["reg"] == reg, "tempo": int(mel["tempo"]), "posicao": posicao(versao, mel["ordem"])}
        acoes = [("Put", {"Item": {"pk": lista, "sk": ordem, "nome": nome, "tempo": tempo, "quando": quando, "reg": reg}}),
                 ("Put", {"Item": {"pk": "REG#" + reg, "sk": "A", "skills": sk, "planta": zlib.compress(json.dumps(planta, separators=(",", ":")).encode(), 9)}}),
                 ("Put", {"Item": {"pk": "JOG#" + jog, "sk": "MEL#" + versao, "tempo": tempo, "ordem": ordem, "reg": reg},
                          "ConditionExpression": Attr("ordem").eq(mel["ordem"]) if mel else Attr("pk").not_exists()})]
        if mel:
            acoes += [("Delete", {"Key": {"pk": lista, "sk": mel["ordem"]}}), ("Delete", {"Key": {"pk": "REG#" + mel["reg"], "sk": "A"}})]
        if juntas(*acoes):
            return {"vale": True, "melhor": True, "tempo": tempo, "posicao": posicao(versao, ordem)}
    raise Erro(503, "tente de novo")


def posicao(versao, ordem):
    """Lugar entre os 100 primeiros, ou 0."""
    r = tabela.query(KeyConditionExpression=Key("pk").eq("RANK#" + versao) & Key("sk").lte(ordem), Limit=101, Select="COUNT", ConsistentRead=True)
    return r["Count"] if r["Count"] <= 100 else 0


# ------------------------------------------------------------------ consulta

def ranking(q):
    versao = texto(q, "versao", VERSAO)
    itens = tabela.query(KeyConditionExpression=Key("pk").eq("RANK#" + versao), Limit=100)["Items"]
    r = {"lista": [{"nome": i["nome"], "tempo": int(i["tempo"]), "quando": int(i["quando"]), "reg": i["reg"]} for i in itens]}
    if q.get("jogador"):
        mel = pegar("JOG#" + texto(q, "jogador", r"[0-9a-f]{24}"), "MEL#" + versao, False)
        if mel:
            r["meu"] = {"tempo": int(mel["tempo"]), "reg": mel["reg"]}
    return r


def registro(q):
    i = pegar("REG#" + texto(q, "reg", r"[0-9a-f]{24}\.[0-9a-f]{32}"), certo=False)
    if not i:
        raise Erro(404, "registro não encontrado")
    return {"skills": i["skills"], "planta": json.loads(zlib.decompress(i["planta"].value))}


# ------------------------------------------------------------------ fazendas abertas

JOGADOR = r"[0-9a-f]{24}"


def lista_de_numeros(d, campo, cada, limite, lim):
    v = d.get(campo)
    if not isinstance(v, list) or len(v) > limite or len(v) % cada or not all(type(n) is int and abs(n) <= lim for n in v):
        raise Erro(400, f"campo inválido: {campo}")
    return v


def vacas_certas(d, planta):
    """Lista corrida: número da plataforma na planta, raça..."""
    v, conta = lista_de_numeros(d, "vacas", 2, 40_000, 20_000), {}
    for p, r in zip(v[::2], v[1::2]):
        conta[p] = conta.get(p, 0) + 1
        if not 0 <= r < RACAS_VACA or not 0 <= p < len(planta) // 4 or planta[p * 4] != 0 or conta[p] > 2:
            raise Erro(400, "campo inválido: vacas")
    return v


def vivo_certo(d, planta, vacas):
    """A produção da fazenda agora: só para a visita ver. O jogo de antes da 0.25 não manda."""
    v, n = d.get("vivo"), len(planta) // 4
    if v is None:
        return {}
    if not isinstance(v, dict):
        raise Erro(400, "campo inválido: vivo")
    r = {"tempo": inteiro(v, "tempo", 0, 10 ** 9), "curvas": inteiro(v, "curvas", 0, 10 ** 6), "pecas": lista_de_numeros(v, "pecas", 5, 100_000, 10 ** 7), "leite": lista_de_numeros(v, "leite", 1, len(vacas) // 2, 10 ** 6),
         "potes": lista_de_numeros(v, "potes", 5, 3000, 20_000), "soltas": lista_de_numeros(v, "soltas", 5, 1000, 20_000), "caminhoes": lista_de_numeros(v, "caminhoes", 3, 3 * n + 3, 10_000)}
    c = r["caminhoes"]
    if not all(0 <= i < n for i in r["pecas"][::5]) or not all(0 <= x < RACAS_VACA for x in r["soltas"][::5]) or not all(0 <= x <= 100 for x in c[::3]) or not all(x in (0, 1) for x in c[1::3]) \
            or min(r["pecas"] + r["leite"] + c, default=0) < 0:
        raise Erro(400, "campo inválido: vivo")
    return {"vivo": r}


def fazenda(d):
    """O dono abre a fazenda, atualiza o que os outros veem ou fecha. porta: 0 aberta, 1 campainha, 2 senha."""
    jog, ms = quem(d, True), int(agora() * 1000)
    if d.get("aberta") is not True:
        return fechar(jog)
    eu, velha = pegar("JOG#" + jog), pegar("JOG#" + jog, "FAZ")
    if not eu:
        raise Erro(409, "Escolha um nome primeiro")
    planta, sk = d.get("planta"), d.get("skills")
    if not planta_certa(planta, d) or not skills_certas(sk):
        raise Erro(400, "campo inválido: planta ou skills")
    porta, trava = inteiro({"porta": 0, **d}, "porta", 0, 2), (velha or {}).get("trava", "")
    if porta == 2 and "senha" in d:      # só vem quando muda
        senha = d["senha"].strip() if isinstance(d["senha"], str) else ""
        if not SENHA_PORTA <= len(senha) <= 20:
            raise Erro(400, f"A senha precisa ter de {SENHA_PORTA} a 20 letras ou números")
        sal = os.urandom(16)
        trava = sal.hex() + embaralhar(senha, sal).hex()
    if porta == 2 and not trava:
        raise Erro(409, "Escolha uma senha")
    vacas = vacas_certas(d, planta)
    tudo = {"planta": planta, "vacas": vacas, "skills": sk, **vivo_certo(d, planta, vacas)}
    expira = int(agora()) + 180 * DIA
    ordem = velha["ordem"] if velha and ms - int(velha["ordem"][:13]) < 600_000 else f"{ms:013d}#{jog}"
    cartao = {"pk": "JOG#" + jog, "sk": "FAZ", "nome": eu["nome"], "fat": inteiro(d, "fat", 0, 10 ** 12), "missao": inteiro(d, "missao", 0, MISSOES), "v": ms, "ordem": ordem, "expira": expira, "porta": porta, **({"modo": d["modo"]} if d.get("modo") in ("corrida", "livre") else {}), **({"trava": trava} if porta == 2 else {})}
    tabela.put_item(Item={"pk": "JOG#" + jog, "sk": "PLA", "expira": expira, "tudo": zlib.compress(json.dumps(tudo, separators=(",", ":")).encode(), 9)})
    acoes = [("Put", {"Item": cartao, "ConditionExpression": Attr("ordem").eq(velha["ordem"]) if velha else Attr("pk").not_exists()})]
    if not velha or ordem != velha["ordem"]:
        acoes.append(("Put", {"Item": {"pk": "FAZENDAS", "sk": ordem, "expira": expira}}))
        if velha:
            acoes.append(("Delete", {"Key": {"pk": "FAZENDAS", "sk": velha["ordem"]}}))
    if not juntas(*acoes):
        raise Erro(503, "tente de novo")
    return {"v": ms}


def sem_dono(jog):
    """A fazenda de um jogador que já não é o de conta nenhuma: a conta passou a jogar com outro, ou foi apagada.
    Ninguém consegue mais abri-la, e ela ficaria na lista como o dono a deixou, sem nunca mais mudar."""
    c = pegar("JOG#" + jog, "CONTA")
    if not c:      # jogador de antes das contas: a primeira conta a entrar naquele computador fica com ele
        return False
    conta = pegar("CONTA#" + c["conta"])
    return not conta or conta.get("jogador") != jog


def varrer_jogadores(conta, atual):
    """Apaga por inteiro os jogadores que esta conta já teve e deixou de usar: nome, fazenda, partidas, cópias e ranking.
    Espera LARGADO_MS desde a troca, ou desde a última notícia de quem foi trocado antes de a troca ficar anotada."""
    ms, fora = int(agora() * 1000), []
    for j in set((pegar("CONTA#" + conta) or {}).get("jogadores", ())) - {atual}:
        itens = tudo_de("JOG#" + j)
        c = next((i for i in itens if i["sk"] == "CONTA"), None)
        if c and c["conta"] != conta:      # já é de outra conta
            continue
        if ms - max([int(i.get(k, 0)) for i in itens for k in ("largado", "visto", "v", "quando")], default=0) > LARGADO_MS:
            limpar(j, True)
            fora.append(j)
    if fora:
        tabela.update_item(Key={"pk": "CONTA#" + conta, "sk": "A"}, UpdateExpression="DELETE jogadores :js", ExpressionAttributeValues={":js": set(fora)}, ConditionExpression=Attr("pk").exists())
    return len(fora)


def varrer_partidas(jog):
    """Tira as partidas que só deram um sinal, não faturaram e não são uma das guardadas na conta. Até a 0.27.1, o jogo
    mandava uma assim ao sair de cada visita, com a fazenda do vizinho. Ninguém tem como continuá-las."""
    ms = int(agora() * 1000)
    guardadas = {"PAR#" + n["partida"] for n in (pegar("JOG#" + jog, sk) for sk in VAGAS.values()) if n and not n.get("vazia")}
    if not guardadas:
        return 0
    mortas = [i for i in tudo_de("JOG#" + jog, KeyConditionExpression=Key("pk").eq("JOG#" + jog) & Key("sk").begins_with("PAR#"))
              if i["sk"] not in guardadas and int(i.get("vez", 1)) == 1 and not int(i["fat"]) and not i.get("fim") and ms - int(i["visto"]) > PARTIDA_MORTA_MS]
    with tabela.batch_writer() as lote:
        for i in mortas:
            lote.delete_item(Key={"pk": i["pk"], "sk": i["sk"]})
    return len(mortas)


def fechar(jog):
    velha = pegar("JOG#" + jog, "FAZ")
    with tabela.batch_writer() as lote:
        for sk in ("FAZ", "PLA"):
            lote.delete_item(Key={"pk": "JOG#" + jog, "sk": sk})
        if velha:
            lote.delete_item(Key={"pk": "FAZENDAS", "sk": velha["ordem"]})
        lote.delete_item(Key={"pk": "GENTE", "sk": jog})
        lote.delete_item(Key={"pk": "LOTA#" + jog, "sk": "A"})
        for i in tudo_de("SALA#" + jog) + tudo_de("PORTA#" + jog):
            lote.delete_item(Key={"pk": i["pk"], "sk": i["sk"]})
    return {"fechada": True}


def fazendas(q):
    """As que têm gente primeiro, depois as mais recentes. Com nome, só a daquele jogador."""
    ms = int(agora() * 1000)
    gente = {i["sk"]: i for i in tabela.query(KeyConditionExpression=Key("pk").eq("GENTE"), Limit=100)["Items"] if int(i["t"]) > ms - CONTAR_MS - NA_SALA_MS and i["n"]}
    if q.get("nome"):
        dono = pegar("NOME#" + (miolo(q["nome"][:40]) or "-"), certo=False)
        jogs = [dono["dono"]] if dono else []
    else:
        novas = tabela.query(KeyConditionExpression=Key("pk").eq("FAZENDAS"), Limit=60, ScanIndexForward=False)["Items"]
        jogs = list(dict.fromkeys(sorted(gente, key=lambda j: -gente[j]["n"])[:40] + [i["sk"][14:] for i in novas]))
    if not jogs:
        return {"lista": []}
    r = banco.batch_get_item(RequestItems={tabela.name: {"Keys": [{"pk": "JOG#" + j, "sk": "FAZ"} for j in jogs]}})
    achei = {i["pk"][4:]: i for i in r["Responses"].get(tabela.name, [])}
    for j in [j for j in achei if ms - int(achei[j]["v"]) > SEM_DONO_MS]:      # parada há mais de uma hora: ainda tem dono?
        if lembrar("o" + j, lambda j=j: sem_dono(j)):
            fechar(j)
            del achei[j]
    return {"lista": [cartao(achei[j], gente.get(j)) for j in jogs if j in achei]}


def cartao(i, g=None):
    return {"jogador": i["pk"][4:], "nome": i["nome"], "fat": int(i["fat"]), "missao": int(i["missao"]), "v": int(i["v"]), "gente": int(g["n"]) if g else 0, "dono": bool(g and g["dono"]), "porta": int(i.get("porta", 0)), "modo": i.get("modo", "")}


def ver_fazenda(q):
    """Para jogos de antes da 0.15, que não conhecem a porta."""
    i = pegar("JOG#" + texto(q, "jogador", JOGADOR), "FAZ")
    if i and i.get("porta"):
        raise Erro(403, "Esta fazenda está trancada. Atualize o jogo para tocar a campainha ou usar a senha")
    return _a_fazenda(i)


def _a_fazenda(i):
    p = pegar(i["pk"], "PLA") if i else None
    if not p:
        raise Erro(404, "Esta fazenda está fechada")
    return {**cartao(i), **json.loads(zlib.decompress(p["tudo"].value))}


# ---- a porta

def _presente(dono, jog, ms):
    i = pegar("SALA#" + dono, jog)
    return bool(i and int(i["t"]) > ms - NA_SALA_MS)


def liberado(faz, dono, jog, ms):
    """A porta está aberta, é o dono, já está lá dentro ou acabou de ser aceito."""
    if jog == dono or not faz.get("porta"):
        return True
    i = pegar("PORTA#" + dono, jog)
    return bool(i and i["estado"] == "sim" and int(i["t"]) > ms - DEIXA_MS) or _presente(dono, jog, ms)


def deixar(dono, jog, ms):
    tabela.put_item(Item={"pk": "PORTA#" + dono, "sk": jog, "estado": "sim", "t": ms, "expira": ms // 1000 + 3600})


def bater(d, ip):
    """Entrar numa fazenda: devolve a fazenda, ou {"toca": True} enquanto o dono não atende. Com senha, confere."""
    jog, dono, ms = quem(d), texto(d, "dono", JOGADOR), int(agora() * 1000)
    eu, faz = pegar("JOG#" + jog), pegar("JOG#" + dono, "FAZ")
    if not faz:
        raise Erro(404, "Esta fazenda está fechada")
    if not eu:
        raise Erro(409, "Escolha um nome primeiro")
    if liberado(faz, dono, jog, ms):
        return _a_fazenda(faz)
    if int(faz["porta"]) == 2:
        if "senha" not in d:
            raise Erro(403, "Esta fazenda pede uma senha")
        senha, trava = d["senha"].strip()[:40] if isinstance(d["senha"], str) else "", faz["trava"]
        tentar(ip + dono, lambda: hmac.compare_digest(embaralhar(senha, bytes.fromhex(trava[:32])).hex(), trava[32:]), "Senha errada")
        deixar(dono, jog, ms)
        return _a_fazenda(faz)
    i = pegar("PORTA#" + dono, jog)
    if i and i["estado"] == "nao" and int(i["t"]) > ms - RECUSA_MS:
        raise Erro(403, f"{faz['nome']} não abriu a porta")
    if not _presente(dono, dono, ms):
        raise Erro(409, f"{faz['nome']} não está na fazenda agora, e a campainha só funciona com o dono lá")
    try:      # sem passar por cima de uma resposta que acabou de chegar
        tabela.put_item(Item={"pk": "PORTA#" + dono, "sk": jog, "estado": "toca", "nome": eu["nome"], "t": ms, "expira": ms // 1000 + 3600},
                        ConditionExpression=Attr("pk").not_exists() | Attr("estado").eq("toca") | Attr("t").lt(ms - RECUSA_MS))
    except ClientError as e:
        if e.response["Error"]["Code"] != "ConditionalCheckFailedException":
            raise
    return {"toca": True}


def atender_porta(d):
    """O dono abre ou recusa quem tocou."""
    dono, jog, ms = quem(d), texto(d, "jogador", JOGADOR), int(agora() * 1000)
    try:
        tabela.update_item(Key={"pk": "PORTA#" + dono, "sk": jog}, UpdateExpression="SET estado = :e, t = :t", ConditionExpression=Attr("estado").eq("toca"),
                           ExpressionAttributeValues={":e": "sim" if d.get("deixa") is True else "nao", ":t": ms})
    except ClientError as e:
        if e.response["Error"]["Code"] != "ConditionalCheckFailedException":
            raise
        raise Erro(404, "Quem tocou já foi embora")
    return {"feito": True}


def sala(d):
    """Uma vez por segundo: deixo por onde andei e levo por onde os outros andaram."""
    jog, dono = quem(d), texto(d, "dono", JOGADOR)
    for _ in range(30):      # quem chega junto com outro confere de novo se ainda há lugar
        r = _na_sala(d, jog, dono, int(agora() * 1000))
        if r:
            return r
        time.sleep(random.uniform(0.01, 0.08))
    raise Erro(503, "tente de novo")


def _na_sala(d, jog, dono, ms):
    """Vazio se outra pessoa entrou no mesmo instante."""
    lota = None if d.get("sair") else pegar("LOTA#" + dono)      # antes da lista: ela já traz quem entrou até aqui
    todos = tudo_de("SALA#" + dono, ConsistentRead=True)
    outros = [i for i in todos if int(i["t"]) > ms - NA_SALA_MS and i["sk"] != jog]
    eu = next((i for i in todos if int(i["t"]) > ms - NA_SALA_MS and i["sk"] == jog), None)
    if d.get("sair"):
        for pk in ("SALA#", "VOZ#"):
            tabela.delete_item(Key={"pk": pk + dono, "sk": jog})
        contar(dono, outros, ms)
        return {"saiu": True}
    nome = eu["nome"] if eu else ""
    faz, hora_de_contar = None, not eu or int(eu["t"]) // CONTAR_MS != ms // CONTAR_MS
    if hora_de_contar:
        conta = pegar("JOG#" + jog)
        if not conta:
            raise Erro(409, "Escolha um nome primeiro")
        faz = pegar("JOG#" + dono, "FAZ")
        if not faz:
            raise Erro(404, "Esta fazenda está fechada")
        if not eu and not liberado(faz, dono, jog, ms):
            raise Erro(403, "Esta fazenda está trancada")
        if not eu and jog != dono and sum(i["sk"] != dono for i in outros) >= LOTACAO - 1:
            raise Erro(409, "Esta fazenda está cheia")
        nome = conta["nome"]
    passos = lista_de_numeros(d, "passos", 5, 100, 100_000)      # há quantos ms, x, y, z em cm, giro em graus
    aqui = {"pk": "SALA#" + dono, "sk": jog, "nome": nome, "t": ms, "expira": ms // 1000 + 3600, "passos": json.dumps(passos, separators=(",", ":")),
            "cara": inteiro(d, "cara", 0, PERSONAGENS - 1), "fala": inteiro(d, "fala", 0, FALAS), "vez": inteiro(d, "vez", 0, 10 ** 9), "v": inteiro(d, "v", 0, 10 ** 15)}
    if eu or jog == dono:
        tabela.put_item(Item=aqui)
    elif not juntas(("Put", {"Item": aqui}),
                    ("Put", {"Item": {"pk": "LOTA#" + dono, "sk": "A", "vez": secrets.token_hex(8), "expira": ms // 1000 + 3600},
                             "ConditionExpression": Attr("vez").eq(lota["vez"]) if lota else Attr("pk").not_exists()})):
        return None
    if hora_de_contar:
        if faz.get("porta") and jog != dono:      # se a internet dela piscar, ela volta sem tocar de novo
            deixar(dono, jog, ms)
        contar(dono, outros + [{"sk": jog}], ms)
        for i in todos:
            if int(i["t"]) < ms - 4 * NA_SALA_MS and i["sk"] != jog:
                tabela.delete_item(Key={"pk": i["pk"], "sk": i["sk"]})
    toca = []
    if jog == dono and d.get("porta") == 1:
        toca = [{"jogador": i["sk"], "nome": i["nome"]} for i in tudo_de("PORTA#" + dono, ConsistentRead=True) if i["estado"] == "toca" and int(i["t"]) > ms - TOCA_MS][:5]
    return {"agora": ms, **ao_vivo(jog, dono, ms, outros), "espera": 1 if outros or toca else 6, "toca": toca, "voz": os.environ.get("VOZ", "") if outros and voz_cabe(0) else "", "v": max([int(i["v"]) for i in outros if i["sk"] == dono], default=0),
            "gente": [{"jogador": i["sk"], "nome": i["nome"], "t": int(i["t"]), "cara": int(i["cara"]), "fala": int(i["fala"]), "vez": int(i["vez"]), "passos": json.loads(i["passos"])} for i in outros]}


def ao_vivo(jog, dono, ms, outros):
    """A ficha para o repetidor do movimento (ao_vivo.py). Vale por 45 segundos: quem perde o lugar aqui, perde lá também."""
    if not outros or not os.environ.get("AOVIVO"):
        return {}
    corpo = bytes.fromhex(dono) + bytes.fromhex(jog) + (ms // 1000 + 45).to_bytes(4, "big")
    return {"ao_vivo": {"onde": os.environ["AOVIVO"], "ficha": (corpo + hmac.new(os.environ["AOVIVO_SEGREDO"].encode(), corpo, hashlib.sha256).digest()[:16]).hex()}}


def contar(dono, pessoas, ms):
    if pessoas:
        tabela.put_item(Item={"pk": "GENTE", "sk": dono, "n": len(pessoas), "dono": any(i["sk"] == dono for i in pessoas), "t": ms, "expira": ms // 1000 + 3600})
    else:
        tabela.delete_item(Key={"pk": "GENTE", "sk": dono})


# ------------------------------------------------------------------ voz

voz_perto = {}                                       # dono -> [hora, quem está lá], para não ler a tabela a cada mensagem
voz_dia = {"dia": 0, "novas": 0, "total": 0, "t": 0}      # a conta do dia. Cada cópia do servidor soma a sua parte aos poucos
carteiro = None
entregas = ThreadPoolExecutor(LOTACAO)


def voz_cabe(n):
    """Soma n mensagens à conta do dia e diz se ainda cabe mais. É o que impede uma conta alta na AWS."""
    t, dia = agora(), int(agora() // DIA)
    if voz_dia["dia"] != dia:
        voz_dia.update(dia=dia, novas=0, total=0, t=0)
    voz_dia["novas"] += n
    if t - voz_dia["t"] > 60 or voz_dia["novas"] >= 500:
        r = tabela.update_item(Key={"pk": "VOZ", "sk": str(dia)}, UpdateExpression="ADD n :n SET expira = :e", ReturnValues="ALL_NEW",
                               ExpressionAttributeValues={":n": voz_dia["novas"], ":e": (dia + 40) * DIA})
        voz_dia.update(novas=0, total=int(r["Attributes"]["n"]), t=t)
    return voz_dia["total"] + voz_dia["novas"] < VOZ_POR_DIA


def mandar(con, dados):
    """Falso se a pessoa já desligou."""
    global carteiro
    if not carteiro:
        carteiro = boto3.client("apigatewaymanagementapi", endpoint_url=os.environ["VOZ"].replace("wss:", "https:"),
                                config=Config(max_pool_connections=LOTACAO, connect_timeout=2, read_timeout=2, retries={"max_attempts": 0}))
    try:
        carteiro.post_to_connection(ConnectionId=con, Data=dados)
    except ClientError as e:
        return e.response["Error"]["Code"] != "GoneException"
    except BotoCoreError:
        pass      # um pedaço de voz perdido não faz falta
    return True


def voz_gente(dono):
    ms = int(agora() * 1000)
    if dono in voz_perto and 0 <= ms - voz_perto[dono][0] < 1000:
        return voz_perto[dono][1]
    if len(voz_perto) > 200:
        voz_perto.clear()
    lugar = {i["sk"]: json.loads(i["passos"])[-5:] for i in tudo_de("SALA#" + dono) if int(i["t"]) > ms - NA_SALA_MS}
    g = {i["sk"]: {"con": i["con"], "mudos": i.get("mudos") or (), "lugar": lugar[i["sk"]][1:4]} for i in tudo_de("VOZ#" + dono) if len(lugar.get(i["sk"], ())) == 5}
    voz_perto[dono] = [ms, g]
    return g


def voz(con, corpo):
    """A ligação fica aberta. A primeira mensagem diz quem é; as outras trazem 0,2 segundo de voz cada uma."""
    try:
        d = json.loads(corpo)
    except ValueError:
        d = None
    if not isinstance(d, dict):
        return
    dono = texto(d, "dono", JOGADOR)
    if "chave" in d or "acesso" in d:
        jog, eu = quem(d), pegar("SALA#" + dono, quem(d))
        mudos = d.get("mudos") if isinstance(d.get("mudos"), list) else []
        if not eu or int(eu["t"]) < agora() * 1000 - NA_SALA_MS:
            return mandar(con, '{"voz":0}')
        tabela.put_item(Item={"pk": "VOZ#" + dono, "sk": jog, "con": con, "mudos": [m for m in mudos[:300] if isinstance(m, str) and re.fullmatch(JOGADOR, m)], "expira": int(agora()) + 3 * 3600})
        voz_perto.pop(dono, None)
        return mandar(con, '{"voz":1}')
    som = texto(d, "a", r"[A-Za-z0-9+/=]{8,%d}" % VOZ_LETRAS)
    g = voz_gente(dono)
    jog = next((j for j, p in g.items() if p["con"] == con), None)      # só fala quem está nesta fazenda, com a própria ligação
    if not jog:
        return
    ouvem = [(j, p["con"]) for j, p in g.items() if j != jog and jog not in p["mudos"] and sum((a - b) ** 2 for a, b in zip(p["lugar"], g[jog]["lugar"])) <= VOZ_CM ** 2]
    if not voz_cabe(1 + len(ouvem)):
        return
    dados = json.dumps({"j": jog, "n": inteiro(d, "n", 0, 10 ** 9), "a": som}, separators=(",", ":"))
    for (j, c), chegou in zip(ouvem, entregas.map(lambda o: mandar(o[1], dados), ouvem)):
        if not chegou:      # só apaga se ele não abriu outra ligação no meio tempo
            g.pop(j, None)
            try:
                tabela.delete_item(Key={"pk": "VOZ#" + dono, "sk": j}, ConditionExpression=Attr("con").eq(c))
            except ClientError:
                pass


# ------------------------------------------------------------------ nome e dados do jogador

def miolo(nome):
    """'João-Zé 1' e 'joaoze1' são o mesmo nome."""
    return "".join(c for c in unicodedata.normalize("NFKD", nome).casefold() if c.isalnum())


def parece(nome):
    """O que se lê de longe: I maiúsculo, l e 1 são o mesmo risco, e 0 é igual a O."""
    return "".join("l" if c in "Il1" else "o" if c == "0" else c.casefold() for c in unicodedata.normalize("NFKD", nome) if c.isalnum())


# Palavras que não entram nem no meio de um nome, e as que só não valem como palavra inteira, porque aparecem dentro de outras.
FEIAS = ("caralh", "porra", "bucet", "piroca", "boquet", "arrombad", "viado", "viadin", "putari", "filhodaput", "filhadaput", "foder", "fodase", "fodid", "vagabund", "estupr", "pedofil",
         "hitler", "nazis", "macacopreto", "pretomacaco", "fuck", "nigg", "faggot", "pussy", "xoxot", "xereca", "punhet", "cuzao", "cuzinh", "merda", "retardad", "mongoloid", "kukluxklan")
FEIAS_SOZINHAS = {"cu", "puta", "puto", "putas", "putos", "pica", "rola", "foda", "bosta", "nazi", "sexo", "porno", "bicha", "sapatao", "crioulo", "corno", "vadia", "rape", "cock", "dick", "shit", "bitch", "cunt", "slut", "whore", "fdp", "vsf", "pqp", "tnc"}
RESERVADOS = ("admin", "moderador", "suporte", "support", "oficial", "official", "wheytoamillion", "servidor", "desenvolvedor")
RESERVADOS_SOZINHOS = {"adm", "mod", "staff", "sistema", "system", "equipe", "bloqueado"}
TROCAS = str.maketrans("013457@$", "oieastas")


def nome_proibido(nome):
    """Confere também com números no lugar de letras e com as letras separadas ou repetidas."""
    simples = "".join(c for c in unicodedata.normalize("NFKD", nome).casefold() if not unicodedata.combining(c))
    for jeito in (simples, simples.translate(TROCAS)):
        palavras = re.findall(r"[a-z0-9]+", jeito)
        junto = "".join(palavras)
        curto = re.sub(r"(.)\1+", r"\1", junto)
        soltas = set(palavras) | {junto, re.sub(r"\d+$", "", junto), curto}
        if any(x in y for x in FEIAS + RESERVADOS for y in (junto, curto)) or soltas & (FEIAS_SOZINHAS | RESERVADOS_SOZINHOS):
            return True
    return False


def dar_nome(d):
    nome = " ".join(unicodedata.normalize("NFC", d["nome"]).split()) if isinstance(d.get("nome"), str) else ""
    m = miolo(nome)
    if not re.fullmatch(r"[\w .\-]{3,16}", nome) or not 3 <= len(m) <= 40:
        raise Erro(400, "O nome precisa ter de 3 a 16 letras ou números")
    jog = quem(d, True)
    eu = pegar("JOG#" + jog)
    if not eu or eu["nome"] != nome:      # quem já tinha o nome antes desta regra continua com ele
        if not all(c in "0123456789 _.-" or unicodedata.name(c, "").startswith("LATIN ") for c in nome):
            raise Erro(400, "Use só letras de A a Z, com ou sem acento, e números")
        if nome_proibido(nome):
            raise Erro(400, "Este nome não pode ser usado. Escolha outro")
    return trocar_nome(jog, nome, m)


def trocar_nome(jog, nome, m, bloquear=False):
    eu = pegar("JOG#" + jog)
    antigo = eu["miolo"] if eu else None
    tinha = {antigo, eu.get("parece", antigo)} if eu else set()
    quero = {m, parece(nome)}
    acoes = [("Put", {"Item": {"pk": "JOG#" + jog, "sk": "A", "nome": nome, "miolo": m, "parece": parece(nome)},
                      "ConditionExpression": Attr("miolo").eq(antigo) if eu else Attr("pk").not_exists()})]
    for n in sorted(quero):
        acoes.append(("Put", {"Item": {"pk": "NOME#" + n, "sk": "A", "dono": jog}, "ConditionExpression": Attr("pk").not_exists() | Attr("dono").eq(jog)}))
    for n in sorted(tinha - quero):
        acoes.append(("Put", {"Item": {"pk": "NOME#" + n, "sk": "A", "dono": "bloqueado"}}) if bloquear else ("Delete", {"Key": {"pk": "NOME#" + n, "sk": "A"}}))
    if not juntas(*acoes):
        raise Erro(409, "Este nome já tem dono, ou é igual ao de outro jogador à primeira vista")
    melhores = tudo_de("JOG#" + jog, KeyConditionExpression=Key("pk").eq("JOG#" + jog) & Key("sk").begins_with("MEL#"))
    for onde in [{"pk": "JOG#" + jog, "sk": "FAZ"}] + [{"pk": "RANK#" + m["sk"][4:], "sk": m["ordem"]} for m in melhores]:
        try:
            tabela.update_item(Key=onde, UpdateExpression="SET nome = :n", ConditionExpression=Attr("pk").exists(), ExpressionAttributeValues={":n": nome})
        except ClientError as e:
            if e.response["Error"]["Code"] != "ConditionalCheckFailedException":
                raise
    return {"nome": nome}


def recuperar(d):
    """Quem tem o código do jogador recebe de volta o nome e a porta da fazenda, para continuar em outro computador."""
    jog = quem(d)
    eu = pegar("JOG#" + jog)
    if not eu:
        raise Erro(404, "Este código não é de nenhum jogador")
    return {"nome": eu["nome"], "porta": int((pegar("JOG#" + jog, "FAZ") or {}).get("porta", 0))}


def apagar(d):
    jog = quem(d, True)
    if d.get("tudo") is not True:
        return {"apagados": limpar(jog, False)}
    # a própria conta está sendo apagada: vão junto todos os jogadores que ela já teve e as partidas
    todos = {jog} | set(conta_do(resumo(d, "acesso")).get("jogadores", ())) if "acesso" in d else {jog}
    return {"apagados": sum(limpar(j, True) for j in todos)}


def limpar(jog, tudo):
    fechar(jog)
    tirar_passos(jog)      # antes do resto: se faltar tempo, quem pediu ainda pode pedir de novo
    itens = [i for i in tudo_de("JOG#" + jog) if tudo or i["sk"] != "CONTA" and not i["sk"].startswith(tuple(VAGAS.values()))]
    for i in itens:
        if i["sk"] == "MAPA":
            tirar_mapa(i)
    with tabela.batch_writer() as lote:
        for i in itens:
            if i["sk"].startswith("MEL#"):
                lote.delete_item(Key={"pk": "RANK#" + i["sk"][4:], "sk": i["ordem"]})
                lote.delete_item(Key={"pk": "REG#" + i["reg"], "sk": "A"})
            elif i["sk"] == "A":
                for n in {i["miolo"], i.get("parece", i["miolo"])}:
                    lote.delete_item(Key={"pk": "NOME#" + n, "sk": "A"})
            lote.delete_item(Key={"pk": i["pk"], "sk": i["sk"]})
    return len(itens)


# ------------------------------------------------------------------ o registro das ações

# Tudo que aparece em frase no registro. O jogo manda só os códigos e os números: nenhum texto livre entra aqui.
ITENS = {"gir": ("a", "vaca Gir Leiteiro", "vacas Gir Leiteiro"), "girolando": ("a", "vaca Girolando", "vacas Girolando"), "jersey": ("a", "vaca Jersey", "vacas Jersey"),
         "pardo": ("a", "vaca Pardo-Suíço", "vacas Pardo-Suíço"), "holandesa": ("a", "vaca Holandesa", "vacas Holandesa"),
         "cercado": ("a", "plataforma de ordenha", "plataformas de ordenha"), "alimentador": ("o", "alimentador", "alimentadores"), "posto": ("o", "posto de coleta", "postos de coleta"),
         "receptor": ("o", "receptor", "receptores"), "maquina": ("a", "máquina de whey", "máquinas de whey"), "embaladora": ("a", "embaladora", "embaladoras"),
         "esteira": ("o", "metro de esteira", "metros de esteira"), "rapida": ("o", "metro de esteira rápida", "metros de esteira rápida"), "tubo": ("o", "metro de tubo", "metros de tubo"),
         "cruzamento": ("o", "cruzamento", "cruzamentos"), "vaga": ("o", "caminhão extra", "caminhões extras"), "pote": ("o", "pote de whey", "potes de whey")}
NOME_SKILL = dict(zip(SKILLS, ["Pasto melhor", "Bom negociador", "Obra barata", "Rebanho forte", "Máquinas reguladas", "Compra em lote", "Transporte barato", "Produção máxima", "Coleta automática", "Esteira firme", "Whey concentrado"]))
NOME_MISSAO = ["Primeiro pote", "Primeira venda", "Esteira até o caminhão", "Primeira skill", "Segunda vaca", "Raça nova", "Caminhão cheio", "Sem gargalo", "Cocho sempre cheio", "Máquina em dobro",
               "Rebanho de 10", "Linha forte", "Especialista", "Fábrica grande", "Frota", "Rebanho de 50"]
NOME_PATENTE = ["Bronze", "Prata", "Ouro", "Diamante"]
NOME_FALA = ["Oi!", "Que fazenda bonita!", "Como você montou isto?", "Vem ver a minha fazenda!", "Olha isto aqui!", "Obrigado!", "Sim", "Não", "Tchau!"]
NOME_TELA = {"loja": "a loja", "skills": "as skills", "ranking": "o ranking", "missoes": "as missões", "patentes": "as patentes", "fazendas": "a lista de fazendas", "prefs": "as preferências"}
milhar = lambda v: f"{int(v):,}".replace(",", ".")
dinheiro = lambda v: "$ " + milhar(v)
relogio = lambda ms: f"{int(ms) // 3_600_000} h {int(ms) // 60_000 % 60:02d} min" if ms >= 3_600_000 else f"{int(ms) // 60_000} min" if ms >= 60_000 else "menos de 1 min"
itens = lambda e: f"{milhar(e['n'])} {ITENS[e['i']][1 if e['n'] == 1 else 2]}"
um = lambda i: ("uma " if ITENS[i][0] == "a" else "um ") + ITENS[i][1]
vezes = lambda e: "" if e["n"] == 1 else f" ({e['n']} vezes)"
# A frase de cada ação. n: quantas vezes ou quantos itens; i e p: itens; v: dinheiro ou tempo; k: qual delas.
ACOES = {
    "entrou": lambda e: "entrou no jogo",
    "saiu": lambda e: f"saiu do jogo depois de {relogio(e['v'])}",
    "comecou": lambda e: "começou uma partida nova",
    "terminou": lambda e: f"terminou a partida: chegou a $ 1.000.000 em {relogio(e['v'])}",
    "comprou": lambda e: f"comprou e colocou {itens(e)}" + (" com a plataforma" if e.get("k") == "plataforma" else "") + (f" por {dinheiro(e['v'])}" if e["v"] else " de graça"),
    "moveu": lambda e: f"mudou {itens(e)} de lugar",
    "girou": lambda e: f"girou {itens(e)}",
    "vendeu": lambda e: f"vendeu {itens(e)} por {dinheiro(e['v'])}",
    "demoliu": lambda e: f"demoliu {itens(e)} e recebeu {dinheiro(e['v'])}",
    "ligou": lambda e: f"ligou {um(e['i'])} a {um(e['p'])}{vezes(e)}",
    "desligou": lambda e: f"desligou {um(e['i'])} de {um(e['p'])}{vezes(e)}",
    "cocho": lambda e: f"encheu o cocho{vezes(e)}",
    "pegou": lambda e: f"pegou {itens(e)}",
    "largou": lambda e: f"largou {itens(e)}",
    "lancou": lambda e: f"lançou {itens(e)}",
    "caminhao": lambda e: f"despachou o caminhão com {milhar(e['v'])} {'pote' if e['v'] == 1 else 'potes'}{vezes(e)}",
    "skill": lambda e: f"fez uma melhoria: {NOME_SKILL[e['k']]}",
    "missao": lambda e: f"cumpriu a missão: {NOME_MISSAO[int(e['k'])]}",
    "patente": lambda e: f"subiu para a patente {NOME_PATENTE[int(e['k'])]}",
    "abriu": lambda e: f"abriu {NOME_TELA[e['k']]}{vezes(e)}",
    "sem_dinheiro": lambda e: f"tentou comprar {itens({**e, 'n': 1})}, mas faltou dinheiro{vezes(e)}",
    "sem_espaco": lambda e: f"tentou colocar {itens({**e, 'n': 1})}, mas não cabia{vezes(e)}",
    "longe": lambda e: f"tentou abrir a loja longe da casa{vezes(e)}",
    "visitou": lambda e: "foi visitar outra fazenda",
    "voltou": lambda e: "voltou para a sua fazenda",
    "recebeu": lambda e: "recebeu uma visita" if e["n"] == 1 else f"recebeu {e['n']} visitas",
    "chat": lambda e: f'conversou no chat: "{NOME_FALA[int(e["k"])]}"{vezes(e)}',
    "microfone": lambda e: {"1": "ligou", "0": "desligou"}[e["k"]] + f" o microfone{vezes(e)}",
}
PASSOS_DIAS = 90             # depois disso, a tabela apaga sozinha
PASSOS_LOTE = 200            # ações em um pedido
PASSOS_LOTES_DIA = 1500      # pedidos de um jogador por dia. O jogo manda 12 por hora
PASSOS_VER = 5000            # ações que a tela do dono mostra de uma vez
dia_de = lambda ms: time.strftime("%Y-%m-%d", time.gmtime(ms / 1000 - 3 * 3600))      # o dia no horário de Brasília
hora_de = lambda ms: time.strftime("%d/%m/%Y %H:%M:%S", time.gmtime(ms / 1000 - 3 * 3600))


def frase(jog, e):
    return f"Usuário (ID {jog[:6]}) {ACOES[e['a']](e)}"


def passo_certo(x):
    """Só o que tem frase entra, e só os campos conhecidos. O resto cai fora, sem derrubar o pedido."""
    if not isinstance(x, dict):
        return None
    e = {"n": 1, "v": 0}
    for c in "aipkj":
        if c in x:
            if not isinstance(x[c], str) or not re.fullmatch(r"[a-z0-9_]{1,16}", x[c]):
                return None
            e[c] = x[c]
    for c, teto in (("q", 10 ** 14), ("n", 10 ** 6), ("v", 10 ** 12)):
        if c in x:
            if isinstance(x[c], bool) or not isinstance(x[c], (int, float)) or not 0 <= x[c] <= teto:
                return None
            e[c] = int(x[c])
    try:
        frase("", e)
        return e if e["q"] and e["n"] else None
    except (KeyError, IndexError, ValueError):
        return None


def passos(d):
    """As ações de quem aceitou, em lotes. O mesmo lote mandado de novo não repete nada: ele cai no mesmo lugar da tabela."""
    jog = quem(d, True)
    if d.get("tirar") is True:
        return {"tirados": tirar_passos(jog)}
    versao, lote, l = texto(d, "versao", VERSAO), texto(d, "lote", r"[0-9a-f]{16}"), d.get("passos")
    if not isinstance(l, list) or len(l) > PASSOS_LOTE:
        raise Erro(400, "campo inválido: passos")
    ms, dias = int(agora() * 1000), {}
    for e in filter(None, map(passo_certo, l)):
        if ms - PASSOS_DIAS * DIA * 1000 < e["q"] < ms + 300_000:
            dias.setdefault(dia_de(e["q"]), []).append(e)
    for dia, do_dia in dias.items():
        expira = do_dia[0]["q"] // 1000 + PASSOS_DIAS * DIA
        try:
            tabela.update_item(Key={"pk": "PASSOS#" + dia, "sk": jog}, UpdateExpression="SET expira = :e ADD lotes :um", ConditionExpression=Attr("lotes").not_exists() | Attr("lotes").lt(PASSOS_LOTES_DIA),
                               ExpressionAttributeValues={":e": expira, ":um": 1})
        except ClientError as x:
            if x.response["Error"]["Code"] != "ConditionalCheckFailedException":
                raise
            raise Erro(429, "ações demais por hoje")
        tabela.put_item(Item={"pk": "PASSOS#" + jog, "sk": f"{dia}#{do_dia[0]['q']:014d}#{lote}", "versao": versao, "expira": expira, "passos": json.dumps(do_dia, separators=(",", ":"))})
    return {"guardados": sum(map(len, dias.values()))}


def tirar_passos(jog):
    l = [i["sk"] for i in tudo_de("PASSOS#" + jog, ProjectionExpression="sk")]
    with tabela.batch_writer() as lote:
        for sk in l:
            lote.delete_item(Key={"pk": "PASSOS#" + jog, "sk": sk})
        for dia in {sk[:10] for sk in l}:
            lote.delete_item(Key={"pk": "PASSOS#" + dia, "sk": jog})
    return len(l)


def painel_passos(d):
    """Para o dono do jogo estudar. Do mais novo para o mais antigo."""
    de, ate, quem_e, acao = texto(d, "de", r"\d{4}-\d\d-\d\d"), texto(d, "ate", r"\d{4}-\d\d-\d\d"), texto(d, "id", r"[0-9a-f]{0,24}"), texto(d, "acao", r"\w{0,16}")
    try:
        ini, fim_ = (calendar.timegm(time.strptime(x, "%Y-%m-%d")) for x in (de, ate))
    except ValueError:
        raise Erro(400, "Essa data não existe")
    if not 0 <= fim_ - ini <= 30 * DIA:
        raise Erro(400, "Escolha um período de até 31 dias")
    lista, jogadores, cortou = [], set(), False
    for t in range(fim_, ini - 1, -DIA):
        dia, do_dia = time.strftime("%Y-%m-%d", time.gmtime(t)), []
        for j in tudo_de("PASSOS#" + dia):
            if not j["sk"].startswith(quem_e):
                continue
            jogadores.add(j["sk"])
            for i in tudo_de("PASSOS#" + j["sk"], KeyConditionExpression=Key("pk").eq("PASSOS#" + j["sk"]) & Key("sk").begins_with(dia)):
                do_dia += [{"quando": hora_de(e["q"]), "q": e["q"], "id": j["sk"], "acao": e["a"], "frase": frase(j["sk"], e), "quantos": e["n"], "versao": i["versao"], "partida": e.get("j", ""),
                            "detalhes": " ".join(f"{c}={e[c]}" for c in "ipkv" if e.get(c))} for e in json.loads(i["passos"]) if acao in ("", e["a"])]
        lista += sorted(do_dia, key=lambda e: e["q"])[::-1]
        if len(lista) >= PASSOS_VER:
            cortou = len(lista) > PASSOS_VER or t > ini
            break
    return {"passos": lista[:PASSOS_VER], "jogadores": len(jogadores), "cortou": cortou, "acoes": list(ACOES)}


# ------------------------------------------------------------------ a partida na conta

def nuvem(d):
    """A partida de quem tem conta, para continuar em outro computador. O servidor não abre o arquivo: só guarda.
    Cada cópia tem um número, e quem manda diz qual foi a última que viu. Se outro computador mandou uma depois, quem decide é a pessoa."""
    if "acesso" not in d:
        raise Erro(403, "Só para quem entrou na conta")
    jog = quem(d, True)
    pk, sk, modo = "JOG#" + jog, "NUV", d.get("modo")
    if "modo" in d:      # o jogo de antes da 0.30 tem uma partida só, e não diz o modo
        if not isinstance(modo, str) or modo not in VAGAS:
            raise Erro(400, "campo inválido: modo")
        sk = VAGAS[modo]
        passar_antiga(jog)
    tem = pegar(pk, sk)
    vez = int(tem["vez"]) if tem else 0
    if "pegar" in d:
        copia = pegar(pk, f"{sk}#{vez % 3}") if tem and not tem.get("vazia") and d["pegar"] == vez else None
        if not copia or copia["vez"] != vez:
            raise Erro(409, "A partida da conta mudou. Tente de novo")
        folga(jog, tem)
        return {"vez": vez, "dados": base64.b64encode(copia["dados"].value).decode()}
    if d.get("esvaziar") is True and modo:
        return esvaziar(d, pk, sk, modo, tem, vez)
    if "guardar" not in d:
        return {"tem": cartao_nuvem(tem), **({"modo": modo, "outro": cartao_nuvem(pegar(pk, VAGAS["livre" if modo == "corrida" else "corrida"]))} if modo else {})}
    try:
        dados = base64.b64decode(d["guardar"], validate=True)
    except (TypeError, ValueError):
        dados = b""
    if not 40 <= len(dados) <= NUVEM_BYTES:
        raise Erro(400, "campo inválido: guardar")
    partida, t = texto(d, "partida", PARTIDA), d.get("tempo")
    if isinstance(t, bool) or not isinstance(t, (int, float)) or not 0 <= t <= 10 ** 9:
        raise Erro(400, "campo inválido: tempo")
    if inteiro(d, "antes", 0, 10 ** 12) != vez:
        raise Erro(409, "A sua conta tem outra partida", tem=cartao_nuvem(tem))
    ms = int(agora() * 1000)
    dia = ms // 86_400_000
    n = int(tem["n"]) + 1 if tem and tem["dia"] == dia else 1
    if n > NUVEM_POR_DIA:
        raise Erro(429, "Muitas cópias hoje. A partida continua salva no computador")
    novo = {"pk": pk, "sk": sk, **({"modo": modo} if modo else {}), "vez": vez + 1, "partida": partida, "tempo": str(t), "fat": inteiro(d, "fat", 0, 10 ** 12), "fim": d.get("fim") is True, "quando": ms, "dia": dia, "n": n}
    acoes = [("Put", {"Item": novo, "ConditionExpression": Attr("vez").eq(vez) if tem else Attr("pk").not_exists()}),
             ("Put", {"Item": {"pk": pk, "sk": f"{sk}#{(vez + 1) % 3}", "vez": vez + 1, "dados": dados}})]
    if tem and not tem.get("vazia") and (tem["partida"] != partida or d.get("outra") is True):
        velha = pegar(pk, f"{sk}#{vez % 3}")
        if velha:
            acoes.append(("Put", {"Item": {**velha, "sk": sk + "#antes"}}))
    if not juntas(*acoes):
        raise Erro(409, "A sua conta tem outra partida", tem=cartao_nuvem(pegar(pk, sk)))
    return {"vez": vez + 1}


def vaga_vazia(pk, sk, modo, vez):
    """Fica no lugar da partida que saiu da vaga: sem ela, outro computador mandaria de volta a cópia velha que ainda tem."""
    ms = int(agora() * 1000)
    return {"pk": pk, "sk": sk, "modo": modo, "vazia": True, "vez": vez, "partida": "", "tempo": "0", "fat": 0, "fim": False, "quando": ms, "dia": ms // 86_400_000, "n": 1}


def esvaziar(d, pk, sk, modo, tem, vez):
    """A pessoa apagou a fazenda deste modo ou levou a da corrida para o Modo livre. A última cópia ainda fica à parte."""
    if inteiro(d, "antes", 0, 10 ** 12) != vez:
        raise Erro(409, "A sua conta tem outra partida", tem=cartao_nuvem(tem))
    if not tem or tem.get("vazia"):
        return {"vez": vez}
    acoes = [("Put", {"Item": {**vaga_vazia(pk, sk, modo, vez + 1), "dia": tem["dia"], "n": tem["n"]}, "ConditionExpression": Attr("vez").eq(vez)})]
    velha = pegar(pk, f"{sk}#{vez % 3}")
    if velha:
        acoes.append(("Put", {"Item": {**velha, "sk": sk + "#antes"}}))
    if not juntas(*acoes):
        raise Erro(409, "A sua conta tem outra partida", tem=cartao_nuvem(pegar(pk, sk)))
    return {"vez": vez + 1}


def passar_antiga(jog):
    """Antes da 0.30 havia uma partida por conta. A que já tinha batido a meta passa para a vaga do Modo livre, com as cópias.
    A que ainda corre fica onde está, e é a do Speed run."""
    pk, tem = "JOG#" + jog, pegar("JOG#" + jog, "NUV")
    if not tem or "modo" in tem or not (tem["fim"] or int(tem["fat"]) >= META) or pegar(pk, VAGAS["livre"]):
        return
    vez, livre = int(tem["vez"]), VAGAS["livre"]
    acoes = [("Put", {"Item": {**tem, "sk": livre, "modo": "livre"}, "ConditionExpression": Attr("pk").not_exists()}),
             ("Put", {"Item": vaga_vazia(pk, "NUV", "corrida", vez), "ConditionExpression": Attr("vez").eq(vez) & Attr("modo").not_exists()})]
    for fim in ("#0", "#1", "#2", "#antes"):
        copia = pegar(pk, "NUV" + fim)
        if copia:
            acoes += [("Put", {"Item": {**copia, "sk": livre + fim}}), ("Delete", {"Key": {"pk": pk, "sk": "NUV" + fim}})]
    juntas(*acoes)      # se outro pedido passou na frente, foi ele que a levou


def cartao_nuvem(tem):
    return {**({"vazia": True} if tem.get("vazia") else {}), "vez": int(tem["vez"]), "partida": tem["partida"], "tempo": float(tem["tempo"]), "fat": int(tem["fat"]), "fim": tem["fim"], "quando": int(tem["quando"])} if tem else None


def folga(jog, tem):
    """O outro computador desligou sem mandar a última cópia: os poucos minutos perdidos não contam como arquivo antigo no ranking.
    O relógio da corrida não volta."""
    p, t = pegar("JOG#" + jog, "PAR#" + tem["partida"]), int(float(tem["tempo"]) * 1000)
    if p and not p.get("fim") and 0 < int(p["tempo"]) - t <= NUVEM_ATRASO_MS and int(p.get("voltas", 0)) < NUVEM_VOLTAS:
        gravar_partida(jog, tem["partida"], p, {**p, "tempo": t, "voltas": int(p.get("voltas", 0)) + 1})


# ------------------------------------------------------------------ mapas para o mentor

def ficha(planta, vacas, sk):
    """O resumo da fazenda. Aqui as contas são exatas: o mentor só explica, não calcula."""
    n = dict.fromkeys(PECAS, 0)
    for tipo in planta[::4]:
        n[PECAS[tipo]] += 1
    racas = [vacas[1::2].count(r) for r in range(RACAS_VACA)]
    vezes = 1.25 ** (("reguladas" in sk) + ("maxima" in sk))
    leite = sum(q * l for q, l in zip(racas, LEITE)) * 1.2 ** (("pasto" in sk) + ("rebanho" in sk)) * 60 / (120 if "concentrado" in sk else 150)
    cabe = {"leite": leite, "coleta": n["posto"] * 10 * vezes, "maquinas": n["maquina"] * 10 * vezes, "embaladoras": n["embaladora"] * 15 * vezes}
    return {"pecas": n, "racas": racas, "skills": sk, "cabe": {k: round(v, 1) for k, v in cabe.items()}, "teto": round(min(cabe.values()), 1)}


def faixa(f):
    """Fazendas de tamanho parecido ficam juntas: cada faixa tem o dobro do leite da anterior."""
    return int(math.log2(f["cabe"]["leite"] + 1))


def tirar_mapa(velho):
    with tabela.batch_writer() as lote:
        lote.delete_item(Key={"pk": f"MAPAS#{int(velho['faixa'])}", "sk": velho["mapa"]})
        lote.delete_item(Key={"pk": "MAPA#" + velho["mapa"], "sk": "A"})


def mapa(d):
    jog = quem(d)
    velho = pegar("JOG#" + jog, "MAPA")
    if d.get("tirar") is True:
        if velho:
            tirar_mapa(velho)
            tabela.delete_item(Key={"pk": "JOG#" + jog, "sk": "MAPA"})
        return {"tirado": True}
    versao, planta, sk = texto(d, "versao", VERSAO), d.get("planta"), d.get("skills")
    fat, ppm, missao = inteiro(d, "fat", 0, 10 ** 12), inteiro(d, "ppm", 0, 100_000), inteiro(d, "missao", 0, MISSOES)
    if not planta_certa(planta, d) or not skills_certas(sk) or d.get("gargalo") not in GARGALOS:
        raise Erro(400, "campo inválido: planta, skills ou gargalo")
    vacas, hora = vacas_certas(d, planta), int(agora())
    if velho and hora - int(velho["hora"]) < MAPA_CADA:
        return {"guardado": False}
    f = {**ficha(planta, vacas, sk), "fat": fat, "missao": missao, "gargalo": d["gargalo"], "versao": versao}
    f["ppm"] = min(ppm, f["teto"])      # nunca mais do que a fábrica aguenta
    num, onde, expira = velho["mapa"] if velho else secrets.token_hex(12), faixa(f), hora + 180 * DIA
    resumo = json.dumps(f, separators=(",", ":"), ensure_ascii=False)
    tudo = zlib.compress(json.dumps({"planta": planta, "vacas": vacas}, separators=(",", ":")).encode(), 9)
    acoes = [("Put", {"Item": {"pk": "JOG#" + jog, "sk": "MAPA", "mapa": num, "faixa": onde, "hora": hora, "expira": expira, "ficha": resumo},
                      "ConditionExpression": Attr("hora").eq(velho["hora"]) if velho else Attr("pk").not_exists()}),
             ("Put", {"Item": {"pk": f"MAPAS#{onde}", "sk": num, "expira": expira, "ficha": resumo}}),
             ("Put", {"Item": {"pk": "MAPA#" + num, "sk": "A", "expira": expira, "tudo": tudo}})]
    if velho and int(velho["faixa"]) != onde:
        acoes.append(("Delete", {"Key": {"pk": f"MAPAS#{int(velho['faixa'])}", "sk": num}}))
    if not juntas(*acoes):
        raise Erro(503, "tente de novo")
    return {"guardado": True}


def distancia(a, b):
    """Zero é igual. Conta o tamanho de cada etapa, os caminhões e as skills."""
    d = sum(abs(math.log((a["cabe"][k] + 1) / (b["cabe"][k] + 1))) for k in a["cabe"])
    d += abs(math.log((a["pecas"]["vaga"] + 1) / (b["pecas"]["vaga"] + 1)))
    return d + 0.15 * len(set(a["skills"]) ^ set(b["skills"]))


def parecidas(d):
    """A minha fazenda e até 3 parecidas que rendem mais. Sem nome, sem planta e com o faturamento arredondado."""
    eu = pegar("JOG#" + quem(d), "MAPA")
    if not eu:
        raise Erro(404, "a sua fazenda ainda não chegou ao servidor")
    minha, onde, achei = json.loads(eu["ficha"]), int(eu["faixa"]), []
    for n in (onde - 1, onde, onde + 1):      # os números são sorteados: 100 de cada faixa já são uma boa amostra
        for i in tabela.query(KeyConditionExpression=Key("pk").eq(f"MAPAS#{n}") & Key("sk").gte(secrets.token_hex(12)), Limit=100)["Items"] + \
                tabela.query(KeyConditionExpression=Key("pk").eq(f"MAPAS#{n}"), Limit=100)["Items"]:
            if i["sk"] != eu["mapa"]:
                achei.append((i["sk"], json.loads(i["ficha"])))
    achei = list(dict(achei).values())
    longe = lambda f: distancia(minha, f)
    boas = sorted((f for f in achei if f["ppm"] > minha["ppm"] * 1.1 and longe(f) < 3), key=longe)[:3]
    return {"eu": minha, "comparadas": len(achei), "melhores": [{**f, "fat": int(float(f"{f['fat']:.1g}"))} for f in boas]}


def quantos_mapas():
    return sum(tabela.query(KeyConditionExpression=Key("pk").eq(f"MAPAS#{n}"), Select="COUNT")["Count"] for n in range(18))


def site(_q=None):
    i = pegar("SITE", certo=False) or {}
    return {"site": i.get("url", ""), "versao": i.get("versao", ""), "ausente": True, "sem_manutencao": True, "passos": True, "modos": True}      # ausente: este servidor confere a fazenda que andou com o jogo fechado


_exigida = {"t": -1e9, "v": ""}
LIVRES = ("/site", "/fim", "/apagar")      # quem ficou para trás ainda descobre onde baixar, entrega um tempo já feito e apaga os seus dados


def em_ordem(v):
    return [int(x) for x in v.split(".")]


def conferir_versao(caminho, tem):
    """Jogo de versão antiga não conversa mais com o servidor. Os de antes da 0.16 nem dizem a versão."""
    if caminho in LIVRES or caminho.startswith("/painel"):
        return
    if time.monotonic() - _exigida["t"] > 60:
        _exigida.update(t=time.monotonic(), v=site()["versao"])
    v = _exigida["v"]
    if v and not (re.fullmatch(VERSAO, tem) and em_ordem(tem) >= em_ordem(v)):
        raise Erro(426, f"Saiu a versão {v}. Atualize o jogo para continuar", atualizar=v)


# ------------------------------------------------------------------ página do dono do jogo

def embaralhar(senha, sal):
    return hashlib.scrypt(senha.encode(), salt=sal, n=2 ** 14, r=8, p=1, dklen=32)


def criar_senha(d):
    """Só abre com o código da pilha, que aparece no endereço Metricas, na conta da AWS do dono do jogo."""
    nova = d.get("nova")
    if not isinstance(nova, str) or not 10 <= len(nova) <= 60:
        raise Erro(400, "A senha precisa ter de 10 a 60 letras")
    sal = os.urandom(16)
    tabela.put_item(Item={"pk": "SENHA", "sk": "A", "sal": sal.hex(), "resumo": embaralhar(nova, sal).hex()})
    return {"criada": True}


def confere(d, campo):
    dado = d.get(campo)
    if not isinstance(dado, str) or len(dado) > 100:
        return False
    if campo == "codigo":
        return hmac.compare_digest(dado.encode(), os.environ["CODIGO"].encode())
    i = pegar("SENHA")
    if not i:
        raise Erro(409, "A senha ainda não foi criada. Abra o endereço Metricas que aparece na AWS")
    return hmac.compare_digest(embaralhar(dado, bytes.fromhex(i["sal"])).hex(), i["resumo"])


def entrar(d, ip, campo):
    tentar(ip, lambda: confere(d, campo), "Senha errada" if campo == "senha" else "Este endereço não vale. Copie de novo o Metricas que aparece na AWS")


def tentar(ip, confere, erro):
    """Depois de 10 erros, o endereço espera 10 minutos. O erro é contado antes de conferir, e devolvido se a senha
    estava certa: assim, muitas tentativas ao mesmo tempo não passam do limite."""
    chave, seg = {"pk": "IP#" + hashlib.sha256(ip.encode()).hexdigest()[:24], "sk": "A"}, int(agora())

    def contar_erro(como, valores, se):
        try:
            tabela.update_item(Key=chave, UpdateExpression=como, ExpressionAttributeValues=valores, ConditionExpression=se)
            return True
        except ClientError as e:
            if e.response["Error"]["Code"] != "ConditionalCheckFailedException":
                raise
            return False

    velho = Attr("pk").not_exists() | Attr("expira").lte(seg)
    if not contar_erro("SET erros = :um, expira = :e", {":um": 1, ":e": seg + 600}, velho) and \
            not contar_erro("SET expira = :e ADD erros :um", {":um": 1, ":e": seg + 600}, Attr("erros").lt(10)):
        raise Erro(429, "Muitas tentativas. Espere 10 minutos")
    if not confere():
        raise Erro(403, erro)
    contar_erro("ADD erros :um", {":um": -1}, Attr("erros").gt(0))


def painel_dados(d):
    r = {"pontos": [int(x) for x in PONTOS_EM], "versoes": [], "fazendas": fazendas({})["lista"], "mapas": quantos_mapas()}
    versoes = (pegar("VERSOES") or {}).get("v", set())
    for v in sorted(versoes, key=lambda x: [int(n) for n in x.split(".")], reverse=True)[:10]:
        soma = {}
        for sk in "AB":
            soma.update({k: int(n) for k, n in (pegar("MET#" + v, sk) or {}).items() if k not in ("pk", "sk")})
        r["versoes"].append({"versao": v, "soma": soma, "ranking": ranking({"versao": v})["lista"]})
    return r


def painel_remover(d):
    if d.get("so_nome"):
        jog = texto(d, "jogador", JOGADOR)
        for n in range(20):
            novo = f"Fazendeiro {int.from_bytes(os.urandom(2), 'big') % 9000 + 1000}"
            try:
                return trocar_nome(jog, novo, miolo(novo), True)
            except Erro:
                pass
        raise Erro(503, "tente de novo")
    versao, reg = texto(d, "versao", VERSAO), texto(d, "reg", r"[0-9a-f]{24}\.[0-9a-f]{32}")
    jog, partida = reg.split(".")
    mel = pegar("JOG#" + jog, "MEL#" + versao)
    if not mel or mel["reg"] != reg:
        raise Erro(404, "este tempo já não está no ranking")
    juntas(("Delete", {"Key": {"pk": "RANK#" + versao, "sk": mel["ordem"]}}), ("Delete", {"Key": {"pk": "REG#" + reg, "sk": "A"}}),
           ("Delete", {"Key": {"pk": "JOG#" + jog, "sk": "MEL#" + versao}}),
           ("Update", {"Key": {"pk": "JOG#" + jog, "sk": "PAR#" + partida}, "UpdateExpression": "SET motivo = :m", "ExpressionAttributeValues": {":m": "removido"}}))
    return {"removido": True}


# ------------------------------------------------------------------ entrada

def pagina():
    if PAINEL:
        return PAINEL
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "painel.html"), encoding="utf-8") as f:
        return f.read()


def atender(metodo, caminho, q, corpo, ip):
    if metodo == "GET":
        if caminho == "/ranking":
            return ranking(q)
        if caminho == "/registro":
            return registro(q)
        if caminho == "/fazendas":
            return fazendas(q)
        if caminho == "/fazenda":
            return ver_fazenda(q)
        if caminho == "/site":
            return site()
        raise Erro(404, "não existe")
    acao = {"/sinal": sinal, "/fim": fim, "/nome": dar_nome, "/recuperar": recuperar, "/conta": ligar, "/nuvem": nuvem, "/apagar": apagar, "/fazenda": fazenda, "/sala": sala, "/atender": atender_porta, "/mapa": mapa, "/passos": passos, "/painel/passos": painel_passos, "/parecidas": parecidas, "/painel/dados": painel_dados, "/painel/senha": criar_senha, "/painel/remover": painel_remover}.get(caminho)
    if caminho == "/entrar":
        acao = lambda d: bater(d, ip)
    if metodo != "POST" or not acao:
        raise Erro(404, "não existe")
    if len(corpo) > 700_000:
        raise Erro(413, "grande demais")
    try:
        d = json.loads(corpo)
    except ValueError:
        d = None
    if not isinstance(d, dict):
        raise Erro(400, "pedido inválido")
    if caminho.startswith("/painel/"):
        entrar(d, ip, "codigo" if caminho == "/painel/senha" else "senha")
    return acao(sem_velhas(d))


def handler(evento, _contexto=None):
    if "connectionId" in evento["requestContext"]:
        try:
            voz(evento["requestContext"]["connectionId"], evento.get("body") or "")
        except Erro:
            pass
        return {"statusCode": 200}
    http = evento["requestContext"]["http"]
    cabecalho = {"content-type": "application/json; charset=utf-8", "cache-control": "no-store", "x-content-type-options": "nosniff"}
    if http["method"] == "GET" and evento["rawPath"] == "/painel":
        cabecalho.update({"content-type": "text/html; charset=utf-8", "x-frame-options": "DENY", "referrer-policy": "no-referrer",
                          "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'"})
        return {"statusCode": 200, "headers": cabecalho, "body": pagina()}
    corpo = evento.get("body") or ""
    if evento.get("isBase64Encoded"):
        corpo = base64.b64decode(corpo)
    try:
        conferir_versao(evento["rawPath"], (evento.get("headers") or {}).get("x-jogo", ""))
        codigo, r = 200, atender(http["method"], evento["rawPath"], evento.get("queryStringParameters") or {}, corpo, http.get("sourceIp", ""))
    except Erro as e:
        codigo, r = e.codigo, {"erro": e.texto, **e.mais}
    return {"statusCode": codigo, "headers": cabecalho, "body": json.dumps(r, ensure_ascii=False)}
