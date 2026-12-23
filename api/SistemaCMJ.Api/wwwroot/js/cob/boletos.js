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
               Emitir, cancelar e imprimir: B5c2. Remessa: B5d. Retorno: B5e.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const SITUACAO = {
    EMITIDO: ['A enviar ao banco', 'situacao-aberta'], ENVIADO: ['Enviado, sem resposta', 'situacao-pendente'], REGISTRADO: ['Registrado', 'situacao-ativo'],
    BAIXA_PEDIDA: ['Baixa pedida', 'situacao-parcial'], RECUSADO: ['Recusado pelo banco', 'situacao-vencida'], LIQUIDADO: ['Pago', 'situacao-paga'],
    BAIXADO: ['Baixado no banco', 'situacao-inativo'], CANCELADO: ['Cancelado', 'situacao-inativo']
  };
  const QUADROS = [
    ['EMITIDO', 'A enviar ao banco', 'contador-aberto', 'Emitidos no SisCMJ que ainda não foram numa remessa.'],
    ['ENVIADO', 'Sem resposta', 'contador-a-vencer', 'Já foram na remessa. O banco ainda não respondeu.'],
    ['REGISTRADO', 'Registrados', 'contador-entradas', 'O banco aceitou: o cliente pode pagar. Inclui os vencidos.'],
    ['VENCIDOS', 'Vencidos', 'contador-vencidas', 'Ainda valem, mas o vencimento já passou.'],
    ['PAGO_PENDENTE', 'Pagos, falta baixar', 'contador-minhas', 'O banco já informou o pagamento, e a parcela ainda não foi baixada no contas a receber.'],
    ['BAIXA_PEDIDA', 'Baixa pedida', 'contador-pendencia', 'O pedido de baixa vai na próxima remessa ou espera o banco confirmar.'],
    ['RECUSADO', 'Recusados', 'contador-vencidas', 'O banco não aceitou. A parcela está livre: corrija e emita outro.']
  ];
  const TITULO = 'Relação de boletos';
  let usado = null;      // filtros da última busca (as páginas e as saídas usam estes)
  let descricao = [];
  let total = 0;
  let pagina = 1;
  let pedidoAtual = 0;
  const situacaoDe = (l) => SITUACAO[l.SITUACAO] || [l.SITUACAO, ''];
  const juntar = (...partes) => partes.filter(Boolean).join(' · ');

  // ------------------------------------------------------------- busca
  const lerFiltros = () => ({
    situacao: $('situacao').value, empresa: $('empresa').value, campoData: $('campo-data').value, de: $('de').value, ate: $('ate').value,
    ambiente: $('ambiente').value, ordem: $('ordem').value, busca: $('busca').value.trim()
  });

  async function carregar(paginaPedida) {
    const pedido = ++pedidoAtual;
    const f = paginaPedida ? usado : lerFiltros();
    const texto = paginaPedida ? descricao : Saidas.filtrosDoForm($('filtros'));
    const [r, q] = await Promise.all([Api.get('/api/cob/boletos', { ...f, pagina: paginaPedida || 1 }), paginaPedida ? null : Api.get('/api/cob/boletos/resumo', f)]);
    if (pedido !== pedidoAtual) return;
    if (!(await Mensagens.tratar(r, { foco: $('de') }))) return;
    usado = f;
    descricao = texto;
    pagina = paginaPedida || 1;
    if (q && q.sucesso) quadros(q.dados || {});
    desenhar(r.dados || []);
  }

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
    for (const l of linhas) {
      const tr = Util.el('tr', 'clicavel' + (l.VENCIDO ? ' linha-vencida' : ''));
      tr.tabIndex = 0;
      tr.dataset.id = l.ID_BOLETO;
      tr.dataset.dica = 'Abre o boleto, com a linha do tempo.';
      const sit = Util.el('td');
      sit.append(etiquetas(l));
      tr.append(celula('col-vencimento', Util.data(Util.dataIso(l.DT_VENCIMENTO))), celula(null, l.CLIENTE, l.EMPRESA), celula(null, l.NOSSO_NUMERO_TEXTO),
        celula(null, l.REFERENTE, juntar(l.DOCUMENTO && 'doc. ' + l.DOCUMENTO, 'parcela ' + l.PARCELA + '/' + l.QTD_PARCELAS)), celula('numero', Util.moeda(l.VALOR)), sit);
      tr.addEventListener('click', () => abrir(l.ID_BOLETO));
      tr.addEventListener('keydown', (e) => { if (e.key === 'Enter' && e.target === tr) { e.preventDefault(); abrir(l.ID_BOLETO); } });
      corpo.append(tr);
    }
    if (!linhas.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', 'Nenhum boleto com esses filtros.');
      td.colSpan = 6;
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

  async function abrir(id) {
    if (document.getElementById('janela-boleto')) return;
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
    if (b.HOMOLOGACAO) janela.append(Util.el('div', 'aviso-faixa', 'Boleto de homologação: só para o Sicredi conferir. Não vale como cobrança.'));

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
    for (const a of acontecimentos(b)) {
      const li = Util.el('li', a.situacao ? null : 'linha-tempo-saida');
      li.append(Util.el('strong', null, a.titulo), Util.el('span', 'sub', Util.dataHora(a.data) + ' · ' + a.usuario));
      if (a.texto) li.append(Util.el('div', null, a.texto));
      tempo.append(li);
    }
    const rolagem = Util.el('div', 'rolagem');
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
    barra.append(conta, fechar);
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
  $('pagina-anterior').addEventListener('click', () => { if (pagina > 1) carregar(pagina - 1); });
  $('pagina-proxima').addEventListener('click', () => carregar(pagina + 1));
  await carregar();
  const direto = parseInt(Util.parametro('id') || '0', 10);
  if (direto > 0) await abrir(direto);
});
