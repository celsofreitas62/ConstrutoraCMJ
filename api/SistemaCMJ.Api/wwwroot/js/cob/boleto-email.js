/* =============================================================================
   SistemaCMJ - js/cob/boleto-email.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B6b, desenho do B6 aprovado pelo Celso)
   Descrição : Enviar boletos por e-mail ao cliente: um e-mail por cliente e empresa, com
               os boletos dele num PDF. Primeiro confere (POST /api/cob/boletos/email/conferir,
               nada gravado). Um cliente só: abre a janela do e-mail já preenchida
               (Saidas.emailDocumento). Vários: mostra a lista (a prévia); dá para abrir e
               enviar um de cada vez ou, no B6d, todos os que têm endereço com um clique
               (e confirmação). Nada sai sem alguém clicar em Enviar.
               Regras, textos e destinatários são da COBR_Boleto_Email_Listar; aqui só se mostra.
               B6c: o vencido vai com o valor para pagar no dia, no texto e no PDF.
   Uso       : if (await BoletoEmail.enviar([7, 8])) ...   // false = nada saiu; senão, os números dos
               boletos já tratados (os que foram e os que ficaram de fora do mesmo e-mail)
               opcoes.pagarEm = dia em que o cliente vai pagar o vencido (vazio = hoje).
   ========================================================================== */
'use strict';

