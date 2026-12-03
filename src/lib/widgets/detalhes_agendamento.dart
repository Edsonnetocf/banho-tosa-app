import '../models/status_agendamento.dart';
import 'status_agendamento_badge.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_scope.dart';
import 'foto_pet.dart';
import 'informacao_pet.dart';
import '../utils/preco.dart';

class DetalhesAgendamento extends StatelessWidget {
  final int agendamentoId;
  const DetalhesAgendamento({super.key, required this.agendamentoId});

  Future<void> _alterarStatus(
    BuildContext context,
    StatusAgendamento status,
  ) async {
    if (status == StatusAgendamento.cancelado) {
      final confirmou = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Cancelar agendamento?'),
          content: const Text(
            'O registro será mantido no histórico e o horário ficará disponível.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Voltar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Cancelar agendamento'),
            ),
          ],
        ),
      );
      if (confirmou != true || !context.mounted) return;
    }
    final repo = AppScope.read(context);
    if (!repo.podeGravar) return;
    try {
      await repo.alterarStatusAgendamento(agendamentoId, status);
    } catch (erro) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(erro.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context);
    final a = repo.agendamentos.where((a) => a.id == agendamentoId).firstOrNull;
    final cliente = a == null
        ? null
        : repo.clientes
              .where((c) => c.pets.any((p) => p.id == a.petId))
              .firstOrNull;
    final pet = cliente?.pets.where((p) => p.id == a?.petId).firstOrNull;
    Widget detalhe(String rotulo, String valor) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              rotulo,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(flex: 3, child: Text(valor)),
        ],
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Agendamento',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar detalhes',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (a == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Este agendamento não está mais disponível.'),
                )
              else ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    FotoPet(
                      caminho: repo.fotos.caminhoPara(a.petId ?? -1),
                      tamanho: 64,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pet?.nome ?? a.petNome,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(cliente?.nome ?? a.clienteNome),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: repo.podeGravar
                      ? PopupMenuButton<StatusAgendamento>(
                          tooltip: 'Alterar status',
                          onSelected: (status) =>
                              _alterarStatus(context, status),
                          itemBuilder: (_) => [
                            for (final status in StatusAgendamento.values)
                              PopupMenuItem(
                                value: status,
                                enabled: status != a.status,
                                child: Text(status.rotulo),
                              ),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                StatusAgendamentoBadge(status: a.status),
                                const Icon(Icons.arrow_drop_down),
                              ],
                            ),
                          ),
                        )
                      : StatusAgendamentoBadge(status: a.status),
                ),
                const SizedBox(height: 8),
                detalhe(
                  'Data',
                  DateFormat(
                    "EEEE, d 'de' MMMM 'de' y",
                    'pt_BR',
                  ).format(a.dataHora),
                ),
                detalhe(
                  'Horário',
                  '${DateFormat.Hm('pt_BR').format(a.dataHora)} – ${DateFormat.Hm('pt_BR').format(a.termino)}',
                ),
                detalhe('Duração', '${a.duracaoMinutos} min'),
                detalhe('Serviço', a.servico),
                detalhe('Profissional', repo.nomeProfissional(a)),
                if (a.precoCentavos != null)
                  detalhe('Preço previsto', formatarPreco(a.precoCentavos!)),
                if (pet != null) ...[
                  detalhe('Espécie', pet.especie),
                  detalhe(
                    'Raça',
                    pet.raca.trim().isEmpty ? 'Não informada' : pet.raca,
                  ),
                  detalhe('Porte', pet.porte),
                  if (pet.cuidados.isNotEmpty)
                    InformacaoPet(
                      titulo: 'Cuidados e restrições',
                      texto: pet.cuidados,
                    ),
                ],
                const SizedBox(height: 20),
                if (repo.podeGravar)
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () => Navigator.pop(context, 'excluir'),
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Excluir'),
                      ),
                      FilledButton.icon(
                        onPressed: () => Navigator.pop(context, 'editar'),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar'),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
