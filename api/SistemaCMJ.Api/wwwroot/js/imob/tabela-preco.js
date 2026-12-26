/* =============================================================================
   SistemaCMJ - js/imob/tabela-preco.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 26/12/2026 (etapa I4b)
   Descrição : Ficha da tabela de preços (IMB-0006, permissões de
               IMOB_TABELA_PRECO). No rascunho: preços digitados na grade (cola
               uma coluna do Excel), condição de pagamento da obra e própria de
               cada unidade, conferência, pôr em vigor com os avisos e descartar
               com motivo. Em vigor: reajustar e a impressão para o cliente. A que
               já valeu e a descartada são só consulta. As travas de verdade ficam
               no banco. Endereço: ?id=N#condicao (ou outra aba).
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const J = ImobJanelas;
  const P = ImobPrecos;
  const LISTA = '/imob/tabelas-preco.html';
  const idTabela = parseInt(Util.parametro('id') || '0', 10) || null;
  if (!idTabela) { location.href = LISTA; return; }
  const URL_TABELA = P.URL_TABELAS + '/' + idTabela;
  const foraDaVenda = (i) => ['VENDIDA', 'PERMUTADA'].includes(i.SITUACAO) || !i.ATIVO;
  const comBloco = (i) => i.NOME + (i.BLOCO ? ' · ' + i.BLOCO : '');
  let tabela = null;
  let itens = [];
  let condicoes = [];
  let obra = null;
  let rascunho = false;
  let edita = false;

  function vazio(colunas, texto) {
    const td = Util.el('td', 'vazio', texto);
    td.colSpan = colunas;
    return P.linha(td);
  }

  // ---------- Abas ----------
  const abas = [...document.querySelectorAll('.aba')];
  function abrirAba(aba) {
    for (const a of abas) {
      const ativa = a === aba;
      a.setAttribute('aria-selected', ativa ? 'true' : 'false');
      a.tabIndex = ativa ? 0 : -1;
      $(a.getAttribute('aria-controls')).hidden = !ativa;
    }
    $('botao-gravar').hidden = !edita || aba.id !== 'aba-precos'; // as outras abas gravam na própria janela
    history.replaceState(null, '', location.pathname + location.search + (aba.id === 'aba-precos' ? '' : '#' + aba.id.replace('aba-', '')));
    if (aba.id === 'aba-historico') carregarHistorico();
  }
  abas.forEach((a) => {
    a.addEventListener('click', () => abrirAba(a));
    a.addEventListener('keydown', (e) => {
      if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
      const visiveis = abas.filter((x) => !x.hidden);
      const prox = visiveis[(visiveis.indexOf(a) + (e.key === 'ArrowRight' ? 1 : visiveis.length - 1)) % visiveis.length];
      prox.focus();
      abrirAba(prox);
    });
  });

  // ---------- Preços ----------
  const campoDe = (i) => $('preco-' + i.ID_UNIDADE);
  /** Preço na tela: o digitado, ou o gravado quando não há campo. Vazio = null; inválido = NaN. */
  const precoDe = (i) => { const c = campoDe(i); return c ? J.decimal(c.value) : i.PRECO; };
  const alterados = () => itens.filter((i) => campoDe(i) && !Object.is(precoDe(i), i.PRECO));

  function calcular(i) {
    const preco = precoDe(i);
    const valido = preco !== null && !Number.isNaN(preco);
    $('variacao-' + i.ID_UNIDADE).textContent = valido && i.PRECO_ANTERIOR ? P.variacao((preco - i.PRECO_ANTERIOR) * 100 / i.PRECO_ANTERIOR) : '';
    $('m2-' + i.ID_UNIDADE).textContent = valido && i.AREA_PRIVATIVA ? Util.moeda(preco / i.AREA_PRIVATIVA) : '';
  }
  function totais() {
    const precos = itens.map(precoDe).filter((p) => p !== null && !Number.isNaN(p));
    const sem = itens.length - precos.length;
    const pendentes = alterados().length;
    $('contagem').textContent = [precos.length + (precos.length === 1 ? ' unidade' : ' unidades') + ' com preço', sem ? sem + ' sem preço' : '',
      'total ' + P.reais(precos.reduce((s, p) => s + p, 0)), pendentes ? pendentes + ' por gravar' : ''].filter(Boolean).join(' · ');
  }
  function desenharPrecos() {
    const corpo = $('linhas');
    corpo.replaceChildren();
    if (!itens.length) corpo.append(vazio(9, rascunho ? 'Esta obra não tem unidade à venda. Cadastre as unidades em Imóveis › Unidades.' : 'Tabela sem preços.'));
    for (const i of itens) {
      const nome = Util.el('td', 'forte', i.NOME);
      if (i.BLOCO) nome.append(Util.el('div', 'subtitulo', i.BLOCO));
      const preco = Util.el('td', 'numero');
      if (edita && !foraDaVenda(i)) {
        const campo = P.entrada('preco-' + i.ID_UNIDADE, i.PRECO === null ? '' : Util.moeda(i.PRECO), 'decimal', 18);
        campo.className = 'campo-preco';
        campo.setAttribute('aria-label', 'Preço da ' + i.NOME);
        campo.dataset.dica = 'Preço da unidade em reais (ex.: 450.000,00). Em branco: fora da tabela.';
        campo.addEventListener('input', () => { calcular(i); totais(); });
        campo.addEventListener('change', () => { const v = precoDe(i); if (v) campo.value = Util.moeda(v); });
        campo.addEventListener('paste', (e) => colar(e, campo));
        preco.append(campo);
      } else preco.textContent = i.PRECO === null ? '' : Util.moeda(i.PRECO);
      const situacao = Util.el('td', null, i.ATIVO ? i.SITUACAO_NOME : 'Desativada');
      if (rascunho && foraDaVenda(i)) situacao.append(Util.el('div', 'subtitulo', 'sai ao entrar em vigor'));
      const [variacao, m2, acao] = [Util.el('td', 'numero'), Util.el('td', 'numero'), Util.el('td')];
      variacao.id = 'variacao-' + i.ID_UNIDADE;
      m2.id = 'm2-' + i.ID_UNIDADE;
      if (i.PRECO !== null) {
        const ver = J.botao('Ver parcelas', 'Mostra a condição de pagamento desta unidade em reais, pelo preço gravado.' + (i.CONDICAO_PROPRIA ? ' Ela tem condição própria.' : ''), 'botao-pequeno', () => P.plano(idTabela, i));
        ver.setAttribute('aria-label', 'Ver parcelas da ' + i.NOME);
        acao.append(ver);
      }
      corpo.append(P.linha(nome, Util.el('td', null, i.PAVIMENTO_NOME), situacao, Util.el('td', 'numero', J.formatar(i.AREA_PRIVATIVA)),
        Util.el('td', 'numero', i.PRECO_ANTERIOR === null ? '' : Util.moeda(i.PRECO_ANTERIOR)), preco, variacao, m2, acao));
      calcular(i);
    }
    totais();
  }
  /** Coluna copiada do Excel: preenche desta unidade para baixo. */
  function colar(e, campo) {
    const linhas = (e.clipboardData ? e.clipboardData.getData('text') : '').replace(/\r/g, '').replace(/\n+$/, '').split('\n');
    if (linhas.length < 2) return;
    e.preventDefault();
    const campos = [...document.querySelectorAll('.campo-preco')];
    const primeiro = campos.indexOf(campo);
    linhas.slice(0, campos.length - primeiro).forEach((texto, n) => {
      const alvo = campos[primeiro + n];
      alvo.value = texto.split('\t')[0].trim();
      for (const evento of ['input', 'change']) alvo.dispatchEvent(new Event(evento, { bubbles: true }));
    });
  }

  $('ficha').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const gravar = $('botao-gravar');
    if (!edita || gravar.hidden || gravar.disabled) return;
    for (const i of itens) {
      const p = precoDe(i);
      if (!campoDe(i) || p === null || p > 0) continue;
      await Mensagens.alerta(i.NOME + ': o preço tem de ser um valor maior que zero. Em branco, a unidade fica fora da tabela.', 'ATENCAO', { foco: campoDe(i) });
      return;
    }
    const lista = alterados();
    if (!lista.length) { await Mensagens.alerta('Nenhum preço foi mudado.', 'ATENCAO'); return; }
    gravar.disabled = true;
    try {
      const tirados = lista.filter((i) => precoDe(i) === null).length;
      if (!(await Mensagens.confirmar('Gravar?', 'Confirma a gravação de ' + lista.length + (lista.length === 1 ? ' preço?' : ' preços?')
        + (tirados ? ' ' + tirados + (tirados === 1 ? ' unidade fica' : ' unidades ficam') + ' sem preço.' : ''), 'Gravar'))) return;
      const r = await Api.post(P.marcar(tabela, 'precos'), { precos: lista.map((i) => ({ idUnidade: i.ID_UNIDADE, preco: precoDe(i) })) });
      if (!(await Mensagens.tratar(r))) return;
      await carregar();
      await Mensagens.concluido(r.mensagem);
    } finally { gravar.disabled = false; }
  });

  // ---------- Condição de pagamento ----------
  const partesDe = (idUnidade) => condicoes.filter((c) => c.ID_UNIDADE === idUnidade);
  const resumo = (partes) => partes.map((p) => p.TIPO_NOME + ' ' + P.perc(p.PERCENTUAL, 4) + (p.QTD_PARCELAS > 1 ? ' em ' + p.QTD_PARCELAS + ' parcelas' : '')).join(' · ');
  function desenharCondicoes() {
    const daObra = partesDe(null);
    $('linhas-condicao').replaceChildren(...(daObra.length ? daObra.map((p) => P.linha(Util.el('td', 'forte', p.TIPO_NOME), Util.el('td', null, P.inicio(p.PRIMEIRO_MES)),
      Util.el('td', 'numero', String(p.QTD_PARCELAS)), Util.el('td', 'numero', P.perc(p.PERCENTUAL, 4)))) : [vazio(4, 'Sem condição de pagamento da obra.')]));
    $('obs-condicao').textContent = daObra.length ? daObra[0].OBSERVACAO : '';
    $('mudar-condicao').textContent = daObra.length ? 'Alterar condição' : '+ Incluir condição';

    const proprias = [...new Set(condicoes.filter((c) => c.ID_UNIDADE !== null).map((c) => c.ID_UNIDADE))];
    $('linhas-proprias').replaceChildren(...(proprias.length ? proprias.map((id) => {
      const partes = partesDe(id);
      const unidade = { ID_UNIDADE: id, NOME: partes[0].UNIDADE };
      const item = itens.find((i) => i.ID_UNIDADE === id);
      const barra = Util.el('div', 'acoes-linha');
      if (edita && item && !foraDaVenda(item)) {
        for (const [texto, dica, acao] of [['Alterar', 'Muda a condição própria desta unidade.', () => mudarCondicao(unidade)],
          ['Usar a da obra', 'Tira a condição própria: a unidade volta a usar a da obra.', () => tirarPropria(unidade)]]) {
          const b = J.botao(texto, dica, 'botao-pequeno', acao);
          b.setAttribute('aria-label', texto + ': ' + unidade.NOME);
          barra.append(b);
        }
      }
      const td = Util.el('td');
      td.append(barra);
      return P.linha(Util.el('td', 'forte', unidade.NOME), Util.el('td', null, resumo(partes)), td);
    }) : [vazio(3, 'Todas as unidades usam a condição da obra.')]));

    const antes = $('unidade-plano').value;
    const comPreco = itens.filter((i) => i.PRECO !== null);
    $('unidade-plano').replaceChildren(...(comPreco.length ? comPreco.map((i) => new Option(comBloco(i) + ' · ' + P.reais(i.PRECO), i.ID_UNIDADE)) : [new Option('Nenhuma unidade com preço', '')]));
    if (comPreco.some((i) => String(i.ID_UNIDADE) === antes)) $('unidade-plano').value = antes;
    mostrarPlano();
  }
  let pedidoPlano = 0;
  async function mostrarPlano() {
    const meu = ++pedidoPlano;
    const id = $('unidade-plano').value;
    const r = id && condicoes.length ? await Api.get(URL_TABELA + '/planos', { idUnidade: id }) : null;
    if (meu !== pedidoPlano) return;
    if (r && !(await Mensagens.tratar(r))) return;
    const partes = r ? r.dados || [] : [];
    $('plano').replaceChildren(partes.length ? P.quadroPlano(partes) : Util.el('p', 'suave', 'Falta o preço ou a condição de pagamento.'));
  }
  $('unidade-plano').addEventListener('change', mostrarPlano);
  async function mudarCondicao(unidade) {
    if (!(await semPrecosPorGravar())) return;
    const atuais = partesDe(unidade ? unidade.ID_UNIDADE : null);
    const partes = atuais.length ? atuais : partesDe(null); // a própria nova começa pela da obra
    if (await P.condicao({ tabela, unidade, partes, observacao: atuais.length ? atuais[0].OBSERVACAO : '' })) await carregar();
  }
  $('mudar-condicao').addEventListener('click', () => mudarCondicao(null));
  $('nova-propria').addEventListener('click', async () => {
    const livres = itens.filter((i) => !foraDaVenda(i) && !partesDe(i.ID_UNIDADE).length);
    if (!livres.length) { await Mensagens.alerta('Não há unidade à venda sem condição própria.', 'ATENCAO'); return; }
    const escolhida = await J.abrir('janela-propria', 'Condição própria', (corpo, fechar) => {
      const unidade = J.campo(corpo, 'Unidade *', 'Obrigatório. Unidade que terá uma condição diferente da condição da obra.',
        J.escolha('propria-unidade', [['', 'Escolha…'], ...livres.map((i) => [i.ID_UNIDADE, comBloco(i)])]), 'janela-campo');
      const seguir = async () => {
        const u = livres.find((i) => String(i.ID_UNIDADE) === unidade.value);
        if (!u) { await Mensagens.alerta('Escolha a unidade.', 'ATENCAO', { foco: unidade }); return; }
        fechar(u);
      };
      return { botoes: [J.botao('Continuar', 'Abre a condição desta unidade, começando pela da obra.', 'botao-principal', seguir)], foco: unidade };
    });
    if (escolhida) await mudarCondicao(escolhida);
  });
  async function tirarPropria(unidade) {
    if (!(await semPrecosPorGravar())) return;
    if (!(await Mensagens.confirmar('Usar a condição da obra?', 'A condição própria da ' + unidade.NOME + ' sai deste rascunho.', 'Usar a da obra'))) return;
    const r = await Api.post(P.marcar(tabela, 'condicao'), { idUnidade: unidade.ID_UNIDADE, itens: [] });
    if (!(await Mensagens.tratar(r))) return;
    await carregar();
    await Mensagens.concluido(r.mensagem);
  }

  // ---------- Conferência, dados e histórico ----------
  function desenharConferencia(achados) {
    const CLASSES = { BLOQUEIO: ['aviso-bloqueio', 'Impede: '], AVISO: ['aviso-aviso', 'Aviso: '], INFORMA: ['', ''] };
    $('lista-conferencia').replaceChildren(...(achados.length ? achados.map((a) => Util.el('li', 'aviso-item ' + CLASSES[a.NIVEL][0], CLASSES[a.NIVEL][1] + a.MENSAGEM))
      : [Util.el('li', 'aviso-faixa faixa-ok', 'Tudo certo: a tabela pode entrar em vigor.')]));
    const pendencias = achados.filter((a) => a.NIVEL !== 'INFORMA').length;
    $('aba-conferencia').textContent = 'Conferência' + (pendencias ? ' (' + pendencias + ')' : '');
  }
  function desenharDados() {
    const t = tabela;
    const numero = (v, minimo = 2, casas = 6) => (v === null ? '' : Number(v).toLocaleString('pt-BR', { minimumFractionDigits: minimo, maximumFractionDigits: casas }));
    const linhas = [['Empreendimento', t.EMPREENDIMENTO], ['Mês-base', P.mes(t.MES_BASE)], ['Situação', t.SITUACAO_NOME], ['Origem dos preços', P.origem(t)]];
    if (t.ORIGEM === 'INDICE') linhas.push(['Números do índice', numero(t.INDICE_NUMERO_DE) + ' (' + P.mes(t.INDICE_MES_DE) + ') e ' + numero(t.INDICE_NUMERO_ATE) + ' (' + P.mes(t.INDICE_MES_ATE) + ')']);
    if (t.FATOR) linhas.push(['Fator', numero(t.FATOR, 4, 8)], ['Arredondamento', P.reais(t.ARREDONDAMENTO)]);
    if (t.DT_VIGENCIA) linhas.push(['Em vigor desde', Util.dataHora(t.DT_VIGENCIA) + ' por ' + t.USUARIO_VIGENCIA]);
    if (t.DT_FIM_VIGENCIA) linhas.push(['Valeu até', Util.dataHora(t.DT_FIM_VIGENCIA)]);
    if (t.DT_CANCELAMENTO) linhas.push(['Descartada em', Util.dataHora(t.DT_CANCELAMENTO) + ' por ' + t.USUARIO_CANCELAMENTO], ['Motivo', t.MOTIVO_CANCELAMENTO]);
    linhas.push(['Observação', t.OBSERVACAO || '(sem observação)']);
    $('linhas-dados').replaceChildren(...linhas.map(([rotulo, valor]) => {
      const th = Util.el('th', null, rotulo);
      th.scope = 'row';
      return P.linha(th, Util.el('td', 'celula-valor', valor));
    }));
  }
  let historico = null;
  async function carregarHistorico() {
    if (!historico) historico = Historico.criar($('historico'), { item: 'IMOB_TABELA_PRECO', tabela: 'IMOB.Tabela_Preco', id: idTabela, nomeRegistro: 'Tabela', podeDesfazer: false, aoDesfazer: () => {} });
    await historico.carregar();
  }
  $('mudar-dados').addEventListener('click', async () => { if (await semPrecosPorGravar() && await P.dados(tabela)) await carregar(); });

  // ---------- Carga ----------
  function desenharCabecalho() {
    const t = tabela;
    $('titulo').textContent = 'Tabela de ' + P.mes(t.MES_BASE);
    document.title = 'SistemaCMJ – Tabela de preços ' + P.mes(t.MES_BASE);
    $('subtitulo').replaceChildren(t.EMPREENDIMENTO + ' · ', P.etiqueta(t));
    const AVISOS = { RASCUNHO: 'Rascunho: ainda não vale. Confira os preços e a condição e clique em Pôr em vigor.', ANTERIOR: 'Esta tabela já valeu e não muda mais. Fica aqui para consulta.',
      CANCELADA: 'Rascunho descartado: nunca valeu. Motivo: ' + t.MOTIVO_CANCELAMENTO };
    $('aviso-situacao').textContent = AVISOS[t.SITUACAO] || '';
    $('aviso-situacao').hidden = !AVISOS[t.SITUACAO];
    $('rodape').textContent = 'Criada em ' + Util.dataHora(t.DT_CRIACAO) + ' por ' + t.USUARIO_CRIACAO + (t.DT_ALTERACAO ? ' · Alterada em ' + Util.dataHora(t.DT_ALTERACAO) + ' por ' + t.USUARIO_ALTERACAO : '');
    $('botao-descartar').hidden = !rascunho || !acoes.has('CANCELAR');
    $('botao-vigorar').hidden = !rascunho || !acoes.has('APROVAR');
    $('botao-reajustar').hidden = t.SITUACAO !== 'VIGENTE' || !acoes.has('INCLUIR');
    for (const id of ['mudar-condicao', 'nova-propria', 'mudar-dados', 'nota-precos']) $(id).hidden = !edita;
    $('aba-conferencia').hidden = !rascunho;
  }
  async function carregar() {
    const respostas = await Promise.all(['', '/itens', '/condicoes', '/conferencia'].map((u) => Api.get(URL_TABELA + u)));
    for (const r of respostas) if (!(await Mensagens.tratar(r))) return false;
    [tabela, itens, condicoes] = respostas.map((r) => r.dados);
    rascunho = tabela.SITUACAO === 'RASCUNHO';
    edita = rascunho && acoes.has('ALTERAR');
    desenharCabecalho();
    desenharPrecos();
    desenharCondicoes();
    desenharConferencia(respostas[3].dados || []);
    desenharDados();
    return true;
  }

  // ---------- Pôr em vigor, descartar, reajustar e sair ----------
  /** As outras ações recarregam a ficha: o que foi digitado tem de estar gravado antes. */
  async function semPrecosPorGravar() {
    if (!alterados().length) return true;
    await Mensagens.alerta('Há preços digitados que ainda não foram gravados. Grave antes de continuar.', 'ATENCAO');
    abrirAba($('aba-precos'));
    return false;
  }
  $('botao-vigorar').addEventListener('click', async () => {
    if (!(await semPrecosPorGravar())) return;
    if (!(await Mensagens.confirmar('Pôr em vigor?', 'A tabela de ' + P.mes(tabela.MES_BASE) + ' passa a valer para ' + tabela.EMPREENDIMENTO
      + '. A que vale hoje, se houver, fica no histórico. Depois disso, os preços desta não mudam mais. As parcelas dos clientes não são afetadas.', 'Pôr em vigor'))) return;
    const r = await J.gravar(P.marcar(tabela, 'vigorar'), {});
    if (!r) return;
    await Mensagens.concluido(r.mensagem);
    abrirAba($('aba-precos'));
    location.reload();
  });
  $('botao-descartar').addEventListener('click', async () => {
    const motivo = await Mensagens.pedirTexto('Descartar o rascunho?', 'Este rascunho não vai mais poder entrar em vigor: fica só para consulta. A tabela em vigor não muda.',
      { rotulo: 'Motivo', botao: 'Descartar', tipo: 'textarea', obrigatorio: true, minimo: 5, dica: 'Por que está descartando. Obrigatório (pelo menos 5 letras). Fica registrado.' });
    if (motivo === null) return;
    const r = await Api.post(P.marcar(tabela, 'descartar'), { motivo });
    if (!(await Mensagens.tratar(r))) return;
    await Mensagens.concluido(r.mensagem);
    location.replace(LISTA);
  });
  $('botao-reajustar').addEventListener('click', async () => {
    const r = await Api.get(P.URL_TABELAS, { idEmpreendimento: tabela.ID_EMPREENDIMENTO });
    if (!(await Mensagens.tratar(r))) return;
    const id = await P.nova({ obras: [{ ID_EMPREENDIMENTO: tabela.ID_EMPREENDIMENTO, NOME: tabela.EMPREENDIMENTO, ATIVO: true }], tabelas: r.dados || [], idObra: tabela.ID_EMPREENDIMENTO });
    if (id) location.href = '/imob/tabela-preco.html?id=' + id;
  });
  $('link-voltar').addEventListener('click', async (e) => {
    e.preventDefault();
    if (alterados().length && !(await Mensagens.confirmar('Descartar alterações?', 'Há preços digitados que ainda não foram gravados. Eles serão perdidos.', 'Descartar'))) return;
    location.href = LISTA;
  });

  // ---------- Saídas ----------
  const opcoesSaida = { idEmpresa: () => obra && obra.ID_EMPRESA, antes: semPrecosPorGravar };
  const nomeArquivo = (inicio) => inicio + ' ' + tabela.EMPREENDIMENTO + ' ' + P.mes(tabela.MES_BASE).replace('/', '-');
  const modeloInterno = () => ({
    titulo: 'Tabela de preços', subtitulo: tabela.EMPREENDIMENTO + ' · mês-base ' + P.mes(tabela.MES_BASE) + ' · ' + tabela.SITUACAO_NOME, arquivo: nomeArquivo('Tabela de preços'), orientacao: 'PAISAGEM',
    filtros: [{ rotulo: 'Origem', valor: P.origem(tabela) }, { rotulo: 'Condição da obra', valor: resumo(partesDe(null)) }].filter((f) => f.valor), quadros: [],
    colunas: [{ titulo: 'Unidade', tipo: 'texto' }, { titulo: 'Bloco', tipo: 'texto' }, { titulo: 'Pavimento', tipo: 'texto' }, { titulo: 'Situação', tipo: 'texto' }, { titulo: 'Privativa (m²)', tipo: 'numero' },
      { titulo: 'Antes (R$)', tipo: 'moeda' }, { titulo: 'Preço (R$)', tipo: 'moeda' }, { titulo: 'Variação (%)', tipo: 'numero' }, { titulo: 'R$/m²', tipo: 'moeda', somar: false }, { titulo: 'Condição', tipo: 'texto' }],
    linhas: itens.map((i) => [i.NOME, i.BLOCO, i.PAVIMENTO_NOME, i.ATIVO ? i.SITUACAO_NOME : 'Desativada', i.AREA_PRIVATIVA, i.PRECO_ANTERIOR, i.PRECO, i.VARIACAO_PERC, i.PRECO_M2,
      i.PRECO === null ? '' : i.CONDICAO_PROPRIA ? 'Própria' : 'Da obra']),
    total: true
  });
  /** Para o cliente: só as disponíveis, com as parcelas em reais; nada interno (situação, preço de antes, observação). */
  async function modeloCliente() {
    const r = await Api.get(URL_TABELA + '/planos');
    if (!(await Mensagens.tratar(r))) return null;
    const venda = itens.filter((i) => i.PRECO !== null && i.ATIVO && i.SITUACAO === 'DISPONIVEL');
    if (!venda.length) { await Mensagens.alerta('Nenhuma unidade disponível nesta tabela.', 'ATENCAO'); return null; }
    const planos = new Map(venda.map((i) => [i.ID_UNIDADE, []]));
    for (const p of r.dados || []) if (planos.has(p.ID_UNIDADE)) planos.get(p.ID_UNIDADE).push(p);
    const blocos = venda.some((i) => i.BLOCO);
    return {
      titulo: 'Tabela de preços', subtitulo: tabela.EMPREENDIMENTO + ' · ' + P.mes(tabela.MES_BASE), arquivo: nomeArquivo('Preços'), orientacao: 'PAISAGEM', filtros: [], quadros: [],
      colunas: [{ titulo: 'Unidade', tipo: 'texto', largura: 14 }, ...(blocos ? [{ titulo: 'Bloco', tipo: 'texto', largura: 10 }] : []), { titulo: 'Pavimento', tipo: 'texto', largura: 13 },
        { titulo: 'Área privativa (m²)', tipo: 'numero', largura: 12 }, { titulo: 'Vagas', tipo: 'texto', largura: 10 }, { titulo: 'Preço (R$)', tipo: 'moeda', largura: 14, somar: false },
        { titulo: 'Condição de pagamento (R$)', tipo: 'texto', largura: 60 }],
      linhas: venda.map((i) => [i.NOME, ...(blocos ? [i.BLOCO] : []), i.PAVIMENTO_NOME, i.AREA_PRIVATIVA, i.VAGAS, i.PRECO, P.textoPlano(planos.get(i.ID_UNIDADE))]),
      total: false
    };
  }

  if (!(await carregar())) { location.href = LISTA; return; }
  Saidas.ligar($('botao-exportar'), acoes, modeloInterno, opcoesSaida);
  if (tabela.SITUACAO === 'VIGENTE') Saidas.ligar($('botao-cliente'), acoes, modeloCliente, opcoesSaida);
  // A empresa da obra só serve ao rodapé dos e-mails: sem ela, vale a principal
  Api.get('/api/imob/empreendimentos').then((r) => { obra = r.sucesso ? (r.dados || []).find((o) => o.ID_EMPREENDIMENTO === tabela.ID_EMPREENDIMENTO) || null : null; });
  const pedida = location.hash ? $('aba-' + location.hash.substring(1)) : null;
  abrirAba(pedida && !pedida.hidden && pedida.classList.contains('aba') ? pedida : $('aba-precos'));
  if (edita && !pedida) { const primeiro = document.querySelector('.campo-preco'); if (primeiro) primeiro.focus(); }
});
