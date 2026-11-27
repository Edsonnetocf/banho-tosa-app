import 'package:flutter/material.dart';

import '../models/status_agendamento.dart';

class StatusAgendamentoBadge extends StatelessWidget {
  final StatusAgendamento status;
  const StatusAgendamentoBadge({super.key, required this.status});
  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final (fundo, texto) = switch (status) {
      StatusAgendamento.agendado => (
        cores.primaryContainer,
        cores.onPrimaryContainer,
      ),
      StatusAgendamento.emAtendimento => (
        cores.tertiaryContainer,
        cores.onTertiaryContainer,
      ),
      StatusAgendamento.concluido => (
        cores.secondaryContainer,
        cores.onSecondaryContainer,
      ),
      StatusAgendamento.cancelado => (
        cores.surfaceContainerHighest,
        cores.onSurfaceVariant,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(status.rotulo, style: TextStyle(fontSize: 12, color: texto)),
    );
  }
}
