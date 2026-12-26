/* =============================================================================
   SistemaCMJ - js/imob/tabelas-preco.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 26/12/2026 (etapa I4b)
   Descrição : Lista das tabelas de preços (IMOB_TABELA_PRECO, IMB-0005): filtros
               na própria tela, tabela nova ou reajuste com prévia, menu Saídas.
               Endereço: ?obra=N já filtra a obra.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const P = ImobPrecos;
  const CHAVE_FILTROS = 'cmj_filtros_tabelas_preco';
  const filtros = { obra: $('obra'), situacao: $('situacao') };
  let obras = [];
  let tabelas = [];
  let visiveis = [];

  let salvos = {};
  try { salvos = JSON.parse(sessionStorage.getItem(CHAVE_FILTROS) || '{}'); } catch { salvos = {}; }
  const obraPedida = Util.parametro('obra');
  if (obraPedida) salvos = { obra: obraPedida };
  filtros.situacao.value = salvos.situacao || 'EM_USO';

  const ficha = (id) => '/imob/tabela-preco.html?id=' + encodeURIComponent(id);
  const dia = (d) => Util.data(Util.dataIso(d));
  const vigencia = (t) => (t.DT_VIGENCIA ? dia(t.DT_VIGENCIA) + (t.DT_FIM_VIGENCIA ? ' a ' + dia(t.DT_FIM_VIGENCIA) : '') : '');

  function filtrar() {
    sessionStorage.setItem(CHAVE_FILTROS, JSON.stringify({ obra: filtros.obra.value, situacao: filtros.situacao.value }));
    const s = filtros.situacao.value;
    visiveis = tabelas.filter((t) => (!filtros.obra.value || String(t.ID_EMPREENDIMENTO) === filtros.obra.value)
      && (s === 'TODAS' || (s === 'EM_USO' ? ['RASCUNHO', 'VIGENTE'].includes(t.SITUACAO) : t.SITUACAO === s)));
    const corpo = $('linhas');
    corpo.replaceChildren();
    if (!visiveis.length) {
      const td = Util.el('td', 'vazio', tabelas.length ? 'Nenhuma tabela de preços encontrada com esses filtros.' : 'Nenhuma tabela de preços ainda. Use + Nova tabela para criar a primeira da obra.');
      td.colSpan = 9;
      corpo.append(P.linha(td));
    }
    for (const t of visiveis) {
      const abrir = () => { location.href = ficha(t.ID_TABELA_PRECO); };
      const obra = Util.el('td', 'forte');
      const link = Util.el('a', null, t.EMPREENDIMENTO);
      link.href = ficha(t.ID_TABELA_PRECO);
      obra.append(link);
      const situacao = Util.el('td');
      situacao.append(P.etiqueta(t));
      const valor = (v) => Util.el('td', 'numero', v === null ? '' : Util.moeda(v));
      const tr = P.linha(obra, Util.el('td', null, P.mes(t.MES_BASE)), situacao, Util.el('td', null, P.origem(t)), Util.el('td', 'numero', String(t.QTD_UNIDADES)),
        valor(t.MENOR_PRECO), valor(t.MAIOR_PRECO), valor(t.VALOR_TOTAL), Util.el('td', null, vigencia(t)));
      tr.className = 'clicavel';
      tr.tabIndex = 0;
      tr.addEventListener('click', abrir);
      tr.addEventListener('keydown', (e) => { if (e.key === 'Enter') abrir(); });
      corpo.append(tr);
    }
    $('contagem').textContent = visiveis.length + (visiveis.length === 1 ? ' tabela' : ' tabelas');
  }

  async function carregar() {
    $('contagem').textContent = 'Buscando…';
    const [o, t] = await Promise.all([Api.get('/api/imob/empreendimentos'), Api.get(P.URL_TABELAS, { comDescartadas: true })]);
    for (const r of [o, t]) if (!(await Mensagens.tratar(r))) { $('contagem').textContent = ''; return; }
    [obras, tabelas] = [o.dados || [], t.dados || []];
    filtros.obra.append(...obras.map((x) => new Option(x.NOME + (x.ATIVO ? '' : ' (desativado)'), x.ID_EMPREENDIMENTO)));
    filtros.obra.value = obras.some((x) => String(x.ID_EMPREENDIMENTO) === salvos.obra) ? salvos.obra : '';
    filtrar();
    $('botao-nova').hidden = !acoes.has('INCLUIR');
  }
  $('botao-nova').addEventListener('click', async () => {
    const id = await P.nova({ obras, tabelas, idObra: filtros.obra.value });
    if (id) location.href = ficha(id);
  });

  Saidas.ligarExportar($('botao-exportar'), acoes, () => Util.exportarCsv('Tabelas de preços',
    ['Empreendimento', 'Mês-base', 'Situação', 'Origem', 'Unidades', 'Menor preço', 'Maior preço', 'Total', 'Vigência'],
    visiveis.map((t) => [t.EMPREENDIMENTO, P.mes(t.MES_BASE), t.SITUACAO_NOME, P.origem(t), t.QTD_UNIDADES, t.MENOR_PRECO, t.MAIOR_PRECO, t.VALOR_TOTAL, vigencia(t)])), {
    idEmpresa: () => (obras.find((o) => String(o.ID_EMPREENDIMENTO) === filtros.obra.value) || {}).ID_EMPRESA,
    // menor e maior preço vão como número: somar um "menor preço" não quer dizer nada
    tipos: ['texto', 'texto', 'texto', 'texto', 'numero', 'numero', 'numero', 'moeda', 'texto']
  });

  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); filtrar(); });
  for (const f of Object.values(filtros)) f.addEventListener('change', filtrar);
  await carregar();
  filtros.obra.focus();
});
