/* =============================================================================
   SistemaCMJ - js/cob/remessa.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B5d, desenho do B5 aprovado pelo Celso)
   Descrição : Remessa do Sicredi (arquivo CNAB 240) na tela Boletos.
                 Remessa.abrir()  janela em dois passos: 1. o que há para enviar em cada
                    empresa e as remessas já geradas (baixar o arquivo, "Já enviei" e
                    desfazer); 2. conferir (prévia, nada gravado) e gerar. Gerou, o
                    arquivo já é baixado.
                 Remessa.lembrar(area, aoAbrir)  faixa com as remessas geradas e ainda não
                    marcadas como enviadas; aoAbrir vazio = sem o botão.
               O SisCMJ não manda nada ao banco: a pessoa envia o arquivo pelo Sicredi
               Internet. Gerar manda os totais que a pessoa viu: se mudou, o banco de dados
               recusa. Regras em COBR_Remessa_* e fn_COBR_Remessa_Regras.
   Uso       : if (await Remessa.abrir()) ...   // true = alguma coisa mudou
   ========================================================================== */
'use strict';

const Remessa = (() => {
  const SITUACAO = { GERADA: ['Falta enviar', 'situacao-pendente'], ENVIADA: ['Enviada', 'situacao-ativo'], DESFEITA: ['Desfeita', 'situacao-inativo'] };
  const plural = (n, um, varios) => Number(n).toLocaleString('pt-BR') + ' ' + (Number(n) === 1 ? um : varios);
  const quanto = (novos, baixas) => [novos && plural(novos, 'boleto novo', 'boletos novos'), baixas && plural(baixas, 'pedido de baixa', 'pedidos de baixa')].filter(Boolean).join(' e ');
  const botao = (texto, dica, classe, clicar) => {
    const b = Util.el('button', 'botao' + (classe ? ' ' + classe : ''), texto);
    b.type = 'button';
    b.dataset.dica = dica;
    b.addEventListener('click', clicar);
    return b;
  };
  function celula(texto, sub, classe) {
    const td = Util.el('td', classe || null, texto || '');
    if (sub) td.append(Util.el('div', 'subtitulo', sub));
    return td;
  }
  function tabelaDe(titulos, idCorpo) {
    const tabela = Util.el('table', 'tabela tabela-larga');
    const tr = Util.el('tr');
    for (const t of titulos) {
      const th = Util.el('th', t.startsWith('Valor') || t === 'Saldo' ? 'numero' : null, t);
      th.scope = 'col';
      tr.append(th);
    }
    const thead = Util.el('thead');
    thead.append(tr);
    const corpo = Util.el('tbody');
    corpo.id = idCorpo;
    tabela.append(thead, corpo);
    return { tabela, corpo };
  }
  function linhaVazia(corpo, colunas, texto) {
    const td = Util.el('td', 'vazio', texto);
    td.colSpan = colunas;
    const tr = Util.el('tr');
    tr.append(td);
    corpo.append(tr);
  }

  // ------------------------------------------------------------- lembrete na tela Boletos
  async function lembrar(area, aoAbrir) {
    const r = await Api.get('/api/cob/remessas/pendentes');
    const linhas = r.sucesso ? r.dados || [] : [];   // o lembrete nunca atrapalha a tela
    area.hidden = !linhas.length;
    area.classList.toggle('faixa-atrasada', linhas.some((l) => l.ATRASADA));
    area.replaceChildren();
    if (!linhas.length) return;
    const texto = Util.el('div');
    for (const l of linhas.slice(0, 3)) {
      const d = Util.el('div');
      d.append(Util.el('strong', null, 'Remessa nº ' + l.NUMERO + ' (' + l.ARQUIVO + '), ' + l.EMPRESA + ': '), document.createTextNode(l.LEMBRETE));
      texto.append(d);
    }
    if (linhas.length > 3) texto.append(Util.el('div', null, 'E mais ' + (linhas.length - 3) + '.'));
    area.append(texto);
    if (aoAbrir) area.append(botao('Ver remessas', 'Abre as remessas, para baixar o arquivo ou marcar como enviada.', '', aoAbrir));
  }

  // ------------------------------------------------------------- janela
  async function abrir() {
    if (document.getElementById('janela-remessa')) return false;
    const [conv, geradas] = await Promise.all([Api.get('/api/cob/remessas/convenios'), Api.get('/api/cob/remessas')]);
    if (!(await Mensagens.tratar(conv)) || !(await Mensagens.tratar(geradas))) return false;

    return new Promise((resolver) => {
      let ocupado = false;
      let mudou = false;
      let pagina = 1;
      let porPagina = 0;
      const janela = Util.el('dialog', 'janela janela-boleto-lista janela-remessa');
      janela.id = 'janela-remessa';
      janela.setAttribute('aria-labelledby', 're-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Remessa');
      h2.id = 're-titulo';
      topo.append(h2);
      const passo1 = Util.el('div');
      const passo2 = Util.el('div');
      passo2.hidden = true;
      janela.append(topo, passo1, passo2);
      const sair = () => { if (ocupado) return; janela.close(); janela.remove(); resolver(mudou); };

      /** Uma ação de cada vez; os botões da janela ficam travados até ela acabar. */
      async function fazer(acao) {
        if (ocupado) return;
        ocupado = true;
        const travados = [...janela.querySelectorAll('button:not(:disabled)')];
        for (const b of travados) b.disabled = true;
        try { await acao(); } finally { ocupado = false; for (const b of travados) b.disabled = false; }
        // o botão clicado pode ter saído da tela: o foco não pode se perder
        if (janela.open && [document.body, janela].includes(document.activeElement)) (passo2.hidden ? enviar.corpo.querySelector('.botao-principal') || fechar : passo2.querySelector('.janela-botoes button')).focus();
      }

      // ------------------------------------------------------------- passo 1
      const enviar = tabelaDe(['Empresa', 'Para enviar', 'Valor', 'Ação'], 're-convenios');
      const lista = tabelaDe(['Remessa', 'Empresa', 'O que leva', 'Valor', 'Situação', 'Ação'], 're-lista');
      const rolagem = Util.el('div', 'rolagem re-rolagem');
      rolagem.append(Util.el('h3', null, 'Para enviar ao banco'), enviar.tabela, Util.el('h3', null, 'Remessas geradas'), lista.tabela);
      const paginacao = Util.el('div', 'baixa-rodape');
      const barra1 = Util.el('div', 'janela-botoes');
      const fechar = botao('Fechar', 'Fecha a janela (Esc).', 'botao-principal', sair);
      barra1.append(fechar);
      passo1.append(Util.el('p', 'suave', 'O SisCMJ monta o arquivo. Quem manda ao banco é você, pelo Sicredi Internet.'), rolagem, paginacao, barra1);

      function desenharConvenios(linhas) {
        enviar.corpo.replaceChildren();
        if (!linhas.length) linhaVazia(enviar.corpo, 4, 'Nenhuma empresa usa remessa por arquivo. Ligue em Cobrança › Convênios de cobrança.');
        for (const c of linhas) {
          const vai = quanto(c.QTD_ENTRADAS, c.QTD_BAIXAS);
          const tr = Util.el('tr');
          tr.dataset.convenio = c.ID_CONVENIO;
          const acao = Util.el('td', 'col-acoes');
          if (!c.RECUSA && (vai || c.QTD_FORA)) acao.append(botao('Conferir', 'Mostra os boletos que vão e os que ficam de fora. Nada é gravado ainda.', vai ? 'botao-principal' : '', () => fazer(() => previa(c))));
          tr.append(celula(c.EMPRESA, c.CONTA + (c.HOMOLOGACAO ? ' · homologação' : '')), celula(vai || 'Nada para enviar', c.RECUSA || (c.QTD_FORA ? plural(c.QTD_FORA, 'fica de fora', 'ficam de fora') + ': confira o motivo' : '')),
            celula(c.QTD_ENTRADAS ? Util.moeda(c.VALOR_ENTRADAS) : '', '', 'numero'), acao);
          enviar.corpo.append(tr);
        }
      }

      function desenharLista(linhas) {
        lista.corpo.replaceChildren();
        paginacao.replaceChildren();
        if (!linhas.length) { linhaVazia(lista.corpo, 6, 'Nenhuma remessa gerada ainda.'); return; }
        const total = Number(linhas[0].QTD_TOTAL);
        if (pagina === 1) porPagina = linhas.length;
        for (const r of linhas) {
          const tr = Util.el('tr');
          tr.dataset.id = r.ID_REMESSA;
          const sit = Util.el('td');
          const [nome, classe] = SITUACAO[r.SITUACAO] || [r.SITUACAO, ''];
          sit.append(Util.el('span', 'situacao ' + (r.ATRASADA ? 'situacao-vencida' : classe), r.ATRASADA ? 'Atrasada' : nome));
          const explica = r.SITUACAO === 'ENVIADA' ? Util.dataHora(r.DT_ENVIO) + ' · ' + r.USUARIO_ENVIO : r.SITUACAO === 'DESFEITA' ? r.MOTIVO_SITUACAO : r.LEMBRETE;
          if (explica) sit.append(Util.el('div', 'subtitulo', explica));
          const acoes = Util.el('td', 'col-acoes');
          const grupo = Util.el('div', 'acoes-linha');
          if (r.PODE_BAIXAR_ARQUIVO) grupo.append(botao('Baixar arquivo', 'Baixa o arquivo para enviar pelo Sicredi Internet. É sempre o mesmo arquivo.', 'botao-pequeno', () => fazer(() => baixar(r))));
          if (r.PODE_MARCAR) grupo.append(botao('Já enviei', 'Confirma que o arquivo já foi enviado ao banco. Depois disso a remessa não pode ser desfeita.', 'botao-pequeno botao-principal', () => fazer(() => marcar(r))));
          if (r.PODE_DESFAZER) grupo.append(botao('Desfazer', 'Só se o arquivo não foi ao banco: os boletos voltam a esperar a próxima remessa. Pede o motivo.', 'botao-pequeno botao-perigo', () => fazer(() => desfazer(r))));
          acoes.append(grupo);
          if (r.SITUACAO === 'GERADA' && !r.PODE_MARCAR && r.MOTIVO_MARCAR) acoes.append(Util.el('div', 'subtitulo', r.MOTIVO_MARCAR));
          tr.append(celula('Nº ' + r.NUMERO, r.ARQUIVO), celula(r.EMPRESA, r.HOMOLOGACAO ? 'homologação' : ''), celula(quanto(r.QTD_ENTRADAS, r.QTD_BAIXAS), Util.dataHora(r.DT_CRIACAO) + ' · ' + r.USUARIO_CRIACAO),
            celula(r.QTD_ENTRADAS ? Util.moeda(r.VALOR_ENTRADAS) : '', '', 'numero'), sit, acoes);
          lista.corpo.append(tr);
        }
        if (total > linhas.length || pagina > 1) {
          const paginas = Math.max(1, Math.ceil(total / porPagina));
          const ant = botao('‹ Anterior', 'Página anterior.', 'botao-pequeno', () => fazer(() => ler(pagina - 1)));
          const prox = botao('Próxima ›', 'Próxima página.', 'botao-pequeno', () => fazer(() => ler(pagina + 1)));
          ant.disabled = pagina <= 1;
          prox.disabled = pagina >= paginas;
          paginacao.append(ant, Util.el('span', null, 'Página ' + pagina + ' de ' + paginas), prox);
        }
      }

      async function ler(qual) {
        const [c, g] = await Promise.all([Api.get('/api/cob/remessas/convenios'), Api.get('/api/cob/remessas', { pagina: qual || 1 })]);
        if (!(await Mensagens.tratar(c)) || !(await Mensagens.tratar(g))) return;
        pagina = qual || 1;
        desenharConvenios(c.dados || []);
        desenharLista(g.dados || []);
      }

      // ------------------------------------------------------------- ações da remessa gerada
      async function baixar(r) {
        if (r.SITUACAO === 'ENVIADA' && !(await Mensagens.confirmar('Baixar de novo?', 'A remessa nº ' + r.NUMERO + ' já foi enviada. Baixe só para guardar ou conferir: não mande o arquivo ao banco de novo.', 'Baixar'))) return;
        if (await salvarArquivo(r.ID_REMESSA)) await ler(pagina);
      }
      async function salvarArquivo(id) {
        const a = await Api.baixar('/api/cob/remessas/' + id + '/arquivo');
        if (!a.arquivo) { await Mensagens.tratar(a); return false; }
        Saidas.salvar(a.arquivo, a.nome);
        mudou = true;
        return true;
      }
      async function marcar(r) {
        if (!(await Mensagens.confirmar('Já enviou ao banco?', 'Confirme só se o arquivo ' + r.ARQUIVO + ' já foi enviado pelo Sicredi Internet. Depois disso, a remessa nº ' + r.NUMERO + ' não pode ser desfeita.', 'Já enviei'))) return;
        const x = await Api.post('/api/cob/remessas/' + r.ID_REMESSA + '/enviada');
        if (!(await Mensagens.tratar(x))) return;
        mudou = true;
        await Mensagens.concluido(x.mensagem);
        await ler(1);
      }
      async function desfazer(r) {
        const motivo = await Mensagens.pedirTexto('Desfazer a remessa?', 'Só desfaça se o arquivo ' + r.ARQUIVO + ' não foi enviado ao banco. Os boletos da remessa nº ' + r.NUMERO + ' voltam a esperar a próxima.',
          { rotulo: 'Motivo', obrigatorio: true, minimo: 5, botao: 'Desfazer', tipo: 'textarea', dica: 'Por que está desfazendo. Obrigatório (pelo menos 5 letras). Fica na linha do tempo dos boletos.' });
        if (motivo === null) return;
        const x = await Api.post('/api/cob/remessas/' + r.ID_REMESSA + '/desfazer', { motivo });
        if (!(await Mensagens.tratar(x))) return;
        mudou = true;
        await Mensagens.concluido(x.mensagem);
        await ler(1);
      }

      // ------------------------------------------------------------- passo 2: conferir e gerar
      async function previa(c) {
        const r = await Api.get('/api/cob/remessas/previa', { idConvenio: c.ID_CONVENIO });
        if (!(await Mensagens.tratar(r))) { await ler(pagina); return; }
        const p = r.dados;
        const t = tabelaDe(['Boleto', 'Cliente', 'Vencimento', 'Valor', 'O que acontece'], 're-previa');
        for (const b of p.boletos) {
          const fora = !!b.codigo;
          const oque = Util.el('td');
          const [nome, classe] = fora ? ['Fica de fora', 'situacao-vencida'] : b.aviso ? ['Vai, com atenção', 'situacao-pendente'] : ['Vai', 'situacao-ativo'];
          oque.append(Util.el('span', 'situacao ' + classe, nome));
          const porque = fora ? b.mensagem : b.aviso || (b.movimento === '02' ? 'Pedido de baixa: o banco deixa de receber este boleto.' : '');
          if (porque) oque.append(Util.el('div', 'subtitulo', porque));
          const tr = Util.el('tr');
          tr.append(celula(b.nossoNumero, b.movimento === '02' ? 'baixa' : 'novo'), celula(b.cliente, 'parcela ' + b.parcela + '/' + b.qtdParcelas), celula(Util.data(b.vencimento)), celula(Util.moeda(b.valor), '', 'numero'), oque);
          t.corpo.append(tr);
        }
        const rol = Util.el('div', 'rolagem');
        rol.append(t.tabela);
        const rodape = Util.el('div', 'baixa-rodape');
        rodape.id = 're-totais';
        rodape.setAttribute('role', 'status');
        rodape.append(...(p.qtdFora ? [Util.el('span', null, p.qtdFora + ' de fora')] : []),
          Util.el('strong', null, (quanto(p.qtdEntradas, p.qtdBaixas) || 'Nada para enviar') + (p.qtdEntradas ? ' · R$ ' + Util.moeda(p.valorEntradas) : '')));
        const gerar = botao('Gerar remessa', 'Gera e baixa o arquivo para o banco (pede confirmação antes).', 'botao-principal', () => fazer(() => gravar(c, p)));
        gerar.id = 're-gerar';
        gerar.disabled = !p.podeGerar;
        const barra2 = Util.el('div', 'janela-botoes');
        barra2.append(botao('Voltar', 'Volta para as remessas. Nada foi gerado.', '', () => fazer(voltar)), gerar);
        passo2.replaceChildren(Util.el('p', 'suave', c.EMPRESA + ' · ' + c.CONTA + ' · remessa nº ' + p.proximoNumero));
        if (p.homologacao) passo2.append(Util.el('div', 'aviso-faixa', 'Empresa em homologação: o arquivo é só para o Sicredi conferir. Não vale como cobrança.'));
        if (p.aviso) passo2.append(Util.el('div', 'aviso-faixa', p.aviso));
        passo2.append(rol, rodape, barra2);
        passo1.hidden = true;
        passo2.hidden = false;
        h2.textContent = 'Conferir a remessa';
        (gerar.disabled ? barra2.firstElementChild : gerar).focus();
      }
      async function voltar() {
        passo2.hidden = true;
        passo2.replaceChildren();
        passo1.hidden = false;
        h2.textContent = 'Remessa';
        await ler(1);
      }
      async function gravar(c, p) {
        if (!(await Mensagens.confirmar('Gravar?', 'Gerar a remessa nº ' + p.proximoNumero + ' de ' + c.EMPRESA + ', com ' + quanto(p.qtdEntradas, p.qtdBaixas) + '?', 'Gerar'))) return;
        const r = await Api.post('/api/cob/remessas', { idConvenio: c.ID_CONVENIO, qtdEntradas: p.qtdEntradas, qtdBaixas: p.qtdBaixas, valorEntradas: p.valorEntradas });
        if (!(await Mensagens.tratar(r))) { await voltar(); return; }
        mudou = true;
        const baixou = await salvarArquivo(r.dados.id);
        await Mensagens.concluido(r.mensagem + (baixou ? ' O arquivo ' + r.dados.arquivo + ' foi baixado: envie pelo Sicredi Internet e depois clique em Já enviei.' : ' O arquivo não foi baixado: use Baixar arquivo na lista.'));
        await voltar();
      }

      janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); if (passo2.hidden) sair(); else fazer(voltar); });
      desenharConvenios(conv.dados || []);
      desenharLista(geradas.dados || []);
      document.body.append(janela);
      janela.showModal();
      (enviar.corpo.querySelector('.botao-principal') || fechar).focus();
    });
  }

  return { abrir, lembrar, pecas: { plural, botao, celula, tabelaDe, linhaVazia } };   // pecas: usadas também em js/cob/retorno.js (B5e)
})();
