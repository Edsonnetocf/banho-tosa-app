import 'package:flutter/material.dart';

import '../widgets/confirmar_saida.dart';
import '../widgets/acao_com_aviso.dart';
import '../utils/horarios_agenda.dart';
import '../models/configuracao_agenda.dart';
import '../data/app_scope.dart';
import '../data/api_client.dart';
import '../models/agendamento.dart';
import '../models/cliente.dart';

class NovoAgendamentoScreen extends StatefulWidget {
  final Agendamento? agendamento;
  final DateTime? dataInicial;
  final ValueChanged<DateTime>? onSalvo;

  const NovoAgendamentoScreen({
    super.key,
    this.agendamento,
    this.dataInicial,
    this.onSalvo,
  });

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

  int? _petSelecionado;
  String _servico = 'Banho';

  late DateTime _data;
  late TimeOfDay _horario;

  late final Object _dadosIniciais;
  Object get _dadosAtuais => (_petSelecionado, _servico, _dataHora);

  bool get _editando => widget.agendamento != null;

  @override
  void initState() {
    super.initState();

    final agendamento = widget.agendamento;

    _petSelecionado = agendamento?.petId;
    _servico = agendamento?.servico ?? 'Banho';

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
    return erroHorarioAgenda(
      inicio: data,
      servico: _servico,
      config: repo.configuracaoAgenda,
      agendamentos: repo.agendamentos,
      agora: repo.agoraAgendamento,
      anterior: widget.agendamento,
    );
  }

  List<DateTime> _horariosDisponiveis() {
    final repo = AppScope.read(context);
    return horariosDisponiveis(
      dia: _data,
      servico: _servico,
      config: repo.configuracaoAgenda,
      agendamentos: repo.agendamentos,
      agora: repo.agoraAgendamento,
      anterior: widget.agendamento,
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
    if (_petSelecionado == null || _salvando) return;
    setState(() {
      _tentouSalvar = true;
      _validarHorario();
    });
    if (_erroHorario != null) return;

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
        servico: _servico,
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
    final opcoesPets = <DropdownMenuItem<int>>[
      for (final cliente in _clientes)
        for (final pet in cliente.pets)
          if (pet.id != null)
            DropdownMenuItem<int>(
              value: pet.id,
              child: Text(
                '${pet.nome} (${cliente.nome})',
                overflow: TextOverflow.ellipsis,
              ),
            ),
    ];

    final dataFormatada =
        '${_data.day.toString().padLeft(2, '0')}/'
        '${_data.month.toString().padLeft(2, '0')}/'
        '${_data.year}';

    final repo = AppScope.of(context);
    final duracao = duracaoAgendamento(
      repo.configuracaoAgenda,
      _servico,
      widget.agendamento,
    );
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
                              setState(() => _petSelecionado = valor);
                            },
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _servico,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Serviço',
                        border: OutlineInputBorder(),
                      ),
                      items: ['Banho', 'Tosa', 'Banho e Tosa']
                          .map(
                            (servico) => DropdownMenuItem(
                              value: servico,
                              child: Text(
                                servico,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (valor) {
                        if (valor != null) {
                          setState(() {
                            _servico = valor;
                            _ajustarHorario();
                            if (_tentouSalvar) _validarHorario();
                          });
                        }
                      },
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
                      key: ValueKey(
                        'horarios_${_data.year}-${_data.month}-${_data.day}_${_servico}_${_horario.hour}:${_horario.minute}',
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
                        helperText: opcoesHorario.isEmpty
                            ? 'Nenhum horário disponível nesta data.'
                            : null,
                      ),
                      items: [
                        for (final horario in opcoesHorario)
                          DropdownMenuItem(
                            value: horario,
                            child: Text(
                              '${ConfiguracaoAgenda.hora(horario.hour * 60 + horario.minute)} – ${ConfiguracaoAgenda.hora(horario.hour * 60 + horario.minute + duracao)}',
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
                    AcaoComAviso(
                      motivo: _salvando
                          ? 'Aguarde a operação em andamento.'
                          : motivoGravacaoIndisponivel(repo) ??
                                (_petSelecionado == null
                                    ? 'Selecione um cliente e pet antes de confirmar o agendamento.'
                                    : null),
                      onAtualizar: repo.offline && !repo.ocupado
                          ? repo.atualizar
                          : null,
                      child: ElevatedButton(
                        onPressed:
                            _salvando ||
                                !AppScope.of(context).podeGravar ||
                                _petSelecionado == null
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
