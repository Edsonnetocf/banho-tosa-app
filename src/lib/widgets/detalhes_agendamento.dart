import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_scope.dart';
import 'foto_pet.dart';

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
                const SizedBox(height: 20),
                detalhe(
                  'Data',
                  DateFormat(
                    "EEEE, d 'de' MMMM 'de' y",
                    'pt_BR',
                  ).format(a.dataHora),
                ),
                detalhe('Horário', DateFormat.Hm('pt_BR').format(a.dataHora)),
                detalhe('Serviço', a.servico),
                if (pet != null) ...[
                  detalhe('Espécie', pet.especie),
                  detalhe(
                    'Raça',
                    pet.raca.trim().isEmpty ? 'Não informada' : pet.raca,
                  ),
                  detalhe('Porte', pet.porte),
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
