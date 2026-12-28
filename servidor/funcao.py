"""Servidor do ranking mundial e das métricas (ficha 05). Roda na AWS Lambda, com uma tabela DynamoDB.

Um arquivo só: servidor/montar.py coloca este código dentro de servidor/modelo.yaml.

O que fica na tabela (pk / sk):
  JOG#<jogador> / A              nome do jogador
  JOG#<jogador> / PAR#<partida>  até onde a partida chegou e se ainda vale para o ranking
  JOG#<jogador> / MEL#<versão>   melhor tempo do jogador naquela versão
  NOME#<nome>   / A              de quem é o nome
  RANK#<versão> / <tempo...>     a lista em ordem de tempo
  REG#<registro>/ A              skills e planta da fábrica
  MET#<versão>  / A e B          somas das métricas, sem ligação com o jogador
  SENHA         / A              a senha da página de métricas, embaralhada
"""
import base64
import hashlib
import hmac
import json
import os
import re
import time
import unicodedata
import zlib

import boto3
from boto3.dynamodb.conditions import Attr, ConditionExpressionBuilder, Key
from botocore.exceptions import ClientError

PAINEL = None      # montar.py coloca aqui o conteúdo de painel.html

META = 1_000_000
POTE = 130
CAPITAL = 4000
PONTOS_EM = [5e3, 2e4, 5e4, 1e5, 1.75e5, 2.75e5, 4e5, 5.5e5]
RAMOS = [["pasto", "negociador", "obra", "rebanho"], ["reguladas", "lote", "transporte", "maxima"], ["coleta", "firme", "manutencao", "concentrado"]]
SKILLS = [s for r in RAMOS for s in r]
GARGALOS = ["vacas", "encaixe", "ração", "chão cheio", "leite", "coleta", "máquinas", "embaladoras", "caminhões"]
# Igual a PLANTA em dados.gd. A encaixotadora saiu do jogo, mas o lugar dela na lista fica.
PECAS = ["cercado", "alimentador", "posto", "receptor", "maquina", "embaladora", "encaixotadora", "esteira", "rapida", "tubo", "vaga"]

VOLTA_MS = 30_000            # voltar mais que isto é arquivo antigo copiado de volta
SEM_INTERNET_MS = 600_000    # soma dos trechos sem sinal que ainda vale
TRECHO_MS = 150_000          # até aqui é só um sinal que atrasou
ADIANTE_MS = 30_000
DIA = 86400


class Erro(Exception):
    def __init__(self, codigo, texto):
        self.codigo, self.texto = codigo, texto


tabela = boto3.resource("dynamodb").Table(os.environ["TABELA"])
agora = time.time


# ------------------------------------------------------------------ o máximo que uma fábrica pode vender

def _custos():
    """Dinheiro mínimo para produzir n potes por minuto, como se todas as skills viessem de graça desde o
    começo. É folgado de propósito: só acusa o que é impossível."""
    vacas = {"gir": (5, 800, 1), "girolando": (7.5, 1900, 1), "jersey": (10, 4600, 2), "pardo": (12.5, 4800, 1), "holandesa": (15, 6200, 1)}
    tem = {v: 0 for v in vacas}
    leite, custo_leite, cercados = 3.6, 0.0, 0.0      # a vaca, o posto, a máquina e a embaladora do começo são grátis
    maq, emb, custo_maq, custo_emb = 1, 1, 0.0, 0.0
    custos = []
    for ppm in range(0, 1500):
        while leite < ppm:
            def preco(v):
                return vacas[v][1] * 0.75 * 1.05 ** tem[v] + 2300 * 0.6 * 1.05 ** cercados / vacas[v][2]
            v = min(vacas, key=lambda x: preco(x) / vacas[x][0])
            custo_leite += preco(v)
            leite += vacas[v][0] * 0.72
            tem[v] += 1
            cercados += 1 / vacas[v][2]
        while maq * 15.625 < ppm:
            custo_maq += 6500 * 0.7 * 1.05 ** (maq - 1)
            maq += 1
        while emb * 23.4375 < ppm:
            custo_emb += 4500 * 0.7 * 1.05 ** (emb - 1)
            emb += 1
        custos.append(custo_leite + custo_maq + custo_emb)
        if custos[-1] > 3 * META:
            break
    return custos


CUSTOS = _custos()


def ppm_maximo(dinheiro):
    a, b = 0, len(CUSTOS) - 1
    while a < b:
        meio = (a + b + 1) // 2
        a, b = (meio, b) if CUSTOS[meio] <= dinheiro else (a, meio - 1)
    return a + 1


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
                a["ExpressionAttributeValues"] = c.attribute_value_placeholders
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


