# Banho & Tosa App

Aplicativo da disciplina Tecnologia de Construção de Software II (CMP2305), desenvolvido com Flutter e Dart para organizar clientes, pets e agendamentos de um petshop. A aplicação reduz a organização manual dos atendimentos e impede sobreposição para o mesmo profissional ou pet.

A Etapa 6 integra o Wikidata ao campo Raça, com autocomplete em português, cache local e diagnóstico por logs. O contrato HTTP, os estados e o roteiro de apresentação estão na [documentação da Etapa 6](docs/etapa-06.md).

A Etapa 7 adiciona fotos de pets pela galeria, armazenamento privado no aparelho e estado compartilhado entre cadastro, detalhes e Agenda. O funcionamento e o roteiro de testes estão na [documentação da Etapa 7](docs/etapa-07.md).

## Tecnologias e arquitetura

- Flutter, Dart e Material 3: interface, navegação e validação dos formulários.
- Pacote `http`: comunicação assíncrona HTTP/JSON.
- Node.js e Express: API e regras de negócio.
- SQLite nativo do Node (`node:sqlite`): dados persistentes do servidor.
- SQLite com `sqflite`: cache de consulta no Android e preservação dos dados da Etapa 4.

O servidor é a fonte dos dados graváveis. O aplicativo recebe um estado completo de clientes, pets e agendamentos, atualiza as duas abas e guarda uma cópia local. Sem conexão, essa cópia permite somente consulta. Não existe fila de gravações offline.

O banco antigo `banho_tosa.db` permanece preservado. A importação para o servidor é iniciada pelo usuário e ocorre em uma transação, com remapeamento de IDs e controle de repetição. Veja [a documentação da Etapa 5](docs/etapa-05.md).

## Segurança, testes e qualidade — Etapa 8

A [documentação da Etapa 8](docs/etapa-08.md) distingue as evidências existentes no commit `4482e9a` das melhorias desta entrega. Ela contém o inventário dos dados, as regras de rede e backup, os módulos testados, os resultados e as limitações da medição. O [relatório de cobertura registrado](docs/etapa-08-cobertura.json) identifica todos os arquivos da biblioteca Flutter.

