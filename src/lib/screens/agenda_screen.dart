import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_scope.dart';
import '../models/agendamento.dart';
import '../utils/dias_agenda.dart';
import '../widgets/agendamento_tile.dart';
import '../widgets/calendario_agenda.dart';
import '../widgets/detalhes_agendamento.dart';
import 'novo_agendamento_screen.dart';

class AgendaScreen extends StatefulWidget {
  final List<Widget> acoes;
  const AgendaScreen({super.key, this.acoes = const []});
  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> {
  DateTime? _selecionado;
  DateTime? _focado;
  bool _interagiu = false;
  bool _mesAberto = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hoje = diaAgenda(AppScope.read(context).agoraAgendamento);
    // Ajusta a referência inicial quando a primeira resposta sincroniza o relógio.
    if (_selecionado == null || (!_interagiu && _selecionado != hoje)) {
      _selecionado = hoje;
      _focado = hoje;
    }
  }

  void _selecionar(
    DateTime dia, {
    bool interagiu = true,
    bool recolher = false,
  }) {
    setState(() {
      _selecionado = diaAgenda(dia);
      _focado = diaAgenda(dia);
      _interagiu = interagiu;
      if (recolher) _mesAberto = false;
    });
  }

  void _alternarCalendario() {
    setState(() {
      _mesAberto = !_mesAberto;
      _focado = _selecionado;
    });
  }

  void _mudarPeriodo(DateTime data) {
    if (!_mesAberto) {
      if (diaAgenda(data) != _focado) _selecionar(data);
      return;
    }
    if (_focado!.year == data.year && _focado!.month == data.month) return;
    final ultimo = DateTime.utc(data.year, data.month + 1, 0).day;
    _selecionar(
      DateTime.utc(data.year, data.month, math.min(_selecionado!.day, ultimo)),
    );
  }

  Future<void> _formulario([Agendamento? agendamento]) async {
    final repo = AppScope.read(context);
    if (agendamento == null) {
      final agora = repo.agoraAgendamento;
      final proximo = DateTime(
        agora.year,
        agora.month,
        agora.day,
        agora.hour,
        agora.minute + 1,
      );
      if (_selecionado!.isBefore(diaAgenda(proximo))) {
        final hoje = diaAgenda(agora);
        final anterior = _selecionado!.isBefore(hoje);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              anterior ? 'Escolha hoje ou uma data futura para agendar.' : 'Não há mais horários futuros neste dia. Escolha outra data.',
            ),
            action: SnackBarAction(
              label: anterior ? 'Hoje' : 'Amanhã',
              onPressed: () =>
                  _selecionar(anterior ? hoje : diaAgenda(proximo)),
            ),
          ),
        );
        return;
      }
    }
    DateTime? dataSalva;
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => NovoAgendamentoScreen(
          agendamento: agendamento,
          dataInicial: _selecionado,
          onSalvo: (data) => dataSalva = data,
        ),
      ),
    );
    if (mounted && salvou == true && dataSalva != null) _selecionar(dataSalva!);
  }

  Future<void> _detalhes(Agendamento agendamento) async {
    final acao = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DetalhesAgendamento(agendamentoId: agendamento.id!),
    );
    if (!mounted || acao == null) return;
    final repo = AppScope.read(context);
    final atual = repo.agendamentos
        .where((a) => a.id == agendamento.id)
        .firstOrNull;
    if (atual == null || !repo.podeGravar) return;
    if (acao == 'editar') await _formulario(atual);
    if (acao == 'excluir' && mounted) await _excluir(atual);
  }

  Future<void> _excluir(Agendamento agendamento) async {
    final repo = AppScope.read(context);
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Excluir agendamento'),
        content: Text(
          'Deseja excluir o agendamento de ${agendamento.petNome}?',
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
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Agendamento excluído com sucesso!')),
      );
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(erro.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context);
    final dias = agruparAgenda(repo.agendamentos);
    final doDia = dias[_selecionado!] ?? const <Agendamento>[];
    final data = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(_selecionado!);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Agenda'),
        actions: [
          TextButton(
            onPressed: () =>
                _selecionar(repo.agoraAgendamento, interagiu: false),
            child: const Text('Hoje'),
          ),
          ...widget.acoes,
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: CustomScrollView(
            key: const ValueKey('rolagem_agenda'),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: CalendarioAgenda(
                    selecionado: _selecionado!,
                    focado: _focado!,
                    hoje: diaAgenda(repo.agoraAgendamento),
                    dias: dias,
                    mesCompleto: _mesAberto,
                    onSelecionar: (dia) => _selecionar(dia, recolher: true),
                    onPagina: _mudarPeriodo,
                    onAlternar: _alternarCalendario,
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Divider(),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          '${data[0].toUpperCase()}${data.substring(1)}',
                          key: const ValueKey('dia_selecionado_agenda'),
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${doDia.length} ${doDia.length == 1 ? 'atendimento' : 'atendimentos'}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (doDia.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 36, horizontal: 16),
                    child: Center(child: Text('Nenhum agendamento neste dia.')),
                  ),
                )
              else
                SliverList.builder(
                  itemCount: doDia.length,
                  itemBuilder: (context, i) {
                    final a = doDia[i];
                    return AgendamentoTile(
                      key: ValueKey('agendamento_${a.id}'),
                      agendamento: a,
                      caminhoFoto: repo.fotos.caminhoPara(a.petId ?? -1),
                      onTap: () => _detalhes(a),
                    );
                  },
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_agenda',
        icon: const Icon(Icons.add),
        label: const Text('Novo Agendamento'),
        onPressed: repo.podeGravar ? () => _formulario() : null,
      ),
    );
  }
}