def quem(d):
    """O jogador é o resumo da chave: a chave em si nunca é guardada."""
    return hashlib.sha256(texto(d, "chave", r"[0-9a-f]{64}").encode()).hexdigest()[:24]


VERSAO = r"\d{1,3}\.\d{1,3}\.\d{1,3}"
PARTIDA = r"[0-9a-f]{32}"


def skills_certas(lista):
    if not isinstance(lista, list) or len(lista) > len(PONTOS_EM) or len(set(map(str, lista))) != len(lista):
        return False
    return all(s in SKILLS for s in lista) and all([s for s in lista if s in r] == r[:sum(s in r for s in lista)] for r in RAMOS)


def planta_certa(p):
    """Lista corrida: tipo, x, z, giro, tipo, x, z, giro..."""
    return isinstance(p, list) and 0 < len(p) <= 80_000 and len(p) % 4 == 0 and all(type(n) is int for n in p) \
        and all(0 <= p[i] < len(PECAS) and -50 <= p[i + 1] < 50 and -50 <= p[i + 2] < 50 and 0 <= p[i + 3] < 4 for i in range(0, len(p), 4))


# ------------------------------------------------------------------ andamento da partida

def conferir(par, d, versao, tempo, fat, ms):
    """Compara o que o jogo diz com o que o servidor já sabia. Devolve a partida atualizada; `motivo`, se
    houver, tira a partida do ranking de vez."""
    p = dict(par) if par else {"versao": versao, "tempo": 0, "fat": 0, "visto": ms, "fora_ms": 0, "lento": 0, "potes": 0, "motivo": "", "pts": 0, "sk_n": 0}
    andou = tempo - int(p["tempo"])
    real = ms - int(p["visto"])
    motivo = p["motivo"]
    lento, fora = int(p["lento"]), int(p["fora_ms"])
    if par:
        if not d.get("salto"):       # salto: o jogo acabou de abrir, então o tempo parado é normal
            lento += max(0, real - inteiro(d, "pausado", 0, 10 ** 12) - andou)
        if versao != p["versao"]:
            motivo = motivo or "versao"
        elif andou < -VOLTA_MS:
            motivo = motivo or "voltou"
        elif andou > real + ADIANTE_MS or lento > 300_000 + tempo // 5:
            motivo = motivo or "relogio"
    if andou > TRECHO_MS:
        fora += andou
    if fora > SEM_INTERNET_MS:
        motivo = motivo or "internet"
    potes = int(p["potes"]) + ppm_maximo(CAPITAL + max(fat, int(p["fat"]))) * max(0, andou) // 60       # em milésimos de pote
    if fat > POTE * (potes / 1000 + 40):
        motivo = motivo or "faturamento"
    p.update(tempo=max(tempo, int(p["tempo"])), fat=max(fat, int(p["fat"])), visto=ms, fora_ms=fora, lento=lento, potes=potes, motivo=motivo)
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
    jog, partida, versao = quem(d), texto(d, "partida", PARTIDA), texto(d, "versao", VERSAO)
    tempo, fat = inteiro(d, "tempo", 0, 30 * DIA * 1000), inteiro(d, "fat", 0, 10 ** 9)
    for _ in range(4):
        antes = pegar("JOG#" + jog, "PAR#" + partida)
        if antes and antes.get("fim"):
            return jog, partida, antes, False
        ms = int(agora() * 1000)
        p = conferir(antes, d, versao, tempo, fat, ms)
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
        p["pts"] = sum(p["fat"] >= x for x in PONTOS_EM) if antes else 0
    pts = sum(p["fat"] >= x for x in PONTOS_EM)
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
    return {"vale": not p["motivo"], "motivo": p["motivo"]}


def fim(d):
    sk, planta = d.get("skills"), d.get("planta")
    if not skills_certas(sk) or not planta_certa(planta):
        raise Erro(400, "registro inválido")

    def terminar(p, soma):
        if p["fat"] < META:
            raise Erro(400, "a meta ainda não foi batida")
        p["fim"] = p["tempo"]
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


# ------------------------------------------------------------------ nome e dados do jogador

def miolo(nome):
    """'João-Zé 1' e 'joaoze1' são o mesmo nome."""
    return "".join(c for c in unicodedata.normalize("NFKD", nome).casefold() if c.isalnum())


def dar_nome(d):
    nome = " ".join(unicodedata.normalize("NFC", d["nome"]).split()) if isinstance(d.get("nome"), str) else ""
    m = miolo(nome)
    if not re.fullmatch(r"[\w .\-]{3,16}", nome) or not 3 <= len(m) <= 40:
        raise Erro(400, "O nome precisa ter de 3 a 16 letras ou números")
    return trocar_nome(quem(d), nome, m)


