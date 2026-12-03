import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/data/local_store.dart';

import '../test/support/fotos_fakes.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android: cache antigo sem responsável e cache atual por profissional',
    (tester) async {
      // API simulada, sem acesso ao servidor real ou ao banco pessoal do aplicativo.
      final pasta = await Directory.systemTemp.createTemp(
        'profissionais-cache-teste-',
      );
      const servidor = 'https://profissionais-teste.invalid/api';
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
          },
        ],
        'servicos': [
          {
            'id': 1,
            'nome': 'Banho especial',
            'duracao_minutos': 90,
            'preco_centavos': 7000,
            'ativo': true,
          },
        ],
      };
      AppRepository criar(bool online) => AppRepository(
        local: LocalStore(diretorio: pasta.path),
        fotos: fotosTeste(),
        galeria: GaleriaTeste(),
        api: ApiClient(
          baseUrl: servidor,
          client: MockClient((_) async {
            if (!online) throw http.ClientException('Sem rede');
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
        expect(antigo.profissionais, isEmpty);
        expect(antigo.agendamentos.single.profissionalId, isNull);
        expect(
          antigo.nomeProfissional(antigo.agendamentos.single),
          'Sem profissional definido',
        );
        await antigo.fechar();
        estado['profissionais'] = [
          {'id': 8, 'nome': 'Ana Souza', 'ativo': false},
          {'id': 9, 'nome': 'Bruno', 'ativo': true},
        ];
        (estado['agendamentos'] as List).first['profissional_id'] = 8;
        final online = criar(true);
        repos.add(online);
        await online.iniciar();
        await online.fechar();
        final offline = criar(false);
        repos.add(offline);
        await offline.iniciar();
        expect(offline.offline, isTrue);
        expect(offline.podeGravar, isFalse);
        expect(offline.profissionais.map((p) => p.id), [8, 9]);
        expect(offline.profissionais.first.ativo, isFalse);
        expect(offline.agendamentos.single.profissionalId, 8);
        expect(
          offline.nomeProfissional(offline.agendamentos.single),
          'Ana Souza',
        );
        expect(offline.agendamentos.single.id, 30);
        expect(offline.agendamentos.single.servico, 'Banho');
        expect(offline.agendamentos.single.duracaoMinutos, 75);
        expect(offline.agendamentos.single.precoCentavos, 4590);
        expect(
          offline.clientes.single.pets.single.cuidados,
          'Cuidado com as patas.',
        );
        expect(offline.clientes.single.pets.single.preferencias, 'Tosa baixa.');
        expect(await offline.local.origem(), origem);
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
