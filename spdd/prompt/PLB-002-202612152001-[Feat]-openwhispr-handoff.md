# Entregar cada gravação ao OpenWhispr

## Requirements

O Rafael quer que o que grava no Note Pro vire texto no OpenWhispr sem abrir arquivo nenhum. Esta fase liga o `watch`, que já baixa as gravações, à transcrição local do OpenWhispr, no mesmo Mac. Fica de fora o funcionamento sozinho na barra de menus (fase 3).

Definição de pronto:

- **Given** o `watch` ligado e o OpenWhispr aberto com um modelo local escolhido **When** uma gravação termina de ser baixada **Then** uma nota aparece na pasta "Plaud" do OpenWhispr, com título "AAAA-MM-DD HH:mm", o texto transcrito, a duração e o caminho do arquivo, e a saída diz "Note created: <arquivo>."
- **Given** o OpenWhispr fechado **When** uma gravação é baixada **Then** a saída diz uma vez "OpenWhispr is not open. Recordings will wait.", a gravação fica pendente e a transcrição começa em até 30 segundos depois que o app abre.
- **Given** uma gravação pendente e o `watch` parado **When** o `watch` roda de novo **Then** a pendente é entregue sem novo download.
- **Given** uma transcrição em andamento **When** outra gravação aparece no gravador **Then** ela é baixada sem esperar o fim da transcrição.
- **Given** o programa interrompido depois de criar a nota e antes de registrar **When** ele roda de novo **Then** a nota existente é reconhecida pelo caminho do arquivo e nenhuma segunda nota é criada.
- **Given** uma gravação sem fala **When** o OpenWhispr responde com texto vazio **Then** nenhuma nota é criada, a saída diz "No speech found in <arquivo>. No note created." e ela não é tentada de novo.
- **Given** nenhum modelo local escolhido no OpenWhispr **When** a entrega é tentada **Then** a saída repete a frase do OpenWhispr, que diz onde escolher, a gravação fica pendente e o download continua funcionando.
- **Given** a transcrição falha ou passa do limite 3 vezes seguidas **When** o programa desiste **Then** a saída diz "Could not transcribe <arquivo>. It will be tried again next time.", a gravação fica pendente e as outras seguem.
- **Given** uma ponte do OpenWhispr com versão diferente de 1 ou resposta fora do formato **When** a entrega é tentada **Then** a saída diz "This version of OpenWhispr is not supported. Recordings are still saved.", a entrega para até o próximo início e o `watch` continua baixando.
- **Given** gravações em `~/Music/Plaud` que nunca foram entregues **When** o Rafael roda `deliver` **Then** cada uma vira nota, da mais antiga para a mais nova, e o programa termina com código 0.
- **Given** o OpenWhispr fechado **When** o Rafael roda `deliver` **Then** a saída diz "OpenWhispr is not open. Open it and try again." e o código de saída é 8.
- **Given** uma gravação que o `deliver` não conseguiu transformar em nota **When** as outras terminam **Then** a saída diz "Some recordings have no note yet. Run deliver to try again." e o código de saída é 1.
- **Given** nenhuma gravação por entregar **When** o Rafael roda `deliver` **Then** a saída diz "Every recording was already delivered." e o código de saída é 0.
- **Given** uma pasta "Plaud" só num espaço de equipe **When** a entrega acontece **Then** essa pasta não é usada: a nota vai para uma pasta "Plaud" no espaço pessoal.
- **Given** o `watch` ligado pela primeira vez depois desta mudança **When** já existem gravações antigas na pasta **Then** elas não são entregues sozinhas.

## Entities

```mermaid
classDiagram
  class Recording {
    int sessionID
    date startedAt
    int byteCount
  }
  class Delivery {
    string fileName
    DeliveryState state
    int noteID
  }
  class DeliveryState {
    <<enumeration>>
    pending
    delivered
    withoutSpeech
  }
  class BridgeAddress {
    int port
    string token
  }
  class Transcript {
    string text
  }
  Recording "1" --> "0..1" Delivery
  Delivery "1" --> "1" DeliveryState
  Delivery "1" --> "0..1" Transcript
  BridgeAddress "1" --> "*" Transcript
```

