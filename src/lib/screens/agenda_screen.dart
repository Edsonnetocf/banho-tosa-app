import '../widgets/acao_com_aviso.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_scope.dart';
import '../models/agendamento.dart';
import '../utils/dias_agenda.dart';
import '../widgets/agendamento_tile.dart';
import '../widgets/calendario_agenda.dart';
import '../utils/abrir_agendamento.dart';
import 'novo_agendamento_screen.dart';

class AgendaScreen extends StatefulWidget {
  final List<Widget> acoes;
  const AgendaScreen({super.key, this.acoes = const []});
  @override
  State<AgendaScreen> createState() => AgendaScreenState();
}

class AgendaScreenState extends State<AgendaScreen> {
  DateTime? _selecionado;
  DateTime? _focado;
  bool _interagiu = false;
  bool _mesAberto = false;
  int? _profissionalFiltro;

  // Ao retornar do histórico, apresenta o novo atendimento mesmo se o
  // responsável escolhido não corresponder ao filtro anterior.
  void mostrarDia(DateTime data) {
    _profissionalFiltro = null;
    _selecionar(data, recolher: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hoje = diaAgenda(AppScope.read(context).agoraAgendamento);
    final repo = AppScope.read(context);
    if (_profissionalFiltro != null &&
        !repo.profissionais.any(
          (p) =>
              p.id == _profissionalFiltro &&
              (p.ativo ||
                  repo.agendamentos.any((a) => a.profissionalId == p.id)),
        )) {
      _profissionalFiltro = null;
    }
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
    var novo = false;
    final data = await abrirDetalhesAgendamento(
      context,
      agendamento,
      onAgendadoNovamente: (_) => novo = true,
    );
    if (mounted && data != null) {
      if (novo) {
        mostrarDia(data);
      } else {
        _selecionar(data);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context);
    final profissionais = repo.profissionais
        .where(
          (p) =>
              p.ativo || repo.agendamentos.any((a) => a.profissionalId == p.id),
        )
        .toList();
    final dias = agruparAgenda(
      repo.agendamentos.where(
        (a) =>
            _profissionalFiltro == null ||
            a.profissionalId == _profissionalFiltro,
      ),
    );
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
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(
                      'filtro_profissional_${_profissionalFiltro}_${profissionais.map((p) => p.id).join(',')}',
                    ),
                    initialValue: _profissionalFiltro?.toString() ?? 'todos',
                    isExpanded: true,
                    isDense: MediaQuery.textScalerOf(context).scale(16) <= 22,
                    decoration: const InputDecoration(
                      labelText: 'Profissional',
                    ),
                    // Dimensiona o filtro pelo rótulo selecionado, sem reservar
                    // a altura de nomes longos que estão apenas no menu.
                    selectedItemBuilder: (_) => [
                      _profissionalFiltro == null
                          ? const Text('Todos')
                          : const SizedBox.shrink(),
                      for (final p in profissionais)
                        _profissionalFiltro == p.id
                            ? Text(
                                '${p.nome}${p.ativo ? '' : ' (inativo)'}',
                                maxLines:
                                    MediaQuery.textScalerOf(context).scale(16) >
                                        22
                                    ? 3
                                    : 1,
                                overflow: TextOverflow.ellipsis,
                              )
                            : const SizedBox.shrink(),
                    ],
                    items: [
                      const DropdownMenuItem(
                        value: 'todos',
                        child: Text('Todos'),
                      ),
                      for (final p in profissionais)
                        DropdownMenuItem(
                          value: '${p.id}',
                          child: Text(
                            '${p.nome}${p.ativo ? '' : ' (inativo)'}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (valor) => setState(() {
                      _profissionalFiltro = int.tryParse(valor ?? '');
                      _interagiu = true;
                    }),
                  ),
                ),
              ),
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
                      profissionalNome: repo.nomeProfissional(a),
                      onTap: () => _detalhes(a),
                    );
                  },
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
      floatingActionButton: AcaoComAviso(
        motivo: motivoGravacaoIndisponivel(repo),
        onAtualizar: repo.offline && !repo.ocupado ? repo.atualizar : null,
        child: FloatingActionButton.extended(
          heroTag: 'fab_agenda',
          icon: const Icon(Icons.add),
          label: const Text('Novo Agendamento'),
          onPressed: repo.podeGravar ? () => _formulario() : null,
        ),
      ),
    );
  }
}
