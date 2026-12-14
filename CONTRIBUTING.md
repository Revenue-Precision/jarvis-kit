[English](docs/CONTRIBUTING.en.md)

# Contribuir para o Jarvis

O Jarvis é código aberto (licença [MIT](LICENSE)) e melhora com quem o usa. Não há versão paga: tudo o que entra neste
repositório fica aberto para todos. Pode escrever em português ou em inglês.

## Formas de ajudar

- **Dizer o que não funciona**: abra um [issue](https://github.com/Revenue-Precision/jarvis-kit/issues/new/choose) com o seu computador (Mac, Windows, Linux) e o que aconteceu.
- **Perguntar ou propor uma ideia**: use as [Discussions](https://github.com/Revenue-Precision/jarvis-kit/discussions).
- **Enviar uma melhoria**: um pull request a partir do seu fork. Os issues com a etiqueta `good first issue` são bons pontos de partida.
- **Falha de segurança**: em privado, como diz o [SECURITY.md](SECURITY.md).

## Enviar uma melhoria

### A forma mais simples: peça ao seu Jarvis

Se melhorou o Jarvis no seu computador, ele pode enviar a alteração por si:

```bash
jarvis-contribute status                          # o que mudou na sua cópia
jarvis-contribute send "O que a alteração faz"    # verifica, mostra, pergunta e abre o pull request
```

O comando verifica que não vai nada secreto, cria o seu fork no GitHub se ainda não existir, envia a alteração num ramo
próprio e abre o pull request. Nada sai do seu computador sem o seu sim. Precisa do `git` e do `gh` com sessão iniciada
(`gh auth login`).

Quer que o Claude lhe proponha isto sempre que melhorar o Jarvis? `jarvis-ctl set contribute on` (está desligado até o
ligar; ele pergunta sempre antes de enviar).

### À mão

1. Faça um fork e crie um ramo a partir de `main` (ou de `mac` / `windows` se a alteração for só desse sistema).
2. Altere o ficheiro em `modules/<módulo>/home/...`, que espelha o caminho instalado. Apps novas vão para `modules/desktop/apps/<nome>/`.
3. Corra `bash tests/scrub.sh` e `bash tests/run.sh`.
4. Abra o pull request e diga o que muda para quem usa o Jarvis e como testou.

## O que pedimos em cada alteração

- **Nada pessoal**: sem nomes, emails, chaves, tokens, nomes de máquinas ou caminhos do seu computador. As definições vão para o `kit.env`.
- **O que é só seu fica opcional**: o que só serve ao seu hardware ou ao seu gosto fica atrás de uma definição ou de um perfil, com o comportamento atual por omissão. Não mude o que as máquinas dos outros fazem por omissão, nem retire a funcionalidade de outra pessoa.
- **Uma linha no `CHANGELOG.md`** para tudo o que uma pessoa note.
- **Uma mensagem de commit simples**, numa linha, a dizer o que muda para quem usa.

## O que acontece depois

Cada pull request corre verificações automáticas (dados pessoais, sintaxe, testes) e é revisto por alguém da equipa
antes de entrar. Uma falha que já existia não o bloqueia; uma nova sim. Quem contribui é nomeado no `CHANGELOG.md`.

Ao contribuir, aceita que a sua contribuição fica sob a mesma licença MIT do projeto.

## Os ramos

`main` é a versão de referência; `mac`, `windows` e `linux` são os ramos de cada sistema. As alterações entram em
`main` por pull request.
