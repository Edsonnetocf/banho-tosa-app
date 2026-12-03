import '../widgets/acao_com_aviso.dart';

import 'package:intl/intl.dart';

import '../utils/abrir_agendamento.dart';
import '../utils/horarios_agenda.dart';
import '../widgets/status_agendamento_badge.dart';

import 'package:flutter/material.dart';

import '../data/app_scope.dart';
import '../models/cliente.dart';
import '../models/pet.dart';
import '../widgets/foto_pet.dart';
import '../widgets/informacao_pet.dart';
import 'cliente_form_screen.dart';

class PetDetalhesScreen extends StatelessWidget {
  final Pet pet;
  final Cliente cliente;
  final ValueChanged<DateTime>? onAgendadoNovamente;

  const PetDetalhesScreen({
    super.key,
    required this.pet,
    required this.cliente,
    this.onAgendadoNovamente,
  });

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context);
    final tutor =
        repo.clientes.where((c) => c.id == cliente.id).firstOrNull ?? cliente;
    final atual = tutor.pets.where((p) => p.id == pet.id).firstOrNull ?? pet;
    final historico =
        repo.agendamentos
            .where(
              (a) =>
                  a.petId == atual.id &&
                  (a.status.finalizado ||
                      !horarioComponente(a.dataHora)
                          .isAfter(horarioComponente(repo.agoraAgendamento))),
            )
            .toList()
          ..sort((a, b) {
            final ordem = b.dataHora.compareTo(a.dataHora);
            return ordem != 0 ? ordem : (b.id ?? 0).compareTo(a.id ?? 0);
          });
    return Scaffold(
      appBar: AppBar(
        title: Text(atual.nome),
        actions: [
          AcaoComAviso(
            motivo: motivoGravacaoIndisponivel(repo),
            onAtualizar: repo.offline && !repo.ocupado ? repo.atualizar : null,
            child: IconButton(
              tooltip: 'Editar pet',
              onPressed: repo.podeGravar
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<bool>(
                        builder: (_) =>
                            ClienteFormScreen(cliente: tutor, pet: atual),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.edit_outlined),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final foto = FotoPet(
                caminho: repo.fotos.caminhoPara(atual.id ?? -1),
                tamanho: 96,
              );
              final dados = MergeSemantics(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B6374).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tutor(a): ${tutor.nome}'),
                      Text('Espécie: ${atual.especie}'),
                      Text('Raça: ${atual.raca}'),
                      Text('Porte: ${atual.porte}'),
                    ],
                  ),
                ),
              );
              if (constraints.maxWidth < 360 ||
                  MediaQuery.textScalerOf(context).scale(16) > 22) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: foto),
                    const SizedBox(height: 16),
                    dados,
                  ],
                );
              }
              return Row(
                children: [
                  foto,
                  const SizedBox(width: 16),
                  Expanded(child: dados),
                ],
              );
            },
          ),
          if (atual.cuidados.isNotEmpty || atual.preferencias.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(
              'Informações do atendimento',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (atual.cuidados.isNotEmpty)
              InformacaoPet(
                titulo: 'Cuidados e restrições',
                texto: atual.cuidados,
              ),
            if (atual.preferencias.isNotEmpty)
              InformacaoPet(
                titulo: 'Preferências e observações',
                texto: atual.preferencias,
              ),
          ],
          if (repo.podeGravar) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<bool>(
                  builder: (_) =>
                      ClienteFormScreen(cliente: tutor, adicionarPet: true),
                ),
              ),
              icon: const Icon(Icons.pets),
              label: const Text('Adicionar outro pet'),
            ),
          ],
          const SizedBox(height: 24),
          Text(
            'Histórico de Atendimentos',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (historico.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text('Nenhum atendimento registrado ainda.'),
              ),
            )
          else ...[
            const SizedBox(height: 12),
            for (final a in historico)
              Card(
                child: ListTile(
                  key: ValueKey('historico_agendamento_${a.id}'),
                  title: Text(a.servico),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat(
                            'dd/MM/yyyy • HH:mm',
                            'pt_BR',
                          ).format(a.dataHora),
                        ),
                        const SizedBox(height: 6),
                        StatusAgendamentoBadge(status: a.status),
                      ],
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => abrirDetalhesAgendamento(
                    context,
                    a,
                    onAgendadoNovamente: onAgendadoNovamente,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
