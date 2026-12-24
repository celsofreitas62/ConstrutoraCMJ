/* =============================================================================
   SistemaCMJ - js/banco/conta.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 25/11/2026 (etapa 04e)
   Descrição : Ficha da conta bancária, caixa ou conta de permuta (BANCO_CONTA):
               incluir (?empresa= já escolhe a empresa), alterar, desativar,
               reativar e excluir (lixeira), abas Anexos e Histórico. Caixa e
               Permuta escondem banco, agência e conta. Com movimento
               (TEM_MOVIMENTO), empresa, tipo e saldo inicial ficam travados;
               a trava que vale está no BANCO_Conta_Gravar.
               04i4 (02/12/2026): parceiro padrão na conciliação
               (ID_PESSOA_PADRAO), escolha com busca.
               P49 (21/12/2026): botão Corrigir saldo inicial (ação
               SALDO_INICIAL): prévia do saldo de hoje, motivo e gravação.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const idConta = parseInt(Util.parametro('id') || '0', 10) || null;
  const empresaInicial = Util.parametro('empresa') || '';
  let sujo = false;
  let ativo = true;
  let naLixeira = false;
  let temMovimento = false;
  let podeEditar = idConta ? acoes.has('ALTERAR') : acoes.has('INCLUIR');
  const carregadas = new Set();
  const seletorPessoa = Seletor.criar($('seletor-pessoa-padrao'), {
    tipo: 'PESSOA', rotulo: 'Parceiro padrão na conciliação',
    aoMudar: () => { sujo = true; }
  });

  // ---------- Abas ----------
  const abas = [...document.querySelectorAll('.aba')];
  function abrirAba(aba) {
    for (const a of abas) {
      const ativa = a === aba;
      a.setAttribute('aria-selected', ativa ? 'true' : 'false');
      a.tabIndex = ativa ? 0 : -1;
      $(a.getAttribute('aria-controls')).hidden = !ativa;
    }
    if (aba.id === 'aba-historico' && !carregadas.has('historico')) carregarHistorico();
    if (aba.id === 'aba-anexos' && !carregadas.has('anexos')) carregarAnexos();
  }
  abas.forEach((a) => a.addEventListener('click', () => abrirAba(a)));

  let anexos = null;
  async function carregarAnexos() {
    if (!anexos) anexos = Anexos.criar($('anexos'), {
      item: 'BANCO_CONTA', tabela: 'BANCO.Conta', id: idConta, podeAnexar: acoes.has('ALTERAR') && !naLixeira,
      aoMudar: (qtd) => { $('aba-anexos').textContent = 'Anexos' + (qtd ? ' (' + qtd + ')' : ''); }
    });
    if (await anexos.carregar()) carregadas.add('anexos');
  }
  let historico = null;
  async function carregarHistorico() {
    if (!historico) historico = Historico.criar($('historico'), {
      item: 'BANCO_CONTA', tabela: 'BANCO.Conta', id: idConta, nomeRegistro: 'Conta', podeDesfazer: acoes.has('DESFAZER'),
      aoDesfazer: () => { sujo = false; Util.recarregar('/banco/conta.html?id=' + encodeURIComponent(idConta) + '#historico'); }
    });
    if (await historico.carregar()) carregadas.add('historico');
  }

  // ---------- Tipo: caixa e permuta não têm banco ----------
  const temBanco = () => !['CAIXA', 'PERMUTA'].includes($('tipo').value);
  function aplicarTipo() { for (const el of document.querySelectorAll('.so-banco')) el.hidden = !temBanco(); }
  $('tipo').addEventListener('change', aplicarTipo);

  // ---------- Listas de escolha ----------
  async function carregarEscolhas(conta) {
    const [rEmp, rBco] = await Promise.all([Api.get('/api/cad/empresas'), Api.get('/api/banco/bancos')]);
    for (const e of (rEmp.sucesso ? rEmp.dados || [] : []).filter((x) => x.ATIVO || (conta && x.ID_EMPRESA === conta.ID_EMPRESA))) {
      const op = Util.el('option', null, (e.NOME_FANTASIA || e.RAZAO_SOCIAL) + (e.ATIVO ? '' : ' (inativa)'));
      op.value = e.ID_EMPRESA;
      $('idEmpresa').append(op);
    }
    const bancos = rBco.sucesso ? rBco.dados || [] : [];
    if (conta && conta.ID_BANCO && !bancos.some((b) => b.ID_BANCO === conta.ID_BANCO))
      bancos.push({ ID_BANCO: conta.ID_BANCO, CODIGO: conta.BANCO_CODIGO, NOME: conta.BANCO_NOME + ' (inativo)' });
    for (const b of bancos) {
      const op = Util.el('option', null, b.CODIGO + ' - ' + b.NOME);
      op.value = b.ID_BANCO;
      $('idBanco').append(op);
    }
  }

  function atualizarCabecalho(c) {
    $('titulo').textContent = c ? c.DESCRICAO : 'Nova conta';
    document.title = 'SistemaCMJ – ' + (c ? c.DESCRICAO : 'Nova conta');
    if (!c) { $('subtitulo').textContent = 'Preencha os dados e clique em Gravar.'; return; }
    $('subtitulo').textContent = [c.EMPRESA_NOME_FANTASIA || c.EMPRESA_RAZAO_SOCIAL, Rotulos.de('contaTipo', c.TIPO),
      c.PADRAO_DA_EMPRESA ? 'Conta padrão da empresa' : '', c.ATIVO ? 'Ativa' : 'Inativa'].filter(Boolean).join(' · ');
    const partes = [];
    Api.marcarLido('/api/banco/contas', 'CONTA', idConta, c.DT_ALTERACAO || c.DT_CRIACAO);
    if (c.DT_CRIACAO) partes.push('Criada em ' + Util.dataHora(c.DT_CRIACAO) + (c.USUARIO_CRIACAO ? ' por ' + c.USUARIO_CRIACAO : ''));
    if (c.DT_ALTERACAO) partes.push('Alterada em ' + Util.dataHora(c.DT_ALTERACAO) + (c.USUARIO_ALTERACAO ? ' por ' + c.USUARIO_ALTERACAO : ''));
    if (c.CODIGO_ACCESS) partes.push('Código no Access: ' + c.CODIGO_ACCESS);
    $('rodape').textContent = partes.join(' · ');
  }

  // ---------- Carga ----------
  if (idConta) {
    const r = await Api.get('/api/banco/contas/' + idConta);
    if (!(await Mensagens.tratar(r))) { location.href = '/banco/contas.html'; return; }
    const c = r.dados;
    await carregarEscolhas(c);
    $('idEmpresa').value = c.ID_EMPRESA;
    $('descricao').value = c.DESCRICAO;
    $('tipo').value = c.TIPO;
    $('idBanco').value = c.ID_BANCO ?? '';
    for (const [campo, coluna] of Object.entries({ agencia: 'AGENCIA', agenciaDv: 'AGENCIA_DV', numero: 'NUMERO', numeroDv: 'NUMERO_DV', contaContabilRef: 'CONTA_CONTABIL_REF', ordem: 'ORDEM' }))
      $(campo).value = c[coluna] ?? '';
    $('limiteCredito').value = Util.moeda(c.LIMITE_CREDITO);
    $('saldoInicial').value = Util.moeda(c.SALDO_INICIAL);
    $('dtSaldoInicial').value = Util.dataIso(c.DT_SALDO_INICIAL);
    $('concilia').checked = !!c.CONCILIA;
    await seletorPessoa.definir(c.ID_PESSOA_PADRAO || null);
    $('mostraSaldo').checked = !!c.MOSTRA_SALDO;
    ativo = !!c.ATIVO;
    naLixeira = !!c.NA_LIXEIRA;
    temMovimento = !!c.TEM_MOVIMENTO;
    atualizarCabecalho(c);
    $('aba-anexos').hidden = false;
    $('aba-historico').hidden = false;
    $('aviso-movimento').hidden = !temMovimento;
    if (naLixeira) {
      const aviso = $('aviso-lixeira');
      aviso.replaceChildren(document.createTextNode('Esta conta está na lixeira: a ficha abre só para consulta. Para usar de novo, recupere na '));
      const link = Util.el('a', null, 'Lixeira');
      link.href = '/sis/lixeira.html?item=BANCO_CONTA';
      aviso.append(link, document.createTextNode('.'));
      aviso.hidden = false;
    }
    $('link-extrato').href = '/banco/extrato.html?conta=' + encodeURIComponent(idConta);
    $('link-extrato').hidden = naLixeira || !Layout.acoesDe('banco/extrato.html').has('VER');
    $('botao-saldo-inicial').hidden = naLixeira || !temMovimento || !acoes.has('SALDO_INICIAL');
    $('botao-excluir').hidden = naLixeira || temMovimento || !acoes.has('EXCLUIR');
    $('botao-desativar').hidden = naLixeira || !ativo || !acoes.has('DESATIVAR');
    $('botao-reativar').hidden = naLixeira || ativo || !acoes.has('DESATIVAR');
  } else {
    await carregarEscolhas(null);
    $('idEmpresa').value = empresaInicial;
    $('tipo').value = 'CORRENTE';
    const sicredi = [...$('idBanco').options].find((o) => o.textContent.startsWith('748 '));
    if (sicredi) $('idBanco').value = sicredi.value;
    atualizarCabecalho(null);
  }
  aplicarTipo();

  if (naLixeira) podeEditar = false;
  $('botao-gravar').hidden = !podeEditar;
  if (!podeEditar) { for (const el of $('ficha').querySelectorAll('input, select, textarea')) el.disabled = true; seletorPessoa.habilitar(false); }
  else if (temMovimento) for (const id of ['idEmpresa', 'tipo', 'saldoInicial', 'dtSaldoInicial']) $(id).disabled = true;
  $('ficha').addEventListener('input', () => { sujo = true; });
  $('ficha').addEventListener('change', () => { sujo = true; });
  if (podeEditar) ($('idEmpresa').value ? $('descricao') : $('idEmpresa')).focus();

  for (const id of ['limiteCredito', 'saldoInicial']) {
    $(id).addEventListener('blur', () => {
      const v = Util.lerMoeda($(id).value);
      if (!Number.isNaN(v)) $(id).value = Util.moeda(v);
    });
  }

  // ---------- Gravar ----------
  $('ficha').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    if (!podeEditar) return;
    const limite = Util.lerMoeda($('limiteCredito').value);
    const saldo = Util.lerMoeda($('saldoInicial').value);
    const falta = !$('idEmpresa').value ? ['idEmpresa', 'Escolha a empresa titular da conta.']
      : !$('descricao').value.trim() ? ['descricao', 'Informe a descrição da conta (ex.: Sicredi Orion).']
      : (temBanco() && !$('idBanco').value) ? ['idBanco', 'Escolha o banco da conta.']
      : (temBanco() && (!$('agencia').value.trim() || !$('numero').value.trim())) ? [$('agencia').value.trim() ? 'numero' : 'agencia', 'Informe a agência e o número da conta.']
      : Number.isNaN(limite) ? ['limiteCredito', 'Limite de crédito inválido. Use só números, com vírgula nos centavos.']
      : Number.isNaN(saldo) ? ['saldoInicial', 'Saldo inicial inválido. Use só números, com vírgula nos centavos.']
      : (saldo !== 0 && !$('dtSaldoInicial').value) ? ['dtSaldoInicial', 'Informe a data do saldo inicial.'] : null;
    if (falta) { await Mensagens.alerta(falta[1], 'ATENCAO', { foco: $(falta[0]) }); return; }
    const desc = $('descricao').value.trim();
    if (!(await Mensagens.confirmar('Gravar?', (idConta ? 'Confirma a gravação das alterações da conta ' : 'Confirma a inclusão da conta ') + desc + '?', 'Gravar'))) return;
    const corpo = {
      idConta, idEmpresa: Number($('idEmpresa').value), descricao: desc, tipo: $('tipo').value,
      idBanco: temBanco() && $('idBanco').value ? Number($('idBanco').value) : null,
      agencia: $('agencia').value, agenciaDv: $('agenciaDv').value, numero: $('numero').value, numeroDv: $('numeroDv').value,
      limiteCredito: temBanco() ? limite : 0, saldoInicial: saldo, dtSaldoInicial: $('dtSaldoInicial').value || null,
      concilia: temBanco() && $('concilia').checked, mostraSaldo: $('mostraSaldo').checked,
      contaContabilRef: $('contaContabilRef').value, ordem: $('ordem').value === '' ? 0 : Number($('ordem').value),
      idPessoaPadrao: temBanco() ? (seletorPessoa.valor() || null) : null
    };
    const botao = $('botao-gravar');
    botao.disabled = true;
    const r = await Api.post('/api/banco/contas', corpo);
    botao.disabled = false;
    if (!(await Mensagens.tratar(r))) return;
    sujo = false;
    await Mensagens.concluido(r.mensagem || 'Conta gravada.');
    location.replace('/banco/conta.html?id=' + encodeURIComponent((r.dados && r.dados.id) || idConta));
  });

  // ---------- Desativar / reativar / excluir / sair ----------
  async function mudarSituacao(reativar) {
    const desc = $('descricao').value.trim() || 'esta conta';
    if (sujo && !(await Mensagens.confirmar('Há alterações não gravadas', 'Esta ação não grava as outras alterações da ficha, que serão perdidas. Continuar?', 'Continuar'))) return;
    const ok = reativar
      ? await Mensagens.confirmar('Reativar conta?', desc + ' volta a aparecer nas listas de escolha.', 'Reativar')
      : await Mensagens.confirmar('Desativar conta?', desc + ' será desativada: some das listas de escolha, mas o movimento e o histórico continuam.', 'Desativar');
    if (!ok) return;
    const r = await Api.post('/api/banco/contas/' + idConta + '/excluir', { reativar });
    if (!(await Mensagens.tratar(r))) return;
    await Mensagens.concluido(r.mensagem || 'Situação alterada.');
    location.replace('/banco/conta.html?id=' + encodeURIComponent(idConta));
  }
  $('botao-desativar').addEventListener('click', () => mudarSituacao(false));
  $('botao-reativar').addEventListener('click', () => mudarSituacao(true));
  $('botao-excluir').addEventListener('click', async () => {
    const desc = $('descricao').value.trim() || 'esta conta';
    if (sujo && !(await Mensagens.confirmar('Há alterações não gravadas', 'Excluir não grava as outras alterações da ficha, que serão perdidas. Continuar?', 'Continuar'))) return;
    const motivo = await Mensagens.pedirTexto('Excluir conta?',
      desc + ' vai para a lixeira: some de todas as telas e pode ser recuperada na Lixeira até o prazo acabar; depois é apagada de vez. '
      + 'Só dá para excluir conta sem nenhum movimento (senão, use Desativar).',
      { rotulo: 'Motivo (opcional)', botao: 'Excluir', tipo: 'textarea', dica: 'Por que está excluindo. Opcional. Aparece na Lixeira e no histórico.' });
    if (motivo === null) return;
    const r = await Api.post('/api/sis/lixeira/excluir', { item: 'BANCO_CONTA', tabela: 'BANCO.Conta', idRegistro: idConta, motivo });
    if (!(await Mensagens.tratar(r))) return;
    sujo = false;
    await Mensagens.concluido(r.mensagem || 'Conta enviada para a lixeira.');
    location.replace('/banco/contas.html');
  });

  // ---------- Corrigir saldo inicial (P49) ----------
  function corrigirSaldoInicial() {
    return new Promise((resolver) => {
      const desc = $('descricao').value.trim();
      const janela = document.createElement('dialog');
      janela.className = 'janela janela-larga';
      janela.setAttribute('aria-labelledby', 'janela-saldo-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Corrigir saldo inicial');
      h2.id = 'janela-saldo-titulo';
      topo.append(h2);
      const explica = Util.el('p', 'janela-texto', 'Conta ' + desc + '. Informe o saldo do começo do dia escolhido. O movimento antes dessa data é só histórico e não entra no saldo.');
      const grade = Util.el('div', 'grade');
      const campo = (rotulo, dica, el, classe) => {
        const l = Util.el('label', 'campo ' + classe, rotulo);
        l.dataset.dica = dica;
        l.append(el);
        grade.append(l);
        return el;
      };
      const valor = campo('Saldo inicial (R$) *', 'Saldo certo da conta no começo do dia informado ao lado. Zero se a conta começou zerada; negativo com o sinal de menos.', document.createElement('input'), 's-2');
      valor.id = 'correcao-saldo';
      valor.inputMode = 'decimal';
      valor.autocomplete = 'off';
      valor.value = $('saldoInicial').value;
      const data = campo('Data do saldo inicial *', 'Dia do saldo inicial. Não pode ser futura.', document.createElement('input'), 's-2');
      data.id = 'correcao-data';
      data.type = 'date';
      data.value = $('dtSaldoInicial').value;
      const motivo = campo('Motivo *', 'Por que o saldo inicial está sendo corrigido (ex.: extrato do banco conferido). Obrigatório, pelo menos 5 letras. Fica registrado e vai no e-mail de aviso.', document.createElement('textarea'), 's-4');
      motivo.id = 'correcao-motivo';
      motivo.rows = 2;
      motivo.maxLength = 400;
      const info = Util.el('div', 'aviso-faixa');
      info.id = 'correcao-previa';
      info.style.marginTop = '12px';
      info.setAttribute('role', 'status');
      info.hidden = true;
      const erro = Util.el('div', 'aviso-revisar');
      erro.setAttribute('role', 'alert');
      erro.hidden = true;
      const barra = Util.el('div', 'janela-botoes');
      const cancelar = Util.el('button', 'botao', 'Cancelar');
      cancelar.type = 'button';
      cancelar.dataset.dica = 'Fecha sem corrigir (Esc).';
      const ok = Util.el('button', 'botao botao-principal', 'Corrigir');
      ok.type = 'button';
      ok.disabled = true;
      ok.dataset.dica = 'Grava a correção (pede confirmação antes).';
      barra.append(cancelar, ok);
      const fechar = (v) => { janela.close(); janela.remove(); resolver(v); };
      cancelar.addEventListener('click', () => fechar(false));
      janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(false); });

      const mostrarErro = (t) => { erro.textContent = t || ''; erro.hidden = !t; };
      let vez = 0;
      let previa = null;
      async function conferir() {
        const minha = ++vez;
        previa = null;
        ok.disabled = true;
        info.hidden = true;
        mostrarErro('');
        const v = Util.lerMoeda(valor.value);
        if (!valor.value.trim() || Number.isNaN(v)) { mostrarErro('Informe o saldo inicial só com números, com vírgula nos centavos (zero, se a conta começou zerada).'); return; }
        if (!data.value) { mostrarErro('Informe a data do saldo inicial.'); return; }
        if (v === Util.lerMoeda($('saldoInicial').value) && data.value === $('dtSaldoInicial').value) return;   // ainda não mudou nada
        const r = await Api.post('/api/banco/contas/' + idConta + '/saldo-inicial/conferir', { saldoInicial: v, dtSaldoInicial: data.value });
        if (minha !== vez) return;
        if (!r.sucesso) { mostrarErro(r.mensagem); return; }
        previa = r.dados;
        const linhas = ['Saldo inicial: de ' + Util.moeda(previa.saldoAntes) + (previa.dataAntes ? ' em ' + Util.data(previa.dataAntes) : ' (sem data)')
          + ' para ' + Util.moeda(previa.saldoDepois) + ' em ' + Util.data(previa.dataDepois) + '.',
          'Saldo de hoje: de ' + Util.moeda(previa.hojeAntes) + ' para ' + Util.moeda(previa.hojeDepois) + '.'];
        if (previa.qtdSaem) linhas.push(previa.qtdSaem + ' movimento(s) deixam de contar no saldo (ficam só como histórico).');
        if (previa.qtdEntram) linhas.push(previa.qtdEntram + ' movimento(s) que eram só histórico passam a contar no saldo.');
        info.replaceChildren(...linhas.map((t) => Util.el('div', null, t)));
        info.hidden = false;
        ok.disabled = false;
      }
      const conferirLogo = Util.atrasar(conferir, 400);
      const mudou = () => { vez++; previa = null; ok.disabled = true; conferirLogo(); };
      valor.addEventListener('input', mudou);
      data.addEventListener('input', mudou);
      valor.addEventListener('blur', () => { const v = Util.lerMoeda(valor.value); if (valor.value.trim() && !Number.isNaN(v)) valor.value = Util.moeda(v); });

      ok.addEventListener('click', async () => {
        if (!previa) return;
        const p = previa;
        const m = motivo.value.trim();
        if (m.length < 5) { mostrarErro('Informe o motivo da correção (pelo menos 5 letras).'); motivo.focus(); return; }
        mostrarErro('');
        if (!(await Mensagens.confirmar('Gravar?', 'Confirma a correção do saldo inicial da conta ' + desc + ' para ' + Util.moeda(p.saldoDepois) + ' em ' + Util.data(p.dataDepois)
          + '? O saldo de hoje passa a ' + Util.moeda(p.hojeDepois) + '.', 'Gravar'))) return;
        ok.disabled = true;
        const r = await Api.post('/api/banco/contas/' + idConta + '/saldo-inicial', { saldoInicial: p.saldoDepois, dtSaldoInicial: p.dataDepois, motivo: m });
        if (!r.sucesso) { ok.disabled = false; mostrarErro(r.mensagem); return; }
        janela.close(); janela.remove();
        await Mensagens.concluido(r.mensagem || 'Saldo inicial corrigido.');
        resolver(true);
      });

      janela.append(topo, explica, grade, info, erro, barra);
      document.body.append(janela);
      janela.showModal();
      valor.focus();
      valor.select();
    });
  }
  $('botao-saldo-inicial').addEventListener('click', async () => {
    if (sujo && !(await Mensagens.confirmar('Há alterações não gravadas', 'Corrigir o saldo inicial não grava as outras alterações da ficha, que serão perdidas. Continuar?', 'Continuar'))) return;
    if (!(await corrigirSaldoInicial())) return;
    sujo = false;
    location.replace('/banco/conta.html?id=' + encodeURIComponent(idConta));
  });

  async function sair(destino) {
    if (sujo && podeEditar && !(await Mensagens.confirmar('Descartar alterações?', 'Há alterações que ainda não foram gravadas. Elas serão perdidas.', 'Descartar'))) return;
    location.href = destino;
  }
  const voltar = empresaInicial && !idConta ? '/cad/empresa.html?id=' + encodeURIComponent(empresaInicial) + '#contas' : '/banco/contas.html';
  if (empresaInicial && !idConta) $('link-voltar').textContent = '‹ Voltar para a ficha da empresa';
  $('botao-cancelar').addEventListener('click', () => sair(voltar));
  $('link-voltar').addEventListener('click', (e) => { e.preventDefault(); sair(voltar); });
  if (idConta && location.hash === '#historico') abrirAba($('aba-historico'));
  if (idConta && location.hash === '#anexos') abrirAba($('aba-anexos'));
});
