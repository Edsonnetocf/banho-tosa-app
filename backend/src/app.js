import { ErroHttp } from './erros.js';
import { lerConfiguracao, validarConfiguracao, conferirIntervalo, statusAgendamento } from './agenda.js';
import { registrarImportacao } from "./importacao.js";
import express from "express";
import { listarServicos, validarServico, conferirDuracao, resolverServico } from './servicos.js';
import { listarProfissionais, validarProfissional, conferirProfissional } from './profissionais.js';
import { registrarEtapa, desfazerEtapa, alterarStatus } from './atendimento.js';
import { limparEspacos, erroNomeCliente, erroNomePet, erroTelefone, erroRaca,
  formatarTelefone, chaveNome, horarioComercial } from "./validacoes.js";

import {
  executarTransacao,
  listarClientes,
  consultarEstado,
} from "./database.js";

// Validações compartilhadas.
function validarObjeto(valor, campo) {
  if (
    valor === null ||
    typeof valor !== "object" ||
    Array.isArray(valor)
  ) {
    throw new ErroHttp(
      400,
      `${campo}: informe um objeto JSON válido.`
    );
  }

  return valor;
}

function validarTexto(
  valor,
  campo,
  opcional = false,
  limite = 120
) {
  if (typeof valor !== "string") {
    throw new ErroHttp(400, `${campo}: informe um texto.`);
  }

  const texto = limparEspacos(valor);

  if (!opcional && texto.length === 0) {
    throw new ErroHttp(
      400,
      `${campo}: preenchimento obrigatório.`
    );
  }

  if (texto.length > limite) {
    throw new ErroHttp(
      400,
      `${campo}: utilize no máximo ${limite} caracteres.`
    );
  }

  return texto;
}

function validarOpcao(valor, campo, opcoes) {
  if (!opcoes.includes(valor)) {
    throw new ErroHttp(400, `${campo}: opção inválida.`);
  }

  return valor;
}

function validarIdentificador(valor) {
  const identificador = Number(valor);

  if (
    !["string", "number"].includes(typeof valor) ||
    !/^[1-9]\d*$/.test(String(valor)) ||
    !Number.isSafeInteger(identificador)
  ) {
    throw new ErroHttp(400, "Identificador inválido.");
  }

  return identificador;
}

// Validações reutilizadas pelo formulário e pela importação.
function validarCliente(corpo) {
  const dados = validarObjeto(corpo, "Cliente");
  const nome = validarTexto(dados.nome, "Nome do cliente");
  const telefone = validarTexto(dados.telefone, "Telefone", true, 25);
  const erroNome = erroNomeCliente(nome);
  if (erroNome) throw new ErroHttp(400, `Nome do cliente: ${erroNome}`);
  const erroFone = erroTelefone(telefone);
  if (erroFone) throw new ErroHttp(400, `Telefone: ${erroFone}`);
  return { nome, telefone: formatarTelefone(telefone) };
}

// Texto livre: preserva espaços internos, pontuação e quebras de linha.
const caracteres = new Intl.Segmenter('pt-BR', { granularity: 'grapheme' });
function validarTextoMultilinha(valor, campo) {
  // Omitido é diferente de vazio nas atualizações feitas por versões antigas.
  if (valor === undefined) return undefined;
  if (typeof valor !== 'string') throw new ErroHttp(400, `${campo}: informe um texto.`);
  const texto = valor.trim();
  if (Array.from(caracteres.segment(texto)).length > 500) {
    throw new ErroHttp(400, `${campo}: utilize no máximo 500 caracteres.`);
  }
  return texto;
}

function validarPet(corpo) {
  const pet = validarObjeto(corpo, "Pet");
  const nome = validarTexto(pet.nome, "Nome do pet");
  const raca = validarTexto(pet.raca, "Raça", true);
  const erroNome = erroNomePet(nome), erroDaRaca = erroRaca(raca);
  if (erroNome) throw new ErroHttp(400, erroNome);
  if (erroDaRaca) throw new ErroHttp(400, erroDaRaca);
  return {
    nome,
    especie: validarOpcao(pet.especie, "Espécie", ["Cachorro", "Gato", "Outro"]),
    raca,
    porte: validarOpcao(pet.porte, "Porte", ["Pequeno", "Médio", "Grande"]),
    cuidados: validarTextoMultilinha(pet.cuidados, 'Cuidados e restrições'),
    preferencias: validarTextoMultilinha(pet.preferencias, 'Preferências e observações'),
  };
}

