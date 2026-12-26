/* =============================================================================
   SistemaCMJ - js/imob/planilha.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 26/12/2026 (etapa I6b)
   Descrição : Janela Planilha da lista de Unidades (IMB-0003):
                 ImobPlanilha.abrir({ obras, idObra, podeBaixar })
               Baixar planilha: a obra como está no sistema, para completar no
               Excel. Importar planilha: escolher o arquivo já mostra a prévia,
               linha a linha; Gravar é tudo ou nada e termina com a conferência
               da obra. Devolve true quando algo foi gravado.
   ========================================================================== */
'use strict';

const ImobPlanilha = (() => {
  const URL_PLANILHA = '/api/imob/unidades/planilha';
  // ordem na prévia: primeiro o que a pessoa precisa olhar
  const ACOES = {
    ERRO: ['Corrigir', 'etiqueta-apaga'],
    FORA: ['Fica de fora', 'etiqueta-correcao'],
    ALTERA: ['Altera', 'etiqueta-melhoria'],
    NOVA: ['Nova', 'etiqueta-novo'],
    IGUAL: ['Sem mudança', '']
  };
  const ORDEM = Object.keys(ACOES);
  const semAcento = (t) => (t || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/\s+/g, ' ').trim().toLowerCase();

  /** Texto da conferência da obra, para a janela "Concluído". */
  async function conferencia(idObra) {
    const r = await Api.get('/api/imob/empreendimentos/' + idObra + '/conferencia');
    if (!r.sucesso) return '';
    const itens = (r.dados || []).map((c) => '• ' + c.MENSAGEM);
    return '\n\nConferência da obra: ' + (itens.length ? '\n' + itens.join('\n') : 'nada a acertar.');
  }

  function abrir({ obras, idObra = null, podeBaixar = false }) {
    return ImobJanelas.abrir('janela-planilha', 'Planilha de unidades e vagas', (corpo, fechar, estado) => {
      const nota = Util.el('p', 'suave', 'Baixe a planilha da obra, complete no Excel e importe de volta. Antes de gravar, você vê o que vai mudar. Célula em branco não apaga nada.');
      nota.dataset.parametro = 'IMOB_LOTE_MAX';
      const obra = ImobJanelas.escolha('planilha-obra', [['', 'Escolha…'], ...obras.filter((o) => o.ATIVO).map((o) => [o.ID_EMPREENDIMENTO, o.NOME])], idObra);
      const nomeObra = () => obra.options[obra.selectedIndex].textContent;
      const arquivo = Util.el('input');
      arquivo.type = 'file';
      arquivo.id = 'planilha-arquivo';
      arquivo.accept = '.xlsx';
      arquivo.hidden = true;
      arquivo.setAttribute('aria-label', 'Planilha de unidades');
      const previa = Util.el('div', 'previa-planilha');
      previa.id = 'planilha-previa';
      previa.setAttribute('aria-live', 'polite');

      let conferido = null; // { arquivo, idObra, outraObra } da prévia: é isso que vai para a gravação
      const gravar = ImobJanelas.botao('Gravar', 'Grava o que está na prévia, tudo ou nada. Pede confirmação antes.', '', () => gravarPlanilha());
      function limpar() {
        conferido = null;
        gravar.disabled = true;
        gravar.classList.remove('botao-principal');
        previa.replaceChildren();
      }
      async function comObra() {
        if (obra.value) return true;
        await Mensagens.alerta('Escolha o empreendimento.', 'ATENCAO', { foco: obra });
        return false;
      }

      const baixar = ImobJanelas.botao('Baixar planilha', 'Baixa a obra como está no sistema, para completar no Excel. Obra sem unidades: vem em branco.', '', ImobJanelas.umaVez(estado, async () => {
        if (!(await comObra())) return;
        const r = await Api.baixar(URL_PLANILHA + '/baixar', { idEmpreendimento: Number(obra.value) });
        if (!r.arquivo) { await Mensagens.tratar(r); return; }
        const url = URL.createObjectURL(r.arquivo);
        const a = Util.el('a');
        a.href = url;
        a.download = r.nome || 'Unidades.xlsx';
        document.body.append(a);
        a.click();
        a.remove();
        setTimeout(() => URL.revokeObjectURL(url), 10000);
      }));
      baixar.id = 'planilha-baixar';
      baixar.hidden = !podeBaixar;
      const importar = ImobJanelas.botao('Importar planilha…', 'Escolha a planilha preenchida (.xlsx). Primeiro aparece a prévia: nada é gravado ainda.', 'botao-principal', async () => {
        if (!estado.ocupado && (await comObra())) arquivo.click();
      });
      importar.id = 'planilha-importar';

      const barra = Util.el('div', 'planilha-barra');
      ImobJanelas.campo(barra, 'Empreendimento *', 'Obrigatório. Obra da planilha.', obra);
      barra.append(baixar, importar, arquivo);
      corpo.append(nota, barra, previa);

      function desenhar(dados, mensagem) {
        previa.replaceChildren();
        // "Opera" e "Opera Residences" são a mesma obra: basta um nome estar dentro do outro
        const [daPlanilha, escolhida] = [semAcento(dados.obraDaPlanilha), semAcento(nomeObra())];
        const outraObra = daPlanilha && !escolhida.includes(daPlanilha) && !daPlanilha.includes(escolhida) ? dados.obraDaPlanilha : '';
        if (outraObra) previa.append(Util.el('p', 'planilha-outra-obra', 'Atenção: a planilha é da obra ' + outraObra + ', e a escolhida é ' + nomeObra() + '. Confira antes de gravar.'));
        previa.append(Util.el('p', 'forte', mensagem));
        const tabela = Util.el('table', 'tabela tabela-previa');
        const cab = Util.el('tr');
        for (const t of ['Linha', 'Unidade ou vaga', 'O que acontece', 'Situação', 'Detalhe']) { const th = Util.el('th', null, t); th.scope = 'col'; cab.append(th); }
        const topo = Util.el('thead');
        topo.append(cab);
        const linhas = Util.el('tbody');
        const itens = (dados.itens || []).map((i, n) => ({ ...i, n })).sort((a, b) => ORDEM.indexOf(a.acao) - ORDEM.indexOf(b.acao) || a.n - b.n);
        for (const i of itens) {
          const [texto, classe] = ACOES[i.acao] || [i.acao, ''];
          const oQue = Util.el('td');
          oQue.append(Util.el('span', 'etiqueta' + (classe ? ' ' + classe : ''), texto));
          const tr = Util.el('tr');
          tr.dataset.acao = i.acao;
          // vaga citada só na coluna Vagas da unidade não tem linha própria
          tr.append(Util.el('td', null, i.linha ? (i.grupo === 'VAGA' ? 'Vagas ' : '') + i.linha : ''), Util.el('td', 'forte', i.nome), oQue, Util.el('td', null, i.situacao), Util.el('td', null, i.detalhe));
          linhas.append(tr);
        }
        tabela.append(topo, linhas);
        previa.append(tabela);
        previa.scrollTop = 0;
        return outraObra;
      }
      function formulario(f, id) {
        const form = new FormData();
        form.append('idEmpreendimento', id);
        form.append('arquivo', f, f.name);
        return form;
      }

      const conferir = ImobJanelas.umaVez(estado, async () => {
        const escolhido = arquivo.files[0];
        limpar();
        if (!escolhido) return;
        let copia;
        // a cópia fica na memória: mexer no arquivo depois da prévia não muda o que será gravado
        try { copia = new File([await escolhido.arrayBuffer()], escolhido.name); } catch {
          await Mensagens.alerta('Não foi possível abrir o arquivo. Feche a planilha no Excel e escolha de novo.', 'ATENCAO');
          return;
        } finally { arquivo.value = ''; }
        const id = obra.value;
        const r = await Api.enviarArquivo(URL_PLANILHA + '/conferir', formulario(copia, id));
        const temItens = r.dados && Array.isArray(r.dados.itens) && r.dados.itens.length;
        const outraObra = temItens ? desenhar(r.dados, r.mensagem) : '';
        if (!(await Mensagens.tratar(r))) return;
        if (r.dados.qtdNovas + r.dados.qtdAlteradas + r.dados.qtdVagas === 0) return; // a prévia já diz que nada muda
        conferido = { arquivo: copia, idObra: id, outraObra };
        gravar.disabled = false;
        gravar.classList.add('botao-principal');
        gravar.focus();
      });
      arquivo.addEventListener('change', conferir);
      obra.addEventListener('change', limpar);

      const gravarPlanilha = ImobJanelas.umaVez(estado, async () => {
        if (!conferido) return;
        const alerta = conferido.outraObra ? '\n\nAtenção: a planilha é da obra ' + conferido.outraObra + '.' : '';
        if (!(await Mensagens.confirmar('Gravar?', 'Confirma a gravação da planilha em ' + nomeObra() + '?' + alerta, 'Gravar'))) return;
        const r = await Api.enviarArquivo(URL_PLANILHA, formulario(conferido.arquivo, conferido.idObra));
        if (!r.sucesso) {
          // alguém mexeu na obra depois da prévia: mostra a situação de agora
          limpar();
          if (r.dados && Array.isArray(r.dados.itens) && r.dados.itens.length) desenhar(r.dados, r.mensagem);
          await Mensagens.tratar(r);
          return;
        }
        await Mensagens.concluido(r.mensagem + (await conferencia(conferido.idObra)));
        fechar(true);
      });
      limpar();
      return { botoes: [gravar], foco: obra.value ? importar : obra };
    });
  }

  return { abrir };
})();
