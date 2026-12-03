import 'package:flutter/material.dart';

import '../widgets/confirmar_saida.dart';
import '../widgets/acao_com_aviso.dart';
import '../utils/horarios_agenda.dart';
import '../models/configuracao_agenda.dart';
import '../data/app_scope.dart';
import '../data/api_client.dart';
import '../models/agendamento.dart';
import '../models/cliente.dart';
import '../models/servico.dart';
import '../utils/preco.dart';
import '../utils/informacoes_pet.dart';
import '../utils/contador_campo.dart';
import 'profissionais_screen.dart';

class NovoAgendamentoScreen extends StatefulWidget {
  final Agendamento? agendamento;
  // Origem serve somente para preencher seleções de uma nova criação.
  final Agendamento? origem;
  final DateTime? dataInicial;
  final ValueChanged<DateTime>? onSalvo;

  const NovoAgendamentoScreen({
    super.key,
    this.agendamento,
    this.origem,
    this.dataInicial,
    this.onSalvo,
  }) : assert(agendamento == null || origem == null);

  @override
  State<NovoAgendamentoScreen> createState() => _NovoAgendamentoScreenState();
}

class _NovoAgendamentoScreenState extends State<NovoAgendamentoScreen> {
  List<Cliente> _clientes = [];

  bool _carregando = true;
  bool _salvando = false;
  String? _erro;
  String? _erroHorario;
  bool _tentouSalvar = false;
  late final TextEditingController _observacoes;
  final _campoObservacoes = GlobalKey();

  int? _petSelecionado;
  int? _profissionalId;
  bool get _semProfissionalPermitido =>
      widget.agendamento != null && widget.agendamento!.profissionalId == null;
  bool get _profissionalValido => _profissionalId == null
      ? _semProfissionalPermitido
      : AppScope.read(context).profissionais.any(
          (p) =>
              p.id == _profissionalId &&
              (p.ativo || widget.agendamento?.profissionalId == p.id),
        );
  int? _servicoId;
  Servico? get _servico {
    final repo = AppScope.read(context);
    final atual = repo.servicos.where((s) => s.id == _servicoId).firstOrNull;
    if (atual != null) return atual;
    final anterior = widget.agendamento;
    return anterior != null &&
            repo.servicoDoAgendamento(anterior).id == _servicoId
        ? repo.servicoDoAgendamento(anterior)
        : null;
  }

  late DateTime _data;
  late TimeOfDay _horario;

  late final Object _dadosIniciais;
  Object get _dadosAtuais => (
    _petSelecionado,
    _servicoId,
    _profissionalId,
    _dataHora,
    _observacoes.text,
  );

  bool get _editando => widget.agendamento != null;

  @override
  void initState() {
    super.initState();

    final agendamento = widget.agendamento;
    _observacoes = TextEditingController(text: agendamento?.observacoes ?? '')
      ..addListener(() => setState(() {}));

    final origem = widget.origem;
    _petSelecionado = agendamento?.petId ?? origem?.petId;
    final repo = AppScope.read(context);
    final ativos = repo.profissionais.where((p) => p.ativo).toList();
    _profissionalId = agendamento != null
        ? agendamento.profissionalId
        : origem != null
        ? ativos.where((p) => p.id == origem.profissionalId).firstOrNull?.id
        : ativos.length == 1
        ? ativos.single.id
        : null;
    _servicoId = agendamento != null
        ? repo.servicoDoAgendamento(agendamento).id
        : origem != null
        ? repo.servicos
              .where((s) => s.id == origem.servicoId && s.ativo)
              .firstOrNull
              ?.id
        : repo.servicos.where((s) => s.ativo).firstOrNull?.id;

    final agora = AppScope.read(context).agoraAgendamento;
    final proximo = DateTime(
      agora.year,
      agora.month,
      agora.day,
      agora.hour,
      agora.minute + 1,
    );
    final escolhido = widget.dataInicial;
    final hoje =
        escolhido != null &&
        escolhido.year == agora.year &&
        escolhido.month == agora.month &&
        escolhido.day == agora.day;
    _data =
        agendamento?.dataHora ??
        (escolhido == null || hoje
            ? proximo
            : DateTime(escolhido.year, escolhido.month, escolhido.day, 9));
    _horario = TimeOfDay.fromDateTime(_data);
    if (!_editando) _ajustarHorario();
    _carregarClientes();
    _dadosIniciais = _dadosAtuais;
  }

