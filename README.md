# Jarvis

**Português** · [English](docs/README.en.md)

O Jarvis é um coordenador de agentes de IA. Corre no seu próprio computador, liga-se às ferramentas que já usa e
põe vários agentes a trabalhar ao mesmo tempo. É o que usamos todos os dias na
[Revenue Precision](https://revenueprecision.com): email, reuniões, tarefas, custos, marketing, candidaturas a apoios.

É código aberto (licença [MIT](LICENSE)), para qualquer pessoa ou empresa usar. As apps em `modules/desktop/apps/` trazem o seu próprio ficheiro LICENSE.

- **No seu computador.** Os agentes correm na sua máquina, com a sua conta Claude.
- **Com as suas ferramentas.** Email, calendário, Slack, GitHub e o que mais tiver ligado ao Claude.
- **Vários agentes ao mesmo tempo.** Traz agentes prontos a ligar e cria os seus numa frase.
- **Com o seu OK.** Um agente só envia o que lhe pediu para enviar. Para o resto, escreve o rascunho e pergunta.

## Instalar

Precisa de uma conta Claude paga (Pro, Max ou Team). Escolha o seu computador.

### Mac

macOS 13 ou posterior, Apple Silicon (M1 ou mais recente).

1. Abra o Terminal (`⌘ Espaço`, escreva Terminal, Enter) e corra:
   ```sh
   git clone https://github.com/Revenue-Precision/jarvis-kit && cd jarvis-kit && ./install-mac.sh
   ```
   Demora cerca de meia hora, quase tudo transferências. Se faltar o Homebrew, o instalador mostra a linha que o
   instala: corra-a e volte a correr `./install-mac.sh`.
2. Responda a duas perguntas: o seu nome e, numa linha, o que faz.
3. Abre-se a janela do Jarvis. Autorize as três coisas que o macOS pede e inicie sessão no Claude, um botão para cada.
4. Mantenha `⌃⌥V` e fale, ou carregue em `⌃⌥H` e escreva.

### Windows

Windows 10 (1809) ou 11, com o [Git para Windows](https://git-scm.com/download/win). Não precisa de administrador.

1. Abra o PowerShell (tecla Windows, escreva PowerShell, Enter) e corra:
   ```powershell
   git clone -b windows https://github.com/Revenue-Precision/jarvis-kit; cd jarvis-kit; powershell -ExecutionPolicy Bypass -File .\install-windows.ps1
   ```
   Diga que sim ao Jarvis Chat: a janela vem pronta.
2. Instale o Claude Code e inicie sessão: `irm https://claude.ai/install.ps1 | iex`, depois `claude` uma vez.
3. Abra o **Jarvis Chat** no menu Iniciar. Se o SmartScreen aparecer: Mais informações, depois Executar mesmo assim.

### Linux

[Omarchy](https://omarchy.org) (Arch com Hyprland). Noutra distribuição o instalador pára e avisa.

1. Abra um terminal e corra:
   ```sh
   git clone https://github.com/Revenue-Precision/jarvis-kit && cd jarvis-kit && ./install.sh
   ```
2. Responda a duas perguntas: o seu nome e, numa linha, o que faz.
3. Corra `claude` e inicie sessão, depois `jarvis` para abrir o Jarvis.
4. Mantenha `SUPER+ALT+V` e fale, ou carregue em `SUPER+ALT+J` e escreva.

## Depois de instalar

| Para | Corra |
|---|---|
| Verificar se está tudo bem | `jarvis doctor` (em Windows: `jarvis-kit doctor` no Git Bash) |
| Ver os seus agentes | `jarvis agents` |
| Atualizar | `jarvis-kit update` |
| Remover | `jarvis-kit uninstall` |

O que dizer no primeiro dia: [docs/FIRST-10-MINUTES.md](docs/FIRST-10-MINUTES.md)
([num Mac](docs/FIRST-10-MINUTES-MAC.md)).

Cinco definições vêm ligadas e cada uma tem o seu interruptor em Jarvis Chat › Definições › Avançadas › Equipa:
atualizações automáticas, confiança nas pastas de trabalho, envio de email por tarefas em segundo plano, o módulo de
trabalho e a regra que envia melhorias do Jarvis para este repositório. `--no-team` na instalação começa com todas
desligadas. O que cada uma faz: [docs/OUTSIDE-INSTALL.md](docs/OUTSIDE-INSTALL.md).

## Saber mais

- Guias completos: [Mac](docs/MAC.md) · [Linux](docs/START-HERE.md) · Windows (`docs/WINDOWS.md` no ramo `windows`)
- Módulos, definições, atualizações e estrutura do repositório: [docs/REFERENCE.md](docs/REFERENCE.md)
- Contribuir: [CONTRIBUTING.md](CONTRIBUTING.md) · [perguntas e ideias](https://github.com/Revenue-Precision/jarvis-kit/discussions)
- O que mudou: [CHANGELOG.md](CHANGELOG.md)
- Site: [jarvis-kit.com](https://jarvis-kit.com)

Criado e desenvolvido pela [Revenue Precision](https://revenueprecision.com).
