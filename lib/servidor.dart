import 'dart:convert';
import 'dart:io';

import 'loja.dart';

void _responderJson(HttpResponse resp, int status, Object? corpo) {
  resp.statusCode = status;
  resp.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
  if (corpo != null) resp.write(jsonEncode(corpo));
  resp.close();
}

String _mensagem(Object e) {
  if (e is ArgumentError) return '${e.message}';
  if (e is FormatException) return e.message;
  return e.toString();
}

Future<Map<String, dynamic>> _lerJson(HttpRequest req) async {
  final corpo = await utf8.decoder.bind(req).join();
  if (corpo.trim().isEmpty) return {};
  final decoded = jsonDecode(corpo);
  if (decoded is Map) return decoded.map((k, v) => MapEntry(k.toString(), v));
  throw FormatException('corpo JSON deve ser um objeto');
}

String _texto(Map<String, dynamic> json, String campo) {
  final v = json[campo];
  if (v is String && v.trim().isNotEmpty) return v;
  throw FormatException('$campo é obrigatório');
}

String _textoOpcional(Map<String, dynamic> json, String campo) {
  final v = json[campo];
  if (v == null) return '';
  return v.toString();
}

int _inteiro(Map<String, dynamic> json, String campo) {
  final v = json[campo];
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) {
    final n = int.tryParse(v.trim());
    if (n != null) return n;
  }
  throw FormatException('$campo é obrigatório e deve ser inteiro (centavos)');
}

/// Primeiro campo não vazio entre [campos] (aliases de entrada).
String _textoPrimeiro(Map<String, dynamic> json, List<String> campos) {
  for (final campo in campos) {
    final v = json[campo];
    if (v is String && v.trim().isNotEmpty) return v;
  }
  throw FormatException('${campos.first} é obrigatório');
}

int _inteiroPrimeiro(Map<String, dynamic> json, List<String> campos) {
  for (final campo in campos) {
    if (json.containsKey(campo)) return _inteiro(json, campo);
  }
  throw FormatException('${campos.first} é obrigatório e deve ser inteiro (centavos)');
}

Map<String, Object?> _metaComPercentual(Loja loja, Meta meta) {
  return {...meta.toJson(), 'percentual': loja.percentualMeta(meta.id)};
}

