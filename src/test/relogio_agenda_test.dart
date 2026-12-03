import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';

import 'support/fakes.dart';
import 'support/fotos_fakes.dart';

void main() {
  test(
    'relógio comercial do servidor tem prioridade sobre fuso/data do aparelho',
    () async {
      var dispositivo = DateTime(2040, 1, 1);
      final api = ApiClient(
        agora: () => dispositivo,
        client: MockClient(
          (_) async => http.Response(
            '{}',
            200,
            headers: {'x-servidor-agora': '2030-05-20T12:00:30.000'},
          ),
        ),
      );
      expect(api.agoraServidor, dispositivo);
      await api.requisitar('GET', '/estado');
      dispositivo = DateTime(2000, 1, 1);
      final esperado = DateTime.utc(2030, 5, 20, 12, 0, 30);
      expect(
        api.agoraServidor.difference(esperado).inMilliseconds,
        inInclusiveRange(0, 999),
      );
      api.close();
    },
  );
  test('cabeçalho de relógio inválido preserva referência anterior', () async {
    var cabecalho = '2030-02-30T12:00:00.000';
    final dispositivo = DateTime(2030, 5, 20, 10);
    final api = ApiClient(
      agora: () => dispositivo,
      client: MockClient(
        (_) async =>
            http.Response('{}', 200, headers: {'x-servidor-agora': cabecalho}),
      ),
    );
    await api.requisitar('GET', '/estado');
    expect(api.agoraServidor, dispositivo);
    cabecalho = 'não é uma data';
    await api.requisitar('GET', '/estado');
    expect(api.agoraServidor, dispositivo);
    api.close();
  });
  test('repositório bloqueia novo agendamento passado antes do HTTP e permite editar histórico', () async {
    final chamadas = <http.Request>[];
    final repo = AppRepository(
      local: MemoriaLocal(),
      fotos: fotosTeste(),
      galeria: GaleriaTeste(),
      api: ApiClient(
        agora: () => DateTime(2030, 5, 20, 10, 0, 30),
        client: MockClient((r) async {
          chamadas.add(r);
          return http.Response(
            jsonEncode({
              'clientes': [],
              'agendamentos': [],
              'profissionais': [
                {'id': 1, 'nome': 'Profissional Teste', 'ativo': true},
              ],
            }),
            200,
          );
        }),
      ),
    );
    await repo.iniciar();
    await expectLater(
      repo.salvarAgendamento(
        petId: 1,
        profissionalId: 1,
        dataHora: DateTime(2030, 5, 20, 10),
        servico: 'Banho',
      ),
      throwsA(
        isA<ApiException>().having(
          (e) => e.codigo,
          'código',
          'AGENDAMENTO_PASSADO',
        ),
      ),
    );
    expect(chamadas.length, 1);
    await repo.salvarAgendamento(
      id: 1,
      petId: 1,
      profissionalId: 1,
      dataHora: DateTime(2020, 1, 1),
      servico: 'Tosa',
    );
    expect(chamadas.last.method, 'PUT');
    await repo.salvarAgendamento(
      petId: 1,
      profissionalId: 1,
      dataHora: DateTime(2030, 5, 20, 10, 1),
      servico: 'Banho',
    );
    expect(chamadas.last.method, 'POST');
    await repo.fechar();
    repo.dispose();
  });
}
