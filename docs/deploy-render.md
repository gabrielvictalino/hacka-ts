# Deploy no Render

O deploy usa uma imagem única (`Dockerfile` na raiz) com o frontend compilado, a API e o worker de ingestão no mesmo container, mais um PostgreSQL gerenciado. O `render.yaml` cria os dois recursos.

## Por que um único serviço

- **Mesmo domínio:** o cookie de sessão usa `SameSite=strict`, e o frontend chama a API por caminhos relativos (`/api`, `/perguntar`, `/eu`, `/auth/callback`). Por isso a própria API serve o frontend compilado (variável `FRONTEND_DIST`).
- **Disco compartilhado:** a API grava os originais em `STORAGE_PATH`, e o worker os lê. No Render, um disco persistente se liga a um único serviço. Por isso os dois processos rodam no mesmo container.

`scripts/start-render.sh` aplica as migrações (`alembic upgrade heads`), sobe o worker e a API na porta `$PORT`. Se um dos processos parar, o container encerra e o Render o reinicia.

O desenvolvimento local continua com `compose.yaml`, `backend/Dockerfile` e `frontend/Dockerfile`.

O `render.yaml` usa o **plano gratuito** no serviço e no banco. A seção [Planos e custos](#planos-e-custos) explica as limitações e como passar para o plano pago.

## Primeiro deploy

1. No Render, use **New → Blueprint**, selecione este repositório e a branch de deploy (por exemplo, `main`).
2. Confirme os recursos `ipbot-db` (PostgreSQL) e `ipbot` (serviço web Docker).
3. Preencha as variáveis marcadas como `sync: false`, se for usar o Amazon Bedrock: `BEDROCK_MODEL_ID`, `AWS_ACCESS_KEY_ID` e `AWS_SECRET_ACCESS_KEY`. Sem elas, a consulta funciona no modo extrativo. A política mínima está em [`aws/bedrock-invoke-policy.example.json`](aws/bedrock-invoke-policy.example.json). Credenciais temporárias, com `AWS_SESSION_TOKEN`, expiram e não são indicadas para o deploy.
4. Aguarde o health check em `/health/ready`, que só responde quando o banco está acessível e as migrações estão aplicadas.

`AUTH_SECRET` e `AUTH_DEMO_SSO_SECRET` são gerados pelo Render. `AUTH_DEMO_USERS` traz as três contas fictícias do simulador de SSO: empregado, gestor e gestão do acervo.

## Carregar o acervo

Pela interface: entre com a conta **Gestão do acervo**, abra **Gestão**, crie os temas e envie os PDFs (o envio aceita vários arquivos de uma vez). O worker processa a fila em segundo plano.

No plano pago, também é possível usar o **Shell** do serviço, depois de copiar a pasta do acervo para o container (por exemplo, para `/data/documents/acervo`), com uma subpasta por tema:

```sh
COLLECTION_PATH=/data/documents/acervo python -m app.import_collection
```

## Publicar os fatos curados

Os prazos, valores, cálculos e a vigência dependem dos fatos curados, que não são criados pela ingestão. Publique-os depois que todas as versões estiverem `ready`.

**Plano gratuito (sem Shell):** com a sessão da conta **Gestão do acervo** aberta no site, abra o console do navegador (F12 → Console) e rode:

```js
await (await fetch("/api/fatos/curadoria", { method: "POST" })).json()
```

A resposta lista os fatos publicados e os pendentes, com o motivo.

**Plano pago:** no **Shell** do serviço, rode `python -m app.fatos.curadoria --strict`.

Repetir a publicação é idempotente. Detalhes em [desenvolvimento.md](desenvolvimento.md#fatos-curados-e-regras--issue-14).

## Planos e custos

O `render.yaml` está no **plano gratuito** (`plan: free`), que não exige pagamento pelos recursos. Limitações:

- **O serviço dorme** após 15 minutos sem uso. A primeira visita depois disso leva de 30 a 60 segundos. Abra o site alguns minutos antes de apresentar.
- **Não há disco persistente.** Os PDFs originais ficam no sistema de arquivos do container e se perdem a cada deploy, reinício e hibernação. Temas, versões, trechos, citações e fatos continuam no banco, então as respostas e os trechos citados seguem funcionando, mas **abrir o PDF original** de uma citação falha até o arquivo ser reenviado. Reenviar o mesmo PDF pela Gestão restaura o original, sem duplicar a versão.
- **Não há Shell.** A publicação dos fatos é feita pelo navegador, como descrito acima.
- **O PostgreSQL gratuito expira** em cerca de 30 dias.

Para a apresentação, o plano pago evita essas limitações e é cobrado proporcionalmente ao tempo de uso. No `render.yaml`, troque `plan: free` por `plan: starter` no serviço e por `plan: basic-256mb` no banco, e descomente o bloco `disk`. O Render passa a pedir um cartão.

## Validar o deploy

Com o acervo sintético importado, os roteiros de ponta a ponta rodam contra a URL do Render. Use somente um banco descartável, porque os roteiros enviam PDFs de teste:

```sh
IPBOT_E2E_ACERVO=sintetico IPBOT_BASE_URL=https://<seu-servico>.onrender.com python tests/e2e/api_roteiro.py
```