function validarCadastro(corpo) {
  const dados = validarObjeto(corpo, "Cadastro");
  if (dados.confirmar_duplicado !== undefined && typeof dados.confirmar_duplicado !== 'boolean') {
    throw new ErroHttp(400, 'Confirmação de duplicidade inválida.');
  }
  return { ...validarCliente(dados), pet: validarPet(dados.pet),
    confirmar_duplicado: dados.confirmar_duplicado === true };
}

function avisarDuplicado(db, dados, petIdAtual = null) {
  if (!dados.telefone || dados.confirmar_duplicado) return;
  const telefone = dados.telefone.replace(/\D/g, '');
  const nome = chaveNome(dados.pet.nome);
  const possivel = db.prepare(`SELECT c.telefone, p.nome FROM pets p
    INNER JOIN clientes c ON c.id = p.cliente_id WHERE p.id != ?`).all(petIdAtual ?? -1)
    .some(p => p.telefone.replace(/\D/g, '') === telefone && chaveNome(p.nome) === nome);
  if (possivel) throw new ErroHttp(409,
    'Já existe um cadastro com este telefone e um pet com o mesmo nome.', 'CADASTRO_DUPLICADO');
}

// Valida os dados do agendamento.
function validarAgendamento(corpo) {
  const dados = validarObjeto(corpo, "Agendamento");

  const petId = validarIdentificador(dados.pet_id);

  const servicoId = dados.servico_id == null ? null : validarIdentificador(dados.servico_id);
  const servico = dados.servico === undefined && servicoId !== null ? null
    : validarTexto(dados.servico, 'Serviço');

  const dataHoraInformada = validarTexto(
    dados.data_hora,
    "Data e horário",
    false,
    23
  );

  // Aceita horário com precisão de minuto, sem indicação de fuso.
  const formatoValido =
    /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:00(\.000)?)?$/;

  if (!formatoValido.test(dataHoraInformada)) {
    throw new ErroHttp(
      400,
      "Data e horário inválidos. Use AAAA-MM-DDTHH:mm:00.000, sem fuso horário."
    );
  }

  const minuto = dataHoraInformada.slice(0, 16);

  // O Z é usado somente para validar os componentes da data.
  // O horário armazenado permanece sem fuso.
  const data = new Date(`${minuto}:00.000Z`);

  if (
    Number.isNaN(data.getTime()) ||
    data.toISOString().slice(0, 16) !== minuto ||
    data.getUTCFullYear() < 2020 ||
    data.getUTCFullYear() > 2100
  ) {
    throw new ErroHttp(
      400,
      "Informe uma data real entre os anos de 2020 e 2100."
    );
  }

  return {
    pet_id: petId,
    data_hora: `${minuto}:00.000`,
    servico,
    servico_id: servicoId,
    profissional_id: dados.profissional_id === undefined ? undefined
      : dados.profissional_id === null ? null : validarIdentificador(dados.profissional_id),
    observacoes: validarTextoMultilinha(dados.observacoes, 'Observações do atendimento'),
  };
}

// Cria ou atualiza um agendamento dentro de uma transação.
function gravarAgendamento(db, dados, agendamentoId = null) {
  return executarTransacao(db, () => {
    const anterior = agendamentoId == null ? null
      : db.prepare('SELECT * FROM agendamentos WHERE id = ?').get(agendamentoId);
    if (agendamentoId != null && !anterior) throw new ErroHttp(404, 'Agendamento não encontrado.');
    if (!db.prepare('SELECT id FROM pets WHERE id = ?').get(dados.pet_id)) {
      throw new ErroHttp(404, 'Pet não encontrado.');
    }
    const servico = resolverServico(db, dados, anterior);
    const manteveServico = anterior?.servico_id === servico.id;
    const nome = manteveServico ? anterior.servico : servico.nome;
    const duracao = manteveServico ? anterior.duracao_minutos : servico.duracao_minutos;
    const preco = manteveServico ? anterior.preco_centavos : servico.preco_centavos;
    const profissionalId = conferirProfissional(db, dados.profissional_id, anterior);
    const mudouHorario = !anterior || anterior.data_hora !== dados.data_hora || !manteveServico;
    const mudou = mudouHorario || anterior.pet_id !== dados.pet_id || anterior.profissional_id !== profissionalId;
    if (mudou) conferirIntervalo(db, { ...dados, profissional_id: profissionalId,
      duracao_minutos: duracao, status: anterior?.status ?? 'agendado' }, agendamentoId ?? -1, mudouHorario);
    if (anterior) {
      db.prepare('UPDATE agendamentos SET pet_id = ?, data_hora = ?, servico = ?, duracao_minutos = ?, servico_id = ?, preco_centavos = ?, profissional_id = ?, observacoes = COALESCE(?, observacoes) WHERE id = ?')
        .run(dados.pet_id, dados.data_hora, nome, duracao, servico.id, preco, profissionalId, dados.observacoes ?? null, agendamentoId);
      return agendamentoId;
    }
    return Number(db.prepare('INSERT INTO agendamentos(pet_id, data_hora, servico, duracao_minutos, servico_id, preco_centavos, profissional_id, observacoes, acompanhamento) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1)')
      .run(dados.pet_id, dados.data_hora, nome, duracao, servico.id, preco, profissionalId, dados.observacoes ?? '').lastInsertRowid);
  });
}

