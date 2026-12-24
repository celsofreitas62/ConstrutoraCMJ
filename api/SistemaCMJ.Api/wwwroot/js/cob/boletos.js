/* =============================================================================
   SistemaCMJ - js/cob/boletos.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B5c1, desenho aprovado pelo Celso)
   Descrição : Tela Cobrança › Boletos (COBR_BOLETO, COB-0001): quadros por situação,
               filtros, lista em páginas e a janela do boleto com a linha do tempo.
               Filtros, somas e situação vêm do banco (COBR_Boleto_Listar e
               COBR_Boleto_Resumo, com a mesma regra). cob/boletos.html?id=N abre
               direto a janela do boleto N.
               B5c2: Emitir boletos (js/cob/boleto-emitir.js), imprimir ou baixar em PDF os
               marcados na lista ou o da janela (js/cob/boleto-pdf.js) e, na janela, cancelar
               o boleto ou pedir a baixa.
               B5d: janela Remessa e o lembrete da remessa que falta enviar (js/cob/remessa.js).
               B6b: enviar por e-mail ao cliente os marcados ou o da janela (js/cob/boleto-email.js).
               B6c: segunda via do vencido na janela do boleto: valor com multa e juros no dia
               escolhido, que vai também no PDF e no e-mail. A conta é do banco (SEGUNDA_VIA).
               B5e: janela Retorno e o aviso dos títulos que esperam alguém resolver (js/cob/retorno.js).
               B7f: janela e aviso da API do Sicredi (js/cob/sicredi.js), Reenviar na janela do boleto e a lista que
               se atualiza sozinha enquanto há boleto a caminho do banco.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const SITUACAO = BoletoIcone.SITUACAO;   // nome e cor: os mesmos do ícone na movimentação (B5f)
  const QUADROS = [
    ['EMITIDO', 'A enviar ao banco', 'contador-aberto', 'Emitidos no SisCMJ que ainda não foram ao banco.'],
    ['ENVIADO', 'Sem resposta', 'contador-a-vencer', 'Já foram ao banco, que ainda não respondeu.'],
    ['REGISTRADO', 'Registrados', 'contador-entradas', 'O banco aceitou: o cliente pode pagar. Inclui os vencidos.'],
    ['VENCIDOS', 'Vencidos', 'contador-vencidas', 'Ainda valem, mas o vencimento já passou.'],
    ['PAGO_PENDENTE', 'Pagos, falta baixar', 'contador-minhas', 'O banco já informou o pagamento, e a parcela ainda não foi baixada no contas a receber.'],
    ['BAIXA_PEDIDA', 'Baixa pedida', 'contador-pendencia', 'O pedido de baixa vai ao banco (na próxima remessa ou sozinho, pela API) e espera a confirmação.'],
    ['RECUSADO', 'Recusados', 'contador-vencidas', 'O banco não aceitou. A parcela está livre: corrija e emita outro.']
  ];
  const TITULO = 'Relação de boletos';
  let usado = null;      // filtros da última busca (as páginas e as saídas usam estes)
  let descricao = [];
  let total = 0;
  let pagina = 1;
  let pedidoAtual = 0;
  let marcados = new Set();   // boletos da página marcados para imprimir ou enviar
  const podeImprimir = acoes.has('IMPRIMIR');
  const podeBaixar = acoes.has('EXPORTAR');
  const podeEnviar = acoes.has('ENVIAR');
  const AINDA_VALE = ['EMITIDO', 'ENVIADO', 'REGISTRADO'];   // os que podem ser impressos ou cancelados
  const situacaoDe = (l) => SITUACAO[l.SITUACAO] || [l.SITUACAO, ''];
  const juntar = (...partes) => partes.filter(Boolean).join(' · ');

  // ------------------------------------------------------------- busca
  const lerFiltros = () => ({
    situacao: $('situacao').value, empresa: $('empresa').value, campoData: $('campo-data').value, de: $('de').value, ate: $('ate').value,
    ambiente: $('ambiente').value, ordem: $('ordem').value, busca: $('busca').value.trim()
  });

  /** repetir = true: mesma busca de antes, com os quadros de novo (depois de emitir ou cancelar). */
  async function carregar(paginaPedida, repetir) {
    const pedido = ++pedidoAtual;
    const mesmos = usado && (paginaPedida || repetir);
    const f = mesmos ? usado : lerFiltros();
    const texto = mesmos ? descricao : Saidas.filtrosDoForm($('filtros'));
    const [r, q] = await Promise.all([Api.get('/api/cob/boletos', { ...f, pagina: paginaPedida || 1 }), paginaPedida ? null : Api.get('/api/cob/boletos/resumo', f)]);
    if (pedido !== pedidoAtual) return;
    if (!(await Mensagens.tratar(r, { foco: $('de') }))) return;
    usado = f;
    descricao = texto;
    pagina = paginaPedida || 1;
    if (q && q.sucesso) quadros(q.dados || {});
    desenhar(r.dados || []);
    if (!paginaPedida) { lembrarRemessa(); lembrarRetorno(); lembrarSicredi(); }
  }

  // ------------------------------------------------------------- remessa (B5d)
  const lembrarRemessa = () => Remessa.lembrar($('lembrete-remessa'), acoes.has('ENVIAR') ? abrirRemessa : null);
  async function abrirRemessa() { if (await Remessa.abrir()) await carregar(null, true); }

  // ------------------------------------------------------------- retorno (B5e)
  const lembrarRetorno = () => Retorno.lembrar($('lembrete-retorno'), acoes.has('IMPORTAR') ? abrirRetorno : null);
  async function abrirRetorno() { if (await Retorno.abrir()) await carregar(null, true); }

  // ------------------------------------------------------------- API do Sicredi (B7f)
  let relogio = 0;
  let voltas = 0;
  let caminho = 0;   // pedidos a caminho do banco na última olhada
  async function lembrarSicredi() {
    clearTimeout(relogio);
    voltas = 0;
    caminho = await SicrediApi.lembrar($('lembrete-sicredi'), $('botao-sicredi'), abrirSicredi);
    acompanhar();
  }
  /** Com boleto a caminho, olha de novo a cada 4 segundos, por até 2 minutos; mudou, refaz a lista. */
  function acompanhar() {
    clearTimeout(relogio);
    if (!caminho || voltas >= 30) return;
    relogio = setTimeout(async () => {
      voltas++;
      const antes = caminho;
      caminho = await SicrediApi.lembrar($('lembrete-sicredi'), $('botao-sicredi'), abrirSicredi);
      // nunca mexe na lista com uma janela aberta, com boletos marcados ou com alguém no filtro ou nas linhas
      const livre = !document.querySelector('dialog[open]') && !marcados.size && !$('filtros').contains(document.activeElement) && !$('linhas').contains(document.activeElement);
      if (caminho < antes && livre) await carregar(null, true);
      else acompanhar();
    }, 4000);
  }
  async function abrirSicredi() { if (await SicrediApi.abrir()) await carregar(null, true); else await lembrarSicredi(); }

  // ------------------------------------------------------------- quadros do alto
  function quadros(d) {
    const s = $('empresa');
    if (s.options.length === 1) for (const e of JSON.parse(d.EMPRESAS || '[]')) s.append(new Option(e.nome, String(e.id)));
    $('quadros').replaceChildren(...QUADROS.filter(([id]) => id !== 'PAGO_PENDENTE' || d.QTD_PAGO_PENDENTE).map(([id, rotulo, classe, dica]) => {
      const ativo = usado.situacao === id;
      const b = Util.el('button', 'contador ' + classe + (ativo ? ' ativo' : ''));
      b.type = 'button';
      b.dataset.situacao = id;
      b.dataset.dica = dica + (ativo ? ' Clique para voltar aos que ainda valem.' : ' Clique para ver só estes.');
      b.setAttribute('aria-pressed', String(ativo));
      const qtd = Number(d['QTD_' + id] || 0);
      b.append(Util.el('span', 'contador-rotulo', rotulo), Util.el('span', 'contador-valor', qtd.toLocaleString('pt-BR')), Util.el('span', 'contador-qtd', 'R$ ' + Util.moeda(d['VALOR_' + id])));
      b.addEventListener('click', async () => {
        $('situacao').value = ativo ? 'ATIVOS' : id;
        await carregar();
        document.querySelector('#quadros [data-situacao="' + id + '"]')?.focus();
      });
      return b;
    }));
  }

  // ------------------------------------------------------------- lista
  function celula(classe, texto, sub) {
    const td = Util.el('td', classe, texto || '');
    if (sub) td.append(Util.el('span', 'sub', sub));
    return td;
  }
  function etiquetas(l) {
    const [nome, classe] = situacaoDe(l);
    const partes = [Util.el('span', 'situacao ' + classe, nome)];
    if (l.PAGO_PENDENTE) partes.push(Util.el('span', 'etiqueta-pendencia', 'Pago, falta baixar'));
    else if (l.VENCIDO) partes.push(Util.el('span', 'situacao situacao-vencida', 'Vencido'));
    if (l.HOMOLOGACAO) partes.push(Util.el('span', 'etiqueta', 'Homologação'));
    if (l.PAGO_PENDENTE) partes[1].dataset.dica = l.PAGO_PENDENTE;
    const div = Util.el('div', 'etiquetas');
    div.append(...partes);
    return div;
  }

  function desenhar(linhas) {
    const t = linhas[0] || { TOTAL_LINHAS: 0, TOTAL_VALOR: 0, POR_PAGINA: 1 };
    total = Number(t.TOTAL_LINHAS);
    const paginas = Math.max(1, Math.ceil(total / Number(t.POR_PAGINA)));
    const corpo = $('linhas');
    corpo.replaceChildren();
    marcados = new Set();
    for (const l of linhas) {
      const tr = Util.el('tr', 'clicavel' + (l.VENCIDO ? ' linha-vencida' : ''));
      tr.tabIndex = 0;
      tr.dataset.id = l.ID_BOLETO;
      tr.dataset.dica = 'Abre o boleto, com a linha do tempo.';
      const sit = Util.el('td');
      sit.append(etiquetas(l));
      const tdMarca = Util.el('td', 'col-marcar');
      if (AINDA_VALE.includes(l.SITUACAO)) {
        const m = document.createElement('input');
        m.type = 'checkbox';
        m.dataset.id = l.ID_BOLETO;
        m.setAttribute('aria-label', 'Marcar o boleto ' + l.NOSSO_NUMERO_TEXTO + ', ' + l.CLIENTE);
        m.addEventListener('change', () => { if (m.checked) marcados.add(l.ID_BOLETO); else marcados.delete(l.ID_BOLETO); tr.classList.toggle('linha-marcada', m.checked); contarMarcados(); });
        tdMarca.append(m);
      }
      tdMarca.addEventListener('click', (e) => e.stopPropagation());   // marcar não abre o boleto
      tr.append(tdMarca, celula('col-vencimento', Util.data(Util.dataIso(l.DT_VENCIMENTO))), celula(null, l.CLIENTE, l.EMPRESA), celula(null, l.NOSSO_NUMERO_TEXTO),
        celula(null, l.REFERENTE, juntar(l.DOCUMENTO && 'doc. ' + l.DOCUMENTO, 'parcela ' + l.PARCELA + '/' + l.QTD_PARCELAS)), celula('numero', Util.moeda(l.VALOR)), sit);
      tr.addEventListener('click', () => abrir(l.ID_BOLETO));
      tr.addEventListener('keydown', (e) => { if (e.key === 'Enter' && e.target === tr) { e.preventDefault(); abrir(l.ID_BOLETO); } });
      corpo.append(tr);
    }
    if (!linhas.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', 'Nenhum boleto com esses filtros.');
      td.colSpan = 7;
      tr.append(td);
      corpo.append(tr);
    }
    const primeira = (pagina - 1) * Number(t.POR_PAGINA) + 1;
    $('contagem').textContent = total ? 'Boletos ' + primeira.toLocaleString('pt-BR') + ' a ' + (primeira + linhas.length - 1).toLocaleString('pt-BR') + ' de ' + total.toLocaleString('pt-BR')
      + ' · Total R$ ' + Util.moeda(t.TOTAL_VALOR) + (linhas.some((l) => l.HOMOLOGACAO) ? ' (sem os de homologação)' : '') : '';
    $('paginacao').hidden = paginas <= 1;
    $('pagina-texto').textContent = 'Página ' + pagina.toLocaleString('pt-BR') + ' de ' + paginas.toLocaleString('pt-BR');
    $('pagina-anterior').disabled = pagina <= 1;
    $('pagina-proxima').disabled = pagina >= paginas;
    contarMarcados();
  }

  // ------------------------------------------------------------- marcados para imprimir
  const caixas = () => [...$('linhas').querySelectorAll('.col-marcar input')];
  function contarMarcados() {
    const n = marcados.size;
    const t = $('marcar-todos');
    const todos = caixas().length;
    t.disabled = !todos;
    t.checked = n > 0 && n === todos;
    t.indeterminate = n > 0 && n < todos;
    $('barra-marcadas').hidden = !n;
    $('marcadas-texto').textContent = n === 1 ? '1 boleto marcado' : n + ' boletos marcados';
  }
  function marcarTodos(sim) {
    for (const m of caixas()) if (m.checked !== sim) { m.checked = sim; m.dispatchEvent(new Event('change')); }
  }
  async function tirarMarcados(acao) {
    if (await BoletoPdf.sair([...marcados], acao)) marcarTodos(false);
  }
  async function enviarMarcados() {
    const feitos = await BoletoEmail.enviar([...marcados]);
    if (!feitos) return;
    const ids = new Set(feitos.map(Number));   // B6d: o que não saiu continua marcado
    for (const m of caixas()) if (m.checked && ids.has(Number(m.dataset.id))) { m.checked = false; m.dispatchEvent(new Event('change')); }
  }

  // ------------------------------------------------------------- janela do boleto e linha do tempo
  const SAIDA = { IMPRIMIR: 'Impresso', EXPORTAR: 'Baixado em PDF', ENVIAR: 'Enviado por e-mail' };
  /** Mudanças de situação e saídas do boleto, juntas, da mais antiga para a mais nova. */
  function acontecimentos(b) {
    const lista = [
      ...JSON.parse(b.HISTORICO || '[]').map((h) => ({ data: h.data, usuario: h.usuario, situacao: h.depois, titulo: h.antes ? (SITUACAO[h.depois] || [h.depois])[0] : 'Emitido', texto: h.antes ? h.motivo : '' })),
      ...JSON.parse(b.SAIDAS || '[]').map((s) => ({ data: s.data, usuario: s.usuario, titulo: (SAIDA[s.acao] || s.acao) + (s.conferencia ? ' (via de conferência)' : ''), texto: s.destinatarios ? 'Para: ' + s.destinatarios : '' }))
    ];
    return lista.map((x, i) => ({ ...x, i })).sort((x, y) => String(x.data).localeCompare(String(y.data)) || x.i - y.i);
  }

  /** Segunda via do vencido: quadro com o dia do pagamento e a conta. dia() = data escolhida, ou null se não serve. */
  function segundaVia(id, inicial) {
    let atual = inicial, pedido = 0;
    const quadro = Util.el('section', 'segunda-via');
    quadro.id = 'bo-segunda-via';
    quadro.setAttribute('aria-label', 'Segunda via atualizada');
    const campo = Util.el('label', 'campo', 'Valor para pagar em');
    campo.dataset.dica = 'Dia em que o cliente vai pagar. Muda a multa e os juros aqui, no PDF e no e-mail. De hoje até um ano.';
    const data = document.createElement('input');
    data.type = 'date';
    data.id = 'bo-pagar-em';
    data.value = data.min = inicial.data;
    data.max = (Number(inicial.data.slice(0, 4)) + 1) + inicial.data.slice(4).replace('-02-29', '-02-28');
    data.required = true;
    campo.append(data);
    const conta = Util.el('div', 'segunda-via-conta');
    conta.setAttribute('role', 'status');
    const nota = Util.el('p', 'segunda-via-nota', 'É o mesmo boleto, só pelo código de barras: o PIX vale até o vencimento. Quem cobra o valor certo é o banco, na hora do pagamento.');
    function desenhar() {
      const dias = atual.dias === 1 ? '1 dia' : atual.dias + ' dias';
      conta.replaceChildren(...[['Boleto', atual.valor], ['Multa', atual.multa], ['Juros (' + dias + ')', atual.juros], ['Total', atual.total]].map(([rotulo, v]) => {
        const d = Util.el('div', rotulo === 'Total' ? 'segunda-via-total' : null);
        d.append(Util.el('span', 'sub', rotulo), Util.el('strong', null, 'R$ ' + Util.moeda(v)));
        return d;
      }));
    }
    const semConta = (texto) => conta.replaceChildren(Util.el('span', 'sub', texto));
    data.addEventListener('change', async () => {
      const meu = ++pedido;
      atual = null;
      if (!data.validity.valid) { semConta('Escolha um dia, de hoje até ' + Util.data(data.max) + '.'); return; }   // digitando o ano, a data passa por valores incompletos
      semConta('Calculando…');
      const r = await Api.get('/api/cob/boletos/' + encodeURIComponent(id), { pagarEm: data.value });
      if (meu !== pedido || !quadro.isConnected) return;
      const nova = r.sucesso && r.dados.SEGUNDA_VIA ? JSON.parse(r.dados.SEGUNDA_VIA) : null;
      if (!nova) { semConta(r.sucesso ? 'Este boleto não tem mais segunda via: feche e abra de novo.' : r.mensagem); return; }
      atual = nova;
      desenhar();
    });
    desenhar();
    quadro.append(campo, conta, nota);
    return { quadro, campo: data, dia: () => (atual ? atual.data : null) };
  }

  let abrindo = false;
  async function abrir(id) {
    if (abrindo || document.getElementById('janela-boleto')) return;
    abrindo = true;   // são duas leituras: dois cliques não abrem duas janelas
    try { await janelaBoleto(id); } finally { abrindo = false; }
  }
  async function janelaBoleto(id) {
    const r = await Api.get('/api/cob/boletos/' + encodeURIComponent(id));
    if (!(await Mensagens.tratar(r))) return;
    const b = r.dados;
    const janela = Util.el('dialog', 'janela janela-boleto');
    janela.id = 'janela-boleto';
    janela.setAttribute('aria-labelledby', 'bo-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, 'Boleto ' + b.NOSSO_NUMERO_TEXTO);
    h2.id = 'bo-titulo';
    topo.append(h2);
    const passou = ['EMITIDO', 'ENVIADO', 'REGISTRADO'].includes(b.SITUACAO) && Util.dataIso(b.DT_VENCIMENTO) < new Date().toLocaleDateString('sv-SE');
    janela.append(topo, etiquetas({ ...b, VENCIDO: passou }));
    if (b.PAGO_PENDENTE) janela.append(Util.el('div', 'aviso-faixa', b.PAGO_PENDENTE));
    if (b.CANAL === 'API' && ['EMITIDO', 'ENVIADO', 'BAIXA_PEDIDA'].includes(b.SITUACAO)) {
      const faixa = await SicrediApi.doBoleto(id, async () => { janela.close(); await carregar(null, true); });
      if (faixa) janela.append(faixa);
    }
    if (b.HOMOLOGACAO) janela.append(Util.el('div', 'aviso-faixa', 'Boleto de homologação: só para o Sicredi conferir. Não vale como cobrança.'));

    const via = b.SEGUNDA_VIA ? segundaVia(id, JSON.parse(b.SEGUNDA_VIA)) : null;
    /** Dia do pagamento para o PDF e o e-mail; false = a data escolhida não serve (já avisou). */
    async function diaEscolhido() {
      if (!via) return undefined;
      const dia = via.dia();
      if (dia) return dia;
      await Mensagens.alerta('Escolha o dia do pagamento, de hoje até ' + Util.data(via.campo.max) + ', e espere a conta aparecer.', 'ATENCAO', { foco: via.campo });
      return false;
    }
    if (passou && !via && b.SITUACAO === 'REGISTRADO' && !b.HOMOLOGACAO && !b.PAGO_PENDENTE)
      janela.append(Util.el('div', 'aviso-faixa', 'O vencimento caiu em dia sem expediente no banco: dá para pagar até ' + Util.data(Util.dataIso(b.DT_LIMITE)) + ', sem multa nem juros.'));

    const perc = (v) => Util.moeda(v) + '%';
    const campos = [
      ['Empresa', b.EMPRESA], ['Cliente', juntar(b.PAGADOR_NOME, b.PAGADOR_CPF_CNPJ)], ['Referente', juntar(b.REFERENTE, b.DOCUMENTO && 'doc. ' + b.DOCUMENTO, 'parcela ' + b.PARCELA + '/' + b.QTD_PARCELAS)],
      ['Valor', 'R$ ' + Util.moeda(b.VALOR)], ['Vencimento', Util.data(Util.dataIso(b.DT_VENCIMENTO))], ['Emissão', Util.data(Util.dataIso(b.DT_EMISSAO))],
      ['Multa e juros', 'multa ' + perc(b.MULTA_PERC) + ', juros ' + perc(b.JUROS_MES_PERC) + ' ao mês']
    ];
    // linha digitável só do boleto que o cliente pode pagar: antes do registro, o banco recusa o pagamento
    const pagavel = b.SITUACAO === 'REGISTRADO' && !b.HOMOLOGACAO && !b.PAGO_PENDENTE;
    const tabela = Util.el('table', 'tabela');
    const corpo = Util.el('tbody');
    for (const [rotulo, v] of campos) {
      const tr = Util.el('tr');
      const th = Util.el('th', null, rotulo);
      th.scope = 'row';
      tr.append(th, Util.el('td', null, v));
      corpo.append(tr);
    }
    if (pagavel) {
      const tr = Util.el('tr');
      const th = Util.el('th', null, 'Linha digitável');
      th.scope = 'row';
      const td = Util.el('td');
      const copiar = Util.el('button', 'botao botao-pequeno', 'Copiar');
      copiar.type = 'button';
      copiar.id = 'bo-copiar';
      copiar.dataset.dica = 'Copia a linha digitável, só os números.';
      copiar.addEventListener('click', async () => {
        try { await navigator.clipboard.writeText(b.LINHA_DIGITAVEL); copiar.textContent = 'Copiada'; setTimeout(() => { copiar.textContent = 'Copiar'; }, 2000); }
        catch { await Mensagens.alerta('O navegador não deixou copiar. Selecione os números e use Ctrl+C.', 'ATENCAO'); }
      });
      td.append(Util.el('span', 'boleto-linha', b.LINHA_DIGITAVEL_TEXTO), copiar);
      tr.append(th, td);
      corpo.append(tr);
    }
    tabela.append(corpo);

    const tempo = Util.el('ol', 'linha-tempo');
    tempo.id = 'bo-tempo';
    function desenharTempo(dados) {
      tempo.replaceChildren(...acontecimentos(dados).map((a) => {
        const li = Util.el('li', a.situacao ? null : 'linha-tempo-saida');
        li.append(Util.el('strong', null, a.titulo), Util.el('span', 'sub', Util.dataHora(a.data) + ' · ' + a.usuario));
        if (a.texto) li.append(Util.el('div', null, a.texto));
        return li;
      }));
    }
    desenharTempo(b);
    const rolagem = Util.el('div', 'rolagem');
    if (via) rolagem.append(via.quadro);
    rolagem.append(tabela, Util.el('h3', null, 'Linha do tempo'), tempo);

    const barra = Util.el('div', 'janela-botoes');
    const conta = Util.el('a', 'botao', 'Abrir a conta a receber');
    conta.href = '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(b.ID_LANCAMENTO) + '#parcelas';
    conta.target = '_blank';
    conta.rel = 'noopener';
    conta.dataset.dica = 'Abre a conta deste boleto em outra aba.';
    const fechar = Util.el('button', 'botao botao-principal', 'Fechar');
    fechar.type = 'button';
    fechar.dataset.dica = 'Fecha a janela (Esc).';
    fechar.addEventListener('click', () => janela.close());
    barra.append(conta);
    const vale = AINDA_VALE.includes(b.SITUACAO);
    if (vale && acoes.has('CANCELAR') && !b.PAGO_PENDENTE) {
      const comoVai = b.CANAL === 'API' ? 'vai sozinho ao Sicredi, pela API' : 'vai na próxima remessa';
      const naHora = b.SITUACAO === 'EMITIDO' || b.HOMOLOGACAO;   // a mesma regra da COBR_Boleto_Cancelar
      const cancelar = Util.el('button', 'botao botao-perigo', naHora ? 'Cancelar boleto' : 'Pedir a baixa');
      cancelar.type = 'button';
      cancelar.id = 'bo-cancelar';
      cancelar.dataset.dica = naHora ? 'Cancela o boleto e libera a parcela para outro. Pede o motivo.' : 'O boleto já foi ao banco: registra o pedido de baixa, que ' + comoVai + '. Pede o motivo.';
      cancelar.addEventListener('click', async () => {
        const motivo = await Mensagens.pedirTexto(naHora ? 'Cancelar o boleto?' : 'Pedir a baixa do boleto?', 'Boleto ' + b.NOSSO_NUMERO_TEXTO + ', de ' + b.PAGADOR_NOME + ', R$ ' + Util.moeda(b.VALOR) + '. '
          + (naHora ? (b.HOMOLOGACAO ? 'É de homologação' : 'Ainda não foi ao banco') + ': é cancelado na hora, e a parcela fica livre para outro boleto.'
            : 'Já foi ao banco: o pedido de baixa ' + comoVai + ', e a parcela só fica livre quando o banco confirmar. Até lá, avise o cliente para não pagar.'),
          { rotulo: 'Motivo', obrigatorio: true, minimo: 5, botao: naHora ? 'Cancelar boleto' : 'Pedir a baixa', tipo: 'textarea', dica: 'Por que está cancelando. Obrigatório (pelo menos 5 letras). Fica na linha do tempo do boleto.' });
        if (motivo === null) return;
        cancelar.disabled = true;
        const c = await Api.post('/api/cob/boletos/' + id + '/cancelar', { motivo });
        cancelar.disabled = false;
        if (!(await Mensagens.tratar(c))) return;
        await Mensagens.concluido(c.mensagem);
        janela.close();
        await carregar(null, true);
      });
      barra.append(cancelar);
    }
    const atualizarTempo = async () => {   // a saída aparece na linha do tempo
      const novo = await Api.get('/api/cob/boletos/' + encodeURIComponent(id));
      if (novo.sucesso && janela.isConnected) desenharTempo(novo.dados);
    };
    if (pagavel && podeEnviar) {
      const m = Util.el('button', 'botao', 'Enviar por e-mail…');
      m.type = 'button';
      m.id = 'bo-email';
      m.dataset.dica = 'Abre o e-mail já preenchido para o cliente, com o boleto em PDF. Só sai ao clicar em Enviar.';
      m.addEventListener('click', async () => {
        const pagarEm = await diaEscolhido();
        if (pagarEm !== false && await BoletoEmail.enviar([b.ID_BOLETO], { pagarEm })) await atualizarTempo();
      });
      barra.append(m);
    }
    if (vale) {
      for (const [acao, pode, texto, dica] of [['EXPORTAR', podeBaixar, 'Baixar PDF', 'Baixa este boleto em PDF.'], ['IMPRIMIR', podeImprimir, 'Imprimir', 'Imprime este boleto. Na janela da impressora, use Tamanho real.']]) {
        if (!pode) continue;
        const s = Util.el('button', 'botao', texto);
        s.type = 'button';
        s.id = 'bo-' + acao.toLowerCase();
        s.dataset.dica = dica;
        s.addEventListener('click', async () => {
          const pagarEm = await diaEscolhido();
          if (pagarEm !== false && await BoletoPdf.sair([b.ID_BOLETO], acao, { onde: janela, pagarEm })) await atualizarTempo();
        });
        barra.append(s);
      }
    }
    barra.append(fechar);
    janela.append(rolagem, barra);
    janela.addEventListener('close', () => { janela.remove(); document.querySelector('#linhas tr[data-id="' + id + '"]')?.focus(); });
    document.body.append(janela);
    janela.showModal();
    fechar.focus();
  }

  // ------------------------------------------------------------- menu Saídas (a relação, não os boletos)
  const COLUNAS = [
    ['Vencimento', 'data', 11, (l) => Util.dataIso(l.DT_VENCIMENTO)], ['Emissão', 'data', 11, (l) => Util.dataIso(l.DT_EMISSAO)], ['Empresa', 'texto', 24, (l) => l.EMPRESA],
    ['Cliente', 'texto', 30, (l) => l.CLIENTE], ['Nosso número', 'texto', 13, (l) => l.NOSSO_NUMERO_TEXTO], ['Referente', 'texto', 30, (l) => l.REFERENTE],
    ['Parcela', 'centro', 9, (l) => l.PARCELA + '/' + l.QTD_PARCELAS], ['Situação', 'texto', 20, (l) => juntar(situacaoDe(l)[0], l.PAGO_PENDENTE ? 'pago, falta baixar' : l.VENCIDO && 'vencido', l.HOMOLOGACAO && 'homologação')],
    ['Valor', 'moeda', 14, (l) => l.VALOR]
  ];
  async function modelo(formato) {
    const r = await Api.get('/api/cob/boletos', { ...usado, tudo: true, formato });
    if (!(await Mensagens.tratar(r))) return null;
    const linhas = r.dados || [];
    if (!linhas.length) { await Mensagens.alerta('Nenhum boleto com esses filtros.'); return null; }
    const homologacao = linhas.some((l) => l.HOMOLOGACAO);
    return {
      titulo: TITULO, subtitulo: homologacao ? 'Boleto de homologação não vale como cobrança e não entra no total.' : '', arquivo: 'Boletos', orientacao: 'PAISAGEM', filtros: descricao,
      quadros: [{ rotulo: 'Boletos', valor: linhas.length, tipo: 'numero' }, { rotulo: 'Total', valor: linhas[0].TOTAL_VALOR, tipo: 'moeda' }],
      total: !homologacao, colunas: COLUNAS.map(([titulo, tipo, largura]) => ({ titulo, tipo, largura })), linhas: linhas.map((l) => COLUNAS.map((c) => c[3](l)))
    };
  }
  const temLista = async () => { if (usado) return true; await Mensagens.alerta('Clique em Mostrar antes.', 'ATENCAO', { foco: $('botao-mostrar') }); return false; };
  Saidas.ligar($('botao-saidas'), acoes, modelo, {
    antes: temLista,
    cabecalho: async () => {
      if (!(await temLista())) return null;
      if (!total) { await Mensagens.alerta('Nenhum boleto com esses filtros.'); return null; }
      return { titulo: TITULO, subtitulo: '', filtros: descricao, quantidade: total };
    }
  });

  // ------------------------------------------------------------- eventos
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
  $('botao-limpar').addEventListener('click', () => { $('filtros').reset(); carregar(); });
  $('botao-emitir').hidden = !acoes.has('INCLUIR');
  $('botao-emitir').addEventListener('click', async () => { if (await BoletoEmitir.abrir()) await carregar(null, true); });
  $('botao-remessa').hidden = !acoes.has('ENVIAR');
  $('botao-remessa').addEventListener('click', abrirRemessa);
  $('botao-retorno').hidden = !acoes.has('IMPORTAR');
  $('botao-retorno').addEventListener('click', abrirRetorno);
  $('botao-sicredi').addEventListener('click', abrirSicredi);
  $('tabela-boletos').classList.toggle('sem-marcar', !podeImprimir && !podeBaixar && !podeEnviar);
  $('marcadas-imprimir').hidden = !podeImprimir;
  $('marcadas-baixar').hidden = !podeBaixar;
  $('marcadas-email').hidden = !podeEnviar;
  $('marcadas-email').addEventListener('click', enviarMarcados);
  $('marcadas-imprimir').addEventListener('click', () => tirarMarcados('IMPRIMIR'));
  $('marcadas-baixar').addEventListener('click', () => tirarMarcados('EXPORTAR'));
  $('marcadas-limpar').addEventListener('click', () => marcarTodos(false));
  $('marcar-todos').addEventListener('change', (e) => marcarTodos(e.target.checked));
  $('pagina-anterior').addEventListener('click', () => { if (pagina > 1) carregar(pagina - 1); });
  $('pagina-proxima').addEventListener('click', () => carregar(pagina + 1));
  await carregar();
  const direto = parseInt(Util.parametro('id') || '0', 10);
  if (direto > 0) await abrir(direto);
});
