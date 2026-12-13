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
    const [rR, rA, rS] = await Promise.all([
      Api.get('/api/fin/custo/resumo', q),
      Api.get('/api/fin/custo', { ...q, visao: 'ANALITICO' }),
      Api.get('/api/fin/custo', { ...q, visao: 'SINTETICO' })
    ]);
    if (pedido !== pedidoAtual) return;
    $('botao-mostrar').disabled = false;
    if (!(await Mensagens.tratar(rR, { foco: $('de') })) || !(await Mensagens.tratar(rA)) || !(await Mensagens.tratar(rS))) return;
    resumo = rR.dados || {};
    analitico = rA.dados || [];
    sintetico = rS.dados || [];
    carregado = { ...q, alvo: resumo.ALVO };
    desenharQuadro();
    desenhar();
    desenharSintetico();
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

  // ------------------------------------------------------------- saídas (P39a)
  function modelo() {
    if (!carregado) { Mensagens.alerta('Clique em Mostrar antes.', 'ATENCAO', { foco: $('botao-mostrar') }); return null; }
    const periodo = Util.data(carregado.de + 'T00:00:00') + ' a ' + Util.data(carregado.ate + 'T00:00:00');
    const filtros = [{ rotulo: 'Empresa/obra', valor: carregado.alvo }, { rotulo: 'Período (pagamento)', valor: periodo }];
    if ($('busca').value.trim() && abaAtiva().id === 'aba-analitico') filtros.push({ rotulo: 'Busca', valor: $('busca').value.trim() });
    const quadros = [{ rotulo: 'Anterior', valor: resumo.ANTERIOR, tipo: 'moeda' }, { rotulo: 'No período', valor: resumo.PERIODO, tipo: 'moeda' },
      { rotulo: 'Total', valor: resumo.TOTAL, tipo: 'moeda' }];
    const arquivo = 'Custo_' + (carregado.alvo || 'empresas') + '_' + carregado.de.substring(0, 7);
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
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
});
