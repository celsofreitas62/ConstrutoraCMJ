/* =============================================================================
   SistemaCMJ - js/fin/custo.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 13/12/2026 (P39c)
   Descrição : Tela Financeiro › Custo por empresa/obra (FIN_CUSTO), o "Custo
               empresa fornec." do Access que a Renata usa no fechamento do mês:
               filtros empresa (ou Todas), obra/centro (ou Todas da empresa) e
               período pela data do pagamento (abre no mês anterior); quadro
               Anterior / No período / Total; abas Analítico (um pagamento por
               linha com o acumulado; o lançamento do SisCMJ abre pela linha) e
               Sintético (por grupo › conta do plano, com subtotal do grupo).
               A busca só esconde linhas (os totais continuam contando tudo).
               Saídas (imprimir, PDF, Excel, e-mail) pelo componente js/saidas.js,
               da aba aberta. Regras e permissão em FIN_Custo_*.
               P44a2 (13/12/2026): aba "Receitas e despesas (por plano)", o
               "Relatório Custos Empresa" do Access: quadro Receitas / Despesas /
               Saldo atual (acumulada, no período, total e total sem permuta,
               como o Access) e o período por grupo › conta › parceiro com o %
               (receitas sobre as receitas do período, despesas sobre as
               despesas); "Mostrar parceiros" liga e desliga o nível do parceiro.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  const iso = (d) => d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  let alvos = [];
  let resumo = null;
  let analitico = [];
  let sintetico = [];
  let planoResumo = null;
  let plano = [];
  let carregado = null;

  // ------------------------------------------------------------- abas
  const abas = [...document.querySelectorAll('.aba')];
  const abaAtiva = () => abas.find((a) => a.getAttribute('aria-selected') === 'true') || abas[0];
  function abrirAba(aba) {
    for (const a of abas) {
      const ativa = a === aba;
      a.setAttribute('aria-selected', ativa ? 'true' : 'false');
      a.tabIndex = ativa ? 0 : -1;
      $(a.getAttribute('aria-controls')).hidden = !ativa;
    }
  }
  abas.forEach((a) => a.addEventListener('click', () => abrirAba(a)));

  // ------------------------------------------------------------- período
  function porMes() {
    const m = $('mes').value;
    if (!m) return;
    const a = Number(m.substring(0, 4)), n = Number(m.substring(5, 7));
    $('de').value = iso(new Date(a, n - 1, 1));
    $('ate').value = iso(new Date(a, n, 0));
  }
  function acertarMes() {
    const de = $('de').value, ate = $('ate').value;
    const ultimo = ate ? iso(new Date(Number(ate.substring(0, 4)), Number(ate.substring(5, 7)), 0)) : '';
    $('mes').value = de && ate && de.substring(0, 7) === ate.substring(0, 7) && de.endsWith('-01') && ate === ultimo ? de.substring(0, 7) : '';
  }
  const hoje = new Date();
  $('mes').value = iso(new Date(hoje.getFullYear(), hoje.getMonth() - 1, 1)).substring(0, 7);
  porMes();

  // ------------------------------------------------------------- empresas e obras
  function encherCentros() {
    const idEmp = $('empresa').value;
    const atual = $('centro').value;
    $('centro').replaceChildren(new Option('Todas', ''));
    for (const a of alvos.filter((x) => !idEmp || String(x.ID_EMPRESA) === idEmp)) {
      $('centro').append(new Option(a.CENTRO + (idEmp ? '' : ' – ' + a.EMPRESA) + (a.ATIVO ? '' : ' (encerrado)'), a.ID_CENTRO_CUSTO));
    }
    $('centro').value = [...$('centro').options].some((o) => o.value === atual) ? atual : '';
  }
  const rAlvos = await Api.get('/api/fin/custo/alvos');
  if (await Mensagens.tratar(rAlvos)) {
    alvos = rAlvos.dados || [];
    const empresas = new Map();
    for (const a of alvos) empresas.set(String(a.ID_EMPRESA), a.EMPRESA);
    for (const [id, nome] of [...empresas].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'))) $('empresa').append(new Option(nome, id));
    encherCentros();
  }

  // ------------------------------------------------------------- busca
  let pedidoAtual = 0;
  async function carregar() {
    if (!$('de').value || !$('ate').value) {
      await Mensagens.alerta('Informe o período (De e Até).', 'ATENCAO', { foco: $('de').value ? $('ate') : $('de') });
      return;
    }
    const q = { idEmpresa: $('empresa').value, idCentro: $('centro').value, de: $('de').value, ate: $('ate').value };
    const pedido = ++pedidoAtual;
    $('botao-mostrar').disabled = true;
    const [rR, rA, rS, rPR, rP] = await Promise.all([
      Api.get('/api/fin/custo/resumo', q),
      Api.get('/api/fin/custo', { ...q, visao: 'ANALITICO' }),
      Api.get('/api/fin/custo', { ...q, visao: 'SINTETICO' }),
      Api.get('/api/fin/custo/plano/resumo', q),
      Api.get('/api/fin/custo/plano', q)
    ]);
    if (pedido !== pedidoAtual) return;
    $('botao-mostrar').disabled = false;
    if (!(await Mensagens.tratar(rR, { foco: $('de') })) || !(await Mensagens.tratar(rA)) || !(await Mensagens.tratar(rS))
      || !(await Mensagens.tratar(rPR)) || !(await Mensagens.tratar(rP))) return;
    planoResumo = rPR.dados || {};
    plano = rP.dados || [];
    resumo = rR.dados || {};
    analitico = rA.dados || [];
    sintetico = rS.dados || [];
    carregado = { ...q, alvo: resumo.ALVO };
    desenharQuadro();
    desenhar();
    desenharSintetico();
    desenharPlano();
  }

  // ------------------------------------------------------------- desenho
  const celula = (classe, texto) => Util.el('td', classe, texto);

  function desenharQuadro() {
    $('quadro').hidden = false;
    $('valor-anterior').textContent = 'R$ ' + Util.moeda(resumo.ANTERIOR);
    $('valor-periodo').textContent = 'R$ ' + Util.moeda(resumo.PERIODO);
    $('qtd-periodo').textContent = (resumo.QTD_LINHAS || 0) + ' pagamento(s)';
    $('valor-total').textContent = 'R$ ' + Util.moeda(resumo.TOTAL);
    const corte = resumo.MIGRADO_ATE || '';
    $('aviso-migrado').hidden = !corte;
    $('aviso-migrado').textContent = corte
      ? 'Pagamentos até ' + Util.data(corte + 'T00:00:00') + ' vêm do Access (migração), iguais ao relatório "Custo empresa fornec."; depois dessa data, das baixas do sistema.'
      : '';
  }

  function visiveis() {
    const termo = semAcento($('busca').value.trim());
    return termo
      ? analitico.filter((l) => [l.PARCEIRO, l.DOCUMENTO, l.HISTORICO, l.CONTA, l.CENTRO].some((x) => semAcento(x).includes(termo)))
      : analitico;
  }

  function desenhar() {
    const corpo = $('linhas');
    corpo.replaceChildren();
    const lista = visiveis();
    const variasObras = new Set(analitico.map((l) => l.CENTRO)).size > 1;
    for (const l of lista) {
      const tr = Util.el('tr', l.ID_LANCAMENTO ? 'clicavel' : '');
      const hist = Util.el('td');
      hist.append(Util.el('span', null, l.HISTORICO || ''));
      const extra = [l.CONTA_CODIGO ? l.CONTA_CODIGO + ' ' + l.CONTA : l.CONTA, variasObras ? l.CENTRO : '', l.ORIGEM === 'ACCESS' && l.NUM_ACCESS ? 'Access nº ' + l.NUM_ACCESS : '']
        .filter(Boolean).join(' · ');
      if (extra) hist.append(Util.el('span', 'sub', extra));
      tr.append(celula(null, l.PARCEIRO || ''), celula(null, l.DOCUMENTO || ''), celula('col-data', Util.data(l.DT_MOVIMENTO)),
        celula('col-data', Util.data(l.DT_VENCIMENTO)), celula('col-data', Util.data(l.DT_PAGAMENTO)), hist,
        celula('numero', Util.moeda(l.VALOR)), celula('numero', Util.moeda(l.ACUMULADO)));
      if (l.ID_LANCAMENTO) {
        tr.dataset.dica = 'Abre o lançamento.';
        tr.addEventListener('click', () => { location.href = '/fin/lancamento.html?tipo=P&id=' + encodeURIComponent(l.ID_LANCAMENTO); });
      }
      corpo.append(tr);
    }
    if (!lista.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', analitico.length ? 'Nenhuma linha com essa busca.' : 'Nenhuma despesa paga no período.');
      td.colSpan = 8;
      tr.append(td);
      corpo.append(tr);
    }
    $('contagem').textContent = lista.length === analitico.length
      ? analitico.length + ' pagamento(s) no período'
      : lista.length + ' de ' + analitico.length + ' pagamento(s) (busca)';
    $('legenda').textContent = carregado ? carregado.alvo + ' · ' + Util.data(carregado.de + 'T00:00:00') + ' a ' + Util.data(carregado.ate + 'T00:00:00') : '';
  }

  function grupos() {
    const mapa = new Map();
    for (const s of sintetico) {
      const chave = s.GRUPO_NUMERO + '|' + s.GRUPO;
      if (!mapa.has(chave)) mapa.set(chave, { nome: (s.GRUPO_NUMERO < 999 ? String(s.GRUPO_NUMERO).padStart(2, '0') + ' ' : '') + s.GRUPO, contas: [], anterior: 0, periodo: 0, total: 0 });
      const g = mapa.get(chave);
      g.contas.push(s);
      g.anterior += Number(s.ANTERIOR || 0);
      g.periodo += Number(s.PERIODO || 0);
      g.total += Number(s.TOTAL || 0);
    }
    return [...mapa.values()];
  }

  function desenharSintetico() {
    const corpo = $('sintetico');
    corpo.replaceChildren();
    for (const g of grupos()) {
      const tg = Util.el('tr', 'linha-grupo');
      tg.append(celula('forte', g.nome), celula('numero forte', Util.moeda(g.anterior)), celula('numero forte', Util.moeda(g.periodo)), celula('numero forte', Util.moeda(g.total)));
      corpo.append(tg);
      for (const s of g.contas) {
        const tr = Util.el('tr');
        const nome = celula(null, (s.CONTA_CODIGO ? s.CONTA_CODIGO + ' ' : '') + s.CONTA);
        if (s.SUBGRUPO) nome.append(Util.el('span', 'sub', s.SUBGRUPO));
        tr.append(nome, celula('numero', Util.moeda(s.ANTERIOR)), celula('numero', Util.moeda(s.PERIODO)), celula('numero', Util.moeda(s.TOTAL)));
        corpo.append(tr);
      }
    }
    if (!sintetico.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', 'Nenhuma despesa paga até o fim do período.');
      td.colSpan = 4;
      tr.append(td);
      corpo.append(tr);
    }
  }

  // ------------------------------------------------------------- receitas e despesas por plano (P44a2)
  const linhasPosicao = () => {
    const r = planoResumo || {};
    return [
      { rotulo: 'Acumulada', classe: '', v: [r.REC_ACUMULADA, r.DESP_ACUMULADA, r.SALDO_ACUMULADO] },
      { rotulo: 'No período', classe: '', v: [r.REC_PERIODO, r.DESP_PERIODO, r.SALDO_PERIODO] },
      { rotulo: 'Total', classe: 'linha-total', v: [r.REC_TOTAL, r.DESP_TOTAL, r.SALDO_TOTAL] },
      { rotulo: 'Total sem permuta', classe: 'linha-sem-permuta', v: [r.REC_SEM_PERMUTA, r.DESP_SEM_PERMUTA, r.SALDO_SEM_PERMUTA],
        dica: 'Como no Access: o total menos a permuta lançada no período (crédito − débito das contas de permuta).' }
    ];
  };

  // grupos › contas › parceiros; % sobre as receitas ou as despesas do período (como o Access)
  function arvorePlano() {
    const base = { R: Number(planoResumo?.REC_PERIODO || 0), D: Number(planoResumo?.DESP_PERIODO || 0) };
    const pct = (lado, v) => (base[lado] ? (100 * v) / base[lado] : 0);
    const gruposP = [];
    const mapa = new Map();
    for (const l of plano) {
      const chaveG = l.LADO + '|' + l.GRUPO_NUMERO + '|' + l.GRUPO;
      if (!mapa.has(chaveG)) {
        const g = { lado: l.LADO, nome: (l.GRUPO_NUMERO < 999 ? String(l.GRUPO_NUMERO).padStart(2, '0') + ' – ' : '') + l.GRUPO, valor: 0, contas: new Map() };
        mapa.set(chaveG, g);
        gruposP.push(g);
      }
      const g = mapa.get(chaveG);
      const chaveC = l.CONTA_CODIGO + '|' + l.CONTA;
      if (!g.contas.has(chaveC)) g.contas.set(chaveC, { nome: (l.CONTA_CODIGO ? l.CONTA_CODIGO + ' – ' : '') + l.CONTA, codigo: l.CONTA_CODIGO || '', valor: 0, parceiros: [] });
      const c = g.contas.get(chaveC);
      const v = Number(l.VALOR_EXATO || 0);
      g.valor += v;
      c.valor += v;
      c.parceiros.push({ nome: l.PARCEIRO, valor: Number(l.VALOR || 0), pct: Number(l.PERCENTUAL || 0) });
    }
    return gruposP.map((g) => ({
      nome: g.nome, valor: Math.round(g.valor * 100) / 100, pct: pct(g.lado, g.valor),
      contas: [...g.contas.values()].map((c) => ({ nome: c.nome, codigo: c.codigo, valor: Math.round(c.valor * 100) / 100, pct: pct(g.lado, c.valor), parceiros: c.parceiros }))
    }));
  }
  const fmtPct = (p) => Util.moeda(p) + '%';

  function desenharPlano() {
    const r = planoResumo || {};
    $('tabela-posicao').hidden = false;
    $('posicao-titulo').textContent = 'Posição de ' + (r.ALVO || '') + ' no período de ' + Util.data(carregado.de + 'T00:00:00') + ' a ' + Util.data(carregado.ate + 'T00:00:00');
    const corpoP = $('posicao');
    corpoP.replaceChildren();
    for (const p of linhasPosicao()) {
      const tr = Util.el('tr', p.classe);
      const th = Util.el('th', null, p.rotulo);
      th.scope = 'row';
      if (p.dica) th.dataset.dica = p.dica;
      tr.append(th);
      p.v.forEach((v, i) => tr.append(celula('numero' + (i === 2 && Number(v) < 0 ? ' valor-negativo' : ''), Util.moeda(v))));
      corpoP.append(tr);
    }
    const corpo = $('plano');
    corpo.replaceChildren();
    const comParceiros = $('mostrar-parceiros').checked;
    for (const g of arvorePlano()) {
      const tg = Util.el('tr', 'linha-grupo');
      tg.append(celula(null, g.nome), celula('numero', Util.moeda(g.valor)), celula('numero', fmtPct(g.pct)));
      corpo.append(tg);
      for (const c of g.contas) {
        const tc = Util.el('tr', 'linha-conta');
        tc.append(celula(null, c.nome), celula('numero', Util.moeda(c.valor)), celula('numero', fmtPct(c.pct)));
        corpo.append(tc);
        if (!comParceiros) continue;
        for (const p of c.parceiros) {
          const tp = Util.el('tr', 'linha-parceiro');
          tp.append(celula(null, p.nome), celula('numero', Util.moeda(p.valor)), celula('numero', fmtPct(p.pct)));
          corpo.append(tp);
        }
      }
    }
    if (!plano.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', 'Nada pago ou recebido no período.');
      td.colSpan = 3;
      tr.append(td);
      corpo.append(tr);
    }
  }

  function modeloPlano(filtros, arquivo, periodo) {
    const r = planoResumo || {};
    const m = (v) => 'R$ ' + Util.moeda(v);
    const fs = [...filtros,
      { rotulo: 'Acumulada (receitas / despesas / saldo)', valor: m(r.REC_ACUMULADA) + ' / ' + m(r.DESP_ACUMULADA) + ' / ' + m(r.SALDO_ACUMULADO) },
      { rotulo: 'Total sem permuta (receitas / despesas / saldo)', valor: m(r.REC_SEM_PERMUTA) + ' / ' + m(r.DESP_SEM_PERMUTA) + ' / ' + m(r.SALDO_SEM_PERMUTA) }];
    if (!$('mostrar-parceiros').checked) fs.push({ rotulo: 'Parceiros', valor: 'escondidos' });
    const quadros = [{ rotulo: 'Receitas no período', valor: r.REC_PERIODO, tipo: 'moeda' }, { rotulo: 'Despesas no período', valor: r.DESP_PERIODO, tipo: 'moeda' },
      { rotulo: 'Saldo no período', valor: r.SALDO_PERIODO, tipo: 'moeda' }, { rotulo: 'Receitas total', valor: r.REC_TOTAL, tipo: 'moeda' },
      { rotulo: 'Despesas total', valor: r.DESP_TOTAL, tipo: 'moeda' }, { rotulo: 'Saldo atual total', valor: r.SALDO_TOTAL, tipo: 'moeda' }];
    const comParceiros = $('mostrar-parceiros').checked;
    const linhas = [];
    const p2 = (v) => Math.round(v * 100) / 100;
    for (const g of arvorePlano()) {
      linhas.push({ valores: [g.nome, g.valor, p2(g.pct)], subtotal: true });
      for (const c of g.contas) {
        if (comParceiros) {
          linhas.push({ valores: ['   ' + c.nome, c.valor, p2(c.pct)], subtotal: true });
          // no Excel as linhas de subtotal não vão: o código da conta fica na linha do parceiro
          for (const p of c.parceiros) linhas.push(['      ' + (c.codigo ? c.codigo + ' · ' : '') + p.nome, p.valor, p.pct]);
        } else {
          linhas.push(['   ' + c.nome, c.valor, p2(c.pct)]);
        }
      }
    }
    return {
      titulo: 'Posição da empresa por plano de contas', subtitulo: carregado.alvo + ' · ' + periodo, arquivo: arquivo + '_plano', orientacao: 'RETRATO',
      filtros: fs, quadros, total: false,
      colunas: [{ titulo: 'Grupo › conta do plano › parceiro', tipo: 'texto', largura: 60 }, { titulo: 'No período', tipo: 'moeda', largura: 18, somar: false },
        { titulo: '%', tipo: 'moeda', largura: 10, somar: false }],
      linhas
    };
  }

  // ------------------------------------------------------------- saídas (P39a)
  function modelo() {
    if (!carregado) { Mensagens.alerta('Clique em Mostrar antes.', 'ATENCAO', { foco: $('botao-mostrar') }); return null; }
    const periodo = Util.data(carregado.de + 'T00:00:00') + ' a ' + Util.data(carregado.ate + 'T00:00:00');
    const filtros = [{ rotulo: 'Empresa/obra', valor: carregado.alvo }, { rotulo: 'Período (pagamento)', valor: periodo }];
    if ($('busca').value.trim() && abaAtiva().id === 'aba-analitico') filtros.push({ rotulo: 'Busca', valor: $('busca').value.trim() });
    const quadros = [{ rotulo: 'Anterior', valor: resumo.ANTERIOR, tipo: 'moeda' }, { rotulo: 'No período', valor: resumo.PERIODO, tipo: 'moeda' },
      { rotulo: 'Total', valor: resumo.TOTAL, tipo: 'moeda' }];
    const arquivo = 'Custo_' + (carregado.alvo || 'empresas') + '_' + carregado.de.substring(0, 7);
    if (abaAtiva().id === 'aba-plano') return modeloPlano(filtros, arquivo, periodo);
    if (abaAtiva().id === 'aba-sintetico') {
      const linhas = [];
      for (const g of grupos()) {
        linhas.push({ valores: [g.nome, g.anterior, g.periodo, g.total], subtotal: true });
        for (const s of g.contas) linhas.push([(s.CONTA_CODIGO ? s.CONTA_CODIGO + ' ' : '') + s.CONTA, s.ANTERIOR, s.PERIODO, s.TOTAL]);
      }
      return {
        titulo: 'Custo por conta do plano', subtitulo: carregado.alvo + ' · ' + periodo, arquivo: arquivo + '_sintetico', orientacao: 'RETRATO',
        filtros, quadros, total: true,
        colunas: [{ titulo: 'Conta do plano', tipo: 'texto', largura: 50 }, { titulo: 'Anterior', tipo: 'moeda', largura: 15 },
          { titulo: 'No período', tipo: 'moeda', largura: 15 }, { titulo: 'Total', tipo: 'moeda', largura: 15 }],
        linhas
      };
    }
    return {
      titulo: 'Posição de custos', subtitulo: carregado.alvo + ' · ' + periodo, arquivo, orientacao: 'PAISAGEM', filtros, quadros, total: true,
      colunas: [{ titulo: 'Fornecedor', tipo: 'texto', largura: 30 }, { titulo: 'Documento', tipo: 'texto', largura: 12 },
        { titulo: 'Data movto.', tipo: 'data', largura: 10 }, { titulo: 'Vencimento', tipo: 'data', largura: 10 },
        { titulo: 'Pagamento', tipo: 'data', largura: 10 }, { titulo: 'Conta do plano', tipo: 'texto', largura: 24 },
        { titulo: 'Valor', tipo: 'moeda', largura: 13 }, { titulo: 'Acumulado', tipo: 'moeda', largura: 15, somar: false }],
      linhas: visiveis().map((l) => [l.PARCEIRO, l.DOCUMENTO, Util.dataIso(l.DT_MOVIMENTO), Util.dataIso(l.DT_VENCIMENTO), Util.dataIso(l.DT_PAGAMENTO),
        (l.CONTA_CODIGO ? l.CONTA_CODIGO + ' ' : '') + (l.CONTA || ''), l.VALOR, l.ACUMULADO])
    };
  }
  Saidas.ligar($('botao-saidas'), acoes, modelo);

  // ------------------------------------------------------------- eventos
  $('empresa').addEventListener('change', encherCentros);
  $('mes').addEventListener('change', porMes);
  $('de').addEventListener('change', acertarMes);
  $('ate').addEventListener('change', acertarMes);
  $('busca').addEventListener('input', Util.atrasar(desenhar));
  $('mostrar-parceiros').addEventListener('change', () => { if (carregado) desenharPlano(); });
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
});
