/* =============================================================================
   SistemaCMJ - js/fin/notas-fiscais.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 13/12/2026 (P44b / P46)
   Descrição : Tela Financeiro › Notas fiscais recebidas (FIN_NOTAS_FISCAIS), a
               "Relação das Notas Fiscais Recebidas no Período" do Access, que a
               Renata manda ao contador: filtros empresa (ou Todas), obra/centro
               (ou Todas da empresa) e período pela data do movimento (abre no
               mês anterior); total do período; lista separada por obra, com o
               total de cada obra (o "Total Empresa" do Access); a linha do
               sistema abre o lançamento. A busca só esconde linhas.
               Saídas (imprimir, PDF, Excel, e-mail) pelo js/saidas.js.
               Regras e permissão em FIN_Nota_Fiscal_Listar.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  const iso = (d) => d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  const celula = (classe, texto) => Util.el('td', classe, texto);
  let alvos = [];
  let linhas = [];
  let carregado = null;
  let migradoAte = '';

  // ------------------------------------------------------------- período
  function porMes() {
    const m = $('mes').value;
    if (!m) return;
    const a = Number(m.substring(0, 4)), n = Number(m.substring(5, 7));
    $('de').value = iso(new Date(a, n - 1, 1));
    $('ate').value = iso(new Date(a, n, 0));
  }
  function acertarMes() {
    const de = $('de').value, ate = $('ate').value;
    const ultimo = ate ? iso(new Date(Number(ate.substring(0, 4)), Number(ate.substring(5, 7)), 0)) : '';
    $('mes').value = de && ate && de.substring(0, 7) === ate.substring(0, 7) && de.endsWith('-01') && ate === ultimo ? de.substring(0, 7) : '';
  }
  const hoje = new Date();
  $('mes').value = iso(new Date(hoje.getFullYear(), hoje.getMonth() - 1, 1)).substring(0, 7);
  porMes();

  // ------------------------------------------------------------- empresas e obras
  function encherCentros() {
    const idEmp = $('empresa').value;
    const atual = $('centro').value;
    $('centro').replaceChildren(new Option('Todas', ''));
    for (const a of alvos.filter((x) => !idEmp || String(x.ID_EMPRESA) === idEmp)) {
      $('centro').append(new Option(a.CENTRO + (idEmp ? '' : ' – ' + a.EMPRESA) + (a.ATIVO ? '' : ' (encerrado)'), a.ID_CENTRO_CUSTO));
    }
    $('centro').value = [...$('centro').options].some((o) => o.value === atual) ? atual : '';
  }
  const rAlvos = await Api.get('/api/fin/notas-fiscais/alvos');
  if (await Mensagens.tratar(rAlvos)) {
    alvos = rAlvos.dados || [];
    const empresas = new Map();
    for (const a of alvos) empresas.set(String(a.ID_EMPRESA), a.EMPRESA);
    for (const [id, nome] of [...empresas].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'))) $('empresa').append(new Option(nome, id));
    encherCentros();
  }

  // ------------------------------------------------------------- busca
  let pedidoAtual = 0;
  async function carregar() {
    if (!$('de').value || !$('ate').value) {
      await Mensagens.alerta('Informe o período (De e Até).', 'ATENCAO', { foco: $('de').value ? $('ate') : $('de') });
      return;
    }
    const q = { idEmpresa: $('empresa').value, idCentro: $('centro').value, de: $('de').value, ate: $('ate').value };
    const pedido = ++pedidoAtual;
    $('botao-mostrar').disabled = true;
    const r = await Api.get('/api/fin/notas-fiscais', q);
    if (pedido !== pedidoAtual) return;
    $('botao-mostrar').disabled = false;
    if (!(await Mensagens.tratar(r, { foco: $('de') }))) return;
    linhas = r.dados || [];
    const sel = (id) => $(id).selectedOptions[0]?.textContent || '';
    const alvo = q.idCentro ? sel('centro') : (q.idEmpresa ? sel('empresa') : 'Todas as empresas');
    carregado = { ...q, alvo };
    desenhar();
  }

  // ------------------------------------------------------------- desenho
  const totalDe = (lista) => Math.round(lista.reduce((s, l) => s + Number(l.VALOR_EXATO ?? l.VALOR ?? 0), 0) * 100) / 100;

  function visiveis() {
    const termo = semAcento($('busca').value.trim());
    return termo
      ? linhas.filter((l) => [l.PARCEIRO, l.NOTA_FISCAL, l.MOVIMENTO].some((x) => semAcento(String(x ?? '')).includes(termo)))
      : linhas;
  }

  function porObra(lista) {
    const mapa = new Map();
    for (const l of lista) {
      if (!mapa.has(l.CENTRO)) mapa.set(l.CENTRO, { centro: l.CENTRO, empresa: l.EMPRESA, linhas: [] });
      mapa.get(l.CENTRO).linhas.push(l);
    }
    return [...mapa.values()];
  }

  function desenhar() {
    $('quadro').hidden = false;
    $('valor-total').textContent = 'R$ ' + Util.moeda(totalDe(linhas));
    $('qtd-total').textContent = linhas.length + ' linha(s)';
    const temAccess = linhas.some((l) => l.ORIGEM === 'ACCESS');
    $('aviso-migrado').hidden = !temAccess;
    $('aviso-migrado').textContent = temAccess
      ? 'As linhas com nº de movimento do Access vêm da migração, iguais ao relatório "Notas Fiscais Periodo" do Access; as do sistema abrem o lançamento.'
      : '';
    const corpo = $('linhas');
    corpo.replaceChildren();
    const lista = visiveis();
    const obras = porObra(lista);
    const variasObras = obras.length > 1;
    for (const o of obras) {
      if (variasObras) {
        const tg = Util.el('tr', 'linha-grupo');
        const td = celula('forte', o.centro + ' – ' + o.empresa);
        td.colSpan = 6;
        tg.append(td);
        corpo.append(tg);
      }
      for (const l of o.linhas) {
        const tr = Util.el('tr', l.ID_LANCAMENTO ? 'clicavel' : '');
        const nf = celula(null, l.NOTA_FISCAL || '');
        if (l.PARCELA) nf.append(Util.el('span', 'sub', 'parcela ' + l.PARCELA));
        tr.append(celula(null, l.MOVIMENTO || ''), celula('col-data', Util.data(l.DT_MOVIMENTO)), celula('col-data', Util.data(l.DT_VENCIMENTO)),
          nf, celula(null, l.PARCEIRO || ''), celula('numero', Util.moeda(l.VALOR)));
        if (l.ID_LANCAMENTO) {
          tr.dataset.dica = 'Abre o lançamento.';
          tr.addEventListener('click', () => { location.href = '/fin/lancamento.html?tipo=P&id=' + encodeURIComponent(l.ID_LANCAMENTO); });
        }
        corpo.append(tr);
      }
      const tt = Util.el('tr', 'linha-total-grupo');
      const rot = celula('forte', variasObras ? 'Total da obra' : 'Total');
      rot.colSpan = 5;
      tt.append(rot, celula('numero forte', Util.moeda(totalDe(o.linhas))));
      corpo.append(tt);
    }
    if (!lista.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', linhas.length ? 'Nenhuma linha com essa busca.' : 'Nenhuma nota fiscal recebida no período.');
      td.colSpan = 6;
      tr.append(td);
      corpo.append(tr);
    }
    $('contagem').textContent = lista.length === linhas.length ? linhas.length + ' linha(s)' : lista.length + ' de ' + linhas.length + ' linha(s) (busca)';
    $('legenda').textContent = carregado ? carregado.alvo + ' · ' + Util.data(carregado.de + 'T00:00:00') + ' a ' + Util.data(carregado.ate + 'T00:00:00') : '';
  }

  // ------------------------------------------------------------- saídas (P42)
  function modelo() {
    if (!carregado) { Mensagens.alerta('Clique em Mostrar antes.', 'ATENCAO', { foco: $('botao-mostrar') }); return null; }
    const periodo = Util.data(carregado.de + 'T00:00:00') + ' a ' + Util.data(carregado.ate + 'T00:00:00');
    const filtros = [{ rotulo: 'Empresa/obra', valor: carregado.alvo }, { rotulo: 'Período (data do movimento)', valor: periodo }];
    if ($('busca').value.trim()) filtros.push({ rotulo: 'Busca', valor: $('busca').value.trim() });
    const lista = visiveis();
    const obras = porObra(lista);
    const saida = [];
    for (const o of obras) {
      if (obras.length > 1) saida.push({ valores: [o.centro + ' – ' + o.empresa, null, null, null, null, totalDe(o.linhas)], subtotal: true });
      for (const l of o.linhas) {
        saida.push([l.MOVIMENTO, Util.dataIso(l.DT_MOVIMENTO), Util.dataIso(l.DT_VENCIMENTO), (l.NOTA_FISCAL || '') + (l.PARCELA ? ' (' + l.PARCELA + ')' : ''),
          l.PARCEIRO, l.VALOR]);
      }
    }
    return {
      titulo: 'Relação das notas fiscais recebidas', subtitulo: carregado.alvo + ' · ' + periodo,
      arquivo: 'Notas_fiscais_' + (carregado.alvo || 'empresas') + '_' + carregado.de.substring(0, 7), orientacao: 'RETRATO',
      filtros, quadros: [{ rotulo: 'Total no período', valor: totalDe(lista), tipo: 'moeda' }, { rotulo: 'Linhas', valor: lista.length, tipo: 'numero' }],
      total: true,
      colunas: [{ titulo: 'Movto.', tipo: 'centro', largura: 10 }, { titulo: 'Data movto.', tipo: 'data', largura: 11 },
        { titulo: 'Vencimento', tipo: 'data', largura: 11 }, { titulo: 'Nota fiscal', tipo: 'texto', largura: 14 },
        { titulo: 'Parceiro', tipo: 'texto', largura: 40 }, { titulo: 'Valor da NF', tipo: 'moeda', largura: 14 }],
      linhas: saida
    };
  }
  Saidas.ligar($('botao-saidas'), acoes, modelo);

  // ------------------------------------------------------------- eventos
  $('empresa').addEventListener('change', encherCentros);
  $('mes').addEventListener('change', porMes);
  $('de').addEventListener('change', acertarMes);
  $('ate').addEventListener('change', acertarMes);
  $('busca').addEventListener('input', Util.atrasar(desenhar));
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
});
