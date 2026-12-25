/* =============================================================================
   SistemaCMJ - js/fin/lancamento.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 26/11/2026 (etapa 04f2b)
   Descrição : Ficha do lançamento das telas Contas a pagar (?tipo=P,
               FIN_PAGAR) e Contas a receber (?tipo=R, FIN_RECEBER): incluir,
               alterar, gerar parcelas, cancelar (com motivo), excluir
               (lixeira) e copiar (?copiar=ID abre um novo com os mesmos
               dados). Janela de avisos contra erro de digitação (P17):
               a gravação devolve PENDENTE com os avisos; o usuário marca
               "Estou ciente" e, na trava de datas, informa o motivo; a
               gravação é repetida com os avisos confirmados. Parceiro novo
               puxa conta do plano e centro de custo padrão (FIN_Lancamento_
               Padroes_Obter). Abas Parcelas, Baixas (consulta), Anexos e
               Histórico (componentes padrão). Regras de verdade ficam no
               FIN_Lancamento_Gravar.
               04f2c2: quadro de Pendências (js/fin/pendencias.js, P27) acima
               das abas, com atalho para o campo de cada pendência automática
               e a faixa vermelha quando alguma bloqueia a baixa.
               04f2d: ?idPessoa= já escolhe o parceiro (vem da aba Movimentação).
               04g3a: baixa pela aba Parcelas (botão Pagar/Receber em cada
               parcela em aberto e "Baixar marcadas"; janela js/fin/baixa.js),
               só com a ação BAIXAR, lançamento ativo e que não é previsão.
               04g3b: botão Estornar em cada baixa da aba Baixas (ação ESTORNAR;
               janela Baixa.estornar com data, motivo e prévia).
               P29c: botão Recibo em cada recebimento da aba Baixas (ação
               IMPRIMIR, EXPORTAR ou ENVIAR; janela js/fin/recibo.js).
               04h2: ?voltar=/ (vem da agenda da tela inicial): o Voltar, o
               Esc e o fim de uma exclusão devolvem à agenda, no mesmo ponto.
               R1 (21/12/2026, dúvida da Renata): botão Corrigir parceiro
               (js/fin/corrigir-parceiro.js) no lançamento com baixa, e o
               Voltar devolve à aba Movimentação do parceiro (?voltar=).
               R27b (23/12/2026): botão Dados de reajuste na aba Parcelas da conta a
               receber (js/fin/reajuste-dados.js), para quem aplica o reajuste
               (ação GERAR em FIN_REAJUSTE).
               R27c (23/12/2026): aviso no alto da ficha da venda com parcelas
               em aberto sem os dados de reajuste (QTD_SEM_REAJUSTE).
               B5a (23/12/2026): botão Boleto do site na aba Parcelas da conta a
               receber (js/fin/boleto-site.js), para quem emite boleto (ação
               INCLUIR em COBR_BOLETO; PODE_BOLETO_SITE), e a etiqueta "Boleto no site" na parcela.
               B5f (23/12/2026, P14): ícone do boleto do SisCMJ na parcela (js/cob/boleto-icone.js).
               P09b (24/12/2026): crédito do cliente (js/fin/credito.js): faixa com o
               crédito disponível, o gerado e o usado aqui, e o caminho para o
               lançamento de origem quando a ficha é a do próprio crédito.
               P40b (24/12/2026): botão Renegociar na aba Parcelas da conta a receber
               (js/fin/renegociacao.js, ação RENEGOCIAR) e faixa que liga a parcela
               antiga e as novas, com Desfazer. P40c: demonstrativo em PDF na faixa.
               P02g (12/12/2026, teste da Renata): campo Contabilidade
               (Integra / Só contábil / Não integra) e aviso de vencimento em
               sábado, domingo ou feriado bancário (GET /api/fin/lancamentos/
               vencimentos), com "Usar dd/mm" por parcela e "Ajustar todas".
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const idLancamento = parseInt(Util.parametro('id') || '0', 10) || null;
  const idCopiar = idLancamento ? null : (parseInt(Util.parametro('copiar') || '0', 10) || null);
  const tipo = (Util.parametro('tipo') || 'P').toUpperCase() === 'R' ? 'R' : 'P';
  const pagar = tipo === 'P';
  const item = pagar ? 'FIN_PAGAR' : 'FIN_RECEBER';
  // P50b-1: dia não útil tem um parâmetro para pagar e outro para receber
  const paramDiaUtil = pagar ? 'FIN_VENC_NAO_UTIL_PAGAR' : 'FIN_VENC_NAO_UTIL_RECEBER';
  document.getElementById('primeiroVencimento').closest('label').dataset.parametro += ' ' + paramDiaUtil;
  document.getElementById('botao-ajustar-venc').dataset.parametro = paramDiaUtil;
  // Endereço de volta: só caminhos do próprio sistema (começa com "/" e não com "//").
  const voltar = Util.parametro('voltar');
  const voltarValido = voltar && voltar.startsWith('/') && !voltar.startsWith('//') ? voltar : null;
  const lista = voltarValido || '/fin/lancamentos.html?tipo=' + tipo;
  const comVoltar = voltarValido ? '&voltar=' + encodeURIComponent(voltarValido) : '';
  const nomeTipo = pagar ? 'conta a pagar' : 'conta a receber';
  const rotuloParceiro = pagar ? 'Fornecedor' : 'Cliente';
  document.body.dataset.menu = 'fin/lancamentos.html?tipo=' + tipo;
  document.body.dataset.tela = 'fin/lancamentos.html?tipo=' + tipo;

  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  $('link-voltar').href = lista;
  $('link-voltar').textContent = '‹ Voltar para ' + (voltarValido ? (voltarValido === '/' || voltarValido === '/index.html' ? 'a agenda' : (voltarValido.startsWith('/cad/pessoa.html') ? 'a movimentação do parceiro' : 'a tela anterior')) : (pagar ? 'Contas a pagar' : 'Contas a receber'));
  $('rotulo-parceiro').textContent = rotuloParceiro + ' (parceiro) *';
  $('coluna-baixado').textContent = pagar ? 'Pago' : 'Recebido';

  let sujo = false;
  let podeEditar = idLancamento ? acoes.has('ALTERAR') : acoes.has('INCLUIR');
  let lanc = null;          // lançamento carregado (alteração)
  let parcelas = [];        // [{ id, vencimento, valor, idContaPrevista, contaPrevista, valorBaixado, saldo, situacao, travada }]
  let temBaixa = false;
  let podeBaixar = false;   // 04g3a: ação BAIXAR, lançamento ativo e que não é previsão
  let podeEstornar = false; // 04g3b: ação ESTORNAR e lançamento fora da lixeira
  const marcadas = new Set(); // ID_PARCELA marcados para "Baixar marcadas"
  let renegociadas = new Set(); // P40: ID_PARCELA encerradas por renegociação
  const carregadas = new Set();

  // ---------- Abas ----------
  const abas = [...document.querySelectorAll('.aba')];
  function abrirAba(aba) {
    for (const a of abas) {
      const ativa = a === aba;
      a.setAttribute('aria-selected', ativa ? 'true' : 'false');
      a.tabIndex = ativa ? 0 : -1;
      $(a.getAttribute('aria-controls')).hidden = !ativa;
    }
    if (aba.id === 'aba-historico' && !carregadas.has('historico')) carregarHistorico();
    if (aba.id === 'aba-anexos' && !carregadas.has('anexos')) carregarAnexos();
  }
  abas.forEach((a) => {
    a.addEventListener('click', () => abrirAba(a));
    a.addEventListener('keydown', (e) => {
      if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
      const visiveis = abas.filter((x) => !x.hidden);
      const pos = visiveis.indexOf(a);
      const prox = visiveis[(pos + (e.key === 'ArrowRight' ? 1 : visiveis.length - 1)) % visiveis.length];
      prox.focus();
      abrirAba(prox);
    });
  });

  // ---------- Escolhas com busca ----------
  const marcarSujo = () => { sujo = true; };
  const seletorPessoa = Seletor.criar($('seletor-pessoa'), {
    tipo: 'PESSOA', rotulo: rotuloParceiro,
    dica: 'Digite parte do nome, do nome fantasia ou o CPF/CNPJ e escolha na lista. Obrigatório. Ao escolher, o sistema sugere a conta do plano e o centro de custo padrão do parceiro (quando estiverem em branco).',
    aoMudar: (id) => { marcarSujo(); if (id) sugerirPadroes(id); }
  });
  const seletorCentro = Seletor.criar($('seletor-centro'), {
    tipo: 'CENTRO', rotulo: 'Centro de custo', aoMudar: marcarSujo,
    dica: 'Obra, escritório ou imóvel do lançamento. Obrigatório. A empresa do lançamento é a do centro de custo.'
  });
  const seletorPlano = Seletor.criar($('seletor-plano'), {
    tipo: 'PLANO', rotulo: 'Conta do plano', aoMudar: marcarSujo,
    dica: 'Conta do plano de contas (ex.: material de construção). Obrigatória. Digite parte do nome ou o número.'
  });
  const seletorHistorico = Seletor.criar($('seletor-historico'), {
    tipo: 'HISTORICO', rotulo: 'Histórico padrão',
    dica: 'Texto pronto para o histórico. Opcional. Ao escolher, preenche o campo Histórico se ele estiver vazio.',
    aoMudar: (id, h) => { marcarSujo(); if (h && !$('historico').value.trim()) $('historico').value = h.DESCRICAO; }
  });
  const seletores = [seletorPessoa, seletorCentro, seletorPlano, seletorHistorico];

  async function sugerirPadroes(idPessoa) {
    if (!podeEditar || (seletorPlano.valor() && seletorCentro.valor())) return;
    const r = await Api.get('/api/fin/lancamentos/padroes', { idPessoa, tipo });
    if (!r.sucesso || !r.dados) return;
    const d = r.dados;
    const usados = [];
    if (!seletorPlano.valor() && d.ID_PLANO_CONTA) { await seletorPlano.definir(d.ID_PLANO_CONTA); usados.push('conta do plano'); }
    if (!seletorCentro.valor() && d.ID_CENTRO_CUSTO) { await seletorCentro.definir(d.ID_CENTRO_CUSTO); usados.push('centro de custo'); }
    if (usados.length) Mensagens.sucesso('Preenchido pelo padrão do parceiro (ou pelo último lançamento dele): ' + usados.join(' e ') + '. Confira.');
  }

  // ---------- Parcelas ----------
  const hojeIso = () => {
    const d = new Date();
    return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  };
  function somarData(iso, intervalo, vezes) {
    const [a, m, d] = iso.split('-').map(Number);
    const passo = Number(intervalo.substring(1)) * vezes;
    if (intervalo[0] === 'D') {
      const dt = new Date(a, m - 1, d + passo);
      return dt.getFullYear() + '-' + String(dt.getMonth() + 1).padStart(2, '0') + '-' + String(dt.getDate()).padStart(2, '0');
    }
    const total = (m - 1) + passo;
    const ano = a + Math.floor(total / 12);
    const mes = (total % 12) + 1;
    const ultimo = new Date(ano, mes, 0).getDate();
    return ano + '-' + String(mes).padStart(2, '0') + '-' + String(Math.min(d, ultimo)).padStart(2, '0');
  }
  const centavos = (v) => Math.round(Number(v || 0) * 100);

  const baixavel = (p) => podeBaixar && !!p.id && Number(p.saldo) > 0 && (p.situacao === 'ABERTA' || p.situacao === 'PARCIAL');

  async function baixar(ids) {
    if (sujo) { await Mensagens.alerta('Há alterações na ficha que ainda não foram gravadas. Grave (ou descarte) antes de baixar.', 'ATENCAO'); return; }
    if (await Baixa.abrir({ parcelas: ids, acoes })) Util.recarregar(fichaUrl(idLancamento) + '#baixas');
  }

  function atualizarMarcadas() {
    const validas = parcelas.filter(baixavel).map((p) => p.id);
    for (const id of [...marcadas]) if (!validas.includes(id)) marcadas.delete(id);
    const botao = $('botao-baixar-marcadas');
    botao.textContent = 'Baixar marcadas' + (marcadas.size ? ' (' + marcadas.size + ')' : '');
    botao.disabled = !marcadas.size;
    const todas = $('marcar-todas');
    todas.checked = validas.length > 0 && marcadas.size === validas.length;
    todas.disabled = !validas.length;
  }

  // ---------- Vencimento em dia sem expediente bancário (P02g M3b) ----------
  const infoVenc = new Map();   // 'aaaa-mm-dd' -> { UTIL, REGRA, SUGERIDA, MOTIVO }
  let pedidoVenc = 0;
  const dataCurta = (iso) => iso ? iso.substring(8, 10) + '/' + iso.substring(5, 7) : '';
  const vencProblema = (p) => {
    const i = infoVenc.get(Util.dataIso(p.vencimento));
    return (!p.travada && i && !i.UTIL && i.REGRA !== 'MANTER' && i.SUGERIDA && i.SUGERIDA !== Util.dataIso(p.vencimento)) ? i : null;
  };
  async function conferirVencimentos() {
    const faltam = [...new Set(parcelas.map((p) => Util.dataIso(p.vencimento)).filter((d) => d && !infoVenc.has(d)))];
    if (faltam.length) {
      const meu = ++pedidoVenc;
      const r = await Api.get('/api/fin/lancamentos/vencimentos', { tipo, datas: faltam.join(',') });
      if (meu !== pedidoVenc || !r.sucesso || !Array.isArray(r.dados)) return;
      r.dados.forEach((d) => infoVenc.set(d.DATA, d));
      faltam.forEach((d) => { if (!infoVenc.has(d)) infoVenc.set(d, { UTIL: true }); });
      desenharParcelas();
      return;
    }
    const problemas = parcelas.filter((p) => vencProblema(p));
    $('faixa-venc').hidden = !problemas.length || !podeEditar;
    $('faixa-venc-texto').textContent = problemas.length === 1
      ? '1 parcela vence em dia sem expediente bancário.'
      : problemas.length + ' parcelas vencem em dia sem expediente bancário.';
  }
  $('botao-ajustar-venc').addEventListener('click', () => {
    let n = 0;
    parcelas.forEach((p) => { const i = vencProblema(p); if (i) { p.vencimento = i.SUGERIDA; n++; } });
    if (n) { sujo = true; desenharParcelas(); Mensagens.sucesso(n + (n === 1 ? ' vencimento ajustado' : ' vencimentos ajustados') + ' para dia útil. Confira e grave.'); }
  });

  function desenharParcelas() {
    const corpo = $('linhas-parcelas');
    corpo.replaceChildren();
    if (!parcelas.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Nenhuma parcela. Informe o valor total e clique em "Gerar parcelas" na aba Dados principais, ou em "+ Parcela".');
      td.colSpan = 10;
      tr.append(td);
      corpo.append(tr);
    }
    const ordem = parcelas.map((p, i) => i).sort((x, y) => String(parcelas[x].vencimento || '9').localeCompare(String(parcelas[y].vencimento || '9')));
    const numero = new Map(ordem.map((i, n) => [i, n + 1]));
    parcelas.forEach((p, i) => {
      const tr = Util.el('tr');
      const travada = !!p.travada || !podeEditar;
      const venc = Util.el('input');
      venc.type = 'date';
      venc.value = Util.dataIso(p.vencimento);
      venc.disabled = travada;
      venc.setAttribute('aria-label', 'Vencimento da parcela ' + numero.get(i));
      venc.dataset.dica = 'Vencimento da parcela. Obrigatório.' + (p.travada ? ' Parcela com baixa: não muda.' : '');
      venc.addEventListener('change', () => { p.vencimento = venc.value; sujo = true; desenharParcelas(); });
      const valor = Util.el('input');
      valor.inputMode = 'decimal';
      valor.value = p.valor === null || p.valor === undefined || p.valor === '' ? '' : Util.moeda(p.valor);
      valor.disabled = travada;
      valor.setAttribute('aria-label', 'Valor da parcela ' + numero.get(i));
      valor.dataset.dica = 'Valor da parcela. Obrigatório.' + (p.travada ? ' Parcela com baixa: não muda.' : '');
      valor.addEventListener('change', () => {
        const v = Util.lerMoeda(valor.value);
        p.valor = isNaN(v) ? valor.value : v;
        if (!isNaN(v)) valor.value = Util.moeda(v);
        sujo = true;
        atualizarSoma();
      });
      const tdVenc = Util.el('td'); tdVenc.append(venc);
      const prob = podeEditar ? vencProblema(p) : null;
      if (prob) {
        const aviso = Util.el('div', 'aviso-venc', 'Cai em ' + prob.MOTIVO + '. ');
        const usar = Util.el('button', 'botao-link', 'Usar ' + dataCurta(prob.SUGERIDA));
        usar.type = 'button';
        usar.dataset.dica = 'Troca este vencimento pelo ' + (prob.REGRA === 'ANTERIOR' ? 'dia útil anterior' : 'próximo dia útil') + ' (regra do parâmetro ' + paramDiaUtil + ').';
        usar.addEventListener('click', () => { p.vencimento = prob.SUGERIDA; sujo = true; desenharParcelas(); });
        aviso.append(usar);
        tdVenc.append(aviso);
      }
      const tdValor = Util.el('td'); tdValor.append(valor);
      const tdSit = Util.el('td');
      if (p.id && renegociadas.has(p.id)) tdSit.append(Util.el('span', 'situacao situacao-inativo', 'Renegociada'));
      else if (p.id) tdSit.append(Util.el('span', 'situacao situacao-' + String(p.situacao || 'aberta').toLowerCase(), textoSituacao(p.situacao)));
      else tdSit.append(Util.el('span', 'suave', 'nova'));
      const boleto = p.boletoSite ? null : BoletoIcone.criar(p.boleto);   // B5f (P14)
      if (boleto) tdSit.append(boleto);
      if (p.boletoSite) {
        const etiqueta = Util.el('span', 'situacao situacao-pendente boleto-site', 'Boleto no site');
        etiqueta.dataset.dica = 'O boleto desta parcela foi feito no site do Sicredi' + (p.boletoSiteNumero ? ' (nosso número ' + p.boletoSiteNumero + ')' : '') + '. O SisCMJ não emite outro.';
        tdSit.append(etiqueta);
      }
      const tdMarcar = Util.el('td', 'col-marcar');
      const tdBaixar = Util.el('td', 'col-baixar');
      if (baixavel(p)) {
        const marca = Util.el('input');
        marca.type = 'checkbox';
        marca.checked = marcadas.has(p.id);
        marca.setAttribute('aria-label', 'Marcar a parcela ' + numero.get(i) + ' para baixar');
        marca.dataset.dica = 'Marca a parcela para baixar junto com outras (botão "Baixar marcadas").';
        marca.addEventListener('change', () => { if (marca.checked) marcadas.add(p.id); else marcadas.delete(p.id); atualizarMarcadas(); });
        tdMarcar.append(marca);
        const b = Util.el('button', 'botao botao-pequeno', pagar ? 'Pagar' : 'Receber');
        b.type = 'button';
        b.dataset.dica = 'Abre a janela de baixa desta parcela (' + (pagar ? 'pagamento' : 'recebimento') + ' total ou parcial).';
        b.addEventListener('click', () => baixar([p.id]));
        tdBaixar.append(b);
      }
      const tdAcao = Util.el('td', 'col-acao');
      if (!travada && !p.fixa) {
        const tirar = Util.el('button', 'botao botao-icone', '×');
        tirar.type = 'button';
        tirar.setAttribute('aria-label', 'Tirar a parcela ' + numero.get(i));
        tirar.dataset.dica = 'Tira esta parcela (só sai de verdade ao gravar).';
        tirar.addEventListener('click', () => { parcelas.splice(i, 1); sujo = true; desenharParcelas(); });
        tdAcao.append(tirar);
      }
      tr.append(tdMarcar, Util.el('td', 'numero col-numero', numero.get(i) + '/' + parcelas.length), tdVenc, tdValor,
        Util.el('td', null, p.contaPrevista || ''), Util.el('td', 'numero', p.id ? Util.moeda(p.valorBaixado) : ''),
        Util.el('td', 'numero', p.id ? Util.moeda(p.saldo) : ''), tdSit, tdBaixar, tdAcao);
      corpo.append(tr);
    });
    $('aba-parcelas').textContent = 'Parcelas' + (parcelas.length ? ' (' + parcelas.length + ')' : '');
    atualizarMarcadas();
    atualizarSoma();
    conferirVencimentos();
  }

  function atualizarSoma() {
    const soma = parcelas.reduce((s, p) => s + (typeof p.valor === 'number' ? centavos(p.valor) : 0), 0);
    $('soma-parcelas').textContent = Util.moeda(soma / 100);
    const total = Util.lerMoeda($('valorTotal').value);
    const dif = isNaN(total) ? 0 : centavos(total) - soma;
    const aviso = $('diferenca-parcelas');
    aviso.hidden = !parcelas.length || dif === 0;
    aviso.textContent = dif > 0 ? 'Faltam ' + Util.moeda(dif / 100) + ' para o valor total' : 'Passa ' + Util.moeda(-dif / 100) + ' do valor total';
  }

  function textoSituacao(s) {
    return { ABERTA: 'Em aberto', PARCIAL: 'Parcial', PAGA: pagar ? 'Paga' : 'Recebida', CANCELADA: 'Cancelada' }[String(s || '').toUpperCase()] || (s || '');
  }

  async function gerarParcelas() {
    const total = Util.lerMoeda($('valorTotal').value);
    const qtd = parseInt($('qtdParcelas').value, 10);
    const primeiro = $('primeiroVencimento').value;
    if (isNaN(total) || total <= 0) { await Mensagens.alerta('Informe o valor total antes de gerar as parcelas.', 'ATENCAO', { foco: $('valorTotal') }); return; }
    if (!(qtd >= 1 && qtd <= 360)) { await Mensagens.alerta('Informe o nº de parcelas (de 1 a 360).', 'ATENCAO', { foco: $('qtdParcelas') }); return; }
    if (!primeiro) { await Mensagens.alerta('Informe o 1º vencimento.', 'ATENCAO', { foco: $('primeiroVencimento') }); return; }
    const fixas = parcelas.filter((p) => p.travada);
    // parcela só com baixa estornada (fixa) é reaproveitada primeiro: ela muda, mas não pode sair
    const livres = parcelas.filter((p) => !p.travada && p.id).sort((a, b) => (b.fixa ? 1 : 0) - (a.fixa ? 1 : 0));
    const restante = centavos(total) - fixas.reduce((s, p) => s + centavos(p.valor), 0);
    const novas = qtd - fixas.length;
    if (fixas.length && novas < 1) {
      await Mensagens.alerta('Há ' + fixas.length + ' parcela(s) com baixa, que não mudam. O nº de parcelas tem que ser maior que isso.', 'ATENCAO', { foco: $('qtdParcelas') });
      return;
    }
    if (restante <= 0) { await Mensagens.alerta('As parcelas com baixa já somam o valor total: não sobra valor para novas parcelas.', 'ATENCAO'); return; }
    const semBaixa = parcelas.filter((p) => !p.travada).length;
    if (semBaixa && !(await Mensagens.confirmar('Gerar parcelas?', 'As ' + semBaixa + ' parcela(s) sem baixa serão trocadas pelas novas' + (fixas.length ? ' (as ' + fixas.length + ' com baixa ficam como estão)' : '') + '. Continuar?', 'Gerar'))) return;
    const base = Math.floor(restante / novas);
    const geradas = [];
    for (let n = 0; n < novas; n++) {
      const valor = (n === novas - 1 ? restante - base * (novas - 1) : base) / 100;
      const reaproveitar = livres[n];
      geradas.push({ id: reaproveitar ? reaproveitar.id : null, vencimento: somarData(primeiro, $('intervalo').value, n + fixas.length), valor,
        idContaPrevista: reaproveitar ? reaproveitar.idContaPrevista : null, contaPrevista: reaproveitar ? reaproveitar.contaPrevista : '',
        valorBaixado: 0, saldo: valor, situacao: 'ABERTA', travada: false, fixa: reaproveitar ? !!reaproveitar.fixa : false,
        boletoSite: reaproveitar ? reaproveitar.boletoSite : false, boletoSiteNumero: reaproveitar ? reaproveitar.boletoSiteNumero : '', boleto: reaproveitar ? reaproveitar.boleto : null });
    }
    parcelas = [...fixas, ...geradas];
    sujo = true;
    desenharParcelas();
    Mensagens.sucesso(geradas.length + ' parcela(s) gerada(s). Confira na aba Parcelas.');
  }
  $('botao-gerar').addEventListener('click', gerarParcelas);
  $('marcar-todas').addEventListener('change', () => {
    marcadas.clear();
    if ($('marcar-todas').checked) for (const p of parcelas.filter(baixavel)) marcadas.add(p.id);
    desenharParcelas();
  });
  $('botao-baixar-marcadas').addEventListener('click', () => { if (marcadas.size) baixar([...marcadas]); });
  $('botao-mais-parcela').addEventListener('click', () => {
    const ultima = parcelas.map((p) => p.vencimento).filter(Boolean).sort().pop();
    parcelas.push({ id: null, vencimento: ultima ? somarData(Util.dataIso(ultima), 'M1', 1) : ($('primeiroVencimento').value || ''), valor: '',
      idContaPrevista: null, contaPrevista: '', valorBaixado: 0, saldo: 0, situacao: 'ABERTA', travada: false });
    sujo = true;
    desenharParcelas();
    const campos = $('linhas-parcelas').querySelectorAll('input');
    if (campos.length) campos[campos.length - 1].focus();
  });
  $('valorTotal').addEventListener('change', () => {
    const v = Util.lerMoeda($('valorTotal').value);
    if (!isNaN(v) && $('valorTotal').value.trim()) $('valorTotal').value = Util.moeda(v);
    // lançamento novo com uma parcela só: acompanha o valor total
    if (!idLancamento && parcelas.length === 1 && !parcelas[0].id && !isNaN(v)) { parcelas[0].valor = v; desenharParcelas(); }
    atualizarSoma();
  });
  $('dtEmissao').addEventListener('change', () => {
    if (!$('primeiroVencimento').value && $('dtEmissao').value) $('primeiroVencimento').value = $('dtEmissao').value;
  });

  // ---------- Baixas (consulta) ----------
  async function estornarBaixa(b) {
    if (sujo) { await Mensagens.alerta('Há alterações na ficha que ainda não foram gravadas. Grave (ou descarte) antes de estornar.', 'ATENCAO'); return; }
    const descricao = 'parcela ' + b.parcela + ', ' + Util.dataIso(b.data).split('-').reverse().join('/') + ', ' + Util.moeda(b.liquido) + (b.conta ? ', ' + b.conta : '');
    if (await Baixa.estornar({ idBaixa: b.id, descricao })) Util.recarregar(fichaUrl(idLancamento) + '#baixas');
  }

  function desenharBaixas(baixas) {
    const corpo = $('linhas-baixas');
    corpo.replaceChildren();
    if (!baixas.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Nenhuma baixa.');
      td.colSpan = 10;
      tr.append(td);
      corpo.append(tr);
    }
    for (const b of baixas) {
      const tr = Util.el('tr', b.estornada || b.idBaixaEstornada ? 'linha-estornada' : null);
      const acrescimo = Number(b.juros || 0) + Number(b.multa || 0) + Number(b.correcao || 0);
      const desconto = Number(b.desconto || 0) + Number(b.abatimento || 0);
      const sit = b.idBaixaEstornada ? 'Estorno' : (b.estornada ? 'Estornada' : (b.compensado ? 'Compensada' : 'A compensar'));
      tr.append(Util.el('td', null, Util.data(b.data)), Util.el('td', 'numero', b.parcela), Util.el('td', null, b.conta || ''),
        Util.el('td', null, (/^Uso do crédito nº \d+/.exec(b.observacao || '') || [b.forma || ''])[0].replace('Uso do crédito', 'Crédito').replace(/^OUTRA$/, /^Renegociada em /.test(b.observacao || '') ? 'Renegociação' : 'OUTRA')), Util.el('td', 'numero', Util.moeda(b.principal)), Util.el('td', 'numero', acrescimo ? Util.moeda(acrescimo) : ''),
        Util.el('td', 'numero', desconto ? Util.moeda(desconto) : ''), Util.el('td', 'numero forte', Util.moeda(b.liquido)), Util.el('td', null, sit));
      const tdEstornar = Util.el('td', 'col-baixar');
      if (!pagar && Recibo.pode(acoes) && lanc && lanc.INTEGRACAO !== 'SO_CONTABIL' && !lanc.NA_LIXEIRA && Number(b.liquido) > 0 && !b.estornada && !b.idBaixaEstornada) {
        const br = Util.el('button', 'botao botao-pequeno', 'Recibo');
        br.type = 'button';
        br.dataset.dica = 'Mostra o recibo deste recebimento para imprimir, baixar em PDF ou enviar por e-mail ao cliente. Parcelas do mesmo cliente recebidas juntas saem num recibo só. Se já foi emitido, sai com o mesmo número, como 2ª via.';
        br.addEventListener('click', () => Recibo.abrir([{ idBaixa: b.id, rotulo: '' }], acoes));
        tdEstornar.append(br);
      }
      if (podeEstornar && !b.estornada && !b.idBaixaEstornada && !/^Renegociada em /.test(b.observacao || '')) {
        const bt = Util.el('button', 'botao botao-pequeno', 'Estornar');
        bt.type = 'button';
        bt.dataset.dica = 'Desfaz esta baixa com data e motivo: a parcela volta a ficar em aberto e a conta ganha o movimento inverso. Pagamento num movimento só pelo total (cheque) estorna inteiro.';
        bt.addEventListener('click', () => estornarBaixa(b));
        tdEstornar.append(bt);
      }
      tr.append(tdEstornar);
      if (b.observacao) tr.title = b.observacao;
      corpo.append(tr);
    }
    $('aba-baixas').textContent = 'Baixas' + (baixas.length ? ' (' + baixas.length + ')' : '');
  }

  // ---------- Avisos já confirmados ----------
  function desenharConfirmados(lista) {
    const ul = $('lista-confirmados');
    ul.replaceChildren();
    for (const a of lista) {
      const li = Util.el('li', null, a.mensagem + (a.motivo ? ' — motivo: ' + a.motivo : ''));
      li.append(Util.el('span', 'suave', ' (' + [a.usuario, Util.dataHora(a.data)].filter(Boolean).join(', ') + ')'));
      ul.append(li);
    }
    $('bloco-confirmados').hidden = !lista.length;
  }

  // ---------- Anexos e Histórico (componentes padrão) ----------
  let anexos = null;
  async function carregarAnexos() {
    if (!anexos) anexos = Anexos.criar($('anexos'), {
      item, tabela: 'FIN.Lancamento', id: idLancamento,
      podeAnexar: acoes.has('ALTERAR') && !(lanc && lanc.NA_LIXEIRA),
      aoMudar: (qtd) => {
        $('aba-anexos').textContent = 'Anexos' + (qtd ? ' (' + qtd + ')' : '');
        if (quadroPendencias && carregadas.has('anexos')) quadroPendencias.carregar(); // anexar pode resolver "Sem anexo"
      }
    });
    if (await anexos.carregar()) carregadas.add('anexos');
  }
  let historico = null;
  async function carregarHistorico() {
    if (!historico) historico = Historico.criar($('historico-lanc'), {
      item, tabela: 'FIN.Lancamento', id: idLancamento, nomeRegistro: 'Lançamento', podeDesfazer: acoes.has('DESFAZER'),
      aoDesfazer: () => { sujo = false; Util.recarregar(fichaUrl(idLancamento) + '#historico'); }
    });
    if (await historico.carregar()) carregadas.add('historico');
  }
  // ---------- Pendências (P27) ----------
  let quadroPendencias = null;
  function irParaPendencia(codigo) {
    if (codigo === 'SEM_CENTRO') focarCampo('idCentroCusto');
    else if (codigo === 'SEM_PLANO') focarCampo('idPlanoConta');
    else if (codigo === 'SEM_DOCUMENTO' || codigo === 'SEM_NF') focarCampo('documento');
    else if (codigo === 'SEM_ANEXO') abrirAba($('aba-anexos'));
    else if (codigo === 'VENCIDA') abrirAba($('aba-parcelas'));
    else if (codigo === 'NAO_APTO' && lanc && lanc.ID_PESSOA) sair('/cad/pessoa.html?id=' + encodeURIComponent(lanc.ID_PESSOA));
  }
  function parcelasDaPendencia() {
    const comId = parcelas.filter((p) => p.id && p.situacao !== 'CANCELADA')
      .sort((a, b) => String(a.vencimento).localeCompare(String(b.vencimento)));
    return comId.map((p, i) => ({ id: p.id, numero: i + 1, total: comId.length, vencimento: p.vencimento }));
  }
  function mostrarBloqueio(linhas) {
    const faixa = $('aviso-bloqueio');
    const bloqueiam = (linhas || []).filter((l) => l.SITUACAO === 'ABERTA' && l.BLOQUEIA_BAIXA);
    faixa.hidden = bloqueiam.length === 0;
    faixa.textContent = bloqueiam.length
      ? '🔒 A baixa deste lançamento está bloqueada até resolver: ' + bloqueiam.map((l) => l.DESCRICAO).join('; ') + '.'
      : '';
  }
  function iniciarPendencias() {
    const quadro = $('quadro-pendencias');
    quadro.hidden = false;
    quadroPendencias = Pendencias.criar(quadro, {
      idLancamento, tipo,
      podeIncluir: !!lanc.PODE_PENDENCIA,
      parcelas: parcelasDaPendencia,
      irPara: irParaPendencia,
      aoMudar: mostrarBloqueio
    });
    quadroPendencias.carregar();
  }

  const fichaUrl = (id) => '/fin/lancamento.html?tipo=' + tipo + '&id=' + encodeURIComponent(id) + comVoltar;

  // ---------- Carga ----------
  async function preencher(l, copia) {
    await Promise.all([seletorPessoa.definir(l.ID_PESSOA), seletorCentro.definir(l.ID_CENTRO_CUSTO),
      seletorPlano.definir(l.ID_PLANO_CONTA), seletorHistorico.definir(l.ID_HISTORICO_PADRAO)]);
    $('historico').value = l.HISTORICO || '';
    $('documento').value = copia ? '' : (l.DOCUMENTO || '');
    $('observacao').value = l.OBSERVACAO || '';
    $('previsao').checked = !!l.PREVISAO;
    $('integracao').value = ['COMPLETA', 'SO_CONTABIL', 'NENHUMA'].includes(l.INTEGRACAO) ? l.INTEGRACAO : 'COMPLETA';
    $('dtEmissao').value = copia ? hojeIso() : Util.dataIso(l.DT_EMISSAO);
    $('dtCompetencia').value = copia ? '' : Util.dataIso(l.DT_COMPETENCIA).substring(0, 7);
    $('valorTotal').value = Util.moeda(l.VALOR_TOTAL);
    const lista = Array.isArray(l.PARCELAS) ? l.PARCELAS : [];
    parcelas = lista.map((p) => ({
      id: copia ? null : p.id, vencimento: Util.dataIso(p.vencimento), valor: Number(p.valor), idContaPrevista: p.idContaPrevista,
      contaPrevista: p.contaPrevista || '', valorBaixado: copia ? 0 : Number(p.valorBaixado || 0), saldo: copia ? Number(p.valor) : Number(p.saldo || 0),
      situacao: copia ? 'ABERTA' : p.situacao, travada: copia ? false : !!p.travada, fixa: copia ? false : !!p.fixa,
      boletoSite: copia ? false : !!p.boletoSite, boletoSiteNumero: copia ? '' : p.boletoSiteNumero || '', boleto: copia ? null : p.boleto || null
    }));
    $('qtdParcelas').value = Math.max(1, parcelas.length);
    const primeira = parcelas.map((p) => p.vencimento).filter(Boolean).sort()[0];
    $('primeiroVencimento').value = primeira || '';
  }

  function atualizarCabecalho() {
    if (!lanc) {
      const titulo = idCopiar ? 'Nova ' + nomeTipo + ' (cópia do nº ' + idCopiar + ')' : 'Nova ' + nomeTipo;
      $('titulo').textContent = titulo;
      document.title = 'SistemaCMJ – ' + titulo;
      $('subtitulo').textContent = idCopiar ? 'Confira as datas e o documento e clique em Gravar.' : 'Preencha os dados e clique em Gravar.';
      return;
    }
    const titulo = (pagar ? 'Conta a pagar' : 'Conta a receber') + ' nº ' + lanc.ID_LANCAMENTO;
    $('titulo').textContent = titulo;
    document.title = 'SistemaCMJ – ' + titulo;
    const vivas = parcelas.filter((p) => p.situacao !== 'CANCELADA');
    const sit = lanc.SITUACAO === 'CANCELADO' ? 'Cancelado'
      : (vivas.length && vivas.every((p) => p.situacao === 'PAGA') ? (pagar ? 'Pago' : (vivas.every((p) => renegociadas.has(p.id)) ? 'Renegociado' : 'Recebido'))
        : (vivas.some((p) => p.situacao === 'PAGA' || p.situacao === 'PARCIAL') ? 'Parcial' : 'Em aberto'));
    $('subtitulo').textContent = [lanc.PESSOA_NOME, lanc.EMPRESA_NOME, sit, lanc.PREVISAO ? 'previsão' : '',
      lanc.ORIGEM && lanc.ORIGEM !== 'MANUAL' ? 'origem: ' + String(lanc.ORIGEM).toLowerCase() : ''].filter(Boolean).join(' · ');
    const partes = [];
    Api.marcarLido('/api/fin/lancamentos', 'LANCAMENTO', idLancamento, lanc.DT_ALTERACAO || lanc.DT_CRIACAO);
    if (lanc.DT_CRIACAO) partes.push('Incluído em ' + Util.dataHora(lanc.DT_CRIACAO) + (lanc.USUARIO_CRIACAO ? ' por ' + lanc.USUARIO_CRIACAO : ''));
    if (lanc.DT_ALTERACAO) partes.push('Alterado em ' + Util.dataHora(lanc.DT_ALTERACAO) + (lanc.USUARIO_ALTERACAO ? ' por ' + lanc.USUARIO_ALTERACAO : ''));
    if (lanc.ID_LOTE) partes.push('Lote ' + lanc.ID_LOTE);
    if (lanc.CODIGO_ACCESS) partes.push('Nº no Access: ' + lanc.CODIGO_ACCESS);
    if (lanc.VENDA_ACCESS) partes.push('Do Access: ' + lanc.VENDA_ACCESS); // P28c: venda de onde veio a parcela migrada
    $('rodape').textContent = partes.join(' · ');
  }

  function mostrarFaixa() {
    const faixa = $('aviso-situacao');
    faixa.replaceChildren();
    if (!lanc) { faixa.hidden = true; return; }
    if (lanc.NA_LIXEIRA) {
      faixa.append(document.createTextNode('Este lançamento está na lixeira: a ficha abre só para consulta. Para usar de novo, recupere na '));
      const link = Util.el('a', null, 'Lixeira');
      link.href = '/sis/lixeira.html?item=' + item;
      faixa.append(link, document.createTextNode('.'));
    } else if (lanc.SITUACAO === 'CANCELADO') {
      faixa.textContent = 'Lançamento cancelado em ' + Util.dataHora(lanc.DT_CANCELAMENTO) + (lanc.USUARIO_CANCELAMENTO ? ' por ' + lanc.USUARIO_CANCELAMENTO : '')
        + (lanc.MOTIVO_CANCELAMENTO ? '. Motivo: ' + lanc.MOTIVO_CANCELAMENTO : '') + '. A ficha abre só para consulta.';
    } else if (lanc.MES_FECHADO) {
      faixa.textContent = 'O mês deste lançamento está fechado na contabilidade: a ficha abre só para consulta.';
    } else if (lanc.ORIGEM === 'CREDITO') {
      faixa.append('Este lançamento guarda o que o cliente pagou a mais. Ele é criado e desfeito pelo recebimento de origem, no ');
      const link = Util.el('a', null, 'lançamento nº ' + lanc.ID_ORIGEM);
      link.href = '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(lanc.ID_ORIGEM) + comVoltar + '#baixas';
      faixa.append(link, '.');
    } else if (lanc.ORIGEM === 'ACORDO') {
      faixa.textContent = 'Este lançamento tem as parcelas novas de uma renegociação. Vencimentos e valores não mudam aqui: para trocar, desfaça a renegociação e faça outra.';
    } else if (lanc.ORIGEM && lanc.ORIGEM !== 'MANUAL' && !lanc.PODE_ALTERAR) {
      faixa.textContent = 'Este lançamento veio de outra rotina (' + String(lanc.ORIGEM).toLowerCase() + '): altere pela tela de origem.';
    } else if (temBaixa && lanc.PODE_ALTERAR) {
      faixa.textContent = 'Este lançamento já tem baixa: o parceiro, o valor total e as parcelas com baixa não mudam. Para mudar, estorne a baixa antes.'
        + (lanc.PODE_CORRIGIR_PARCEIRO ? ' Se só o parceiro estiver errado, use o botão Corrigir parceiro: não precisa estornar.' : '');
    } else { faixa.hidden = true; return; }
    faixa.hidden = false;
  }

  /** R27c: venda com parcelas sem os dados de reajuste. Quem aplica o reajuste ganha o atalho; os outros, o aviso. */
  function mostrarSemReajuste() {
    const qtd = Number(lanc.QTD_SEM_REAJUSTE || 0);
    const pode = !$('botao-reajuste-dados').hidden;
    $('aviso-reajuste').hidden = !qtd;
    $('aviso-reajuste-texto').textContent = (qtd === 1 ? '1 parcela desta venda está sem os dados de reajuste e fica' : qtd + ' parcelas desta venda estão sem os dados de reajuste e ficam')
      + ' fora do reajuste do mês.' + (pode ? '' : ' Avise quem faz o reajuste das parcelas de venda.');
    $('botao-aviso-reajuste').hidden = !pode;
  }

  /** P09: crédito do cliente que nasceu, foi usado ou pode ser usado aqui. */
  async function mostrarCreditos() {
    const faixa = $('aviso-credito');
    if (pagar || !idLancamento || !lanc || lanc.NA_LIXEIRA) return;
    const lista = await Credito.doLancamento(idLancamento);
    const de = (relacao) => lista.filter((x) => x.RELACAO === relacao);
    const partes = [];
    for (const x of [...de('GERADO'), ...de('PROPRIO').filter((y) => y.SITUACAO === 'ATIVO')])
      partes.push('Crédito nº ' + x.ID_CREDITO + ', do que o cliente pagou a mais: ' + Util.moeda(x.VALOR) + (Number(x.USADO) > 0 ? ', já usados ' + Util.moeda(x.USADO) : '') + ', saldo ' + Util.moeda(x.SALDO) + '.');
    for (const x of de('USADO')) partes.push('Crédito nº ' + x.ID_CREDITO + ' usado aqui (veja a aba Baixas).');
    const livres = de('DISPONIVEL').concat(de('USADO').filter((x) => Number(x.SALDO) > 0));
    if (livres.length) partes.push('O cliente tem ' + Util.moeda(Credito.soma(livres)) + ' de crédito para usar.');
    if (!partes.length) return;
    faixa.replaceChildren(Util.el('span', null, partes.join(' ')));
    const usaveis = lista.filter((x) => x.PODE_USAR);
    if (usaveis.length) {
      const bt = Util.el('button', 'botao botao-pequeno', 'Usar crédito');
      bt.type = 'button';
      bt.id = 'botao-usar-credito';
      bt.dataset.dica = 'Abate o crédito de uma parcela em aberto deste cliente, na mesma empresa. O dinheiro não entra de novo na conta.';
      bt.addEventListener('click', async () => {
        if (sujo && podeEditar) { await Mensagens.alerta('Há alterações na ficha que ainda não foram gravadas. Grave (ou descarte) antes de usar o crédito.', 'ATENCAO'); return; }
        if (await Credito.usar({ creditos: usaveis, idLancamento, idParcela: marcadas.size === 1 ? [...marcadas][0] : null })) Util.recarregar(fichaUrl(idLancamento) + '#baixas');
      });
      faixa.append(' ', bt);
    }
    faixa.hidden = false;
  }

  /** P40: renegociações deste lançamento, como parcela antiga ou como as novas. */
  async function carregarRenegociacoes() {
    if (pagar || !idLancamento || !lanc) return;
    const lista = await Renegociacao.listar({ idLancamento });
    renegociadas = Renegociacao.antigas(lista);
    const caixa = $('avisos-renegociacao');
    caixa.replaceChildren();
    const ligar = (id) => { const a = Util.el('a', null, 'lançamento nº ' + id); a.href = '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(id) + comVoltar + '#parcelas'; return a; };
    for (const x of lista) {
      const ativa = x.SITUACAO === 'ATIVA';
      const faixa = Util.el('div', 'aviso-faixa' + (ativa ? ' faixa-ok' : ''));
      faixa.setAttribute('role', 'note');
      faixa.dataset.renegociacao = x.ID_RENEGOCIACAO;
      const enc = Number(x.MULTA) + Number(x.JUROS);
      const texto = Util.el('span', null, 'Renegociação nº ' + x.ID_RENEGOCIACAO + ', de ' + Util.data(x.DT_RENEGOCIACAO) + (ativa ? '' : ' (desfeita em ' + Util.data(x.DT_DESFEITA) + ': ' + x.MOTIVO_DESFEITA + ')') + ': '
        + Util.moeda(x.VALOR_SALDO) + (enc > 0 ? ' mais ' + Util.moeda(enc) + ' de multa e juros' : '') + ', em ' + x.QTD_PARCELAS + (x.QTD_PARCELAS === 1 ? ' vez. ' : ' vezes. '));
      const outros = x.PAPEL === 'NOVA' ? [...new Set((x.ORIGENS || []).map((o) => o.idLancamento))] : [x.ID_LANCAMENTO];
      texto.append(x.PAPEL === 'NOVA' ? 'Parcela antiga: ' : 'Parcelas novas: ');
      outros.slice(0, 6).forEach((id, i) => { if (i) texto.append(', '); texto.append(ligar(id)); });
      texto.append(outros.length > 6 ? ' e mais ' + (outros.length - 6) + '.' : '.');
      faixa.append(texto);
      if (ativa) for (const [acao, rotulo, dica] of [
        ['IMPRIMIR', 'Imprimir demonstrativo', 'Imprime o demonstrativo da renegociação, com linhas para a empresa e o cliente assinarem. Depois, anexe a via assinada na aba Anexos, tipo Acordo / renegociação.'],
        ['EXPORTAR', 'Baixar demonstrativo', 'Baixa o demonstrativo da renegociação em PDF, para mandar ao cliente ou assinar.']]) {
        if (!acoes.has(acao)) continue;
        const bt = Util.el('button', 'botao botao-pequeno', rotulo);
        bt.type = 'button';
        bt.dataset.dica = dica;
        bt.addEventListener('click', async () => { bt.disabled = true; try { await Renegociacao.demonstrativo(x, acao); } finally { bt.disabled = false; } });
        faixa.append(' ', bt);
      }
      if (ativa && acoes.has('RENEGOCIAR')) {
        const bt = Util.el('button', 'botao botao-pequeno', 'Desfazer renegociação');
        bt.type = 'button';
        bt.disabled = !x.PODE_DESFAZER;
        bt.dataset.dica = x.PODE_DESFAZER ? 'A parcela antiga volta a ficar em aberto e as novas são canceladas. Pede o motivo.' : x.MOTIVO_NAO;
        bt.addEventListener('click', async () => { if (await Renegociacao.desfazer(x)) Util.recarregar(fichaUrl(idLancamento) + '#parcelas'); });
        faixa.append(' ', bt);
        if (!x.PODE_DESFAZER && x.MOTIVO_NAO) faixa.append(Util.el('span', 'sub', 'Não dá para desfazer agora. ' + x.MOTIVO_NAO));
      }
      caixa.append(faixa);
    }
    if (renegociadas.size) { desenharParcelas(); atualizarCabecalho(); }
  }

  if (idLancamento || idCopiar) {
    const r = await Api.get('/api/fin/lancamentos/' + (idLancamento || idCopiar));
    if (!(await Mensagens.tratar(r))) { location.href = lista; return; }
    const l = r.dados;
    if (l.TIPO && l.TIPO !== tipo) { location.replace('/fin/lancamento.html?tipo=' + l.TIPO + '&' + (idLancamento ? 'id=' + idLancamento : 'copiar=' + idCopiar) + comVoltar + location.hash); return; }
    await preencher(l, !!idCopiar);
    if (idLancamento) {
      lanc = l;
      temBaixa = !!l.TEM_BAIXA;
      podeEditar = !!l.PODE_ALTERAR;
      podeBaixar = acoes.has('BAIXAR') && !l.NA_LIXEIRA && l.SITUACAO !== 'CANCELADO' && !l.PREVISAO;
      podeEstornar = acoes.has('ESTORNAR') && !l.NA_LIXEIRA;
      $('tabela-parcelas').classList.toggle('sem-baixa', !podeBaixar);
      $('botao-baixar-marcadas').hidden = !podeBaixar;
      desenharBaixas(Array.isArray(l.BAIXAS) ? l.BAIXAS : []);
      desenharConfirmados(Array.isArray(l.AVISOS_CONFIRMADOS) ? l.AVISOS_CONFIRMADOS : []);
      for (const id of ['aba-baixas', 'aba-anexos', 'aba-historico']) $(id).hidden = false;
      $('botao-excluir').hidden = !l.PODE_EXCLUIR;
      $('botao-cancelar-lanc').hidden = !l.PODE_CANCELAR;
      $('botao-corrigir-parceiro').hidden = !l.PODE_CORRIGIR_PARCEIRO;
      $('botao-reajuste-dados').hidden = pagar || l.NA_LIXEIRA || l.SITUACAO !== 'ATIVO' || !Layout.acoesDe('fin/reajuste.html').has('GERAR');
      $('botao-boleto-site').hidden = !l.PODE_BOLETO_SITE;
      mostrarSemReajuste();
      $('botao-renegociar').hidden = pagar || !acoes.has('RENEGOCIAR') || l.NA_LIXEIRA || l.SITUACAO !== 'ATIVO' || l.PREVISAO || l.INTEGRACAO === 'SO_CONTABIL' || !parcelas.some((p) => p.id && Number(p.saldo) > 0 && (p.situacao === 'ABERTA' || p.situacao === 'PARCIAL'));
      mostrarCreditos();
      carregarRenegociacoes();
      iniciarPendencias();
    }
  } else {
    $('dtEmissao').value = hojeIso();
    $('primeiroVencimento').value = hojeIso();
    parcelas = [];
    // 04f2d: "+ Contas a pagar/receber" da aba Movimentação do Parceiro já vem com o parceiro
    const idPessoaInicial = parseInt(Util.parametro('idPessoa') || '0', 10) || null;
    if (idPessoaInicial) {
      await seletorPessoa.definir(idPessoaInicial);
      if (seletorPessoa.valor()) await sugerirPadroes(idPessoaInicial);
    }
  }
  $('botao-copiar').hidden = !idLancamento || !acoes.has('INCLUIR') || !!(lanc && lanc.NA_LIXEIRA);
  $('botao-valor-atualizado').hidden = !idLancamento || tipo !== 'R';  // P44e: simulação do valor atualizado
  atualizarCabecalho();
  mostrarFaixa();
  desenharParcelas();

  $('botao-gravar').hidden = !podeEditar;
  if (!podeEditar) {
    for (const el of $('ficha').querySelectorAll('input, select, textarea, #botao-gerar, #botao-mais-parcela')) el.disabled = true;
    seletores.forEach((s) => s.habilitar(false));
  } else if (temBaixa) {
    seletorPessoa.habilitar(false);
    $('valorTotal').disabled = true;
  }
  $('ficha').addEventListener('input', marcarSujo);
  $('ficha').addEventListener('change', marcarSujo);
  if (idCopiar) sujo = true;
  if (podeEditar && !idLancamento) seletorPessoa.focar();

  // ---------- Gravar (com a janela de avisos do P17) ----------
  function montarCorpo() {
    return {
      idLancamento, tipo,
      idPessoa: seletorPessoa.valor(), idCentroCusto: seletorCentro.valor(), idPlanoConta: seletorPlano.valor(),
      idHistoricoPadrao: seletorHistorico.valor(),
      documento: $('documento').value, historico: $('historico').value, observacao: $('observacao').value,
      dtEmissao: $('dtEmissao').value || null, dtCompetencia: $('dtCompetencia').value || null,
      valorTotal: Util.lerMoeda($('valorTotal').value), previsao: $('previsao').checked,
      integracao: $('integracao').value || 'COMPLETA',
      parcelas: parcelas.map((p) => ({ id: p.id || null, vencimento: p.vencimento || null, valor: typeof p.valor === 'number' ? p.valor : null, idContaPrevista: p.idContaPrevista || null }))
    };
  }

  const CAMPOS_AVISO = { dtEmissao: 'aba-dados', dtCompetencia: 'aba-dados', documento: 'aba-dados', valorTotal: 'aba-dados', historico: 'aba-dados', parcelas: 'aba-parcelas' };
  function focarCampo(campo) {
    if (!campo) return;
    if (CAMPOS_AVISO[campo]) abrirAba($(CAMPOS_AVISO[campo]));
    const mapa = { idPessoa: seletorPessoa, idCentroCusto: seletorCentro, idPlanoConta: seletorPlano };
    if (mapa[campo]) { abrirAba($('aba-dados')); mapa[campo].focar(); return; }
    const el = $(campo);
    if (el && typeof el.focus === 'function') el.focus();
  }

  async function conferirNaTela() {
    const faltas = [
      [!seletorPessoa.valor(), 'Escolha o ' + rotuloParceiro.toLowerCase() + '.', 'idPessoa'],
      [!seletorCentro.valor(), 'Escolha o centro de custo.', 'idCentroCusto'],
      [!seletorPlano.valor(), 'Escolha a conta do plano.', 'idPlanoConta'],
      [!$('dtEmissao').value, 'Informe a data de emissão.', 'dtEmissao'],
      [isNaN(Util.lerMoeda($('valorTotal').value)) || Util.lerMoeda($('valorTotal').value) <= 0, 'Informe o valor total.', 'valorTotal'],
      [!parcelas.length, 'Gere as parcelas (botão "Gerar parcelas") ou inclua pelo menos uma na aba Parcelas.', 'qtdParcelas'],
      [parcelas.some((p) => !p.vencimento || typeof p.valor !== 'number' || p.valor <= 0), 'Toda parcela precisa de vencimento e valor maior que zero.', 'parcelas']
    ].find(([falta]) => falta);
    if (faltas) {
      focarCampo(faltas[2] === 'qtdParcelas' ? null : faltas[2]);
      await Mensagens.alerta(faltas[1], 'ATENCAO');
      if (faltas[2] === 'qtdParcelas') { abrirAba($('aba-dados')); $('qtdParcelas').focus(); } else focarCampo(faltas[2]);
      return false;
    }
    const soma = parcelas.reduce((s, p) => s + centavos(p.valor), 0);
    if (soma !== centavos(Util.lerMoeda($('valorTotal').value))) {
      abrirAba($('aba-parcelas'));
      await Mensagens.alerta('A soma das parcelas (' + Util.moeda(soma / 100) + ') não bate com o valor total (' + $('valorTotal').value + '). Ajuste as parcelas ou gere de novo.', 'ATENCAO');
      return false;
    }
    return true;
  }

  $('ficha').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    if (!podeEditar || !(await conferirNaTela())) return;
    const pergunta = (idLancamento ? 'Confirma a gravação das alterações da ' : 'Confirma a inclusão da ') + nomeTipo + ' de ' + Util.moeda(Util.lerMoeda($('valorTotal').value))
      + ' em ' + parcelas.length + (parcelas.length === 1 ? ' parcela' : ' parcelas') + '?';
    if (!(await Mensagens.confirmar('Gravar?', pergunta, 'Gravar'))) return;
    const corpo = montarCorpo();
    const botao = $('botao-gravar');
    botao.disabled = true;
    try {
      for (let tentativa = 0; tentativa < 3; tentativa++) {
        const r = await Api.post('/api/fin/lancamentos', corpo);
        if (r.sucesso) {
          sujo = false;
          await Mensagens.concluido(r.mensagem || 'Lançamento gravado.');
          const novo = (r.dados && r.dados.id) || idLancamento;
          Util.recarregar(fichaUrl(novo) + (location.hash || ''));
          return;
        }
        const avisos = r.dados && Array.isArray(r.dados.avisos) ? r.dados.avisos : [];
        if (!avisos.length) { await Mensagens.tratar(r); return; }
        const resposta = await Mensagens.avisos(avisos, {
          extra: (a) => a.codigo === 'TIPO_PARCEIRO' ? 'Marcar também o parceiro como ' + rotuloParceiro : null
        });
        if (!resposta) { const primeiro = avisos.find((a) => a.campo); if (primeiro) focarCampo(primeiro.campo); return; }
        corpo.avisosConfirmados = [...new Set([...(corpo.avisosConfirmados || []), ...resposta.confirmados])];
        if (resposta.motivo) corpo.motivoRetroativo = resposta.motivo;
        corpo.marcarTipoParceiro = resposta.extras.includes('TIPO_PARCEIRO');
      }
      await Mensagens.alerta('Os avisos mudaram durante a gravação. Confira os dados e grave de novo.', 'ATENCAO');
    } finally {
      botao.disabled = false;
    }
  });

  // ---------- Cancelar / excluir / copiar / sair ----------
  async function semAlteracaoPendente(acao) {
    return !sujo || !podeEditar || Mensagens.confirmar('Há alterações não gravadas', acao + ' não grava as outras alterações da ficha, que serão perdidas. Continuar?', 'Continuar');
  }
  /** B5c2 (regra 7): lembrete, sem bloquear, do boleto feito no site que continua valendo; null = não deu para ler a ficha. */
  async function avisoBoletoSite() {
    if (pagar) return '';
    const r = await Api.get('/api/fin/lancamentos/' + idLancamento);
    if (!(await Mensagens.tratar(r))) return null;
    const com = (Array.isArray(r.dados.PARCELAS) ? r.dados.PARCELAS : []).map((p, i) => ({ numero: p.numero || i + 1, site: p.boletoSite })).filter((p) => p.site);
    if (!com.length) return '';
    return '\n\nAtenção: ' + (com.length === 1 ? 'a parcela ' + com[0].numero + ' tem boleto feito no site do Sicredi, que continua valendo.' : com.length + ' parcelas têm boleto feito no site do Sicredi, e eles continuam valendo.')
      + ' Cancele também no site do banco.';
  }
  $('botao-cancelar-lanc').addEventListener('click', async () => {
    if (!(await semAlteracaoPendente('Cancelar o lançamento'))) return;
    const lembrete = await avisoBoletoSite();
    if (lembrete === null) return;
    const motivo = await Mensagens.pedirTexto('Cancelar lançamento?',
      'A ' + nomeTipo + ' nº ' + idLancamento + ' será cancelada: sai das contas em aberto e continua na lista (em "Todas"), riscada, com o motivo. Não dá para cancelar lançamento com baixa.' + lembrete,
      { rotulo: 'Motivo', obrigatorio: true, minimo: 5, botao: 'Cancelar lançamento', tipo: 'textarea', dica: 'Por que está cancelando. Obrigatório (pelo menos 5 letras). Fica registrado no lançamento.' });
    if (motivo === null) return;
    const r = await Api.post('/api/fin/lancamentos/' + idLancamento + '/cancelar', { motivo });
    if (!(await Mensagens.tratar(r))) return;
    sujo = false;
    await Mensagens.concluido(r.mensagem || 'Lançamento cancelado.');
    Util.recarregar(fichaUrl(idLancamento));
  });
  $('botao-corrigir-parceiro').addEventListener('click', async () => {
    if (sujo && podeEditar) { await Mensagens.alerta('Há alterações na ficha que ainda não foram gravadas. Grave (ou descarte) antes de corrigir o parceiro.', 'ATENCAO'); return; }
    if (await CorrigirParceiro.abrir({ idLancamento, atual: lanc.PESSOA_NOME, rotulo: rotuloParceiro })) Util.recarregar(fichaUrl(idLancamento));
  });
  $('botao-reajuste-dados').addEventListener('click', async () => {
    if (sujo && podeEditar) { await Mensagens.alerta('Há alterações na ficha que ainda não foram gravadas. Grave (ou descarte) antes de informar os dados de reajuste.', 'ATENCAO'); return; }
    if (await ReajusteDados.abrir({ idLancamento, parcelas, marcadas: [...marcadas], acoes: Layout.acoesDe('fin/reajuste.html') })) Util.recarregar(fichaUrl(idLancamento) + '#parcelas');
  });
  $('botao-renegociar').addEventListener('click', async () => {
    if (sujo && podeEditar) { await Mensagens.alerta('Há alterações na ficha que ainda não foram gravadas. Grave (ou descarte) antes de renegociar.', 'ATENCAO'); return; }
    const abertas = parcelas.filter((p) => p.id && Number(p.saldo) > 0 && (p.situacao === 'ABERTA' || p.situacao === 'PARCIAL')).sort((a, b) => String(a.vencimento).localeCompare(String(b.vencimento)));
    const escolhidas = abertas.filter((p) => marcadas.has(p.id));
    const r = await Renegociacao.abrir({ idParcela: (escolhidas[0] || abertas[0]).id, marcadas: escolhidas.map((p) => p.id) });
    if (r) location.href = '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(r.idLancamento) + comVoltar + '#parcelas';
  });
  $('botao-boleto-site').addEventListener('click', async () => {
    if (sujo && podeEditar) { await Mensagens.alerta('Há alterações na ficha que ainda não foram gravadas. Grave (ou descarte) antes de marcar os boletos do site.', 'ATENCAO'); return; }
    if (await BoletoSite.abrir({ idLancamento })) Util.recarregar(fichaUrl(idLancamento) + '#parcelas');
  });
  $('botao-aviso-reajuste').addEventListener('click', () => { abrirAba($('aba-parcelas')); $('botao-reajuste-dados').click(); });
  $('botao-excluir').addEventListener('click', async () => {
    if (!(await semAlteracaoPendente('Excluir'))) return;
    const lembrete = await avisoBoletoSite();
    if (lembrete === null) return;
    const motivo = await Mensagens.pedirTexto('Excluir lançamento?',
      'A ' + nomeTipo + ' nº ' + idLancamento + ' vai para a lixeira com as parcelas: some de todas as telas e pode ser recuperada na Lixeira até o prazo acabar; depois é apagada de vez.' + lembrete,
      { rotulo: 'Motivo (opcional)', botao: 'Excluir', tipo: 'textarea', dica: 'Por que está excluindo. Opcional. Aparece na Lixeira e no histórico.' });
    if (motivo === null) return;
    const r = await Api.post('/api/sis/lixeira/excluir', { item, tabela: 'FIN.Lancamento', idRegistro: idLancamento, motivo });
    if (!(await Mensagens.tratar(r))) return;
    sujo = false;
    await Mensagens.concluido(r.mensagem || 'Lançamento enviado para a lixeira.');
    location.replace(lista);
  });
  $('botao-copiar').addEventListener('click', () => sair('/fin/lancamento.html?tipo=' + tipo + '&copiar=' + encodeURIComponent(idLancamento) + comVoltar));
  $('botao-valor-atualizado').addEventListener('click', () => sair('/fin/valor-atualizado.html?id=' + encodeURIComponent(idLancamento) + comVoltar));

  async function sair(destino) {
    if (sujo && podeEditar && !(await Mensagens.confirmar('Descartar alterações?', 'Há alterações que ainda não foram gravadas. Elas serão perdidas.', 'Descartar'))) return;
    location.href = destino;
  }
  $('botao-voltar').addEventListener('click', () => sair(lista));
  $('link-voltar').addEventListener('click', (e) => { e.preventDefault(); sair(lista); });
  document.addEventListener('keydown', (e) => {
    if (document.querySelector('.janela')) return; // janela de mensagem aberta: ela cuida das teclas
    if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); if (podeEditar) $('ficha').requestSubmit(); }
    else if (e.key === 'Escape' && !document.querySelector('.seletor-lista:not([hidden])')) sair(lista);
  });
  for (const aba of ['parcelas', 'baixas', 'anexos', 'historico']) if (location.hash === '#' + aba && !$('aba-' + aba).hidden) abrirAba($('aba-' + aba));
});
