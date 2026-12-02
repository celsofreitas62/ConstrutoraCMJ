# NetBird – Módulo 1: conta da CMJ e servidor

**Versão 1.0 (02/12/2026).** Acesso de fora pelo **NetBird na nuvem, plano gratuito** (até 5 usuários e 100 máquinas). Substitui o Tailscale, que foi deixado de lado porque o plano grátis dele não vale para empresa.
**Objetivo:** servidor da CMJ acessível pelo NetBird, sempre ligado, e testado de fora.
**Quem faz:** Celso, como administrador do servidor (pelo AnyDesk/AnyViewer). **Tempo:** 30 a 45 minutos.
**Fora deste módulo:** PC da Renata (módulo 2), restrição de acessos (módulo 3), proprietários e celulares (módulo 4).

Dados do servidor: Windows **SERVIDOR**, IP **192.168.1.50**, rede Pública (instalado com `-AceitarRedePublica`), porta **5443** (HTTPS).

---

## 0. Quem ocupa as 5 vagas de usuário

| Vaga | Quem | Observação |
|---|---|---|
| 1 | **Conta dona: Gmail interno da CMJ** (`construtora.m.judice@gmail.com`) | É por ela que se entra no painel para administrar. |
| 2 | Renata | Computador de casa. |
| 3 a 5 | Proprietários | Só quem for usar de verdade. |

- **Celso fica de fora como usuário** (manutenção e versões novas pelo AnyDesk, como hoje). Para administrar o NetBird, ele entra no painel com a conta da CMJ. Para isso precisa da senha e do segundo fator dessa conta, então combine com a CMJ. Se preferir entrar com o seu Gmail, convide-o como administrador, mas ele passa a ocupar uma vaga.
- **O servidor não é usuário:** ele entra com uma **chave de instalação** (setup key), sem login de pessoa. Depois de instalar, confira em **Team › Users** que só aparecem pessoas.

## 1. Criar a conta

- [ ] Verificação em duas etapas ligada no Gmail interno da CMJ.
- [ ] **https://app.netbird.io** → **Continue with Google** → Gmail interno da CMJ.
- [ ] **Settings › Authentication**: conferir a **expiração da sessão** (peer login/session expiration). Deixar um prazo longo, por exemplo 30 dias, para a Renata não ter que entrar de novo toda semana. Anote o que estava: ______

## 2. Chave de instalação do servidor

- [ ] **Setup Keys › Create Setup Key**: nome `servidor-cmj`, **uso único** (usage limit 1), validade de **1 dia**, **sem** "ephemeral". Copiar a chave.
- ⚠️ A chave não vai para arquivo nem para o Git: só copiar e colar na hora (passo 3).

## 3. Instalar no servidor

- [ ] Baixar o instalador do Windows (**https://pkgs.netbird.io/windows/x64**, ou no painel **Peers › Add Peer › Windows**) e instalar.
- [ ] PowerShell **como administrador**:

```powershell
& "C:\Program Files\NetBird\netbird.exe" up --setup-key COLE_A_CHAVE_AQUI
& "C:\Program Files\NetBird\netbird.exe" status
```

- [ ] O `status` deve mostrar **Management: Connected** e um **NetBird IP 100.x.x.x**.
- O NetBird roda como serviço do Windows: funciona sem ninguém logado (não precisa de nada parecido com o "Run unattended" do Tailscale).
- [ ] No painel, em **Peers**: o servidor aparece com o nome `servidor` (endereço `servidor.netbird.cloud`).

## 4. Script no servidor (o Claude preparou)

Scripts novos: `instalacao\configurar_netbird_servidor.cmd` e `.ps1`. Eles entram no próximo pacote do `publicar.cmd`. Por enquanto, copie os dois para `C:\SisCMJ_Instalacao\SisCMJ_2.8.0_20261128_1756\instalacao\` no servidor, **junto do `instalar_servico.ps1`**.

- [ ] Escolher um horário em que **ninguém esteja usando o sistema**: na primeira vez, o sistema fica fora do ar de 1 a 2 minutos.
- [ ] Botão direito em `configurar_netbird_servidor.cmd` → **Executar como administrador**.
- O que o script faz:
  1. confere o NetBird: serviço ligado e conectado;
  2. deixa a rede do NetBird como **Privada**;
  3. libera a porta 5443 também para a rede do NetBird (`100.64.0.0/10`) e grava a rede e o nome `servidor.netbird.cloud` no `instalacao.json`, **para o `atualizar.cmd` manter isso nas próximas versões**;
  4. **refaz o certificado HTTPS** com o nome do NetBird. Ele pergunta antes (S/N) e roda o instalador com os mesmos parâmetros da instalação, sem backup na hora;
  5. confere `/api/saude` pelo nome do NetBird, com o certificado validado, e mostra o endereço da Renata.
- [ ] Terminar com **"Tudo certo"** e mandar o print para o Claude. O registro fica em `instalacao\netbird_servidor_<data>.log`.
- [ ] **Certificado novo:** nos computadores da CMJ que já têm o atalho do SisCMJ (fora o próprio servidor), rodar de novo o `preparar_computador_usuario.cmd` como administrador, com o `SisCMJ_certificado.cer` novo da mesma pasta.

Opções: `-SoConferir` (só mostra), `-Sim` (não pergunta) e `-Desfazer` (tira a rede e o nome do NetBird da regra e do `instalacao.json`).

## 5. Testar de fora (sem ocupar vaga de usuário)

- [ ] No painel, crie outra chave: `teste-notebook-celso`, **uso único**, **ephemeral ligado** (a máquina some sozinha 10 minutos depois de desconectar).
- [ ] No seu notebook: instalar o NetBird e rodar `netbird up --setup-key <chave>`.
- [ ] Rodar o `preparar_computador_usuario.cmd` do servidor no notebook (certificado) e abrir **https://servidor.netbird.cloud:5443/** → tela de login do SisCMJ, **sem aviso de certificado**.
- [ ] Reiniciar o servidor **sem entrar no Windows** e testar de novo.
- [ ] Terminado o teste: `netbird down` e desinstalar o NetBird do notebook. O teste não ocupa vaga, porque a máquina entrou por chave, sem login de pessoa.

## 6. Se algo der errado

- `configurar_netbird_servidor.cmd -Desfazer` tira a liberação. A cópia `instalacao.json.antes_netbird_<data>` guarda como estava antes.
- Desinstalar o NetBird não mexe no SisCMJ.

---

## Resultado esperado

| Item | OK? |
|---|---|
| Conta criada com o Gmail da CMJ e expiração da sessão conferida | |
| Servidor conectado por chave, nome `servidor.netbird.cloud` | |
| Script terminou com "Tudo certo" | |
| Computadores com atalho atualizados com o certificado novo | |
| `https://servidor.netbird.cloud:5443/` abre de fora, também depois de reiniciar o servidor | |
| Em Team › Users só aparecem pessoas | |

**Próximo – Módulo 2:** PC da Renata (NetBird com o login dela, certificado e atalho `https://servidor.netbird.cloud:5443/`) e folha de instruções de 1 página com prints.
