/* =============================================================================
   SistemaCMJ - js/fin/credito.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 24/12/2026 (P09b, desenho aprovado pelo Celso)
   Descrição : Crédito do cliente: a sobra de um recebimento maior que a parcela.
               Janela "Usar crédito": escolhe o crédito (quando há mais de um), a
               parcela em aberto do mesmo cliente e empresa, o valor e a data. O
               valor abate a parcela, sem dinheiro entrar de novo na conta.
               Regras e avisos no banco (FIN_Credito_Usar), com o mesmo contrato
               da baixa.
   Uso       : const usou = await Credito.usar({ creditos, idParcela, idLancamento });
                 // creditos = linhas de GET /api/fin/creditos com PODE_USAR
               const lista = await Credito.doLancamento(idLancamento);   // [] se não der
   ========================================================================== */
'use strict';

const Credito = (() => {
  const hojeIso = () => {
    const d = new Date();
    return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  };
  const r2 = (v) => Math.round(((Number(v) || 0) + Number.EPSILON) * 100) / 100;
  const soma = (lista) => r2(lista.reduce((s, x) => s + Number(x.SALDO || 0), 0));

  /** Créditos que interessam a um lançamento (RELACAO: PROPRIO, GERADO, USADO, DISPONIVEL). Falhou: lista vazia, a ficha segue. */
  async function doLancamento(idLancamento) {
    const r = await Api.get('/api/fin/creditos', { idLancamento });
    return r.sucesso && Array.isArray(r.dados) ? r.dados : [];
  }

  async function usar({ creditos, idParcela = null, idLancamento = null }) {
    const lista = (creditos || []).filter((x) => x.PODE_USAR);
    if (!lista.length) { await Mensagens.alerta('Não há crédito com saldo que você possa usar.', 'ATENCAO'); return false; }

    return new Promise((resolver) => {
      let parcelas = [];
      let pedido = 0;
      const janela = document.createElement('dialog');
      janela.className = 'janela janela-credito';
      janela.id = 'janela-credito';
      janela.setAttribute('aria-labelledby', 'credito-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Usar crédito do cliente');
      h2.id = 'credito-titulo';
      topo.append(h2);

      const grade = Util.el('div', 'grade');
      const campo = (rotulo, el, id, classe, dica) => {
        el.id = id;
        const lab = Util.el('label', 'campo' + (classe ? ' ' + classe : ''), rotulo);
        lab.dataset.dica = dica;
        lab.append(el);
        grade.append(lab);
        return el;
      };
      const selCredito = document.createElement('select');
      for (const x of lista)
        selCredito.append(new Option('Nº ' + x.ID_CREDITO + ', de ' + Util.data(x.DT_CREDITO) + ': saldo ' + Util.moeda(x.SALDO) + ' (' + x.CLIENTE + ', ' + x.EMPRESA + ')', String(x.ID_CREDITO)));
      campo('Crédito *', selCredito, 'credito-qual', 's-4', 'Crédito com saldo. Obrigatório.');
      const selParcela = document.createElement('select');
      campo('Parcela que vai receber *', selParcela, 'credito-parcela', 's-4', 'Parcela em aberto do mesmo cliente e da mesma empresa (ex.: a das chaves). Obrigatória. Parcela com boleto valendo não aparece para escolher: cancele o boleto antes.');
      const valor = document.createElement('input');
      valor.inputMode = 'decimal';
      valor.autocomplete = 'off';
      campo('Quanto usar *', valor, 'credito-valor', null, 'Valor do crédito que abate a parcela. Obrigatório. Pode ser só uma parte: o resto continua como crédito. Ex.: 1.500,00.');
      const data = document.createElement('input');
      data.type = 'date';
      data.value = hojeIso();
      campo('Data *', data, 'credito-data', null, 'Dia em que o crédito é usado. Obrigatória. Não pode ser antes da data do crédito.');

      const info = Util.el('div', 'aviso-faixa faixa-ok');
      info.id = 'credito-resultado';
      info.setAttribute('aria-live', 'polite');
      const erro = Util.el('div', 'aviso-revisar');
      erro.hidden = true;
      const barra = Util.el('div', 'janela-botoes');
      const cancelar = Util.el('button', 'botao', 'Cancelar');
      cancelar.type = 'button';
      cancelar.dataset.dica = 'Fecha sem usar o crédito (Esc).';
      const ok = Util.el('button', 'botao botao-principal', 'Usar crédito');
      ok.type = 'button';
      ok.id = 'credito-usar';
      ok.dataset.dica = 'Confere e grava (Ctrl+S). O dinheiro já entrou na conta quando o cliente pagou: não entra de novo.';
      barra.append(cancelar, ok);

      const credito = () => lista.find((x) => String(x.ID_CREDITO) === selCredito.value);
      const parcela = () => parcelas.find((p) => String(p.ID_PARCELA) === selParcela.value);
      const mostrarErro = (texto, foco) => { erro.textContent = texto; erro.hidden = false; if (foco) foco.focus(); };

      function mostrarResultado() {
        const p = parcela();
        const v = Util.lerMoeda(valor.value);
        info.hidden = !p || isNaN(v) || v <= 0;
        if (info.hidden) return;
        const falta = r2(Number(p.SALDO) - v);
        const resta = r2(Number(credito().SALDO) - v);
        info.textContent = 'A parcela tem ' + Util.moeda(p.SALDO) + ' em aberto e fica ' + (falta > 0 ? 'com ' + Util.moeda(falta) : 'paga') + '. No crédito ' + (resta > 0 ? 'restam ' + Util.moeda(resta) + '.' : 'não resta nada.');
        info.classList.toggle('faixa-ok', falta >= 0 && resta >= 0);
        if (falta < 0) info.textContent = 'O valor passa do que falta na parcela (' + Util.moeda(p.SALDO) + ').';
        else if (resta < 0) info.textContent = 'O valor passa do saldo do crédito (' + Util.moeda(credito().SALDO) + ').';
      }
      function sugerirValor() {
        const p = parcela();
        valor.value = p ? Util.moeda(Math.min(Number(credito().SALDO), Number(p.SALDO))) : '';
        mostrarResultado();
      }
      async function carregarParcelas() {
        const meu = ++pedido;
        erro.hidden = true;
        ok.disabled = true;
        selParcela.replaceChildren(new Option('Carregando…', ''));
        const r = await Api.get('/api/fin/creditos/' + selCredito.value + '/parcelas');
        if (meu !== pedido) return;
        if (!(await Mensagens.tratar(r))) { fechar(false); return; }
        parcelas = r.dados || [];
        selParcela.replaceChildren(new Option(parcelas.length ? '(escolha)' : '(nenhuma parcela em aberto deste cliente)', ''));
        for (const p of parcelas) {
          const op = new Option('Vence ' + Util.data(p.DT_VENCIMENTO) + ', parcela ' + p.NUMERO + '/' + p.QTD_PARCELAS + ', saldo ' + Util.moeda(p.SALDO) + ': ' + (p.HISTORICO || 'lançamento nº ' + p.ID_LANCAMENTO)
            + (p.CENTRO ? ' (' + p.CENTRO + ')' : '') + (p.MOTIVO ? ' [' + p.MOTIVO + ']' : ''), String(p.ID_PARCELA));
          op.disabled = !!p.MOTIVO;
          selParcela.append(op);
        }
        const livres = parcelas.filter((p) => !p.MOTIVO);
        const alvo = livres.find((p) => p.ID_PARCELA === idParcela) || livres.find((p) => p.ID_LANCAMENTO === idLancamento) || (livres.length === 1 ? livres[0] : null);
        if (alvo) selParcela.value = String(alvo.ID_PARCELA);
        ok.disabled = !livres.length;
        sugerirValor();
      }

      const fechar = (v) => { janela.close(); janela.remove(); resolver(v); };
      cancelar.addEventListener('click', () => fechar(false));
      janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(false); });
      janela.addEventListener('keydown', (e) => { if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); e.stopPropagation(); ok.click(); } });
      selCredito.addEventListener('change', carregarParcelas);
      selParcela.addEventListener('change', sugerirValor);
      valor.addEventListener('input', mostrarResultado);
      valor.addEventListener('change', () => { const v = Util.lerMoeda(valor.value); if (!isNaN(v)) valor.value = Util.moeda(v); mostrarResultado(); });

      ok.addEventListener('click', async () => {
        erro.hidden = true;
        const p = parcela();
        const v = r2(Util.lerMoeda(valor.value));
        if (!p) { mostrarErro('Escolha a parcela que vai receber o crédito.', selParcela); return; }
        if (!(v > 0)) { mostrarErro('Informe quanto do crédito vai usar.', valor); return; }
        if (!data.value) { mostrarErro('Informe a data.', data); return; }
        if (v > r2(p.SALDO) || v > r2(credito().SALDO)) { mostrarResultado(); mostrarErro(info.textContent, valor); return; }
        if (!(await Mensagens.confirmar('Usar o crédito?', 'Abater ' + Util.moeda(v) + ' da parcela ' + p.NUMERO + '/' + p.QTD_PARCELAS + ', que vence em ' + Util.data(p.DT_VENCIMENTO) + '?', 'Usar crédito'))) return;
        const pedidoUso = { idParcela: p.ID_PARCELA, valor: v, dtUso: data.value, avisosConfirmados: [], motivo: null };
        ok.disabled = true;
        try {
          for (let tentativa = 0; tentativa < 3; tentativa++) {
            const r = await Api.post('/api/fin/creditos/' + selCredito.value + '/usar', pedidoUso);
            if (r.sucesso) {
              janela.close(); janela.remove();
              await Mensagens.concluido(r.mensagem);
              resolver(true);
              return;
            }
            const avisos = r.dados && Array.isArray(r.dados.avisos) ? r.dados.avisos : [];
            if (!avisos.length) { await Mensagens.tratar(r); return; }
            const resposta = await Mensagens.avisos(avisos, { titulo: 'Confira antes de usar o crédito' });
            if (!resposta) return;
            pedidoUso.avisosConfirmados = [...new Set([...pedidoUso.avisosConfirmados, ...resposta.confirmados])];
            if (resposta.motivo) pedidoUso.motivo = resposta.motivo;
          }
          await Mensagens.alerta('Os avisos mudaram durante a gravação. Confira os dados e tente de novo.', 'ATENCAO');
        } finally {
          ok.disabled = false;
        }
      });

      janela.append(topo, grade, info, erro, barra);
      document.body.append(janela);
      info.hidden = true;
      janela.showModal();
      carregarParcelas();
      selParcela.focus();
    });
  }

  return { usar, doLancamento, soma };
})();
