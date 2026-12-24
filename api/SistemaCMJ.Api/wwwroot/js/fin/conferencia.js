/* =============================================================================
   SistemaCMJ - js/fin/conferencia.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 24/12/2026 (P25b)
   Descrição : Tela Financeiro › Conferência diária (FIN_CONFERENCIA, FIN-0017):
               os casos que a rotina das 07:10 achou, separados pelo que foi
               conferido, com o que fazer. Clicar abre o lançamento ou a
               transferência em outra aba. Marcar e Ignorar (ALTERAR, com
               motivo) ou Reabrir; Conferir agora (EXECUTAR). Corrigido, o caso
               sai sozinho na conferência seguinte.
               Regras em FIN_Conferencia_Listar, _Situacao_Obter e _Gravar.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const podeAlterar = acoes.has('ALTERAR');
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const celula = (classe, texto) => Util.el('td', classe, texto);
  const URL_API = '/api/fin/conferencia';
  let casos = [];
  let quadro = {};
  let marcados = new Set();

  // ------------------------------------------------------------- busca
  let pedidoAtual = 0;
  async function carregar() {
    const pedido = ++pedidoAtual;
    const [r, s] = await Promise.all([Api.get(URL_API, { situacao: $('situacao').value }), Api.get(URL_API + '/situacao')]);
    if (pedido !== pedidoAtual) return;
    if (!(await Mensagens.tratar(r)) || !(await Mensagens.tratar(s))) return;
    casos = r.dados || [];
    quadro = s.dados || {};
    encher($('regra'), casos.map((c) => [c.REGRA, c.REGRA_NOME]), 'Tudo');
    encher($('empresa'), casos.filter((c) => c.ID_EMPRESA).map((c) => [String(c.ID_EMPRESA), c.EMPRESA]), 'Todas');
    desenhar();
  }

  function encher(select, pares, todos) {
    const atual = select.value;
    const mapa = new Map(pares);
    select.replaceChildren(new Option(todos, ''));
    for (const [v, n] of mapa) select.append(new Option(n, v));
    select.value = mapa.has(atual) ? atual : '';
  }

  // ------------------------------------------------------------- desenho
  function visiveis() {
    const termo = semAcento($('busca').value.trim());
    return casos.filter((c) => (!$('regra').value || c.REGRA === $('regra').value) && (!$('empresa').value || String(c.ID_EMPRESA) === $('empresa').value)
      && (!termo || semAcento([c.DESCRICAO, c.EMPRESA, c.REGRA_NOME, Util.moeda(c.VALOR), Util.data(c.DATA)].join(' ')).includes(termo)));
  }

  function grupo(c, qtd) {
    const tr = Util.el('tr', 'linha-grupo');
    const td = Util.el('td');
    td.colSpan = 6;
    const topo = Util.el('div', 'conferencia-regra');
    topo.append(Util.el('span', 'situacao ' + (c.GRAVIDADE === 'ERRO' ? 'situacao-revisar' : 'situacao-pendente'), c.GRAVIDADE === 'ERRO' ? 'Erro' : 'Conferir'),
      Util.el('span', 'forte', c.REGRA_NOME + ' (' + qtd + ')'));
    const numero = Util.el('span');
    numero.dataset.parametro = c.PARAMETRO;
    topo.append(numero);
    td.append(topo, Util.el('div', 'subtitulo', c.ORIENTACAO));
    tr.append(td);
    return tr;
  }

  function quando(c) {
    const td = Util.el('td');
    if (c.SITUACAO === 'IGNORADO') td.append(Util.el('div', null, Util.dataHora(c.DT_IGNORADO) + ', ' + c.USUARIO_IGNORADO), Util.el('span', 'sub', c.MOTIVO_IGNORADO));
    else if (c.SITUACAO === 'RESOLVIDO') td.append(Util.el('div', null, Util.dataHora(c.DT_RESOLVIDO)), Util.el('span', 'sub', c.RESOLUCAO));
    else td.append(Util.el('div', null, Util.dataHora(c.DT_ACHADO)));
    return td;
  }

  function linha(c) {
    const tr = Util.el('tr');
    tr.dataset.id = c.ID_CONFERENCIA_CASO;
    const tdMarca = Util.el('td', 'col-marcar');
    const m = document.createElement('input');
    m.type = 'checkbox';
    m.dataset.id = c.ID_CONFERENCIA_CASO;
    m.setAttribute('aria-label', 'Marcar: ' + c.DESCRICAO);
    m.addEventListener('change', () => {
      if (m.checked) marcados.add(c.ID_CONFERENCIA_CASO); else marcados.delete(c.ID_CONFERENCIA_CASO);
      tr.classList.toggle('linha-marcada', m.checked);
      contarMarcados();
    });
    tdMarca.append(m);
    const caso = Util.el('td', 'conferencia-caso');
    const a = Util.el('a', null, c.DESCRICAO);
    a.href = '/' + c.LINK;
    a.target = '_blank';
    a.rel = 'noopener';
    a.dataset.dica = 'Abre em outra aba, para conferir e corrigir.';
    caso.append(a);
    tr.append(tdMarca, caso, celula(null, c.EMPRESA), celula('col-data', Util.data(c.DATA)), celula('numero', c.VALOR === null ? '' : Util.moeda(c.VALOR)), quando(c));
    return tr;
  }

  function desenhar() {
    marcados = new Set();
    const sit = $('situacao').value;
    const lista = visiveis();
    $('tabela-conferencia').classList.toggle('sem-marcar', !podeAlterar || sit === 'RESOLVIDO');
    $('titulo-quando').textContent = sit === 'IGNORADO' ? 'Ignorado em' : sit === 'RESOLVIDO' ? 'Resolvido em' : 'Achado em';
    const corpo = $('linhas');
    corpo.replaceChildren();
    const grupos = new Map();
    for (const c of lista) grupos.set(c.REGRA, [...(grupos.get(c.REGRA) || []), c]);
    for (const g of grupos.values()) corpo.append(grupo(g[0], g.length), ...g.map(linha));
    if (!lista.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', casos.length ? 'Nenhum caso com esses filtros.' : sit === 'ABERTO' ? (quadro.DT_RODADA ? 'Nada para conferir.' : 'A conferência ainda não rodou.')
        : sit === 'IGNORADO' ? 'Nenhum caso ignorado.' : 'Nenhum caso resolvido.');
      td.colSpan = 6;
      tr.append(td);
      corpo.append(tr);
    }
    const total = casos.length ? Number(casos[0].QTD_TOTAL) : 0;
    $('contagem').textContent = lista.length === casos.length ? casos.length + ' caso(s)' + (total > casos.length ? ' de ' + total : '') : lista.length + ' de ' + casos.length + ' caso(s)';
    $('legenda').textContent = quadro.DT_RODADA ? 'Última conferência: ' + Util.dataHora(quadro.DT_RODADA) + (quadro.ORIGEM === 'MANUAL' ? ', por ' + quadro.USUARIO : '') : '';
    const avisos = [];
    if (!quadro.ROTINA_LIGADA) avisos.push('A conferência automática das 07:10 está desligada: use Conferir agora.');
    if (quadro.REGRAS_DESLIGADAS) avisos.push('Desligado nos parâmetros: ' + quadro.REGRAS_DESLIGADAS + '.');
    $('aviso-conferencia').textContent = avisos.join(' ');
    $('aviso-conferencia').hidden = !avisos.length;
    contarMarcados();
  }

  // ------------------------------------------------------------- marcados
  const caixas = () => [...$('linhas').querySelectorAll('.col-marcar input')];
  function contarMarcados() {
    const n = marcados.size;
    const todos = caixas().length;
    const t = $('marcar-todos');
    t.disabled = !todos;
    t.checked = n > 0 && n === todos;
    t.indeterminate = n > 0 && n < todos;
    $('barra-marcadas').hidden = !n;
    $('marcadas-texto').textContent = n === 1 ? '1 caso marcado' : n + ' casos marcados';
    $('marcadas-ignorar').hidden = $('situacao').value !== 'ABERTO';
    $('marcadas-reabrir').hidden = $('situacao').value !== 'IGNORADO';
  }
  function marcarTodos(sim) {
    for (const m of caixas()) if (m.checked !== sim) { m.checked = sim; m.dispatchEvent(new Event('change')); }
  }

  async function gravar(acao, motivo) {
    const r = await Api.post(URL_API, { acao, ids: [...marcados], motivo });
    if (!(await Mensagens.tratar(r))) return;
    await Mensagens.concluido(r.mensagem);
    await carregar();
  }
  async function ignorar() {
    const n = marcados.size;
    const motivo = await Mensagens.pedirTexto(n === 1 ? 'Ignorar o caso?' : 'Ignorar ' + n + ' casos?', 'Use quando está certo assim. ' + (n === 1 ? 'Ele não volta' : 'Eles não voltam') + ' para a lista nem para o e-mail, a não ser que a data ou o valor mude.',
      { rotulo: 'Por que está certo', botao: 'Ignorar', obrigatorio: true, minimo: 5, tipo: 'textarea', dica: 'Fica guardado no caso.' });
    if (motivo !== null) await gravar('IGNORAR', motivo);
  }
  async function reabrir() {
    if (await Mensagens.confirmar('Reabrir?', marcados.size === 1 ? 'O caso volta para a lista dos que faltam conferir.' : marcados.size + ' casos voltam para a lista dos que faltam conferir.', 'Reabrir')) await gravar('REABRIR');
  }

  async function conferirAgora() {
    const b = $('botao-conferir');
    b.disabled = true;
    b.textContent = 'Conferindo…';
    const r = await Api.post(URL_API, { acao: 'CONFERIR' });
    b.disabled = false;
    b.textContent = 'Conferir agora';
    if (!(await Mensagens.tratar(r))) return;
    await Mensagens.concluido(r.mensagem);
    $('situacao').value = 'ABERTO';
    await carregar();
  }

  // ------------------------------------------------------------- saídas
  Saidas.ligar($('botao-saidas'), acoes, () => {
    const texto = (id) => $(id).selectedOptions[0].textContent;
    const filtros = [{ rotulo: 'Situação', valor: texto('situacao') }];
    if ($('regra').value) filtros.push({ rotulo: 'O que foi conferido', valor: texto('regra') });
    if ($('empresa').value) filtros.push({ rotulo: 'Empresa', valor: texto('empresa') });
    if ($('busca').value.trim()) filtros.push({ rotulo: 'Procurar', valor: $('busca').value.trim() });
    return {
      titulo: 'Conferência diária dos lançamentos', subtitulo: texto('situacao'), arquivo: 'Conferencia_diaria', orientacao: 'PAISAGEM', filtros,
      colunas: [{ titulo: 'O que conferir', tipo: 'texto', largura: 32 }, { titulo: 'Caso', tipo: 'texto', largura: 60 }, { titulo: 'Empresa', tipo: 'texto', largura: 22 },
        { titulo: 'Data', tipo: 'data', largura: 11 }, { titulo: 'Valor', tipo: 'moeda', largura: 14 }, { titulo: 'Motivo ou resolução', tipo: 'texto', largura: 28 }],
      linhas: visiveis().map((c) => [c.REGRA_NOME, c.DESCRICAO, c.EMPRESA, Util.dataIso(c.DATA), c.VALOR, c.MOTIVO_IGNORADO || c.RESOLUCAO || ''])
    };
  });

  // ------------------------------------------------------------- eventos
  $('botao-conferir').hidden = !acoes.has('EXECUTAR');
  $('botao-conferir').addEventListener('click', conferirAgora);
  $('situacao').addEventListener('change', carregar);
  $('regra').addEventListener('change', desenhar);
  $('empresa').addEventListener('change', desenhar);
  $('busca').addEventListener('input', Util.atrasar(desenhar));
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
  $('marcar-todos').addEventListener('change', () => marcarTodos($('marcar-todos').checked));
  $('marcadas-limpar').addEventListener('click', () => marcarTodos(false));
  $('marcadas-ignorar').addEventListener('click', ignorar);
  $('marcadas-reabrir').addEventListener('click', reabrir);
  await carregar();
});
