# Tailscale – Módulo 1: conta da CMJ e servidor

> **02/12/2026: SUBSTITUÍDO pelo NetBird** (`docs/NetBird_Modulo1_Servidor.md`). Motivo: o plano grátis do Tailscale não vale para empresa, e o plano pago exige e-mail de domínio próprio. Mantido só como referência.

**Versão 1.1 (02/12/2026).** Acesso de fora pelo Tailscale (substitui a VPN do item 12 do roteiro de instalação).
**Objetivo:** servidor da CMJ acessível pelo Tailscale, sempre ligado, e teste a partir do notebook do Celso.
**Quem faz:** Celso, como administrador do servidor (pelo AnyViewer). **Tempo:** 30 a 45 minutos.
**Fora deste módulo:** PC da Renata (módulo 2), restrição de acessos (módulo 3), celulares (módulo 4, pago à parte).

Dados do servidor (levantamento de 28/11/2026 e instalação de teste P28e):
nome do Windows **SERVIDOR**, IP **192.168.1.50**, rede **Pública** (instalado com `-AceitarRedePublica`),
porta **5443** (HTTPS), certificado com SERVIDOR, localhost e 192.168.1.50.

---

## 0. Decisão antes de tudo: o plano do Tailscale ⚠️

O Tailscale **não deixa conta criada com Gmail sair do plano gratuito Personal**, e o Personal **não pode ser usado por empresa**.
Para a CMJ ter o plano pago (Standard, cerca de US$ 8 por usuário/mês), a conta precisa ser criada com um **e-mail de domínio próprio** (ex.: `@construtoracmj.com.br`).

| Opção | O que é | Observação |
|---|---|---|
| **A** | Domínio próprio + e-mail profissional (Google Workspace ou Microsoft 365) e conta do Tailscale com esse e-mail | Resolve também o "e-mail do domínio próprio" pendente desde 20/11 (SMTP externa). 14 dias de teste grátis, depois o Standard. |
| **B** | Conta com o Gmail da CMJ no plano gratuito | Fora dos termos do Tailscale (uso comercial). Não recomendado. |
| **C** | Voltar à VPN WireGuard (decisão de 19/11) | Gratuita, mas bem mais difícil de configurar e depende do técnico. |

- [ ] Opção escolhida pela CMJ: ____

## 1. Criar a conta da CMJ

- [ ] Verificação em duas etapas ligada no e-mail que vai ser dono da conta (quem entra nesse e-mail controla a rede).
- [ ] **https://login.tailscale.com** → entrar com o e-mail da CMJ.
- [ ] **Billing**: conferir o plano.

## 2. Instalar no servidor

- [ ] No servidor: baixar em **https://tailscale.com/download/windows** e instalar.
- [ ] Ícone do Tailscale perto do relógio → **Log in** → entrar com o **e-mail da CMJ** → **Connect**.
- [ ] Ícone do Tailscale → **Settings** (ou Preferences) → marcar **Run unattended**. (O servidor é usado pela Juliana: sem isso, o Tailscale cai quando ela sai do Windows.)

## 3. Ajustes no painel (https://login.tailscale.com/admin/machines)

- [ ] Nome da máquina = **servidor** (igual ao Windows; o certificado do SisCMJ já tem esse nome). Se aparecer `servidor-1` ou outro: **⋯ → Edit machine name**.
- [ ] **⋯ → Disable key expiry**. ⚠️ Obrigatório: sem isso o servidor sai da rede sozinho depois de alguns meses.
- [ ] Página **DNS**: **MagicDNS** ligado (já vem ligado em conta nova).

## 4. Script no servidor (o Claude preparou)

Scripts novos: `instalacao\configurar_tailscale_servidor.cmd` e `.ps1`. Eles entram no pacote do `publicar.cmd`. Enquanto não houver pacote novo, copie os dois para `C:\SisCMJ_Instalacao\SisCMJ_2.8.0_20261128_1756\instalacao\` no servidor.

- [ ] Botão direito em `configurar_tailscale_servidor.cmd` → **Executar como administrador**.
- [ ] O script **não para o sistema**. Ele:
  1. confere se o Tailscale está conectado;
  2. confere o nome da máquina, a expiração da chave, o Run unattended e o MagicDNS (avisa o que faltar nos passos 2 e 3);
  3. muda a rede do Tailscale para **Privada**, se estiver Pública;
  4. libera a porta 5443 também para a rede do Tailscale (`100.64.0.0/10`) e grava isso no `instalacao.json`, **para o `atualizar.cmd` manter a liberação nas próximas versões**;
  5. confere `/api/saude` pelo IP do Tailscale e mostra o endereço da Renata.
- [ ] Terminar com **"Tudo certo"**. Se aparecer `[ATENCAO]`, corrigir e rodar de novo (pode rodar quantas vezes quiser).
- [ ] Mandar o print para o Claude. O registro fica em `instalacao\tailscale_servidor_<data>.log`.

Opções: `-SoConferir` (só mostra a situação) e `-Desfazer` (tira a liberação do Tailscale). Use numa janela de comando como administrador.

## 5. Testar do seu notebook

- [ ] No painel: **Users → Invite users** → a **sua** conta. Você fica como administrador e a CMJ continua dona.
- [ ] Instalar o Tailscale no notebook e entrar com a sua conta.
- [ ] No navegador: **https://servidor:5443/** → abre a tela de login do SisCMJ **sem aviso de certificado**. Seu notebook já confia no certificado? Se não, rode o `preparar_computador_usuario.cmd` da instalação.
- [ ] Reiniciar o servidor **sem entrar no Windows** e testar de novo (confere o Run unattended).

## 6. Se algo der errado

- `configurar_tailscale_servidor.cmd -Desfazer` volta a regra do firewall e o `instalacao.json` ao que eram. Há também a cópia `instalacao.json.antes_tailscale_<data>`.
- Desinstalar o Tailscale não mexe no SisCMJ.

---

## Resultado esperado

| Item | OK? |
|---|---|
| Plano decidido (seção 0) | |
| Servidor conectado com o nome `servidor` | |
| Run unattended e expiração da chave desativada | |
| Script terminou com "Tudo certo" | |
| `https://servidor:5443/` abre pelo notebook, de fora da CMJ | |
| Abre de novo depois de reiniciar o servidor | |

**Próximo – Módulo 2:** PC da Renata (Tailscale, certificado e atalho `https://servidor:5443/`). O atalho de hoje usa `192.168.1.50`, que só funciona dentro da CMJ. Também uma folha de instruções de 1 página com prints.
