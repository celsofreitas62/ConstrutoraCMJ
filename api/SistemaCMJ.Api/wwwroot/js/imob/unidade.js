/* =============================================================================
   SistemaCMJ - js/imob/unidade.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 26/12/2026 (etapa I3b)
   Descrição : Ficha da unidade (IMB-0004, permissões de IMOB_UNIDADE): incluir,
               alterar, desativar, reativar e excluir (lixeira); mudar a situação
               com motivo; vagas da unidade (ligar uma livre, incluir, alterar,
               deixar livre); soma das áreas ao lado dos totais; Anexos e
               Histórico. Unidade vendida ou permutada pede motivo para mudar
               número, área ou fração. Validações de verdade ficam na
               IMOB_Unidade_Gravar. Endereço: ?obra=N já escolhe a obra na nova.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const ITEM = 'IMOB_UNIDADE';
  const URL_UNIDADES = '/api/imob/unidades';
  const URL_OBRAS = '/api/imob/empreendimentos';
  const J = ImobJanelas;
  const idUnidade = parseInt(Util.parametro('id') || '0', 10) || null;
  // Aberta pelo espelho de vendas, volta para ele (I5)
  const doEspelho = Util.parametro('de') === 'espelho' && Layout.acoesDe('imob/espelho.html').has('VER');
  const LISTA = doEspelho ? '/imob/espelho.html' : '/imob/unidades.html';
  if (doEspelho) { $('link-voltar').href = LISTA; $('link-voltar').textContent = '‹ Voltar para o Espelho de vendas'; }
  const ficha = (aba = '') => '/imob/unidade.html?id=' + encodeURIComponent(idUnidade) + (doEspelho ? '&de=espelho' : '') + aba;
  const TEXTOS = { tipo: 'TIPO', numero: 'NUMERO', numeroUnidade: 'NUMERO_UNIDADE', comodos: 'COMODOS', observacao: 'OBSERVACAO', matricula: 'MATRICULA',
    confrontacoes: 'CONFRONTACOES', descricaoContrato: 'DESCRICAO_CONTRATO' };
  const INTEIROS = { pavimento: 'PAVIMENTO', dormitorios: 'DORMITORIOS', suites: 'SUITES', banheiros: 'BANHEIROS' };
  const DECIMAIS = { areaPrivativaPadrao: 'AREA_PRIVATIVA_PADRAO', areaPrivativaDiferente: 'AREA_PRIVATIVA_DIFERENTE', areaVaranda: 'AREA_VARANDA', areaGaragem: 'AREA_GARAGEM',
    areaPrivativa: 'AREA_PRIVATIVA', areaComum: 'AREA_COMUM', areaTotal: 'AREA_TOTAL', areaDescoberta: 'AREA_DESCOBERTA', fracaoIdeal: 'FRACAO_IDEAL', fracaoTerreno: 'FRACAO_TERRENO' };
  let unidade = null;
  let blocos = [];
  let qtdVagas = 0;
  let sujo = false;
  let podeEditar = idUnidade ? acoes.has('ALTERAR') : acoes.has('INCLUIR');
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
    if (aba.id === 'aba-situacao' && !carregadas.has('situacao')) carregarSituacoes();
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

  // ---------- Obra, bloco, pavimento e somas ----------
  for (const [v, t] of Object.entries(Rotulos.unidadeTipo)) $('tipo').append(new Option(t, v));
  let pedidoBlocos = 0;
  async function carregarBlocos(idAtual = null) {
    const meu = ++pedidoBlocos;
    blocos = [];
    const obra = $('idEmpreendimento').value;
    const r = obra ? await Api.get(URL_OBRAS + '/' + obra + '/blocos') : null;
    if (meu !== pedidoBlocos) return;
    if (r && !(await Mensagens.tratar(r))) return;
    blocos = r ? r.dados || [] : [];
    const opcoes = blocos.filter((b) => b.ATIVO || b.ID_BLOCO === idAtual);
    $('idBloco').replaceChildren(new Option('(sem bloco)', ''), ...opcoes.map((b) => new Option(b.NOME + (b.ATIVO ? '' : ' (desativado)'), b.ID_BLOCO)));
    $('idBloco').value = idAtual ? String(idAtual) : '';
    $('campo-bloco').hidden = !opcoes.length;
  }
  $('idEmpreendimento').addEventListener('change', () => carregarBlocos());
  const mostrarPavimento = () => { $('pavimento-nome').textContent = J.pavimento(J.inteiro($('pavimento').value, true)); };
  $('pavimento').addEventListener('input', mostrarPavimento);
  function mostrarSomas() {
    for (const [onde, a, b] of [['soma-privativa', 'areaPrivativaPadrao', 'areaPrivativaDiferente'], ['soma-total', 'areaPrivativa', 'areaComum']]) {
      const [x, y] = [J.decimal($(a).value), J.decimal($(b).value)];
      const pode = x !== null && y !== null && !Number.isNaN(x) && !Number.isNaN(y);
      $(onde).textContent = pode ? 'Soma das partes: ' + J.formatar(Math.round((x + y) * 1e4) / 1e4) : '';
    }
  }
  $('painel-areas').addEventListener('input', mostrarSomas);

  // ---------- Vagas da unidade ----------
  async function carregarVagas() {
    const r = await Api.get('/api/imob/vagas', { idUnidade });
    if (!(await Mensagens.tratar(r))) return;
    const vagas = r.dados || [];
    qtdVagas = vagas.length;
    const corpo = $('linhas-vagas');
    corpo.replaceChildren();
    if (!vagas.length) {
      const td = Util.el('td', 'vazio', 'Nenhuma vaga ligada a esta unidade.');
      td.colSpan = 5;
      const tr = Util.el('tr');
      tr.append(td);
      corpo.append(tr);
    }
    for (const v of vagas) {
      const barra = Util.el('div', 'acoes-linha');
      const por = (texto, dica, acao) => {
        const b = J.botao(texto, dica, 'botao-pequeno', async () => { if (await acao()) await carregarVagas(); });
        b.setAttribute('aria-label', texto + ' a vaga ' + v.NUMERO);
        barra.append(b);
      };
      if (editaVagas()) {
        por('Alterar', 'Muda os dados da vaga.', () => J.vaga({ vaga: v, obra: obraDaUnidade(), blocos, unidadeFixa: unidade }));
        por('Deixar livre', 'Tira a vaga desta unidade; ela continua na obra, sem dono.', () => soltarVaga(v));
      }
      const td = Util.el('td');
      td.append(barra);
      const tr = Util.el('tr');
      tr.append(Util.el('td', 'forte', v.NUMERO + (v.BLOCO ? ' · ' + v.BLOCO : '')), Util.el('td', null, v.LOCAL_VAGA), Util.el('td', null, v.COBERTA ? 'Coberta' : 'Descoberta'), Util.el('td', 'numero', J.formatar(v.AREA)), td);
      corpo.append(tr);
    }
    $('aba-vagas').textContent = 'Vagas' + (vagas.length ? ' (' + vagas.length + ')' : '');
  }
  const editaVagas = () => acoes.has('ALTERAR') && unidade.ATIVO && !unidade.NA_LIXEIRA;
  const obraDaUnidade = () => ({ ID_EMPREENDIMENTO: unidade.ID_EMPREENDIMENTO, NOME: unidade.EMPREENDIMENTO });
  async function soltarVaga(v) {
    if (!(await Mensagens.confirmar('Deixar livre?', 'A vaga ' + v.NUMERO + ' deixa de ser da ' + unidade.NOME + ' e fica livre na obra.', 'Deixar livre'))) return false;
    const r = await J.gravarVaga(v, { ...J.corpoDaVaga(v), idUnidade: null });
    if (r) await Mensagens.concluido('Vaga ' + v.NUMERO + ' livre.');
    return !!r;
  }
  async function ligarVaga() {
    const r = await Api.get('/api/imob/vagas', { idEmpreendimento: unidade.ID_EMPREENDIMENTO, somenteLivres: true, somenteAtivos: true });
    if (!(await Mensagens.tratar(r))) return false;
    const livres = r.dados || [];
    if (!livres.length) { await Mensagens.alerta('Não há vaga livre nesta obra. Use + Incluir vaga.', 'ATENCAO'); return false; }
    return J.abrir('janela-ligar', 'Ligar vaga livre', (corpo, fechar, estado) => {
      corpo.append(Util.el('p', 'suave', unidade.EMPREENDIMENTO + ' · ' + unidade.NOME));
      const vaga = J.campo(corpo, 'Vaga *', 'Obrigatório. Só aparecem as vagas livres desta obra.',
        J.escolha('ligar-vaga-id', [['', 'Escolha…'], ...livres.map((v) => [v.ID_VAGA, [v.NUMERO, v.BLOCO, v.LOCAL_VAGA, v.COBERTA ? '' : 'descoberta'].filter(Boolean).join(' · ')])]), 'janela-campo');
      const salvar = J.umaVez(estado, async () => {
        const v = livres.find((x) => String(x.ID_VAGA) === vaga.value);
        if (!v) { await Mensagens.alerta('Escolha a vaga.', 'ATENCAO', { foco: vaga }); return; }
        if (!(await Mensagens.confirmar('Gravar?', 'A vaga ' + v.NUMERO + ' passa a ser da ' + unidade.NOME + '?', 'Gravar'))) return;
        const g = await J.gravarVaga(v, { ...J.corpoDaVaga(v), idUnidade });
        if (!g) return;
        await Mensagens.concluido('Vaga ' + v.NUMERO + ' ligada à ' + unidade.NOME + '.');
        fechar(true);
      });
      return { botoes: [J.botao('Gravar', 'Liga a vaga a esta unidade. Pede confirmação antes.', 'botao-principal', salvar)], foco: vaga };
    });
  }
  $('ligar-vaga').addEventListener('click', async () => { if (await ligarVaga()) await carregarVagas(); });
  $('incluir-vaga').addEventListener('click', async () => { if (await J.vaga({ obra: obraDaUnidade(), blocos, unidadeFixa: unidade })) await carregarVagas(); });

  // ---------- Situação, Anexos e Histórico ----------
  async function carregarSituacoes() {
    const r = await Api.get(URL_UNIDADES + '/' + idUnidade + '/situacoes');
    if (!(await Mensagens.tratar(r))) return;
    carregadas.add('situacao');
    $('linhas-situacao').replaceChildren(...(r.dados || []).map((s) => {
      const tr = Util.el('tr');
      tr.append(Util.el('td', null, Util.dataHora(s.DT_CRIACAO)), Util.el('td', 'forte', s.SITUACAO_NOME), Util.el('td', null, s.SITUACAO_ANTES_NOME),
        Util.el('td', 'celula-valor', s.MOTIVO || (s.ORIGEM === 'CADASTRO' ? 'Cadastro da unidade' : '')), Util.el('td', null, s.USUARIO_CRIACAO));
      return tr;
    }));
  }
  let anexos = null;
  async function carregarAnexos() {
    if (!anexos) anexos = Anexos.criar($('anexos'), {
      item: ITEM, tabela: 'IMOB.Unidade', id: idUnidade, podeAnexar: acoes.has('ALTERAR') && !unidade.NA_LIXEIRA,
      aoMudar: (qtd) => { $('aba-anexos').textContent = 'Anexos' + (qtd ? ' (' + qtd + ')' : ''); }
    });
    if (await anexos.carregar()) carregadas.add('anexos');
  }
  let historico = null;
  async function carregarHistorico() {
    if (!historico) historico = Historico.criar($('historico'), {
      item: ITEM, tabela: 'IMOB.Unidade', id: idUnidade, nomeRegistro: 'Unidade', podeDesfazer: acoes.has('DESFAZER'),
      aoDesfazer: () => { sujo = false; Util.recarregar(ficha('#historico')); }
    });
    if (await historico.carregar()) carregadas.add('historico');
  }

  // ---------- Preço em vigor (só para quem vê a tabela de preços) ----------
  function mostrarPreco() {
    if (!Layout.acoesDe('imob/tabelas-preco.html').has('VER') || ['VENDIDA', 'PERMUTADA'].includes(unidade.SITUACAO)) return;
    const onde = $('preco-vigente');
    onde.hidden = false;
    if (!unidade.ID_TABELA_PRECO) { onde.textContent = 'Sem preço em vigor.'; return; }
    const link = Util.el('a', null, 'tabela de ' + ImobPrecos.mes(unidade.PRECO_MES_BASE));
    link.href = '/imob/tabela-preco.html?id=' + unidade.ID_TABELA_PRECO;
    onde.replaceChildren(Util.el('span', null, 'Preço em vigor:'), Util.el('strong', null, ImobPrecos.reais(unidade.PRECO)), link,
      J.botao('Ver parcelas', 'Mostra a condição de pagamento desta unidade em reais.', 'botao-pequeno', () => ImobPrecos.plano(unidade.ID_TABELA_PRECO, unidade)));
  }

  // ---------- Carga ----------
  function atualizarCabecalho(u) {
    const nome = u ? u.NOME : 'Nova unidade';
    $('titulo').textContent = nome;
    document.title = 'SistemaCMJ – ' + nome;
    if (!u) { $('subtitulo').textContent = 'Escolha a obra, preencha os dados e clique em Gravar. A unidade nasce Disponível.'; return; }
    $('subtitulo').textContent = [u.EMPREENDIMENTO, u.BLOCO, u.PAVIMENTO_NOME, u.SITUACAO_NOME, u.ATIVO ? '' : 'Desativada'].filter(Boolean).join(' · ');
    Api.marcarLido(URL_UNIDADES, 'UNIDADE', u.ID_UNIDADE, u.DT_ALTERACAO || u.DT_CRIACAO);
    const partes = [];
    if (u.DT_CRIACAO) partes.push('Criada em ' + Util.dataHora(u.DT_CRIACAO) + (u.USUARIO_CRIACAO ? ' por ' + u.USUARIO_CRIACAO : ''));
    if (u.DT_ALTERACAO) partes.push('Alterada em ' + Util.dataHora(u.DT_ALTERACAO) + (u.USUARIO_ALTERACAO ? ' por ' + u.USUARIO_ALTERACAO : ''));
    $('rodape').textContent = partes.join(' · ');
  }

  if (idUnidade) {
    const r = await Api.get(URL_UNIDADES + '/' + idUnidade);
    if (!(await Mensagens.tratar(r))) { location.href = '/imob/unidades.html'; return; }
    unidade = r.dados;
    for (const [campo, coluna] of Object.entries(TEXTOS)) $(campo).value = unidade[coluna] ?? '';
    for (const [campo, coluna] of Object.entries(INTEIROS)) $(campo).value = unidade[coluna] ?? '';
    for (const [campo, coluna] of Object.entries(DECIMAIS)) $(campo).value = J.formatar(unidade[coluna], campo === 'fracaoIdeal' ? 6 : 4);
    $('idEmpreendimento').append(new Option(unidade.EMPREENDIMENTO, unidade.ID_EMPREENDIMENTO));
    $('idEmpreendimento').value = String(unidade.ID_EMPREENDIMENTO);
    atualizarCabecalho(unidade);
    for (const id of ['aba-vagas', 'aba-situacao', 'aba-anexos', 'aba-historico']) $(id).hidden = false;
    const [naLixeira, ativa] = [!!unidade.NA_LIXEIRA, !!unidade.ATIVO];
    if (naLixeira) {
      podeEditar = false;
      const link = Util.el('a', null, 'Lixeira');
      link.href = '/sis/lixeira.html?item=' + ITEM;
      $('aviso-lixeira').replaceChildren('Esta unidade está na lixeira: a ficha abre só para consulta. Para usar de novo, recupere na ', link, '.');
      $('aviso-lixeira').hidden = false;
    }
    $('botao-situacao').hidden = naLixeira || !ativa || !acoes.has('SITUACAO');
    const emVenda = !['DISPONIVEL', 'FORA_VENDA'].includes(unidade.SITUACAO); // reservada, vendida ou permutada não sai do cadastro
    $('botao-excluir').hidden = naLixeira || emVenda || !acoes.has('EXCLUIR');
    $('botao-desativar').hidden = naLixeira || !ativa || emVenda || !acoes.has('DESATIVAR');
    $('botao-reativar').hidden = naLixeira || ativa || !acoes.has('DESATIVAR');
    mostrarPreco();
    $('ligar-vaga').hidden = !editaVagas();
    $('incluir-vaga').hidden = !editaVagas() || !acoes.has('INCLUIR');
    await Promise.all([carregarBlocos(unidade.ID_BLOCO), carregarVagas()]);
  } else {
    atualizarCabecalho(null);
    const r = await Api.get(URL_OBRAS, { somenteAtivos: true });
    if (await Mensagens.tratar(r)) for (const o of r.dados || []) $('idEmpreendimento').append(new Option(o.NOME, o.ID_EMPREENDIMENTO));
    $('idEmpreendimento').value = Util.parametro('obra') || '';
    if ($('idEmpreendimento').selectedIndex < 0) $('idEmpreendimento').value = '';
    await carregarBlocos();
  }
  mostrarPavimento();
  mostrarSomas();

  $('botao-gravar').hidden = !podeEditar;
  $('idEmpreendimento').disabled = !!idUnidade || !podeEditar;
  if (!podeEditar) {
    for (const p of ['painel-unidade', 'painel-areas', 'painel-contrato'])
      for (const el of $(p).querySelectorAll('input, select, textarea')) el.disabled = true;
  }
  // Só os campos da ficha: as abas de vagas e anexos gravam na hora
  for (const p of ['painel-unidade', 'painel-areas', 'painel-contrato'])
    for (const evento of ['input', 'change']) $(p).addEventListener(evento, () => { sujo = true; });
  if (podeEditar) $(idUnidade || $('idEmpreendimento').value ? 'numero' : 'idEmpreendimento').focus();

  // ---------- Gravar ----------
  $('ficha').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    if (!podeEditar || $('botao-gravar').disabled) return;
    const corpo = { idUnidade, idEmpreendimento: Number($('idEmpreendimento').value) || null, idBloco: Number($('idBloco').value) || null };
    for (const c of Object.keys(TEXTOS)) corpo[c] = $(c).value;
    for (const c of Object.keys(INTEIROS)) corpo[c] = J.inteiro($(c).value, c === 'pavimento');
    for (const c of Object.keys(DECIMAIS)) corpo[c] = J.decimal($(c).value);
    if (!corpo.idEmpreendimento) { await Mensagens.alerta('Escolha o empreendimento.', 'ATENCAO', { foco: irPara($('idEmpreendimento')) }); return; }
    if (!corpo.numero.trim()) { await Mensagens.alerta('Informe o número da unidade.', 'ATENCAO', { foco: irPara($('numero')) }); return; }
    for (const c of [...Object.keys(INTEIROS), ...Object.keys(DECIMAIS)]) {
      if (!Number.isNaN(corpo[c])) continue;
      await Mensagens.alerta($(c).closest('label').firstChild.textContent.trim() + ': número inválido.', 'ATENCAO', { foco: irPara($(c)) });
      return;
    }

    const gravar = $('botao-gravar');
    gravar.disabled = true;
    try {
      const nome = Rotulos.de('unidadeTipo', corpo.tipo) + ' ' + corpo.numero.trim();
      if (!(await Mensagens.confirmar('Gravar?', (idUnidade ? 'Confirma a gravação das alterações: ' : 'Confirma a inclusão: ') + nome + '?', 'Gravar'))) return;
      const r = await J.gravar(URL_UNIDADES, corpo, (campo) => { if (campo && $(campo)) irPara($(campo)).focus(); });
      if (!r) return;
      sujo = false;
      await Mensagens.concluido(r.mensagem || 'Unidade gravada.');
      const aba = abas.find((a) => a.getAttribute('aria-selected') === 'true');
      Util.recarregar('/imob/unidade.html?id=' + encodeURIComponent((r.dados && r.dados.id) || idUnidade) + (doEspelho ? '&de=espelho' : '') + '#' + aba.id.replace('aba-', ''));
    } finally { gravar.disabled = false; }
  });

  // ---------- Situação, desativar, reativar, excluir e sair ----------
  const descartar = (texto) => !sujo || !podeEditar || Mensagens.confirmar('Há alterações não gravadas', texto, 'Continuar');
  $('botao-situacao').addEventListener('click', async () => {
    if (!(await descartar('Mudar a situação não grava as outras alterações da ficha, que serão perdidas. Continuar?'))) return;
    if (!(await J.situacao(unidade))) return;
    sujo = false;
    Util.recarregar(ficha('#situacao'));
  });
  /** Com vaga ligada, não sai do cadastro: leva à aba das vagas. */
  async function temVagas() {
    if (!qtdVagas) return false;
    await Mensagens.alerta('A unidade tem vagas: deixe as vagas livres antes.', 'ATENCAO');
    abrirAba($('aba-vagas'));
    return true;
  }
  async function mudarAtivo(reativar) {
    if (!reativar && await temVagas()) return;
    if (!(await descartar('Esta ação não grava as outras alterações da ficha, que serão perdidas. Continuar?'))) return;
    if (!(await Mensagens.confirmar(reativar ? 'Reativar unidade?' : 'Desativar unidade?',
      unidade.NOME + (reativar ? ' volta a aparecer nas escolhas.' : ' sai das escolhas, mas o cadastro e o histórico continuam.'), reativar ? 'Reativar' : 'Desativar'))) return;
    const r = await Api.post(URL_UNIDADES + '/' + idUnidade + '/excluir', { reativar });
    if (!(await Mensagens.tratar(r))) return;
    sujo = false;
    await Mensagens.concluido(r.mensagem);
    Util.recarregar(ficha());
  }
  $('botao-desativar').addEventListener('click', () => mudarAtivo(false));
  $('botao-reativar').addEventListener('click', () => mudarAtivo(true));
  $('botao-excluir').addEventListener('click', async () => {
    if (await temVagas()) return;
    if (!(await descartar('Excluir não grava as outras alterações da ficha, que serão perdidas. Continuar?'))) return;
    const motivo = await Mensagens.pedirTexto('Excluir unidade?',
      unidade.NOME + ' vai para a lixeira e pode ser recuperada até o prazo acabar; depois é apagada de vez. Só unidade disponível ou fora de venda.',
      { rotulo: 'Motivo (opcional)', botao: 'Excluir', tipo: 'textarea', dica: 'Por que está excluindo. Opcional. Aparece na Lixeira e no histórico.' });
    if (motivo === null) return;
    const r = await Api.post('/api/sis/lixeira/excluir', { item: ITEM, tabela: 'IMOB.Unidade', idRegistro: idUnidade, motivo });
    if (!(await Mensagens.tratar(r))) return;
    sujo = false;
    await Mensagens.concluido(r.mensagem || 'Unidade enviada para a lixeira.');
    location.replace('/imob/unidades.html');
  });

  async function sair(destino) {
    if (sujo && podeEditar && !(await Mensagens.confirmar('Descartar alterações?', 'Há alterações que ainda não foram gravadas. Elas serão perdidas.', 'Descartar'))) return;
    location.href = destino;
  }
  $('botao-cancelar').addEventListener('click', () => sair(LISTA));
  $('link-voltar').addEventListener('click', (e) => { e.preventDefault(); sair(LISTA); });
  const pedida = location.hash ? $('aba-' + location.hash.substring(1)) : null;
  if (pedida && !pedida.hidden && pedida.classList.contains('aba')) abrirAba(pedida);
});
