# Como criar a credencial do Google (uma vez só)

O Notion Calendar não tem API pública. Os eventos dele vêm do Google Calendar, então a Agenda lê direto do Google. Para isso o Google exige uma credencial própria. É grátis e leva uns 5 minutos. Os nomes dos menus do Google Cloud mudam de vez em quando, mas a ordem é sempre esta.

Use a conta do Google que tem os seus calendários.

## Passo a passo

1. Abra https://console.cloud.google.com e entre com a sua conta.
2. No topo, clique no seletor de projetos e depois em "Novo projeto". Nome: Agenda. Clique em "Criar" e selecione o projeto criado.
3. No menu, vá em "APIs e serviços" e depois "Biblioteca". Procure por "Google Calendar API", abra e clique em "Ativar".
4. Vá em "APIs e serviços" e depois "Tela de permissão OAuth" (em contas novas aparece como "Google Auth Platform"). Se pedir para começar, clique em "Vamos começar".
   - Nome do app: Agenda.
   - E-mail de suporte: o seu.
   - Público: Externo.
   - E-mail de contato: o seu. Aceite os termos e clique em "Criar".
5. Em "Acesso a dados" (ou "Escopos"), clique em "Adicionar ou remover escopos", procure por calendar.readonly, marque o escopo "Google Calendar API, .../auth/calendar.readonly" e salve.
6. Em "Público", clique em "Publicar app" e confirme. Isso é importante: com o app em modo de teste, o Google desconecta o login a cada 7 dias. Publicado, o login dura. Não precisa enviar para verificação do Google, porque só você usa o app.
7. Vá em "Clientes" (ou "Credenciais" e depois "Criar credenciais", "ID do cliente OAuth"). Em "Tipo de aplicativo" escolha "App para computador" (Desktop app). Nome: Agenda. Clique em "Criar".
8. Na janela que abrir, clique em "Fazer o download do JSON". Guarde o arquivo.

## No app Agenda

1. Abra a Agenda. Na primeira tela, clique em "Escolher arquivo JSON..." e selecione o arquivo baixado.
2. Clique em "Entrar com o Google". O navegador abre.
3. Escolha a sua conta. O Google vai avisar "O Google não verificou este app". É esperado, o app é seu. Clique em "Avançado" e depois em "Acessar Agenda (não seguro)".
4. Marque a permissão de leitura do calendário e continue. Quando a página disser "Pronto!", volte para o app.
5. A tela de Ajustes abre sozinha. Marque os calendários que você quer ver e escolha as cores.

## Segurança

- O app só pede leitura (calendar.readonly). Ele não cria, altera nem apaga eventos.
- A credencial e o login ficam em um arquivo só seu, em ~/Library/Application Support/AgendaPrivado/auth.json, com permissão restrita ao seu usuário.
- Para desconectar, use "Sair da conta" nos Ajustes. Para revogar de vez, vá em https://myaccount.google.com/permissions e remova o app Agenda.

## Se algo der errado

- "A Google Calendar API não está ativada": volte ao passo 3 e ative a API no projeto certo.
- "access_denied" ou tela de erro 403 no login: confirme que o app está publicado (passo 6) ou, em modo de teste, que o seu e-mail está na lista de usuários de teste.
- O login funcionou por alguns dias e depois pediu de novo: o app estava em modo de teste. Publique (passo 6) e entre de novo.
