/* =============================================================================
   SistemaCMJ - js/banco/conciliacao.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 02/12/2026 (etapa 04i3b)
   Descrição : Tela Bancos › Conciliação (BANCO_CONCILIACAO), parte de consulta.
               Escolha da conta e do período; resumo (GET /api/banco/conciliacao/resumo:
               saldo do banco no último arquivo × saldo do sistema, extrato pendente,
               movimentos sem conciliar, aviso de conta que não concilia ou atrasada);
               linhas do extrato (GET /api/banco/conciliacao/linhas) por situação,
               procurar, detalhe com até 5 sugestões ou os movimentos ligados, exportar.
               04i3c: importar o OFX (prévia, avisos, gravação) e a conciliação
               automática (prévia e gravação). Ações nas linhas: 04i3d.
               Endereço: ?conta=ID[&de=aaaa-mm-dd&ate=aaaa-mm-dd].
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const CHAVE = 'cmj_filtros_conciliacao';
  let resumo = null;
  let linhas = [];
  let situacao = 'PENDENTE';
  let aberta = null; // ID_EXTRATO_LINHA com o detalhe aberto

  $('exportar').hidden = !acoes.has('EXPORTAR');
  $('link-extrato').hidden = !Layout.acoesDe('banco/extrato.html').has('VER');

  // ------------------------------------------------------------ datas e filtros
  const iso = (d) => d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  function periodo(tipo) {
    const d = new Date();
    if (tipo === 'anterior') return { de: iso(new Date(d.getFullYear(), d.getMonth() - 1, 1)), ate: iso(new Date(d.getFullYear(), d.getMonth(), 0)) };
    if (tipo === '90') { const ini = new Date(d); ini.setDate(ini.getDate() - 89); return { de: iso(ini), ate: iso(d) }; }
    return { de: iso(new Date(d.getFullYear(), d.getMonth(), 1)), ate: iso(d) };
  }

  let salvos = {};
  try { salvos = JSON.parse(sessionStorage.getItem(CHAVE) || '{}'); } catch { salvos = {}; }
  const guardar = () => {
    try {
      sessionStorage.setItem(CHAVE, JSON.stringify({ conta: seletor.valor(), de: $('de').value, ate: $('ate').value, situacao }));
    } catch { /* sem armazenamento: só não lembra os filtros */ }
  };

  const seletor = Seletor.criar($('seletor-conta'), { tipo: 'CONTA', rotulo: 'Conta a conciliar', aoMudar: () => carregar() });

  // ------------------------------------------------------------ resumo
  const classeValor = (v) => 'contador-valor' + (Number(v) < 0 ? ' valor-negativo' : '');
  function valor(id, v) {
    $(id).textContent = v === null || v === undefined ? '–' : Util.moeda(v);
    $(id).className = classeValor(v);
  }

  function desenharResumo() {
    const aviso = $('aviso-conta');
    if (!resumo) { $('resumo').hidden = true; aviso.hidden = true; $('resumo-arquivo').textContent = ''; return; }
    $('resumo').hidden = false;
    $('rotulo-banco').textContent = resumo.DT_SALDO_BANCO ? 'Saldo do banco em ' + Util.data(resumo.DT_SALDO_BANCO) : 'Saldo do banco';
    valor('valor-banco', resumo.SALDO_BANCO);
    valor('valor-sistema', resumo.SALDO_SISTEMA);
    valor('valor-diferenca', resumo.DIFERENCA_SALDO);
    $('valor-diferenca').dataset.dica = 'Saldo do banco menos o do sistema no mesmo dia. Zero quer dizer que tudo bate.';
    $('valor-pendente').textContent = resumo.QTD_PENDENTES + (resumo.QTD_PENDENTES === 1 ? ' linha · ' : ' linhas · ') + Util.moeda(resumo.TOTAL_PENDENTE);
    $('valor-movimentos').textContent = resumo.QTD_MOV_SEM_CONCILIAR + ' · ' + Util.moeda(resumo.TOTAL_MOV_SEM_CONCILIAR);
    $('valor-movimentos').dataset.dica = 'Movimentos da conta no sistema que ainda não foram ligados a nenhuma linha do extrato.'
      + (resumo.DT_PRIMEIRO_SEM_CONCILIAR ? ' O mais antigo é de ' + Util.data(resumo.DT_PRIMEIRO_SEM_CONCILIAR) + '.' : '');

    const textos = [];
    if (!resumo.CONCILIA) textos.push('Esta conta está marcada para não conciliar (ficha da conta). Dá para ver e importar o extrato, mas ela não entra no aviso de atraso.');
    if (resumo.ATRASADA) textos.push('Conciliação atrasada: há item sem conciliar desde ' + Util.data(resumo.DT_PRIMEIRO_SEM_CONCILIAR) + ' (prazo de ' + resumo.ATRASO_DIAS + ' dias no parâmetro BANCO_CONCILIA_ATRASO_DIAS).');
    if (!resumo.ID_ULTIMO_ARQUIVO) textos.push('Nenhum extrato importado nesta conta ainda.');
    aviso.textContent = textos.join(' ');
    aviso.hidden = textos.length === 0;

    $('resumo-arquivo').textContent = resumo.ID_ULTIMO_ARQUIVO
      ? 'Último extrato: ' + resumo.ULTIMO_ARQUIVO + ' (até ' + Util.data(resumo.ULTIMO_ARQUIVO_ATE) + '), importado em ' + Util.dataHora(resumo.DT_ULTIMA_IMPORTACAO) + ' por ' + resumo.USUARIO_ULTIMA_IMPORTACAO
      : '';

    const qtd = { PENDENTE: resumo.QTD_PENDENTES, SUGESTAO: resumo.QTD_SUGESTAO, SEM_PAR: resumo.QTD_SEM_PAR, CONCILIADA: resumo.QTD_CONCILIADAS, IGNORADA: resumo.QTD_IGNORADAS };
    for (const b of $('situacoes').querySelectorAll('button')) {
      const s = b.querySelector('[data-qtd]');
      if (s) s.textContent = '(' + (qtd[b.dataset.situacao] ?? 0) + ')';
    }
  }

  // ------------------------------------------------------------ linhas
  function rotuloSituacao(l) {
    if (l.SITUACAO === 'CONCILIADA') return Util.el('span', 'etiqueta etiqueta-conciliado', 'Conciliada');
    if (l.SITUACAO === 'IGNORADA') {
      const e = Util.el('span', 'etiqueta etiqueta-estornado', 'Ignorada');
      if (l.MOTIVO) e.dataset.dica = 'Motivo: ' + l.MOTIVO + (l.USUARIO_SITUACAO ? ' (' + l.USUARIO_SITUACAO + ', ' + Util.dataHora(l.DT_SITUACAO) + ')' : '');
      return e;
    }
    if (l.QTD_SUGESTOES > 0) return Util.el('span', 'etiqueta etiqueta-pendencia', l.QTD_SUGESTOES === 1 ? '1 sugestão' : l.QTD_SUGESTOES + ' sugestões');
    if (l.ID_DEVOLUCAO_PAR) return Util.el('span', 'etiqueta etiqueta-pendencia', 'Devolução');
    return Util.el('span', 'etiqueta etiqueta-apaga', 'Sem par');
  }

  const lista = (texto) => { try { return JSON.parse(texto || '[]'); } catch { return []; } };
  const descMov = (m) => Util.data(m.data) + ' · ' + Util.moeda(m.valor) + ' · ' + (m.pessoa || m.historico || '') + (m.documento ? ' · ' + m.documento : '');

  function resumoSistema(l) {
    if (l.SITUACAO === 'CONCILIADA') {
      const ms = lista(l.MOVIMENTOS);
      return ms.length === 1 ? descMov(ms[0]) : ms.length + ' movimentos';
    }
    if (l.SITUACAO === 'PENDENTE') {
      const ss = lista(l.SUGESTOES);
      return ss.length ? descMov(ss[0]) : '';
    }
    return '';
  }

  function detalhe(l) {
    const tr = Util.el('tr', 'linha-detalhe');
    const td = Util.el('td');
    td.colSpan = 7;
    const itens = l.SITUACAO === 'CONCILIADA' ? lista(l.MOVIMENTOS) : lista(l.SUGESTOES);
    const titulo = l.SITUACAO === 'CONCILIADA' ? 'Movimentos ligados a esta linha' : 'Movimentos parecidos no sistema';
    td.append(Util.el('strong', null, itens.length ? titulo + ':' : (l.SITUACAO === 'PENDENTE' ? 'Nenhum movimento parecido no sistema.' : 'Sem movimentos ligados.')));
    const ul = Util.el('ul');
    for (const m of itens) {
      const li = Util.el('li');
      if (m.confianca) li.append(Util.el('span', 'etiqueta ' + (m.confianca === 'ALTA' ? 'etiqueta-conciliado' : 'etiqueta-pendencia'), m.confianca === 'ALTA' ? 'Alta' : 'Média'), ' ');
      li.append(descMov(m));
      if (m.dias) li.append(' · ' + m.dias + (m.dias === 1 ? ' dia de diferença' : ' dias de diferença'));
      if (m.docIgual) li.append(' · documento igual');
      if (m.idLancamento) {
        const a = Util.el('a', null, ' abrir lançamento');
        a.href = '/fin/lancamento.html?id=' + encodeURIComponent(m.idLancamento);
        li.append(' ·', a);
      }
      ul.append(li);
    }
    td.append(ul);
    if (l.FITID) td.append(Util.el('div', 'texto-apagado', 'Arquivo: ' + l.ARQUIVO + ' · identificação no banco: ' + l.FITID));
    tr.append(td);
    return tr;
  }

  function desenharLinhas() {
    const corpo = $('linhas');
    corpo.replaceChildren();
    if (!linhas.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', seletor.valor() ? 'Nenhuma linha nesta situação e período.' : 'Escolha a conta e o período.');
      td.colSpan = 7;
      tr.append(td);
      corpo.append(tr);
    }
    for (const l of linhas) {
      const tr = Util.el('tr', 'clicavel');
      tr.tabIndex = 0;
      const v = Number(l.VALOR);
      tr.append(
        Util.el('td', null, Util.data(l.DT_LANCAMENTO)),
        Util.el('td', null, l.HISTORICO || ''),
        Util.el('td', null, l.DOCUMENTO || ''),
        Util.el('td', 'numero', v > 0 ? Util.moeda(v) : ''),
        Util.el('td', 'numero valor-negativo', v < 0 ? Util.moeda(-v) : ''));
      const tdS = Util.el('td');
      tdS.append(rotuloSituacao(l));
      tr.append(tdS, Util.el('td', null, resumoSistema(l)));
      const alternar = () => { aberta = aberta === l.ID_EXTRATO_LINHA ? null : l.ID_EXTRATO_LINHA; desenharLinhas(); };
      tr.addEventListener('click', alternar);
      tr.addEventListener('keydown', (e) => { if (e.key === 'Enter') alternar(); });
      corpo.append(tr);
      if (aberta === l.ID_EXTRATO_LINHA) corpo.append(detalhe(l));
    }
    const ent = linhas.reduce((s, l) => s + Math.max(Number(l.VALOR), 0), 0);
    const sai = linhas.reduce((s, l) => s + Math.min(Number(l.VALOR), 0), 0);
    $('contagem').textContent = linhas.length ? linhas.length + (linhas.length === 1 ? ' linha' : ' linhas') + ' · entradas ' + Util.moeda(ent) + ' · saídas ' + Util.moeda(-sai) : '';
    for (const b of $('situacoes').querySelectorAll('button')) b.setAttribute('aria-pressed', b.dataset.situacao === situacao ? 'true' : 'false');
  }

  // ------------------------------------------------------------ carregar
  async function carregarLinhas() {
    const idConta = seletor.valor();
    if (!idConta) { linhas = []; desenharLinhas(); return; }
    $('contagem').textContent = 'Buscando…';
    const r = await Api.get('/api/banco/conciliacao/linhas', {
      idConta, de: $('de').value, ate: $('ate').value, situacao, procurar: $('procurar').value.trim()
    });
    if (!(await Mensagens.tratar(r))) { linhas = []; desenharLinhas(); return; }
    linhas = r.dados || [];
    desenharLinhas();
  }

  async function carregar() {
    guardar();
    aberta = null;
    const idConta = seletor.valor();
    const de = $('de').value, ate = $('ate').value;
    if (!idConta) { resumo = null; desenharResumo(); linhas = []; desenharLinhas(); return; }
    if (!de || !ate) { await Mensagens.alerta('Informe o período (De e Até).', 'ATENCAO', { foco: de ? $('ate') : $('de') }); return; }
    if (de > ate) { await Mensagens.alerta('A data "De" tem que ser antes da data "Até".', 'ATENCAO', { foco: $('de') }); return; }
    $('link-extrato').href = '/banco/extrato.html?conta=' + encodeURIComponent(idConta) + '&de=' + de + '&ate=' + ate;
    const r = await Api.get('/api/banco/conciliacao/resumo', { idConta, de, ate });
    resumo = (await Mensagens.tratar(r)) ? r.dados : null;
    desenharResumo();
    await carregarLinhas();
  }

  // ------------------------------------------------------------ importar (04i3c)
  $('importar').hidden = !acoes.has('IMPORTAR');
  $('automatica').hidden = !acoes.has('ALTERAR');
  $('importar').addEventListener('click', () => { $('arquivo').value = ''; $('arquivo').click(); });

  function formulario(arquivo, conferir, avisos) {
    const f = new FormData();
    f.append('arquivo', arquivo);
    if (seletor.valor()) f.append('idConta', seletor.valor());
    f.append('conferir', conferir ? '1' : '0');
    if (avisos.length) f.append('avisosConfirmados', avisos.join(','));
    return f;
  }

  $('arquivo').addEventListener('change', async () => {
    const arquivo = $('arquivo').files[0];
    if (!arquivo) return;
    $('importar').disabled = true;
    try {
      const p = await Api.enviarArquivo('/api/banco/conciliacao/importar', formulario(arquivo, true, []));
      const d = p.dados || {};
      const lista = Array.isArray(d.avisos) ? d.avisos : [];
      if (!p.sucesso && !lista.length) { await Mensagens.tratar(p); return; }
      const titulo = 'Importar ' + d.qtdNovas + (d.qtdNovas === 1 ? ' linha nova' : ' linhas novas') + ' na conta ' + d.contaDescricao + '?';
      let confirmados = [];
      if (lista.length) {
        const r = await Mensagens.avisos(lista, { titulo });
        if (!r) return;
        confirmados = r.confirmados;
      } else {
        const texto = 'Arquivo ' + arquivo.name + ': ' + d.qtdLinhas + ' linhas, ' + d.qtdRepetidas + ' já importadas antes.'
          + (d.saldoBanco !== null && d.saldoBanco !== undefined ? ' Saldo do banco em ' + Util.data(d.dtSaldo) + ': ' + Util.moeda(d.saldoBanco) + '.' : '');
        if (!(await Mensagens.confirmar(titulo, texto, 'Importar'))) return;
      }
      const g = await Api.enviarArquivo('/api/banco/conciliacao/importar', formulario(arquivo, false, confirmados));
      if (!(await Mensagens.tratar(g))) return;
      await Mensagens.concluido(g.mensagem || 'Extrato importado.');
      if (g.dados && g.dados.idConta && g.dados.idConta !== seletor.valor()) await seletor.definir(g.dados.idConta);
      await carregar();
    } finally {
      $('importar').disabled = false;
    }
  });

  $('automatica').addEventListener('click', async () => {
    const idConta = seletor.valor();
    if (!idConta) { await Mensagens.alerta('Escolha a conta.', 'ATENCAO'); return; }
    $('automatica').disabled = true;
    try {
      const p = await Api.post('/api/banco/conciliacao/automatica/conferir', { idConta });
      if (!(await Mensagens.tratar(p))) return;
      if (!p.dados || !p.dados.qtdConciliadas) { await Mensagens.alerta(p.mensagem || 'Nenhuma linha pode ser conciliada sozinha.', 'ATENCAO'); return; }
      if (!(await Mensagens.confirmar('Conciliar automaticamente?', p.mensagem, 'Conciliar'))) return;
      const g = await Api.post('/api/banco/conciliacao/automatica', { idConta });
      if (!(await Mensagens.tratar(g))) return;
      await Mensagens.concluido(g.mensagem || 'Conciliação feita.');
      await carregar();
    } finally {
      $('automatica').disabled = false;
    }
  });

  // ------------------------------------------------------------ eventos
  for (const b of document.querySelectorAll('[data-periodo]')) {
    b.addEventListener('click', () => { const p = periodo(b.dataset.periodo); $('de').value = p.de; $('ate').value = p.ate; carregar(); });
  }
  $('de').addEventListener('change', () => carregar());
  $('ate').addEventListener('change', () => carregar());
  for (const b of $('situacoes').querySelectorAll('button')) {
    b.addEventListener('click', () => { situacao = b.dataset.situacao; guardar(); aberta = null; carregarLinhas(); });
  }
  $('procurar').addEventListener('input', Util.atrasar(() => carregarLinhas(), 400));
  $('filtros-linhas').addEventListener('submit', (e) => { e.preventDefault(); carregarLinhas(); });
  $('filtros').addEventListener('submit', (e) => e.preventDefault());

  $('exportar').addEventListener('click', () => {
    const nome = (resumo && resumo.DESCRICAO) || 'conta';
    Util.exportarCsv('Conciliacao_' + nome.replace(/[^\w\-]+/g, '_'),
      ['Data', 'Histórico do banco', 'Documento', 'Valor', 'Situação', 'Motivo', 'No sistema', 'Arquivo', 'Identificação no banco'],
      linhas.map((l) => [Util.data(l.DT_LANCAMENTO), l.HISTORICO, l.DOCUMENTO, Util.moeda(l.VALOR), rotuloSituacao(l).textContent, l.MOTIVO || '', resumoSistema(l), l.ARQUIVO, l.FITID]));
  });

  // ------------------------------------------------------------ início
  const contaUrl = Number(Util.parametro('conta')) || null;
  const p = periodo('mes');
  $('de').value = Util.parametro('de') || (contaUrl ? p.de : salvos.de) || p.de;
  $('ate').value = Util.parametro('ate') || (contaUrl ? p.ate : salvos.ate) || p.ate;
  if (salvos.situacao) situacao = salvos.situacao;
  const contaInicial = contaUrl || salvos.conta;
  if (contaInicial) await seletor.definir(contaInicial);
  await carregar();
});
