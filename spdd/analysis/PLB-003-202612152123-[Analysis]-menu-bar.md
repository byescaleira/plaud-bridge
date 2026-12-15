# SPDD Analysis: Rodar sozinho na barra de menus

Tamanho: M — muda como o programa é ligado e visto, sobre o download e a entrega que já funcionam.

## Original Requirement

Fase 3 do roadmap: "Run on its own in the menu bar: notice the recorder, fetch what is new."

Em 2026-12-15, o Rafael respondeu "Sim, comece" a esta descrição: o programa liga sozinho com o Mac e fica na barra de menus, sem terminal; mostra se o gravador está conectado e as últimas gravações, e deixa soltar o gravador para usar o app da Plaud. Entra também descobrir por que a conexão cai de vez em quando.

Critérios de aceite:

1. Depois de ligar o Mac e entrar na conta, o programa já está na barra de menus, sem terminal.
2. Uma gravação nova vira nota sem nenhum clique, como no `watch` de hoje.
3. O ícone e o menu dizem se o gravador está conectado, sendo procurado ou solto.
4. O menu mostra as últimas gravações e o estado de cada uma.
5. Dá para soltar o gravador, usar o app da Plaud e prender de novo.
6. A conexão não cai por causa do programa durante uma gravação longa.

## Domain Concept Identification

### Existing Concepts

- **Vigia do gravador** (`RecordingWatch`): espera, conecta, confere a lista a cada 3 segundos, baixa e reconecta. Só informa por frases no terminal.
- **Fila de entrega** (`DeliveryQueue`) e **registro de entregas** (`DeliveryLog`): transformam arquivo em nota e guardam os estados pendente, entregue e sem fala. A desistência depois de 3 falhas não fica registrada.
- **Conexão com o gravador** (`RecorderLink`) e **identidade** (`IdentityStore`, nas Chaves), já guardada neste Mac.
- **Trava de uma cópia só** (`InstanceLock`): impede o terminal e outra cópia ao mesmo tempo.
- **App sem janela** (`App/Info.plist`, `scripts/build.sh`): montado dentro de `.build`, com assinatura local.

### New Concepts Required

- **Estado do programa:** o que o ícone e o menu mostram, vindo do vigia e da fila em vez de frases soltas.
- **Gravador solto:** o programa continua ligado, mas sem conexão nem busca, até o Rafael prender de novo.
- **Item de início de sessão:** o registro no macOS que liga o programa com o Mac.
- **Programa instalado:** uma cópia em lugar fixo, separada da pasta de desenvolvimento, que some a cada montagem.

### Key Business Rules

- O programa continua só lendo do gravador, com os mesmos cinco comandos. Nada no menu apaga, configura ou controla gravação.
- Com o Mac conectado, o app da Plaud não enxerga o gravador, e vice-versa. O Mac não tem como saber quem o está segurando.
- Enquanto grava, o gravador não responde à lista. O silêncio não prova que ele está gravando.
- Áudio, texto das notas, número de série e senhas não aparecem no menu nem em registro.

### Por que a conexão cai

O registro de Bluetooth do macOS, na noite de 2026-12-15, mostra duas quedas durante a gravação que começou às 21:08:32 e durou 6 min 14 s:

| Hora | Quem encerrou | Leitura |
| --- | --- | --- |
| 21:10:42 | O Mac | 130 segundos depois do início da gravação |
| 21:12:54 | O Mac | 132 segundos depois da anterior |

São as duas mensagens "Connection lost" que apareceram no terminal. O intervalo bate com a nossa própria regra: sem resposta por 2 minutos, o vigia desconecta e procura de novo. **A queda é causada pelo programa, em toda gravação com mais de 2 minutos.** Ela não perdeu nada, mas a cada corte o app da Plaud pode pegar o gravador.

Duas outras quedas têm causa diferente. A de 21:00:51 foi encerrada pelo próprio gravador, depois de o Mac acordar. A de 20:23:06, segundos antes de uma gravação, continua sem explicação.

## Strategic Approach

### Solution Direction

O mesmo programa passa a ter dois modos: aberto sem comando, fica na barra de menus; chamado com um comando, funciona no terminal como hoje. Na barra, ele roda o vigia e a fila que já existem, que passam a informar um estado em vez de só escrever frases. O menu lê esse estado, o registro de entregas e a pasta das gravações. Soltar o gravador para o vigia e encerra a conexão; prender o liga de novo. Um script instala o programa em lugar fixo, e na primeira abertura ele se registra para ligar com o Mac. O vigia deixa de cortar a conexão por silêncio de 2 minutos, porque o macOS já avisa em segundos quando a conexão cai de verdade.

