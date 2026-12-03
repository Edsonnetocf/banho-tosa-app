import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_scope.dart';
import '../models/servico.dart';
import '../utils/contador_campo.dart';
import '../utils/preco.dart';
import '../utils/validacoes_cadastro.dart';
import '../widgets/acao_com_aviso.dart';
import '../widgets/confirmar_saida.dart';

class ServicosScreen extends StatelessWidget {
  const ServicosScreen({super.key});

  Future<void> _alterarAtivo(BuildContext context, Servico servico) async {
    if (servico.ativo) {
      final confirmou = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Desativar serviço?'),
          content: Text(
            '${servico.nome} deixará de aparecer para novos agendamentos. Os atendimentos existentes serão preservados.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Voltar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Desativar'),
            ),
          ],
        ),
      );
      if (confirmou != true || !context.mounted) return;
    }
    try {
      await AppScope.read(context)
          .alterarServicoAtivo(servico.id, !servico.ativo);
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
      appBar: AppBar(title: const Text('Serviços')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          acao(
            FilledButton.icon(
              onPressed: repo.podeGravar
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute<bool>(
                        builder: (_) => const ServicoFormScreen(),
                      ),
                    )
                  : null,
              icon: const Icon(Icons.add),
              label: const Text('Cadastrar serviço'),
            ),
          ),
          const SizedBox(height: 16),
          if (repo.servicos.isEmpty) const Text('Nenhum serviço cadastrado.'),
          for (final s in repo.servicos)
            Card(
              key: ValueKey('servico_${s.id}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.nome,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text('${s.duracaoMinutos} min'),
                    Text(
                      s.precoCentavos == null
                          ? 'Preço não informado'
                          : formatarPreco(s.precoCentavos!),
                    ),
                    if (!s.ativo) const Text('Inativo'),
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
                                      builder: (_) =>
                                          ServicoFormScreen(servico: s),
                                    ),
                                  )
                                : null,
                            child: const Text('Editar'),
                          ),
                        ),
                        acao(
                          TextButton(
                            onPressed: repo.podeGravar
                                ? () => _alterarAtivo(context, s)
                                : null,
                            child: Text(s.ativo ? 'Desativar' : 'Ativar'),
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

class ServicoFormScreen extends StatefulWidget {
  final Servico? servico;
  const ServicoFormScreen({super.key, this.servico});
  @override
  State<ServicoFormScreen> createState() => _ServicoFormScreenState();
}

class _ServicoFormScreenState extends State<ServicoFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _nome, _duracao, _preco;
  late final Object _inicial;
  Object get _atual => (_nome.text, _duracao.text, _preco.text);
  bool _salvando = false;
  bool _tentou = false;
  String? _erro;
  @override
  void initState() {
    super.initState();
    final s = widget.servico;
    _nome = TextEditingController(text: s?.nome ?? '');
    _duracao = TextEditingController(
      text: s == null ? '' : '${s.duracaoMinutos}',
    );
    _preco = TextEditingController(
      text: s?.precoCentavos == null ? '' : precoParaCampo(s!.precoCentavos!),
    );
    _inicial = _atual;
    for (final c in [_nome, _duracao, _preco]) {
      c.addListener(_mudou);
    }
  }

  void _mudou() => setState(() {
    _erro = null;
  });
  @override
  void dispose() {
    for (final c in [_nome, _duracao, _preco]) {
      c.dispose();
    }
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
      await AppScope.read(context).salvarServico(
        id: widget.servico?.id,
        nome: limparEspacos(_nome.text),
        duracaoMinutos: int.parse(_duracao.text.trim()),
        precoCentavos: lerPrecoCentavos(_preco.text),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Serviço salvo.')));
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
      alterado: _atual != _inicial,
      ocupado: _salvando,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.servico == null ? 'Cadastrar serviço' : 'Editar serviço',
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
                  TextFormField(
                    key: const ValueKey('nome_servico'),
                    controller: _nome,
                    maxLength: 120,
                    buildCounter: contadorProximoLimite,
                    validator: validarNomeServico,
                    decoration: const InputDecoration(
                      labelText: 'Nome do serviço',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('duracao_servico'),
                    controller: _duracao,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (v) => validarDuracaoServico(
                      v,
                      repo.configuracaoAgenda.fechamento -
                          repo.configuracaoAgenda.abertura,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Duração',
                      suffixText: 'min',
                    ),
                  ),
                  const SizedBox(height: 16),
                  ExcludeSemantics(
                    child: Text(
                      'Preço padrão (opcional)',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    label: 'Preço padrão (opcional)',
                    child: TextFormField(
                      key: const ValueKey('preco_servico'),
                      controller: _preco,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: validarPreco,
                      decoration: const InputDecoration(
                        prefixText: 'R\$ ',
                        helperText:
                            'Ex.: 45,90. Em branco: preço não informado.',
                        helperMaxLines: 3,
                        errorMaxLines: 4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Alterações valem para novos agendamentos e trocas de serviço. Os atendimentos existentes mantêm os valores registrados.',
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
                      child: Text(_salvando ? 'Salvando…' : 'Salvar serviço'),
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
