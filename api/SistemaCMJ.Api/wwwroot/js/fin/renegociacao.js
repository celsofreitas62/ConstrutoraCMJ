/* =============================================================================
   SistemaCMJ - js/fin/renegociacao.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 24/12/2026 (P40b, desenho aprovado pelo Celso)
   Descrição : Renegociar parcelas a receber, com juros. Janela "Renegociar":
                 - marca a parcela (ou várias da mesma compra), a data até quando
                   contam multa e juros, em quantas vezes e o 1º vencimento;
                 - multa e juros vêm calculados e podem ser mudados, com motivo;
                 - toda mudança refaz a prévia (nada gravado); o vencimento de
                   cada parcela nova pode ser trocado na linha;
                 - ao gravar, a parcela antiga é encerrada sem dinheiro e as
                   novas nascem num lançamento próprio.
               Desfazer pede o motivo. P40c: demonstrativo em PDF, com linhas
               para assinatura (imprimir ou baixar). Regras e permissão no banco
               (FIN_Renegociacao_*).
   Uso       : const r = await Renegociacao.abrir({ idParcela, marcadas: [ids] }); // null ou { idLancamento }
               const lista = await Renegociacao.listar({ idLancamento });          // [] se não der
               const mudou = await Renegociacao.desfazer(linha);
   ========================================================================== */
'use strict';

