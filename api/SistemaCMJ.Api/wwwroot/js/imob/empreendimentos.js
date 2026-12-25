/* =============================================================================
   SistemaCMJ - js/imob/empreendimentos.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 25/12/2026 (etapa I3a)
   Descrição : Lista de Empreendimentos (IMOB_EMPREENDIMENTO, IMB-0001): busca e
               filtros de empresa e situação na própria tela, unidades por
               situação, menu Saídas e abertura da ficha.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const busca = $('busca');
  const empresa = $('empresa');
  const situacao = $('situacao');
  const corpo = $('linhas');
  const CHAVE_FILTROS = 'cmj_filtros_empreendimentos';
  const QUANTIDADES = ['QTD_UNIDADES', 'QTD_DISPONIVEL', 'QTD_RESERVADA', 'QTD_VENDIDA', 'QTD_PERMUTADA', 'QTD_FORA_VENDA'];
  const CORES = { PREPARACAO: 'situacao-pendente', A_VENDA: 'situacao-ativo', ENCERRADO: 'situacao-inativo' };
  let todos = [];
  let visiveis = [];

  $('botao-incluir').hidden = !acoes.has('INCLUIR');
  $('link-lixeira').hidden = !Layout.acoesDe('sis/lixeira.html').has('VER');

  let salvos = {};
  try { salvos = JSON.parse(sessionStorage.getItem(CHAVE_FILTROS) || '{}'); } catch { salvos = {}; }
  busca.value = salvos.busca || '';
  situacao.value = salvos.situacao || 'ATIVOS';

  const semAcento = (t) => (t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const nomeEmpresa = (e) => e.EMPRESA_NOME_FANTASIA || e.EMPRESA_RAZAO_SOCIAL;
  const nomeSituacao = (e) => (e.ATIVO ? Rotulos.de('empreendimentoSituacao', e.SITUACAO) : 'Desativado');
  const endereco = (e) => '/imob/empreendimento.html?id=' + encodeURIComponent(e.ID_EMPREENDIMENTO);
  const naSituacao = (e) => (situacao.value === 'INATIVOS' ? !e.ATIVO : e.ATIVO && (situacao.value === 'ATIVOS' || e.SITUACAO === situacao.value));

  function filtrar() {
    sessionStorage.setItem(CHAVE_FILTROS, JSON.stringify({ busca: busca.value, empresa: empresa.value, situacao: situacao.value }));
    const termo = semAcento(busca.value.trim());
    visiveis = todos.filter((e) => naSituacao(e)
      && (!empresa.value || String(e.ID_EMPRESA) === empresa.value)
      && (!termo || [e.NOME, e.CIDADE, e.CENTRO_DESCRICAO, e.CENTRO_CODIGO].some((t) => semAcento(t).includes(termo))));
    desenhar();
  }

  function desenhar() {
    corpo.replaceChildren();
    if (!visiveis.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', todos.length ? 'Nenhum empreendimento encontrado com esses filtros.' : 'Nenhum empreendimento cadastrado ainda.');
      td.colSpan = 11;
      tr.append(td);
      corpo.append(tr);
    }
    for (const e of visiveis) {
      const tr = Util.el('tr', 'clicavel');
      tr.tabIndex = 0;
      const abrir = () => { location.href = endereco(e); };
      tr.addEventListener('click', abrir);
      tr.addEventListener('keydown', (ev) => { if (ev.key === 'Enter') abrir(); });
      const nome = Util.el('td', 'forte');
      const link = Util.el('a', null, e.NOME);
      link.href = endereco(e);
      nome.append(link);
      if (e.CIDADE) nome.append(Util.el('div', 'subtitulo', e.CIDADE + (e.UF.trim() ? '/' + e.UF : '')));
      const sit = Util.el('td');
      sit.append(Util.el('span', 'situacao ' + (e.ATIVO ? CORES[e.SITUACAO] || 'situacao-inativo' : 'situacao-inativo'), nomeSituacao(e)));
      tr.append(nome, Util.el('td', null, nomeEmpresa(e)), Util.el('td', null, Rotulos.de('empreendimentoTipo', e.TIPO)), sit,
        Util.el('td', null, Util.data(Util.dataIso(e.DT_ENTREGA_PREVISTA))),
        ...QUANTIDADES.map((c) => Util.el('td', 'numero', String(e[c]))));
      corpo.append(tr);
    }
    $('contagem').textContent = visiveis.length === 1 ? '1 empreendimento' : visiveis.length + ' empreendimentos';
  }

  async function carregar() {
    $('contagem').textContent = 'Buscando…';
    const r = await Api.get('/api/imob/empreendimentos');
    if (!(await Mensagens.tratar(r, { foco: busca }))) { $('contagem').textContent = ''; return; }
    todos = r.dados || [];
    const empresas = new Map(todos.map((e) => [String(e.ID_EMPRESA), nomeEmpresa(e)]));
    for (const [id, nome] of [...empresas].sort((a, b) => a[1].localeCompare(b[1], 'pt-BR'))) empresa.append(new Option(nome, id));
    empresa.value = salvos.empresa || '';
    if (!empresas.has(empresa.value)) empresa.value = '';
    filtrar();
  }

  Saidas.ligarExportar($('botao-exportar'), acoes, () => Util.exportarCsv('Empreendimentos',
    ['Empreendimento', 'Cidade', 'Empresa', 'Tipo', 'Situação', 'Entrega prevista', 'Unidades', 'Disponíveis', 'Reservadas', 'Vendidas', 'Permutadas', 'Fora de venda'],
    visiveis.map((e) => [e.NOME, e.CIDADE, nomeEmpresa(e), Rotulos.de('empreendimentoTipo', e.TIPO), nomeSituacao(e),
      Util.data(Util.dataIso(e.DT_ENTREGA_PREVISTA)), ...QUANTIDADES.map((c) => e[c])])));
  $('filtros').addEventListener('submit', (ev) => { ev.preventDefault(); filtrar(); });
  busca.addEventListener('input', Util.atrasar(filtrar, 200));
  for (const s of [empresa, situacao]) s.addEventListener('change', filtrar);

  busca.focus();
  await carregar();
});
