# Baixar uma gravação do Note Pro por Bluetooth

## Requirements

O Rafael quer ouvir e transcrever no Mac o que gravou no Plaud Note Pro, sem passar o áudio pela nuvem. Esta fase prova que uma gravação sai do aparelho por Bluetooth, chega inteira e toca. Fica de fora a entrega ao OpenWhispr (fase 2) e o funcionamento sozinho na barra de menus (fase 3).

Definição de pronto:

- **Given** o Note Pro ligado e os apps da Plaud fechados **When** o Rafael roda `scan` **Then** a saída mostra modelo 883, firmware 1.0.4 e protocolo 20, e nunca o número de série.
- **Given** nenhum aparelho Plaud anunciando **When** 40 segundos passam **Then** a saída diz "No Plaud recorder found. Close the Plaud apps and wake the recorder." e o código de saída é 2.
- **Given** um aparelho com protocolo diferente de 20 **When** o programa lê o anúncio **Then** ele não conecta, diz "Unsupported protocol <N>." e sai com 3.
- **Given** nenhuma identidade guardada e as gravações já sincronizadas no app da Plaud **When** o Rafael roda `identity --synced` e entra na conta na janela **Then** a identidade fica nas Chaves, o acesso à conta é descartado e a saída diz "Identity saved."
- **Given** o comando `identity` sem `--synced` **When** ele roda **Then** nada é pedido à Plaud, a saída diz "Sync every recording in the Plaud app first, then run identity --synced." e o código de saída é 4.
- **Given** uma identidade já guardada, completa ou só com a resposta bruta **When** o Rafael roda `identity --synced` **Then** nenhum par de chaves novo é pedido.
- **Given** a janela de login fechada antes de entrar **When** ela fecha **Then** nada é guardado, a saída diz "Sign-in cancelled." e o código de saída é 5.
- **Given** a identidade guardada **When** o Rafael roda `list` **Then** cada gravação aparece com número, data e hora de início e tamanho, da mais nova para a mais velha.
- **Given** o aparelho recusa a identidade **When** o programa tenta abrir a sessão **Then** a saída diz "The recorder refused this account (status <N>)." e o código de saída é 6, sem nova tentativa.
- **Given** uma gravação de cerca de 10 segundos **When** o Rafael roda `download 1` **Then** um arquivo `AAAA-MM-DD HH.mm.ss.ogg` aparece em `~/Music/Plaud`, abre no Mac com a duração esperada, e a gravação continua no aparelho.
- **Given** o download cai no meio **When** a conexão volta em até 3 tentativas **Then** ele continua do último byte recebido.
- **Given** o download não se completa depois de 3 tentativas sem avanço **When** o programa desiste **Then** nenhum `.ogg` é criado, a parte recebida fica guardada para retomar e o código de saída é 7.
- **Given** a identidade guardada **When** o Rafael roda `watch` **Then** o programa espera o gravador sem prazo, conecta quando ele se anuncia, segura a conexão e confere a lista a cada 3 segundos, até ser parado com Control-C.
- **Given** o `watch` conectado **When** uma gravação aparece com o mesmo tamanho em duas listas seguidas e ainda não está em `~/Music/Plaud` **Then** ela é baixada com as mesmas conferências do `download`, sem sobrescrever nada, e continua no aparelho. Cada gravação é baixada no máximo uma vez por execução, mesmo que o arquivo saia da pasta.
- **Given** o `watch` conectado **When** o gravador não responde à lista, como acontece enquanto grava **Then** a conexão é mantida por até 30 minutos desde a última resposta, enquanto o Bluetooth disser que ela existe; depois disso o programa desconecta e volta a procurar.
- **Given** o `watch` e uma gravação recusada ou que não passa na conferência **When** o erro acontece **Then** a saída diz o motivo, essa gravação não é tentada de novo até o próximo início e as outras continuam.
- **Given** o `watch` ligado **When** o Bluetooth do Mac desliga, como ao fechar a tampa **Then** a saída diz uma vez "Bluetooth is off. Waiting for it to come back.", o programa continua ligado e volta a procurar o gravador em até 3 segundos depois que o Bluetooth volta. Sem permissão de Bluetooth, ele para com a mensagem de hoje.
- **Given** a primeira identidade obtida **When** o Rafael abre o app da Plaud **Then** o registro de QA diz se o app ainda conecta ao aparelho.

