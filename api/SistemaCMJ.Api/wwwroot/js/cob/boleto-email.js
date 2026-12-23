/* =============================================================================
   SistemaCMJ - js/cob/boleto-email.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B6b, desenho do B6 aprovado pelo Celso)
   Descrição : Enviar boletos por e-mail ao cliente: um e-mail por cliente e empresa, com
               os boletos dele num PDF. Primeiro confere (POST /api/cob/boletos/email/conferir,
               nada gravado). Um cliente só: abre a janela do e-mail já preenchida
               (Saidas.emailDocumento). Vários: mostra a lista, e cada e-mail é aberto e
               enviado de uma vez. Nada sai sem alguém clicar em Enviar.
               Regras, textos e destinatários são da COBR_Boleto_Email_Listar; aqui só se mostra.
               B6c: o vencido vai com o valor para pagar no dia, no texto e no PDF.
   Uso       : if (await BoletoEmail.enviar([7, 8])) ...   // true = pelo menos um e-mail na fila
               opcoes.pagarEm = dia em que o cliente vai pagar o vencido (vazio = hoje).
   ========================================================================== */
'use strict';

const BoletoEmail = (() => {
  const SAI = ['', 'SEM_EMAIL'];   // SEM_EMAIL: dá para digitar o endereço
  let ocupado = false;
  const quantos = (n) => (n === 1 ? '1 boleto' : n + ' boletos');
  const motivos = (e) => e.fora.map((f) => (f.nossoNumero ? f.nossoNumero + ': ' : '') + f.mensagem);

  /** Janela do e-mail de um cliente. Devolve o texto do "Para" se foi para a fila, ou false. */
  function abrirEmail(e) {
    const ids = e.boletos.map((b) => b.id);
    const pagarEm = (e.boletos.find((b) => b.pagarEm) || {}).pagarEm;   // o mesmo dia no texto e no PDF, mesmo que a janela fique aberta até amanhã
    return Saidas.emailDocumento({
      titulo: ids.length === 1 ? 'Enviar o boleto por e-mail' : 'Enviar ' + quantos(ids.length) + ' por e-mail', tela: 'cob/boletos.html', idPessoa: e.idPessoa,
      para: e.para, assunto: e.assunto, mensagem: e.texto, mensagemMax: 100000,
      nota: (e.para ? '' : 'O cliente não tem e-mail no cadastro: digite o endereço no "Para". ')
        + 'Vai anexado um PDF com ' + quantos(ids.length) + ', R$ ' + Util.moeda(e.total) + ', de ' + e.cliente + '.'
        + (pagarEm ? ' ' + (ids.length === 1 ? 'Está vencido: mostra' : 'Os vencidos mostram') + ' o valor para pagar em ' + Util.data(pagarEm) + (ids.length === 1 ? ', R$ ' + Util.moeda(e.boletos[0].pagar) : '') + '.' : '')
        + (e.fora.length ? ' Não vai: ' + motivos(e).join(' ') : ''),
      enviar: (corpo) => Api.post('/api/cob/boletos/email', { ...corpo, boletos: ids, dataPagamento: pagarEm })
    });
  }

  /** Vários clientes (ou boletos que não podem ir): um e-mail por linha. Devolve true se algum saiu. */
  function lista(emails) {
    return new Promise((resolver) => {
      let enviou = false;
      const janela = Util.el('dialog', 'janela janela-boleto-lista');
      janela.id = 'janela-boleto-email';
      janela.setAttribute('aria-labelledby', 'be-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Enviar boletos por e-mail');
      h2.id = 'be-titulo';
      topo.append(h2);
      const texto = Util.el('p', 'janela-texto', 'Sai um e-mail para cada cliente e empresa. Abra, confira e envie um de cada vez.');
      const tabela = Util.el('table', 'tabela tabela-larga');
      const trh = Util.el('tr');
      for (const t of ['Cliente', 'Boletos', 'Total', 'Para', 'E-mail']) {
        const th = Util.el('th', t === 'Total' ? 'numero' : null, t);
        th.scope = 'col';
        trh.append(th);
      }
      const thead = Util.el('thead');
      thead.append(trh);
      const corpo = Util.el('tbody');
      corpo.id = 'be-linhas';
      for (const e of emails) {
        const tr = Util.el('tr');
        const cliente = Util.el('td', null, e.cliente || 'Boleto não encontrado');
        if (e.empresa) cliente.append(Util.el('div', 'subtitulo', e.empresa));
        const bol = Util.el('td', null, e.qtd ? quantos(e.qtd) : 'Nenhum');
        for (const m of motivos(e)) bol.append(Util.el('div', 'subtitulo', 'Não vai: ' + m));
        const acao = Util.el('td');
        if (SAI.includes(e.codigo)) {
          const b = Util.el('button', 'botao botao-pequeno', 'Abrir e-mail…');
          b.type = 'button';
          b.setAttribute('aria-label', 'Abrir o e-mail de ' + e.cliente + ', ' + e.empresa);
          b.dataset.dica = 'Abre o e-mail já preenchido, para conferir e enviar.';
          b.addEventListener('click', async () => {
            b.disabled = true;
            const para = await abrirEmail(e);
            b.disabled = false;
            if (!para) { b.focus(); return; }
            enviou = true;
            const ok = Util.el('span', 'situacao situacao-ativo', 'Na fila de envio');
            ok.setAttribute('role', 'status');
            acao.replaceChildren(ok, Util.el('div', 'subtitulo', para));
            (corpo.querySelector('button') || fechar).focus();
          });
          acao.append(b);
        } else acao.append(Util.el('span', 'situacao situacao-vencida', 'Não sai'), Util.el('div', 'subtitulo', e.codigo === 'NENHUM' ? '' : e.mensagem));
        tr.append(cliente, bol, Util.el('td', 'numero', Util.moeda(e.total)), Util.el('td', null, e.para || (SAI.includes(e.codigo) ? 'Sem e-mail: digitar ao abrir' : '')), acao);
        corpo.append(tr);
      }
      tabela.append(thead, corpo);
      const rolagem = Util.el('div', 'rolagem');
      rolagem.append(tabela);
      const barra = Util.el('div', 'janela-botoes');
      const fechar = Util.el('button', 'botao', 'Fechar');
      fechar.type = 'button';
      fechar.dataset.dica = 'Fecha a janela (Esc). Os e-mails não abertos não são enviados.';
      barra.append(fechar);
      const sair = () => { janela.close(); janela.remove(); resolver(enviou); };
      fechar.addEventListener('click', sair);
      janela.addEventListener('cancel', (ev) => { ev.preventDefault(); sair(); });
      janela.append(topo, texto, rolagem, barra);
      document.body.append(janela);
      janela.showModal();
      (corpo.querySelector('button') || fechar).focus();
    });
  }

  async function enviar(ids, opcoes = {}) {
    if (ocupado || !ids.length) return false;
    ocupado = true;
    try {
      const r = await Api.post('/api/cob/boletos/email/conferir', { boletos: ids, dataPagamento: opcoes.pagarEm || undefined });
      if (!(await Mensagens.tratar(r))) return false;
      const emails = r.dados.emails;
      if (emails.length > 1) return await lista(emails);
      const e = emails[0];
      if (!SAI.includes(e.codigo)) {
        if (e.codigo === 'NENHUM' && e.fora.length > 1) return await lista(emails);
        await Mensagens.alerta(e.mensagem, 'ATENCAO');
        return false;
      }
      const para = await abrirEmail(e);
      if (!para) return false;
      await Mensagens.concluido(quantos(e.qtd) + (e.qtd === 1 ? ' colocado' : ' colocados') + ' na fila de e-mail para ' + para + '.');
      return true;
    } finally { ocupado = false; }
  }

  return { enviar };
})();
