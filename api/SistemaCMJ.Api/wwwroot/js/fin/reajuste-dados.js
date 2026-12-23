/* =============================================================================
   SistemaCMJ - js/fin/reajuste-dados.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (R27b, desenho aprovado pelo Celso)
   Descrição : Janela "Dados de reajuste" da aba Parcelas da conta a receber:
                 - sofre reajuste, índice, mês da data-base e tipo valem para as
                   parcelas marcadas; tipo, valor do contrato, nº e total podem
                   ser acertados em cada linha;
                 - toda mudança refaz a prévia (nada gravado): valor de hoje e
                   valor que fica, com o motivo de quem não muda;
                 - quando o SisCMJ já aplicou um índice depois da data-base,
                   oferece atualizar as parcelas na hora (regra 2);
                 - corrigir parcela já reajustada pede o motivo (regra 4);
                 - "Gravações anteriores": histórico, com Desfazer.
               Só vai para o banco o que a pessoa mexeu na linha: o resto a
               FIN_Reajuste_Dados_Gravar completa. Regras e permissão no banco.
   Uso       : const mudou = await ReajusteDados.abrir({ idLancamento, parcelas, marcadas: [ids], acoes });
                 // acoes = Set das ações de FIN_REAJUSTE
   ========================================================================== */
'use strict';

