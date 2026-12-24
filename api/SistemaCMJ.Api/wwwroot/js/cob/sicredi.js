/* =============================================================================
   SistemaCMJ - js/cob/sicredi.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 24/12/2026 (B7f, desenho do B7 aprovado pelo Celso)
   Descrição : Comunicação com a API do Sicredi na tela Boletos.
                 SicrediApi.abrir()  janela com os pedidos que ainda não terminaram (Reenviar os
                    parados) e a consulta dos boletos pagos de cada empresa (Consultar agora).
                 SicrediApi.lembrar(area, botao, aoAbrir)  faixa quando alguma coisa parou ou não
                    está dando certo; mostra o botão só se alguma empresa usa a API. Devolve
                    quantos pedidos estão a caminho do banco.
                 SicrediApi.doBoleto(id, aoMudar)  faixa para a janela do boleto, ou null.
               Quem fala com o banco são os serviços do programa: aqui só se vê a situação e se
               pede. Regras em COBR_Api_Pedido_* e COBR_Api_Pagos_*.
   Uso       : if (await SicrediApi.abrir()) ...   // true = alguma coisa pode ter mudado
   ========================================================================== */
'use strict';

const SicrediApi = (() => {
  const { plural, botao, celula, tabelaDe, linhaVazia } = Remessa.pecas;
  const PEDIDO = { REGISTRAR: 'Registro', BAIXAR: 'Baixa' };
  const ESTADO = {
    PARADO: ['Parou', 'situacao-vencida'], SEM_LOGIN: ['Sem acesso ao Sicredi', 'situacao-vencida'], TENTANDO: ['Tentando de novo', 'situacao-pendente'], CONFIRMANDO: ['Falta confirmar', 'situacao-aberta'],
    ENVIANDO: ['Enviando', 'situacao-aberta'], ESPERANDO: ['Na fila', 'situacao-aberta'], DESLIGADA: ['Desligada', 'situacao-inativo']
  };
  const PAGOS = {
    CERTA: ['Em dia', 'situacao-ativo'], FALHA: ['Não deu certo', 'situacao-vencida'], NUNCA: ['Ainda não consultada', 'situacao-aberta'], CONSULTANDO: ['Consultando…', 'situacao-aberta'], DESLIGADA: ['Desligada', 'situacao-inativo']
  };
  const A_CAMINHO = ['ESPERANDO', 'ENVIANDO'];
  const hora = (v) => Util.dataHora(v);
  const esperar = (ms) => new Promise((ok) => setTimeout(ok, ms));
  function comEtiqueta([nome, classe], ...textos) {
    const td = Util.el('td');
    td.append(Util.el('span', 'situacao ' + classe, nome));
    for (const t of textos) if (t) td.append(Util.el('div', 'subtitulo', t));
    return td;
  }
  const reenviar = (id) => Api.post('/api/cob/sicredi/pedidos/' + encodeURIComponent(id) + '/reenviar');
  const confirmarReenvio = (texto) => Mensagens.confirmar('Reenviar?', texto + ' O sistema tenta de novo em seguida. Se houver dúvida, ele consulta o banco antes: o boleto não sai em dobro.', 'Reenviar');

  // ------------------------------------------------------------- aviso na tela Boletos
  async function lembrar(area, botaoTela, aoAbrir) {
    const r = await Api.get('/api/cob/sicredi');
    const d = r.sucesso ? r.dados : { pedidos: [], pagos: [] };   // o aviso nunca atrapalha a tela
    botaoTela.hidden = !d.pedidos.length && !d.pagos.length;
    const parados = Number(d.pedidos[0]?.QTD_PARADOS || 0);
    const semAcesso = [...new Set(d.pedidos.filter((p) => p.ESTADO === 'SEM_LOGIN').map((p) => p.EMPRESA))];
    const semPagos = d.pagos.filter((p) => p.ESTADO === 'FALHA' && !semAcesso.includes(p.EMPRESA)).map((p) => p.EMPRESA);
    const partes = [
      parados && plural(parados, 'pedido parou e espera', 'pedidos pararam e esperam') + ' alguém.',
      semAcesso.length && 'O sistema não consegue entrar no Sicredi: ' + semAcesso.join(', ') + '.',
      semPagos.length && 'A última consulta dos boletos pagos não deu certo: ' + semPagos.join(', ') + '.'
    ].filter(Boolean);
    area.hidden = !partes.length;
    area.replaceChildren();
    if (partes.length) {
      const texto = Util.el('div');
      texto.append(Util.el('strong', null, 'API do Sicredi: '), document.createTextNode(partes.join(' ')));
      area.append(texto, botao('Ver', 'Abre a comunicação com o Sicredi, com o motivo e o que fazer.', '', aoAbrir));
    }
    return d.pedidos.filter((p) => A_CAMINHO.includes(p.ESTADO)).length;
  }

  // ------------------------------------------------------------- faixa na janela do boleto
  async function doBoleto(id, aoMudar) {
    const r = await Api.get('/api/cob/sicredi/boletos/' + encodeURIComponent(id));
    const p = r.sucesso && r.dados[0];   // os parados vêm primeiro
    if (!p) return null;
    const grave = p.ESTADO === 'PARADO' || p.ESTADO === 'SEM_LOGIN';
    const faixa = Util.el('div', 'aviso-faixa faixa-remessa' + (grave ? ' faixa-atrasada' : ''));
    faixa.id = 'bo-sicredi';
    const texto = Util.el('div');
    texto.append(Util.el('strong', null, PEDIDO[p.TIPO] + ' no Sicredi: ' + ESTADO[p.ESTADO][0].toLowerCase() + '. '), document.createTextNode(p.TEXTO));
    if (p.ESTADO === 'TENTANDO' && p.DT_PROXIMA) texto.append(document.createTextNode(' Próxima tentativa: ' + hora(p.DT_PROXIMA) + '.'));
    faixa.append(texto);
    if (p.PODE_REENVIAR) {
      const b = botao('Reenviar', 'Põe o pedido de volta na fila, depois de acertar o motivo.', '', async () => {
        if (!(await confirmarReenvio('O pedido do boleto ' + p.NOSSO_NUMERO_TEXTO + ' volta para a fila.'))) return;
        b.disabled = true;
        const x = await reenviar(p.ID_API_PEDIDO);
        b.disabled = false;
        if (!(await Mensagens.tratar(x))) return;
        await Mensagens.concluido(x.mensagem);
        await aoMudar();
      });
      b.id = 'bo-reenviar';
      faixa.append(b);
    }
    return faixa;
  }

  // ------------------------------------------------------------- janela
  async function abrir() {
    if (document.getElementById('janela-sicredi')) return false;
    const primeiro = await Api.get('/api/cob/sicredi');
    if (!(await Mensagens.tratar(primeiro))) return false;

    return new Promise((resolver) => {
      let ocupado = false;
      let mudou = false;
      let dados = primeiro.dados;
      const consultando = new Set();   // convênios pedidos aqui, até a resposta
      const janela = Util.el('dialog', 'janela janela-boleto-lista janela-remessa');
      janela.id = 'janela-sicredi';
      janela.setAttribute('aria-labelledby', 'sa-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'API do Sicredi');
      h2.id = 'sa-titulo';
      topo.append(h2);
      const sair = () => { if (ocupado) return; janela.close(); janela.remove(); resolver(mudou); };

      /** Uma ação de cada vez. */
      async function fazer(acao) {
        if (ocupado) return;
        ocupado = true;
        try { await acao(); } finally { ocupado = false; }
        if (janela.open && [document.body, janela].includes(document.activeElement)) fechar.focus();   // o botão clicado pode ter saído da tela
      }

      const pedidos = tabelaDe(['Boleto', 'Cliente', 'Valor', 'Situação', 'Ação'], 'sa-pedidos');
      const pagos = tabelaDe(['Empresa', 'Última consulta certa', 'Situação', 'Ação'], 'sa-pagos');
      const secao = Util.el('div', 'rt-secao');
      const todos = botao('Reenviar todos os parados', 'Põe de volta na fila todos os pedidos parados.', '', () => fazer(reenviarTodos));
      todos.id = 'sa-todos';
      const atualizar = botao('Atualizar', 'Mostra a situação de agora.', '', () => fazer(ler));
      atualizar.id = 'sa-atualizar';
      const grupo = Util.el('div', 'acoes-linha');
      grupo.append(todos, atualizar);
      secao.append(Util.el('h3', null, 'Pedidos que ainda não terminaram'), grupo);
      const secao2 = Util.el('div', 'rt-secao');
      const titulo2 = Util.el('h3', null, 'Consulta dos boletos pagos');
      titulo2.dataset.parametro = 'COBR_API_PAGOS_MINUTOS';
      secao2.append(titulo2);
      const recado = Util.el('p', 'suave');
      recado.setAttribute('role', 'status');
      const rolagem = Util.el('div', 'rolagem re-rolagem');
      rolagem.append(secao, pedidos.tabela, secao2, recado, pagos.tabela);
      const barra = Util.el('div', 'janela-botoes');
      const fechar = botao('Fechar', 'Fecha a janela (Esc).', 'botao-principal', sair);
      barra.append(fechar);
      janela.append(topo, rolagem, barra);

      function desenhar() {
        pedidos.corpo.replaceChildren();
        for (const p of dados.pedidos) {
          const tr = Util.el('tr');
          tr.dataset.id = p.ID_API_PEDIDO;
          const acoes = Util.el('td', 'col-acoes');
          if (p.PODE_REENVIAR) acoes.append(botao('Reenviar', 'Põe este pedido de volta na fila, depois de acertar o motivo.', 'botao-pequeno botao-principal', () => fazer(() => reenviarUm(p))));
          tr.append(celula(p.NOSSO_NUMERO_TEXTO, PEDIDO[p.TIPO] + (p.HOMOLOGACAO ? ' · homologação' : '')), celula(p.CLIENTE, p.EMPRESA + ' · venc. ' + Util.data(Util.dataIso(p.DT_VENCIMENTO))), celula(Util.moeda(p.VALOR), '', 'numero'),
            comEtiqueta(ESTADO[p.ESTADO], p.TEXTO, p.ESTADO === 'PARADO' ? 'Parou em ' + hora(p.DT_ULTIMA) + '.' : ['TENTANDO', 'CONFIRMANDO', 'SEM_LOGIN'].includes(p.ESTADO) && p.DT_PROXIMA ? 'Próxima tentativa: ' + hora(p.DT_PROXIMA) + '.' : ''), acoes);
          pedidos.corpo.append(tr);
        }
        const total = Number(dados.pedidos[0]?.QTD_TOTAL || 0);
        if (!total) linhaVazia(pedidos.corpo, 5, 'Nenhum pedido em andamento: tudo o que foi ao Sicredi já terminou.');
        else if (total > dados.pedidos.length) linhaVazia(pedidos.corpo, 5, 'E mais ' + (total - dados.pedidos.length).toLocaleString('pt-BR') + '.');
        todos.hidden = dados.pedidos.filter((p) => p.PODE_REENVIAR).length < 2;

        pagos.corpo.replaceChildren();
        for (const c of dados.pagos) {
          const tr = Util.el('tr');
          tr.dataset.id = c.ID_CONVENIO;
          const estado = consultando.has(c.ID_CONVENIO) ? 'CONSULTANDO' : c.ESTADO;
          const acoes = Util.el('td', 'col-acoes');
          if (c.PODE_CONSULTAR && estado !== 'CONSULTANDO') acoes.append(botao('Consultar agora', 'Pergunta ao Sicredi agora o que foi pago e baixa no contas a receber o que fechar.', 'botao-pequeno', () => consultar(c)));
          tr.append(celula(c.EMPRESA, c.CONTA), celula(c.DT_ULTIMA_CERTA ? hora(c.DT_ULTIMA_CERTA) : 'Nenhuma'),
            comEtiqueta(PAGOS[estado], estado === 'FALHA' && c.MENSAGEM, c.DT_PROXIMA && estado !== 'CONSULTANDO' ? 'Próxima: ' + hora(c.DT_PROXIMA) + ', se estiver no horário.' : ''), acoes);
          pagos.corpo.append(tr);
        }
        if (!dados.pagos.length) linhaVazia(pagos.corpo, 4, 'Nenhuma empresa usa a API do Sicredi em produção.');
      }
      async function ler() {
        const r = await Api.get('/api/cob/sicredi');
        if (!janela.isConnected || !(await Mensagens.tratar(r))) return;
        dados = r.dados;
        desenhar();
      }

      async function reenviarUm(p) {
        if (!(await confirmarReenvio(PEDIDO[p.TIPO] + ' do boleto ' + p.NOSSO_NUMERO_TEXTO + ', de ' + p.CLIENTE + ': o pedido volta para a fila.'))) return;
        const r = await reenviar(p.ID_API_PEDIDO);
        if (await Mensagens.tratar(r)) { mudou = true; await Mensagens.concluido(r.mensagem); }
        await ler();
      }
      async function reenviarTodos() {
        const lista = dados.pedidos.filter((p) => p.PODE_REENVIAR);
        if (!(await confirmarReenvio(plural(lista.length, 'pedido parado volta', 'pedidos parados voltam') + ' para a fila.'))) return;
        let feitos = 0, recusa = '';
        for (const p of lista) {
          const r = await reenviar(p.ID_API_PEDIDO);
          if (r.sucesso) feitos++; else recusa = r.mensagem;
        }
        mudou = mudou || feitos > 0;
        if (recusa) await Mensagens.alerta(feitos + ' de ' + lista.length + ' voltaram para a fila. ' + recusa, 'ATENCAO');
        else await Mensagens.concluido(plural(feitos, 'pedido voltou', 'pedidos voltaram') + ' para a fila.');
        await ler();
      }

      /** Pede e espera a resposta do serviço, sem travar a janela. */
      async function consultar(c) {
        if (ocupado || consultando.has(c.ID_CONVENIO)) return;
        consultando.add(c.ID_CONVENIO);
        desenhar();
        const r = await Api.post('/api/cob/sicredi/pagos/' + c.ID_CONVENIO + '/consultar');
        let fim = null;
        if (r.sucesso) {
          mudou = true;
          recado.textContent = 'Perguntando ao Sicredi o que foi pago em ' + c.EMPRESA + '…';
          for (let i = 0; i < 45 && !fim && janela.isConnected; i++) {
            await esperar(2000);
            const s = await Api.get('/api/cob/sicredi');
            if (!s.sucesso) continue;
            dados = s.dados;
            const x = dados.pagos.find((y) => y.ID_CONVENIO === c.ID_CONVENIO);
            if (!x || (x.ID_REQUISICAO !== c.ID_REQUISICAO && x.ESTADO !== 'CONSULTANDO')) fim = x || { ESTADO: 'CERTA' };
          }
        }
        consultando.delete(c.ID_CONVENIO);
        if (!janela.isConnected) return;
        recado.textContent = !r.sucesso ? '' : !fim ? 'O Sicredi está demorando. O sistema continua sozinho: clique em Atualizar daqui a pouco.'
          : fim.ESTADO === 'FALHA' ? 'A consulta de ' + c.EMPRESA + ' não deu certo. O sistema tenta de novo sozinho.' : 'Consulta de ' + c.EMPRESA + ' feita. O que ficou pendente está em Retorno.';
        desenhar();
        await Mensagens.tratar(r);
      }

      janela.addEventListener('cancel', (e) => { if (e.target !== janela) return; e.preventDefault(); sair(); });
      desenhar();
      document.body.append(janela);
      janela.showModal();
      fechar.focus();
    });
  }

  return { abrir, lembrar, doBoleto };
})();
