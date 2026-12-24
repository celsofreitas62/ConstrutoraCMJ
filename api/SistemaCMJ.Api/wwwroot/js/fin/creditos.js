/* =============================================================================
   SistemaCMJ - js/fin/creditos.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 24/12/2026 (P09c, desenho aprovado pelo Celso)
   Descrição : Tela Financeiro › Créditos de clientes (FIN_CREDITO, FIN-0018): o
               que os clientes pagaram a mais, quanto já foi usado e o saldo.
               Usar abre a janela de js/fin/credito.js; Usos mostra em que
               parcelas foi abatido, com Desfazer (estorno da baixa do uso).
               O crédito nasce ao receber (ficha, extrato ou boleto).
               Regras em FIN_Credito_Listar, _Uso_Listar e _Usar.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const fichaUrl = (id, aba) => '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(id) + '&voltar=' + encodeURIComponent('/fin/creditos.html') + (aba ? '#' + aba : '');
  const origem = (x) => 'Lançamento nº ' + x.ID_LANCAMENTO_ORIGEM + ', parcela ' + x.PARCELA_ORIGEM + '/' + x.QTD_PARCELAS_ORIGEM;
  let creditos = [];

  // ------------------------------------------------------------- busca
  let pedidoAtual = 0;
  async function carregar() {
    const pedido = ++pedidoAtual;
    const r = await Api.get('/api/fin/creditos', { situacao: $('situacao').value });
    if (pedido !== pedidoAtual) return;
    if (!(await Mensagens.tratar(r))) return;
    creditos = r.dados || [];
    const atual = $('empresa').value;
    const empresas = new Map(creditos.map((x) => [String(x.ID_EMPRESA), x.EMPRESA]));
    $('empresa').replaceChildren(new Option('Todas', ''));
    for (const [v, n] of empresas) $('empresa').append(new Option(n, v));
    $('empresa').value = empresas.has(atual) ? atual : '';
    desenhar();
  }

  function visiveis() {
    const termo = semAcento($('busca').value.trim());
    return creditos.filter((x) => (!$('empresa').value || String(x.ID_EMPRESA) === $('empresa').value)
      && (!termo || semAcento([x.CLIENTE, x.CPF_CNPJ, x.EMPRESA, x.CENTRO, x.HISTORICO_ORIGEM, 'nº ' + x.ID_CREDITO, origem(x), Util.moeda(x.VALOR), Util.moeda(x.SALDO)].join(' ')).includes(termo)));
  }

  // ------------------------------------------------------------- desenho
  function botao(texto, dica, acao, principal) {
    const b = Util.el('button', 'botao botao-pequeno' + (principal ? ' botao-principal' : ''), texto);
    b.type = 'button';
    b.dataset.dica = dica;
    b.addEventListener('click', acao);
    return b;
  }
  function duasLinhas(texto, sub) {
    const td = Util.el('td');
    td.append(Util.el('div', null, texto));
    if (sub) td.append(Util.el('span', 'sub', sub));
    return td;
  }
  function linha(x) {
    const tr = Util.el('tr', x.SITUACAO === 'ESTORNADO' ? 'linha-estornada' : null);
    tr.dataset.id = x.ID_CREDITO;
    const veio = Util.el('td');
    const a = Util.el('a', null, origem(x));
    a.href = fichaUrl(x.ID_LANCAMENTO_ORIGEM, 'baixas');
    a.dataset.dica = 'Abre a conta em que o cliente pagou a mais.';
    veio.append(a, Util.el('span', 'sub', [Util.data(x.DT_CREDITO), x.CONTA, x.HISTORICO_ORIGEM].filter(Boolean).join(' · ')));
    const grupo = Util.el('div', 'acoes-linha');
    if (x.PODE_USAR) grupo.append(botao('Usar', 'Abate este crédito de uma parcela em aberto do cliente, na mesma empresa.', async () => { if (await Credito.usar({ creditos: [x] })) carregar(); }, true));
    grupo.append(botao('Usos', 'Mostra em que parcelas este crédito foi usado, com o botão para desfazer.', () => usos(x)));
    const tdAcoes = Util.el('td', 'col-acoes');
    tdAcoes.append(grupo);
    tr.append(duasLinhas(x.CLIENTE, 'crédito nº ' + x.ID_CREDITO + (x.SITUACAO === 'ESTORNADO' ? ', estornado' : '')), duasLinhas(x.EMPRESA, x.CENTRO), veio,
      Util.el('td', 'numero', Util.moeda(x.VALOR)), Util.el('td', 'numero', Number(x.USADO) ? Util.moeda(x.USADO) : ''), Util.el('td', 'numero forte', Util.moeda(x.SALDO)), tdAcoes);
    return tr;
  }
  function desenhar() {
    const lista = visiveis();
    const corpo = $('linhas');
    corpo.replaceChildren(...lista.map(linha));
    if (!lista.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', creditos.length ? 'Nenhum crédito com esses filtros.' : $('situacao').value === 'COM_SALDO' ? 'Nenhum cliente com crédito para usar.' : 'Nenhum crédito nesta situação.');
      td.colSpan = 7;
      tr.append(td);
      corpo.append(tr);
    }
    const qtd = creditos.length ? Number(creditos[0].QTD_TOTAL) : 0;
    $('contagem').textContent = (lista.length === 1 ? '1 crédito' : lista.length + ' créditos') + (qtd > creditos.length ? ' (os ' + creditos.length + ' primeiros de ' + qtd + ')' : '');
    $('total').textContent = lista.length ? 'Saldo: ' + Util.moeda(Credito.soma(lista)) : '';
  }

  // ------------------------------------------------------------- usos de um crédito
  async function usos(x) {
    const r = await Api.get('/api/fin/creditos/' + x.ID_CREDITO + '/usos');
    if (!(await Mensagens.tratar(r))) return;
    const lista = r.dados || [];
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-credito';
    janela.id = 'janela-usos';
    janela.setAttribute('aria-labelledby', 'usos-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, 'Usos do crédito nº ' + x.ID_CREDITO);
    h2.id = 'usos-titulo';
    topo.append(h2);
    const texto = Util.el('p', 'janela-texto', x.CLIENTE + ': pagou ' + Util.moeda(x.VALOR) + ' a mais em ' + Util.data(x.DT_CREDITO) + ', saldo ' + Util.moeda(x.SALDO) + '.');
    const fechar = () => { janela.close(); janela.remove(); };
    const rolagem = Util.el('div', 'rolagem');
    const tabela = Util.el('table', 'tabela');
    const cab = Util.el('tr');
    for (const [t, cl] of [['Data'], ['Parcela que recebeu'], ['Valor', 'numero'], ['Situação'], ['']]) { const th = Util.el('th', cl || null, t); th.scope = 'col'; cab.append(th); }
    const thead = Util.el('thead');
    thead.append(cab);
    const corpo = Util.el('tbody');
    for (const u of lista) {
      const tr = Util.el('tr', u.SITUACAO === 'DESFEITO' ? 'linha-estornada' : null);
      const onde = Util.el('td');
      const a = Util.el('a', null, 'Lançamento nº ' + u.ID_LANCAMENTO + ', parcela ' + u.NUMERO + '/' + u.QTD_PARCELAS);
      a.href = fichaUrl(u.ID_LANCAMENTO, 'baixas');
      onde.append(a, Util.el('span', 'sub', ['vence ' + Util.data(u.DT_VENCIMENTO), u.HISTORICO].filter(Boolean).join(' · ')));
      const acao = Util.el('td', 'col-acoes');
      if (u.PODE_DESFAZER) acao.append(botao('Desfazer', 'Estorna este uso, com o motivo: a parcela reabre e o valor volta para o crédito.', async () => {
        if (await Baixa.estornar({ idBaixa: u.ID_BAIXA, descricao: 'uso do crédito nº ' + x.ID_CREDITO + ', ' + Util.moeda(u.VALOR) + ', na parcela ' + u.NUMERO + '/' + u.QTD_PARCELAS + ' do lançamento nº ' + u.ID_LANCAMENTO })) { fechar(); carregar(); }
      }));
      tr.append(Util.el('td', null, Util.data(u.DT_USO)), onde, Util.el('td', 'numero', Util.moeda(u.VALOR)),
        duasLinhas(u.SITUACAO === 'DESFEITO' ? 'Desfeito' : 'Usado', u.SITUACAO === 'DESFEITO' ? Util.dataHora(u.DT_DESFEITO) + ', ' + u.USUARIO_DESFEITO : u.USUARIO_CRIACAO), acao);
      corpo.append(tr);
    }
    if (!lista.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Este crédito ainda não foi usado.');
      td.colSpan = 5;
      tr.append(td);
      corpo.append(tr);
    }
    tabela.append(thead, corpo);
    rolagem.append(tabela);
    const barra = Util.el('div', 'janela-botoes');
    const ok = Util.el('button', 'botao', 'Fechar');
    ok.type = 'button';
    ok.dataset.dica = 'Fecha a janela (Esc).';
    ok.addEventListener('click', fechar);
    barra.append(ok);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    janela.append(topo, texto, rolagem, barra);
    document.body.append(janela);
    janela.showModal();
    ok.focus();
  }

  // ------------------------------------------------------------- saídas e eventos
  Saidas.ligar($('botao-saidas'), acoes, () => {
    const texto = (id) => $(id).selectedOptions[0].textContent;
    const filtros = [{ rotulo: 'Situação', valor: texto('situacao') }];
    if ($('empresa').value) filtros.push({ rotulo: 'Empresa', valor: texto('empresa') });
    if ($('busca').value.trim()) filtros.push({ rotulo: 'Procurar', valor: $('busca').value.trim() });
    return {
      titulo: 'Créditos de clientes', subtitulo: texto('situacao'), arquivo: 'Creditos_de_clientes', orientacao: 'PAISAGEM', filtros,
      colunas: [{ titulo: 'Crédito', tipo: 'texto', largura: 9 }, { titulo: 'Data', tipo: 'data', largura: 11 }, { titulo: 'Cliente', tipo: 'texto', largura: 34 }, { titulo: 'Empresa', tipo: 'texto', largura: 20 },
        { titulo: 'Obra', tipo: 'texto', largura: 20 }, { titulo: 'De onde veio', tipo: 'texto', largura: 32 }, { titulo: 'Pago a mais', tipo: 'moeda', largura: 13 }, { titulo: 'Usado', tipo: 'moeda', largura: 13 }, { titulo: 'Saldo', tipo: 'moeda', largura: 13 }],
      linhas: visiveis().map((x) => ['nº ' + x.ID_CREDITO, Util.dataIso(x.DT_CREDITO), x.CLIENTE, x.EMPRESA, x.CENTRO, origem(x), x.VALOR, x.USADO, x.SALDO])
    };
  });
  $('situacao').addEventListener('change', carregar);
  $('empresa').addEventListener('change', desenhar);
  $('busca').addEventListener('input', Util.atrasar(desenhar));
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
  await carregar();
});
