/* =============================================================================
   SistemaCMJ - js/layout.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 16/11/2026 (fase 3b)
   Descrição : Moldura de toda tela do sistema (esboço aprovado em 16/11/2026):
               topo (logomarca, busca geral, usuário, ⚙ Preferências (04h2), Sair), menu lateral em
               árvore (CLAUDE.md seção 3 item 8) e painel de ajuda "?".
               A página informa no <body>:
                 data-tela   = tela de origem (auditoria/log), ex.: cad/pessoas.html
                 data-menu   = item do menu a destacar (padrão: data-tela)
                 data-ajuda  = arquivo de ajuda em /ajuda (sem .html)
                               ou geral:<página> = ajuda exclusiva do administrador
                               geral, pela API (/api/ajuda-geral; 22/11/2026, 03g)
               Layout.iniciar() devolve { sessao, acoes } -- acoes = ações
               permitidas na tela (Set: VER, INCLUIR, ALTERAR, EXCLUIR...),
               para esconder os botões (a procedure confere de novo).
               04h2 (pedido do Celso, 27/11/2026): item fixo "Início" no alto
               do menu e o caminho acima do título (.caminho) montado pelo
               menu, com cada pedaço clicável: Início volta à tela inicial e
               cada grupo abre aquele nível no menu lateral.
               04h2e: tamanho das letras pela preferência FONTE_TAMANHO
               (classe fonte-* no <html>, guardada na sessão do navegador
               para não piscar; Layout.aplicarAparencia(true) relê) e botão
               ☰ que recolhe o menu lateral (lembrado neste computador).
               04h4 (P06): tema claro/escuro pela preferência TEMA (SISTEMA =
               segue o Windows e troca sozinho quando o Windows muda; CLARO;
               ESCURO) no atributo data-tema do <html>. A escolha fica também
               neste computador (localStorage cmj.tema) para a tela não piscar
               e para o login abrir no tema de quem usou por último.
               Layout.acoesDe(caminho) = ações em OUTRA tela do menu (ex.: o
               atalho "Lixeira desta tela" só aparece para quem vê a Lixeira).
               P30 (05/12/2026): aviso "telas novas esperando liberação" ao
               administrador geral (quem pode ALTERAR em Módulos e telas), uma
               vez por sessão do navegador: dentro do "O que há de novo" ou
               numa janela própria, com atalho para a tela.
               P34b (07/12/2026): código curto da tela (ex.: FIN-0008), discreto
               ao lado do caminho (clicar copia), no rodapé da impressão, no
               título da ajuda, na janela de erro (Mensagens) e no registro de
               erros (cabeçalho X-Tela-Codigo). Ficha aberta pela lista tem o
               seu próprio (/api/menu/fichas). Layout.codigoTela() devolve o
               código da tela aberta; Layout.telasDoUsuario() a lista de telas
               e fichas que o usuário pode abrir (busca do topo, P34c).
               P34c (07/12/2026): a busca do topo abre a tela pelo código, como a
               transação do SAP ("FIN-0008", "fin8", "fin 0008") ou por parte do
               nome ("livro caixa"), só entre as telas que o usuário pode abrir;
               setas escolhem, Enter abre, Esc fecha. Ficha que precisa de um
               registro abre a lista dela. Busca de clientes e documentos: depois.
               P36 (07/12/2026): Enter passa para o próximo campo (como o Tab) em
               todas as fichas e janelas de digitação, pela preferência
               ENTER_PROXIMO_CAMPO (padrão S). Fora: filtros das listas (Enter =
               Mostrar), formulário com data-enter-envia, área de texto,
               botões, links, listas de escolha abertas, e o login e a troca de
               senha (não chamam Layout.iniciar). No último campo vai ao botão Gravar sem gravar. Tela
               que trata o Enter por conta própria chama preventDefault antes.
               P50b-1 (21/12/2026): número do parâmetro onde ele age. O elemento
               com data-parametro="CHAVE" (ou "CHAVE1 CHAVE2") ganha "nº 37" ao
               lado do rótulo; para quem pode ver os parâmetros é um link que
               abre a tela já nele, em outra aba. Nas dicas e nas janelas, a
               chave escrita no texto vira o número. Componente
               ParametroNumero (fim deste arquivo).
               P50b-2a (21/12/2026): a ajuda de cada tela termina com o quadro
               "Parâmetros que esta tela usa", montado pelo banco
               (/api/sis/parametros/tela, pelo código curto da tela); no texto
               da ajuda a chave do parâmetro também vira o número.
   ========================================================================== */
'use strict';

