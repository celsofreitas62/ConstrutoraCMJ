/* =============================================================================
   SistemaCMJ - js/fin/boleto-site.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B5a, desenho aprovado pelo Celso)
   Descrição : Janela "Boleto do site" da aba Parcelas da conta a receber: marca as
               parcelas cujo boleto foi feito dentro do site do Sicredi. Parcela marcada
               não gera boleto no SisCMJ. Nosso número opcional. Não muda valor nem baixa.
               Só vão para o banco as linhas mexidas. Regras e permissão no banco.
   Uso       : const mudou = await BoletoSite.abrir({ idLancamento });
   ========================================================================== */
'use strict';

const BoletoSite = (() => {
  const comBarra = (n) => (/^\d{9}$/.test(n || '') ? n.substring(0, 2) + '/' + n.substring(2, 8) + '-' + n.substring(8) : n || '');
  const limpo = (t) => String(t || '').replace(/[\s/.-]/g, '');

  async function abrir({ idLancamento }) {
    const endereco = '/api/cob/lancamentos/' + idLancamento + '/boletos-site';
    const lido = await Api.get(endereco);
    if (!(await Mensagens.tratar(lido))) return false;
    const parcelas = (lido.dados && lido.dados.parcelas) || [];
    const historico = (lido.dados && lido.dados.historico) || [];

    return new Promise((resolver) => {
      let ocupado = false;
      const janela = document.createElement('dialog');
      janela.className = 'janela janela-boleto-site';
      janela.id = 'janela-boleto-site';
      janela.setAttribute('aria-labelledby', 'bs-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Boleto feito no site do Sicredi');
      h2.id = 'bs-titulo';
      topo.append(h2);
      const explica = Util.el('p', 'suave', 'Marque as parcelas que já têm boleto feito no site do Sicredi. Elas não geram outro boleto no SisCMJ. O recebimento continua pelo extrato, como hoje.');

      const cabecalho = (textos) => {
        const tr = Util.el('tr');
        for (const t of textos) { const th = t instanceof Node ? Util.el('th') : Util.el('th', null, t); if (t instanceof Node) th.append(t); th.scope = 'col'; tr.append(th); }
        const h = Util.el('thead');
        h.append(tr);
        return h;
      };
      const todas = document.createElement('input');
      todas.type = 'checkbox';
      todas.id = 'bs-todas';
      todas.setAttribute('aria-label', 'Marcar todas as parcelas em aberto');
      todas.dataset.dica = 'Marca ou desmarca todas as parcelas que podem mudar.';
      const tabela = Util.el('table', 'tabela tabela-larga');
      const corpo = Util.el('tbody');
      corpo.id = 'bs-linhas';
      tabela.append(cabecalho([todas, 'Nº', 'Vencimento', 'Saldo', 'Nosso número', 'Situação']), corpo);
      const rolagem = Util.el('div', 'rolagem');
      rolagem.append(tabela);

      const linhas = parcelas.map((p) => {
        const l = { p, marcada: !!p.MARCADA, numero: p.NOSSO_NUMERO || '' };
        const muda = l.marcada || !p.MOTIVO;   // tirar a marca pode sempre
        l.marca = document.createElement('input');
        l.marca.type = 'checkbox';
        l.marca.checked = l.marcada;
        l.marca.disabled = !muda;
        l.marca.setAttribute('aria-label', 'Boleto feito no site: parcela ' + p.NUMERO);
        l.marca.dataset.dica = muda ? 'Marcada: o boleto desta parcela foi feito no site do Sicredi. Tire a marca se ele foi cancelado no site.' : p.MOTIVO;
        l.nosso = document.createElement('input');
        l.nosso.value = comBarra(l.numero);
        l.nosso.maxLength = 15;
        l.nosso.autocomplete = 'off';
        l.nosso.setAttribute('aria-label', 'Nosso número da parcela ' + p.NUMERO);
        l.nosso.dataset.dica = 'Nosso número escrito no boleto, como 26/100001-2. Opcional.';
        l.marca.addEventListener('change', atualizar);
        l.nosso.addEventListener('input', atualizar);
        const td = (x, classe) => { const t = Util.el('td', classe); t.append(x); return t; };
        const sit = Util.el('td');
        if (l.marcada) sit.append(Util.el('span', 'situacao situacao-pendente', 'Boleto no site'), Util.el('div', 'subtitulo', p.USUARIO_MARCA + ' – ' + Util.dataHora(p.DT_MARCA)));
        else if (p.MOTIVO) sit.append(Util.el('span', 'suave', p.MOTIVO));
        const tr = Util.el('tr');
        tr.append(td(l.marca, 'col-marcar'), Util.el('td', null, p.NUMERO + '/' + p.QTD_PARCELAS), Util.el('td', null, Util.data(Util.dataIso(p.DT_VENCIMENTO))),
          Util.el('td', 'numero', Util.moeda(p.SALDO)), td(l.nosso), sit);
        corpo.append(tr);
        return l;
      });
      if (!linhas.length) {
        const td = Util.el('td', 'vazio', 'Este lançamento não tem parcelas.');
        td.colSpan = 6;
        const tr = Util.el('tr');
        tr.append(td);
        corpo.append(tr);
      }

      const totais = Util.el('div', 'baixa-rodape');
      totais.id = 'bs-totais';
      totais.setAttribute('role', 'status');
      const mudou = (l) => l.marca.checked !== l.marcada || (l.marca.checked && limpo(l.nosso.value) !== l.numero);
      const mexidas = () => linhas.filter(mudou);
      function atualizar() {
        for (const l of linhas) l.nosso.disabled = !l.marca.checked;
        const livres = linhas.filter((l) => !l.marca.disabled);
        const sim = livres.filter((l) => l.marca.checked).length;
        todas.disabled = !livres.length;
        todas.checked = sim > 0 && sim === livres.length;
        todas.indeterminate = sim > 0 && sim < livres.length;
        const n = mexidas().length;
        totais.replaceChildren(Util.el('span', null, 'Com boleto do site: ' + linhas.filter((l) => l.marca.checked).length + ' de ' + linhas.length),
          Util.el('strong', null, n ? n + (n === 1 ? ' parcela mudada, ainda não gravada' : ' parcelas mudadas, ainda não gravadas') : 'Nada mudado'));
      }
      todas.addEventListener('change', () => { for (const l of linhas) if (!l.marca.disabled) l.marca.checked = todas.checked; atualizar(); });

      const antigas = document.createElement('details');
      antigas.id = 'bs-historico';
      antigas.hidden = !historico.length;
      if (historico.length) {
        const t = Util.el('table', 'tabela tabela-larga');
        const tb = Util.el('tbody');
        for (const x of historico) {
          const tr = Util.el('tr');
          tr.append(Util.el('td', null, String(x.PARCELA)), Util.el('td', null, Util.data(Util.dataIso(x.DT_VENCIMENTO))), Util.el('td', 'numero', Util.moeda(x.VALOR)), Util.el('td', null, comBarra(x.NOSSO_NUMERO)),
            Util.el('td', null, x.USUARIO_CRIACAO + ' – ' + Util.dataHora(x.DT_CRIACAO)), Util.el('td', null, x.ATIVO ? 'Vale hoje' : x.USUARIO_RETIRADA + ' – ' + Util.dataHora(x.DT_RETIRADA)));
          tb.append(tr);
        }
        t.append(cabecalho(['Parcela', 'Vencimento', 'Saldo no dia', 'Nosso número', 'Marcada por', 'Retirada por']), tb);
        const rol = Util.el('div', 'rolagem');
        rol.append(t);
        antigas.append(Util.el('summary', null, 'Histórico das marcas (' + historico.length + ')'), rol);
      }

      const barra = Util.el('div', 'janela-botoes');
      const cancelar = Util.el('button', 'botao', 'Cancelar');
      cancelar.type = 'button';
      cancelar.dataset.dica = 'Fecha sem gravar (Esc).';
      const ok = Util.el('button', 'botao botao-principal', 'Gravar');
      ok.type = 'button';
      ok.dataset.dica = 'Grava as marcas (pede confirmação antes). Atalho: Ctrl+S.';
      barra.append(cancelar, ok);

      async function fechar(gravou, texto) {
        janela.close();
        janela.remove();
        if (texto) await Mensagens.concluido(texto);
        resolver(gravou);
      }
      async function gravar() {
        if (ocupado) return;
        ocupado = true;
        ok.disabled = true;
        try {
          const itens = mexidas();
          if (!itens.length) { await Mensagens.alerta('Nada foi mudado.', 'ATENCAO'); return; }
          const ruim = itens.find((l) => l.marca.checked && limpo(l.nosso.value) && !/^\d{9}$/.test(limpo(l.nosso.value)));
          if (ruim) { await Mensagens.alerta('Parcela ' + ruim.p.NUMERO + ': o nosso número tem 9 números, como 26/100001-2. Confira no boleto ou deixe em branco.', 'ATENCAO', { foco: ruim.nosso }); return; }
          const tiradas = itens.filter((l) => !l.marca.checked).length;
          const novas = itens.filter((l) => l.marca.checked && !l.marcada).length;
          const acertos = itens.length - tiradas - novas;
          const pergunta = [novas ? 'Marcar ' + novas + ' parcela(s) com boleto do site.' : '', acertos ? 'Acertar o nosso número de ' + acertos + ' parcela(s).' : '',
            tiradas ? 'Tirar a marca de ' + tiradas + ' parcela(s): elas voltam a poder gerar boleto no SisCMJ. Confira antes se o boleto do site foi cancelado.' : ''].filter(Boolean).join('\n');
          if (!(await Mensagens.confirmar('Gravar?', pergunta, 'Gravar'))) return;
          const r = await Api.post(endereco, { itens: itens.map((l) => ({ id: l.p.ID_PARCELA, marcado: l.marca.checked, nossoNumero: l.marca.checked ? limpo(l.nosso.value) : '' })) });
          if (!(await Mensagens.tratar(r))) return;
          fechar(true, r.mensagem || 'Marcas gravadas.');
        } finally {
          ocupado = false;
          ok.disabled = false;
        }
      }
      async function sair() {
        if (ocupado) return;
        if (mexidas().length && !(await Mensagens.confirmar('Descartar alterações?', 'As marcas mudadas ainda não foram gravadas. Elas serão perdidas.', 'Descartar'))) return;
        fechar(false);
      }
      ok.addEventListener('click', gravar);
      cancelar.addEventListener('click', sair);
      janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); sair(); });
      janela.addEventListener('keydown', (e) => { if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); gravar(); } });

      janela.append(topo, explica, rolagem, totais, antigas, barra);
      document.body.append(janela);
      janela.showModal();
      atualizar();
      const primeira = linhas.find((l) => !l.marca.disabled);
      (primeira ? primeira.marca : cancelar).focus();
    });
  }

  return { abrir };
})();
