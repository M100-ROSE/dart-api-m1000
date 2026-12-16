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

int? _intPositivoDeJson(Object? v) {
  int? n;
  if (v is int) {
    n = v;
  } else if (v is num) {
    n = v.toInt();
  } else if (v is String) {
    n = int.tryParse(v.trim());
  }
  if (n == null || n <= 0) return null;
  return n;
}

/// Quantidade mínima de parcelas.
const int minParcelas = 2;

/// Quantidade máxima de parcelas.
const int maxParcelas = 36;

int _diasNoMes(int ano, int mes) {
  if (mes == 2) {
    final bissexto = (ano % 4 == 0 && ano % 100 != 0) || ano % 400 == 0;
    return bissexto ? 29 : 28;
  }
  const dias = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return dias[mes - 1];
}

/// Soma [meses] a [data] (AAAA-MM-DD), com rolamento de ano e clamp do dia
/// ao último dia do mês (ex.: 31/jan + 1 = 28 ou 29/fev).
/// Não usa overflow do DateTime; a data é ancorada no dia original:
/// 31/jan + 2 meses = 31/mar (não 28/mar).
String somarMeses(String data, int meses) {
  final d = data.trim();
  if (!_dataValida(d)) {
    throw FormatException('data deve estar no formato AAAA-MM-DD válida');
  }
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(d)!;
  final ano = int.parse(m.group(1)!);
  final mes = int.parse(m.group(2)!);
  final dia = int.parse(m.group(3)!);
  final totalMeses = ano * 12 + (mes - 1) + meses;
  final novoMesZero = totalMeses % 12;
  final novoAno = (totalMeses - novoMesZero) ~/ 12;
  final novoMes = novoMesZero + 1;
  final maxDia = _diasNoMes(novoAno, novoMes);
  final novoDia = dia > maxDia ? maxDia : dia;
  final a = novoAno.toString().padLeft(4, '0');
  final mm = novoMes.toString().padLeft(2, '0');
  final dd = novoDia.toString().padLeft(2, '0');
  return '$a-$mm-$dd';
}

