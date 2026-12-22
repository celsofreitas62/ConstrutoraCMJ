/* =============================================================================
   SistemaCMJ - js/fin/recibo.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 22/12/2026 (P29c, desenho aprovado pelo Celso)
   Descrição : Janela do recibo de recebimento (componente único: botão Recibo
               da janela "Concluído" da baixa e da aba Baixas da ficha).
                 - ao abrir, só confere (POST .../conferir): mostra cliente,
                   empresa, valor, número (ou "sai ao emitir") e o aviso (ex.:
                   empresa sem cidade na ficha). Nada é gravado;
                 - Imprimir (ação IMPRIMIR) e Baixar PDF (ação EXPORTAR) emitem:
                   cada um conta como uma via (a segunda já sai "2ª via"). A
                   janela fica aberta e mostra o número que saiu;
                 - Enviar por e-mail (ação ENVIAR, P29d): abre a janela de e-mail
                   já com o contato do cliente, o assunto e a mensagem dos
                   parâmetros; só emite (e conta a via) ao clicar em Enviar;
                 - baixa de vários clientes de uma vez: um recibo por cliente e
                   empresa, escolhido no campo "Recibo de".
               Regras, numeração e permissão ficam no banco (FIN_Recibo_Emitir).
   Uso       : if (Recibo.pode(acoes)) await Recibo.abrir([{ idBaixa: 7 }], acoes);
               const lista = await Recibo.daBaixa(idPrimeira, itens);
                 // itens = [{ ID_LANCAMENTO, NUMERO }] recebidos na mesma gravação
   ========================================================================== */
'use strict';

