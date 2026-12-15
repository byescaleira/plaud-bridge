# SPDD Analysis: entregar cada gravação ao OpenWhispr

Tamanho: M. Motivo: integra com outro app, guarda estado novo e toca duas regras da constituição. Sem tela própria, então não há Experience Map.

## Original Requirement

> "eu queria mais criar tipo um extension ou um mod para o openwhispr para conectar direto no bluetooth do meu device plaud"

> "Sim, comece" (2026-12-15, à pergunta "Posso começar a análise da fase 2, a entrega ao OpenWhispr?")

Roadmap, fase 2: entregar cada gravação nova ao OpenWhispr, que transcreve no próprio Mac e cria a nota.

Critérios de aceite propostos:

1. Uma gravação baixada pelo `watch` vira uma nota no OpenWhispr sem nenhuma ação do Rafael.
2. O áudio e o texto não saem do Mac por causa deste projeto.
3. Com o OpenWhispr fechado, nada se perde: a gravação fica na fila e é entregue depois.
4. Nenhuma gravação vira duas notas.
5. Uma falha na transcrição nunca atrapalha o download do gravador.

## Domain Concept Identification

### Existing Concepts

- **Gravação baixada:** `AAAA-MM-DD HH.mm.ss.ogg` em `~/Music/Plaud`, já conferida (PLB-001).
- **`watch`:** comando que segura a conexão e baixa cada gravação nova (PLB-001).
- **Ponte local do OpenWhispr** (lida no código do app instalado, versão 1.12.7): com o app aberto, atende só em 127.0.0.1, numa porta entre 8200 e 8219. O endereço e uma senha que muda a cada início ficam em `~/.openwhispr/cli-bridge.json`, legível só pelo dono. Ela recebe o caminho de um arquivo de áudio e devolve o texto, transcrito pelo modelo local escolhido no app. Ela também cria pasta e nota.

### New Concepts Required

- **Entrega:** o par gravação e nota criada, com o estado pendente, entregue ou recusada.
- **Registro de entregas:** o que já foi entregue, para não repetir. Guarda nome do arquivo e número da nota, nunca o texto.

### Key Business Rules

- O arquivo em `~/Music/Plaud` é a fonte: a entrega só lê.
- Só a transcrição local é usada. Os caminhos de nuvem do OpenWhispr não são chamados.
- Gravação sem fala vira aviso, não nota vazia.
- A senha da ponte é lida a cada uso, vai só para 127.0.0.1 e nunca aparece em saída, log ou arquivo.

## Strategic Approach

### Solution Direction

Depois de salvar uma gravação, o `watch` a põe numa fila. Uma etapa separada do Bluetooth pega a fila, pede o texto à ponte do OpenWhispr e cria a nota com título, texto, duração e arquivo de origem. O registro só marca como entregue depois que a nota existe. Se o app estiver fechado, a fila espera e tenta de novo. Um comando à parte entrega o que já estava na pasta.

### Key Design Decisions

| Decisão | Escolha | Trade-off | Porta |
| --- | --- | --- | --- |
| Caminho até o OpenWhispr | Ponte local do próprio app | Não exige fork nem instalar nada; em troca, a parte de transcrever não está na documentação que vem com o app e pode mudar numa atualização | veto |
| Quando entregar | Dentro do `watch`, sem bloquear o download | Um comando só para o dia a dia; a transcrição usa bastante processador enquanto o Mac baixa | veto |
| Gravações que já estão na pasta | Só por um comando à parte | As três de teste não viram notas de surpresa | reversível |
| OpenWhispr fechado | Esperar e tentar de novo; não abrir o app | O Rafael decide quando o app roda | reversível |
| Onde fica a nota | Pasta "Plaud" no espaço pessoal, título com data e hora | Separa as gravações das notas escritas à mão | reversível |
| Separação por pessoa | Fora desta fase | A ponte não oferece; fica no backlog | veto |
| Regra 7, que só permite contato com a Plaud | ADR que libera o endereço local 127.0.0.1, só para o OpenWhispr | A regra fala em rede, e a ponte não sai do Mac, mas o texto atual não faz essa exceção | pergunta (Rafael aceitou em 2026-12-15) |
| Regra 6 e a cópia na nuvem do OpenWhispr | Entregar a nota e avisar no README que essa cópia é uma opção do OpenWhispr | Se o Rafael ligar a cópia na nuvem, as notas sobem; a ponte não informa se ela está ligada | pergunta (Rafael aceitou em 2026-12-15) |

### Alternatives Considered

- **CLI do OpenWhispr pelo npm:** fala com a mesma ponte, mas exige Node e traz um modo de nuvem que o projeto não quer.
- **Escrever no banco de dados do OpenWhispr:** arriscado com o app aberto e quebra a cada versão.
- **Controlar a tela do app:** frágil e toma o Mac do Rafael.
- **Transcrever por conta própria, sem o OpenWhispr:** repete o que ele já faz e foge do pedido.

## Risk & Gap Analysis

Verificado neste Mac em 2026-12-15, sem mostrar o conteúdo: as três gravações do Note Pro foram aceitas em `.ogg` e transcritas pelo modelo local `cohere-transcribe-2.0` em 10,0 s, 3,9 s e 2,9 s. Ninguém conferiu ainda se o texto está certo.

Um arquivo de 30 minutos, feito repetindo a gravação de 18 segundos, levou 342 s (perto de 6 minutos) e devolveu 3.820 palavras, perto das 3.800 esperadas. Enquanto isso, o OpenWhispr usou cerca de quatro núcleos do processador. O texto volta num bloco só, sem parágrafos e sem marca de tempo.

| Critério de aceite | Coberto pela direção? | Lacuna ou risco |
| --- | --- | --- |
| 1. Nota sem ação do Rafael | sim | Criar nota pela ponte foi lido no código, não testado |
| 2. Nada sai do Mac | parcial | Depende da cópia na nuvem do OpenWhispr. O padrão é desligada, e nenhuma nota tinha cópia na nuvem em 2026-12-15; o ajuste não foi conferido na tela |
| 3. Fila com o app fechado | sim | Nenhuma |
| 4. Sem nota repetida | parcial | Se o programa parar entre criar a nota e registrar, pode repetir; conferir pelo arquivo de origem antes de criar |
| 5. Falha não atrapalha o download | sim | A fila precisa rodar separada do Bluetooth |

- **Riscos:**
  - Uma atualização do OpenWhispr muda a ponte → conferir a versão da ponte antes de usar e parar a entrega com uma frase clara, sem afetar o download.
  - Outro programa do Rafael atende na porta → a senha do arquivo só vale para o app; resposta sem o formato esperado é recusada.
  - Nenhum modelo local escolhido no OpenWhispr → repetir a frase que a ponte devolve, que diz onde escolher.
- **Lacunas:** leitura de um texto longo sem parágrafos; precisão do texto em português, com mais de uma pessoa falando e com o gravador longe.
- **Quebra:** nenhuma.
