import 'package:flutter/material.dart';

import '../data/app_scope.dart';
import '../models/profissional.dart';
import '../utils/contador_campo.dart';
import '../widgets/acao_com_aviso.dart';
import '../widgets/confirmar_saida.dart';

class ProfissionaisScreen extends StatelessWidget {
  const ProfissionaisScreen({super.key});

  Future<void> _alterarAtivo(
    BuildContext context,
    Profissional profissional,
  ) async {
    final ativar = !profissional.ativo;
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          ativar ? 'Ativar profissional?' : 'Desativar profissional?',
        ),
        content: Text(
          ativar
              ? '${profissional.nome} ficará disponível para novos agendamentos.'
              : '${profissional.nome} deixará de aparecer para novos agendamentos. Os atendimentos existentes serão preservados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Voltar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(ativar ? 'Ativar' : 'Desativar'),
          ),
        ],
      ),
    );
    if (confirmou != true || !context.mounted) return;
    try {
      await AppScope.read(context)
          .alterarProfissionalAtivo(profissional.id, ativar);
    } catch (erro) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(erro.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context);
    Widget acao(Widget child) => AcaoComAviso(
      motivo: motivoGravacaoIndisponivel(repo),
      onAtualizar: repo.offline && !repo.ocupado ? repo.atualizar : null,
      child: child,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Profissionais')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          acao(
            FilledButton.icon(
              onPressed: repo.podeGravar
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<bool>(
                        builder: (_) => const ProfissionalFormScreen(),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.add),
              label: const Text('Cadastrar profissional'),
            ),
          ),
          const SizedBox(height: 16),
          if (repo.profissionais.isEmpty)
            const Text('Nenhum profissional cadastrado.'),
          for (final p in repo.profissionais)
            Card(
              key: ValueKey('profissional_${p.id}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      p.nome,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (!p.ativo) const Text('Inativo'),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      children: [
                        acao(
                          TextButton(
                            onPressed: repo.podeGravar
                                ? () => Navigator.push(
                                    context,
                                    MaterialPageRoute<bool>(
                                      builder: (_) => ProfissionalFormScreen(
                                        profissional: p,
                                      ),
                                    ),
                                  )
                                : null,
                            child: const Text('Editar'),
                          ),
                        ),
                        acao(
                          TextButton(
                            onPressed: repo.podeGravar
                                ? () => _alterarAtivo(context, p)
                                : null,
                            child: Text(p.ativo ? 'Desativar' : 'Ativar'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ProfissionalFormScreen extends StatefulWidget {
  final Profissional? profissional;
  const ProfissionalFormScreen({super.key, this.profissional});
  @override
  State<ProfissionalFormScreen> createState() => _ProfissionalFormScreenState();
}

class _ProfissionalFormScreenState extends State<ProfissionalFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _nome;
  late final String _inicial;
  bool _salvando = false;
  bool _tentou = false;
  String? _erro;
  @override
  void initState() {
    super.initState();
    _inicial = widget.profissional?.nome ?? '';
    _nome = TextEditingController(text: _inicial)..addListener(_mudou);
  }

  void _mudou() => setState(() {
    _erro = null;
  });
  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (_salvando) return;
    setState(() => _tentou = true);
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      await AppScope.read(context)
          .salvarProfissional(id: widget.profissional?.id, nome: _nome.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profissional salvo.')));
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
    return ConfirmarSaida(
      alterado: _nome.text != _inicial,
      ocupado: _salvando,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.profissional == null
                ? 'Cadastrar profissional'
                : 'Editar profissional',
          ),
        ),
        body: AbsorbPointer(
          absorbing: _salvando,
          child: Form(
            key: _form,
            autovalidateMode: _tentou
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      'Nome do profissional',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    label: 'Nome do profissional',
                    child: TextFormField(
                      key: const ValueKey('nome_profissional'),
                      controller: _nome,
                      maxLength: 120,
                      buildCounter: contadorProximoLimite,
                      validator: validarNomeProfissional,
                      decoration: const InputDecoration(),
                    ),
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
                      onPressed: repo.podeGravar && !_salvando ? _salvar : null,
                      child: Text(
                        _salvando ? 'Salvando…' : 'Salvar profissional',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
