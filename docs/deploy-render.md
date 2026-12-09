# Deploy no Render

O deploy usa uma imagem única (`Dockerfile` na raiz) com o frontend compilado, a API e o worker de ingestão no mesmo container, mais um PostgreSQL gerenciado. O `render.yaml` cria os dois recursos.

## Por que um único serviço

- **Mesmo domínio:** o cookie de sessão usa `SameSite=strict`, e o frontend chama a API por caminhos relativos (`/api`, `/perguntar`, `/eu`, `/auth/callback`). Por isso a própria API serve o frontend compilado (variável `FRONTEND_DIST`).
- **Disco compartilhado:** a API grava os originais em `STORAGE_PATH`, e o worker os lê. No Render, um disco persistente se liga a um único serviço. Por isso os dois processos rodam no mesmo container.

`scripts/start-render.sh` aplica as migrações (`alembic upgrade heads`), sobe o worker e a API na porta `$PORT`. Se um dos processos parar, o container encerra e o Render o reinicia.

O desenvolvimento local continua com `compose.yaml`, `backend/Dockerfile` e `frontend/Dockerfile`.

## Primeiro deploy

1. No Render, use **New → Blueprint**, selecione este repositório e a branch de deploy (por exemplo, `main`).
2. Confirme os recursos `ipbot-db` (PostgreSQL) e `ipbot` (serviço web com disco `documentos` em `/data/documents`).
3. Preencha as variáveis marcadas como `sync: false`, se for usar o Amazon Bedrock: `BEDROCK_MODEL_ID`, `AWS_ACCESS_KEY_ID` e `AWS_SECRET_ACCESS_KEY`. Sem elas, a consulta funciona no modo extrativo. A política mínima está em [`aws/bedrock-invoke-policy.example.json`](aws/bedrock-invoke-policy.example.json). Credenciais temporárias, com `AWS_SESSION_TOKEN`, expiram e não são indicadas para o deploy.
4. Aguarde o health check em `/health/ready`, que só responde quando o banco está acessível e as migrações estão aplicadas.

`AUTH_SECRET` e `AUTH_DEMO_SSO_SECRET` são gerados pelo Render. `AUTH_DEMO_USERS` traz as três contas fictícias do simulador de SSO: empregado, gestor e gestão do acervo.

## Carregar o acervo

Pela interface: entre com a conta **Gestão do acervo**, abra **Gestão**, crie os temas e envie os PDFs (o envio aceita vários arquivos de uma vez). O worker processa a fila em segundo plano.

Pelo **Shell** do serviço no Render, depois de copiar a pasta do acervo para o container (por exemplo, para `/data/documents/acervo`), com uma subpasta por tema:

```sh
COLLECTION_PATH=/data/documents/acervo python -m app.import_collection
```

## Publicar os fatos curados

Os prazos, valores, cálculos e a vigência dependem dos fatos curados, que não são criados pela ingestão. Depois que todas as versões estiverem `ready`, rode no **Shell** do serviço:

```sh
python -m app.fatos.curadoria --strict
```

A Gestão também pode publicar por `POST /api/fatos/curadoria`. Repetir a publicação é idempotente. Detalhes em [desenvolvimento.md](desenvolvimento.md#fatos-curados-e-regras--issue-14).

## Planos e custos

- O `render.yaml` usa `starter` no serviço web e `basic-256mb` no banco. O disco persistente exige plano pago, e o Shell do Render também.
- No plano `free`, remova o bloco `disk`. Os originais enviados se perdem a cada reinício ou deploy (os metadados continuam no banco), o serviço dorme após 15 minutos sem uso e o PostgreSQL gratuito expira em cerca de 30 dias.
- A cobrança é proporcional ao tempo de uso. Uma alternativa é validar no plano gratuito e mudar para `starter` perto da apresentação.

## Validar o deploy

Com o acervo sintético importado, os roteiros de ponta a ponta rodam contra a URL do Render. Use somente um banco descartável, porque os roteiros enviam PDFs de teste:

```sh
IPBOT_E2E_ACERVO=sintetico IPBOT_BASE_URL=https://<seu-servico>.onrender.com python tests/e2e/api_roteiro.py
```
