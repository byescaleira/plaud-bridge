# plaud-bridge

Guia para qualquer agente de código e para quem chega ao repositório. O `CLAUDE.md` importa este arquivo.

Ferramenta de Mac que baixa as gravações do Plaud Note Pro do Rafael direto por Bluetooth e as entrega ao OpenWhispr, que transcreve na própria máquina.

## Regras

- **Constituição:** [docs/constitution.md](docs/constitution.md) vence qualquer outro texto do repositório.
- **Idioma:** responda em pt-BR; código, `docs/`, README, CHANGELOG e commits em inglês; `spdd/` em pt-BR.
- **O gravador é só leitura:** nenhum comando que apague, configure, vincule ou atualize o aparelho.
- **Credencial só nas Chaves do macOS:** nunca em arquivo, log ou commit. O número de série e o id da conta também não entram no repositório.
- **Aprovação humana:** todo merge e todo push na `main` e na `development`, tag, release e mudança de visibilidade só com o ok do Rafael, a cada vez. O agente abre o PR da fase, e o merge dele espera esse ok.

## Fluxo de trabalho (SPDD)

1. Índice das mudanças e próxima sequência em [spdd/README.md](spdd/README.md).
2. Cada mudança M tem análise em `spdd/analysis/` e REASONS Canvas em `spdd/prompt/`, com cada decisão e o porquê. O código segue sem parar até o resultado que o Rafael vê: o PR da fase, com o relatório do trabalho. A validação pesada vem depois do ok dele, no mesmo PR.
3. Cada commit da mudança cita `Canvas: spdd/prompt/<arquivo>.md` no corpo.
4. Decisões em [docs/adr/](docs/adr/README.md); fases em [docs/roadmap.md](docs/roadmap.md).

## Comandos

- **Testes e formatação:** `scripts/test.sh`
- **Montar o app:** `scripts/build.sh`, que assina com o certificado quando ele existe e deixa `.build/plaud-bridge.app`
- **Rodar com a saída no terminal:** `scripts/run.sh <comando>`
- **Instalar em `/Applications` e abrir na barra de menus:** `scripts/install.sh`, só com o Rafael presente; exige o certificado de desenvolvimento da Apple

`identity --synced` fala com a conta do Rafael e pede as chaves uma única vez: só com ele presente.

`deliver`, e o `watch` ou a barra de menus com o OpenWhispr aberto, criam notas de verdade no app do Rafael: só com ele presente.

## Git flow

`main` é o que está pronto, `development` é a integração, e o trabalho sai da `development` em `feature/<assunto>` e volta pelo PR da fase com `--merge`.
