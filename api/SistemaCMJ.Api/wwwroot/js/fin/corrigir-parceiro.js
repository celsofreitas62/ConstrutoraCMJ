/* =============================================================================
   SistemaCMJ - js/fin/corrigir-parceiro.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 21/12/2026 (R1, dúvida da Renata)
   Descrição : Janela "Corrigir parceiro" da ficha do lançamento que já tem
               pagamento ou recebimento: escolhe o parceiro certo, mostra os
               avisos da prévia e grava com o motivo. A baixa não muda. Regras
               no banco: FIN_Lancamento_Parceiro_Corrigir (só administradores).
   Uso       : const gravou = await CorrigirParceiro.abrir({ idLancamento, atual: 'Nome', rotulo: 'Fornecedor' });
   ========================================================================== */
'use strict';

const CorrigirParceiro = (() => {
  function abrir({ idLancamento, atual, rotulo }) {
    const endereco = '/api/fin/lancamentos/' + idLancamento + '/corrigir-parceiro';
    return new Promise((resolver) => {
      let pode = false;   // a prévia da escolha atual passou
      let pedido = 0;
      const janela = document.createElement('dialog');
      janela.className = 'janela janela-larga';
      janela.id = 'janela-corrigir-parceiro';
      janela.setAttribute('aria-labelledby', 'janela-corrigir-titulo');
      const topo = Util.el('div', 'janela-topo');
      const h2 = Util.el('h2', null, 'Corrigir parceiro');
      h2.id = 'janela-corrigir-titulo';
      topo.append(h2);
      const explica = Util.el('p', 'janela-texto', 'Parceiro de hoje: ' + (atual || '(sem parceiro)')
        + '. Só o parceiro muda, também no histórico do extrato. O pagamento ou recebimento, os valores e o saldo da conta ficam como estão, sem estorno.');
      const grade = Util.el('div', 'grade');
      const campoPessoa = Util.el('div', 'campo s-4', rotulo + ' certo *');
      campoPessoa.dataset.parametro = 'FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_DUPLIC_DOCUMENTO';
      const lugar = Util.el('div');
      campoPessoa.append(lugar);
      const motivo = document.createElement('textarea');
      motivo.id = 'corrigir-motivo';
      motivo.rows = 3;
      motivo.maxLength = 400;
      const labMotivo = Util.el('label', 'campo s-4', 'Motivo *');
      labMotivo.dataset.dica = 'Por que o parceiro está sendo corrigido (ex.: lançado no fornecedor errado). Obrigatório, pelo menos 5 letras. Fica registrado na ficha.';
      labMotivo.append(motivo);
      motivo.addEventListener('input', () => { if (pode) mostrarErro(''); });
      grade.append(campoPessoa, labMotivo);
      const info = Util.el('div', 'aviso-faixa');
      info.id = 'corrigir-avisos';
      info.hidden = true;
      const erro = Util.el('div', 'aviso-revisar');
      erro.id = 'corrigir-erro';
      erro.hidden = true;
      const barra = Util.el('div', 'janela-botoes');
      const cancelar = Util.el('button', 'botao', 'Cancelar');
      cancelar.type = 'button';
      cancelar.dataset.dica = 'Fecha sem corrigir (Esc).';
      const ok = Util.el('button', 'botao botao-principal', 'Corrigir parceiro');
      ok.type = 'button';
      ok.disabled = true;
      ok.dataset.dica = 'Grava o parceiro certo (pede confirmação antes).';
      barra.append(cancelar, ok);

      const fechar = (v) => { janela.close(); janela.remove(); resolver(v); };
      const mostrarErro = (texto) => { erro.textContent = texto; erro.hidden = !texto; };
      cancelar.addEventListener('click', () => fechar(false));
      janela.addEventListener('cancel', (e) => {
        e.preventDefault();
        if (janela.querySelector('.seletor-lista:not([hidden])')) return;
        fechar(false);
      });

      const seletor = Seletor.criar(lugar, {
        tipo: 'PESSOA', rotulo: rotulo + ' certo',
        dica: 'Digite parte do nome, do nome fantasia ou o CPF/CNPJ e escolha na lista. Obrigatório.',
        aoMudar: conferir
      });

      async function conferir() {
        const meu = ++pedido;
        pode = false;
        ok.disabled = true;
        info.hidden = true;
        mostrarErro('');
        if (!seletor.valor()) return;
        const r = await Api.post(endereco, { idPessoa: seletor.valor(), somenteConferir: true });
        if (meu !== pedido) return;
        if (!r.sucesso) { mostrarErro(r.mensagem || 'Não dá para corrigir para este parceiro.'); return; }
        const avisos = r.dados && Array.isArray(r.dados.avisos) ? r.dados.avisos : [];
        info.replaceChildren(...avisos.map((a) => Util.el('div', null, '⚠ ' + a.mensagem)));
        info.hidden = !avisos.length;
        pode = true;
        ok.disabled = false;
      }

      ok.addEventListener('click', async () => {
        if (!pode) return;
        const m = motivo.value.trim();
        if (m.length < 5) { mostrarErro('Informe o motivo da correção (pelo menos 5 letras).'); motivo.focus(); return; }
        mostrarErro('');
        if (!(await Mensagens.confirmar('Gravar?', 'Confirma a troca do parceiro do lançamento nº ' + idLancamento + '? O pagamento ou recebimento continua como está.', 'Gravar'))) return;
        ok.disabled = true;
        const r = await Api.post(endereco, { idPessoa: seletor.valor(), motivo: m });
        ok.disabled = !pode;
        if (!r.sucesso) { await Mensagens.tratar(r); return; }
        janela.close();
        janela.remove();
        await Mensagens.concluido(r.mensagem || 'Parceiro corrigido.');
        resolver(true);
      });

      janela.append(topo, explica, grade, info, erro, barra);
      document.body.append(janela);
      janela.showModal();
      seletor.focar();
    });
  }
  return { abrir };
})();
