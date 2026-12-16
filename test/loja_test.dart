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
}
