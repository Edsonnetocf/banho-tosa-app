import 'package:flutter/material.dart';

import '../widgets/confirmar_saida.dart';
import '../widgets/acao_com_aviso.dart';
import '../utils/contador_campo.dart';
import '../utils/informacoes_pet.dart';
import '../data/app_scope.dart';
import '../data/api_client.dart';
import '../utils/validacoes_cadastro.dart';
import '../utils/telefone_input_formatter.dart';
import '../models/cliente.dart';
import '../models/pet.dart';
import '../data/fotos_pet_store.dart';
import '../widgets/foto_pet.dart';
import '../utils/app_log.dart';
import '../data/racas_repository.dart';
import '../widgets/campo_raca.dart';

class ClienteFormScreen extends StatefulWidget {
  final Cliente? cliente;
  final Pet? pet;
  final bool adicionarPet;
  final RacasRepository? racasRepository;
  final RacasRepository? racasGatosRepository;

  const ClienteFormScreen({
    super.key,
    this.cliente,
    this.pet,
    this.adicionarPet = false,
    this.racasRepository,
    this.racasGatosRepository,
  }) : assert(!adicionarPet || cliente != null);

  @override
  State<ClienteFormScreen> createState() => _ClienteFormScreenState();
}

class _ClienteFormScreenState extends State<ClienteFormScreen> {
  bool _salvando = false;
  bool _tentouSalvar = false;
  bool _confirmandoDuplicado = false;
  bool _escolhendoFoto = false;
  bool _fotoAlterada = false;
  String? _fotoRascunho;
  Pet? get _pet => widget.adicionarPet
      ? null
      : widget.pet ?? widget.cliente?.pets.firstOrNull;

  final _formKey = GlobalKey<FormState>();
  final _grupoNomeCliente = GlobalKey();
  final _grupoTelefone = GlobalKey();
  final _grupoNomePet = GlobalKey();
  final _grupoRaca = GlobalKey();
  final _grupoCuidados = GlobalKey();
  final _grupoPreferencias = GlobalKey();
  final _nomeClienteController = TextEditingController();
  final _telefoneController = TextEditingController();
  final _nomePetController = TextEditingController();
  final _racaController = TextEditingController();
  final _cuidadosController = TextEditingController();
  final _preferenciasController = TextEditingController();

  late final Object _dadosIniciais;
  String? _fotoOriginal;
  Object get _dadosAtuais => (
    _nomeClienteController.text,
    _telefoneController.text,
    _nomePetController.text,
    _racaController.text,
    _cuidadosController.text,
    _preferenciasController.text,
    _especie,
    _porte,
    _fotoAlterada ? _fotoRascunho : _fotoOriginal,
  );
  void _conferirAlteracoes() {
    if (mounted) setState(() {});
  }

  String _especie = 'Cachorro';
  String _porte = 'Médio';

  bool get _editando => widget.cliente != null && !widget.adicionarPet;

  @override
  void initState() {
    super.initState();

    final cliente = widget.cliente;

    if (cliente != null) {
      _nomeClienteController.text = cliente.nome;
      _telefoneController.text = validarTelefone(cliente.telefone) == null
          ? formatarTelefone(cliente.telefone)
          : cliente.telefone;

      final pet = _pet;
      if (pet != null) {
        _nomePetController.text = pet.nome;
        _racaController.text = pet.raca;
        _cuidadosController.text = pet.cuidados;
        _preferenciasController.text = pet.preferencias;
        _especie = pet.especie;
        _porte = pet.porte;
      }
    }
    _fotoOriginal = AppScope.read(context).fotos.caminhoPara(_pet?.id ?? -1);
    _dadosIniciais = _dadosAtuais;
    for (final campo in [
      _nomeClienteController,
      _telefoneController,
      _nomePetController,
      _racaController,
      _cuidadosController,
      _preferenciasController,
    ]) {
      campo.addListener(_conferirAlteracoes);
    }
  }