### Experience Map

Desenho do agente `ux-designer`, revisto. Referência de mercado: pendente.

**Jornada**

- **Chega de:** início da sessão do Mac, sem ação. O menu só é aberto quando o ícone chama a atenção.
- **Quer:** que a gravação vire nota sem fazer nada, e usar o app da Plaud quando precisar.
- **Termina:** a nota aparece na pasta "Plaud" do OpenWhispr.

**Fluxos**

| Fluxo | Passos | Cancelar e desfazer |
| --- | --- | --- |
| Dia normal | Grava; o programa baixa, transcreve e cria a nota | Não há ação |
| Soltar o gravador | Menu, "Soltar o gravador"; usa o app da Plaud; menu, "Prender de novo" | Prender desfaz soltar. Download em curso para e continua de onde parou |
| Gravação sem nota | Menu, gravação com "Sem nota ainda", "Tentar de novo" | Fechar o menu. Nada é apagado |
| Sair | Menu, "Sair" | Volta ao abrir o programa ou reiniciar o Mac |

**Matriz de estados**

| Tela | Conteúdo | Parcial | Vazio | Carregando | Erro | Sem permissão | Offline ou sem iCloud | Limite do Pro |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Ícone da barra | Uma forma por estado, não só cor, com rótulo para o VoiceOver: conectado, procurando, baixando, solto, atenção (`ux.md` §2.5) | Baixando: forma própria, sem número (`ux.md` §2.4) | não se aplica: o ícone sempre existe | Procurando: normal e silencioso (`ux.md` §2.4) | Atenção só para o que pede ação: sem identidade, conta recusada, gravação sem nota depois de 3 falhas (`ux.md` §2.5) | Bluetooth negado: atenção (`ux.md` §2.6) | Bluetooth do Mac desligado: procurando (`ux.md` §2.7) | não se aplica: sem portão |
| Topo do menu | Uma linha com o estado em texto (`ux.md` §2.1) | "Baixando 1 de 2" com mais de uma (`ux.md` §2.2) | não se aplica: sempre há um estado | "Procurando o gravador", com a dica do app da Plaud no iPhone depois de 2 minutos (`ux.md` §2.4) | O motivo e a saída na mesma linha (`ux.md` §2.5); sem identidade, diz o comando do terminal | "Permita o Bluetooth nos Ajustes do Sistema", com o atalho para lá (`ux.md` §2.6) | "Bluetooth desligado. Esperando." (`ux.md` §2.7) | não se aplica: sem portão |
| Últimas gravações | As 5 mais novas: data e hora, duração e estado (sem regra: a quantidade) | Cada linha com o próprio estado: esperando o OpenWhispr, transcrevendo, nota criada, sem fala, sem nota (`ux.md` §2.2) | "Nenhuma gravação ainda" (`ux.md` §2.3) | "Transcrevendo" (`ux.md` §2.4) | "Sem nota ainda", com "Tentar de novo" (`ux.md` §2.5) | Pasta Música negada: o motivo no topo do menu (`ux.md` §2.6) | "Esperando o OpenWhispr abrir", com "Abrir o OpenWhispr" (`ux.md` §2.7) | não se aplica: sem portão |
| Primeira abertura | Com identidade: só o ícone, sem boas-vindas (`ux.md` §3) | não se aplica: sem etapas | Sem identidade: o topo diz o que falta (`ux.md` §2.3) | não se aplica: não há espera | Outra cópia aberta: a nova sai sem abrir nada (sem regra: o aviso) | O macOS pede o Bluetooth na primeira conexão (`ux.md` §2.6) | não se aplica: é local | não se aplica: sem portão |

- Ordem quando mais de um estado vale: atenção, solto, baixando, procurando, conectado.
- Silêncio do gravador com a conexão de pé continua "Conectado". O programa não diz que ele está gravando, porque não sabe.

**Por plataforma**

- **Mac:** menu nativo, que o teclado e o VoiceOver já percorrem. Nenhuma janela nova, nenhum atalho global.

**Crítica da versão atual**

- Não há interface: tudo o que o programa sabe sai como frase no terminal, e a janela do terminal precisa ficar aberta.

**O que não sei**

- Qual símbolo fica legível em barra clara, escura e tingida: o `ui-reviewer` confere na tela.
- Se o OpenWhispr abre direto numa nota. Sem prova disso, o menu só abre o app.

### Key Design Decisions

