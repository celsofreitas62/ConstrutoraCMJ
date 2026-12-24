/* =============================================================================
   SistemaCMJ - js/sis/grupos-email.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 24/12/2026 (P53, completa o P19)
   Descrição : Grupos de e-mail (SIS_GRUPO_EMAIL, SIS-0012): quem recebe os
               e-mails que o sistema manda sozinho. Lista com os endereços e
               onde cada grupo é usado; a janela inclui e altera (a lista
               gravada fica igual à da tela) e mostra o histórico.
               ?grupo=CODIGO abre direto o grupo (vem de Rotinas automáticas).
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const podeAlterar = acoes.has('ALTERAR');
  const podeIncluir = acoes.has('INCLUIR');
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const separar = (t) => [...new Set((t || '').split(/[;,\n\r]+/).map((e) => e.trim().toLowerCase()).filter(Boolean))];
  const usos = (g) => (g.USADO_EM || '').split('\n').filter(Boolean);
  let grupos = [];

  function botao(texto, dica, classe, clicar) {
    const b = Util.el('button', 'botao' + (classe ? ' ' + classe : ''), texto);
    b.type = 'button';
    if (dica) b.dataset.dica = dica;
    b.addEventListener('click', clicar);
    return b;
  }

  // ------------------------------------------------------------------ lista
  /** Grupo ativo e em uso, mas sem endereço: o e-mail não sai. (Desativado é escolha: não avisa.) */
  const ninguem = (g) => usos(g).length > 0 && g.ATIVO && !g.QTD_DESTINATARIOS;

  function filtrados() {
    const termo = semAcento($('busca').value.trim());
    const s = $('situacao').value;
    return grupos.filter((g) => (!termo || semAcento([g.NOME, g.CODIGO, g.DESCRICAO, g.DESTINATARIOS, g.USADO_EM].join(' ')).includes(termo))
      && (!s || g.ATIVO === (s === 'S')));
  }

  function linha(g) {
    const tr = Util.el('tr');
    tr.dataset.codigo = g.CODIGO;
    const nome = Util.el('td', 'grupo-nome');
    nome.append(Util.el('div', 'forte', g.NOME), Util.el('div', 'subtitulo', g.CODIGO), Util.el('div', 'subtitulo', g.DESCRICAO));
    const uso = Util.el('td', 'grupo-uso');
    for (const u of usos(g)) uso.append(Util.el('div', null, u));
    if (!usos(g).length) uso.append(Util.el('span', 'suave', 'Nenhum automático'));
    const emails = Util.el('td', 'grupo-emails');
    for (const e of separar(g.DESTINATARIOS)) emails.append(Util.el('div', null, e));
    if (!g.QTD_DESTINATARIOS) emails.append(Util.el('span', 'situacao ' + (ninguem(g) ? 'situacao-revisar' : 'situacao-inativo'), 'Ninguém'));
    const sit = Util.el('td');
    sit.append(Util.el('span', 'situacao ' + (g.ATIVO ? 'situacao-ativo' : 'situacao-inativo'), g.ATIVO ? 'Ativo' : 'Desativado'));
    const acao = Util.el('td');
    const abrir = botao(podeAlterar ? 'Alterar' : 'Abrir', 'Endereços, situação e histórico do grupo.', 'botao-pequeno', () => ficha(g));
    abrir.setAttribute('aria-label', abrir.textContent + ' ' + g.NOME);
    acao.append(abrir);
    tr.append(nome, uso, emails, sit, acao);
    return tr;
  }

  function desenhar() {
    const lista = filtrados();
    const corpo = $('linhas');
    corpo.replaceChildren(...lista.map(linha));
    if (!lista.length) {
      const td = Util.el('td', 'vazio', 'Nenhum grupo com esses filtros.');
      td.colSpan = 5;
      const tr = Util.el('tr');
      tr.append(td);
      corpo.append(tr);
    }
    $('contagem').textContent = lista.length === 1 ? '1 grupo' : lista.length + ' grupos';
    const parados = grupos.filter(ninguem).map((g) => g.NOME + ' (' + usos(g).join(', ') + ')');
    $('aviso-grupos').textContent = 'Grupo sem nenhum endereço: ' + parados.join('; ') + '.';
    $('aviso-grupos').hidden = !parados.length;
  }

  async function carregar() {
    const r = await Api.get('/api/sis/grupos-email');
    if (!(await Mensagens.tratar(r))) return false;
    grupos = (r.dados || []).sort((a, b) => a.NOME.localeCompare(b.NOME, 'pt-BR'));
    desenhar();
    return true;
  }

  // ------------------------------------------------------------------ janela
  function ficha(g) {
    const novo = !g;
    const pode = novo ? podeIncluir : podeAlterar;
    const antes = novo ? [] : separar(g.DESTINATARIOS);
    let sujo = false;
    let ocupado = false;
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-grupo';
    janela.id = 'janela-grupo';
    janela.setAttribute('aria-labelledby', 'ge-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, novo ? 'Novo grupo de e-mail' : g.NOME);
    h2.id = 'ge-titulo';
    topo.append(h2);

    const grade = Util.el('div', 'grade');
    const f = {};
    function campo(id, rotulo, dica, el, classe) {
      const l = Util.el('label', 'campo ' + classe);
      l.append(Util.el('span', null, rotulo), el);
      l.dataset.dica = dica;
      el.id = 'ge-' + id;
      el.disabled = !pode;
      grade.append(l);
      f[id] = el;
    }
    const texto = (valor, max) => { const i = document.createElement('input'); i.type = 'text'; i.value = valor; i.maxLength = max; i.autocomplete = 'off'; return i; };
    campo('nome', 'Nome *', 'Nome do grupo, como aparece nas listas. Obrigatório.', texto(novo ? '' : g.NOME, 80), 's-2');
    campo('codigo', 'Código *', novo ? 'Letras sem acento, números e "_" (ex.: DIRETORIA). Não muda depois de criado. Obrigatório.' : 'O sistema acha o grupo por este código. Não muda.', texto(novo ? '' : g.CODIGO, 30), 's-1');
    if (!novo) f.codigo.disabled = true;
    const sit = document.createElement('select');
    sit.append(new Option('Ativo', 'S'), new Option('Desativado', 'N'));
    sit.value = novo || g.ATIVO ? 'S' : 'N';
    campo('ativo', 'Situação *', 'Desativado: ninguém do grupo recebe, e os endereços ficam guardados. Obrigatório.', sit, 's-1');
    campo('descricao', 'Para que serve', 'Explica o grupo para quem for mexer depois. Opcional.', texto(novo ? '' : g.DESCRICAO, 400), 's-4');
    const area = document.createElement('textarea');
    area.rows = 6;
    area.spellcheck = false;
    area.value = antes.join('\n');
    campo('emails', 'Endereços *', 'Um endereço por linha (também aceita separados por ";" ou ","). Obrigatório no grupo ativo.', area, 's-4');

    const uso = Util.el('div', 'suave');
    uso.id = 'ge-uso';
    if (!novo) {
      const u = Util.el('div', null, usos(g).length ? 'E-mails que recebe: ' + usos(g).join('; ') + '.' : 'Nenhum e-mail automático usa este grupo. Ele aparece na lista de destinatários ao enviar relatórios.');
      uso.append(u);
      const chaves = (g.USO_PARAMETROS || '').split(' ').filter(Boolean);
      // no máximo duas chaves por elemento (padrão do ParametroNumero)
      if (chaves.length) {
        const p = Util.el('div', null, 'Parâmetros que apontam para ele: ');
        for (const c of chaves) { const s = Util.el('span'); s.dataset.parametro = c; p.append(s, ' '); }
        uso.append(p);
      }
    }
    grade.addEventListener('input', () => { sujo = true; });

    const det = document.createElement('details');
    det.id = 'ge-historico';
    det.hidden = novo;
    const areaHist = Util.el('div');
    det.append(Util.el('summary', null, 'Histórico das mudanças'), areaHist);
    let lido = false;
    det.addEventListener('toggle', async () => {
      if (!det.open || lido) return;
      lido = true;
      lido = await Historico.criar(areaHist, { item: 'SIS_GRUPO_EMAIL', tabela: 'SIS.Grupo_Email', id: g.ID_GRUPO_EMAIL, nomeRegistro: 'Grupo', podeDesfazer: false }).carregar();
    });

    const fechar = () => { janela.close(); janela.remove(); };
    async function sair() {
      if (ocupado) return;
      if (sujo && !(await Mensagens.confirmar('Descartar alterações?', 'Há alterações que ainda não foram gravadas. Elas serão perdidas.', 'Descartar'))) return;
      fechar();
    }

    async function salvar() {
      if (ocupado) return;
      ocupado = true;
      ok.disabled = true;
      try {
        const lista = separar(area.value);
        const ativo = sit.value === 'S';
        const errado = lista.find((e) => !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e));
        const falta = !f.nome.value.trim() ? [f.nome, 'Informe o nome do grupo.']
          : !f.codigo.value.trim() ? [f.codigo, 'Informe o código do grupo (ex.: DIRETORIA).']
          : errado ? [area, 'Confira este endereço: ' + errado]
          : ativo && !lista.length && (novo || antes.length) ? [area, novo ? 'Informe ao menos um endereço.' : 'Deixe ao menos um endereço. Para os e-mails deste grupo pararem, mude a situação para Desativado.'] : null;
        if (falta) { await Mensagens.alerta(falta[1], 'ATENCAO', { foco: falta[0] }); return; }

        const entram = lista.filter((e) => !antes.includes(e));
        const saem = antes.filter((e) => !lista.includes(e));
        const partes = [];
        if (entram.length) partes.push('Passam a receber: ' + entram.join('; ') + '.');
        if (saem.length) partes.push('Deixam de receber: ' + saem.join('; ') + '.');
        if (!novo && g.ATIVO && !ativo) partes.push(usos(g).length ? 'Ninguém mais recebe estes e-mails: ' + usos(g).join('; ') + '.' : 'O grupo deixa de aparecer nas listas de destinatários.');
        if (!partes.length) partes.push('Confirma a gravação do grupo "' + f.nome.value.trim() + '"?');
        if (!(await Mensagens.confirmar('Gravar?', partes.join('\n\n'), 'Gravar'))) return;
        const resposta = await Api.post('/api/sis/grupos-email', { id: novo ? null : g.ID_GRUPO_EMAIL, codigo: f.codigo.value.trim().toUpperCase(), nome: f.nome.value.trim(),
          descricao: f.descricao.value.trim(), ativo, destinatarios: lista.join(';') });
        if (!(await Mensagens.tratar(resposta))) return;
        await Mensagens.concluido(resposta.mensagem || 'Grupo gravado.');
        fechar();
        await carregar();
      } finally { ocupado = false; ok.disabled = false; }
    }

    const barra = Util.el('div', 'janela-botoes');
    const ok = botao('Gravar', 'Grava o grupo (Ctrl+S).', 'botao-principal', salvar);
    ok.id = 'ge-gravar';
    ok.hidden = !pode;
    barra.append(botao(pode ? 'Cancelar' : 'Fechar', 'Fecha sem gravar (Esc).', '', sair), ok);
    janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); sair(); });
    janela.addEventListener('keydown', (e) => { if (e.ctrlKey && e.key.toLowerCase() === 's') { e.preventDefault(); if (pode) salvar(); } });
    janela.append(topo, uso, grade, det, barra);
    document.body.append(janela);
    janela.showModal();
    (novo ? f.nome : area).focus();
  }

  // ------------------------------------------------------------------ início
  $('botao-incluir').hidden = !podeIncluir;
  $('botao-incluir').addEventListener('click', () => ficha(null));
  $('botao-exportar').hidden = !acoes.has('EXPORTAR');
  Saidas.ligarExportar($('botao-exportar'), acoes, () => Util.exportarCsv('Grupos de e-mail', ['Grupo', 'Código', 'E-mails que recebe', 'Endereços', 'Situação'],
    filtrados().map((g) => [g.NOME, g.CODIGO, usos(g).join('; '), g.DESTINATARIOS, g.ATIVO ? 'Ativo' : 'Desativado'])));
  $('filtros').addEventListener('submit', (e) => e.preventDefault());
  $('busca').addEventListener('input', Util.atrasar(desenhar, 200));
  $('situacao').addEventListener('change', desenhar);
  if (!(await carregar())) return;
  const pedido = (Util.parametro('grupo') || '').toUpperCase();
  if (pedido) {
    const g = grupos.find((x) => x.CODIGO === pedido);
    if (g) ficha(g);
    else await Mensagens.alerta('O grupo "' + pedido + '" não existe mais.');
  }
});
