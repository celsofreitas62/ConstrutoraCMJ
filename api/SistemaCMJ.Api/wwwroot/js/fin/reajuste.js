/* =============================================================================
   SistemaCMJ - js/fin/reajuste.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 06/12/2026 (P33a3)
   Descrição : Financeiro › Reajuste das parcelas de venda (FIN_REAJUSTE),
               pedido da Renata de 06/12/2026: escolhe o índice e o mês, vê a
               prévia (cada parcela com o valor atual, o fator e o valor novo;
               as que ficam de fora com o motivo), grava tudo de uma vez (com
               confirmação), baixa a planilha Excel das parcelas do mês e vê os
               reajustes feitos (com Desfazer). Regras e permissão em
               FIN_Reajuste_*.
               R27c (23/12/2026): quadro "Vendas sem os dados de reajuste" no
               alto (só aparece quando há alguma) e o lembrete na confirmação
               do reajuste.
               B5b (23/12/2026): a confirmação lembra as parcelas com boleto feito no site
               do Sicredi, que fica com o valor antigo (MENSAGEM da linha que reajusta).
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const mesBr = (d) => (d ? String(d).substring(5, 7) + '/' + String(d).substring(0, 4) : '');
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  const fator = (v) => (v === null || v === undefined ? '' : new Intl.NumberFormat('pt-BR', { minimumFractionDigits: 8, maximumFractionDigits: 8 }).format(Number(v)));
  const RES = { OK: 'Reajusta', IGUAL: 'Não muda', FORA: 'Fica de fora' };
  const somaMes = (iso, n) => { const d = new Date(Number(iso.substring(0, 4)), Number(iso.substring(5, 7)) - 1 + n, 1); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0'); };
  let indices = [];
  let previa = [];
  let visiveis = [];
  let prontas = 0;
  let semDados = 0;       // R27c: parcelas de venda em aberto sem os dados de reajuste

  $('botao-reajustar').hidden = !acoes.has('GERAR');
  $('botao-planilha').hidden = !acoes.has('EXPORTAR');
  $('mes-planilha').value = somaMes(new Date().toISOString().substring(0, 7), 1);

  async function carregarIndices() {
    const r = await Api.get('/api/cad/indices');
    if (!(await Mensagens.tratar(r))) return;
    indices = r.dados || [];
    $('indice').replaceChildren();
    for (const i of indices) $('indice').append(new Option(i.CODIGO, String(i.ID_INDICE)));
    const inc = indices.find((i) => i.CODIGO === 'INCC-M') || indices[0];
    if (inc) { $('indice').value = String(inc.ID_INDICE); if (inc.ULTIMO_MES) $('mes-indice').value = String(inc.ULTIMO_MES).substring(0, 7); }
  }

  // ------------------------------------------- vendas sem os dados (R27c)
  async function carregarSemDados() {
    const r = await Api.get('/api/fin/reajuste/sem-dados');
    if (!(await Mensagens.tratar(r))) return;
    const vendas = r.dados || [];
    semDados = vendas.reduce((s, x) => s + Number(x.QTD_PARCELAS || 0), 0);
    $('quadro-sem-dados').hidden = !vendas.length;
    $('sem-dados-texto').textContent = (semDados === 1 ? '1 parcela em aberto fica' : semDados + ' parcelas em aberto ficam') + ' fora do reajuste até receber os dados (índice, data-base e valor do contrato). Abra a ficha e use o botão Dados de reajuste.';
    const corpo = $('linhas-sem-dados');
    corpo.replaceChildren();
    for (const x of vendas) {
      const endereco = '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(x.ID_LANCAMENTO) + '&voltar=' + encodeURIComponent('/fin/reajuste.html') + '#parcelas';
      const tr = Util.el('tr');
      const emp = Util.el('td');
      emp.append(Util.el('div', 'forte', x.OBRA || ''), Util.el('div', 'subtitulo', x.EMPRESA || ''));
      const de = Util.data(x.PRIMEIRO_VENCIMENTO);
      const ate = Util.data(x.ULTIMO_VENCIMENTO);
      const abrir = Util.el('a', 'botao botao-pequeno', acoes.has('GERAR') ? 'Informar' : 'Abrir');
      abrir.href = endereco;
      abrir.setAttribute('aria-label', abrir.textContent + ' a conta a receber nº ' + x.ID_LANCAMENTO);
      abrir.dataset.dica = 'Abre a ficha desta venda na aba Parcelas, onde fica o botão Dados de reajuste.';
      const tdAbrir = Util.el('td');
      tdAbrir.append(abrir);
      tr.append(emp, Util.el('td', null, x.CLIENTE || ''), Util.el('td', null, x.HISTORICO || ''), Util.el('td', 'numero', String(x.QTD_PARCELAS)),
        Util.el('td', null, de === ate ? de : de + ' a ' + ate), Util.el('td', 'numero', Util.moeda(x.TOTAL)), tdAbrir);
      corpo.append(tr);
    }
  }

  function limparPrevia() {
    previa = []; visiveis = []; prontas = 0;
    $('botao-reajustar').disabled = true;
    $('botao-reajustar').textContent = 'Reajustar';
    $('previa-resumo').hidden = true;
    $('previa-mensagem').hidden = true;
    $('filtros').hidden = true;
    $('quadro-lista').hidden = true;
  }

  function filtrar() {
    const termo = semAcento($('busca').value.trim());
    visiveis = previa.filter((x) => (!$('empresa').value || String(x.ID_EMPRESA) === $('empresa').value)
      && (!$('situacao').value || x.SITUACAO === $('situacao').value)
      && (!termo || semAcento(x.CLIENTE).includes(termo) || semAcento(x.OBRA).includes(termo) || semAcento(x.UNIDADE).includes(termo)));
    desenhar();
  }

  function desenhar() {
    const corpo = $('linhas');
    corpo.replaceChildren();
    if (!visiveis.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Nenhuma parcela com esses filtros.');
      td.colSpan = 10;
      tr.append(td);
      corpo.append(tr);
    }
    for (const x of visiveis) {
      const tr = Util.el('tr');
      const emp = Util.el('td');
      emp.append(Util.el('div', 'forte', x.OBRA || ''), Util.el('div', 'subtitulo', x.EMPRESA || ''));
      const cli = Util.el('td');
      const a = Util.el('a', null, x.CLIENTE || '');
      a.href = '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(x.ID_LANCAMENTO);
      a.dataset.dica = 'Abre o lançamento a receber desta parcela.';
      cli.append(a);
      const res = Util.el('td');
      res.append(Util.el('span', 'situacao ' + (x.SITUACAO === 'OK' ? 'situacao-ativo' : x.SITUACAO === 'FORA' ? 'situacao-revisar' : 'situacao-inativo'), RES[x.SITUACAO] || x.SITUACAO));
      if (x.MENSAGEM && x.SITUACAO !== 'IGUAL') res.append(Util.el('div', 'subtitulo', x.MENSAGEM));
      const dif = Number(x.DIFERENCA || 0);
      const novo = Util.el('td', 'numero forte', x.SITUACAO === 'FORA' ? '' : Util.moeda(x.VALOR_DEPOIS));
      if (x.SITUACAO === 'OK') novo.append(Util.el('div', 'subtitulo', (dif >= 0 ? '+' : '') + Util.moeda(dif)));
      tr.append(emp, Util.el('td', null, x.UNIDADE || ''), cli,
        Util.el('td', null, (x.TIPO_PARCELA || '') + ' ' + (x.NUMERO ?? '') + '/' + (x.QTD ?? '')),
        Util.el('td', null, Util.data(x.DT_VENCIMENTO)), Util.el('td', 'numero', Util.moeda(x.VALOR_BASE)),
        Util.el('td', 'numero', fator(x.FATOR)), Util.el('td', 'numero', Util.moeda(x.VALOR_ANTES)), novo, res);
      corpo.append(tr);
    }
    $('contagem').textContent = visiveis.length === 1 ? '1 parcela' : visiveis.length + ' parcelas';
  }

  function mostrar(linhas) {
    previa = linhas.filter((x) => x.ID_PARCELA !== null && x.ID_PARCELA !== undefined);
    const geral = linhas[0] || {};
    $('previa-mensagem').textContent = geral.MENSAGEM_GERAL || '';
    $('previa-mensagem').className = 'aviso-faixa' + (geral.SUCESSO_GERAL ? ' faixa-ok' : '');
    $('previa-mensagem').hidden = !$('previa-mensagem').textContent;
    const ok = previa.filter((x) => x.SITUACAO === 'OK');
    const antes = ok.reduce((s, x) => s + Number(x.VALOR_ANTES || 0), 0);
    const depois = ok.reduce((s, x) => s + Number(x.VALOR_DEPOIS || 0), 0);
    $('previa-resumo').replaceChildren(
      Util.el('span', null, 'Número-índice: ' + (geral.NUMERO_INDICE ? new Intl.NumberFormat('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: 6 }).format(Number(geral.NUMERO_INDICE)) : '–')),
      Util.el('span', null, 'Vencimentos a partir de ' + (geral.VENCIMENTO_DE ? Util.data(geral.VENCIMENTO_DE) : '–')),
      Util.el('strong', null, 'Reajustam: ' + ok.length),
      Util.el('span', null, 'Total atual ' + Util.moeda(antes)),
      Util.el('strong', null, 'Total novo ' + Util.moeda(depois)),
      Util.el('span', null, 'Diferença ' + Util.moeda(depois - antes)),
      Util.el('span', null, 'Não mudam: ' + previa.filter((x) => x.SITUACAO === 'IGUAL').length),
      Util.el('span', previa.some((x) => x.SITUACAO === 'FORA') ? 'valor-negativo' : null, 'Ficam de fora: ' + previa.filter((x) => x.SITUACAO === 'FORA').length));
    $('previa-resumo').hidden = previa.length === 0;
    const empresas = new Map();
    for (const x of previa) empresas.set(String(x.ID_EMPRESA), x.EMPRESA);
    $('empresa').replaceChildren(new Option('Todas', ''));
    for (const [id, nome] of [...empresas].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'))) $('empresa').append(new Option(nome, id));
    $('filtros').hidden = previa.length === 0;
    $('quadro-lista').hidden = previa.length === 0;
    prontas = geral.SUCESSO_GERAL && !geral.ID_REAJUSTE ? ok.length : 0;
    $('botao-reajustar').disabled = prontas === 0;
    $('botao-reajustar').textContent = prontas ? 'Reajustar ' + prontas + ' parcela(s)' : 'Reajustar';
    filtrar();
  }

  async function chamar(somenteConferir) {
    if (!$('mes-indice').value) { await Mensagens.alerta('Escolha o mês do índice.', 'ATENCAO', { foco: $('mes-indice') }); return null; }
    const r = await Api.post('/api/fin/reajuste/aplicar', { mesIndice: $('mes-indice').value, idIndice: Number($('indice').value) || null, somenteConferir });
    if (!(await Mensagens.tratar(r, { foco: $('mes-indice') }))) return null;
    return r.dados || [];
  }

  $('form-reajuste').addEventListener('submit', async (e) => {
    e.preventDefault();
    $('botao-previa').disabled = true;
    limparPrevia();
    const l = await chamar(true);
    $('botao-previa').disabled = false;
    if (l) mostrar(l);
  });
  for (const id of ['mes-indice', 'indice']) $(id).addEventListener('change', limparPrevia);

  $('botao-reajustar').addEventListener('click', async () => {
    if (!prontas) return;
    const geral = previa[0] || {};
    const indice = ($('indice').selectedOptions[0] || {}).text || 'índice';
    const doSite = previa.filter((x) => x.SITUACAO === 'OK' && x.MENSAGEM).length;
    if (!(await Mensagens.confirmar('Reajustar?', 'Confirma reajustar ' + prontas + ' parcela(s) de venda com o ' + indice + ' de ' + mesBr($('mes-indice').value + '-01')
      + ' (vencimentos a partir de ' + Util.data(geral.VENCIMENTO_DE) + ')? O valor das parcelas e dos lançamentos a receber muda agora; dá para desfazer em "Reajustes feitos" enquanto nenhuma parcela receber baixa.'
      + (semDados ? '\n\nAtenção: ' + (semDados === 1 ? '1 parcela de venda sem os dados de reajuste fica' : semDados + ' parcelas de venda sem os dados de reajuste ficam') + ' de fora (quadro no alto da tela).' : '')
      + (doSite ? '\n\nAtenção: ' + doSite + ' parcela(s) com boleto feito no site do Sicredi. O boleto de lá fica com o valor antigo: acerte no site do banco.' : ''), 'Reajustar'))) return;
    $('botao-reajustar').disabled = true;
    $('botao-previa').disabled = true;
    const l = await chamar(false);
    $('botao-previa').disabled = false;
    if (!l) return;
    const g = l[0] || {};
    mostrar(l);
    if (!g.SUCESSO_GERAL) { await Mensagens.alerta(g.MENSAGEM_GERAL || 'Nada foi reajustado.', 'ATENCAO'); return; }
    $('botao-reajustar').disabled = true;
    $('botao-reajustar').textContent = 'Reajustado';
    if (g.VENCIMENTO_DE) $('mes-planilha').value = String(g.VENCIMENTO_DE).substring(0, 7);
    await Mensagens.concluido((g.MENSAGEM_GERAL || 'Parcelas reajustadas.') + (acoes.has('EXPORTAR') ? ' A planilha de ' + mesBr($('mes-planilha').value + '-01') + ' já pode ser baixada logo abaixo.' : ''));
    if (acoes.has('EXPORTAR')) $('botao-planilha').focus();
  });

  // ------------------------------------------------------------- planilha
  $('form-planilha').addEventListener('submit', async (e) => {
    e.preventDefault();
    if (!$('mes-planilha').value) { await Mensagens.alerta('Escolha o mês de vencimento.', 'ATENCAO', { foco: $('mes-planilha') }); return; }
    const botao = $('botao-planilha');
    botao.disabled = true;
    let resposta = null;
    try {
      const q = new URLSearchParams({ mes: $('mes-planilha').value, formato: 'xlsx', porEmpresa: $('por-empresa').checked ? 'true' : 'false' });
      resposta = await fetch('/api/fin/reajuste/planilha?' + q.toString(), { credentials: 'same-origin', headers: { 'X-CMJ': '1', 'X-Tela': document.body.dataset.tela || '' } });
    } catch { resposta = null; }
    botao.disabled = false;
    const tipo = resposta ? (resposta.headers.get('Content-Type') || '') : '';
    if (!resposta || !resposta.ok || tipo.includes('application/json')) {
      let json = null;
      try { json = resposta ? await resposta.json() : null; } catch { /* sem JSON */ }
      await Mensagens.tratar(json || { sucesso: false, tipo: 'ERRO', mensagem: 'Não foi possível baixar a planilha.' });
      return;
    }
    const url = URL.createObjectURL(await resposta.blob());
    const link = Util.el('a');
    link.href = url;
    link.download = 'Parcelas_venda_' + $('mes-planilha').value + '.xlsx';
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 60000);
    Mensagens.sucesso('Planilha baixada.');
  });

  // ------------------------------------------------------------ histórico
  $('botao-historico').addEventListener('click', async () => {
    const j = document.createElement('dialog');
    j.className = 'janela janela-ocorrencias';
    j.setAttribute('aria-label', 'Reajustes feitos');
    const topo = Util.el('div', 'janela-topo');
    topo.append(Util.el('h2', null, 'Reajustes feitos (últimos 24 meses)'));
    const rol = Util.el('div', 'rolagem');
    const t = Util.el('table', 'tabela tabela-lancamentos');
    const trh = Util.el('tr');
    ['Nº', 'Índice', 'Vencimentos a partir de', 'Parcelas', 'Total antes', 'Total depois', 'Feito por / em', 'Situação', ''].forEach((c, i) => {
      const th = Util.el('th', [3, 4, 5].includes(i) ? 'numero' : null, c); th.scope = 'col'; trh.append(th);
    });
    const thead = Util.el('thead'); thead.append(trh);
    const tbody = Util.el('tbody');
    t.append(thead, tbody);
    rol.append(t);
    const barra = Util.el('div', 'janela-botoes');
    const fechar = Util.el('button', 'botao botao-principal', 'Fechar');
    fechar.type = 'button';
    barra.append(fechar);
    j.append(topo, rol, barra);
    document.body.append(j);
    const sair = () => { j.close(); j.remove(); };
    fechar.addEventListener('click', sair);
    j.addEventListener('cancel', (e) => { e.preventDefault(); sair(); });

    async function carregarHist() {
      const r = await Api.get('/api/fin/reajuste', { meses: 24 });
      if (!(await Mensagens.tratar(r))) return;
      tbody.replaceChildren();
      const lista = r.dados || [];
      if (!lista.length) { const tr = Util.el('tr'); const td = Util.el('td', 'vazio', 'Nenhum reajuste feito nos últimos 24 meses.'); td.colSpan = 9; tr.append(td); tbody.append(tr); }
      for (const x of lista) {
        const tr = Util.el('tr');
        const acoesTd = Util.el('td');
        if (acoes.has('DESFAZER') && x.PODE_DESFAZER) {
          const b = Util.el('button', 'botao botao-perigo', 'Desfazer');
          b.type = 'button';
          b.dataset.dica = 'Volta todas as parcelas deste reajuste ao valor de antes. Só o mais novo, e só se nenhuma parcela recebeu baixa ou mudou depois. Pede o motivo.';
          b.addEventListener('click', () => desfazer(x));
          acoesTd.append(b);
        }
        const sit = Util.el('td');
        sit.append(Util.el('span', 'situacao ' + (x.SITUACAO === 'APLICADO' ? 'situacao-ativo' : 'situacao-inativo'), x.SITUACAO === 'APLICADO' ? 'Aplicado' : 'Desfeito'));
        if (x.SITUACAO === 'DESFEITO') sit.append(Util.el('div', 'subtitulo', (x.MOTIVO_DESFEITO || '') + ' – ' + (x.USUARIO_DESFEITO || '') + ', ' + Util.dataHora(x.DT_DESFEITO)));
        tr.append(Util.el('td', 'numero', String(x.ID_REAJUSTE)), Util.el('td', null, x.INDICE + ' ' + mesBr(x.MES_INDICE) + (x.ID_EMPRESA ? ' – ' + x.EMPRESA : '')),
          Util.el('td', null, Util.data(x.VENCIMENTO_DE) + (x.INCLUI_VENCIDAS ? ' (e vencidas)' : '')), Util.el('td', 'numero', String(x.QTD_PARCELAS)),
          Util.el('td', 'numero', Util.moeda(x.VALOR_ANTES)), Util.el('td', 'numero', Util.moeda(x.VALOR_DEPOIS)),
          Util.el('td', null, (x.USUARIO_CRIACAO || '') + ' – ' + Util.dataHora(x.DT_CRIACAO)), sit, acoesTd);
        tbody.append(tr);
      }
    }
    async function desfazer(x) {
      const p = await Api.post('/api/fin/reajuste/' + x.ID_REAJUSTE + '/desfazer', { somenteConferir: true });
      if (!(await Mensagens.tratar(p))) return;
      const motivo = await Mensagens.pedirTexto('Desfazer o reajuste nº ' + x.ID_REAJUSTE + '?', (p.mensagem || '') + ' O ' + x.INDICE + ' de ' + mesBr(x.MES_INDICE) + ' poderá ser aplicado de novo.',
        { rotulo: 'Motivo *', botao: 'Desfazer', obrigatorio: true, minimo: 5, tipo: 'textarea', dica: 'Por que está desfazendo (pelo menos 5 letras). Fica no histórico do reajuste.' });
      if (motivo === null) return;
      const r = await Api.post('/api/fin/reajuste/' + x.ID_REAJUSTE + '/desfazer', { motivo, somenteConferir: false });
      if (!(await Mensagens.tratar(r))) return;
      await Mensagens.concluido(r.mensagem || 'Reajuste desfeito.');
      limparPrevia();
      await carregarHist();
    }
    j.showModal();
    await carregarHist();
  });

  // ------------------------------------------------------------------ eventos
  $('busca').addEventListener('input', Util.atrasar(filtrar));
  for (const id of ['empresa', 'situacao']) $(id).addEventListener('change', filtrar);
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); filtrar(); });
  document.addEventListener('keydown', (e) => {
    if (e.ctrlKey && (e.key === 's' || e.key === 'S') && !document.querySelector('dialog[open]')) {
      e.preventDefault();
      if (!$('botao-reajustar').disabled && !$('botao-reajustar').hidden) $('botao-reajustar').click();
    }
  });

  await Promise.all([carregarIndices(), carregarSemDados()]);
});
