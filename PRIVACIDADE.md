# Política de privacidade da Agenda

Última atualização: 15 de dezembro de 2026.

A Agenda é um aplicativo para Mac, de código aberto, que mostra os eventos do Google Calendar do próprio usuário em um widget e em uma janela. Esta página explica quais dados o app usa e o que ele faz com eles.

## Quais dados o app acessa

Quando o usuário entra com a conta do Google, o app pede uma única permissão: ler o Google Calendar (`https://www.googleapis.com/auth/calendar.readonly`). Com ela, o app lê:

- a lista de calendários da conta;
- os eventos desses calendários (título, horário, local, link e convidados).

O app não cria, altera nem apaga eventos. Ele não lê e-mails, contatos, arquivos ou qualquer outro dado da conta do Google.

## Onde os dados ficam

Tudo fica no próprio Mac do usuário, na pasta `~/Library/Application Support/`:

- `AgendaPrivado/`: a credencial do Google, o login (tokens) e as preferências. Pasta com permissão restrita ao usuário.
- `Agenda/widget.json`: um retrato dos eventos dos próximos dias, que o widget lê para se desenhar.

Não existe servidor da Agenda. O app conversa somente com os servidores do Google (`accounts.google.com`, `oauth2.googleapis.com` e `www.googleapis.com`). Nenhum dado é enviado ao desenvolvedor, a terceiros, a serviços de análise ou de publicidade. O app não tem telemetria.

## Compartilhamento e venda de dados

Os dados não são compartilhados, vendidos nem usados para publicidade, treinamento de modelos ou qualquer finalidade além de mostrar os eventos ao próprio usuário.

## Como apagar os dados e revogar o acesso

- No app, use "Sair da conta" nos Ajustes. Isso apaga o login guardado.
- Para revogar a permissão de vez, acesse https://myaccount.google.com/permissions e remova o app.
- Para apagar o que ficou no Mac, remova as pastas `Agenda` e `AgendaPrivado` dentro de `~/Library/Application Support/`.

## Contato

Dúvidas ou pedidos podem ser feitos pelas issues do repositório: https://github.com/RafaellDuartee/widget-agenda/issues

---

# Privacy policy (English summary)

Agenda is an open source macOS app that shows the user's own Google Calendar events in a widget and a window. It requests a single read-only permission (`calendar.readonly`) and reads only calendars and events. It never creates, edits or deletes events.

All data stays on the user's Mac. There is no Agenda server: the app talks only to Google (`accounts.google.com`, `oauth2.googleapis.com`, `www.googleapis.com`). No data is sent to the developer or to third parties, and the app has no analytics or advertising. Data is never sold or shared.

The use of information received from Google APIs adheres to the Google API Services User Data Policy, including the Limited Use requirements.

The user can sign out inside the app, revoke access at https://myaccount.google.com/permissions, and delete the local folders `Agenda` and `AgendaPrivado` in `~/Library/Application Support/`.

Contact: https://github.com/RafaellDuartee/widget-agenda/issues
