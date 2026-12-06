/* =============================================================================
   SistemaCMJ - js/fin/livro-caixa.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 06/12/2026 (P33b4-1)
   Descrição : Financeiro › Livro caixa contábil (FIN_LIVRO_CAIXA), pedido da
               Renata (P33b). Aba Livro: empresa e período (padrão: mês
               anterior), linhas com o saldo da empresa (ou da conta, com uma
               conta escolhida), saldo anterior e totais de cada empresa pelo
               resumo (fonte única), busca e "ocultar estornados" só escondem
               linhas (os saldos contam tudo), planilha .xlsx (EXPORTAR) e
               Imprimir (A4 deitado, sempre claro). Regras e permissão em
               FIN_Livro_*; o modo (INTEGRADOS ou REAL) vem do parâmetro
               FIN_LIVRO_MODO e só é mostrado.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { sessao, acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  const iso = (d) => d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  const MODOS = {
    INTEGRADOS: 'Modo INTEGRADOS (como o Access): só entram os lançamentos integrados à contabilidade, das contas e centros contábeis.',
    REAL: 'Modo REAL: entra tudo o que passou nas contas da empresa (o saldo bate com o saldo do sistema).'
  };
  let linhas = [];
  let resumo = [];
  let carregado = null; // filtros da última busca { idEmpresa, de, ate }

  $('botao-planilha').hidden = !acoes.has('EXPORTAR');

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

  // ------------------------------------------------------------- listas
  function encherEmpresas() {
    const atual = $('empresa').value;
    const nomes = new Map([...$('empresa').options].filter((o) => o.value).map((o) => [o.value, o.text]));
    for (const r of resumo) if (r.NIVEL === 'EMPRESA') nomes.set(String(r.ID_EMPRESA), r.EMPRESA);
    $('empresa').replaceChildren(new Option('Todas', ''));
    for (const [id, nome] of [...nomes].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'))) $('empresa').append(new Option(nome, id));
    $('empresa').value = atual;
  }
  function encherContas() {
    const atual = $('conta').value;
    const varias = new Set(resumo.filter((r) => r.NIVEL === 'EMPRESA').map((r) => r.ID_EMPRESA)).size > 1;
    const contas = new Map();
    for (const r of resumo) {
      if (r.NIVEL !== 'CONTA') continue;
      const id = String(r.ID_CONTA);
      if (!contas.has(id)) contas.set(id, (r.CONTA || '(saldo da empresa)') + (varias ? ' – ' + r.EMPRESA : ''));
    }
    $('conta').replaceChildren(new Option('Todas', ''));
    for (const [id, nome] of [...contas].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'))) $('conta').append(new Option(nome, id));
    $('conta').value = contas.has(atual) ? atual : '';
  }

  // ------------------------------------------------------------- busca
  async function carregar() {
    if (!$('de').value || !$('ate').value) {
      await Mensagens.alerta('Informe o período (De e Até).', 'ATENCAO', { foco: $('de').value ? $('ate') : $('de') });
      return;
    }
    const q = { idEmpresa: $('empresa').value || '', de: $('de').value, ate: $('ate').value };
    $('botao-mostrar').disabled = true;
    const [rL, rR] = await Promise.all([Api.get('/api/fin/livro-caixa', q), Api.get('/api/fin/livro-caixa/resumo', q)]);
    $('botao-mostrar').disabled = false;
    if (!(await Mensagens.tratar(rL, { foco: $('de') })) || !(await Mensagens.tratar(rR, { foco: $('de') }))) return;
    linhas = rL.dados || [];
    resumo = rR.dados || [];
    carregado = q;
    encherEmpresas();
    encherContas();
    const modo = (resumo[0] || linhas[0] || {}).MODO || '';
    $('aviso-modo').textContent = MODOS[modo] || '';
    $('aviso-modo').hidden = !MODOS[modo];
    $('legenda-modo').textContent = modo ? 'Modo ' + modo : '';
    desenhar();
  }

  // ------------------------------------------------------------- desenho
  const celula = (classe, texto) => Util.el('td', classe, texto);
  function linhaGrupo(texto, valor, classe) {
    const tr = Util.el('tr', classe);
    const td = celula('forte', texto);
    td.colSpan = 7;
    tr.append(td, celula('numero forte', valor === null ? '' : Util.moeda(valor)));
    return tr;
  }

  function desenhar() {
    const idConta = $('conta').value;
    const termo = semAcento($('busca').value.trim());
    const ocultar = $('ocultar-estornados').checked;
    const corpo = $('linhas');
    corpo.replaceChildren();
    $('titulo-saldo').textContent = idConta ? 'Saldo da conta' : 'Saldo da empresa';

    const empresas = resumo.filter((r) => r.NIVEL === 'EMPRESA').sort((a, b) => String(a.EMPRESA).localeCompare(String(b.EMPRESA), 'pt-BR'));
    // empresa com linha e sem resumo (não deveria acontecer): entra também
    for (const l of linhas) if (!empresas.some((e) => e.ID_EMPRESA === l.ID_EMPRESA)) empresas.push({ ID_EMPRESA: l.ID_EMPRESA, EMPRESA: l.EMPRESA });

    let mostradas = 0, entradas = 0, saidas = 0;
    for (const emp of empresas) {
      const base = idConta ? resumo.find((r) => r.NIVEL === 'CONTA' && r.ID_EMPRESA === emp.ID_EMPRESA && String(r.ID_CONTA) === idConta) : emp;
      if (idConta && !base) continue;
      const doGrupo = linhas.filter((l) => l.ID_EMPRESA === emp.ID_EMPRESA && (!idConta || String(l.ID_CONTA) === idConta));
      const visiveis = doGrupo.filter((l) => (!ocultar || !l.ESTORNADO)
        && (!termo || semAcento(l.HISTORICO).includes(termo) || semAcento(l.DOCUMENTO).includes(termo) || semAcento(l.PARCEIRO).includes(termo)));

      corpo.append(linhaGrupo(emp.EMPRESA + (idConta ? ' – ' + (base.CONTA || '') : '') + ' · saldo anterior em ' + Util.data(carregado.de + 'T00:00:00'),
        base.SALDO_ANTERIOR ?? 0, 'linha-grupo'));

      for (const l of visiveis) {
        const tr = Util.el('tr', (l.ESTORNADO ? 'linha-estornada ' : '') + (l.ORIGEM === 'ABERTURA' ? 'linha-saldo ' : '') + (l.CONTA_SALDO === false || l.CONTA_SALDO === 0 ? 'linha-fora-saldo' : ''));
        const doc = celula(null, l.DOCUMENTO || '');
        if (l.PARCELA) doc.append(Util.el('span', 'sub', 'Parcela ' + l.PARCELA));
        const hist = Util.el('td');
        if (l.ID_LANCAMENTO && /^[PR]$/.test(l.TIPO_LANCAMENTO || '')) {
          const a = Util.el('a', null, l.HISTORICO || '(sem histórico)');
          a.href = '/fin/lancamento.html?tipo=' + l.TIPO_LANCAMENTO + '&id=' + encodeURIComponent(l.ID_LANCAMENTO);
          a.dataset.dica = 'Abre o lançamento.';
          hist.append(a);
        } else {
          hist.append(Util.el('span', null, l.ORIGEM === 'ABERTURA' ? 'Saldo de abertura' + (l.HISTORICO ? ' – ' + l.HISTORICO : '') : (l.HISTORICO || '')));
        }
        const extra = [l.PLANO, l.CENTRO, l.OUTRA_CONTA ? '↔ ' + l.OUTRA_CONTA : ''].filter(Boolean).join(' · ');
        if (extra) hist.append(Util.el('span', 'sub', extra));
        if (l.ESTORNADO) hist.append(Util.el('span', 'sub', 'Estornado (o estorno anula esta linha)'));
        if (l.ORIGEM === 'ABERTURA') hist.append(Util.el('span', 'sub', 'Valor do saldo de abertura: ' + Util.moeda(l.VALOR)));
        if (l.CONTA_SALDO === false || l.CONTA_SALDO === 0) hist.append(Util.el('span', 'sub', 'Antes do saldo de abertura: não conta no saldo'));
        const conta = celula(null, l.CONTA || '');
        tr.append(celula('col-data', Util.data(l.DATA)), conta, doc, celula(null, l.PARCEIRO || ''), hist,
          celula('numero', Number(l.ENTRADA) ? Util.moeda(l.ENTRADA) : ''), celula('numero', Number(l.SAIDA) ? Util.moeda(l.SAIDA) : ''),
          celula('numero', Util.moeda(idConta ? l.SALDO_CONTA : l.SALDO_EMPRESA)));
        corpo.append(tr);
        mostradas++;
        if (l.ORIGEM !== 'ABERTURA' && l.CONTA_SALDO !== false && l.CONTA_SALDO !== 0) { entradas += Number(l.ENTRADA || 0); saidas += Number(l.SAIDA || 0); }
      }
      if (!visiveis.length) {
        const tr = Util.el('tr');
        const td = celula('vazio', doGrupo.length ? 'Nenhuma linha com esses filtros.' : 'Nenhum movimento no período.');
        td.colSpan = 8;
        tr.append(td);
        corpo.append(tr);
      }
      const total = Util.el('tr', 'linha-total');
      const rot = celula('forte', 'Total ' + (idConta ? 'da conta' : 'da empresa') + ' no período' + (base.ABERTURA ? ' (inclui saldo de abertura de ' + Util.moeda(base.ABERTURA) + ')' : ''));
      rot.colSpan = 5;
      total.append(rot, celula('numero forte', Util.moeda(base.ENTRADAS)), celula('numero forte', Util.moeda(base.SAIDAS)), celula('numero forte', Util.moeda(base.SALDO_FINAL)));
      corpo.append(total);
    }
    if (!empresas.length || !corpo.children.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', 'Nenhum movimento no livro caixa neste período.');
      td.colSpan = 8;
      tr.append(td);
      corpo.append(tr);
    }
    const filtrado = termo || ocultar;
    $('contagem').textContent = (mostradas === 1 ? '1 linha' : mostradas + ' linhas')
      + (filtrado ? ' mostradas (entradas ' + Util.moeda(entradas) + ', saídas ' + Util.moeda(saidas) + '); os totais e saldos contam todas as linhas' : '');
    const geral = resumo.find((r) => r.NIVEL === 'GERAL');
    $('livro-resumo').replaceChildren();
    if (geral && !idConta) {
      $('livro-resumo').append(Util.el('strong', null, 'Todas as empresas:'), Util.el('span', null, 'Saldo anterior ' + Util.moeda(geral.SALDO_ANTERIOR)),
        Util.el('span', null, 'Entradas ' + Util.moeda(geral.ENTRADAS)), Util.el('span', null, 'Saídas ' + Util.moeda(geral.SAIDAS)),
        Util.el('strong', Number(geral.SALDO_FINAL) < 0 ? 'valor-negativo' : null, 'Saldo final ' + Util.moeda(geral.SALDO_FINAL)));
    }
    $('livro-resumo').hidden = !$('livro-resumo').children.length;
  }

  // ------------------------------------------------------------- planilha
  $('botao-planilha').addEventListener('click', async () => {
    if (!carregado) { await carregar(); if (!carregado) return; }
    const botao = $('botao-planilha');
    botao.disabled = true;
    let resposta = null;
    try {
      const q = new URLSearchParams({ idEmpresa: $('empresa').value || '', de: $('de').value, ate: $('ate').value });
      resposta = await fetch('/api/fin/livro-caixa/planilha?' + q.toString(), { credentials: 'same-origin', headers: { 'X-CMJ': '1', 'X-Tela': document.body.dataset.tela || '' } });
    } catch { resposta = null; }
    botao.disabled = false;
    const tipo = resposta ? (resposta.headers.get('Content-Type') || '') : '';
    if (!resposta || !resposta.ok || tipo.includes('application/json')) {
      let json = null;
      try { json = resposta ? await resposta.json() : null; } catch { /* sem JSON */ }
      await Mensagens.tratar(json || { sucesso: false, tipo: 'ERRO', mensagem: 'Não foi possível baixar a planilha.' });
      return;
    }
    const disp = resposta.headers.get('Content-Disposition') || '';
    const m = /filename\*=UTF-8''([^;]+)/i.exec(disp) || /filename="?([^";]+)"?/i.exec(disp);
    const nome = m ? decodeURIComponent(m[1]) : 'Livro_caixa_' + $('de').value + '_' + $('ate').value + (tipo.includes('zip') ? '.zip' : '.xlsx');
    const url = URL.createObjectURL(await resposta.blob());
    const link = Util.el('a');
    link.href = url;
    link.download = nome;
    document.body.append(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 60000);
    Mensagens.sucesso(tipo.includes('zip') ? 'Planilhas baixadas (um arquivo por empresa, num .zip).' : 'Planilha baixada.');
  });

  // ------------------------------------------------------------- imprimir
  $('botao-imprimir').addEventListener('click', async () => {
    if (!carregado) { await Mensagens.alerta('Clique em Mostrar antes de imprimir.', 'ATENCAO', { foco: $('botao-mostrar') }); return; }
    const partes = [
      'Empresa: ' + (($('empresa').selectedOptions[0] || {}).text || 'Todas'),
      'Período: ' + Util.data(carregado.de + 'T00:00:00') + ' a ' + Util.data(carregado.ate + 'T00:00:00')
    ];
    if ($('conta').value) partes.push('Conta: ' + $('conta').selectedOptions[0].text);
    if ($('busca').value.trim()) partes.push('Busca: "' + $('busca').value.trim() + '"');
    if ($('ocultar-estornados').checked) partes.push('sem estornados');
    if ($('legenda-modo').textContent) partes.push($('legenda-modo').textContent);
    $('impressao-filtros').textContent = partes.join(' · ');
    $('impressao-emissao').textContent = 'Emitido em ' + Util.dataHora(new Date()) + ' por ' + ((sessao && (sessao.nome || sessao.login)) || '') + ' · Livro caixa contábil (FIN_LIVRO_CAIXA)';
    window.print();
  });

  // ------------------------------------------------------------- eventos
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
  $('mes').addEventListener('change', () => { porMes(); carregar(); });
  for (const id of ['de', 'ate']) $(id).addEventListener('change', acertarMes);
  $('empresa').addEventListener('change', carregar);
  $('conta').addEventListener('change', desenhar);
  $('ocultar-estornados').addEventListener('change', desenhar);
  $('busca').addEventListener('input', Util.atrasar(desenhar));

  await carregar();
});
