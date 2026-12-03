import 'package:flutter/material.dart';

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
  late final Object _dadosIniciais;
  Object get _dadosAtuais => (
    (_dias.toList()..sort()).join(','),
    _abertura,
    _fechamento,
  );
  bool _salvando = false;
  String? _erro;
  @override
  void initState() {
    super.initState();
    final config = AppScope.read(context).configuracaoAgenda;
    _dias = config.diasSemana.toSet();
    _abertura = config.abertura;
    _fechamento = config.fechamento;
    _dadosIniciais = _dadosAtuais;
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
              const SizedBox(height: 16),
              const Text('Durações e preços são editados no menu Serviços.'),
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