/// Divide [valorTotalCentavos] em [quantidadeParcelas] valores inteiros:
/// base = total ~/ n; as primeiras (total % n) parcelas recebem +1 centavo.
/// A soma é sempre exatamente [valorTotalCentavos].
List<int> dividirValorCentavos(int valorTotalCentavos, int quantidadeParcelas) {
  if (valorTotalCentavos <= 0) {
    throw ArgumentError('valorTotalCentavos deve ser maior que zero');
  }
  if (quantidadeParcelas < 1) {
    throw ArgumentError('quantidadeParcelas deve ser maior que zero');
  }
  final base = valorTotalCentavos ~/ quantidadeParcelas;
  final resto = valorTotalCentavos % quantidadeParcelas;
  return List<int>.generate(
    quantidadeParcelas,
    (i) => base + (i < resto ? 1 : 0),
    growable: false,
  );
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
  // Parcelamento: null em transações comuns; presentes em parcelas.
  final int? grupoParcelamento;
  final int? parcelaAtual; // 1..totalParcelas
  final int? totalParcelas;

  const Transacao({
    required this.id,
    required this.descricao,
    required this.tipo,
    required this.valorCentavos,
    required this.categoria,
    required this.data,
    this.grupoParcelamento,
    this.parcelaAtual,
    this.totalParcelas,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'descricao': descricao,
        'tipo': tipo,
        'valorCentavos': valorCentavos,
        'categoria': categoria,
        'data': data,
        'grupoParcelamento': grupoParcelamento,
        'parcelaAtual': parcelaAtual,
        'totalParcelas': totalParcelas,
      };

  factory Transacao.fromJson(Map<String, dynamic> json) => Transacao(
        id: _intDeJson(json['id'], 0),
        descricao: (json['descricao'] ?? '').toString(),
        tipo: (json['tipo'] ?? '').toString(),
        valorCentavos: _intDeJson(json['valorCentavos'], 0),
        categoria: (json['categoria'] ?? '').toString(),
        data: (json['data'] ?? '').toString(),
        grupoParcelamento: _intPositivoDeJson(json['grupoParcelamento']),
        parcelaAtual: _intPositivoDeJson(json['parcelaAtual']),
        totalParcelas: _intPositivoDeJson(json['totalParcelas']),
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
  int _proximoGrupoParcelamento = 1;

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

  /// Cria [quantidadeParcelas] transações mensais vinculadas por
  /// [Transacao.grupoParcelamento] (inteiro sequencial, mesmo padrão dos ids).
  /// Valida tudo antes de inserir qualquer parcela: em erro, nada é persistido
  /// em memória (e o servidor também não salva o arquivo).
  /// Descrição ganha sufixo " (atual/total)", exceto se já terminar com
  /// "(n/m)" — nesse caso a descrição original é mantida sem novo sufixo.
  List<Transacao> adicionarTransacaoParcelada({
    required String descricao,
    required String tipo,
    required int valorTotalCentavos,
    required int quantidadeParcelas,
    required String categoria,
    required String dataPrimeiraParcela,
  }) {
    final desc = descricao.trim();
    if (desc.isEmpty) throw ArgumentError('descricao é obrigatória');
    final t = tipo.trim();
    if (t != 'entrada' && t != 'saida') {
      throw ArgumentError('tipo deve ser "entrada" ou "saida"');
    }
    if (valorTotalCentavos <= 0) {
      throw ArgumentError('valorTotalCentavos deve ser maior que zero');
    }
    if (quantidadeParcelas < minParcelas || quantidadeParcelas > maxParcelas) {
      throw ArgumentError(
          'quantidadeParcelas deve estar entre $minParcelas e $maxParcelas');
    }
    if (valorTotalCentavos < quantidadeParcelas) {
      throw ArgumentError(
          'valorTotalCentavos deve ser maior ou igual à quantidadeParcelas '
          '(cada parcela vale pelo menos 1 centavo)');
    }
    final cat = categoria.trim();
    if (cat.isEmpty) throw ArgumentError('categoria é obrigatória');
    final d = dataPrimeiraParcela.trim();
    if (!_dataValida(d)) {
      throw FormatException(
          'dataPrimeiraParcela deve estar no formato AAAA-MM-DD válida');
    }

    final valores = dividirValorCentavos(valorTotalCentavos, quantidadeParcelas);
    final jaTemSufixo = RegExp(r'\(\d+/\d+\)\s*$').hasMatch(desc);
    final grupo = _proximoGrupoParcelamento++;
    final novas = <Transacao>[];
    for (var i = 0; i < quantidadeParcelas; i++) {
      final atual = i + 1;
      novas.add(Transacao(
        id: _proximoIdTransacao++,
        descricao: jaTemSufixo ? desc : '$desc ($atual/$quantidadeParcelas)',
        tipo: t,
        valorCentavos: valores[i],
        categoria: cat,
        data: somarMeses(d, i),
        grupoParcelamento: grupo,
        parcelaAtual: atual,
        totalParcelas: quantidadeParcelas,
      ));
    }
    transacoes.addAll(novas);
    return novas;
  }

  List<Transacao> listarTransacoes(
      {String? tipo, String? categoria, String? mes, int? grupoParcelamento}) {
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
      if (grupoParcelamento != null && tr.grupoParcelamento != grupoParcelamento) {
        return false;
      }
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
      'proximoGrupoParcelamento': _proximoGrupoParcelamento,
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
    var maiorG = 0;
    for (final t in transacoes) {
      final g = t.grupoParcelamento;
      if (g != null && g > maiorG) maiorG = g;
    }
    _proximoGrupoParcelamento =
        _intDeJson(mapa['proximoGrupoParcelamento'], maiorG + 1);
    if (_proximoGrupoParcelamento <= maiorG) {
      _proximoGrupoParcelamento = maiorG + 1;
    }
  }
}
