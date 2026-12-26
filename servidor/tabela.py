"""Cria a tabela em um DynamoDB local, igual à do modelo.yaml. Só para testes."""
import os
import boto3


def criar():
    c = boto3.client("dynamodb")
    nome = os.environ["TABELA"]
    if nome in c.list_tables()["TableNames"]:
        c.delete_table(TableName=nome)
    c.create_table(TableName=nome, BillingMode="PAY_PER_REQUEST", KeySchema=[{"AttributeName": "pk", "KeyType": "HASH"}, {"AttributeName": "sk", "KeyType": "RANGE"}],
                   AttributeDefinitions=[{"AttributeName": a, "AttributeType": "S"} for a in ("pk", "sk")])
