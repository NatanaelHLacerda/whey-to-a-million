# Servidor do ranking mundial

Um arquivo só, `modelo.yaml`, monta tudo na AWS: o servidor, o banco de dados, o limite de pedidos e o aviso de gasto.

## Pôr na sua conta (uma vez)

Os nomes dos botões podem mudar um pouco. No celular, use o navegador na versão para computador.

1. Entre em https://console.aws.amazon.com. Se ainda não fez, ligue a verificação em duas etapas da conta (MFA).
2. No canto de cima, escolha a região **América do Sul (São Paulo)**.
3. Procure **CloudFormation** e toque em **Criar pilha** > **Com novos recursos**.
4. Escolha **Fazer upload de um arquivo de modelo**, envie `modelo.yaml` e avance.
5. Nome da pilha: `whey-ranking`. Preencha:
   - **Senha:** uma senha nova, com 10 letras ou mais. É a da página de métricas. Não a envie para ninguém.
   - **Email:** o que vai receber o aviso de gasto.
   - **AvisoDeGasto:** 5.
6. Avance até o fim, marque a caixa que autoriza criar recursos do **IAM** e toque em **Enviar**.
7. Espere aparecer **CREATE_COMPLETE** (poucos minutos). Abra a aba **Saídas**:
   - **Servidor:** o endereço que o jogo vai usar. Pode ser enviado no chat, não é segredo.
   - **Metricas:** a sua página. Abra no celular e entre com a senha.

## Bom saber

- O aviso de gasto olha a conta inteira da AWS, não só o jogo. Ele avisa, mas não desliga nada, e pode levar algumas horas.
- **Atualizar:** na pilha, **Atualizar** > substituir o modelo pelo `modelo.yaml` novo. Os tempos continuam lá.
- **Apagar tudo:** na pilha, **Excluir**. Some o servidor, o ranking e as métricas, sem volta.
- **Ligar no jogo:** o endereço vai em `SERVIDOR`, em `scripts/dados.gd`. Vazio, o ranking fica desligado.

## Para quem programa

| Arquivo | O que é |
|---|---|
| `funcao.py` | O servidor |
| `painel.html` | A página de métricas |
| `modelo_base.yaml` | O que é criado na AWS |
| `montar.py` | Junta os três em `modelo.yaml`. Rode depois de mudar qualquer um |
| `testar.py` | Testes: `pip install "moto>=5" boto3; python3 testar.py` |
| `local.py`, `carga.py` | O servidor neste computador, e 1.200 partidas ao mesmo tempo contra ele |

Se um preço, skill ou capacidade mudar em `scripts/dados.gd`, confira `_custos()` em `funcao.py`: é o teto que acusa faturamento impossível.