const Renegociacao = (() => {
  const isoDe = (d) => d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  const hojeIso = () => isoDe(new Date());
  /** Mesmo dia no mês que vem (31 vira o último dia dos meses mais curtos). */
  function mesQueVem() {
    const h = new Date();
    const ultimo = new Date(h.getFullYear(), h.getMonth() + 2, 0).getDate();
    return isoDe(new Date(h.getFullYear(), h.getMonth() + 1, Math.min(h.getDate(), ultimo)));
  }

  /** Falhou: lista vazia, a tela segue sem o aviso. */
  async function listar(filtro) {
    const r = await Api.get('/api/fin/renegociacoes', filtro || {});
    return r.sucesso && Array.isArray(r.dados) ? r.dados : [];
  }

  /** ID_PARCELA das parcelas antigas de renegociações ativas: "Renegociada" no lugar de "Recebida". */
  const antigas = (lista) => new Set(lista.filter((x) => x.SITUACAO === 'ATIVA').flatMap((x) => (x.ORIGENS || []).map((o) => o.idParcela)));
  /** Idem, pelos lançamentos: para a visão por lançamento, quando ele tem uma parcela só. */
  const lancamentosAntigos = (lista) => new Set(lista.filter((x) => x.SITUACAO === 'ATIVA').flatMap((x) => (x.ORIGENS || []).map((o) => o.idLancamento)));

  async function abrir({ idParcela, marcadas = [] }) {
    const rp = await Api.get('/api/fin/renegociacoes/parcelas', { idParcela });
    if (!(await Mensagens.tratar(rp))) return null;
    const parcelas = rp.dados || [];
    if (!parcelas.length) { await Mensagens.alerta('Esta parcela não pode ser renegociada: ela não está em aberto, é só uma previsão ou é só contábil.', 'ATENCAO'); return null; }

    return new Promise((resolver) => {
      let previa = null;        // dados da última prévia válida
      let pedido = 0;
      let emCurso = Promise.resolve();
      let ocupado = false;
      let mexeu = false;
      const toque = { multa: false, juros: false, datas: null };   // datas = vencimentos trocados na linha

      const janela = document.createElement('dialog');
      janela.className = 'janela janela-renegociar';
      janela.id = 'janela-renegociar';
      janela.setAttribute('aria-labelledby', 'rn-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Renegociar');
      h2.id = 'rn-titulo';
      topo.append(h2);
      const quem = Util.el('p', 'suave', parcelas[0].CLIENTE + '. Marque o que entra no acordo: só aparecem parcelas em aberto da mesma compra.');

      const cabecalho = (titulos) => {
        const tr = Util.el('tr');
        for (const [t, n] of titulos) { const th = Util.el('th', n ? 'numero' : null, t); th.scope = 'col'; tr.append(th); }
        const h = Util.el('thead');
        h.append(tr);
        return h;
      };

      // ---------- Parcelas antigas ----------
      const rolAntigas = Util.el('div', 'rolagem');
      const tabAntigas = Util.el('table', 'tabela');
      const corpoAntigas = Util.el('tbody');
      corpoAntigas.id = 'rn-antigas';
      tabAntigas.append(cabecalho([[''], ['Vencimento'], ['Parcela'], ['Histórico'], ['Em aberto', 1]]), corpoAntigas);
      rolAntigas.append(tabAntigas);
      const inicial = new Set(marcadas.length ? marcadas : [idParcela]);
      const linhas = parcelas.map((p) => {
        const marca = document.createElement('input');
        marca.type = 'checkbox';
        marca.checked = inicial.has(p.ID_PARCELA) && !p.MOTIVO;
        marca.disabled = !!p.MOTIVO;
        marca.setAttribute('aria-label', 'Renegociar a parcela que vence em ' + Util.data(p.DT_VENCIMENTO));
        marca.dataset.dica = p.MOTIVO ? 'Não pode entrar: ' + p.MOTIVO + '.' : 'Marcada: a parcela é encerrada e o saldo dela vai para as novas.';
        marca.addEventListener('change', () => { mexeu = true; conferir(); });
        const td = Util.el('td', 'col-marcar');
        td.append(marca);
        const hist = Util.el('td', null, p.HISTORICO || 'lançamento nº ' + p.ID_LANCAMENTO);
        if (p.MOTIVO) hist.append(Util.el('span', 'sub', p.MOTIVO));
        const tr = Util.el('tr', p.VENCIDA ? 'linha-vencida' : null);
        tr.append(td, Util.el('td', null, Util.data(p.DT_VENCIMENTO)), Util.el('td', null, (p.TIPO_PARCELA ? p.TIPO_PARCELA + ' ' : '') + p.NUMERO + '/' + p.QTD_PARCELAS), hist, Util.el('td', 'numero', Util.moeda(p.SALDO)));
        corpoAntigas.append(tr);
        return { p, marca };
      });

      // ---------- Campos ----------
      const grade = Util.el('div', 'grade');
      const campo = (rotulo, id, tipo, dica, parametro) => {
        const c = document.createElement('input');
        c.id = id;
        c.autocomplete = 'off';
        if (tipo === 'moeda') c.inputMode = 'decimal'; else c.type = tipo;
        const lab = Util.el('label', 'campo', rotulo);
        lab.dataset.dica = dica;
        if (parametro) lab.dataset.parametro = parametro;
        lab.append(c);
        grade.append(lab);
        return c;
      };
      const calculo = campo('Juros até *', 'rn-calculo', 'date', 'Data até quando contam a multa e os juros do atraso. Obrigatória. Normalmente, o dia em que o cliente pediu o acordo.');
      calculo.value = hojeIso();
      const vezes = campo('Em quantas vezes *', 'rn-vezes', 'number', 'Quantidade de parcelas novas. Obrigatória. 1 = só muda a data.', 'FIN_RENEGOCIACAO_MAX_PARCELAS');
      vezes.min = '1'; vezes.max = '360'; vezes.step = '1'; vezes.value = '2';
      const primeiro = campo('1º vencimento *', 'rn-primeiro', 'date', 'Vencimento da primeira parcela nova. Obrigatório. As outras vencem no mesmo dia dos meses seguintes; dá para trocar cada data na lista.');
      primeiro.value = mesQueVem();
      const multa = campo('Multa', 'rn-multa', 'moeda', 'Multa pelo atraso, já calculada. Pode mudar ou pôr 0,00 (pede o motivo). Em branco = volta ao calculado.', 'FIN_BAIXA_MULTA_PERC');
      const juros = campo('Juros', 'rn-juros', 'moeda', 'Juros do vencimento até a data acima, já calculados. Pode mudar ou pôr 0,00 (pede o motivo). Em branco = volta ao calculado.', 'FIN_BAIXA_JUROS_MES_PERC');

      const motivo = document.createElement('textarea');
      motivo.id = 'rn-motivo';
      motivo.rows = 1;
      motivo.maxLength = 400;
      const labMotivo = Util.el('label', 'campo janela-campo', 'Motivo *');
      labMotivo.dataset.dica = 'A multa ou os juros estão diferentes do calculado: diga por quê (pelo menos 5 letras). Fica no histórico.';
      labMotivo.hidden = true;
      labMotivo.append(motivo);

      // ---------- Parcelas novas ----------
      const tituloNovas = Util.el('h3', null, 'Como ficam as parcelas novas');
      const rolNovas = Util.el('div', 'rolagem');
      const tabNovas = Util.el('table', 'tabela');
      const corpoNovas = Util.el('tbody');
      corpoNovas.id = 'rn-novas';
      tabNovas.append(cabecalho([['Nº'], ['Vencimento'], ['Principal', 1], ['Multa e juros', 1], ['Valor', 1]]), corpoNovas);
      rolNovas.append(tabNovas);
      const totais = Util.el('div', 'baixa-rodape');
      totais.id = 'rn-totais';
      const aviso = Util.el('div', 'aviso-faixa');
      aviso.id = 'rn-aviso';
      aviso.setAttribute('role', 'status');

      const barra = Util.el('div', 'janela-botoes');
      const cancelar = Util.el('button', 'botao', 'Cancelar');
      cancelar.type = 'button';
      cancelar.dataset.dica = 'Fecha sem renegociar (Esc).';
      const ok = Util.el('button', 'botao botao-principal', 'Renegociar');
      ok.type = 'button';
      ok.id = 'rn-gravar';
      ok.dataset.dica = 'Encerra as parcelas marcadas e cria as novas (pede confirmação antes). Atalho: Ctrl+S.';
      barra.append(cancelar, ok);

      const mostrarAviso = (texto, bom) => { aviso.textContent = texto || ''; aviso.className = 'aviso-faixa' + (bom ? ' faixa-ok' : ''); aviso.hidden = !texto; };
      const lido = (el) => { const v = Util.lerMoeda(el.value); return el.value.trim() ? v : null; };

      function montar() {
        return {
          parcelas: linhas.filter((l) => l.marca.checked).map((l) => l.p.ID_PARCELA), dtCalculo: calculo.value || null, qtdParcelas: parseInt(vezes.value, 10) || 0,
          primeiroVencimento: primeiro.value || null, vencimentos: toque.datas, multa: toque.multa ? lido(multa) : null, juros: toque.juros ? lido(juros) : null, motivo: motivo.value.trim()
        };
      }

      function desenhar() {
        corpoNovas.replaceChildren();
        totais.replaceChildren();
        rolNovas.hidden = tituloNovas.hidden = !previa;
        labMotivo.hidden = !(previa && previa.pedeMotivo);
        if (!previa) return;
        if (!toque.multa) multa.value = Util.moeda(previa.multa);
        if (!toque.juros) juros.value = Util.moeda(previa.juros);
        for (const n of previa.parcelas) {
          const data = document.createElement('input');
          data.type = 'date';
          data.value = Util.dataIso(n.vencimento);
          data.setAttribute('aria-label', 'Vencimento da parcela nova ' + n.numero);
          data.dataset.dica = 'Vencimento desta parcela. Obrigatório. Precisa ser depois do da parcela anterior.';
          data.addEventListener('change', () => {
            mexeu = true;
            toque.datas = [...corpoNovas.querySelectorAll('input[type=date]')].map((x) => x.value);
            conferir();
          });
          const td = Util.el('td');
          td.append(data);
          const tr = Util.el('tr');
          tr.append(Util.el('td', null, n.numero + '/' + previa.parcelas.length), td, Util.el('td', 'numero', Util.moeda(n.principal)), Util.el('td', 'numero', Util.moeda(n.encargos)), Util.el('td', 'numero forte', Util.moeda(n.valor)));
          corpoNovas.append(tr);
        }
        totais.append(Util.el('span', null, 'Em aberto: ' + Util.moeda(previa.saldo)), Util.el('span', null, 'Multa e juros: ' + Util.moeda(Number(previa.multa) + Number(previa.juros)) + (previa.dias > 0 ? ' (' + previa.dias + (previa.dias === 1 ? ' dia' : ' dias') + ' de atraso)' : '')),
          Util.el('strong', null, 'Total do acordo: ' + Util.moeda(previa.total)));
      }

      function conferir() { emCurso = pedirPrevia(); return emCurso; }
      async function pedirPrevia() {
        const meu = ++pedido;
        const corpo = montar();
        const recusar = (texto) => { previa = null; if (!toque.datas) desenhar(); else labMotivo.hidden = true; totais.replaceChildren(); mostrarAviso(texto); };
        if (!corpo.parcelas.length) { recusar('Marque pelo menos uma parcela para renegociar.'); return; }
        for (const c of [multa, juros]) if (c.value.trim() && isNaN(Util.lerMoeda(c.value))) { recusar('Confira a multa e os juros: valor inválido.'); return; }
        const r = await Api.post('/api/fin/renegociacoes', { ...corpo, somenteConferir: true });
        if (meu !== pedido) return;
        if (!r.sucesso) { recusar(r.mensagem || 'Não foi possível montar a prévia.'); return; }
        previa = r.dados;
        desenhar();
        mostrarAviso((previa.avisos || []).map((a) => a.mensagem).join(' '));
      }

      for (const c of [calculo, vezes, primeiro]) c.addEventListener('change', () => { mexeu = true; if (c !== calculo) toque.datas = null; conferir(); });
      for (const [c, nome] of [[multa, 'multa'], [juros, 'juros']]) c.addEventListener('change', () => {
        mexeu = true;
        const v = Util.lerMoeda(c.value);
        toque[nome] = !!c.value.trim();
        if (toque[nome] && !isNaN(v)) c.value = Util.moeda(v);
        conferir();
      });
      motivo.addEventListener('input', () => { mexeu = true; });

      async function gravar() {
        if (ocupado) return;
        ocupado = true;
        ok.disabled = true;
        try {
          await emCurso;
          if (!previa) { await Mensagens.alerta(aviso.textContent || 'Confira a prévia antes de gravar.', 'ATENCAO'); return; }
          if (previa.pedeMotivo && motivo.value.trim().length < 5) { await Mensagens.alerta('A multa ou os juros estão diferentes do calculado: informe o motivo (pelo menos 5 letras).', 'ATENCAO', { foco: motivo }); return; }
          const n = previa.parcelas.length;
          const qtd = linhas.filter((l) => l.marca.checked).length;
          if (!(await Mensagens.confirmar('Renegociar?', (qtd === 1 ? 'A parcela marcada será encerrada' : 'As ' + qtd + ' parcelas marcadas serão encerradas') + ', sem entrada de dinheiro, e ' + (n === 1 ? 'nasce 1 parcela nova' : 'nascem ' + n + ' parcelas novas')
            + '. Total do acordo: ' + Util.moeda(previa.total) + '. A primeira vence em ' + Util.data(previa.parcelas[0].vencimento) + '.', 'Renegociar'))) return;
          const corpo = { ...montar(), avisosConfirmados: [], totalPrevia: Number(previa.total), somenteConferir: false };
          for (let tentativa = 0; tentativa < 3; tentativa++) {
            const r = await Api.post('/api/fin/renegociacoes', corpo);
            if (r.sucesso) { fechar({ idLancamento: r.dados.idLancamento, id: r.dados.id }, r.mensagem); return; }
            const avisos = r.tipo === 'PENDENTE' && r.dados && Array.isArray(r.dados.avisos) ? r.dados.avisos : [];
            if (!avisos.length) { await Mensagens.tratar(r); await conferir(); return; }
            const resposta = await Mensagens.avisos(avisos, { titulo: 'Confira antes de renegociar' });
            if (!resposta) return;
            corpo.avisosConfirmados = [...new Set([...corpo.avisosConfirmados, ...resposta.confirmados])];
            if (resposta.motivo) corpo.motivo = resposta.motivo;
          }
          await Mensagens.alerta('Os avisos mudaram durante a gravação. Confira os dados e tente de novo.', 'ATENCAO');
        } finally {
          ocupado = false;
          ok.disabled = false;
        }
      }
      ok.addEventListener('click', gravar);

      async function fechar(valor, texto) {
        pedido++;
        janela.close();
        janela.remove();
        if (texto) await Mensagens.concluido(texto);
        resolver(valor);
      }
      async function sair() {
        if (ocupado) return;
        if (mexeu && !(await Mensagens.confirmar('Descartar?', 'A renegociação ainda não foi gravada. O que você informou será perdido.', 'Descartar'))) return;
        fechar(null);
      }
      cancelar.addEventListener('click', sair);
      janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); sair(); });
      janela.addEventListener('keydown', (e) => {
        if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); e.stopPropagation(); if (document.activeElement) document.activeElement.blur(); gravar(); }
      });

      janela.append(topo, quem, rolAntigas, grade, labMotivo, tituloNovas, rolNovas, totais, aviso, barra);
      document.body.append(janela);
      desenhar();
      mostrarAviso('');
      janela.showModal();
      calculo.focus();
      conferir();
    });
  }

  async function desfazer(x) {
    const url = '/api/fin/renegociacoes/' + x.ID_RENEGOCIACAO + '/desfazer';
    const p = await Api.post(url, { somenteConferir: true });
    if (!(await Mensagens.tratar(p))) return false;
    const motivo = await Mensagens.pedirTexto('Desfazer a renegociação nº ' + x.ID_RENEGOCIACAO + '?', p.mensagem || '',
      { rotulo: 'Motivo', botao: 'Desfazer', obrigatorio: true, minimo: 5, tipo: 'textarea', dica: 'Por que está desfazendo (pelo menos 5 letras). Fica no histórico.' });
    if (motivo === null) return false;
    const r = await Api.post(url, { motivo, somenteConferir: false });
    if (!(await Mensagens.tratar(r))) return false;
    await Mensagens.concluido(r.mensagem || 'Renegociação desfeita.');
    return true;
  }

  /** Demonstrativo em PDF: acao IMPRIMIR abre a impressão; EXPORTAR baixa o arquivo. */
  async function demonstrativo(x, acao) {
    const r = await Api.baixar('/api/fin/renegociacoes/' + x.ID_RENEGOCIACAO + '/arquivo', { acao });
    if (!r.arquivo) { await Mensagens.tratar(r); return; }
    if (acao === 'IMPRIMIR') await Saidas.imprimir(r.arquivo);
    else Saidas.salvar(r.arquivo, r.nome);
  }

  return { abrir, listar, antigas, lancamentosAntigos, demonstrativo, desfazer };
})();
