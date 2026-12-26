/* =============================================================================
   SistemaCMJ - js/imob/unidades.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 26/12/2026 (etapa I3b)
   Descrição : Lista de Unidades e de Vagas (IMOB_UNIDADE, IMB-0003): uma aba
               para cada, filtros na própria tela, inclusão de várias com prévia,
               vaga incluída e alterada em janela, menu Saídas da aba aberta.
               Planilha da obra, baixar e importar (I6b): js/imob/planilha.js.
               Endereço: ?obra=N já filtra a obra; #vagas abre a aba das vagas.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const CHAVE_FILTROS = 'cmj_filtros_unidades';
  const CORES = { DISPONIVEL: 'situacao-ativo', RESERVADA: 'situacao-parcial', VENDIDA: 'situacao-aberta', PERMUTADA: 'situacao-permutada', FORA_VENDA: 'situacao-inativo' };
  const filtros = { busca: $('busca'), obra: $('obra'), bloco: $('bloco'), tipo: $('tipo'), situacao: $('situacao'), dono: $('dono') };
  let obras = [];
  let unidades = [];
  let vagas = [];
  let visiveis = [];
  let aba = 'unidades';

  for (const [v, t] of Object.entries(Rotulos.unidadeTipo)) filtros.tipo.append(new Option(t, v));
  for (const [v, t] of Object.entries(Rotulos.unidadeSituacao)) filtros.situacao.append(new Option(t, v));
  filtros.situacao.append(new Option('Desativadas', 'INATIVAS'));
  $('link-lixeira').hidden = !Layout.acoesDe('sis/lixeira.html').has('VER');
  $('botao-lote').hidden = !acoes.has('INCLUIR');
  $('botao-planilha').hidden = !['INCLUIR', 'ALTERAR', 'SITUACAO'].every((a) => acoes.has(a));

  let salvos = {};
  try { salvos = JSON.parse(sessionStorage.getItem(CHAVE_FILTROS) || '{}'); } catch { salvos = {}; }
  // Vindo da ficha da obra, os outros filtros guardados não valem
  const obraPedida = Util.parametro('obra');
  if (obraPedida) salvos = { obra: obraPedida };
  filtros.busca.value = salvos.busca || '';
  filtros.tipo.value = salvos.tipo || '';
  filtros.situacao.value = salvos.situacao || 'ATIVAS';
  filtros.dono.value = salvos.dono || 'ATIVAS';

  const semAcento = (t) => (t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const ficha = (id) => '/imob/unidade.html?id=' + encodeURIComponent(id);
  const obraAtual = () => obras.find((o) => String(o.ID_EMPREENDIMENTO) === filtros.obra.value) || null;
  const nomeSituacao = (u) => (u.ATIVO ? u.SITUACAO_NOME : 'Desativada');
  const quantas = (n, uma, varias) => n + ' ' + (n === 1 ? uma : varias);

  // ---------- Filtros ----------
  function montarBlocos(valor) {
    const nomes = new Map();
    if (filtros.obra.value) for (const x of [...unidades, ...vagas]) if (String(x.ID_EMPREENDIMENTO) === filtros.obra.value && x.ID_BLOCO) nomes.set(String(x.ID_BLOCO), x.BLOCO);
    filtros.bloco.replaceChildren(new Option('Todos', ''));
    for (const [id, nome] of nomes) filtros.bloco.append(new Option(nome, id));
    filtros.bloco.value = nomes.has(valor) ? valor : '';
    $('campo-bloco').hidden = !nomes.size;
  }
  const naObra = (x) => (!filtros.obra.value || String(x.ID_EMPREENDIMENTO) === filtros.obra.value) && (!filtros.bloco.value || String(x.ID_BLOCO) === filtros.bloco.value);
  function unidadePassa(u, termo) {
    const s = filtros.situacao.value;
    return naObra(u) && (s === 'INATIVAS' ? !u.ATIVO : u.ATIVO && (s === 'ATIVAS' || u.SITUACAO === s))
      && (!filtros.tipo.value || u.TIPO === filtros.tipo.value)
      && (!termo || semAcento(u.NOME).includes(termo) || semAcento(u.EMPREENDIMENTO).includes(termo) || semAcento(u.NUMERO_UNIDADE) === termo
        || u.VAGAS.split(', ').some((v) => semAcento(v) === termo));
  }
  function vagaPassa(v, termo) {
    const s = filtros.dono.value;
    return naObra(v) && (s === 'INATIVAS' ? !v.ATIVO : v.ATIVO && (s === 'ATIVAS' || (s === 'LIVRES') === !v.ID_UNIDADE))
      && (!termo || semAcento(v.NUMERO) === termo || [v.UNIDADE, v.LOCAL_VAGA, v.EMPREENDIMENTO].some((t) => semAcento(t).includes(termo)));
  }
  function filtrar() {
    sessionStorage.setItem(CHAVE_FILTROS, JSON.stringify(Object.fromEntries(Object.entries(filtros).map(([k, el]) => [k, el.value]))));
    const termo = semAcento(filtros.busca.value.trim());
    visiveis = aba === 'vagas' ? vagas.filter((v) => vagaPassa(v, termo)) : unidades.filter((u) => unidadePassa(u, termo));
    $('botao-incluir').href = '/imob/unidade.html' + (filtros.obra.value ? '?obra=' + encodeURIComponent(filtros.obra.value) : '');
    if (aba === 'vagas') desenharVagas(); else desenharUnidades();
  }

  // ---------- Listas ----------
  function vazia(corpo, colunas, texto) {
    const td = Util.el('td', 'vazio', texto);
    td.colSpan = colunas;
    const tr = Util.el('tr');
    tr.append(td);
    corpo.append(tr);
  }
  function obraDa(x) {
    const td = Util.el('td', null, x.EMPREENDIMENTO);
    if (x.BLOCO) td.append(Util.el('div', 'subtitulo', x.BLOCO));
    return td;
  }
  function desenharUnidades() {
    const corpo = $('linhas');
    corpo.replaceChildren();
    if (!visiveis.length) vazia(corpo, 9, unidades.length ? 'Nenhuma unidade encontrada com esses filtros.' : 'Nenhuma unidade cadastrada ainda. Use + Incluir várias para cadastrar um prédio de uma vez.');
    for (const u of visiveis) {
      const tr = Util.el('tr', 'clicavel');
      tr.tabIndex = 0;
      const abrir = () => { location.href = ficha(u.ID_UNIDADE); };
      tr.addEventListener('click', abrir);
      tr.addEventListener('keydown', (e) => { if (e.key === 'Enter') abrir(); });
      const nome = Util.el('td', 'forte');
      const link = Util.el('a', null, u.NOME);
      link.href = ficha(u.ID_UNIDADE);
      nome.append(link);
      if (u.NUMERO_UNIDADE) nome.append(Util.el('div', 'subtitulo', 'Unidade ' + u.NUMERO_UNIDADE));
      const sit = Util.el('td');
      sit.append(Util.el('span', 'situacao ' + (u.ATIVO ? CORES[u.SITUACAO] || 'situacao-inativo' : 'situacao-inativo'), nomeSituacao(u)));
      tr.append(nome, obraDa(u), Util.el('td', null, u.PAVIMENTO_NOME), sit, Util.el('td', 'numero', u.DORMITORIOS === null ? '' : String(u.DORMITORIOS)),
        Util.el('td', 'numero', ImobJanelas.formatar(u.AREA_PRIVATIVA)), Util.el('td', 'numero', ImobJanelas.formatar(u.AREA_TOTAL)),
        Util.el('td', 'numero', ImobJanelas.formatar(u.FRACAO_IDEAL, 6)), Util.el('td', null, u.VAGAS));
      corpo.append(tr);
    }
    const porSituacao = Object.keys(Rotulos.unidadeSituacao).map((s) => [visiveis.filter((u) => u.ATIVO && u.SITUACAO === s).length, Rotulos.unidadeSituacao[s].toLowerCase()]);
    const fracao = visiveis.reduce((t, u) => t + (u.FRACAO_IDEAL || 0), 0);
    $('contagem').textContent = [quantas(visiveis.length, 'unidade', 'unidades'), ...porSituacao.filter(([q]) => q).map(([q, t]) => t + ': ' + q),
      filtros.obra.value && fracao ? 'frações somam ' + ImobJanelas.formatar(Math.round(fracao * 1e6) / 1e6, 4) + '%' : ''].filter(Boolean).join(' · ');
  }
  function desenharVagas() {
    const corpo = $('linhas-vagas');
    corpo.replaceChildren();
    if (!visiveis.length) vazia(corpo, 7, vagas.length ? 'Nenhuma vaga encontrada com esses filtros.' : 'Nenhuma vaga cadastrada ainda.');
    for (const v of visiveis) {
      const dono = Util.el('td');
      if (v.ID_UNIDADE) {
        const link = Util.el('a', null, v.UNIDADE);
        link.href = ficha(v.ID_UNIDADE) + '#vagas';
        dono.append(link);
      } else dono.append(Util.el('span', 'situacao ' + (v.ATIVO ? 'situacao-ativo' : 'situacao-inativo'), v.ATIVO ? 'Livre' : 'Desativada'));
      const barra = Util.el('div', 'acoes-linha');
      const por = (texto, dica, acao) => {
        const b = ImobJanelas.botao(texto, dica, 'botao-pequeno', async () => { if (await acao()) await carregar(); });
        b.setAttribute('aria-label', texto + ' a vaga ' + v.NUMERO);
        barra.append(b);
      };
      if (acoes.has('ALTERAR')) por('Alterar', 'Muda os dados da vaga, liga a uma unidade ou deixa livre.', () => janelaVaga(v));
      if (acoes.has('DESATIVAR')) {
        if (!v.ATIVO) por('Reativar', 'Volta a vaga para as escolhas.', () => ImobJanelas.situacaoVaga(v, true));
        else if (!v.ID_UNIDADE) por('Desativar', 'Tira a vaga das escolhas. Só vaga livre.', () => ImobJanelas.situacaoVaga(v, false));
      }
      if (acoes.has('EXCLUIR') && !v.ID_UNIDADE) por('Excluir', 'Manda a vaga para a lixeira. Só vaga livre.', () => ImobJanelas.excluirVaga(v));
      const td = Util.el('td');
      td.append(barra);
      const tr = Util.el('tr');
      tr.append(Util.el('td', 'forte', v.NUMERO), obraDa(v), Util.el('td', null, v.LOCAL_VAGA), Util.el('td', null, v.COBERTA ? 'Coberta' : 'Descoberta'),
        Util.el('td', 'numero', ImobJanelas.formatar(v.AREA)), dono, td);
      corpo.append(tr);
    }
    const livres = visiveis.filter((v) => v.ATIVO && !v.ID_UNIDADE).length;
    $('contagem').textContent = quantas(visiveis.length, 'vaga', 'vagas') + (livres ? ' · ' + quantas(livres, 'livre', 'livres') : '');
  }

  // ---------- Vaga e inclusão de várias ----------
  async function janelaVaga(v) {
    const obra = v ? obras.find((o) => o.ID_EMPREENDIMENTO === v.ID_EMPREENDIMENTO) : obraAtual();
    if (!obra) { await Mensagens.alerta('Escolha o empreendimento no filtro para incluir a vaga nele.', 'ATENCAO', { foco: filtros.obra }); return false; }
    const r = await Api.get('/api/imob/empreendimentos/' + obra.ID_EMPREENDIMENTO + '/blocos');
    if (!(await Mensagens.tratar(r))) return false;
    return ImobJanelas.vaga({ vaga: v, obra, blocos: r.dados || [], unidades: unidades.filter((u) => u.ID_EMPREENDIMENTO === obra.ID_EMPREENDIMENTO) });
  }
  $('botao-incluir-vaga').addEventListener('click', async () => { if (await janelaVaga(null)) await carregar(); });
  $('botao-lote').addEventListener('click', async () => {
    if (await ImobJanelas.lote(aba === 'vagas' ? 'VAGA' : 'UNIDADE', { obras, idObra: filtros.obra.value })) await carregar();
  });
  $('botao-planilha').addEventListener('click', async () => {
    if (await ImobPlanilha.abrir({ obras, idObra: filtros.obra.value, podeBaixar: acoes.has('EXPORTAR') })) await carregar();
  });

  // ---------- Abas ----------
  const abas = [$('aba-unidades'), $('aba-vagas')];
  function abrirAba(nova) {
    aba = nova;
    const deVagas = aba === 'vagas';
    for (const a of abas) {
      const ativa = a.id === 'aba-' + aba;
      a.setAttribute('aria-selected', ativa ? 'true' : 'false');
      a.tabIndex = ativa ? 0 : -1;
      $(a.getAttribute('aria-controls')).hidden = !ativa;
    }
    $('campo-tipo').hidden = $('campo-situacao').hidden = deVagas;
    $('campo-dono').hidden = !deVagas;
    $('dica-lista').hidden = deVagas;
    $('botao-incluir').hidden = deVagas || !acoes.has('INCLUIR');
    $('botao-incluir-vaga').hidden = !deVagas || !acoes.has('INCLUIR');
    history.replaceState(null, '', location.pathname + location.search + (deVagas ? '#vagas' : ''));
    filtrar();
  }
  abas.forEach((a, i) => {
    a.addEventListener('click', () => abrirAba(a.id.replace('aba-', '')));
    a.addEventListener('keydown', (e) => {
      if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
      abas[1 - i].focus();
      abrirAba(abas[1 - i].id.replace('aba-', ''));
    });
  });

  // ---------- Carga ----------
  async function carregar() {
    $('contagem').textContent = 'Buscando…';
    const [o, u, v] = await Promise.all([Api.get('/api/imob/empreendimentos'), Api.get('/api/imob/unidades'), Api.get('/api/imob/vagas')]);
    for (const r of [o, u, v]) if (!(await Mensagens.tratar(r, { foco: filtros.busca }))) { $('contagem').textContent = ''; return; }
    [obras, unidades, vagas] = [o.dados || [], u.dados || [], v.dados || []];
    const escolhida = filtros.obra.options.length > 1 ? filtros.obra.value : salvos.obra || '';
    const blocoEscolhido = filtros.bloco.options.length > 1 ? filtros.bloco.value : salvos.bloco || '';
    filtros.obra.replaceChildren(new Option('Todos', ''), ...obras.map((x) => new Option(x.NOME + (x.ATIVO ? '' : ' (desativado)'), x.ID_EMPREENDIMENTO)));
    filtros.obra.value = obras.some((x) => String(x.ID_EMPREENDIMENTO) === escolhida) ? escolhida : '';
    montarBlocos(blocoEscolhido);
    filtrar();
  }

  const opcoesSaida = {
    idEmpresa: () => (obraAtual() || {}).ID_EMPRESA,
    tipos: null
  };
  Saidas.ligarExportar($('botao-exportar'), acoes, () => {
    if (aba === 'vagas') {
      opcoesSaida.tipos = ['texto', 'texto', 'texto', 'texto', 'texto', 'numero', 'texto', 'texto'];
      Util.exportarCsv('Vagas', ['Vaga', 'Empreendimento', 'Bloco', 'Local', 'Tipo', 'Área (m²)', 'Unidade', 'Situação'],
        visiveis.map((v) => [v.NUMERO, v.EMPREENDIMENTO, v.BLOCO, v.LOCAL_VAGA, v.COBERTA ? 'Coberta' : 'Descoberta', v.AREA, v.UNIDADE, !v.ATIVO ? 'Desativada' : v.ID_UNIDADE ? 'Com unidade' : 'Livre']));
      return;
    }
    opcoesSaida.tipos = ['texto', 'texto', 'texto', 'texto', 'texto', 'texto', 'texto', 'numero', 'numero', 'numero', 'numero', 'texto'];
    Util.exportarCsv('Unidades', ['Unidade', 'Nº no registro', 'Empreendimento', 'Bloco', 'Pavimento', 'Tipo', 'Situação', 'Dormitórios', 'Privativa (m²)', 'Total (m²)', 'Fração (%)', 'Vagas'],
      visiveis.map((u) => [u.NOME, u.NUMERO_UNIDADE, u.EMPREENDIMENTO, u.BLOCO, u.PAVIMENTO_NOME, Rotulos.de('unidadeTipo', u.TIPO), nomeSituacao(u), u.DORMITORIOS, u.AREA_PRIVATIVA, u.AREA_TOTAL, u.FRACAO_IDEAL, u.VAGAS]));
  }, opcoesSaida);

  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); filtrar(); });
  filtros.busca.addEventListener('input', Util.atrasar(filtrar, 200));
  filtros.obra.addEventListener('change', () => { montarBlocos(''); filtrar(); });
  for (const s of ['bloco', 'tipo', 'situacao', 'dono']) filtros[s].addEventListener('change', filtrar);

  await carregar();
  abrirAba(location.hash === '#vagas' ? 'vagas' : 'unidades');
  filtros.busca.focus();
});
