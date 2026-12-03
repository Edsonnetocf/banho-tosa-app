import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/data/app_scope.dart';
import 'package:petshop_app/data/catalogo_racas.dart';
import 'package:petshop_app/data/racas_repository.dart';
import 'package:petshop_app/models/agendamento.dart';
import 'package:petshop_app/screens/cliente_form_screen.dart';
import 'package:petshop_app/screens/novo_agendamento_screen.dart';

import 'support/fakes.dart';
import 'support/fotos_fakes.dart';
import 'support/racas_fakes.dart';

class CenarioValidacoes {
  DateTime agora = DateTime(2030, 5, 20, 10, 0, 30);
  bool duplicado = false;
  int gravados = 0;
  final enviados = <Map<String, dynamic>>[];
  final metodos = <String>[];
  late final AppRepository repo;
  final racas = RacasRepository(
    cache: CacheRacasTeste(
      CatalogoRacas(
        nomes: ['Poodle'],
        atualizadoEm: DateTime.now(),
      ),
    ),
  );
  final clientes = <Map<String, dynamic>>[
    {
      'id': 1,
      'nome': 'Ana Maria',
      'telefone': '(62) 99999-1234',
      'pets': [
        {
          'id': 1,
          'cliente_id': 1,
          'nome': 'Rex',
          'especie': 'Outro',
          'raca': '',
          'porte': 'Médio',
        },
      ],
    },
  ];
  CenarioValidacoes() {
    repo = AppRepository(
      local: MemoriaLocal(),
      fotos: fotosTeste(),
      galeria: GaleriaTeste(),
      api: ApiClient(
        agora: () => agora,
        client: MockClient((r) async {
          if (r.method != 'GET') {
            final dados = jsonDecode(r.body) as Map<String, dynamic>;
            enviados.add(dados);
            metodos.add(r.method);
            if (duplicado &&
                r.url.path.endsWith('/clientes') &&
                dados['confirmar_duplicado'] != true) {
              return http.Response(
                jsonEncode({
                  'mensagem': 'Possível duplicado.',
                  'codigo': 'CADASTRO_DUPLICADO',
                }),
                409,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }
            gravados++;
            if (r.url.path.endsWith('/clientes')) {
              clientes.add({
                'id': 2,
                'nome': dados['nome'],
                'telefone': dados['telefone'],
                'pets': [
                  {
                    ...Map<String, dynamic>.from(dados['pet'] as Map),
                    'id': 2,
                    'cliente_id': 2,
                  },
                ],
              });
            }
          }
          return http.Response(
            jsonEncode({
              'clientes': clientes,
              'profissionais': [
                {'id': 1, 'nome': 'Profissional Teste', 'ativo': true},
              ],
              'agendamentos': [
                {
                  'id': 1,
                  'pet_id': 1,
                  'pet_nome': 'Rex',
                  'cliente_nome': 'Ana Maria',
                  'data_hora': '2020-01-01T09:00:00.000',
                  'servico': 'Banho',
                },
              ],
            }),
            r.method == 'POST' ? 201 : 200,
            headers: {
              'content-type': 'application/json; charset=utf-8',
              if (r.method == 'POST') 'location': '/api/clientes/2',
            },
          );
        }),
      ),
    );
  }
  Future<void> abrir(WidgetTester tester, Widget tela) async {
    await repo.iniciar();
    await tester.pumpWidget(
      AppScope(
        repository: repo,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<bool>(builder: (_) => tela),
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
  }

  Future<void> campo(WidgetTester tester, String chave, String texto) async {
    final f = find.byKey(ValueKey(chave));
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.enterText(f, texto);
    await tester.pumpAndSettle();
  }

  Future<void> salvarCliente(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final botao = find.widgetWithText(ElevatedButton, 'Salvar');
    await tester.scrollUntilVisible(
      botao,
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(botao);
    await tester.pumpAndSettle();
  }
}

void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;
  late CenarioValidacoes c;
  setUp(() => c = CenarioValidacoes());
  tearDown(() async {
    await c.repo.fechar();
    c.repo.dispose();
    await c.racas.fechar();
    c.racas.dispose();
  });
  testWidgets(
    'nomes, telefone e raça inválidos não enviam HTTP; correção salva texto limpo',
    (tester) async {
      await c.abrir(tester, ClienteFormScreen(racasRepository: c.racas));
      await c.campo(tester, 'nome_cliente', '1');
      await c.campo(tester, 'telefone', '11111111111');
      await c.campo(tester, 'nome_pet', '1');
      await c.campo(tester, 'campo_raca', '123');
      await c.salvarCliente(tester);
      expect(c.enviados, isEmpty);
      expect(find.text('Informe pelo menos duas letras.'), findsOneWidget);
      expect(
        find.text('Informe um número de telefone válido.'),
        findsOneWidget,
      );
      expect(
        find.text('O nome do pet deve conter pelo menos uma letra.'),
        findsOneWidget,
      );
      expect(
        find.text('A raça deve conter pelo menos uma letra.'),
        findsOneWidget,
      );
      await c.campo(tester, 'nome_cliente', '  Ana   Maria  ');
      await c.campo(tester, 'telefone', '62999991234');
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('telefone')))
            .controller!
            .text,
        '(62) 99999-1234',
      );
      await c.campo(tester, 'nome_pet', '  R2-D2  ');
      await c.campo(tester, 'campo_raca', '  Sem   raça definida  ');
      await c.salvarCliente(tester);
      expect(c.enviados.single['nome'], 'Ana Maria');
      expect(c.enviados.single['pet']['nome'], 'R2-D2');
      expect(c.enviados.single['pet']['raca'], 'Sem raça definida');
      expect(c.gravados, 1);
      expect(find.byType(ClienteFormScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'aviso de duplicado permite voltar ou confirmar sem gravação automática',
    (tester) async {
      c.duplicado = true;
      await c.abrir(tester, ClienteFormScreen(racasRepository: c.racas));
      await c.campo(tester, 'nome_cliente', 'Ana Maria');
      await c.campo(tester, 'telefone', '62999991234');
      await c.campo(tester, 'nome_pet', 'Rex');
      await c.salvarCliente(tester);
      expect(find.text('Possível cadastro duplicado'), findsOneWidget);
      expect(c.gravados, 0);
      expect(c.enviados.length, 1);
      await tester.tap(find.text('Voltar'));
      await tester.pumpAndSettle();
      expect(find.byType(ClienteFormScreen), findsOneWidget);
      expect(c.gravados, 0);
      await c.salvarCliente(tester);
      expect(c.enviados.length, 2);
      await tester.tap(find.text('Salvar mesmo assim'));
      await tester.pumpAndSettle();
      expect(c.enviados.length, 3);
      expect(c.enviados.first.containsKey('confirmar_duplicado'), isFalse);
      expect(c.enviados.last['confirmar_duplicado'], isTrue);
      expect(c.gravados, 1);
      expect(find.byType(ClienteFormScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  Future<void> escolherPet(WidgetTester tester) async {
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rex (Ana Maria)').last);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'novo agendamento começa no minuto seguinte e calendário bloqueia dias passados',
    (tester) async {
      await c.abrir(tester, const NovoAgendamentoScreen());
      await tester.tap(find.text('Escolher data'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DatePickerDialog>(find.byType(DatePickerDialog))
            .firstDate,
        DateTime(2030, 5, 20),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await escolherPet(tester);
      await tester.ensureVisible(find.text('Confirmar Agendamento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar Agendamento'));
      await tester.pumpAndSettle();
      expect(c.enviados.single['data_hora'], '2030-05-20T10:01:00.000');
      expect(c.metodos.single, 'POST');
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'formulário aberto não permite agendar horário que passou durante o preenchimento',
    (tester) async {
      await c.abrir(tester, const NovoAgendamentoScreen());
      await escolherPet(tester);
      c.agora = DateTime(2030, 5, 20, 10, 2);
      await tester.ensureVisible(find.text('Confirmar Agendamento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar Agendamento'));
      await tester.pumpAndSettle();
      expect(find.text('Escolha uma data e horário futuros.'), findsOneWidget);
      expect(c.enviados, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('editar histórico continua permitido', (tester) async {
    await c.abrir(
      tester,
      NovoAgendamentoScreen(
        agendamento: Agendamento(
          id: 1,
          petId: 1,
          clienteNome: 'Ana Maria',
          petNome: 'Rex',
          dataHora: DateTime(2020, 1, 1, 9),
          servico: 'Banho',
        ),
      ),
    );
    await tester.ensureVisible(find.text('Salvar Alterações'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salvar Alterações'));
    await tester.pumpAndSettle();
    expect(c.metodos.single, 'PUT');
    expect(c.enviados.single['data_hora'], '2020-01-01T09:00:00.000');
    await tester.pumpWidget(const SizedBox());
  });
}
