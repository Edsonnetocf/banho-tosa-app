import '../models/configuracao_agenda.dart';
import '../models/status_agendamento.dart';
import '../models/etapa_atendimento.dart';
import '../utils/horarios_agenda.dart';

import 'package:flutter/foundation.dart';

import '../utils/app_log.dart';
import '../utils/validacoes_cadastro.dart';
import '../utils/informacoes_pet.dart';
import '../models/cliente.dart';
import '../models/pet.dart';
import '../models/agendamento.dart';
import '../models/servico.dart';
import '../models/profissional.dart';
import '../utils/preco.dart';
import 'api_client.dart';
import 'local_store.dart';
import 'fotos_pet_repository.dart';
import 'galeria_pet.dart';

class AppRepository extends ChangeNotifier {
  static final instancia = AppRepository();
  final ApiClient api;
  final PersistenciaLocal local;
  late final FotosPetRepository fotos;
  final GaleriaPet galeria;
  AppRepository({
    ApiClient? api,
    PersistenciaLocal? local,
    FotosPetRepository? fotos,
    GaleriaPet? galeria,
  }) : api = api ?? ApiClient(),
       local = local ?? LocalStore(),
       galeria = galeria ?? GaleriaPetNativa() {
    this.fotos = fotos ?? FotosPetRepository(servidor: this.api.baseUrl);
    this.fotos.addListener(notifyListeners);
  }

  List<Cliente> clientes = const [];
  List<Agendamento> agendamentos = const [];
  List<Servico> servicos = const [];
  List<Profissional> profissionais = const [];
  ConfiguracaoAgenda configuracaoAgenda = const ConfiguracaoAgenda();
  bool possuiDados = false;
  bool ocupado = false;
  bool offline = false;
  String? erro;
  String? aviso;
  DateTime? atualizadoEm;
  Future<void>? _inicializacao;

  DateTime get agoraAgendamento => api.agoraServidor;
  bool get podeGravar => possuiDados && !offline && !ocupado;
  Future<void> iniciar() => _inicializacao ??= atualizar();

  void _aplicar(Map<String, Object?> estado) {
    final novosClientes = (estado['clientes'] as List).map((item) {
      final c = Map<String, Object?>.from(item as Map);
      final pets = (c['pets'] as List)
          .map((p) => Pet.fromMap(Map<String, Object?>.from(p as Map)))
          .toList();
      return Cliente.fromMap(c, pets: pets);
    }).toList();
    final novosAgendamentos = (estado['agendamentos'] as List)
        .map((a) => Agendamento.fromMap(Map<String, Object?>.from(a as Map)))
        .toList();
    final config = ConfiguracaoAgenda.fromMap(
      estado['configuracao_agenda'] == null
          ? null
          : Map<String, Object?>.from(estado['configuracao_agenda'] as Map),
    );
    configuracaoAgenda = config;
    profissionais = List.unmodifiable(
      (estado['profissionais'] as List? ?? const []).map(
        (p) => Profissional.fromMap(Map<String, Object?>.from(p as Map)),
      ),
    );
    servicos = List.unmodifiable(
      estado['servicos'] == null
          ? Servico.doCacheAntigo(
              estado['configuracao_agenda'] as Map<String, Object?>?,
            )
          : (estado['servicos'] as List).map(
              (s) => Servico.fromMap(Map<String, Object?>.from(s as Map)),
            ),
    );
    clientes = List.unmodifiable(novosClientes);
    agendamentos = List.unmodifiable(novosAgendamentos);
    atualizadoEm = DateTime.tryParse(estado['atualizado_em'] as String? ?? '');
    possuiDados = true;
  }

  Future<void> _guardar(Map<String, Object?> estado) async {
    final snapshot = {
      ...estado,
      'atualizado_em': DateTime.now().toIso8601String(),
    };
    _aplicar(snapshot);
    try {
      await local.salvarCache(api.baseUrl, snapshot);
      AppLog.sucesso(
        'CACHE',
        'Cópia dos dados do servidor atualizada no aparelho.',
      );
    } catch (_) {
      aviso = 'Dados confirmados pelo servidor, mas o cache local não pôde ser atualizado.';
      AppLog.aviso(
        'CACHE',
        'Falha ao guardar a cópia local; dados do servidor mantidos em memória.',
      );
    }
  }

