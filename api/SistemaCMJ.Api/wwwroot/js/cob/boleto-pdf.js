/* =============================================================================
   SistemaCMJ - js/cob/boleto-pdf.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B5c2, desenho do B5 aprovado pelo Celso)
   Descrição : Imprimir ou baixar em PDF um ou vários boletos (um por página).
               Primeiro confere (POST /api/cob/boletos/pdf/conferir, nada gravado). Se
               estiver tudo certo, sai direto. Se algum não pode sair, já foi pago, está
               vencido ou o banco ainda não confirmou, mostra a lista antes: o que o banco
               não confirmou, e o de homologação, só saem como via de conferência, com
               tarja, e só se a pessoa marcar.
               As regras são da COBR_Boleto_Impressao_Listar; aqui só se mostra.
   Uso       : if (await BoletoPdf.sair([7, 8], 'IMPRIMIR')) ...   // ou 'EXPORTAR'
               opcoes.onde = janela aberta (dialog) de onde a impressão sai.
               opcoes.pagarEm = dia em que o cliente vai pagar o vencido (B6c; vazio = hoje).
   ========================================================================== */
'use strict';

const BoletoPdf = (() => {
  const SO_CONFERENCIA = ['NAO_REGISTRADO', 'HOMOLOGACAO'];
  let ocupado = false;

  /** Mostra o que sai e o que fica; devolve { ids, conferencia } ou null se a pessoa voltou. */
  function escolher(boletos, acao) {
    const saem = boletos.filter((b) => b.pode);
    const via = boletos.filter((b) => SO_CONFERENCIA.includes(b.codigo));
    return new Promise((resolver) => {
      const janela = Util.el('dialog', 'janela janela-boleto-lista');
      janela.id = 'janela-boleto-pdf';
      janela.setAttribute('aria-labelledby', 'bp-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, acao === 'IMPRIMIR' ? 'Conferir antes de imprimir' : 'Conferir antes de baixar');
      h2.id = 'bp-titulo';
      topo.append(h2);
      janela.append(topo);

      const tabela = Util.el('table', 'tabela tabela-larga');
      const trh = Util.el('tr');
      for (const t of ['Boleto', 'Cliente', 'Vencimento', 'Valor', 'O que acontece']) {
        const th = Util.el('th', t === 'Valor' ? 'numero' : null, t);
        th.scope = 'col';
        trh.append(th);
      }
      const thead = Util.el('thead');
      thead.append(trh);
      const corpo = Util.el('tbody');
      corpo.id = 'bp-linhas';
      // primeiro o que precisa de atenção
      const peso = (b) => (!b.pode ? 0 : b.aviso ? 1 : 2);
      for (const b of [...boletos].sort((x, y) => peso(x) - peso(y))) {
        const tr = Util.el('tr');
        const oque = Util.el('td');
        const etiqueta = b.pode ? (b.aviso ? ['Sai, com atenção', 'situacao-pendente'] : ['Sai', 'situacao-ativo']) : via.includes(b) ? ['Só conferência', 'situacao-aberta'] : ['Não sai', 'situacao-vencida'];
        oque.append(Util.el('span', 'situacao ' + etiqueta[1], etiqueta[0]));
        if (b.aviso || b.mensagem) oque.append(Util.el('div', 'subtitulo', b.pode ? b.aviso : b.mensagem));
        tr.append(Util.el('td', null, b.nossoNumero), Util.el('td', null, b.cliente), Util.el('td', null, Util.data(b.vencimento)), Util.el('td', 'numero', Util.moeda(b.valor)), oque);
        corpo.append(tr);
      }
      tabela.append(thead, corpo);
      const rolagem = Util.el('div', 'rolagem');
      rolagem.append(tabela);
      janela.append(rolagem);

      const marca = document.createElement('input');
      marca.type = 'checkbox';
      marca.id = 'bp-via';
      if (via.length) {
        const l = Util.el('label', 'marcacao');
        l.dataset.dica = 'A via de conferência leva uma tarja, sai sem o que permite pagar e não serve para o cliente.';
        l.append(marca, document.createTextNode(' Incluir ' + (via.length === 1 ? '1 boleto' : via.length + ' boletos') + ' em via de conferência (com tarja, não serve para pagar)'));
        janela.append(l);
      }

      const barra = Util.el('div', 'janela-botoes');
      const voltar = Util.el('button', 'botao', 'Cancelar');
      voltar.type = 'button';
      voltar.dataset.dica = 'Fecha sem tirar nenhum boleto (Esc).';
      const ok = Util.el('button', 'botao botao-principal');
      ok.type = 'button';
      ok.id = 'bp-sair';
      ok.dataset.dica = 'Tira um boleto por página. Fica registrado na linha do tempo de cada boleto.';
      const quais = () => boletos.filter((b) => b.pode || (marca.checked && via.includes(b)));
      const contar = () => {
        const n = quais().length;
        ok.textContent = (acao === 'IMPRIMIR' ? 'Imprimir ' : 'Baixar ') + (n === 1 ? '1 boleto' : n + ' boletos');
        ok.disabled = !n;
      };
      const fechar = (v) => { janela.close(); janela.remove(); resolver(v); };
      marca.addEventListener('change', contar);
      voltar.addEventListener('click', () => fechar(null));
      ok.addEventListener('click', () => fechar({ ids: quais().map((b) => b.id), conferencia: marca.checked }));
      janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(null); });
      barra.append(voltar, ok);
      janela.append(barra);
      document.body.append(janela);
      janela.showModal();
      contar();
      (saem.length ? ok : via.length ? marca : voltar).focus();
    });
  }

  /** acao: IMPRIMIR ou EXPORTAR. Devolve true quando o PDF saiu. */
  async function sair(ids, acao, opcoes = {}) {
    if (ocupado || !ids.length) return false;
    ocupado = true;
    try {
      const r = await Api.post('/api/cob/boletos/pdf/conferir', { boletos: ids, acao, dataPagamento: opcoes.pagarEm || undefined });
      if (!(await Mensagens.tratar(r))) return false;
      const boletos = r.dados.boletos;
      let pedido = { ids: boletos.filter((b) => b.pode).map((b) => b.id), conferencia: false };
      if (boletos.some((b) => !b.pode || b.aviso)) {
        if (boletos.length === 1 && !boletos[0].pode && !SO_CONFERENCIA.includes(boletos[0].codigo)) { await Mensagens.alerta(boletos[0].mensagem, 'ATENCAO'); return false; }
        pedido = await escolher(boletos, acao);
        if (!pedido) return false;
      }
      const a = await Api.baixar('/api/cob/boletos/pdf', { boletos: pedido.ids, acao, conferencia: pedido.conferencia, dataPagamento: opcoes.pagarEm || undefined });
      if (!a.arquivo) { await Mensagens.tratar(a); return false; }
      if (acao === 'IMPRIMIR') await Saidas.imprimir(a.arquivo, opcoes.onde || document.body);
      else Saidas.salvar(a.arquivo, a.nome);
      return true;
    } finally { ocupado = false; }
  }

  return { sair };
})();
