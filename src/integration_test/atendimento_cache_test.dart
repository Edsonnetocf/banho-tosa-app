import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/data/local_store.dart';
import 'package:petshop_app/models/etapa_atendimento.dart';

import '../test/support/fotos_fakes.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android: cache antigo e acompanhamento/observações reabertos offline',
    (tester) async {
      final pasta = await Directory.systemTemp.createTemp(
        'atendimento-cache-teste-',
      );
      const servidor = 'https://atendimento-teste.invalid/api';
      final estado = <String, Object?>{
        'clientes': [
          {
            'id': 7,
            'nome': 'Tutor',
            'telefone': '',
            'pets': [
              {
                'id': 11,
                'cliente_id': 7,
                'nome': 'Rex',
                'especie': 'Outro',
                'raca': '',
                'porte': 'Médio',
                'cuidados': 'Cuidado com as patas.',
                'preferencias': 'Tosa baixa.',
              },
            ],
          },
        ],
        'agendamentos': [
          {
            'id': 30,
            'pet_id': 11,
            'cliente_nome': 'Tutor',
            'pet_nome': 'Rex',
            'data_hora': '2020-01-01T03:00:00',
            'servico': 'Banho',
            'servico_id': 1,
            'duracao_minutos': 75,
            'preco_centavos': 4590,
            'profissional_id': 8,
            'status': 'concluido',
          },
        ],
        'profissionais': [
          {'id': 8, 'nome': 'Ana Souza', 'ativo': false},
        ],
      };
      AppRepository criar(bool online) => AppRepository(
        local: LocalStore(diretorio: pasta.path),
        fotos: fotosTeste(),
        galeria: GaleriaTeste(),
        api: ApiClient(
          baseUrl: servidor,
          client: MockClient((r) async {
            if (!online) throw http.ClientException('Sem rede');
            if (r.method == 'POST') {
              final a = (estado['agendamentos'] as List).first as Map;
              a['acompanhamento'] = true;
              a['horarios_reais'] = {
                'chegada': {
                  'instante_utc': '2026-12-03T01:00:00.000Z',
                  'horario_comercial': '2026-12-02T22:00:00.000',
                },
                'inicio': {
                  'instante_utc': '2026-12-03T01:10:00.000Z',
                  'horario_comercial': '2026-12-02T22:10:00.000',
                },
                'conclusao': {
                  'instante_utc': '2026-12-03T01:50:00.000Z',
                  'horario_comercial': '2026-12-02T22:50:00.000',
                },
              };
              a['observacoes'] = 'Toalha própria.\n  Manter franja!';
            }
            return http.Response(
              jsonEncode(estado),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      final repos = <AppRepository>[];
      final local = LocalStore(diretorio: pasta.path);
      try {
        await local.salvarCache(servidor, estado);
        final origem = await local.origem();
        await local.fechar();
        final antigo = criar(false);
        repos.add(antigo);
        await antigo.iniciar();
        expect(antigo.offline, isTrue);
        expect(antigo.agendamentos.single.observacoes, '');
        expect(antigo.agendamentos.single.horariosReais, isEmpty);
        expect(antigo.agendamentos.single.aguardandoRetirada, isFalse);
        await antigo.fechar();
        final online = criar(true);
        repos.add(online);
        await online.iniciar();
        await online.registrarEtapaAtendimento(30, EtapaAtendimento.conclusao);
        await online.fechar();
        final offline = criar(false);
        repos.add(offline);
        await offline.iniciar();
        final a = offline.agendamentos.single;
        expect(offline.offline, isTrue);
        expect(offline.podeGravar, isFalse);
        expect(a.horariosReais.length, 3);
        expect(a.aguardandoRetirada, isTrue);
        expect(
          a.horariosReais[EtapaAtendimento.conclusao]!.instanteUtc,
          '2026-12-03T01:50:00.000Z',
        );
        expect(
          a.horariosReais[EtapaAtendimento.conclusao]!.horarioComercial,
          DateTime.utc(2026, 12, 2, 22, 50),
        );
        expect(a.observacoes, 'Toalha própria.\n  Manter franja!');
        expect(a.id, 30);
        expect(a.petId, 11);
        expect(a.profissionalId, 8);
        expect(a.dataHora, DateTime(2020, 1, 1, 3));
        expect(a.duracaoMinutos, 75);
        expect(a.precoCentavos, 4590);
        expect(a.servico, 'Banho');
        expect(offline.nomeProfissional(a), 'Ana Souza');
        expect(
          offline.clientes.single.pets.single.cuidados,
          'Cuidado com as patas.',
        );
        expect(offline.clientes.single.pets.single.preferencias, 'Tosa baixa.');
        expect(await offline.local.origem(), origem);
        await expectLater(
          offline.registrarEtapaAtendimento(30, EtapaAtendimento.retirada),
          throwsA(isA<StateError>()),
        );
      } finally {
        for (final repo in repos) {
          await repo.fechar();
          repo.dispose();
        }
        await local.fechar();
        await pasta.delete(recursive: true);
      }
    },
  );
}
