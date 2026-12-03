import 'status_agendamento_badge.dart';

import 'package:flutter/material.dart';

import '../models/agendamento.dart';
import 'foto_pet.dart';

class AgendamentoTile extends StatelessWidget {
  final Agendamento agendamento;
  final String? caminhoFoto;
  final String? profissionalNome;
  final VoidCallback onTap;

  const AgendamentoTile({
    super.key,
    required this.agendamento,
    this.caminhoFoto,
    this.profissionalNome,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final a = agendamento;
    final responsavel = a.profissionalId == null
        ? 'Sem profissional definido'
        : 'Profissional: ${profissionalNome ?? a.profissionalNome ?? 'indisponível'}';
    final hora =
        '${a.dataHora.hour.toString().padLeft(2, '0')}:${a.dataHora.minute.toString().padLeft(2, '0')}';
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: MediaQuery.textScalerOf(context).scale(16) > 22
              ? Row(
                  children: [
                    FotoPet(caminho: caminhoFoto, tamanho: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text(
                                a.petNome,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                hora,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          Text(a.servico),
                          Text(
                            responsavel,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            a.clienteNome,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          StatusAgendamentoBadge(status: a.status),
                          if (a.aguardandoRetirada)
                            Text(
                              'Aguardando retirada',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right,
                      semanticLabel: 'Ver detalhes',
                    ),
                  ],
                )
              : Row(
                  children: [
                    Text(
                      hora,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 10),
                    FotoPet(caminho: caminhoFoto, tamanho: 38),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.petNome,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '${a.servico} · ${a.clienteNome}',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                          Text(
                            responsavel,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 6),
                          StatusAgendamentoBadge(status: a.status),
                          if (a.aguardandoRetirada)
                            Text(
                              'Aguardando retirada',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right,
                      semanticLabel: 'Ver detalhes',
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
