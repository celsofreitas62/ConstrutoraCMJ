/* =============================================================================
   SistemaCMJ - js/fin/livro-caixa.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 06/12/2026 (P33b4-1; P33b4-2: abas Resumo e Saldos de abertura)
   Descrição : Financeiro › Livro caixa contábil (FIN_LIVRO_CAIXA), pedido da
               Renata (P33b). Aba Livro: empresa e período (padrão: mês
               anterior), linhas com o saldo da empresa (ou da conta, com uma
               conta escolhida), saldo anterior e totais de cada empresa pelo
               resumo (fonte única), busca e "ocultar estornados" só escondem
               linhas (os saldos contam tudo), planilha .xlsx (EXPORTAR) e
               Imprimir (A4 deitado, sempre claro). Regras e permissão em
               FIN_Livro_*; o modo (INTEGRADOS ou REAL) vem do parâmetro
               FIN_LIVRO_MODO e só é mostrado.
               Aba Resumo: por conta, total da empresa e geral, com a
               conferência do saldo final com o do sistema e o do último OFX
               (diferença destacada). Aba Saldos de abertura: lista, incluir,
               alterar e excluir (ALTERAR), com o histórico da tabela.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { sessao, acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  const iso = (d) => d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  const MODOS = {
    INTEGRADOS: 'Modo INTEGRADOS (como o Access): só entram os lançamentos integrados à contabilidade, das contas e centros contábeis.',
    REAL: 'Modo REAL: entra tudo o que passou nas contas da empresa (o saldo bate com o saldo do sistema).'
  };
  let linhas = [];
  let resumo = [];
  let carregado = null; // filtros da última busca { idEmpresa, de, ate }
  let aberturas = null;  // carregadas ao abrir a aba
  let modoAtual = '';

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
    const deAbertura = aba.id === 'aba-aberturas';
    $('filtros').hidden = deAbertura;
    $('aviso-modo').hidden = deAbertura || !$('aviso-modo').textContent;
    if (deAbertura && !aberturas) carregarAberturas();
    history.replaceState(null, '', '#' + aba.id.substring(4));
  }
  abas.forEach((a) => a.addEventListener('click', () => abrirAba(a)));
  $('botao-abertura-incluir').hidden = !acoes.has('ALTERAR');

  $('botao-planilha').hidden = !acoes.has('EXPORTAR');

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

  // ------------------------------------------------------------- listas
  function encherEmpresas() {
    const atual = $('empresa').value;
    const nomes = new Map([...$('empresa').options].filter((o) => o.value).map((o) => [o.value, o.text]));
    for (const r of resumo) if (r.NIVEL === 'EMPRESA') nomes.set(String(r.ID_EMPRESA), r.EMPRESA);
    $('empresa').replaceChildren(new Option('Todas', ''));
    for (const [id, nome] of [...nomes].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'))) $('empresa').append(new Option(nome, id));
    $('empresa').value = atual;
  }
  function encherContas() {
    const atual = $('conta').value;
    const varias = new Set(resumo.filter((r) => r.NIVEL === 'EMPRESA').map((r) => r.ID_EMPRESA)).size > 1;
    const contas = new Map();
    for (const r of resumo) {
      if (r.NIVEL !== 'CONTA') continue;
      const id = String(r.ID_CONTA);
      if (!contas.has(id)) contas.set(id, (r.CONTA || '(saldo da empresa)') + (varias ? ' – ' + r.EMPRESA : ''));
    }
    $('conta').replaceChildren(new Option('Todas', ''));
    for (const [id, nome] of [...contas].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'))) $('conta').append(new Option(nome, id));
    $('conta').value = contas.has(atual) ? atual : '';
  }

  // ------------------------------------------------------------- busca
  async function carregar() {
    if (!$('de').value || !$('ate').value) {
      await Mensagens.alerta('Informe o período (De e Até).', 'ATENCAO', { foco: $('de').value ? $('ate') : $('de') });
      return;
    }
    const q = { idEmpresa: $('empresa').value || '', de: $('de').value, ate: $('ate').value };
    $('botao-mostrar').disabled = true;
    const [rL, rR] = await Promise.all([Api.get('/api/fin/livro-caixa', q), Api.get('/api/fin/livro-caixa/resumo', q)]);
    $('botao-mostrar').disabled = false;
    if (!(await Mensagens.tratar(rL, { foco: $('de') })) || !(await Mensagens.tratar(rR, { foco: $('de') }))) return;
    linhas = rL.dados || [];
    resumo = rR.dados || [];
    carregado = q;
    encherEmpresas();
    encherContas();
    const modo = (resumo[0] || linhas[0] || {}).MODO || '';
    modoAtual = modo || modoAtual;
    $('aviso-modo').textContent = MODOS[modo] || '';
    $('aviso-modo').hidden = !MODOS[modo] || abaAtiva().id === 'aba-aberturas';
    $('legenda-modo').textContent = modo ? 'Modo ' + modo : '';
    desenhar();
    desenharResumo();
  }

  // ------------------------------------------------------------- desenho
  const celula = (classe, texto) => Util.el('td', classe, texto);
  function linhaGrupo(texto, valor, classe) {
    const tr = Util.el('tr', classe);
    const td = celula('forte', texto);
    td.colSpan = 7;
    tr.append(td, celula('numero forte', valor === null ? '' : Util.moeda(valor)));
    return tr;
  }

  function desenhar() {
    const idConta = $('conta').value;
    const termo = semAcento($('busca').value.trim());
    const ocultar = $('ocultar-estornados').checked;
    const corpo = $('linhas');
    corpo.replaceChildren();
    $('titulo-saldo').textContent = idConta ? 'Saldo da conta' : 'Saldo da empresa';

    const empresas = resumo.filter((r) => r.NIVEL === 'EMPRESA').sort((a, b) => String(a.EMPRESA).localeCompare(String(b.EMPRESA), 'pt-BR'));
    // empresa com linha e sem resumo (não deveria acontecer): entra também
    for (const l of linhas) if (!empresas.some((e) => e.ID_EMPRESA === l.ID_EMPRESA)) empresas.push({ ID_EMPRESA: l.ID_EMPRESA, EMPRESA: l.EMPRESA });

    let mostradas = 0, entradas = 0, saidas = 0;
    for (const emp of empresas) {
      const base = idConta ? resumo.find((r) => r.NIVEL === 'CONTA' && r.ID_EMPRESA === emp.ID_EMPRESA && String(r.ID_CONTA) === idConta) : emp;
      if (idConta && !base) continue;
      const doGrupo = linhas.filter((l) => l.ID_EMPRESA === emp.ID_EMPRESA && (!idConta || String(l.ID_CONTA) === idConta));
      const visiveis = doGrupo.filter((l) => (!ocultar || !l.ESTORNADO)
        && (!termo || semAcento(l.HISTORICO).includes(termo) || semAcento(l.DOCUMENTO).includes(termo) || semAcento(l.PARCEIRO).includes(termo)));

      corpo.append(linhaGrupo(emp.EMPRESA + (idConta ? ' – ' + (base.CONTA || '') : '') + ' · saldo anterior em ' + Util.data(carregado.de + 'T00:00:00'),
        base.SALDO_ANTERIOR ?? 0, 'linha-grupo'));

      for (const l of visiveis) {
        const tr = Util.el('tr', (l.ESTORNADO ? 'linha-estornada ' : '') + (l.ORIGEM === 'ABERTURA' ? 'linha-saldo ' : '') + (l.CONTA_SALDO === false || l.CONTA_SALDO === 0 ? 'linha-fora-saldo' : ''));
        const doc = celula(null, l.DOCUMENTO || '');
        if (l.PARCELA) doc.append(Util.el('span', 'sub', 'Parcela ' + l.PARCELA));
        const hist = Util.el('td');
        if (l.ID_LANCAMENTO && /^[PR]$/.test(l.TIPO_LANCAMENTO || '')) {
          const a = Util.el('a', null, l.HISTORICO || '(sem histórico)');
          a.href = '/fin/lancamento.html?tipo=' + l.TIPO_LANCAMENTO + '&id=' + encodeURIComponent(l.ID_LANCAMENTO);
          a.dataset.dica = 'Abre o lançamento.';
          hist.append(a);
        } else {
          hist.append(Util.el('span', null, l.ORIGEM === 'ABERTURA' ? 'Saldo de abertura' + (l.HISTORICO ? ' – ' + l.HISTORICO : '') : (l.HISTORICO || '')));
        }
        const extra = [l.PLANO, l.CENTRO, l.OUTRA_CONTA ? '↔ ' + l.OUTRA_CONTA : ''].filter(Boolean).join(' · ');
        if (extra) hist.append(Util.el('span', 'sub', extra));
        if (l.ESTORNADO) hist.append(Util.el('span', 'sub', 'Estornado (o estorno anula esta linha)'));
        if (l.ORIGEM === 'ABERTURA') hist.append(Util.el('span', 'sub', 'Valor do saldo de abertura: ' + Util.moeda(l.VALOR)));
        if (l.CONTA_SALDO === false || l.CONTA_SALDO === 0) hist.append(Util.el('span', 'sub', 'Antes do saldo de abertura: não conta no saldo'));
        const conta = celula(null, l.CONTA || '');
        tr.append(celula('col-data', Util.data(l.DATA)), conta, doc, celula(null, l.PARCEIRO || ''), hist,
          celula('numero', Number(l.ENTRADA) ? Util.moeda(l.ENTRADA) : ''), celula('numero', Number(l.SAIDA) ? Util.moeda(l.SAIDA) : ''),
          celula('numero', Util.moeda(idConta ? l.SALDO_CONTA : l.SALDO_EMPRESA)));
        corpo.append(tr);
        mostradas++;
        if (l.ORIGEM !== 'ABERTURA' && l.CONTA_SALDO !== false && l.CONTA_SALDO !== 0) { entradas += Number(l.ENTRADA || 0); saidas += Number(l.SAIDA || 0); }
      }
      if (!visiveis.length) {
        const tr = Util.el('tr');
        const td = celula('vazio', doGrupo.length ? 'Nenhuma linha com esses filtros.' : 'Nenhum movimento no período.');
        td.colSpan = 8;
        tr.append(td);
        corpo.append(tr);
      }
      const total = Util.el('tr', 'linha-total');
      const rot = celula('forte', 'Total ' + (idConta ? 'da conta' : 'da empresa') + ' no período' + (base.ABERTURA ? ' (inclui saldo de abertura de ' + Util.moeda(base.ABERTURA) + ')' : ''));
      rot.colSpan = 5;
      total.append(rot, celula('numero forte', Util.moeda(base.ENTRADAS)), celula('numero forte', Util.moeda(base.SAIDAS)), celula('numero forte', Util.moeda(base.SALDO_FINAL)));
      corpo.append(total);
    }
    if (!empresas.length || !corpo.children.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', 'Nenhum movimento no livro caixa neste período.');
      td.colSpan = 8;
      tr.append(td);
      corpo.append(tr);
    }
    const filtrado = termo || ocultar;
    $('contagem').textContent = (mostradas === 1 ? '1 linha' : mostradas + ' linhas')
      + (filtrado ? ' mostradas (entradas ' + Util.moeda(entradas) + ', saídas ' + Util.moeda(saidas) + '); os totais e saldos contam todas as linhas' : '');
    const geral = resumo.find((r) => r.NIVEL === 'GERAL');
    $('livro-resumo').replaceChildren();
    if (geral && !idConta) {
      $('livro-resumo').append(Util.el('strong', null, 'Todas as empresas:'), Util.el('span', null, 'Saldo anterior ' + Util.moeda(geral.SALDO_ANTERIOR)),
        Util.el('span', null, 'Entradas ' + Util.moeda(geral.ENTRADAS)), Util.el('span', null, 'Saídas ' + Util.moeda(geral.SAIDAS)),
        Util.el('strong', Number(geral.SALDO_FINAL) < 0 ? 'valor-negativo' : null, 'Saldo final ' + Util.moeda(geral.SALDO_FINAL)));
    }
    $('livro-resumo').hidden = !$('livro-resumo').children.length;
  }


  // ------------------------------------------------------------- aba Resumo
  function desenharResumo() {
    const corpo = $('resumo-linhas');
    corpo.replaceChildren();
    if (!carregado) return;
    if (!resumo.length) {
      const tr = Util.el('tr'); const td = celula('vazio', 'Nenhum movimento no livro caixa neste período.'); td.colSpan = 9; tr.append(td); corpo.append(tr);
      return;
    }
    $('resumo-nota').textContent = 'Período ' + Util.data(carregado.de + 'T00:00:00') + ' a ' + Util.data(carregado.ate + 'T00:00:00') + '. '
      + (modoAtual === 'INTEGRADOS'
        ? 'No modo INTEGRADOS a diferença com o saldo no sistema é o movimento que não é integrado à contabilidade (só para conferência).'
        : 'No modo REAL o saldo final do livro deve bater com o saldo no sistema: diferença em vermelho pede conferência.');
    const dinheiro = (v) => (v === null || v === undefined ? '' : Util.moeda(v));
    const empresas = resumo.filter((r) => r.NIVEL === 'EMPRESA').sort((a, b) => String(a.EMPRESA).localeCompare(String(b.EMPRESA), 'pt-BR'));
    const linhaValores = (r, rotulo, classe, conta) => {
      const tr = Util.el('tr', classe);
      const nome = Util.el('td', conta ? null : 'forte');
      if (conta) {
        const b = Util.el('button', 'botao-link', rotulo);
        b.type = 'button';
        b.dataset.dica = 'Mostra o livro só desta conta (aba Livro).';
        b.addEventListener('click', () => { $('conta').value = String(r.ID_CONTA); desenhar(); abrirAba($('aba-livro')); });
        nome.append(b);
      } else nome.textContent = rotulo;
      const dif = r.DIFERENCA_SISTEMA;
      const temDif = dif !== null && dif !== undefined && Number(dif) !== 0;
      const tdDif = celula('numero' + (temDif ? (modoAtual === 'REAL' ? ' valor-negativo forte' : ' forte') : ''), dinheiro(dif));
      const ofx = celula('numero', r.DT_SALDO_EXTRATO ? dinheiro(r.SALDO_EXTRATO) : '');
      if (r.DT_SALDO_EXTRATO) ofx.append(Util.el('span', 'sub', 'em ' + Util.data(r.DT_SALDO_EXTRATO)));
      tr.append(nome, celula('numero', dinheiro(r.SALDO_ANTERIOR)), celula('numero', dinheiro(r.ENTRADAS)), celula('numero', dinheiro(r.SAIDAS)),
        celula('numero', Number(r.ABERTURA) ? dinheiro(r.ABERTURA) : ''),
        celula('numero forte' + (Number(r.SALDO_FINAL) < 0 ? ' valor-negativo' : ''), dinheiro(r.SALDO_FINAL)),
        celula('numero', dinheiro(r.SALDO_SISTEMA)), tdDif, ofx);
      corpo.append(tr);
    };
    for (const e of empresas) {
      const g = Util.el('tr', 'linha-grupo');
      const td = celula('forte', e.EMPRESA);
      td.colSpan = 9;
      g.append(td);
      corpo.append(g);
      resumo.filter((r) => r.NIVEL === 'CONTA' && r.ID_EMPRESA === e.ID_EMPRESA)
        .sort((a, b) => String(a.CONTA).localeCompare(String(b.CONTA), 'pt-BR'))
        .forEach((r) => linhaValores(r, r.CONTA || '(saldo da empresa)', null, true));
      linhaValores(e, 'Total da empresa', 'linha-total', false);
    }
    const geral = resumo.find((r) => r.NIVEL === 'GERAL');
    if (geral) linhaValores(geral, 'Total de todas as empresas', 'linha-total', false);
  }

  // ------------------------------------------------------- aba Saldos de abertura
  async function carregarAberturas() {
    const r = await Api.get('/api/fin/livro-caixa/aberturas');
    if (!(await Mensagens.tratar(r))) return;
    aberturas = r.dados || [];
    const modo = (aberturas[0] || {}).MODO_ATUAL || modoAtual;
    $('aviso-aberturas-real').hidden = modo !== 'REAL';
    desenharAberturas();
  }
  const verdade = (v) => v === true || v === 1;
  function desenharAberturas() {
    const corpo = $('aberturas-linhas');
    corpo.replaceChildren();
    if (!aberturas.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', 'Nenhum saldo de abertura informado: o livro parte do zero no começo do movimento.');
      td.colSpan = 7;
      tr.append(td);
      corpo.append(tr);
    }
    const lista = [...aberturas].sort((a, b) => String(a.EMPRESA).localeCompare(String(b.EMPRESA), 'pt-BR')
      || (a.ID_CONTA ? 1 : 0) - (b.ID_CONTA ? 1 : 0) || String(a.CONTA || '').localeCompare(String(b.CONTA || ''), 'pt-BR'));
    for (const x of lista) {
      const tr = Util.el('tr');
      const alt = celula(null, x.USUARIO_ULTIMA_ALTERACAO || x.USUARIO_CRIACAO || '');
      alt.append(Util.el('span', 'sub', Util.dataHora(x.DT_ULTIMA_ALTERACAO || x.DT_CRIACAO)));
      const botoes = Util.el('td', 'nao-imprimir');
      const grupo = Util.el('div', 'grupo-botoes');
      if (acoes.has('ALTERAR') && (x.PODE_ALTERAR === undefined || verdade(x.PODE_ALTERAR))) {
        const b = Util.el('button', 'botao', 'Alterar');
        b.type = 'button';
        b.dataset.dica = 'Muda a data, o valor ou a observação deste saldo de abertura.';
        b.addEventListener('click', () => abrirAbertura(x));
        const ex = Util.el('button', 'botao botao-perigo', 'Excluir');
        ex.type = 'button';
        ex.dataset.dica = 'Apaga este saldo de abertura (o antes fica no histórico). Pede confirmação.';
        ex.addEventListener('click', () => excluirAbertura(x));
        grupo.append(b, ex);
      }
      const h = Util.el('button', 'botao', 'Histórico');
      h.type = 'button';
      h.dataset.dica = 'Mostra quem incluiu e alterou este saldo, com o antes e o depois.';
      h.addEventListener('click', () => historicoAbertura(x));
      grupo.append(h);
      botoes.append(grupo);
      tr.append(celula('forte', x.EMPRESA || ''), celula(null, x.CONTA || 'Empresa toda'), celula('col-data', Util.data(x.DT_ABERTURA)),
        celula('numero' + (Number(x.VALOR) < 0 ? ' valor-negativo' : ''), Util.moeda(x.VALOR)), celula(null, x.OBSERVACAO || ''), alt, botoes);
      corpo.append(tr);
    }
  }

  async function depoisDeGravarAbertura(mensagem) {
    await Mensagens.concluido(mensagem);
    aberturas = null;
    await carregarAberturas();
    if (carregado) await carregar();
  }

  async function abrirAbertura(x) {
    const novo = !x;
    x = x || {};
    const [rE, rC] = await Promise.all([Api.get('/api/cad/empresas', { somenteAtivos: true }), Api.get('/api/banco/contas')]);
    if (!(await Mensagens.tratar(rE)) || !(await Mensagens.tratar(rC))) return;
    const nomeEmp = (e) => e.NOME_FANTASIA || e.RAZAO_SOCIAL;
    const empresasCad = (rE.dados || []).sort((a, b) => String(nomeEmp(a)).localeCompare(String(nomeEmp(b)), 'pt-BR'));
    const contasCad = rC.dados || [];

    const janela = document.createElement('dialog');
    janela.className = 'janela';
    janela.setAttribute('aria-labelledby', 'janela-abertura-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, novo ? 'Novo saldo de abertura' : 'Saldo de abertura: ' + x.EMPRESA + ' – ' + (x.CONTA || 'empresa toda'));
    h2.id = 'janela-abertura-titulo';
    topo.append(h2);
    const grade = Util.el('div', 'grade');
    const campo = (rotulo, el, classe, dica) => {
      const lab = Util.el('label', 'campo' + (classe ? ' ' + classe : ''), rotulo);
      lab.dataset.dica = dica;
      lab.append(el);
      grade.append(lab);
      return el;
    };
    const empresa = campo('Empresa *', document.createElement('select'), 's-2', 'Obrigatória. Empresa do saldo de abertura.');
    empresa.append(new Option('(escolha)', ''));
    for (const e of empresasCad) empresa.append(new Option(nomeEmp(e), String(e.ID_EMPRESA)));
    if (x.ID_EMPRESA && ![...empresa.options].some((o) => o.value === String(x.ID_EMPRESA))) empresa.append(new Option(x.EMPRESA, String(x.ID_EMPRESA)));
    empresa.value = x.ID_EMPRESA ? String(x.ID_EMPRESA) : ($('empresa').value || '');
    const conta = campo('Conta', document.createElement('select'), 's-2', 'Opcional. Vazio = saldo da empresa toda. Escolha uma conta para dar o saldo só dela (a conta tem de ser da empresa).');
    const encherContasJanela = () => {
      const atual = conta.value || (x.ID_CONTA ? String(x.ID_CONTA) : '');
      conta.replaceChildren(new Option('Empresa toda', ''));
      for (const c of contasCad.filter((c) => String(c.ID_EMPRESA) === empresa.value && (c.ATIVO || String(c.ID_CONTA) === atual))) conta.append(new Option(c.DESCRICAO, String(c.ID_CONTA)));
      if (x.ID_CONTA && atual === String(x.ID_CONTA) && ![...conta.options].some((o) => o.value === atual)) conta.append(new Option(x.CONTA, atual));
      conta.value = [...conta.options].some((o) => o.value === atual) ? atual : '';
    };
    encherContasJanela();
    empresa.addEventListener('change', encherContasJanela);
    const data = document.createElement('input');
    data.type = 'date';
    data.value = Util.dataIso(x.DT_ABERTURA);
    campo('Data do saldo *', data, null, 'Obrigatória. Dia do saldo (normalmente o último dia antes do movimento, ex.: 31/12/2021). Não pode ser data futura. As linhas antes desta data não contam no saldo.');
    const valor = document.createElement('input');
    valor.inputMode = 'decimal';
    valor.autocomplete = 'off';
    valor.value = novo ? '' : Util.moeda(x.VALOR);
    campo('Valor *', valor, null, 'Obrigatório. Saldo nesse dia, em reais (ex.: 12.345,67). Pode ser negativo (ex.: -1.500,00).');
    const obs = document.createElement('input');
    obs.maxLength = 400;
    obs.value = x.OBSERVACAO || '';
    campo('Observação', obs, 's-4', 'Opcional. De onde veio o saldo (ex.: balanço de 2021 enviado pela contabilidade).');
    if (!novo) { empresa.disabled = true; conta.disabled = true; }

    const erro = Util.el('div', 'aviso-revisar');
    erro.hidden = true;
    const barra = Util.el('div', 'janela-botoes');
    const cancelar = Util.el('button', 'botao', 'Cancelar');
    cancelar.type = 'button';
    cancelar.dataset.dica = 'Fecha sem gravar (Esc).';
    const ok = Util.el('button', 'botao botao-principal', 'Gravar');
    ok.type = 'button';
    ok.dataset.dica = 'Grava o saldo de abertura (pede confirmação antes). Atalho: Ctrl+S.';
    barra.append(cancelar, ok);
    janela.append(topo, grade, erro, barra);
    document.body.append(janela);
    janela.showModal();
    (novo ? empresa : valor).focus();

    let sujo = false;
    janela.addEventListener('input', () => { sujo = true; });
    janela.addEventListener('change', () => { sujo = true; });
    const fechar = async () => {
      if (sujo && !(await Mensagens.confirmar('Sair sem gravar?', 'O saldo de abertura ainda não foi gravado. Sair mesmo assim?', 'Sair'))) return;
      janela.close(); janela.remove();
    };
    cancelar.addEventListener('click', fechar);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    const campos = [empresa, conta, data, valor, obs];
    janela.addEventListener('keydown', (e) => {
      if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); ok.click(); return; }
      if (e.key === 'Enter' && campos.includes(e.target)) { // Enter passa para o próximo campo (não grava)
        e.preventDefault();
        const ativos = campos.filter((c) => !c.disabled);
        const i = ativos.indexOf(e.target);
        (ativos[i + 1] || ok).focus();
      }
    });

    ok.addEventListener('click', async () => {
      erro.hidden = true;
      const v = Util.lerMoeda(valor.value);
      const falta = !empresa.value ? ['Escolha a empresa.', empresa]
        : !data.value ? ['Informe a data do saldo.', data]
        : !valor.value.trim() || Number.isNaN(v) ? ['Informe o valor do saldo (ex.: 12.345,67).', valor] : null;
      if (falta) { erro.textContent = falta[0]; erro.hidden = false; falta[1].focus(); return; }
      const sobre = (empresa.selectedOptions[0] || {}).text + ' – ' + (conta.value ? conta.selectedOptions[0].text : 'empresa toda');
      if (!(await Mensagens.confirmar('Gravar?', (novo ? 'Confirma o saldo de abertura de ' : 'Confirma a alteração do saldo de abertura de ') + sobre
        + ': R$ ' + Util.moeda(v) + ' em ' + Util.data(data.value + 'T00:00:00') + '? As entregas do livro que usam este saldo ficam desatualizadas.', 'Gravar'))) return;
      ok.disabled = true;
      const r = await Api.post('/api/fin/livro-caixa/aberturas', {
        idAbertura: x.ID_LIVRO_ABERTURA || null, idEmpresa: Number(empresa.value), idConta: conta.value ? Number(conta.value) : null,
        dtAbertura: data.value, valor: v, observacao: obs.value.trim()
      });
      ok.disabled = false;
      if (!(await Mensagens.tratar(r))) return;
      sujo = false;
      janela.close(); janela.remove();
      await depoisDeGravarAbertura(r.mensagem || 'Saldo de abertura gravado.');
    });
  }

  async function excluirAbertura(x) {
    if (!(await Mensagens.confirmar('Excluir o saldo de abertura?', 'Confirma excluir o saldo de abertura de ' + x.EMPRESA + ' – ' + (x.CONTA || 'empresa toda')
      + ' (R$ ' + Util.moeda(x.VALOR) + ' em ' + Util.data(x.DT_ABERTURA) + ')? O antes fica no histórico. As entregas que usam este saldo ficam desatualizadas.', 'Excluir'))) return;
    const r = await Api.post('/api/fin/livro-caixa/aberturas', {
      idAbertura: x.ID_LIVRO_ABERTURA, idEmpresa: x.ID_EMPRESA, idConta: x.ID_CONTA || null, dtAbertura: Util.dataIso(x.DT_ABERTURA), valor: x.VALOR, excluir: true
    });
    if (!(await Mensagens.tratar(r))) return;
    await depoisDeGravarAbertura(r.mensagem || 'Saldo de abertura excluído.');
  }

  function historicoAbertura(x) {
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-larga';
    janela.setAttribute('aria-labelledby', 'janela-hist-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, 'Histórico: saldo de abertura de ' + x.EMPRESA + ' – ' + (x.CONTA || 'empresa toda'));
    h2.id = 'janela-hist-titulo';
    topo.append(h2);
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
      item: 'FIN_LIVRO_CAIXA', tabela: 'FIN.Livro_Abertura', id: x.ID_LIVRO_ABERTURA, nomeRegistro: 'Saldo de abertura', podeDesfazer: acoes.has('ALTERAR'),
      aoDesfazer: async () => { sair(); aberturas = null; await carregarAberturas(); if (carregado) await carregar(); }
    });
    hist.carregar();
  }

  // ------------------------------------------------------------- planilha
  $('botao-planilha').addEventListener('click', async () => {
    if (!carregado) { await carregar(); if (!carregado) return; }
    const botao = $('botao-planilha');
    botao.disabled = true;
    let resposta = null;
    try {
      const q = new URLSearchParams({ idEmpresa: $('empresa').value || '', de: $('de').value, ate: $('ate').value });
      resposta = await fetch('/api/fin/livro-caixa/planilha?' + q.toString(), { credentials: 'same-origin', headers: { 'X-CMJ': '1', 'X-Tela': document.body.dataset.tela || '' } });
    } catch { resposta = null; }
    botao.disabled = false;
    const tipo = resposta ? (resposta.headers.get('Content-Type') || '') : '';
    if (!resposta || !resposta.ok || tipo.includes('application/json')) {
      let json = null;
      try { json = resposta ? await resposta.json() : null; } catch { /* sem JSON */ }
      await Mensagens.tratar(json || { sucesso: false, tipo: 'ERRO', mensagem: 'Não foi possível baixar a planilha.' });
      return;
    }
    const disp = resposta.headers.get('Content-Disposition') || '';
    const m = /filename\*=UTF-8''([^;]+)/i.exec(disp) || /filename="?([^";]+)"?/i.exec(disp);
    const nome = m ? decodeURIComponent(m[1]) : 'Livro_caixa_' + $('de').value + '_' + $('ate').value + (tipo.includes('zip') ? '.zip' : '.xlsx');
    const url = URL.createObjectURL(await resposta.blob());
    const link = Util.el('a');
    link.href = url;
    link.download = nome;
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 60000);
    Mensagens.sucesso(tipo.includes('zip') ? 'Planilhas baixadas (um arquivo por empresa, num .zip).' : 'Planilha baixada.');
  });

  // ------------------------------------------------------------- imprimir
  $('botao-imprimir').addEventListener('click', async () => {
    if (!carregado && abaAtiva().id !== 'aba-aberturas') { await Mensagens.alerta('Clique em Mostrar antes de imprimir.', 'ATENCAO', { foco: $('botao-mostrar') }); return; }
    const partes = [
      'Empresa: ' + (($('empresa').selectedOptions[0] || {}).text || 'Todas'),
      'Período: ' + Util.data(carregado.de + 'T00:00:00') + ' a ' + Util.data(carregado.ate + 'T00:00:00')
    ];
    if ($('conta').value) partes.push('Conta: ' + $('conta').selectedOptions[0].text);
    if ($('busca').value.trim()) partes.push('Busca: "' + $('busca').value.trim() + '"');
    if ($('ocultar-estornados').checked) partes.push('sem estornados');
    if ($('legenda-modo').textContent) partes.push($('legenda-modo').textContent);
    const aba = abaAtiva();
    $('impressao-titulo').textContent = 'Livro caixa contábil' + (aba.id === 'aba-livro' ? '' : ' – ' + aba.textContent);
    $('impressao-filtros').textContent = aba.id === 'aba-aberturas' ? 'Saldos de abertura informados' + (modoAtual ? ' · Modo ' + modoAtual : '') : partes.join(' · ');
    $('impressao-emissao').textContent = 'Emitido em ' + Util.dataHora(new Date()) + ' por ' + ((sessao && (sessao.nome || sessao.login)) || '') + ' · Livro caixa contábil (FIN_LIVRO_CAIXA)';
    window.print();
  });

  // ------------------------------------------------------------- eventos
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
  $('mes').addEventListener('change', () => { porMes(); carregar(); });
  for (const id of ['de', 'ate']) $(id).addEventListener('change', acertarMes);
  $('empresa').addEventListener('change', carregar);
  $('conta').addEventListener('change', desenhar);
  $('ocultar-estornados').addEventListener('change', desenhar);
  $('busca').addEventListener('input', Util.atrasar(desenhar));
  $('botao-abertura-incluir').addEventListener('click', () => abrirAbertura(null));

  const pelaHash = () => abas.find((a) => '#' + a.id.substring(4) === location.hash);
  window.addEventListener('hashchange', () => { const a = pelaHash(); if (a && a !== abaAtiva()) abrirAba(a); });
  if (pelaHash()) abrirAba(pelaHash());
  await carregar();
});
