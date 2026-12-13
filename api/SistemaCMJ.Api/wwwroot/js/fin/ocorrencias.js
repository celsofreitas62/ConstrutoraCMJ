/* =============================================================================
   SistemaCMJ - js/fin/ocorrencias.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 05/12/2026 (P02d)
   Descrição : Lista Financeiro › Ocorrências mensais (FIN_OCORRENCIA): filtros
               (busca, tipo, empresa, situação; lembrados na sessão), resumo do
               que as ocorrências ativas somam por mês, próximo vencimento,
               Exportar, janela "Gerar lançamentos" (prévia com o resultado de
               cada lançamento e só depois a gravação, tudo ou nada) e janela
               "Lotes do mês" (totais, ver lançamentos do lote, desfazer lote
               com motivo). Regras e permissão em FIN_Ocorrencia_*.
               P39d (13/12/2026): menu Saídas (imprimir, PDF, Excel, e-mail) no lugar do Exportar CSV.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const CHAVE_FILTROS = 'cmj_filtros_ocorrencias';
  const FREQ = { MENSAL: 'Todo mês', BIMESTRAL: 'A cada 2 meses', TRIMESTRAL: 'A cada 3 meses', SEMESTRAL: 'A cada 6 meses', ANUAL: 'Todo ano' };
  const PASSO = { MENSAL: 1, BIMESTRAL: 2, TRIMESTRAL: 3, SEMESTRAL: 6, ANUAL: 12 };
  const SIT = { ATIVA: 'Ativa', PAUSADA: 'Pausada', ENCERRADA: 'Encerrada' };
  const mesBr = (d) => (d ? String(d).substring(5, 7) + '/' + String(d).substring(0, 4) : '');
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  let todos = [];
  let visiveis = [];

  $('botao-incluir').hidden = !acoes.has('INCLUIR');
  $('botao-exportar').hidden = !acoes.has('EXPORTAR');
  $('botao-gerar').hidden = !acoes.has('GERAR');

  let salvos = {};
  try { salvos = JSON.parse(sessionStorage.getItem(CHAVE_FILTROS) || '{}'); } catch { salvos = {}; }
  $('busca').value = salvos.busca || '';
  $('tipo').value = salvos.tipo || '';
  $('situacao').value = salvos.situacao || 'EM_USO';

  const abrir = (id) => { location.href = '/fin/ocorrencia.html?id=' + encodeURIComponent(id); };
  const naSituacao = (o) => ({ EM_USO: o.SITUACAO !== 'ENCERRADA', TODAS: true })[$('situacao').value] ?? (o.SITUACAO === $('situacao').value);

  function filtrar() {
    try { sessionStorage.setItem(CHAVE_FILTROS, JSON.stringify({ busca: $('busca').value, tipo: $('tipo').value, empresa: $('empresa').value, situacao: $('situacao').value })); } catch { /* sem armazenamento */ }
    const termo = semAcento($('busca').value.trim());
    visiveis = todos.filter((o) => naSituacao(o)
      && (!$('tipo').value || o.TIPO === $('tipo').value)
      && (!$('empresa').value || String(o.ID_EMPRESA) === $('empresa').value)
      && (!termo || semAcento(o.DESCRICAO).includes(termo) || semAcento(o.PARCEIRO).includes(termo)));
    desenhar();
  }

  function desenhar() {
    const corpo = $('linhas');
    corpo.replaceChildren();
    if (visiveis.length === 0) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Nenhuma ocorrência encontrada com esses filtros.');
      td.colSpan = 9;
      tr.append(td);
      corpo.append(tr);
    }
    let pagar = 0;
    let receber = 0;
    for (const o of visiveis) {
      if (o.SITUACAO === 'ATIVA') {
        const mes = Number(o.VALOR) / (PASSO[o.FREQUENCIA] || 1);
        if (o.TIPO === 'P') pagar += mes; else receber += mes;
      }
      const tr = Util.el('tr', 'clicavel');
      tr.tabIndex = 0;
      tr.addEventListener('click', () => abrir(o.ID_OCORRENCIA));
      tr.addEventListener('keydown', (ev) => { if (ev.key === 'Enter') abrir(o.ID_OCORRENCIA); });
      const desc = Util.el('td', 'forte');
      const link = Util.el('a', null, o.DESCRICAO);
      link.href = '/fin/ocorrencia.html?id=' + encodeURIComponent(o.ID_OCORRENCIA);
      desc.append(link);
      const valor = Util.el('td', 'numero', Util.moeda(o.VALOR));
      if (o.VALOR_ESTIMADO) valor.append(' ', Util.el('span', 'etiqueta', 'estimado'));
      const sit = Util.el('td');
      sit.append(Util.el('span', 'situacao ' + (o.SITUACAO === 'ATIVA' ? 'situacao-ativo' : o.SITUACAO === 'PAUSADA' ? 'situacao-pendente' : 'situacao-inativo'),
        SIT[o.SITUACAO] + (o.SITUACAO === 'PAUSADA' && o.PAUSADA_ATE ? ' até ' + mesBr(o.PAUSADA_ATE) : '')));
      tr.append(Util.el('td', null, o.TIPO === 'P' ? 'A pagar' : 'A receber'), desc, Util.el('td', null, o.PARCEIRO),
        Util.el('td', null, o.CENTRO_CUSTO), valor, Util.el('td', null, FREQ[o.FREQUENCIA] || o.FREQUENCIA),
        Util.el('td', 'numero', String(o.DIA_VENCIMENTO)),
        Util.el('td', null, o.PROXIMO_VENCIMENTO ? Util.data(o.PROXIMO_VENCIMENTO) + ' (' + mesBr(o.PROXIMA_COMPETENCIA) + ')' : ''), sit);
      corpo.append(tr);
    }
    $('contagem').textContent = visiveis.length === 1 ? '1 ocorrência' : visiveis.length + ' ocorrências';
    $('resumo').replaceChildren(
      Util.el('span', null, 'Ativas da lista, por mês:'),
      Util.el('strong', null, 'A pagar ' + Util.moeda(pagar)),
      Util.el('strong', null, 'A receber ' + Util.moeda(receber)),
      Util.el('span', receber - pagar < 0 ? 'valor-negativo' : null, 'Saldo ' + Util.moeda(receber - pagar)));
  }

  async function carregar() {
    $('contagem').textContent = 'Buscando…';
    const r = await Api.get('/api/fin/ocorrencias', { situacao: 'TODAS' });
    if (!(await Mensagens.tratar(r, { foco: $('busca') }))) { $('contagem').textContent = ''; return; }
    todos = r.dados || [];
    const empresas = new Map();
    for (const o of todos) empresas.set(String(o.ID_EMPRESA), o.EMPRESA);
    const atual = $('empresa').value || salvos.empresa || '';
    $('empresa').replaceChildren(new Option('Todas', ''));
    for (const [id, nome] of [...empresas].sort((a, b) => a[1].localeCompare(b[1], 'pt-BR'))) $('empresa').append(new Option(nome, id));
    $('empresa').value = empresas.has(atual) ? atual : '';
    filtrar();
  }

  // ------------------------------------------------------------------ janela
  function janela(titulo) {
    const j = document.createElement('dialog');
    j.className = 'janela janela-ocorrencias';
    j.setAttribute('aria-label', titulo);
    const topo = Util.el('div', 'janela-topo');
    topo.append(Util.el('h2', null, titulo));
    const corpo = Util.el('div');
    const barra = Util.el('div', 'janela-botoes');
    j.append(topo, corpo, barra);
    document.body.append(j);
    const fechar = () => { j.close(); j.remove(); };
    j.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    return { j, corpo, barra, fechar };
  }
  function tabela(cab, numeros = []) {
    const rol = Util.el('div', 'rolagem');
    const t = Util.el('table', 'tabela tabela-lancamentos');
    const tr = Util.el('tr');
    cab.forEach((c, i) => { const th = Util.el('th', numeros.includes(i) ? 'numero' : null, c); th.scope = 'col'; tr.append(th); });
    const thead = Util.el('thead');
    thead.append(tr);
    const tbody = Util.el('tbody');
    t.append(thead, tbody);
    rol.append(t);
    return { rol, tbody };
  }
  const proximoMes = () => { const d = new Date(); d.setDate(1); d.setMonth(d.getMonth() + 1); return d.toISOString().substring(0, 7); };

  // ------------------------------------------------------------------ gerar
  $('botao-gerar').addEventListener('click', () => {
    const { j, corpo, barra, fechar } = janela('Gerar lançamentos das ocorrências');
    const linha = Util.el('div', 'linha-meses');
    const mk = (rotulo, dica) => { const lab = Util.el('label', 'campo', rotulo); const c = document.createElement('input'); c.type = 'month'; c.value = proximoMes(); lab.dataset.dica = dica; lab.append(c); linha.append(lab); return c; };
    const de = mk('Do mês *', 'Primeiro mês (competência) a gerar. Obrigatório. Meses já gerados (também os gerados pelo Access) ficam de fora sozinhos.');
    const ate = mk('Até o mês *', 'Último mês a gerar (no máximo 25 meses de uma vez). Obrigatório.');
    const ver = Util.el('button', 'botao', 'Ver prévia');
    ver.type = 'button';
    ver.dataset.dica = 'Confere cada lançamento pelas regras da ficha (sem gravar nada) e mostra o resultado.';
    linha.append(ver);
    const msg = Util.el('div', 'aviso-faixa');
    msg.hidden = true;
    const { rol, tbody } = tabela(['Ocorrência', 'Tipo', 'Mês', 'Vencimento', 'Valor', 'Resultado'], [4]);
    rol.hidden = true;
    corpo.append(linha, msg, rol);
    const cancelar = Util.el('button', 'botao', 'Fechar');
    cancelar.type = 'button';
    const gerar = Util.el('button', 'botao botao-principal', 'Gerar');
    gerar.type = 'button';
    gerar.disabled = true;
    gerar.dataset.dica = 'Grava os lançamentos da prévia, num lote por mês. Tudo ou nada: se algum for recusado, nada é gravado. Pede confirmação.';
    barra.append(cancelar, gerar);
    cancelar.addEventListener('click', fechar);
    let qtdPronta = 0;

    function mostrar(linhas) {
      tbody.replaceChildren();
      const itens = linhas.filter((x) => x.ID_OCORRENCIA !== null);
      const geral = linhas[0] || {};
      msg.textContent = geral.MENSAGEM_GERAL || '';
      msg.className = 'aviso-faixa' + (geral.SUCESSO_GERAL ? ' faixa-ok' : '');
      msg.hidden = !msg.textContent;
      rol.hidden = itens.length === 0;
      for (const x of itens) {
        const tr = Util.el('tr');
        const res = Util.el('td');
        const rotulo = { OK: 'Pronto', AVISO: 'Pronto (aviso confirmado)', RECUSADO: 'Recusado', GERADO: 'Gerado' }[x.SITUACAO] || x.SITUACAO;
        res.append(Util.el('span', 'situacao ' + (x.SITUACAO === 'RECUSADO' ? 'situacao-revisar' : x.SITUACAO === 'AVISO' ? 'situacao-pendente' : 'situacao-ativo'), rotulo));
        if (x.MENSAGEM) res.append(Util.el('div', 'subtitulo', x.MENSAGEM));
        const nome = Util.el('td');
        if (x.ID_LANCAMENTO) { const a = Util.el('a', null, x.DESCRICAO); a.href = '/fin/lancamento.html?tipo=' + x.TIPO + '&id=' + x.ID_LANCAMENTO; nome.append(a); } else nome.textContent = x.DESCRICAO;
        tr.append(nome, Util.el('td', null, x.TIPO === 'P' ? 'A pagar' : 'A receber'), Util.el('td', null, mesBr(x.COMPETENCIA)),
          Util.el('td', null, Util.data(x.DT_VENCIMENTO)), Util.el('td', 'numero', Util.moeda(x.VALOR)), res);
        tbody.append(tr);
      }
      qtdPronta = geral.SUCESSO_GERAL && !itens.some((x) => x.SITUACAO === 'RECUSADO' || x.SITUACAO === 'GERADO') ? itens.length : 0;
      gerar.disabled = qtdPronta === 0;
      gerar.textContent = qtdPronta ? 'Gerar ' + qtdPronta + ' lançamento(s)' : 'Gerar';
    }

    async function chamar(somenteConferir) {
      if (!de.value || !ate.value) { await Mensagens.alerta('Escolha o mês inicial e o final.', 'ATENCAO', { foco: de }); return null; }
      const r = await Api.post('/api/fin/ocorrencias/gerar', { de: de.value, ate: ate.value, somenteConferir });
      if (!(await Mensagens.tratar(r))) return null;
      return r.dados || [];
    }
    ver.addEventListener('click', async () => { ver.disabled = true; gerar.disabled = true; const l = await chamar(true); ver.disabled = false; if (l) mostrar(l); });
    for (const c of [de, ate]) c.addEventListener('change', () => { gerar.disabled = true; qtdPronta = 0; });
    gerar.addEventListener('click', async () => {
      if (!qtdPronta) return;
      if (!(await Mensagens.confirmar('Gerar?', 'Confirma gerar ' + qtdPronta + ' lançamento(s) de ' + mesBr(de.value + '-01') + ' a ' + mesBr(ate.value + '-01') + '? Eles entram em Contas a pagar e a receber, num lote por mês (dá para desfazer em "Lotes do mês").', 'Gerar'))) return;
      gerar.disabled = true; ver.disabled = true;
      const l = await chamar(false);
      ver.disabled = false;
      if (!l) return;
      mostrar(l);
      const geral = l[0] || {};
      if (geral.SUCESSO_GERAL) { await Mensagens.concluido(geral.MENSAGEM_GERAL || 'Lançamentos gerados.'); await carregar(); }
      else await Mensagens.alerta(geral.MENSAGEM_GERAL || 'Nada foi gerado.', 'ATENCAO');
      gerar.disabled = true;
    });
    j.addEventListener('keydown', (e) => { if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); if (!gerar.disabled) gerar.click(); } });
    j.showModal();
    de.focus();
  });

  // ------------------------------------------------------------------ lotes
  $('botao-lotes').addEventListener('click', async () => {
    const { j, corpo, barra, fechar } = janela('Lotes do mês (últimos 12 meses)');
    const { rol, tbody } = tabela(['Lote', 'Mês', 'Gerado em / por', 'Valendo', 'Desfeitos', 'Com baixa', 'A pagar', 'A receber', 'Situação', ''], [3, 4, 5, 6, 7]);
    corpo.append(rol);
    const fecharB = Util.el('button', 'botao botao-principal', 'Fechar');
    fecharB.type = 'button';
    fecharB.addEventListener('click', fechar);
    barra.append(fecharB);
    async function carregarLotes() {
      const r = await Api.get('/api/fin/ocorrencias/lotes', { meses: 12 });
      if (!(await Mensagens.tratar(r))) return;
      tbody.replaceChildren();
      const lotes = r.dados || [];
      if (!lotes.length) { const tr = Util.el('tr'); const td = Util.el('td', 'vazio', 'Nenhum lote gerado nos últimos 12 meses.'); td.colSpan = 10; tr.append(td); tbody.append(tr); }
      for (const l of lotes) {
        const tr = Util.el('tr');
        const acoesTd = Util.el('td');
        for (const t of ['P', 'R']) {
          if ((t === 'P' ? Number(l.VALOR_PAGAR) : Number(l.VALOR_RECEBER)) <= 0 && l.SITUACAO !== 'CANCELADO') continue;
          const a = Util.el('a', 'botao', t === 'P' ? 'Ver a pagar' : 'Ver a receber');
          a.href = '/fin/lancamentos.html?tipo=' + t + '&lote=' + l.ID_LOTE + '&situacao=';
          a.dataset.dica = 'Abre a lista de Contas a ' + (t === 'P' ? 'pagar' : 'receber') + ' só com os lançamentos deste lote.';
          acoesTd.append(a, ' ');
        }
        if (acoes.has('GERAR') && l.SITUACAO !== 'CANCELADO' && Number(l.QTD_ATIVOS) > Number(l.QTD_COM_BAIXA)) {
          const b = Util.el('button', 'botao botao-perigo', 'Desfazer');
          b.type = 'button';
          b.dataset.dica = 'Cancela os lançamentos do lote que ainda não foram pagos ou recebidos; os meses voltam a poder ser gerados. Pede o motivo.';
          b.addEventListener('click', () => desfazer(l));
          acoesTd.append(b);
        }
        tr.append(Util.el('td', 'numero', String(l.ID_LOTE)), Util.el('td', null, mesBr(l.COMPETENCIA)),
          Util.el('td', null, Util.dataHora(l.DT_CRIACAO) + ' – ' + (l.USUARIO_CRIACAO || '')),
          Util.el('td', 'numero', String(l.QTD_ATIVOS)), Util.el('td', 'numero', String(l.QTD_DESFEITOS)), Util.el('td', 'numero', String(l.QTD_COM_BAIXA)),
          Util.el('td', 'numero', Util.moeda(l.VALOR_PAGAR)), Util.el('td', 'numero', Util.moeda(l.VALOR_RECEBER)),
          Util.el('td', null, l.SITUACAO === 'CANCELADO' ? 'Desfeito' : 'Valendo'), acoesTd);
        tbody.append(tr);
      }
    }
    async function desfazer(l) {
      const p = await Api.post('/api/fin/ocorrencias/lotes/' + l.ID_LOTE + '/desfazer', { somenteConferir: true });
      if (!(await Mensagens.tratar(p))) return;
      const motivo = await Mensagens.pedirTexto('Desfazer o lote ' + l.ID_LOTE + '?', p.mensagem + ' Os meses desfeitos voltam a poder ser gerados.',
        { rotulo: 'Motivo *', botao: 'Desfazer', obrigatorio: true, minimo: 5, tipo: 'textarea', dica: 'Por que está desfazendo (pelo menos 5 letras). Fica no cancelamento de cada lançamento.' });
      if (motivo === null) return;
      const r = await Api.post('/api/fin/ocorrencias/lotes/' + l.ID_LOTE + '/desfazer', { motivo, somenteConferir: false });
      if (!(await Mensagens.tratar(r))) return;
      await Mensagens.concluido(r.mensagem || 'Lote desfeito.');
      await Promise.all([carregarLotes(), carregar()]);
    }
    j.showModal();
    await carregarLotes();
  });

  // ------------------------------------------------------------------ eventos
  Saidas.ligarExportar($('botao-exportar'), acoes, () => Util.exportarCsv('Ocorrencias_mensais',
    ['Tipo', 'Descrição', 'Parceiro', 'Empresa', 'Centro de custo', 'Conta do plano', 'Valor', 'Valor estimado', 'Repete', 'Dia', 'Próximo vencimento', 'Situação', 'Geração automática', 'Atualiza valor'],
    visiveis.map((o) => [o.TIPO === 'P' ? 'A pagar' : 'A receber', o.DESCRICAO, o.PARCEIRO, o.EMPRESA, o.CENTRO_CUSTO, o.PLANO_CONTA, Util.moeda(o.VALOR),
      o.VALOR_ESTIMADO ? 'Sim' : 'Não', FREQ[o.FREQUENCIA] || o.FREQUENCIA, o.DIA_VENCIMENTO, Util.data(o.PROXIMO_VENCIMENTO), SIT[o.SITUACAO],
      o.GERACAO_AUTOMATICA ? 'Sim' : 'Não', o.ATUALIZA_VALOR ? 'Sim' : 'Não'])));
  $('busca').addEventListener('input', Util.atrasar(filtrar));
  for (const id of ['tipo', 'empresa', 'situacao']) $(id).addEventListener('change', filtrar);
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); filtrar(); });

  await carregar();
});