  Future<void> atualizar() async {
    if (ocupado) return;
    AppLog.info('API', 'Atualizando clientes e agendamentos.');
    ocupado = true;
    erro = null;
    aviso = null;
    notifyListeners();
    try {
      if (!possuiDados) {
        try {
          final cache = await local.lerCache(api.baseUrl);
          if (cache != null) {
            _aplicar(cache);
            offline = true;
            AppLog.info(
              'CACHE',
              'Cópia local carregada | última atualização: $atualizadoEm.',
            );
          }
        } catch (_) {
          aviso = 'Não foi possível ler o cache local.';
          AppLog.aviso(
            'CACHE',
            'Falha ao ler a cópia local; tentando o servidor.',
          );
        }
      }
      await _guardar(await api.requisitar('GET', '/estado'));
      offline = false;
      AppLog.sucesso(
        'API',
        'Servidor conectado | clientes=${clientes.length} | agendamentos=${agendamentos.length}.',
      );
    } catch (e) {
      offline = true;
      erro = e is StateError
          ? e.message.toString()
          : 'Não foi possível carregar os dados.';
      AppLog.erro(
        'API',
        possuiDados
            ? 'Atualização falhou | usando cópia local somente para consulta.'
            : 'Atualização falhou | nenhum dado disponível para consulta.',
      );
    } finally {
      ocupado = false;
      notifyListeners();
    }
  }

  Future<Map<String, Object?>> _gravar(
    String metodo,
    String caminho, [
    Map<String, Object?>? corpo,
  ]) async => (await _gravarResposta(metodo, caminho, corpo)).dados;

  Future<RespostaApi> _gravarResposta(
    String metodo,
    String caminho, [
    Map<String, Object?>? corpo,
  ]) async {
    if (!podeGravar) {
      AppLog.aviso(
        'API',
        '$metodo $caminho não enviado: gravação indisponível.',
      );
      throw ApiException('Atualize a conexão com o servidor antes de gravar.');
    }
    ocupado = true;
    erro = null;
    aviso = null;
    AppLog.info('API', '$metodo $caminho | enviando operação.');
    notifyListeners();
    try {
      final resposta = await api.requisitarDetalhado(metodo, caminho, corpo);
      await _guardar(resposta.dados);
      AppLog.sucesso(
        'API',
        '$metodo $caminho | operação confirmada pelo servidor.',
      );
      return resposta;
    } on ApiException catch (e) {
      if (e.indisponivel) {
        AppLog.erro(
          'API',
          '$metodo $caminho | falha de comunicação com o servidor.',
        );
      } else {
        AppLog.aviso(
          'API',
          '$metodo $caminho | operação recusada pelo servidor.',
        );
      }
      if (e.indisponivel) {
        offline = true;
        erro = e.message.toString();
      }
      rethrow;
    } finally {
      ocupado = false;
      notifyListeners();
    }
  }

  Future<int?> salvarClienteComPet({
    int? clienteId,
    int? petId,
    required String nomeCliente,
    required String telefone,
    required String nomePet,
    required String especie,
    required String raca,
    required String porte,
    String? cuidados,
    String? preferencias,
    bool confirmarDuplicado = false,
  }) async {
    nomeCliente = limparEspacos(nomeCliente);
    nomePet = limparEspacos(nomePet);
    raca = limparEspacos(raca);
    telefone = limparEspacos(telefone);
    final invalidos = [
      validarNomeCliente(nomeCliente),
      validarNomePet(nomePet),
      validarRaca(raca),
      validarTelefone(telefone),
      validarInformacaoPet(cuidados),
      validarInformacaoPet(preferencias),
    ].whereType<String>();
    if (invalidos.isNotEmpty) throw ApiException(invalidos.first);
    telefone = formatarTelefone(telefone);
    final resposta = await _gravarResposta(
      clienteId == null ? 'POST' : 'PUT',
      clienteId == null ? '/clientes' : '/clientes/$clienteId',
      {
        if (confirmarDuplicado) 'confirmar_duplicado': true,
        'nome': nomeCliente,
        'telefone': telefone,
        'pet': {
          'id': ?petId,
          'nome': nomePet,
          'especie': especie,
          'raca': raca,
          'porte': porte,
          if (cuidados != null) 'cuidados': cuidados.trim(),
          if (preferencias != null) 'preferencias': preferencias.trim(),
        },
      },
    );
    // Location identifica o cadastro criado mesmo se outro cliente for criado
    // simultaneamente. Nomes e posição na lista não identificam um pet.
    final caminhoCriado = Uri.tryParse(resposta.localizacao ?? '')?.path ?? '';
    final novoId = int.tryParse(
      RegExp(r'/clientes/([1-9]\d*)/?$').firstMatch(caminhoCriado)?.group(1) ??
          '',
    );
    final id = clienteId ?? novoId;
    final cliente = clientes.where((c) => c.id == id).firstOrNull;
    if (cliente == null) return null;
    if (petId != null) {
      return cliente.pets.where((p) => p.id == petId).firstOrNull?.id;
    }
    return cliente.pets.length == 1 ? cliente.pets.single.id : null;
  }