  @override
  void dispose() {
    _nomeClienteController.dispose();
    _telefoneController.dispose();
    _nomePetController.dispose();
    _racaController.dispose();
    _cuidadosController.dispose();
    _preferenciasController.dispose();
    super.dispose();
  }

  Future<void> _escolherFoto() async {
    if (_salvando || _escolhendoFoto) return;
    FocusScope.of(context).unfocus();
    final galeria = AppScope.read(context).galeria;
    setState(() => _escolhendoFoto = true);
    try {
      final caminho = await galeria.escolher();
      if (!mounted || caminho == null) return;
      setState(() {
        _fotoRascunho = caminho;
        _fotoAlterada = true;
      });
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            erro is FotoPetException
                ? erro.mensagem
                : 'Não foi possível abrir a galeria. Tente novamente.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _escolhendoFoto = false);
    }
  }

  Future<void> _salvar() async {
    if (_salvando || _escolhendoFoto) return;
    for (final campo in [
      _nomeClienteController,
      _nomePetController,
      _racaController,
      _telefoneController,
    ]) {
      campo.text = limparEspacos(campo.text);
    }
    setState(() => _tentouSalvar = true);
    if (!_formKey.currentState!.validate()) {
      FocusScope.of(context).unfocus();
      final campos = [
        (_grupoNomeCliente, validarNomeCliente(_nomeClienteController.text)),
        (_grupoTelefone, validarTelefone(_telefoneController.text)),
        (_grupoNomePet, validarNomePet(_nomePetController.text)),
        (_grupoRaca, validarRaca(_racaController.text)),
        (_grupoCuidados, validarInformacaoPet(_cuidadosController.text)),
        (
          _grupoPreferencias,
          validarInformacaoPet(_preferenciasController.text),
        ),
      ];
      final primeiro = campos.where((c) => c.$2 != null).firstOrNull;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final alvo = primeiro?.$1.currentContext;
      if (alvo != null && alvo.mounted) {
        await Scrollable.ensureVisible(
          alvo,
          alignment: 0.15,
          duration: const Duration(milliseconds: 250),
        );
      }
      return;
    }
    _telefoneController.text = formatarTelefone(_telefoneController.text);
    FocusScope.of(context).unfocus();

    setState(() => _salvando = true);

    try {
      final cliente = widget.cliente;

      final repo = AppScope.read(context);
      Future<int?> enviar(bool confirmado) => widget.adicionarPet
          ? repo.adicionarPet(
              clienteId: cliente!.id!,
              nomePet: _nomePetController.text,
              especie: _especie,
              raca: _racaController.text,
              porte: _porte,
              cuidados: _cuidadosController.text.trim(),
              preferencias: _preferenciasController.text.trim(),
              confirmarDuplicado: confirmado,
            )
          : repo.salvarClienteComPet(
              clienteId: cliente?.id,
              petId: _pet?.id,
              nomeCliente: _nomeClienteController.text.trim(),
              telefone: _telefoneController.text.trim(),
              nomePet: _nomePetController.text.trim(),
              especie: _especie,
              raca: _racaController.text.trim(),
              porte: _porte,
              cuidados: _cuidadosController.text.trim(),
              preferencias: _preferenciasController.text.trim(),
              confirmarDuplicado: confirmado,
            );
      int? petIdSalvo;
      try {
        petIdSalvo = await enviar(false);
      } on ApiException catch (erro) {
        if (erro.codigo != 'CADASTRO_DUPLICADO') rethrow;
        if (!mounted) return;
        setState(() => _confirmandoDuplicado = true);
        final confirmou = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialog) => AlertDialog(
            title: const Text('Possível cadastro duplicado'),
            content: const Text(
              'Já existe um cadastro com este telefone e um pet com o mesmo nome. Deseja salvar mesmo assim?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Voltar'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Salvar mesmo assim'),
              ),
            ],
          ),
        );
        if (!mounted) return;
        setState(() => _confirmandoDuplicado = false);
        if (confirmou != true) return;
        petIdSalvo = await enviar(true);
      }

      String? avisoFoto;
      if (_fotoAlterada) {
        try {
          if (petIdSalvo == null) {
            throw const FotoPetException('Identificador do pet não recebido.');
          }
          if (_fotoRascunho == null) {
            await repo.fotos.removerFoto(petIdSalvo);
          } else {
            await repo.fotos.definirFoto(petIdSalvo, _fotoRascunho!);
          }
        } catch (_) {
          // O cadastro já foi salvo. Nunca oferece reenviar o POST por falha local.
          AppLog.aviso(
            'FOTOS',
            'Cadastro salvo; foto local não atualizada. Repetir somente a foto pela edição.',
          );
          avisoFoto =
              'Cadastro salvo, mas a foto não pôde ser atualizada. '
              'Abra a edição do pet para tentar novamente.';
        }
      }
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            avisoFoto ??
                (widget.adicionarPet
                    ? 'Pet adicionado com sucesso!'
                    : _editando
                    ? 'Cadastro atualizado com sucesso!'
                    : 'Cliente e pet cadastrados com sucesso!'),
          ),
        ),
      );

      Navigator.pop(context, true);
    } catch (erro) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível salvar o cadastro: $erro')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _salvando = false;
          _confirmandoDuplicado = false;
        });
      }
    }
  }

  Widget _campoInformacao({
    required String titulo,
    required String chave,
    required TextEditingController controller,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // O rótulo externo pode quebrar linha sem sobrepor a borda ou o texto
      // quando o usuário amplia a fonte nas configurações do aparelho.
      ExcludeSemantics(
        child: Text(titulo, style: Theme.of(context).textTheme.labelLarge),
      ),
      const SizedBox(height: 8),
      Semantics(
        label: titulo,
        child: TextFormField(
          key: ValueKey(chave),
          controller: controller,
          minLines: 3,
          maxLines: 6,
          keyboardType: TextInputType.multiline,
          maxLength: limiteInformacaoPet,
          buildCounter: contadorProximoLimite,
          validator: validarInformacaoPet,
          decoration: const InputDecoration(),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context);
    final caminhoFoto = _fotoAlterada
        ? _fotoRascunho
        : repo.fotos.caminhoPara(_pet?.id ?? -1);
    return ConfirmarSaida(
      alterado: _dadosAtuais != _dadosIniciais,
      ocupado: _salvando || _escolhendoFoto,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.adicionarPet
                ? 'Adicionar pet'
                : _editando
                ? 'Editar Cliente e Pet'
                : 'Novo Cliente e Pet',
          ),
        ),
        body: AbsorbPointer(
          absorbing: _salvando,
          child: Form(
            key: _formKey,
            autovalidateMode: _tentouSalvar
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.adicionarPet) ...[
                    Text(
                      'Tutor(a): ${widget.cliente!.nome}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    Text(
                      'Dados do Cliente',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    KeyedSubtree(
                      key: _grupoNomeCliente,
                      child: TextFormField(
                        key: const ValueKey('nome_cliente'),
                        controller: _nomeClienteController,
                        maxLength: 120,
                        buildCounter: contadorProximoLimite,
                        decoration: const InputDecoration(
                          labelText: 'Nome do cliente',
                          border: OutlineInputBorder(),
                        ),
                        validator: validarNomeCliente,
                      ),
                    ),
                    const SizedBox(height: 16),
                    KeyedSubtree(
                      key: _grupoTelefone,
                      child: TextFormField(
                        key: const ValueKey('telefone'),
                        controller: _telefoneController,
                        maxLength: 25,
                        buildCounter: contadorProximoLimite,
                        validator: validarTelefone,
                        inputFormatters: [TelefoneInputFormatter()],
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Telefone',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const Divider(height: 32),
                  ],
                  Text(
                    'Dados do Pet',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FotoPet(caminho: caminhoFoto, tamanho: 80),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _salvando || _escolhendoFoto
                              ? null
                              : _escolherFoto,
                          icon: const Icon(Icons.photo_library_outlined),
                          label: Text(
                            caminhoFoto == null
                                ? 'Adicionar foto'
                                : 'Trocar foto',
                          ),
                        ),
                      ),
                      if (caminhoFoto != null)
                        IconButton(
                          tooltip: 'Remover foto',
                          onPressed: _salvando || _escolhendoFoto
                              ? null
                              : () {
                                  setState(() {
                                    _fotoRascunho = null;
                                    _fotoAlterada = true;
                                  });
                                },
                          icon: const Icon(Icons.close),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  KeyedSubtree(
                    key: _grupoNomePet,
                    child: TextFormField(
                      key: const ValueKey('nome_pet'),
                      controller: _nomePetController,
                      maxLength: 120,
                      buildCounter: contadorProximoLimite,
                      decoration: const InputDecoration(
                        labelText: 'Nome do pet',
                        border: OutlineInputBorder(),
                      ),
                      validator: validarNomePet,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _especie,
                    decoration: const InputDecoration(
                      labelText: 'Espécie',
                      border: OutlineInputBorder(),
                    ),
                    items: ['Cachorro', 'Gato', 'Outro']
                        .map(
                          (especie) => DropdownMenuItem(
                            value: especie,
                            child: Text(especie),
                          ),
                        )
                        .toList(),
                    onChanged: (valor) {
                      if (valor != null) {
                        setState(() => _especie = valor);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  KeyedSubtree(
                    key: _grupoRaca,
                    child: CampoRaca(
                      // Uma troca de espécie encerra a lista e a espera anteriores,
                      // mantendo o texto do mesmo controller.
                      key: ValueKey(_especie),
                      controller: _racaController,
                      repository: _especie == 'Gato'
                          ? widget.racasGatosRepository ??
                                RacasRepository.instanciaGatos
                          : widget.racasRepository ?? RacasRepository.instancia,
                      sugerir: _especie == 'Cachorro' || _especie == 'Gato',
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _porte,
                    decoration: const InputDecoration(
                      labelText: 'Porte',
                      border: OutlineInputBorder(),
                    ),
                    items: ['Pequeno', 'Médio', 'Grande']
                        .map(
                          (porte) => DropdownMenuItem(
                            value: porte,
                            child: Text(porte),
                          ),
                        )
                        .toList(),
                    onChanged: (valor) {
                      if (valor != null) {
                        setState(() => _porte = valor);
                      }
                    },
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Informações do atendimento',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  KeyedSubtree(
                    key: _grupoCuidados,
                    child: _campoInformacao(
                      titulo: 'Cuidados e restrições (opcional)',
                      chave: 'cuidados_pet',
                      controller: _cuidadosController,
                    ),
                  ),
                  const SizedBox(height: 16),
                  KeyedSubtree(
                    key: _grupoPreferencias,
                    child: _campoInformacao(
                      titulo: 'Preferências e observações (opcional)',
                      chave: 'preferencias_pet',
                      controller: _preferenciasController,
                    ),
                  ),
                  const SizedBox(height: 24),
                  AcaoComAviso(
                    motivo: _salvando || _escolhendoFoto
                        ? 'Aguarde a operação em andamento.'
                        : motivoGravacaoIndisponivel(repo),
                    onAtualizar: repo.offline && !repo.ocupado
                        ? repo.atualizar
                        : null,
                    child: ElevatedButton(
                      onPressed:
                          _salvando || _escolhendoFoto || !repo.podeGravar
                          ? null
                          : _salvar,
                      child: _salvando && !_confirmandoDuplicado
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : Text(
                              _editando ? 'Salvar Alterações' : 'Salvar',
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