- **Recording:** já existe (PLB-001) e não muda.
- **Delivery:** o que aconteceu com um arquivo. Guarda o nome, o estado e o número da nota, nunca o texto.
- **BridgeAddress:** onde o OpenWhispr atende agora. Vive só na memória, lido de novo a cada entrega.
- **Transcript:** o texto devolvido. Vive só na memória até a nota existir.

## Approach

1. **Estratégia da solução:** uma fila de entrega separada do Bluetooth, com as decisões num tipo que não conhece rede nem rádio, testado com um OpenWhispr de mentira. Um cliente pequeno fala com a ponte local.
2. **Decisões:**
   - Ponte local do OpenWhispr, só em 127.0.0.1, e a cópia na nuvem como escolha do Rafael no app. ADR: `docs/adr/0005-hand-recordings-to-openwhispr-on-this-mac.md`.
   - Entrega dentro do `watch`, em paralelo ao download; `deliver` para o que já estava na pasta.
   - O registro é escrito como pendente antes da transcrição e como entregue só depois que a nota existe.
   - O programa não abre o OpenWhispr nem muda ajustes dele.
3. **Tratamento de erros:** falha de entrega vira uma frase e nunca encerra o `watch`. App fechado é espera, não erro.
4. **Riscos:**
   - Uma atualização do OpenWhispr muda a ponte → conferir versão e formato, parar só a entrega.
   - A transcrição pesa no processador, perto de 6 minutos para 30 minutos de áudio → uma de cada vez.
   - O texto de uma gravação longa vem num bloco só → a nota recebe o texto como veio; melhorar a leitura fica no backlog.
   - A precisão em português não foi conferida → o Rafael lê a primeira nota no roteiro de teste.

## Structure

- `Sources/PlaudBridge/`: endereço da ponte, cliente do OpenWhispr, registro de entregas, fila de entrega; `RecordingWatch` e `Commands` ganham a ligação com a fila.
- `Tests/PlaudBridgeTests/`: fila, registro, leitura do endereço e respostas da ponte, com dados inventados e um OpenWhispr de mentira.
- `App/Info.plist`: não muda; o macOS já permite a conexão com 127.0.0.1.
- `docs/constitution.md`: regra 7 com o texto do ADR 0005, no mesmo commit.
- `docs/evidence/PLB-002/qa.md`: o teste de verdade, sem o conteúdo das notas.
- `PlaudProtocol` não muda. Nenhuma dependência externa.

## Operations

