import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/data/local_store.dart';
import 'package:sqflite/sqflite.dart';

import '../test/support/fotos_fakes.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Android: cache SQLite antigo e novo preservam os dados individuais',
    (tester) async {
      // A API é simulada e todos os bancos ficam em uma pasta exclusiva do teste.
      final pasta = await Directory.systemTemp.createTemp(
        'cuidados-pet-cache-',
      );
      const servidor = 'https://teste.invalid/api';
      final pets = <Map<String, Object?>>[
        {
          'id': 11,
          'cliente_id': 7,
          'nome': 'Rex',
          'especie': 'Outro',
          'raca': '',
          'porte': 'Médio',
        },
        {
          'id': 12,
          'cliente_id': 7,
          'nome': 'Luna',
          'especie': 'Outro',
          'raca': '',
          'porte': 'Pequeno',
        },
      ];
      final estado = {
        'clientes': [
          {'id': 7, 'nome': 'Ana Maria', 'telefone': '', 'pets': pets},
        ],
        'agendamentos': [],
      };
      final local = LocalStore(diretorio: pasta.path);
      AppRepository criar(bool online) => AppRepository(
        local: LocalStore(diretorio: pasta.path),
        fotos: fotosTeste(),
        galeria: GaleriaTeste(),
        api: ApiClient(
          baseUrl: servidor,
          client: MockClient((r) async {
            if (!online) throw http.ClientException('Sem rede');
            if (r.method == 'PUT') {
              final dados = (jsonDecode(r.body) as Map)['pet'] as Map;
              pets.first.addAll(Map<String, Object?>.from(dados));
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
      try {
        // Grava o formato antigo do cache, antes da introdução dos campos.
        await local.salvarCache(servidor, estado);
        final origem = await local.origem();
        await local.fechar();
        final antigo = criar(false);
        repos.add(antigo);
        await antigo.iniciar();
        expect(antigo.offline, isTrue);
        expect(antigo.clientes.single.pets.first.cuidados, '');
        expect(antigo.clientes.single.pets.last.preferencias, '');
        await antigo.fechar();

        final online = criar(true);
        repos.add(online);
        await online.iniciar();
        await online.salvarClienteComPet(
          clienteId: 7,
          petId: 11,
          nomeCliente: 'Ana Maria',
          telefone: '',
          nomePet: 'Rex',
          especie: 'Outro',
          raca: '',
          porte: 'Médio',
          cuidados: '  Sensível ao produto X.\nCuidado com as patas!  ',
          preferencias: 'Tosa baixa.',
        );
        await online.fechar();

        final reaberto = criar(false);
        repos.add(reaberto);
        await reaberto.iniciar();
        expect(reaberto.offline, isTrue);
        expect(reaberto.podeGravar, isFalse);
        expect(
          reaberto.clientes.single.pets.first.cuidados,
          'Sensível ao produto X.\nCuidado com as patas!',
        );
        expect(reaberto.clientes.single.pets.first.preferencias, 'Tosa baixa.');
        expect(reaberto.clientes.single.pets.last.cuidados, '');
        expect(reaberto.clientes.single.pets.map((p) => p.id), [11, 12]);
        expect(await reaberto.local.origem(), origem);
        await reaberto.fechar();

        final limpar = criar(true);
        repos.add(limpar);
        await limpar.iniciar();
        await limpar.salvarClienteComPet(
          clienteId: 7,
          petId: 11,
          nomeCliente: 'Ana Maria',
          telefone: '',
          nomePet: 'Rex',
          especie: 'Outro',
          raca: '',
          porte: 'Médio',
          cuidados: '',
          preferencias: ' \n ',
        );
        await limpar.fechar();
        final limpo = criar(false);
        repos.add(limpo);
        await limpo.iniciar();
        expect(limpo.clientes.single.pets.first.cuidados, '');
        expect(limpo.clientes.single.pets.first.preferencias, '');
        // Confere que o cache continua com o mesmo esquema SQLite, versão 1.
        await limpo.fechar();
        final db = await openDatabase(
          path.join(pasta.path, 'banho_tosa_api_cache.db'),
          readOnly: true,
        );
        expect(await db.getVersion(), 1);
        await db.close();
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
