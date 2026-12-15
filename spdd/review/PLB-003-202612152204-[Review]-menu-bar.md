# Revisão contra o canvas: rodar sozinho na barra de menus

- **Canvas:** `spdd/prompt/PLB-003-202612152129-[Feat]-menu-bar.md`
- **Intervalo:** `9111b26..bb88491`
- **Veredito contra o canvas:** Needs Rework, só por sincronia: Entities não tinha cinco tipos que o código usa. Nenhum desvio de comportamento crítico.
- **Veredito do painel (interface, código e segurança):** Aprovado, sem bloqueador.
- **Depois da revisão:** o Rafael pediu outro visual. O canvas mudou em 2026-12-15, e o código desta fase será gerado de novo nas operações afetadas. A interface nova e o que mudar no código passam por nova revisão.

| Seção | Estado | Achados |
| --- | --- | --- |
| Requirements | desvio, provas com o aparelho pendentes | 1 |
| Entities | desvio | 1 |
| Approach | ok com ressalva | 1 |
| Operations | assinaturas diferentes | 1 |
| Structure, Norms, Safeguards | ok | 0 |
| Desvio de intenção | acréscimos pequenos | 3 |
| Sincronia | desvio | 2 |

## Achados

| Nº | Severidade | Achado | Próximo passo |
| --- | --- | --- | --- |
| 1 | crítica | Entities sem `Problem`, `WatchEvent`, `DeliveryEvent`, `LaunchMode` e `Wakefulness` | Escrito no canvas |
| 2 | importante | O PLB-001 ainda diz assinatura local em duas linhas | Escrito no canvas do PLB-001 |
| 3 | importante | Gravação recusada deixa a atenção até "Tentar de novo", sem constar do canvas | Escrito no canvas |
| 4 | importante | Sem a trava de uma cópia só, o programa abre assim mesmo | Canvas mudado: abre em atenção, sem vigia nem fila. Feito |
| 5 | importante | Atividade permanente contra a suspensão do programa, sem constar do canvas | Escrito no canvas |
| 6 | importante | Duas leituras da lista ao mesmo tempo podem deixar a mais velha na tela | Canvas mudado. Feito |
| 7 | importante | "Tentar de novo" some com o aviso antes de tentar, e a fila pode dormir mais 30 segundos | Canvas mudado. Feito |
| 8 | importante | "Tentar de novo" numa gravação não liga a fila se ela tiver parado | Canvas mudado. Feito |
| 9 | informativa | `install.sh` aceita assinatura local se a variável pedir, e não devolve o app antigo se a troca falhar | Canvas mudado. Feito |
| 10 | informativa | Esperas de 2 minutos se acumulam a cada nova procura | Canvas mudado. Feito |
| 11 | informativa | O ícone pode ficar sem nome para o VoiceOver | Feito: o ícone do painel novo leva o título do estado |
| 12 | informativa | `Mailbox.reset()` não encerra uma espera aberta; hoje ninguém chama nessa hora | Feito: teste escrito |
| 13 | informativa | Assinaturas das operações 4 e 5 e campos de `RecentRecording` diferentes do código | Escrito no canvas |

## Cenários sem prova

Dependem do uso real, com o Rafael presente: gravação de mais de 5 minutos sem queda; gravação virando nota sem clique pelo app da barra; soltar, usar o app da Plaud e voltar; fechar e abrir a tampa; reiniciar o Mac; instalar de novo sem pedidos; consumo em 10 minutos conectado; bateria do gravador por um dia.

## Fora do escopo

Nenhum item da lista foi feito. Nenhum comando de escrita no gravador. Nenhum dado do certificado no repositório.