const BoletoEmail = (() => {
  const SAI = ['', 'SEM_EMAIL'];   // SEM_EMAIL: dá para digitar o endereço
  let ocupado = false;
  const quantos = (n) => (n === 1 ? '1 boleto' : n + ' boletos');
  const motivos = (e) => e.fora.map((f) => (f.nossoNumero ? f.nossoNumero + ': ' : '') + f.mensagem);

  const diaDe = (e) => (e.boletos.find((b) => b.pagarEm) || {}).pagarEm;   // o mesmo dia no texto e no PDF, mesmo que a janela fique aberta até amanhã
  const tratados = (e) => [...e.boletos, ...e.fora].map((b) => b.id);
  const postar = (e, corpo) => Api.post('/api/cob/boletos/email', { ...corpo, boletos: e.boletos.map((b) => b.id), dataPagamento: diaDe(e) });

  /** Janela do e-mail de um cliente. Devolve o texto do "Para" se foi para a fila, ou false. */
  function abrirEmail(e) {
    const ids = e.boletos.map((b) => b.id);
    const pagarEm = diaDe(e);
    return Saidas.emailDocumento({
      titulo: ids.length === 1 ? 'Enviar o boleto por e-mail' : 'Enviar ' + quantos(ids.length) + ' por e-mail', tela: 'cob/boletos.html', idPessoa: e.idPessoa,
      para: e.para, assunto: e.assunto, mensagem: e.texto, mensagemMax: 100000,
      nota: (e.para ? '' : 'O cliente não tem e-mail no cadastro: digite o endereço no "Para". ')
        + 'Vai anexado um PDF com ' + quantos(ids.length) + ', R$ ' + Util.moeda(e.total) + ', de ' + e.cliente + '.'
        + (pagarEm ? ' ' + (ids.length === 1 ? 'Está vencido: mostra' : 'Os vencidos mostram') + ' o valor para pagar em ' + Util.data(pagarEm) + (ids.length === 1 ? ', R$ ' + Util.moeda(e.boletos[0].pagar) : '') + '.' : '')
        + (e.fora.length ? ' Não vai: ' + motivos(e).join(' ') : ''),
      enviar: (corpo) => postar(e, corpo)
    });
  }

  /** Vários clientes (ou boletos que não podem ir): um e-mail por linha. Devolve os boletos tratados, ou false se nada saiu. */
  function lista(emails) {
    return new Promise((resolver) => {
      const feitos = [];
      const linhas = [];          // { e, acao, botao }: as que ainda podem ir
      let enviando = false, parar = false;
      const janela = Util.el('dialog', 'janela janela-boleto-lista');
      janela.id = 'janela-boleto-email';
      janela.setAttribute('aria-labelledby', 'be-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Enviar boletos por e-mail');
      h2.id = 'be-titulo';
      topo.append(h2);
      const texto = Util.el('p', 'janela-texto', 'Sai um e-mail para cada cliente e empresa. Confira a lista. Dá para abrir e enviar um de cada vez, ou enviar todos juntos.');
      const andamento = Util.el('p', 'subtitulo');
      andamento.id = 'be-andamento';
      andamento.setAttribute('role', 'status');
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
          const linha = { e, acao, botao: b };
          linhas.push(linha);
          b.addEventListener('click', async () => {
            b.disabled = true;
            const para = await abrirEmail(e);
            b.disabled = false;
            if (!para) { b.focus(); return; }
            naFila(linha, para);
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
      fechar.dataset.dica = 'Fecha a janela (Esc). O que ainda não foi enviado não sai.';
      const todos = Util.el('button', 'botao botao-principal');
      todos.type = 'button';
      todos.id = 'be-todos';
      todos.dataset.dica = 'Envia, de uma vez, os e-mails que já têm endereço, com o texto padrão. Pede confirmação antes.';
      barra.append(fechar, todos);

      const comEndereco = () => linhas.filter((l) => l.e.para);
      function contar() {
        const n = comEndereco().length;
        todos.hidden = enviando || n < 2;   // com um só, basta abrir o e-mail
        todos.textContent = 'Enviar os ' + n + ' e-mails…';
      }
      function tirar(linha) { linhas.splice(linhas.indexOf(linha), 1); contar(); }
      function naFila(linha, para) {
        feitos.push(...tratados(linha.e));
        linha.acao.replaceChildren(Util.el('span', 'situacao situacao-ativo', 'Na fila de envio'), Util.el('div', 'subtitulo', para));
        tirar(linha);
      }

      /** Um de cada vez, na ordem da lista. Recusa: mostra o motivo e segue. Falha sem resposta certa: para, porque o e-mail pode ter saído. */
      async function enviarTodos() {
        const vez = comEndereco();
        const semEndereco = linhas.length - vez.length;
        const total = vez.reduce((s, l) => s + Number(l.e.total || 0), 0);
        if (!(await Mensagens.confirmar('Enviar ' + vez.length + ' e-mails?', 'Vão ' + quantos(vez.reduce((s, l) => s + l.e.boletos.length, 0)) + ', R$ ' + Util.moeda(total)
          + ', em ' + vez.length + ' e-mails, com o texto padrão. Depois de enviado, não dá para desfazer.'
          + (semEndereco ? ' Sem endereço, não ' + (semEndereco === 1 ? 'vai: 1 cliente.' : 'vão: ' + semEndereco + ' clientes.') : ''), 'Enviar todos'))) { todos.focus(); return; }
        enviando = true;
        parar = false;
        contar();
        fechar.textContent = 'Parar';
        fechar.dataset.dica = 'Para depois do e-mail que está saindo agora. Os seguintes não são enviados.';
        fechar.focus();
        for (const l of linhas) l.botao.disabled = true;
        let ok = 0, recusados = 0, semResposta = false;
        for (const [i, l] of vez.entries()) {
          if (parar) break;
          andamento.textContent = 'Enviando ' + (i + 1) + ' de ' + vez.length + '…';
          l.acao.scrollIntoView({ block: 'nearest' });
          const r = await postar(l.e, { para: l.e.para, cc: '', copiaParaMim: false, assunto: l.e.assunto, mensagem: l.e.texto });
          if (r.sucesso) { naFila(l, l.e.para); ok += 1; continue; }
          if (r.tipo === 'ERRO') {
            semResposta = true;
            l.acao.replaceChildren(Util.el('span', 'situacao situacao-vencida', 'Não confirmado'), Util.el('div', 'subtitulo', r.mensagem + ' Antes de repetir, veja na linha do tempo do boleto se ele foi enviado.'));
            tirar(l);
            break;
          }
          recusados += 1;
          l.acao.replaceChildren(Util.el('span', 'situacao situacao-vencida', 'Não saiu'), Util.el('div', 'subtitulo', r.mensagem), l.botao);
        }
        enviando = false;
        for (const l of linhas) l.botao.disabled = false;
        fechar.textContent = 'Fechar';
        fechar.dataset.dica = 'Fecha a janela (Esc). O que ainda não foi enviado não sai.';
        contar();
        const naoTentados = vez.length - ok - recusados - (semResposta ? 1 : 0);
        const resumo = (ok === 1 ? '1 e-mail foi' : ok + ' e-mails foram') + ' para a fila de envio.'
          + (recusados ? ' Não saíram: ' + recusados + ' (o motivo está na lista).' : '')
          + (semResposta ? ' O envio parou: 1 e-mail ficou sem confirmação (veja na lista).' : '')
          + (naoTentados ? ' Ainda não enviados: ' + naoTentados + '.' : '');
        andamento.textContent = resumo;
        if (recusados || semResposta) await Mensagens.alerta(resumo);
        else await Mensagens.concluido(resumo);
        fechar.focus();
      }
      todos.addEventListener('click', enviarTodos);

      const sair = () => {
        if (enviando) { parar = true; andamento.textContent = 'Parando depois deste e-mail…'; return; }
        janela.close(); janela.remove(); resolver(feitos.length ? feitos : false);
      };
      fechar.addEventListener('click', sair);
      janela.addEventListener('cancel', (ev) => { ev.preventDefault(); sair(); });
      contar();
      janela.append(topo, texto, rolagem, andamento, barra);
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
      return tratados(e);
    } finally { ocupado = false; }
  }

  return { enviar };
})();
