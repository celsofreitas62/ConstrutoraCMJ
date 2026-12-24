/* =============================================================================
   SistemaCMJ - js/cob/convenios.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B5b, desenho aprovado pelo Celso)
   Descrição : Convênios de cobrança do Sicredi (COBR_CONVENIO, COB-0002): dados do
               banco por conta, ligar e desligar, numeração já usada e histórico.
               Regra 4: antes de ligar (ou de passar para a produção) a pessoa confere
               com o site do Sicredi as parcelas em aberto sem boleto e marca as que já
               têm boleto lá. A trava que vale está na COBR_Convenio_Gravar.
               B7b3: "Testar conexão" faz só o login na API do Sicredi; nada é gravado.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const SITUACAO = { DESLIGADO: ['Desligado', 'situacao-inativo'], HOMOLOGACAO: ['Homologação', 'situacao-pendente'], PRODUCAO: ['Produção', 'situacao-ativo'] };
  const CANAL = { CNAB240: 'Arquivo (CNAB 240)', API: 'API' };
  const ESPECIE = [['', '(a confirmar com o contador)'], ['DMI', 'DMI - Duplicata mercantil por indicação'], ['DSI', 'DSI - Duplicata de serviço por indicação'], ['NP', 'NP - Nota promissória'],
    ['RC', 'RC - Recibo'], ['ND', 'ND - Nota de débito'], ['OS', 'OS - Outros']];
  const BYTES = ['2', '3', '4', '5', '6', '7', '8', '9'].map((b) => [b, b]);
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const podeIncluir = acoes.has('INCLUIR');
  const podeAlterar = acoes.has('ALTERAR');
  let convenios = [];

  $('botao-incluir').hidden = !podeIncluir;

  function botao(texto, dica, classe, clicar) {
    const b = Util.el('button', 'botao' + (classe ? ' ' + classe : ''), texto);
    b.type = 'button';
    if (dica) b.dataset.dica = dica;
    if (clicar) b.addEventListener('click', clicar);
    return b;
  }

  // ------------------------------------------------------------------ lista
  async function carregar() {
    const r = await Api.get('/api/cob/convenios');
    if (!(await Mensagens.tratar(r))) return;
    convenios = r.dados || [];
    const corpo = $('linhas');
    corpo.replaceChildren();
    if (!convenios.length) {
      const td = Util.el('td', 'vazio', 'Nenhum convênio cadastrado.');
      td.colSpan = 6;
      const tr = Util.el('tr');
      tr.append(td);
      corpo.append(tr);
    }
    for (const c of convenios) {
      const tr = Util.el('tr');
      tr.dataset.id = c.ID_CONVENIO;
      const emp = Util.el('td');
      emp.append(Util.el('div', 'forte', c.EMPRESA), Util.el('div', 'subtitulo', c.CONTA));
      const [nome, classe] = SITUACAO[c.SITUACAO] || [c.SITUACAO, ''];
      const sit = Util.el('td');
      sit.append(Util.el('span', 'situacao ' + classe, nome));
      const sem = Util.el('td');
      if (c.QTD_SEM_BOLETO) sem.append(botao('Conferir ' + c.QTD_SEM_BOLETO, 'Mostra as parcelas em aberto desta empresa que não têm boleto no SisCMJ nem a marca do site, para conferir com o site do Sicredi.', 'botao-pequeno', async () => { await conferir(c, false); await carregar(); }));
      else sem.append(Util.el('span', 'suave', 'Nenhuma'));
      const abrir = Util.el('td');
      const b = botao(podeAlterar ? 'Alterar' : 'Abrir', 'Abre os dados do convênio.', 'botao-pequeno', () => ficha(c));
      b.setAttribute('aria-label', b.textContent + ' o convênio ' + c.CONTA);
      abrir.append(b);
      tr.append(emp, Util.el('td', null, c.COOPERATIVA + '.' + c.POSTO + '.' + c.BENEFICIARIO), Util.el('td', null, CANAL[c.CANAL] || c.CANAL), sit, sem, abrir);
      corpo.append(tr);
    }
    $('contagem').textContent = convenios.length === 1 ? '1 convênio' : convenios.length + ' convênios';
  }

  // ---------------------------------- parcelas sem boleto e sem marca (regra 4)
  /** paraLigar = true: devolve a quantidade conferida, ou null se a pessoa voltou. */
  async function conferir(c, paraLigar) {
    const endereco = '/api/cob/convenios/' + c.ID_CONVENIO;
    async function ler() {
      const r = await Api.get(endereco + '/sem-boleto');
      return (await Mensagens.tratar(r)) ? r.dados || [] : null;
    }
    let parcelas = await ler();
    if (!parcelas) return null;
    if (!parcelas.length) return 0;

    return new Promise((resolver) => {
      let ocupado = false;
      let marcadas = new Set();
      const podeMarcar = !!c.PODE_MARCAR_SITE;
      const janela = document.createElement('dialog');
      janela.className = 'janela janela-sem-boleto';
      janela.id = 'janela-sem-boleto';
      janela.setAttribute('aria-labelledby', 'sb-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Parcelas sem boleto – ' + c.EMPRESA);
      h2.id = 'sb-titulo';
      topo.append(h2);
      const explica = Util.el('p', 'suave', 'Confira com o site do Sicredi e marque as parcelas que já têm boleto lá. Assim o SisCMJ não emite outro da mesma parcela. As que ficarem sem marca poderão gerar boleto aqui.');

      const filtros = Util.el('div', 'linha-meses');
      const campo = (rotulo, dica, el) => { const l = Util.el('label', 'campo', rotulo); l.dataset.dica = dica; l.append(el); filtros.append(l); return el; };
      const busca = campo('Cliente ou histórico', 'Digite parte do nome do cliente ou do histórico. A lista atualiza sozinha.', document.createElement('input'));
      busca.type = 'search';
      busca.id = 'sb-busca';
      busca.maxLength = 60;
      const ate = campo('Vencimento até', 'Mostra só as parcelas que vencem até este dia. Em branco: todas.', document.createElement('input'));
      ate.type = 'date';
      ate.id = 'sb-ate';

      const todas = document.createElement('input');
      todas.type = 'checkbox';
      todas.id = 'sb-todas';
      todas.setAttribute('aria-label', 'Marcar todas as parcelas da lista');
      todas.dataset.dica = 'Marca ou desmarca todas as parcelas que estão aparecendo na lista.';
      const tabela = Util.el('table', 'tabela tabela-larga');
      const trh = Util.el('tr');
      for (const t of [...(podeMarcar ? [todas] : []), 'Vencimento', 'Cliente', 'Histórico', 'Parcela', 'Saldo']) {
        const th = Util.el('th', t === 'Saldo' ? 'numero' : null, t instanceof Node ? undefined : t);
        if (t instanceof Node) th.append(t);
        th.scope = 'col';
        trh.append(th);
      }
      const thead = Util.el('thead');
      thead.append(trh);
      const corpo = Util.el('tbody');
      corpo.id = 'sb-linhas';
      tabela.append(thead, corpo);
      const rolagem = Util.el('div', 'rolagem');
      rolagem.append(tabela);
      const totais = Util.el('div', 'baixa-rodape');
      totais.id = 'sb-totais';
      totais.setAttribute('role', 'status');

      const visiveis = () => {
        const termo = semAcento(busca.value.trim());
        return parcelas.filter((p) => (!ate.value || Util.dataIso(p.DT_VENCIMENTO) <= ate.value) && (!termo || semAcento(p.CLIENTE).includes(termo) || semAcento(p.HISTORICO).includes(termo)));
      };
      function somar() {
        const lista = visiveis();
        const sim = lista.filter((p) => marcadas.has(p.ID_PARCELA)).length;
        todas.checked = sim > 0 && sim === lista.length;
        todas.indeterminate = sim > 0 && sim < lista.length;
        totais.replaceChildren(Util.el('span', null, 'Sem boleto e sem marca: ' + parcelas.length + (lista.length !== parcelas.length ? ' (na lista: ' + lista.length + ')' : '')),
          ...(podeMarcar ? [Util.el('strong', null, marcadas.size ? marcadas.size + ' escolhida(s) para marcar' : 'Nenhuma escolhida')] : []));
        marcar.disabled = !marcadas.size;
      }
      function desenhar() {
        corpo.replaceChildren();
        const lista = visiveis();
        if (!lista.length) {
          const td = Util.el('td', 'vazio', parcelas.length ? 'Nenhuma parcela com esses filtros.' : 'Todas conferidas: nenhuma parcela sem boleto e sem marca.');
          td.colSpan = podeMarcar ? 6 : 5;
          const tr = Util.el('tr');
          tr.append(td);
          corpo.append(tr);
        }
        for (const p of lista) {
          const tr = Util.el('tr');
          if (podeMarcar) {
            const m = document.createElement('input');
            m.type = 'checkbox';
            m.checked = marcadas.has(p.ID_PARCELA);
            m.setAttribute('aria-label', 'Tem boleto no site: ' + p.CLIENTE + ', vencimento ' + Util.data(Util.dataIso(p.DT_VENCIMENTO)));
            m.addEventListener('change', () => { if (m.checked) marcadas.add(p.ID_PARCELA); else marcadas.delete(p.ID_PARCELA); somar(); });
            const td = Util.el('td', 'col-marcar');
            td.append(m);
            tr.append(td);
          }
          const venc = Util.el('td', null, Util.data(Util.dataIso(p.DT_VENCIMENTO)));
          if (p.VENCIDA) venc.append(Util.el('div', 'subtitulo', 'vencida'));
          const cli = Util.el('td');
          const a = Util.el('a', null, p.CLIENTE || '(sem cliente)');
          a.href = '/fin/lancamento.html?tipo=R&id=' + encodeURIComponent(p.ID_LANCAMENTO) + '#parcelas';
          a.target = '_blank';
          a.rel = 'noopener';
          a.dataset.dica = 'Abre a conta a receber em outra aba.';
          cli.append(a);
          tr.append(venc, cli, Util.el('td', null, p.HISTORICO || ''), Util.el('td', null, p.NUMERO + '/' + p.QTD_PARCELAS), Util.el('td', 'numero', Util.moeda(p.SALDO)));
          corpo.append(tr);
        }
        somar();
      }
      // filtrou: o que saiu da lista deixa de estar escolhido, para ninguém marcar sem ver
      const filtrar = () => { const v = new Set(visiveis().map((p) => p.ID_PARCELA)); marcadas = new Set([...marcadas].filter((id) => v.has(id))); desenhar(); };

      const fechar = (valor) => { janela.close(); janela.remove(); resolver(valor); };
      async function sair() {
        if (ocupado) return;
        if (marcadas.size && !(await Mensagens.confirmar('Descartar alterações?', 'As parcelas escolhidas ainda não foram marcadas. A escolha será perdida.', 'Descartar'))) return;
        fechar(paraLigar ? null : 0);
      }
      const marcar = botao('Marcar com boleto do site', 'Marca as parcelas escolhidas: o SisCMJ não emite boleto delas. Para tirar a marca depois, use o botão Boleto do site na ficha da conta a receber.', paraLigar ? '' : 'botao-principal', async () => {
        if (ocupado || !marcadas.size) return;
        ocupado = true;
        marcar.disabled = true;
        try {
          if (!(await Mensagens.confirmar('Gravar?', 'Marcar ' + marcadas.size + ' parcela(s) com boleto feito no site do Sicredi? O SisCMJ não vai emitir boleto delas.', 'Gravar'))) return;
          const r = await Api.post(endereco + '/boletos-site', { parcelas: [...marcadas] });
          if (!(await Mensagens.tratar(r))) return;
          await Mensagens.concluido(r.mensagem || 'Parcelas marcadas.');
          marcadas = new Set();
          parcelas = (await ler()) || [];
          desenhar();
        } finally { ocupado = false; somar(); }
      });
      marcar.id = 'sb-marcar';
      marcar.hidden = !podeMarcar;
      const barra = Util.el('div', 'janela-botoes');
      barra.append(botao(paraLigar ? 'Voltar' : 'Fechar', paraLigar ? 'Volta para o convênio sem ligar (Esc).' : 'Fecha a conferência (Esc).', '', sair), marcar);
      if (paraLigar) {
        const segue = botao('Conferi, continuar', 'Confirma que as parcelas que sobraram na lista não têm boleto no site do Sicredi.', 'botao-principal', async () => {
          if (ocupado) return;
          if (marcadas.size) { await Mensagens.alerta('Há parcelas escolhidas e ainda não marcadas. Clique em Marcar com boleto do site ou tire a escolha.', 'ATENCAO'); return; }
          fechar(parcelas.length);
        });
        segue.id = 'sb-continuar';
        barra.append(segue);
      }
      janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); sair(); });
      todas.addEventListener('change', () => { for (const p of visiveis()) if (todas.checked) marcadas.add(p.ID_PARCELA); else marcadas.delete(p.ID_PARCELA); desenhar(); });
      busca.addEventListener('input', Util.atrasar(filtrar, 200));
      ate.addEventListener('change', filtrar);
      janela.append(topo, explica, filtros, rolagem, totais, barra);
      document.body.append(janela);
      janela.showModal();
      desenhar();
      busca.focus();
    });
  }

  // ------------------------------------------------------------------ ficha
  async function ficha(c) {
    const novo = !c;
    let contas = [];
    if (novo) {
      const r = await Api.get('/api/cob/convenios/contas');
      if (!(await Mensagens.tratar(r))) return;
      contas = r.dados || [];
      if (!contas.length) { await Mensagens.alerta('Todas as contas correntes do Sicredi já têm convênio. Para outra, cadastre antes a conta em Bancos › Contas bancárias.', 'ATENCAO'); return; }
    }
    const editavel = novo ? podeIncluir : podeAlterar;
    let ocupado = false;
    let sujo = false;
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-convenio';
    janela.id = 'janela-convenio';
    janela.setAttribute('aria-labelledby', 'cv-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, novo ? 'Novo convênio de cobrança' : c.EMPRESA + ' – ' + c.CONTA);
    h2.id = 'cv-titulo';
    topo.append(h2);

    const f = {};
    const grade = Util.el('div', 'grade');
    function campo(id, rotulo, dica, el, { classe = '', parametro = '' } = {}) {
      const l = Util.el('label', 'campo' + (classe ? ' ' + classe : ''));
      l.append(Util.el('span', null, rotulo), el);
      l.dataset.dica = dica;
      if (parametro) l.dataset.parametro = parametro;
      el.id = 'cv-' + id;
      el.disabled = !editavel;
      grade.append(l);
      f[id] = el;
      return el;
    }
    const texto = (valor, max, modo) => { const i = document.createElement('input'); i.value = valor ?? ''; i.maxLength = max; i.autocomplete = 'off'; if (modo) i.inputMode = modo; return i; };
    const lista = (opcoes, valor) => { const s = document.createElement('select'); for (const [v, t] of opcoes) s.append(new Option(t, v)); s.value = valor; return s; };
    const perc = (v) => (v === null || v === undefined ? '' : Util.moeda(v));

    if (novo) {
      campo('conta', 'Conta do Sicredi *', 'Obrigatório. Conta corrente do Sicredi em que o dinheiro dos boletos é creditado. A empresa vem da conta.',
        lista([['', '(escolha)'], ...contas.map((x) => [String(x.ID_CONTA), x.EMPRESA + ' – ' + x.CONTA])], ''), { classe: 's-4' });
    }
    campo('cooperativa', 'Cooperativa *', 'Obrigatório. Código da cooperativa, 4 números (ex.: 0217).', texto(c?.COOPERATIVA, 4, 'numeric'));
    campo('posto', 'Posto *', 'Obrigatório. Posto de atendimento, 2 números (ex.: 55).', texto(c?.POSTO, 2, 'numeric'));
    campo('beneficiario', 'Beneficiário *', 'Obrigatório. Código do beneficiário, 5 números: em geral, a conta sem o dígito.', texto(c?.BENEFICIARIO, 5, 'numeric'));
    campo('especie', 'Espécie do documento', 'Tipo do documento cobrado. Confirme com o contador. Obrigatório para ligar.', lista(ESPECIE, c?.ESPECIE ?? ''));
    campo('situacao', 'Situação *', 'Desligado: não emite boleto. Homologação: emite só boletos de conferência do banco, sem valor. Produção: só depois que o Sicredi aprovar.',
      lista([['DESLIGADO', 'Desligado'], ['HOMOLOGACAO', 'Homologação'], ['PRODUCAO', 'Produção']], c?.SITUACAO ?? 'DESLIGADO'));
    const homologado = campo('homologacao', 'Homologado em', 'Dia em que o Sicredi aprovou a homologação. Obrigatório para passar para a produção.', texto(Util.dataIso(c?.DT_HOMOLOGACAO), 10));
    homologado.type = 'date';
    campo('canal', 'Canal *', 'Por onde o boleto vai ao banco: arquivo (CNAB 240), levado ao site do Sicredi, ou API, em que o sistema fala direto com o banco. O Sicredi aceita um canal só por beneficiário. Só muda sem boleto a caminho do banco. O boleto já emitido segue no canal em que nasceu.',
      lista([['CNAB240', 'Arquivo (CNAB 240)'], ['API', 'API']], c?.CANAL ?? 'API'));
    campo('chavePix', 'Chave PIX da conta', 'Chave aleatória da conta no Sicredi, 36 letras e números com os traços. Necessária para o boleto com QR Code.', texto(c?.CHAVE_PIX, 36));
    campo('multa', 'Multa (%)', 'Multa por atraso, de 0 a 20. Em branco: vale o parâmetro FIN_BAIXA_MULTA_PERC' + (c ? ' (hoje ' + perc(c.MULTA_EFETIVA) + ')' : '') + '.', texto(perc(c?.MULTA_PERC), 6, 'decimal'), { parametro: 'FIN_BAIXA_MULTA_PERC' });
    campo('juros', 'Juros ao mês (%)', 'Juros por mês de atraso, de 0 a 20. Em branco: vale o parâmetro FIN_BAIXA_JUROS_MES_PERC' + (c ? ' (hoje ' + perc(c.JUROS_EFETIVO) + ')' : '') + '.', texto(perc(c?.JUROS_MES_PERC), 6, 'decimal'), { parametro: 'FIN_BAIXA_JUROS_MES_PERC' });
    campo('byteCnab', 'Byte no arquivo *', 'Número de 2 a 9 dentro do nosso número, para os boletos enviados por arquivo. Só mude se a cooperativa pedir.', lista(BYTES, String(c?.BYTE_CNAB ?? 2)));
    campo('byteApi', 'Byte na API *', 'Número de 2 a 9 dentro do nosso número, para os boletos da API. Tem de ser diferente do byte no arquivo.', lista(BYTES, String(c?.BYTE_API ?? 3)));
    const instrucao = document.createElement('textarea');
    instrucao.rows = 2;
    instrucao.maxLength = 400;
    instrucao.value = c?.INSTRUCAO ?? '';
    campo('instrucao', 'Instruções no boleto', 'Texto que sai no boleto depois da multa e dos juros, que já saem sozinhos. Use | para mudar de linha. Em branco: vale o parâmetro COBR_BOLETO_INSTRUCAO.', instrucao, { classe: 's-4', parametro: 'COBR_BOLETO_INSTRUCAO' });
    const marcas = Util.el('div', 'campo s-4 marcacoes');
    const marca = (id, rotulo, dica, valor) => {
      const l = Util.el('label', 'marcacao');
      const i = document.createElement('input');
      i.type = 'checkbox';
      i.id = 'cv-' + id;
      i.checked = valor;
      i.disabled = !editavel;
      l.dataset.dica = dica;
      l.append(i, document.createTextNode(' ' + rotulo));
      marcas.append(l);
      f[id] = i;
    };
    marca('hibrido', 'Boleto com QR Code PIX', 'O boleto sai também com o QR Code do PIX, que o banco devolve depois do registro.', c ? !!c.HIBRIDO : true);
    marca('aceite', 'Com aceite', 'Marque só se o contador ou a cooperativa pedir. O normal é sem aceite.', !!c?.ACEITE);
    grade.append(marcas);
    if (c?.JA_NUMEROU) for (const id of ['cooperativa', 'posto', 'beneficiario']) { f[id].disabled = true; f[id].closest('label').dataset.dica = 'Não muda mais: este convênio já numerou boletos.'; }

    // numeração já usada (dados da cooperativa) e histórico
    const extras = Util.el('div', 'convenio-extras');
    if (!novo) {
      const byte = c.CANAL === 'API' ? c.BYTE_API : c.BYTE_CNAB;
      const ano = new Date().getFullYear();
      const homolog = c.SITUACAO === 'HOMOLOGACAO';
      const numerar = async (titulo, explicacao, dica, atual, url, corpo) => {
        if (ocupado) return;
        if (sujo) { await Mensagens.alerta('Grave ou cancele as mudanças do convênio antes de informar a numeração.', 'ATENCAO'); return; }
        const v = await Mensagens.pedirTexto(titulo, explicacao, { rotulo: 'Último número já usado', botao: 'Gravar', obrigatorio: true, minimo: 1, valor: String(atual), dica });
        if (v === null) return;
        if (!/^\d{1,6}$/.test(v)) { await Mensagens.alerta('Informe só números.', 'ATENCAO'); return; }
        const r = await Api.post('/api/cob/convenios/' + c.ID_CONVENIO + url, corpo(Number(v)));
        if (!(await Mensagens.tratar(r))) return;
        await Mensagens.concluido(r.mensagem);
        fechar();
        await carregar();
      };
      const linha = (rotulo, b) => { const d = Util.el('div', 'convenio-numero'); d.append(Util.el('span', null, rotulo)); if (podeAlterar) d.append(b); extras.append(d); };
      linha('Último nosso número de ' + ano + ' (byte ' + byte + '): ' + c.ULTIMO_NUMERO, botao('Informar', 'Se a cooperativa informar que já houve boletos com este byte, informe o último sequencial. Só anda para a frente.', 'botao-pequeno',
        () => numerar('Último nosso número', 'Informe só o sequencial de 5 números, sem o ano, o byte e o dígito. O próximo boleto sai com o número seguinte.', 'Sequencial do último boleto já feito neste ano com o byte ' + byte + '. Zero se nenhum.', c.ULTIMO_NUMERO, '/nosso-numero', (n) => ({ ano, byte, ultimo: n }))));
      linha('Última remessa' + (homolog ? ' de homologação' : '') + ': ' + c.ULTIMA_REMESSA, botao('Informar', 'Número do último arquivo de remessa já enviado ao Sicredi, para continuar a sequência.', 'botao-pequeno',
        () => numerar('Última remessa', 'Informe o número do último arquivo de remessa que o Sicredi já recebeu deste beneficiário. O próximo arquivo sai com o número seguinte.', 'Zero se nunca foi enviada nenhuma remessa.', c.ULTIMA_REMESSA, '/remessa-numero', (n) => ({ ultimo: n, homologacao: homolog }))));
      // B7b3: um botão por ambiente que este sistema pode usar (fn_COBR_Api_Ambiente)
      if (podeAlterar) {
        const TESTAR = { SIMULADOR: ['Testar conexão', 'Neste sistema, testa só com o simulador: nada vai ao Sicredi.'],
          TESTE: ['Testar conexão (testes)', 'Entra no ambiente de testes do Sicredi com a chave de testes desta empresa, cadastrada no servidor. Não envia boleto.'],
          PRODUCAO: ['Testar conexão (produção)', 'Entra no Sicredi com a chave e o código de acesso desta conta, cadastrados no servidor. Não envia boleto.'] };
        const con = Util.el('div', 'convenio-numero');
        con.id = 'cv-conexao';
        con.append(Util.el('span', null, 'Conexão com a API do Sicredi:'));
        for (const ambiente of (c.API_AMBIENTES || '').split(',').filter((a) => TESTAR[a])) {
          const [nome, dica] = TESTAR[ambiente];
          const b = botao(nome, dica, 'botao-pequeno', async () => {
            if (ocupado) return;
            if (sujo) { await Mensagens.alerta('Grave ou cancele as mudanças do convênio antes de testar: o teste usa os dados já gravados.', 'ATENCAO'); return; }
            ocupado = true;
            b.disabled = true;
            b.textContent = 'Testando…';
            try {
              const r = await Api.post('/api/cob/convenios/' + c.ID_CONVENIO + '/testar-conexao', { ambiente });
              if (await Mensagens.tratar(r)) await Mensagens.concluido(r.mensagem);
            } finally { ocupado = false; b.disabled = false; b.textContent = nome; b.focus(); }
          });
          b.dataset.ambiente = ambiente;
          con.append(b);
        }
        extras.append(con);
      }
      const det = document.createElement('details');
      det.id = 'cv-historico';
      const area = Util.el('div');
      det.append(Util.el('summary', null, 'Histórico'), area);
      let lido = false;
      det.addEventListener('toggle', async () => {
        if (!det.open || lido) return;
        lido = true;
        lido = await Historico.criar(area, { item: 'COBR_CONVENIO', tabela: 'COBR.Convenio', id: c.ID_CONVENIO, nomeRegistro: 'Convênio', podeDesfazer: false }).carregar();
      });
      extras.append(det);
    }

    function fechar() { janela.close(); janela.remove(); }
    async function sair() {
      if (ocupado) return;
      if (sujo && editavel && !(await Mensagens.confirmar('Descartar alterações?', 'Há alterações que ainda não foram gravadas. Elas serão perdidas.', 'Descartar'))) return;
      fechar();
    }
    const lerPerc = (el) => (el.value.trim() === '' ? null : Util.lerMoeda(el.value));

    async function gravar() {
      if (ocupado || !editavel) return;
      ocupado = true;
      ok.disabled = true;
      try {
        const multa = lerPerc(f.multa);
        const juros = lerPerc(f.juros);
        const situacao = f.situacao.value;
        const falta = novo && !f.conta.value ? ['conta', 'Escolha a conta do Sicredi.']
          : !/^\d{1,4}$/.test(f.cooperativa.value.trim()) ? ['cooperativa', 'Cooperativa: informe os 4 números (ex.: 0217).']
          : !/^\d{2}$/.test(f.posto.value.trim()) ? ['posto', 'Posto: informe os 2 números (ex.: 55).']
          : !/^\d{1,5}$/.test(f.beneficiario.value.trim()) ? ['beneficiario', 'Beneficiário: informe os 5 números.']
          : multa !== null && !(multa >= 0 && multa <= 20) ? ['multa', 'Multa: informe de 0 a 20%, ou deixe em branco.']
          : juros !== null && !(juros >= 0 && juros <= 20) ? ['juros', 'Juros: informe de 0 a 20%, ou deixe em branco.']
          : f.byteCnab.value === f.byteApi.value ? ['byteApi', 'O byte da API tem de ser diferente do byte do arquivo.']
          : novo && situacao !== 'DESLIGADO' ? ['situacao', 'Grave o convênio desligado primeiro. Depois abra de novo para ligar.']
          : situacao !== 'DESLIGADO' && !f.especie.value ? ['especie', 'Para ligar, informe a espécie do documento (confirme com o contador).']
          : situacao === 'PRODUCAO' && !f.homologacao.value ? ['homologacao', 'Para a produção, informe o dia em que o Sicredi aprovou a homologação.']
          : situacao !== 'DESLIGADO' && c.SITUACAO === 'DESLIGADO' && !c.EMPRESA_COMPLETA ? ['situacao', 'Antes de ligar, preencha CNPJ, endereço, cidade e UF da empresa (Cadastros › Empresas).'] : null;
        if (falta) { await Mensagens.alerta(falta[1], 'ATENCAO', { foco: f[falta[0]] }); return; }

        // regra 4: antes de ligar, conferir com o site
        const antes = c?.SITUACAO ?? 'DESLIGADO';
        const liga = situacao !== 'DESLIGADO' && situacao !== antes && antes !== 'PRODUCAO';
        let qtd = null;
        if (liga) { qtd = await conferir(c, true); if (qtd === null) return; }

        const pergunta = novo ? 'Confirma a inclusão do convênio? Ele nasce desligado.'
          : situacao === antes ? 'Confirma a gravação das alterações do convênio ' + c.CONTA + '?'
          : situacao === 'DESLIGADO' ? 'Desligar a cobrança de ' + c.EMPRESA + '? Não será possível emitir boletos novos. Os já emitidos continuam valendo.'
          : situacao === 'HOMOLOGACAO' ? 'Pôr ' + c.EMPRESA + ' em homologação? Os boletos emitidos agora são só para a conferência do Sicredi e não têm valor.'
          : 'Ligar a cobrança de ' + c.EMPRESA + ' em produção? Os boletos emitidos a partir de agora valem de verdade.';
        if (!(await Mensagens.confirmar('Gravar?', pergunta + (qtd ? '\n\n' + qtd + ' parcela(s) em aberto ficaram sem marca e poderão gerar boleto no SisCMJ.' : ''), 'Gravar'))) return;
        const r = await Api.post('/api/cob/convenios', {
          idConvenio: c?.ID_CONVENIO ?? null, idConta: novo ? Number(f.conta.value) : c.ID_CONTA, cooperativa: f.cooperativa.value.trim(), posto: f.posto.value.trim(), beneficiario: f.beneficiario.value.trim(),
          canal: f.canal.value, situacao, byteCnab: Number(f.byteCnab.value), byteApi: Number(f.byteApi.value), hibrido: f.hibrido.checked, especie: f.especie.value, aceite: f.aceite.checked,
          multaPerc: multa, jurosMesPerc: juros, instrucao: f.instrucao.value.trim(), dtHomologacao: f.homologacao.value || null, chavePix: f.chavePix.value.trim(), qtdSemBoleto: qtd
        });
        if (!(await Mensagens.tratar(r))) return;
        await Mensagens.concluido(r.mensagem || 'Convênio gravado.');
        fechar();
        await carregar();
      } finally { ocupado = false; ok.disabled = false; }
    }

    const barra = Util.el('div', 'janela-botoes');
    const ok = botao('Gravar', 'Grava o convênio (pede confirmação antes). Atalho: Ctrl+S.', 'botao-principal', gravar);
    ok.hidden = !editavel;
    barra.append(botao(editavel ? 'Cancelar' : 'Fechar', 'Fecha sem gravar (Esc).', '', sair), ok);
    janela.addEventListener('input', () => { sujo = true; });
    janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); sair(); });
    janela.addEventListener('keydown', (e) => { if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); gravar(); } });
    janela.append(topo, grade, extras, barra);
    document.body.append(janela);
    janela.showModal();
    (editavel ? [...janela.querySelectorAll('input, select')].find((x) => !x.disabled) : barra.firstElementChild)?.focus();
  }

  $('botao-incluir').addEventListener('click', () => ficha(null));
  await carregar();
});
