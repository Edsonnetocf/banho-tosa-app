# Etapa 8 — Segurança, testes e qualidade de código

## Escopo e referência

Repositório: https://github.com/Edsonnetocf/banho-tosa-app

A referência anterior a esta entrega é `4482e9a` (Agendar novamente). O critério operacional adotado é **cobertura de linhas de toda a biblioteca Flutter, com mínimo de 70%**. Essa interpretação foi adotada porque o enunciado não especifica qual métrica de cobertura utilizar. Backend e integrações Android são relatados separadamente.

O enunciado da Etapa 8 define os requisitos. A Aula 22 orienta testes de unidade/widgets, isolamento e cobertura; a Aula 21 é material de referência e não implica implementar Firebase, notificações ou tarefas em segundo plano. A aplicação continua acadêmica, com a arquitetura e os pacotes existentes.

## O que já existia e o que mudou

| Requisito | Já existia em `4482e9a` | Acrescentado ou melhorado nesta etapa |
| --- | --- | --- |
| Informações sensíveis | Dados privados do app, banco do servidor fora do Git, logs de debug sem corpos HTTP | Inventário dos dados, prevenção adicional de arquivos privados no Git, regras explícitas de backup Android e testes de logs com dados canários |
| HTTPS externo | Wikidata via `Uri.https`, teste do esquema da requisição | Validação testável da configuração da API; HTTP somente local em debug; credenciais em URL e redirecionamentos automáticos recusados |
| Tokens/credenciais | Não utilizados | Condição documentada, sem introduzir autenticação ou armazenamento de tokens |
| Testes automatizados | 246 testes Flutter, 132 testes de API, integrações Android isoladas | Testes de segurança e da ferramenta de cobertura; endereços simulados inadequados passaram a HTTPS `.invalid` |
| Cobertura mínima | Suíte existente; relatório inicial sem inventário completo | Bootstrap de inventário, ferramenta Dart que reprova abaixo de 70%, enum declarativo conferido separadamente e relatório por arquivo |
| Organização funcional | Nomes como Agenda, clientes, profissionais, serviços e atendimento, organizados por camadas | Validação de rede em módulo puro, separado do transporte HTTP; ferramenta de desenvolvimento fora da biblioteca do app |
| Análise estática | `flutter_lints` e `analysis_options.yaml` | Execução e resultados reproduzíveis documentados; mecanismo existente preservado |
| Responsabilidades | Telas/widgets, modelos, repositório, HTTP e persistência separados | Mesma separação mantida; regras da configuração de rede podem ser testadas sem I/O |
| Entrega | Mesmo repositório e documentação das etapas anteriores | README atualizado, este documento e inventário de cobertura registrado |

Não houve remoção e reintrodução de conteúdo idêntico para fabricar diferenças no Git. Não foi encontrado o script do professor nos materiais fornecidos, nos arquivos do projeto ou nos nomes de arquivos do histórico consultado. Portanto, não se afirma que um script desconhecido reconhecerá estas evidências. O enunciado prevê inspeção de fontes/testes/configurações e reprodução dos resultados.

Após revisar e criar a tag, o trabalho novo pode ser conferido com `git diff --stat 4482e9a etapa-08` e `git diff 4482e9a etapa-08`. Evidências anteriores estão identificadas como preexistentes, em vez de serem apresentadas como código novo.

## Informações existentes e proteção

| Informação | Local e finalidade | Proteção e limite |
| --- | --- | --- |
| Nome e telefone do tutor, dados do pet, cuidados, preferências, agenda e observações | API/SQLite do servidor e cache local para consulta | Banco em `backend/data/` ignorado pelo Git; cache no diretório privado do app; gravações exigem API. Não há criptografia implementada pela aplicação |
| Fotos de pets e índice local | Cópias privadas por servidor/pet em `fotos_pets` | Não são enviadas à API nem ao Wikidata; originais da galeria não são removidos pelo app; regras Android restringem backup/transferência |
| Identidade da importação legada | Metadados locais para evitar repetição da importação | Não é token de acesso; a importação continua manual. Reinstalar/limpar o app pode perder essa identidade |
| Endereço da API | `API_BASE_URL`, configurável com `--dart-define` | Configuração pública; não deve conter usuário, senha, consulta ou fragmento |
| Tokens, senhas ou chaves de serviços | Não utilizados pelo aplicativo | Não há autenticação, token JWT, chave de API nem armazenamento de credenciais a implementar nesta etapa |

