import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:petshop_app/models/status_agendamento.dart';
import 'package:petshop_app/screens/cliente_form_screen.dart';
import 'package:petshop_app/screens/configuracao_agenda_screen.dart';
import 'package:petshop_app/screens/novo_agendamento_screen.dart';
import 'package:petshop_app/screens/pet_detalhes_screen.dart';
import 'package:petshop_app/widgets/cliente_card.dart';

import 'agenda_screen_test.dart' show CenarioAgenda, pastaCapturas;
import 'support/fotos_fakes.dart';

Future<void> tocar(WidgetTester tester, Finder alvo) async {
  await tester.ensureVisible(alvo);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pumpAndSettle();
}

Future<void> clientes(WidgetTester tester) =>
    tocar(tester, find.byType(NavigationDestination).last);
Future<void> historico(WidgetTester tester) async {
  await clientes(tester);
  await tocar(tester, find.byType(ClienteCard).first);
  await tocar(tester, find.widgetWithText(ListTile, 'Rex'));
}

Future<void> configuracao(WidgetTester tester) async {
  await tocar(tester, find.byTooltip('Mais opções'));
  await tocar(tester, find.text('Configurar agenda'));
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

  testWidgets(
    'busca encontra tutor por nome e telefone sem considerar nome do pet',
    (tester) async {
      c.clientes.first['nome'] = 'João Silva';
      await c.abrir(tester);
      await clientes(tester);
      final campo = find.widgetWithText(
        TextField,
        'Buscar por nome ou telefone',
      );
      for (final busca in ['joao', '62999991234', '99999-1234', '(62) 99999']) {
        await tester.enterText(campo, busca);
        await tester.pumpAndSettle();
        expect(find.byType(ClienteCard), findsOneWidget);
      }
      for (final busca in ['Rex', '11111111111']) {
        await tester.enterText(campo, busca);
        await tester.pumpAndSettle();
        expect(find.text('Nenhum cliente encontrado.'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'novo pet reaproveita tutor e salva foto somente no novo identificador',
    (tester) async {
      await c.abrir(tester);
      c.adicionarPetConcorrente = true;
      await c.repo.fotos.definirFoto(1, '/galeria/antiga.png');
      final antiga = c.repo.fotos.caminhoPara(1);
      (c.repo.galeria as GaleriaTeste).resultados.add('/galeria/nova.png');
      await clientes(tester);
      await tocar(tester, find.byTooltip('Opções do cliente'));
      await tocar(tester, find.text('Adicionar pet'));
      expect(find.byType(ClienteFormScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('nome_cliente')), findsNothing);
      expect(find.text('Tutor(a): Ana Maria'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('nome_pet')))
            .controller!
            .text,
        isEmpty,
      );
      await tester.enterText(find.byKey(const ValueKey('nome_pet')), 'Nina');
      await tocar(tester, find.text('Adicionar foto'));
      await tocar(tester, find.text('Salvar'));
      expect(c.repo.clientes.length, 1);
      expect(c.repo.clientes.single.pets.length, 4);
      expect(c.repo.clientes.single.nome, 'Ana Maria');
      expect(c.gravacoes.single.url.path, '/api/clientes/1/pets');
      expect(c.repo.fotos.caminhoPara(1), antiga);
      expect(c.repo.fotos.caminhoPara(42), isNotNull);
      expect(c.repo.fotos.caminhoPara(43), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'possível duplicidade do novo pet pode ser revisada antes de confirmar',
    (tester) async {
      c.avisarDuplicidadePet = true;
      await c.abrir(tester);
      await clientes(tester);
      await tocar(tester, find.byTooltip('Opções do cliente'));
      await tocar(tester, find.text('Adicionar pet'));
      await tester.enterText(find.byKey(const ValueKey('nome_pet')), 'Rex');
      await tocar(tester, find.text('Salvar'));
      expect(find.text('Possível cadastro duplicado'), findsOneWidget);
      expect(c.repo.clientes.single.pets.length, 2);
      await tocar(tester, find.text('Voltar'));
      expect(find.byType(ClienteFormScreen), findsOneWidget);
      await tocar(tester, find.text('Salvar'));
      await tocar(tester, find.text('Salvar mesmo assim'));
      expect(c.repo.clientes.single.pets.length, 3);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'status atualiza agenda e histórico; cancelar requer confirmação e preserva registro',
    (tester) async {
      await c.abrir(tester);
      await c.detalhes(tester, 1);
      await tocar(tester, find.byTooltip('Ações do atendimento'));
      await tocar(tester, find.text('Corrigir status do histórico'));
      await tocar(tester, find.text('Em atendimento').last);
      await tocar(tester, find.text('Confirmar correção'));
      expect(
        c.repo.agendamentos.firstWhere((a) => a.id == 1).status,
        StatusAgendamento.emAtendimento,
      );
      await tocar(tester, find.byTooltip('Ações do atendimento'));
      await tocar(tester, find.text('Cancelar agendamento').last);
      await tocar(tester, find.text('Voltar'));
      expect(
        c.repo.agendamentos.firstWhere((a) => a.id == 1).status,
        StatusAgendamento.emAtendimento,
      );
      await tocar(tester, find.byTooltip('Ações do atendimento'));
      await tocar(tester, find.text('Cancelar agendamento').last);
      await tocar(
        tester,
        find.widgetWithText(TextButton, 'Cancelar agendamento'),
      );
      expect(
        c.repo.agendamentos.firstWhere((a) => a.id == 1).status,
        StatusAgendamento.cancelado,
      );
      expect(c.repo.agendamentos.length, 4);
      await tocar(tester, find.byTooltip('Fechar detalhes'));
      await historico(tester);
      expect(find.byType(PetDetalhesScreen), findsOneWidget);
      expect(
        find.byKey(const ValueKey('historico_agendamento_1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('historico_agendamento_3')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('historico_agendamento_4')),
        findsNothing,
      );
      await tocar(
        tester,
        find.byKey(const ValueKey('historico_agendamento_1')),
      );
      await tocar(tester, find.widgetWithText(OutlinedButton, 'Editar'));
      expect(find.byType(NovoAgendamentoScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('falha ao alterar status mantém o estado anterior', (
    tester,
  ) async {
    c.falharStatus = true;
    await c.abrir(tester);
    await c.detalhes(tester, 1);
    await tocar(tester, find.byTooltip('Ações do atendimento'));
    await tocar(tester, find.text('Corrigir status do histórico'));
    await tocar(tester, find.text('Concluído').last);
    await tocar(tester, find.text('Confirmar correção'));
    expect(
      c.repo.agendamentos.firstWhere((a) => a.id == 1).status,
      StatusAgendamento.agendado,
    );
    expect(find.text('Horário ocupado.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'catálogo salvo modifica sugestões e mantém duração do atendimento existente',
    (tester) async {
      await c.abrir(tester);
      await tocar(tester, find.byTooltip('Mais opções'));
      await tocar(tester, find.text('Serviços'));
      await tocar(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('servico_1')),
          matching: find.text('Editar'),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('duracao_servico')),
        '90',
      );
      await tocar(tester, find.text('Salvar serviço'));
      expect(c.repo.servicos.first.duracaoMinutos, 90);
      await tocar(tester, find.byType(BackButton));
      expect(
        c.repo.agendamentos.firstWhere((a) => a.id == 1).duracaoMinutos,
        60,
      );
      await tocar(tester, find.text('Novo Agendamento'));
      final campo = tester.widget<DropdownButton<DateTime>>(
        find.descendant(
          of: find.byType(DropdownButtonFormField<DateTime>),
          matching: find.byType(DropdownButton<DateTime>),
        ),
      );
      expect(campo.items!.last.value, DateTime.utc(2030, 5, 20, 14, 30));
      expect(campo.items!.any((i) => i.value!.hour == 16), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('consulta offline preserva histórico e bloqueia mudanças', (
    tester,
  ) async {
    await c.abrir(tester);
    c.conectado = false;
    await c.repo.atualizar();
    await tester.pumpAndSettle();
    await historico(tester);
    expect(
      find.byKey(const ValueKey('historico_agendamento_1')),
      findsOneWidget,
    );
    expect(find.text('Adicionar outro pet'), findsNothing);
    await tocar(tester, find.byKey(const ValueKey('historico_agendamento_1')));
    expect(
      tester
          .widget<PopupMenuButton<String>>(find.byType(PopupMenuButton<String>))
          .enabled,
      isFalse,
    );
    expect(c.gravacoes, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
  for (final (largura, escala) in [(430.0, 1.0), (320.0, 1.6)]) {
    testWidgets('novos fluxos cabem em largura $largura e texto $escala', (
      tester,
    ) async {
      final sombras = debugDisableShadows;
      if (pastaCapturas.isNotEmpty) debugDisableShadows = false;
      try {
        await c.abrir(
          tester,
          largura: largura,
          altura: largura == 430 ? 932 : 720,
          escala: escala,
        );
        await c.fotografar(tester, 'agenda-status-${largura.toInt()}');
        await configuracao(tester);
        expect(find.byType(ConfiguracaoAgendaScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await c.fotografar(tester, 'configuracao-${largura.toInt()}');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tocar(tester, find.text('Novo Agendamento'));
        expect(tester.takeException(), isNull);
        await c.fotografar(tester, 'horarios-${largura.toInt()}');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await historico(tester);
        expect(tester.takeException(), isNull);
        await c.fotografar(tester, 'historico-${largura.toInt()}');
        await tocar(tester, find.text('Adicionar outro pet'));
        expect(tester.takeException(), isNull);
        await c.fotografar(tester, 'adicionar-pet-${largura.toInt()}');
        await tester.enterText(find.byKey(const ValueKey('nome_pet')), 'Nina');
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Descartar alterações?'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await c.fotografar(tester, 'descartar-${largura.toInt()}');
        await tocar(tester, find.text('Continuar editando'));
        expect(find.byType(ClienteFormScreen), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      } finally {
        debugDisableShadows = sombras;
      }
    });
  }
}
