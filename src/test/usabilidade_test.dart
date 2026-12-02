import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/main.dart';
import 'package:petshop_app/screens/cliente_form_screen.dart';
import 'package:petshop_app/screens/configuracao_agenda_screen.dart';
import 'package:petshop_app/screens/home_shell.dart';
import 'package:petshop_app/screens/novo_agendamento_screen.dart';
import 'package:petshop_app/screens/splash_screen.dart';

import 'agenda_screen_test.dart' show CenarioAgenda;
import 'support/fakes.dart';
import 'support/fotos_fakes.dart';

Future<void> tocar(WidgetTester tester, Finder alvo) async {
  await tester.ensureVisible(alvo);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pumpAndSettle();
}

Future<void> editarCliente(WidgetTester tester) async {
  await tocar(tester, find.byType(NavigationDestination).last);
  await tocar(tester, find.byTooltip('Opções do cliente'));
  await tocar(tester, find.text('Editar'));
}

Future<void> abrirConfiguracao(WidgetTester tester) async {
  await tocar(tester, find.byTooltip('Mais opções'));
  await tocar(tester, find.text('Configurar agenda'));
}

Future<void> voltar(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  setUpAll(() => initializeDateFormatting('pt_BR'));
  late CenarioAgenda c;
  setUp(() => c = CenarioAgenda());
  tearDown(() async {
    await c.repo.fechar();
    c.repo.dispose();
  });

  testWidgets(
    'abertura espera a resposta real e segue sem pausa de dois segundos',
    (tester) async {
      final resposta = Completer<http.Response>();
      var consultas = 0;
      final repo = AppRepository(
        local: MemoriaLocal(),
        fotos: fotosTeste(),
        galeria: GaleriaTeste(),
        api: ApiClient(
          client: MockClient((_) {
            consultas++;
            return resposta.future;
          }),
        ),
      );
      final inicio = tester.binding.clock.now();
      await tester.pumpWidget(BanhoTosaApp(repository: repo));
      await tester.pump();
      expect(consultas, 1);
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('Banho & Tosa'), findsOneWidget);
      resposta.complete(
        http.Response(jsonEncode({'clientes': [], 'agendamentos': []}), 200),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeShell), findsOneWidget);
      expect(
        tester.binding.clock.now().difference(inicio),
        lessThan(const Duration(seconds: 2)),
      );
      expect(consultas, 1);
      await tester.pumpWidget(const SizedBox());
      await repo.fechar();
      repo.dispose();
    },
  );
  testWidgets('abrir edição e voltar sem mudanças não pede confirmação', (
    tester,
  ) async {
    await c.abrir(tester);
    await editarCliente(tester);
    await voltar(tester);
    expect(find.text('Descartar alterações?'), findsNothing);
    expect(find.byType(ClienteFormScreen), findsNothing);
    expect(c.gravacoes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('voltar preserva preenchimento até confirmar descarte', (
    tester,
  ) async {
    await c.abrir(tester);
    await editarCliente(tester);
    final nome = find.byKey(const ValueKey('nome_cliente'));
    await tester.enterText(nome, 'Ana Maria Souza');
    await tester.pumpAndSettle();
    await voltar(tester);
    expect(find.text('Descartar alterações?'), findsOneWidget);
    await tocar(tester, find.text('Continuar editando'));
    expect(
      tester.widget<TextFormField>(nome).controller!.text,
      'Ana Maria Souza',
    );
    await voltar(tester);
    await tocar(tester, find.text('Descartar'));
    expect(find.byType(ClienteFormScreen), findsNothing);
    expect(c.repo.clientes.single.nome, 'Ana Maria');
    expect(c.gravacoes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('reverter o texto para o valor original dispensa confirmação', (
    tester,
  ) async {
    await c.abrir(tester);
    await editarCliente(tester);
    final nome = find.byKey(const ValueKey('nome_cliente'));
    await tester.enterText(nome, 'Ana Maria Souza');
    await tester.pumpAndSettle();
    await tester.enterText(nome, 'Ana Maria');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Descartar alterações?'), findsNothing);
    expect(find.byType(ClienteFormScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('novo agendamento confirma descarte somente após alteração', (
    tester,
  ) async {
    await c.abrir(tester);
    await tocar(tester, find.text('Novo Agendamento'));
    await voltar(tester);
    expect(find.text('Descartar alterações?'), findsNothing);
    await tocar(tester, find.text('Novo Agendamento'));
    await tocar(tester, find.byType(DropdownButtonFormField<int>));
    await tocar(tester, find.text('Rex (Ana Maria)').last);
    await voltar(tester);
    expect(find.text('Descartar alterações?'), findsOneWidget);
    await tocar(tester, find.text('Descartar'));
    expect(find.byType(NovoAgendamentoScreen), findsNothing);
    expect(c.gravacoes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'configuração protege duração alterada e salva sem aviso de descarte',
    (tester) async {
      await c.abrir(tester);
      await abrirConfiguracao(tester);
      await tester.enterText(find.byKey(const ValueKey('duracao_Banho')), '75');
      await tester.pumpAndSettle();
      await voltar(tester);
      expect(find.text('Descartar alterações?'), findsOneWidget);
      await tocar(tester, find.text('Continuar editando'));
      await tocar(tester, find.text('Salvar configurações'));
      expect(find.byType(ConfiguracaoAgendaScreen), findsNothing);
      expect(find.text('Descartar alterações?'), findsNothing);
      expect(c.repo.configuracaoAgenda.duracoes['Banho'], 75);
      expect(c.gravacoes.single.method, 'PUT');
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('reverter dias da configuração não acusa alterações', (
    tester,
  ) async {
    await c.abrir(tester);
    await abrirConfiguracao(tester);
    await tocar(tester, find.widgetWithText(FilterChip, 'Seg'));
    await tocar(tester, find.widgetWithText(FilterChip, 'Seg'));
    await voltar(tester);
    expect(find.byType(ConfiguracaoAgendaScreen), findsNothing);
    expect(find.text('Descartar alterações?'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'contador só aparece perto do limite e continua limitando caracteres',
    (tester) async {
      await c.abrir(tester);
      await editarCliente(tester);
      expect(find.textContaining('/120'), findsNothing);
      expect(find.textContaining('/25'), findsNothing);
      final nome = find.byKey(const ValueKey('nome_cliente'));
      await tester.enterText(nome, 'A' * 96);
      await tester.pumpAndSettle();
      expect(find.text('96/120'), findsOneWidget);
      await tester.enterText(nome, 'A' * 130);
      await tester.pumpAndSettle();
      expect(tester.widget<TextFormField>(nome).controller!.text.length, 120);
      expect(find.text('120/120'), findsOneWidget);
      await tester.enterText(nome, 'Ana Maria');
      await tester.pumpAndSettle();
      expect(find.textContaining('/120'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('ação offline explica bloqueio e Atualizar restaura gravação', (
    tester,
  ) async {
    await c.abrir(tester);
    c.conectado = false;
    await c.repo.atualizar();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNull,
    );
    await tocar(tester, find.text('Novo Agendamento'));
    expect(find.textContaining('Sem conexão. Os dados salvos'), findsOneWidget);
    expect(find.byType(NovoAgendamentoScreen), findsNothing);
    expect(c.gravacoes, isEmpty);
    c.conectado = true;
    await tocar(tester, find.widgetWithText(SnackBarAction, 'Atualizar'));
    expect(c.repo.offline, isFalse);
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('confirmar sem pet explica o que falta sem enviar cadastro', (
    tester,
  ) async {
    await c.abrir(tester);
    await tocar(tester, find.text('Novo Agendamento'));
    await tocar(tester, find.text('Confirmar Agendamento'));
    expect(
      find.text('Selecione um cliente e pet antes de confirmar o agendamento.'),
      findsOneWidget,
    );
    expect(c.gravacoes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
