/* =============================================================================
   SistemaCMJ - js/instalacao.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 20/11/2026 (fase 3d)
   Descrição : Primeiro acesso da instalação (só no próprio servidor): define a
               senha do administrador geral e a senha provisória do
               administrador da empresa, de uma vez. Pede confirmação antes de
               gravar e mostra "Concluído"; depois vai para o login.
   Alteração : 13/12/2026 (P44g1) - a tela confundia (dicas por cima dos
               campos): dicas fixas abaixo dos campos, as duas senhas em
               partes numeradas, regras conferidas enquanto digita
               (js/senha-regras.js) e "Mostrar as senhas digitadas".
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  Layout.aplicarIdentidade();
  const $ = (id) => document.getElementById(id);
  const texto = $('texto-situacao');

  const r = await Api.get('/api/instalacao');
  if (!r || (!r.sucesso && /404/.test(r.mensagem || ''))) {
    texto.textContent = 'Esta tela só pode ser usada no próprio servidor.';
    return;
  }
  if (!r.sucesso) { await Mensagens.tratar(r); texto.textContent = 'Não foi possível conferir a instalação.'; return; }
  const s = r.dados;
  if (!s.pendente) {
    texto.textContent = 'A instalação já foi concluída: os administradores já têm senha.';
    const a = document.createElement('a'); a.href = '/login.html'; a.textContent = 'Ir para o login'; a.className = 'botao botao-principal';
    texto.after(a);
    return;
  }
  texto.textContent = 'Crie aqui, uma única vez, as senhas dos dois administradores: a sua (' + s.loginGeral + ') e uma senha provisória para o administrador da empresa (' +
    s.loginEmpresa + '), que ele troca no primeiro login.';
  $('rotulo-geral').textContent = 'Senha do administrador geral (' + s.loginGeral + ')';
  $('rotulo-empresa').textContent = 'Senha provisória do administrador da empresa (' + s.loginEmpresa + ')';
  $('campos').hidden = false;
  const regrasGeral = RegrasSenha.ligar({ senha: $('senha-geral'), repeticao: $('senha-geral-2'), minimo: s.tamanhoMinimo });
  const regrasEmpresa = RegrasSenha.ligar({ senha: $('senha-empresa'), repeticao: $('senha-empresa-2'), minimo: s.tamanhoMinimo });
  RegrasSenha.mostrarSenhas($('mostrar-senhas'), ['senha-geral', 'senha-geral-2', 'senha-empresa', 'senha-empresa-2'].map($));
  $('senha-geral').focus();

  $('form-instalacao').addEventListener('submit', async (e) => {
    e.preventDefault();
    const g = $('senha-geral').value, g2 = $('senha-geral-2').value, p = $('senha-empresa').value, p2 = $('senha-empresa-2').value;
    if (!g) { await Mensagens.alerta('Informe a senha do administrador geral.', 'ATENCAO', { foco: $('senha-geral') }); return; }
    if (g !== g2) { await Mensagens.alerta('As duas senhas do administrador geral não são iguais.', 'ATENCAO', { foco: $('senha-geral-2') }); return; }
    if (!p) { await Mensagens.alerta('Informe a senha provisória do administrador da empresa.', 'ATENCAO', { foco: $('senha-empresa') }); return; }
    if (p !== p2) { await Mensagens.alerta('As duas senhas provisórias não são iguais.', 'ATENCAO', { foco: $('senha-empresa-2') }); return; }
    if (!regrasGeral.ok()) { await Mensagens.alerta('A senha do administrador geral ainda não cumpre as regras da lista.', 'ATENCAO', { foco: $('senha-geral') }); return; }
    if (!regrasEmpresa.ok()) { await Mensagens.alerta('A senha provisória ainda não cumpre as regras da lista.', 'ATENCAO', { foco: $('senha-empresa') }); return; }
    if (!(await Mensagens.confirmar('Gravar?', 'Grava as senhas dos dois administradores. Esta tela não abre de novo depois disso.', 'Gravar'))) return;

    $('botao-gravar').disabled = true;
    const x = await Api.post('/api/instalacao/senhas', { senhaGeral: g, senhaEmpresa: p });
    $('botao-gravar').disabled = false;
    if (!(await Mensagens.tratar(x, { foco: $('senha-geral') }))) return;
    for (const id of ['senha-geral', 'senha-geral-2', 'senha-empresa', 'senha-empresa-2']) $(id).value = '';
    await Mensagens.concluido(x.mensagem || 'Senhas gravadas.');
    location.href = '/login.html';
  });
});
