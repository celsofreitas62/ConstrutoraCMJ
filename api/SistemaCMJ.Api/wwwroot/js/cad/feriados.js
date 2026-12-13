/* =============================================================================
   SistemaCMJ - js/cad/feriados.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 05/12/2026 (P01b)
   Descrição : Tela Cadastros › Feriados (CAD_FERIADO): quadro do calendário de
               dias úteis (faixa pronta, aviso, Refazer calendário só para
               administradores), lista por ano (setas ◀ ▶) com a data em que
               cada feriado cai, ficha em janela (incluir/alterar/desativar) e
               histórico com desfazer (componente único js/historico.js).
               Feriado de fábrica (SISTEMA): data, abrangência e anos travados.
               Regras e permissão em SIS_Feriado_* e SIS_Calendario_*.
               P39a (13/12/2026): menu Saídas (js/saidas.js) no lugar do Exportar.
   ========================================================================== */
'use strict';

document.addEventListener('DOMContentLoaded', async () => {
  const { acoes } = await Layout.iniciar();
  const $ = (id) => document.getElementById(id);
  const podeIncluir = acoes.has('INCLUIR');
  const podeAlterar = acoes.has('ALTERAR');
  const podeDesativar = acoes.has('DESATIVAR');
  const podeDesfazer = acoes.has('DESFAZER');
  const ABRANGENCIA = { NACIONAL: 'Nacional', ESTADUAL: 'Estadual', MUNICIPAL: 'Municipal', EMPRESA: 'Só da empresa' };
  const TIPOS = { FIXO: 'Todo ano no mesmo dia', PASCOA: 'Pela Páscoa (data móvel)', DATA: 'Data única' };
  const sn = (v) => (v === true || v === 1 ? 'Sim' : 'Não');
  const verdade = (v) => v === true || v === 1;
  let linhas = [];
  let pedido = 0;

  $('ano').value = new Date().getFullYear();
  $('botao-incluir').hidden = !podeIncluir;

  // ---------------------------------------------------------------- calendário
  async function carregarSituacao() {
    const r = await Api.get('/api/cad/feriados/calendario');
    if (!(await Mensagens.tratar(r))) return;
    const s = r.dados || {};
    const texto = s.DT_FIM
      ? 'Pronto de ' + Util.data(s.DT_INICIO) + ' a ' + Util.data(s.DT_FIM) + ' (' + s.ANOS_FRENTE + ' ano(s) à frente). '
        + 'Ele se refaz sozinho a cada feriado gravado e todo dia 1º do mês'
        + (s.ROTINA_ATIVA ? (s.ROTINA_PROXIMA ? ' (próxima: ' + Util.data(s.ROTINA_PROXIMA) + ').' : '.') : ', mas a rotina "Calendário: estender" está desligada.')
        + ' Datas fora dessa faixa continuam certas, só são calculadas na hora.'
      : 'Calendário vazio: as datas são calculadas na hora.';
    $('calendario-texto').textContent = texto;
    $('calendario-aviso').textContent = s.MENSAGEM_AVISO || '';
    $('calendario-aviso').hidden = !verdade(s.AVISO);
    $('botao-refazer').hidden = !verdade(s.PODE_REFAZER);
  }

  $('botao-refazer').addEventListener('click', async () => {
    if (!(await Mensagens.confirmar('Refazer calendário?', 'O calendário de dias úteis será conferido e refeito agora, a partir dos feriados cadastrados. Pode levar alguns segundos.', 'Refazer'))) return;
    $('botao-refazer').disabled = true;
    const r = await Api.post('/api/cad/feriados/calendario/refazer');
    $('botao-refazer').disabled = false;
    if (!(await Mensagens.tratar(r))) return;
    await Mensagens.concluido(r.mensagem || 'Calendário refeito.');
    await carregarSituacao();
  });

  // ---------------------------------------------------------------- lista
  function desenhar() {
    const corpo = $('linhas');
    corpo.replaceChildren();
    if (linhas.length === 0) {
      const tr = Util.el('tr');
      const td = Util.el('td', 'vazio', 'Nenhum feriado encontrado.');
      td.colSpan = 9;
      tr.append(td);
      corpo.append(tr);
    }
    for (const f of linhas) {
      const tr = Util.el('tr');
      const ativo = verdade(f.ATIVO);
      const local = f.ABRANGENCIA === 'MUNICIPAL' ? ' – ' + f.MUNICIPIO + '/' + f.UF : f.ABRANGENCIA === 'ESTADUAL' ? ' – ' + f.UF : '';
      const sit = Util.el('td');
      sit.append(Util.el('span', 'situacao ' + (ativo ? 'situacao-ativo' : 'situacao-inativo'), ativo ? 'Ativo' : 'Inativo'));
      const nome = Util.el('td', null, f.DESCRICAO);
      if (verdade(f.SISTEMA)) nome.append(' ', Util.el('span', 'etiqueta', 'do sistema'));
      const acoesTd = Util.el('td');
      if (podeAlterar || podeDesativar) {
        const b = Util.el('button', 'botao', 'Alterar');
        b.type = 'button';
        b.dataset.dica = 'Abre a ficha do feriado para alterar ou desativar.';
        b.addEventListener('click', () => abrirFicha(f));
        acoesTd.append(b);
      }
      const h = Util.el('button', 'botao', 'Histórico');
      h.type = 'button';
      h.dataset.dica = 'Mostra quem mudou o quê neste feriado' + (podeDesfazer ? ' e permite desfazer.' : '.');
      h.addEventListener('click', () => abrirHistorico(f));
      acoesTd.append(' ', h);
      tr.append(
        Util.el('td', null, f.DT_NO_ANO ? Util.data(f.DT_NO_ANO) : 'não vale neste ano'),
        Util.el('td', null, f.DIA_SEMANA || ''),
        nome,
        Util.el('td', null, f.REGRA),
        Util.el('td', null, (ABRANGENCIA[f.ABRANGENCIA] || f.ABRANGENCIA) + local),
        Util.el('td', null, sn(f.BANCO_FECHA)),
        Util.el('td', null, sn(f.EMPRESA_FECHA)),
        sit, acoesTd);
      corpo.append(tr);
    }
    $('contagem').textContent = linhas.length === 1 ? '1 feriado' : linhas.length + ' feriados';
  }

  async function carregar() {
    const meu = ++pedido;
    const ano = Number($('ano').value) || new Date().getFullYear();
    const r = await Api.get('/api/cad/feriados', { ano, busca: $('busca').value.trim(), somenteAtivos: !$('inativos').checked });
    if (meu !== pedido) return;
    if (!(await Mensagens.tratar(r))) return;
    linhas = r.dados || [];
    desenhar();
  }

  // ---------------------------------------------------------------- ficha
  function campoJanela(grade, rotulo, el, classe, dica) {
    const lab = Util.el(el.tagName === 'DIV' ? 'div' : 'label', 'campo' + (classe ? ' ' + classe : ''), rotulo);
    if (dica) lab.dataset.dica = dica;
    lab.append(el);
    grade.append(lab);
    return lab;
  }
  function entrada(tipo, valor, max) {
    const c = document.createElement('input');
    c.type = tipo;
    if (valor !== null && valor !== undefined) c.value = valor;
    if (max) c.maxLength = max;
    return c;
  }
  function escolha(opcoes, valor) {
    const s = document.createElement('select');
    for (const [k, v] of Object.entries(opcoes)) s.append(new Option(v, k, false, k === valor));
    return s;
  }
  function marca(texto, marcado, dica) {
    const lab = Util.el('label', 'marcacao');
    const c = document.createElement('input');
    c.type = 'checkbox';
    c.checked = marcado;
    lab.append(c, ' ' + texto);
    lab.dataset.dica = dica;
    return { lab, c };
  }

  function abrirFicha(f) {
    const novo = !f;
    f = f || { TIPO: 'FIXO', ABRANGENCIA: 'EMPRESA', BANCO_FECHA: false, EMPRESA_FECHA: true, ATIVO: true, SISTEMA: false };
    const sistema = verdade(f.SISTEMA);
    const editavel = novo ? podeIncluir : podeAlterar;
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-larga';
    janela.setAttribute('aria-labelledby', 'janela-feriado-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, novo ? 'Novo feriado' : 'Feriado: ' + f.DESCRICAO);
    h2.id = 'janela-feriado-titulo';
    topo.append(h2);
    const grade = Util.el('div', 'grade');

    const descricao = entrada('text', f.DESCRICAO, 80);
    campoJanela(grade, 'Descrição *', descricao, 's-4', 'Obrigatória. Nome do feriado como aparece nas listas e no calendário (ex.: Recesso de fim de ano).');
    const tipo = escolha(TIPOS, f.TIPO);
    campoJanela(grade, 'Como a data se repete *', tipo, 's-2', 'Todo ano no mesmo dia (ex.: 25/12), pela Páscoa (Carnaval, Corpus Christi) ou uma data só (ex.: ponto facultativo de um ano).');
    const dia = entrada('number', f.DIA); dia.min = 1; dia.max = 31;
    const mes = entrada('number', f.MES); mes.min = 1; mes.max = 12;
    const lDia = campoJanela(grade, 'Dia *', dia, null, 'Dia do mês (1 a 31). Obrigatório quando a data se repete todo ano. 29/02 não pode: use Data única.');
    const lMes = campoJanela(grade, 'Mês *', mes, null, 'Mês (1 a 12). Obrigatório quando a data se repete todo ano.');
    const pascoa = entrada('number', f.DIAS_PASCOA); pascoa.min = -100; pascoa.max = 100;
    const lPascoa = campoJanela(grade, 'Dias da Páscoa *', pascoa, 's-2', 'Quantos dias antes (número negativo) ou depois do domingo de Páscoa. Ex.: Carnaval -48 e -47, Sexta-feira da Paixão -2, Corpus Christi 60.');
    const data = entrada('date', Util.dataIso(f.DT_FERIADO));
    const lData = campoJanela(grade, 'Data *', data, 's-2', 'Dia do feriado. Obrigatória quando é uma data única.');
    const abrang = escolha(ABRANGENCIA, f.ABRANGENCIA);
    campoJanela(grade, 'Abrangência *', abrang, 's-2', 'Nacional, estadual (pede a UF), municipal (pede UF e município) ou só da empresa (ex.: recesso).');
    const uf = entrada('text', f.UF, 2); uf.style.textTransform = 'uppercase';
    const lUf = campoJanela(grade, 'UF *', uf, null, 'Sigla do estado com duas letras (ex.: MG). Obrigatória para feriado estadual ou municipal.');
    const municipio = entrada('text', f.MUNICIPIO, 60);
    const lMun = campoJanela(grade, 'Município *', municipio, null, 'Nome da cidade. Obrigatório para feriado municipal.');
    const banco = marca('Banco fecha', verdade(f.BANCO_FECHA), 'Marque se os bancos não abrem neste dia: vencimentos que caem nele vão para o próximo dia útil.');
    const empresa = marca('Empresa fecha', verdade(f.EMPRESA_FECHA), 'Marque se a empresa não tem expediente neste dia (calendário da empresa).');
    const marcas = Util.el('div', 'campo s-2');
    marcas.append(banco.lab, empresa.lab);
    grade.append(marcas);
    const anoIni = entrada('number', f.ANO_INICIO); anoIni.min = 1900; anoIni.max = 2200;
    const anoFim = entrada('number', f.ANO_FIM); anoFim.min = 1900; anoFim.max = 2200;
    campoJanela(grade, 'A partir do ano', anoIni, null, 'Opcional. Primeiro ano em que o feriado vale (ex.: 2024). Vazio = sempre valeu.');
    campoJanela(grade, 'Até o ano', anoFim, null, 'Opcional. Último ano em que o feriado vale. Vazio = continua valendo.');
    const obs = entrada('text', f.OBSERVACAO, 400);
    campoJanela(grade, 'Observação', obs, 's-4', 'Opcional. Anotação sobre o feriado (ex.: lei que criou, decreto do ponto facultativo).');
    const at = marca('Ativo', verdade(f.ATIVO), 'Desmarque e grave para desativar: o feriado deixa de contar no calendário, mas continua cadastrado para reativar depois.');
    const lAtivo = Util.el('div', 'campo s-4');
    lAtivo.append(at.lab);
    grade.append(lAtivo);
    const nota = Util.el('p', 'subtitulo', sistema ? 'Feriado do sistema: a data, a abrangência e os anos não mudam.' : '');
    nota.hidden = !sistema;

    const erro = Util.el('div', 'aviso-revisar');
    erro.hidden = true;
    const barra = Util.el('div', 'janela-botoes');
    const cancelar = Util.el('button', 'botao', 'Cancelar');
    cancelar.type = 'button';
    cancelar.dataset.dica = 'Fecha sem gravar (Esc).';
    const ok = Util.el('button', 'botao botao-principal', 'Gravar');
    ok.type = 'button';
    ok.dataset.dica = 'Grava o feriado (pede confirmação antes) e atualiza o calendário de dias úteis. Atalho: Ctrl+S.';
    ok.hidden = !editavel && !(podeDesativar && !novo);
    barra.append(cancelar, ok);

    function aplicarTipo() {
      lDia.hidden = lMes.hidden = tipo.value !== 'FIXO';
      lPascoa.hidden = tipo.value !== 'PASCOA';
      lData.hidden = tipo.value !== 'DATA';
      lUf.hidden = !['ESTADUAL', 'MUNICIPAL'].includes(abrang.value);
      lMun.hidden = abrang.value !== 'MUNICIPAL';
    }
    tipo.addEventListener('change', aplicarTipo);
    abrang.addEventListener('change', aplicarTipo);
    aplicarTipo();
    for (const c of [descricao, obs, banco.c, empresa.c]) c.disabled = !editavel;
    for (const c of [tipo, dia, mes, pascoa, data, abrang, uf, municipio, anoIni, anoFim]) c.disabled = !editavel || sistema;
    at.c.disabled = novo || !podeDesativar;

    janela.append(topo, nota, grade, erro, barra);
    document.body.append(janela);
    janela.showModal();
    (descricao.disabled ? cancelar : descricao).focus();

    let sujo = false;
    janela.addEventListener('input', () => { sujo = true; });
    janela.addEventListener('change', () => { sujo = true; });
    const fechar = async () => {
      if (sujo && !(await Mensagens.confirmar('Sair sem gravar?', 'As alterações do feriado ainda não foram gravadas. Sair mesmo assim?', 'Sair'))) return;
      janela.close(); janela.remove();
    };
    cancelar.addEventListener('click', fechar);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(); });
    janela.addEventListener('keydown', (e) => { if (e.ctrlKey && (e.key === 's' || e.key === 'S')) { e.preventDefault(); if (!ok.hidden) ok.click(); } });

    const num = (c) => (c.value === '' ? null : Number(c.value));
    ok.addEventListener('click', async () => {
      erro.hidden = true;
      const falta = !descricao.value.trim() ? ['Informe a descrição do feriado.', descricao]
        : tipo.value === 'FIXO' && (!dia.value || !mes.value) ? ['Informe o dia e o mês.', dia.value ? mes : dia]
        : tipo.value === 'PASCOA' && pascoa.value === '' ? ['Informe quantos dias antes ou depois da Páscoa.', pascoa]
        : tipo.value === 'DATA' && !data.value ? ['Informe a data do feriado.', data]
        : !banco.c.checked && !empresa.c.checked ? ['Marque se o banco fecha, se a empresa fecha, ou os dois.', banco.c] : null;
      if (falta) { erro.textContent = falta[0]; erro.hidden = false; falta[1].focus(); return; }
      const desativando = !novo && verdade(f.ATIVO) && !at.c.checked;
      const texto = desativando
        ? 'Confirma desativar o feriado "' + descricao.value.trim() + '"? Ele deixa de contar no calendário de dias úteis.'
        : (novo ? 'Confirma a inclusão do feriado "' : 'Confirma a gravação das alterações do feriado "') + descricao.value.trim() + '"?';
      if (!(await Mensagens.confirmar('Gravar?', texto, 'Gravar'))) return;
      ok.disabled = true;
      const r = await Api.post('/api/cad/feriados', {
        idFeriado: f.ID_FERIADO || null,
        descricao: descricao.value.trim(),
        tipo: tipo.value,
        dia: num(dia), mes: num(mes), diasPascoa: num(pascoa),
        dtFeriado: data.value || null,
        abrangencia: abrang.value,
        uf: uf.value.trim().toUpperCase(),
        municipio: municipio.value.trim(),
        bancoFecha: banco.c.checked,
        empresaFecha: empresa.c.checked,
        anoInicio: num(anoIni), anoFim: num(anoFim),
        observacao: obs.value.trim(),
        ativo: at.c.checked
      });
      ok.disabled = false;
      if (!(await Mensagens.tratar(r))) return;
      sujo = false;
      janela.close(); janela.remove();
      await Mensagens.concluido(r.mensagem || 'Feriado gravado.');
      await Promise.all([carregar(), carregarSituacao()]);
    });
  }

  // ---------------------------------------------------------------- histórico
  function abrirHistorico(f) {
    const janela = document.createElement('dialog');
    janela.className = 'janela janela-larga';
    janela.setAttribute('aria-labelledby', 'janela-hist-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, 'Histórico: ' + f.DESCRICAO);
    h2.id = 'janela-hist-titulo';
    topo.append(h2);
    const area = Util.el('div');
    const barra = Util.el('div', 'janela-botoes');
    const fechar = Util.el('button', 'botao botao-principal', 'Fechar');
    fechar.type = 'button';
    barra.append(fechar);
    janela.append(topo, area, barra);
    document.body.append(janela);
    janela.showModal();
    const sair = () => { janela.close(); janela.remove(); };
    fechar.addEventListener('click', sair);
    janela.addEventListener('cancel', (e) => { e.preventDefault(); sair(); });
    const hist = Historico.criar(area, {
      item: 'CAD_FERIADO', tabela: 'SIS.Feriado', id: f.ID_FERIADO, nomeRegistro: 'Feriado', podeDesfazer,
      aoDesfazer: async () => { sair(); await Promise.all([carregar(), carregarSituacao()]); }
    });
    hist.carregar();
  }

  // ---------------------------------------------------------------- eventos
  $('botao-incluir').addEventListener('click', () => abrirFicha(null));
  // P39a: menu Saídas (imprimir, PDF, Excel, e-mail) no lugar do antigo Exportar
  Saidas.ligar($('botao-saidas'), acoes, () => Saidas.deLista('Feriados de ' + $('ano').value,
    ['Data no ano', 'Dia da semana', 'Feriado', 'Regra', 'Abrangência', 'UF', 'Município', 'Banco fecha', 'Empresa fecha', 'Situação', 'Observação'],
    linhas.map((f) => [f.DT_NO_ANO ? Util.dataIso(f.DT_NO_ANO) : '', f.DIA_SEMANA, f.DESCRICAO, f.REGRA, ABRANGENCIA[f.ABRANGENCIA] || f.ABRANGENCIA, f.UF, f.MUNICIPIO,
      sn(f.BANCO_FECHA), sn(f.EMPRESA_FECHA), verdade(f.ATIVO) ? 'Ativo' : 'Inativo', f.OBSERVACAO]),
    { arquivo: 'Feriados_' + $('ano').value, filtros: Saidas.filtrosDoForm($('filtros')),
      tipos: ['data', 'texto', 'texto', 'texto', 'texto', 'centro', 'texto', 'centro', 'centro', 'texto', 'texto'],
      larguras: [11, 10, 28, 24, 12, 5, 16, 8, 8, 8, 24] }));
  const mudarAno = (d) => { $('ano').value = (Number($('ano').value) || new Date().getFullYear()) + d; carregar(); };
  $('ano-anterior').addEventListener('click', () => mudarAno(-1));
  $('ano-proximo').addEventListener('click', () => mudarAno(1));
  $('ano').addEventListener('change', carregar);
  $('busca').addEventListener('input', Util.atrasar(carregar));
  $('inativos').addEventListener('change', carregar);
  $('filtros').addEventListener('submit', (e) => { e.preventDefault(); carregar(); });

  await Promise.all([carregarSituacao(), carregar()]);
});
