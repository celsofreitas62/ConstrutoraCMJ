/* =============================================================================
   SistemaCMJ - js/fin/fechamento.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 24/12/2026 (P31c)
   Descrição : Tela Financeiro › Fechamento contábil (FIN_FECHAMENTO, FIN-0016).
               Um quadro por empresa que vai para a contabilidade: a situação do
               mês, o que falta (cada item abre os casos, com o link da tela onde
               se resolve), o pacote do mês (.zip, EXPORTAR), Fechar (INCLUIR;
               com pendência pede o motivo) e Reabrir (REABRIR, com motivo).
               Regras em FIN_Fechamento_Listar, _Conferencia_Listar e _Gravar.
               Endereço: ?mes=AAAA-MM.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  // ordem do trabalho: banco, caixa, notas e, por último, o livro
  const ITENS = {
    SEM_EXTRATO: ['Contas sem o extrato do banco', 'Conta com movimento no mês e nenhum extrato (OFX) importado.'],
    EXTRATO_PENDENTE: ['Linhas do extrato sem tratar', 'Linhas importadas do banco que ainda não foram conciliadas nem ignoradas.'],
    SEM_CONCILIAR: ['Movimentos sem conciliar', 'Movimentos do sistema que ainda não têm par no extrato do banco.'],
    CAIXA_ABERTO: ['Caixas sem fechar', 'Caixa com movimento no mês depois do último fechamento.'],
    SEM_NOTA: ['Pagamentos sem nota fiscal', 'Despesa paga que vai para a contabilidade, sem número de documento e sem nota anexada.'],
    LIVRO_SEM_ENTREGA: ['Livro caixa sem entrega registrada', 'O livro do mês ainda não foi registrado como entregue, ou mudou depois da entrega.'],
    SEM_ARQUIVO: ['Documentos sem arquivo anexado', 'Pagamento com número de documento e nenhum arquivo anexado. Não impede o fechamento: o papel pode ir impresso.']
  };
  const MESES = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
  let empresas = [];
  let mes = '';

  const hoje = new Date();
  const anterior = new Date(hoje.getFullYear(), hoje.getMonth() - 1, 1);
  const pedido = Util.parametro('mes');
  $('mes').value = /^\d{4}-\d{2}$/.test(pedido || '') ? pedido : anterior.getFullYear() + '-' + String(anterior.getMonth() + 1).padStart(2, '0');

  const nomeMes = () => MESES[Number(mes.substring(5, 7)) - 1] + ' de ' + mes.substring(0, 4);
  const itens = (e) => {
    let lista = [];
    try { lista = JSON.parse(e.CONFERENCIA || '[]'); } catch { /* fica vazio */ }
    const ordem = Object.keys(ITENS);
    return lista.sort((a, b) => ordem.indexOf(a.item) - ordem.indexOf(b.item));
  };

  // ------------------------------------------------------------- busca
  let pedidoAtual = 0;
  async function carregar() {
    if (!$('mes').value) { await Mensagens.alerta('Informe o mês.', 'ATENCAO', { foco: $('mes') }); return; }
    const alvo = $('mes').value;
    const n = ++pedidoAtual;
    $('botao-mostrar').disabled = true;
    $('contagem').textContent = 'Conferindo…';
    const r = await Api.get('/api/fin/fechamento', { mes: alvo + '-01' });
    if (n !== pedidoAtual) return;
    $('botao-mostrar').disabled = false;
    $('contagem').textContent = '';
    if (!(await Mensagens.tratar(r, { foco: $('mes') }))) return;
    empresas = r.dados || [];
    mes = alvo;
    desenhar();
  }

  // ------------------------------------------------------------- desenho
  function botao(texto, classe, dica, aoClicar) {
    const b = Util.el('button', 'botao' + (classe ? ' ' + classe : ''), texto);
    b.type = 'button';
    b.dataset.dica = dica;
    b.addEventListener('click', () => aoClicar(b));
    return b;
  }

  function linhaItem(e, i) {
    const [nome, dica] = ITENS[i.item] || [i.item, ''];
    const caixa = Util.el('div', 'fechamento-item' + (i.nivel === 'INFO' ? ' fechamento-info' : ''));
    const abrir = Util.el('button', 'fechamento-abrir');
    abrir.type = 'button';
    abrir.dataset.dica = dica + ' Clique para ver os casos.';
    abrir.setAttribute('aria-expanded', 'false');
    abrir.append(Util.el('span', 'fechamento-qtd numero', String(i.qtd)), Util.el('span', 'fechamento-nome', nome),
      Util.el('span', 'numero fechamento-valor', i.valor ? 'R$ ' + Util.moeda(i.valor) : ''));
    const casos = Util.el('div', 'fechamento-casos');
    casos.hidden = true;
    abrir.addEventListener('click', async () => {
      casos.hidden = !casos.hidden;
      abrir.setAttribute('aria-expanded', String(!casos.hidden));
      if (casos.hidden || casos.dataset.lido) return;
      casos.textContent = 'Buscando…';
      const r = await Api.get('/api/fin/fechamento/' + encodeURIComponent(e.ID_EMPRESA) + '/casos', { mes: mes + '-01', item: i.item });
      if (!(await Mensagens.tratar(r))) { casos.hidden = true; abrir.setAttribute('aria-expanded', 'false'); return; }
      casos.dataset.lido = '1';
      casos.replaceChildren();
      const lista = r.dados || [];
      for (const c of lista) {
        const a = Util.el('a', 'fechamento-caso');
        a.href = '/' + c.LINK;
        a.target = '_blank';
        a.rel = 'noopener';
        a.append(Util.el('span', null, Util.data(c.DATA)), Util.el('span', 'fechamento-nome', c.DESCRICAO), Util.el('span', 'numero', c.VALOR === null ? '' : Util.moeda(c.VALOR)));
        casos.append(a);
      }
      if (!lista.length) casos.textContent = 'Já resolvido. Clique em Conferir para atualizar.';
      else if (lista[0].QTD_TOTAL > lista.length) casos.append(Util.el('div', 'subtitulo', 'Mostrando ' + lista.length + ' de ' + lista[0].QTD_TOTAL + '.'));
    });
    caixa.append(abrir, casos);
    return caixa;
  }

  function quadro(e) {
    const secao = Util.el('section', 'cartao fechamento-empresa');
    secao.dataset.empresa = e.ID_EMPRESA;
    const topo = Util.el('div', 'fechamento-topo');
    const titulo = Util.el('h2', null, e.EMPRESA);
    const estado = e.FECHADO ? ['Fechado', 'situacao-ativo'] : !e.MES_TERMINADO ? ['Mês em andamento', 'situacao-inativo']
      : e.QTD_PENDENCIAS ? ['Aberto, com pendência', 'situacao-pendente'] : ['Pronto para fechar', 'situacao-aberta'];
    topo.append(titulo, Util.el('span', 'situacao ' + estado[1], estado[0]));
    secao.append(topo);

    const notas = [];
    if (e.FECHADO && e.DT_FECHAMENTO) notas.push('Fechado em ' + Util.dataHora(e.DT_FECHAMENTO) + ' por ' + e.USUARIO_FECHAMENTO + (e.OBSERVACAO ? '. ' + e.OBSERVACAO : '') + '.');
    if (!e.FECHADO && e.DT_REABERTURA) notas.push('Reaberto em ' + Util.dataHora(e.DT_REABERTURA) + ' por ' + e.USUARIO_REABERTURA + ': ' + e.MOTIVO_REABERTURA + '.');
    if (e.DT_HORA_ENTREGA) notas.push('Livro caixa entregue em ' + Util.dataHora(e.DT_HORA_ENTREGA) + (e.DESTINATARIO ? ' para ' + e.DESTINATARIO : '') + '.');
    if (notas.length) secao.append(Util.el('p', 'subtitulo', notas.join(' ').replace(/\.\./g, '.')));

    const lista = itens(e);
    for (const i of lista) secao.append(linhaItem(e, i));
    if (!lista.length) secao.append(Util.el('p', 'subtitulo', 'Nada falta neste mês.'));

    const barra = Util.el('div', 'fechamento-botoes');
    if (e.PODE_BAIXAR) barra.append(botao('Baixar pacote do mês', '', 'Baixa um .zip para a contabilidade com o livro caixa, as notas fiscais, as receitas recebidas, os extratos, os '
      + e.QTD_ARQUIVOS + ' arquivo(s) anexados e um índice com o que falta.', (b) => pacote(e, b)));
    if (e.PODE_FECHAR && !e.FECHADO && e.MES_TERMINADO) barra.append(botao('Fechar o mês', 'botao-principal', 'Depois de fechado, ninguém inclui, altera, paga nem estorna lançamento de conta contábil com data neste mês. Dá para reabrir.', () => fechar(e)));
    if (e.PODE_REABRIR && e.FECHADO) barra.append(botao('Reabrir', '', 'Reabre o mês para correção. Pede o motivo.', () => reabrir(e)));
    if (barra.children.length) secao.append(barra);
    return secao;
  }

  function desenhar() {
    $('empresas').replaceChildren(...empresas.map(quadro));
    if (!empresas.length) $('empresas').append(Util.el('div', 'cartao vazio', 'Nenhuma empresa marcada para o livro caixa contábil (Cadastros › Empresas).'));
    const fechadas = empresas.filter((e) => e.FECHADO).length;
    $('contagem').textContent = empresas.length ? nomeMes() + ': ' + fechadas + ' de ' + empresas.length + ' empresas fechadas' : '';
  }

  // ------------------------------------------------------------- fechar, reabrir e pacote
  const url = (e) => '/api/fin/fechamento/' + encodeURIComponent(e.ID_EMPRESA);

  async function fechar(e) {
    const previa = await Api.post(url(e), { mes: mes + '-01', acao: 'FECHAR', somenteConferir: true });
    if (!(await Mensagens.tratar(previa))) return;
    const d = previa.dados || {};
    const texto = 'Fechar ' + nomeMes() + ' de ' + e.EMPRESA + '. Lançamentos de conta contábil com data nesse mês ficam travados até alguém reabrir.' + (d.AVISO ? ' ' + d.AVISO : '');
    let motivo = '';
    if (d.PENDENTE) {
      motivo = await Mensagens.pedirTexto('Fechar com pendência?', d.MENSAGEM + ' ' + texto,
        { rotulo: 'Por que fechar assim mesmo', botao: 'Fechar o mês', obrigatorio: true, minimo: 5, tipo: 'textarea', dica: 'Fica guardado no fechamento, junto com o que faltava.' });
      if (motivo === null) return;
    } else if (!(await Mensagens.confirmar('Fechar o mês?', texto, 'Fechar o mês'))) return;
    const r = await Api.post(url(e), { mes: mes + '-01', acao: 'FECHAR', motivo, confirmado: true });
    if (!(await Mensagens.tratar(r))) return;
    // uma pendência apareceu entre a prévia e a gravação
    if (!r.dados.SUCESSO) { await Mensagens.alerta(r.mensagem); await carregar(); return; }
    await Mensagens.concluido(r.mensagem);
    await carregar();
  }

  async function reabrir(e) {
    const motivo = await Mensagens.pedirTexto('Reabrir o mês?', 'Reabre ' + nomeMes() + ' de ' + e.EMPRESA + '. Se o livro caixa mudar, será preciso entregar de novo à contabilidade.',
      { rotulo: 'Motivo', botao: 'Reabrir', obrigatorio: true, minimo: 5, tipo: 'textarea', dica: 'O que precisa ser corrigido no mês. Fica guardado.' });
    if (motivo === null) return;
    const r = await Api.post(url(e), { mes: mes + '-01', acao: 'REABRIR', motivo });
    if (!(await Mensagens.tratar(r))) return;
    await Mensagens.concluido(r.mensagem);
    await carregar();
  }

  async function pacote(e, b) {
    const texto = b.textContent;
    b.disabled = true;
    b.textContent = 'Montando…';
    const r = await Api.baixar(url(e) + '/pacote', { mes: mes + '-01', comArquivos: true });
    b.disabled = false;
    b.textContent = texto;
    if (!(await Mensagens.tratar(r))) return;
    const link = Util.el('a');
    link.href = URL.createObjectURL(r.arquivo);
    link.download = r.nome || 'Contabilidade_' + mes + '.zip';
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(link.href), 60000);
    Mensagens.sucesso('Pacote baixado. O arquivo 0_Indice diz o que foi junto e o que falta.');
  }

  // ------------------------------------------------------------- saídas
  Saidas.ligar($('botao-saidas'), acoes, () => {
    if (!mes) { Mensagens.alerta('Clique em Conferir antes.', 'ATENCAO', { foco: $('botao-mostrar') }); return null; }
    const linhas = [];
    for (const e of empresas) {
      const estado = e.FECHADO ? 'Fechado' : 'Aberto';
      const lista = itens(e);
      for (const i of lista) linhas.push([e.EMPRESA, estado, (ITENS[i.item] || [i.item])[0], i.qtd, i.valor]);
      if (!lista.length) linhas.push([e.EMPRESA, estado, 'Nada falta', 0, null]);
    }
    return {
      titulo: 'Fechamento contábil', subtitulo: nomeMes(), arquivo: 'Fechamento_contabil_' + mes, orientacao: 'RETRATO',
      filtros: [{ rotulo: 'Mês', valor: nomeMes() }],
      colunas: [{ titulo: 'Empresa', tipo: 'texto', largura: 34 }, { titulo: 'Situação', tipo: 'texto', largura: 11 }, { titulo: 'O que falta', tipo: 'texto', largura: 36 },
        { titulo: 'Quantidade', tipo: 'numero', largura: 11 }, { titulo: 'Valor', tipo: 'moeda', largura: 16 }],
      linhas
    };
  });

  $('filtros').addEventListener('submit', (ev) => { ev.preventDefault(); carregar(); });
  $('mes').addEventListener('change', carregar);
  await carregar();
});
