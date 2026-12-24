/* =============================================================================
   SistemaCMJ - js/fin/ocorrencia.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 05/12/2026 (P02d)
   Descrição : Ficha da ocorrência mensal (FIN_OCORRENCIA): incluir, alterar,
               pausar (com motivo e até quando), encerrar (com motivo),
               reativar, aba Histórico (com desfazer). "Próximos vencimentos"
               ao vivo: com a regra ainda não gravada calcula pela regra da
               tela (sem gravar nada); gravada e sem mudança na regra, mostra
               os meses já gerados e os pausados. Depois de gerar, tipo,
               frequência e primeiro mês ficam travados (a trava que vale está
               no FIN_Ocorrencia_Gravar).
   Changelog:
     v1.1 (07/12/2026) - P02e3: ?voltar=/ (aberta pela projeção da agenda na
                         tela inicial): o Voltar e o Cancelar devolvem à agenda.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const id = parseInt(Util.parametro('id') || '0', 10) || null;
  const SIT = { ATIVA: 'Ativa', PAUSADA: 'Pausada', ENCERRADA: 'Encerrada' };
  const mesBr = (d) => (d ? String(d).substring(5, 7) + '/' + String(d).substring(0, 4) : '');
  const mesIso = (d) => (d ? String(d).substring(0, 7) : '');
  let atual = null;
  let sujo = false;
  let regraMudou = !id;
  let podeEditar = id ? acoes.has('ALTERAR') : acoes.has('INCLUIR');
  const marcar = () => { sujo = true; };
  // P02e3: aberta pela projeção da tela inicial (?voltar=/) volta para a agenda.
  const voltar = Util.parametro('voltar');
  const voltarValido = voltar && voltar.startsWith('/') && !voltar.startsWith('//') ? voltar : null;
  const lista = voltarValido || '/fin/ocorrencias.html';
  const fichaUrl = (n) => '/fin/ocorrencia.html?id=' + encodeURIComponent(n) + (voltarValido ? '&voltar=' + encodeURIComponent(voltarValido) : '');
  if (voltarValido) {
    $('link-voltar').href = lista;
    $('link-voltar').textContent = '‹ Voltar para ' + (voltarValido === '/' || voltarValido === '/index.html' ? 'a agenda' : 'a tela anterior');
  }

  const seletorPessoa = Seletor.criar($('seletor-pessoa'), {
    tipo: 'PESSOA', rotulo: 'Parceiro', aoMudar: marcar,
    dica: 'Fornecedor (a pagar) ou cliente (a receber) de cada lançamento. Obrigatório. Digite parte do nome ou o CPF/CNPJ.'
  });
  const seletorCentro = Seletor.criar($('seletor-centro'), {
    tipo: 'CENTRO', rotulo: 'Centro de custo', aoMudar: marcar,
    dica: 'Obra, escritório ou imóvel. Obrigatório. A empresa dos lançamentos é a do centro de custo.'
  });
  const seletorPlano = Seletor.criar($('seletor-plano'), {
    tipo: 'PLANO', rotulo: 'Conta do plano', aoMudar: marcar,
    dica: 'Conta do plano de contas (ex.: energia elétrica). Obrigatória.'
  });
  const seletorConta = Seletor.criar($('seletor-conta'), {
    tipo: 'CONTA', rotulo: 'Conta bancária prevista', aoMudar: marcar,
    dica: 'Conta por onde deve sair ou entrar o dinheiro. Opcional (vai como conta prevista da parcela).'
  });
  const seletorHistorico = Seletor.criar($('seletor-historico'), {
    tipo: 'HISTORICO', rotulo: 'Histórico padrão',
    dica: 'Texto pronto. Opcional. Ao escolher, preenche o Histórico se ele estiver vazio.',
    aoMudar: (x, h) => { marcar(); if (h && !$('historico').value.trim()) $('historico').value = h.DESCRICAO; }
  });
  const seletores = [seletorPessoa, seletorCentro, seletorPlano, seletorConta, seletorHistorico];

  // ---------- Abas ----------
  const abas = [...document.querySelectorAll('.aba')];
  let historico = null;
  function abrirAba(aba) {
    for (const a of abas) {
      const ativa = a === aba;
      a.setAttribute('aria-selected', ativa ? 'true' : 'false');
      a.tabIndex = ativa ? 0 : -1;
      $(a.getAttribute('aria-controls')).hidden = !ativa;
    }
    if (aba.id === 'aba-historico') {
      if (!historico) historico = Historico.criar($('historico-aba'), {
        item: 'FIN_OCORRENCIA', tabela: 'FIN.Ocorrencia', id, nomeRegistro: 'Ocorrência', podeDesfazer: acoes.has('DESFAZER'),
        aoDesfazer: () => { sujo = false; Util.recarregar(fichaUrl(id) + '#historico'); }
      });
      historico.carregar();
    }
  }
  abas.forEach((a) => a.addEventListener('click', () => abrirAba(a)));

  // ---------- Próximos vencimentos ----------
  let pedidoPrevia = 0;
  async function atualizarPrevia() {
    const meu = ++pedidoPrevia;
    const corpo = $('previa');
    let r;
    if (id && !regraMudou) r = await Api.get('/api/fin/ocorrencias/' + id + '/previa', { qtd: 12 });
    else {
      if (!$('diaVencimento').value || !$('competenciaInicio').value) {
        corpo.replaceChildren();
        $('previa-texto').textContent = 'Preencha o dia do vencimento e o primeiro mês para ver as datas.';
        return;
      }
      r = await Api.post('/api/fin/ocorrencias/previa', {
        tipo: $('tipo').value, frequencia: $('frequencia').value, diaVencimento: Number($('diaVencimento').value),
        mesesVencimento: Number($('mesesVencimento').value), ajusteDiaUtil: $('ajusteDiaUtil').value,
        competenciaInicio: $('competenciaInicio').value, competenciaFim: $('competenciaFim').value || null,
        qtdVezes: $('qtdVezes').value ? Number($('qtdVezes').value) : null, valor: Util.lerMoeda($('valor').value) || 0, qtd: 12
      });
    }
    if (meu !== pedidoPrevia) return;
    if (!r.sucesso) return;
    const linhas = r.dados || [];
    corpo.replaceChildren();
    $('previa-texto').textContent = linhas.length
      ? 'As próximas ' + linhas.length + ' vezes a partir deste mês, com o vencimento já ajustado ao dia útil.' + (regraMudou && id ? ' (Pela regra da tela, ainda não gravada.)' : '')
      : 'Nenhum vencimento a partir deste mês com esta regra.';
    for (const x of linhas) {
      const tr = Util.el('tr');
      const venc = Util.el('td', null, Util.data(x.DT_VENCIMENTO));
      if (x.DT_VENCIMENTO_BASE && x.DT_VENCIMENTO !== x.DT_VENCIMENTO_BASE) venc.append(' ', Util.el('span', 'etiqueta', 'era ' + Util.data(x.DT_VENCIMENTO_BASE)));
      const sit = Util.el('td');
      if (x.GERADA) sit.append(Util.el('span', 'situacao situacao-ativo', 'Já gerado'));
      else if (x.PAUSADA) sit.append(Util.el('span', 'situacao situacao-pendente', 'Pausado'));
      else sit.append(Util.el('span', 'situacao situacao-inativo', 'A gerar'));
      tr.append(Util.el('td', null, mesBr(x.COMPETENCIA)), Util.el('td', 'numero', String(x.NUMERO)), venc,
        Util.el('td', 'numero', Util.moeda(x.VALOR)), sit);
      corpo.append(tr);
    }
  }
  const previaAtrasada = Util.atrasar(atualizarPrevia, 400);
  for (const c of ['tipo', 'frequencia', 'diaVencimento', 'mesesVencimento', 'ajusteDiaUtil', 'competenciaInicio', 'competenciaFim', 'qtdVezes', 'valor']) {
    $(c).addEventListener('input', () => { regraMudou = true; previaAtrasada(); });
    $(c).addEventListener('change', () => { regraMudou = true; previaAtrasada(); });
  }

  // ---------- Carregar ----------
  function cabecalho() {
    if (!atual) { $('titulo').textContent = 'Nova ocorrência'; $('subtitulo').textContent = ''; return; }
    $('titulo').textContent = atual.DESCRICAO;
    $('subtitulo').textContent = (atual.TIPO === 'P' ? 'A pagar' : 'A receber') + ' · ' + SIT[atual.SITUACAO]
      + (atual.CODIGO_ACCESS ? ' · veio do Access (nº ' + atual.CODIGO_ACCESS + ')' : '');
  }

  if (id) {
    const r = await Api.get('/api/fin/ocorrencias/' + id);
    if (!(await Mensagens.tratar(r))) { location.replace('/fin/ocorrencias.html'); return; }
    atual = r.dados;
    Api.marcarLido('/api/fin/ocorrencias', 'OCORRENCIA', id, atual.DT_ALTERACAO || atual.DT_CRIACAO);
    const o = atual;
    $('tipo').value = o.TIPO; $('descricao').value = o.DESCRICAO; $('historico').value = o.HISTORICO || ''; $('documento').value = o.DOCUMENTO || '';
    $('integracao').value = o.INTEGRACAO; $('valor').value = Util.moeda(o.VALOR).replace('R$', '').trim(); $('valorEstimado').checked = !!o.VALOR_ESTIMADO;
    $('observacao').value = o.OBSERVACAO || ''; $('frequencia').value = o.FREQUENCIA; $('diaVencimento').value = o.DIA_VENCIMENTO;
    $('mesesVencimento').value = String(o.MESES_VENCIMENTO); $('ajusteDiaUtil').value = o.AJUSTE_DIA_UTIL;
    $('competenciaInicio').value = mesIso(o.COMPETENCIA_INICIO); $('competenciaFim').value = mesIso(o.COMPETENCIA_FIM);
    $('qtdVezes').value = o.QTD_VEZES || ''; $('atualizaValor').checked = !!o.ATUALIZA_VALOR; $('geracaoAutomatica').checked = !!o.GERACAO_AUTOMATICA;
    await Promise.all([seletorPessoa.definir(o.ID_PESSOA), seletorCentro.definir(o.ID_CENTRO_CUSTO), seletorPlano.definir(o.ID_PLANO_CONTA),
      seletorConta.definir(o.ID_CONTA_PREVISTA || null), seletorHistorico.definir(o.ID_HISTORICO_PADRAO || null)]);
    $('aba-historico').hidden = false;
    if (o.SITUACAO !== 'ATIVA') {
      $('aviso-situacao').textContent = (o.SITUACAO === 'PAUSADA' ? 'Pausada' + (o.PAUSADA_ATE ? ' até ' + mesBr(o.PAUSADA_ATE) + ' (volta a gerar nesse mês)' : ' até reativar') : 'Encerrada: não gera mais')
        + (o.MOTIVO_SITUACAO ? '. Motivo: ' + o.MOTIVO_SITUACAO : '.');
      $('aviso-situacao').hidden = false;
    }
    if (o.QTD_GERADAS > 0 || o.COMPETENCIA_ACCESS_ATE) {
      $('aviso-gerada').textContent = (o.QTD_GERADAS > 0 ? 'Já gerou ' + o.QTD_GERADAS + ' mês(es), o último em ' + mesBr(o.ULTIMA_COMPETENCIA) + ': tipo, frequência e primeiro mês não mudam mais. ' : '')
        + (o.COMPETENCIA_ACCESS_ATE ? 'O Access já gerou até ' + mesBr(o.COMPETENCIA_ACCESS_ATE) + '. ' : '')
        + 'Mudar o valor aqui vale para os próximos meses gerados.';
      $('aviso-gerada').hidden = false;
    }
    const podeSituacao = acoes.has('DESATIVAR');
    $('botao-pausar').hidden = !podeSituacao || o.SITUACAO !== 'ATIVA';
    $('botao-encerrar').hidden = !podeSituacao || o.SITUACAO === 'ENCERRADA';
    $('botao-reativar').hidden = !podeSituacao || o.SITUACAO === 'ATIVA';
  } else {
    $('tipo').value = Util.parametro('tipo') === 'R' ? 'R' : 'P';
    const d = new Date(); d.setDate(1); d.setMonth(d.getMonth() + 1);
    $('competenciaInicio').value = d.toISOString().substring(0, 7);
  }
  cabecalho();
  // P50b-1: o parâmetro do dia não útil é um para pagar e outro para receber
  const marcarDiaUtil = () => { $('ajusteDiaUtil').closest('label').dataset.parametro = $('tipo').value === 'R' ? 'FIN_VENC_NAO_UTIL_RECEBER' : 'FIN_VENC_NAO_UTIL_PAGAR'; };
  $('tipo').addEventListener('change', marcarDiaUtil);
  marcarDiaUtil();

  $('botao-gravar').hidden = !podeEditar;
  if (!podeEditar) { for (const el of $('ficha').querySelectorAll('input, select, textarea')) el.disabled = true; seletores.forEach((s) => s.habilitar(false)); }
  else if (atual && atual.QTD_GERADAS > 0) for (const c of ['tipo', 'frequencia', 'competenciaInicio']) $(c).disabled = true;
  $('ficha').addEventListener('input', marcar);
  $('ficha').addEventListener('change', marcar);
  $('valor').addEventListener('blur', () => { const v = Util.lerMoeda($('valor').value); if (!Number.isNaN(v) && $('valor').value.trim()) $('valor').value = Util.moeda(v).replace('R$', '').trim(); });
  await atualizarPrevia();
  if (podeEditar && !id) $('descricao').focus();

  // ---------- Gravar ----------
  function corpo(extra = {}) {
    return {
      idOcorrencia: id, descricao: $('descricao').value.trim(), tipo: $('tipo').value,
      idCentroCusto: seletorCentro.valor() || null, idPessoa: seletorPessoa.valor() || null, idPlanoConta: seletorPlano.valor() || null,
      idHistoricoPadrao: seletorHistorico.valor() || null, idContaPrevista: seletorConta.valor() || null,
      documento: $('documento').value, historico: $('historico').value, observacao: $('observacao').value, integracao: $('integracao').value,
      valor: Util.lerMoeda($('valor').value), valorEstimado: $('valorEstimado').checked, frequencia: $('frequencia').value,
      diaVencimento: $('diaVencimento').value ? Number($('diaVencimento').value) : null, mesesVencimento: Number($('mesesVencimento').value),
      ajusteDiaUtil: $('ajusteDiaUtil').value, competenciaInicio: $('competenciaInicio').value || null, competenciaFim: $('competenciaFim').value || null,
      qtdVezes: $('qtdVezes').value ? Number($('qtdVezes').value) : null, atualizaValor: $('atualizaValor').checked, geracaoAutomatica: $('geracaoAutomatica').checked,
      situacao: atual ? atual.SITUACAO : 'ATIVA', pausadaAte: atual && atual.PAUSADA_ATE ? mesIso(atual.PAUSADA_ATE) : null,
      motivoSituacao: atual ? atual.MOTIVO_SITUACAO : '', ...extra
    };
  }

  async function enviar(c, texto) {
    const r = await Api.post('/api/fin/ocorrencias', c);
    if (!(await Mensagens.tratar(r))) return false;
    sujo = false;
    await Mensagens.concluido(r.mensagem || texto);
    location.replace(fichaUrl((r.dados && r.dados.id) || id));
    return true;
  }

  $('ficha').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    if (!podeEditar) return;
    const v = Util.lerMoeda($('valor').value);
    const falta = !$('descricao').value.trim() ? [$('descricao'), 'Informe a descrição (ex.: Energia do escritório).']
      : !seletorPessoa.valor() ? [null, 'Escolha o parceiro.', seletorPessoa]
      : !seletorCentro.valor() ? [null, 'Escolha o centro de custo.', seletorCentro]
      : !seletorPlano.valor() ? [null, 'Escolha a conta do plano.', seletorPlano]
      : (Number.isNaN(v) || v <= 0) ? [$('valor'), 'Informe o valor (maior que zero).']
      : !$('diaVencimento').value ? [$('diaVencimento'), 'Informe o dia do vencimento (1 a 31).']
      : !$('competenciaInicio').value ? [$('competenciaInicio'), 'Informe o primeiro mês.'] : null;
    if (falta) { await Mensagens.alerta(falta[1], 'ATENCAO', { foco: falta[0] }); if (falta[2]) falta[2].focar(); return; }
    if (!(await Mensagens.confirmar('Gravar?', (id ? 'Confirma a gravação das alterações da ocorrência "' : 'Confirma a inclusão da ocorrência "') + $('descricao').value.trim() + '"?', 'Gravar'))) return;
    $('botao-gravar').disabled = true;
    await enviar(corpo(), 'Ocorrência gravada.');
    $('botao-gravar').disabled = false;
  });
  document.addEventListener('keydown', (e) => { if (e.ctrlKey && (e.key === 's' || e.key === 'S') && !document.querySelector('dialog[open]') && !$('botao-gravar').hidden) { e.preventDefault(); $('ficha').requestSubmit(); } });

  // ---------- Pausar / encerrar / reativar ----------
  async function semAlteracoes() {
    return !sujo || Mensagens.confirmar('Há alterações não gravadas', 'Esta ação grava junto as alterações que estão na ficha. Continuar?', 'Continuar');
  }
  $('botao-pausar').addEventListener('click', async () => {
    if (!(await semAlteracoes())) return;
    const motivo = await Mensagens.pedirTexto('Pausar a ocorrência?', 'Enquanto estiver pausada, ela não gera lançamentos. Os já gerados continuam.',
      { rotulo: 'Motivo *', botao: 'Continuar', obrigatorio: true, minimo: 5, tipo: 'textarea', dica: 'Por que está pausando (pelo menos 5 letras). Fica no histórico.' });
    if (motivo === null) return;
    const ate = await Mensagens.pedirTexto('Até quando?', 'Mês em que ela volta a gerar sozinha. Deixe em branco para pausar até reativar.',
      { rotulo: 'Volta a gerar em', botao: 'Pausar', tipo: 'month', dica: 'Mês (competência) em que volta a gerar. Opcional.' });
    if (ate === null) return;
    await enviar(corpo({ situacao: 'PAUSADA', pausadaAte: ate || null, motivoSituacao: motivo }), 'Ocorrência pausada.');
  });
  $('botao-encerrar').addEventListener('click', async () => {
    if (!(await semAlteracoes())) return;
    const motivo = await Mensagens.pedirTexto('Encerrar a ocorrência?', 'Ela não gera mais lançamentos. Os já gerados continuam valendo. Dá para reativar depois.',
      { rotulo: 'Motivo *', botao: 'Encerrar', obrigatorio: true, minimo: 5, tipo: 'textarea', dica: 'Por que está encerrando (pelo menos 5 letras). Fica no histórico.' });
    if (motivo === null) return;
    await enviar(corpo({ situacao: 'ENCERRADA', pausadaAte: null, motivoSituacao: motivo }), 'Ocorrência encerrada.');
  });
  $('botao-reativar').addEventListener('click', async () => {
    if (!(await semAlteracoes())) return;
    if (!(await Mensagens.confirmar('Reativar?', 'A ocorrência volta a gerar normalmente.', 'Reativar'))) return;
    await enviar(corpo({ situacao: 'ATIVA', pausadaAte: null, motivoSituacao: '' }), 'Ocorrência reativada.');
  });

  // ---------- Sair ----------
  async function sair() {
    if (sujo && podeEditar && !(await Mensagens.confirmar('Descartar alterações?', 'Há alterações que ainda não foram gravadas. Elas serão perdidas.', 'Descartar'))) return;
    location.href = lista;
  }
  $('botao-cancelar').addEventListener('click', sair);
  $('link-voltar').addEventListener('click', (e) => { e.preventDefault(); sair(); });
  if (id && location.hash === '#historico') abrirAba($('aba-historico'));
});
