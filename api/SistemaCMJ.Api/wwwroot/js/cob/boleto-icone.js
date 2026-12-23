/* =============================================================================
   SistemaCMJ - js/cob/boleto-icone.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 23/12/2026 (B5f, pedido P14 do Celso)
   Descrição : Ícone do boleto na linha da movimentação: contas a receber, movimentação
               do parceiro e parcelas da ficha. A cor é a da situação, a dica diz o que é,
               e clicar abre o boleto na tela Boletos, em outra aba (cob/boletos.html?id=N),
               onde se vê, imprime e baixa em PDF.
               Boleto feito no site do Sicredi: o ícone só avisa, não há o que abrir.
               Os dados vêm prontos do banco (COBR.fn_COBR_Parcela_Boleto) e só para
               quem pode ver boletos.
               SITUACAO: nome e cor de cada situação, usados também na tela Boletos.
   Uso       : const icone = BoletoIcone.criar(l.BOLETO); if (icone) td.append(icone);
   ========================================================================== */
'use strict';

const BoletoIcone = (() => {
  const SITUACAO = {
    EMITIDO: ['A enviar ao banco', 'situacao-aberta'], ENVIADO: ['Enviado, sem resposta', 'situacao-pendente'], REGISTRADO: ['Registrado', 'situacao-ativo'],
    BAIXA_PEDIDA: ['Baixa pedida', 'situacao-parcial'], RECUSADO: ['Recusado pelo banco', 'situacao-vencida'], LIQUIDADO: ['Pago', 'situacao-paga'],
    BAIXADO: ['Baixado no banco', 'situacao-inativo'], CANCELADO: ['Cancelado', 'situacao-inativo']
  };

  /** Desenho de código de barras, na cor do texto. */
  function desenho() {
    const NS = 'http://www.w3.org/2000/svg';
    const svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('viewBox', '0 0 20 14');
    svg.setAttribute('width', '20');
    svg.setAttribute('height', '14');
    svg.setAttribute('aria-hidden', 'true');
    for (const [x, largura] of [[0, 2], [3, 1], [5, 3], [9, 1], [11, 2], [14, 1], [16, 1], [18, 2]]) {
      const barra = document.createElementNS(NS, 'rect');
      barra.setAttribute('x', x);
      barra.setAttribute('y', 0);
      barra.setAttribute('width', largura);
      barra.setAttribute('height', 14);
      barra.setAttribute('fill', 'currentColor');
      svg.append(barra);
    }
    return svg;
  }

  /** dados: o JSON do banco (texto ou objeto). Devolve o elemento, ou null se a parcela não tem boleto. */
  function criar(dados) {
    let b = dados;
    if (typeof b === 'string') { try { b = JSON.parse(b || 'null'); } catch { b = null; } }
    if (!b) return null;
    const numero = b.nossoNumero ? ' ' + b.nossoNumero : '';
    if (b.situacao === 'SITE') {
      const s = Util.el('span', 'situacao situacao-inativo boleto-icone');
      s.dataset.situacao = 'SITE';
      s.dataset.dica = 'Boleto feito no site do Sicredi' + (numero ? ', nosso número' + numero : '') + '. Para ver ou imprimir, entre no site do banco.';
      s.setAttribute('role', 'img');
      s.setAttribute('aria-label', s.dataset.dica);
      s.append(desenho());
      return s;
    }
    const [nome, cor] = SITUACAO[b.situacao] || [b.situacao, 'situacao-inativo'];
    const texto = b.pago ? 'Pago, falta baixar' : nome + (b.vencido ? ', vencido' : '');
    const a = Util.el('a', 'situacao ' + (b.pago ? 'situacao-pendente' : b.vencido ? 'situacao-vencida' : cor) + ' boleto-icone');
    a.href = '/cob/boletos.html?id=' + encodeURIComponent(b.id);
    a.target = '_blank';
    a.rel = 'noopener';
    a.dataset.situacao = b.situacao;
    a.dataset.dica = 'Boleto' + numero + ': ' + texto + '. Vencimento ' + Util.data(b.vencimento) + '.' + (b.homologacao ? ' De homologação: não vale como cobrança.' : '') + (b.pago ? '\n' + b.pago : '')
      + '\nClique para abrir em outra aba, imprimir ou baixar em PDF.';
    a.setAttribute('aria-label', 'Abrir o boleto' + numero + ': ' + texto);
    // a linha da lista abre a conta; aqui abre só o boleto
    a.addEventListener('click', (e) => e.stopPropagation());
    a.addEventListener('keydown', (e) => e.stopPropagation());
    a.append(desenho());
    return a;
  }

  return { criar, SITUACAO };
})();
