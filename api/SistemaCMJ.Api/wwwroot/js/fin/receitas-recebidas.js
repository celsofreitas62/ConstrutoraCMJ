/* =============================================================================
   SistemaCMJ - js/fin/receitas-recebidas.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 19/12/2026 (R16 da Renata, M4c)
   Descrição : Tela Financeiro › Receitas recebidas (FIN_RECEITAS_RECEBIDAS,
               FIN-0014): a planilha mensal que a Renata manda ao fiscal do
               contador (regime de caixa). Filtros empresa (ou Todas) e mês
               (abre no mês anterior); quadro com parcelas, juros e multa e
               total; lista separada por empresa (nome, CNPJ e regime), uma
               linha por cliente, com o total de cada empresa. A busca só
               esconde linhas. Saídas (imprimir, PDF, Excel, e-mail) pelo
               js/saidas.js e o botão "Excel por empresa" (um arquivo por
               empresa). Regras e permissão em FIN_Receitas_Recebidas_Listar.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const celula = (classe, texto) => Util.el('td', classe, texto);
  const REGIMES = { RET: 'RET', LUCRO_PRESUMIDO: 'Lucro Presumido', LUCRO_REAL: 'Lucro Real', SIMPLES: 'Simples Nacional' };
  const MESES = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
  let linhas = [];
  let carregado = null;

  const hoje = new Date();
  const anterior = new Date(hoje.getFullYear(), hoje.getMonth() - 1, 1);
  $('mes').value = anterior.getFullYear() + '-' + String(anterior.getMonth() + 1).padStart(2, '0');

  // ------------------------------------------------------------- empresas
  const rEmp = await Api.get('/api/fin/receitas-recebidas/empresas');
  if (await Mensagens.tratar(rEmp)) {
    const empresas = new Map();
    for (const a of rEmp.dados || []) empresas.set(String(a.ID_EMPRESA), a.EMPRESA);
    for (const [id, nome] of [...empresas].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'))) $('empresa').append(new Option(nome, id));
  }

  // ------------------------------------------------------------- busca
  let pedidoAtual = 0;
  async function carregar() {
    if (!$('mes').value) {
      await Mensagens.alerta('Informe o mês.', 'ATENCAO', { foco: $('mes') });
      return;
    }
    const ano = Number($('mes').value.substring(0, 4)), mes = Number($('mes').value.substring(5, 7));
    const q = { idEmpresa: $('empresa').value, ano, mes };
    const pedido = ++pedidoAtual;
    $('botao-mostrar').disabled = true;
    const r = await Api.get('/api/fin/receitas-recebidas', q);
    if (pedido !== pedidoAtual) return;
    $('botao-mostrar').disabled = false;
    if (!(await Mensagens.tratar(r, { foco: $('mes') }))) return;
    linhas = r.dados || [];
    const alvo = q.idEmpresa ? ($('empresa').selectedOptions[0]?.textContent || '') : 'Todas as empresas';
    carregado = { ...q, alvo, rotuloMes: MESES[mes - 1] + ' de ' + ano, chaveMes: $('mes').value };
    desenhar();
  }

  // ------------------------------------------------------------- desenho
  const soma = (lista, campo) => Math.round(lista.reduce((s, l) => s + Number(l[campo] ?? 0), 0) * 100) / 100;
  const regime = (r) => REGIMES[r] || (r ? r : 'regime não informado');
  const cnpj = (c) => (c && c.length === 14 ? c.replace(/^(..)(...)(...)(....)(..)$/, '$1.$2.$3/$4-$5') : (c || ''));
  const documento = (d) => (d && d.length === 11 ? d.replace(/^(...)(...)(...)(..)$/, '$1.$2.$3-$4') : cnpj(d));
  const cabecalhoEmpresa = (e) => e.empresa + (e.cnpj ? ' – CNPJ ' + cnpj(e.cnpj) : '') + ' – ' + regime(e.regime);

  function visiveis() {
    const termo = semAcento($('busca').value.trim());
    return termo ? linhas.filter((l) => [l.CLIENTE, l.CPF_CNPJ, documento(l.CPF_CNPJ)].some((x) => semAcento(String(x ?? '')).includes(termo))) : linhas;
  }

  function porEmpresa(lista) {
    const mapa = new Map();
    for (const l of lista) {
      if (!mapa.has(l.ID_EMPRESA)) mapa.set(l.ID_EMPRESA, { id: l.ID_EMPRESA, empresa: l.EMPRESA, cnpj: l.CNPJ, regime: l.REGIME_TRIBUTARIO, linhas: [] });
      mapa.get(l.ID_EMPRESA).linhas.push(l);
    }
    return [...mapa.values()];
  }

  function desenhar() {
    $('quadro').hidden = false;
    $('valor-parcelas').textContent = 'R$ ' + Util.moeda(soma(linhas, 'VALOR_PARCELAS'));
    $('valor-juros').textContent = 'R$ ' + Util.moeda(soma(linhas, 'JUROS_MULTA'));
    $('valor-total').textContent = 'R$ ' + Util.moeda(soma(linhas, 'TOTAL'));
    $('qtd-total').textContent = linhas.length + ' cliente(s)';
    const corpo = $('linhas');
    corpo.replaceChildren();
    const lista = visiveis();
    const empresas = porEmpresa(lista);
    const varias = empresas.length > 1 || !carregado.idEmpresa;
    for (const e of empresas) {
      if (varias) {
        const tg = Util.el('tr', 'linha-grupo');
        const td = celula('forte', cabecalhoEmpresa(e));
        td.colSpan = 6;
        tg.append(td);
        corpo.append(tg);
      }
      for (const l of e.linhas) {
        const tr = Util.el('tr');
        tr.append(celula(null, l.CLIENTE || ''), celula(null, documento(l.CPF_CNPJ)), celula('numero', String(l.QTD_PARCELAS ?? '')),
          celula('numero', Util.moeda(l.VALOR_PARCELAS)), celula('numero', Util.moeda(l.JUROS_MULTA)), celula('numero', Util.moeda(l.TOTAL)));
        corpo.append(tr);
      }
      const tt = Util.el('tr', 'linha-total-grupo');
      const rot = celula('forte', varias ? 'Total da empresa' : 'Total');
      rot.colSpan = 3;
      tt.append(rot, celula('numero forte', Util.moeda(soma(e.linhas, 'VALOR_PARCELAS'))), celula('numero forte', Util.moeda(soma(e.linhas, 'JUROS_MULTA'))),
        celula('numero forte', Util.moeda(soma(e.linhas, 'TOTAL'))));
      corpo.append(tt);
    }
    if (!lista.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', linhas.length ? 'Nenhum cliente com essa busca.' : 'Nenhuma receita recebida no mês.');
      td.colSpan = 6;
      tr.append(td);
      corpo.append(tr);
    }
    $('contagem').textContent = lista.length === linhas.length ? linhas.length + ' cliente(s)' : lista.length + ' de ' + linhas.length + ' cliente(s) (busca)';
    $('legenda').textContent = carregado.alvo + ' · ' + carregado.rotuloMes;
    $('botao-excel-empresas').hidden = !acoes.has('EXPORTAR');
  }

  // ------------------------------------------------------------- saídas (P42)
  const COLUNAS = [{ titulo: 'Cliente', tipo: 'texto', largura: 42 }, { titulo: 'CPF/CNPJ', tipo: 'texto', largura: 19 },
    { titulo: 'Parcelas', tipo: 'numero', largura: 9 }, { titulo: 'Valor das parcelas', tipo: 'moeda', largura: 16 },
    { titulo: 'Juros e multa', tipo: 'moeda', largura: 14 }, { titulo: 'Total recebido', tipo: 'moeda', largura: 16 }];

  function montarModelo(empresas, alvo, titulo2) {
    const lista = empresas.flatMap((e) => e.linhas);
    const saida = [];
    for (const e of empresas) {
      if (empresas.length > 1) saida.push({ valores: [cabecalhoEmpresa(e), null, null, soma(e.linhas, 'VALOR_PARCELAS'), soma(e.linhas, 'JUROS_MULTA'), soma(e.linhas, 'TOTAL')], subtotal: true });
      for (const l of e.linhas) saida.push([l.CLIENTE, documento(l.CPF_CNPJ), l.QTD_PARCELAS, l.VALOR_PARCELAS, l.JUROS_MULTA, l.TOTAL]);
    }
    const filtros = [{ rotulo: 'Empresa', valor: titulo2 }, { rotulo: 'Mês (data do pagamento)', valor: carregado.rotuloMes }];
    if (empresas.length === 1) filtros.push({ rotulo: 'Regime tributário', valor: regime(empresas[0].regime) });
    if ($('busca').value.trim()) filtros.push({ rotulo: 'Busca', valor: $('busca').value.trim() });
    return {
      titulo: 'Receitas recebidas no mês', subtitulo: titulo2 + ' · ' + carregado.rotuloMes,
      arquivo: 'Receitas_recebidas_' + (alvo || 'empresas') + '_' + carregado.chaveMes, orientacao: 'RETRATO',
      filtros,
      quadros: [{ rotulo: 'Parcelas quitadas', valor: soma(lista, 'VALOR_PARCELAS'), tipo: 'moeda' },
        { rotulo: 'Juros e multa', valor: soma(lista, 'JUROS_MULTA'), tipo: 'moeda' },
        { rotulo: 'Total recebido', valor: soma(lista, 'TOTAL'), tipo: 'moeda' }],
      total: true,
      colunas: COLUNAS.map((c, i) => (i >= 3 ? { ...c, somar: true } : c)),
      linhas: saida
    };
  }

  function modelo() {
    if (!carregado) { Mensagens.alerta('Clique em Mostrar antes.', 'ATENCAO', { foco: $('botao-mostrar') }); return null; }
    const empresas = porEmpresa(visiveis());
    const titulo2 = empresas.length === 1 ? cabecalhoEmpresa(empresas[0]) : carregado.alvo;
    return montarModelo(empresas, empresas.length === 1 ? empresas[0].empresa : carregado.alvo, titulo2);
  }
  Saidas.ligar($('botao-saidas'), acoes, modelo);

  async function excelPorEmpresa() {
    if (!carregado) { await Mensagens.alerta('Clique em Mostrar antes.', 'ATENCAO', { foco: $('botao-mostrar') }); return; }
    const empresas = porEmpresa(linhas);
    if (!empresas.length) { await Mensagens.alerta('Nenhuma receita recebida no mês.', 'ATENCAO'); return; }
    const botao = $('botao-excel-empresas');
    const texto = botao.textContent;
    botao.disabled = true;
    try {
      let n = 0;
      for (const e of empresas) {
        botao.textContent = 'Gerando ' + (++n) + ' de ' + empresas.length + '…';
        if (!(await Saidas.baixar(montarModelo([e], e.empresa, cabecalhoEmpresa(e)), 'XLSX'))) return;
      }
    } finally {
      botao.disabled = false;
      botao.textContent = texto;
    }
  }

  // ------------------------------------------------------------- eventos
  $('botao-excel-empresas').addEventListener('click', excelPorEmpresa);
  $('busca').addEventListener('input', Util.atrasar(() => { if (carregado) desenhar(); }));
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
});