def trocar_nome(jog, nome, m, bloquear=False):
    eu = pegar("JOG#" + jog)
    antigo = eu["miolo"] if eu else None
    acoes = [("Put", {"Item": {"pk": "JOG#" + jog, "sk": "A", "nome": nome, "miolo": m},
                      "ConditionExpression": Attr("miolo").eq(antigo) if eu else Attr("pk").not_exists()})]
    if m != antigo:
        acoes.append(("Put", {"Item": {"pk": "NOME#" + m, "sk": "A", "dono": jog}, "ConditionExpression": Attr("pk").not_exists()}))
        if eu and bloquear:
            acoes.append(("Put", {"Item": {"pk": "NOME#" + antigo, "sk": "A", "dono": "bloqueado"}}))
        elif eu:
            acoes.append(("Delete", {"Key": {"pk": "NOME#" + antigo, "sk": "A"}}))
    if not juntas(*acoes):
        raise Erro(409, "Este nome já tem dono")
    for mel in tudo_de("JOG#" + jog, KeyConditionExpression=Key("pk").eq("JOG#" + jog) & Key("sk").begins_with("MEL#")):
        try:
            tabela.update_item(Key={"pk": "RANK#" + mel["sk"][4:], "sk": mel["ordem"]}, UpdateExpression="SET nome = :n", ConditionExpression=Attr("pk").exists(), ExpressionAttributeValues={":n": nome})
        except ClientError as e:
            if e.response["Error"]["Code"] != "ConditionalCheckFailedException":
                raise
    return {"nome": nome}


def apagar(d):
    jog = quem(d)
    itens = tudo_de("JOG#" + jog)
    with tabela.batch_writer() as lote:
        for i in itens:
            if i["sk"].startswith("MEL#"):
                lote.delete_item(Key={"pk": "RANK#" + i["sk"][4:], "sk": i["ordem"]})
                lote.delete_item(Key={"pk": "REG#" + i["reg"], "sk": "A"})
            elif i["sk"] == "A":
                lote.delete_item(Key={"pk": "NOME#" + i["miolo"], "sk": "A"})
            lote.delete_item(Key={"pk": i["pk"], "sk": i["sk"]})
    return {"apagados": len(itens)}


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
    """Depois de 10 erros, o endereço espera 10 minutos."""
    chave = {"pk": "IP#" + hashlib.sha256(ip.encode()).hexdigest()[:24], "sk": "A"}
    i = pegar(chave["pk"])
    vivo = i and int(i["expira"]) > agora()
    if vivo and int(i["erros"]) >= 10:
        raise Erro(429, "Muitas tentativas. Espere 10 minutos")
    if not confere(d, campo):
        tabela.put_item(Item={**chave, "erros": int(i["erros"]) + 1 if vivo else 1, "expira": int(agora()) + 600})
        raise Erro(403, "Senha errada" if campo == "senha" else "Este endereço não vale. Copie de novo o Metricas que aparece na AWS")


def painel_dados(d):
    r = {"pontos": [int(x) for x in PONTOS_EM], "versoes": []}
    versoes = (pegar("VERSOES") or {}).get("v", set())
    for v in sorted(versoes, key=lambda x: [int(n) for n in x.split(".")], reverse=True)[:10]:
        soma = {}
        for sk in "AB":
            soma.update({k: int(n) for k, n in (pegar("MET#" + v, sk) or {}).items() if k not in ("pk", "sk")})
        r["versoes"].append({"versao": v, "soma": soma, "ranking": ranking({"versao": v})["lista"]})
    return r


def painel_remover(d):
    versao, reg = texto(d, "versao", VERSAO), texto(d, "reg", r"[0-9a-f]{24}\.[0-9a-f]{32}")
    jog, partida = reg.split(".")
    if d.get("so_nome"):
        for n in range(20):
            novo = f"Fazendeiro {int.from_bytes(os.urandom(2), 'big') % 9000 + 1000}"
            try:
                return trocar_nome(jog, novo, miolo(novo), True)
            except Erro:
                pass
        raise Erro(503, "tente de novo")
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
        raise Erro(404, "não existe")
    acao = {"/sinal": sinal, "/fim": fim, "/nome": dar_nome, "/apagar": apagar, "/painel/dados": painel_dados, "/painel/senha": criar_senha, "/painel/remover": painel_remover}.get(caminho)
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
    return acao(d)


def handler(evento, _contexto=None):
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
        codigo, r = 200, atender(http["method"], evento["rawPath"], evento.get("queryStringParameters") or {}, corpo, http.get("sourceIp", ""))
    except Erro as e:
        codigo, r = e.codigo, {"erro": e.texto}
    return {"statusCode": codigo, "headers": cabecalho, "body": json.dumps(r, ensure_ascii=False)}
