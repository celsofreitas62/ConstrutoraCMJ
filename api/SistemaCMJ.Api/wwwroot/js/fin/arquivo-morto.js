/* =============================================================================
   SistemaCMJ - js/fin/arquivo-morto.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 21/12/2026 (AM-a, versão 3.6)
   Descrição : Tela Financeiro › Arquivo morto (FIN_ARQUIVO_MORTO): lançamentos
               antigos do Access, só consulta. Filtros, busca, ordem, páginas e
               totais são feitos no banco (FIN_Arquivo_Morto_Listar); as opções
               das listas vêm do próprio arquivo. Clicar na linha mostra todos
               os campos. O menu Saídas (AM-b) leva todas as linhas dos filtros
               da última busca: Excel com todos os campos, até o parâmetro
               FIN_ARQ_MORTO_MAX_EXPORTAR; PDF e impressão com as colunas da
               tela, até SAIDA_PDF_MAX_LINHAS; e-mail com um dos dois.
               Retornar ao movimento: AM-c.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const NOME_DATA = { MOVIMENTO: 'Data', VENCIMENTO: 'Vencimento', PAGAMENTO: 'Pagamento' };
  const CAMPO_DATA = { MOVIMENTO: 'DT_MOVIMENTO', VENCIMENTO: 'DT_VENCIMENTO', PAGAMENTO: 'DT_PAGAMENTO' };
  let obras = [];
  let planos = [];
  let usado = null;       // filtros da última busca (a página seguinte e as saídas usam estes, não os da tela)
  let descricao = [];     // os mesmos filtros em texto, para o cabeçalho das saídas
  let totalLinhas = 0;    // linhas da última busca, somando todas as páginas
  let pagina = 1;
  let pedidoAtual = 0;

  // ------------------------------------------------------------- listas dos filtros
  const ordenar = (lista) => [...new Set(lista)].filter(Boolean).sort((a, b) => a.localeCompare(b, 'pt-BR'));
  function encher(select, primeira, opcoes) {
    const atual = select.value;
    select.replaceChildren(new Option(primeira, ''), ...opcoes.map((o) => (Array.isArray(o) ? new Option(o[1], o[0]) : new Option(o, o))));
    select.value = [...select.options].some((o) => o.value === atual) ? atual : '';
  }
  function encherObras() {
    const emp = $('empresa').value;
    encher($('obra'), 'Todas', ordenar(obras.filter((o) => !emp || o.VALOR1 === emp).map((o) => o.VALOR2)));
  }
  // A conta do plano guarda a posição dela na lista: o mesmo nome existe em mais de um grupo.
  function encherContasDoPlano() {
    const grupo = $('plano1').value;
    encher($('plano3'), 'Todas', planos.map((p, i) => [String(i), p]).filter(([, p]) => p.VALOR3 && (!grupo || p.VALOR1 === grupo))
      .map(([i, p]) => [i, (grupo ? '' : p.VALOR1 + ' › ') + (p.VALOR2 ? p.VALOR2 + ' › ' : '') + p.VALOR3]));
  }
  const rFiltros = await Api.get('/api/fin/arquivo-morto/filtros');
  if (await Mensagens.tratar(rFiltros)) {
    const dados = rFiltros.dados || [];
    obras = dados.filter((d) => d.TIPO === 'OBRA');
    planos = dados.filter((d) => d.TIPO === 'PLANO');
    encher($('empresa'), 'Todas', ordenar(obras.map((o) => o.VALOR1)));
    encher($('conta'), 'Todas', ordenar(dados.filter((d) => d.TIPO === 'CONTA').map((d) => d.VALOR1)));
    encher($('plano1'), 'Todos', ordenar(planos.map((p) => p.VALOR1)));
    encherObras();
    encherContasDoPlano();
  }

  // ------------------------------------------------------------- busca
  async function lerFiltros() {
    const valores = {};
    for (const id of ['valor-de', 'valor-ate']) {
      const texto = $(id).value.trim();
      const n = Util.lerMoeda(texto);
      if (Number.isNaN(n)) { await Mensagens.alerta('Valor inválido. Digite, por exemplo, 1.500,00.', 'ATENCAO', { foco: $(id) }); return null; }
      valores[id] = texto ? n : '';
    }
    const plano = $('plano3').value === '' ? null : planos[Number($('plano3').value)];
    return {
      campoData: $('campo-data').value, de: $('de').value, ate: $('ate').value, empresa: $('empresa').value, obra: $('obra').value,
      parceiro: $('parceiro').value.trim(), conta: $('conta').value,
      plano1: plano ? plano.VALOR1 : $('plano1').value, plano2: plano ? plano.VALOR2 : '', plano3: plano ? plano.VALOR3 : '',
      valorDe: valores['valor-de'], valorAte: valores['valor-ate'], busca: $('busca').value.trim(),
      resumos: $('resumos').value, ordem: $('ordem').value
    };
  }

  async function carregar(paginaPedida) {
    const pedido = ++pedidoAtual;
    const f = paginaPedida ? usado : await lerFiltros();
    if (!f) return;
    const texto = paginaPedida ? descricao : Saidas.filtrosDoForm($('filtros'));
    $('botao-mostrar').disabled = true;
    const r = await Api.get('/api/fin/arquivo-morto', { ...f, pagina: paginaPedida || 1 });
    if (pedido !== pedidoAtual) return;
    $('botao-mostrar').disabled = false;
    if (!(await Mensagens.tratar(r, { foco: $('de') }))) return;
    usado = f;
    descricao = texto;
    pagina = paginaPedida || 1;
    desenhar(r.dados || []);
  }

  // ------------------------------------------------------------- desenho
  function celula(classe, texto, sub) {
    const td = Util.el('td', classe, texto || '');
    if (sub) td.append(Util.el('span', 'sub', sub));
    return td;
  }
  const juntar = (...partes) => partes.filter(Boolean).join(' · ');
  const valor = (v) => (Number(v) ? Util.moeda(v) : '');

  function desenhar(linhas) {
    const t = linhas[0] || { TOTAL_LINHAS: 0, TOTAL_DEBITO: 0, TOTAL_CREDITO: 0, POR_PAGINA: 1 };
    const total = Number(t.TOTAL_LINHAS);
    totalLinhas = total;
    const paginas = Math.max(1, Math.ceil(total / Number(t.POR_PAGINA)));
    $('quadro').hidden = false;
    $('aviso-soma').hidden = total === 0;
    $('total-linhas').textContent = total.toLocaleString('pt-BR');
    $('total-debito').textContent = 'R$ ' + Util.moeda(t.TOTAL_DEBITO);
    $('total-credito').textContent = 'R$ ' + Util.moeda(t.TOTAL_CREDITO);
    $('coluna-data').textContent = NOME_DATA[usado.campoData];
    const corpo = $('linhas');
    corpo.replaceChildren();
    for (const l of linhas) {
      const tr = Util.el('tr', 'clicavel');
      tr.tabIndex = 0;
      tr.dataset.dica = 'Mostra todos os campos desta linha.';
      tr.append(
        celula('col-data', Util.data(l[CAMPO_DATA[usado.campoData]])),
        celula(null, l.EMPRESA, l.OBRA !== l.EMPRESA ? l.OBRA : ''),
        celula(null, l.PESSOA),
        celula(null, juntar(l.HISTORICO, l.COMPLEMENTO.trim()), juntar(l.DOCUMENTO && 'doc. ' + l.DOCUMENTO, l.NOTA_FISCAL && l.NOTA_FISCAL !== l.DOCUMENTO && 'NF ' + l.NOTA_FISCAL)),
        celula(null, l.PLANO3, [l.PLANO1, l.PLANO2].filter(Boolean).join(' › ')),
        celula(null, l.CONTA),
        celula('numero', valor(l.VALOR_DEBITO)), celula('numero', valor(l.VALOR_CREDITO)));
      tr.addEventListener('click', () => detalhar(l));
      tr.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); detalhar(l); } });
      corpo.append(tr);
    }
    if (!linhas.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', 'Nenhuma linha com esses filtros.');
      td.colSpan = 8;
      tr.append(td);
      corpo.append(tr);
    }
    const primeira = (pagina - 1) * Number(t.POR_PAGINA) + 1;
    $('contagem').textContent = total ? 'Linhas ' + primeira.toLocaleString('pt-BR') + ' a ' + (primeira + linhas.length - 1).toLocaleString('pt-BR') + ' de ' + total.toLocaleString('pt-BR') : '';
    $('paginacao').hidden = paginas <= 1;
    $('pagina-texto').textContent = 'Página ' + pagina.toLocaleString('pt-BR') + ' de ' + paginas.toLocaleString('pt-BR');
    $('pagina-anterior').disabled = pagina <= 1;
    $('pagina-proxima').disabled = pagina >= paginas;
  }

  // ------------------------------------------------------------- todos os campos da linha
  const ORIGEM = { ACCESS_MOVTO: 'Movimento de contas', ACCESS_ARQMORTO: 'Arquivo morto do Access' };
  function detalhar(l) {
    const campos = [
      ['Data do movimento', Util.data(l.DT_MOVIMENTO)], ['Vencimento', Util.data(l.DT_VENCIMENTO)], ['Pagamento', Util.data(l.DT_PAGAMENTO)],
      ['Empresa', l.EMPRESA], ['Obra', l.OBRA], ['Parceiro', l.PESSOA], ['Histórico', l.HISTORICO], ['Complemento', l.COMPLEMENTO.trim()],
      ['Documento', l.DOCUMENTO], ['Nota fiscal', l.NOTA_FISCAL], ['Imóvel', l.IMOVEL],
      ['Plano de contas', [l.PLANO1, l.PLANO2, l.PLANO3].filter(Boolean).join(' › ')], ['Conta', l.CONTA],
      ['Débito', valor(l.VALOR_DEBITO)], ['Crédito', valor(l.VALOR_CREDITO)],
      ['Confirmado', l.CONFIRMADO ? 'Sim' : 'Não'], ['Efetuado', l.EFETUADO ? 'Sim' : 'Não'], ['Observação', l.OBSERVACAO],
      ['Origem no Access', (ORIGEM[l.ORIGEM_ACCESS] || l.ORIGEM_ACCESS) + ', nº ' + l.CODIGO_ACCESS]
    ];
    const janela = Util.el('dialog', 'janela janela-larga');
    janela.id = 'janela-linha';
    janela.setAttribute('aria-labelledby', 'janela-linha-titulo');
    const topo = Util.el('div', 'janela-topo');
    const titulo = Util.el('h2', null, 'Linha do arquivo morto');
    titulo.id = 'janela-linha-titulo';
    topo.append(titulo);
    const corpo = Util.el('tbody');
    for (const [rotulo, v] of campos.filter((c) => c[1])) {
      const tr = Util.el('tr');
      const th = Util.el('th', null, rotulo);
      th.scope = 'row';
      tr.append(th, Util.el('td', null, v));
      corpo.append(tr);
    }
    const tabela = Util.el('table', 'tabela');
    tabela.append(corpo);
    const rolagem = Util.el('div', 'rolagem');
    rolagem.append(tabela);
    const barra = Util.el('div', 'janela-botoes');
    const fechar = Util.el('button', 'botao botao-principal', 'Fechar');
    fechar.type = 'button';
    fechar.dataset.dica = 'Fecha a janela (Esc).';
    fechar.addEventListener('click', () => janela.close());
    barra.append(fechar);
    janela.append(topo, rolagem, barra);
    janela.addEventListener('close', () => janela.remove());
    document.body.append(janela);
    janela.showModal();
    fechar.focus();
  }

  // ------------------------------------------------------------- menu Saídas
  // Excel: todos os campos do Access. PDF, impressão: as colunas da tela, que cabem na folha A4 deitada.
  const COLUNAS_EXCEL = [
    ['Data', 'data', 11, (l) => Util.dataIso(l.DT_MOVIMENTO)], ['Vencimento', 'data', 11, (l) => Util.dataIso(l.DT_VENCIMENTO)],
    ['Pagamento', 'data', 11, (l) => Util.dataIso(l.DT_PAGAMENTO)], ['Empresa', 'texto', 30, (l) => l.EMPRESA], ['Obra', 'texto', 30, (l) => l.OBRA],
    ['Parceiro', 'texto', 34, (l) => l.PESSOA], ['Histórico', 'texto', 18, (l) => l.HISTORICO], ['Complemento', 'texto', 34, (l) => l.COMPLEMENTO.trim()],
    ['Documento', 'texto', 14, (l) => l.DOCUMENTO], ['Nota fiscal', 'texto', 14, (l) => l.NOTA_FISCAL], ['Imóvel', 'texto', 22, (l) => l.IMOVEL],
    ['Grupo do plano', 'texto', 22, (l) => l.PLANO1], ['Subgrupo', 'texto', 22, (l) => l.PLANO2], ['Conta do plano', 'texto', 26, (l) => l.PLANO3],
    ['Conta', 'texto', 20, (l) => l.CONTA], ['Débito', 'moeda', 14, (l) => l.VALOR_DEBITO], ['Crédito', 'moeda', 14, (l) => l.VALOR_CREDITO],
    ['Observação', 'texto', 40, (l) => l.OBSERVACAO], ['Nº no Access', 'texto', 12, (l) => String(l.CODIGO_ACCESS)]
  ];
  const colunasPdf = (campoData) => [
    [NOME_DATA[campoData], 'data', 10, (l) => Util.dataIso(l[CAMPO_DATA[campoData]])],
    ['Empresa / obra', 'texto', 24, (l) => juntar(l.EMPRESA, l.OBRA !== l.EMPRESA && l.OBRA)],
    ['Parceiro', 'texto', 25, (l) => l.PESSOA],
    ['Histórico', 'texto', 34, (l) => juntar(l.HISTORICO, l.COMPLEMENTO.trim(), l.DOCUMENTO && 'doc. ' + l.DOCUMENTO,
      l.NOTA_FISCAL && l.NOTA_FISCAL !== l.DOCUMENTO && 'NF ' + l.NOTA_FISCAL)],
    ['Plano de contas', 'texto', 26, (l) => [l.PLANO1, l.PLANO2, l.PLANO3].filter(Boolean).join(' › ')],
    ['Conta', 'texto', 15, (l) => l.CONTA],
    ['Débito', 'moeda', 13, (l) => (Number(l.VALOR_DEBITO) ? l.VALOR_DEBITO : null)],   // zero em branco, como na tela
    ['Crédito', 'moeda', 13, (l) => (Number(l.VALOR_CREDITO) ? l.VALOR_CREDITO : null)]
  ];
  const TITULO = 'Arquivo morto';
  const SUBTITULO = 'Lançamentos antigos do Access. A soma das linhas não é custo nem saldo.';

  async function jaBuscou() {
    if (usado) return true;
    await Mensagens.alerta('Clique em Mostrar antes.', 'ATENCAO', { foco: $('botao-mostrar') });
    return false;
  }
  async function modelo(formato) {
    const f = usado;
    const filtros = descricao;
    const r = await Api.get('/api/fin/arquivo-morto', { ...f, tudo: true, formato });
    if (!(await Mensagens.tratar(r))) return null;
    const linhas = r.dados || [];
    if (!linhas.length) { await Mensagens.alerta('Nenhuma linha com esses filtros.'); return null; }
    const colunas = formato === 'PDF' ? colunasPdf(f.campoData) : COLUNAS_EXCEL;
    return {
      titulo: TITULO, subtitulo: SUBTITULO, arquivo: 'Arquivo_morto', orientacao: 'PAISAGEM', filtros,
      quadros: [{ rotulo: 'Linhas', valor: linhas.length, tipo: 'numero' }, { rotulo: 'Débitos', valor: linhas[0].TOTAL_DEBITO, tipo: 'moeda' },
        { rotulo: 'Créditos', valor: linhas[0].TOTAL_CREDITO, tipo: 'moeda' }],
      total: true, colunas: colunas.map(([titulo, tipo, largura]) => ({ titulo, tipo, largura })),
      linhas: linhas.map((l) => colunas.map((c) => c[3](l)))
    };
  }
  async function cabecalhoEmail() {
    if (!(await jaBuscou())) return null;
    if (!totalLinhas) { await Mensagens.alerta('Nenhuma linha com esses filtros.'); return null; }
    return { titulo: TITULO, subtitulo: '', filtros: descricao, quantidade: totalLinhas };
  }
  Saidas.ligar($('botao-saidas'), acoes, modelo, { antes: jaBuscou, cabecalho: cabecalhoEmail });

  // ------------------------------------------------------------- eventos
  $('empresa').addEventListener('change', encherObras);
  $('plano1').addEventListener('change', encherContasDoPlano);
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
  $('botao-limpar').addEventListener('click', () => { $('filtros').reset(); encherObras(); encherContasDoPlano(); $('de').focus(); });
  $('pagina-anterior').addEventListener('click', () => { if (pagina > 1) carregar(pagina - 1); });
  $('pagina-proxima').addEventListener('click', () => carregar(pagina + 1));
});
