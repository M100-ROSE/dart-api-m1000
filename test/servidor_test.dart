import 'dart:convert';
import 'dart:io';

import 'package:dart_api_m1000/loja.dart';
import 'package:dart_api_m1000/servidor.dart';
import 'package:test/test.dart';

class _Resp {
  final int status;
  final dynamic corpo;
  const _Resp(this.status, this.corpo);
}

Future<_Resp> _pedir(String metodo, String url, [Object? json]) async {
  final client = HttpClient();
  try {
    final req = await (metodo == 'POST'
        ? client.postUrl(Uri.parse(url))
        : metodo == 'DELETE'
            ? client.deleteUrl(Uri.parse(url))
            : client.getUrl(Uri.parse(url)));
    if (json != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(json));
    }
    final resp = await req.close();
    final texto = await utf8.decoder.bind(resp).join();
    dynamic corpo;
    if (texto.trim().isNotEmpty) corpo = jsonDecode(texto);
    return _Resp(resp.statusCode, corpo);
  } finally {
    client.close(force: true);
  }
}

void main() {
  late HttpServer server;
  late String base;
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dart_api_test_');
    final loja = Loja();
    server = await iniciarServidor(loja, 0, caminhoDados: '${dir.path}/dados.json');
    base = 'http://127.0.0.1:${server.port}';
  });

  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('GET /saude', () async {
    final r = await _pedir('GET', '$base/saude');
    expect(r.status, 200);
    expect(r.corpo['status'], 'ok');
  });

  test('POST + GET /transacoes e GET /resumo', () async {
    final criado = await _pedir('POST', '$base/transacoes', {
      'descricao': 'Salario',
      'tipo': 'entrada',
      'valorCentavos': 100000,
      'categoria': 'salario',
      'data': '2026-01-05',
    });
    expect(criado.status, 201);
    expect(criado.corpo['id'], 1);
    expect(criado.corpo['grupoParcelamento'], isNull);
    expect(criado.corpo['parcelaAtual'], isNull);
    expect(criado.corpo['totalParcelas'], isNull);

    final lista = await _pedir('GET', '$base/transacoes?mes=2026-01');
    expect(lista.status, 200);
    expect(lista.corpo['total'], 1);
    expect(lista.corpo['transacoes'][0]['descricao'], 'Salario');

    final resumo = await _pedir('GET', '$base/resumo?mes=2026-01');
    expect(resumo.status, 200);
    expect(resumo.corpo['saldoCentavos'], 100000);
  });

  test('validacao vira 400 e rota desconhecida 404', () async {
    final invalido = await _pedir('POST', '$base/transacoes', {
      'descricao': 'X',
      'tipo': 'outro',
      'valorCentavos': 100,
      'categoria': 'x',
      'data': '2026-01-01',
    });
    expect(invalido.status, 400);
    expect(invalido.corpo['erro'], contains('tipo'));

    final naoExiste = await _pedir('GET', '$base/inexistente');
    expect(naoExiste.status, 404);
  });

  test('POST /transacoes/parceladas cria parcelas e resumo as enxerga', () async {
    final criado = await _pedir('POST', '$base/transacoes/parceladas', {
      'descricao': 'Notebook',
      'tipo': 'saida',
      'valorTotalCentavos': 10000,
      'quantidadeParcelas': 3,
      'categoria': 'eletronicos',
      'dataPrimeiraParcela': '2026-01-31',
    });
    expect(criado.status, 201);
    expect(criado.corpo['grupoParcelamento'], 1);
    expect(criado.corpo['valorTotalCentavos'], 10000);
    expect(criado.corpo['quantidadeParcelas'], 3);
    expect(criado.corpo['dataPrimeiraParcela'], '2026-01-31');
    final parcelas = criado.corpo['parcelas'] as List;
    expect(parcelas.length, 3);
    expect(parcelas.map((p) => p['valorCentavos']).toList(), [3334, 3333, 3333]);
    expect(parcelas.map((p) => p['data']).toList(),
        ['2026-01-31', '2026-02-28', '2026-03-31']);
    expect(parcelas.map((p) => p['parcelaAtual']).toList(), [1, 2, 3]);
    expect(parcelas.every((p) => p['totalParcelas'] == 3), isTrue);
    expect(parcelas.every((p) => p['grupoParcelamento'] == 1), isTrue);
    expect(parcelas[0]['descricao'], 'Notebook (1/3)');

    final porGrupo =
        await _pedir('GET', '$base/transacoes?grupoParcelamento=1');
    expect(porGrupo.status, 200);
    expect(porGrupo.corpo['total'], 3);

    final fev = await _pedir('GET', '$base/transacoes?mes=2026-02');
    expect(fev.corpo['total'], 1);
    expect(fev.corpo['transacoes'][0]['descricao'], 'Notebook (2/3)');

    final resumo = await _pedir('GET', '$base/resumo?mes=2026-02');
    expect(resumo.status, 200);
    expect(resumo.corpo['saidasCentavos'], 3333);
    expect(resumo.corpo['totalTransacoes'], 1);

    // Parcela e transacao comum: DELETE remove so aquela parcela.
    final idParcela2 = parcelas[1]['id'];
    final removido = await _pedir('DELETE', '$base/transacoes/$idParcela2');
    expect(removido.status, 204);
    final depois =
        await _pedir('GET', '$base/transacoes?grupoParcelamento=1');
    expect(depois.corpo['total'], 2);
  });

  test('POST /transacoes/parceladas aceita alias data e vira o ano', () async {
    final criado = await _pedir('POST', '$base/transacoes/parceladas', {
      'descricao': 'TV',
      'tipo': 'saida',
      'valorTotalCentavos': 101,
      'quantidadeParcelas': 2,
      'categoria': 'eletronicos',
      'data': '2026-12-31',
    });
    expect(criado.status, 201);
    final parcelas = criado.corpo['parcelas'] as List;
    expect(parcelas.map((p) => p['valorCentavos']).toList(), [51, 50]);
    expect(parcelas.map((p) => p['data']).toList(), ['2026-12-31', '2027-01-31']);
  });

  test('POST /transacoes/parceladas invalido vira 400 e nao persiste nada', () async {
    final casos = <Map<String, Object?>>[
      {
        'descricao': 'X', 'tipo': 'saida', 'valorTotalCentavos': 0,
        'quantidadeParcelas': 3, 'categoria': 'x',
        'dataPrimeiraParcela': '2026-01-01',
      },
      {
        'descricao': 'X', 'tipo': 'saida', 'valorTotalCentavos': 10000,
        'quantidadeParcelas': 1, 'categoria': 'x',
        'dataPrimeiraParcela': '2026-01-01',
      },
      {
        'descricao': 'X', 'tipo': 'saida', 'valorTotalCentavos': 10000,
        'quantidadeParcelas': 37, 'categoria': 'x',
        'dataPrimeiraParcela': '2026-01-01',
      },
      {
        'descricao': 'X', 'tipo': 'outro', 'valorTotalCentavos': 10000,
        'quantidadeParcelas': 3, 'categoria': 'x',
        'dataPrimeiraParcela': '2026-01-01',
      },
      {
        'descricao': 'X', 'tipo': 'saida', 'valorTotalCentavos': 10000,
        'quantidadeParcelas': 3, 'categoria': '',
        'dataPrimeiraParcela': '2026-01-01',
      },
      {
        'descricao': 'X', 'tipo': 'saida', 'valorTotalCentavos': 10000,
        'quantidadeParcelas': 3, 'categoria': 'x',
        'dataPrimeiraParcela': '2026-02-30',
      },
      {
        'descricao': 'X', 'tipo': 'saida', 'valorTotalCentavos': 10000,
        'quantidadeParcelas': 3, 'categoria': 'x',
      },
    ];
    for (final caso in casos) {
      final r = await _pedir('POST', '$base/transacoes/parceladas', caso);
      expect(r.status, 400, reason: '$caso');
      expect(r.corpo['erro'], isA<String>());
    }
    final lista = await _pedir('GET', '$base/transacoes');
    expect(lista.corpo['total'], 0);
  });

  test('GET /transacoes/parceladas e 405 (nao e tratada como DELETE por id)', () async {
    final r = await _pedir('GET', '$base/transacoes/parceladas');
    expect(r.status, 405);
    final grupoInvalido =
        await _pedir('GET', '$base/transacoes?grupoParcelamento=abc');
    expect(grupoInvalido.status, 400);
  });
}
