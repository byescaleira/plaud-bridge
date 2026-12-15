# Revisão contra o canvas: painel de partículas

- **Canvas:** `spdd/prompt/PLB-003-202612152129-[Feat]-menu-bar.md`
- **Intervalo:** `bb88491..a6a2e80`
- **Veredito contra o canvas:** Needs Rework, por um achado crítico, corrigido no commit seguinte.
- **Veredito do painel (interface, código e segurança):** Aprovado, sem bloqueador.

| Seção | Estado | Achados |
| --- | --- | --- |
| Requirements | ok, com provas pendentes | 0 |
| Entities, Approach, Structure, Operations, Norms | ok | 0 |
| Safeguards | desvio | 1 |
| Desvio de intenção | desvio | 1 |
| Sincronia | ok | 0 |

## Achados

| Nº | Severidade | Achado | Próximo passo |
| --- | --- | --- | --- |
| 1 | crítica | Sem a trava de uma cópia só, "Tentar de novo" numa gravação ainda ligava a fila | Feito, com teste |
| 2 | importante | Gravação de 0 byte na lista do gravador fecharia o programa, por divisão por zero | Feito, com teste |
| 3 | importante | Leituras cruzadas da lista e espera única de 2 minutos sem teste | Feito |
| 4 | importante | "Tentar de novo" tira o aviso quando a fila está vazia, sem constar do canvas | Escrito no canvas |
| 5 | importante | Esc usa o fechamento do SwiftUI, sem prova de que fecha o painel da barra | Conferir com o Rafael |
| 6 | importante | Sem prova de que o macOS abre os arquivos salvos | Feito: abre as cinco gravações reais |
| 7 | importante | A onda não aceita teclado, e o VoiceOver a lê mesmo sem nada para mover | Feito: setas na gravação atual; nas outras, fica fora da leitura |
| 8 | importante | A linha que está chegando não diz a porcentagem ao VoiceOver | Feito |
| 9 | importante | A animação não respeita pouca energia nem Mac quente | Feito: 20 quadros por segundo |
| 10 | informativa | O aviso levava o motivo escrito pelo OpenWhispr para a Central de Notificações | Feito: texto fixo, com teste |
| 11 | informativa | Tentar de novo durante uma tentativa ainda esperava 30 segundos | Feito |
| 12 | informativa | Botão de ouvir sem dica, e textos longos podiam ser cortados | Feito |

## Cenários sem prova

Abrir com clique, Esc, clicar fora, teclado, VoiceOver, "Reduzir movimento" e "Aumentar contraste" no painel da barra, e tudo o que depende do gravador: ver `docs/evidence/PLB-003/qa.md`.
