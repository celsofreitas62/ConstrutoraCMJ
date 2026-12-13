/* =============================================================================
   SistemaCMJ - js/cad/indices.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 06/12/2026 (P33a3)
   Descrição : Cadastros › Índices de reajuste (CAD_INDICE), pedido da Renata
               de 06/12/2026: meses do índice (variação, número-índice, origem,
               acumulados no ano e em 12 meses), "Informar o mês" e "Corrigir"
               (variação → o sistema calcula o número; ou o número oficial da
               FGV), com prévia do número antes de gravar, histórico e Exportar.
               Regras e permissão em CAD_Indice_*.
               P02f3f (08/12/2026): "Configurar índice" (ALTERAR): casas do
               número-índice calculado, por índice (CAD_Indice_Gravar).
               P39d (13/12/2026): menu Saídas (imprimir, PDF, Excel, e-mail) no lugar do Exportar CSV.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const ORIGEM = { CALCULADO: 'Calculado pela variação', OFICIAL: 'Publicado (FGV)', INFORMADO: 'Tabela da CMJ' };
  const mesBr = (d) => (d ? String(d).substring(5, 7) + '/' + String(d).substring(0, 4) : '');
  const num = (v, casas) => (v === null || v === undefined ? '' : new Intl.NumberFormat('pt-BR', { minimumFractionDigits: casas, maximumFractionDigits: casas }).format(Number(v)));
  const perc = (v) => (v === null || v === undefined ? '' : num(v, 2) + '%');
  let indices = [];
  let linhas = [];

  $('botao-informar').hidden = !acoes.has('INCLUIR');
  $('botao-exportar').hidden = !acoes.has('EXPORTAR');
  $('botao-configurar').hidden = !acoes.has('ALTERAR');

  const atual = () => indices.find((i) => String(i.ID_INDICE) === $('indice').value) || indices[0] || {};

  async function carregarIndices() {
    const r = await Api.get('/api/cad/indices');
    if (!(await Mensagens.tratar(r))) return false;
    indices = r.dados || [];
    const antes = $('indice').value || Util.parametro('indice') || '';
    $('indice').replaceChildren();
    for (const i of indices) $('indice').append(new Option(i.CODIGO + ' – ' + i.NOME, String(i.ID_INDICE)));
    if (indices.some((i) => String(i.ID_INDICE) === antes)) $('indice').value = antes;
    return true;
  }

  async function carregar() {
    const ind = atual();
    if (!ind.ID_INDICE) return;
    $('contagem').textContent = 'Buscando…';
    const r = await Api.get('/api/cad/indices/valores', { idIndice: ind.ID_INDICE, meses: $('meses').value });
    if (!(await Mensagens.tratar(r))) { $('contagem').textContent = ''; return; }
    linhas = r.dados || [];
    desenhar(ind);
  }

  function desenhar(ind) {
    const casas = Number(ind.CASAS_CALCULO ?? 2);
    const corpo = $('linhas');
    corpo.replaceChildren();
    if (!linhas.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Nenhum mês cadastrado para este índice.');
      td.colSpan = 8;
      tr.append(td);
      corpo.append(tr);
    }
    for (const l of linhas) {
      const tr = Util.el('tr');
      const acoesTd = Util.el('td');
      if (acoes.has('ALTERAR')) {
        const b = Util.el('button', 'botao', 'Corrigir');
        b.type = 'button';
        b.dataset.dica = 'Corrige este mês (ex.: a FGV publicou o número oficial). Os meses seguintes calculados pela variação são refeitos sozinhos.';
        b.addEventListener('click', () => informar(l));
        acoesTd.append(b, ' ');
      }
      const h = Util.el('button', 'botao', 'Histórico');
      h.type = 'button';
      h.dataset.dica = 'Mostra quem gravou ou mudou este mês, e quando.';
      h.addEventListener('click', () => abrirHistorico(l));
      acoesTd.append(h);
      const origem = Util.el('td');
      origem.append(Util.el('span', 'situacao ' + (l.ORIGEM === 'CALCULADO' ? 'situacao-pendente' : 'situacao-ativo'), ORIGEM[l.ORIGEM] || l.ORIGEM));
      if (l.OBSERVACAO) origem.append(Util.el('div', 'subtitulo', l.OBSERVACAO));
      tr.append(Util.el('td', 'forte', mesBr(l.MES)), Util.el('td', 'numero', perc(l.VARIACAO_PERC)),
        Util.el('td', 'numero', num(l.NUMERO_INDICE, l.ORIGEM === 'OFICIAL' ? 4 : casas)), origem,
        Util.el('td', 'numero', perc(l.ACUMULADO_ANO)), Util.el('td', 'numero', perc(l.ACUMULADO_12M)),
        Util.el('td', null, (l.USUARIO || '') + ' – ' + Util.dataHora(l.DT_GRAVACAO)), acoesTd);
      corpo.append(tr);
    }
    $('contagem').textContent = linhas.length === 1 ? '1 mês' : linhas.length + ' meses';
    const ult = linhas[0];
    $('resumo').replaceChildren(
      Util.el('strong', null, ind.CODIGO || ''),
      Util.el('span', null, ult ? 'Último mês: ' + mesBr(ult.MES) + ' = ' + num(ult.NUMERO_INDICE, casas) : 'Sem meses cadastrados'),
      Util.el('span', null, ult ? 'Próximo a informar: ' + mesBr(ult.PROXIMO_MES) : ''),
      Util.el('span', null, 'Parcelas de venda neste índice: ' + (ind.QTD_PARCELAS ?? 0)),
      Util.el('span', null, 'Casas no cálculo: ' + casas));
  }

  // --------------------------------------------------------------- informar
  function informar(linha) {
    const ind = atual();
    const j = document.createElement('dialog');
    j.className = 'janela janela-larga';
    j.setAttribute('aria-label', 'Informar o índice do mês');
    const topo = Util.el('div', 'janela-topo');
    topo.append(Util.el('h2', null, (linha ? 'Corrigir ' : 'Informar ') + (ind.CODIGO || 'índice') + (linha ? ' de ' + mesBr(linha.MES) : ' do mês')));
    const form = Util.el('form');
    const grade = Util.el('div', 'grade');
    form.append(grade);
    const campo = (rotulo, dica, el) => { const lab = Util.el('label', 'campo s-2', rotulo); lab.dataset.dica = dica; lab.append(el); grade.append(lab); return el; };
    const mes = document.createElement('input');
    mes.type = 'month';
    mes.required = true;
    mes.value = (linha ? linha.MES : (linhas[0] && linhas[0].PROXIMO_MES) || ind.PROXIMO_MES || '').substring(0, 7);
    if (linha) mes.disabled = true;
    campo('Mês *', 'Mês do índice (o INCC-M de um mês sai entre os dias 26 e 28 dele).', mes);
    const variacao = document.createElement('input');
    variacao.inputMode = 'decimal';
    variacao.placeholder = 'Ex.: 0,30';
    variacao.value = linha && linha.VARIACAO_PERC !== null ? num(linha.VARIACAO_PERC, 2) : '';
    campo('Variação do mês (%)', 'A variação mensal publicada, em %. Com ela o sistema calcula o número-índice: (variação ÷ 100 + 1) × número-índice do mês anterior.', variacao);
    const numero = document.createElement('input');
    numero.inputMode = 'decimal';
    numero.placeholder = 'Só se a FGV já publicou';
    numero.value = linha && linha.ORIGEM === 'OFICIAL' ? num(linha.NUMERO_INDICE, 4) : '';
    campo('Número-índice oficial (opcional)', 'O número-índice publicado pela FGV (Dez/1992 = 1). Se preencher, ele vale no lugar do calculado.', numero);
    const obs = document.createElement('input');
    obs.maxLength = 400;
    obs.value = linha ? (linha.OBSERVACAO || '') : '';
    campo('Observação', 'Ex.: "publicado em 27/11/2026" (opcional).', obs);
    const msg = Util.el('div', 'aviso-faixa');
    msg.hidden = true;
    form.append(msg);
    const barra = Util.el('div', 'janela-botoes');
    const cancelar = Util.el('button', 'botao', 'Cancelar');
    cancelar.type = 'button';
    const ver = Util.el('button', 'botao', 'Ver o número');
    ver.type = 'button';
    ver.dataset.dica = 'Mostra o número-índice que vai ficar, sem gravar.';
    const gravar = Util.el('button', 'botao botao-principal', 'Gravar');
    gravar.type = 'submit';
    gravar.dataset.dica = 'Grava o mês (pede confirmação). Atalho: Ctrl+S.';
    barra.append(cancelar, ver, gravar);
    form.append(barra);
    j.append(topo, form);
    document.body.append(j);
    const fechar = () => { j.close(); j.remove(); };
    cancelar.addEventListener('click', fechar);
    j.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });

    const corpo = (somenteConferir) => {
      const v = variacao.value.trim() ? Util.lerMoeda(variacao.value) : null;
      const n = numero.value.trim() ? Util.lerMoeda(numero.value) : null;
      return { idIndice: ind.ID_INDICE, mes: mes.value, variacaoPerc: v, numeroIndice: n, observacao: obs.value, somenteConferir };
    };
    const conferir = async () => {
      const c = corpo(true);
      if (Number.isNaN(c.variacaoPerc) || Number.isNaN(c.numeroIndice)) { await Mensagens.alerta('Número inválido: use vírgula para os decimais (ex.: 0,30).', 'ATENCAO', { foco: variacao }); return null; }
      const r = await Api.post('/api/cad/indices/valores', c);
      if (!(await Mensagens.tratar(r, { foco: variacao }))) return null;
      msg.textContent = r.mensagem || '';
      msg.className = 'aviso-faixa faixa-ok';
      msg.hidden = !msg.textContent;
      return r;
    };
    ver.addEventListener('click', conferir);
    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      const p = await conferir();
      if (!p) return;
      const d = p.dados || {};
      const texto = 'Gravar ' + (ind.CODIGO || 'o índice') + ' de ' + mesBr(mes.value + '-01') + ' com o número-índice ' + num(d.NUMERO_INDICE, d.ORIGEM === 'OFICIAL' ? 4 : Number(ind.CASAS_CALCULO ?? 2))
        + (d.ORIGEM === 'OFICIAL' ? ' (publicado)' : ' (calculado pela variação)') + '?' + (linha ? ' Os meses seguintes calculados pela variação serão refeitos.' : '');
      if (!(await Mensagens.confirmar('Gravar o índice?', texto, 'Gravar'))) return;
      const r = await Api.post('/api/cad/indices/valores', corpo(false));
      if (!(await Mensagens.tratar(r))) return;
      fechar();
      await Mensagens.concluido(r.mensagem || 'Índice gravado.');
      await carregarIndices();
      await carregar();
    });
    j.addEventListener('keydown', (e) => { if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); gravar.click(); } });
    j.showModal();
    (linha ? variacao : mes).focus();
  }

  // ------------------------------------------------------- configurar índice
  function configurar() {
    const ind = atual();
    if (!ind.ID_INDICE) return;
    const j = document.createElement('dialog');
    j.className = 'janela';
    j.setAttribute('aria-label', 'Configurar ' + (ind.CODIGO || 'o índice'));
    const topo = Util.el('div', 'janela-topo');
    topo.append(Util.el('h2', null, 'Configurar ' + (ind.CODIGO || 'o índice')));
    const form = Util.el('form');
    const grade = Util.el('div', 'grade');
    form.append(grade);
    const casas = document.createElement('select');
    for (let n = 0; n <= 6; n++) casas.append(new Option(n + (n === 1 ? ' casa' : ' casas') + ' (ex.: ' + num(4531.8644, n) + ')', String(n)));
    casas.value = String(ind.CASAS_CALCULO ?? 4);
    const lab = Util.el('label', 'campo s-2', 'Casas no cálculo *');
    lab.dataset.dica = 'Casas decimais do número-índice que o sistema calcula pela variação do mês. Vale para os próximos meses calculados; os já gravados não mudam. O fator do reajuste tem o seu parâmetro (FIN_REAJUSTE_CASAS_FATOR).';
    lab.append(casas);
    grade.append(lab);
    const aviso = Util.el('div', 'aviso-faixa', 'Vale para os próximos meses calculados pela variação; os meses já gravados não mudam.');
    form.append(aviso);
    const barra = Util.el('div', 'janela-botoes');
    const cancelar = Util.el('button', 'botao', 'Cancelar');
    cancelar.type = 'button';
    const hist = Util.el('button', 'botao', 'Histórico');
    hist.type = 'button';
    hist.dataset.dica = 'Mostra quem mudou a configuração deste índice, e quando.';
    const gravar = Util.el('button', 'botao botao-principal', 'Gravar');
    gravar.type = 'submit';
    gravar.dataset.dica = 'Grava a configuração (pede confirmação). Atalho: Ctrl+S.';
    barra.append(cancelar, hist, gravar);
    form.append(barra);
    j.append(topo, form);
    document.body.append(j);
    const fechar = () => { j.close(); j.remove(); };
    cancelar.addEventListener('click', fechar);
    j.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    hist.addEventListener('click', () => {
      const area = Util.el('div');
      form.after(area);
      hist.disabled = true;
      Historico.criar(area, { item: 'CAD_INDICE', tabela: 'CAD.Indice', id: ind.ID_INDICE, nomeRegistro: 'Índice', podeDesfazer: false }).carregar();
    });
    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      const n = Number(casas.value);
      if (!(await Mensagens.confirmar('Gravar a configuração?', 'O ' + (ind.CODIGO || 'índice') + ' passa a calcular o número-índice com ' + n + (n === 1 ? ' casa' : ' casas') + '. Os meses já gravados não mudam.', 'Gravar'))) return;
      const r = await Api.post('/api/cad/indices/configuracao', { idIndice: ind.ID_INDICE, casasCalculo: n });
      if (!(await Mensagens.tratar(r, { foco: casas }))) return;
      fechar();
      await Mensagens.concluido(r.mensagem || 'Configuração gravada.');
      await carregarIndices();
      await carregar();
    });
    j.addEventListener('keydown', (e) => { if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); gravar.click(); } });
    j.showModal();
    casas.focus();
  }

  // --------------------------------------------------------------- histórico
  function abrirHistorico(l) {
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-larga';
    janela.setAttribute('aria-label', 'Histórico do índice de ' + mesBr(l.MES));
    const topo = Util.el('div', 'janela-topo');
    topo.append(Util.el('h2', null, 'Histórico: ' + (atual().CODIGO || '') + ' de ' + mesBr(l.MES)));
    const area = Util.el('div');
    const barra = Util.el('div', 'janela-botoes');
    const fechar = Util.el('button', 'botao botao-principal', 'Fechar');
    fechar.type = 'button';
    barra.append(fechar);
    janela.append(topo, area, barra);
    document.body.append(janela);
    janela.showModal();
    const sair = () => { janela.close(); janela.remove(); };
    fechar.addEventListener('click', sair);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); sair(); });
    const hist = Historico.criar(area, {
      item: 'CAD_INDICE', tabela: 'CAD.Indice_Valor', id: l.ID_INDICE_VALOR, nomeRegistro: 'Índice', podeDesfazer: acoes.has('DESFAZER'),
      aoDesfazer: async () => { sair(); await carregar(); }
    });
    hist.carregar();
  }

  // ------------------------------------------------------------------ eventos
  $('botao-informar').addEventListener('click', () => informar(null));
  $('botao-configurar').addEventListener('click', configurar);
  Saidas.ligarExportar($('botao-exportar'), acoes, () => {
    const ind = atual();
    Util.exportarCsv('Indice_' + (ind.CODIGO || ''), ['Mês', 'Variação do mês (%)', 'Número-índice', 'Origem', 'Acumulado no ano (%)', 'Acumulado 12 meses (%)', 'Observação'],
      linhas.map((l) => [mesBr(l.MES), num(l.VARIACAO_PERC, 2), num(l.NUMERO_INDICE, 4), ORIGEM[l.ORIGEM] || l.ORIGEM, num(l.ACUMULADO_ANO, 2), num(l.ACUMULADO_12M, 2), l.OBSERVACAO]));
  });
  $('indice').addEventListener('change', carregar);
  $('meses').addEventListener('change', carregar);
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });

  if (await carregarIndices()) await carregar();
});
