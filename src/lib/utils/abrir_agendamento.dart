import 'package:flutter/material.dart';

import '../data/app_scope.dart';
import '../models/agendamento.dart';
import '../screens/novo_agendamento_screen.dart';
import '../widgets/detalhes_agendamento.dart';

Future<DateTime?> abrirDetalhesAgendamento(
  BuildContext context,
  Agendamento agendamento,
) async {
  final acao = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DetalhesAgendamento(agendamentoId: agendamento.id!),
  );
  if (!context.mounted || acao == null) return null;
  final repo = AppScope.read(context);
  final atual = repo.agendamentos
      .where((a) => a.id == agendamento.id)
      .firstOrNull;
  if (atual == null || !repo.podeGravar) return null;
  if (acao == 'editar') {
    DateTime? salva;
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => NovoAgendamentoScreen(
          agendamento: atual,
          onSalvo: (data) => salva = data,
        ),
      ),
    );
    return salvou == true ? salva : null;
  }
  if (acao == 'excluir') await _excluir(context, atual);
  return null;
}

Future<void> _excluir(BuildContext context, Agendamento agendamento) async {
  final repo = AppScope.read(context);
  final confirmou = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Excluir agendamento'),
      content: Text(
        'Deseja excluir o agendamento de ${agendamento.petNome}?'
        '${agendamento.horariosReais.isNotEmpty || agendamento.observacoes.isNotEmpty ? '\nOs horários reais e as observações desta visita também serão apagados.' : ''}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Excluir'),
        ),
      ],
    ),
  );
  if (confirmou != true) return;
  try {
    await repo.excluirAgendamento(agendamento.id!);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Agendamento excluído com sucesso!')),
    );
  } catch (erro) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(erro.toString())));
  }
}
