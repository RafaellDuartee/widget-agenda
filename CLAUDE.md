# Agenda: guia do projeto

Documento de passagem de conhecimento do widget de calendário do Rafael. Leia também o GUIA-NOVO-WIDGET-MAC.md (na pasta acima, `widget-mac/`), que reúne o que foi aprendido no projeto anterior (Painel de Projetos). Este projeto segue o mesmo fluxo de build, assinatura e instalação.

## 1. O que é e por quê

O widget de calendário nativo da Apple falha na sincronização e não conversa com o Notion Calendar, que é o que o Rafael usa. A Agenda mostra hoje e amanhã (como o widget da Apple) e tem uma janela que rola para navegar pelos dias.

Fato importante: o Notion Calendar não tem API pública. Ele é uma camada sobre o Google Calendar: os calendários que aparecem nele vêm de contas do Google. Por isso a Agenda lê direto da API do Google Calendar, com login OAuth. Assim ela mostra o mesmo que o Notion Calendar mostra e não depende da sincronização do macOS. Calendários ocultos no Notion Calendar podem ser desligados nos Ajustes da Agenda.

O Notion Calendar pode ter mais de uma conta do Google ligada (pessoal e de trabalho). Hoje o app suporta uma conta do Google: a que tem os calendários que o dono usa. Calendários de outras contas que estejam compartilhados nela também aparecem. Se for preciso mais de uma conta, é uma evolução (ver seção 10).

## 2. Decisões do Rafael (15/12/2026)

- Formato: widget e janela juntos. O widget mostra hoje e amanhã. Clicar nele abre a janela, que rola.
- O app pode ficar em segundo plano, sem ícone no Dock e sem barra de menu. Só precisa mostrar o widget na mesa.
- Acesso aos dados: login com Google (credencial própria no Google Cloud, criada uma vez).
- Não compilar nada no Mac dele. Tudo compila no GitHub Actions e chega como zip pronto (arm64 e x64).
- Trabalhar em ramo de teste e só levar para o `main` depois que ele confirmar que funcionou.

## 3. Arquitetura

App nativo em Swift (SwiftUI e AppKit), sem Electron. Escolha feita porque o app pode chamar `WidgetCenter.shared.reloadAllTimelines()` direto (seção 6 do guia, sem módulo nativo) e a janela rola com SwiftUI.

```
project.yml              projeto XcodeGen: alvo Agenda (app) e AgendaWidget (extensão)
VERSION                  versão única do app e do widget
shared/Model.swift       modelos (Snapshot, SnapEvent), datas em português, empilhamento de eventos, dados de demonstração
app/Sources/
  AgendaApp.swift        @main, AppDelegate, menu, janela, URL agenda://abrir
  Store.swift            estado: login, sincronização, calendários, cores, navegação
  GoogleAuth.swift       OAuth (PKCE, retorno em 127.0.0.1), tokens em arquivo
  GoogleCalendar.swift   chamadas à API (calendarList e events)
  WidgetBridge.swift     grava widget.json e pede a recarga do widget
  MainView.swift         janela: barra, grade, estado
  DayGridView.swift      grade de dias com rolagem, blocos de evento, popover
  SetupViews.swift       primeira configuração e Ajustes
widget/
  WidgetViews.swift      telas do widget (sem WidgetKit, para as prévias usarem)
  WidgetMain.swift       provider, timeline, configuração
  Agenda.entitlements    sandbox e leitura de ~/Library/Application Support/Agenda/
preview/Preview.swift    gera PNGs do widget, da janela e o ícone (roda no CI)
scripts/build.sh         xcodegen, xcodebuild, prévias e ícone
scripts/assemble.sh      um app por arquitetura, assinatura ad hoc, zips
scripts/check-app.sh     abre o app no CI e confere o pedido de recarga
docs/GOOGLE-CLOUD.md     passo a passo da credencial do Google
```

Identificadores: app `com.rafael.agenda`, widget `com.rafael.agenda.widget`, esquema de URL `agenda://`. Instalado em `/Applications/#Custom-Apps/Agenda.app`.

## 4. Dados e caminhos

- `~/Library/Application Support/Agenda/` (o widget lê, por exceção de sandbox):
  - `widget.json`: retrato com `v`, `updatedAt`, `signedIn`, `message`, `calendars`, `events` (hoje até daqui a 3 dias). Horários em segundos desde 1970. Evento de dia inteiro tem início e fim em meia-noite local.
  - `widget-reload.log`: cada pedido de recarga e a resposta do macOS.
