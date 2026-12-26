/* =============================================================================
   SistemaCMJ - js/imob/empreendimento.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 25/12/2026 (etapa I3a)
   Descrição : Ficha do empreendimento (IMB-0002, permissões de
               IMOB_EMPREENDIMENTO): incluir, alterar, desativar, reativar e
               excluir (lixeira); centro de custo do tipo obra (a empresa vem
               dele); CEP preenche o endereço; limite da entrega com a carência;
               blocos; conferência do cadastro; logomarca (anexo do tipo
               Logomarca); Anexos e Histórico. Gravar pode pedir a confirmação de
               avisos (ex.: à venda sem o registro da incorporação). Validações
               de verdade ficam na IMOB_Empreendimento_Gravar.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const ITEM = 'IMOB_EMPREENDIMENTO';
  const URL_OBRA = '/api/imob/empreendimentos';
  const idObra = parseInt(Util.parametro('id') || '0', 10) || null;
  const ficha = (aba = '') => '/imob/empreendimento.html?id=' + encodeURIComponent(idObra) + aba;
  const TEXTOS = { nome: 'NOME', tipo: 'TIPO', situacao: 'SITUACAO', cep: 'CEP', logradouro: 'LOGRADOURO', numero: 'NUMERO', complemento: 'COMPLEMENTO',
    bairro: 'BAIRRO', cidade: 'CIDADE', uf: 'UF', matricula: 'MATRICULA', cartorio: 'CARTORIO', registroIncorporacao: 'REGISTRO_INCORPORACAO', cno: 'CNO',
    regimeTributacao: 'REGIME_TRIBUTACAO', descricaoContrato: 'DESCRICAO_CONTRATO', observacao: 'OBSERVACAO' };
  const DATAS = { dtRegistro: 'DT_REGISTRO', dtInicio: 'DT_INICIO', dtEntregaPrevista: 'DT_ENTREGA_PREVISTA', dtHabiteSe: 'DT_HABITE_SE', dtEntrega: 'DT_ENTREGA', dtRegimeInicio: 'DT_REGIME_INICIO' };
  // casas = null: número inteiro
  const NUMEROS = { qtdUnidadesPrevista: ['QTD_UNIDADES_PREVISTA', null], carenciaDias: ['CARENCIA_DIAS', null], areaTerreno: ['AREA_TERRENO', 4],
    areaConstruida: ['AREA_CONSTRUIDA', 4], comissaoPerc: ['COMISSAO_PERC', 2] };
  let sujo = false;
  let ativo = true;
  let naLixeira = false;
  let podeEditar = idObra ? acoes.has('ALTERAR') : acoes.has('INCLUIR');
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
      const prox = visiveis[(visiveis.indexOf(a) + (e.key === 'ArrowRight' ? 1 : visiveis.length - 1)) % visiveis.length];
      prox.focus();
      abrirAba(prox);
    });
  });
  /** Leva a pessoa ao campo, abrindo a aba em que ele está. */
  function irPara(campo) {
    const painel = campo.closest('.painel-aba');
    if (painel && painel.hidden) abrirAba($(painel.getAttribute('aria-labelledby')));
    return campo;
  }

  // ---------- Centro de custo (a empresa vem dele) ----------
  const seletorCentro = Seletor.criar($('seletor-centro'), {
    tipo: 'CENTRO', filtro: 'OBRA', rotulo: 'Centro de custo da obra',
    dica: 'Obrigatório. Centro de custo do tipo Obra; a empresa vem dele. Cada obra usa um centro só. Depois de ter unidades, não muda mais.',
    aoMudar: (id, item) => {
      sujo = true;
      mostrarEmpresa(item ? item.COMPLEMENTO : '');
      if (item && !$('nome').value.trim()) $('nome').value = item.DESCRICAO.replace(/^\s*\d+\s*-\s*/, '');
    }
  });
  const mostrarEmpresa = (nome) => { $('empresa-obra').textContent = nome ? 'Empresa: ' + nome : ''; };

  // ---------- Números, índices e prazo ----------
  const formatar = (v, casas) => (v === null || v === undefined ? '' : casas === null ? String(v)
    : Number(v).toLocaleString('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: casas }));
  /** Número do campo; vazio = null; inválido = NaN. */
  function lerNumero(id) {
    const texto = $(id).value.trim();
    if (!texto) return null;
    if (NUMEROS[id][1] === null) return /^\d{1,5}$/.test(texto) ? Number(texto) : NaN;
    return Util.lerMoeda(texto);
  }
  async function carregarIndices(e) {
    const r = await Api.get('/api/cad/indices');
    const indices = r.sucesso ? r.dados || [] : [];
    for (const [campo, id, codigo] of [['idIndiceObra', e && e.ID_INDICE_OBRA, e && e.INDICE_OBRA_CODIGO], ['idIndiceApos', e && e.ID_INDICE_APOS, e && e.INDICE_APOS_CODIGO]]) {
      const sel = $(campo);
      for (const i of indices) sel.append(new Option(i.CODIGO, i.ID_INDICE));
      if (id && !indices.some((i) => i.ID_INDICE === id)) sel.append(new Option(codigo + ' (desativado)', id));
      sel.value = id ? String(id) : '';
    }
  }
  function mostrarLimite() {
    const dias = lerNumero('carenciaDias');
    const entrega = $('dtEntregaPrevista').value;
    let texto = '–';
    if (entrega && !Number.isNaN(dias)) {
      const d = new Date(entrega + 'T00:00:00');
      d.setDate(d.getDate() + (dias || 0));
      if (!isNaN(d)) texto = d.toLocaleDateString('pt-BR');
    }
    $('limite-entrega').textContent = texto;
  }
  for (const id of ['carenciaDias', 'dtEntregaPrevista']) $(id).addEventListener('input', mostrarLimite);

  // ---------- Blocos ----------
  const botao = (texto, dica, classe, acao) => {
    const b = Util.el('button', 'botao' + (classe ? ' ' + classe : ''), texto);
    b.type = 'button';
    b.dataset.dica = dica;
    b.addEventListener('click', acao);
    return b;
  };
  async function carregarBlocos() {
    const r = await Api.get(URL_OBRA + '/' + idObra + '/blocos');
    if (!(await Mensagens.tratar(r))) return;
    const blocos = r.dados || [];
    const corpo = $('linhas-blocos');
    corpo.replaceChildren();
    if (!blocos.length) {
      const td = Util.el('td', 'vazio', 'Nenhum bloco cadastrado nesta obra.');
      td.colSpan = 5;
      const tr = Util.el('tr');
      tr.append(td);
      corpo.append(tr);
    }
    const editavel = !naLixeira && ativo;
    for (const b of blocos) {
      const sit = Util.el('td');
      sit.append(Util.el('span', 'situacao ' + (b.ATIVO ? 'situacao-ativo' : 'situacao-inativo'), b.ATIVO ? 'Ativo' : 'Desativado'));
      const barra = Util.el('div', 'acoes-linha');
      const por = (texto, dica, acao) => { const x = botao(texto, dica, 'botao-pequeno', acao); x.setAttribute('aria-label', texto + ' o bloco ' + b.NOME); barra.append(x); };
      if (editavel && acoes.has('ALTERAR')) por('Alterar', 'Muda o nome ou a ordem do bloco.', () => janelaBloco(b));
      if (editavel && acoes.has('DESATIVAR')) {
        if (b.ATIVO) por('Desativar', 'Tira o bloco das escolhas. Só sem unidades e vagas ativas.', () => situacaoBloco(b, false));
        else por('Reativar', 'Volta o bloco para as escolhas.', () => situacaoBloco(b, true));
      }
      if (editavel && acoes.has('EXCLUIR')) por('Excluir', 'Manda o bloco para a lixeira. Só sem unidades e vagas.', () => excluirBloco(b));
      const td = Util.el('td');
      td.append(barra);
      const tr = Util.el('tr');
      tr.append(Util.el('td', 'numero', String(b.ORDEM)), Util.el('td', 'forte', b.NOME), Util.el('td', 'numero', String(b.QTD_UNIDADES)), sit, td);
      corpo.append(tr);
    }
    $('aba-blocos').textContent = 'Blocos' + (blocos.length ? ' (' + blocos.length + ')' : '');
  }

  function janelaBloco(b) {
    let ocupado = false;
    const janela = document.createElement('dialog');
    janela.className = 'janela';
    janela.id = 'janela-bloco';
    janela.setAttribute('aria-labelledby', 'bloco-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, b ? 'Alterar bloco' : 'Incluir bloco');
    h2.id = 'bloco-titulo';
    topo.append(h2);
    const campo = (rotulo, dica, id, valor, max) => {
      const l = Util.el('label', 'campo janela-campo', rotulo);
      l.dataset.dica = dica;
      const i = document.createElement('input');
      i.id = id;
      i.maxLength = max;
      i.autocomplete = 'off';
      i.value = valor;
      l.append(i);
      janela.append(l);
      return i;
    };
    janela.append(topo);
    const nome = campo('Nome *', 'Obrigatório. Nome do bloco ou torre (ex.: Torre I). Não repete na mesma obra.', 'bloco-nome', b ? b.NOME : '', 40);
    const ordem = campo('Ordem', 'Posição do bloco nas listas. O menor número vem primeiro.', 'bloco-ordem', b ? String(b.ORDEM) : '0', 5);
    ordem.inputMode = 'numeric';
    const fechar = () => { janela.close(); janela.remove(); };
    async function gravar() {
      if (ocupado) return;
      if (!nome.value.trim()) { await Mensagens.alerta('Informe o nome do bloco.', 'ATENCAO', { foco: nome }); return; }
      if (!/^\d{0,5}$/.test(ordem.value.trim())) { await Mensagens.alerta('Ordem: informe só números.', 'ATENCAO', { foco: ordem }); return; }
      ocupado = true;
      try {
        if (!(await Mensagens.confirmar('Gravar?', 'Confirma a gravação do bloco ' + nome.value.trim() + '?', 'Gravar'))) return;
        const r = await Api.post(URL_OBRA + '/' + idObra + '/blocos', { idBloco: b ? b.ID_BLOCO : null, nome: nome.value, ordem: Number(ordem.value.trim() || 0) });
        if (!(await Mensagens.tratar(r, { foco: nome }))) return;
        fechar();
        await Mensagens.concluido(r.mensagem || 'Bloco gravado.');
        await atualizarPartes();
      } finally { ocupado = false; }
    }
    const barra = Util.el('div', 'janela-botoes');
    barra.append(botao('Cancelar', 'Fecha sem gravar (Esc).', '', fechar), botao('Gravar', 'Grava o bloco. Pede confirmação antes.', 'botao-principal', gravar));
    janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); if (!ocupado) fechar(); });
    janela.append(barra);
    document.body.append(janela);
    janela.showModal();
    nome.focus();
  }
  async function situacaoBloco(b, reativar) {
    if (!(await Mensagens.confirmar(reativar ? 'Reativar bloco?' : 'Desativar bloco?', b.NOME + (reativar ? ' volta para as escolhas.' : ' sai das escolhas, mas continua no histórico.'), reativar ? 'Reativar' : 'Desativar'))) return;
    const r = await Api.post('/api/imob/blocos/' + b.ID_BLOCO + '/excluir', { reativar });
    if (!(await Mensagens.tratar(r))) return;
    await Mensagens.concluido(r.mensagem);
    await atualizarPartes();
  }
  async function excluirBloco(b) {
    const motivo = await Mensagens.pedirTexto('Excluir bloco?', b.NOME + ' vai para a lixeira e pode ser recuperado até o prazo acabar. Só dá para excluir bloco sem unidades e vagas.',
      { rotulo: 'Motivo (opcional)', botao: 'Excluir', tipo: 'textarea', dica: 'Por que está excluindo. Opcional. Aparece na Lixeira e no histórico.' });
    if (motivo === null) return;
    const r = await Api.post('/api/sis/lixeira/excluir', { item: ITEM, tabela: 'IMOB.Bloco', idRegistro: b.ID_BLOCO, motivo });
    if (!(await Mensagens.tratar(r))) return;
    await Mensagens.concluido(r.mensagem || 'Bloco enviado para a lixeira.');
    await atualizarPartes();
  }
  $('incluir-bloco').addEventListener('click', () => janelaBloco(null));

  // ---------- Conferência do cadastro ----------
  async function carregarConferencia() {
    const r = await Api.get(URL_OBRA + '/' + idObra + '/conferencia');
    if (!(await Mensagens.tratar(r))) return;
    const linhas = r.dados || [];
    const lista = $('lista-conferencia');
    lista.replaceChildren();
    for (const l of linhas) {
      const li = Util.el('li', 'aviso-item' + (l.NIVEL === 'PENDENCIA' ? ' aviso-motivo' : ''));
      li.append(Util.el('div', 'aviso-texto', (l.NIVEL === 'PENDENCIA' ? 'Acertar: ' : 'Informação: ') + l.MENSAGEM));
      lista.append(li);
    }
    if (!linhas.length) lista.append(Util.el('li', 'suave', 'Tudo certo: nada a acertar no cadastro da obra.'));
    const pendencias = linhas.filter((l) => l.NIVEL === 'PENDENCIA').length;
    $('aba-conferencia').textContent = 'Conferência' + (pendencias ? ' (' + pendencias + ')' : '');
  }
  const atualizarPartes = () => Promise.all([carregarBlocos(), carregarConferencia()]);

  // ---------- Logomarca, Anexos e Histórico ----------
  async function carregarLogomarca() {
    const r = await Api.get('/api/sis/anexos', { item: ITEM, tabela: 'IMOB.Empreendimento', idRegistro: idObra });
    const logo = r.sucesso ? (r.dados || []).find((a) => a.TIPO_CODIGO === 'LOGOMARCA' && a.SITUACAO === 'ATIVO') : null;
    $('logomarca').hidden = !logo;
    if (logo) $('logomarca-imagem').src = '/api/sis/anexos/' + logo.ID_ANEXO + '/arquivo?item=' + ITEM;
  }
  let anexos = null;
  async function carregarAnexos() {
    if (!anexos) anexos = Anexos.criar($('anexos'), {
      item: ITEM, tabela: 'IMOB.Empreendimento', id: idObra, podeAnexar: acoes.has('ALTERAR') && !naLixeira,
      aoMudar: (qtd) => { $('aba-anexos').textContent = 'Anexos' + (qtd ? ' (' + qtd + ')' : ''); carregarLogomarca(); }
    });
    if (await anexos.carregar()) carregadas.add('anexos');
  }
  let historico = null;
  async function carregarHistorico() {
    if (!historico) historico = Historico.criar($('historico'), {
      item: ITEM, tabela: 'IMOB.Empreendimento', id: idObra, nomeRegistro: 'Empreendimento', podeDesfazer: acoes.has('DESFAZER'),
      aoDesfazer: () => { sujo = false; Util.recarregar(ficha('#historico')); }
    });
    if (await historico.carregar()) carregadas.add('historico');
  }

  // ---------- Carga ----------
  function resumoUnidades(e) {
    if (!e.QTD_UNIDADES) return 'nenhuma unidade cadastrada';
    const partes = [[e.QTD_DISPONIVEL, 'disponíveis'], [e.QTD_RESERVADA, 'reservadas'], [e.QTD_VENDIDA, 'vendidas'], [e.QTD_PERMUTADA, 'permutadas'], [e.QTD_FORA_VENDA, 'fora de venda']]
      .filter(([q]) => q).map(([q, t]) => q + ' ' + t);
    return e.QTD_UNIDADES + (e.QTD_UNIDADES === 1 ? ' unidade' : ' unidades') + ' (' + partes.join(', ') + ')';
  }
  function atualizarCabecalho(e) {
    const nome = e ? e.NOME : 'Novo empreendimento';
    $('titulo').textContent = nome;
    document.title = 'SistemaCMJ – ' + nome;
    if (!e) { $('subtitulo').textContent = 'Escolha o centro de custo, preencha os dados e clique em Gravar.'; return; }
    $('subtitulo').textContent = [e.EMPRESA_NOME_FANTASIA || e.EMPRESA_RAZAO_SOCIAL, Rotulos.de('empreendimentoSituacao', e.SITUACAO),
      resumoUnidades(e), e.ATIVO ? '' : 'Desativado'].filter(Boolean).join(' · ');
    Api.marcarLido(URL_OBRA, 'EMPREENDIMENTO', e.ID_EMPREENDIMENTO, e.DT_ALTERACAO || e.DT_CRIACAO);
    const partes = [];
    if (e.DT_CRIACAO) partes.push('Criado em ' + Util.dataHora(e.DT_CRIACAO) + (e.USUARIO_CRIACAO ? ' por ' + e.USUARIO_CRIACAO : ''));
    if (e.DT_ALTERACAO) partes.push('Alterado em ' + Util.dataHora(e.DT_ALTERACAO) + (e.USUARIO_ALTERACAO ? ' por ' + e.USUARIO_ALTERACAO : ''));
    $('rodape').textContent = partes.join(' · ');
  }

  let centroPreso = false;
  if (idObra) {
    const r = await Api.get(URL_OBRA + '/' + idObra);
    if (!(await Mensagens.tratar(r))) { location.href = '/imob/empreendimentos.html'; return; }
    const e = r.dados;
    for (const [campo, coluna] of Object.entries(TEXTOS)) $(campo).value = (e[coluna] ?? '').trim();
    for (const [campo, coluna] of Object.entries(DATAS)) $(campo).value = Util.dataIso(e[coluna]);
    for (const [campo, [coluna, casas]] of Object.entries(NUMEROS)) $(campo).value = formatar(e[coluna], casas);
    ativo = !!e.ATIVO;
    naLixeira = !!e.NA_LIXEIRA;
    centroPreso = e.QTD_UNIDADES > 0;
    $('link-unidades').href = '/imob/unidades.html?obra=' + encodeURIComponent(idObra);
    $('link-unidades').hidden = naLixeira || !Layout.acoesDe('imob/unidades.html').has('VER');
    $('link-precos').href = '/imob/tabelas-preco.html?obra=' + encodeURIComponent(idObra);
    $('link-precos').hidden = naLixeira || !Layout.acoesDe('imob/tabelas-preco.html').has('VER');
    $('link-espelho').href = '/imob/espelho.html?obra=' + encodeURIComponent(idObra);
    $('link-espelho').hidden = naLixeira || !Layout.acoesDe('imob/espelho.html').has('VER');
    mostrarEmpresa(e.EMPRESA_NOME_FANTASIA || e.EMPRESA_RAZAO_SOCIAL);
    atualizarCabecalho(e);
    for (const id of ['aba-blocos', 'aba-conferencia', 'aba-anexos', 'aba-historico']) $(id).hidden = false;
    $('incluir-bloco').hidden = naLixeira || !ativo || !acoes.has('ALTERAR');
    if (naLixeira) {
      const link = Util.el('a', null, 'Lixeira');
      link.href = '/sis/lixeira.html?item=' + ITEM;
      $('aviso-lixeira').replaceChildren('Este empreendimento está na lixeira: a ficha abre só para consulta. Para usar de novo, recupere na ', link, '.');
      $('aviso-lixeira').hidden = false;
    }
    $('botao-excluir').hidden = naLixeira || !acoes.has('EXCLUIR');
    $('botao-desativar').hidden = naLixeira || !ativo || !acoes.has('DESATIVAR');
    $('botao-reativar').hidden = naLixeira || ativo || !acoes.has('DESATIVAR');
    await Promise.all([seletorCentro.definir(e.ID_CENTRO_CUSTO), carregarIndices(e), atualizarPartes(), carregarLogomarca()]);
  } else {
    atualizarCabecalho(null);
    await carregarIndices(null);
  }
  mostrarLimite();

  if (naLixeira) podeEditar = false;
  $('botao-gravar').hidden = !podeEditar;
  seletorCentro.habilitar(podeEditar && !centroPreso);
  if (!podeEditar) {
    for (const p of ['painel-obra', 'painel-endereco', 'painel-prazos', 'painel-contrato'])
      for (const el of $(p).querySelectorAll('input, select, textarea')) el.disabled = true;
  }
  for (const evento of ['input', 'change']) $('ficha').addEventListener(evento, () => { sujo = true; });
  if (podeEditar) { if (idObra) $('nome').focus(); else seletorCentro.focar(); }

  // ---------- Endereço pelo CEP ----------
  const soDigitos = (t) => (t || '').replace(/\D/g, '');
  let ultimoCep = soDigitos($('cep').value);
  $('cep').addEventListener('change', async () => {
    const cep = soDigitos($('cep').value);
    if (!podeEditar || cep.length !== 8 || cep === ultimoCep) return;
    ultimoCep = cep;
    const r = await Api.get('/api/cad/consulta/cep/' + cep);
    if (!(await Mensagens.tratar(r, { foco: $('logradouro') }))) return;
    const d = r.dados || {};
    const achados = Object.entries({ logradouro: d.logradouro, bairro: d.bairro, cidade: d.cidade, uf: d.uf }).filter(([, v]) => v);
    const diferentes = achados.filter(([c, v]) => $(c).value.trim() && $(c).value.trim() !== v);
    const trocar = !diferentes.length || await Mensagens.confirmar('Endereço do CEP', 'O endereço digitado é diferente do encontrado. Trocar pelo encontrado?', 'Trocar');
    for (const [c, v] of achados) if (!$(c).value.trim() || trocar) $(c).value = v;
    sujo = true;
    Mensagens.sucesso('Endereço preenchido pelo CEP. Confira e informe o número.');
    $('numero').focus();
  });

  // ---------- Gravar ----------
  $('ficha').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    if (!podeEditar || $('botao-gravar').disabled) return;
    const corpo = { idEmpreendimento: idObra, idCentroCusto: seletorCentro.valor(), avisosConfirmados: [], motivo: '' };
    for (const c of Object.keys(TEXTOS)) corpo[c] = $(c).value;
    for (const c of Object.keys(DATAS)) {
      if ($(c).validity.badInput) { await Mensagens.alerta('Data incompleta ou inválida.', 'ATENCAO', { foco: irPara($(c)) }); return; }
      corpo[c] = $(c).value || null;
    }
    for (const c of ['idIndiceObra', 'idIndiceApos']) corpo[c] = $(c).value ? Number($(c).value) : null;
    for (const c of Object.keys(NUMEROS)) {
      corpo[c] = lerNumero(c);
      if (Number.isNaN(corpo[c])) {
        await Mensagens.alerta($(c).closest('label').firstChild.textContent.trim() + ': número inválido.', 'ATENCAO', { foco: irPara($(c)) });
        return;
      }
    }
    if (!corpo.idCentroCusto) { await Mensagens.alerta('Escolha o centro de custo da obra.', 'ATENCAO', { foco: irPara(seletorCentro.campo) }); return; }
    if (!corpo.nome.trim()) { await Mensagens.alerta('Informe o nome do empreendimento.', 'ATENCAO', { foco: irPara($('nome')) }); return; }

    const gravar = $('botao-gravar');
    gravar.disabled = true;
    try {
      if (!(await Mensagens.confirmar('Gravar?', (idObra ? 'Confirma a gravação das alterações de ' : 'Confirma a inclusão de ') + corpo.nome.trim() + '?', 'Gravar'))) return;
      for (let volta = 0; volta < 3; volta++) {
        const r = await Api.post(URL_OBRA, corpo);
        if (r.sucesso) {
          sujo = false;
          await Mensagens.concluido(r.mensagem || 'Empreendimento gravado.');
          const aba = abas.find((a) => a.getAttribute('aria-selected') === 'true');
          Util.recarregar('/imob/empreendimento.html?id=' + encodeURIComponent((r.dados && r.dados.id) || idObra) + '#' + aba.id.replace('aba-', ''));
          return;
        }
        const avisos = r.dados && Array.isArray(r.dados.avisos) ? r.dados.avisos : [];
        if (!avisos.length) { await Mensagens.tratar(r); return; }
        const resposta = await Mensagens.avisos(avisos);
        if (!resposta) {
          const campo = avisos[0].campo && $(avisos[0].campo);
          if (campo) irPara(campo).focus();
          return;
        }
        corpo.avisosConfirmados = resposta.confirmados;
        corpo.motivo = resposta.motivo;
      }
      await Mensagens.alerta('Os avisos mudaram durante a gravação. Confira os dados e grave de novo.', 'ATENCAO');
    } finally { gravar.disabled = false; }
  });

  // ---------- Desativar, reativar, excluir e sair ----------
  const descartar = (texto) => !sujo || !podeEditar || Mensagens.confirmar('Há alterações não gravadas', texto, 'Continuar');
  async function mudarSituacao(reativar) {
    if (!(await descartar('Esta ação não grava as outras alterações da ficha, que serão perdidas. Continuar?'))) return;
    const nome = $('titulo').textContent;
    if (!(await Mensagens.confirmar(reativar ? 'Reativar empreendimento?' : 'Desativar empreendimento?',
      nome + (reativar ? ' volta a aparecer nas escolhas.' : ' sai das escolhas, mas o cadastro e o histórico continuam.'), reativar ? 'Reativar' : 'Desativar'))) return;
    const r = await Api.post(URL_OBRA + '/' + idObra + '/excluir', { reativar });
    if (!(await Mensagens.tratar(r))) return;
    sujo = false;
    await Mensagens.concluido(r.mensagem || 'Situação alterada.');
    Util.recarregar(ficha());
  }
  $('botao-desativar').addEventListener('click', () => mudarSituacao(false));
  $('botao-reativar').addEventListener('click', () => mudarSituacao(true));
  $('botao-excluir').addEventListener('click', async () => {
    if (!(await descartar('Excluir não grava as outras alterações da ficha, que serão perdidas. Continuar?'))) return;
    const motivo = await Mensagens.pedirTexto('Excluir empreendimento?',
      $('titulo').textContent + ' vai para a lixeira e pode ser recuperado até o prazo acabar; depois é apagado de vez. Só dá para excluir obra sem blocos, unidades e vagas (senão, use Desativar).',
      { rotulo: 'Motivo (opcional)', botao: 'Excluir', tipo: 'textarea', dica: 'Por que está excluindo. Opcional. Aparece na Lixeira e no histórico.' });
    if (motivo === null) return;
    const r = await Api.post('/api/sis/lixeira/excluir', { item: ITEM, tabela: 'IMOB.Empreendimento', idRegistro: idObra, motivo });
    if (!(await Mensagens.tratar(r))) return;
    sujo = false;
    await Mensagens.concluido(r.mensagem || 'Empreendimento enviado para a lixeira.');
    location.replace('/imob/empreendimentos.html');
  });

  async function sair(destino) {
    if (sujo && podeEditar && !(await Mensagens.confirmar('Descartar alterações?', 'Há alterações que ainda não foram gravadas. Elas serão perdidas.', 'Descartar'))) return;
    location.href = destino;
  }
  for (const id of ['link-unidades', 'link-precos', 'link-espelho']) $(id).addEventListener('click', (e) => { e.preventDefault(); sair(e.currentTarget.href); });
  $('botao-cancelar').addEventListener('click', () => sair('/imob/empreendimentos.html'));
  $('link-voltar').addEventListener('click', (e) => { e.preventDefault(); sair('/imob/empreendimentos.html'); });
  const pedida = location.hash ? $('aba-' + location.hash.substring(1)) : null;
  if (pedida && !pedida.hidden && pedida.classList.contains('aba')) abrirAba(pedida);
});
