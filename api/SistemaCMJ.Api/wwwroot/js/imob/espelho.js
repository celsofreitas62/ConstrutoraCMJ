/* =============================================================================
   SistemaCMJ - js/imob/espelho.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 26/12/2026 (etapa I5)
   Descrição : Espelho de vendas (IMOB_ESPELHO, IMB-0007): o prédio pavimento por
               pavimento, do mais alto para o mais baixo, cada unidade com a
               situação por cor e por texto e o preço em vigor; e a posição das
               vendas, em lista. Os quadros do alto contam por situação e filtram
               as duas abas. Saídas leva a posição das vendas, com o filtro.
               O preço só vem do banco para quem vê a tabela de preços; a ficha e
               a mudança de situação seguem as permissões de Unidades.
               Endereço: ?obra=N abre na obra; #posicao abre a segunda aba.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const J = ImobJanelas;
  const P = ImobPrecos;
  const CHAVE_FILTROS = 'cmj_filtros_espelho';
  const CORES = { DISPONIVEL: 'situacao-ativo', RESERVADA: 'situacao-parcial', VENDIDA: 'situacao-aberta', PERMUTADA: 'situacao-permutada', FORA_VENDA: 'situacao-inativo' };
  const deUnidades = Layout.acoesDe('imob/unidades.html');
  const abreFicha = deUnidades.has('VER');
  const mudaSituacao = abreFicha && deUnidades.has('SITUACAO');
  const vePreco = Layout.acoesDe('imob/tabelas-preco.html').has('VER');
  const obra = $('obra');
  let obras = [];
  let unidades = [];
  let situacao = '';
  let aba = 'mapa';

  let salvos = {};
  try { salvos = JSON.parse(sessionStorage.getItem(CHAVE_FILTROS) || '{}'); } catch { salvos = {}; }
  const obraPedida = Util.parametro('obra');
  if (obraPedida) salvos = { obra: obraPedida };
  if (salvos.situacao in Rotulos.unidadeSituacao) situacao = salvos.situacao;
  const guardar = () => sessionStorage.setItem(CHAVE_FILTROS, JSON.stringify({ obra: obra.value, situacao }));

  const ficha = (u) => '/imob/unidade.html?id=' + encodeURIComponent(u.ID_UNIDADE) + '&de=espelho';
  const visiveis = () => unidades.filter((u) => !situacao || u.SITUACAO === situacao);
  const somar = (lista) => lista.reduce((t, u) => t + Math.round((u.PRECO || 0) * 100), 0) / 100;
  const parte = (n, total) => (total ? (n * 100 / total).toLocaleString('pt-BR', { maximumFractionDigits: 1 }) + '%' : '0%');
  const quantas = (n) => n + (n === 1 ? ' unidade' : ' unidades');
  const area = (u) => (u.AREA_PRIVATIVA === null ? '' : J.formatar(u.AREA_PRIVATIVA) + ' m²');

  // ---------- Quadros por situação ----------
  function desenharQuadros() {
    $('quadros').replaceChildren(...Object.entries(Rotulos.unidadeSituacao).map(([id, nome]) => {
      const lista = unidades.filter((u) => u.SITUACAO === id);
      const ativo = situacao === id;
      const b = Util.el('button', 'contador contador-' + id.toLowerCase().replace('_', '-') + (ativo ? ' ativo' : ''));
      b.type = 'button';
      b.dataset.situacao = id;
      b.dataset.dica = ativo ? 'Clique para voltar a mostrar todas.' : 'Clique para destacar só estas no espelho e na posição das vendas.';
      b.setAttribute('aria-pressed', String(ativo));
      const valor = somar(lista);
      b.append(Util.el('span', 'contador-rotulo', nome), Util.el('span', 'contador-valor', String(lista.length)),
        Util.el('span', 'contador-qtd', parte(lista.length, unidades.length) + (valor ? ' · ' + P.reais(valor) : '')));
      b.addEventListener('click', () => {
        situacao = ativo ? '' : id;
        desenhar();
        document.querySelector('#quadros [data-situacao="' + id + '"]')?.focus();
      });
      return b;
    }));
  }

  // ---------- O prédio ----------
  /** Agrupa mantendo a ordem em que o banco mandou. */
  function grupos(lista, chave) {
    const mapa = new Map();
    for (const x of lista) {
      const k = chave(x);
      if (!mapa.has(k)) mapa.set(k, []);
      mapa.get(k).push(x);
    }
    return [...mapa.values()];
  }
  function cartao(u) {
    const apagada = situacao && u.SITUACAO !== situacao;
    const el = Util.el(abreFicha ? 'a' : 'div', 'espelho-unidade ' + CORES[u.SITUACAO] + (apagada ? ' espelho-apagada' : ''));
    if (abreFicha) el.href = ficha(u);
    el.dataset.unidade = u.ID_UNIDADE;
    el.dataset.dica = [u.NUMERO_UNIDADE ? 'Unidade ' + u.NUMERO_UNIDADE + ' no registro' : '', area(u) ? area(u) + ' privativos' : '',
      u.DORMITORIOS ? u.DORMITORIOS + ' dorm.' : '', u.VAGAS ? 'vagas: ' + u.VAGAS : '', u.DT_SITUACAO ? u.SITUACAO_NOME + ' desde ' + Util.data(Util.dataIso(u.DT_SITUACAO)) : '']
      .filter(Boolean).join(' · ') + (abreFicha ? '. Clique para abrir a ficha.' : '.');
    el.append(Util.el('span', 'espelho-nome', u.NOME), Util.el('span', 'espelho-situacao', u.SITUACAO_NOME));
    if (u.PRECO !== null) el.append(Util.el('span', 'espelho-preco', P.reais(u.PRECO)));
    else if (vePreco && ['DISPONIVEL', 'RESERVADA'].includes(u.SITUACAO)) el.append(Util.el('span', 'espelho-preco', 'Sem preço'));
    return el;
  }
  function desenharMapa() {
    const onde = $('painel-mapa');
    onde.replaceChildren();
    for (const daObra of grupos(unidades, (u) => u.ID_EMPREENDIMENTO)) {
      const secao = Util.el('div', 'espelho-obra');
      if (!obra.value) secao.append(Util.el('h2', null, daObra[0].EMPREENDIMENTO + ' · ' + quantas(daObra.length)));
      for (const doBloco of grupos(daObra, (u) => u.ID_BLOCO)) {
        if (doBloco[0].BLOCO) secao.append(Util.el('h3', null, doBloco[0].BLOCO));
        const andares = grupos(doBloco, (u) => u.PAVIMENTO);
        // De cima para baixo, como o prédio; sem pavimento informado, no fim
        andares.sort((a, b) => (b[0].PAVIMENTO ?? -1000) - (a[0].PAVIMENTO ?? -1000));
        const semAndar = andares.every((a) => a[0].PAVIMENTO === null);
        for (const andar of andares) {
          const linha = Util.el('div', 'espelho-andar' + (semAndar ? ' espelho-sem-andar' : ''));
          if (!semAndar) linha.append(Util.el('div', 'espelho-pavimento', andar[0].PAVIMENTO === null ? 'Sem pavimento' : andar[0].PAVIMENTO_NOME));
          const celas = Util.el('div', 'espelho-celas');
          celas.append(...andar.map(cartao));
          linha.append(celas);
          secao.append(linha);
        }
      }
      onde.append(secao);
    }
    if (!unidades.length) onde.append(Util.el('p', 'vazio', 'Nenhuma unidade cadastrada ' + (obra.value ? 'nesta obra.' : 'ainda.')));
  }

  // ---------- Posição das vendas ----------
  const desde = (u) => (u.DT_SITUACAO ? Util.data(Util.dataIso(u.DT_SITUACAO)) : '');
  const comBloco = () => unidades.some((u) => u.BLOCO);
  function desenharPosicao() {
    const titulos = [['Unidade', '', 'Número da porta e, embaixo, o número no registro da incorporação.'], ...(obra.value ? [] : [['Empreendimento', '', '']]), ['Pavimento', '', ''],
      ['Situação', '', ''], ['Desde', '', 'Quando a situação foi registrada no sistema.'], ['Dorm.', 'numero', 'Dormitórios (as suítes já contam).'], ['Privativa (m²)', 'numero', ''], ['Vagas', '', ''],
      ...(vePreco ? [['Preço', 'numero', 'Preço da tabela em vigor. Vendida e permutada não mostram preço: o valor da venda está no contrato.'], ['R$/m²', 'numero', 'Preço dividido pela área privativa.']] : []),
      ...(vePreco || mudaSituacao ? [['Ações', 'so-leitor', '']] : [])];
    $('titulos').replaceChildren(...titulos.map(([texto, classe, dica]) => {
      const th = Util.el('th', classe === 'numero' ? 'numero' : null, classe === 'so-leitor' ? '' : texto);
      th.scope = 'col';
      if (classe === 'so-leitor') th.append(Util.el('span', 'so-leitor', texto));
      if (dica) th.dataset.dica = dica;
      return th;
    }));
    const corpo = $('linhas');
    corpo.replaceChildren();
    const lista = visiveis();
    if (!lista.length) {
      const td = Util.el('td', 'vazio', unidades.length ? 'Nenhuma unidade nesta situação.' : 'Nenhuma unidade cadastrada.');
      td.colSpan = titulos.length;
      corpo.append(P.linha(td));
    }
    for (const u of lista) {
      const nome = Util.el('td', 'forte');
      const link = Util.el(abreFicha ? 'a' : 'span', null, u.NOME);
      if (abreFicha) link.href = ficha(u);
      nome.append(link);
      const sub = [u.BLOCO, u.NUMERO_UNIDADE ? 'Unidade ' + u.NUMERO_UNIDADE : ''].filter(Boolean).join(' · ');
      if (sub) nome.append(Util.el('div', 'subtitulo', sub));
      const sit = Util.el('td');
      sit.append(Util.el('span', 'situacao ' + CORES[u.SITUACAO], u.SITUACAO_NOME));
      const celulas = [nome, ...(obra.value ? [] : [Util.el('td', null, u.EMPREENDIMENTO)]), Util.el('td', null, u.PAVIMENTO_NOME), sit, Util.el('td', null, desde(u)),
        Util.el('td', 'numero', u.DORMITORIOS === null ? '' : String(u.DORMITORIOS)), Util.el('td', 'numero', J.formatar(u.AREA_PRIVATIVA)), Util.el('td', null, u.VAGAS)];
      if (vePreco) celulas.push(Util.el('td', 'numero', u.PRECO === null ? '' : Util.moeda(u.PRECO)), Util.el('td', 'numero', u.PRECO_M2 === null ? '' : Util.moeda(u.PRECO_M2)));
      if (vePreco || mudaSituacao) {
        const barra = Util.el('div', 'acoes-linha');
        const por = (texto, dica, acao) => {
          const b = J.botao(texto, dica, 'botao-pequeno', acao);
          b.setAttribute('aria-label', texto + ': ' + u.NOME);
          barra.append(b);
        };
        if (u.ID_TABELA_PRECO) por('Ver parcelas', 'Mostra a condição de pagamento desta unidade em reais.', () => P.plano(u.ID_TABELA_PRECO, u));
        if (mudaSituacao) por('Mudar situação', 'Muda a situação da unidade, com motivo. Fica no histórico.', async () => { if (await J.situacao(u)) await carregar(); });
        const td = Util.el('td');
        td.append(barra);
        celulas.push(td);
      }
      corpo.append(P.linha(...celulas));
    }
  }

  // ---------- Desenhar e trocar de aba ----------
  function desenhar() {
    guardar();
    desenharQuadros();
    if (aba === 'mapa') desenharMapa(); else desenharPosicao();
    const lista = visiveis();
    const fechadas = unidades.filter((u) => ['VENDIDA', 'PERMUTADA'].includes(u.SITUACAO)).length;
    const valor = somar(lista);
    $('contagem').textContent = [situacao ? Rotulos.unidadeSituacao[situacao] + ': ' + quantas(lista.length) + ' de ' + unidades.length : quantas(unidades.length),
      unidades.length ? 'vendidas e permutadas: ' + parte(fechadas, unidades.length) : '', valor ? 'soma dos preços: ' + P.reais(valor) : ''].filter(Boolean).join(' · ');
    $('dica-lista').textContent = abreFicha ? 'Clique na unidade para abrir a ficha' : '';
  }
  const abas = [$('aba-mapa'), $('aba-posicao')];
  function abrirAba(nova) {
    aba = nova;
    for (const a of abas) {
      const ativa = a.id === 'aba-' + aba;
      a.setAttribute('aria-selected', ativa ? 'true' : 'false');
      a.tabIndex = ativa ? 0 : -1;
      $(a.getAttribute('aria-controls')).hidden = !ativa;
    }
    history.replaceState(null, '', location.pathname + location.search + (aba === 'posicao' ? '#posicao' : ''));
    desenhar();
  }
  abas.forEach((a, i) => {
    a.addEventListener('click', () => abrirAba(a.id.replace('aba-', '')));
    a.addEventListener('keydown', (e) => {
      if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
      abas[1 - i].focus();
      abrirAba(abas[1 - i].id.replace('aba-', ''));
    });
  });

  // ---------- Carga ----------
  let pedido = 0;
  async function carregar() {
    const meu = ++pedido;
    $('contagem').textContent = 'Buscando…';
    const r = await Api.get('/api/imob/espelho', { idEmpreendimento: obra.value });
    if (meu !== pedido) return; // já pediram outra obra
    if (!(await Mensagens.tratar(r))) { $('contagem').textContent = ''; return; }
    unidades = r.dados || [];
    desenhar();
  }

  // ---------- Saídas: a posição das vendas ----------
  Saidas.ligar($('botao-saidas'), acoes, () => {
    const bloco = comBloco();
    const colunas = [['Unidade', 'texto', (u) => u.NOME], ['Nº no registro', 'centro', (u) => u.NUMERO_UNIDADE], ...(obra.value ? [] : [['Empreendimento', 'texto', (u) => u.EMPREENDIMENTO]]),
      ...(bloco ? [['Bloco', 'texto', (u) => u.BLOCO]] : []), ['Pavimento', 'texto', (u) => u.PAVIMENTO_NOME], ['Situação', 'texto', (u) => u.SITUACAO_NOME], ['Desde', 'data', (u) => Util.dataIso(u.DT_SITUACAO)],
      ['Dorm.', 'numero', (u) => u.DORMITORIOS], ['Privativa (m²)', 'numero', (u) => u.AREA_PRIVATIVA], ['Vagas', 'texto', (u) => u.VAGAS],
      ...(vePreco ? [['Preço', 'moeda', (u) => u.PRECO], ['R$/m²', 'numero', (u) => u.PRECO_M2]] : [])];
    const escolhida = obras.find((o) => String(o.ID_EMPREENDIMENTO) === obra.value);
    const filtros = [{ rotulo: 'Empreendimento', valor: escolhida ? escolhida.NOME : 'Todos' }];
    if (situacao) filtros.push({ rotulo: 'Situação', valor: Rotulos.unidadeSituacao[situacao] });
    return Saidas.deLista('Posição das vendas', colunas.map((c) => c[0]), visiveis().map((u) => colunas.map((c) => c[2](u))), {
      subtitulo: escolhida ? escolhida.NOME : '', tipos: colunas.map((c) => c[1]), filtros,
      quadros: Object.entries(Rotulos.unidadeSituacao).map(([id, nome]) => {
        const n = unidades.filter((u) => u.SITUACAO === id).length;
        return { rotulo: nome, valor: n + ' (' + parte(n, unidades.length) + ')', tipo: 'texto' };
      })
    });
  }, { idEmpresa: () => (obras.find((o) => String(o.ID_EMPREENDIMENTO) === obra.value) || {}).ID_EMPRESA });

  $('filtros').addEventListener('submit', (e) => e.preventDefault());
  obra.addEventListener('change', carregar);

  const rObras = await Api.get('/api/imob/empreendimentos');
  if (!(await Mensagens.tratar(rObras))) return;
  obras = rObras.dados || [];
  obra.append(...obras.map((o) => new Option(o.NOME + (o.ATIVO ? '' : ' (desativado)'), o.ID_EMPREENDIMENTO)));
  const existe = (id) => obras.some((o) => String(o.ID_EMPREENDIMENTO) === id);
  const primeira = obras.find((o) => o.ATIVO && o.QTD_UNIDADES > 0);
  obra.value = salvos.obra === '' ? '' : existe(salvos.obra) ? salvos.obra : primeira ? primeira.ID_EMPREENDIMENTO : '';
  await carregar();
  abrirAba(location.hash === '#posicao' ? 'posicao' : 'mapa');
  obra.focus();
});
