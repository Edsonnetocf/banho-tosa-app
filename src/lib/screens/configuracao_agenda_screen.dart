import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/confirmar_saida.dart';
import '../widgets/acao_com_aviso.dart';
import '../data/app_scope.dart';
import '../models/configuracao_agenda.dart';

class ConfiguracaoAgendaScreen extends StatefulWidget {
  const ConfiguracaoAgendaScreen({super.key});
  @override
  State<ConfiguracaoAgendaScreen> createState() =>
      _ConfiguracaoAgendaScreenState();
}

class _ConfiguracaoAgendaScreenState extends State<ConfiguracaoAgendaScreen> {
  final _form = GlobalKey<FormState>();
  late Set<int> _dias;
  late int _abertura, _fechamento;
  late Map<String, TextEditingController> _duracoes;
  late final Object _dadosIniciais;
  Object get _dadosAtuais => (
    (_dias.toList()..sort()).join(','),
    _abertura,
    _fechamento,
    _duracoes.entries.map((e) => '${e.key}:${e.value.text}').join('|'),
  );
  void _conferirAlteracoes() {
    if (mounted) setState(() {});
  }

  bool _salvando = false;
  String? _erro;
  @override
  void initState() {
    super.initState();
    final config = AppScope.read(context).configuracaoAgenda;
    _dias = config.diasSemana.toSet();
    _abertura = config.abertura;
    _fechamento = config.fechamento;
    _duracoes = {
      for (final s in config.duracoes.entries)
        s.key: TextEditingController(text: '${s.value}'),
    };
    _dadosIniciais = _dadosAtuais;
    for (final campo in _duracoes.values) {
      campo.addListener(_conferirAlteracoes);
    }
  }

  @override
  void dispose() {
    for (final controller in _duracoes.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _hora(bool abertura) async {
    final minuto = abertura ? _abertura : _fechamento;
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minuto ~/ 60, minute: minuto % 60),
    );
    if (hora != null && mounted) {
      setState(() {
        if (abertura) {
          _abertura = hora.hour * 60 + hora.minute;
        } else {
          _fechamento = hora.hour * 60 + hora.minute;
        }
      });
    }
  }

  Future<void> _salvar() async {
    if (_salvando || !_form.currentState!.validate()) return;
    final config = ConfiguracaoAgenda(
      diasSemana: _dias.toList()..sort(),
      abertura: _abertura,
      fechamento: _fechamento,
      duracoes: {
        for (final s in _duracoes.entries) s.key: int.parse(s.value.text),
      },
    );
    final erro = config.validar();
    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      await AppScope.read(context).salvarConfiguracaoAgenda(config);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Configurações da agenda salvas.')),
      );
      Navigator.pop(context, true);
    } catch (erro) {
      if (mounted) setState(() => _erro = erro.toString());
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context);
    final habilitado = repo.podeGravar && !_salvando;
    return ConfirmarSaida(
      alterado: _dadosAtuais != _dadosIniciais,
      ocupado: _salvando,
      child: Scaffold(
        appBar: AppBar(title: const Text('Configurar agenda')),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Dias de funcionamento',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (var dia = 1; dia <= 7; dia++)
                    FilterChip(
                      label: Text(
                        const [
                          'Seg',
                          'Ter',
                          'Qua',
                          'Qui',
                          'Sex',
                          'Sáb',
                          'Dom',
                        ][dia - 1],
                      ),
                      selected: _dias.contains(dia),
                      onSelected: habilitado
                          ? (selecionado) => setState(() {
                              if (selecionado) {
                                _dias.add(dia);
                              } else {
                                _dias.remove(dia);
                              }
                            })
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Abertura'),
                trailing: TextButton(
                  onPressed: habilitado ? () => _hora(true) : null,
                  child: Text(ConfiguracaoAgenda.hora(_abertura)),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Fechamento'),
                trailing: TextButton(
                  onPressed: habilitado ? () => _hora(false) : null,
                  child: Text(ConfiguracaoAgenda.hora(_fechamento)),
                ),
              ),
              const Divider(height: 32),
              Text(
                'Duração dos serviços',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              for (final s in _duracoes.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: TextFormField(
                    key: ValueKey('duracao_${s.key}'),
                    controller: s.value,
                    enabled: habilitado,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: s.key,
                      suffixText: 'min',
                      border: const OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n < 5 || n > 480
                          ? 'Informe de 5 a 480 minutos.'
                          : null;
                    },
                  ),
                ),
              const Text(
                'As alterações de duração valem para novos agendamentos e para trocas de serviço. Os demais mantêm a duração registrada.',
              ),
              if (_erro != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _erro!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              AcaoComAviso(
                motivo: _salvando
                    ? 'Aguarde a operação em andamento.'
                    : motivoGravacaoIndisponivel(repo),
                onAtualizar: repo.offline && !repo.ocupado
                    ? repo.atualizar
                    : null,
                child: FilledButton(
                  onPressed: habilitado ? _salvar : null,
                  child: Text(_salvando ? 'Salvando…' : 'Salvar configurações'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
