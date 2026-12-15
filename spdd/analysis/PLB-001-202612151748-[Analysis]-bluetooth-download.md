# SPDD Analysis: baixar uma gravação do Note Pro por Bluetooth

Tamanho: L para o projeto, M para esta fase. Motivo: protocolo sem documentação oficial, criptografia e credencial da conta. Sem interface além da janela de login da Plaud, então não há Experience Map.

## Original Requirement

> "eu queria mais criar tipo um extension ou um mod para o openwhispr para conectar direto no bluetooth do meu device plaud"

> "sim, crie, aproveite e crie um repo no github, mais um projeto do byescaleira-workspace."

Critérios de aceite desta fase, apresentados ao Rafael antes do "sim, crie":

1. Um script próprio, só com conectar, listar e baixar, sem comando de apagar nem de mudar configurações.
2. O Rafael entra na conta da Plaud uma única vez, numa janela; a senha não passa pelo agente.
3. As chaves do aparelho ficam nas Chaves do macOS.
4. O efeito das chaves sobre o app da Plaud é investigado antes de pedi-las.
5. Um teste com uma gravação de 10 segundos sem importância.

A entrega ao OpenWhispr é a fase 2.

## Domain Concept Identification

### Existing Concepts

O repositório ainda não tem código. O que se sabe do aparelho:

- **Anúncio Bluetooth** (lido do aparelho em 2026-12-15, sem conectar): protocolo 20, modelo 883, firmware 1.0.4. O anúncio completo só apareceu com os apps da Plaud fechados.
- **Protocolo 20** (documentado em [plaude-archiver](https://github.com/roopen219/plaude-archiver), MIT): o autor relata ter baixado e decifrado uma gravação de 7,9 s num Note Pro modelo 881 com firmware 1.0.0. Não foi reproduzido aqui.

### New Concepts Required

- **Identidade do aparelho:** assinatura do número de série, par de chaves RSA e id da conta. Sem ela, o gravador não abre a sessão.
- **Sessão cifrada:** o canal que o gravador abre depois de conferir a identidade.
- **Gravação:** início, tamanho e conteúdo cifrado, que vira um áudio Ogg Opus.
- **Login na Plaud:** usado uma vez, só para obter a identidade.

### Key Business Rules

- O gravador é só leitura: a gravação continua nele depois do download.
- A chave pública só é enviada ao gravador se ele pedir. Nesta fase, se pedir, o programa para, porque isso indicaria um aparelho sem vínculo.
- Download incompleto nunca aparece como pronto.
- Protocolo diferente de 20: o programa para e diz qual encontrou.

## Strategic Approach

### Solution Direction

Um programa de Mac em Swift, com Bluetooth e criptografia nativos do sistema e sem dependência externa. A parte do protocolo e da criptografia fica separada da parte que fala com o rádio, para ser testada inteira com dados de exemplo antes de tocar no aparelho. O login abre a página da própria Plaud numa janela; o programa obtém a identidade, guarda nas Chaves e descarta o acesso à conta. A partir daí, listar e baixar não usam a internet.

A ordem de risco é: testes sem aparelho, depois identidade, depois listar, depois baixar 10 segundos, e só então uma gravação longa.

### Key Design Decisions

| Decisão | Escolha | Trade-off | Porta |
| --- | --- | --- | --- |
| Obter as chaves na conta da Plaud | Sincronizar todas as gravações no app da Plaud antes e só então pedir as chaves, uma vez | É o único caminho conhecido para o Bluetooth direto, mas ninguém documentou se o servidor devolve o mesmo par ou cria outro | pergunta (Rafael escolheu esta opção em 2026-12-15) |
| Linguagem | Swift, com app mínimo assinado localmente | O macOS exige um app para dar permissão de Bluetooth; Python seria mais rápido de escrever e pior de manter | veto |
| Código do plaude-archiver | Implementação própria a partir do protocolo, com crédito no repositório | Mais trabalho; evita os comandos de apagar e configurar que o app deles tem | veto |
| Visibilidade | Repositório privado | Ninguém mais aproveita; em troca, a interface interna da Plaud não fica exposta em nome do Rafael | veto |
| Nome e código | `plaud-bridge` e `PLB` | Nome descritivo, com a marca de terceiro; serve enquanto for privado | reversível |
| Formato do arquivo salvo | Ogg Opus, como sai do aparelho | Sem perda; o OpenWhispr declara aceitar OGG | reversível |

### Alternatives Considered

- **CLI oficial da Plaud:** caminho com apoio da empresa, mas o áudio passa pela nuvem. Fica como plano B.
- **Fork do OpenWhispr:** o app não tem extensões nem Bluetooth, e o fork teria de acompanhar cada versão.
- **Usar o app do plaude-archiver:** apaga gravações e muda configurações; não atende ao "só leitura".
- **OpenPlod:** não tem caminho pronto para obter a identidade e abre uma API na rede local.

## Risk & Gap Analysis

| Critério de aceite | Coberto pela direção? | Lacuna ou risco |
| --- | --- | --- |
| 1. Só conectar, listar e baixar | sim | Nenhuma |
| 2. Login uma vez, sem senha no agente | parcial | Login com Google ou Apple pode ser recusado numa janela embutida |
| 3. Chaves nas Chaves do macOS | sim | Nenhuma |
| 4. Efeito das chaves sobre o app | parcial | Investigado sem resposta conclusiva; ver o primeiro risco |
| 5. Teste com 10 segundos | parcial | Nada foi provado no modelo 883 com firmware 1.0.4 |

- **Riscos:**
  - Pedir as chaves pode criar um par novo. Uma fonte diz que volta sempre o mesmo, sem garantia e sem mostrar teste; se mudar, gravações antigas cifradas podem ficar ilegíveis e o app pode precisar parear de novo → sincronizar tudo antes, pedir uma vez só, guardar a cópia nas Chaves e conferir em seguida se o app da Plaud ainda conecta.
  - A Plaud pode mudar a interface ou considerar o uso fora dos termos → manter o plano B e não depender da internet depois da identidade.
  - O firmware 1.1.6 pode trocar o protocolo → não atualizar até o teste passar.
  - Gravação longa pode cair no meio → retomar do ponto em que parou e conferir o tamanho final.
  - A verificação de integridade do protocolo não está documentada por completo → conferir tamanho e decodificação do áudio, e dizer isso no resultado.
- **Lacunas:** o formato da lista de gravações neste firmware só se confirma com uma lista real.
- **Quebra:** nenhuma no repositório. No aparelho e na conta, o risco é o das chaves.
