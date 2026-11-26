import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/data/app_scope.dart';
import 'package:petshop_app/data/catalogo_racas.dart';
import 'package:petshop_app/data/especie_racas.dart';
import 'package:petshop_app/data/racas_repository.dart';
import 'package:petshop_app/data/racas_api.dart';
import 'package:petshop_app/models/cliente.dart';
import 'package:petshop_app/models/pet.dart';
import 'package:petshop_app/screens/cliente_form_screen.dart';

import 'support/racas_fakes.dart';
import 'support/fakes.dart';
import 'support/fotos_fakes.dart';

void main() {
  for (final especie in ['Cachorro', 'Gato']) {
    for (final editar in [false, true]) {
      testWidgets(
        '$especie: ${editar ? 'edição preserva raça existente' : 'cadastro salva raça selecionada'} no contrato HTTP atual',
        (tester) async {
          final racas = RacasRepository(
            cache: CacheRacasTeste(
              CatalogoRacas(
                nomes: ['Pastor-alemão'],
                atualizadoEm: DateTime.now(),
              ),
            ),
          );
          final racasGatos = RacasRepository(
            especie: EspecieRacas.gato,
            cache: CacheRacasTeste(
              CatalogoRacas(
                nomes: ['Gato siamês'],
                atualizadoEm: DateTime.now(),
              ),
            ),
          );
          Map<String, dynamic>? enviado;
          String? metodo;
          final repo = AppRepository(
            fotos: fotosTeste(),
            galeria: GaleriaTeste(),
            local: MemoriaLocal(),
            api: ApiClient(
              client: MockClient((r) async {
                if (r.method == 'GET') {
                  return http.Response(
                    jsonEncode({'clientes': [], 'agendamentos': []}),
                    200,
                    headers: {
                      'content-type': 'application/json; charset=utf-8',
                    },
                  );
                }
                metodo = r.method;
                enviado = jsonDecode(r.body) as Map<String, dynamic>;
                final pet = Map<String, dynamic>.from(enviado!['pet'] as Map);
                return http.Response(
                  jsonEncode({
                    'clientes': [
                      {
                        'id': 1,
                        'nome': enviado!['nome'],
                        'telefone': enviado!['telefone'],
                        'pets': [
                          {...pet, 'id': 2, 'cliente_id': 1},
                        ],
                      },
                    ],
                    'agendamentos': [],
                  }),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
              }),
            ),
          );
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox());
            await repo.fechar();
            repo.dispose();
            await racas.fechar();
            racas.dispose();
            await racasGatos.fechar();
            racasGatos.dispose();
          });
          await repo.iniciar();
          final antigo = Cliente(
            id: 1,
            nome: 'Tutor existente',
            telefone: '',
            pets: [
              Pet(
                id: 2,
                clienteId: 1,
                nome: 'Pet existente',
                especie: especie,
                raca: 'Raça informada anteriormente',
                porte: 'Médio',
              ),
            ],
          );
          await tester.pumpWidget(
            AppScope(
              repository: repo,
              child: MaterialApp(
                home: Builder(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ClienteFormScreen(
                            cliente: editar ? antigo : null,
                            racasRepository: racas,
                            racasGatosRepository: racasGatos,
                          ),
                        ),
                      ),
                      child: const Text('Abrir'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Abrir'));
          await tester.pumpAndSettle();
          final campos = find.byType(TextFormField);
          if (!editar) {
            await tester.enterText(campos.at(0), 'Tutor novo');
            await tester.ensureVisible(campos.at(2));
            await tester.enterText(campos.at(2), 'Rex');
          }
          if (!editar && especie == 'Gato') {
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
            await tester.ensureVisible(find.text('Cachorro'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Cachorro'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Gato').last);
            await tester.pumpAndSettle();
          }
          final campo = find.byKey(const ValueKey('campo_raca'));
          await tester.ensureVisible(campo);
          if (editar) {
            expect(
              tester.widget<TextFormField>(campo).controller!.text,
              antigo.pets.single.raca,
            );
          } else {
            await tester.enterText(
              campo,
              especie == 'Gato' ? 'siames' : 'alemao',
            );
            await tester.pumpAndSettle();
            await tester.tap(
              find.text(especie == 'Gato' ? 'Gato siamês' : 'Pastor-alemão'),
            );
            await tester.pumpAndSettle();
          }
          final salvar = find.widgetWithText(
            ElevatedButton,
            editar ? 'Salvar Alterações' : 'Salvar',
          );
          await tester.scrollUntilVisible(
            salvar,
            150,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(salvar);
          await tester.pumpAndSettle();
          expect(metodo, editar ? 'PUT' : 'POST');
          final esperado = editar
              ? antigo.pets.single.raca
              : especie == 'Gato'
              ? 'Gato siamês'
              : 'Pastor-alemão';
          expect(enviado!['pet']['especie'], especie);
          expect(enviado!['pet']['raca'], esperado);
          expect(repo.clientes.single.pets.single.raca, esperado);
        },
      );
    }
  }
  for (final consultaPendente in [false, true]) {
    testWidgets(
      'troca Cachorro/Gato/Outro preserva texto e isola lista; consulta pendente=$consultaPendente',
      (tester) async {
        final respostaDog = Completer<http.Response>();
        http.Response dadosDog() => http.Response(
          jsonEncode({
            'results': {
              'bindings': [
                {
                  'nome': {
                    'type': 'literal',
                    'xml:lang': 'pt',
                    'value': 'Pequinês',
                  },
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
        final cachorros = RacasRepository(
          cache: CacheRacasTeste(
            consultaPendente
                ? null
                : CatalogoRacas(
                    nomes: ['Pequinês'],
                    atualizadoEm: DateTime.now(),
                  ),
          ),
          api: RacasApi(client: MockClient((_) => respostaDog.future)),
        );
        final gatos = RacasRepository(
          especie: EspecieRacas.gato,
          cache: CacheRacasTeste(
            CatalogoRacas(
              nomes: ['Gato persa'],
              atualizadoEm: DateTime.now(),
            ),
          ),
        );
        final app = AppRepository(
          local: MemoriaLocal(),
          fotos: fotosTeste(),
          galeria: GaleriaTeste(),
          api: ApiClient(
            client: MockClient(
              (_) async => http.Response(
                jsonEncode({'clientes': [], 'agendamentos': []}),
                200,
              ),
            ),
          ),
        );
        addTearDown(() async {
          if (!respostaDog.isCompleted) respostaDog.complete(dadosDog());
          await tester.pumpWidget(const SizedBox());
          await cachorros.fechar();
          cachorros.dispose();
          await gatos.fechar();
          gatos.dispose();
          await app.fechar();
          app.dispose();
        });
        await app.iniciar();
        await tester.pumpWidget(
          AppScope(
            repository: app,
            child: MaterialApp(
              home: ClienteFormScreen(
                racasRepository: cachorros,
                racasGatosRepository: gatos,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final campo = find.byKey(const ValueKey('campo_raca'));
        await tester.ensureVisible(campo);
        await tester.pumpAndSettle();
        await tester.enterText(campo, 'pe');
        await tester.pumpAndSettle();
        if (!consultaPendente) expect(find.text('Pequinês'), findsOneWidget);
        Future<void> trocar(String atual, String proxima) async {
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text(atual));
          await tester.pumpAndSettle();
          await tester.tap(find.text(atual));
          await tester.pumpAndSettle();
          await tester.tap(find.text(proxima).last);
          await tester.pumpAndSettle();
        }

        await trocar('Cachorro', 'Gato');
        expect(tester.widget<TextFormField>(campo).controller!.text, 'pe');
        await tester.ensureVisible(campo);
        await tester.pumpAndSettle();
        await tester.enterText(campo, 'per');
        await tester.pumpAndSettle();
        expect(find.text('Gato persa'), findsOneWidget);
        if (!respostaDog.isCompleted) respostaDog.complete(dadosDog());
        await tester.pumpAndSettle();
        expect(find.text('Gato persa'), findsOneWidget);
        expect(find.text('Pequinês'), findsNothing);
        await trocar('Gato', 'Outro');
        expect(tester.widget<TextFormField>(campo).controller!.text, 'per');
        await tester.ensureVisible(campo);
        await tester.pumpAndSettle();
        await tester.enterText(campo, 'Raça manual');
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('sugestoes_raca')), findsNothing);
        expect(find.textContaining('Carregando sugestões'), findsNothing);
        expect(find.textContaining('Nenhuma sugestão'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
