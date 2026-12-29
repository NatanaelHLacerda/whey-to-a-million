# O site inteiro num contêiner. Na AWS ele roda como função (Lambda); em qualquer outro lugar, como um servidor na porta 8080.
#   docker build -t whey-site site   &&   docker run -p 8080:8080 -e TABELA=... -e AWS_REGION=sa-east-1 whey-site
ARG BASE=public.ecr.aws/docker/library/python:3.13-alpine
FROM ${BASE}
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
RUN pip install --no-cache-dir boto3==1.45.8 && adduser -D -H site
WORKDIR /site
COPY app.py loja.py conta.py paginas.py novidades.json versao.txt versao.json* ./
COPY estatico estatico
USER site
EXPOSE 8080
CMD ["python3", "app.py"]