## Entities

```mermaid
classDiagram
  class Advertisement {
    int model
    string firmware
    string serial
    int protocolVersion
  }
  class DeviceIdentity {
    string userID
    string serial
    data serialSignature
    data privateKey
  }
  class AccountSignature {
    string userID
    string serial
    data signature
  }
  class SecureSession {
    data key
    data nonce
    data additionalData
    int lastSent
    int lastReceived
  }
  class Recording {
    int sessionID
    date startedAt
    int byteCount
  }
  class EncryptedRecording {
    int headerSize
    int startCounter
    data nonce
    data wrappedKey
  }
  Advertisement "1" --> "1" AccountSignature
  AccountSignature "1" --> "1" DeviceIdentity
  DeviceIdentity "1" --> "*" SecureSession
  SecureSession "1" --> "*" Recording
  Recording "1" --> "1" EncryptedRecording
```

- **Advertisement:** o que o aparelho anuncia sem conexão.
- **DeviceIdentity:** o que o aparelho exige para abrir a sessão; mora só nas Chaves, com o número de série que identifica o gravador do Rafael.
- **AccountSignature:** a assinatura do número de série, guardada nas Chaves antes do pedido das chaves. Com a resposta bruta, permite terminar sem pedir de novo.
- **SecureSession:** o canal cifrado de uma conexão; morre com ela.
- **Recording:** uma linha da lista do aparelho.
- **EncryptedRecording:** o arquivo como sai do aparelho, antes de virar Ogg Opus.

## Approach