  @override
  void dispose() {
    _observacoes.dispose();
    super.dispose();
  }

  // Recupera os clientes e pets cadastrados.
  Future<void> _carregarClientes() async {
    try {
      final clientes = AppScope.read(context).clientes;

      if (!mounted) return;

      setState(() {
        _clientes = clientes;
        if (!clientes.any((c) => c.pets.any((p) => p.id == _petSelecionado))) {
          _petSelecionado = null;
        }
        _carregando = false;
      });
    } catch (erro) {
      if (!mounted) return;

      setState(() {
        _erro = 'Não foi possível carregar os pets: $erro';
        _carregando = false;
      });
    }
  }

  DateTime get _dataHora => DateTime(
    _data.year,
    _data.month,
    _data.day,
    _horario.hour,
    _horario.minute,
  );

  String? _erroDoHorario(DateTime data) {
    final repo = AppScope.read(context);
    if (!_profissionalValido) return 'Selecione um profissional ativo.';
    if (_servico == null) {
      return 'Selecione um serviço ativo.';
    }
    if (!_servico!.ativo && !mantemServico(_servico!, widget.agendamento)) {
      return 'Selecione um serviço ativo.';
    }
    return erroHorarioAgenda(
      inicio: data,
      servico: _servico!,
      config: repo.configuracaoAgenda,
      agendamentos: repo.agendamentos,
      agora: repo.agoraAgendamento,
      anterior: widget.agendamento,
      profissionalId: _profissionalId,
      petId: _petSelecionado,
    );
  }

  List<DateTime> _horariosDisponiveis() {
    final repo = AppScope.read(context);
    if (_servico == null || !_profissionalValido) return [];
    return horariosDisponiveis(
      dia: _data,
      servico: _servico!,
      config: repo.configuracaoAgenda,
      agendamentos: repo.agendamentos,
      agora: repo.agoraAgendamento,
      anterior: widget.agendamento,
      profissionalId: _profissionalId,
      petId: _petSelecionado,
    );
  }

  void _ajustarHorario() {
    if (_erroDoHorario(_dataHora) == null) return;
    final opcoes = _horariosDisponiveis();
    if (opcoes.isNotEmpty) _horario = TimeOfDay.fromDateTime(opcoes.first);
  }

  void _validarHorario() {
    _erroHorario = _erroDoHorario(_dataHora);
  }

  // Abre o calendário para selecionar uma data.
  Future<void> _escolherData() async {
    final hoje = DateUtils.dateOnly(AppScope.read(context).agoraAgendamento);
    final primeiraData = _editando ? DateTime(2020) : hoje;
    final novaData = await showDatePicker(
      context: context,
      initialDate: _data.isBefore(primeiraData) ? primeiraData : _data,
      firstDate: primeiraData,
      lastDate: DateTime(2100, 12, 31),
    );

    if (novaData != null && mounted) {
      setState(() {
        _data = novaData;
        _ajustarHorario();
        if (_tentouSalvar) _validarHorario();
      });
    }
  }

  // Abre o seletor de horário.
  Future<void> _escolherHorario() async {
    final novoHorario = await showTimePicker(
      context: context,
      initialTime: _horario,
    );

    if (novoHorario != null && mounted) {
      setState(() {
        _horario = novoHorario;
        if (_tentouSalvar) _validarHorario();
      });
    }
  }

