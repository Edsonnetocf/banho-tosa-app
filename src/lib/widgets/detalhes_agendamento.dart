import 'acompanhamento_atendimento.dart';
import 'status_agendamento_badge.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_scope.dart';
import 'foto_pet.dart';
import 'informacao_pet.dart';
import 'acao_com_aviso.dart';
import '../utils/preco.dart';

class DetalhesAgendamento extends StatelessWidget {
  final int agendamentoId;
  const DetalhesAgendamento({super.key, required this.agendamentoId});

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
                  child: StatusAgendamentoBadge(status: a.status),
                ),
                const SizedBox(height: 8),
                AcompanhamentoAtendimento(agendamento: a),
                const Divider(height: 32),
                detalhe(
                  'Data',
                  DateFormat(
                    "EEEE, d 'de' MMMM 'de' y",
                    'pt_BR',
                  ).format(a.dataHora),
                ),
                detalhe(
                  'Horário agendado',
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
                if (a.observacoes.isNotEmpty)
                  InformacaoPet(
                    titulo: 'Observações do atendimento',
                    texto: a.observacoes,
                  ),
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AcaoComAviso(
                    motivo:
                        motivoGravacaoIndisponivel(repo) ??
                        (pet == null
                            ? 'Este pet não está mais disponível no cadastro. Atualize os dados para conferir.'
                            : null),
                    onAtualizar: repo.offline && !repo.ocupado
                        ? repo.atualizar
                        : null,
                    child: TextButton.icon(
                      key: const ValueKey('agendar_novamente'),
                      onPressed: repo.podeGravar && pet != null
                          ? () => Navigator.pop(context, 'agendar_novamente')
                          : null,
                      icon: const Icon(Icons.event_repeat),
                      label: const Text('Agendar novamente'),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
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
                      OutlinedButton.icon(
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
