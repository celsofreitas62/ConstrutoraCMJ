/* =============================================================================
   SistemaCMJ - js/cob/retorno.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B5e, desenho do B5 aprovado pelo Celso)
   Descrição : Retorno do Sicredi (arquivo CNAB 240) na tela Boletos.
                 Retorno.abrir()  janela com quatro partes:
                    lista     escolher o arquivo, os pendentes e os retornos gravados;
                    prévia    o que vai acontecer com cada boleto (nada gravado) e gravar;
                    parcela   escolher a parcela de um boleto emitido fora do SisCMJ;
                    itens     tudo o que um retorno trouxe, com o que foi feito.
                 Retorno.lembrar(area, aoAbrir)  faixa quando há título esperando alguém
                    (quem só espera a data do crédito não conta); aoAbrir vazio = sem botão.
               Gravar manda o hash e os totais da prévia: se mudou, o banco de dados recusa.
               Regras em COBR_Retorno_* e fn_COBR_Retorno_Item_Regras.
   Uso       : if (await Retorno.abrir()) ...   // true = alguma coisa mudou
   ========================================================================== */
'use strict';

const Retorno = (() => {
  const { plural, botao, celula, tabelaDe, linhaVazia } = Remessa.pecas;
  const ACAO = {
    REGISTRAR: ['Registrar', 'situacao-ativo'], RECUSAR: ['Recusado', 'situacao-vencida'], PAGAR: ['Pago: baixar', 'situacao-paga'], BAIXAR: ['Encerrar', 'situacao-inativo'],
    RECUSA_PEDIDO: ['Pedido recusado', 'situacao-pendente'], QRCODE: ['QR Code PIX', 'situacao-ativo'], INFORMAR: ['Só informa', 'situacao-inativo'], CONFERIR: ['Conferir', 'situacao-vencida'], DE_FORA: ['De fora', 'situacao-pendente']
  };
  const TIPO = { CONFERIR: ['Conferir', 'situacao-vencida'], DE_FORA: ['De fora', 'situacao-pendente'], BAIXAR: ['Falta baixar', 'situacao-vencida'], ESPERA: ['Espera o crédito', 'situacao-aberta'] };
  const FEITO = { REGISTRAR: 'Registrado', RECUSAR: 'Recusado', PAGAR: 'Pago e baixado', BAIXAR: 'Encerrado', DE_FORA: 'De fora', CONFERIR: 'Conferido', INFORMAR: 'Só informa' };
  const parcelaDe = (n, total) => (n ? 'parcela ' + n + '/' + total : '');
  const juntar = (...partes) => partes.filter(Boolean).join(' · ');
  function comEtiqueta([nome, classe], texto) {
    const td = Util.el('td');
    td.append(Util.el('span', 'situacao ' + classe, nome));
    if (texto) td.append(Util.el('div', 'subtitulo', texto));
    return td;
  }
  function linkConta(id) {
    const a = Util.el('a', 'botao botao-pequeno', 'Abrir a conta');
    a.href = '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(id) + '#parcelas';
    a.target = '_blank';
    a.rel = 'noopener';
    a.dataset.dica = 'Abre a conta a receber em outra aba.';
    return a;
  }

  // ------------------------------------------------------------- aviso na tela Boletos
  async function lembrar(area, aoAbrir) {
    const r = await Api.get('/api/cob/retornos/pendentes');
    const linhas = (r.sucesso ? r.dados || [] : []).filter((l) => l.TIPO !== 'ESPERA');   // o aviso nunca atrapalha a tela
    area.hidden = !linhas.length;
    area.replaceChildren();
    if (!linhas.length) return;
    const partes = [['DE_FORA', 'de fora do SisCMJ'], ['BAIXAR', 'sem baixa'], ['CONFERIR', 'para conferir']].map(([t, nome]) => [linhas.filter((l) => l.TIPO === t).length, nome]).filter(([n]) => n).map(([n, nome]) => n + ' ' + nome);
    const texto = Util.el('div');
    texto.append(Util.el('strong', null, 'Retorno do banco: '), document.createTextNode(plural(linhas.length, 'título espera', 'títulos esperam') + ' alguém resolver (' + partes.join(', ') + ').'));
    area.append(texto);
    if (aoAbrir) area.append(botao('Ver pendentes', 'Abre o retorno, com os títulos que faltam resolver.', '', aoAbrir));
  }

  // ------------------------------------------------------------- janela
  async function abrir() {
    if (document.getElementById('janela-retorno')) return false;
    const [pend, grav] = await Promise.all([Api.get('/api/cob/retornos/pendentes'), Api.get('/api/cob/retornos')]);
    if (!(await Mensagens.tratar(pend)) || !(await Mensagens.tratar(grav))) return false;

    return new Promise((resolver) => {
      let ocupado = false;
      let mudou = false;
      let pagina = 1;
      let porPagina = 0;
      const janela = Util.el('dialog', 'janela janela-boleto-lista janela-remessa');
      janela.id = 'janela-retorno';
      janela.setAttribute('aria-labelledby', 'rt-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Retorno do banco');
      h2.id = 'rt-titulo';
      topo.append(h2);
      const inicio = Util.el('div');
      const outra = Util.el('div');   // prévia, escolha da parcela ou itens de um retorno
      outra.hidden = true;
      janela.append(topo, inicio, outra);
      const sair = () => { if (ocupado) return; janela.close(); janela.remove(); resolver(mudou); };

      /** Uma ação de cada vez; os botões da janela ficam travados até ela acabar. */
      async function fazer(acao) {
        if (ocupado) return;
        ocupado = true;
        const travados = [...janela.querySelectorAll('button:not(:disabled)')];
        for (const b of travados) b.disabled = true;
        try { await acao(); } finally { ocupado = false; for (const b of travados) b.disabled = false; }
        // o botão clicado pode ter saído da tela: o foco não pode se perder
        if (janela.open && [document.body, janela].includes(document.activeElement)) (outra.hidden ? escolher : outra.querySelector('.janela-botoes button')).focus();
      }

      // ------------------------------------------------------------- lista
      const arquivo = document.createElement('input');
      arquivo.type = 'file';
      arquivo.id = 'rt-arquivo';
      arquivo.hidden = true;
      arquivo.setAttribute('aria-label', 'Arquivo de retorno do banco');
      const escolher = botao('Escolher arquivo', 'Escolha o arquivo de retorno baixado no Sicredi Internet. Primeiro aparece a prévia: nada é gravado ainda.', 'botao-principal', () => arquivo.click());
      escolher.id = 'rt-escolher';
      arquivo.addEventListener('change', () => { const f = arquivo.files[0]; arquivo.value = ''; if (f) fazer(() => previa(f)); });
      const cabeca = Util.el('div', 'rt-topo');
      cabeca.append(Util.el('p', 'suave', 'Baixe o arquivo de retorno no Sicredi Internet e escolha aqui.'), escolher, arquivo);

      const pendentes = tabelaDe(['Boleto', 'Cliente', 'Valor', 'O que falta', 'Ação'], 'rt-pendentes');
      const gravados = tabelaDe(['Retorno', 'Empresa', 'O que trouxe', 'Valor pago', 'Ação'], 'rt-gravados');
      const secao = Util.el('div', 'rt-secao');
      const tentar = botao('Tentar baixar', 'Tenta de novo a baixa dos pagamentos que o contas a receber não aceitou. Mostra antes o que vai acontecer.', '', () => fazer(baixarPagos));
      tentar.id = 'rt-tentar';
      secao.append(Util.el('h3', null, 'Pendentes'), tentar);
      const rolagem = Util.el('div', 'rolagem re-rolagem');
      const secao2 = Util.el('div', 'rt-secao');
      secao2.append(Util.el('h3', null, 'Retornos gravados'));
      rolagem.append(secao, pendentes.tabela, secao2, gravados.tabela);
      const paginacao = Util.el('div', 'baixa-rodape');
      const barra1 = Util.el('div', 'janela-botoes');
      barra1.append(botao('Fechar', 'Fecha a janela (Esc).', '', sair));
      inicio.append(cabeca, rolagem, paginacao, barra1);

      /** Uma linha de título gravado, na lista de pendentes ou dentro de um retorno. */
      function linhaItem(l, aoMudar) {
        const tr = Util.el('tr');
        tr.dataset.id = l.ID_RETORNO_ITEM;
        const etiqueta = TIPO[l.TIPO] || (l.DT_RESOLVIDO ? ['Dado por resolvido', 'situacao-inativo'] : [FEITO[l.ACAO] || (ACAO[l.ACAO] || [l.ACAO])[0], l.SITUACAO === 'APLICADO' && l.ACAO !== 'RECUSAR' ? 'situacao-ativo' : 'situacao-inativo']);
        const texto = juntar(l.MENSAGEM, l.DT_RESOLVIDO && l.MOTIVO_RESOLVIDO + ' (' + l.USUARIO_RESOLVIDO + ', ' + Util.dataHora(l.DT_RESOLVIDO) + ')');
        const grupo = Util.el('div', 'acoes-linha');
        if (l.PODE_ESCOLHER) grupo.append(botao('Escolher parcela', 'Mostra as parcelas que este boleto pode ter pago.', 'botao-pequeno botao-principal', () => fazer(() => parcela(l))));
        if (l.PODE_A_MAIOR) grupo.append(botao('Receber com crédito', 'O cliente pagou mais que o boleto: baixa a parcela e deixa a sobra como crédito dele, para usar em outra parcela. Mostra os valores antes.', 'botao-pequeno botao-principal', () => fazer(() => receberAMaior(l, aoMudar))));
        if (l.TIPO && l.ID_LANCAMENTO) grupo.append(linkConta(l.ID_LANCAMENTO));
        if (l.PODE_RESOLVER) grupo.append(botao('Dar por resolvido', 'Tira da lista, com o motivo. Não baixa nada no contas a receber.', 'botao-pequeno', () => fazer(() => resolverItem(l, aoMudar))));
        if (l.PODE_REABRIR) grupo.append(botao('Reabrir', 'Devolve este título para os pendentes.', 'botao-pequeno', () => fazer(() => reabrir(l, aoMudar))));
        const acoes = Util.el('td', 'col-acoes');
        acoes.append(grupo);
        tr.append(celula(l.NOSSO_NUMERO, l.RETORNO_NOME), celula(l.CLIENTE, juntar(l.EMPRESA, parcelaDe(l.PARCELA, l.QTD_PARCELAS), l.DT_VENCIMENTO && 'venc. ' + Util.data(Util.dataIso(l.DT_VENCIMENTO)))),
          celula(Util.moeda(l.PAGO ? l.VALOR_PAGO : l.VALOR), l.PAGO ? 'pago ' + Util.data(Util.dataIso(l.DT_OCORRENCIA)) : '', 'numero'), comEtiqueta(etiqueta, texto), acoes);
        return tr;
      }

      function desenharPendentes(linhas) {
        pendentes.corpo.replaceChildren(...linhas.map((l) => linhaItem(l, () => ler(pagina))));
        if (!linhas.length) linhaVazia(pendentes.corpo, 5, 'Nada pendente.');
        tentar.hidden = !linhas.some((l) => l.PODE_BAIXAR);
      }

      function desenharGravados(linhas) {
        gravados.corpo.replaceChildren();
        paginacao.replaceChildren();
        if (!linhas.length) { linhaVazia(gravados.corpo, 5, 'Nenhum retorno gravado ainda.'); return; }
        const total = Number(linhas[0].QTD_TOTAL);
        if (pagina === 1) porPagina = linhas.length;
        for (const r of linhas) {
          const tr = Util.el('tr');
          tr.dataset.id = r.ID_RETORNO;
          const trouxe = [r.QTD_REGISTRADOS && plural(r.QTD_REGISTRADOS, 'registrado', 'registrados'), r.QTD_PAGOS && plural(r.QTD_PAGOS, 'pago', 'pagos'), r.QTD_RECUSADOS && plural(r.QTD_RECUSADOS, 'recusado', 'recusados'),
            r.QTD_BAIXADOS && plural(r.QTD_BAIXADOS, 'encerrado', 'encerrados')].filter(Boolean).join(', ') || (r.QTD_TITULOS ? plural(r.QTD_TITULOS, 'título', 'títulos') : 'Nenhum boleto');
          const acoes = Util.el('td', 'col-acoes');
          if (r.QTD_TITULOS) acoes.append(botao('Ver', 'Mostra tudo o que este retorno trouxe e o que foi feito.', 'botao-pequeno', () => fazer(() => itens(r))));
          tr.append(r.ORIGEM === 'API' ? celula(Util.data(Util.dataIso(r.DT_GERACAO)), 'pela API do Sicredi') : celula('Nº ' + r.NUMERO, 'do banco em ' + Util.data(Util.dataIso(r.DT_GERACAO))), celula(r.EMPRESA, r.HOMOLOGACAO ? 'homologação' : ''),
            celula(trouxe + (r.QTD_PENDENTES ? ' · ' + plural(r.QTD_PENDENTES, 'pendente', 'pendentes') : ''), 'gravado em ' + Util.dataHora(r.DT_CRIACAO) + ' · ' + r.USUARIO_CRIACAO), celula(Number(r.VALOR_PAGO) ? Util.moeda(r.VALOR_PAGO) : '', '', 'numero'), acoes);
          gravados.corpo.append(tr);
        }
        if (total > linhas.length || pagina > 1) {
          const paginas = Math.max(1, Math.ceil(total / porPagina));
          const ant = botao('‹ Anterior', 'Página anterior.', 'botao-pequeno', () => fazer(() => ler(pagina - 1)));
          const prox = botao('Próxima ›', 'Próxima página.', 'botao-pequeno', () => fazer(() => ler(pagina + 1)));
          ant.disabled = pagina <= 1;
          prox.disabled = pagina >= paginas;
          paginacao.append(ant, Util.el('span', null, 'Página ' + pagina + ' de ' + paginas), prox);
        }
      }

      async function ler(qual) {
        const [p, g] = await Promise.all([Api.get('/api/cob/retornos/pendentes'), Api.get('/api/cob/retornos', { pagina: qual || 1 })]);
        if (!(await Mensagens.tratar(p)) || !(await Mensagens.tratar(g))) return;
        pagina = qual || 1;
        desenharPendentes(p.dados || []);
        desenharGravados(g.dados || []);
      }

      function mostrar(titulo, ...partes) {
        outra.replaceChildren(...partes);
        inicio.hidden = true;
        outra.hidden = false;
        h2.textContent = titulo;
      }
      async function voltar() {
        outra.hidden = true;
        outra.replaceChildren();
        inicio.hidden = false;
        h2.textContent = 'Retorno do banco';
        await ler(1);
      }
      const botaoVoltar = (dica) => botao('Voltar', dica, '', () => fazer(voltar));
      function rolar(tabela) {
        const d = Util.el('div', 'rolagem');
        d.append(tabela);
        return d;
      }

      // ------------------------------------------------------------- ações dos pendentes
      async function resolverItem(l, aoMudar) {
        const aberto = l.PAGO && l.ID_LANCAMENTO && Number(l.SALDO_PARCELA) > 0;
        const texto = 'Boleto ' + l.NOSSO_NUMERO + ', de ' + l.CLIENTE + (l.PAGO ? ', R$ ' + Util.moeda(l.VALOR_PAGO) + ' pagos' : '') + '. '
          + (l.PAGO ? 'Isso não baixa nada no contas a receber. ' + (aberto ? 'A parcela ainda tem R$ ' + Util.moeda(l.SALDO_PARCELA) + ' em aberto. ' : '') : '') + 'Use só depois de acertar o que faltava.';
        const motivo = await Mensagens.pedirTexto('Dar por resolvido?', texto, { rotulo: 'Motivo', obrigatorio: true, minimo: 5, botao: 'Dar por resolvido', tipo: 'textarea', dica: 'O que foi feito. Obrigatório (pelo menos 5 letras). Fica guardado no retorno.' });
        if (motivo === null) return;
        await gravarItem(l, { motivo }, aoMudar);
      }
      /** P09c: boleto pago a maior. A justificativa só é usada quando o contas a receber exige. */
      async function receberAMaior(l, aoMudar) {
        const url = '/api/cob/retornos/itens/' + l.ID_RETORNO_ITEM + '/a-maior';
        let motivo = '';
        let c = await Api.post(url, { somenteConferir: true });
        if (!c.sucesso && /justificativa|motivo/i.test(c.mensagem || '')) {
          motivo = await Mensagens.pedirTexto('Receber com crédito?', c.mensagem, { rotulo: 'Justificativa', obrigatorio: true, minimo: 5, botao: 'Continuar', tipo: 'textarea', dica: 'O contas a receber pede o motivo para gravar esta baixa. Obrigatória (pelo menos 5 letras).' });
          if (motivo === null) return;
          c = await Api.post(url, { somenteConferir: true, motivo });
        }
        if (!(await Mensagens.tratar(c))) return;
        if (!(await Mensagens.confirmar('Receber com crédito?', c.mensagem + ' Confira no extrato do banco se entrou esse total.', 'Receber'))) return;
        const r = await Api.post(url, { motivo });
        if (await Mensagens.tratar(r)) {
          mudou = true;
          await Mensagens.concluido(r.mensagem);
        }
        await aoMudar();
      }
      async function reabrir(l, aoMudar) {
        if (await Mensagens.confirmar('Reabrir?', 'O boleto ' + l.NOSSO_NUMERO + ', de ' + l.CLIENTE + ', volta para os pendentes.', 'Reabrir')) await gravarItem(l, { reabrir: true }, aoMudar);
      }
      async function gravarItem(l, corpo, aoMudar) {
        const r = await Api.post('/api/cob/retornos/itens/' + l.ID_RETORNO_ITEM + '/resolver', corpo);
        if (await Mensagens.tratar(r)) {
          mudou = true;
          await Mensagens.concluido(r.mensagem);
        }
        await aoMudar();
      }
      async function baixarPagos() {
        const c = await Api.post('/api/cob/retornos/baixar', { somenteConferir: true });
        if (!(await Mensagens.tratar(c))) return;
        const fora = c.dados.itens.filter((i) => i.resultado === 'FORA');
        let motivo = '';
        if (fora.length) {
          motivo = await Mensagens.pedirTexto('Tentar baixar?', c.mensagem + ' ' + fora.slice(0, 3).map((i) => i.cliente + ': ' + i.mensagem).join(' ') + (fora.length > 3 ? ' E mais ' + (fora.length - 3) + '.' : ''),
            { rotulo: 'Justificativa', botao: 'Tentar baixar', tipo: 'textarea', dica: 'Só é necessária quando o contas a receber pede o motivo, como em pagamento com data antiga. Opcional.' });
          if (motivo === null) return;
        } else if (!(await Mensagens.confirmar('Gravar?', c.mensagem, 'Baixar'))) return;
        const r = await Api.post('/api/cob/retornos/baixar', { motivo });
        if (await Mensagens.tratar(r)) {
          mudou = true;
          await Mensagens.concluido(r.mensagem);
        }
        await ler(pagina);
      }

      // ------------------------------------------------------------- prévia e gravação
      async function previa(f) {
        let copia;
        try { copia = new Blob([await f.arrayBuffer()]); }   // a cópia: o arquivo pode mudar no disco depois da prévia
        catch { await Mensagens.alerta('Não foi possível ler o arquivo. Escolha de novo.'); return; }
        const enviar = (url, campos) => {
          const form = new FormData();
          form.append('arquivo', copia, f.name);
          for (const [k, v] of Object.entries(campos || {})) form.append(k, v);
          return Api.enviarArquivo(url, form);
        };
        const r = await enviar('/api/cob/retornos/previa');
        if (!(await Mensagens.tratar(r))) return;
        const p = r.dados;
        const t = tabelaDe(['Boleto', 'Cliente', 'Valor', 'O que acontece'], 'rt-previa');
        for (const b of p.titulos) {
          const tr = Util.el('tr');
          const encargos = Number(b.multa) + Number(b.juros);
          const pago = Number(b.valorPago) > 0;
          tr.append(celula(String(b.nossoNumero).replace(/^(\d{2})(\d{6})(\d)$/, '$1/$2-$3'), b.vencimento && 'venc. ' + Util.data(b.vencimento)), celula(b.cliente, parcelaDe(b.parcela, b.qtdParcelas)),
            celula(Util.moeda(pago ? b.valorPago : b.valor), pago ? juntar('pago ' + Util.data(b.pagamento), encargos > 0 && 'multa e juros ' + Util.moeda(encargos)) : '', 'numero'),
            comEtiqueta(ACAO[b.acao] || [b.acao, ''], [b.mensagem, b.aviso].filter(Boolean).join(' ')));
          t.corpo.append(tr);
        }
        if (!p.titulos.length) linhaVazia(t.corpo, 4, 'O banco não informou nenhum boleto neste arquivo. Grave mesmo assim, para não faltar na sequência.');
        const rodape = Util.el('div', 'baixa-rodape');
        rodape.id = 'rt-totais';
        rodape.setAttribute('role', 'status');
        if (Number(p.valorTarifas)) rodape.append(Util.el('span', null, 'Tarifas R$ ' + Util.moeda(p.valorTarifas) + ' (entram pelo extrato)'));
        rodape.append(Util.el('strong', null, p.qtdPagos ? plural(p.qtdPagos, 'pagamento', 'pagamentos') + ' · R$ ' + Util.moeda(p.valorPagos) : 'Nenhum pagamento para baixar'));
        const gravar = botao('Gravar retorno', 'Registra os boletos e baixa os pagos (pede confirmação antes).', 'botao-principal', () => fazer(async () => {
          if (!(await Mensagens.confirmar('Gravar?', r.mensagem + ' Gravar este retorno?', 'Gravar'))) return;
          const g = await enviar('/api/cob/retornos', { hash: p.hash, qtdPagos: p.qtdPagos, valorPagos: Number(p.valorPagos).toFixed(2) });
          if (await Mensagens.tratar(g)) {
            mudou = true;
            await Mensagens.concluido([g.mensagem, g.dados.aviso].filter(Boolean).join(' '));
          }
          await voltar();
        }));
        gravar.id = 'rt-gravar';
        const barra = Util.el('div', 'janela-botoes');
        barra.append(botaoVoltar('Volta sem gravar nada.'), gravar);
        const partes = [Util.el('p', 'suave', juntar(p.empresa, 'retorno nº ' + p.numero, 'do banco em ' + Util.data(Util.dataIso(p.geracao)), p.arquivo))];
        if (p.homologacao) partes.push(Util.el('div', 'aviso-faixa', 'Arquivo de homologação: não baixa nada no contas a receber.'));
        if (p.aviso) partes.push(Util.el('div', 'aviso-faixa', p.aviso));
        mostrar('Conferir o retorno', ...partes, rolar(t.tabela), rodape, barra);
        gravar.focus();
      }

      // ------------------------------------------------------------- escolher a parcela de um boleto de fora
      async function parcela(l) {
        const r = await Api.get('/api/cob/retornos/de-fora', { idRetorno: l.ID_RETORNO });
        if (!(await Mensagens.tratar(r))) return;
        const item = (r.dados || []).find((x) => x.id === l.ID_RETORNO_ITEM);
        if (!item) { await Mensagens.alerta('Este pagamento já foi resolvido por outra pessoa.'); await ler(pagina); return; }
        let escolhida = null;
        const t = tabelaDe(['', 'Cliente', 'Vencimento', 'Saldo', 'Confere?'], 'rt-parcelas');
        const baixar = botao('Baixar nesta parcela', 'Baixa a parcela marcada na data do crédito (pede confirmação antes).', 'botao-principal', () => fazer(confirmar));
        baixar.id = 'rt-baixar';
        const recado = Util.el('p', 'suave');
        recado.setAttribute('role', 'status');

        function desenhar(linhas, sugerida, vazio) {
          escolhida = null;
          t.corpo.replaceChildren();
          for (const p of linhas) {
            const tr = Util.el('tr');
            const op = document.createElement('input');
            op.type = 'radio';
            op.name = 'rt-parcela';
            op.value = p.idParcela;
            op.disabled = !p.pode;
            op.setAttribute('aria-label', p.cliente + ', ' + parcelaDe(p.parcela, p.qtdParcelas) + ', vencimento ' + Util.data(p.vencimento));
            op.addEventListener('change', () => { escolhida = p; baixar.disabled = false; });
            if (p.idParcela === sugerida) { op.checked = true; escolhida = p; }
            const td = Util.el('td');
            td.append(op);
            const como = !p.pode ? ['Não serve', 'situacao-inativo'] : p.idParcela === sugerida ? ['Sugerida', 'situacao-ativo'] : ['Pode ser', 'situacao-aberta'];
            const porque = !p.pode ? p.motivo : p.doSite ? 'Marcada com este nosso número.' : p.jaRecebida ? 'Já recebida com este dinheiro: só será ligada a ele.' : p.mesmoCliente ? 'Mesmo cliente.' : 'Outro cliente ou sem CPF/CNPJ: confira.';
            tr.append(td, celula(p.cliente, juntar(p.historico, parcelaDe(p.parcela, p.qtdParcelas), 'conta nº ' + p.idLancamento)), celula(Util.data(p.vencimento)), celula(Util.moeda(p.saldo), '', 'numero'), comEtiqueta(como, porque));
            t.corpo.append(tr);
          }
          if (!linhas.length) linhaVazia(t.corpo, 5, vazio);
          baixar.disabled = !escolhida;
        }

        const campo = (texto, dica, tipo, max) => {
          const rot = Util.el('label', 'campo', texto);
          rot.dataset.dica = dica;
          const c = document.createElement('input');
          c.type = tipo;
          c.maxLength = max;
          c.autocomplete = 'off';
          rot.append(c);
          return [rot, c];
        };
        const [rotBusca, busca] = campo('Procurar outra parcela', 'Parte do cliente, do histórico ou do documento; nº do lançamento; CPF ou CNPJ; ou o valor exato. Só da empresa do boleto. Opcional.', 'search', 100);
        busca.id = 'rt-busca';
        const [rotMotivo, justificativa] = campo('Justificativa', 'Só é necessária quando o contas a receber pede o motivo, como em pagamento com data antiga. Opcional.', 'text', 400);
        const procurar = async () => {
          await fazer(buscar);
          baixar.disabled = !escolhida;   // o fazer devolve os botões como estavam antes da busca
        };
        async function buscar() {
          const b = await Api.get('/api/cob/retornos/de-fora/' + item.id + '/parcelas', { busca: busca.value.trim() });
          if (!(await Mensagens.tratar(b, { foco: busca }))) return;
          const linhas = b.dados || [];
          recado.textContent = linhas.length ? plural(linhas.length, 'parcela encontrada', 'parcelas encontradas') + (linhas.length === 50 ? ' (só as 50 mais parecidas)' : '') + '. Marque a certa.' : '';
          desenhar(linhas, null, 'Nenhuma parcela encontrada.');
        }
        busca.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); procurar(); } });
        const linhaBusca = Util.el('div', 'rt-busca');
        linhaBusca.append(rotBusca, botao('Procurar', 'Procura nas contas a receber da empresa.', '', procurar), rotMotivo);

        async function confirmar() {
          const url = '/api/cob/retornos/de-fora/' + item.id + '/baixar';
          const corpo = { idParcela: escolhida.idParcela, motivo: justificativa.value.trim() };
          const c = await Api.post(url, { ...corpo, somenteConferir: true });
          if (!(await Mensagens.tratar(c))) return;
          const alvo = escolhida.cliente + ', ' + parcelaDe(escolhida.parcela, escolhida.qtdParcelas) + ', R$ ' + Util.moeda(item.valorPago) + ', crédito em ' + Util.data(item.credito) + '.';
          if (!(await Mensagens.confirmar(c.dados.aviso ? 'Confira antes de gravar' : 'Gravar?', (c.dados.aviso ? c.dados.aviso + ' ' : '') + (escolhida.jaRecebida ? 'Ligar o pagamento a ' : 'Baixar ') + alvo, escolhida.jaRecebida ? 'Ligar' : 'Baixar'))) return;
          const g = await Api.post(url, { ...corpo, confirmado: !!c.dados.aviso });
          if (!(await Mensagens.tratar(g))) return;
          if (g.dados.pendente) { await Mensagens.alerta('A situação mudou enquanto você conferia: ' + g.dados.aviso + ' Confira de novo.'); return; }
          mudou = true;
          await Mensagens.concluido(g.mensagem);
          await voltar();
        }

        desenhar(item.parcelas, item.idParcelaSugerida, 'Nenhuma parcela parecida. Procure pelo cliente ou pelo valor.');
        const encargos = Number(item.multa) + Number(item.juros);
        const barra = Util.el('div', 'janela-botoes');
        barra.append(botaoVoltar('Volta para os pendentes, sem baixar.'), baixar);
        mostrar('Escolher a parcela', Util.el('p', null, juntar('Boleto ' + item.nossoNumero, item.cliente, 'venc. ' + Util.data(item.vencimento), 'pago R$ ' + Util.moeda(item.valorPago) + (encargos > 0 ? ' (multa e juros ' + Util.moeda(encargos) + ')' : ''))),
          linhaBusca, recado, rolar(t.tabela), barra);
        (escolhida ? baixar : busca).focus();
      }

      // ------------------------------------------------------------- tudo o que um retorno trouxe
      async function itens(r) {
        const x = await Api.get('/api/cob/retornos/' + r.ID_RETORNO + '/itens');
        if (!(await Mensagens.tratar(x))) return;
        const t = tabelaDe(['Boleto', 'Cliente', 'Valor', 'O que foi feito', 'Ação'], 'rt-itens');
        t.corpo.append(...(x.dados || []).map((l) => linhaItem(l, () => itens(r))));
        const barra = Util.el('div', 'janela-botoes');
        barra.append(botaoVoltar('Volta para os retornos.'));
        mostrar(r.NOME.charAt(0).toUpperCase() + r.NOME.slice(1), Util.el('p', 'suave', juntar(r.EMPRESA, r.ARQUIVO, 'gravado em ' + Util.dataHora(r.DT_CRIACAO), r.USUARIO_CRIACAO)), rolar(t.tabela), barra);
        barra.firstElementChild.focus();
      }

      janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); if (outra.hidden) sair(); else fazer(voltar); });
      desenharPendentes(pend.dados || []);
      desenharGravados(grav.dados || []);
      document.body.append(janela);
      janela.showModal();
      escolher.focus();
    });
  }

  return { abrir, lembrar };
})();
