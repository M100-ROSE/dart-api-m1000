import 'dart:io';

import 'package:dart_api_m1000/loja.dart';
import 'package:test/test.dart';

void main() {
  group('transacoes', () {
    test('adiciona entrada e saida', () {
      final loja = Loja();
      final t1 = loja.adicionarTransacao(
          descricao: 'Salario', tipo: 'entrada', valorCentavos: 100000, categoria: 'salario', data: '2026-01-05');
      final t2 = loja.adicionarTransacao(
          descricao: 'Aluguel', tipo: 'saida', valorCentavos: 25000, categoria: 'moradia', data: '2026-01-10');
      expect(t1.id, 1);
      expect(t2.id, 2);
      expect(loja.transacoes.length, 2);
    });

    test('validacoes lancam ArgumentError/FormatException', () {
      final loja = Loja();
      expect(
          () => loja.adicionarTransacao(
              descricao: ' ', tipo: 'entrada', valorCentavos: 100, categoria: 'x', data: '2026-01-01'),
          throwsArgumentError);
      expect(
          () => loja.adicionarTransacao(
              descricao: 'X', tipo: 'outro', valorCentavos: 100, categoria: 'x', data: '2026-01-01'),
          throwsArgumentError);
      expect(
          () => loja.adicionarTransacao(
              descricao: 'X', tipo: 'entrada', valorCentavos: 0, categoria: 'x', data: '2026-01-01'),
          throwsArgumentError);
      expect(
          () => loja.adicionarTransacao(
              descricao: 'X', tipo: 'entrada', valorCentavos: 100, categoria: ' ', data: '2026-01-01'),
          throwsArgumentError);
      expect(
          () => loja.adicionarTransacao(
              descricao: 'X', tipo: 'entrada', valorCentavos: 100, categoria: 'x', data: '05/01/2026'),
          throwsFormatException);
      expect(
          () => loja.adicionarTransacao(
              descricao: 'X', tipo: 'entrada', valorCentavos: 100, categoria: 'x', data: '2026-02-30'),
          throwsFormatException);
    });

    test('listar com filtros e remover', () {
      final loja = Loja();
      loja.adicionarTransacao(
          descricao: 'Salario', tipo: 'entrada', valorCentavos: 100000, categoria: 'salario', data: '2026-01-05');
      final s = loja.adicionarTransacao(
          descricao: 'Mercado', tipo: 'saida', valorCentavos: 5000, categoria: 'comida', data: '2026-02-01');
      expect(loja.listarTransacoes(tipo: 'saida').length, 1);
      expect(loja.listarTransacoes(categoria: 'SALARIO').length, 1);
      expect(loja.listarTransacoes(mes: '2026-01').length, 1);
      expect(() => loja.listarTransacoes(mes: '2026-13'), throwsFormatException);
      expect(loja.removerTransacao(s.id), isTrue);
      expect(loja.removerTransacao(999), isFalse);
      expect(loja.transacoes.length, 1);
    });
  });

  group('resumo', () {
    test('resumir mes com saldo e porCategoria', () {
      final loja = Loja();
      loja.adicionarTransacao(
          descricao: 'Salario', tipo: 'entrada', valorCentavos: 100000, categoria: 'salario', data: '2026-01-05');
      loja.adicionarTransacao(
          descricao: 'Aluguel', tipo: 'saida', valorCentavos: 25000, categoria: 'moradia', data: '2026-01-10');
      loja.adicionarTransacao(
          descricao: 'Onibus', tipo: 'saida', valorCentavos: 5000, categoria: 'transporte', data: '2026-01-15');
      loja.adicionarTransacao(
          descricao: 'Extra fev', tipo: 'entrada', valorCentavos: 9999, categoria: 'salario', data: '2026-02-01');

      final r = loja.resumir('2026-01');
      expect(r['entradasCentavos'], 100000);
      expect(r['saidasCentavos'], 30000);
      expect(r['saldoCentavos'], 70000);
      expect(r['totalTransacoes'], 3);
      final porCat = r['porCategoria'] as Map<String, Map<String, int>>;
      expect(porCat['salario']!['saldoCentavos'], 100000);
      expect(porCat['moradia']!['saidasCentavos'], 25000);
      expect(() => loja.resumir('janeiro'), throwsFormatException);
    });
  });

  group('metas', () {
    test('criar, aportar e percentual', () {
      final loja = Loja();
      final meta = loja.criarMeta(nome: 'Viagem', valorObjetivoCentavos: 200000, prazo: '2026-12');
      expect(meta.valorAtualCentavos, 0);
      expect(loja.percentualMeta(meta.id), 0.0);
      loja.aportarMeta(meta.id, 50000);
      expect(loja.percentualMeta(meta.id), 25.0);
      expect(() => loja.aportarMeta(999, 100), throwsArgumentError);
      expect(() => loja.percentualMeta(999), throwsArgumentError);
      expect(() => loja.criarMeta(nome: 'X', valorObjetivoCentavos: 0), throwsArgumentError);
      expect(() => loja.criarMeta(nome: ' ', valorObjetivoCentavos: 100), throwsArgumentError);
    });
  });

  group('persistencia', () {
    test('salvar e carregar em arquivo temporario', () async {
      final dir = await Directory.systemTemp.createTemp('dart_loja_test_');
      try {
        final caminho = '${dir.path}/dados.json';
        final loja = Loja();
        loja.adicionarTransacao(
            descricao: 'Salario', tipo: 'entrada', valorCentavos: 12345, categoria: 'salario', data: '2026-01-05');
        final meta = loja.criarMeta(nome: 'Reserva', valorObjetivoCentavos: 100000);
        loja.aportarMeta(meta.id, 1000);
        await loja.salvar(caminho);

        final outra = Loja();
        await outra.carregar(caminho);
        expect(outra.transacoes.length, 1);
        expect(outra.transacoes.first.valorCentavos, 12345);
        expect(outra.metas.length, 1);
        expect(outra.metas.first.valorAtualCentavos, 1000);
        // ids continuam sem colisao
        final t = outra.adicionarTransacao(
            descricao: 'Outra', tipo: 'saida', valorCentavos: 100, categoria: 'x', data: '2026-01-06');
        expect(t.id, 2);
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('carregar arquivo inexistente nao quebra', () async {
      final loja = Loja();
      await loja.carregar('${Directory.systemTemp.path}/nao-existe-dart-api-m1000.json');
      expect(loja.transacoes, isEmpty);
    });
  });

  group('funcoes puras de parcelamento', () {
    test('somarMeses: virada de ano, clamp fev e ancoragem no dia original', () {
      expect(somarMeses('2026-12-15', 1), '2027-01-15');
      expect(somarMeses('2026-01-31', 1), '2026-02-28'); // 2026 nao bissexto
      expect(somarMeses('2028-01-31', 1), '2028-02-29'); // 2028 bissexto
      expect(somarMeses('2026-01-31', 2), '2026-03-31'); // ancora no dia 31
      expect(somarMeses('2026-01-31', 0), '2026-01-31');
      expect(somarMeses('2026-03-31', -1), '2026-02-28');
      expect(somarMeses('2026-12-31', 2), '2027-02-28');
    });

    test('somarMeses rejeita data invalida', () {
      expect(() => somarMeses('2026-02-30', 1), throwsFormatException);
      expect(() => somarMeses('31/01/2026', 1), throwsFormatException);
      expect(() => somarMeses('', 1), throwsFormatException);
    });

    test('dividirValorCentavos: resto nas primeiras parcelas, soma exata', () {
      expect(dividirValorCentavos(10000, 3), [3334, 3333, 3333]);
      expect(dividirValorCentavos(101, 2), [51, 50]);
      expect(dividirValorCentavos(100, 3), [34, 33, 33]);
      final doze = dividirValorCentavos(999, 12);
      expect(doze.length, 12);
      expect(doze.fold<int>(0, (a, b) => a + b), 999);
      expect(doze.sublist(0, 3), [84, 84, 84]);
      expect(doze.sublist(3).every((v) => v == 83), isTrue);
      expect(() => dividirValorCentavos(0, 3), throwsArgumentError);
      expect(() => dividirValorCentavos(100, 0), throwsArgumentError);
    });
  });

  group('parcelamento', () {
    test('cria N parcelas vinculadas com soma exata, resto e datas mensais', () {
      final loja = Loja();
      final parcelas = loja.adicionarTransacaoParcelada(
        descricao: 'Notebook',
        tipo: 'saida',
        valorTotalCentavos: 10000,
        quantidadeParcelas: 3,
        categoria: 'eletronicos',
        dataPrimeiraParcela: '2026-01-31',
      );
      expect(parcelas.length, 3);
      expect(parcelas.map((t) => t.id).toList(), [1, 2, 3]);
      expect(parcelas.map((t) => t.valorCentavos).toList(), [3334, 3333, 3333]);
      expect(parcelas.fold<int>(0, (a, t) => a + t.valorCentavos), 10000);
      expect(parcelas.map((t) => t.data).toList(),
          ['2026-01-31', '2026-02-28', '2026-03-31']);
      expect(parcelas.map((t) => t.parcelaAtual).toList(), [1, 2, 3]);
      expect(parcelas.every((t) => t.totalParcelas == 3), isTrue);
      final grupo = parcelas.first.grupoParcelamento;
      expect(grupo, isNotNull);
      expect(parcelas.every((t) => t.grupoParcelamento == grupo), isTrue);
      expect(parcelas.map((t) => t.descricao).toList(),
          ['Notebook (1/3)', 'Notebook (2/3)', 'Notebook (3/3)']);
      expect(parcelas.every((t) => t.tipo == 'saida' && t.categoria == 'eletronicos'),
          isTrue);
      expect(loja.transacoes.length, 3);
    });

    test('transacao comum tem campos de parcelamento nulos e presentes no JSON', () {
      final loja = Loja();
      final t = loja.adicionarTransacao(
          descricao: 'Salario', tipo: 'entrada', valorCentavos: 1000,
          categoria: 'salario', data: '2026-01-05');
      expect(t.grupoParcelamento, isNull);
      expect(t.parcelaAtual, isNull);
      expect(t.totalParcelas, isNull);
      final json = t.toJson();
      expect(json.containsKey('grupoParcelamento'), isTrue);
      expect(json['grupoParcelamento'], isNull);
      expect(json.containsKey('parcelaAtual'), isTrue);
      expect(json.containsKey('totalParcelas'), isTrue);
    });

    test('nao duplica sufixo quando a descricao ja termina com (n/m)', () {
      final loja = Loja();
      final parcelas = loja.adicionarTransacaoParcelada(
        descricao: 'TV (1/12)',
        tipo: 'saida',
        valorTotalCentavos: 1200,
        quantidadeParcelas: 2,
        categoria: 'eletronicos',
        dataPrimeiraParcela: '2026-01-10',
      );
      expect(parcelas.map((t) => t.descricao).toList(), ['TV (1/12)', 'TV (1/12)']);
    });

    test('resumo enxerga cada parcela no seu mes', () {
      final loja = Loja();
      loja.adicionarTransacaoParcelada(
        descricao: 'Notebook',
        tipo: 'saida',
        valorTotalCentavos: 10000,
        quantidadeParcelas: 3,
        categoria: 'eletronicos',
        dataPrimeiraParcela: '2026-01-31',
      );
      expect(loja.resumir('2026-01')['saidasCentavos'], 3334);
      expect(loja.resumir('2026-01')['totalTransacoes'], 1);
      expect(loja.resumir('2026-02')['saidasCentavos'], 3333);
      expect(loja.resumir('2026-03')['saldoCentavos'], -3333);
      expect(loja.listarTransacoes(mes: '2026-02').single.descricao,
          'Notebook (2/3)');
    });

    test('listar filtra por grupoParcelamento', () {
      final loja = Loja();
      final p = loja.adicionarTransacaoParcelada(
        descricao: 'A',
        tipo: 'saida',
        valorTotalCentavos: 300,
        quantidadeParcelas: 3,
        categoria: 'x',
        dataPrimeiraParcela: '2026-01-01',
      );
      loja.adicionarTransacaoParcelada(
        descricao: 'B',
        tipo: 'saida',
        valorTotalCentavos: 200,
        quantidadeParcelas: 2,
        categoria: 'x',
        dataPrimeiraParcela: '2026-01-01',
      );
      final grupo = p.first.grupoParcelamento;
      expect(loja.listarTransacoes(grupoParcelamento: grupo).length, 3);
      expect(loja.listarTransacoes(grupoParcelamento: 999), isEmpty);
    });

    test('validacoes lancam erro e nada e persistido em memoria', () {
      final loja = Loja();
      Transacao chamar(
          {int valor = 10000,
          int parcelas = 3,
          String tipo = 'saida',
          String cat = 'x',
          String data = '2026-01-01'}) {
        return loja
            .adicionarTransacaoParcelada(
              descricao: 'X',
              tipo: tipo,
              valorTotalCentavos: valor,
              quantidadeParcelas: parcelas,
              categoria: cat,
              dataPrimeiraParcela: data,
            )
            .first;
      }
      expect(() => chamar(valor: 0), throwsArgumentError);
      expect(() => chamar(valor: -100), throwsArgumentError);
      expect(() => chamar(parcelas: 1), throwsArgumentError);
      expect(() => chamar(parcelas: 37), throwsArgumentError);
      expect(() => chamar(parcelas: 0), throwsArgumentError);
      expect(() => chamar(tipo: 'outro'), throwsArgumentError);
      expect(() => chamar(cat: ' '), throwsArgumentError);
      expect(() => chamar(valor: 2, parcelas: 3), throwsArgumentError);
      expect(() => chamar(data: '2026-02-30'), throwsFormatException);
      expect(() => chamar(data: '01/01/2026'), throwsFormatException);
      expect(() => chamar(data: ''), throwsFormatException);
      expect(
          () => loja.adicionarTransacaoParcelada(
              descricao: ' ',
              tipo: 'saida',
              valorTotalCentavos: 10000,
              quantidadeParcelas: 3,
              categoria: 'x',
              dataPrimeiraParcela: '2026-01-01'),
          throwsArgumentError);
      expect(loja.transacoes, isEmpty);
      // Contadores nao foram consumidos pelos erros.
      final ok = chamar();
      expect(ok.id, 1);
      expect(ok.grupoParcelamento, 1);
    });

    test('persistencia preserva grupo e nao colide ids/grupos ao recarregar', () async {
      final dir = await Directory.systemTemp.createTemp('dart_loja_parc_test_');
      try {
        final caminho = '${dir.path}/dados.json';
        final loja = Loja();
        loja.adicionarTransacaoParcelada(
          descricao: 'Notebook',
          tipo: 'saida',
          valorTotalCentavos: 10000,
          quantidadeParcelas: 3,
          categoria: 'eletronicos',
          dataPrimeiraParcela: '2026-12-31',
        );
        loja.adicionarTransacao(
            descricao: 'Extra', tipo: 'entrada', valorCentavos: 500,
            categoria: 'salario', data: '2027-01-05');
        await loja.salvar(caminho);

        final outra = Loja();
        await outra.carregar(caminho);
        expect(outra.transacoes.length, 4);
        final recarregadas =
            outra.listarTransacoes(grupoParcelamento: 1);
        expect(recarregadas.length, 3);
        expect(recarregadas.map((t) => t.data).toList(),
            ['2026-12-31', '2027-01-31', '2027-02-28']);
        expect(recarregadas.map((t) => t.parcelaAtual).toList(), [1, 2, 3]);
        expect(outra.transacoes.last.grupoParcelamento, isNull);

        final novoGrupo = outra.adicionarTransacaoParcelada(
          descricao: 'TV',
          tipo: 'saida',
          valorTotalCentavos: 200,
          quantidadeParcelas: 2,
          categoria: 'eletronicos',
          dataPrimeiraParcela: '2027-03-01',
        );
        expect(novoGrupo.first.grupoParcelamento, 2);
        expect(novoGrupo.first.id, 5);
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('carregar JSON legado sem campos de parcelamento nao quebra', () async {
      final dir = await Directory.systemTemp.createTemp('dart_loja_legado_test_');
      try {
        final caminho = '${dir.path}/dados.json';
        await File(caminho).writeAsString(
            '{"transacoes":[{"id":7,"descricao":"Antiga","tipo":"saida",'
            '"valorCentavos":900,"categoria":"x","data":"2026-01-01"}],'
            '"metas":[],"proximoIdTransacao":8,"proximoIdMeta":1}');
        final loja = Loja();
        await loja.carregar(caminho);
        expect(loja.transacoes.single.grupoParcelamento, isNull);
        final parcelas = loja.adicionarTransacaoParcelada(
          descricao: 'Nova',
          tipo: 'saida',
          valorTotalCentavos: 200,
          quantidadeParcelas: 2,
          categoria: 'x',
          dataPrimeiraParcela: '2026-02-01',
        );
        expect(parcelas.first.id, 8);
        expect(parcelas.first.grupoParcelamento, 1);
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });
}