`AppLog` opera somente em debug. O repositório registra operação/caminho e resultado, sem corpo HTTP, telefone, nome ou observações. Um teste envia valores canários e verifica que eles não aparecem no log. Isso não autoriza adicionar dados pessoais aos logs futuros.

O `.gitignore` acrescenta proteção contra inclusão acidental de `.env`, variantes privadas, chaves e keystores. `.env.example` continua permitido para exemplos públicos. Ignorar um arquivo não criptografa seu conteúdo nem remove segredos já versionados. Não foram introduzidos segredos no repositório. A assinatura release continua com a configuração de desenvolvimento já existente; este projeto não é uma distribuição comercial.

### Armazenamento privado e backup Android

`AndroidManifest.xml` declara `allowBackup=false`, `fullBackupContent` e `dataExtractionRules`. Os XMLs excluem raiz, arquivos, bancos, preferências e arquivos externos privados dos mecanismos de backup automático e transferência gerenciada. Há regras para o formato anterior e para Android 12 ou superior.

Essas configurações não executam uma migração, não removem dados já gravados no aparelho, não alteram o banco do servidor e não apagam originais da galeria. Também não removem backups antigos eventualmente existentes fora do app. Após reinstalar ou trocar de aparelho, não se deve contar com restauração automática de fotos, cache e identidade da importação. Pasta privada e SQLite não equivalem a criptografia.

