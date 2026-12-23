/* =============================================================================
   SistemaCMJ - js/cob/boleto-emitir.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B5c2, desenho do B5 aprovado pelo Celso)
   Descrição : Janela Emitir boletos, em dois passos na mesma janela:
                 1. escolher as parcelas a vencer, sem boleto e sem a marca do site, das
                    empresas com a cobrança ligada (GET /api/cob/boletos/a-emitir);
                 2. conferir (prévia, nada gravado): o que sai, o que fica de fora e por quê;
                    o reajuste pendente só sai se a pessoa marcar a linha.
               Emitir manda a quantidade e o total que a pessoa viu: se mudou, o banco
               recusa tudo. Regras na COBR_Boleto_Emitir.
   Uso       : if (await BoletoEmitir.abrir()) ...   // true = emitiu
   ========================================================================== */
'use strict';

const BoletoEmitir = (() => {
  const botao = (texto, dica, classe, clicar) => {
    const b = Util.el('button', 'botao' + (classe ? ' ' + classe : ''), texto);
    b.type = 'button';
    b.dataset.dica = dica;
    b.addEventListener('click', clicar);
    return b;
  };
  const plural = (n, um, varios) => n.toLocaleString('pt-BR') + ' ' + (n === 1 ? um : varios);
  const somar = (lista, campo) => lista.reduce((t, x) => t + Math.round(Number(x[campo]) * 100), 0) / 100;
  /** Último dia do mês que vem: o costume é emitir o mês seguinte. */
  const fimDoMesQueVem = () => { const h = new Date(); return new Date(h.getFullYear(), h.getMonth() + 2, 0).toLocaleDateString('sv-SE'); };

  function tabelaDe(titulos, idCorpo) {
    const tabela = Util.el('table', 'tabela tabela-larga');
    const tr = Util.el('tr');
    for (const t of titulos) {
      const th = Util.el('th', t === 'Valor' ? 'numero' : null, t instanceof Node ? undefined : t);
      if (t instanceof Node) th.append(t);
      th.scope = 'col';
      tr.append(th);
    }
    const thead = Util.el('thead');
    thead.append(tr);
    const corpo = Util.el('tbody');
    corpo.id = idCorpo;
    tabela.append(thead, corpo);
    const rolagem = Util.el('div', 'rolagem');
    rolagem.append(tabela);
    return { rolagem, corpo };
  }
  function celula(texto, sub, classe) {
    const td = Util.el('td', classe || null, texto || '');
    if (sub) td.append(Util.el('div', 'subtitulo', sub));
    return td;
  }

  async function abrir() {
    if (document.getElementById('janela-emitir')) return false;
    const ate = fimDoMesQueVem();
    const inicial = await Api.get('/api/cob/boletos/a-emitir', { ate });
    if (!(await Mensagens.tratar(inicial))) return false;
    if (!inicial.dados.empresas.length) {
      await Mensagens.alerta('Nenhuma empresa está com a cobrança ligada. Ligue em Cobrança › Convênios de cobrança.', 'ATENCAO');
      return false;
    }

    return new Promise((resolver) => {
      let parcelas = [];
      let total = 0;
      let escolhidas = new Map();   // id -> parcela
      let ocupado = false;
      let pedido = 0;
      const janela = Util.el('dialog', 'janela janela-boleto-lista');
      janela.id = 'janela-emitir';
      janela.setAttribute('aria-labelledby', 'em-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Emitir boletos');
      h2.id = 'em-titulo';
      topo.append(h2);
      const passo1 = Util.el('div');
      const passo2 = Util.el('div');
      passo2.hidden = true;
      janela.append(topo, passo1, passo2);

      const fechar = (v) => { janela.close(); janela.remove(); resolver(v); };
      async function sair() {
        if (ocupado) return;
        if (escolhidas.size && !(await Mensagens.confirmar('Sair sem emitir?', 'As parcelas escolhidas serão perdidas. Nenhum boleto foi emitido.', 'Sair'))) return;
        fechar(false);
      }

      // ------------------------------------------------------------- passo 1: escolher
      const filtros = Util.el('div', 'linha-meses');
      const campo = (rotulo, dica, el, id) => { const l = Util.el('label', 'campo', rotulo); l.dataset.dica = dica; el.id = id; l.append(el); filtros.append(l); return el; };
      const empresa = campo('Empresa', 'Só aparecem as empresas com a cobrança ligada.', document.createElement('select'), 'em-empresa');
      if (inicial.dados.empresas.length > 1) empresa.append(new Option('Todas', ''));
      for (const e of inicial.dados.empresas) empresa.append(new Option(e.nome + (e.producao ? '' : ' (homologação)'), String(e.id)));
      const dataDe = campo('Vencimento de', 'Primeiro vencimento. Em branco: a partir de hoje.', document.createElement('input'), 'em-de');
      const dataAte = campo('Até', 'Último vencimento. Começa no fim do mês que vem.', document.createElement('input'), 'em-ate');
      dataDe.type = dataAte.type = 'date';
      dataAte.value = ate;
      const busca = campo('Procurar', 'Parte do cliente, do histórico ou do documento; nº do lançamento; ou o valor exato. A lista atualiza sozinha.', document.createElement('input'), 'em-busca');
      busca.type = 'search';
      busca.maxLength = 100;

      const todas = document.createElement('input');
      todas.type = 'checkbox';
      todas.id = 'em-todas';
      todas.setAttribute('aria-label', 'Escolher todas as parcelas da lista');
      todas.dataset.dica = 'Escolhe ou tira todas as parcelas que estão na lista.';
      const lista = tabelaDe([todas, 'Vencimento', 'Cliente', 'Referente', 'Valor'], 'em-linhas');
      const totais = Util.el('div', 'baixa-rodape');
      totais.id = 'em-totais';
      totais.setAttribute('role', 'status');
      const conferir = botao('Conferir', 'Mostra o que pode ser emitido e o que fica de fora, com o motivo. Nada é gravado ainda.', 'botao-principal', () => previa());
      conferir.id = 'em-conferir';
      const barra1 = Util.el('div', 'janela-botoes');
      barra1.append(botao('Cancelar', 'Fecha sem emitir (Esc).', '', sair), conferir);
      passo1.append(Util.el('p', 'suave', 'Parcelas a vencer que ainda não têm boleto. A vencida não aparece: o banco não registra boleto com vencimento passado.'), filtros, lista.rolagem, totais, barra1);

      function contar() {
        const n = escolhidas.size;
        todas.checked = n > 0 && n === parcelas.length;
        todas.indeterminate = n > 0 && n < parcelas.length;
        totais.replaceChildren(Util.el('span', null, total > parcelas.length ? 'Mostrando as primeiras ' + parcelas.length + ' de ' + total.toLocaleString('pt-BR') + ': use os filtros' : 'Na lista: ' + total),
          Util.el('strong', null, n ? plural(n, 'escolhida', 'escolhidas') + ' · R$ ' + Util.moeda(somar([...escolhidas.values()], 'saldo')) : 'Nenhuma escolhida'));
        conferir.disabled = !n;
      }
      function desenhar(dados) {
        parcelas = dados.parcelas;
        total = dados.total;
        // o que saiu da lista deixa de estar escolhido, para ninguém emitir sem ver
        escolhidas = new Map(parcelas.filter((p) => escolhidas.has(p.id)).map((p) => [p.id, p]));
        lista.corpo.replaceChildren();
        if (!parcelas.length) {
          const td = Util.el('td', 'vazio', 'Nenhuma parcela a emitir com esses filtros.');
          td.colSpan = 5;
          const tr = Util.el('tr');
          tr.append(td);
          lista.corpo.append(tr);
        }
        for (const p of parcelas) {
          const m = document.createElement('input');
          m.type = 'checkbox';
          m.checked = escolhidas.has(p.id);
          m.dataset.id = p.id;
          m.setAttribute('aria-label', 'Emitir: ' + (p.cliente || 'sem cliente') + ', vencimento ' + Util.data(p.vencimento) + ', ' + Util.moeda(p.saldo));
          m.addEventListener('change', () => { if (m.checked) escolhidas.set(p.id, p); else escolhidas.delete(p.id); contar(); });
          const td = Util.el('td', 'col-marcar');
          td.append(m);
          const tr = Util.el('tr');
          tr.append(td, celula(Util.data(p.vencimento)), celula(p.cliente || '(sem cliente)', p.empresa + (p.producao ? '' : ' · homologação')),
            celula(p.historico, [p.documento && 'doc. ' + p.documento, 'parcela ' + p.parcela + '/' + p.qtdParcelas].filter(Boolean).join(' · ')), celula(Util.moeda(p.saldo), '', 'numero'));
          lista.corpo.append(tr);
        }
        contar();
      }
      async function ler() {
        const este = ++pedido;
        const r = await Api.get('/api/cob/boletos/a-emitir', { empresa: empresa.value, de: dataDe.value, ate: dataAte.value, busca: busca.value.trim() });
        if (este !== pedido || !janela.isConnected) return;
        if (!(await Mensagens.tratar(r, { foco: dataDe }))) return;
        desenhar(r.dados);
      }
      todas.addEventListener('change', () => {
        escolhidas = new Map(todas.checked ? parcelas.map((p) => [p.id, p]) : []);
        for (const m of lista.corpo.querySelectorAll('input[type=checkbox]')) m.checked = todas.checked;
        contar();
      });
      for (const el of [empresa, dataDe, dataAte]) el.addEventListener('change', ler);
      busca.addEventListener('input', Util.atrasar(ler, 350));

      // ------------------------------------------------------------- passo 2: conferir e emitir
      async function previa() {
        if (ocupado || !escolhidas.size) return;
        ocupado = true;
        conferir.disabled = true;
        try {
          const r = await Api.post('/api/cob/boletos/emitir', { parcelas: [...escolhidas.keys()], somenteConferir: true });
          if (!(await Mensagens.tratar(r))) return;
          mostrarPrevia(r.dados.boletos);
        } finally { ocupado = false; contar(); }
      }
      function voltar() {
        if (ocupado) return;
        passo2.hidden = true;
        passo2.replaceChildren();
        passo1.hidden = false;
        h2.textContent = 'Emitir boletos';
        ler();
        conferir.focus();
      }

      function mostrarPrevia(boletos) {
        const prontos = boletos.filter((b) => b.situacao === 'OK');
        const avisos = boletos.filter((b) => b.situacao === 'AVISO');
        const recusas = boletos.filter((b) => b.situacao === 'RECUSA');
        const aceitos = new Set();
        const dados = (b) => escolhidas.get(b.idParcela) || {};
        const vao = () => [...prontos, ...avisos.filter((b) => aceitos.has(b.idParcela))];

        const t = tabelaDe(['Vencimento', 'Cliente', 'Valor', 'O que acontece'], 'em-previa');
        for (const b of [...recusas, ...avisos, ...prontos]) {
          const oque = Util.el('td');
          const [nome, classe] = b.situacao === 'OK' ? ['Pronto', 'situacao-ativo'] : b.situacao === 'AVISO' ? ['Falta conferir', 'situacao-pendente'] : ['Fica de fora', 'situacao-vencida'];
          oque.append(Util.el('span', 'situacao ' + classe, nome));
          if (b.mensagem) oque.append(Util.el('div', 'subtitulo', b.mensagem));
          if (b.situacao === 'AVISO') {
            const m = document.createElement('input');
            m.type = 'checkbox';
            m.dataset.aviso = b.idParcela;
            const l = Util.el('label', 'marcacao');
            l.append(m, document.createTextNode(' Estou ciente, emitir assim mesmo'));
            m.addEventListener('change', () => { if (m.checked) aceitos.add(b.idParcela); else aceitos.delete(b.idParcela); contarPrevia(); });
            oque.append(l);
          }
          const tr = Util.el('tr');
          tr.append(celula(Util.data(b.vencimento)), celula(b.cliente || dados(b).cliente || '(sem cliente)', [dados(b).empresa, b.parcela && 'parcela ' + b.parcela + '/' + b.qtdParcelas].filter(Boolean).join(' · ')), celula(Util.moeda(b.valor), '', 'numero'), oque);
          t.corpo.append(tr);
        }
        const rodape = Util.el('div', 'baixa-rodape');
        rodape.id = 'em-previa-totais';
        rodape.setAttribute('role', 'status');
        const emitir = botao('Emitir', 'Emite os boletos prontos (pede confirmação antes).', 'botao-principal', () => gravar());
        emitir.id = 'em-emitir';
        function contarPrevia() {
          const v = vao();
          const fora = boletos.length - v.length;
          rodape.replaceChildren(...(fora ? [Util.el('span', null, fora + ' de fora')] : []), Util.el('strong', null, plural(v.length, 'boleto', 'boletos') + ' · R$ ' + Util.moeda(somar(v, 'valor'))));
          emitir.textContent = v.length ? 'Emitir ' + plural(v.length, 'boleto', 'boletos') : 'Emitir';
          emitir.disabled = !v.length;
        }

        async function gravar() {
          const v = vao();
          if (ocupado || !v.length) return;
          ocupado = true;
          emitir.disabled = true;
          try {
            const homologacao = v.filter((b) => dados(b).producao === false).length;
            const valor = somar(v, 'valor');
            if (!(await Mensagens.confirmar('Gravar?', 'Emitir ' + plural(v.length, 'boleto', 'boletos') + ', no total de R$ ' + Util.moeda(valor) + '? Com o boleto emitido, a parcela não pode ser alterada nem reajustada.'
              + (homologacao ? '\n\n' + plural(homologacao, 'boleto é', 'boletos são') + ' de homologação: só para o Sicredi conferir.' : ''), 'Emitir'))) return;
            const r = await Api.post('/api/cob/boletos/emitir', { parcelas: v.map((b) => b.idParcela), avisos: aceitos.size ? 'REAJUSTE_PENDENTE' : '', somenteConferir: false, qtdPrevia: v.length, totalPrevia: valor });
            if (!(await Mensagens.tratar(r))) return;
            await Mensagens.concluido(r.mensagem + ' O próximo passo é a remessa: o cliente só pode pagar depois que o banco registrar.');
            fechar(true);
          } finally { ocupado = false; contarPrevia(); }
        }

        const barra2 = Util.el('div', 'janela-botoes');
        barra2.append(botao('Voltar', 'Volta para a escolha das parcelas. Nada foi emitido.', '', voltar), emitir);
        passo2.replaceChildren();
        if (boletos.some((b) => b.situacao !== 'RECUSA' && dados(b).producao === false)) passo2.append(Util.el('div', 'aviso-faixa', 'Há boletos de empresa em homologação: são só para o Sicredi conferir e não valem como cobrança.'));
        passo2.append(t.rolagem, rodape, barra2);
        passo1.hidden = true;
        passo2.hidden = false;
        h2.textContent = 'Conferir os boletos';
        contarPrevia();
        (emitir.disabled ? barra2.firstElementChild : emitir).focus();
      }

      janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); if (passo2.hidden) sair(); else voltar(); });
      document.body.append(janela);
      janela.showModal();
      desenhar(inicial.dados);
      if (inicial.dados.empresas.length === 1) empresa.disabled = true;
      busca.focus();
    });
  }

  return { abrir };
})();
