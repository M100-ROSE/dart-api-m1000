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
| POST | `/transacoes/parceladas` | JSON abaixo (parcelamento) | `201` `{grupoParcelamento, valorTotalCentavos, quantidadeParcelas, dataPrimeiraParcela, parcelas:[...]}` |
| GET | `/transacoes?grupoParcelamento=n` | filtro opcional por grupo | `{"transacoes":[...],"total":n}` |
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

## Novidades

### Parcelamento de transações

`POST /transacoes/parceladas` cria N transações mensais comuns (mesma lista,
mesmo resumo e mesma persistência — sem segunda fonte de verdade), vinculadas
por `grupoParcelamento` (inteiro sequencial, mesmo padrão dos ids).

Entrada:

```json
{"descricao":"Notebook","tipo":"saida","valorTotalCentavos":10000,"quantidadeParcelas":3,"categoria":"eletronicos","dataPrimeiraParcela":"2026-01-31"}
```

- `valorTotalCentavos` > 0 (alias aceito: `valorCentavos`); `quantidadeParcelas` de 2 a 36;
  `tipo` = `entrada`|`saida`; `categoria` e `descricao` não vazias.
- `dataPrimeiraParcela` (`AAAA-MM-DD`, obrigatória como no `POST /transacoes`;
  alias aceito: `data`). Cada parcela soma meses a essa data-base.
- Cada parcela (`valorCentavos`, `data`, `descricao`, `grupoParcelamento`,
  `parcelaAtual`, `totalParcelas`) tem os campos de grupo sempre presentes;
  em transações comuns eles são `null`.
- Divisão em centavos: base = total ~/ n; as primeiras `total % n` parcelas
  recebem +1 centavo. A soma é exatamente o total (ex.: 10000 em 3x →
  3334, 3333, 3333). `valorTotalCentavos` deve ser >= `quantidadeParcelas`
  para nenhuma parcela valer 0.
- Datas: soma de meses com rolamento de ano e clamp ao último dia do mês,
  ancorada no dia original (31/jan → 28/fev → 31/mar; em ano bissexto, 29/fev),
  sem usar overflow do `DateTime`.
- A descrição ganha sufixo `(atual/total)` (ex.: `Notebook (2/3)`), exceto se
  já terminar com `(n/m)` — nesse caso não se acrescenta outro sufixo.
- Validação falha (valor <= 0, parcelas fora de 2..36, data/tipo/categoria
  inválidos) → `400 {"erro":"..."}` e nada é persistido.
- `GET /resumo?mes=AAAA-MM` e `GET /transacoes` (filtros `tipo`, `categoria`,
  `mes` e `grupoParcelamento`) enxergam as parcelas normalmente; apagar uma
  parcela usa o mesmo `DELETE /transacoes/:id` de sempre.

```bash
# Compra parcelada: 10000 centavos em 3x a partir de 31/01/2026
curl -X POST http://localhost:8080/transacoes/parceladas -H "Content-Type: application/json" \
  -d '{"descricao":"Notebook","tipo":"saida","valorTotalCentavos":10000,"quantidadeParcelas":3,"categoria":"eletronicos","dataPrimeiraParcela":"2026-01-31"}'
# -> 201 {"grupoParcelamento":1,"valorTotalCentavos":10000,"quantidadeParcelas":3,
#         "dataPrimeiraParcela":"2026-01-31",
#         "parcelas":[{"id":1,"descricao":"Notebook (1/3)","tipo":"saida","valorCentavos":3334,
#                      "categoria":"eletronicos","data":"2026-01-31","grupoParcelamento":1,"parcelaAtual":1,"totalParcelas":3},
#                     {"id":2,...,"valorCentavos":3333,"data":"2026-02-28","parcelaAtual":2,...},
#                     {"id":3,...,"valorCentavos":3333,"data":"2026-03-31","parcelaAtual":3,...}]}

# Consulta resultante: as 3 parcelas do grupo 1 e o resumo de fevereiro
curl "http://localhost:8080/transacoes?grupoParcelamento=1"
curl "http://localhost:8080/resumo?mes=2026-02"
# -> resumo de 2026-02: saidasCentavos 3333, totalTransacoes 1
```
