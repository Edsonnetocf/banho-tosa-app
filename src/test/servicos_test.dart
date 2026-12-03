import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:petshop_app/data/api_client.dart';
import 'package:petshop_app/data/app_repository.dart';
import 'package:petshop_app/models/servico.dart';
import 'package:petshop_app/screens/novo_agendamento_screen.dart';
import 'package:petshop_app/screens/servicos_screen.dart';
import 'package:petshop_app/utils/preco.dart';

import 'agenda_screen_test.dart' show CenarioAgenda, pastaCapturas;
import 'support/fotos_fakes.dart';

Future<void> tocar(WidgetTester tester, Finder alvo) async {
  await tester.ensureVisible(alvo);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pumpAndSettle();
}

Future<void> catalogo(WidgetTester tester) async {
  await tocar(tester, find.byTooltip('Mais opções'));
  await tocar(tester, find.text('Serviços'));
}

Finder acaoServico(int id, String texto) => find.descendant(
  of: find.byKey(ValueKey('servico_$id')),
  matching: find.text(texto),
);
Finder campo(String nome) => find.byKey(ValueKey('${nome}_servico'));
Future<void> preencher(WidgetTester tester, String nome, String texto) async {
  await tester.ensureVisible(campo(nome));
  await tester.enterText(campo(nome), texto);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (pastaCapturas.isEmpty || sdk == null) return;
    for (final familia in ['Roboto', 'MaterialIcons']) {
      final loader = FontLoader(familia);
      for (final nome
          in familia == 'Roboto'
              ? ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']
              : ['materialicons-regular.otf']) {
        loader.addFont(
          File('$sdk/bin/cache/artifacts/material_fonts/$nome')
              .readAsBytes()
              .then(ByteData.sublistView),
        );
      }
      await loader.load();
    }
  });
  late CenarioAgenda c;
  setUp(() => c = CenarioAgenda());
  tearDown(() async {
    await c.repo.fechar();
    c.repo.dispose();
  });

  test('preço brasileiro converte diretamente em centavos inteiros e separa zero de vazio', () {
    for (final (texto, preco) in [
      ('0', 0),
      ('0,00', 0),
      ('45,9', 4590),
      ('1.234,56', 123456),
      (' 12,01 ', 1201),
    ]) {
      expect(lerPrecoCentavos(texto), preco);
      expect(validarPreco(texto), isNull);
    }
    expect(validarPreco('  '), isNull);
    expect(lerPrecoCentavos(''), isNull);
    for (final texto in [
      '-1',
      'NaN',
      '1,234',
      '10.50',
      '1.2,30',
      'R\$ 10,00',
      '90071992547409,92',
    ]) {
      expect(validarPreco(texto), isNotNull, reason: texto);
    }
    expect(formatarPreco(0), 'R\$ 0,00');
    expect(formatarPreco(123456), 'R\$ 1.234,56');
    expect(
      lerPrecoCentavos(precoParaCampo(maiorPrecoCentavos)),
      maiorPrecoCentavos,
    );
    expect(validarNomeServico('   '), isNotNull);
    expect(validarNomeServico('a' * 121), isNotNull);
    expect(validarDuracaoServico('4', 600), isNotNull);
    expect(validarDuracaoServico('481', 600), isNotNull);
    expect(validarDuracaoServico('90', 60), isNotNull);
    expect(validarDuracaoServico('30', 60), isNull);
  });

  testWidgets(
    'cadastra serviço e edita preço entre ausente, zero e valor positivo',
    (tester) async {
      await c.abrir(tester);
      await catalogo(tester);
      await tocar(tester, find.text('Cadastrar serviço'));
      await preencher(tester, 'nome', '  Hidratação   especial  ');
      await preencher(tester, 'duracao', '45');
      await tocar(tester, find.text('Salvar serviço'));
      expect(c.repo.servicos.last.nome, 'Hidratação especial');
      expect(c.repo.servicos.last.precoCentavos, isNull);
      await tocar(tester, acaoServico(4, 'Editar'));
      expect(tester.widget<TextFormField>(campo('preco')).controller!.text, '');
      await preencher(tester, 'preco', '0,00');
      await tocar(tester, find.text('Salvar serviço'));
      expect(c.repo.servicos.last.precoCentavos, 0);
      expect(find.text('R\$ 0,00'), findsOneWidget);
      await tocar(tester, acaoServico(4, 'Editar'));
      await preencher(tester, 'preco', '1.234,56');
      await tocar(tester, find.text('Salvar serviço'));
      expect(c.repo.servicos.last.precoCentavos, 123456);
      await tocar(tester, acaoServico(4, 'Editar'));
      await preencher(tester, 'preco', '');
      await tocar(tester, find.text('Salvar serviço'));
      expect(c.repo.servicos.last.precoCentavos, isNull);
      expect(c.gravacoes.map((r) => r.method), ['POST', 'PUT', 'PUT', 'PUT']);
      expect(find.text('Descartar alterações?'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'formulário valida dados, contador e protege alterações não salvas',
    (tester) async {
      await c.abrir(tester);
      await catalogo(tester);
      await tocar(tester, find.text('Cadastrar serviço'));
      await preencher(tester, 'duracao', '4');
      await preencher(tester, 'preco', '12,345');
      await tocar(tester, find.text('Salvar serviço'));
      expect(find.text('Informe o nome do serviço.'), findsOneWidget);
      expect(find.text('Informe de 5 a 480 minutos.'), findsOneWidget);
      expect(find.textContaining('até duas casas decimais'), findsOneWidget);
      expect(c.gravacoes, isEmpty);
      await preencher(tester, 'nome', 'A' * 96);
      expect(find.text('96/120'), findsOneWidget);
      await preencher(tester, 'nome', 'A' * 121);
      expect(
        tester.widget<TextFormField>(campo('nome')).controller!.text.length,
        120,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar alterações?'), findsOneWidget);
      await tocar(tester, find.text('Continuar editando'));
      expect(find.byType(ServicoFormScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Descartar'));
      expect(find.byType(ServicoFormScreen), findsNothing);
      expect(c.gravacoes, isEmpty);
      await tocar(tester, acaoServico(1, 'Editar'));
      await preencher(tester, 'preco', '50,00');
      await preencher(tester, 'preco', '');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Descartar alterações?'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'desativação exige confirmação e só permite serviço inativo na edição anterior',
    (tester) async {
      await c.abrir(tester);
      await catalogo(tester);
      await tocar(tester, acaoServico(1, 'Desativar'));
      await tocar(tester, find.text('Voltar'));
      expect(c.gravacoes, isEmpty);
      await tocar(tester, acaoServico(1, 'Desativar'));
      await tocar(tester, find.widgetWithText(TextButton, 'Desativar').last);
      expect(c.repo.servicos.first.ativo, isFalse);
      expect(c.repo.agendamentos.length, 4);
      await tocar(tester, find.byType(BackButton));
      await tocar(tester, find.text('Novo Agendamento'));
      final menu = tester.widget<DropdownButton<String>>(
        find.descendant(
          of: find.widgetWithText(DropdownButtonFormField<String>, 'Serviço'),
          matching: find.byType(DropdownButton<String>),
        ),
      );
      expect(menu.items!.map((i) => i.value), ['2', '3']);
      await tocar(tester, find.byType(BackButton));
      await c.detalhes(tester, 1);
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      expect(find.text('Banho (inativo)'), findsOneWidget);
      await tocar(tester, find.text('Salvar Alterações'));
      expect(
        c.repo.agendamentos.firstWhere((a) => a.id == 1).duracaoMinutos,
        60,
      );
      expect(c.gravacoes.last.method, 'PUT');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'troca usa catálogo e edição mantém preço, nome e duração históricos',
    (tester) async {
      c.agendamentos.firstWhere((a) => a['id'] == 1)['preco_centavos'] = 2500;
      c.servicos[1]['preco_centavos'] = 0;
      await c.abrir(tester);
      await c.repo.salvarServico(
        id: 1,
        nome: 'Banho especial',
        duracaoMinutos: 90,
        precoCentavos: 7000,
      );
      await tester.pumpAndSettle();
      await c.detalhes(tester, 1);
      expect(find.text('R\$ 25,00'), findsOneWidget);
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      expect(find.text('Preço previsto: R\$ 25,00'), findsOneWidget);
      expect(find.text('Banho'), findsOneWidget);
      await tocar(tester, find.text('Salvar Alterações'));
      expect(
        c.repo.agendamentos.firstWhere((a) => a.id == 1).precoCentavos,
        2500,
      );
      expect(
        c.repo.agendamentos.firstWhere((a) => a.id == 1).duracaoMinutos,
        60,
      );
      await c.detalhes(tester, 1);
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      await tocar(
        tester,
        find.widgetWithText(DropdownButtonFormField<String>, 'Serviço'),
      );
      await tocar(tester, find.text('Tosa').last);
      expect(find.text('Preço previsto: R\$ 0,00'), findsOneWidget);
      await tocar(tester, find.text('Salvar Alterações'));
      expect(c.repo.agendamentos.firstWhere((a) => a.id == 1).precoCentavos, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('catálogo vazio ou totalmente inativo explica bloqueio', (
    tester,
  ) async {
    for (final s in c.servicos) {
      s['ativo'] = false;
    }
    await c.abrir(tester);
    await tocar(tester, find.text('Novo Agendamento'));
    expect(find.textContaining('Nenhum serviço ativo.'), findsOneWidget);
    await tocar(tester, find.text('Confirmar Agendamento'));
    expect(
      find.text('Cadastre ou ative um serviço antes de agendar.'),
      findsOneWidget,
    );
    expect(c.gravacoes, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'catálogo offline permite consulta e explica gravação bloqueada',
    (tester) async {
      c.servicos[0]['preco_centavos'] = 12345;
      await c.abrir(tester);
      c.conectado = false;
      await c.repo.atualizar();
      await tester.pumpAndSettle();
      await catalogo(tester);
      expect(find.text('R\$ 123,45'), findsOneWidget);
      await tocar(tester, find.text('Cadastrar serviço'));
      expect(
        find.textContaining('Sem conexão. Os dados salvos'),
        findsOneWidget,
      );
      expect(find.byType(ServicoFormScreen), findsNothing);
      expect(c.gravacoes, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'cache restaura catálogo e preços históricos sem consultar rede',
    () async {
      c.servicos[0]['preco_centavos'] = 7000;
      c.servicos[0]['ativo'] = false;
      c.agendamentos.firstWhere((a) => a['id'] == 1)['preco_centavos'] = 0;
      await c.repo.iniciar();
      final reaberto = AppRepository(
        local: c.repo.local,
        fotos: fotosTeste(),
        galeria: GaleriaTeste(),
        api: ApiClient(
          baseUrl: c.repo.api.baseUrl,
          client: MockClient(
            (_) async => throw http.ClientException('Offline'),
          ),
        ),
      );
      try {
        await reaberto.iniciar();
        expect(reaberto.offline, isTrue);
        expect(reaberto.podeGravar, isFalse);
        expect(reaberto.servicos.first.ativo, isFalse);
        expect(reaberto.servicos.first.precoCentavos, 7000);
        expect(
          reaberto.agendamentos.firstWhere((a) => a.id == 1).precoCentavos,
          0,
        );
        expect(
          reaberto.agendamentos.firstWhere((a) => a.id == 2).precoCentavos,
          isNull,
        );
      } finally {
        await reaberto.fechar();
        reaberto.dispose();
      }
      expect(c.gravacoes, isEmpty);
    },
  );

  for (final (largura, escala) in [(430.0, 1.0), (320.0, 2.0)]) {
    testWidgets('formulários cabem em largura $largura e fonte $escala', (
      tester,
    ) async {
      await c.abrir(tester, largura: largura, altura: 640, escala: escala);
      await catalogo(tester);
      await tocar(tester, acaoServico(1, 'Editar'));
      await preencher(tester, 'nome', 'Banho especial');
      await preencher(tester, 'duracao', '45');
      await preencher(tester, 'preco', '45,90');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await c.fotografar(tester, 'servico-$largura-$escala');
      await tocar(tester, find.text('Salvar serviço'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tocar(tester, find.byType(BackButton));
      await tocar(tester, find.text('Novo Agendamento'));
      expect(find.text('Preço previsto: R\$ 45,90'), findsOneWidget);
      await tocar(tester, find.byType(DropdownButtonFormField<int>));
      await tocar(tester, find.text('Rex (Ana Maria)').last);
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<DateTime>),
      );
      await tester.pumpAndSettle();
      if (escala == 2) {
        expect(find.text('10:01 –\n10:46'), findsOneWidget);
        expect(
          tester.getSize(find.byType(DropdownButtonFormField<DateTime>)).height,
          greaterThan(100),
        );
      }
      await c.fotografar(tester, 'agendamento-preco-$largura-$escala');
      await tocar(tester, find.text('Confirmar Agendamento'));
      expect(find.byType(NovoAgendamentoScreen), findsNothing);
      expect(c.repo.agendamentos.last.precoCentavos, 4590);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
