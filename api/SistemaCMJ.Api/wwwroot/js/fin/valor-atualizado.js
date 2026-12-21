/* =============================================================================
   SistemaCMJ - js/fin/valor-atualizado.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 13/12/2026 (P44e / P41)
   Descrição : Valor atualizado das parcelas de um lançamento a receber (aberta
               pelo botão "Valor atualizado" da ficha): data do cálculo, multa
               e juros (dos parâmetros, alteráveis só para o cálculo), "corrigir
               a partir de" e "só as vencidas"; quadro com saldo, correção,
               multa + juros e total; uma linha por parcela com o índice, os
               meses e o fator. Só simulação. Saídas (PDF para o advogado,
               Excel, e-mail) pelo js/saidas.js, na permissão de Contas a
               receber. Regras em FIN_Valor_Atualizado_Listar.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const celula = (classe, texto) => Util.el('td', classe, texto);
  const id = parseInt(Util.parametro('id') || '0', 10) || 0;
  const hoje = new Date();
  $('data').value = hoje.getFullYear() + '-' + String(hoje.getMonth() + 1).padStart(2, '0') + '-' + String(hoje.getDate()).padStart(2, '0');
  const mesAno = (d) => (d ? String(d).substring(5, 7) + '/' + String(d).substring(0, 4) : '');
  const soma = (campo) => Math.round(linhas.reduce((s, l) => s + Number(l[campo] || 0), 0) * 100) / 100;
  let linhas = [];
  let usado = null;

  if (id) {
    const voltar = Util.parametro('voltar');   // R1: a ficha guarda para onde volta
    $('link-voltar').href = '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(id) + (voltar ? '&voltar=' + encodeURIComponent(voltar) : '');
    $('link-voltar').addEventListener('click', (e) => { e.preventDefault(); location.href = $('link-voltar').href; });
  }

  async function calcular(primeira) {
    if (!id) return;
    if (!$('data').value) { await Mensagens.alerta('Informe a data do cálculo.', 'ATENCAO', { foco: $('data') }); return; }
    const q = { data: $('data').value, soVencidas: $('so-vencidas').checked };
    if (!primeira && $('multa').value !== '') q.multa = $('multa').value;
    if (!primeira && $('juros').value !== '') q.juros = $('juros').value;
    if ($('mes-partida').value) q.mesPartida = $('mes-partida').value + '-01';
    $('botao-calcular').disabled = true;
    const r = await Api.get('/api/fin/lancamentos/' + encodeURIComponent(id) + '/valor-atualizado', q);
    $('botao-calcular').disabled = false;
    if (!(await Mensagens.tratar(r, { foco: $('data') }))) return;
    linhas = r.dados || [];
    usado = { ...q };
    if (linhas.length) {
      const l = linhas[0];
      $('multa').value = Number(l.MULTA_PERC);
      $('juros').value = Number(l.JUROS_MES_PERC);
      usado.multa = Number(l.MULTA_PERC);
      usado.juros = Number(l.JUROS_MES_PERC);
      $('subtitulo').textContent = [l.CLIENTE, l.HISTORICO, l.CENTRO].filter(Boolean).join(' · ');
    } else if (primeira) {
      $('subtitulo').textContent = 'Lançamento a receber nº ' + id;
    }
    desenhar();
  }

  function desenhar() {
    $('quadro').hidden = false;
    $('q-saldo').textContent = 'R$ ' + Util.moeda(soma('SALDO'));
    $('q-correcao').textContent = 'R$ ' + Util.moeda(soma('CORRECAO'));
    $('q-encargos').textContent = 'R$ ' + Util.moeda(soma('MULTA') + soma('JUROS'));
    $('q-total').textContent = 'R$ ' + Util.moeda(soma('TOTAL'));
    const avisos = [...new Set(linhas.map((l) => l.OBS).filter(Boolean))];
    $('aviso-indice').hidden = !avisos.length;
    $('aviso-indice').textContent = avisos.length
      ? avisos.join(' ') + ' Cadastre os números-índice que faltam em Cadastros › Índices, ou use "Corrigir a partir de".'
      : '';
    const corpo = $('linhas');
    corpo.replaceChildren();
    for (const l of linhas) {
      const tr = Util.el('tr');
      const parc = celula(null, (l.QTD_PARCELAS > 1 ? l.NUMERO + '/' + l.QTD_PARCELAS : String(l.NUMERO)) + (l.TIPO_PARCELA ? ' ' + l.TIPO_PARCELA : ''));
      if (!l.SOFRE_REAJUSTE) parc.append(Util.el('span', 'sub', 'fora do reajuste automático'));
      const corr = celula(null, Number(l.FATOR) === 1 ? 'sem correção' : l.INDICE + ' ' + mesAno(l.MES_PARTIDA) + ' → ' + mesAno(l.MES_DESTINO));
      corr.append(Util.el('span', 'sub', 'fator ' + Number(l.FATOR).toLocaleString('pt-BR', { minimumFractionDigits: 8 }) + ' · partida: ' + l.PARTIDA_POR));
      tr.append(parc, celula('col-data', Util.data(l.DT_VENCIMENTO)), celula('numero', Util.moeda(l.SALDO)), corr,
        celula('numero', Util.moeda(l.SALDO_CORRIGIDO)), celula('numero', String(l.DIAS_ATRASO)), celula('numero', Util.moeda(l.MULTA)),
        celula('numero', Util.moeda(l.JUROS)), celula('numero forte', Util.moeda(l.TOTAL)));
      corpo.append(tr);
    }
    if (!linhas.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', $('so-vencidas').checked ? 'Nenhuma parcela vencida em aberto nesta data.' : 'Nenhuma parcela em aberto.');
      td.colSpan = 9;
      tr.append(td);
      corpo.append(tr);
    }
    $('contagem').textContent = linhas.length + ' parcela(s)';
    $('legenda').textContent = usado ? 'Calculado em ' + Util.data(usado.data + 'T00:00:00') + ' · multa ' + Util.moeda(usado.multa ?? 0) + '% · juros ' + Util.moeda(usado.juros ?? 0) + '% ao mês' : '';
  }

  function modelo() {
    if (!usado) { Mensagens.alerta('Clique em Calcular antes.', 'ATENCAO', { foco: $('botao-calcular') }); return null; }
    const l0 = linhas[0] || {};
    const filtros = [
      { rotulo: 'Cliente', valor: l0.CLIENTE || '' }, { rotulo: 'Lançamento', valor: (l0.HISTORICO || '') + ' (nº ' + id + ')' },
      { rotulo: 'Data do cálculo', valor: Util.data(usado.data + 'T00:00:00') },
      { rotulo: 'Encargos', valor: 'multa ' + Util.moeda(usado.multa ?? 0) + '%; juros ' + Util.moeda(usado.juros ?? 0) + '% ao mês, simples, pro rata dia, desde o vencimento' },
      { rotulo: 'Parcelas', valor: usado.soVencidas ? 'só as vencidas' : 'todas em aberto' }];
    if (usado.mesPartida) filtros.push({ rotulo: 'Corrigido a partir de', valor: mesAno(usado.mesPartida) });
    return {
      titulo: 'Valor atualizado das parcelas', subtitulo: (l0.CLIENTE || '') + ' · ' + (l0.CENTRO || ''),
      arquivo: 'Valor_atualizado_' + id + '_' + usado.data, orientacao: 'PAISAGEM', filtros, total: true,
      quadros: [{ rotulo: 'Saldo das parcelas', valor: soma('SALDO'), tipo: 'moeda' }, { rotulo: 'Correção', valor: soma('CORRECAO'), tipo: 'moeda' },
        { rotulo: 'Multa + juros', valor: soma('MULTA') + soma('JUROS'), tipo: 'moeda' }, { rotulo: 'Total atualizado', valor: soma('TOTAL'), tipo: 'moeda' }],
      colunas: [{ titulo: 'Parcela', tipo: 'texto', largura: 14 }, { titulo: 'Vencimento', tipo: 'data', largura: 10 }, { titulo: 'Saldo', tipo: 'moeda', largura: 13 },
        { titulo: 'Correção (índice, meses e fator)', tipo: 'texto', largura: 26 }, { titulo: 'Saldo corrigido', tipo: 'moeda', largura: 13 },
        { titulo: 'Dias', tipo: 'numero', largura: 6, somar: false }, { titulo: 'Multa', tipo: 'moeda', largura: 11 }, { titulo: 'Juros', tipo: 'moeda', largura: 12 },
        { titulo: 'Total', tipo: 'moeda', largura: 14 }],
      linhas: linhas.map((l) => [(l.QTD_PARCELAS > 1 ? l.NUMERO + '/' + l.QTD_PARCELAS : String(l.NUMERO)) + (l.TIPO_PARCELA ? ' ' + l.TIPO_PARCELA : ''),
        Util.dataIso(l.DT_VENCIMENTO), l.SALDO,
        Number(l.FATOR) === 1 ? 'sem correção' : l.INDICE + ' ' + mesAno(l.MES_PARTIDA) + ' a ' + mesAno(l.MES_DESTINO) + ', fator ' + Number(l.FATOR).toLocaleString('pt-BR', { minimumFractionDigits: 8 }),
        l.SALDO_CORRIGIDO, l.DIAS_ATRASO, l.MULTA, l.JUROS, l.TOTAL])
    };
  }
  Saidas.ligar($('botao-saidas'), acoes, modelo);

  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); calcular(false); });
  if (id) await calcular(true);
});