  Future<int?> adicionarPet({
    required int clienteId,
    required String nomePet,
    required String especie,
    required String raca,
    required String porte,
    String? cuidados,
    String? preferencias,
    bool confirmarDuplicado = false,
  }) async {
    nomePet = limparEspacos(nomePet);
    raca = limparEspacos(raca);
    final erro =
        validarNomePet(nomePet) ??
        validarRaca(raca) ??
        validarInformacaoPet(cuidados) ??
        validarInformacaoPet(preferencias);
    if (erro != null) throw ApiException(erro);
    final resposta = await _gravarResposta(
      'POST',
      '/clientes/$clienteId/pets',
      {
        'nome': nomePet,
        'especie': especie,
        'raca': raca,
        'porte': porte,
        if (cuidados != null) 'cuidados': cuidados.trim(),
        if (preferencias != null) 'preferencias': preferencias.trim(),
        if (confirmarDuplicado) 'confirmar_duplicado': true,
      },
    );
    final caminho = Uri.tryParse(resposta.localizacao ?? '')?.path ?? '';
    final id = int.tryParse(
      RegExp(r'/clientes/[1-9]\d*/pets/([1-9]\d*)/?$')
              .firstMatch(caminho)
              ?.group(1) ??
          '',
    );
    return clientes
        .where((c) => c.id == clienteId)
        .expand((c) => c.pets)
        .where((p) => p.id == id)
        .firstOrNull
        ?.id;
  }

  Future<void> alterarStatusAgendamento(
    int id,
    StatusAgendamento status, {
    bool confirmarCorrecao = false,
  }) => _gravar('PATCH', '/agendamentos/$id/status', {
    'status': status.codigo,
    if (confirmarCorrecao) 'confirmar_correcao': true,
  });

  Future<void> registrarEtapaAtendimento(int id, EtapaAtendimento etapa) =>
      _gravar('POST', '/agendamentos/$id/atendimento', {
        'evento': etapa.codigo,
      });

  Future<void> desfazerEtapaAtendimento(
    int id,
    EtapaAtendimento etapa,
    RegistroAtendimento registro,
  ) => _gravar('POST', '/agendamentos/$id/atendimento/desfazer', {
    'evento': etapa.codigo,
    'instante_utc': registro.instanteUtc,
    'confirmar_descarte': true,
  });

  Future<void> salvarConfiguracaoAgenda(ConfiguracaoAgenda config) async {
    final erro = config.validar();
    if (erro != null) throw ApiException(erro);
    if (servicos.any(
      (s) => s.ativo && s.duracaoMinutos > config.fechamento - config.abertura,
    )) {
      throw ApiException(
        'Os serviços ativos precisam caber no período de funcionamento. Ajuste suas durações em Serviços.',
      );
    }
    await _gravar('PUT', '/configuracao-agenda', config.toMap());
  }

  Servico servicoDoAgendamento(Agendamento a) =>
      servicos
          .where(
            (s) =>
                a.servicoId != null ? s.id == a.servicoId : s.nome == a.servico,
          )
          .firstOrNull ??
      Servico(
        id: a.servicoId ?? -(a.id ?? 1),
        nome: a.servico,
        duracaoMinutos: a.duracaoMinutos,
        precoCentavos: a.precoCentavos,
        ativo: false,
      );

  Future<void> salvarServico({
    int? id,
    required String nome,
    required int duracaoMinutos,
    int? precoCentavos,
  }) async {
    nome = limparEspacos(nome);
    final erro =
        validarNomeServico(nome) ??
        validarDuracaoServico(
          '$duracaoMinutos',
          configuracaoAgenda.fechamento - configuracaoAgenda.abertura,
        );
    if (erro != null) throw ApiException(erro);
    if (precoCentavos != null &&
        (precoCentavos < 0 || precoCentavos > maiorPrecoCentavos)) {
      throw ApiException('Informe um preço válido em centavos.');
    }
    await _gravar(
      id == null ? 'POST' : 'PUT',
      id == null ? '/servicos' : '/servicos/$id',
      {
        'nome': nome,
        'duracao_minutos': duracaoMinutos,
        'preco_centavos': precoCentavos,
      },
    );
  }

  Future<void> alterarServicoAtivo(int id, bool ativo) =>
      _gravar('PATCH', '/servicos/$id/ativo', {'ativo': ativo});

  String nomeProfissional(Agendamento a) => a.profissionalId == null
      ? 'Sem profissional definido'
      : profissionais
                .where((p) => p.id == a.profissionalId)
                .firstOrNull
                ?.nome ??
            a.profissionalNome ??
            'Profissional indisponível';

  Future<void> salvarProfissional({int? id, required String nome}) async {
    nome = limparEspacos(nome);
    final erro = validarNomeProfissional(nome);
    if (erro != null) throw ApiException(erro);
    await _gravar(
      id == null ? 'POST' : 'PUT',
      id == null ? '/profissionais' : '/profissionais/$id',
      {'nome': nome},
    );
  }