  // Cria ou atualiza um agendamento pela API.
  Future<void> _salvar() async {
    if (_petSelecionado == null ||
        _servico == null ||
        !_profissionalValido ||
        _salvando) {
      return;
    }
    setState(() {
      _tentouSalvar = true;
      _validarHorario();
    });
    if (_erroHorario != null) return;
    if (validarTextoMultilinha(_observacoes.text) != null) {
      final campo = _campoObservacoes.currentContext;
      if (campo != null) await Scrollable.ensureVisible(campo);
      return;
    }

    setState(() => _salvando = true);

    try {
      final dataHora = DateTime(
        _data.year,
        _data.month,
        _data.day,
        _horario.hour,
        _horario.minute,
      );

      await AppScope.read(context).salvarAgendamento(
        id: widget.agendamento?.id,
        petId: _petSelecionado!,
        dataHora: dataHora,
        servico: mantemServico(_servico!, widget.agendamento)
            ? widget.agendamento!.servico
            : _servico!.nome,
        servicoId: _servico!.id,
        profissionalId: _profissionalId,
        observacoes: _observacoes.text,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _editando
                ? 'Agendamento atualizado com sucesso!'
                : 'Agendamento salvo com sucesso!',
          ),
        ),
      );

      widget.onSalvo?.call(dataHora);
      Navigator.pop(context, true);
    } catch (erro) {
      if (!mounted) return;

      if (erro is ApiException &&
          const [
            'AGENDAMENTO_PASSADO',
            'HORARIO_OCUPADO',
            'FORA_FUNCIONAMENTO',
          ].contains(erro.codigo)) {
        if (erro.codigo != 'AGENDAMENTO_PASSADO') {
          await AppScope.read(context).atualizar();
        }
        if (!mounted) return;
        setState(() => _erroHorario = erro.message.toString());
        return;
      }
      final mensagem = erro is StateError
          ? erro.message
          : 'Não foi possível salvar o agendamento.';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mensagem)),
      );
    } finally {
      if (mounted) {
        setState(() => _salvando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textoAmpliado = MediaQuery.textScalerOf(context).scale(16) > 22;
    final opcoesPets = <DropdownMenuItem<int>>[
      for (final cliente in _clientes)
        for (final pet in cliente.pets)
          if (pet.id != null)
            DropdownMenuItem<int>(
              value: pet.id,
              child: Text(
                '${pet.nome} (${cliente.nome})',
                maxLines: textoAmpliado ? 3 : 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
    ];

    final dataFormatada =
        '${_data.day.toString().padLeft(2, '0')}/'
        '${_data.month.toString().padLeft(2, '0')}/'
        '${_data.year}';

    final repo = AppScope.of(context);
    final profissionais = repo.profissionais
        .where((p) => p.ativo || p.id == widget.agendamento?.profissionalId)
        .toList();
    final opcoesServicos = repo.servicos.where((s) => s.ativo).toList();
    final anterior = widget.agendamento;
    if (anterior != null &&
        !opcoesServicos.any(
          (s) => s.id == repo.servicoDoAgendamento(anterior).id,
        )) {
      opcoesServicos.add(repo.servicoDoAgendamento(anterior));
    }
    final duracao = _servico == null
        ? 0
        : duracaoAgendamento(_servico!, anterior);
    final preco = _servico == null
        ? null
        : precoAgendamento(_servico!, anterior);
    final horarioAtual = horarioComponente(_dataHora);
    final opcoesHorario = _horariosDisponiveis();
    if (_erroDoHorario(_dataHora) == null &&
        !opcoesHorario.contains(horarioAtual)) {
      opcoesHorario.add(horarioAtual);
      opcoesHorario.sort();
    }
    return ConfirmarSaida(
      alterado: _dadosAtuais != _dadosIniciais,
      ocupado: _salvando,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _editando ? 'Editar Agendamento' : 'Novo Agendamento',
          ),
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erro != null
            ? Center(child: Text(_erro!))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (opcoesPets.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 16),
                        child: Text(
                          'Nenhum pet cadastrado. '
                          'Cadastre um cliente e seu pet antes de agendar.',
                        ),
                      ),
                    DropdownButtonFormField<int>(
                      isDense: !textoAmpliado,
                      initialValue: _petSelecionado,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Cliente / Pet',
                        border: OutlineInputBorder(),
                      ),
                      items: opcoesPets,
                      onChanged: opcoesPets.isEmpty
                          ? null
                          : (valor) {
                              setState(() {
                                _petSelecionado = valor;
                                _ajustarHorario();
                                if (_tentouSalvar) _validarHorario();
                              });
                            },
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      key: ValueKey(
                        'profissional_agendamento_${_profissionalId}_${profissionais.map((p) => p.id).join(',')}',
                      ),
                      initialValue: _profissionalId == null
                          ? (_semProfissionalPermitido ? 'sem' : null)
                          : profissionais.any((p) => p.id == _profissionalId)
                          ? '$_profissionalId'
                          : null,
                      isExpanded: true,
                      isDense: !textoAmpliado,
                      decoration: InputDecoration(
                        labelText: 'Profissional',
                        helperText:
                            _semProfissionalPermitido && _profissionalId == null
                            ? 'Sem responsável, este horário fica reservado para todos.'
                            : widget.origem != null && !_profissionalValido
                            ? widget.origem!.profissionalId == null
                                  ? 'O atendimento anterior não tem profissional definido. Selecione um profissional ativo.'
                                  : 'O profissional anterior está indisponível. Selecione um profissional ativo.'
                            : null,
                        helperMaxLines: 6,
                      ),
                      items: [
                        if (_semProfissionalPermitido)
                          DropdownMenuItem(
                            value: 'sem',
                            child: Text(
                              'Sem profissional definido',
                              maxLines: textoAmpliado ? 3 : 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        for (final p in profissionais)
                          DropdownMenuItem(
                            value: '${p.id}',
                            child: Text(
                              '${p.nome}${p.ativo ? '' : ' (inativo)'}',
                              maxLines: textoAmpliado ? 3 : 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _salvando || profissionais.isEmpty
                          ? null
                          : (valor) {
                              setState(() {
                                _profissionalId = int.tryParse(valor ?? '');
                                _ajustarHorario();
                                if (_tentouSalvar) _validarHorario();
                              });
                            },
                    ),
                    if (!repo.profissionais.any((p) => p.ativo)) ...[
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Cadastre ou ative um profissional para novos agendamentos.',
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          icon: const Icon(Icons.people_outline),
                          label: const Text('Profissionais'),
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute<bool>(
                                builder: (_) => const ProfissionaisScreen(),
                              ),
                            );
                            if (!mounted) return;
                            final ativos = repo.profissionais
                                .where((p) => p.ativo)
                                .toList();
                            setState(() {
                              if (!_editando &&
                                  widget.origem == null &&
                                  _profissionalId == null &&
                                  ativos.length == 1) {
                                _profissionalId = ativos.single.id;
                              }
                              _ajustarHorario();
                            });
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      isDense: !textoAmpliado,
                      key: ValueKey(
                        'servico_${_servicoId}_${opcoesServicos.map((s) => s.id).join(',')}',
                      ),
                      initialValue:
                          opcoesServicos.any((s) => s.id == _servicoId)
                          ? _servicoId?.toString()
                          : null,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Serviço',
                        border: const OutlineInputBorder(),
                        helperText:
                            widget.origem != null && _servico?.ativo != true
                            ? widget.origem!.servicoId == null
                                  ? 'O atendimento anterior não tem identificador de serviço. Selecione um serviço ativo.'
                                  : 'O serviço anterior está indisponível. Selecione um serviço ativo.'
                            : null,
                        helperMaxLines: 6,
                      ),
                      items: opcoesServicos
                          .map(
                            (servico) => DropdownMenuItem(
                              value: servico.id.toString(),
                              child: Text(
                                '${mantemServico(servico, anterior) ? anterior!.servico : servico.nome}${servico.ativo ? '' : ' (inativo)'}',
                                maxLines: textoAmpliado ? 3 : 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _salvando || opcoesServicos.isEmpty
                          ? null
                          : (valor) {
                              if (valor != null) {
                                setState(() {
                                  _servicoId = int.parse(valor);
                                  _ajustarHorario();
                                  if (_tentouSalvar) _validarHorario();
                                });
                              }
                            },
                    ),
                    if (opcoesServicos.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Nenhum serviço ativo. Cadastre ou ative um serviço no menu Serviços.',
                        ),
                      ),
                    if (preco != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Preço previsto: ${formatarPreco(preco)}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text('Data: $dataFormatada'),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(120, 48),
                          ),
                          onPressed: _escolherData,
                          child: const Text('Escolher data'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<DateTime>(
                      isDense: !textoAmpliado,
                      key: ValueKey(
                        'horarios_${_data.year}-${_data.month}-${_data.day}_${_servicoId}_${duracao}_${_horario.hour}:${_horario.minute}',
                      ),
                      initialValue: opcoesHorario.contains(horarioAtual)
                          ? horarioAtual
                          : null,
                      isExpanded: true,
                      menuMaxHeight: 300,
                      decoration: InputDecoration(
                        labelText: 'Horário disponível',
                        border: const OutlineInputBorder(),
                        errorText: _erroHorario,
                        helperText: !_profissionalValido
                            ? 'Selecione um profissional para consultar horários.'
                            : _servico == null
                            ? 'Selecione um serviço para consultar horários.'
                            : opcoesHorario.isEmpty
                            ? 'Nenhum horário disponível nesta data.'
                            : null,
                        helperMaxLines: 4,
                        errorMaxLines: 4,
                      ),
                      items: [
                        for (final horario in opcoesHorario)
                          DropdownMenuItem(
                            value: horario,
                            child: Text(
                              '${ConfiguracaoAgenda.hora(horario.hour * 60 + horario.minute)} –${textoAmpliado ? '\n' : ' '}${ConfiguracaoAgenda.hora(horario.hour * 60 + horario.minute + duracao)}',
                              maxLines: textoAmpliado ? 2 : 1,
                            ),
                          ),
                      ],
                      onChanged: _salvando
                          ? null
                          : (valor) {
                              if (valor != null) {
                                setState(() {
                                  _horario = TimeOfDay.fromDateTime(valor);
                                  if (_tentouSalvar) _validarHorario();
                                });
                              }
                            },
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _salvando ? null : _escolherHorario,
                        child: const Text('Escolher horário'),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ExcludeSemantics(
                      child: Text(
                        'Observações do atendimento (opcional)',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      label: 'Observações do atendimento (opcional)',
                      child: TextFormField(
                        key: _campoObservacoes,
                        controller: _observacoes,
                        enabled: !_salvando,
                        minLines: 3,
                        maxLines: 6,
                        maxLength: limiteTextoMultilinha,
                        buildCounter: contadorProximoLimite,
                        keyboardType: TextInputType.multiline,
                        decoration: InputDecoration(
                          errorText: _tentouSalvar
                              ? validarTextoMultilinha(_observacoes.text)
                              : null,
                          errorMaxLines: 3,
                          helperText: 'Informações somente desta visita.',
                          helperMaxLines: 3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    AcaoComAviso(
                      motivo: _salvando
                          ? 'Aguarde a operação em andamento.'
                          : motivoGravacaoIndisponivel(repo) ??
                                (_servico == null
                                    ? repo.servicos.any((s) => s.ativo)
                                          ? 'Selecione um serviço ativo.'
                                          : 'Cadastre ou ative um serviço antes de agendar.'
                                    : !_profissionalValido
                                    ? 'Selecione um profissional ativo. Cadastre ou ative em Profissionais, se necessário.'
                                    : _petSelecionado == null
                                    ? 'Selecione um cliente e pet antes de confirmar o agendamento.'
                                    : null),
                      onAtualizar: repo.offline && !repo.ocupado
                          ? repo.atualizar
                          : null,
                      child: ElevatedButton(
                        onPressed:
                            _salvando ||
                                !AppScope.of(context).podeGravar ||
                                _petSelecionado == null ||
                                _servico == null ||
                                !_profissionalValido
                            ? null
                            : _salvar,
                        child: _salvando
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _editando
                                    ? 'Salvar Alterações'
                                    : 'Confirmar Agendamento',
                              ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