1. **Estratégia da solução:** pacote Swift com uma biblioteca pura para protocolo e criptografia, testada sem aparelho, e um app de linha de comando para rádio, login e arquivos. A fonte do protocolo é o [plaude-archiver](https://github.com/roopen219/plaude-archiver) (MIT), lido como documentação; a implementação é própria.
2. **Decisões:**
   - Só leitura, com lista fechada de comandos: conexão, lista, início e parada de download. ADR: `docs/adr/0002-read-only-device-access.md`.
   - Chaves pedidas uma vez, com a resposta bruta guardada antes de ser interpretada. Por decisão do Rafael em 2026-12-15, depois de sincronizar tudo. ADR: `docs/adr/0003-request-device-keys-once.md`.
   - Programa dentro de um app assinado, porque o macOS só dá permissão de Bluetooth a um app. Desde o PLB-003, a assinatura usa o certificado de desenvolvimento da Apple quando ele existe, e é local sem ele (`docs/adr/0007-sign-with-an-apple-development-certificate.md`). Um script abre o app e mostra a saída no terminal.
   - Gravações em `~/Music/Plaud`, e não em Documentos, que pode sincronizar com o iCloud.
   - macOS 26 como mínimo, padrão de `defaults.md`.
   - Comando `watch`, iniciado à mão no terminal, que segura a conexão; desde o PLB-003, a barra de menus faz o mesmo sem terminal. Por decisão do Rafael em 2026-12-15: o aparelho só se anuncia quando ninguém está conectado a ele, e o app da Plaud no telefone o segura em segundo plano. Segurar a conexão evita disputar o gravador a cada comando.
3. **Tratamento de erros:** cada falha tem uma frase em inglês e um código de saída próprio, sem despejar dado bruto. Falha de rede ou de leitura da resposta da Plaud nunca repete o pedido das chaves sozinha.
4. **Riscos:**
   - O par de chaves pode ser novo → sincronizar antes, pedir uma vez, conferir o app depois. A assinatura do aparelho, que se pode pedir de novo sem mudar, vem primeiro e prova que login, região e leitura da resposta funcionam.
   - O modelo 883 pode se comportar diferente do 881 → `list` antes de `download`, e 10 segundos antes de uma gravação longa.
   - A janela pode recusar login com Google ou Apple → parar e relatar; nunca pedir que o Rafael cole o acesso no chat.
   - Com o Mac conectado, o app da Plaud provavelmente não conecta → o `watch` só roda quando iniciado e solta o gravador ao parar; na barra de menus, "Soltar o gravador" (PLB-003).
   - O gasto da bateria do gravador com a conexão aberta não é conhecido → medir no teste da gravação longa.
   - O fim do protocolo traz uma soma de verificação sem algoritmo conhecido → conferir o tamanho exato e a soma de cada página Ogg.

## Structure

- `Package.swift`: biblioteca `PlaudProtocol`, executável `plaud-bridge` e alvo de testes; nenhuma dependência externa.
- `Sources/PlaudProtocol/`: anúncio, pacotes, sessão cifrada, lista, remontagem do download, decifragem e conferência do Ogg. Não importa Bluetooth, interface nem rede.
- `Sources/PlaudBridge/`: rádio, janela de login, cliente da Plaud, Chaves, arquivos, etapas de identidade, de retomada e de espera, trava de instância única e comandos.
- `Tests/PlaudProtocolTests/` e `Tests/PlaudBridgeTests/`: testes com dados inventados; `Tests/Fixtures/`: os dados inventados que os dois usam.
- `App/Info.plist`: identificador `com.byescaleira.plaud-bridge` e o texto da permissão de Bluetooth.
- `scripts/build.sh`, `scripts/test.sh`, `scripts/run.sh`.
- `docs/adr/0002-…`, `docs/adr/0003-…`, `docs/evidence/PLB-001/qa.md`, `THIRD_PARTY.md`.

## Operations

1. **Advertisement:** `parse(manufacturerData) -> Advertisement?`. Confere o fabricante 0x005D; lê três campos com tamanho na frente (modelo, versão, série) pula um byte de função desconhecida (0x44 no aparelho do Rafael) e lê a versão do protocolo em dois bytes. Todo inteiro é little-endian. Dado curto ou incoerente devolve nulo. Cobre: `scan` e protocolo diferente de 20.
2. [P] **Packets:** monta só cinco mensagens: blocos da assinatura (0xFE10, até 100 bytes por bloco), apresentação (1), lista (26), início do download (28) e parada (29). A apresentação leva o id da conta preenchido com "0" até 32 caracteres. Não existe construtor genérico público que aceite um número de comando. Verificação: `scripts/test.sh`.
3. [P] **SecureSession:** `open(secret, privateKey)` abre o segredo com RSA PKCS#1 v1.5, separa chave (32), nonce (12) e dado adicional (12) e exige que o resto confira com "PLAUD.AI". `seal(packet)` numera a partir de 2 e cifra com ChaCha20-Poly1305; `unseal(data)` descarta número repetido ou menor e pacote que não autentica. Verificação: `scripts/test.sh`.
4. **RecordingList:** `append(packet)` junta respostas até o total anunciado, com 10 bytes por entrada (início, tamanho e dois bytes ignorados), sem repetir gravação. Cobre: `list`.
5. **TransferAssembler:** `accept(packet) -> progress | gap | finished`. Ignora pacote de outra gravação e repetido; acusa lacuna; termina na marca 0xFFFFFFFF ou no pacote 29. Só é completo com o tamanho exato da lista. Cobre: queda no meio.
6. **RecordingDecryptor:** confere a marca "PLAUD.AI" versão 1, abre a chave do arquivo com a chave privada e decifra o corpo com ChaCha20 a partir do contador do cabeçalho. Tamanho de segmento diferente de zero é recusado com mensagem própria. O arquivo que já vem em Ogg passa direto. Depende de: 3.
7. **OggValidator:** percorre as páginas, confere a soma de cada uma e calcula a duração. Verificação: `scripts/test.sh`, com um Ogg inventado e outro corrompido.
8. **IdentityStore:** `load()`, `save(identity)` e `saveRawKeyResponse(data)` nas Chaves, só neste Mac e sem sincronizar com o iCloud. `claimKeyRequest()` marca o pedido das chaves de forma atômica e falha se ele já foi feito. Cobre: identidade já guardada.
9. **LoginWindow:** abre `https://web.plaud.ai/` numa janela sem memória entre sessões, espera o acesso aparecer e fecha. O acesso vive só na memória. O título mostra o endereço aberto, e a página principal só navega por https. Cobre: janela fechada antes de entrar.
10. **PlaudAccount:** `serialSignature(serial)` e `requestKeys()`. `IdentitySetup.run()` decide a ordem: assinatura primeiro, marca do pedido, pedido das chaves, resposta bruta guardada qualquer que seja o status. Durante o pedido, o programa ignora sinais de encerramento. A marca só é desfeita se a conexão nem chegou a começar. Segue no máximo um redirecionamento de região, e só para `https` em `plaud.ai` ou subdomínio. Depende de: 8, 9.
11. **RecorderLink:** `scan()`, `connect(identity)`, `list()` e `download(recording, from)`. Quando o Bluetooth desliga, a conexão deixa de valer na hora. `connect` só aceita o número de série guardado e ignora os outros; para `identity`, a busca continua por 8 s e recusa se houver mais de um gravador. A parada (29) espera a resposta 30, que só é recebida. Se o aparelho pedir a chave pública (0xFE11) ou usar a sessão nova (0xFE30), desconecta e relata. Esperas: 40 s para achar, 15 s por resposta, 20 s por pacote de áudio, 5 s para parar. Depende de: 1 a 5.
12. **Commands:** `scan`, `identity --synced`, `list`, `download <número>` e `watch`, com as frases e os códigos da definição de pronto. Grava a parte recebida fora de `~/Music/Plaud` e só move o `.ogg` para lá depois de conferido; não sobrescreve arquivo existente. `ResumingTransfer` retoma do último byte, com 1,5 s entre tentativas. `InstanceLock` impede duas cópias do programa ao mesmo tempo. `RecordingWatch` decide, sem conhecer o Bluetooth, quando conectar, listar, baixar, esperar em silêncio e reconectar; para em protocolo não suportado, conta recusada e falta de permissão de Bluetooth; com o Bluetooth desligado, espera. O Mac não dorme sozinho enquanto o programa roda. Depende de: 6, 7, 10, 11.
13. **Scripts e documentos:** build do app com assinatura, pelo certificado quando existe, e hardened runtime, testes, execução com a saída no terminal; README, AGENTS, CHANGELOG e o crédito ao plaude-archiver. Verificação: `scripts/build.sh` sem aviso.
14. **Roteiro no aparelho**, com o Rafael presente: `scan`; sincronizar tudo no app; `identity --synced`; conferir se o app da Plaud ainda conecta; fechar o app; `list`; `download` de 10 segundos; conferir que a gravação continua no aparelho; `download` de uma gravação longa, anotando o tempo; `watch` com uma gravação nova e com uma de mais de 2 minutos, anotando a bateria. Verificação: `docs/evidence/PLB-001/qa.md`.

## Norms

- Constituição, regras 3 a 9: aparelho só leitura, só o gravador do Rafael, credencial nas Chaves, gravação no Mac, rede só da Plaud, zero comentários e zero avisos, testes antes do aparelho.
- Swift 6 com concorrência estrita; Swift Testing; criptografia só dos frameworks da Apple, com exceção do ChaCha20 sem autenticação, que vem do CommonCrypto ou de implementação própria conferida com os vetores da RFC 8439.
- Nenhum `try!`, `as!` ou `!` de desembrulho.
- Nenhum trecho copiado do plaude-archiver; se algum for indispensável, entra com o aviso da licença MIT.
- O que só foi testado com dado inventado é relatado assim.

## Safeguards

- **Funcional:**
  - O programa envia ao aparelho só os comandos 0xFE10, 1, 26, 28 e 29. Um teste trava essa lista; apagar (30, 31 e 104), relógio (4), ajustes (8) e gravação (20 a 23) não existem no código.
  - A chave pública nunca é enviada ao aparelho.
  - O par de chaves é pedido no máximo uma vez; falha depois do pedido não gera outro.
  - O `watch` segue as mesmas regras de conexão e envia os mesmos cinco comandos.
  - Nenhum `.ogg` é entregue com tamanho diferente do anunciado ou com página corrompida.
- **Desempenho:** memória abaixo de 200 MB numa gravação de 100 MB; a velocidade do Bluetooth é medida e relatada, sem promessa.
- **Segurança e privacidade:**
  - Acesso, chaves, assinatura, id da conta e número de série nunca aparecem em saída, log, teste ou commit.
  - O acesso à conta não é gravado em disco.
  - Nenhum áudio sai do Mac. A internet só é usada pelo comando `identity`, com a Plaud; a entrega ao OpenWhispr, neste Mac, é do PLB-002.
- **Integração e compatibilidade:** só protocolo 20. Firmware novo com outro protocolo para com mensagem, sem tentar conectar.
- **Fora do escopo:** apagar ou marcar gravações, atualizar firmware, transcrever, chamar o OpenWhispr, barra de menus, início automático com o Mac, Wi-Fi, outros modelos e qualquer envio.