  Future<void> alterarProfissionalAtivo(int id, bool ativo) =>
      _gravar('PATCH', '/profissionais/$id/ativo', {'ativo': ativo});

  Future<void> excluirCliente(int id) async {
    final ids = clientes
        .where((c) => c.id == id)
        .expand((c) => c.pets)
        .map((p) => p.id)
        .whereType<int>()
        .toList();
    await _gravar('DELETE', '/clientes/$id');
    // A falha de limpeza local não desfaz a exclusão confirmada pela API.
    for (final petId in ids) {
      try {
        await fotos.removerFoto(petId);
      } catch (_) {
        AppLog.aviso(
          'FOTOS',
          'Cadastro excluído; limpeza de foto local pendente.',
        );
      }
    }
  }

  Future<void> excluirAgendamento(int id) async {
    await _gravar('DELETE', '/agendamentos/$id');
  }

  Future<void> salvarAgendamento({
    int? id,
    required int petId,
    required DateTime dataHora,
    required String servico,
    int? servicoId,
    int? profissionalId,
    String? observacoes,
  }) async {
    final erroObservacoes = validarTextoMultilinha(observacoes);
    if (erroObservacoes != null) throw ApiException(erroObservacoes);
    final minuto = DateTime(
      dataHora.year,
      dataHora.month,
      dataHora.day,
      dataHora.hour,
      dataHora.minute,
    );
    if (id == null && horarioNoPassado(minuto, agoraAgendamento)) {
      AppLog.aviso('AGENDA', 'Novo agendamento não enviado: horário passado.');
      throw ApiException(
        'Escolha uma data e horário futuros.',
        codigo: 'AGENDAMENTO_PASSADO',
      );
    }
    final anterior = agendamentos.where((a) => a.id == id).firstOrNull;
    profissionalId ??= anterior?.profissionalId;
    final profissional = profissionais
        .where((p) => p.id == profissionalId)
        .firstOrNull;
    if (profissionalId == null
        ? anterior == null || anterior.profissionalId != null
        : profissional == null ||
              (!profissional.ativo &&
                  anterior?.profissionalId != profissionalId)) {
      throw ApiException('Selecione um profissional ativo.');
    }
    final selecionado = servicoId != null
        ? servicos.where((s) => s.id == servicoId).firstOrNull
        : anterior?.servico == servico
        ? servicoDoAgendamento(anterior!)
        : servicos.where((s) => s.nome == servico).firstOrNull;
    if (selecionado == null ||
        (!selecionado.ativo && !mantemServico(selecionado, anterior))) {
      throw ApiException('Selecione um serviço ativo.');
    }
    if (id == null || anterior != null) {
      final erroHorario = erroHorarioAgenda(
        inicio: minuto,
        servico: selecionado,
        config: configuracaoAgenda,
        agendamentos: agendamentos,
        agora: agoraAgendamento,
        anterior: anterior,
        profissionalId: profissionalId,
        petId: petId,
      );
      if (erroHorario != null) throw ApiException(erroHorario);
    }
    await _gravar(
      id == null ? 'POST' : 'PUT',
      id == null ? '/agendamentos' : '/agendamentos/$id',
      {
        'pet_id': petId,
        'data_hora': minuto.toIso8601String(),
        'servico': servico,
        'servico_id': selecionado.id,
        'profissional_id': profissionalId,
        if (observacoes != null) 'observacoes': observacoes.trim(),
      },
    );
  }

  Future<Map<String, Object?>> importarLegado() async {
    AppLog.info('IMPORTACAO', 'Iniciando importação dos dados antigos.');
    final dados = await local.lerLegado();
    if ((dados['clientes'] as List).isEmpty) {
      AppLog.aviso(
        'IMPORTACAO',
        'Nenhum cadastro antigo disponível neste aparelho.',
      );
      throw ApiException('Não há cadastros da Etapa 4 neste dispositivo.');
    }
    final origem = await local.origem();
    final resposta = await _gravar('POST', '/importacoes', {
      ...dados,
      'origem': origem,
    });
    final resultado = Map<String, Object?>.from(resposta['importacao'] as Map);
    AppLog.sucesso(
      'IMPORTACAO',
      'Concluída | clientes=${resultado['clientes']} | pets=${resultado['pets']} | agendamentos=${resultado['agendamentos']} | repetida=${resultado['repetida'] == true}.',
    );
    return resultado;
  }

  Future<void> fechar() async {
    api.close();
    await local.fechar();
    await fotos.fechar();
  }

  @override
  void dispose() {
    fotos.removeListener(notifyListeners);
    fotos.dispose();
    super.dispose();
  }
}