- `~/Library/Application Support/AgendaPrivado/` (só o app, pasta 0700):
  - `auth.json`: ID e segredo do cliente do Google, refresh token e access token (arquivo 0600). Não usamos o Chaveiro: com assinatura ad hoc, cada versão nova pediria autorização de novo.
  - `settings.json`: calendários ligados, cores, abrir ao ligar o Mac, dias da janela.
  - `calendars.json`: cache da lista de calendários.
- Nada secreto fica na pasta que o widget lê.
- O app grava `widget.json` só quando o conteúdo muda (ou a cada 10 minutos, como sinal de vida) e pede a recarga com 1,5 segundo de atraso, de dentro do processo do app.

## 5. Sincronização

- A cada 2 minutos, ao abrir, ao navegar para fora do período carregado e 4 segundos depois de o Mac acordar.
- Período carregado: de 7 dias atrás até pelo menos 21 dias à frente, ampliado conforme a janela.
- `events.list` com `singleEvents=true` (a API expande os eventos recorrentes) e `orderBy=startTime`.
- Não aparecem: eventos cancelados, convites recusados e `workingLocation`.
- Eventos iguais (título, início e fim) em calendários diferentes viram um só.
- Falha em um calendário não derruba os outros. Erro de rede mantém os eventos antigos e mostra o aviso na barra de estado.
- Cores iniciais iguais às do Notion Calendar (tabela `Defaults.colorByName` em `Store.swift`), por nome do calendário. O resto usa a cor do Google. O Rafael troca nos Ajustes.

## 6. Widget

- Tamanhos: pequeno (hoje, lista), médio (hoje e amanhã, listas), grande e extragrande (hoje e amanhã com linha do tempo por hora, no estilo do widget da Apple).
- Linha do tempo: hoje começa na hora atual. Amanhã começa no primeiro evento. Eventos que se sobrepõem ficam lado a lado. O que não cabe vira "mais N eventos".
- Timeline: uma entrada a cada 5 minutos (a linha de agora anda sozinha). O app pede recarga a cada mudança de eventos.
- Duas paletas (seção 7 do guia): cor cheia e vibrante (branco sobre branco translúcido). Nunca texto escuro sobre branco no modo vibrante.
- Mais de 30 minutos sem atualização: o widget mostra "Sem atualizar desde HH:mm".
- Sem login: mostra a instrução para abrir o app.
- Clique: `widgetURL("agenda://abrir")`.
- Widget não rola. Isso é limite do macOS, e é o motivo da janela.

## 7. Janela

- Abre ao clicar no widget, ao abrir o app de novo (duplo clique) e na primeira configuração. Fechar a janela não encerra o app. Encerrar: Cmd+Q com a janela em foco.
- De 1, 3, 4 ou 7 dias. Setas e botão Hoje. Atalhos: Cmd+T (hoje), Cmd+[ e Cmd+] (período anterior e próximo), Cmd+R (atualizar), Cmd+, (ajustes).
- Rolagem vertical pelas 24 horas, começando uma hora antes de agora. Linha vermelha marca o agora.
- Clicar num evento abre o detalhe (horário, local, calendário e link para o Google Calendar).
- Ajustes: calendários ligados, cor de cada um, abrir ao ligar o Mac (`SMAppService`), sair da conta.
- Aberto sozinho ao ligar o Mac (nos primeiros 15 minutos depois do boot, com login feito e a opção ligada), o app não abre a janela.

## 8. Build e instalação

- GitHub Actions, `macos-latest` (ou `macos-26-intel` se a fila das máquinas arm64 travar, veja a seção 3 do guia). Todo push roda o build. Só o `main` publica no ramo `builds`.
- Para outra máquina: `gh workflow run build.yml --ref <ramo> -f maquina=macos-26-intel`.
- Resultado de um ramo de teste: `gh run download <id> -n agenda` (zips, prévias e log do xcodebuild).
- Subir a versão no arquivo `VERSION` a cada entrega.
- Antes de entregar: conferir as PNGs em `build/previews` (cor cheia, vibrante, escuro, sem login, desatualizado, janela), `unzip -tq` nos dois zips, versão do app e do appex, `codesign --verify --deep --strict` e a entitlement de sandbox do widget.

Instalação no Mac do Rafael (troque a versão do zip):

```
osascript -e 'quit app "Agenda"'
rm -rf "/Applications/#Custom-Apps/Agenda.app"
ditto -x -k ~/Downloads/Agenda-1.0.0-arm64.zip "/Applications/#Custom-Apps/"
xattr -dr com.apple.quarantine "/Applications/#Custom-Apps/Agenda.app"
open "/Applications/#Custom-Apps/Agenda.app"
killall chronod NotificationCenter
```