As regras foram conferidas nos manifestos gerados pelos builds. Não foi realizado um ciclo real de backup/restauração nem validados todos os fabricantes Android. Referência: [backup automático Android](https://developer.android.com/identity/data/autobackup).

## Comunicação segura

`lib/utils/configuracao_api.dart` contém a regra pura. `ApiClient` a verifica antes de enviar a requisição e retorna erro contextual sem expor a URL com credenciais.

- HTTPS é aceito em debug, profile e release, com a validação normal dos certificados.
- HTTP exige **debug** e destino explícito: `localhost`, loopback IPv4 `127.0.0.0/8`, IPv6 `::1` ou IPv4 privado `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`.
- Nomes arbitrários da LAN, IPs ambíguos, HTTP público e credenciais na URL não são aceitos. A configuração base também recusa query, fragmento, porta inválida e endereço malformado.
- Profile/release exigem HTTPS inclusive para IP local. O backend padrão HTTP é uma opção de desenvolvimento, não um endpoint pronto para release.
- API e Wikidata não seguem redirecionamentos automáticos. Deve ser configurado o endereço final correto; não há tentativa de contornar TLS usando HTTP ou aceitação indiscriminada de certificados.

O manifesto principal bloqueia tráfego em claro. O manifesto debug o permite com `tools:replace`, necessário para sobrepor o valor durante o merge. A regra Dart limita essa permissão ampla do build debug aos destinos locais acima; ela não é uma regra de firewall para outros aplicativos. O profile herda o bloqueio principal. Referência: [segurança de rede Android](https://developer.android.com/privacy-and-security/security-config).

O Wikidata recebe apenas a consulta de nomes de raças por espécie. Os prefixos `http://` dentro do SPARQL são identificadores RDF, não chamadas HTTP adicionais. Tutores, telefones, fotos e observações não são enviados a esse serviço.

**A API acadêmica não possui autenticação nem separação por usuário.** Deve permanecer em ambiente controlado. HTTPS protege o transporte, mas não acrescenta controle de acesso. Não houve publicação de servidor, contratação de serviço ou adição de infraestrutura nesta etapa.

### Emulador e aparelho físico

No emulador padrão, mantenha a API local e execute em `src`:

```powershell
$env:FLUTTER_WINDOWS='false'
flutter run --debug -d emulator-5554
```

Use o identificador real de `flutter devices`. O endereço padrão continua `http://10.0.2.2:3000/api`.

Para aparelho físico em rede local controlada, no terminal de `backend`:

```powershell
$env:HOST='0.0.0.0'
npm.cmd start
```

Em `src`, troque o IPv4 pelo do computador:

```powershell
flutter run --debug -d IDENTIFICADOR --dart-define=API_BASE_URL=http://192.168.1.10:3000/api
```

Isso continua sendo HTTP sem criptografia na LAN e só é permitido em debug. Utilize dados de teste e uma rede controlada. Retorne ao bind padrão `127.0.0.1` ao encerrar esse teste. Para um backend fora dessa exceção, configure um endereço HTTPS com certificado válido; não desative verificações de certificado.

## Testes e módulos verificados

| Tipo e exemplos | Módulos e comportamentos |
| --- | --- |
| Unidade: `validacoes_cadastro_test.dart`, `melhorias_regras_test.dart`, `relogio_agenda_test.dart` | Validações, duração, sobreposição por profissional/pet, cancelamento, datas comerciais e horários passados |
| Repositório/contrato: `repository_test.dart`, `racas_test.dart`, `informacoes_pet_test.dart` | HTTP/JSON, erros, atualização de estado, caches simulados, raças e informações individuais dos pets |
| Widgets: `agenda_screen_test.dart`, `atendimento_test.dart`, `agendar_novamente_test.dart` | Navegação, formulários, status/etapas, preservação do original, proteção de saída e texto ampliado |
| Novos: `seguranca_rede_test.dart` | HTTPS, exceção HTTP local, bloqueios antes do I/O, redirecionamento, falha TLS simulada, privacidade dos logs, manifestos/backup e instruções de integração sem desinstalação |
| Novos: `verificar_cobertura_test.dart` | Limiar exato, reprovação abaixo do mínimo, inventário incompleto, arquivos com zero, enum declarativo, LCOV inválido, registros repetidos e contagens sem arredondamento |
| Backend: `backend/test/` | Regras da API, CRUD, importação, migrações, serviços, profissionais, cuidados e fluxo do atendimento, em bancos isolados |
| Android: `atendimento_cache_test.dart`, `fotos_pet_store_test.dart` | Cache SQLite real e cópias privadas de fotos com diretórios temporários e API simulada |

Os testes de unidade/widgets usam `flutter_test`, `http/testing.dart` e os dublês existentes. Não foi adicionado Mockito nem outro pacote. Os testes nativos não são somados ao percentual da suíte padrão.

## Cobertura e inventário

O denominador contém todas as linhas executáveis reportadas dos arquivos Dart de `src/lib`, inclusive `data/database_helper.dart` e `data/mock_data.dart`, ambos legados e sem referências no app atual. Eles continuam sem cobertura; não foram retirados, movidos ou executados para aumentar o resultado.

`test/flutter_test_config.dart` registra essas duas bibliotecas na compilação dos testes. Não chama seus métodos, não abre o banco legado e não inicializa as listas demonstrativas. Não adiciona testes vazios. Os demais módulos são alcançados pelas dependências normais da suíte.

O inventário possui **57 arquivos**: **56 com linhas instrumentadas** e um enum declarativo sem linhas instrumentáveis. `lib/data/especie_racas.dart` só é aceito nessa categoria enquanto seu conteúdo, ignorando espaços, corresponder à declaração conferida na ferramenta. Acrescentar métodos ou um arquivo ausente faz a verificação falhar até a coleta/inventário serem atualizados.

A ferramenta lê `DA` do LCOV, confere `LF/LH`, normaliza separadores Windows e une registros repetidos sem contar linhas em dobro. Calcula `100 × linhas com visitas / linhas executáveis`. O resultado numérico completo, sem arredondamento, decide a aprovação. O mínimo padrão é 70%; a opção permite exigir de 70 a 100%, nunca reduzir o mínimo da etapa. Arquivo ausente, LCOV inválido, contagens inconsistentes ou percentual insuficiente retornam código de saída **1**.

O relatório [etapa-08-cobertura.json](etapa-08-cobertura.json) contém o inventário completo, numerador/denominador por arquivo e linhas não cobertas. A ferramenta de desenvolvimento, os testes e seus suportes, código nativo, SDK e dependências não integram a biblioteca de execução do aplicativo; backend e Android têm relatórios próprios. Não há exclusão de tela ou persistência de `lib` por dificuldade de teste, nem marcadores `coverage:ignore` no código do aplicativo.

Há lacunas explícitas: a suíte padrão usa persistência simulada, portanto `LocalStore` aparece com zero e partes dos adaptadores nativos têm cobertura baixa. As integrações Android complementam essa verificação funcional, sem serem incorporadas artificialmente ao LCOV padrão. Cobertura mede execução de linhas, não ausência de defeitos nem cobertura de todos os ramos.

O diagnóstico anterior mostrou 89,62% em 53 arquivos, sem fechar o inventário. Não é uma comparação direta com o percentual desta entrega: a coleta atual inclui também os módulos legados sem testes.

## Executar e reproduzir

Com as dependências existentes disponíveis, em `src`:

```powershell
$env:FLUTTER_WINDOWS='false'
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub --coverage
dart run tool/verificar_cobertura.dart --minimo=70 --json=build/qualidade/cobertura.json
```

O LCOV fica em `src/coverage/lcov.info`. O JSON contém os arquivos considerados e seus totais; o console também imprime o inventário. A ferramenta usa somente a biblioteca padrão Dart e não exige `genhtml` ou instalação de pacotes. As saídas temporárias em `build/` e `coverage/` permanecem ignoradas pelo Git. O JSON em `docs/` é o registro desta verificação; os comandos acima geram uma nova medição sem sobrescrevê-lo.

Para demonstrar que o processo realmente reprova, após gerar o mesmo LCOV:

```powershell
dart run tool/verificar_cobertura.dart --minimo=100
$LASTEXITCODE
```

Nesta entrega, o retorno é 1 porque o relatório não atinge 100%. Os testes da ferramenta também demonstram que 70% exatos passam e valores inferiores falham.

Em `backend`, para testes e relatório separado usando o Node já instalado:

```powershell
npm.cmd test
node --test --experimental-test-coverage --test-coverage-include="src/**/*.js"
```

O relatório nativo mede os nove módulos carregados pelos testes. `server.js`, que abre o listener e escolhe o banco, não está carregado; portanto esse percentual não representa todo o bootstrap do servidor. Não se calcula média entre Flutter e Node e não se soma esse valor ao mínimo operacional da biblioteca Flutter.

### Android sem apagar a instalação

O Flutter deste ambiente usa `--uninstall` por padrão em testes de integração, inclusive na finalização de falhas de build. **Use `--no-uninstall` em todos os testes Android deste projeto.** Os exemplos antigos em documentos históricos não foram reescritos; siga o README atual e esta orientação ao executá-los.

Em `src`, após conferir `flutter devices`:

```powershell
flutter test --no-pub --no-uninstall integration_test/atendimento_cache_test.dart integration_test/fotos_pet_store_test.dart -d emulator-5554
```

Esses testes usam API simulada e diretórios temporários próprios, não o banco do servidor ou a galeria pessoal. Eles substituem temporariamente o executável do app. Depois, reabra o aplicativo normal preservando a instalação:

```powershell
flutter run --no-pub -d emulator-5554
```

O teste `fluxo_backend_test.dart` continua exigindo uma API com banco exclusivo e vazio; consulte o procedimento da Etapa 5 e acrescente `--no-uninstall`. Nunca aponte testes que gravam para o servidor de uso pessoal.

## Resultados da verificação

| Verificação executada | Resultado |
| --- | --- |
| `flutter analyze --no-pub --fatal-infos --fatal-warnings` | Sem problemas |
| Suíte Flutter com cobertura | **265 testes aprovados**, incluindo 19 casos novos de segurança e da ferramenta |
| Inventário da biblioteca Flutter | **57/57 arquivos classificados**: 56 instrumentados e um enum sem linhas instrumentáveis |
| Cobertura de linhas Flutter | **2.825 / 3.224 = 87,62%**, acima dos 70% exigidos operacionalmente |
| Verificação negativa da ferramenta | Cópia temporária do LCOV com visitas zeradas: 0/3.224, inventário completo, retorno **1**; o LCOV real permaneceu intacto |
| Backend | **132 testes aprovados**; nove módulos carregados: **98,86% linhas**, **96,04% ramos**, **100% funções**, sem incluir `server.js` |
| Integrações Android separadas | **4 testes aprovados**, em `atendimento_cache_test.dart` e `fotos_pet_store_test.dart`, com `--no-uninstall` e armazenamento temporário |
| APK debug e APK release | Geração concluída; manifestos resultantes conferidos |
| Manifestos gerados | Debug: HTTP permitido pelo manifesto e limitado pela regra Dart. Release: HTTP bloqueado. Ambos: backup desabilitado e XMLs de exclusão vinculados |

Ambiente de referência: Windows, Flutter 3.47.7, Dart 3.13.5, Node 24.14.0 e emulador Android 17/API 37. Não houve alteração de versões de pacotes; `path_provider_android` permanece fixado em 2.2.23.

Para reproduzir os builds, após as dependências existentes estarem disponíveis:

```powershell
flutter build apk --debug
flutter build apk --release
```

Ao alternar modos de build neste SDK, permita a regeneração normal dos metadados de plugins pelo Flutter. Usar `--no-pub` nessa troca pode deixar o `GeneratedPluginRegistrant.java` de debug referenciando o plugin de integração, que não faz parte do release. Não edite esse arquivo gerado manualmente. O APK release foi apenas compilado, não distribuído nem instalado para teste de conexão com um backend HTTPS real.

## Limitações e revisão manual

- A API permanece acadêmica, sem autenticação e sem proteção própria por usuário; HTTPS não substitui autorização.
- O SDK/ambiente pode alterar linhas instrumentadas; gere novamente o LCOV e confira o inventário ao reproduzir. Não são alegados 70% de ramificações ou funções.
- TLS com certificado inválido foi simulado nos testes; não se desativou a validação nem se contratou um servidor HTTPS.
- Configurações de backup foram conferidas no build; não houve restauração real nem validação em todos os fabricantes. Armazenamento privado não é criptografia.
- Não foi disponibilizado o script de avaliação do professor. As evidências são reproduzíveis, sem garantia sobre heurísticas desconhecidas.
- Durante a primeira tentativa de integração desta etapa, a finalização padrão do Flutter desinstalou o pacote de uso do emulador. O diretório privado deixou de existir e não havia snapshot disponível. O banco do servidor foi preservado. A reinstalação e recarga da API foram autorizadas pelo usuário; fotos privadas e dados legados que só existiam no aparelho não são recuperados por essa recarga. Os originais da galeria não são removidos pelo aplicativo. Os comandos atuais e um teste de regressão do README exigem `--no-uninstall`.

Para revisar manualmente: reabra o app debug, confira os cadastros da API, crie/edite apenas dados de teste e consulte o cache offline. Confira a galeria e selecione novamente as fotos necessárias. Valide a rejeição de um backend HTTP público e de uma URL com credenciais usando endereços fictícios; depois retorne à configuração local padrão. Não desinstale nem limpe o armazenamento para testar backup.

A tag `etapa-08` deve ser criada pelo usuário após revisar, concluir e fazer o commit desta entrega. Não foi criada automaticamente.
