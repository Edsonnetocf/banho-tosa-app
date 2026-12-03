import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_scope.dart';
import '../models/agendamento.dart';
import '../models/status_agendamento.dart';
import 'acao_com_aviso.dart';
import 'informacao_pet.dart';

class AcompanhamentoAtendimento extends StatelessWidget {
  final Agendamento agendamento;
  const AcompanhamentoAtendimento({super.key, required this.agendamento});

  Future<bool> _confirmar(
    BuildContext context,
    String titulo,
    String texto,
    String acao,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(titulo),
          content: SingleChildScrollView(child: Text(texto)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Voltar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(acao),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _executar(
    BuildContext context,
    Future<void> Function() acao,
  ) async {
    if (!AppScope.read(context).podeGravar) return;
    try {
      await acao();
    } catch (erro) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(erro.toString())),
      );
    }
  }

  Future<void> _menu(BuildContext context, String acao) async {
    final a = agendamento;
    final repo = AppScope.read(context);
    if (acao == 'desfazer') {
      final etapa = a.ultimaEtapa!;
      final registro = a.horariosReais[etapa]!;
      final confirmou = await _confirmar(
        context,
        'Desfazer último registro?',
        'A marcação de ${etapa.rotulo.toLowerCase()} será apagada e o status voltará à etapa anterior. Os demais horários serão preservados.',
        'Desfazer registro',
      );
      if (!confirmou || !context.mounted) return;
      await _executar(
        context,
        () => repo.desfazerEtapaAtendimento(a.id!, etapa, registro),
      );
    } else if (acao == 'cancelar' || acao == 'reativar') {
      final cancelar = acao == 'cancelar';
      if (cancelar && a.horariosReais.keys.any((e) => e.codigo != 'chegada')) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Para cancelar, desfaça primeiro os registros posteriores à chegada pelo menu de ações.',
            ),
          ),
        );
        return;
      }
      final confirmou = await _confirmar(
        context,
        cancelar ? 'Cancelar agendamento?' : 'Reativar agendamento?',
        cancelar
            ? 'O registro e a chegada, se registrada, serão mantidos. O horário ficará disponível.'
            : 'O status voltará a Agendado e a chegada será preservada. O horário precisa continuar disponível.',
        cancelar ? 'Cancelar agendamento' : 'Reativar',
      );
      if (!confirmou || !context.mounted) return;
      await _executar(
        context,
        () => repo.alterarStatusAgendamento(
          a.id!,
          cancelar ? StatusAgendamento.cancelado : StatusAgendamento.agendado,
        ),
      );
    } else if (acao == 'corrigir') {
      final status = await showDialog<StatusAgendamento>(
        context: context,
        builder: (dialog) => SimpleDialog(
          title: const Text('Corrigir status do histórico'),
          children: [
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Este registro antigo não tem horários reais. A correção não criará marcações retroativas.',
              ),
            ),
            for (final status in StatusAgendamento.values)
              if (status != a.status && status != StatusAgendamento.cancelado)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialog, status),
                  child: Text(status.rotulo),
                ),
          ],
        ),
      );
      if (status == null || !context.mounted) return;
      final confirmou = await _confirmar(
        context,
        'Confirmar correção de status?',
        'Alterar para ${status.rotulo}? Nenhum horário real será criado.',
        'Confirmar correção',
      );
      if (!confirmou || !context.mounted) return;
      await _executar(
        context,
        () => repo.alterarStatusAgendamento(
          a.id!,
          status,
          confirmarCorrecao: true,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = agendamento;
    final repo = AppScope.of(context);
    final proxima = a.proximaEtapa;
    final cancelado = a.status == StatusAgendamento.cancelado;
    final historico = !a.acompanhamento && a.horariosReais.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Atendimento',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            AcaoComAviso(
              motivo: motivoGravacaoIndisponivel(repo),
              onAtualizar: repo.offline && !repo.ocupado
                  ? repo.atualizar
                  : null,
              child: PopupMenuButton<String>(
                tooltip: 'Ações do atendimento',
                enabled: repo.podeGravar,
                onSelected: (acao) => _menu(context, acao),
                itemBuilder: (_) => [
                  if (a.ultimaEtapa != null && !cancelado)
                    const PopupMenuItem(
                      value: 'desfazer',
                      child: Text('Desfazer último registro'),
                    ),
                  if (!cancelado)
                    const PopupMenuItem(
                      value: 'cancelar',
                      child: Text('Cancelar agendamento'),
                    ),
                  if (cancelado)
                    const PopupMenuItem(
                      value: 'reativar',
                      child: Text('Reativar agendamento'),
                    ),
                  if (historico && !cancelado)
                    const PopupMenuItem(
                      value: 'corrigir',
                      child: Text('Corrigir status do histórico'),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (proxima != null) ...[
          if (a.aguardandoRetirada)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Aguardando retirada'),
            ),
          AcaoComAviso(
            motivo: motivoGravacaoIndisponivel(repo),
            onAtualizar: repo.offline && !repo.ocupado ? repo.atualizar : null,
            child: FilledButton(
              onPressed: !repo.podeGravar
                  ? null
                  : () => _executar(
                      context,
                      () => repo.registrarEtapaAtendimento(a.id!, proxima),
                    ),
              child: Text(proxima.acao, textAlign: TextAlign.center),
            ),
          ),
          if (a.horariosReais.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Registre a chegada antes de iniciar o atendimento.'),
            ),
        ] else if (historico && !cancelado)
          const Text(
            'Registro antigo sem horários reais. A correção de status está no menu de ações.',
          ),
        if (a.horariosReais.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Horários reais · São Paulo',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          for (final entrada in a.horariosReais.entries)
            InformacaoPet(
              titulo: entrada.key.rotulo,
              texto: DateFormat(
                'dd/MM/yyyy HH:mm',
                'pt_BR',
              ).format(entrada.value.horarioComercial),
            ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}