1. **BridgeAddress:** `read() -> BridgeAddress?`. Lê `~/.openwhispr/cli-bridge.json`. Arquivo ausente, incompleto ou ilegível devolve nulo, porque o app o regrava ao abrir. Não segue atalho, lê no máximo 64 KB e só aceita senha com caracteres visíveis. Recusa arquivo de outro dono ou que outros possam ler ou alterar, versão diferente de 1 e porta fora de 8200 a 8219. Cobre: app fechado e versão não suportada.
2. [P] **DeliveryLog:** `state(of: fileName)`, `markPending`, `markDelivered(noteID)`, `markWithoutSpeech` e `pending()`. Um arquivo JSON em `~/Library/Application Support/plaud-bridge`, só para o dono, trocado inteiro a cada escrita. Arquivo ilegível é guardado ao lado com outro nome e o registro recomeça vazio. Cobre: pendentes depois de reiniciar.
3. **OpenWhisprClient:** `transcribe(file, duration) -> Transcript`, `folder() -> Int`, `existingNote(for file) -> Int?` e `createNote(title, text, duration, file, folder) -> Int`. Só cinco pedidos: `POST /v1/transcribe`, `GET /v1/folders/list`, `POST /v1/folders/create`, `GET /v1/notes/list` da pasta "Plaud" e `POST /v1/notes/create`. A lista de notas é pedida com limite de 100.000, porque sem limite a ponte devolve só 100 e uma nota antiga passaria por inexistente. Endereço fixo em 127.0.0.1, sem proxy, sem seguir redirecionamento, sem cache e sem cookies. Senha recusada conta como app fechado, porque o app troca a senha ao reabrir. O espaço pessoal é o da pasta padrão "Personal"; sem ela, a entrega para como versão não suportada. Limite da transcrição: 10 minutos mais 2 vezes a duração do áudio; 15 segundos para os outros. Depende de: 1. Verificação: `scripts/test.sh`.
4. **DeliveryQueue:** `add(file)`, `resume(from:)`, `run()` para o `watch` e `deliverAll()` para o `deliver`. Uma entrega por vez, da mais antiga para a mais nova: procura a nota existente, transcreve, cria a pasta se faltar, cria a nota, registra. Com o app fechado, confere de novo a cada 30 segundos. Entre tentativas do mesmo arquivo, espera 5 segundos; erro desconhecido conta como falha dele. Três falhas seguidas do mesmo arquivo deixam-no pendente até o próximo início. Depende de: 2, 3. Cobre: app fechado, interrupção, sem fala, sem modelo e três falhas.
5. **RecordingWatch e Commands:** o `watch` põe cada arquivo salvo na fila e roda a fila ao lado do Bluetooth; ao começar, retoma as pendentes. `deliver` entrega o que está na pasta e não foi entregue, e termina. `InstanceLock` continua valendo, então `deliver` não roda junto com o `watch`. Depende de: 4. Cobre: download durante a transcrição e gravações antigas.
6. **Documentos:** regra 7 da constituição, README com o passo do OpenWhispr e o aviso sobre a cópia na nuvem, AGENTS, CHANGELOG, roadmap e backlog. Verificação: leitura e links.
7. **Roteiro de verdade**, com o Rafael presente: `deliver` com as três gravações de teste; conferir pasta, título e texto; `watch` com uma gravação nova; `watch` com o OpenWhispr fechado e depois aberto; conferir que não há nota repetida. O Rafael diz se o texto está certo. Verificação: `docs/evidence/PLB-002/qa.md`.

## Norms

- Constituição inteira, com a regra 7 na redação do ADR 0005.
- Swift 6 com concorrência estrita; Swift Testing; zero comentários e zero avisos; nenhum `try!`, `as!` ou `!` de desembrulho.
- Nenhum teste automático fala com o OpenWhispr de verdade nem cria nota nele.
- Nenhum trecho copiado do código do OpenWhispr.
- O que só foi testado com dado inventado é relatado assim.

## Safeguards

- **Funcional:**
  - Os arquivos de `~/Music/Plaud` são só lidos: a entrega não move, não renomeia e não apaga.
  - O programa não altera nem apaga nota ou pasta do OpenWhispr; só cria. Um teste trava a lista dos cinco pedidos.
  - No máximo uma nota por arquivo, mesmo com mais de 100 notas na pasta "Plaud"; um teste cobre esse caso.
  - Falha na entrega nunca para nem atrasa o download do gravador.
- **Desempenho:** uma transcrição por vez; a fila parada não faz mais que uma conferência a cada 30 segundos.
- **Segurança e privacidade:**
  - A entrega só se conecta a 127.0.0.1, nas portas 8200 a 8219. Nenhum pedido vai para a nuvem do OpenWhispr.
  - As notas só vão para o espaço pessoal, porque o OpenWhispr sempre copia espaços de equipe para a nuvem dele.
  - A senha da ponte e o texto das gravações nunca aparecem em saída, log, arquivo do projeto, teste ou commit.
  - A cópia na nuvem do OpenWhispr, se o Rafael a ligar, leva as notas; o README diz isso.
- **Integração e compatibilidade:** ponte versão 1, vista no OpenWhispr 1.12.7. Os comandos que já existem mantêm nomes, saídas e códigos. Nenhuma **QUEBRA**.
- **Fora do escopo:** separar quem falou, resumir, dividir em parágrafos, escolher ou baixar modelo, abrir o OpenWhispr, mudar ajustes dele, apagar áudio depois de transcrito, barra de menus e início automático com o Mac.
