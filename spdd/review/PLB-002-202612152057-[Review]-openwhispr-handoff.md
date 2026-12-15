# Revisão contra o canvas: entregar cada gravação ao OpenWhispr

- **Canvas:** `spdd/prompt/PLB-002-202612152001-[Feat]-openwhispr-handoff.md`, mais as linhas do `watch` no PLB-001
- **Intervalo:** `8375d03..1529fd3`
- **Veredito:** Needs Rework, por uma prova que falta. Nenhum desvio de comportamento.
- **Re-revisão em `1529fd3..efb1ad2`:** Ready to Merge. O achado 1 foi resolvido e não há bloqueador novo. Os achados 2 a 7 foram escritos nos canvases.

| Seção | Estado | Achados |
| --- | --- | --- |
| Requirements | desvio | 1 |
| Entities, Approach, Structure | ok | 0 |
| Operations | desvio leve | 2 |
| Norms, Safeguards | ok | 0 |
| Sincronia | desvio | 2 |

## Achados

| Nº | Severidade | Achado | Próximo passo |
| --- | --- | --- | --- |
| 1 | crítica | O cenário "gravações antigas não são entregues sozinhas" não tem teste nem passo no roteiro; o código cumpre | Corrigido com o teste `resumesOnlyRecordingsThatWereAlreadyPending` |
| 2 | importante | As assinaturas de Operations 3 e 4 e a entidade BridgeAddress diferem do código | `spdd-sync` |
| 3 | importante | Resposta 401 é tratada como app fechado, sem constar do canvas | `spdd-prompt-update` |
| 4 | importante | Pausa de 5 s entre tentativas e erro desconhecido contado como falha do arquivo, sem constar do canvas | `spdd-prompt-update` |
| 5 | importante | Endereço da ponte pela metade é tratado como app fechado; limite de 64 KB, recusa de atalho e senha só com ASCII visível não constam | `spdd-prompt-update` |
| 6 | importante | Safeguards do PLB-001 dizem que a rede só é usada pelo `identity` | `spdd-sync` |
| 7 | informativa | Operation 11 do PLB-001 não cita a queda do estado pronto quando o Bluetooth desliga | `spdd-sync` |
| 8 | informativa | A mensagem de uso agora lista `watch` e `deliver` | Aceito |

## Desvio de intenção

- **Acréscimo não autorizado:** nenhum que mude o que o Rafael vê. Os endurecimentos do achado 5 são de segurança.
- **Omissão:** só de prova, no achado 1.
- **Divergência:** só nas assinaturas do achado 2.
- **Saída de escopo:** nenhuma.

## Código e segurança

Painel no mesmo intervalo: aprovado, sem bloqueadores.

| Nº | Severidade | Achado | Resultado |
| --- | --- | --- | --- |
| 9 | deveria | Um arquivo recusado com 400 ou 403 travaria a fila | Descartado: no OpenWhispr 1.12.7, 400 e 403 na transcrição vêm da falta de modelo ou de bloqueio geral; um áudio que não abre devolve 500, que já conta por arquivo |
| 10 | detalhe | O programa não confere quem atende na porta do OpenWhispr | Registrado no ADR 0005 |
| 11 | detalhe | O espaço pessoal é deduzido de qualquer pasta padrão | Corrigido: só a pasta padrão "Personal" |
| 12 | detalhe | A contagem de falhas não era zerada depois da terceira | Corrigido |
| 13 | detalhe | Arquivo da ponte danificado aparece como app fechado | Aceito, junto com o achado 5 |
| 14 | detalhe | Depois de uma versão não suportada, a entrega para até o próximo início com um aviso só | Aceito: é o que o canvas pede |