O Wikidata usa HTTPS. A conexão com o backend exige HTTPS, com exceção de **HTTP em debug** para `localhost`, loopback (`127.0.0.0/8` e `::1`) e IPv4 privado (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`). Isso preserva `10.0.2.2:3000` no emulador e o teste em aparelho físico com o IPv4 local do computador. Nomes arbitrários da LAN, credenciais na URL, consulta/fragmento na URL base e redirecionamentos automáticos são recusados. Profile/release exigem HTTPS mesmo para destinos locais. A validação normal dos certificados permanece ativa.

A API é acadêmica, **sem autenticação** e sem isolamento por usuário: deve permanecer em ambiente controlado. Não existem tokens ou chaves de serviços utilizados pelo aplicativo. `API_BASE_URL` é configuração pública, não um segredo. O app não envia dados de tutores/pets ao Wikidata. Logs de desenvolvimento não incluem corpos HTTP ou cadastros, e são desativados fora de debug.

Cache SQLite e fotos ficam no armazenamento privado do app, **sem criptografia implementada pelo aplicativo**. As regras Android desta etapa impedem backup automático e transferência gerenciada dos dados privados. Elas não apagam os arquivos já existentes no aparelho, o banco do servidor ou os originais da galeria, nem removem cópias antigas eventualmente mantidas pelo sistema. Fotos, cache e identidade de importação não devem ser considerados recuperáveis por backup automático após reinstalar ou trocar de aparelho.

O critério operacional adotado é **cobertura de linhas da biblioteca Flutter, mínimo de 70%**, pois o enunciado não especifica a métrica. Dentro de `src`, com as dependências existentes disponíveis:

```powershell
$env:FLUTTER_WINDOWS='false'
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub --coverage
dart run tool/verificar_cobertura.dart --minimo=70 --json=build/qualidade/cobertura.json
```

A ferramenta informa numerador, denominador e inventário, e retorna código 1 para cobertura insuficiente, relatório inconsistente ou inventário incompleto. Módulos legados sem testes continuam no denominador; não foram movidos ou excluídos para elevar o percentual. O enum exclusivamente declarativo é identificado separadamente e seu conteúdo é conferido. Testes de ferramentas, código nativo, SDK, dependências e backend não são somados à métrica da biblioteca do app.

**Testes Android:** use sempre `--no-uninstall`. Neste SDK, `flutter test` desinstala o app por padrão ao encerrar integrações, inclusive após falhas de build. A opção preserva a instalação e seus dados; o alvo de testes ainda substitui temporariamente o executável. Use somente testes com armazenamento temporário e, depois, reabra o app normal com `flutter run`.

## Estrutura

```text
backend/           API Express e testes Node
src/               Projeto Flutter
src/test/          Testes unitários e de interface
src/integration_test/  Teste integrado Android
docs/             Documentação das etapas
```

## Pré-requisitos

- Node.js 24.14 ou superior, com npm.
- Flutter compatível com Dart 3.13.1 ou superior.
- Android SDK e emulador Android, ou aparelho Android conectado.
- Ambiente validado durante o desenvolvimento: Windows, Node 24.14.0, Flutter 3.47.7 e Dart 3.13.5.

Execute `flutter doctor` para conferir o ambiente. O aviso `ExperimentalWarning` de SQLite no Node 24.14, isoladamente, não impede a execução.

## Executar o backend

No PowerShell, entre na pasta `backend` do repositório. No ambiente original:

```powershell
Set-Location -LiteralPath 'C:\Users\edson\OneDrive\Documentos\DEV\Liguagens_testes\flutter-projects\petshop_app\backend'
npm.cmd ci
npm.cmd start
```

Em outra máquina, ajuste o caminho para a sua cópia do repositório. `npm.cmd start` deve ser executado dentro de `backend`, onde está o `package.json`.

Abra `http://127.0.0.1:3000/api/health`. A resposta deve conter `"status":"ok"`. O banco é criado em `backend/data/banho_tosa.sqlite`; reiniciar a API não apaga seus registros. Preserve esse arquivo para preservar os dados do servidor.

Deixe esse terminal aberto. Para encerrar o servidor, use Ctrl+C. Para reiniciar automaticamente ao editar o backend, use `npm.cmd run dev`.

## Executar o aplicativo Android

Em um segundo terminal, entre em `src`:

```powershell
Set-Location -LiteralPath 'C:\Users\edson\OneDrive\Documentos\DEV\Liguagens_testes\flutter-projects\petshop_app\src'
$env:FLUTTER_WINDOWS='false'
flutter pub get
flutter devices
flutter run -d emulator-5554
```

No PowerShell do Windows, `$env:FLUTTER_WINDOWS='false'` desativa o alvo Windows apenas neste terminal, evitando a criação de links simbólicos para plugins de desktop. O alvo Android continua disponível. A configuração global do Flutter e do Windows permanece como estava.

Substitua `emulator-5554` pelo identificador apresentado em `flutter devices`, se necessário. Inicie o emulador no Android Studio antes de executar o aplicativo.

No emulador Android padrão, o aplicativo utiliza `http://10.0.2.2:3000/api`, que aponta para a API executada no computador.

O endereço pode ser configurado sem editar o código:

```powershell
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
```

### Aparelho físico

Conecte computador e celular à mesma rede. No terminal do backend, antes de iniciar:

```powershell
$env:HOST='0.0.0.0'
npm.cmd start
```

No terminal de `src`, use o IP local do computador, por exemplo:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000/api
```

Troque o IP pelo endereço real do computador e selecione o dispositivo indicado pelo Flutter. Se a conexão for bloqueada, confira as regras do Firewall do Windows para a rede privada. O HTTP sem criptografia está habilitado somente no build de desenvolvimento Android; uma versão de produção precisa de backend HTTPS.

## Fluxo para revisar a aplicação

1. Inicie a API e o aplicativo.
2. Na aba Clientes, cadastre um tutor e seu pet. O telefone é opcional; quando informado, deve ter DDD e 10 ou 11 dígitos.
3. Confira o cadastro e os detalhes do pet.
4. Em **⋮ → Profissionais**, cadastre um profissional; na Agenda, crie um agendamento para esse pet e responsável.
5. Tente reservar um intervalo sobreposto para o mesmo profissional ou pet: a API deve rejeitar a operação.
6. Edite o cliente e o agendamento. Confira os nomes atualizados nas duas abas.
7. Tente excluir o cliente com agendamento: a API deve bloquear a exclusão.
8. Exclua o agendamento e depois o cliente, confirmando os diálogos.
9. Reinicie a API e o app para conferir a persistência das alterações.
10. Com registros já carregados, pare a API e use **⋮ → Atualizar dados**. O app deve identificar o modo offline e permitir apenas consulta.
11. Reinicie a API e use **⋮ → Atualizar dados** para voltar a gravar.

Para importar registros antigos, use **⋮ → Importar dados antigos**, na Agenda ou em Clientes. Consulte as condições e os limites na documentação da etapa.

## Interface e usabilidade

O nome exibido no Android é **Banho & Tosa**, com ícone de pata. Cores, campos, cartões e botões compartilham o mesmo tema. A abertura aguarda o carregamento dos dados e das fotos, sem a pausa fixa de dois segundos.

Os contadores de caracteres aparecem somente a partir de 80% do limite, mantendo a validação e o limite dos campos. Os formulários de cliente/pet, agendamento e configuração da agenda pedem confirmação ao voltar com alterações não salvas. **Continuar editando** preserva o preenchimento; **Descartar** sai sem gravar. Voltar sem alterações não pede confirmação.

Tocar em uma ação indisponível mostra uma explicação curta. Em consulta offline, o aviso oferece **Atualizar** para tentar restabelecer a conexão. Os detalhes técnicos continuam nos logs, sem faixa permanente de status. No menu, a atualização aparece primeiro e a importação de dados antigos fica separada das ações frequentes.

Para conferir o nome e o ícone Android após essa mudança, encerre o `flutter run` com `q` e execute-o novamente. Isso atualiza o aplicativo instalado mantendo seus dados.

## Agenda semanal e mensal

A aba Agenda abre na semana do dia atual do relógio comercial da API, com os sete dias em uma faixa compacta. Use as setas ou deslize para mudar a semana. **Abrir calendário** expande o mês; nessa visão, as setas e o deslize mudam o mês. Escolher uma data recolhe o calendário para a semana correspondente; **Recolher calendário** também retorna à visão compacta.

Um ponto marca os dias com agendamentos; toque em uma data para ver seus atendimentos em ordem de horário. **Hoje** retorna à data atual. O dia escolhido e a visão aberta são mantidos ao alternar entre Agenda e Clientes.

Toque em um atendimento para abrir sua ficha com foto do pet, tutor, data, início e término, duração, serviço, espécie, raça e porte. O status aparece no cartão: **Agendado**, **Em atendimento**, **Concluído** ou **Cancelado**. A ficha oferece a próxima ação de acompanhamento e um menu para cancelamento e correções, conforme as regras abaixo. **Editar** abre o formulário; **Excluir** pede confirmação e remove o registro. As alterações exigem conexão; a consulta usa os dados locais já carregados quando offline.

**Novo Agendamento** utiliza o dia selecionado e oferece horários livres com início e término. O serviço precisa caber no expediente e não sobrepor outro atendimento do profissional ou pet selecionados, mesmo quando começam em minutos diferentes. Um atendimento pode começar exatamente quando o anterior termina. O seletor sugere inícios a cada 15 minutos; **Escolher horário** permite informar outro minuto, sujeito às mesmas regras. Para hoje, tenta o próximo minuto; para outro dia, tenta 09:00 e, se necessário, sugere o primeiro horário livre. Após salvar, a agenda acompanha a data informada. Dias passados continuam disponíveis para consulta e edição; novos agendamentos no passado são recusados.

As marcações e a lista são atualizadas após criar, editar, excluir ou usar **⋮ → Atualizar dados**. Não há uma consulta à API por clique em cada data. Os menus de atualização e importação permanecem disponíveis.

## Agendar novamente

Na ficha do agendamento, inclusive quando aberta pelo histórico do pet, **Agendar novamente** é uma ação secundária. Ela abre **Novo Agendamento** com o mesmo pet e, pelos identificadores, o mesmo serviço e profissional quando ainda ativos. Opções inativas ou ausentes ficam sem seleção e pedem uma nova escolha com explicação; um serviço legado sem identificador não é associado pelo nome. Se o pet não estiver disponível no cadastro, a ação explica o bloqueio.

O formulário começa pela data e pelo horário padrão de uma nova criação, usando o relógio comercial atual. Revise os seletores de data e horário; pet, serviço e profissional podem ser alterados normalmente. Nome, duração e preço vêm do catálogo atual, e a disponibilidade considera essas seleções. As observações da visita começam vazias. O preenchimento inicial não provoca confirmação de descarte; alterações feitas pelo usuário participam da proteção de saída.

Somente **Confirmar Agendamento** envia a criação normal à API e gera outro identificador, com status Agendado e sem horários reais. O atendimento original é preservado integralmente, inclusive se concluído ou cancelado. Cuidados e preferências continuam vinculados ao pet. Após salvar, a Agenda apresenta o novo registro na data escolhida; ao partir do histórico, o aplicativo retorna à Agenda. O filtro de profissional volta para Todos para manter o novo registro visível.

Não há endpoint de duplicação nem migração adicional. Continuam valendo horário futuro, expediente, conflitos por duração/profissional/pet e proteção contra envio repetido. Abrir ou descartar o formulário não grava dados. Offline, a ficha permanece consultável; a ação e o salvamento ficam bloqueados com explicação contextual e opção de atualizar.

Para testar, use um concluído e um cancelado, altere o catálogo e confira os valores atuais no novo registro. Experimente serviço/profissional inativo, voltar sem salvar, conflitos de horário e consulta offline. Confira que o original mantém suas observações, valores previstos e marcações reais.

## Acompanhamento do atendimento

A ficha do agendamento destaca somente a próxima ação. **Registrar chegada** mantém Agendado; **Iniciar atendimento** muda para Em atendimento; **Concluir atendimento** muda para Concluído; **Registrar retirada** mantém Concluído. O início exige chegada, a conclusão exige início e a retirada exige conclusão. Na Agenda, **Aguardando retirada** aparece somente quando há conclusão real registrada nesse fluxo e ainda não há retirada. Concluir não registra pagamento.

Os horários reais aparecem somente quando registrados, separados do **Horário agendado**. A API gera os instantes pelo relógio do servidor, guarda ISO 8601 em UTC e devolve em `horarios_reais` tanto `instante_utc` quanto `horario_comercial`, calculado em **America/Sao_Paulo**. O aplicativo exibe os componentes comerciais recebidos, inclusive offline, sem usar o fuso do aparelho. O contrato sem fuso de `data_hora` dos agendamentos permanece igual. O relógio do computador que executa a API deve estar correto.

Cada evento e sua mudança de status são gravados na mesma transação. Repetir uma ação já registrada preserva seu primeiro instante e o status atual. Eventos fora de ordem ou com relógio anterior à etapa precedente são recusados. Os horários reais não remarcam a reserva nem alteram duração, preço previsto, profissional ou regras de disponibilidade.

**Observações do atendimento** é um campo opcional no formulário de criação/edição, exclusivo daquela visita, com até 500 caracteres visuais e múltiplas linhas. O contador aparece a partir de 400; acentos, pontuação e linhas internas são preservados, e apenas as extremidades são aparadas. Apagar e salvar limpa o campo; sair com alterações pede confirmação. A ficha mostra o texto somente quando preenchido, separado dos cuidados atuais do pet. No JSON, `observacoes` ausente na criação equivale a vazio; na atualização, a omissão preserva o valor e `""` o limpa. Tipo e limite também são validados na API.

O menu **Ações do atendimento** segue estas regras:

- **Cancelar agendamento** exige confirmação e é permitido antes do início real. Mantém o histórico e a chegada, se registrada, e libera o intervalo. **Reativar agendamento** volta para Agendado, preserva a chegada e verifica novamente os conflitos por profissional e pet.
- **Desfazer último registro** exige confirmação e apaga somente a última marcação, restaurando o status anterior e preservando todas as etapas precedentes. Para cancelar após o início real, desfaça explicitamente as etapas posteriores à chegada. Um cancelado precisa ser reativado antes de desfazer sua chegada. A correção envia o evento e o instante original, protegendo contra repetições e alterações concorrentes.
- **Corrigir status do histórico** está disponível somente em registros antigos sem horários reais. Exige confirmação e não cria marcações retroativas. Históricos em andamento/concluídos não são obrigados a preencher etapas antigas; um histórico Agendado pode aderir ao fluxo ao registrar a chegada. Novos agendamentos usam sempre as etapas, sem saltos pelo menu de status.

Ao **reiniciar a API**, a migração acrescenta as colunas sem recriar registros ou mudar IDs, vínculos, status, reservas, valores previstos e dados dos pets. Os horários antigos começam ausentes; nada é inferido da reserva ou do status. O marcador `acompanhamento` distingue os novos agendamentos dos históricos; importações legadas continuam históricas. O cache SQLite guarda os novos campos no estado completo e continua lendo caches anteriores. Gravações exigem conexão; horários e observações já carregados permanecem consultáveis offline. Excluir um agendamento também remove suas marcações e observações, com aviso na confirmação.

Na API, `POST /api/agendamentos/:id/atendimento` recebe `evento` (`chegada`, `inicio`, `conclusao`, `retirada`). A correção usa `POST /api/agendamentos/:id/atendimento/desfazer` com `evento`, `instante_utc` e `confirmar_descarte: true`. O `PATCH .../status` aceita cancelamento/reativação e correções históricas com `confirmar_correcao: true`; não substitui as etapas dos novos atendimentos. O formulário não altera os horários reais.

Para testar, percorra chegada → início → conclusão → retirada; entre conclusão e retirada confira a indicação na Agenda. Edite/apague as observações, confira o descarte ao voltar, cancele após a chegada e reative. Experimente desfazer a última marcação e confira que as anteriores permanecem. Consulte também um histórico sem marcações e repita a consulta com a API desligada.

## Funcionamento e serviços

Em **⋮ → Configurar agenda**, ajuste os dias de funcionamento, abertura e fechamento. Os valores iniciais continuam sendo segunda a sábado, das **08:00 às 18:00**. O expediente é o mesmo nos dias escolhidos e se aplica a todos os profissionais. A duração é editada exclusivamente no catálogo, em **⋮ → Serviços**.

O catálogo permite cadastrar, editar, ativar e desativar serviços, com nome, duração e preço padrão opcional. **Banho**, **Tosa** e **Banho e Tosa** são preservados, aproveitando as durações já configuradas no servidor (60, 60 e 120 minutos quando não há configuração anterior). Os preços começam **sem informação**. Desativar pede confirmação, retira o serviço dos novos agendamentos e preserva os registros anteriores. A edição desses atendimentos permite manter o serviço inativo.

O nome aceita até 120 caracteres e tem espaços normalizados. Nomes duplicados são recusados, inclusive entre inativos, ignorando maiúsculas, acentos e espaços repetidos. A duração deve ficar entre 5 e 480 minutos e caber no expediente. Uma alteração do expediente também precisa acomodar todos os serviços ativos; serviços inativos são conferidos ao reativar.

O preço é informado em reais, por exemplo `45,90`, com até duas casas decimais, sem valores negativos. Em branco significa **preço não informado**; `0,00` é um preço conhecido igual a zero. A API recebe `preco_centavos` como inteiro não negativo ou `null`, sem cálculos monetários com ponto flutuante. Os formulários protegem alterações não salvas, e ações bloqueadas oferecem explicação contextual.

Novos agendamentos usam o catálogo de serviços ativos para sugerir horários e mostrar discretamente o **preço previsto**, quando informado. Cada agendamento registra o identificador do serviço e uma cópia do nome, duração e preço previstos naquele momento. Alterar o catálogo não modifica esses valores nos atendimentos existentes. Ao editar somente data, horário ou pet, os valores são mantidos; trocar o serviço aplica os valores atuais do novo serviço. O preço também aparece na ficha do agendamento, sem indicar pagamento ou dívida.

Ao reiniciar a API, a migração cria o catálogo e acrescenta colunas aos agendamentos sem recriar seus registros. Clientes, pets, fotos locais, cuidados, preferências, identificadores, relacionamentos, horários, status e recibos de importação são preservados. Agendamentos antigos e importados da Etapa 4 continuam sem preço. As durações antigas são transferidas da configuração para o catálogo, que passa a ser sua única fonte atual. Caches anteriores continuam legíveis; o cache SQLite permite consulta do catálogo e dos valores históricos sem conexão. Gravações continuam exigindo a API.

Para testar, cadastre um serviço com duração e preço, faça um agendamento e depois altere o catálogo. Confira que o atendimento mantém seus valores; crie outro para conferir os valores novos. Desative o serviço, verifique sua ausência nas novas seleções e edite o atendimento anterior mantendo o serviço. Confira também preço vazio, preço zero, duplicidade de nomes, conflitos por duração e consulta offline.

## Profissionais e disponibilidade

Em **⋮ → Profissionais**, cadastre e edite nomes ou ative/desative o profissional, com confirmação contextual. Os nomes são obrigatórios, têm limite de 120 caracteres e espaços normalizados. Duplicidades são recusadas ignorando maiúsculas, acentos e espaços repetidos, inclusive entre inativos. Desativar preserva o identificador e os vínculos existentes. Todos os profissionais usam o expediente geral e podem executar todos os serviços ativos; não há escalas individuais, especialidades, contas ou comissões.

Novos agendamentos exigem um profissional ativo. Quando há somente um, ele é selecionado automaticamente ao abrir, sem gerar sozinho uma confirmação de descarte. Com vários ativos, escolha o responsável. Sem ativos, o formulário oferece acesso ao cadastro. Na edição, o responsável atual é carregado; um inativo já vinculado pode ser mantido, mas não atribuído a outros atendimentos. Trocar o responsável não altera o nome, a duração ou o preço histórico do serviço.

A disponibilidade considera o intervalo completo: o mesmo profissional e o mesmo pet não podem ter atendimentos sobrepostos. Profissionais diferentes podem atender pets diferentes simultaneamente. Um atendimento pode começar exatamente quando o anterior termina. Cancelados liberam o intervalo e a reativação confere os conflitos novamente. As sugestões são recalculadas ao selecionar profissional, pet, serviço ou data. As mesmas regras são verificadas na API, dentro da transação que grava o atendimento.

O filtro **Profissional** da Agenda começa em **Todos**, inclui os ativos e mantém inativos que tenham registros. Ele afeta a lista diária, a contagem e as marcações do calendário, preservando a data escolhida e a visão semanal/mensal. O responsável aparece discretamente na lista diária e nos detalhes. Clientes, pets e históricos permanecem disponíveis normalmente.

**Registros antigos não recebem responsáveis automaticamente.** A migração cria o cadastro vazio e acrescenta um vínculo opcional aos atendimentos existentes, sem recriá-los. Enquanto um atendimento estiver **Sem profissional definido**, seu intervalo bloqueia todos os profissionais. Ele continua consultável e editável; ao atribuir um responsável na edição, passa a ocupar somente a agenda dele, mantendo a proteção do mesmo pet. Cancelamentos continuam liberando esses intervalos. Registros importados da Etapa 4 também permanecem sem responsável.

Profissionais, vínculos e nomes são incluídos no estado compartilhado e no cache SQLite. Caches anteriores sem esses campos continuam legíveis; sem conexão, a consulta e o filtro funcionam e as gravações ficam bloqueadas. Fotos locais, cuidados, preferências e valores históricos dos serviços são preservados.

**Após atualizar esta versão, reinicie a API** (`Ctrl+C` no terminal do backend e `npm.cmd start` novamente) para carregar as rotas de profissionais e aplicar a migração. Depois use **⋮ → Atualizar dados** no app.

Para testar, cadastre dois profissionais e tente reservar o mesmo horário: pets diferentes com responsáveis diferentes podem atender juntos; repetir o profissional ou o pet deve gerar conflito. Experimente cancelar e reativar, filtrar a Agenda, desativar um responsável e editar seu atendimento anterior. Confira também a atribuição de responsável a um registro antigo sem profissional e a consulta offline.

## Clientes, novos pets e histórico

A busca de clientes considera o **nome do tutor ou telefone**. Ignora acentos e maiúsculas no nome e a máscara do telefone; por exemplo, `joao`, `62999991234` e `99999-1234`.

Para vincular outro animal ao mesmo tutor, use **⋮ no cartão do cliente → Adicionar pet**, ou **Adicionar outro pet** na ficha de um pet desse cliente. Preencha somente os dados do novo animal e, se desejar, sua foto. Nome e telefone do tutor não são reenviados nem alterados. As validações e a confirmação de possível duplicidade também valem para esse fluxo. Todos os pets ficam disponíveis no formulário de agendamento.

Na ficha do pet, **Histórico de Atendimentos** lista os horários passados e os registros concluídos ou cancelados, do mais recente para o mais antigo. Toque em um item para consultar a ficha e suas ações. O histórico reflete alterações feitas pela Agenda e permanece disponível para consulta offline.

## Validações do cadastro e da agenda

Nome do cliente exige pelo menos duas letras e aceita acentos, espaços, hífen e apóstrofo. Nome do pet exige pelo menos uma letra e permite combinações como `K9` e `R2-D2`. Raça continua opcional e livre; quando preenchida, precisa conter uma letra. Espaços repetidos e nas extremidades são corrigidos ao salvar.

Telefone continua opcional, com máscara durante a digitação. Quando informado, deve ter DDD e 10 ou 11 dígitos; sequências de um único dígito, como `00000000000`, são rejeitadas. Números com código de país não são aceitos neste campo nacional.

Ao coincidir telefone e nome do pet com outro cadastro, a API informa possível duplicidade. O formulário oferece **Voltar** para revisar ou **Salvar mesmo assim** para confirmar. A comparação ignora formatação do telefone, diferenças de maiúsculas, acentos e espaços repetidos. Editar o próprio pet não gera esse aviso por causa do seu registro atual. Nome de cliente igual sozinho não impede o cadastro.

Os erros aparecem sob os campos ao tentar salvar, e a tela rola até o primeiro erro. As regras também são aplicadas na API. Registros existentes não são reescritos automaticamente; ao editar, dados inválidos precisam ser corrigidos antes de salvar. As validações de texto também se aplicam à importação, que é recusada por inteiro se algum dado do lote for inválido.

Novos agendamentos exigem data e horário que ainda não passaram. O seletor de data de novos agendamentos começa no dia atual. O horário inicial usa uma opção livre no expediente, considerando a duração do serviço. O app usa o relógio comercial informado pela API, no fuso `America/Sao_Paulo`, para manter a mesma referência mesmo se o emulador estiver em outro fuso. A API confere novamente ao receber o pedido. A edição de agendamentos antigos e a importação de horários históricos continuam permitidas.

Para conferir as novas regras, reinicie a API e o app. Tente salvar nomes `1`, telefone `11111111111` e raça `123`; depois corrija os dados. Cadastre duas vezes o mesmo telefone com o mesmo nome de pet e experimente as duas opções do aviso. Na agenda, confira a rejeição de um horário que passou durante o preenchimento e a edição de um registro antigo.

## Sugestões de raça

No cadastro ou edição de um cachorro ou gato, digite pelo menos duas letras no campo **Raça**. As sugestões aparecem no próprio campo, com até aproximadamente cinco itens visíveis e rolagem. A busca ignora acentos, maiúsculas e hífens: `alemao` encontra `Pastor-alemão` e `siames` encontra `Gato siamês`, conforme a espécie. Toque em um nome para preencher o campo, ou continue escrevendo livremente.

A raça continua opcional. Cachorros e gatos têm catálogos separados; para **Outro**, o preenchimento é manual. Trocar a espécie fecha as sugestões anteriores sem apagar o texto existente.

Os nomes em português são consultados no Wikidata e guardados em caches SQLite separados por espécie, por sete dias. A digitação filtra a lista local; não envia o texto digitado ao serviço. Um cache vencido continua utilizável enquanto a atualização é tentada. Sem sugestões ou com falha, o campo permanece livre, sem mensagens de status. A disponibilidade do Wikidata não altera a conexão com o backend do projeto.

## Cuidados e preferências do pet

No cadastro, na edição e em **Adicionar pet**, a seção **Informações do atendimento** possui dois campos opcionais: **Cuidados e restrições** e **Preferências e observações**. Cada campo aceita até 500 caracteres, em múltiplas linhas; o contador aparece a partir de 400. Acentos, pontuação e quebras de linha são preservados. Somente os espaços nas extremidades são removidos; texto composto apenas por espaços é salvo vazio. As alterações também participam da confirmação ao sair sem salvar.

As informações são individuais por pet. A ficha do pet mostra somente os campos preenchidos; a ficha do agendamento consulta os **cuidados atuais** daquele pet, inclusive em registros antigos. Não há cópia histórica dessas informações por atendimento. Apagar o texto na edição e salvar remove a informação.

Os dados ficam na API e no cache SQLite de consulta offline. Ao reiniciar o backend, a migração acrescenta as colunas sem recriar pets nem alterar IDs e relacionamentos. Pets antigos, caches anteriores e importações legadas sem esses campos continuam legíveis, com valores vazios. No JSON do pet, `cuidados` e `preferencias` são textos: na criação, omitir equivale a vazio; na atualização, omitir preserva o valor anterior e enviar `""` limpa o campo. Tipo e limite são validados também na API, contando caracteres visíveis como no formulário. Gravações continuam exigindo conexão.

Para testar, preencha os dois campos com linhas diferentes, salve e reabra a edição. Adicione outro pet ao tutor e confira que os textos não são compartilhados. Verifique os cuidados na ficha do agendamento, apague um campo e salve; depois altere o outro e volte sem salvar para conferir a confirmação. Com dados já carregados, pare a API e atualize para conferir a consulta offline.

## Foto do pet

No cadastro ou na edição, toque em **Adicionar foto**, escolha uma imagem da galeria e toque em **Salvar**. A foto é opcional. **Trocar foto** e **Remover foto** também só são aplicados ao salvar; voltar sem salvar preserva a foto anterior.

A imagem aparece nos detalhes do pet e na Agenda, com atualização automática entre telas. Nos detalhes, o ícone **Editar pet** abre a edição daquele pet, inclusive quando o cliente possui vários animais.

As fotos ficam somente neste aparelho, em uma pasta privada do app; não são enviadas à API nem sincronizadas com outros dispositivos. O arquivo original da galeria é preservado. Consulte o funcionamento e o roteiro de testes na [documentação da Etapa 7](docs/etapa-07.md).

## Logs de desenvolvimento

A interface não exibe uma faixa permanente de conexão. Os eventos de servidor, cache e Wikidata aparecem no terminal do `flutter run` ou no console de depuração do VS Code, com horário, nível e categoria. Veja [como acompanhar os logs](docs/depuracao.md). As ações de atualizar e importar dados ficam no menu de três pontos da Agenda e de Clientes.

## Testes

Dentro de `backend`:

```powershell
npm.cmd test
```

Dentro de `src`:

```powershell
flutter analyze
flutter test
```

O teste `integration_test/fluxo_backend_test.dart` deve usar uma API com banco exclusivo e vazio, conforme [o procedimento documentado](docs/etapa-05.md#teste-de-integração-android). Ele não deve ser apontado para um servidor com dados de uso real.

Para verificar o cache SQLite de cuidados e preferências no Android, execute em `src` (substitua o identificador do dispositivo quando necessário):

```powershell
flutter test --no-uninstall integration_test/informacoes_pet_cache_test.dart -d emulator-5554
```

Esse teste usa API simulada e bancos temporários exclusivos. Confere cache antigo, edição, reabertura offline e limpeza dos campos, sem acessar o backend real. Depois dos testes de integração, execute `flutter run` novamente para abrir o aplicativo normal.

Para verificar o catálogo, caches antigos e preços históricos no SQLite real do Android:

```powershell
flutter test --no-uninstall integration_test/servicos_cache_test.dart -d emulator-5554
```

O teste usa API simulada e bancos temporários exclusivos. Não acessa o servidor ou os dados pessoais do aplicativo. Substitua o identificador pelo apresentado em `flutter devices`, quando necessário.

Para conferir profissionais e vínculos no cache SQLite real do Android, incluindo caches antigos:

```powershell
flutter test --no-uninstall integration_test/profissionais_cache_test.dart -d emulator-5554
```

Esse teste usa bancos temporários e API simulada, sem acessar dados pessoais. Após testes de integração, execute `flutter run` novamente para abrir o app normal.

Para conferir o autocomplete no Android e gerar uma captura, use um emulador de testes, dentro de `src`:

```powershell
flutter drive --driver=test_driver/autocomplete_driver.dart --target=integration_test/autocomplete_racas_test.dart -d emulator-5554
```

Esse teste consulta o Wikidata real (exige internet e disponibilidade do serviço), interage com o formulário e reabre um cache SQLite temporário simulando oito dias sem atualização e uma falha de rede. O backend do petshop é simulado nesse teste; ele não envia cadastros ao servidor. A captura fica em `src/build/integration_screenshots/autocomplete-racas.png`. Para voltar ao aplicativo normal depois do teste, execute `flutter run -d emulator-5554` em `src`.

Para conferir os horários reais, observações e compatibilidade com caches antigos no SQLite real do Android:

```powershell
flutter test --no-uninstall integration_test/atendimento_cache_test.dart -d emulator-5554
```

Esse teste usa API simulada e banco temporário exclusivo; não acessa o servidor real nem os dados pessoais. Após o teste, reabra o app normal com `flutter run -d emulator-5554`.

## Funcionalidades

- Splash, navegação por abas e formulários por pilha.
- Busca de clientes por nome ou telefone e lista/grid adaptável.
- Cadastro e edição de cliente e pet em uma transação, com inclusão de outros pets no mesmo tutor.
- Consulta dos detalhes e histórico de atendimentos dos pets.
- Cuidados e restrições e preferências e observações opcionais por pet, com consulta offline e cuidados atuais na ficha do agendamento.
- Foto opcional do pet pela galeria, com troca, remoção e atualização compartilhada nos detalhes e na Agenda.
- Agenda semanal compacta com calendário mensal expansível, filtro por profissional, lista diária, status e horários disponíveis considerando duração, profissional e pet.
- Cadastro simples de profissionais, ativação/desativação e atribuição nos agendamentos, preservando os registros antigos sem responsável.
- Acompanhamento de chegada, início, término e retirada, com horários reais e observações por atendimento.
- Agendar novamente a partir da ficha ou do histórico, aproveitando pet e seleções ativas com os valores atuais do catálogo.
- Catálogo simples de serviços com duração, preço padrão opcional e ativação/desativação, preservando os valores previstos dos atendimentos existentes.
- Configuração compartilhada dos dias e horários de funcionamento, compatível com a duração dos serviços ativos.
- Exclusão de clientes sem agendamentos, com remoção dos pets em cascata.
- Feedback de carregamento, sucesso, erro e confirmação de exclusão.
- Cache SQLite para consulta offline, com diagnóstico da conexão e da última atualização nos logs de desenvolvimento.
- Importação segura do SQLite da Etapa 4 para o backend.
- Consulta ao Wikidata, autocomplete de raças de cachorros e gatos em português e cache local de sete dias por espécie.

## Limitações conhecidas

- O alvo validado é Android. Não foi adicionada persistência específica para Web, Windows ou iOS.
- As gravações exigem conexão com a API. O cache pode estar desatualizado e é separado por endereço do backend.
- Sem autenticação e sem separação por usuário; a API é uma primeira versão acadêmica para ambiente de desenvolvimento.
- Cada formulário cadastra ou edita um pet. Para cadastrar outros animais no mesmo tutor, use **Adicionar pet**. Para editar outro pet, escolha-o nos detalhes e toque em **Editar pet**.
- O expediente é um intervalo contínuo comum a todos os profissionais, sem pausa de almoço, feriados, escalas individuais ou controle de equipamentos.
- Desinstalar o app ou limpar seu armazenamento remove o cache e a identidade de importação. Não repita a importação após esse procedimento sem verificar os dados no servidor.
- O arquivo SQLite não possui criptografia adicional implementada pela aplicação.

## Documentação e repositório

- [Proposta](docs/proposta.md)
- [Arquitetura](docs/arquitetura.md)
- [Etapa 2](docs/etapa-02.md)
- [Etapa 3](docs/etapa-03.md)
- [Etapa 4](docs/etapa-04.md)
- [Etapa 5](docs/etapa-05.md)
- [Etapa 6](docs/etapa-06.md)
- [Etapa 7](docs/etapa-07.md)
- [Logs e depuração](docs/depuracao.md)

Repositório: https://github.com/Edsonnetocf/banho-tosa-app
