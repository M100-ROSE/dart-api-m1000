# dart-api-m1000 — API de finanças pessoais (Dart puro)

API HTTP em Dart puro (`dart:io` HttpServer, sem pacotes além de `package:test` em dev).
Valores monetários sempre em **centavos inteiros** (`valorCentavos`).

## Executar

### Com Docker (recomendado)

```bash
docker build -t dart-api-m1000 .
docker run -d --name dart-api-m1000 -p 8080:8080 -v dados-dart:/dados dart-api-m1000
curl http://localhost:8080/saude
```

O `Dockerfile` roda `dart pub get && dart test` durante o build.
Ou use o Compose: `docker compose up --build` (serviço `dart-api-m1000`, volume `dados-dart`).

### Sem Docker

```bash
dart pub get
dart test
dart run bin/server.dart          # PORTA (padrao 8080) e DADOS_CAMINHO (padrao dados.json)
```

No PowerShell: `$env:PORTA=8080; $env:DADOS_CAMINHO="dados.json"; dart run bin/server.dart`

A persistência é um JSON no caminho de `DADOS_CAMINHO` (padrao `dados.json` se vazio).

## Endpoints

| Método | Rota | Entrada | Saída |
|---|---|---|---|
| GET | `/saude` | — | `200 {"status":"ok","servico":"dart-api-m1000"}` |
| GET | `/resumo?mes=AAAA-MM` | query `mes` | entradas/saidas/saldo em centavos, total, `porCategoria` |
| GET | `/transacoes?tipo=&categoria=&mes=` | filtros opcionais | `{"transacoes":[...],"total":n}` |
| POST | `/transacoes` | JSON abaixo | `201` transação criada |
| DELETE | `/transacoes/:id` | — | `204` ou `404` |
| GET | `/metas` | — | metas com `percentual` |
| POST | `/metas` | JSON abaixo | `201` meta criada |
| POST | `/metas/:id/aportar` | `{"valorCentavos":n}` | `200` meta atualizada |

Transação: `{"descricao":"Salario","tipo":"entrada","valorCentavos":100000,"categoria":"salario","data":"2026-01-05"}`
(tipo = `entrada`|`saida`, data `AAAA-MM-DD`).

Meta: `{"nome":"Viagem","valorObjetivoCentavos":200000,"prazo":"2026-12"}` (prazo opcional).

Exemplo:

```bash
curl -X POST http://localhost:8080/transacoes -H "Content-Type: application/json" \
  -d '{"descricao":"Salario","tipo":"entrada","valorCentavos":100000,"categoria":"salario","data":"2026-01-05"}'
curl "http://localhost:8080/resumo?mes=2026-01"
```

Erros de validação: `400 {"erro":"..."}`; não encontrado `404`; método não permitido `405`.
Todas as respostas são `application/json; charset=utf-8`.
