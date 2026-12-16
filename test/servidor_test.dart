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
}
