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
               automática (prévia e gravação). 04i3d1: confirmar a linha com
               um ou mais movimentos (sugestões ou escolher outros, soma na hora)
               e aceitar as de alta confiança. 04i3d2: desfazer (conciliada), ignorar
               (pendente; devolução em par ignora as duas) e voltar a pendente.
               04i4 (02/12/2026): "Lançar" na linha pendente (ficha com parceiro,
               centro, conta do plano, histórico, forma; preenchida pela regra
               de classificação; aprende a regra), "Lançar pelas regras" (várias
               linhas de uma vez, prévia antes) e o cartão "Regras de
               classificação" (lista, nova, alterar, desativar, excluir).
               Endereço: ?conta=ID[&de=aaaa-mm-dd&ate=aaaa-mm-dd].
               P39d (13/12/2026): menu Saídas (imprimir, PDF, Excel, e-mail) no lugar do Exportar CSV.
               BA-b (19/12/2026): baixa automática depois de importar o OFX: prévia das
               linhas com uma única conta a receber de mesmo valor, mesma empresa e
               vencimento próximo (POST /api/banco/conciliacao/baixa-auto/conferir); a
               pessoa confirma as marcadas com um clique (POST .../baixa-auto). Nada é
               baixado sem a confirmação.
               BA-c (19/12/2026): botão "Baixa automática" (a qualquer hora, todas as
               pendentes da conta), aba "Baixas automáticas" (situação BAIXA_AUTO) e
               "Estornar a baixa automática" na linha (POST .../baixa-auto/estornar:
               desfaz a conciliação e estorna a baixa numa só gravação).
               B4d2b (23/12/2026): linha que é a soma de vários recebimentos (ex.:
               vários boletos num crédito só): etiqueta "Soma de N", os recebimentos
               no detalhe com a soma, "Conciliar com estes N" (um clique, pela rotina
               de confirmar de sempre) e "Conferir ou trocar" (janela já marcada).
               No "Lançar pelas regras" essa linha vem desmarcada, com o aviso.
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
  const podeAlterar = acoes.has('ALTERAR');
  $('lancar-regras').hidden = !podeAlterar;
  $('baixa-auto').hidden = !podeAlterar;
  $('nova-regra').hidden = !acoes.has('INCLUIR');
  const FORMAS = [['', 'A sugerida pelo extrato'], ['PIX', 'PIX'], ['BOLETO', 'Boleto'], ['TED', 'TED'], ['DOC', 'DOC'], ['DEBITO', 'Débito em conta'],
    ['DINHEIRO', 'Dinheiro'], ['CHEQUE', 'Cheque'], ['CARTAO', 'Cartão'], ['OUTRA', 'Outra']];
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

  const seletor = Seletor.criar($('seletor-conta'), { tipo: 'CONTA', rotulo: 'Conta a conciliar', aoMudar: () => { carregar(); if (!$('cartao-regras').hidden) carregarRegras(); } });

  // ------------------------------------------------------------ resumo
  const classeValor = (v) => 'contador-valor' + (Number(v) < 0 ? ' valor-negativo' : '');
  function valor(id, v) {
    $(id).textContent = v === null || v === undefined ? '–' : Util.moeda(v);
    $(id).className = classeValor(v);
  }

  function desenharResumo() {
    const aviso = $('aviso-conta');
    if (!resumo) { $('altas').hidden = true; $('resumo').hidden = true; aviso.hidden = true; $('resumo-arquivo').textContent = ''; return; }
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

    $('altas').hidden = !podeAlterar;
    $('altas').disabled = !(resumo.QTD_ALTAS > 0);
    $('altas').dataset.dica = resumo.QTD_ALTAS > 0
      ? 'Mostra as ' + resumo.QTD_ALTAS + ' linhas que têm um único movimento do sistema muito parecido (alta confiança) para você aceitar de uma vez, desmarcando as que não quiser.'
      : 'Nenhuma sugestão de alta confiança agora. Aparece quando uma linha pendente tem um único movimento muito parecido (mesmo valor, data perto) que só serve para ela.';
    $('altas').textContent = 'Aceitar as de alta confiança (' + resumo.QTD_ALTAS + ')';
    const qtd = { PENDENTE: resumo.QTD_PENDENTES, SUGESTAO: resumo.QTD_SUGESTAO, SEM_PAR: resumo.QTD_SEM_PAR, CONCILIADA: resumo.QTD_CONCILIADAS, IGNORADA: resumo.QTD_IGNORADAS };
    for (const b of $('situacoes').querySelectorAll('button')) {
      const s = b.querySelector('[data-qtd]');
      if (s) s.textContent = '(' + (qtd[b.dataset.situacao] ?? 0) + ')';
    }
  }

  // ------------------------------------------------------------ linhas
  function rotuloSituacao(l) {
    if (l.SITUACAO === 'CONCILIADA') return Util.el('span', 'etiqueta etiqueta-conciliado', l.BAIXA_AUTO ? 'Baixa automática' : 'Conciliada');
    if (l.SITUACAO === 'IGNORADA') {
      const e = Util.el('span', 'etiqueta etiqueta-estornado', 'Ignorada');
      if (l.MOTIVO) e.dataset.dica = 'Motivo: ' + l.MOTIVO + (l.USUARIO_SITUACAO ? ' (' + l.USUARIO_SITUACAO + ', ' + Util.dataHora(l.DT_SITUACAO) + ')' : '');
      return e;
    }
    if (l.QTD_CONJUNTO > 0) {
      const e = Util.el('span', 'etiqueta etiqueta-pendencia', 'Soma de ' + l.QTD_CONJUNTO);
      e.dataset.dica = explicaConjunto(l);
      return e;
    }
    if (l.QTD_SUGESTOES > 0) return Util.el('span', 'etiqueta etiqueta-pendencia', l.QTD_SUGESTOES === 1 ? '1 sugestão' : l.QTD_SUGESTOES + ' sugestões');
    if (l.ID_DEVOLUCAO_PAR) return Util.el('span', 'etiqueta etiqueta-pendencia', 'Devolução');
    return Util.el('span', 'etiqueta etiqueta-apaga', 'Sem par');
  }

  const lista = (texto) => { try { return JSON.parse(texto || '[]'); } catch { return []; } };
  const descMov = (m) => Util.data(m.data) + ' · ' + Util.moeda(m.valor) + ' · ' + (m.pessoa || m.historico || '') + (m.documento ? ' · ' + m.documento : '');

  // B4d2b: linha que é a soma de vários recebimentos (BANCO.fn_BANCO_Conciliacao_Conjuntos)
  function explicaConjunto(l) {
    const n = l.QTD_CONJUNTO;
    if (l.CONJUNTO_ORIGEM === 'RETORNO')
      return (l.CONJUNTO_TUDO ? 'Os ' + n + ' boletos que o retorno do banco creditou neste dia somam o valor desta linha.'
        : 'Entre os boletos que o retorno do banco creditou neste dia, só estes ' + n + ' somam o valor desta linha.');
    return (l.CONJUNTO_TUDO ? 'Os ' + n + ' recebimentos deste dia somam o valor desta linha.'
      : 'Entre os recebimentos deste dia, só estes ' + n + ' somam o valor desta linha.') + ' Confira os nomes antes de conciliar.';
  }

  function resumoSistema(l) {
    if (l.SITUACAO === 'CONCILIADA') {
      const ms = lista(l.MOVIMENTOS);
      return ms.length === 1 ? descMov(ms[0]) : ms.length + ' movimentos';
    }
    if (l.SITUACAO === 'PENDENTE') {
      if (l.QTD_CONJUNTO > 0) {
        const nomes = [...new Set(lista(l.CONJUNTO).map((m) => m.pessoa || m.historico || ''))].filter(Boolean);
        return l.QTD_CONJUNTO + (l.CONJUNTO_ORIGEM === 'RETORNO' ? ' boletos: ' : ' recebimentos: ') + nomes.slice(0, 3).join(', ') + (nomes.length > 3 ? ' e mais ' + (nomes.length - 3) : '');
      }
      const ss = lista(l.SUGESTOES);
      if (ss.length) return descMov(ss[0]);
      if (l.ID_REGRA) return 'Regra: ' + l.REGRA_RESUMO + (l.REGRA_AUTOMATICA ? ' (lança sozinha)' : '');
      if (l.LIQUIDACAO) return 'Parece liquidação de cobrança: use "Procurar outros movimentos"';
      return '';
    }
    return '';
  }

  function blocoConjunto(l, conjunto) {
    const bloco = Util.el('div', 'conjunto');
    const cab = Util.el('strong', null, (l.CONJUNTO_ORIGEM === 'RETORNO' ? 'Boletos do retorno do banco' : 'Recebimentos do dia') + ' que somam esta linha:');
    cab.dataset.parametro = 'BANCO_CONCILIA_SOMA_MAX';
    bloco.append(cab, Util.el('p', 'texto-apagado', explicaConjunto(l)));
    const ul = Util.el('ul');
    for (const m of conjunto) {
      const li = Util.el('li', null, descMov(m));
      if (m.idLancamento) {
        const a = Util.el('a', null, ' abrir lançamento');
        a.href = '/fin/lancamento.html?id=' + encodeURIComponent(m.idLancamento);
        li.append(' ·', a);
      }
      ul.append(li);
    }
    const soma = conjunto.reduce((s, m) => s + Math.round(Number(m.valor) * 100), 0) / 100;
    bloco.append(ul, Util.el('p', 'conjunto-soma', 'Soma: ' + Util.moeda(soma) + ' · valor da linha: ' + Util.moeda(l.VALOR)));
    if (podeAlterar && !l.ANTES_SALDO_INICIAL) {
      const barra = Util.el('div', 'grupo-botoes');
      const ok = Util.el('button', 'botao botao-pequeno botao-principal', 'Conciliar com estes ' + conjunto.length);
      ok.type = 'button';
      ok.dataset.dica = 'Liga esta linha do extrato aos ' + conjunto.length + ' recebimentos acima, de uma vez. Dá para desfazer depois, pela linha.';
      ok.addEventListener('click', async (e) => {
        e.stopPropagation();
        ok.disabled = true;
        try { await confirmarLinha(l, conjunto.map((m) => m.idMovimento)); } finally { ok.disabled = false; }
      });
      const trocar = Util.el('button', 'botao botao-pequeno', 'Conferir ou trocar');
      trocar.type = 'button';
      trocar.dataset.dica = 'Abre a lista dos recebimentos sem conciliar perto desta data, com estes já marcados, para você desmarcar ou marcar outros. A soma tem que bater com a linha.';
      trocar.addEventListener('click', (e) => { e.stopPropagation(); procurarMovimentos(l, undefined, undefined, conjunto.map((m) => m.idMovimento)); });
      barra.append(ok, trocar);
      bloco.append(barra);
    }
    return bloco;
  }

  function detalhe(l) {
    const tr = Util.el('tr', 'linha-detalhe');
    const td = Util.el('td');
    td.colSpan = 7;
    const itens = l.SITUACAO === 'CONCILIADA' ? lista(l.MOVIMENTOS) : lista(l.SUGESTOES);
    const conjunto = l.SITUACAO === 'PENDENTE' && l.QTD_CONJUNTO > 0 ? lista(l.CONJUNTO) : [];
    if (conjunto.length) td.append(blocoConjunto(l, conjunto));
    const titulo = l.SITUACAO === 'CONCILIADA' ? 'Movimentos ligados a esta linha' : conjunto.length ? 'Outros movimentos parecidos (mesmo valor da linha)' : 'Movimentos parecidos no sistema';
    if (itens.length || !conjunto.length) td.append(Util.el('strong', null, itens.length ? titulo + ':' : (l.SITUACAO === 'PENDENTE' ? 'Nenhum movimento parecido no sistema.' : 'Sem movimentos ligados.')));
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
    if (l.SITUACAO === 'PENDENTE' && podeAlterar && !l.ANTES_SALDO_INICIAL) {
      const barra = Util.el('div', 'grupo-botoes');
      if (itens.length) {
        const b1 = Util.el('button', 'botao botao-pequeno' + (conjunto.length ? '' : ' botao-principal'), itens.length === 1 ? 'Confirmar esta sugestão' : 'Escolher entre as sugestões');
        b1.type = 'button';
        b1.dataset.dica = 'Liga esta linha do extrato ao movimento sugerido. Com várias sugestões, você marca quais.';
        b1.addEventListener('click', (e) => { e.stopPropagation(); escolherMovimentos(l, itens.map(paraMovimento)); });
        barra.append(b1);
      }
      const b2 = Util.el('button', 'botao botao-pequeno' + (l.LIQUIDACAO && !conjunto.length ? ' botao-principal' : ''), 'Procurar outros movimentos');
      b2.type = 'button';
      b2.dataset.dica = 'Lista os movimentos do sistema ainda sem conciliar perto desta data (30 dias antes e depois) para você marcar um ou mais. A soma tem que bater com o valor da linha.';
      b2.addEventListener('click', (e) => { e.stopPropagation(); procurarMovimentos(l); });
      barra.append(b2);
      const b2c = Util.el('button', 'botao botao-pequeno', l.VALOR < 0 ? 'Baixar conta a pagar' : 'Baixar conta a receber');
      b2c.type = 'button';
      b2c.dataset.dica = 'Para quando a conta já existe no sistema, em aberto: mostra as contas com vencimento perto desta data (as de valor igual primeiro). A conta marcada fica paga (ou recebida) nesta conta e data, e a linha fica conciliada.';
      b2c.addEventListener('click', (e) => { e.stopPropagation(); baixarPelaLinha(l); });
      barra.append(b2c);
      const b2d = Util.el('button', 'botao botao-pequeno', 'Transferência');
      b2d.type = 'button';
      b2d.dataset.dica = 'Para resgate ou aplicação financeira e transferência entre contas do grupo: lança a transferência entre esta conta e a outra que você escolher, na data e no valor da linha, e concilia. Não entra como receita nem despesa.';
      b2d.addEventListener('click', (e) => { e.stopPropagation(); transferirPelaLinha(l); });
      barra.append(b2d);
      const b2b = Util.el('button', 'botao botao-pequeno', 'Juntar com outras linhas');
      b2b.type = 'button';
      b2b.dataset.dica = 'Para quando várias linhas do extrato correspondem a um movimento só no sistema (ex.: pagamento em lote antigo, uma saída pelo total no sistema e um pagamento por linha no banco): marque as outras linhas e depois o movimento. A soma das linhas tem que bater com a dos movimentos.';
      b2b.addEventListener('click', (e) => { e.stopPropagation(); juntarLinhas(l); });
      barra.append(b2b);
      const b3 = Util.el('button', 'botao botao-pequeno' + (!itens.length && !conjunto.length && !l.LIQUIDACAO ? ' botao-principal' : ''), 'Lançar');
      b3.type = 'button';
      b3.dataset.dica = 'Para linha que não existe no sistema (tarifa, IOF, PIX avulso, rendimento): cria o lançamento já pago ou recebido nesta conta e data e concilia. '
        + (l.ID_REGRA ? 'A ficha já vem preenchida pela regra de classificação.' : 'O sistema aprende a classificação para as próximas vezes.');
      b3.addEventListener('click', (e) => { e.stopPropagation(); lancarLinha(l); });
      barra.append(b3);
      if (l.LIQUIDACAO && !conjunto.length) td.append(Util.el('p', 'aviso-faixa aviso-aviso', 'Esta linha parece liquidação de cobrança (o banco credita junto as parcelas recebidas no dia). O normal é "Procurar outros movimentos" e marcar as baixas das parcelas; lançar aqui pode duplicar a receita.'));
      if (l.ID_REGRA && !itens.length && !conjunto.length) td.append(Util.el('p', 'texto-apagado', 'Regra de classificação: ' + l.REGRA_RESUMO + '.'));
      td.append(barra);
    }
    if (podeAlterar && !l.ANTES_SALDO_INICIAL) {
      const barra2 = Util.el('div', 'grupo-botoes');
      const botao = (texto, dica, fn) => {
        const b = Util.el('button', 'botao botao-pequeno', texto);
        b.type = 'button'; b.dataset.dica = dica;
        b.addEventListener('click', (e) => { e.stopPropagation(); fn(); });
        barra2.append(b);
      };
      if (l.SITUACAO === 'CONCILIADA' && l.BAIXA_AUTO) botao('Estornar a baixa automática', 'A conta foi baixada pela baixa automática e não era esta? Estorna a baixa (a conta volta a ficar em aberto) e a linha volta a pendente, para baixar a conta certa. Pede o motivo.', () => estornarBaixaAuto(l));
      if (l.SITUACAO === 'CONCILIADA') botao('Desfazer a conciliação', 'Solta esta linha dos movimentos ligados; ela volta a pendente. Pede o motivo.', () => mudarSituacao('DESFAZER', [l.ID_EXTRATO_LINHA]));
      if (l.SITUACAO === 'PENDENTE') botao('Ignorar', 'Marca esta linha para não conciliar (ex.: lançamento do banco que não entra no sistema). Pede o motivo.', () => mudarSituacao('IGNORAR', [l.ID_EXTRATO_LINHA]));
      if (l.SITUACAO === 'PENDENTE' && l.ID_DEVOLUCAO_PAR) botao('Ignorar com a devolução', 'Esta linha e a devolução do mesmo valor se anulam: ignora as duas com o mesmo motivo.', () => mudarSituacao('IGNORAR', [l.ID_EXTRATO_LINHA, l.ID_DEVOLUCAO_PAR], 'Saída e devolução do mesmo valor pelo banco'));
      if (l.SITUACAO === 'IGNORADA') botao('Voltar a pendente', 'Tira a marca de ignorada; a linha volta para conciliar.', () => mudarSituacao('REABRIR', [l.ID_EXTRATO_LINHA]));
      if (barra2.childElementCount) td.append(barra2);
    }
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
    const comRegra = linhas.filter((l) => l.SITUACAO === 'PENDENTE' && l.ID_REGRA && !l.ANTES_SALDO_INICIAL).length;
    $('lancar-regras').disabled = comRegra === 0;
    $('lancar-regras').textContent = 'Lançar pelas regras (' + comRegra + ')';
    $('lancar-regras').dataset.dica = comRegra
      ? 'Lança de uma vez as ' + comRegra + ' linhas pendentes desta lista que têm regra de classificação: cria o lançamento já pago ou recebido e concilia. Mostra a lista para desmarcar e uma prévia antes de gravar.'
      : 'Nenhuma linha pendente desta lista tem regra de classificação. As regras nascem quando você lança uma linha (botão "Lançar" no detalhe) ou pelo botão "Regras de classificação".';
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

  // ------------------------------------------------------------ confirmar (04i3d1)
  const paraMovimento = (m) => ({ id: m.idMovimento, data: m.data, valor: Number(m.valor), texto: (m.pessoa || m.historico || '') + (m.documento ? ' · ' + m.documento : ''), confianca: m.confianca || '' });

  /* Janela com lista de marcar. itens = [{id, data, valor, texto, confianca, marcado}];
     alvo (opcional) = valor que a soma dos marcados tem que dar. Devolve os ids marcados ou null.
     sobra (P09c) = com um só marcado, a linha pode ser maior: a diferença vira crédito do cliente. */
  function janelaEscolha({ titulo, explicacao, itens, alvo, textoBotao, procurar, sobra }) {
    return new Promise((resolver) => {
      const janela = document.createElement('dialog');
      janela.className = 'janela janela-larga';
      const topo = Util.el('div', 'janela-topo');
      topo.append(Util.el('h2', null, titulo));
      const corpo = Util.el('div', 'janela-escolha');
      if (explicacao) corpo.append(Util.el('p', null, explicacao));
      let filtro = null;
      if (procurar) {
        filtro = document.createElement('input');
        filtro.type = 'search'; filtro.placeholder = 'Procurar no histórico, parceiro, documento ou valor'; filtro.className = 'campo-largo';
        corpo.append(filtro);
      }
      const ul = Util.el('ul', 'lista-escolha');
      const soma = Util.el('div', 'soma-escolha');
      const marcados = new Set(itens.filter((i) => i.marcado).map((i) => i.id));
      const atualizarSoma = () => {
        if (alvo === undefined) { soma.textContent = marcados.size + (marcados.size === 1 ? ' marcado' : ' marcados'); ok.disabled = marcados.size === 0; return; }
        const t = itens.filter((i) => marcados.has(i.id)).reduce((a, i) => a + i.valor, 0);
        const bate = Math.abs(t - alvo) < 0.005;
        const credito = sobra && marcados.size === 1 && alvo - t > 0.005;
        soma.textContent = 'Soma dos marcados: ' + Util.moeda(t) + ' · valor da linha: ' + Util.moeda(alvo) + (bate ? ' · confere' : credito ? ' · o cliente pagou ' + Util.moeda(alvo - t) + ' a mais: depois da multa e dos juros, se houver, a sobra vira crédito dele' : ' · falta ' + Util.moeda(alvo - t));
        soma.classList.toggle('valor-negativo', !bate && !credito);
        ok.disabled = !bate && !credito;
      };
      const desenhar = () => {
        ul.replaceChildren();
        const t = filtro ? filtro.value.trim().toLowerCase() : '';
        const visiveis = itens.filter((i) => !t || (i.texto + ' ' + Util.moeda(i.valor) + ' ' + Util.data(i.data)).toLowerCase().includes(t));
        if (!visiveis.length) ul.append(Util.el('li', 'vazio', 'Nenhum movimento para mostrar.'));
        for (const i of visiveis.slice(0, 200)) {
          const li = Util.el('li');
          const rot = Util.el('label', 'marcacao');
          const cx = document.createElement('input');
          cx.type = 'checkbox'; cx.checked = marcados.has(i.id);
          cx.addEventListener('change', () => { if (cx.checked) marcados.add(i.id); else marcados.delete(i.id); atualizarSoma(); });
          rot.append(cx, ' ');
          if (i.confianca) rot.append(Util.el('span', 'etiqueta ' + (i.confianca === 'ALTA' ? 'etiqueta-conciliado' : 'etiqueta-pendencia'), i.confianca === 'ALTA' ? 'Alta' : 'Média'), ' ');
          rot.append(Util.data(i.data) + ' · ', Util.el('span', i.valor < 0 ? 'valor-negativo' : null, Util.moeda(i.valor)), ' · ' + i.texto);
          li.append(rot);
          ul.append(li);
        }
      };
      corpo.append(ul, soma);
      const barra = Util.el('div', 'janela-botoes');
      const cancelar = Util.el('button', 'botao', 'Cancelar'); cancelar.type = 'button';
      const ok = Util.el('button', 'botao botao-principal', textoBotao); ok.type = 'button';
      barra.append(cancelar, ok);
      const fechar = (v) => { janela.close(); janela.remove(); resolver(v); };
      cancelar.addEventListener('click', () => fechar(null));
      ok.addEventListener('click', () => fechar([...marcados]));
      janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(null); });
      if (filtro) filtro.addEventListener('input', Util.atrasar(desenhar, 200));
      janela.append(topo, corpo, barra);
      document.body.append(janela);
      desenhar(); atualizarSoma();
      janela.showModal();
      if (filtro) filtro.focus();
    });
  }

  async function confirmarLinha(l, movimentos, extras) {
    const pedido = { idExtratoLinha: l.ID_EXTRATO_LINHA, movimentos, avisosConfirmados: [], linhasExtras: extras || [] };
    const p = await Api.post('/api/banco/conciliacao/confirmar/conferir', pedido);
    const avisos = p.dados && Array.isArray(p.dados.avisos) ? p.dados.avisos : [];
    if (!p.sucesso && !avisos.length) { await Mensagens.tratar(p); return; }
    if (avisos.length) {
      const r = await Mensagens.avisos(avisos, { titulo: 'Confira antes de conciliar' });
      if (!r) return;
      pedido.avisosConfirmados = r.confirmados;
    }
    const g = await Api.post('/api/banco/conciliacao/confirmar', pedido);
    if (!(await Mensagens.tratar(g))) return;
    await Mensagens.concluido(g.mensagem || 'Linha conciliada.');
    await carregar();
  }

  async function escolherMovimentos(l, itens) {
    if (itens.length === 1) itens[0].marcado = true;
    const ids = await janelaEscolha({
      titulo: 'Conciliar a linha de ' + Util.data(l.DT_LANCAMENTO) + ' · ' + Util.moeda(l.VALOR),
      explicacao: l.HISTORICO + (l.DOCUMENTO ? ' · ' + l.DOCUMENTO : ''),
      itens, alvo: Number(l.VALOR), textoBotao: 'Conciliar'
    });
    if (ids && ids.length) await confirmarLinha(l, ids);
  }

  // R09 (M8): transferência pela linha do extrato (resgate, aplicação, entre contas)
  function transferirPelaLinha(l, idOutraSugerida) {
    const v = Number(l.VALOR);
    const entrada = v > 0;
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-baixa';
    const topo = Util.el('div', 'janela-topo');
    topo.append(Util.el('h2', null, 'Transferência de ' + Util.moeda(Math.abs(v)) + ' em ' + Util.data(l.DT_LANCAMENTO)));
    const explica = Util.el('p', 'janela-texto', 'Extrato: ' + l.HISTORICO + (l.DOCUMENTO ? ' · ' + l.DOCUMENTO : '') + '.\n'
      + (entrada ? 'O dinheiro entrou nesta conta vindo da conta que você escolher (ex.: resgate da aplicação).'
                 : 'O dinheiro saiu desta conta para a conta que você escolher (ex.: aplicação).')
      + ' O sistema lança a transferência e concilia esta linha. Não entra como receita nem despesa.');
    const grade = Util.el('div', 'grade');
    const outra = seletorJanela('CONTA', entrada ? 'Veio da conta' : 'Foi para a conta');
    const hist = document.createElement('input'); hist.maxLength = 200; hist.value = l.HISTORICO || '';
    const lembrar = document.createElement('input'); lembrar.type = 'checkbox'; lembrar.checked = true;
    const labLembrar = Util.el('label', 'marcacao', ''); labLembrar.append(lembrar, ' Lembrar para as próximas linhas com este histórico');
    labLembrar.dataset.dica = 'Grava a regra de classificação do tipo transferência: nas próximas vezes a linha igual já vem com a outra conta e pode ir no "Lançar pelas regras".';
    const marcasT = Util.el('div', 'campo s-4 marcacoes'); marcasT.append(labLembrar);
    grade.append(
      campoJanela((entrada ? 'Veio da conta' : 'Foi para a conta') + ' *', 'A outra ponta da transferência (ex.: a conta de aplicação, mesmo com o número igual ao da corrente). Obrigatória.', outra.div, 's-4'),
      campoJanela('Histórico', 'Texto da transferência. Já vem o do extrato.', hist, 's-4'),
      marcasT);
    const barra = Util.el('div', 'janela-botoes');
    const cancelar = Util.el('button', 'botao', 'Cancelar'); cancelar.type = 'button';
    const ok = Util.el('button', 'botao botao-principal', 'Lançar a transferência'); ok.type = 'button';
    barra.append(cancelar, ok);
    janela.append(topo, explica, grade, barra);
    document.body.append(janela);
    const fechar = () => { janela.close(); janela.remove(); };
    cancelar.addEventListener('click', fechar);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    janela.showModal();
    if (idOutraSugerida) outra.s.definir(idOutraSugerida); else outra.s.focar();
    ok.addEventListener('click', async () => {
      if (!outra.s.valor()) { await Mensagens.alerta('Escolha a outra conta da transferência.', 'ATENCAO', { foco: outra.s.campo }); return; }
      if (outra.s.valor() === seletor.valor()) { await Mensagens.alerta('A outra conta tem que ser diferente desta.', 'ATENCAO', { foco: outra.s.campo }); return; }
      const corpo = { idExtratoLinha: l.ID_EXTRATO_LINHA, idOutraConta: outra.s.valor(), historico: hist.value.trim(), avisosConfirmados: [], motivo: null, lembrarRegra: lembrar.checked };
      ok.disabled = true;
      try {
        let previa = true;
        for (let volta = 0; volta < 4; volta++) {
          const g = await Api.post('/api/banco/conciliacao/transferir' + (previa ? '/conferir' : ''), corpo);
          const todos = g.dados && Array.isArray(g.dados.avisos) ? g.dados.avisos : [];
          const novos = todos.filter((a) => a.nivel === 'BLOQUEIO' || (a.nivel === 'MOTIVO' && !corpo.motivo) || (a.nivel === 'AVISO' && !corpo.avisosConfirmados.includes(a.codigo)));
          if (!g.sucesso && !novos.length) { await Mensagens.tratar(g); return; }
          if (novos.length) {
            const resposta = await Mensagens.avisos(todos, { titulo: 'Confira antes de transferir' });
            if (!resposta) return;
            corpo.avisosConfirmados = [...new Set([...corpo.avisosConfirmados, ...resposta.confirmados])];
            if (resposta.motivo) corpo.motivo = resposta.motivo;
            continue;
          }
          if (previa) { previa = false; continue; }
          fechar();
          await Mensagens.concluido(g.mensagem || 'Transferência lançada e linha conciliada.');
          await carregar();
          if (!$('cartao-regras').hidden) await carregarRegras();
          return;
        }
        await Mensagens.alerta('Os avisos mudaram durante a gravação. Confira e tente de novo.', 'ATENCAO');
      } finally {
        ok.disabled = false;
      }
    });
  }

  // R06 (M7): baixar pela linha do extrato a conta em aberto
  async function baixarPelaLinha(l) {
    const v = Number(l.VALOR);
    const r = await Api.get('/api/banco/conciliacao/parcelas/' + encodeURIComponent(l.ID_EXTRATO_LINHA));
    if (!(await Mensagens.tratar(r))) return;
    const lista = r.dados || [];
    if (!lista.length) {
      await Mensagens.alerta('Nenhuma conta ' + (v < 0 ? 'a pagar' : 'a receber') + ' em aberto com vencimento perto desta data. Use "Procurar outros movimentos" (se já foi baixada) ou "Lançar".', 'ATENCAO');
      return;
    }
    const sinal = v < 0 ? -1 : 1;
    const itens = lista.map((p) => ({
      id: p.ID_PARCELA, data: p.DT_VENCIMENTO, valor: sinal * Number(p.SALDO), marcado: false,
      confianca: p.VALOR_IGUAL ? 'ALTA' : '',
      texto: (p.PARCEIRO || p.HISTORICO || '') + ' · parc. ' + p.PARCELA + (p.DOCUMENTO ? ' · ' + p.DOCUMENTO : '') + (p.MESMA_EMPRESA ? '' : ' · ' + p.EMPRESA)
    }));
    const iguais = itens.filter((i) => i.confianca === 'ALTA');
    if (iguais.length === 1) iguais[0].marcado = true;
    const ids = await janelaEscolha({
      titulo: 'Baixar pela linha de ' + Util.data(l.DT_LANCAMENTO) + ' · ' + Util.moeda(v),
      explicacao: l.HISTORICO + (l.DOCUMENTO ? ' · ' + l.DOCUMENTO : '') + '. Contas em aberto com vencimento perto desta data ("Alta" = saldo igual ao valor da linha). A data mostrada é o vencimento. ' + (v > 0 ? 'Se o cliente pagou a mais, marque só a conta dele. ' : '') + 'Com só juros, multa ou desconto, baixe pela ficha do lançamento e depois concilie.',
      itens, alvo: v, textoBotao: 'Baixar e conciliar', procurar: true, sobra: v > 0
    });
    if (!ids || !ids.length) return;
    const corpo = { idExtratoLinha: l.ID_EXTRATO_LINHA, parcelas: ids, avisosConfirmados: [], motivo: null };
    let previa = true;
    for (let volta = 0; volta < 4; volta++) {
      const g = await Api.post('/api/banco/conciliacao/baixar' + (previa ? '/conferir' : ''), corpo);
      const todos = g.dados && Array.isArray(g.dados.avisos) ? g.dados.avisos : [];
      const novos = todos.filter((a) => a.nivel === 'BLOQUEIO' || (a.nivel === 'MOTIVO' && !corpo.motivo) || (a.nivel === 'AVISO' && !corpo.avisosConfirmados.includes(a.codigo)));
      if (!g.sucesso && !novos.length) { await Mensagens.tratar(g); return; }
      if (novos.length) {
        const resposta = await Mensagens.avisos(todos, { titulo: 'Confira antes de baixar' });
        if (!resposta) return;
        corpo.avisosConfirmados = [...new Set([...corpo.avisosConfirmados, ...resposta.confirmados])];
        if (resposta.motivo) corpo.motivo = resposta.motivo;
        continue;
      }
      if (previa) {
        if (!(await Mensagens.confirmar('Baixar?', (v < 0 ? 'Pagamento' : 'Recebimento') + ' de ' + Util.moeda(Math.abs(v)) + ' em ' + Util.data(l.DT_LANCAMENTO)
          + ' (' + ids.length + (ids.length === 1 ? ' conta' : ' contas') + '), nesta conta, conciliado com a linha do extrato.', 'Baixar'))) return;
        previa = false;
        continue;
      }
      await Mensagens.concluido(g.mensagem || 'Conta baixada e linha conciliada.');
      await carregar();
      return;
    }
    await Mensagens.alerta('Os avisos mudaram durante a gravação. Confira e tente de novo.', 'ATENCAO');
  }

  // R05 parte 2 (M6): várias linhas do extrato = um movimento do sistema
  async function juntarLinhas(l) {
    const v = Number(l.VALOR);
    const outras = linhas.filter((x) => x.ID_EXTRATO_LINHA !== l.ID_EXTRATO_LINHA && x.SITUACAO === 'PENDENTE' && !x.ANTES_SALDO_INICIAL && Math.sign(Number(x.VALOR)) === Math.sign(v));
    if (!outras.length) {
      await Mensagens.alerta('Não há outras linhas pendentes do mesmo tipo (' + (v < 0 ? 'saídas' : 'entradas') + ') na lista. Mostre "Pendentes" ou "Todas" e um período que pegue as linhas.', 'ATENCAO');
      return;
    }
    const extras = await janelaEscolha({
      titulo: 'Juntar linhas do extrato com a de ' + Util.data(l.DT_LANCAMENTO) + ' · ' + Util.moeda(v),
      explicacao: 'Marque as outras linhas do extrato que correspondem ao mesmo movimento do sistema. No passo seguinte você escolhe o movimento; a soma das linhas tem que bater com a dele.',
      itens: outras.map((x) => ({ id: x.ID_EXTRATO_LINHA, data: x.DT_LANCAMENTO, valor: Number(x.VALOR), texto: (x.HISTORICO || '') + (x.DOCUMENTO ? ' · ' + x.DOCUMENTO : '') })),
      textoBotao: 'Próximo: escolher o movimento', procurar: true
    });
    if (!extras || !extras.length) return;
    const total = Math.round((v + outras.filter((x) => extras.includes(x.ID_EXTRATO_LINHA)).reduce((s, x) => s + Number(x.VALOR), 0)) * 100) / 100;
    await procurarMovimentos(l, extras, total);
  }

  async function procurarMovimentos(l, extras, total, marcados) {
    const alvo = total !== undefined ? total : Number(l.VALOR);
    const d = new Date(l.DT_LANCAMENTO + 'T12:00:00');
    const de = new Date(d); de.setDate(de.getDate() - 30);
    const ate = new Date(d); ate.setDate(ate.getDate() + 30);
    const r = await Api.get('/api/banco/conciliacao/movimentos', { idConta: seletor.valor(), de: iso(de), ate: iso(ate) });
    if (!(await Mensagens.tratar(r))) return;
    const itens = (r.dados || []).map((m) => ({
      id: m.ID_MOVIMENTO, data: m.DT_MOVIMENTO, valor: Number(m.VALOR), marcado: !!marcados && marcados.includes(m.ID_MOVIMENTO),
      texto: (m.PESSOA || m.HISTORICO || '') + (m.DOCUMENTO ? ' · ' + m.DOCUMENTO : '') + (m.PESSOA && m.HISTORICO ? ' · ' + m.HISTORICO : '') + (m.EM_TRANSITO ? ' · cheque em trânsito' : '')
    }));
    if (marcados) itens.sort((a, b) => Number(b.marcado) - Number(a.marcado));   // os sugeridos no alto da lista
    const ids = await janelaEscolha({
      titulo: extras && extras.length
        ? 'Conciliar ' + (extras.length + 1) + ' linhas do extrato · ' + Util.moeda(alvo)
        : 'Conciliar a linha de ' + Util.data(l.DT_LANCAMENTO) + ' · ' + Util.moeda(l.VALOR),
      explicacao: l.HISTORICO + (l.DOCUMENTO ? ' · ' + l.DOCUMENTO : '') + (extras && extras.length ? ' e mais ' + extras.length + (extras.length === 1 ? ' linha' : ' linhas') : '')
        + '. Movimentos sem conciliar de ' + Util.data(iso(de)) + ' a ' + Util.data(iso(ate)) + '.',
      itens, alvo, textoBotao: 'Conciliar', procurar: true
    });
    if (ids && ids.length) await confirmarLinha(l, ids, extras);
  }

  // ------------------------------------------------------------ desfazer, ignorar, voltar (04i3d2)
  async function mudarSituacao(acao, ids, motivoPadrao) {
    const textos = {
      DESFAZER: ['Desfazer a conciliação', 'A linha volta a pendente e os movimentos ficam livres para conciliar de novo.', 'Desfazer', true],
      IGNORAR: [ids.length > 1 ? 'Ignorar as duas linhas' : 'Ignorar a linha', 'A linha fica fora da conciliação até alguém voltá-la a pendente.', 'Ignorar', true],
      REABRIR: ['Voltar a pendente', 'A linha volta para a lista de pendentes. O motivo é opcional.', 'Voltar', false]
    }[acao];
    const motivo = await Mensagens.pedirTexto(textos[0], textos[1], {
      rotulo: 'Motivo' + (textos[3] ? ' *' : ''), botao: textos[2], obrigatorio: textos[3], minimo: textos[3] ? 5 : 0, valor: motivoPadrao || ''
    });
    if (motivo === null) return;
    const g = await Api.post('/api/banco/conciliacao/situacao', { acao, linhas: ids, motivo });
    if (!(await Mensagens.tratar(g))) return;
    await Mensagens.concluido(g.mensagem || 'Feito.');
    await carregar();
  }

  // ------------------------------------------------------------ aceitar as de alta confiança (04i3d1)
  $('altas').addEventListener('click', async () => {
    const idConta = seletor.valor();
    const p = await Api.post('/api/banco/conciliacao/altas/conferir', { idConta });
    if (!(await Mensagens.tratar(p))) return;
    const pares = (p.dados && p.dados.pares) || [];
    if (!pares.length) { await Mensagens.alerta(p.mensagem || 'Nenhuma sugestão de alta confiança para aceitar.', 'ATENCAO'); return; }
    const itens = pares.map((x) => ({
      id: x.idExtratoLinha + ':' + x.idMovimento, data: String(x.data).substring(0, 10), valor: Number(x.valor), marcado: true,
      texto: x.historico + ' ⇄ ' + Util.data(String(x.dtMovimento).substring(0, 10)) + ' ' + x.historicoMovimento + (x.dias ? ' (' + x.dias + ' d)' : '') + (x.docIgual ? ' · documento igual' : '')
    }));
    const marcados = await janelaEscolha({
      titulo: 'Aceitar as sugestões de alta confiança',
      explicacao: 'Cada linha do extrato tem um único movimento do sistema com mesmo valor, data perto e (quando há) o mesmo documento. Desmarque as que não quer aceitar.',
      itens, textoBotao: 'Aceitar marcadas'
    });
    if (!marcados || !marcados.length) return;
    const g = await Api.post('/api/banco/conciliacao/altas', { idConta, pares: marcados });
    if (!(await Mensagens.tratar(g))) return;
    await Mensagens.concluido(g.mensagem || 'Sugestões aceitas.');
    await carregar();
  });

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
      const pelasRegras = g.dados && g.dados.qtdLancadasRegra ? ' ' + g.dados.qtdLancadasRegra + (g.dados.qtdLancadasRegra === 1 ? ' linha lançada' : ' linhas lançadas') + ' sozinha(s) pelas regras de classificação.' : '';
      await Mensagens.concluido((g.mensagem || 'Extrato importado.') + pelasRegras);
      if (g.dados && g.dados.idConta && g.dados.idConta !== seletor.valor()) await seletor.definir(g.dados.idConta);
      if (g.dados && g.dados.idConta) await baixaAutomatica(g.dados.idConta, g.dados.id, true);
      await carregar();
    } finally {
      $('importar').disabled = false;
    }
  });

  // ------------------------------------------------------------ baixa automática (BA-b)
  // idArquivo: só as linhas desse arquivo (depois de importar); silenciosa: sem nada a baixar, não mostra mensagem.
  async function baixaAutomatica(idConta, idArquivo, silenciosa) {
    if (!podeAlterar || !idConta) return;
    const p = await Api.post('/api/banco/conciliacao/baixa-auto/conferir', { idConta, idExtratoArquivo: idArquivo || null });
    if (!p.sucesso) { if (!silenciosa) await Mensagens.tratar(p); return; }
    const itens = Array.isArray(p.dados && p.dados.itens) ? p.dados.itens : [];
    const aptas = itens.filter((i) => i.apta);
    const fora = itens.filter((i) => !i.apta).map((i) => '• ' + Util.data(i.data) + ' ' + Util.moeda(i.valor) + ' ' + i.parceiro + ': ' + i.motivo);
    if (!aptas.length) {
      if (!silenciosa) await Mensagens.alerta((p.mensagem || 'Nenhuma linha para baixa automática.') + (fora.length ? '\n\n' + fora.slice(0, 10).join('\n') : ''), 'ATENCAO');
      return;
    }
    const escolha = aptas.map((i) => ({
      id: i.idExtratoLinha, data: i.data, valor: Number(i.valor), marcado: true,
      texto: (i.historicoLinha || 'Extrato') + ' → ' + i.parceiro + ' · parcela ' + i.parcela + ' · vence ' + Util.data(i.vencimento)
        + (i.documento ? ' · ' + i.documento : '')
    }));
    const marcados = await janelaEscolha({
      titulo: 'Baixa automática: ' + aptas.length + (aptas.length === 1 ? ' conta a receber encontrada' : ' contas a receber encontradas'),
      explicacao: 'Cada linha marcada tem uma única conta em aberto com o mesmo valor, da mesma empresa e com vencimento próximo. '
        + 'Ao confirmar, a conta é baixada nesta data e a linha fica conciliada (dá para estornar depois). Desmarque o que não for.'
        + (fora.length ? '\n\nFicam para baixar pela linha (botão "Baixar conta a receber" da linha):\n' + fora.slice(0, 10).join('\n') : ''),
      itens: escolha, textoBotao: 'Baixar as marcadas'
    });
    if (!marcados || !marcados.length) return;
    const g = await Api.post('/api/banco/conciliacao/baixa-auto', { idConta, linhas: marcados });
    if (!(await Mensagens.tratar(g))) return;
    const naoFeitas = (Array.isArray(g.dados && g.dados.itens) ? g.dados.itens : []).filter((i) => !i.baixada)
      .map((i) => '• ' + Util.data(i.data) + ' ' + Util.moeda(i.valor) + ' ' + i.parceiro + ': ' + i.motivo);
    await Mensagens.concluido((g.mensagem || 'Contas baixadas.') + (naoFeitas.length ? '\n\nNão baixadas:\n' + naoFeitas.slice(0, 10).join('\n') : ''));
    return true;
  }

  async function estornarBaixaAuto(l) {
    const motivo = await Mensagens.pedirTexto('Estornar a baixa automática',
      'Recebimento de ' + Util.moeda(Math.abs(Number(l.VALOR))) + ' em ' + Util.data(l.DT_LANCAMENTO) + '. A baixa da conta é estornada com a data de hoje (a conta volta a ficar em aberto) e a linha do extrato volta a pendente.',
      { rotulo: 'Motivo *', botao: 'Estornar', obrigatorio: true, minimo: 5 });
    if (motivo === null) return;
    const g = await Api.post('/api/banco/conciliacao/baixa-auto/estornar', { idExtratoLinha: l.ID_EXTRATO_LINHA, motivo });
    if (!(await Mensagens.tratar(g))) return;
    await Mensagens.concluido(g.mensagem || 'Baixa estornada.');
    await carregar();
  }

  $('baixa-auto').addEventListener('click', async () => {
    const idConta = seletor.valor();
    if (!idConta) { await Mensagens.alerta('Escolha a conta.', 'ATENCAO'); return; }
    $('baixa-auto').disabled = true;
    try {
      if (await baixaAutomatica(idConta, null, false)) await carregar();
    } finally {
      $('baixa-auto').disabled = false;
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

  // ------------------------------------------------------------ lançar pela linha (04i4)
  function campoJanela(rotulo, dica, elemento, classe) {
    const lab = Util.el(elemento.tagName === 'DIV' ? 'div' : 'label', 'campo' + (classe ? ' ' + classe : ''), rotulo);
    lab.dataset.dica = dica;
    lab.append(elemento);
    return lab;
  }
  function seletorJanela(tipo, rotulo, idEmpresa) {
    const div = Util.el('div');
    return { div, s: Seletor.criar(div, { tipo, rotulo, idEmpresa }) };
  }
  function caixaFormas(valor) {
    const sel = document.createElement('select');
    for (const [v, txt] of FORMAS) { const o = document.createElement('option'); o.value = v; o.textContent = txt; sel.append(o); }
    sel.value = valor || '';
    return sel;
  }

  async function lancarLinha(l) {
    const r = await Api.get('/api/banco/conciliacao/lancar/' + l.ID_EXTRATO_LINHA);
    if (!(await Mensagens.tratar(r))) return;
    const f = r.dados;
    if (f.ID_CONTA_TRANSFERENCIA) { transferirPelaLinha(l, f.ID_CONTA_TRANSFERENCIA); return; }
    const pagar = f.TIPO === 'P';
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-baixa';
    janela.setAttribute('aria-labelledby', 'janela-lancar-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, (pagar ? 'Lançar pagamento' : 'Lançar recebimento') + ' de ' + Util.moeda(f.VALOR_LANCAMENTO) + ' em ' + Util.data(f.DT_LANCAMENTO));
    h2.id = 'janela-lancar-titulo';
    topo.append(h2);
    const explica = Util.el('p', 'janela-texto', 'Extrato: ' + f.HISTORICO + (f.DOCUMENTO ? ' · ' + f.DOCUMENTO : '') + ' · conta ' + f.CONTA_DESCRICAO
      + '.\nO sistema cria o lançamento ' + (pagar ? 'a pagar' : 'a receber') + ' já ' + (pagar ? 'pago' : 'recebido') + ' nesta conta e data, e concilia com esta linha.');
    const avisoLiq = Util.el('div', 'aviso-faixa aviso-aviso', 'Esta linha parece liquidação de cobrança (o banco credita junto as parcelas recebidas no dia). O normal é cancelar e usar "Procurar outros movimentos"; lançar aqui pode duplicar a receita.');
    avisoLiq.hidden = !f.LIQUIDACAO;
    const avisoRegra = Util.el('div', 'aviso-faixa', 'Preenchido pela regra de classificação (' + (f.REGRA_CONDICAO === 'CONTEM' ? 'histórico contém' : 'histórico igual a') + ' "' + f.REGRA_TEXTO + '"). Confira.');
    avisoRegra.hidden = !f.ID_REGRA;

    const grade = Util.el('div', 'grade');
    const pes = seletorJanela('PESSOA', pagar ? 'Fornecedor' : 'Cliente');
    const cen = seletorJanela('CENTRO', 'Centro de custo', () => f.ID_EMPRESA);
    const pla = seletorJanela('PLANO', 'Conta do plano');
    const hist = document.createElement('input'); hist.maxLength = 200; hist.value = f.HISTORICO_REGRA || f.HISTORICO || '';
    const doc = document.createElement('input'); doc.maxLength = 40; doc.value = f.DOCUMENTO || '';
    const forma = caixaFormas(f.FORMA);
    forma.querySelector('option[value=""]').remove();
    forma.value = f.FORMA || 'OUTRA';
    const obs = document.createElement('input'); obs.maxLength = 400;
    const lembrar = document.createElement('input'); lembrar.type = 'checkbox'; lembrar.checked = true;
    const sozinha = document.createElement('input'); sozinha.type = 'checkbox'; sozinha.checked = !!f.REGRA_AUTOMATICA;
    const labLembrar = Util.el('label', 'marcacao', ''); labLembrar.append(lembrar, ' Lembrar esta classificação para "' + (f.TEXTO_CHAVE || f.HISTORICO) + '"');
    labLembrar.dataset.dica = 'Grava (ou corrige) a regra de classificação deste histórico nesta conta: nas próximas vezes a ficha já vem preenchida e a linha pode ir no "Lançar pelas regras".';
    const labSozinha = Util.el('label', 'marcacao', ''); labSozinha.append(sozinha, ' Lançar sozinho nas próximas importações');
    labSozinha.dataset.dica = 'Para o que se repete sempre igual (ex.: tarifa do pacote): na importação do extrato o sistema já lança e concilia, sem perguntar. Só vale com o parâmetro BANCO_REGRA_LANCAR_AUTOMATICO = S e quando não há aviso.';
    lembrar.addEventListener('change', () => { sozinha.disabled = !lembrar.checked; });
    const marcas = Util.el('div', 'campo s-4 marcacoes');
    marcas.append(labLembrar, labSozinha);
    grade.append(
      campoJanela((pagar ? 'Fornecedor' : 'Cliente') + ' *', 'Quem recebeu (pagamento) ou quem pagou (recebimento). Obrigatório. Tarifas e IOF: normalmente o próprio banco (parceiro padrão da conta).', pes.div, 's-2'),
      campoJanela('Centro de custo *', 'Obra, escritório ou imóvel. Obrigatório. Normalmente da mesma empresa da conta bancária.', cen.div, 's-2'),
      campoJanela('Conta do plano *', 'Conta do plano de contas (ex.: tarifas bancárias). Obrigatória.', pla.div, 's-2'),
      campoJanela('Forma *', 'Como o dinheiro saiu ou entrou. Já vem a sugerida pelo extrato.', forma),
      campoJanela('Documento', 'Número do documento (opcional). Já vem o do extrato.', doc),
      campoJanela('Histórico *', 'Texto do lançamento. Já vem o do extrato (ou o da regra). Obrigatório.', hist, 's-4'),
      campoJanela('Observação', 'Anotação interna (opcional).', obs, 's-4'),
      marcas);
    const barra = Util.el('div', 'janela-botoes');
    const cancelar = Util.el('button', 'botao', 'Cancelar'); cancelar.type = 'button'; cancelar.dataset.dica = 'Fecha sem lançar (Esc).';
    const ok = Util.el('button', 'botao botao-principal', 'Lançar'); ok.type = 'button'; ok.dataset.dica = 'Confere, pede confirmação e grava o lançamento já baixado e conciliado.';
    barra.append(cancelar, ok);
    janela.append(topo, explica, avisoLiq, avisoRegra, grade, barra);
    document.body.append(janela);
    const fechar = () => { janela.close(); janela.remove(); };
    cancelar.addEventListener('click', fechar);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    await Promise.all([pes.s.definir(f.ID_PESSOA || null), cen.s.definir(f.ID_CENTRO_CUSTO || null), pla.s.definir(f.ID_PLANO_CONTA || null)]);
    if (!f.PODE_LANCAR) {
      ok.disabled = true;
      ok.dataset.dica = 'Para lançar você precisa de permissão para incluir e baixar em ' + (pagar ? 'Contas a pagar' : 'Contas a receber') + '.';
    }
    janela.showModal();
    (pes.s.valor() ? (cen.s.valor() ? (pla.s.valor() ? hist : pla.s.campo) : cen.s.campo) : pes.s.campo).focus();
    // sem regra: conta do plano e centro pelo padrão do parceiro, como na ficha do lançamento
    if (!f.ID_REGRA && f.ID_PESSOA && (!f.ID_CENTRO_CUSTO || !f.ID_PLANO_CONTA)) {
      const pd = await Api.get('/api/fin/lancamentos/padroes', { idPessoa: f.ID_PESSOA, tipo: f.TIPO });
      if (pd.sucesso && pd.dados) {
        if (!pla.s.valor() && pd.dados.ID_PLANO_CONTA) await pla.s.definir(pd.dados.ID_PLANO_CONTA);
        if (!cen.s.valor() && pd.dados.ID_CENTRO_CUSTO) await cen.s.definir(pd.dados.ID_CENTRO_CUSTO);
      }
    }

    ok.addEventListener('click', async () => {
      const falta = !pes.s.valor() ? ['Escolha o ' + (pagar ? 'fornecedor' : 'cliente') + '.', pes.s.campo]
        : !cen.s.valor() ? ['Escolha o centro de custo.', cen.s.campo]
        : !pla.s.valor() ? ['Escolha a conta do plano.', pla.s.campo]
        : !hist.value.trim() ? ['Informe o histórico.', hist] : null;
      if (falta) { await Mensagens.alerta(falta[0], 'ATENCAO', { foco: falta[1] }); return; }
      const corpo = {
        idExtratoLinha: f.ID_EXTRATO_LINHA, idPessoa: pes.s.valor(), idCentroCusto: cen.s.valor(), idPlanoConta: pla.s.valor(),
        historico: hist.value.trim(), documento: doc.value.trim(), forma: forma.value, observacao: obs.value.trim(),
        avisosConfirmados: [], motivo: null, marcarTipoParceiro: false, lembrarRegra: lembrar.checked, lancarAutomatico: lembrar.checked ? sozinha.checked : null
      };
      ok.disabled = true;
      try {
        let previa = true;
        for (let volta = 0; volta < 4; volta++) {
          const g = await Api.post('/api/banco/conciliacao/lancar' + (previa ? '/conferir' : ''), corpo);
          const todos = g.dados && Array.isArray(g.dados.avisos) ? g.dados.avisos : [];
          const novos = todos.filter((a) => a.nivel === 'BLOQUEIO' || (a.nivel === 'MOTIVO' && !corpo.motivo) || (a.nivel === 'AVISO' && !corpo.avisosConfirmados.includes(a.codigo)));
          if (!g.sucesso && !novos.length) { await Mensagens.tratar(g); return; }
          if (novos.length) {
            const resposta = await Mensagens.avisos(todos, {
              titulo: 'Confira antes de lançar',
              extra: (a) => a.codigo === 'TIPO_PARCEIRO' ? 'Marcar também o parceiro como ' + (pagar ? 'fornecedor' : 'cliente') : null
            });
            if (!resposta) return;
            corpo.avisosConfirmados = [...new Set([...corpo.avisosConfirmados, ...resposta.confirmados])];
            if (resposta.motivo) corpo.motivo = resposta.motivo;
            if (resposta.extras.includes('TIPO_PARCEIRO')) corpo.marcarTipoParceiro = true;
            if (!previa) continue;
          }
          if (previa) {
            const parceiro = (pes.s.item() && pes.s.item().DESCRICAO) || 'o parceiro escolhido';
            if (!(await Mensagens.confirmar('Lançar?', (pagar ? 'Pagamento' : 'Recebimento') + ' de ' + Util.moeda(f.VALOR_LANCAMENTO) + ' em ' + Util.data(f.DT_LANCAMENTO)
              + ' (' + parceiro + '), já baixado na conta ' + f.CONTA_DESCRICAO + ' e conciliado com a linha do extrato.', 'Lançar'))) return;
            previa = false;
            continue;
          }
          fechar();
          await Mensagens.concluido(g.mensagem || 'Linha lançada e conciliada.');
          await carregar();
          if (!$('cartao-regras').hidden) await carregarRegras();
          return;
        }
        await Mensagens.alerta('Os avisos mudaram durante a gravação. Confira os dados e lance de novo.', 'ATENCAO');
      } finally {
        ok.disabled = !f.PODE_LANCAR;
      }
    });
  }

  // ------------------------------------------------------------ lançar pelas regras (04i4)
  $('lancar-regras').addEventListener('click', async () => {
    const idConta = seletor.valor();
    const candidatas = linhas.filter((l) => l.SITUACAO === 'PENDENTE' && l.ID_REGRA && !l.ANTES_SALDO_INICIAL);
    if (!candidatas.length) { await Mensagens.alerta('Nenhuma linha pendente desta lista tem regra de classificação.', 'ATENCAO'); return; }
    const itens = candidatas.map((l) => ({ id: l.ID_EXTRATO_LINHA, data: l.DT_LANCAMENTO, valor: Number(l.VALOR), marcado: !(l.QTD_CONJUNTO > 0),
      texto: l.HISTORICO + ' → ' + l.REGRA_RESUMO + (l.QTD_CONJUNTO > 0 ? ' · ATENÇÃO: já há ' + l.QTD_CONJUNTO + ' recebimentos no sistema que somam esta linha; lançar duplica' : '') }));
    const marcados = await janelaEscolha({
      titulo: 'Lançar pelas regras de classificação',
      explicacao: 'Cada linha marcada vira um lançamento já pago ou recebido nesta conta e data, com a classificação da regra, e fica conciliada. Linha com aviso a confirmar fica de fora (lance pelo botão "Lançar" da linha).',
      itens, textoBotao: 'Conferir'
    });
    if (!marcados || !marcados.length) return;
    const p = await Api.post('/api/banco/conciliacao/regras/aplicar/conferir', { idConta, linhas: marcados });
    if (!(await Mensagens.tratar(p))) return;
    const d = p.dados || {};
    const resultado = Array.isArray(d.linhas) ? d.linhas : [];
    const prontas = resultado.filter((x) => x.resultado === 'OK').map((x) => x.idLinha);
    const fora = resultado.filter((x) => x.resultado !== 'OK').map((x) => '• ' + Util.data(x.data) + ' ' + Util.moeda(x.valor) + ' ' + x.historico + ': ' + x.mensagem);
    if (!prontas.length) { await Mensagens.alerta(p.mensagem + (fora.length ? '\n\n' + fora.slice(0, 10).join('\n') : ''), 'ATENCAO'); return; }
    if (!(await Mensagens.confirmar('Lançar ' + prontas.length + (prontas.length === 1 ? ' linha?' : ' linhas?'),
      p.mensagem + (fora.length ? '\n\nFicam de fora:\n' + fora.slice(0, 10).join('\n') : ''), 'Lançar'))) return;
    const g = await Api.post('/api/banco/conciliacao/regras/aplicar', { idConta, linhas: prontas });
    if (!(await Mensagens.tratar(g))) return;
    await Mensagens.concluido(g.mensagem || 'Linhas lançadas.');
    await carregar();
  });

  // ------------------------------------------------------------ regras de classificação (04i4)
  let regras = [];
  async function carregarRegras() {
    $('contagem-regras').textContent = 'Buscando…';
    const r = await Api.get('/api/banco/conciliacao/regras', { idConta: seletor.valor() || '', procurar: $('procurar-regra').value.trim(), soAtivas: $('so-ativas').checked });
    regras = (await Mensagens.tratar(r)) ? (r.dados || []) : [];
    const corpo = $('regras');
    corpo.replaceChildren();
    if (!regras.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Nenhuma regra ainda. Elas nascem quando você lança uma linha do extrato, ou pelo botão "Nova regra".');
      td.colSpan = 9; tr.append(td); corpo.append(tr);
    }
    for (const g of regras) {
      const tr = Util.el('tr', 'clicavel');
      tr.tabIndex = 0;
      const tdT = Util.el('td', null, (g.CONDICAO === 'CONTEM' ? 'contém: ' : '') + g.TEXTO);
      tdT.dataset.dica = (g.ORIGEM === 'APRENDIDA' ? 'Aprendida ao lançar uma linha' : 'Criada ou alterada à mão') + (g.DT_ULTIMO_USO ? '; último uso em ' + Util.dataHora(g.DT_ULTIMO_USO) : '') + '.';
      const tdA = Util.el('td');
      tdA.append(Util.el('span', 'etiqueta ' + (g.ATIVO ? 'etiqueta-conciliado' : 'etiqueta-apaga'), g.ATIVO ? 'Ativa' : 'Desativada'));
      tr.append(tdT, Util.el('td', null, g.SINAL === 'D' ? 'Saída' : 'Entrada'), Util.el('td', null, g.CONTA_DESCRICAO), Util.el('td', null, g.PESSOA || '(padrão da conta)'),
        Util.el('td', null, g.ID_CONTA_TRANSFERENCIA ? 'Transferência · ' + g.CONTA_TRANSFERENCIA : g.PLANO), Util.el('td', null, g.ID_CONTA_TRANSFERENCIA ? '' : g.CENTRO), Util.el('td', 'numero', String(g.QTD_USOS)), Util.el('td', null, g.LANCAR_AUTOMATICO ? 'Sim' : ''), tdA);
      tr.addEventListener('click', () => editarRegra(g));
      tr.addEventListener('keydown', (e) => { if (e.key === 'Enter') editarRegra(g); });
      corpo.append(tr);
    }
    $('contagem-regras').textContent = regras.length ? regras.length + (regras.length === 1 ? ' regra' : ' regras') : '';
  }

  async function editarRegra(g) {
    const nova = !g;
    const podeGravar = nova ? acoes.has('INCLUIR') : acoes.has('ALTERAR');
    // regra de todas as contas também pode passar a valer só para a conta da tela (achado 04 do teste da 3.4, 15/12/2026)
    const contaDaRegra = (g && g.ID_CONTA) || seletor.valor();
    const nomeConta = g && g.ID_CONTA ? g.CONTA_DESCRICAO : ((seletor.item() && seletor.item().DESCRICAO) || 'escolhida');
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-baixa';
    janela.setAttribute('aria-labelledby', 'janela-regra-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, nova ? 'Nova regra de classificação' : 'Regra de classificação');
    h2.id = 'janela-regra-titulo';
    topo.append(h2);
    const explica = Util.el('p', 'janela-texto', 'Quando o histórico de uma linha do extrato bate com a regra, o "Lançar" já vem preenchido com esta classificação. Números (datas, CPF, cheque) não contam no texto.');
    const grade = Util.el('div', 'grade');
    const opcoes = (sel, lista, valor) => { for (const [v, txt] of lista) { const o = document.createElement('option'); o.value = v; o.textContent = txt; sel.append(o); } sel.value = valor; return sel; };
    const sinal = opcoes(document.createElement('select'), [['D', 'Saída (débito)'], ['C', 'Entrada (crédito)']], g ? g.SINAL : 'D');
    const cond = opcoes(document.createElement('select'), [['IGUAL', 'O histórico é igual a'], ['CONTEM', 'O histórico contém']], g ? g.CONDICAO : 'CONTEM');
    const texto = document.createElement('input'); texto.maxLength = 200; texto.value = g ? g.TEXTO : '';
    const soConta = document.createElement('input'); soConta.type = 'checkbox'; soConta.checked = g ? !!g.ID_CONTA : !!contaDaRegra; soConta.disabled = !contaDaRegra;
    const labConta = Util.el('label', 'marcacao', ''); labConta.append(soConta, ' Só na conta ' + nomeConta);
    labConta.dataset.dica = 'Marcada: a regra vale só para esta conta bancária. Desmarcada: vale para todas as contas.';
    const tipoRegra = opcoes(document.createElement('select'), [['LANCAMENTO', 'Lançamento (despesa ou receita)'], ['TRANSFERENCIA', 'Transferência entre contas']],
      g && g.ID_CONTA_TRANSFERENCIA ? 'TRANSFERENCIA' : 'LANCAMENTO');
    const ctr = seletorJanela('CONTA', 'Outra conta');
    const pes = seletorJanela('PESSOA', 'Parceiro');
    const cen = seletorJanela('CENTRO', 'Centro de custo');
    const pla = seletorJanela('PLANO', 'Conta do plano');
    const hist = document.createElement('input'); hist.maxLength = 200; hist.value = g ? g.HISTORICO : '';
    const forma = caixaFormas(g ? g.FORMA : '');
    const sozinha = document.createElement('input'); sozinha.type = 'checkbox'; sozinha.checked = !!(g && g.LANCAR_AUTOMATICO);
    const labSoz = Util.el('label', 'marcacao', ''); labSoz.append(sozinha, ' Lançar sozinho na importação');
    labSoz.dataset.dica = 'Na importação do extrato, as linhas desta regra já são lançadas e conciliadas sem perguntar (só com o parâmetro BANCO_REGRA_LANCAR_AUTOMATICO = S e quando não há aviso).';
    const ativa = document.createElement('input'); ativa.type = 'checkbox'; ativa.checked = !g || !!g.ATIVO;
    const labAt = Util.el('label', 'marcacao', ''); labAt.append(ativa, ' Ativa');
    labAt.dataset.dica = 'Desmarque para parar de usar a regra por um tempo, sem perder o que ela sabe.';
    const marcas = Util.el('div', 'campo s-4 marcacoes'); marcas.append(labConta, labSoz, labAt);
    const cTipoRegra = campoJanela('A linha vira *', 'Lançamento: despesa ou receita com parceiro, centro e conta do plano. Transferência: resgate ou aplicação financeira e transferência entre contas (não é despesa nem receita).', tipoRegra, 's-2');
    const cCtr = campoJanela('Outra conta *', 'A outra ponta da transferência (ex.: a conta de aplicação). Obrigatória na transferência.', ctr.div, 's-2');
    grade.append(
      cTipoRegra, cCtr,
      campoJanela('Tipo *', 'Se a regra vale para saídas (débitos) ou entradas (créditos) do extrato. Obrigatório.', sinal),
      campoJanela('Condição *', '"É igual a": o histórico inteiro, sem os números. "Contém": basta ter o trecho (ex.: IOF).', cond),
      campoJanela('Texto do histórico *', 'Palavras do histórico do banco, sem números (ex.: TARIFA PACOTE). Obrigatório. Maiúsculas e acentos não importam.', texto, 's-2'),
      campoJanela('Parceiro', 'Quem recebe ou paga. Vazio = o parceiro padrão da conta bancária.', pes.div, 's-2'),
      campoJanela('Centro de custo *', 'Obra, escritório ou imóvel. Obrigatório.', cen.div, 's-2'),
      campoJanela('Conta do plano *', 'Conta do plano de contas. Obrigatória.', pla.div, 's-2'),
      campoJanela('Forma', 'Forma de pagamento. Vazio = a sugerida pelo extrato.', forma),
      campoJanela('Histórico do lançamento', 'Texto que vai no lançamento. Vazio = o histórico do extrato.', hist, 's-3'),
      marcas);
    const barra = Util.el('div', 'janela-botoes');
    const excluir = Util.el('button', 'botao botao-perigo', 'Excluir'); excluir.type = 'button';
    excluir.dataset.dica = 'Apaga a regra: ela deixa de valer e some da lista (a auditoria guarda o que ela era).';
    excluir.hidden = nova || !acoes.has('EXCLUIR');
    const cancelar = Util.el('button', 'botao', 'Cancelar'); cancelar.type = 'button'; cancelar.dataset.dica = 'Fecha sem gravar (Esc).';
    const ok = Util.el('button', 'botao botao-principal', 'Gravar'); ok.type = 'button'; ok.hidden = !podeGravar;
    ok.dataset.dica = 'Grava a regra (pede confirmação antes).';
    barra.append(excluir, cancelar, ok);
    janela.append(topo, explica, grade, barra);
    document.body.append(janela);
    const fechar = () => { janela.close(); janela.remove(); };
    cancelar.addEventListener('click', fechar);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    const camposLanc = [...grade.children].filter((c) => c.contains(pes.div) || c.contains(cen.div) || c.contains(pla.div) || c.contains(forma) || c.contains(hist));
    const ajustarTipo = () => { const tr = tipoRegra.value === 'TRANSFERENCIA'; cCtr.hidden = !tr; for (const c of camposLanc) c.hidden = tr; };
    tipoRegra.addEventListener('change', ajustarTipo);
    ajustarTipo();
    if (g) await Promise.all([pes.s.definir(g.ID_PESSOA || null), cen.s.definir(g.ID_CENTRO_CUSTO || null), pla.s.definir(g.ID_PLANO_CONTA || null),
      ctr.s.definir(g.ID_CONTA_TRANSFERENCIA || null)]);
    if (!podeGravar) { for (const el of grade.querySelectorAll('input, select')) el.disabled = true; [pes, cen, pla, ctr].forEach((x) => x.s.habilitar(false)); }
    janela.showModal();
    (podeGravar ? texto : cancelar).focus();

    excluir.addEventListener('click', async () => {
      if (!(await Mensagens.confirmar('Excluir a regra?', 'A regra "' + g.TEXTO + '" deixa de valer e some da lista. As linhas já lançadas não mudam.', 'Excluir'))) return;
      const r = await Api.post('/api/banco/conciliacao/regras/' + g.ID_REGRA + '/excluir', {});
      if (!(await Mensagens.tratar(r))) return;
      fechar();
      await Mensagens.concluido(r.mensagem || 'Regra excluída.');
      await carregarRegras(); await carregarLinhas();
    });
    ok.addEventListener('click', async () => {
      const transf = tipoRegra.value === 'TRANSFERENCIA';
      const falta = !texto.value.trim() ? ['Informe o texto do histórico.', texto]
        : transf ? (!ctr.s.valor() ? ['Escolha a outra conta da transferência.', ctr.s.campo] : null)
        : !cen.s.valor() ? ['Escolha o centro de custo.', cen.s.campo]
        : !pla.s.valor() ? ['Escolha a conta do plano.', pla.s.campo] : null;
      if (falta) { await Mensagens.alerta(falta[0], 'ATENCAO', { foco: falta[1] }); return; }
      if (!(await Mensagens.confirmar('Gravar?', 'Confirma a gravação da regra "' + texto.value.trim() + '"?', 'Gravar'))) return;
      const r = await Api.post('/api/banco/conciliacao/regras', {
        idRegra: g ? g.ID_REGRA : null, idConta: soConta.checked ? contaDaRegra : null, sinal: sinal.value, condicao: cond.value, texto: texto.value.trim(),
        idPessoa: pes.s.valor(), idCentroCusto: cen.s.valor(), idPlanoConta: pla.s.valor(), historico: hist.value.trim(), forma: forma.value,
        lancarAutomatico: sozinha.checked, ativo: ativa.checked, idContaTransferencia: transf ? ctr.s.valor() : null
      });
      if (!(await Mensagens.tratar(r))) return;
      fechar();
      await Mensagens.concluido(r.mensagem || 'Regra gravada.');
      await carregarRegras(); await carregarLinhas();
    });
  }

  $('mostrar-regras').addEventListener('click', async () => {
    const abrir = $('cartao-regras').hidden;
    $('cartao-regras').hidden = !abrir;
    $('mostrar-regras').setAttribute('aria-expanded', abrir ? 'true' : 'false');
    if (abrir) { await carregarRegras(); $('cartao-regras').scrollIntoView({ behavior: 'smooth', block: 'start' }); }
  });
  $('nova-regra').addEventListener('click', () => editarRegra(null));
  $('procurar-regra').addEventListener('input', Util.atrasar(() => carregarRegras(), 400));
  $('so-ativas').addEventListener('change', () => carregarRegras());
  $('filtros-regras').addEventListener('submit', (e) => { e.preventDefault(); carregarRegras(); });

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

  Saidas.ligarExportar($('exportar'), acoes, () => {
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