Future<void> _tratar(Loja loja, String caminhoDados, HttpRequest req) async {
  final metodo = req.method.toUpperCase();
  final segmentos = req.uri.path.split('/').where((s) => s.isNotEmpty).toList();

  bool ehAportes = segmentos.length == 3 && segmentos[0] == 'metas' && segmentos[2] == 'aportar';
  // Rota específica avaliada ANTES de ehTransacaoId: "parceladas" não é um id.
  bool ehParceladas =
      segmentos.length == 2 && segmentos[0] == 'transacoes' && segmentos[1] == 'parceladas';
  bool ehTransacaoId = segmentos.length == 2 && segmentos[0] == 'transacoes';

  if (segmentos.length == 1 && segmentos[0] == 'saude') {
    if (metodo != 'GET') {
      _responderJson(req.response, 405, {'erro': 'método não permitido'});
      return;
    }
    _responderJson(req.response, 200, {'status': 'ok', 'servico': 'dart-api-m1000'});
    return;
  }

  if (segmentos.length == 1 && segmentos[0] == 'resumo') {
    if (metodo != 'GET') {
      _responderJson(req.response, 405, {'erro': 'método não permitido'});
      return;
    }
    final mes = req.uri.queryParameters['mes'];
    if (mes == null || mes.trim().isEmpty) {
      _responderJson(req.response, 400, {'erro': 'parametro mes é obrigatório no formato AAAA-MM'});
      return;
    }
    _responderJson(req.response, 200, loja.resumir(mes));
    return;
  }

  if (segmentos.length == 1 && segmentos[0] == 'transacoes') {
    if (metodo == 'GET') {
      final grupoBruto = req.uri.queryParameters['grupoParcelamento'];
      int? grupo;
      if (grupoBruto != null && grupoBruto.trim().isNotEmpty) {
        grupo = int.tryParse(grupoBruto.trim());
        if (grupo == null) {
          _responderJson(req.response, 400, {'erro': 'grupoParcelamento deve ser inteiro'});
          return;
        }
      }
      final lista = loja.listarTransacoes(
        tipo: req.uri.queryParameters['tipo'],
        categoria: req.uri.queryParameters['categoria'],
        mes: req.uri.queryParameters['mes'],
        grupoParcelamento: grupo,
      );
      _responderJson(req.response, 200, {
        'transacoes': lista.map((t) => t.toJson()).toList(),
        'total': lista.length,
      });
      return;
    }
    if (metodo == 'POST') {
      final json = await _lerJson(req);
      final tr = loja.adicionarTransacao(
        descricao: _texto(json, 'descricao'),
        tipo: _texto(json, 'tipo'),
        valorCentavos: _inteiro(json, 'valorCentavos'),
        categoria: _texto(json, 'categoria'),
        data: _texto(json, 'data'),
      );
      await loja.salvar(caminhoDados);
      _responderJson(req.response, 201, tr.toJson());
      return;
    }
    _responderJson(req.response, 405, {'erro': 'método não permitido'});
    return;
  }

  if (ehParceladas) {
    if (metodo != 'POST') {
      _responderJson(req.response, 405, {'erro': 'método não permitido'});
      return;
    }
    final json = await _lerJson(req);
    final parcelas = loja.adicionarTransacaoParcelada(
      descricao: _texto(json, 'descricao'),
      tipo: _texto(json, 'tipo'),
      valorTotalCentavos: _inteiroPrimeiro(json, ['valorTotalCentavos', 'valorCentavos']),
      quantidadeParcelas: _inteiro(json, 'quantidadeParcelas'),
      categoria: _texto(json, 'categoria'),
      dataPrimeiraParcela:
          _textoPrimeiro(json, ['dataPrimeiraParcela', 'data']),
    );
    await loja.salvar(caminhoDados);
    final soma = parcelas.fold<int>(0, (acc, t) => acc + t.valorCentavos);
    _responderJson(req.response, 201, {
      'grupoParcelamento': parcelas.first.grupoParcelamento,
      'valorTotalCentavos': soma,
      'quantidadeParcelas': parcelas.length,
      'dataPrimeiraParcela': parcelas.first.data,
      'parcelas': parcelas.map((t) => t.toJson()).toList(),
    });
    return;
  }

  if (ehTransacaoId) {
    if (metodo != 'DELETE') {
      _responderJson(req.response, 405, {'erro': 'método não permitido'});
      return;
    }
    final id = int.tryParse(segmentos[1]);
    if (id == null) {
      _responderJson(req.response, 400, {'erro': 'id deve ser inteiro'});
      return;
    }
    if (!loja.removerTransacao(id)) {
      _responderJson(req.response, 404, {'erro': 'transacao não encontrada'});
      return;
    }
    await loja.salvar(caminhoDados);
    _responderJson(req.response, 204, null);
    return;
  }

  if (segmentos.length == 1 && segmentos[0] == 'metas') {
    if (metodo == 'GET') {
      _responderJson(req.response, 200, {
        'metas': loja.listarMetas().map((m) => _metaComPercentual(loja, m)).toList(),
        'total': loja.metas.length,
      });
      return;
    }
    if (metodo == 'POST') {
      final json = await _lerJson(req);
      final meta = loja.criarMeta(
        nome: _texto(json, 'nome'),
        valorObjetivoCentavos: _inteiro(json, 'valorObjetivoCentavos'),
        prazo: _textoOpcional(json, 'prazo'),
      );
      await loja.salvar(caminhoDados);
      _responderJson(req.response, 201, _metaComPercentual(loja, meta));
      return;
    }
    _responderJson(req.response, 405, {'erro': 'método não permitido'});
    return;
  }

  if (ehAportes) {
    if (metodo != 'POST') {
      _responderJson(req.response, 405, {'erro': 'método não permitido'});
      return;
    }
    final id = int.tryParse(segmentos[1]);
    if (id == null) {
      _responderJson(req.response, 400, {'erro': 'id deve ser inteiro'});
      return;
    }
    final json = await _lerJson(req);
    final valor = _inteiro(json, 'valorCentavos');
    try {
      final meta = loja.aportarMeta(id, valor);
      await loja.salvar(caminhoDados);
      _responderJson(req.response, 200, _metaComPercentual(loja, meta));
    } on ArgumentError catch (e) {
      if ('${e.message}'.contains('não encontrada')) {
        _responderJson(req.response, 404, {'erro': '${e.message}'});
      } else {
        _responderJson(req.response, 400, {'erro': '${e.message}'});
      }
    }
    return;
  }

  _responderJson(req.response, 404, {'erro': 'rota não encontrada'});
}

Future<HttpServer> iniciarServidor(Loja loja, int porta, {String caminhoDados = 'dados.json'}) async {
  final caminho = caminhoDados.trim().isEmpty ? 'dados.json' : caminhoDados;
  final server = await HttpServer.bind(InternetAddress.anyIPv4, porta);
  server.listen((req) async {
    try {
      await _tratar(loja, caminho, req);
    } catch (e) {
      try {
        _responderJson(req.response, 400, {'erro': _mensagem(e)});
      } catch (_) {
        try {
          req.response.close();
        } catch (_) {}
      }
    }
  });
  return server;
}

/// Alias pedido no enunciado (criarServidor).
Future<HttpServer> criarServidor(Loja loja, int porta, {String caminhoDados = 'dados.json'}) {
  return iniciarServidor(loja, porta, caminhoDados: caminhoDados);
}
