/* =============================================================================
   SistemaCMJ - js/fin/aplicacoes.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 19/12/2026 (R10 da Renata, M9b)
   Descrição : Tela Financeiro › Aplicações financeiras (FIN_APLICACOES,
               FIN-0015): contas de aplicação com o saldo (o principal), botão
               "+ Resgate" (rendimento, IR retido e transferência do líquido
               numa só gravação, FIN_Aplicacao_Resgate_Gravar; pede o valor
               creditado, como no extrato, e calcula o principal, R31) e o
               demonstrativo do trimestre para o IR e a CSLL (por empresa e
               mês, com Saídas). Regras e permissão nas procedures.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const celula = (classe, texto) => Util.el('td', classe, texto);
  const MESES = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
  const REGIMES = { RET: 'RET', LUCRO_PRESUMIDO: 'Lucro Presumido', LUCRO_REAL: 'Lucro Real', SIMPLES: 'Simples Nacional' };
  let contas = [];
  let linhas = [];
  let carregado = null;

  const hoje = new Date();
  const ref = new Date(hoje.getFullYear(), hoje.getMonth() - 3, 1);
  $('ano').value = ref.getFullYear();
  $('trimestre').value = String(Math.floor(ref.getMonth() / 3) + 1);

  // ------------------------------------------------------------- contas
  async function carregarContas() {
    const r = await Api.get('/api/fin/aplicacoes/contas');
    contas = (await Mensagens.tratar(r)) ? (r.dados || []) : [];
    const corpo = $('contas');
    corpo.replaceChildren();
    if (!contas.length) {
      const tr = Util.el('tr');
      const td = celula('vazio', 'Nenhuma conta do tipo Aplicação cadastrada (Bancos › Contas, BCO-0001).');
      td.colSpan = 5; tr.append(td); corpo.append(tr);
    }
    for (const c of contas) {
      const tr = Util.el('tr');
      tr.append(celula(null, c.DESCRICAO), celula(null, c.EMPRESA), celula(null, c.CONTA_CORRENTE || '(escolher no resgate)'),
        celula(null, c.CENTRO || '(escolher no resgate)'), celula('numero', Util.moeda(c.SALDO)));
      corpo.append(tr);
    }
    const atual = $('empresa').value;
    $('empresa').replaceChildren(new Option('Todas', ''));
    const empresas = new Map(contas.map((c) => [String(c.ID_EMPRESA), c.EMPRESA]));
    for (const [id, nome] of [...empresas].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'))) $('empresa').append(new Option(nome, id));
    $('empresa').value = [...$('empresa').options].some((o) => o.value === atual) ? atual : '';
    $('botao-resgate').hidden = !acoes.has('INCLUIR') || !contas.length;
  }

  // ------------------------------------------------------------- demonstrativo
  const soma = (lista, campo) => Math.round(lista.reduce((s, l) => s + Number(l[campo] ?? 0), 0) * 100) / 100;
  const cnpj = (c) => (c && c.length === 14 ? c.replace(/^(..)(...)(...)(....)(..)$/, '$1.$2.$3/$4-$5') : (c || ''));
  const cabEmpresa = (e) => e.empresa + (e.cnpj ? ' – CNPJ ' + cnpj(e.cnpj) : '') + (e.regime ? ' – ' + (REGIMES[e.regime] || e.regime) : '');

  function porEmpresa(lista) {
    const mapa = new Map();
    for (const l of lista) {
      if (!mapa.has(l.ID_EMPRESA)) mapa.set(l.ID_EMPRESA, { empresa: l.EMPRESA, cnpj: l.CNPJ, regime: l.REGIME_TRIBUTARIO, linhas: [] });
      mapa.get(l.ID_EMPRESA).linhas.push(l);
    }
    return [...mapa.values()];
  }

  async function carregar() {
    const q = { idEmpresa: $('empresa').value, ano: $('ano').value, trimestre: $('trimestre').value };
    if (!q.ano) { await Mensagens.alerta('Informe o ano.', 'ATENCAO', { foco: $('ano') }); return; }
    $('botao-mostrar').disabled = true;
    const r = await Api.get('/api/fin/aplicacoes/rendimentos', q);
    $('botao-mostrar').disabled = false;
    if (!(await Mensagens.tratar(r, { foco: $('ano') }))) return;
    linhas = r.dados || [];
    carregado = { ...q, alvo: q.idEmpresa ? $('empresa').selectedOptions[0].textContent : 'Todas as empresas', rotulo: q.trimestre + 'º trimestre de ' + q.ano };
    desenhar();
  }

  function desenhar() {
    $('quadro').hidden = false;
    $('valor-rendimento').textContent = 'R$ ' + Util.moeda(soma(linhas, 'RENDIMENTO'));
    $('valor-ir').textContent = 'R$ ' + Util.moeda(soma(linhas, 'IR_RETIDO'));
    $('valor-liquido').textContent = 'R$ ' + Util.moeda(soma(linhas, 'LIQUIDO'));
    const corpo = $('linhas');
    corpo.replaceChildren();
    const empresas = porEmpresa(linhas);
    for (const e of empresas) {
      const tg = Util.el('tr', 'linha-grupo');
      const td = celula('forte', cabEmpresa(e)); td.colSpan = 5; tg.append(td); corpo.append(tg);
      for (const l of e.linhas) {
        const tr = Util.el('tr');
        tr.append(celula(null, MESES[l.MES - 1] + '/' + l.ANO), celula('numero', String(l.QTD_RESGATES || 0)), celula('numero', Util.moeda(l.RENDIMENTO)),
          celula('numero', Util.moeda(l.IR_RETIDO)), celula('numero', Util.moeda(l.LIQUIDO)));
        corpo.append(tr);
      }
      const tt = Util.el('tr', 'linha-total-grupo');
      const rot = celula('forte', 'Total do trimestre'); rot.colSpan = 2;
      tt.append(rot, celula('numero forte', Util.moeda(soma(e.linhas, 'RENDIMENTO'))), celula('numero forte', Util.moeda(soma(e.linhas, 'IR_RETIDO'))),
        celula('numero forte', Util.moeda(soma(e.linhas, 'LIQUIDO'))));
      corpo.append(tt);
    }
    if (!empresas.length) {
      const tr = Util.el('tr'); const td = celula('vazio', 'Nenhum rendimento de aplicação no trimestre.'); td.colSpan = 5; tr.append(td); corpo.append(tr);
    }
    $('contagem').textContent = empresas.length + (empresas.length === 1 ? ' empresa' : ' empresas');
    $('legenda').textContent = carregado.alvo + ' · ' + carregado.rotulo;
  }

  function modelo() {
    if (!carregado) { Mensagens.alerta('Clique em Mostrar antes.', 'ATENCAO', { foco: $('botao-mostrar') }); return null; }
    const empresas = porEmpresa(linhas);
    const saida = [];
    for (const e of empresas) {
      saida.push({ valores: [cabEmpresa(e), null, soma(e.linhas, 'RENDIMENTO'), soma(e.linhas, 'IR_RETIDO'), soma(e.linhas, 'LIQUIDO')], subtotal: true });
      for (const l of e.linhas) saida.push([MESES[l.MES - 1] + '/' + l.ANO, l.QTD_RESGATES || 0, l.RENDIMENTO, l.IR_RETIDO, l.LIQUIDO]);
    }
    return {
      titulo: 'Rendimentos de aplicações financeiras', subtitulo: carregado.alvo + ' · ' + carregado.rotulo,
      arquivo: 'Rendimentos_aplicacoes_' + carregado.ano + '_T' + carregado.trimestre, orientacao: 'RETRATO',
      filtros: [{ rotulo: 'Empresa', valor: carregado.alvo }, { rotulo: 'Trimestre (data do resgate)', valor: carregado.rotulo }],
      quadros: [{ rotulo: 'Rendimento bruto', valor: soma(linhas, 'RENDIMENTO'), tipo: 'moeda' }, { rotulo: 'IR retido', valor: soma(linhas, 'IR_RETIDO'), tipo: 'moeda' },
        { rotulo: 'Líquido', valor: soma(linhas, 'LIQUIDO'), tipo: 'moeda' }],
      total: true,
      colunas: [{ titulo: 'Mês', tipo: 'texto', largura: 22 }, { titulo: 'Resgates', tipo: 'numero', largura: 10, somar: false },
        { titulo: 'Rendimento bruto', tipo: 'moeda', largura: 16 }, { titulo: 'IR retido', tipo: 'moeda', largura: 14 }, { titulo: 'Líquido', tipo: 'moeda', largura: 16 }],
      linhas: saida
    };
  }
  Saidas.ligar($('botao-saidas'), acoes, modelo);

  // ------------------------------------------------------------- resgate
  function campo(rotulo, dica, el, classe) {
    const lab = Util.el(el.tagName === 'DIV' ? 'div' : 'label', 'campo' + (classe ? ' ' + classe : ''), rotulo);
    lab.dataset.dica = dica; lab.append(el); return lab;
  }
  function caixaValor() { const i = document.createElement('input'); i.inputMode = 'decimal'; i.maxLength = 18; i.autocomplete = 'off'; return i; }

  async function resgate() {
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-baixa';
    const topo = Util.el('div', 'janela-topo'); topo.append(Util.el('h2', null, 'Resgate de aplicação'));
    const explica = Util.el('p', 'janela-texto', 'Digite o valor que entrou na conta corrente, como está no extrato, e o rendimento e o IR daquele resgate. O principal é calculado. O sistema lança o rendimento (a receber) e o IR retido (a pagar), os dois já baixados na conta da aplicação e sem integração contábil (fora do livro caixa), e transfere o valor creditado para a conta corrente. Tudo na data do resgate.');
    const grade = Util.el('div', 'grade');
    const selApl = document.createElement('select');
    for (const c of contas) selApl.append(new Option(c.DESCRICAO + ' – ' + c.EMPRESA, c.ID_CONTA));
    const dvCorr = Util.el('div'); const corr = Seletor.criar(dvCorr, { tipo: 'CONTA', rotulo: 'Conta corrente' });
    const dvCen = Util.el('div'); const cen = Seletor.criar(dvCen, { tipo: 'CENTRO', rotulo: 'Centro de custo', idEmpresa: () => Number(contaAtual().ID_EMPRESA) });
    const dvPes = Util.el('div'); const pes = Seletor.criar(dvPes, { tipo: 'PESSOA', rotulo: 'Parceiro' });
    const data = document.createElement('input'); data.type = 'date'; data.value = new Date().toISOString().substring(0, 10);
    const creditado = caixaValor(), rendimento = caixaValor(), ir = caixaValor();
    const doc = document.createElement('input'); doc.maxLength = 40;
    creditado.id = 'rg-creditado'; rendimento.id = 'rg-rendimento'; ir.id = 'rg-ir';
    const principal = Util.el('div', 'contador-valor numero', 'R$ 0,00');
    principal.id = 'rg-principal';
    // em centavos inteiros: a conta com decimais do navegador erra na última casa
    const contaPrincipal = (v) => (Math.round(v[0] * 100) - Math.round(v[1] * 100) + Math.round(v[2] * 100)) / 100;
    const contaAtual = () => contas.find((c) => String(c.ID_CONTA) === selApl.value) || contas[0];
    const calcular = () => {
      const v = [creditado, rendimento, ir].map((x) => Util.lerMoeda(x.value));
      principal.textContent = v.some((n) => Number.isNaN(n)) ? 'valor inválido' : 'R$ ' + Util.moeda(contaPrincipal(v));
    };
    [creditado, rendimento, ir].forEach((x) => x.addEventListener('input', calcular));
    const sugerir = async () => {
      const c = contaAtual();
      await Promise.all([corr.definir(c.ID_CONTA_CORRENTE || null), cen.definir(c.ID_CENTRO_CUSTO || null), pes.definir(c.ID_PESSOA || null)]);
    };
    selApl.addEventListener('change', sugerir);
    grade.append(
      campo('Conta da aplicação *', 'De onde sai o resgate (conta do tipo Aplicação).', selApl, 's-2'),
      campo('Conta corrente *', 'Para onde vai o dinheiro (a conta em que o banco creditou o resgate).', dvCorr, 's-2'),
      campo('Data do resgate *', 'A data do resgate, que vale para tudo (e para o IR/CSLL do mês).', data, 's-2'),
      campo('Documento', 'Número do documento do banco (opcional).', doc, 's-2'),
      campo('Valor creditado na conta corrente *', 'O valor do resgate que aparece no extrato da conta corrente, já sem o IR. Obrigatório.', creditado, 's-2'),
      campo('Rendimento bruto *', 'O rendimento deste resgate, antes do IR. Pode ser zero.', rendimento),
      campo('IR retido *', 'O IR que o banco reteve neste resgate. Pode ser zero.', ir),
      campo('Principal (calculado)', 'Creditado − rendimento + IR: é o valor aplicado que saiu da aplicação. Confira com o extrato do investimento.', principal, 's-2'),
      campo('Centro de custo *', 'O centro de custo das aplicações desta empresa (administrativo, fora da contabilidade).', dvCen, 's-2'),
      campo('Parceiro *', 'Normalmente o banco.', dvPes, 's-2'));
    const barra = Util.el('div', 'janela-botoes');
    const cancelar = Util.el('button', 'botao', 'Cancelar'); cancelar.type = 'button';
    const ok = Util.el('button', 'botao botao-principal', 'Gravar o resgate'); ok.type = 'button';
    barra.append(cancelar, ok);
    janela.append(topo, explica, grade, barra);
    document.body.append(janela);
    const fechar = () => { janela.close(); janela.remove(); };
    cancelar.addEventListener('click', fechar);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    janela.showModal();
    await sugerir();
    creditado.focus();

    ok.addEventListener('click', async () => {
      const v = [creditado, rendimento, ir].map((x) => Util.lerMoeda(x.value));
      const falta = !data.value ? ['Informe a data do resgate.', data] : v.some((n) => Number.isNaN(n)) ? ['Confira os valores (use vírgula nos centavos).', creditado] : !(v[0] > 0) ? ['Informe o valor creditado na conta corrente.', creditado]
        : !corr.valor() ? ['Escolha a conta corrente.', corr.campo] : (v[1] > 0 && !cen.valor()) ? ['Escolha o centro de custo.', cen.campo]
        : (v[1] > 0 && !pes.valor()) ? ['Escolha o parceiro.', pes.campo] : null;
      if (falta) { await Mensagens.alerta(falta[0], 'ATENCAO', { foco: falta[1] }); return; }
      const corpo = {
        idContaAplicacao: Number(selApl.value), idContaCorrente: corr.valor(), dtResgate: data.value, creditado: v[0], rendimento: v[1], irRetido: v[2],
        idCentroCusto: cen.valor(), idPessoa: pes.valor(), documento: doc.value.trim(), avisosConfirmados: [], motivo: null
      };
      ok.disabled = true;
      try {
        let previa = true;
        for (let volta = 0; volta < 5; volta++) {
          const g = await Api.post('/api/fin/aplicacoes/resgate' + (previa ? '/conferir' : ''), corpo);
          const todos = g.dados && Array.isArray(g.dados.avisos) ? g.dados.avisos : [];
          const novos = todos.filter((a) => a.nivel === 'BLOQUEIO' || (a.nivel === 'MOTIVO' && !corpo.motivo) || (a.nivel === 'AVISO' && !corpo.avisosConfirmados.includes(a.codigo)));
          if (!g.sucesso && !novos.length) { await Mensagens.tratar(g); return; }
          if (novos.length) {
            const resposta = await Mensagens.avisos(todos, { titulo: 'Confira antes de gravar o resgate' });
            if (!resposta) return;
            corpo.avisosConfirmados = [...new Set([...corpo.avisosConfirmados, ...resposta.confirmados])];
            if (resposta.motivo) corpo.motivo = resposta.motivo;
            continue;
          }
          if (previa) {
            if (!(await Mensagens.confirmar('Gravar o resgate?', 'Creditado na conta corrente: R$ ' + Util.moeda(v[0]) + '. Rendimento: R$ ' + Util.moeda(v[1]) + '. IR retido: R$ ' + Util.moeda(v[2])
              + '. Principal: R$ ' + Util.moeda(g.dados.principal) + '. Data: ' + Util.data(data.value) + '.', 'Gravar'))) return;
            previa = false;
            continue;
          }
          fechar();
          await Mensagens.concluido(g.mensagem || 'Resgate gravado.');
          await carregarContas();
          if (carregado) await carregar();
          return;
        }
        await Mensagens.alerta('Os avisos mudaram durante a gravação. Confira e tente de novo.', 'ATENCAO');
      } finally {
        ok.disabled = false;
      }
    });
  }

  // ------------------------------------------------------------- eventos
  $('botao-resgate').addEventListener('click', resgate);
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });
  await carregarContas();
});
