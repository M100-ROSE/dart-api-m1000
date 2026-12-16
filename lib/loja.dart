import 'dart:convert';
import 'dart:io';

bool _dataValida(String data) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(data);
  if (m == null) return false;
  final ano = int.parse(m.group(1)!);
  final mes = int.parse(m.group(2)!);
  final dia = int.parse(m.group(3)!);
  if (mes < 1 || mes > 12 || dia < 1 || dia > 31) return false;
  final dt = DateTime(ano, mes, dia);
  return dt.year == ano && dt.month == mes && dt.day == dia;
}

bool _mesValido(String mes) {
  return RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(mes);
}

int _intDeJson(Object? v, int padrao) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? padrao;
  return padrao;
}

class Transacao {
  final int id;
  final String descricao;
  final String tipo; // "entrada" | "saida"
  final int valorCentavos;
  final String categoria;
  final String data; // AAAA-MM-DD

  const Transacao({
    required this.id,
    required this.descricao,
    required this.tipo,
    required this.valorCentavos,
    required this.categoria,
    required this.data,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'descricao': descricao,
        'tipo': tipo,
        'valorCentavos': valorCentavos,
        'categoria': categoria,
        'data': data,
      };

  factory Transacao.fromJson(Map<String, dynamic> json) => Transacao(
        id: _intDeJson(json['id'], 0),
        descricao: (json['descricao'] ?? '').toString(),
        tipo: (json['tipo'] ?? '').toString(),
        valorCentavos: _intDeJson(json['valorCentavos'], 0),
        categoria: (json['categoria'] ?? '').toString(),
        data: (json['data'] ?? '').toString(),
      );
}

class Meta {
  final int id;
  final String nome;
  final int valorObjetivoCentavos;
  int valorAtualCentavos;
  final String prazo; // "" | AAAA-MM | AAAA-MM-DD

  Meta({
    required this.id,
    required this.nome,
    required this.valorObjetivoCentavos,
    this.valorAtualCentavos = 0,
    this.prazo = '',
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'nome': nome,
        'valorObjetivoCentavos': valorObjetivoCentavos,
        'valorAtualCentavos': valorAtualCentavos,
        'prazo': prazo,
      };

  factory Meta.fromJson(Map<String, dynamic> json) => Meta(
        id: _intDeJson(json['id'], 0),
        nome: (json['nome'] ?? '').toString(),
        valorObjetivoCentavos: _intDeJson(json['valorObjetivoCentavos'], 0),
        valorAtualCentavos: _intDeJson(json['valorAtualCentavos'], 0),
        prazo: (json['prazo'] ?? '').toString(),
      );
}

class Loja {
  final List<Transacao> transacoes = [];
  final List<Meta> metas = [];
  int _proximoIdTransacao = 1;
  int _proximoIdMeta = 1;

  Transacao adicionarTransacao({
    required String descricao,
    required String tipo,
    required int valorCentavos,
    required String categoria,
    required String data,
  }) {
    final desc = descricao.trim();
    if (desc.isEmpty) throw ArgumentError('descricao é obrigatória');
    final t = tipo.trim();
    if (t != 'entrada' && t != 'saida') {
      throw ArgumentError('tipo deve ser "entrada" ou "saida"');
    }
    if (valorCentavos <= 0) {
      throw ArgumentError('valorCentavos deve ser maior que zero');
    }
    final cat = categoria.trim();
    if (cat.isEmpty) throw ArgumentError('categoria é obrigatória');
    final d = data.trim();
    if (!_dataValida(d)) {
      throw FormatException('data deve estar no formato AAAA-MM-DD válida');
    }
    final tr = Transacao(
      id: _proximoIdTransacao++,
      descricao: desc,
      tipo: t,
      valorCentavos: valorCentavos,
      categoria: cat,
      data: d,
    );
    transacoes.add(tr);
    return tr;
  }

  List<Transacao> listarTransacoes({String? tipo, String? categoria, String? mes}) {
    if (mes != null && mes.isNotEmpty && !_mesValido(mes)) {
      throw FormatException('mes deve estar no formato AAAA-MM');
    }
    return transacoes.where((tr) {
      if (tipo != null && tipo.isNotEmpty && tr.tipo != tipo) return false;
      if (categoria != null &&
          categoria.isNotEmpty &&
          tr.categoria.toLowerCase() != categoria.trim().toLowerCase()) {
        return false;
      }
      if (mes != null && mes.isNotEmpty && !tr.data.startsWith(mes)) return false;
      return true;
    }).toList();
  }