const Recibo = (() => {
  /** Há alguma saída liberada para o usuário (acoes = Set das ações de Contas a receber). */
  const pode = (acoes) => !!acoes && (acoes.has('IMPRIMIR') || acoes.has('EXPORTAR') || acoes.has('ENVIAR'));

  /**
   * Recibos de uma gravação: um por cliente e empresa. Devolve [{ idBaixa, rotulo }] ou null (recusa já mostrada).
   * Um lançamento só = um recibo só, sem consulta. Com vários, a ficha de cada um diz o cliente e a baixa que entrou.
   */
  async function daBaixa(idPrimeira, itens) {
    const lancamentos = [...new Set(itens.map((i) => i.ID_LANCAMENTO))];
    if (lancamentos.length <= 1) return [{ idBaixa: idPrimeira, rotulo: '' }];
    const grupos = new Map();
    for (const id of lancamentos) {
      const r = await Api.get('/api/fin/lancamentos/' + id);
      if (!(await Mensagens.tratar(r))) return null;
      const l = r.dados;
      const chave = l.ID_EMPRESA + '|' + l.ID_PESSOA;
      if (grupos.has(chave)) continue;
      const numeros = new Set(itens.filter((i) => i.ID_LANCAMENTO === id).map((i) => Number(i.NUMERO)));
      const nova = (l.BAIXAS || []).filter((b) => b.id >= idPrimeira && !b.estornada && !b.idBaixaEstornada && Number(b.liquido) > 0 && numeros.has(Number(b.parcela)))
        .sort((a, b) => a.id - b.id)[0];
      if (nova) grupos.set(chave, { idBaixa: nova.id, rotulo: (l.PESSOA_NOME || 'Sem cliente') + ' (' + l.EMPRESA_NOME + ')' });
    }
    return [...grupos.values()].sort((a, b) => a.rotulo.localeCompare(b.rotulo, 'pt-BR'));
  }

  async function conferir(idBaixa, acoes, acao) {
    const r = await Api.post('/api/fin/recibos/' + idBaixa + '/conferir', { acao: acao || ['IMPRIMIR', 'EXPORTAR', 'ENVIAR'].find((a) => acoes.has(a)) });
    return (await Mensagens.tratar(r)) ? r.dados : null;
  }

  async function abrir(recibos, acoes) {
    if (!recibos || !recibos.length) { await Mensagens.alerta('Não há recibo a emitir para este recebimento.'); return; }
    let atual = recibos[0];
    let dados = await conferir(atual.idBaixa, acoes);
    if (!dados && recibos.length === 1) return;

    await new Promise((resolver) => {
      const janela = document.createElement('dialog');
      janela.className = 'janela janela-larga janela-recibo';
      janela.setAttribute('aria-labelledby', 'janela-recibo-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Recibo');
      h2.id = 'janela-recibo-titulo';
      topo.append(h2);
      janela.append(topo);

      let escolha = null;
      if (recibos.length > 1) {
        escolha = document.createElement('select');
        recibos.forEach((x, i) => { const o = document.createElement('option'); o.value = String(i); o.textContent = x.rotulo; escolha.append(o); });
        const lab = Util.el('label', 'campo janela-campo', 'Recibo de');
        lab.dataset.dica = 'Foram recebidas contas de mais de um cliente ou empresa: sai um recibo para cada. Escolha, imprima ou baixe, e passe para o próximo.';
        lab.append(escolha);
        janela.append(lab);
      }

      const quadro = Util.el('dl', 'recibo-dados');
      const aviso = Util.el('div', 'aviso-faixa');
      aviso.setAttribute('role', 'note');
      const feito = Util.el('div', 'aviso-faixa faixa-ok');
      feito.setAttribute('role', 'status');
      feito.hidden = true;

      const barra = Util.el('div', 'janela-botoes');
      const botao = (texto, classe, dica) => {
        const b = Util.el('button', 'botao' + (classe ? ' ' + classe : ''), texto);
        b.type = 'button';
        b.dataset.dica = dica;
        barra.append(b);
        return b;
      };
      const btFechar = botao('Fechar', '', 'Fecha a janela (Esc). O recibo pode ser tirado depois, na aba Baixas do lançamento.');
      const saidas = [];
      if (acoes.has('ENVIAR')) saidas.push([botao('Enviar por e-mail…', acoes.has('IMPRIMIR') || acoes.has('EXPORTAR') ? '' : 'botao-principal', 'Abre o e-mail já preenchido para o cliente, com o recibo em PDF anexado. Só emite ao clicar em Enviar.'), 'ENVIAR']);
      if (acoes.has('EXPORTAR')) saidas.push([botao('Baixar PDF', acoes.has('IMPRIMIR') ? '' : 'botao-principal', 'Emite o recibo e baixa em PDF. Conta como uma via.'), 'EXPORTAR']);
      if (acoes.has('IMPRIMIR')) saidas.push([botao('Imprimir', 'botao-principal', 'Emite o recibo e abre a impressão. Conta como uma via.'), 'IMPRIMIR']);

      let ocupado = false;
      function desenhar() {
        quadro.replaceChildren();
        quadro.hidden = !dados;
        aviso.hidden = !dados || !dados.aviso;
        for (const [b] of saidas) b.disabled = ocupado || !dados;
        btFechar.disabled = ocupado;
        if (escolha) escolha.disabled = ocupado;
        if (!dados) return;
        aviso.textContent = dados.aviso || '';
        const linha = (rotulo, valor) => quadro.append(Util.el('dt', null, rotulo), Util.el('dd', null, valor));
        linha('Número', dados.numero ? dados.numero + ' (a próxima será a ' + dados.via + 'ª via)' : 'sai ao emitir');
        linha('Cliente', dados.cliente);
        linha('Empresa', dados.empresa);
        linha('Recebido em', Util.data(dados.dtPagamento));
        linha('Valor', Util.moeda(dados.valor) + (dados.parcelas > 1 ? ' (' + dados.parcelas + ' parcelas)' : ''));
      }

      async function emitir(acao) {
        if (ocupado) return;
        ocupado = true;
        feito.hidden = true;
        desenhar();
        try {
          let via = dados.via;
          if (acao === 'ENVIAR') {
            const e = await conferir(atual.idBaixa, acoes, 'ENVIAR');
            if (!e) return;
            const para = await Saidas.emailDocumento({
              titulo: 'Enviar o recibo por e-mail', tela: 'fin/lancamentos.html?tipo=R', idPessoa: e.idPessoa,
              para: e.emailPara, assunto: e.emailAssunto, mensagem: e.emailTexto,
              nota: (e.emailPara ? '' : 'O cliente não tem e-mail no cadastro: digite o endereço no "Para". ') + 'O recibo vai anexado em PDF. O envio conta como uma via, mesmo com vários destinatários.',
              enviar: async (corpo) => {
                const r = await Api.post('/api/fin/recibos/' + atual.idBaixa + '/email', corpo);
                if (r.sucesso) via = r.dados.via;
                return r;
              }
            });
            if (!para) return;
            dados = await conferir(atual.idBaixa, acoes);
            if (dados) {
              feito.textContent = 'Recibo nº ' + dados.numero + (via > 1 ? ' (' + via + 'ª via)' : '') + ' na fila de e-mail para ' + para + '.';
              feito.hidden = false;
            }
            return;
          }
          const r = await Api.baixar('/api/fin/recibos/' + atual.idBaixa + '/arquivo', { acao });
          if (!r.arquivo) { await Mensagens.tratar(r); return; }
          // dentro da janela: o que está fora dela fica parado enquanto ela está aberta
          if (acao === 'IMPRIMIR') await Saidas.imprimir(r.arquivo, janela);
          else Saidas.salvar(r.arquivo, r.nome);
          dados = await conferir(atual.idBaixa, acoes);
          if (dados) {
            feito.textContent = 'Recibo nº ' + dados.numero + (via > 1 ? ' (' + via + 'ª via)' : '') + (acao === 'IMPRIMIR' ? ' enviado para a impressão.' : ' baixado.');
            feito.hidden = false;
          }
        } finally {
          ocupado = false;
          desenhar();
        }
      }
      for (const [b, acao] of saidas) b.addEventListener('click', () => emitir(acao));

      if (escolha) escolha.addEventListener('change', async () => {
        atual = recibos[Number(escolha.value)];
        dados = null;
        ocupado = true;
        feito.hidden = true;
        desenhar();
        try { dados = await conferir(atual.idBaixa, acoes); } finally { ocupado = false; desenhar(); }
      });

      const fechar = () => { if (ocupado) return; janela.close(); janela.remove(); resolver(); };
      btFechar.addEventListener('click', fechar);
      janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });

      janela.append(quadro, aviso, feito, barra);
      desenhar();
      document.body.append(janela);
      janela.showModal();
      (saidas.length ? saidas[saidas.length - 1][0] : btFechar).focus();
    });
  }

  return { pode, daBaixa, abrir };
})();