const Layout = (() => {
  const CHAVE_ABERTOS = 'cmj_menu_abertos';
  let nos = new Map();
  let abertos = new Set();
  let telaMenu = '';
  let fichas = [];        // P34b: fichas que o usuário pode abrir (/api/menu/fichas)
  let codigoAtual = '';   // P34b: código curto da tela aberta

  const CHAVE_APARENCIA = 'cmj.aparencia';        // sessionStorage: { fonte, tema, enter }
  let enterPassaCampo = true;                     // P36: preferência ENTER_PROXIMO_CAMPO
  let telaInterna = false;                        // P36: só nas telas com a moldura (não no login nem na troca de senha)
  const CHAVE_TEMA = 'cmj.tema';                  // localStorage: SISTEMA | CLARO | ESCURO
  const CHAVE_MENU_RECOLHIDO = 'cmj.menu.recolhido'; // localStorage: '1' = recolhido
  const CLASSES_FONTE = { PEQUENA: 'fonte-pequena', GRANDE: 'fonte-grande', MUITO_GRANDE: 'fonte-muito-grande' };

  function aplicarFonte(fonte) {
    const html = document.documentElement;
    for (const c of Object.values(CLASSES_FONTE)) html.classList.remove(c);
    if (CLASSES_FONTE[fonte]) html.classList.add(CLASSES_FONTE[fonte]);
  }
  // Tema (04h4): SISTEMA segue o Windows (prefers-color-scheme) e acompanha a troca.
  let temaEscolhido = 'SISTEMA';
  const escuroDoWindows = window.matchMedia ? window.matchMedia('(prefers-color-scheme: dark)') : null;
  function aplicarTema(tema) {
    temaEscolhido = ['CLARO', 'ESCURO', 'SISTEMA'].includes(tema) ? tema : 'SISTEMA';
    const escuro = temaEscolhido === 'ESCURO' || (temaEscolhido === 'SISTEMA' && !!(escuroDoWindows && escuroDoWindows.matches));
    document.documentElement.dataset.tema = escuro ? 'escuro' : 'claro';
    try { localStorage.setItem(CHAVE_TEMA, temaEscolhido); } catch { /* sem armazenamento */ }
  }
  if (escuroDoWindows) escuroDoWindows.addEventListener('change', () => { if (temaEscolhido === 'SISTEMA') aplicarTema('SISTEMA'); });

  // Já ao carregar o script (antes da tela aparecer), para não piscar.
  try { aplicarTema(localStorage.getItem(CHAVE_TEMA) || 'SISTEMA'); } catch { aplicarTema('SISTEMA'); }
  try { aplicarFonte((JSON.parse(sessionStorage.getItem(CHAVE_APARENCIA) || 'null') || {}).fonte); } catch { /* sem armazenamento */ }
  try { if (localStorage.getItem(CHAVE_MENU_RECOLHIDO) === '1') document.documentElement.classList.add('menu-recolhido'); } catch { /* idem */ }

  async function aplicarAparencia(reler) {
    let guardada = null;
    try { guardada = JSON.parse(sessionStorage.getItem(CHAVE_APARENCIA) || 'null'); } catch { guardada = null; }
    if (guardada && guardada.tema && guardada.enter && !reler) { aplicarFonte(guardada.fonte); aplicarTema(guardada.tema); enterPassaCampo = guardada.enter !== 'N'; return; }
    const r = await Api.get('/api/sis/preferencias');
    if (!r.sucesso) return;
    const valor = (codigo, padrao) => ((r.dados || []).find((p) => p.CODIGO === codigo) || {}).VALOR || padrao;
    const fonte = valor('FONTE_TAMANHO', 'NORMAL');
    const tema = valor('TEMA', 'SISTEMA');
    const enter = valor('ENTER_PROXIMO_CAMPO', 'S');
    enterPassaCampo = enter !== 'N';
    try { sessionStorage.setItem(CHAVE_APARENCIA, JSON.stringify({ fonte, tema, enter })); } catch { /* sem armazenamento */ }
    aplicarFonte(fonte);
    aplicarTema(tema);
  }

  /* P36: Enter passa para o próximo campo (como o Tab) nas fichas e janelas de digitação. */
  const CAMPOS = 'input:not([type=hidden]):not([type=button]):not([type=submit]):not([type=reset]):not([type=file]), select, textarea';
  const visivel = (el) => !!(el.offsetWidth || el.offsetHeight || el.getClientRects().length) && getComputedStyle(el).visibility !== 'hidden';
  const editavel = (el) => !el.disabled && !el.readOnly && el.tabIndex >= 0 && !el.closest('[hidden], [inert], fieldset[disabled]') && visivel(el);

  function botaoGravarDe(area) {
    if (area.tagName === 'FORM') {
      return area.querySelector('button[type=submit]:not([disabled])')
        || (area.id ? document.querySelector('button[type=submit][form="' + area.id + '"]:not([disabled])') : null);
    }
    return area.querySelector('.botao-principal:not([disabled])');
  }

  document.addEventListener('keydown', (e) => {
    if (!telaInterna || !enterPassaCampo || e.key !== 'Enter' || e.defaultPrevented || e.isComposing || e.ctrlKey || e.altKey || e.shiftKey || e.metaKey) return;
    const campo = e.target;
    if (!(campo instanceof HTMLElement) || !campo.matches(CAMPOS) || campo.tagName === 'TEXTAREA') return;
    if (campo.type === 'search' || campo.getAttribute('aria-expanded') === 'true') return;
    const form = campo.form || campo.closest('form');
    if (form && (form.getAttribute('role') === 'search' || form.classList.contains('filtros') || form.hasAttribute('data-enter-envia'))) return; // filtros: Enter = Mostrar
    const area = form || campo.closest('dialog');
    if (!area) return;
    e.preventDefault();
    const campos = [...area.querySelectorAll(CAMPOS)].filter((c) => c === campo || editavel(c));
    const proximo = campos[campos.indexOf(campo) + 1];
    if (proximo) {
      proximo.focus();
      if (typeof proximo.select === 'function' && /^(text|number|tel|email|url|)$/.test(proximo.type || '')) { try { proximo.select(); } catch { /* sem seleção */ } }
    } else {
      botaoGravarDe(area)?.focus();
    }
  });

  const SETA_ABRIR = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M9 6l6 6-6 6"/></svg>';
  const LUPA = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/></svg>';

  async function aplicarIdentidade() {
    const r = await Api.get('/api/identidade');
    if (r.sucesso && r.dados) {
      document.documentElement.style.setProperty('--cor-principal', r.dados.corPrincipal);
      document.documentElement.style.setProperty('--cor-secundaria', r.dados.corSecundaria);
      // Nome do sistema pelo parâmetro SISTEMA_NOME (17/11/2026): título da aba e textos marcados.
      if (r.dados.nomeSistema) {
        document.title = document.title.replace('SistemaCMJ', r.dados.nomeSistema);
        for (const e of document.querySelectorAll('[data-nome-sistema]')) e.textContent = e.dataset.nomeSistema.replace('{sistema}', r.dados.nomeSistema);
      }
      if (r.dados.ambiente === 'TESTE') marcarAmbienteTeste();
    }
  }

  // Ambiente de teste (P28b3, 28/11/2026; parâmetro AMBIENTE = TESTE): faixa no alto de todas as
  // telas (também no login e na impressão) e "[TESTE]" no título da aba, para ninguém confundir
  // com o sistema oficial.
  function marcarAmbienteTeste() {
    document.documentElement.classList.add('ambiente-teste');
    if (!document.title.startsWith('[TESTE] ')) document.title = '[TESTE] ' + document.title;
    if (document.getElementById('faixa-ambiente')) return;
    const faixa = Util.el('div', 'faixa-ambiente', 'AMBIENTE DE TESTE · nada aqui tem valor oficial · os e-mails vão só para a equipe de teste');
    faixa.id = 'faixa-ambiente';
    faixa.setAttribute('role', 'status');
    document.body.prepend(faixa);
  }

  function montarTopo(sessao) {
    const topo = document.getElementById('topo');
    if (!topo) return;
    topo.replaceChildren();

    // ☰ recolhe ou mostra o menu lateral (04h2e): mais espaço em telas menores.
    const botaoMenu = Util.el('button', 'botao topo-menu', '☰');
    botaoMenu.type = 'button';
    botaoMenu.setAttribute('aria-label', 'Recolher ou mostrar o menu');
    botaoMenu.dataset.dica = 'Recolhe o menu ao lado, para a tela ficar mais larga (clique de novo para mostrar). O sistema lembra neste computador.';
    const marcarBotao = () => botaoMenu.setAttribute('aria-expanded', document.documentElement.classList.contains('menu-recolhido') ? 'false' : 'true');
    marcarBotao();
    botaoMenu.addEventListener('click', () => {
      const recolhido = document.documentElement.classList.toggle('menu-recolhido');
      try { localStorage.setItem(CHAVE_MENU_RECOLHIDO, recolhido ? '1' : '0'); } catch { /* sem armazenamento */ }
      marcarBotao();
    });
    topo.append(botaoMenu);

    const linkInicio = Util.el('a');
    linkInicio.href = '/';
    const logo = Util.el('img', 'topo-logo');
    logo.src = '/api/identidade/logo/horizontal';
    logo.alt = 'Logomarca da empresa - ir para o início';
    linkInicio.append(logo);

    const busca = Util.el('div', 'topo-busca');
    const rotulo = Util.el('label');
    const icone = Util.el('span');
    icone.innerHTML = LUPA;
    const textoRotulo = Util.el('span', 'so-leitor', 'Busca geral');
    const campo = Util.el('input');
    campo.type = 'search';
    campo.placeholder = 'Ir para a tela: código (ex.: FIN-0008) ou nome';
    campo.dataset.dica = 'Digite o código da tela (FIN-0008, fin8) ou parte do nome e tecle Enter. Mostra só as telas que você pode abrir.';
    rotulo.append(icone, textoRotulo, campo);
    busca.append(rotulo);
    ligarBusca(busca, campo);

    const usuario = Util.el('div', 'topo-usuario');
    const nome = Util.el('div', 'topo-usuario-nome');
    const linkSenha = Util.el('a', null, 'Trocar senha');
    linkSenha.href = '/trocar-senha.html';
    const detalhe = Util.el('span', null, sessao.nivelNome ? sessao.nivelNome + ' · ' : '');
    detalhe.append(linkSenha);
    if (sessao.versao) {
      // Versão do sistema: atalho para Sistema › Versões (04c2, P22).
      const linkVersao = Util.el('a', 'topo-versao', 'v' + sessao.versao);
      linkVersao.href = '/sis/versoes.html';
      linkVersao.dataset.dica = 'Versão do sistema. Clique para ver o que mudou em cada versão.';
      detalhe.append(' · ', linkVersao);
    }
    nome.append(Util.el('strong', null, sessao.nome || sessao.login), detalhe);
    // Minhas preferências (04h2, P03): para todos os usuários.
    const preferencias = Util.el('a', 'botao topo-preferencias', '⚙');
    preferencias.href = '/sis/preferencias.html';
    preferencias.setAttribute('aria-label', 'Minhas preferências');
    preferencias.dataset.dica = 'Minhas preferências: como a tela inicial abre (lista, período) e outras escolhas suas.';
    const sair = Util.el('button', 'botao', 'Sair');
    sair.type = 'button';
    sair.addEventListener('click', async () => {
      await Api.post('/api/logout');
      sessionStorage.removeItem(CHAVE_ABERTOS);
      sessionStorage.removeItem('cmj.novidades.conferidas');
      sessionStorage.removeItem('cmj.telasnovas.conferidas');
      sessionStorage.removeItem(CHAVE_APARENCIA);
      location.href = '/login.html';
    });
    usuario.append(nome, preferencias, sair);

    topo.append(linkInicio, busca, usuario);
  }

  /* Busca do topo (P34c): telas pelo código curto ou pelo nome. */
  const semAcento = (s) => String(s || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();

  /** "FIN-0008", "fin8", "fin 0008", "bco-1" -> "FIN-0008" / "BCO-0001"; senão ''. */
  function codigoDigitado(texto) {
    const m = /^([a-z]{2,5})[\s.\-_]*0*([0-9]{1,4})$/i.exec(String(texto || '').trim());
    return m ? m[1].toUpperCase() + '-' + m[2].padStart(4, '0') : '';
  }

  function procurarTelas(texto) {
    const todas = telasDoUsuario();
    const codigo = codigoDigitado(texto);
    if (codigo) {
      const exata = todas.filter((t) => t.codigo === codigo);
      if (exata.length) return exata;
    }
    const termos = semAcento(texto).split(/\s+/).filter(Boolean);
    if (!termos.length) return [];
    return todas
      .filter((t) => { const alvo = semAcento(t.codigo + ' ' + t.nome); return termos.every((p) => alvo.includes(p)); })
      .sort((a, b) => (a.ficha - b.ficha) || a.codigo.localeCompare(b.codigo))
      .slice(0, 12);
  }

  function abrirTela(t) {
    if (!t) return;
    const destino = t.ficha && t.lista ? t.lista : t.caminho;
    location.href = '/' + (destino === 'index.html' ? '' : destino);
  }

  function ligarBusca(caixa, campo) {
    const lista = Util.el('ul', 'busca-telas');
    lista.id = 'busca-telas';
    lista.setAttribute('role', 'listbox');
    lista.setAttribute('aria-label', 'Telas encontradas');
    lista.hidden = true;
    caixa.append(lista);
    campo.setAttribute('role', 'combobox');
    campo.setAttribute('aria-autocomplete', 'list');
    campo.setAttribute('aria-controls', 'busca-telas');
    campo.setAttribute('aria-expanded', 'false');
    campo.autocomplete = 'off';
    let achadas = [];
    let marcada = -1;

    const fechar = () => { lista.hidden = true; campo.setAttribute('aria-expanded', 'false'); campo.removeAttribute('aria-activedescendant'); };
    const marcar = (i) => {
      marcada = i;
      [...lista.children].forEach((li, k) => li.setAttribute('aria-selected', k === i ? 'true' : 'false'));
      if (i >= 0 && lista.children[i]) { campo.setAttribute('aria-activedescendant', lista.children[i].id); lista.children[i].scrollIntoView({ block: 'nearest' }); }
    };
    const desenhar = () => {
      const texto = campo.value;
      achadas = procurarTelas(texto);
      lista.replaceChildren();
      if (!texto.trim()) { fechar(); return; }
      if (!achadas.length) {
        const codigo = codigoDigitado(texto);
        lista.append(Util.el('li', 'busca-telas-vazio', codigo
          ? 'Nenhuma tela ' + codigo + ' liberada para você.'
          : 'Nenhuma tela encontrada. Busca de clientes e documentos: em breve.'));
      }
      achadas.forEach((t, i) => {
        const li = Util.el('li', 'busca-telas-item');
        li.id = 'busca-tela-' + i;
        li.setAttribute('role', 'option');
        li.append(Util.el('span', 'busca-telas-codigo', t.codigo), Util.el('span', null, t.nome));
        if (t.ficha && t.lista) li.append(Util.el('span', 'busca-telas-obs', 'abre pela lista'));
        li.addEventListener('mousedown', (e) => { e.preventDefault(); abrirTela(t); });
        lista.append(li);
      });
      lista.hidden = false;
      campo.setAttribute('aria-expanded', 'true');
      marcar(achadas.length ? 0 : -1);
    };

    campo.addEventListener('input', desenhar);
    campo.addEventListener('focus', () => { if (campo.value.trim()) desenhar(); });
    campo.addEventListener('blur', () => setTimeout(fechar, 150));
    campo.addEventListener('keydown', (e) => {
      if (e.key === 'ArrowDown' && achadas.length) { e.preventDefault(); if (lista.hidden) desenhar(); marcar((marcada + 1) % achadas.length); }
      else if (e.key === 'ArrowUp' && achadas.length) { e.preventDefault(); marcar((marcada - 1 + achadas.length) % achadas.length); }
      else if (e.key === 'Enter') { e.preventDefault(); if (achadas.length) abrirTela(achadas[Math.max(marcada, 0)]); }
      else if (e.key === 'Escape') { if (!lista.hidden) { e.preventDefault(); e.stopPropagation(); fechar(); } else { campo.value = ''; } }
    });
  }

  function carregarMenu(linhas) {
    nos = new Map();
    for (const l of linhas) nos.set(l.CHAVE, { ...l, filhos: [] });
    for (const n of nos.values()) {
      const pai = nos.get(n.CHAVE_PAI);
      if (pai) pai.filhos.push(n);
    }
  }

  function filhosDe(chave) {
    if (!chave) return [...nos.values()].filter((n) => !n.CHAVE_PAI);
    return nos.get(chave)?.filhos ?? [];
  }

  /* Menu em árvore (pedido do Celso, 16/11/2026): clicar no módulo abre as telas
     logo abaixo dele, sem esconder o caminho; clicar de novo no nível de cima
     fecha (volta). Abrir um grupo fecha os irmãos dele, para a árvore não crescer. */
  function desenharMenu() {
    const menu = document.getElementById('menu');
    if (!menu) return;
    menu.replaceChildren();
    menu.setAttribute('aria-label', 'Menu do sistema');
    menu.append(Util.el('div', 'menu-titulo', 'Menu'));
    // Início sempre à mão, em qualquer nível do menu (04h2).
    const inicio = Util.el('a', 'menu-item nivel-0 menu-inicio');
    inicio.href = '/';
    inicio.dataset.dica = 'Volta para a tela inicial (agenda financeira).';
    if (telaMenu === 'index.html' && (location.pathname === '/' || location.pathname === '/index.html')) { inicio.classList.add('ativo'); inicio.setAttribute('aria-current', 'page'); }
    inicio.append(Util.el('span', null, '🏠 Início'));
    menu.append(inicio);

    const raiz = filhosDe('');
    if (raiz.length === 0) menu.append(Util.el('div', 'menu-rodape', 'Nenhuma tela liberada para o seu usuário.'));
    desenharNivel(menu, raiz, 0);
    menu.append(Util.el('div', 'menu-rodape', 'Aparecem só os módulos e as telas liberados para o seu usuário.'));
  }

  function desenharNivel(destino, itens, nivel) {
    const classeNivel = 'nivel-' + Math.min(nivel, 4);
    for (const n of itens) {
      if (n.TIPO === 'TELA') {
        const item = Util.el('a', 'menu-item ' + classeNivel);
        item.href = '/' + n.CAMINHO;
        if (n.CAMINHO === telaMenu) { item.classList.add('ativo'); item.setAttribute('aria-current', 'page'); }
        item.append(Util.el('span', null, n.NOME));
        destino.append(item);
        continue;
      }
      const aberto = abertos.has(n.CHAVE);
      const botao = Util.el('button', 'menu-item menu-grupo ' + classeNivel);
      botao.type = 'button';
      botao.dataset.chave = n.CHAVE;
      botao.setAttribute('aria-expanded', aberto ? 'true' : 'false');
      const seta = Util.el('span', 'menu-seta');
      seta.innerHTML = SETA_ABRIR;
      botao.append(seta, Util.el('span', null, n.NOME));
      botao.addEventListener('click', () => alternar(n));
      destino.append(botao);
      if (aberto) {
        const grupo = Util.el('div', 'menu-subnivel');
        grupo.setAttribute('role', 'group');
        grupo.setAttribute('aria-label', n.NOME);
        desenharNivel(grupo, n.filhos, nivel + 1);
        destino.append(grupo);
      }
    }
  }

  function fecharComDescendentes(chave) {
    abertos.delete(chave);
    for (const f of nos.get(chave)?.filhos ?? []) fecharComDescendentes(f.CHAVE);
  }

  function alternar(n) {
    if (abertos.has(n.CHAVE)) {
      fecharComDescendentes(n.CHAVE);
    } else {
      for (const irmao of filhosDe(n.CHAVE_PAI)) if (irmao.CHAVE !== n.CHAVE) fecharComDescendentes(irmao.CHAVE);
      abertos.add(n.CHAVE);
    }
    sessionStorage.setItem(CHAVE_ABERTOS, JSON.stringify([...abertos]));
    desenharMenu();
    document.querySelector('#menu [data-chave="' + n.CHAVE + '"]')?.focus();
  }

  /* Caminho acima do título (04h2): Início › módulo › grupo, montado pelo menu
     (nada escrito à mão nas telas). Clicar num grupo abre aquele nível no menu. */
  function montarCaminho(tela) {
    const caixa = document.querySelector('.cabecalho .caminho');
    if (!caixa || !tela || location.pathname === '/' || location.pathname === '/index.html') return;
    const cadeia = [];
    for (let pai = nos.get(tela.CHAVE_PAI); pai; pai = nos.get(pai.CHAVE_PAI)) cadeia.unshift(pai);
    const sep = () => Util.el('span', 'caminho-sep', ' › ');
    caixa.replaceChildren();
    const inicio = Util.el('a', 'caminho-link', 'Início');
    inicio.href = '/';
    inicio.dataset.dica = 'Volta para a tela inicial.';
    caixa.append(inicio);
    cadeia.forEach((n, i) => {
      const b = Util.el('button', 'caminho-link', n.NOME);
      b.type = 'button';
      b.dataset.dica = 'Abre "' + n.NOME + '" no menu ao lado, para escolher outra tela.';
      b.addEventListener('click', () => {
        abertos = new Set(cadeia.slice(0, i + 1).map((x) => x.CHAVE));
        sessionStorage.setItem(CHAVE_ABERTOS, JSON.stringify([...abertos]));
        desenharMenu();
        const alvo = document.querySelector('#menu [data-chave="' + n.CHAVE + '"]');
        if (alvo) { alvo.scrollIntoView({ block: 'nearest' }); alvo.focus(); }
      });
      caixa.append(sep(), b);
    });
    // Ficha aberta pela lista (ex.: lançamento): o último pedaço leva de volta à lista.
    const caminhoTela = '/' + String(tela.CAMINHO).split('?')[0];
    if (location.pathname !== caminhoTela) {
      const lista = Util.el('a', 'caminho-link', tela.NOME);
      lista.href = '/' + tela.CAMINHO;
      caixa.append(sep(), lista);
    }
  }

  /* Código curto da tela (P34b): a ficha aberta tem o seu; senão, o da tela do menu. */
  function mostrarCodigo(tela) {
    const pagina = location.pathname === '/' ? 'index.html' : location.pathname.substring(1);
    const ficha = fichas.find((f) => f.CAMINHO === pagina);
    codigoAtual = ficha ? ficha.CODIGO_CURTO : (tela && tela.CODIGO_CURTO) || '';
    document.body.dataset.codigoTela = codigoAtual;
    if (!codigoAtual) return;
    const nomeTela = ficha ? ficha.NOME : tela.NOME;

    // Telas: ao lado do caminho; fichas (sem caminho): ao lado do "‹ Voltar para a lista".
    const caixa = document.querySelector('.cabecalho .caminho');
    const voltar = caixa ? null : document.querySelector('.cabecalho #link-voltar');
    if (caixa || voltar) {
      const botao = Util.el('button', 'codigo-curto-tela', codigoAtual);
      botao.type = 'button';
      botao.dataset.dica = 'Código desta tela. Informe-o ao pedir ajuda ou melhorias (ex.: "na tela ' + codigoAtual + '…"). Clique para copiar.';
      botao.setAttribute('aria-label', 'Código da tela ' + codigoAtual + '. Clique para copiar.');
      botao.addEventListener('click', async () => {
        try {
          await navigator.clipboard.writeText(codigoAtual);
          Mensagens.sucesso('Código ' + codigoAtual + ' copiado.');
        } catch {
          Mensagens.alerta('Não foi possível copiar. O código desta tela é ' + codigoAtual + '.');
        }
      });
      if (caixa) caixa.append(Util.el('span', 'caminho-sep', ' · '), botao);
      else voltar.after(Util.el('span', 'caminho-sep', ' · '), botao);
    }
    // Rodapé de toda página impressa (só aparece na impressão).
    const rodape = Util.el('div', 'so-impressao rodape-impressao-tela', 'Tela ' + codigoAtual + ' · ' + nomeTela);
    rodape.setAttribute('aria-hidden', 'true');
    document.body.append(rodape);
  }

  /** Código curto da tela aberta (P34b; vazio se não tiver). */
  function codigoTela() { return codigoAtual; }

  /** Telas do menu e fichas que o usuário pode abrir (P34c: busca do topo). */
  function telasDoUsuario() {
    const telas = [...nos.values()].filter((n) => n.TIPO === 'TELA' && n.CODIGO_CURTO)
      .map((n) => ({ codigo: n.CODIGO_CURTO, nome: n.NOME, caminho: n.CAMINHO, ficha: false }));
    const outras = fichas.map((f) => ({ codigo: f.CODIGO_CURTO, nome: f.NOME, caminho: f.CAMINHO, lista: f.CAMINHO_LISTA, ficha: true }));
    return telas.concat(outras);
  }

  function ligarAjuda() {
    const botao = document.getElementById('botao-ajuda');
    const painel = document.getElementById('ajuda');
    const arquivo = document.body.dataset.ajuda;
    if (!botao || !painel || !arquivo) return;
    let carregada = false;

    const fechar = () => { painel.hidden = true; botao.setAttribute('aria-expanded', 'false'); botao.focus(); };
    botao.setAttribute('aria-expanded', 'false');
    botao.addEventListener('click', async () => {
      if (!painel.hidden) { fechar(); return; }
      if (!carregada) {
        painel.replaceChildren(Util.el('p', 'suave', 'Carregando a ajuda…'));
        try {
          let doc;
          if (arquivo.startsWith('geral:')) {
            // Tela exclusiva do administrador geral: a ajuda vem só pela API (03g).
            const r = await Api.get('/api/ajuda-geral/' + encodeURIComponent(arquivo.substring(6)));
            if (!r.sucesso) throw new Error();
            doc = new DOMParser().parseFromString('<title></title><body>' + r.dados.html + '</body>', 'text/html');
            doc.title = r.dados.titulo;
          } else {
            const resp = await fetch('/ajuda/' + arquivo + '.html', { credentials: 'same-origin' });
            if (!resp.ok) throw new Error();
            doc = new DOMParser().parseFromString(await resp.text(), 'text/html');
          }
          const topo = Util.el('div', 'ajuda-topo');
          topo.append(Util.el('strong', null, (doc.title || 'Ajuda') + (codigoAtual ? ' · ' + codigoAtual : '')));
          const x = Util.el('button', 'botao-icone', '×');
          x.type = 'button';
          x.setAttribute('aria-label', 'Fechar ajuda');
          x.addEventListener('click', fechar);
          topo.append(x);
          const comum = !arquivo.startsWith('geral:');
          const quadro = comum ? await ParametroNumero.quadroDaTela(codigoAtual) : null;
          if (comum) ParametroNumero.numerarTextos(doc.body);   // na ajuda do administrador geral a chave fica (scripts)
          painel.replaceChildren(topo, ...[...doc.body.children].map((n) => document.importNode(n, true)));
          if (quadro) painel.append(quadro);
          carregada = true;
        } catch {
          painel.replaceChildren(Util.el('p', null, 'A ajuda desta tela ainda não está disponível.'));
        }
      }
      painel.hidden = false;
      botao.setAttribute('aria-expanded', 'true');
    });
  }

  /** Aviso "O que há de novo" (04c2, P22): uma vez por usuário e versão, depois do login.
      Confere só uma vez por sessão do navegador; Entendi marca como visto no banco. */
  async function verNovidades(telasNovas = []) {
    const CHAVE = 'cmj.novidades.conferidas';
    if (sessionStorage.getItem(CHAVE)) return false;
    const r = await Api.get('/api/sis/novidades');
    if (!r.sucesso) return false;     // aviso nunca atrapalha o uso da tela
    sessionStorage.setItem(CHAVE, '1');
    const itens = r.dados || [];
    if (!itens.length) return false;

    const janela = document.createElement('dialog');
    janela.className = 'janela janela-novidades';
    janela.setAttribute('aria-labelledby', 'novidades-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, 'O que há de novo');
    h2.id = 'novidades-titulo';
    topo.append(h2);
    const corpo = Util.el('div', 'novidades-corpo');
    let lista = null;
    let versao = null;
    for (const n of itens) {
      if (n.VERSAO !== versao) {
        versao = n.VERSAO;
        corpo.append(Util.el('h3', 'versao-titulo', 'Versão ' + n.VERSAO + (n.DT_VERSAO ? ' (' + n.DT_VERSAO + ')' : '')));
        lista = Util.el('ul', 'versao-itens');
        corpo.append(lista);
      }
      const li = Util.el('li');
      li.append(Util.el('span', 'etiqueta etiqueta-' + String(n.TIPO || '').toLowerCase(), n.TIPO_NOME), ' ', n.TEXTO || '');
      lista.append(li);
    }
    const omitidas = itens[0].VERSOES_OMITIDAS || 0;
    if (omitidas > 0) corpo.append(Util.el('p', 'suave', 'Mais ' + omitidas + (omitidas === 1 ? ' versão anterior' : ' versões anteriores') + ' em Sistema › Versões.'));
    if (telasNovas.length) corpo.append(Util.el('p', 'aviso-faixa', textoTelasNovas(telasNovas)));

    const barra = Util.el('div', 'janela-botoes');
    const fechar = async (destino) => {
      await Api.post('/api/sis/novidades/vista');
      janela.close();
      janela.remove();
      if (destino) location.href = destino;
    };
    const todas = Util.el('button', 'botao', 'Ver todas as versões');
    todas.type = 'button';
    todas.addEventListener('click', () => fechar('/sis/versoes.html'));
    if (telasNovas.length) {
      const liberar = Util.el('button', 'botao', 'Liberar telas novas');
      liberar.type = 'button';
      liberar.addEventListener('click', () => fechar('/sis/modulos.html?pendentes=1'));
      barra.append(liberar);
    }
    const entendi = Util.el('button', 'botao botao-principal', 'Entendi');
    entendi.type = 'button';
    entendi.addEventListener('click', () => fechar(null));
    barra.append(todas, entendi);
    janela.addEventListener('cancel', (e) => e.preventDefault());
    janela.append(topo, corpo, barra);
    document.body.append(janela);
    janela.showModal();
    entendi.focus();
    return true;
  }

  function textoTelasNovas(telas) {
    return (telas.length === 1 ? '1 tela nova esperando liberação' : telas.length + ' telas novas esperando liberação') + ' em Sistema › Módulos e telas:\n'
      + telas.slice(0, 8).map((t) => '• ' + t.MODULO_NOME + ' › ' + t.NOME).join('\n')
      + (telas.length > 8 ? '\n• e mais ' + (telas.length - 8) : '');
  }

  /** P30: telas novas esperando liberação (só para quem liga e desliga telas; uma vez por sessão). */
  async function telasNovasPendentes() {
    const CHAVE = 'cmj.telasnovas.conferidas';
    if (sessionStorage.getItem(CHAVE) || !acoesDe('sis/modulos.html').has('ALTERAR')) return [];
    const r = await Api.get('/api/sis/modulos/pendentes');
    if (!r.sucesso) return [];
    sessionStorage.setItem(CHAVE, '1');
    return r.dados || [];
  }

  /** Avisos depois de abrir a tela: "O que há de novo" e, junto ou sozinho, as telas novas (P30). */
  async function verAvisos() {
    const telasNovas = await telasNovasPendentes();
    const mostrou = await verNovidades(telasNovas);
    if (mostrou || !telasNovas.length || location.pathname === '/sis/modulos.html') return;
    if (await Mensagens.confirmar('Telas novas', textoTelasNovas(telasNovas), 'Abrir Módulos e telas'))
      location.href = '/sis/modulos.html?pendentes=1';
  }

  /** Monta a moldura. Devolve { sessao, acoes } ou não volta (vai ao login). */
  async function iniciar() {
    telaMenu = document.body.dataset.menu || document.body.dataset.tela || '';
    telaInterna = true;
    const [rSessao, rMenu, rFichas] = await Promise.all([Api.get('/api/sessao'), Api.get('/api/menu'), Api.get('/api/menu/fichas'), aplicarIdentidade()]);
    fichas = rFichas && rFichas.sucesso ? (rFichas.dados || []) : [];
    if (!rSessao.sucesso) { await Mensagens.tratar(rSessao); return { sessao: null, acoes: new Set() }; }
    const sessao = rSessao.dados;
    montarTopo(sessao);
    aplicarAparencia(false);

    let acoes = new Set();
    if (rMenu.sucesso) {
      carregarMenu(rMenu.dados || []);
      const tela = [...nos.values()].find((n) => n.TIPO === 'TELA' && n.CAMINHO === telaMenu);
      try { abertos = new Set(JSON.parse(sessionStorage.getItem(CHAVE_ABERTOS) || '[]')); } catch { abertos = new Set(); }
      if (tela) {
        acoes = new Set((tela.ACOES || '').split(',').filter(Boolean));
        // Abre o caminho até a tela atual (e só ele).
        abertos = new Set();
        for (let pai = nos.get(tela.CHAVE_PAI); pai; pai = nos.get(pai.CHAVE_PAI)) abertos.add(pai.CHAVE);
        sessionStorage.setItem(CHAVE_ABERTOS, JSON.stringify([...abertos]));
      }
      desenharMenu();
      montarCaminho(tela);
      mostrarCodigo(tela);
    } else {
      await Mensagens.tratar(rMenu);
    }

    ligarAjuda();
    verAvisos();
    ParametroNumero.iniciar();   // P50b-1: sem esperar, nunca atrasa a tela

    if (telaMenu && document.body.dataset.exigeTela !== undefined && !acoes.has('VER')) {
      await Mensagens.alerta('Você não tem acesso a esta tela ou ela não está liberada.');
      location.href = '/';
      return new Promise(() => {});
    }
    return { sessao, acoes };
  }

  /** Ações permitidas numa tela do menu (vazio = não vê ou não está pronta). Usar depois do iniciar(). */
  function acoesDe(caminho) {
    const tela = [...nos.values()].find((n) => n.TIPO === 'TELA' && n.CAMINHO === caminho);
    return new Set(tela ? (tela.ACOES || '').split(',').filter(Boolean) : []);
  }

  return { iniciar, aplicarIdentidade, acoesDe, aplicarAparencia, codigoTela, telasDoUsuario };
})();

/* Número do parâmetro onde ele age (P50b-1). Os números vêm do banco (/api/sis/parametros/numeros):
   nada de número escrito à mão na tela. Falhou a leitura? A tela segue sem os números. */
const ParametroNumero = (() => {
  let mapa = new Map();   // CHAVE -> { NUMERO, DESCRICAO, CAMINHO }
  let agendado = false;
  let pronto = Promise.resolve();   // termina quando os números chegaram (ou falharam)

  /** Troca a chave do parâmetro pelo número: "parâmetro FIN_NF_MAX_DIAS" -> "parâmetro nº 80". */
  function numerar(texto) {
    if (!mapa.size || !texto) return texto;
    return String(texto).replace(/\b[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+\b/g, (c) => (mapa.has(c) ? 'nº ' + mapa.get(c).NUMERO : c));
  }

  const chavesDe = (el) => (el.dataset.parametro || '').split(/\s+/).filter((c) => mapa.has(c));

  /** Final da dica do campo: "Parâmetro nº 37." */
  function textoDica(el) {
    const n = chavesDe(el).map((c) => mapa.get(c).NUMERO);
    if (!n.length) return '';
    return n.length === 1 ? 'Parâmetro nº ' + n[0] + '.' : 'Parâmetros nº ' + n.slice(0, -1).join(', ') + ' e ' + n[n.length - 1] + '.';
  }

  const enderecoDe = (p) => '/' + p.CAMINHO + (p.CAMINHO.includes('?') ? '&' : '?') + 'numero=' + p.NUMERO;

  function criarNumeros(chaves) {
    const caixa = Util.el('span', 'parametro-numeros');
    // Fora do nome do campo para o leitor de tela (a dica já diz o número) e fora da ordem do Tab.
    caixa.setAttribute('aria-hidden', 'true');
    for (const c of chaves) {
      const p = mapa.get(c);
      const n = Util.el(p.CAMINHO ? 'a' : 'span', 'parametro-numero-link', 'nº ' + p.NUMERO);
      if (p.CAMINHO) {
        n.href = enderecoDe(p);
        n.target = '_blank';
        n.rel = 'noopener';
        n.tabIndex = -1;
        n.dataset.dica = 'Parâmetro nº ' + p.NUMERO + ': ' + (p.DESCRICAO || c) + ' Clique para abrir este parâmetro em outra aba.';
      } else {
        n.dataset.dica = 'Parâmetro nº ' + p.NUMERO + ' do sistema. Para mudar, informe este número ao administrador.';
      }
      caixa.append(n);
    }
    return caixa;
  }

  /** Troca as chaves pelo número em todo o texto de um pedaço de página (a ajuda). */
  function numerarTextos(raiz) {
    const passeio = document.createTreeWalker(raiz, NodeFilter.SHOW_TEXT);
    while (passeio.nextNode()) {
      const novo = numerar(passeio.currentNode.data);
      if (novo !== passeio.currentNode.data) passeio.currentNode.data = novo;
    }
  }

  /** Quadro "Parâmetros que esta tela usa" (P50b-2a), recolhido; null se a tela não usa nenhum ou a leitura falhar. */
  async function quadroDaTela(codigo) {
    if (!codigo) return null;
    let lista;
    try {
      await pronto;
      const r = await Api.get('/api/sis/parametros/tela?codigo=' + encodeURIComponent(codigo));
      if (!r.sucesso) return null;
      lista = r.dados || [];
    } catch { return null; }
    if (!lista.length) return null;

    const quadro = Util.el('details', 'ajuda-parametros');
    quadro.append(Util.el('summary', null, 'Parâmetros que esta tela usa (' + lista.length + ')'));
    const comDescricao = lista.filter((p) => p.DESCRICAO);
    const doGeral = lista.filter((p) => !p.DESCRICAO);
    const temLink = lista.some((p) => p.CAMINHO);
    quadro.append(Util.el('p', 'suave', temLink ? 'Clique no número para abrir o parâmetro em outra aba.' : 'Para mudar algum, informe o número ao administrador.'));
    if (comDescricao.length) {
      const ul = Util.el('ul');
      for (const p of comDescricao) {
        const li = Util.el('li');
        const n = Util.el(p.CAMINHO ? 'a' : 'strong', null, 'nº ' + p.NUMERO);
        if (p.CAMINHO) {
          n.href = enderecoDe(p);
          n.target = '_blank';
          n.rel = 'noopener';
        }
        li.append(n, ' ' + numerar(p.DESCRICAO));
        ul.append(li);
      }
      quadro.append(ul);
    }
    if (doGeral.length) quadro.append(Util.el('p', 'ajuda-parametros-geral', 'Só o administrador geral altera: ' + doGeral.map((p) => 'nº ' + p.NUMERO).join(', ') + '.'));
    return quadro;
  }

  const feitos = new WeakMap();   // elemento -> { texto, caixa }
  function marcar() {
    agendado = false;
    for (const el of document.querySelectorAll('[data-parametro]')) {
      const chaves = chavesDe(el);
      const texto = chaves.join(' ');
      const antes = feitos.get(el);
      if (antes && antes.texto === texto && antes.caixa.isConnected) continue;
      if (antes) antes.caixa.remove();
      if (!chaves.length) { feitos.delete(el); continue; }
      const caixa = criarNumeros(chaves);
      if (el.matches('.campo')) caixa.classList.add('parametro-canto');
      if (el.matches('button')) el.after(caixa); else el.append(caixa);
      feitos.set(el, { texto, caixa });
    }
  }
  function agendar() {
    if (agendado) return;
    agendado = true;
    requestAnimationFrame(marcar);
  }

  function iniciar() { pronto = carregar(); return pronto; }
  async function carregar() {
    try {
      const r = await Api.get('/api/sis/parametros/numeros');
      if (!r.sucesso) return;
      mapa = new Map((r.dados || []).map((p) => [p.CHAVE, p]));
    } catch { return; }
    marcar();
    // Janelas e fichas montadas depois também ganham o número.
    new MutationObserver(agendar).observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['data-parametro'] });
  }

  /** Espera os números chegarem (ou falharem), para o texto montado pela tela já sair com eles (P52a). */
  const esperar = () => pronto;

  return { iniciar, esperar, numerar, textoDica, numerarTextos, quadroDaTela };
})();