  Map<String, Object?> resumir(String mes) {
    final m = mes.trim();
    if (!_mesValido(m)) throw FormatException('mes deve estar no formato AAAA-MM');
    var entradas = 0;
    var saidas = 0;
    var total = 0;
    final porCategoria = <String, Map<String, int>>{};
    for (final tr in transacoes) {
      if (!tr.data.startsWith(m)) continue;
      total++;
      final cat = porCategoria.putIfAbsent(
          tr.categoria, () => {'entradasCentavos': 0, 'saidasCentavos': 0, 'saldoCentavos': 0});
      if (tr.tipo == 'entrada') {
        entradas += tr.valorCentavos;
        cat['entradasCentavos'] = cat['entradasCentavos']! + tr.valorCentavos;
        cat['saldoCentavos'] = cat['saldoCentavos']! + tr.valorCentavos;
      } else {
        saidas += tr.valorCentavos;
        cat['saidasCentavos'] = cat['saidasCentavos']! + tr.valorCentavos;
        cat['saldoCentavos'] = cat['saldoCentavos']! - tr.valorCentavos;
      }
    }
    return {
      'mes': m,
      'entradasCentavos': entradas,
      'saidasCentavos': saidas,
      'saldoCentavos': entradas - saidas,
      'totalTransacoes': total,
      'porCategoria': porCategoria,
    };
  }

  bool removerTransacao(int id) {
    final antes = transacoes.length;
    transacoes.removeWhere((tr) => tr.id == id);
    return transacoes.length < antes;
  }

  Meta criarMeta({required String nome, required int valorObjetivoCentavos, String prazo = ''}) {
    final n = nome.trim();
    if (n.isEmpty) throw ArgumentError('nome é obrigatório');
    if (valorObjetivoCentavos <= 0) {
      throw ArgumentError('valorObjetivoCentavos deve ser maior que zero');
    }
    final p = prazo.trim();
    if (p.isNotEmpty && !_mesValido(p) && !_dataValida(p)) {
      throw FormatException('prazo deve ser AAAA-MM, AAAA-MM-DD ou vazio');
    }
    final meta = Meta(
      id: _proximoIdMeta++,
      nome: n,
      valorObjetivoCentavos: valorObjetivoCentavos,
      prazo: p,
    );
    metas.add(meta);
    return meta;
  }

  List<Meta> listarMetas() => List<Meta>.from(metas);

  Meta aportarMeta(int id, int valorCentavos) {
    if (valorCentavos <= 0) throw ArgumentError('valorCentavos deve ser maior que zero');
    for (final meta in metas) {
      if (meta.id == id) {
        meta.valorAtualCentavos += valorCentavos;
        return meta;
      }
    }
    throw ArgumentError('meta não encontrada: $id');
  }

  double percentualMeta(int id) {
    for (final meta in metas) {
      if (meta.id == id) {
        if (meta.valorObjetivoCentavos <= 0) return 0.0;
        return meta.valorAtualCentavos / meta.valorObjetivoCentavos * 100.0;
      }
    }
    throw ArgumentError('meta não encontrada: $id');
  }

  Future<void> salvar(String caminho) async {
    final arquivo = File(caminho);
    final pai = arquivo.parent;
    if (pai.path.isNotEmpty && pai.path != '.') {
      await pai.create(recursive: true);
    }
    final dados = {
      'transacoes': transacoes.map((t) => t.toJson()).toList(),
      'metas': metas.map((m) => m.toJson()).toList(),
      'proximoIdTransacao': _proximoIdTransacao,
      'proximoIdMeta': _proximoIdMeta,
    };
    await arquivo.writeAsString(jsonEncode(dados), flush: true);
  }

  Future<void> carregar(String caminho) async {
    final arquivo = File(caminho);
    if (!await arquivo.exists()) return;
    final conteudo = (await arquivo.readAsString()).trim();
    if (conteudo.isEmpty) return;
    final decoded = jsonDecode(conteudo);
    if (decoded is! Map) return;
    final mapa = decoded.map((k, v) => MapEntry(k.toString(), v));
    transacoes.clear();
    metas.clear();
    final listaT = mapa['transacoes'];
    if (listaT is List) {
      for (final item in listaT) {
        if (item is Map) {
          transacoes.add(Transacao.fromJson(item.map((k, v) => MapEntry(k.toString(), v))));
        }
      }
    }
    final listaM = mapa['metas'];
    if (listaM is List) {
      for (final item in listaM) {
        if (item is Map) {
          metas.add(Meta.fromJson(item.map((k, v) => MapEntry(k.toString(), v))));
        }
      }
    }
    var maiorT = 0;
    for (final t in transacoes) {
      if (t.id > maiorT) maiorT = t.id;
    }
    var maiorM = 0;
    for (final m in metas) {
      if (m.id > maiorM) maiorM = m.id;
    }
    _proximoIdTransacao = _intDeJson(mapa['proximoIdTransacao'], maiorT + 1);
    if (_proximoIdTransacao <= maiorT) _proximoIdTransacao = maiorT + 1;
    _proximoIdMeta = _intDeJson(mapa['proximoIdMeta'], maiorM + 1);
    if (_proximoIdMeta <= maiorM) _proximoIdMeta = maiorM + 1;
  }
}
