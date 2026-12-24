/* =============================================================================
   SistemaCMJ - js/sis/rotinas.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 24/12/2026 (P52a, com o P19)
   Descrição : Rotinas automáticas (SIS_ROTINA, SIS-0005, só o administrador
               geral): o que o sistema faz sozinho, com a agenda, a última e a
               próxima execução e quem recebe o e-mail de cada uma. Liga,
               desliga e muda dia e horário (SIS_Rotina_Gravar). Quem recebe
               vem do parâmetro da rotina, citado pelo número.
               P52b (24/12/2026): "Executar agora" (a tela acompanha até
               terminar) e o histórico das execuções.
               P53 (24/12/2026): o nome do grupo abre a tela Grupos de e-mail.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const podeAlterar = acoes.has('ALTERAR');
  const podeExecutar = acoes.has('EXECUTAR');
  const DIAS = [['2', 'seg'], ['3', 'ter'], ['4', 'qua'], ['5', 'qui'], ['6', 'sex'], ['7', 'sáb'], ['1', 'dom']];
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const abreGrupo = Layout.telasDoUsuario().some((t) => t.caminho === 'sis/grupos-email.html');
  let rotinas = [];

  function botao(texto, dica, classe, clicar) {
    const b = Util.el('button', 'botao' + (classe ? ' ' + classe : ''), texto);
    b.type = 'button';
    if (dica) b.dataset.dica = dica;
    b.addEventListener('click', clicar);
    return b;
  }

  // ------------------------------------------------------------------ situação
  const comErro = (r) => r.ATIVA && r.MODULO_DISPONIVEL && r.ULTIMO_RESULTADO === 'ERRO';
  const semDestino = (r) => r.ATIVA && r.MODULO_DISPONIVEL && r.MANDA_EMAIL && !r.AVISO_PARA;
  const comProblema = (r) => comErro(r) || r.ATRASADA || semDestino(r);
  function situacao(r) {
    if (r.EM_EXECUCAO) return ['Rodando agora', 'situacao-pendente'];
    if (!r.ATIVA) return ['Desligada', 'situacao-inativo'];
    if (!r.MODULO_DISPONIVEL) return ['Não roda', 'situacao-inativo'];
    if (r.ATRASADA) return ['Atrasada', 'situacao-revisar'];
    return ['Ligada', 'situacao-ativo'];
  }

  // ------------------------------------------------------------------ lista
  function filtradas() {
    const termo = semAcento($('busca').value.trim());
    const s = $('situacao').value;
    return rotinas.filter((r) => (!termo || semAcento(r.NOME + ' ' + r.DESCRICAO + ' ' + r.CODIGO).includes(termo))
      && (!s || (s === 'LIGADA' ? r.ATIVA : s === 'DESLIGADA' ? !r.ATIVA : comProblema(r)))
      && (!$('so-email').checked || r.MANDA_EMAIL));
  }

  function linha(r) {
    const tr = Util.el('tr');
    tr.dataset.codigo = r.CODIGO;
    const nome = Util.el('td', 'rotina-nome');
    nome.append(Util.el('div', 'forte', r.NOME), Util.el('div', 'subtitulo', ParametroNumero.numerar(r.DESCRICAO)));

    const [texto, classe] = situacao(r);
    const sit = Util.el('td');
    sit.append(Util.el('span', 'situacao ' + classe, texto));
    if (!r.MODULO_DISPONIVEL) sit.append(Util.el('div', 'subtitulo', 'Módulo ' + r.MODULO_NOME + ' fora de uso'));

    const quando = Util.el('td');
    quando.append(Util.el('div', null, r.AGENDA_TEXTO));
    if (r.SOLICITADA_POR) quando.append(Util.el('div', 'subtitulo', 'Pedida por ' + r.SOLICITADA_POR + (r.EM_EXECUCAO ? '' : ' em ' + Util.dataHora(r.PROXIMA_EXECUCAO) + ': roda em até 1 minuto')));
    else if (r.ATIVA && r.MODULO_DISPONIVEL && r.PROXIMA_EXECUCAO) quando.append(Util.el('div', 'subtitulo', (r.ATRASADA ? 'Devia ter rodado: ' : 'Próxima: ') + Util.dataHora(r.PROXIMA_EXECUCAO)));

    const ultima = Util.el('td');
    if (!r.ULTIMA_EXECUCAO && !r.ULTIMO_RESULTADO) ultima.append(Util.el('span', 'suave', 'Ainda não rodou'));
    else {
      ultima.append(Util.el('div', null, r.ULTIMA_EXECUCAO ? Util.dataHora(r.ULTIMA_EXECUCAO) : '—'),
        Util.el('span', 'situacao ' + (r.ULTIMO_RESULTADO === 'ERRO' ? 'situacao-revisar' : 'situacao-ativo'), r.ULTIMO_RESULTADO === 'ERRO' ? 'Deu erro' : 'Deu certo'));
      if (r.ULTIMO_RESULTADO === 'ERRO' && r.ULTIMA_MENSAGEM) ultima.append(Util.el('div', 'subtitulo rotina-erro', r.ULTIMA_MENSAGEM));
    }

    const vezes = Util.el('button', 'botao-link rotina-vezes', 'Execuções');
    vezes.type = 'button';
    vezes.dataset.dica = 'As vezes em que esta rotina rodou, com o resultado.';
    vezes.setAttribute('aria-label', 'Execuções de ' + r.NOME);
    vezes.addEventListener('click', () => execucoes(r.CODIGO));
    ultima.append(vezes);

    const email = Util.el('td', 'rotina-email');
    if (!r.MANDA_EMAIL) email.append(Util.el('span', 'suave', 'Não manda e-mail'));
    else {
      for (const e of (r.AVISO_PARA || '').split(';').map((x) => x.trim()).filter(Boolean)) email.append(Util.el('div', null, e));
      if (!r.AVISO_PARA) email.append(Util.el('span', 'situacao ' + (r.ATIVA ? 'situacao-revisar' : 'situacao-inativo'), 'Ninguém'));
      const de = Util.el('div', 'subtitulo', r.AVISO_GRUPO ? 'Grupo ' : r.AVISO_PARA ? 'Endereço do parâmetro' : r.AVISO_PARAMETRO ? 'Sem destino no parâmetro' : 'Sem grupo de aprovação');
      (r.AVISO_GRUPO || '').split(',').map((g) => g.trim()).filter(Boolean).forEach((g, i) => {
        if (i) de.append(', ');
        if (!abreGrupo) { de.append(g); return; }
        const a = Util.el('a', null, g);
        a.href = '/sis/grupos-email.html?grupo=' + encodeURIComponent(g);
        a.target = '_blank';
        a.rel = 'noopener';
        a.dataset.dica = 'Abre o grupo em outra aba, para ver ou mudar os endereços.';
        de.append(a);
      });
      if (r.AVISO_PARAMETRO) de.dataset.parametro = r.AVISO_PARAMETRO;
      email.append(de);
    }

    const acoesTd = Util.el('td');
    const botoes = Util.el('div', 'rotina-botoes');
    acoesTd.append(botoes);
    const abrir = botao(podeAlterar ? 'Alterar' : 'Abrir', 'Dia e horário da rotina e histórico das mudanças.', 'botao-pequeno', () => ficha(r));
    abrir.setAttribute('aria-label', abrir.textContent + ' ' + r.NOME);
    botoes.append(abrir);
    if (podeAlterar) {
      const liga = botao(r.ATIVA ? 'Desligar' : 'Ligar', r.ATIVA ? 'A rotina para de rodar sozinha. A agenda fica guardada.' : 'A rotina volta a rodar na agenda que está guardada.', 'botao-pequeno', () => ligar(r, liga));
      liga.setAttribute('aria-label', liga.textContent + ' ' + r.NOME);
      botoes.append(liga);
    }
    if (podeExecutar && r.MODULO_DISPONIVEL) {
      const ja = botao('Executar agora', r.EM_EXECUCAO || r.SOLICITADA_POR ? 'Já pedida ou rodando: espere terminar.' : 'Roda uma vez, em até 1 minuto. A agenda não muda.', 'botao-pequeno', () => executar(r, ja));
      ja.disabled = !!(r.EM_EXECUCAO || r.SOLICITADA_POR);
      ja.setAttribute('aria-label', 'Executar agora ' + r.NOME);
      botoes.append(ja);
    }
    tr.append(nome, sit, quando, ultima, email, acoesTd);
    return tr;
  }

  function desenhar() {
    const lista = filtradas();
    const corpo = $('linhas');
    corpo.replaceChildren(...lista.map(linha));
    if (!lista.length) {
      const td = Util.el('td', 'vazio', 'Nenhuma rotina com esses filtros.');
      td.colSpan = 6;
      const tr = Util.el('tr');
      tr.append(td);
      corpo.append(tr);
    }
    $('contagem').textContent = (lista.length === 1 ? '1 rotina' : lista.length + ' rotinas') + ' · ' + lista.filter((r) => r.ATIVA).length + ' ligada(s)';

    const partes = [];
    const nomes = (f) => rotinas.filter(f).map((r) => r.NOME).join('; ');
    if (nomes((r) => r.ATRASADA)) partes.push('Passou da hora sem rodar: ' + nomes((r) => r.ATRASADA) + '. Confira se o serviço do sistema está funcionando.');
    if (nomes(comErro)) partes.push('Deu erro na última vez: ' + nomes(comErro) + '.');
    if (nomes(semDestino)) partes.push('Ligada, mas ninguém recebe o e-mail: ' + nomes(semDestino) + '.');
    const aviso = $('aviso-rotinas');
    aviso.replaceChildren(...partes.map((t) => Util.el('div', null, t)));
    aviso.hidden = !partes.length;
  }

  async function carregar() {
    const r = await Api.get('/api/sis/rotinas');
    if (!(await Mensagens.tratar(r))) return false;
    rotinas = r.dados || [];
    await ParametroNumero.esperar();   // a descrição cita os parâmetros pelo número
    desenhar();
    if (rotinas.some(aCaminho)) acompanhar();
    return true;
  }

  // ------------------------------------------------------------------ gravar
  const gravar = (r, dados) => Api.post('/api/sis/rotinas/' + encodeURIComponent(r.CODIGO), dados);
  const agendaAtual = (r) => ({ frequencia: r.FREQUENCIA, intervalo: r.INTERVALO_MINUTOS, horario: r.HORARIO, diasSemana: r.DIAS_SEMANA, diaMes: r.DIA_MES, tempoLimite: r.TEMPO_LIMITE_MINUTOS });

  /** Texto da pergunta ao desligar: o que deixa de acontecer. */
  const aoDesligar = (r) => 'O sistema deixa de fazer isto sozinho:\n\n' + ParametroNumero.numerar(r.DESCRICAO) + '\n\nDá para ligar de novo quando quiser: a agenda fica guardada.';

  async function ligar(r, b) {
    b.disabled = true;
    try {
      const sim = r.ATIVA
        ? await Mensagens.confirmar('Desligar "' + r.NOME + '"?', aoDesligar(r), 'Desligar')
        : await Mensagens.confirmar('Ligar "' + r.NOME + '"?', 'A rotina volta a rodar sozinha: ' + r.AGENDA_TEXTO + '.' + (r.MODULO_DISPONIVEL ? '' : '\n\nO módulo ' + r.MODULO_NOME + ' está fora de uso: ela só roda quando ele for ligado.'), 'Ligar');
      if (!sim) return;
      const resposta = await gravar(r, { ativa: !r.ATIVA, ...agendaAtual(r) });
      if (!(await Mensagens.tratar(resposta))) return;
      await Mensagens.concluido(resposta.mensagem || 'Rotina gravada.');
      await carregar();
    } finally { b.disabled = false; }
  }

  // ------------------------------------------------------------------ executar agora (P52b)
  const aCaminho = (r) => !!(r.EM_EXECUCAO || r.SOLICITADA_POR);
  const pedidas = new Map();   // código -> última execução antes do pedido feito nesta tela
  let acompanhando = false;

  async function executar(r, b) {
    b.disabled = true;
    try {
      const partes = ['A rotina roda uma vez, em até 1 minuto:', ParametroNumero.numerar(r.DESCRICAO)];
      if (r.MANDA_EMAIL && r.AVISO_PARA) partes.push('Se houver o que avisar, o e-mail vai de verdade para: ' + r.AVISO_PARA + '.');
      partes.push(r.ATIVA ? 'Depois ela segue na agenda de sempre.' : 'Ela continua desligada: roda só desta vez.');
      if (!(await Mensagens.confirmar('Executar "' + r.NOME + '" agora?', partes.join('\n\n'), 'Executar agora'))) return;
      const resposta = await Api.post('/api/sis/rotinas/' + encodeURIComponent(r.CODIGO) + '/executar');
      if (!(await Mensagens.tratar(resposta))) return;
      pedidas.set(r.CODIGO, r.ULTIMA_EXECUCAO);
      Mensagens.sucesso(resposta.mensagem || 'Pedido registrado.');
      await carregar();
    } finally { b.disabled = aCaminho(r); }
  }

  /** Lê a situação de 4 em 4 segundos, por até 5 minutos, enquanto há rotina pedida ou rodando; diz como terminou a que foi pedida aqui. */
  async function acompanhar() {
    if (acompanhando) return;
    acompanhando = true;
    try {
      for (let i = 0; i < 75 && (rotinas.some(aCaminho) || pedidas.size); i++) {
        await new Promise((ok) => setTimeout(ok, 4000));
        if (document.querySelector('dialog[open]')) continue;   // não mexe na lista com janela aberta
        const r = await Api.get('/api/sis/rotinas');
        if (!r.sucesso) return;
        if (document.querySelector('dialog[open]')) continue;
        rotinas = r.dados || [];
        const foco = document.activeElement && document.activeElement.getAttribute('aria-label');
        desenhar();
        if (foco) [...$('linhas').querySelectorAll('button')].find((x) => x.getAttribute('aria-label') === foco)?.focus();
        for (const [codigo, antes] of [...pedidas]) {
          const x = rotinas.find((y) => y.CODIGO === codigo);
          if (x && aCaminho(x)) continue;
          pedidas.delete(codigo);
          if (!x || x.ULTIMA_EXECUCAO === antes) continue;   // o pedido foi cancelado (rotina desligada antes de rodar)
          if (x.ULTIMO_RESULTADO === 'ERRO') await Mensagens.alerta('A rotina "' + x.NOME + '" rodou, mas deu erro:\n\n' + (x.ULTIMA_MENSAGEM || 'Veja o motivo em Execuções.'), 'ERRO');
          else Mensagens.sucesso('"' + x.NOME + '" rodou e deu certo.', 6);
        }
      }
    } finally { acompanhando = false; }
  }

  // ------------------------------------------------------------------ histórico das execuções (P52b)
  const MAX_EXECUCOES = 200;
  function duracao(s) {
    if (s < 1) return 'menos de 1 s';
    if (s < 60) return s + ' s';
    const m = Math.floor(s / 60);
    return m < 60 ? m + ' min ' + String(s % 60).padStart(2, '0') + ' s' : Math.floor(m / 60) + ' h ' + String(m % 60).padStart(2, '0') + ' min';
  }

  function execucoes(codigo) {
    const janela = Util.el('dialog', 'janela janela-execucoes');
    janela.id = 'janela-execucoes';
    janela.setAttribute('aria-labelledby', 'ex-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, 'Execuções das rotinas');
    h2.id = 'ex-titulo';
    topo.append(h2);

    const filtros = Util.el('div', 'execucoes-filtros');
    const lr = Util.el('label', 'campo');
    lr.dataset.dica = 'Mostra as execuções de uma rotina ou de todas. Opcional.';
    const qual = document.createElement('select');
    qual.id = 'ex-rotina';
    qual.append(new Option('Todas', ''), ...rotinas.map((r) => new Option(r.NOME, r.CODIGO)));
    qual.value = codigo;
    lr.append(Util.el('span', null, 'Rotina'), qual);
    const le = Util.el('label', 'marcacao');
    le.dataset.dica = 'Mostra só as vezes em que deu erro.';
    const erro = document.createElement('input');
    erro.type = 'checkbox';
    erro.id = 'ex-erro';
    le.append(erro, document.createTextNode(' Só as que deram erro'));
    filtros.append(lr, le);

    const area = Util.el('div', 'rolagem execucoes-lista');
    area.tabIndex = 0;
    const tabela = Util.el('table', 'tabela');
    const thead = Util.el('thead');
    const corpo = Util.el('tbody');
    corpo.id = 'ex-linhas';
    tabela.append(thead, corpo);
    area.append(tabela);
    const conta = Util.el('div', 'subtitulo');
    conta.id = 'ex-contagem';
    conta.setAttribute('role', 'status');

    let vez = 0;
    async function ler() {
      const minha = ++vez;
      const todas = !qual.value;
      const r = await Api.get('/api/sis/rotinas/execucoes', { codigo: qual.value, soErro: erro.checked, max: MAX_EXECUCOES });
      if (minha !== vez || !janela.open) return;   // o filtro mudou, ou a janela fechou, enquanto lia
      if (!(await Mensagens.tratar(r))) return;
      const linhas = r.dados || [];
      const cab = Util.el('tr');
      for (const t of ['Quando', ...(todas ? ['Rotina'] : []), 'Como rodou', 'Duração', 'Resultado']) { const th = Util.el('th', null, t); th.scope = 'col'; cab.append(th); }
      thead.replaceChildren(cab);
      corpo.replaceChildren(...linhas.map((e) => {
        const tr = Util.el('tr');
        tr.append(Util.el('td', 'execucao-quando', Util.dataHora(e.DT_INICIO)));
        if (todas) tr.append(Util.el('td', null, e.NOME));
        tr.append(Util.el('td', null, e.ORIGEM === 'MANUAL' ? 'Pedida por ' + e.SOLICITANTE : 'Pela agenda'), Util.el('td', null, duracao(Number(e.DURACAO_SEGUNDOS) || 0)));
        const res = Util.el('td', 'execucao-resultado');
        const [texto, classe] = e.RESULTADO === 'OK' ? ['Deu certo', 'situacao-ativo'] : e.RESULTADO === 'ERRO' ? ['Deu erro', 'situacao-revisar'] : ['Rodando', 'situacao-pendente'];
        res.append(Util.el('span', 'situacao ' + classe, texto));
        if (e.MENSAGEM) res.append(Util.el('div', 'subtitulo rotina-erro', e.MENSAGEM));
        tr.append(res);
        return tr;
      }));
      if (!linhas.length) {
        const td = Util.el('td', 'vazio', erro.checked ? 'Nenhuma execução com erro.' : 'Ainda não rodou.');
        td.colSpan = todas ? 5 : 4;
        const tr = Util.el('tr');
        tr.append(td);
        corpo.append(tr);
      }
      conta.textContent = linhas.length >= MAX_EXECUCOES ? 'As ' + MAX_EXECUCOES + ' mais recentes' : linhas.length === 1 ? '1 execução' : linhas.length + ' execuções';
    }
    qual.addEventListener('change', ler);
    erro.addEventListener('change', ler);

    const fechar = () => { janela.close(); janela.remove(); };
    const barra = Util.el('div', 'janela-botoes');
    barra.append(botao('Atualizar', 'Lê de novo as execuções.', '', ler), botao('Fechar', 'Fecha a janela (Esc).', 'botao-principal', fechar));
    janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); fechar(); });
    janela.append(topo, filtros, area, conta, barra);
    document.body.append(janela);
    janela.showModal();
    qual.focus();
    ler();
  }

  // ------------------------------------------------------------------ janela
  function ficha(r) {
    let sujo = false;
    let ocupado = false;
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-rotina';
    janela.id = 'janela-rotina';
    janela.setAttribute('aria-labelledby', 'ro-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, r.NOME);
    h2.id = 'ro-titulo';
    topo.append(h2);
    const explica = Util.el('p', 'suave', ParametroNumero.numerar(r.DESCRICAO));

    const grade = Util.el('div', 'grade');
    const f = {};
    function campo(id, rotulo, dica, el, classe = '') {
      const l = Util.el('label', 'campo' + classe);
      l.append(Util.el('span', null, rotulo), el);
      l.dataset.dica = dica;
      el.id = 'ro-' + id;
      el.disabled = !podeAlterar;
      grade.append(l);
      f[id] = el;
      return el;
    }
    const entrada = (tipo, valor, min, max) => { const i = document.createElement('input'); i.type = tipo; i.value = valor; if (min) { i.min = min; i.max = max; i.step = 1; } return i; };
    const lista = (opcoes, valor) => { const s = document.createElement('select'); for (const [v, t] of opcoes) s.append(new Option(t, v)); s.value = valor; return s; };
    campo('ativa', 'Situação *', 'Ligada: roda sozinha na agenda abaixo. Desligada: não roda, e a agenda fica guardada. Obrigatório.', lista([['S', 'Ligada'], ['N', 'Desligada']], r.ATIVA ? 'S' : 'N'));
    campo('frequencia', 'Frequência *', 'De quanto em quanto tempo a rotina roda. Obrigatório.', lista([['MINUTOS', 'A cada X minutos'], ['DIARIA', 'Todo dia'], ['SEMANAL', 'Dias da semana'], ['MENSAL', 'Uma vez por mês']], r.FREQUENCIA));
    campo('intervalo', 'Intervalo (minutos) *', 'De 1 a 1440 minutos (60 = de hora em hora). Obrigatório.', entrada('number', r.INTERVALO_MINUTOS || 60, 1, 1440));
    campo('diaMes', 'Dia do mês *', 'De 1 a 31. O 31 vale como último dia do mês. Obrigatório.', entrada('number', r.DIA_MES || 1, 1, 31));
    campo('horario', 'Horário *', 'Hora do servidor, no formato 07:30. Obrigatório.', entrada('time', r.HORARIO));
    campo('limite', 'Tempo limite (minutos) *', 'Se a rotina passar deste tempo sem terminar, o sistema dá como erro e marca a próxima. De 1 a 1440. Obrigatório.', entrada('number', r.TEMPO_LIMITE_MINUTOS, 1, 1440));

    const dias = document.createElement('fieldset');
    dias.className = 'campo s-4 rotina-dias';
    dias.id = 'ro-dias';
    dias.append(Util.el('legend', null, 'Dias da semana *'));
    const escolhidos = new Set((r.DIAS_SEMANA || '').split(',').filter(Boolean));
    for (const [n, nome] of DIAS) {
      const l = Util.el('label', 'marcacao');
      const m = document.createElement('input');
      m.type = 'checkbox';
      m.value = n;
      m.checked = escolhidos.has(n);
      m.disabled = !podeAlterar;
      l.append(m, document.createTextNode(' ' + nome));
      dias.append(l);
    }
    grade.append(dias);

    function mostrar() {
      const fr = f.frequencia.value;
      f.intervalo.closest('.campo').hidden = fr !== 'MINUTOS';
      f.horario.closest('.campo').hidden = fr === 'MINUTOS';
      f.diaMes.closest('.campo').hidden = fr !== 'MENSAL';
      dias.hidden = fr !== 'SEMANAL';
    }
    grade.addEventListener('input', () => { sujo = true; mostrar(); });

    const det = document.createElement('details');
    det.id = 'ro-historico';
    const area = Util.el('div');
    det.append(Util.el('summary', null, 'Histórico das mudanças'), area);
    let lido = false;
    det.addEventListener('toggle', async () => {
      if (!det.open || lido) return;
      lido = true;
      lido = await Historico.criar(area, { item: 'SIS_ROTINA', tabela: 'SIS.Rotina', id: r.ID_ROTINA, nomeRegistro: 'Rotina', podeDesfazer: false }).carregar();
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
        const fr = f.frequencia.value;
        const inteiro = (el, max) => /^\d+$/.test(el.value.trim()) && Number(el.value) >= 1 && Number(el.value) <= max;
        const marcados = [...dias.querySelectorAll('input:checked')].map((m) => m.value);
        const falta = fr === 'MINUTOS' && !inteiro(f.intervalo, 1440) ? [f.intervalo, 'Informe o intervalo em minutos (de 1 a 1440).']
          : fr === 'SEMANAL' && !marcados.length ? [dias.querySelector('input'), 'Escolha ao menos um dia da semana.']
          : fr === 'MENSAL' && !inteiro(f.diaMes, 31) ? [f.diaMes, 'Informe o dia do mês (1 a 31; 31 = último dia).']
          : fr !== 'MINUTOS' && !f.horario.value ? [f.horario, 'Informe o horário (ex.: 07:30).']
          : !inteiro(f.limite, 1440) ? [f.limite, 'Informe o tempo limite em minutos (de 1 a 1440).'] : null;
        if (falta) { await Mensagens.alerta(falta[1], 'ATENCAO', { foco: falta[0] }); return; }
        const ativa = f.ativa.value === 'S';
        const sim = r.ATIVA && !ativa ? await Mensagens.confirmar('Desligar "' + r.NOME + '"?', aoDesligar(r), 'Desligar')
          : await Mensagens.confirmar('Gravar?', 'Confirma a mudança na rotina "' + r.NOME + '"?', 'Gravar');
        if (!sim) return;
        const resposta = await gravar(r, { ativa, frequencia: fr, intervalo: Number(f.intervalo.value) || 0, horario: f.horario.value.substring(0, 5), diasSemana: marcados.join(','),
          diaMes: Number(f.diaMes.value) || 0, tempoLimite: Number(f.limite.value) });
        if (!(await Mensagens.tratar(resposta))) return;
        await Mensagens.concluido(resposta.mensagem || 'Rotina gravada.');
        fechar();
        await carregar();
      } finally { ocupado = false; ok.disabled = false; }
    }

    const barra = Util.el('div', 'janela-botoes');
    const ok = botao('Gravar', 'Grava a agenda (Ctrl+S).', 'botao-principal', salvar);
    ok.id = 'ro-gravar';
    ok.hidden = !podeAlterar;
    barra.append(botao(podeAlterar ? 'Cancelar' : 'Fechar', 'Fecha sem gravar (Esc).', '', sair), ok);
    janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); sair(); });
    janela.addEventListener('keydown', (e) => { if (e.ctrlKey && e.key.toLowerCase() === 's') { e.preventDefault(); if (podeAlterar) salvar(); } });
    janela.append(topo, explica, grade, det, barra);
    document.body.append(janela);
    mostrar();
    janela.showModal();
    f.ativa.focus();
  }

  // ------------------------------------------------------------------ início
  $('filtros').addEventListener('submit', (e) => e.preventDefault());
  $('busca').addEventListener('input', Util.atrasar(desenhar, 200));
  $('situacao').addEventListener('change', desenhar);
  $('so-email').addEventListener('change', desenhar);
  $('botao-execucoes').addEventListener('click', () => execucoes(''));
  $('botao-atualizar').addEventListener('click', async (e) => {
    e.currentTarget.disabled = true;
    try { if (await carregar()) Mensagens.sucesso('Situação atualizada.'); } finally { $('botao-atualizar').disabled = false; }
  });
  await carregar();
});