const ReajusteDados = (() => {
  const TIPOS = ['Reserva', 'Entrada', 'Aporte', 'Mensal', 'Semestral', 'Anual', 'Chaves'];
  const mesBr = (d) => (d ? String(d).substring(5, 7) + '/' + String(d).substring(0, 4) : '');

  async function abrir({ idLancamento, parcelas, marcadas = [], acoes }) {
    const endereco = '/api/fin/lancamentos/' + idLancamento + '/reajuste-dados';
    const rIndices = await Api.get('/api/cad/indices');
    if (!(await Mensagens.tratar(rIndices))) return false;
    const indices = rIndices.dados || [];

    return new Promise((resolver) => {
      let linhasPrevia = [];
      let geral = null;       // 1ª linha da última prévia (colunas gerais); null = sem prévia válida
      let pedido = 0;
      let emCurso = Promise.resolve();
      let ocupado = false;
      let mexeu = false;

      const janela = document.createElement('dialog');
      janela.className = 'janela janela-reajuste-dados';
      janela.id = 'janela-reajuste-dados';
      janela.setAttribute('aria-labelledby', 'rd-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Dados de reajuste');
      h2.id = 'rd-titulo';
      topo.append(h2);

      // ---------- Campos gerais ----------
      const campo = (rotulo, el, id, dica) => {
        el.id = id;
        const lab = Util.el('label', 'campo', rotulo);
        lab.dataset.dica = dica;
        lab.append(el);
        return lab;
      };
      const sofre = document.createElement('select');
      sofre.append(new Option('Sim', 'S'), new Option('Não (valor fixo)', 'N'));
      const indice = document.createElement('select');
      for (const i of indices) indice.append(new Option(i.CODIGO, String(i.ID_INDICE)));
      const incc = indices.find((i) => i.CODIGO === 'INCC-M');
      if (incc) indice.value = String(incc.ID_INDICE);
      const mes = document.createElement('input');
      mes.type = 'month';
      const tipo = document.createElement('input');
      tipo.maxLength = 30;
      tipo.autocomplete = 'off';
      const listaTipos = document.createElement('datalist');
      listaTipos.id = 'rd-tipos';
      for (const t of TIPOS) listaTipos.append(new Option(t, t));
      tipo.setAttribute('list', listaTipos.id);
      const grade = Util.el('div', 'grade');
      const labIndice = campo('Índice *', indice, 'rd-indice', 'Índice que corrige as parcelas, conforme o contrato. Obrigatório quando sofre reajuste.');
      const labMes = campo('Mês da data-base *', mes, 'rd-mes', 'Mês do contrato a partir do qual o índice conta. Obrigatório quando sofre reajuste. O índice desse mês precisa estar cadastrado.');
      grade.append(
        campo('Sofre reajuste *', sofre, 'rd-sofre', 'Sim: as parcelas entram no reajuste do mês. Não: o valor é fixo e nunca é corrigido (ex.: entrada).'),
        labIndice, labMes,
        campo('Tipo para todas', tipo, 'rd-tipo', 'Tipo das parcelas marcadas (ex.: Mensal, Chaves). Opcional. Para um tipo diferente numa parcela só, mude na linha dela.'), listaTipos);

      // ---------- Parcelas ----------
      const vivas = parcelas.filter((p) => p.id && p.situacao !== 'CANCELADA')
        .sort((a, b) => String(a.vencimento).localeCompare(String(b.vencimento)));
      const escolhidas = new Set(marcadas.length ? marcadas : vivas.filter((p) => p.situacao === 'ABERTA' || p.situacao === 'PARCIAL').map((p) => p.id));
      const rolagem = Util.el('div', 'rolagem');
      const tabela = Util.el('table', 'tabela tabela-larga');
      const cab = Util.el('tr');
      const todas = document.createElement('input');
      todas.type = 'checkbox';
      todas.setAttribute('aria-label', 'Marcar todas as parcelas');
      todas.dataset.dica = 'Marca ou desmarca todas as parcelas.';
      const thTodas = Util.el('th');
      thTodas.scope = 'col';
      thTodas.append(todas);
      cab.append(thTodas);
      [['Nº'], ['Vencimento'], ['Tipo'], ['Valor do contrato', 1], ['Nº no contrato', 1], ['Total', 1], ['Valor hoje', 1], ['Valor que fica', 1], ['Resultado']].forEach(([t, n]) => {
        const th = Util.el('th', n ? 'numero' : null, t);
        th.scope = 'col';
        cab.append(th);
      });
      const thead = Util.el('thead');
      thead.append(cab);
      const corpo = Util.el('tbody');
      corpo.id = 'rd-linhas';
      tabela.append(thead, corpo);
      rolagem.append(tabela);

      const linhas = vivas.map((p, n) => {
        const l = { id: p.id, numero: n + 1, p, toque: {}, invalido: '' };
        const nome = 'da parcela ' + l.numero;
        const caixa = (chave, rotulo, dica, inteiro) => {
          const c = document.createElement('input');
          c.autocomplete = 'off';
          c.setAttribute('aria-label', rotulo + ' ' + nome);
          c.dataset.dica = dica;
          c.dataset.campo = chave;
          if (chave === 'tipo') { c.maxLength = 30; c.setAttribute('list', listaTipos.id); } else c.inputMode = inteiro ? 'numeric' : 'decimal';
          c.addEventListener('change', () => { mexeu = true; ler(l, chave); conferir(); });
          l[chave] = c;
          return c;
        };
        l.marca = document.createElement('input');
        l.marca.type = 'checkbox';
        l.marca.checked = escolhidas.has(p.id);
        l.marca.setAttribute('aria-label', 'Incluir a parcela ' + l.numero);
        l.marca.dataset.dica = 'Marcada: a parcela recebe os dados. Desmarcada: fica como está.';
        l.marca.addEventListener('change', () => { mexeu = true; conferir(); });
        const td = (classe, ...x) => { const t = Util.el('td', classe); t.append(...x); return t; };
        l.hoje = Util.el('td', 'numero', Util.moeda(p.valor));
        l.fica = Util.el('td', 'numero forte');
        l.resultado = Util.el('td');
        l.tr = Util.el('tr');
        l.tr.append(td('col-marcar', l.marca), Util.el('td', null, l.numero + '/' + vivas.length), Util.el('td', null, Util.data(Util.dataIso(p.vencimento))),
          td('rd-tipo', caixa('tipo', 'Tipo', 'Tipo desta parcela. Opcional.')),
          td('rd-valor', caixa('valorContrato', 'Valor do contrato', 'Valor da parcela escrito no contrato, sem correção. Obrigatório. É dele que todo reajuste é calculado.')),
          td('rd-num', caixa('numeroContrato', 'Número no contrato', 'Número desta parcela na sequência do contrato (ex.: 3 de 36).', true)),
          td('rd-num', caixa('totalContrato', 'Total de parcelas', 'Quantas parcelas deste tipo o contrato tem.', true)),
          l.hoje, l.fica, l.resultado);
        corpo.append(l.tr);
        return l;
      });

      /** Lê a célula mexida; em branco = volta ao que o banco sugere. */
      function ler(l, chave) {
        const texto = l[chave].value.trim();
        delete l.toque[chave];
        l[chave].removeAttribute('aria-invalid');
        if (!texto) return;
        if (chave === 'tipo') { l.toque.tipo = texto; return; }
        const v = chave === 'valorContrato' ? Util.lerMoeda(texto) : (/^\d{1,4}$/.test(texto) ? Number(texto) : NaN);
        l.toque[chave] = v;
        if (isNaN(v)) l[chave].setAttribute('aria-invalid', 'true');
      }

      // ---------- Rodapé: totais, oferta, motivo e mensagem ----------
      const totais = Util.el('div', 'baixa-rodape');
      totais.id = 'rd-totais';
      const oferta = Util.el('label', 'aviso-faixa marcacao');
      oferta.id = 'rd-oferta';
      oferta.hidden = true;
      const aplicar = document.createElement('input');
      aplicar.type = 'checkbox';
      aplicar.id = 'rd-aplicar';
      const textoOferta = Util.el('span');
      oferta.append(aplicar, document.createTextNode(' '), textoOferta);
      oferta.dataset.dica = 'Corrige agora o valor das parcelas com o último índice já aplicado no sistema. Confira na coluna "Valor que fica".';
      const motivo = document.createElement('textarea');
      motivo.id = 'rd-motivo';
      motivo.rows = 2;
      motivo.maxLength = 400;
      const labMotivo = Util.el('label', 'campo janela-campo', 'Motivo da correção *');
      labMotivo.dataset.dica = 'Há parcela que já foi reajustada pelo sistema: diga por que está corrigindo (pelo menos 5 letras). Fica no histórico.';
      labMotivo.hidden = true;
      labMotivo.append(motivo);
      motivo.addEventListener('input', () => { mexeu = true; });
      const aviso = Util.el('div', 'aviso-faixa');
      aviso.id = 'rd-aviso';
      aviso.setAttribute('role', 'status');
      const historico = document.createElement('details');
      historico.id = 'rd-historico';
      historico.hidden = true;

      const barra = Util.el('div', 'janela-botoes');
      const cancelar = Util.el('button', 'botao', 'Cancelar');
      cancelar.type = 'button';
      cancelar.dataset.dica = 'Fecha sem gravar (Esc).';
      const ok = Util.el('button', 'botao botao-principal', 'Gravar');
      ok.type = 'button';
      ok.dataset.dica = 'Grava os dados das parcelas marcadas (pede confirmação antes). Atalho: Ctrl+S.';
      barra.append(cancelar, ok);

      const mostrarAviso = (texto, bom) => {
        aviso.textContent = texto || '';
        aviso.className = 'aviso-faixa' + (bom ? ' faixa-ok' : '');
        aviso.hidden = !texto;
      };

      // ---------- Prévia ----------
      function montar() {
        const sim = sofre.value === 'S';
        return {
          sofreReajuste: sim, idIndice: sim ? Number(indice.value) || null : null, mesBase: sim ? mes.value || null : null,
          tipoParcela: tipo.value.trim() || null, aplicarUltimo: sim && aplicar.checked, motivo: motivo.value.trim(),
          parcelas: linhas.filter((l) => l.marca.checked).map((l) => ({
            id: l.id, tipo: l.toque.tipo ?? null, valorContrato: l.toque.valorContrato ?? null, numero: l.toque.numeroContrato ?? null, total: l.toque.totalContrato ?? null
          }))
        };
      }

      function limparResultado() {
        geral = null;
        linhasPrevia = [];
        for (const l of linhas) { l.fica.replaceChildren(); l.resultado.replaceChildren(); }
        totais.replaceChildren();
      }

      function desenhar() {
        const porId = new Map(linhasPrevia.map((x) => [x.ID_PARCELA, x]));
        for (const l of linhas) {
          const x = porId.get(l.id);
          l.fica.replaceChildren();
          l.resultado.replaceChildren();
          if (!x) continue;
          if (l.toque.tipo === undefined) l.tipo.value = x.TIPO_PARCELA || '';
          if (l.toque.valorContrato === undefined) l.valorContrato.value = Util.moeda(x.VALOR_CONTRATO);
          if (l.toque.numeroContrato === undefined) l.numeroContrato.value = x.NUMERO_CONTRATO ?? '';
          if (l.toque.totalContrato === undefined) l.totalContrato.value = x.TOTAL_CONTRATO ?? '';
          l.hoje.textContent = Util.moeda(x.VALOR_ANTES);
          l.fica.textContent = Util.moeda(x.VALOR_DEPOIS);
          const dif = Number(x.DIFERENCA || 0);
          if (dif) l.fica.append(Util.el('div', 'subtitulo', (dif > 0 ? '+' : '') + Util.moeda(dif)));
          if (geral.SUCESSO_GERAL || x.ACAO !== 'IGUAL') {
            const nome = { INCLUIR: 'Recebe os dados', ALTERAR: 'Corrige os dados' }[x.ACAO] || 'Não muda';
            l.resultado.append(Util.el('span', 'situacao ' + (x.ACAO === 'IGUAL' ? 'situacao-inativo' : 'situacao-ativo'), nome));
          }
          if (x.TRAVADA && x.MENSAGEM) l.resultado.append(Util.el('div', 'subtitulo', x.MENSAGEM));
        }
        const antes = linhasPrevia.reduce((s, x) => s + Number(x.VALOR_ANTES || 0), 0);
        totais.replaceChildren(Util.el('span', null, 'Marcadas: ' + linhasPrevia.length), Util.el('span', null, 'Total de hoje: ' + Util.moeda(antes)),
          Util.el('strong', null, 'Total que fica: ' + Util.moeda(geral.TOTAL_DEPOIS)));
        oferta.hidden = !(geral.OFERECE_ATUALIZAR || aplicar.checked);
        textoOferta.textContent = 'O índice de ' + mesBr(geral.MES_ULTIMO_INDICE) + ' já foi aplicado no sistema. Atualizar agora o valor destas parcelas? Sem isso, elas só são corrigidas no próximo reajuste.';
        labMotivo.hidden = !geral.PEDE_MOTIVO;
      }

      function conferir() {
        emCurso = previa();
        return emCurso;
      }

      async function previa() {
        const meu = ++pedido;
        const sim = sofre.value === 'S';
        labIndice.hidden = labMes.hidden = !sim;
        if (!sim) aplicar.checked = false;
        for (const l of linhas) for (const c of ['tipo', 'valorContrato', 'numeroContrato', 'totalContrato']) l[c].disabled = !l.marca.checked;
        const qtd = linhas.filter((l) => l.marca.checked).length;
        todas.checked = qtd > 0 && qtd === linhas.length;
        todas.indeterminate = qtd > 0 && qtd < linhas.length;
        const ruim = linhas.find((l) => l.marca.checked && Object.values(l.toque).some((v) => typeof v === 'number' && isNaN(v)));
        if (!qtd || ruim) {
          limparResultado();
          oferta.hidden = true;
          mostrarAviso(ruim ? 'Parcela ' + ruim.numero + ': número inválido. Corrija o campo destacado.' : 'Marque pelo menos uma parcela.');
          return;
        }
        const r = await Api.post(endereco, { ...montar(), somenteConferir: true });
        if (meu !== pedido) return;
        if (!r.sucesso) { limparResultado(); oferta.hidden = true; mostrarAviso(r.mensagem || 'Não foi possível montar a prévia.'); return; }
        linhasPrevia = r.dados || [];
        geral = linhasPrevia[0];
        // o índice aplicado deixou de valer para esta escolha (data-base mais nova, outro índice): desmarca e refaz
        if (aplicar.checked && !geral.MES_ULTIMO_INDICE && geral.SUCESSO_GERAL) { aplicar.checked = false; await previa(); return; }
        desenhar();
        mostrarAviso(geral.MENSAGEM_GERAL, geral.SUCESSO_GERAL);
      }

      for (const c of [sofre, indice, mes, aplicar]) c.addEventListener('change', () => { mexeu = true; conferir(); });
      tipo.addEventListener('change', () => {
        mexeu = true;
        for (const l of linhas) if (l.marca.checked) delete l.toque.tipo;
        conferir();
      });
      todas.addEventListener('change', () => { mexeu = true; for (const l of linhas) l.marca.checked = todas.checked; conferir(); });

      /** Parcelas que já têm dados: a janela abre com eles. Dados diferentes entre elas ficam para a pessoa escolher. */
      async function comecar() {
        await conferir();
        const com = linhasPrevia.filter((x) => x.TINHA_DADOS);
        if (!com.length) return;
        const chave = (x) => [x.SOFRE_ATUAL, x.ID_INDICE_ATUAL, x.MES_BASE_ATUAL].join('|');
        if (com.some((x) => chave(x) !== chave(com[0]))) {
          mostrarAviso('As parcelas marcadas têm dados de reajuste diferentes entre si. Deixe marcadas só as que devem ficar iguais e informe a data-base.');
          return;
        }
        sofre.value = com[0].SOFRE_ATUAL ? 'S' : 'N';
        if (com[0].ID_INDICE_ATUAL) indice.value = String(com[0].ID_INDICE_ATUAL);
        mes.value = Util.dataIso(com[0].MES_BASE_ATUAL).substring(0, 7);
        await conferir();
      }

      // ---------- Gravar ----------
      async function gravar() {
        if (ocupado) return;
        ocupado = true;
        ok.disabled = true;
        try {
          await emCurso;
          if (!geral || !geral.SUCESSO_GERAL) {
            await Mensagens.alerta(aviso.textContent || 'Confira a prévia antes de gravar.', 'ATENCAO', { foco: sofre.value === 'S' && !mes.value ? mes : null });
            return;
          }
          if (geral.PEDE_MOTIVO && motivo.value.trim().length < 5) {
            await Mensagens.alerta('Há parcela que já foi reajustada: informe o motivo da correção (pelo menos 5 letras).', 'ATENCAO', { foco: motivo });
            return;
          }
          const corpoPedido = { ...montar(), totalPrevia: Number(geral.TOTAL_DEPOIS), somenteConferir: false };
          const antes = linhasPrevia.reduce((s, x) => s + Number(x.VALOR_ANTES || 0), 0);
          const pergunta = geral.MENSAGEM_GERAL + (Number(geral.QTD_VALOR_MUDA) > 0
            ? '\nTotal das parcelas marcadas: de ' + Util.moeda(antes) + ' para ' + Util.moeda(geral.TOTAL_DEPOIS) + '.' : '\nO valor das parcelas não muda agora.');
          if (!(await Mensagens.confirmar('Gravar?', pergunta, 'Gravar'))) return;
          const r = await Api.post(endereco, corpoPedido);
          if (!r.sucesso) { await Mensagens.tratar(r); await conferir(); return; }
          fechar(true, r.mensagem || 'Dados de reajuste gravados.');
        } finally {
          ocupado = false;
          ok.disabled = false;
        }
      }
      ok.addEventListener('click', gravar);

      async function fechar(mudou, texto) {
        pedido++;
        janela.close();
        janela.remove();
        if (texto) await Mensagens.concluido(texto);
        resolver(mudou);
      }
      async function sair() {
        if (ocupado) return;
        if (mexeu && !(await Mensagens.confirmar('Descartar alterações?', 'Os dados de reajuste informados ainda não foram gravados. Eles serão perdidos.', 'Descartar'))) return;
        fechar(false);
      }
      cancelar.addEventListener('click', sair);
      janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); sair(); });
      janela.addEventListener('keydown', (e) => {
        if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); if (document.activeElement) document.activeElement.blur(); gravar(); }
      });

      // ---------- Gravações anteriores ----------
      async function carregarHistorico() {
        if (!acoes.has('VER')) return;
        const r = await Api.get(endereco);
        if (!r.sucesso || !(r.dados || []).length) return;
        const t = Util.el('table', 'tabela tabela-larga');
        const trh = Util.el('tr');
        ['Feito por / em', 'Dados', 'Parcelas', 'Valor das parcelas', 'Motivo', 'Situação', ''].forEach((c) => { const th = Util.el('th', null, c); th.scope = 'col'; trh.append(th); });
        const th = Util.el('thead'); th.append(trh);
        const tb = Util.el('tbody');
        for (const x of r.dados) {
          const tr = Util.el('tr');
          const sit = Util.el('td');
          const gravado = x.SITUACAO === 'GRAVADO';
          sit.append(Util.el('span', 'situacao ' + (gravado ? 'situacao-ativo' : 'situacao-inativo'), gravado ? 'Gravado' : 'Desfeito'));
          if (!gravado) sit.append(Util.el('div', 'subtitulo', (x.MOTIVO_DESFEITO || '') + ' – ' + (x.USUARIO_DESFEITO || '') + ', ' + Util.dataHora(x.DT_DESFEITO)));
          const tdBotao = Util.el('td');
          if (gravado && acoes.has('DESFAZER')) {
            const b = Util.el('button', 'botao botao-pequeno', 'Desfazer');
            b.type = 'button';
            b.dataset.dica = 'Volta as parcelas desta gravação aos dados e ao valor de antes, se nada mudou depois. Pede o motivo.';
            b.addEventListener('click', () => desfazer(x, b));
            tdBotao.append(b);
          }
          tr.append(Util.el('td', null, (x.USUARIO_CRIACAO || '') + ' – ' + Util.dataHora(x.DT_CRIACAO)),
            Util.el('td', null, x.SOFRE_REAJUSTE ? x.INDICE + ', data-base ' + mesBr(x.MES_BASE) : 'Valor fixo'), Util.el('td', null, String(x.QTD_PARCELAS)),
            Util.el('td', null, x.QTD_VALOR_MUDOU ? 'De ' + Util.moeda(x.VALOR_ANTES) + ' para ' + Util.moeda(x.VALOR_DEPOIS) + (x.MES_INDICE_USADO ? ' (índice de ' + mesBr(x.MES_INDICE_USADO) + ')' : '') : 'Não mudou'),
            Util.el('td', null, x.MOTIVO || ''), sit, tdBotao);
          tb.append(tr);
        }
        t.append(th, tb);
        const rol = Util.el('div', 'rolagem');
        rol.append(t);
        historico.replaceChildren(Util.el('summary', null, 'Gravações anteriores (' + r.dados.length + ')'), rol);
        historico.hidden = false;
      }
      async function desfazer(x, botao) {
        if (ocupado) return;
        ocupado = true;
        botao.disabled = true;
        try {
          const url = '/api/fin/reajuste-dados/' + x.ID_REAJUSTE_DADOS + '/desfazer';
          const p = await Api.post(url, { somenteConferir: true });
          if (!(await Mensagens.tratar(p))) return;
          const texto = await Mensagens.pedirTexto('Desfazer os dados de reajuste?', p.mensagem || '',
            { rotulo: 'Motivo', botao: 'Desfazer', obrigatorio: true, minimo: 5, tipo: 'textarea', dica: 'Por que está desfazendo (pelo menos 5 letras). Fica no histórico.' });
          if (texto === null) return;
          const r = await Api.post(url, { motivo: texto, somenteConferir: false });
          if (!(await Mensagens.tratar(r))) return;
          fechar(true, r.mensagem || 'Dados de reajuste desfeitos.');
        } finally {
          ocupado = false;
          botao.disabled = false;
        }
      }

      janela.append(topo, grade, rolagem, totais, oferta, labMotivo, aviso, historico, barra);
      document.body.append(janela);
      janela.showModal();
      mes.focus();
      comecar();
      carregarHistorico();
    });
  }

  return { abrir };
})();
