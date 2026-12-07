/* =============================================================================
   SistemaCMJ - js/sis/modulos.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 05/12/2026 (P30)
   Descrição : Tela Sistema › Módulos e telas (SIS_MODULO, só o administrador
               geral). Mesma árvore do menu, com:
                 - Ligar / Desligar módulo e tela; tela "Só para teste" (vê só
                   quem é usuário de teste e o nível 2) e "Liberar para todos";
                   "Manter desligada" para tela nova (sai do aviso);
                 - prévia antes de gravar (o que muda junto pelas dependências
                   e quantos usuários perdem acesso) e motivo, que fica no
                   histórico (parâmetro MODULOS_MOTIVO_OBRIGATORIO);
                 - fora da licença com cadeado, sem botão; tela ainda não
                   construída ("em construção") não liga;
                 - abas Usuários de teste e Histórico.
               Endereço ?pendentes=1 abre só as telas novas.
               Regras: SIS_Habilitacao_Gravar, SIS_Modulo_Listar, SIS_Testador_*,
               SIS_Habilitacao_Historico_Listar (P30a).
               P34b (07/12/2026): código curto da tela (ex.: FIN-0008) junto do
               código interno, e a busca também acha pelo código curto.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const podeAlterar = acoes.has('ALTERAR');
  let itens = [];
  let motivoObrigatorio = true;
  let testadoresCarregados = false;
  let historicoCarregado = false;

  // ---------- Abas ----------
  const abas = [...document.querySelectorAll('.aba')];
  function abrirAba(aba) {
    for (const a of abas) {
      const ativa = a === aba;
      a.setAttribute('aria-selected', ativa ? 'true' : 'false');
      a.tabIndex = ativa ? 0 : -1;
      $(a.getAttribute('aria-controls')).hidden = !ativa;
    }
    if (aba.id === 'aba-testadores' && !testadoresCarregados) carregarTestadores();
    if (aba.id === 'aba-historico' && !historicoCarregado) carregarHistorico();
  }
  abas.forEach((a) => a.addEventListener('click', () => abrirAba(a)));

  // ---------- Situação de cada linha ----------
  const ehTela = (n) => n.TIPO === 'TELA';
  const nova = (n) => ehTela(n) && n.PENDENTE && n.PRONTA;

  function etiquetas(n) {
    const e = [];
    if (!n.NA_LICENCA) e.push(['🔒 Fora da licença', 'etiqueta-licenca']);
    else if (ehTela(n) && !n.PRONTA) e.push(['Em construção', '']);
    else if (n.EM_USO && n.SO_TESTE) e.push(['Só para teste', 'etiqueta-teste']);
    else if (n.EM_USO) e.push(['Em uso', 'etiqueta-conciliado']);
    else if (n.HABILITADO) e.push(['Ligada (módulo desligado)', 'etiqueta-desligado']);
    else e.push([n.TIPO === 'MODULO' ? 'Desligado' : 'Desligada', 'etiqueta-desligado']);
    if (nova(n)) e.push(['Nova', 'etiqueta-novo']);
    if (n.PROTEGIDO) e.push(['Protegido', '']);
    const div = Util.el('div', 'etiquetas');
    for (const [texto, classe] of e) div.append(Util.el('span', 'etiqueta ' + classe, texto));
    return div;
  }

  function ultimaDecisao(n) {
    const div = Util.el('div', 'decisao');
    if (!n.DT_HABILITACAO) {
      if (ehTela(n) || n.TIPO === 'MODULO') div.append(Util.el('span', 'suave', nova(n) ? 'Nunca revisada' : '—'));
      return div;
    }
    div.append(Util.el('span', 'suave', Util.dataHora(n.DT_HABILITACAO) + (n.USUARIO_HABILITACAO ? ' · ' + n.USUARIO_HABILITACAO : '')));
    if (n.MOTIVO_HABILITACAO) div.append(Util.el('div', 'decisao-motivo', n.MOTIVO_HABILITACAO));
    return div;
  }

  function botao(texto, dica, fn, classe = '') {
    const b = Util.el('button', 'botao botao-pequeno ' + classe, texto);
    b.type = 'button';
    b.dataset.dica = dica;
    b.addEventListener('click', fn);
    return b;
  }

  function botoes(n) {
    const div = Util.el('div', 'grupo-acoes-linha');
    if (!podeAlterar || n.TIPO === 'MENU' || !n.NA_LICENCA || (ehTela(n) && !n.PRONTA)) return div;
    const nome = n.NOME;
    if (n.TIPO === 'MODULO') {
      if (n.HABILITADO && !n.PROTEGIDO) div.append(botao('Desligar', 'Tira o módulo ' + nome + ' do menu de todos. Nenhum dado é apagado.', () => acao(n, false, false, 'Desligar'), 'botao-perigo'));
      if (!n.HABILITADO) div.append(botao('Ligar', 'Mostra o módulo ' + nome + ' no menu de quem tem permissão.', () => acao(n, true, false, 'Ligar')));
      return div;
    }
    if (n.HABILITADO) {
      if (n.SO_TESTE) div.append(botao('Liberar para todos', 'A tela passa a aparecer para todos que têm permissão no perfil.', () => acao(n, true, false, 'Liberar para todos')));
      else if (!n.PROTEGIDO) div.append(botao('Só para teste', 'A tela fica visível só para os usuários de teste e o administrador geral.', () => acao(n, true, true, 'Deixar só para teste')));
      if (!n.PROTEGIDO) div.append(botao('Desligar', 'Tira a tela do menu de todos. Nenhum dado é apagado.', () => acao(n, false, false, 'Desligar'), 'botao-perigo'));
      return div;
    }
    div.append(botao('Ligar', 'Mostra a tela para quem tem permissão no perfil.', () => acao(n, true, false, 'Ligar')));
    div.append(botao('Só para teste', 'Liga a tela só para os usuários de teste e o administrador geral.', () => acao(n, true, true, 'Ligar só para teste')));
    if (n.PENDENTE) div.append(botao('Manter desligada', 'Deixa a tela desligada e tira do aviso de telas novas.', () => acao(n, false, false, 'Manter desligada')));
    return div;
  }

  // ---------- Lista ----------
  function combina(n, mostrar, busca) {
    if (busca && !(n.NOME || '').toLowerCase().includes(busca) && !(n.CODIGO || '').toLowerCase().includes(busca) && !(n.CODIGO_CURTO || '').toLowerCase().includes(busca)) return false;
    switch (mostrar) {
      case 'USO': return n.EM_USO && (n.TIPO !== 'TELA' || n.PRONTA);
      case 'DESLIGADO': return !n.HABILITADO && n.NA_LICENCA && (n.TIPO !== 'TELA' || n.PRONTA);
      case 'TESTE': return n.SO_TESTE && n.HABILITADO;
      case 'NOVAS': return nova(n);
      case 'LICENCA': return !n.NA_LICENCA;
      default: return true;
    }
  }

  function desenhar() {
    const corpo = $('linhas');
    corpo.replaceChildren();
    const mostrar = $('mostrar').value;
    const busca = $('busca').value.trim().toLowerCase();
    const filtrando = mostrar !== '' || busca !== '';
    const modulos = new Map(itens.filter((n) => n.TIPO === 'MODULO').map((n) => [n.MODULO_CODIGO, n]));
    const visiveis = itens.filter((n) => (filtrando ? n.TIPO !== 'MENU' && combina(n, mostrar, busca) : true));
    // Com filtro, a linha do módulo aparece como título das telas dele.
    const comModulo = new Set(visiveis.map((n) => n.MODULO_CODIGO));
    let qtdTelas = 0;
    for (const n of itens) {
      const ehModulo = n.TIPO === 'MODULO';
      const entra = visiveis.includes(n) || (filtrando && ehModulo && comModulo.has(n.MODULO_CODIGO));
      if (!entra) continue;
      if (ehTela(n)) qtdTelas++;
      const tr = Util.el('tr', ehModulo ? 'linha-modulo-p30' : (n.TIPO === 'MENU' ? 'linha-agrupador' : ''));
      const tdNome = Util.el('td', 'celula-nome');
      tdNome.style.paddingLeft = (14 + (filtrando || ehModulo ? (ehModulo ? 0 : 18) : n.NIVEL * 18)) + 'px';
      tdNome.append(Util.el(ehModulo ? 'strong' : 'span', null, n.NOME));
      if (ehTela(n)) tdNome.append(Util.el('div', 'codigo-tela suave', (n.CODIGO_CURTO ? n.CODIGO_CURTO + ' · ' : '') + n.CODIGO)); // P34b: código curto
      if (ehModulo && (n.PRECISA_DE || n.USADO_POR)) {
        const deps = [];
        if (n.PRECISA_DE) deps.push('Precisa de: ' + n.PRECISA_DE);
        if (n.USADO_POR) deps.push('Usado por: ' + n.USADO_POR);
        tdNome.append(Util.el('div', 'dependencias suave', deps.join(' · ')));
      }
      if (n.TIPO === 'MENU') {
        const td = Util.el('td');
        td.colSpan = 4;
        tr.append(tdNome, td);
        corpo.append(tr);
        continue;
      }
      if (filtrando && ehModulo && !visiveis.includes(n)) {
        const td = Util.el('td');
        td.colSpan = 4;
        tr.append(tdNome, td);
        corpo.append(tr);
        continue;
      }
      tr.append(
        tdNome,
        Util.el('td').appendChild(etiquetas(n)).parentNode,
        Util.el('td', 'numero', String(n.QTD_USUARIOS ?? 0)),
        Util.el('td').appendChild(ultimaDecisao(n)).parentNode,
        Util.el('td').appendChild(botoes(n)).parentNode
      );
      corpo.append(tr);
    }
    if (!corpo.children.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Nada encontrado com esses filtros.');
      td.colSpan = 5;
      tr.append(td);
      corpo.append(tr);
    }
    $('contagem').textContent = qtdTelas + (qtdTelas === 1 ? ' tela' : ' telas') + (filtrando ? ' com esses filtros' : '');
  }

  function desenharFaixa() {
    const novas = itens.filter(nova);
    const faixa = $('faixa-novas');
    faixa.replaceChildren();
    faixa.hidden = novas.length === 0;
    if (!novas.length) return;
    faixa.append(Util.el('strong', null, novas.length === 1 ? '1 tela nova esperando liberação. ' : novas.length + ' telas novas esperando liberação. '),
      'Ligue, deixe só para teste ou mantenha desligada. ');
    const ver = botao('Ver telas novas', 'Mostra só as telas novas.', () => { $('mostrar').value = 'NOVAS'; desenhar(); });
    faixa.append(ver);
  }

  async function carregar() {
    const r = await Api.get('/api/sis/modulos');
    if (!(await Mensagens.tratar(r))) return;
    itens = r.dados?.itens || [];
    motivoObrigatorio = r.dados?.motivoObrigatorio !== false;
    desenharFaixa();
    desenhar();
  }

  // ---------- Ligar / desligar (prévia, motivo, gravação) ----------
  async function acao(n, habilitado, soTeste, rotulo) {
    const corpo = { tipo: n.TIPO, codigo: n.CODIGO, habilitado, soTeste, motivo: '', cascata: false };
    const previa = await Api.post('/api/sis/modulos/gravar/conferir', corpo);
    if (!(await Mensagens.tratar(previa))) return;
    let texto = previa.mensagem || '';
    const junto = (previa.dados?.afetados || []).filter((a) => !a.PRINCIPAL);
    if (junto.length) texto += '\n\nMuda junto:\n' + junto.map((a) => '• ' + a.NOME + ' (' + a.EFEITO.toLowerCase() + ')').join('\n');
    const motivo = await Mensagens.pedirTexto(rotulo + ': ' + n.NOME, texto, {
      rotulo: 'Motivo' + (motivoObrigatorio ? ' *' : '') + ' (fica no histórico)',
      botao: rotulo,
      obrigatorio: motivoObrigatorio,
      minimo: 3,
      dica: 'Por que esta mudança? Ex.: liberado depois do teste da Renata.'
    });
    if (motivo === null) return;
    const r = await Api.post('/api/sis/modulos/gravar', { ...corpo, motivo, cascata: true });
    if (!(await Mensagens.tratar(r))) return;
    await Mensagens.concluido(r.mensagem || 'Gravado.');
    historicoCarregado = false;
    await carregar();
  }

  // ---------- Usuários de teste ----------
  async function carregarTestadores() {
    const r = await Api.get('/api/sis/modulos/testadores');
    if (!(await Mensagens.tratar(r))) return;
    testadoresCarregados = true;
    const corpo = $('linhas-testadores');
    corpo.replaceChildren();
    for (const u of r.dados || []) {
      const tr = Util.el('tr');
      const td = Util.el('td');
      if (!u.PODE_MARCAR) {
        td.append(Util.el('span', 'suave', 'Vê sempre (administrador geral)'));
      } else {
        const rot = Util.el('label', 'marcacao');
        const caixa = Util.el('input');
        caixa.type = 'checkbox';
        caixa.checked = !!u.TESTADOR;
        caixa.disabled = !podeAlterar;
        caixa.dataset.dica = 'Marcado = ' + u.NOME + ' vê também as telas ligadas só para teste.';
        caixa.addEventListener('change', () => marcarTestador(u, caixa));
        rot.append(caixa, ' ', u.TESTADOR ? 'Sim' : 'Não');
        td.append(rot);
      }
      tr.append(Util.el('td', null, u.NOME + (u.BLOQUEADO ? ' (bloqueado)' : '')), Util.el('td', null, u.LOGIN), Util.el('td', null, u.PERFIL), td);
      corpo.append(tr);
    }
    if (!corpo.children.length) {
      const tr = Util.el('tr');
      const tdv = Util.el('td', 'vazio', 'Nenhum usuário ativo.');
      tdv.colSpan = 4;
      tr.append(tdv);
      corpo.append(tr);
    }
  }

  async function marcarTestador(u, caixa) {
    const marcar = caixa.checked;
    const ok = await Mensagens.confirmar(marcar ? 'Marcar usuário de teste?' : 'Desmarcar usuário de teste?',
      marcar ? u.NOME + ' passa a ver também as telas ligadas só para teste.' : u.NOME + ' deixa de ver as telas ligadas só para teste.');
    if (!ok) { caixa.checked = !marcar; return; }
    const r = await Api.post('/api/sis/modulos/testadores/' + u.ID_USUARIO, { testador: marcar });
    if (!(await Mensagens.tratar(r))) { caixa.checked = !marcar; return; }
    await Mensagens.concluido(r.mensagem || 'Gravado.');
    historicoCarregado = false;
    await carregarTestadores();
  }

  // ---------- Histórico ----------
  async function carregarHistorico() {
    const r = await Api.get('/api/sis/modulos/historico', { dias: $('dias').value, busca: $('busca-historico').value.trim() });
    if (!(await Mensagens.tratar(r))) return;
    historicoCarregado = true;
    const corpo = $('linhas-historico');
    corpo.replaceChildren();
    for (const h of r.dados || []) {
      const tr = Util.el('tr');
      const oque = Util.el('td');
      oque.append(Util.el('span', 'etiqueta', h.TIPO), ' ', h.NOME, Util.el('div', 'suave codigo-tela', h.CODIGO));
      const motivo = Util.el('td', null, h.MOTIVO || '');
      if (h.JUNTO_COM) motivo.append(Util.el('div', 'suave', 'Junto com ' + h.JUNTO_COM));
      tr.append(Util.el('td', null, Util.dataHora(h.DT_OPERACAO)), Util.el('td', null, h.USUARIO), oque, Util.el('td', null, h.ACAO), motivo);
      corpo.append(tr);
    }
    if (!corpo.children.length) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Nenhuma decisão no período.');
      td.colSpan = 5;
      tr.append(td);
      corpo.append(tr);
    }
  }

  // ---------- Eventos ----------
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); desenhar(); });
  $('filtros-historico').addEventListener('submit', (e) => { e.preventDefault(); carregarHistorico(); });
  $('mostrar').addEventListener('change', desenhar);
  $('busca').addEventListener('input', Util.atrasar(desenhar, 200));
  $('dias').addEventListener('change', carregarHistorico);
  $('busca-historico').addEventListener('input', Util.atrasar(carregarHistorico, 350));
  $('botao-atualizar').addEventListener('click', () => {
    const aba = abas.find((a) => a.getAttribute('aria-selected') === 'true');
    if (aba.id === 'aba-testadores') carregarTestadores();
    else if (aba.id === 'aba-historico') carregarHistorico();
    else carregar();
  });

  if (Util.parametro('pendentes') === '1') $('mostrar').value = 'NOVAS';
  await carregar();
});
