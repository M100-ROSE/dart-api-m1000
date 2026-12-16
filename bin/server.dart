import 'dart:io';

import 'package:dart_api_m1000/loja.dart';
import 'package:dart_api_m1000/servidor.dart';

Future<void> main() async {
  final porta = int.tryParse(Platform.environment['PORTA'] ?? '') ?? 8080;
  final caminhoEnv = (Platform.environment['DADOS_CAMINHO'] ?? '').trim();
  final caminho = caminhoEnv.isEmpty ? 'dados.json' : caminhoEnv;

  final loja = Loja();
  await loja.carregar(caminho);

  final server = await iniciarServidor(loja, porta, caminhoDados: caminho);
  stdout.writeln('dart-api-m1000 ouvindo em http://0.0.0.0:${server.port} (dados: $caminho)');
}
