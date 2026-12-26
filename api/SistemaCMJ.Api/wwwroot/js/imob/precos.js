/* =============================================================================
   SistemaCMJ - js/imob/precos.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 26/12/2026 (etapa I4b)
   Descrição : Partes usadas pela lista (IMB-0005) e pela ficha (IMB-0006) da
               tabela de preços e pela ficha da unidade (IMB-0004):
                 nova({ obras, tabelas, idObra })   primeira tabela da obra ou
                                               reajuste da que está em vigor, com
                                               prévia; devolve o id do rascunho;
                 dados(tabela)                 mês-base e observação do rascunho;
                 condicao({ tabela, unidade, partes, observacao })  condição da
                                               obra ou própria de uma unidade;
                 plano(tabela, unidade)        a condição em reais;
                 textoPlano(partes)            o plano numa linha (impressão).
               A conta é sempre do banco: aqui só se mostra. Usa ImobJanelas.
   ========================================================================== */
'use strict';

const ImobPrecos = (() => {
  const J = ImobJanelas;
  const URL_TABELAS = '/api/imob/tabelas-preco';
  const CORES = { RASCUNHO: 'situacao-pendente', VIGENTE: 'situacao-ativo', ANTERIOR: 'situacao-inativo', CANCELADA: 'situacao-cancelada' };

  // ---------- Textos ----------
  /** "2026-12-01" -> "12/2026" */
  const mes = (d) => { const t = Util.dataIso(d); return t ? t.substring(5, 7) + '/' + t.substring(0, 4) : ''; };
  const mesAtual = () => { const d = new Date(); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0'); };
  const reais = (v) => (v === null || v === undefined ? '' : 'R$ ' + Util.moeda(v));
  const perc = (v, casas = 2) => (v === null || v === undefined ? '' : Number(v).toLocaleString('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: casas }) + '%');
  const variacao = (v) => (v === null || v === undefined ? '' : (v > 0 ? '+' : '') + perc(v));
  const inicio = (m) => (m ? m + (m === 1 ? ' mês depois' : ' meses depois') : 'No ato');
  /** De onde vieram os preços: "INCC-M de 10/2026 a 11/2026 (+0,30%)". */
  function origem(t) {
    if (t.ORIGEM === 'INDICE') return t.INDICE_CODIGO + ' de ' + mes(t.INDICE_MES_DE) + ' a ' + mes(t.INDICE_MES_ATE) + ' (' + variacao((t.FATOR - 1) * 100) + ')';
    if (t.ORIGEM === 'PERCENTUAL') return 'Percentual de ' + variacao(t.PERCENTUAL);
    return t.ORIGEM_NOME;
  }
  const etiqueta = (t) => Util.el('span', 'situacao ' + (CORES[t.SITUACAO] || 'situacao-inativo'), t.SITUACAO_NOME);
  function parcelas(p) {
    if (p.QTD_PARCELAS === 1) return Util.moeda(p.VALOR_TOTAL);
    return p.QTD_PARCELAS + ' × ' + Util.moeda(p.VALOR_PARCELA) + (p.VALOR_ULTIMA !== p.VALOR_PARCELA ? ' (última de ' + Util.moeda(p.VALOR_ULTIMA) + ')' : '');
  }
  const textoPlano = (partes) => partes.map((p) => p.TIPO_NOME + ': ' + parcelas(p)).join('; ');

  // ---------- Peças ----------
  function linha(...celulas) {
    const tr = Util.el('tr');
    tr.append(...celulas);
    return tr;
  }
  function quadro(classe, titulos) {
    const t = Util.el('table', 'tabela ' + classe);
    const cab = Util.el('tr');
    for (const [texto, numero] of titulos) {
      const th = Util.el('th', numero ? 'numero' : null, texto);
      th.scope = 'col';
      cab.append(th);
    }
    const thead = Util.el('thead');
    thead.append(cab);
    const corpo = Util.el('tbody');
    t.append(thead, corpo);
    const rolagem = Util.el('div', 'rolagem');
    rolagem.append(t);
    return { rolagem, corpo };
  }
  function entrada(id, valor = '', modo = '', max = 20) {
    const i = Util.el('input');
    i.id = id;
    i.maxLength = max;
    i.autocomplete = 'off';
    i.value = valor ?? '';
    if (modo) i.inputMode = modo;
    return i;
  }
  function campoMes(id, valor = '') {
    const i = Util.el('input');
    i.id = id;
    i.type = 'month';
    i.value = valor;
    return i;
  }
  function areaTexto(id, valor, max) {
    const t = Util.el('textarea');
    t.id = id;
    t.rows = 2;
    t.maxLength = max;
    t.value = valor || '';
    return t;
  }
  const avisar = async (texto, foco) => { await Mensagens.alerta(texto, 'ATENCAO', { foco }); return null; };
  /** Quem grava avisa a versão da tabela que leu (PF2). Devolve o endereço da ação. */
  function marcar(t, acao) {
    const url = URL_TABELAS + (acao ? '/' + t.ID_TABELA_PRECO + '/' + acao : '');
    Api.marcarLido(url, 'TABELA_PRECO', t.ID_TABELA_PRECO, t.DT_ALTERACAO || t.DT_CRIACAO);
    return url;
  }

  // ---------- Tabela nova: a primeira ou o reajuste ----------
  async function nova({ obras, tabelas, idObra = null }) {
    const rIndices = await Api.get('/api/cad/indices');
    if (!(await Mensagens.tratar(rIndices))) return false;
    const indices = rIndices.dados || [];
    return J.abrir('janela-tabela', 'Nova tabela de preços', (corpo, fechar, estado) => {
      const grade = Util.el('div', 'grade');
      const nota = Util.el('p', 'suave');
      nota.id = 'tabela-nota';
      nota.setAttribute('aria-live', 'polite');
      const previa = Util.el('div', 'previa-precos');
      previa.setAttribute('aria-live', 'polite');
      corpo.append(grade, nota, previa);
      const obra = J.campo(grade, 'Empreendimento *', 'Obrigatório. Obra da tabela.',
        J.escolha('tabela-obra', [['', 'Escolha…'], ...obras.filter((o) => o.ATIVO).map((o) => [o.ID_EMPREENDIMENTO, o.NOME])], idObra), 's-2');
      const mesBase = J.campo(grade, 'Mês-base *', 'Obrigatório. Mês a que os preços se referem.', campoMes('tabela-mes', mesAtual()), 's-2');
      const tipo = J.campo(grade, 'Como mudar os preços *', 'Pelo índice da obra, por um percentual, ou copiar a tabela em vigor para digitar os preços ou mudar só a condição de pagamento.',
        J.escolha('tabela-tipo', [['INDICE', 'Pelo índice'], ['PERCENTUAL', 'Por percentual'], ['DIGITADO', 'Copiar e digitar depois']], 'INDICE'), 's-2');
      const c = {};
      c.indice = J.campo(grade, 'Índice', 'Em branco: o índice de reajuste da ficha da obra.',
        J.escolha('tabela-indice', [['', 'O da ficha da obra'], ...indices.map((i) => [i.ID_INDICE, i.CODIGO + (i.ULTIMO_MES ? ' (até ' + mes(i.ULTIMO_MES) + ')' : '')])]), 's-2');
      c.de = J.campo(grade, 'Índice do mês', 'Mês inicial do índice. Em branco: o mês-base da tabela em vigor.', campoMes('tabela-de'), 's-2');
      c.ate = J.campo(grade, 'Até o mês', 'Mês final do índice. Em branco: o mês-base da tabela nova.', campoMes('tabela-ate'), 's-2');
      c.percentual = J.campo(grade, 'Percentual *', 'Obrigatório. Ex.: 2,5 aumenta 2,5%. Com sinal de menos, reduz.', entrada('tabela-percentual', '', '', 12), 's-2');
      c.arredondamento = J.campo(grade, 'Arredondar para (R$)', 'Múltiplo mais próximo. Ex.: 100 arredonda de cem em cem reais. Em branco: o do parâmetro IMOB_PRECO_ARREDONDAMENTO.', entrada('tabela-arredondar', '', 'decimal', 12), 's-2');
      const rotulo = (el) => el.closest('label');
      rotulo(c.arredondamento).dataset.parametro = 'IMOB_PRECO_ARREDONDAMENTO';
      const observacao = J.campo(grade, 'Observação', 'Anotação interna sobre a tabela. Não sai na impressão para o cliente.', areaTexto('tabela-observacao', '', 1000), 's-4');

      const criar = J.botao('Criar rascunho', 'Cria a tabela em rascunho: ela só vale depois de entrar em vigor. Pede confirmação antes.', '', () => gravar());
      const conferir = J.botao('Conferir', 'Mostra os preços novos ao lado dos atuais, sem gravar nada.', '', () => conferirPrevia());
      let conferido = null; // o pedido da prévia: é ele que vai para a gravação
      let vigente = null;
      function pronto(sim) {
        criar.disabled = !sim;
        criar.classList.toggle('botao-principal', sim);
        conferir.classList.toggle('botao-principal', !sim);
      }
      /** A primeira tabela não tem prévia; o reajuste só grava o que foi conferido. */
      function atualizar() {
        conferido = null;
        previa.replaceChildren();
        const daObra = tabelas.filter((t) => String(t.ID_EMPREENDIMENTO) === obra.value);
        const rascunho = daObra.find((t) => t.SITUACAO === 'RASCUNHO');
        vigente = daObra.find((t) => t.SITUACAO === 'VIGENTE') || null;
        const reajuste = !!vigente && !rascunho;
        rotulo(tipo).hidden = conferir.hidden = !reajuste;
        for (const k of ['indice', 'de', 'ate']) rotulo(c[k]).hidden = !reajuste || tipo.value !== 'INDICE';
        rotulo(c.percentual).hidden = !reajuste || tipo.value !== 'PERCENTUAL';
        rotulo(c.arredondamento).hidden = !reajuste || tipo.value === 'DIGITADO';
        nota.replaceChildren();
        if (rascunho) {
          const link = Util.el('a', null, 'Abrir o rascunho de ' + mes(rascunho.MES_BASE));
          link.href = '/imob/tabela-preco.html?id=' + rascunho.ID_TABELA_PRECO;
          nota.append('Esta obra já tem uma tabela em rascunho: termine ou descarte antes. ', link);
        } else if (vigente) {
          nota.textContent = 'Em vigor: tabela de ' + mes(vigente.MES_BASE) + ', com ' + vigente.QTD_UNIDADES + ' unidade(s). A condição de pagamento vai junto. Unidade vendida ou permutada não entra.';
        } else if (obra.value) nota.textContent = 'Primeira tabela desta obra: os preços e a condição de pagamento entram depois, na ficha.';
        pronto(!!obra.value && !rascunho && !vigente);
      }
      for (const evento of ['input', 'change']) grade.addEventListener(evento, atualizar);

      async function montarPedido() {
        if (!obra.value) return avisar('Escolha o empreendimento.', obra);
        if (!mesBase.value) return avisar('Informe o mês-base da tabela.', mesBase);
        const p = { idEmpreendimento: Number(obra.value), mesBase: mesBase.value, observacao: observacao.value };
        if (!vigente) return p;
        p.tipo = tipo.value;
        if (p.tipo === 'INDICE') Object.assign(p, { idIndice: Number(c.indice.value) || null, mesDe: c.de.value, mesAte: c.ate.value });
        if (p.tipo === 'PERCENTUAL') {
          p.percentual = J.decimal(c.percentual.value);
          if (!p.percentual) return avisar('Informe o percentual do reajuste (ex.: 2,5).', c.percentual);
        }
        if (p.tipo === 'DIGITADO') return p; // sem preços: o banco copia a tabela em vigor
        p.arredondamento = J.decimal(c.arredondamento.value);
        return Number.isNaN(p.arredondamento) ? avisar('Arredondamento: número inválido.', c.arredondamento) : p;
      }
      function desenharPrevia(d) {
        const { rolagem, corpo: linhas } = quadro('tabela-previa tabela-precos', [['Unidade'], ['Situação'], ['Em vigor', 1], ['Novo', 1], ['Variação', 1]]);
        for (const i of d.itens || []) {
          linhas.append(linha(Util.el('td', 'forte', i.nome), Util.el('td', null, Rotulos.de('unidadeSituacao', i.situacao) + (i.origem === 'MANTIDO' ? ' · preço mantido' : '')),
            Util.el('td', 'numero', i.antes === null ? '' : Util.moeda(i.antes)), Util.el('td', 'numero forte', Util.moeda(i.depois)), Util.el('td', 'numero', variacao(i.variacao))));
        }
        previa.replaceChildren(Util.el('p', 'forte', d.qtd + ' unidade(s): de ' + reais(d.totalAntes) + ' para ' + reais(d.totalDepois)
          + (d.fator ? ' · fator ' + Number(d.fator).toLocaleString('pt-BR', { minimumFractionDigits: 4, maximumFractionDigits: 8 }) : '')), rolagem);
      }
      const conferirPrevia = J.umaVez(estado, async () => {
        const p = await montarPedido();
        if (!p) return;
        const r = await Api.post(URL_TABELAS + '/reajustar/conferir', p);
        if (!(await Mensagens.tratar(r))) return;
        conferido = p;
        desenharPrevia(r.dados);
        pronto(true);
        criar.focus();
      });
      const gravar = J.umaVez(estado, async () => {
        const p = vigente ? conferido : await montarPedido();
        if (!p) return;
        if (!(await Mensagens.confirmar('Gravar?', 'Criar a tabela de ' + mes(p.mesBase + '-01') + ' em rascunho para ' + obra.options[obra.selectedIndex].textContent + '?' + (vigente ? ' A tabela em vigor não muda.' : ''), 'Gravar'))) return;
        const r = await Api.post(URL_TABELAS + (vigente ? '/reajustar' : ''), p);
        if (!(await Mensagens.tratar(r))) return;
        await Mensagens.concluido(r.mensagem);
        fechar(r.dados.id);
      });
      Api.marcarLido(URL_TABELAS); // tabela nova: nada lido antes
      atualizar();
      return { botoes: [conferir, criar], foco: obra.value ? mesBase : obra };
    });
  }

  // ---------- Mês-base e observação do rascunho ----------
  function dados(t) {
    return J.abrir('janela-tabela-dados', 'Dados da tabela', (corpo, fechar, estado) => {
      const doIndice = t.ORIGEM === 'INDICE';
      const mesBase = J.campo(corpo, 'Mês-base *', doIndice ? 'O reajuste foi calculado com o índice deste mês. Para mudar, descarte o rascunho e refaça o reajuste.' : 'Obrigatório. Mês a que os preços se referem.',
        campoMes('dados-mes', Util.dataIso(t.MES_BASE).substring(0, 7)), 'janela-campo');
      mesBase.disabled = doIndice;
      const observacao = J.campo(corpo, 'Observação', 'Anotação interna sobre a tabela. Não sai na impressão para o cliente.', areaTexto('dados-observacao', t.OBSERVACAO, 1000), 'janela-campo');
      const salvar = J.umaVez(estado, async () => {
        if (!mesBase.value) { await avisar('Informe o mês-base da tabela.', mesBase); return; }
        if (!(await Mensagens.confirmar('Gravar?', 'Confirma a gravação dos dados da tabela?', 'Gravar'))) return;
        const r = await Api.post(marcar(t, ''), { idTabela: t.ID_TABELA_PRECO, mesBase: mesBase.value, observacao: observacao.value });
        if (!(await Mensagens.tratar(r))) return;
        await Mensagens.concluido(r.mensagem);
        fechar(true);
      });
      return { botoes: [J.botao('Gravar', 'Grava o mês-base e a observação. Pede confirmação antes.', 'botao-principal', salvar)], foco: doIndice ? observacao : mesBase };
    });
  }

  // ---------- Condição de pagamento ----------
  function condicao({ tabela: t, unidade = null, partes = [], observacao: obs = '' }) {
    const deQuem = unidade ? 'da ' + unidade.NOME : 'da obra';
    return J.abrir('janela-condicao', 'Condição de pagamento ' + deQuem, (corpo, fechar, estado) => {
      corpo.append(Util.el('p', 'suave', 'Cada parte é um percentual do preço, e a soma tem de dar 100%. ' + (unidade ? 'Vale só para esta unidade.' : 'Vale para todas as unidades sem condição própria.')));
      const { rolagem, corpo: linhas } = quadro('tabela-condicao', [['Parte'], ['Parcelas', 1], ['Começa (meses)', 1], ['% do preço', 1], ['']]);
      const soma = Util.el('p', 'forte');
      soma.id = 'condicao-soma';
      soma.setAttribute('aria-live', 'polite');
      let ordem = 0;
      function adicionar(p = null) {
        const n = ++ordem;
        const nomear = (el, nome, dica) => { el.setAttribute('aria-label', nome + ', parte ' + n); el.dataset.dica = dica; return el; };
        const tipo = nomear(J.escolha('parte-tipo-' + n, Object.entries(Rotulos.condicaoTipo), p ? p.TIPO : 'MENSAL'), 'Tipo', 'Obrigatório. O que é esta parte do pagamento.');
        const qtd = nomear(entrada('parte-qtd-' + n, p ? p.QTD_PARCELAS : 1, 'numeric', 3), 'Parcelas', 'Obrigatório. Quantas parcelas, de 1 a 480.');
        const comeco = nomear(entrada('parte-mes-' + n, p ? p.PRIMEIRO_MES : 0, 'numeric', 3), 'Começa em', 'Quantos meses depois da venda vence a primeira. 0 = no ato.');
        const pc = nomear(entrada('parte-perc-' + n, p ? J.formatar(p.PERCENTUAL) : '', 'decimal', 9), 'Percentual', 'Obrigatório. Percentual do preço, somando todas as parcelas desta parte (ex.: 30 ou 12,5).');
        const tirar = J.botao('Tirar', 'Tira esta parte da condição.', 'botao-pequeno', () => { tr.remove(); somar(); });
        tirar.setAttribute('aria-label', 'Tirar a parte ' + n);
        const tr = linha(...[tipo, qtd, comeco, pc, tirar].map((el, i) => { const td = Util.el('td', i > 0 && i < 4 ? 'numero' : null); td.append(el); return td; }));
        tr.partes = { tipo, qtd, comeco, pc };
        linhas.append(tr);
        somar();
        return tipo;
      }
      function somar() {
        const total = Math.round([...linhas.children].reduce((s, tr) => s + (J.decimal(tr.partes.pc.value) || 0), 0) * 1e4) / 1e4;
        const falta = Math.round((100 - total) * 1e4) / 1e4;
        soma.textContent = 'Soma: ' + perc(total, 4) + (falta > 0 ? ' · faltam ' + perc(falta, 4) : falta < 0 ? ' · passou ' + perc(-falta, 4) : ' · fecha com o preço');
      }
      linhas.addEventListener('input', somar);
      const mais = J.botao('+ Incluir parte', 'Inclui mais uma parte na condição (entrada, mensais, chaves…).', 'botao-contorno', () => adicionar().focus());
      corpo.append(rolagem, soma, mais);
      const observacao = J.campo(corpo, 'Observação', 'Anotação interna sobre a condição. Não sai na impressão para o cliente.', areaTexto('condicao-observacao', obs, 400), 'janela-campo');
      const primeira = (partes.length ? partes : [{ TIPO: 'ENTRADA', QTD_PARCELAS: 1, PERCENTUAL: null, PRIMEIRO_MES: 0 }]).map((p) => adicionar(p))[0];

      const salvar = J.umaVez(estado, async () => {
        const itens = [];
        for (const tr of linhas.children) {
          const p = tr.partes;
          const qtd = J.inteiro(p.qtd.value);
          const comeco = J.inteiro(p.comeco.value) ?? 0;
          const pc = J.decimal(p.pc.value);
          if (!qtd) { await avisar('Informe a quantidade de parcelas, de 1 a 480.', p.qtd); return; }
          if (Number.isNaN(comeco)) { await avisar('Começa: informe só o número de meses (0 = no ato).', p.comeco); return; }
          if (!pc || pc < 0) { await avisar('Informe o percentual da parte, maior que zero.', p.pc); return; }
          itens.push({ tipo: p.tipo.value, qtd, percentual: pc, primeiroMes: comeco });
        }
        if (!itens.length) { await avisar('Informe pelo menos uma parte da condição de pagamento.', mais); return; }
        if (!(await Mensagens.confirmar('Gravar?', 'Confirma a condição de pagamento ' + deQuem + '?', 'Gravar'))) return;
        const r = await Api.post(marcar(t, 'condicao'), { idUnidade: unidade ? unidade.ID_UNIDADE : null, itens, observacao: observacao.value });
        if (!(await Mensagens.tratar(r))) return;
        await Mensagens.concluido(r.mensagem);
        fechar(true);
      });
      return { botoes: [J.botao('Gravar', 'Grava a condição inteira. Pede confirmação antes.', 'botao-principal', salvar)], foco: primeira };
    });
  }

  // ---------- A condição em reais ----------
  function quadroPlano(partes) {
    const { rolagem, corpo } = quadro('tabela-precos', [['Parte'], ['Começa'], ['Parcelas', 1], ['Valor da parcela', 1], ['% do preço', 1], ['Total', 1]]);
    for (const p of partes) {
      const valor = Util.el('td', 'numero', Util.moeda(p.QTD_PARCELAS === 1 ? p.VALOR_TOTAL : p.VALOR_PARCELA));
      if (p.QTD_PARCELAS > 1 && p.VALOR_ULTIMA !== p.VALOR_PARCELA) valor.append(Util.el('div', 'subtitulo', 'última: ' + Util.moeda(p.VALOR_ULTIMA)));
      corpo.append(linha(Util.el('td', 'forte', p.TIPO_NOME), Util.el('td', null, inicio(p.PRIMEIRO_MES)), Util.el('td', 'numero', String(p.QTD_PARCELAS)), valor,
        Util.el('td', 'numero', perc(p.PERCENTUAL, 4)), Util.el('td', 'numero', Util.moeda(p.VALOR_TOTAL))));
    }
    return rolagem;
  }
  async function plano(idTabela, unidade) {
    const r = await Api.get(URL_TABELAS + '/' + idTabela + '/planos', { idUnidade: unidade.ID_UNIDADE });
    if (!(await Mensagens.tratar(r))) return;
    const partes = r.dados || [];
    if (!partes.length) { await Mensagens.alerta('Esta tabela ainda não tem condição de pagamento.', 'ATENCAO'); return; }
    const janela = Util.el('dialog', 'janela janela-imob');
    janela.id = 'janela-plano';
    janela.setAttribute('aria-labelledby', 'janela-plano-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, unidade.NOME + ': ' + reais(partes[0].PRECO));
    h2.id = 'janela-plano-titulo';
    topo.append(h2);
    const fechar = () => { janela.close(); janela.remove(); };
    const ok = J.botao('Fechar', 'Fecha a janela (Esc).', 'botao-principal', fechar);
    const barra = Util.el('div', 'janela-botoes');
    barra.append(ok);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    janela.append(topo, Util.el('p', 'suave', (partes[0].CONDICAO_PROPRIA ? 'Condição própria desta unidade.' : 'Condição da obra.') + ' Valores sem os reajustes futuros.'), quadroPlano(partes), barra);
    document.body.append(janela);
    janela.showModal();
    ok.focus();
  }

  return { URL_TABELAS, mes, reais, perc, variacao, inicio, origem, etiqueta, textoPlano, linha, entrada, marcar, nova, dados, condicao, quadroPlano, plano };
})();
