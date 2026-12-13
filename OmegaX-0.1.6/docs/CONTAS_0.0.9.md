# Contas e integração opcional — Omega X 0.0.9

A versão funciona com um perfil local, nick permanente, cosméticos, experiência e amigos salvos no aparelho. O serviço de contas ainda não está publicado e o projeto Google OAuth ainda não foi configurado. A exclusividade global do nick e a recuperação pela conta Google ficam indisponíveis até essa configuração. Na sala, o servidor verifica nicks repetidos.

## Configuração pública

Copie `network/account_service.cfg.example` para `user://omega_x_accounts.cfg` (teste local) ou `res://network/account_service.cfg` (distribuição). Informe apenas a URL HTTPS do serviço e o client ID público do projeto Google. Segredos OAuth devem existir somente no servidor, em variáveis de ambiente ou serviço de segredos. Nunca os coloque no APK, neste arquivo ou em mensagens.

`allow_local_http=true` libera somente `http://localhost:PORTA` e `http://127.0.0.1:PORTA` para desenvolvimento. Em produção, use HTTPS com certificado válido. O adaptador não desativa a verificação TLS. Nenhum token é escrito em disco pelo cliente; uma sessão autenticada dura nesta execução e exige novo login após fechar o aplicativo, até existir armazenamento seguro específico de plataforma.

## Contrato HTTP v1

O adaptador `scripts/account_service_009.gd` não contém backend de demonstração nem resposta de login falsa. Ele aceita apenas respostas reais do serviço configurado. Uma URL preenchida, sozinha, não habilita o Google: o cliente primeiro consulta e valida capacidades.

| Método e rota | Contrato |
| --- | --- |
| `GET /v1/capabilities` | `{"api_version":1,"capabilities":{"google_browser":true,"profile":true,"friends":true,"nickname_reservation":true}}` |
| `POST /v1/auth/google/start` | Recebe `client_id` público e `platform`. Retorna `authorization_url` HTTPS, `session_id` temporário aleatório, `expires_in` (30–600 s), `poll_interval` (2–15 s), `user_code` opcional. |
| `POST /v1/auth/google/poll` | Recebe `session_id`. Retorna `{"status":"pending"}` enquanto aguarda; depois `{"status":"complete","access_token":"...","profile":{"profile_id":"...","nick":"..."}}`. |
| `GET /v1/profile` | Perfil autenticado. |
| `POST /v1/profile/progress` | Recebe `{"progress":{...}}`; o servidor valida revisão, cosméticos e provas de experiência antes de persistir. Nunca confie em XP arbitrária enviada pelo cliente. |
| `POST /v1/profile/nickname` | Reserva `{"nick":"..."}` de forma atômica, com índice único no banco, após autenticação. Responde 409 se já estiver ocupado. |
| `GET /v1/friends` | Lista de amizades e presença autorizada do usuário. |
| `POST /v1/friends` | Recebe `{"profile_id":"..."}`. O servidor deve solicitar aceitação do destinatário e aplicar limites de requisição. |

Chamadas autenticadas levam `Authorization: Bearer ...`. Respostas de erro são JSON com `message` ou `error`, sem stack trace ou segredos. Corpo máximo: 1 MiB; timeout do cliente: 15 segundos.

O login acontece no navegador: o serviço deve implementar Authorization Code com PKCE, validar `state`, `nonce`, assinatura, emissor, audiência e validade do ID token Google no servidor e permitir somente redirects cadastrados. O `session_id` do jogo vincula a confirmação do navegador à solicitação temporária. Não entregue código Google, senha ou `client_secret` ao aplicativo. O endpoint de polling só entrega a sessão uma vez e deve resistir a enumeração e tentativas repetidas. Não registre tokens em logs.

## Uso no Godot

O lobby cria o adaptador opcional em `/root/AccountService`, preservando a sessão em memória ao entrar na partida. Se houver configuração, chama `probe()` e aguarda `capabilities_changed`. `can_google_sign_in()` só retorna verdadeiro com configuração pública e capacidade Google confirmada. Nesse caso, o botão Google é habilitado. `begin_google_sign_in()` inicia o fluxo; `google_authorization_required` traz o endereço e código opcional. O jogador abre o navegador por uma ação explícita usando `open_authorization_page()`. `signed_in(profile)` entrega o perfil confirmado pelo backend; `request_failed(action,message)` mantém o perfil local disponível. `cancel_authorization()` e `logout()` apagam a sessão em memória.

`fetch_profile`, `save_progress`, `reserve_nick`, `fetch_friends` e `add_friend` exigem sessão real. Após um login explícito confirmado, o lobby restaura o ID, nick, XP e cosméticos compatíveis do perfil remoto usando `OmegaProfile.apply_cloud_profile`. A troca é salva localmente, mantendo o perfil anterior se a gravação falhar. Modificações de progresso notificam o adaptador e são enviadas após quatro segundos sem novas alterações; o servidor continua responsável por validar os dados e os eventos que concedem experiência. A sala de rede segue usando seu próprio protocolo para chat, equipe e amigos conectados; o adaptador HTTP prepara o acesso às amizades globais, que exige o serviço publicado.

A 0.0.9 não presume que exista uma conta global apenas porque há um nick local. A configuração entregue fica vazia, portanto não há login ou sincronização externa ativa no APK padrão. Os testes de contrato do adaptador validam estados e respostas sem contatar ou simular um provedor de contas dentro do produto. O fluxo Google completo depende de um backend implantado e de um projeto OAuth válido e ainda não foi exercitado contra o Google.
