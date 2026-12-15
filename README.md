# Agenda

Widget de calendário para o Mac, no lugar do widget nativo da Apple. Mostra hoje e amanhã, lê direto do Google Calendar (a mesma fonte do Notion Calendar) e tem uma janela que rola para ver qualquer horário e dia.

- Widget (WidgetKit): hoje e amanhã, em quatro tamanhos. Clicar nele abre a janela.
- Janela: de 1 a 7 dias, rolagem vertical, detalhes do evento, escolha de calendários e cores.
- App: fica em segundo plano, sem ícone no Dock e sem barra de menu. Sincroniza a cada 2 minutos e pede a recarga do widget.

Documentos:
- CLAUDE.md: decisões, arquitetura e histórico de erros.
- docs/GOOGLE-CLOUD.md: como criar a credencial do Google (uma vez só).

O build sai no GitHub Actions. Nada é compilado no Mac do Rafael.