Depois: adicionar o widget (clique direito na mesa, Editar widgets, Agenda) e fazer a configuração do Google (docs/GOOGLE-CLOUD.md).

Diagnóstico:

```
cat ~/Library/Application\ Support/Agenda/widget-reload.log
cat ~/Library/Application\ Support/Agenda/widget.json
pluginkit -m -v -i com.rafael.agenda.widget
log show --last 10m --style compact --predicate 'process == "chronod" AND category != "archiving"' | grep -i agenda
```

## 9. Histórico e armadilhas

- 15/12/2026: projeto criado. Primeira versão escrita sem compilar localmente (o Rafael não quer build no Mac dele). Toda conferência de compilação e visual vem do CI.
- Credencial do Google em modo de teste: o refresh token expira em 7 dias. A solução é publicar o app (docs/GOOGLE-CLOUD.md, passo 7).
- Login do Google: tela de "app não verificado" é esperada, porque o app não passa pela verificação do Google.
- `brew install xcodegen` compila do zero na máquina `macos-26-intel` (Homebrew Tier 3) e levou 8 minutos, estourando o limite de 10. O `build.sh` baixa o binário pronto, com versão e SHA-256 fixos.
- Regra do Rafael: execução que passar de 10 minutos é cancelada e disparada de novo. Primeira execução (arm64) ficou 10 minutos na fila.
- 1.0.1: o botão "Entrar com o Google" ficava desativado por até 5 minutos se a página do Google desse erro (o app esperava a volta do login). Agora um novo clique cancela a espera e começa outro login ("Tentar de novo"). A janela também passou a abrir na tela onde está o mouse (com várias telas ela abria em outra).
- Login do Google com erro 500 na tela de consentimento logo depois de criar a credencial, publicar o app e declarar o escopo: causa não confirmada, pode ser demora de propagação do Google.
- 15/12/2026, confirmado no Mac do Rafael com a 1.0.1: login com o Google, sincronização, widget grande na mesa com os eventos reais (modo translúcido) e janela. Depois disso o ramo `dev` foi para o `main`.
- Galeria de widgets: o widget demorou a aparecer. Funcionou depois de recadastrar o app e reiniciar os serviços (`lsregister -f -R` no app, `pluginkit -a` no appex e `killall chronod NotificationCenter`). O log do `chronod` já mostrava as prévias sendo montadas, então a causa pode ter sido só cache. Causa não confirmada.
- No `zsh`, `log` é um comando interno do shell. Para ler o log do macOS use `/usr/bin/log show ...`. Com o `log` puro a consulta falha e parece que o log está vazio.
- Com várias telas, a janela abria na tela onde estava o app anterior, longe do mouse. Corrigido na 1.0.1 (abre na tela do mouse).
- O Google só libera "Publicar app" com nome, e-mail de suporte, página inicial e política de privacidade preenchidos (aba Branding), e pede `github.com` em domínios autorizados. A política fica em `PRIVACIDADE.md`. O link no Google Cloud deve apontar para o arquivo no `main`.
- Não chamar `reloadAllTimelines()` de programa solto (seção 6 do guia).
- Compilar a extensão só com `xcodebuild` (XcodeGen), nunca com `swiftc` direto (seção 3 do guia). O `swiftc` direto só é usado na ferramenta de prévias.
- No gerador de prévias, `ScrollView` também sai em branco no `ImageRenderer` (as telas de configuração ficaram brancas). Em modo de prévia (`store.previewMode`) o conteúdo vai direto, sem rolagem.
- A velocidade da `macos-26-intel` varia: a mesma compilação levou de 4 a mais de 10 minutos. Execução cancelada pelo limite de 10 minutos estava sem erro, só lenta.
- No gerador de prévias, controles do AppKit (Picker, TextField, Toggle, List) saem como placeholder no `ImageRenderer`. Por isso a barra da janela usa botões e estilos feitos só com SwiftUI.

## 10. Ideias e pendências

1. Falta o Rafael confirmar: atualização em segundos depois de mudar um evento e clique no widget abrindo a janela.
1b. Ícone na barra de menu (o Rafael aceita; hoje o app não tem ícone nenhum). Fazer depois que o resto estiver estável.
2. Mais de uma conta do Google (por exemplo a de trabalho), se virar necessidade.
3. Mostrar o fuso de outros países como o Notion Calendar (CDT, EST) na janela.
4. Conta Apple Developer (US$ 99 por ano): notarização, sem quarentena e App Group (seção 4 do guia).
5. Novos widgets da pasta `widget-mac/` (relógio mundial, tempo, etc.) podem copiar esta estrutura.