// Configuração da aplicação e dos endpoints.
export function criarApp(db, { agora = () => new Date(), fusoHorario = 'America/Sao_Paulo' } = {}) {
  const app = express();

  app.disable("x-powered-by");

  app.use(express.json({ limit: "2mb" }));

  app.use((req, res, next) => {
    res.set("Cache-Control", "no-store");
    res.set("X-Servidor-Agora", horarioComercial(agora(), fusoHorario));

    if (
      ["POST", "PUT", "PATCH"].includes(req.method) &&
      !req.is("application/json")
    ) {
      return next(
        new ErroHttp(
          415,
          "Use Content-Type: application/json."
        )
      );
    }

    next();
  });

  // Verifica o funcionamento da API e a conexão com o banco.
  app.get("/api/health", (req, res) => {
    db.prepare("SELECT 1").get();

    res.status(200).json({
      status: "ok",
      mensagem: "Backend do Banho & Tosa App funcionando!",
    });
  });

  // Consulta os dados relacionados em uma única resposta.
  app.get("/api/estado", (req, res) => {
    res.status(200).json(consultarEstado(db, fusoHorario));
  });

  app.put('/api/configuracao-agenda', (req, res) => {
    const config = validarConfiguracao(req.body);
    executarTransacao(db, () => {
      for (const s of listarServicos(db).filter(s => s.ativo)) conferirDuracao(s.duracao_minutos, config);
      db.prepare('UPDATE configuracao_agenda SET dados = ? WHERE id = 1').run(JSON.stringify(config));
    });
    res.json(consultarEstado(db, fusoHorario));
  });

  app.get('/api/servicos', (req, res) => res.json(listarServicos(db)));
  app.get('/api/profissionais', (req, res) => res.json(listarProfissionais(db)));
  app.post('/api/profissionais', (req, res) => {
    const id = executarTransacao(db, () => {
      const p = validarProfissional(db, req.body);
      return Number(db.prepare('INSERT INTO profissionais(nome, nome_chave) VALUES (?, ?)')
        .run(p.nome, p.nome_chave).lastInsertRowid);
    });
    res.status(201).location(`/api/profissionais/${id}`).json(consultarEstado(db, fusoHorario));
  });
  app.put('/api/profissionais/:id', (req, res) => {
    const id = validarIdentificador(req.params.id);
    executarTransacao(db, () => {
      if (!db.prepare('SELECT id FROM profissionais WHERE id = ?').get(id)) throw new ErroHttp(404, 'Profissional não encontrado.');
      const p = validarProfissional(db, req.body, id);
      db.prepare('UPDATE profissionais SET nome = ?, nome_chave = ? WHERE id = ?').run(p.nome, p.nome_chave, id);
    });
    res.json(consultarEstado(db, fusoHorario));
  });
  app.patch('/api/profissionais/:id/ativo', (req, res) => {
    const id = validarIdentificador(req.params.id);
    const dados = validarObjeto(req.body, 'Profissional');
    if (typeof dados.ativo !== 'boolean') throw new ErroHttp(400, 'Informe ativo como verdadeiro ou falso.');
    executarTransacao(db, () => {
      if (!db.prepare('SELECT id FROM profissionais WHERE id = ?').get(id)) throw new ErroHttp(404, 'Profissional não encontrado.');
      db.prepare('UPDATE profissionais SET ativo = ? WHERE id = ?').run(Number(dados.ativo), id);
    });
    res.json(consultarEstado(db, fusoHorario));
  });
  app.post('/api/servicos', (req, res) => {
    const id = executarTransacao(db, () => {
      const s = validarServico(db, req.body, lerConfiguracao(db));
      return Number(db.prepare('INSERT INTO servicos(nome, nome_chave, duracao_minutos, preco_centavos) VALUES (?, ?, ?, ?)')
        .run(s.nome, s.nome_chave, s.duracao_minutos, s.preco_centavos).lastInsertRowid);
    });
    res.status(201).location(`/api/servicos/${id}`).json(consultarEstado(db, fusoHorario));
  });
  app.put('/api/servicos/:id', (req, res) => {
    const id = validarIdentificador(req.params.id);
    executarTransacao(db, () => {
      if (!db.prepare('SELECT id FROM servicos WHERE id = ?').get(id)) throw new ErroHttp(404, 'Serviço não encontrado.');
      const s = validarServico(db, req.body, lerConfiguracao(db), id);
      db.prepare('UPDATE servicos SET nome = ?, nome_chave = ?, duracao_minutos = ?, preco_centavos = ? WHERE id = ?')
        .run(s.nome, s.nome_chave, s.duracao_minutos, s.preco_centavos, id);
    });
    res.json(consultarEstado(db, fusoHorario));
  });
  app.patch('/api/servicos/:id/ativo', (req, res) => {
    const id = validarIdentificador(req.params.id);
    const dados = validarObjeto(req.body, 'Serviço');
    if (typeof dados.ativo !== 'boolean') throw new ErroHttp(400, 'Informe ativo como verdadeiro ou falso.');
    executarTransacao(db, () => {
      const s = db.prepare('SELECT * FROM servicos WHERE id = ?').get(id);
      if (!s) throw new ErroHttp(404, 'Serviço não encontrado.');
      if (dados.ativo) conferirDuracao(s.duracao_minutos, lerConfiguracao(db));
      db.prepare('UPDATE servicos SET ativo = ? WHERE id = ?').run(Number(dados.ativo), id);
    });
    res.json(consultarEstado(db, fusoHorario));
  });

  // Adiciona um pet ao tutor existente, sem reenviar nem alterar seus dados.
  app.post('/api/clientes/:id/pets', (req, res) => {
    const clienteId = validarIdentificador(req.params.id);
    const corpo = validarObjeto(req.body, 'Pet');
    const pet = validarPet(corpo);
    if (corpo.confirmar_duplicado !== undefined && typeof corpo.confirmar_duplicado !== 'boolean') {
      throw new ErroHttp(400, 'Confirmação de duplicidade inválida.');
    }
    const petId = executarTransacao(db, () => {
      const cliente = db.prepare('SELECT telefone FROM clientes WHERE id = ?').get(clienteId);
      if (!cliente) throw new ErroHttp(404, 'Cliente não encontrado.');
      avisarDuplicado(db, { ...cliente, pet, confirmar_duplicado: corpo.confirmar_duplicado === true });
      return Number(db.prepare('INSERT INTO pets(cliente_id, nome, especie, raca, porte, cuidados, preferencias) VALUES (?, ?, ?, ?, ?, ?, ?)')
        .run(clienteId, pet.nome, pet.especie, pet.raca, pet.porte, pet.cuidados ?? '', pet.preferencias ?? '').lastInsertRowid);
    });
    res.status(201).location(`/api/clientes/${clienteId}/pets/${petId}`).json(consultarEstado(db, fusoHorario));
  });

  // Lista os clientes com seus respectivos pets.
  app.get("/api/clientes", (req, res) => {
    res.status(200).json(listarClientes(db));
  });

  // Consulta um cliente pelo identificador.
  app.get("/api/clientes/:id", (req, res) => {
    const clienteId = validarIdentificador(req.params.id);

    const cliente = listarClientes(db).find(
      (item) => item.id === clienteId
    );

    if (!cliente) {
      throw new ErroHttp(404, "Cliente não encontrado.");
    }

    res.status(200).json(cliente);
  });

  // Cadastra cliente e pet juntos.
  app.post("/api/clientes", (req, res) => {
    const dados = validarCadastro(req.body);

    const clienteId = executarTransacao(db, () => {
      avisarDuplicado(db, dados);
      const resultadoCliente = db.prepare(`
        INSERT INTO clientes (nome, telefone)
        VALUES (?, ?)
      `).run(
        dados.nome,
        dados.telefone
      );

      const novoClienteId = Number(
        resultadoCliente.lastInsertRowid
      );

      db.prepare(`
        INSERT INTO pets (
          cliente_id,
          nome,
          especie,
          raca,
          porte,
          cuidados,
          preferencias
        )
        VALUES (?, ?, ?, ?, ?, ?, ?)
      `).run(
        novoClienteId,
        dados.pet.nome,
        dados.pet.especie,
        dados.pet.raca,
        dados.pet.porte,
        dados.pet.cuidados ?? '',
        dados.pet.preferencias ?? ''
      );

      return novoClienteId;
    });

    res
      .status(201)
      .location(`/api/clientes/${clienteId}`)
      .json(consultarEstado(db, fusoHorario));
  });

  // Atualiza o cliente e um dos seus pets.
  app.put("/api/clientes/:id", (req, res) => {
    const clienteId = validarIdentificador(req.params.id);
    const dados = validarCadastro(req.body);
    const petId = req.body.pet.id == null ? null : validarIdentificador(req.body.pet.id);

    executarTransacao(db, () => {
      const cliente = db.prepare(`
        SELECT id
        FROM clientes
        WHERE id = ?
      `).get(clienteId);

      if (!cliente) {
        throw new ErroHttp(404, "Cliente não encontrado.");
      }

      if (petId !== null) {
        const pet = db.prepare(`
          SELECT id, cliente_id
          FROM pets
          WHERE id = ?
        `).get(petId);

        if (!pet) {
          throw new ErroHttp(404, "Pet não encontrado.");
        }

        if (pet.cliente_id !== clienteId) {
          throw new ErroHttp(
            400,
            "O pet informado não pertence a este cliente."
          );
        }

      }

      avisarDuplicado(db, dados, petId);
      db.prepare(`
        UPDATE clientes
        SET nome = ?, telefone = ?
        WHERE id = ?
      `).run(
        dados.nome,
        dados.telefone,
        clienteId
      );

      if (petId === null) {
        db.prepare(`INSERT INTO pets(cliente_id, nome, especie, raca, porte, cuidados, preferencias)
          VALUES (?, ?, ?, ?, ?, ?, ?)`).run(clienteId, dados.pet.nome,
            dados.pet.especie, dados.pet.raca, dados.pet.porte,
            dados.pet.cuidados ?? '', dados.pet.preferencias ?? '');
      } else {
        db.prepare(`
          UPDATE pets
          SET
            nome = ?,
            especie = ?,
            raca = ?,
            porte = ?,
            cuidados = COALESCE(?, cuidados),
            preferencias = COALESCE(?, preferencias)
          WHERE id = ? AND cliente_id = ?
        `).run(
          dados.pet.nome,
          dados.pet.especie,
          dados.pet.raca,
          dados.pet.porte,
          dados.pet.cuidados ?? null,
          dados.pet.preferencias ?? null,
          petId,
          clienteId
        );
      }
    });

    res.status(200).json(consultarEstado(db, fusoHorario));
  });

  // Exclui o cliente e seus pets quando não existem agendamentos.
  app.delete("/api/clientes/:id", (req, res) => {
    const clienteId = validarIdentificador(req.params.id);

    executarTransacao(db, () => {
      const cliente = db.prepare(`
        SELECT id
        FROM clientes
        WHERE id = ?
      `).get(clienteId);

      if (!cliente) {
        throw new ErroHttp(404, "Cliente não encontrado.");
      }

      const agendamento = db.prepare(`
        SELECT a.id
        FROM agendamentos a
        INNER JOIN pets p ON p.id = a.pet_id
        WHERE p.cliente_id = ?
        LIMIT 1
      `).get(clienteId);

      if (agendamento) {
        throw new ErroHttp(
          409,
          "Exclua os agendamentos deste cliente antes de removê-lo."
        );
      }

      // Os pets são excluídos pelo ON DELETE CASCADE do banco.
      db.prepare(`
        DELETE FROM clientes
        WHERE id = ?
      `).run(clienteId);
    });

    res.status(200).json(consultarEstado(db, fusoHorario));
  });

  // Lista os agendamentos com os nomes do cliente e do pet.
  app.get("/api/agendamentos", (req, res) => {
    res.status(200).json(consultarEstado(db, fusoHorario).agendamentos);
  });

  // Consulta um agendamento pelo identificador.
  app.get("/api/agendamentos/:id", (req, res) => {
    const agendamentoId = validarIdentificador(
      req.params.id
    );

    const agendamento = consultarEstado(db, fusoHorario).agendamentos.find(
      (item) => item.id === agendamentoId
    );

    if (!agendamento) {
      throw new ErroHttp(
        404,
        "Agendamento não encontrado."
      );
    }

    res.status(200).json(agendamento);
  });

  // Cria um agendamento.
  app.post("/api/agendamentos", (req, res) => {
    const dados = validarAgendamento(req.body);
    if (dados.data_hora < horarioComercial(agora(), fusoHorario)) {
      throw new ErroHttp(400, 'Escolha uma data e horário futuros.', 'AGENDAMENTO_PASSADO');
    }

    const agendamentoId = gravarAgendamento(db, dados);

    res
      .status(201)
      .location(`/api/agendamentos/${agendamentoId}`)
      .json(consultarEstado(db, fusoHorario));
  });

  // Atualiza um agendamento.
  app.put("/api/agendamentos/:id", (req, res) => {
    const agendamentoId = validarIdentificador(
      req.params.id
    );

    const dados = validarAgendamento(req.body);

    gravarAgendamento(db, dados, agendamentoId);

    res.status(200).json(consultarEstado(db, fusoHorario));
  });

  app.patch('/api/agendamentos/:id/status', (req, res) => {
    const id = validarIdentificador(req.params.id);
    const corpo = validarObjeto(req.body, 'Status');
    const status = validarOpcao(corpo.status, 'Status', statusAgendamento);
    if (corpo.confirmar_correcao !== undefined && typeof corpo.confirmar_correcao !== 'boolean') throw new ErroHttp(400, 'Confirmação de correção inválida.');
    executarTransacao(db, () => alterarStatus(db, id, status, corpo));
    res.json(consultarEstado(db, fusoHorario));
  });

  app.post('/api/agendamentos/:id/atendimento', (req, res) => {
    const id = validarIdentificador(req.params.id);
    const corpo = validarObjeto(req.body, 'Atendimento');
    executarTransacao(db, () => registrarEtapa(db, id, corpo.evento, agora()));
    res.json(consultarEstado(db, fusoHorario));
  });
  app.post('/api/agendamentos/:id/atendimento/desfazer', (req, res) => {
    const id = validarIdentificador(req.params.id);
    const corpo = validarObjeto(req.body, 'Correção do atendimento');
    executarTransacao(db, () => desfazerEtapa(db, id, corpo));
    res.json(consultarEstado(db, fusoHorario));
  });

  // Exclui um agendamento.
  app.delete("/api/agendamentos/:id", (req, res) => {
    const agendamentoId = validarIdentificador(
      req.params.id
    );

    executarTransacao(db, () => {
      const agendamento = db.prepare(`
        SELECT id
        FROM agendamentos
        WHERE id = ?
      `).get(agendamentoId);

      if (!agendamento) {
        throw new ErroHttp(
          404,
          "Agendamento não encontrado."
        );
      }

      db.prepare(`
        DELETE FROM agendamentos
        WHERE id = ?
      `).run(agendamentoId);
    });

    res.status(200).json(consultarEstado(db, fusoHorario));
  });

  registrarImportacao(app, db, {
    ErroHttp, validarObjeto, validarCliente, validarPet, validarAgendamento,
    validarIdentificador, executarTransacao, consultarEstado,
  });

  // Trata endereços inexistentes.
  app.use((req, res) => {
    res.status(404).json({
      mensagem: "Endpoint não encontrado.",
    });
  });

  // Trata erros sem enviar detalhes internos do banco ao cliente.
  app.use((erro, req, res, next) => {
    if (erro.type === "entity.parse.failed") {
      return res.status(400).json({
        mensagem: "JSON malformado.",
      });
    }

    if (erro.type === "entity.too.large") {
      return res.status(413).json({
        mensagem: "A requisição excede o limite de 2 MB.",
      });
    }

    if (erro instanceof ErroHttp) {
      return res.status(erro.status).json({
        mensagem: erro.message,
        codigo: erro.codigo,
      });
    }

    console.error("Erro interno:", erro.message);

    res.status(500).json({
      mensagem: "Erro interno no servidor. Tente novamente mais tarde.",
    });
  });

  return app;
}