| Decisão | Escolha | Trade-off | Porta |
| --- | --- | --- | --- |
| Assinatura do programa | Certificado de desenvolvimento da Apple, criado pelo Rafael no Xcode | Uma identidade estável evita que o macOS trate cada versão como um programa novo e peça de novo as Chaves e o Bluetooth; em troca, o Rafael entra na conta Apple no Xcode deste Mac | pergunta (Rafael aceitou em 2026-12-15) |
| Forma | Menu nativo, sem painel nem janela | Menor e acessível de fábrica; sem barra de progresso nem áudio | veto |
| Ligar com o Mac | Registrado na primeira abertura, com a opção de desligar no menu | Atende ao pedido; o macOS mostra o aviso dele de novo item | veto |
| Soltar o gravador | Até o Rafael prender de novo; ao reiniciar o Mac, volta preso | Sem surpresa no meio do uso do app da Plaud; se ele esquecer, as gravações esperam no aparelho, e o ícone mostra "solto" | veto |
| Avisos na tela | Nenhum; só o ícone | Sem mais uma permissão nem interrupção; um problema só é visto ao olhar a barra | veto |
| Onde fica instalado | `/Applications`, por um script | Não some ao montar uma versão nova; atualizar é rodar o script | veto |
| Silêncio do gravador | Manter a conexão enquanto o macOS disser que ela existe; recomeçar só depois de 30 minutos sem resposta | Acaba com os cortes nas gravações longas; se o aparelho travar com a conexão de pé, a espera é de até 30 minutos, em vez de 2 | veto |
| Sono do Mac | Só impedir durante download e transcrição | Hoje o programa impede o Mac de dormir sozinho o tempo todo, o que não serve para algo sempre ligado; com o Mac dormindo, a gravação espera | veto |
| Idioma do menu | Inglês e português, conforme o Mac, em vez dos 10 idiomas do padrão | É uma ferramenta pessoal; o terminal continua em inglês | veto |
| Comandos do terminal | Continuam; com o programa aberto, dizem que ele já está rodando | Nada se perde | reversível |
| Intervalo da lista | 3 segundos, como hoje, até medir a bateria | Mantém o comportamento provado | reversível |
| Estado "sem nota" | Vem da fila em memória; ao reabrir, a gravação volta a ser tentada | Sem mudar o arquivo salvo | reversível |
| Interface pronta do Mac | Só o que vem no macOS, sem dependência externa | Mantém o projeto sem dependências | reversível |

### Alternatives Considered

- **Painel com janela própria:** mais espaço, mas não há o que editar nem ler ali.
- **Continuar com assinatura local:** não exige conta, mas o macOS pode repetir os pedidos de permissão a cada versão, e o registro para ligar com o Mac pode não ser aceito.
- **Certificado feito à mão:** evita a conta Apple, mas exige confiar num certificado próprio nas Chaves, e não achei confirmação de que resolve os pedidos repetidos.
- **Extensão ou cópia modificada do OpenWhispr:** recusada na fase 2 pelo custo de manter a cada versão dele.
- **Soltar por tempo, com volta automática:** pode tirar o gravador do app da Plaud no meio do uso.

## Risk & Gap Analysis

| Critério de aceite | Coberto pela direção? | Lacuna ou risco |
| --- | --- | --- |
| 1. Liga com o Mac | sim | Precisa de teste com reinício de verdade, e de prova com a assinatura escolhida |
| 2. Nota sem clique | sim | O OpenWhispr precisa abrir com o Mac; essa opção é dele |
| 3. Estado do gravador | sim | O Mac não sabe se é o app da Plaud que o segura; o menu só sugere |
| 4. Últimas gravações | sim | Nenhuma |
| 5. Soltar e prender | parcial | Falta provar no aparelho que o app da Plaud conecta logo depois de soltar |
| 6. Sem cortes nossos | sim | Precisa de uma gravação com mais de 5 minutos e nenhuma queda |

- **Riscos:**
  - O app da Plaud para Mac está instalado e marcado para abrir com a sessão; ele pode disputar o gravador → o README explica como desligar, e quem decide é o Rafael.
  - Com a conexão aberta o dia todo, a bateria do gravador pode durar menos → medir por um dia e, se pesar, aumentar o intervalo.
  - Trocar a assinatura muda a identidade do programa → o macOS deve pedir as Chaves e o Bluetooth mais uma vez; a identidade guardada não é pedida de novo à Plaud.
  - Um erro que hoje encerra o `watch` encerraria um programa sem terminal → na barra, ele fica aberto, com o motivo no menu.
- **Lacunas:** nenhuma outra sem padrão.
- **Quebra:** nenhuma. As gravações, o registro de entregas e os comandos do terminal continuam iguais.
