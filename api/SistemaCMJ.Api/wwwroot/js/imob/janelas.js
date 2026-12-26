/* =============================================================================
   SistemaCMJ - js/imob/janelas.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 26/12/2026 (etapa I3b)
   Descrição : Partes usadas pela lista de Unidades e vagas (IMB-0003) e pela
               ficha da unidade (IMB-0004):
                 gravar(url, corpo, aoVoltar)  POST que pode pedir o motivo ou a
                                               confirmação de avisos;
                 vaga({ vaga, obra, blocos, unidades, unidadeFixa })  incluir ou
                                               alterar uma vaga;
                 lote('UNIDADE'|'VAGA', { obras, idObra })  incluir várias de uma
                                               vez, com prévia;
                 situacao(unidade)             mudar a situação, com motivo;
                 excluirVaga, situacaoVaga     lixeira e desativar.
               Todas devolvem true quando algo foi gravado.
   ========================================================================== */
'use strict';

const ImobJanelas = (() => {
  const ITEM = 'IMOB_UNIDADE';
  const URL_UNIDADES = '/api/imob/unidades';
  const URL_VAGAS = '/api/imob/vagas';

  // ---------- Números ----------
  /** Inteiro do texto: vazio = null; inválido = NaN. */
  function inteiro(texto, negativo = false) {
    const t = String(texto ?? '').trim();
    if (!t) return null;
    return (negativo ? /^-?\d{1,6}$/ : /^\d{1,6}$/).test(t) ? Number(t) : NaN;
  }
  /** Decimal do texto: vazio = null; inválido = NaN. */
  const decimal = (texto) => (String(texto ?? '').trim() ? Util.lerMoeda(texto) : null);
  const formatar = (v, casas = 4) => (v === null || v === undefined ? '' : Number(v).toLocaleString('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: casas }));
  /** Mesmo texto da fn_IMOB_Pavimento_Nome. */
  function pavimento(n) {
    if (n === null || n === undefined || Number.isNaN(n)) return '';
    return n === 0 ? 'Térreo' : n < 0 ? 'Subsolo ' + -n : n + 'º pavimento';
  }

  // ---------- Peças da janela ----------
  function botao(texto, dica, classe, acao) {
    const b = Util.el('button', 'botao' + (classe ? ' ' + classe : ''), texto);
    b.type = 'button';
    b.dataset.dica = dica;
    b.addEventListener('click', acao);
    return b;
  }
  function campo(pai, rotulo, dica, el, classe = '') {
    const l = Util.el('label', 'campo' + (classe ? ' ' + classe : ''), rotulo);
    l.dataset.dica = dica;
    l.append(el);
    pai.append(l);
    return el;
  }
  function entrada(id, max, valor = '', modo = '') {
    const i = Util.el('input');
    i.id = id;
    i.maxLength = max;
    i.autocomplete = 'off';
    i.value = valor ?? '';
    if (modo) i.inputMode = modo;
    return i;
  }
  function escolha(id, opcoes, valor = '') {
    const s = Util.el('select');
    s.id = id;
    for (const [v, t] of opcoes) s.append(new Option(t, v));
    s.value = valor === null || valor === undefined ? '' : String(valor);
    return s;
  }
  /** Abre a janela; montar(corpo, fechar) põe os campos e devolve { botoes, foco }. Resolve com o valor de fechar(). */
  function abrir(id, titulo, montar) {
    return new Promise((resolver) => {
      const estado = { ocupado: false };
      const janela = Util.el('dialog', 'janela janela-imob');
      janela.id = id;
      janela.setAttribute('aria-labelledby', id + '-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, titulo);
      h2.id = id + '-titulo';
      topo.append(h2);
      const corpo = Util.el('div');
      const fechar = (v = false) => { janela.close(); janela.remove(); resolver(v); };
      const { botoes, foco } = montar(corpo, fechar, estado);
      const barra = Util.el('div', 'janela-botoes');
      barra.append(botao('Cancelar', 'Fecha sem gravar (Esc).', '', () => { if (!estado.ocupado) fechar(); }), ...botoes);
      janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); if (!estado.ocupado) fechar(); });
      janela.append(topo, corpo, barra);
      document.body.append(janela);
      janela.showModal();
      if (foco) foco.focus();
    });
  }
  /** Roda a gravação uma de cada vez (clique duplo não grava duas). */
  const umaVez = (estado, fn) => async () => {
    if (estado.ocupado) return;
    estado.ocupado = true;
    try { await fn(); } finally { estado.ocupado = false; }
  };

  // ---------- Gravar com avisos ----------
  /** POST; se o banco pedir motivo ou confirmação, pergunta e grava de novo. Devolve a resposta ou null. */
  async function gravar(url, corpo, aoVoltar = null) {
    const pedido = { ...corpo, avisosConfirmados: [], motivo: '' };
    for (let volta = 0; volta < 3; volta++) {
      const r = await Api.post(url, pedido);
      if (r.sucesso) return r;
      const avisos = r.dados && Array.isArray(r.dados.avisos) ? r.dados.avisos : [];
      if (!avisos.length) { await Mensagens.tratar(r); return null; }
      const resposta = await Mensagens.avisos(avisos, { dicaMotivo: 'Por que está mudando. Obrigatório (pelo menos 5 letras). Fica registrado.' });
      if (!resposta) { if (aoVoltar) aoVoltar(avisos[0].campo); return null; }
      pedido.avisosConfirmados = resposta.confirmados;
      pedido.motivo = resposta.motivo;
    }
    await Mensagens.alerta('Os avisos mudaram durante a gravação. Confira os dados e grave de novo.', 'ATENCAO');
    return null;
  }

  // ---------- Vaga ----------
  /** Dados da vaga como a API espera (a gravação manda todos os campos). */
  const corpoDaVaga = (v) => ({ idVaga: v.ID_VAGA, idEmpreendimento: v.ID_EMPREENDIMENTO, idBloco: v.ID_BLOCO, numero: v.NUMERO, localVaga: v.LOCAL_VAGA,
    coberta: v.COBERTA, area: v.AREA, idUnidade: v.ID_UNIDADE, observacao: v.OBSERVACAO });
  /** Grava a vaga conferindo se outra pessoa a mudou depois de lida. */
  function gravarVaga(v, corpo) {
    Api.marcarLido(URL_VAGAS, 'VAGA', v ? v.ID_VAGA : null, v ? v.DT_ALTERACAO || v.DT_CRIACAO : null);
    return gravar(URL_VAGAS, corpo);
  }

  function vaga({ vaga: v = null, obra, blocos = [], unidades = [], unidadeFixa = null }) {
    return abrir('janela-vaga', v ? 'Alterar vaga ' + v.NUMERO : 'Incluir vaga', (corpo, fechar, estado) => {
      corpo.append(Util.el('p', 'suave', obra.NOME + (unidadeFixa ? ' · ' + unidadeFixa.NOME : '')));
      const grade = Util.el('div', 'grade');
      corpo.append(grade);
      const numero = campo(grade, 'Número *', 'Obrigatório. Número da vaga, como no registro da incorporação (ex.: 6). Não repete na mesma obra e bloco.', entrada('vaga-numero', 10, v && v.NUMERO));
      const local = campo(grade, 'Local', 'Onde a vaga fica (ex.: Subsolo 1).', entrada('vaga-local', 60, v && v.LOCAL_VAGA));
      const area = campo(grade, 'Área (m²)', 'Área da vaga em m², até 4 casas. Em branco: não informada.', entrada('vaga-area', 16, v ? formatar(v.AREA) : '', 'decimal'));
      const coberta = campo(grade, 'Tipo', 'Coberta ou descoberta.', escolha('vaga-coberta', [['1', 'Coberta'], ['0', 'Descoberta']], v && !v.COBERTA ? '0' : '1'));
      const opcoesBloco = blocos.filter((b) => b.ATIVO || (v && v.ID_BLOCO === b.ID_BLOCO));
      const bloco = opcoesBloco.length
        ? campo(grade, 'Bloco', 'Bloco ou torre da vaga. Em branco: a obra toda.', escolha('vaga-bloco', [['', '(sem bloco)'], ...opcoesBloco.map((b) => [b.ID_BLOCO, b.NOME])], v ? v.ID_BLOCO : unidadeFixa ? unidadeFixa.ID_BLOCO : ''))
        : null;
      let unidade = null;
      if (!unidadeFixa) {
        // A vaga de uma unidade não passa direto para outra: primeiro fica livre
        const presa = v && v.ID_UNIDADE;
        const opcoes = presa ? [[v.ID_UNIDADE, v.UNIDADE]] : unidades.filter((u) => u.ATIVO).map((u) => [u.ID_UNIDADE, u.NOME + (u.BLOCO ? ' · ' + u.BLOCO : '')]);
        unidade = campo(grade, 'Unidade', presa ? 'A vaga já é desta unidade. Para passar para outra, escolha Livre, grave e depois ligue à nova.' : 'De qual unidade é a vaga. Livre: ainda sem dono.',
          escolha('vaga-unidade', [['', 'Livre'], ...opcoes], presa || ''), 's-2');
      }
      const observacao = campo(grade, 'Observação', 'Anotação interna sobre a vaga.', entrada('vaga-observacao', 400, v && v.OBSERVACAO), 's-4');
      const salvar = umaVez(estado, async () => {
        if (!numero.value.trim()) { await Mensagens.alerta('Informe o número da vaga.', 'ATENCAO', { foco: numero }); return; }
        const m2 = decimal(area.value);
        if (Number.isNaN(m2)) { await Mensagens.alerta('Área: número inválido.', 'ATENCAO', { foco: area }); return; }
        if (!(await Mensagens.confirmar('Gravar?', 'Confirma a gravação da vaga ' + numero.value.trim() + '?', 'Gravar'))) return;
        const r = await gravarVaga(v, { idVaga: v ? v.ID_VAGA : null, idEmpreendimento: obra.ID_EMPREENDIMENTO,
          idBloco: bloco ? Number(bloco.value) || null : v ? v.ID_BLOCO : null, numero: numero.value, localVaga: local.value, coberta: coberta.value === '1', area: m2,
          idUnidade: unidadeFixa ? unidadeFixa.ID_UNIDADE : Number(unidade.value) || null, observacao: observacao.value });
        if (!r) return;
        await Mensagens.concluido(r.mensagem || 'Vaga gravada.');
        fechar(true);
      });
      return { botoes: [botao('Gravar', 'Grava a vaga. Pede confirmação antes.', 'botao-principal', salvar)], foco: numero };
    });
  }

  async function situacaoVaga(v, reativar) {
    if (!(await Mensagens.confirmar(reativar ? 'Reativar vaga?' : 'Desativar vaga?', 'A vaga ' + v.NUMERO + (reativar ? ' volta para as escolhas.' : ' sai das escolhas, mas continua no histórico.'), reativar ? 'Reativar' : 'Desativar'))) return false;
    const r = await Api.post(URL_VAGAS + '/' + v.ID_VAGA + '/excluir', { reativar });
    if (!(await Mensagens.tratar(r))) return false;
    await Mensagens.concluido(r.mensagem);
    return true;
  }
  async function excluirVaga(v) {
    const motivo = await Mensagens.pedirTexto('Excluir vaga?', 'A vaga ' + v.NUMERO + ' vai para a lixeira e pode ser recuperada até o prazo acabar. Só dá para excluir vaga livre.',
      { rotulo: 'Motivo (opcional)', botao: 'Excluir', tipo: 'textarea', dica: 'Por que está excluindo. Opcional. Aparece na Lixeira e no histórico.' });
    if (motivo === null) return false;
    const r = await Api.post('/api/sis/lixeira/excluir', { item: ITEM, tabela: 'IMOB.Vaga', idRegistro: v.ID_VAGA, motivo });
    if (!(await Mensagens.tratar(r))) return false;
    await Mensagens.concluido(r.mensagem || 'Vaga enviada para a lixeira.');
    return true;
  }

  // ---------- Várias de uma vez, com prévia ----------
  function lote(qual, { obras, idObra = null }) {
    const deUnidades = qual === 'UNIDADE';
    const url = (deUnidades ? URL_UNIDADES : URL_VAGAS) + '/lote';
    return abrir('janela-lote', deUnidades ? 'Incluir várias unidades' : 'Incluir várias vagas', (corpo, fechar, estado) => {
      const nota = Util.el('p', 'suave', deUnidades
        ? 'As unidades nascem Disponíveis; as áreas e as frações entram depois, na ficha. Se um número já existir, nada é incluído.'
        : 'As vagas nascem livres. Se um número já existir, nada é incluído.');
      nota.dataset.parametro = 'IMOB_LOTE_MAX';
      const grade = Util.el('div', 'grade');
      const previa = Util.el('div', 'previa-lote');
      previa.setAttribute('aria-live', 'polite');
      corpo.append(nota, grade, previa);
      const obra = campo(grade, 'Empreendimento *', 'Obrigatório. Obra das ' + (deUnidades ? 'unidades' : 'vagas') + '.',
        escolha('lote-obra', [['', 'Escolha…'], ...obras.filter((o) => o.ATIVO).map((o) => [o.ID_EMPREENDIMENTO, o.NOME])], idObra), 's-2');
      const bloco = campo(grade, 'Bloco', 'Bloco ou torre. Em branco: a obra não tem bloco ou vale para a obra toda.', escolha('lote-bloco', [['', '(sem bloco)']]), 's-2');
      const c = {};
      if (deUnidades) {
        c.tipo = campo(grade, 'Tipo', 'O que será incluído.', escolha('lote-tipo', Object.entries(Rotulos.unidadeTipo), 'APARTAMENTO'));
        c.pavimentoDe = campo(grade, 'Do pavimento *', 'Obrigatório. Primeiro pavimento. 0 = térreo; negativo = subsolo.', entrada('lote-de', 4, '', 'text'));
        c.pavimentoAte = campo(grade, 'Até o pavimento', 'Último pavimento. Em branco: só o primeiro.', entrada('lote-ate', 4, '', 'text'));
        c.qtdPorPavimento = campo(grade, 'Unidades por pavimento *', 'Obrigatório. Quantas unidades há em cada pavimento.', entrada('lote-qtd', 4, '', 'numeric'));
        c.digitos = campo(grade, 'Numeração', 'Como numerar: o pavimento e a ordem nele (101, 102, 201…), com 1 algarismo (11, 12, 21…) ou em sequência (1, 2, 3…). No térreo e no subsolo, só em sequência.',
          escolha('lote-digitos', [['2', 'Pavimento + 2 algarismos (101, 102…)'], ['1', 'Pavimento + 1 algarismo (11, 12…)'], ['0', 'Em sequência (1, 2, 3…)']], '2'), 's-2');
        c.numeroInicial = campo(grade, 'Primeiro número', 'Só na numeração em sequência. Em branco: começa do 1.', entrada('lote-numero', 6, '', 'numeric'));
        c.unidadeInicial = campo(grade, 'Primeira unidade no registro', 'Número da primeira unidade no registro da incorporação; as outras seguem em sequência. Em branco: não informado.', entrada('lote-unidade', 6, '', 'numeric'));
        const sequencia = () => { c.numeroInicial.disabled = c.digitos.value !== '0'; };
        c.digitos.addEventListener('change', sequencia);
        sequencia();
      } else {
        c.numeroDe = campo(grade, 'Do número *', 'Obrigatório. Primeira vaga (ex.: 1).', entrada('lote-de', 5, '', 'numeric'));
        c.numeroAte = campo(grade, 'Até o número *', 'Obrigatório. Última vaga (ex.: 40).', entrada('lote-ate', 5, '', 'numeric'));
        c.localVaga = campo(grade, 'Local', 'Onde as vagas ficam (ex.: Subsolo 1).', entrada('lote-local', 60));
        c.coberta = campo(grade, 'Tipo', 'Cobertas ou descobertas.', escolha('lote-coberta', [['1', 'Cobertas'], ['0', 'Descobertas']], '1'));
        c.area = campo(grade, 'Área de cada uma (m²)', 'Área de cada vaga em m². Em branco: não informada.', entrada('lote-area', 16, '', 'decimal'));
      }

      let conferido = null; // o pedido da prévia: é ele que vai para a gravação
      const incluir = botao('Incluir', 'Inclui o que está na prévia, tudo ou nada. Pede confirmação antes.', '', () => gravarLote());
      const botaoConferir = botao('Conferir', 'Mostra o que será incluído, sem gravar nada.', '', () => conferir());
      // O Enter do último campo vai para o botão principal: Conferir antes da prévia, Incluir depois
      function pronto(sim) {
        incluir.disabled = !sim;
        incluir.classList.toggle('botao-principal', sim);
        botaoConferir.classList.toggle('botao-principal', !sim);
      }
      function limpar() { conferido = null; pronto(false); incluir.textContent = 'Incluir'; previa.replaceChildren(); }
      let pedidoBlocos = 0;
      async function carregarBlocos() {
        const meu = ++pedidoBlocos;
        bloco.replaceChildren(new Option('(sem bloco)', ''));
        if (!obra.value) return;
        const r = await Api.get('/api/imob/empreendimentos/' + obra.value + '/blocos');
        if (meu !== pedidoBlocos || !r.sucesso) return;
        for (const b of (r.dados || []).filter((x) => x.ATIVO)) bloco.append(new Option(b.NOME, b.ID_BLOCO));
      }
      obra.addEventListener('change', carregarBlocos);
      for (const evento of ['input', 'change']) grade.addEventListener(evento, limpar);
      carregarBlocos();

      async function montarPedido() {
        const avisar = async (texto, el) => { await Mensagens.alerta(texto, 'ATENCAO', { foco: el }); return null; };
        if (!obra.value) return avisar('Escolha o empreendimento.', obra);
        const p = { idEmpreendimento: Number(obra.value), idBloco: Number(bloco.value) || null };
        const obrigatorios = deUnidades ? { pavimentoDe: 'Informe o primeiro pavimento (0 = térreo).', qtdPorPavimento: 'Informe quantas unidades há por pavimento.' }
          : { numeroDe: 'Informe o número da primeira vaga.', numeroAte: 'Informe o número da última vaga.' };
        for (const chave of deUnidades ? ['pavimentoDe', 'pavimentoAte', 'qtdPorPavimento', 'numeroInicial', 'unidadeInicial'] : ['numeroDe', 'numeroAte']) {
          const el = c[chave];
          p[chave] = el.disabled ? null : inteiro(el.value, chave.startsWith('pavimento'));
          if (Number.isNaN(p[chave])) return avisar(el.closest('label').firstChild.textContent.replace('*', '').trim() + ': informe só o número.', el);
          if (p[chave] === null && obrigatorios[chave]) return avisar(obrigatorios[chave], el);
        }
        if (deUnidades) return { ...p, tipo: c.tipo.value, digitos: Number(c.digitos.value) };
        p.area = decimal(c.area.value);
        if (Number.isNaN(p.area)) return avisar('Área: número inválido.', c.area);
        return { ...p, localVaga: c.localVaga.value, coberta: c.coberta.value === '1' };
      }

      function desenharPrevia(itens, mensagem) {
        previa.replaceChildren(Util.el('p', 'forte', mensagem));
        const grupos = new Map();
        for (const i of itens) {
          const nome = deUnidades ? pavimento(i.pavimento) : 'Vagas';
          if (!grupos.has(nome)) grupos.set(nome, []);
          grupos.get(nome).push(i);
        }
        for (const [nome, lista] of grupos) {
          const linha = Util.el('div', 'previa-lote-linha');
          linha.append(Util.el('span', 'rotulo-linha', nome));
          const etiquetas = Util.el('div', 'etiquetas');
          for (const i of lista) etiquetas.append(Util.el('span', 'etiqueta' + (i.existe ? ' etiqueta-apaga' : ''),
            (deUnidades ? i.nome : i.numero) + (i.numeroUnidade ? ' (un. ' + i.numeroUnidade + ')' : '') + (i.existe ? ' já existe' : '')));
          linha.append(etiquetas);
          previa.append(linha);
        }
      }

      const conferir = umaVez(estado, async () => {
        limpar();
        const p = await montarPedido();
        if (!p) return;
        const r = await Api.post(url + '/conferir', p);
        const itens = r.dados && Array.isArray(r.dados.itens) ? r.dados.itens : [];
        if (itens.length) desenharPrevia(itens, r.mensagem);
        if (!(await Mensagens.tratar(r))) return;
        conferido = p;
        pronto(true);
        incluir.textContent = 'Incluir ' + r.dados.qtd;
        incluir.focus();
      });
      const gravarLote = umaVez(estado, async () => {
        if (!conferido) return;
        if (!(await Mensagens.confirmar('Gravar?', 'Confirma a inclusão de ' + incluir.textContent.replace('Incluir ', '') + (deUnidades ? ' unidades' : ' vagas') + ' em ' + obra.options[obra.selectedIndex].textContent + '?', 'Gravar'))) return;
        const r = await Api.post(url, conferido);
        if (!(await Mensagens.tratar(r))) return;
        await Mensagens.concluido(r.mensagem);
        fechar(true);
      });
      pronto(false);
      return { botoes: [botaoConferir, incluir], foco: obra.value ? (deUnidades ? c.tipo : c.numeroDe) : obra };
    });
  }

  // ---------- Situação da unidade ----------
  function situacao(u) {
    return abrir('janela-situacao', 'Mudar a situação', (corpo, fechar, estado) => {
      corpo.append(Util.el('p', 'suave', u.EMPREENDIMENTO + ' · ' + u.NOME + ' · hoje: ' + u.SITUACAO_NOME));
      const nova = campo(corpo, 'Nova situação *', 'Obrigatório. Disponível, reservada, vendida, permutada ou fora de venda (ex.: unidade dos sócios).',
        escolha('situacao-nova', [['', 'Escolha…'], ...Object.entries(Rotulos.unidadeSituacao).filter(([k]) => k !== u.SITUACAO)]), 'janela-campo');
      const texto = Util.el('textarea');
      texto.id = 'situacao-motivo';
      texto.rows = 3;
      texto.maxLength = 400;
      const motivo = campo(corpo, 'Motivo *', 'Obrigatório (pelo menos 5 letras). Fica no histórico da situação.', texto, 'janela-campo');
      const salvar = umaVez(estado, async () => {
        if (!nova.value) { await Mensagens.alerta('Escolha a nova situação.', 'ATENCAO', { foco: nova }); return; }
        if (motivo.value.trim().length < 5) { await Mensagens.alerta('Informe o motivo (pelo menos 5 letras).', 'ATENCAO', { foco: motivo }); return; }
        if (!(await Mensagens.confirmar('Gravar?', u.NOME + ' passa de ' + u.SITUACAO_NOME + ' para ' + Rotulos.de('unidadeSituacao', nova.value) + '?', 'Gravar'))) return;
        const destino = URL_UNIDADES + '/' + u.ID_UNIDADE + '/situacao';
        Api.marcarLido(destino, 'UNIDADE', u.ID_UNIDADE, u.DT_ALTERACAO || u.DT_CRIACAO);
        const r = await Api.post(destino, { situacao: nova.value, motivo: motivo.value });
        if (!(await Mensagens.tratar(r))) return;
        await Mensagens.concluido(r.mensagem);
        fechar(true);
      });
      return { botoes: [botao('Gravar', 'Grava a nova situação e guarda no histórico. Pede confirmação antes.', 'botao-principal', salvar)], foco: nova };
    });
  }

  return { inteiro, decimal, formatar, pavimento, botao, campo, escolha, abrir, umaVez, gravar, gravarVaga, corpoDaVaga, vaga, situacaoVaga, excluirVaga, lote, situacao };
})();
