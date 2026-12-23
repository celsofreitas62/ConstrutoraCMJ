/* =============================================================================
   SistemaCMJ - js/saidas.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 13/12/2026 (P39a; pedido P42 do Celso: "todo relatório, telas
               de consulta etc. onde fizer sentido ter opção para imprimir,
               exportar Excel, PDF, enviar e-mail (escolher destinatários)")
   Descrição : Componente ÚNICO do menu "Saídas ▾" (padroes/PADRAO_RELATORIOS.md):
                 Imprimir           (ação IMPRIMIR) - o mesmo PDF, direto na impressora
                 Baixar PDF         (ação EXPORTAR)
                 Baixar Excel       (ação EXPORTAR) - .xlsx de verdade, números somáveis
                 Enviar por e-mail… (ação ENVIAR)   - PDF ou Excel anexado; destinatários
                                                      escolhidos na lista (usuários,
                                                      grupos, contatos do parceiro) ou digitados
               Sai o que a tela está mostrando (filtros e colunas da tela), com
               os filtros no cabeçalho; toda saída fica registrada (SIS.Saida).
               Uso:
                 Saidas.ligar($('botao-saidas'), acoes, () => ({
                   titulo, subtitulo, arquivo, orientacao: 'AUTO'|'RETRATO'|'PAISAGEM',
                   filtros: [{ rotulo, valor }], quadros: [{ rotulo, valor, tipo }],
                   colunas: [{ titulo, tipo: 'texto'|'centro'|'moeda'|'numero'|'data', largura, somar }],
                   linhas: [[...], { valores: [...], subtotal: true }], total: true
                 }), { idPessoa: () => id, antes: async () => true });
               modelo() pode devolver null (e avisar) quando não há o que tirar.
               Recebe o formato pedido ('PDF' ou 'XLSX'), para a tela que muda as
               colunas ou busca as linhas conforme o formato. Essa tela passa também
               opcoes.cabecalho = () => ({ titulo, subtitulo, filtros, quantidade })
               ou null: a janela do e-mail abre só com ele, e as linhas são buscadas
               ao enviar, no formato escolhido (AM-b, 21/12/2026).
               Saidas.deLista(titulo, cabecalho, linhas, opcoes) monta o modelo de
               uma lista simples (tipos deduzidos pelos valores; opcoes.tipos manda).
               Saidas.ligarExportar(botao, acoes, gerar) troca o antigo botão Exportar
               (Util.exportarCsv) pelo menu, aproveitando o código da tela.
               Saidas.baixar(modelo, 'XLSX'|'PDF') baixa um arquivo direto, sem
               o menu (R16: um Excel por empresa); registra a saída igual.
               Saidas.salvar(blob, nome) e Saidas.imprimir(blob, onde) servem aos
               documentos com arquivo próprio (P29c, recibo); imprimir espera a
               impressão abrir; onde = a janela aberta (dialog), se houver.
               Saidas.emailDocumento({ titulo, tela, idPessoa, para, assunto, mensagem,
               nota, enviar }) abre a mesma janela de e-mail para um documento com
               arquivo próprio (P29d, recibo; B6b, boleto): sem escolha de formato,
               já preenchida; enviar(dados) faz o POST e devolve a resposta da API.
               mensagemMax = tamanho da mensagem, quando 4000 letras não bastam.
               Devolve o texto do "Para" se enviou, ou false.
   ========================================================================== */
'use strict';

const Saidas = (() => {
  const ITENS = [
    { id: 'IMPRIMIR', texto: 'Imprimir', acao: 'IMPRIMIR', dica: 'Imprime o que está na tela, com os filtros usados, no padrão dos relatórios (A4). Na janela da impressora também dá para salvar em PDF.' },
    { id: 'PDF', texto: 'Baixar PDF', acao: 'EXPORTAR', dica: 'Baixa um PDF do que está na tela, no padrão dos relatórios (logomarca, filtros, totais, páginas numeradas).' },
    { id: 'XLSX', texto: 'Baixar Excel', acao: 'EXPORTAR', dica: 'Baixa uma planilha Excel do que está na tela: números e datas de verdade (dá para somar e filtrar) e uma aba com os filtros usados.' },
    { id: 'EMAIL', texto: 'Enviar por e-mail…', acao: 'ENVIAR', dica: 'Envia o PDF ou a planilha por e-mail: escolha os destinatários na lista ou digite os endereços.' }
  ];
  let aberto = null;

  /** Empresa do filtro da tela (P11: contatos dela no fim do e-mail); null = todas (usa os da empresa principal). */
  function empresaAtual(opcoes) {
    const campo = document.querySelector('select#empresa');
    return parseInt(opcoes.idEmpresa ? opcoes.idEmpresa() : (campo ? campo.value : ''), 10) || null;
  }

  function telaAtual() { return document.body.dataset.menu || document.body.dataset.tela || ''; }

  function fecharMenu() {
    if (!aberto) return;
    aberto.menu.remove();
    aberto.botao.setAttribute('aria-expanded', 'false');
    document.removeEventListener('mousedown', foraDoMenu, true);
    document.removeEventListener('keydown', teclaMenu, true);
    aberto = null;
  }
  function foraDoMenu(e) { if (aberto && !aberto.menu.contains(e.target) && e.target !== aberto.botao) fecharMenu(); }
  function teclaMenu(e) {
    if (!aberto) return;
    const itens = [...aberto.menu.querySelectorAll('button')];
    const i = itens.indexOf(document.activeElement);
    if (e.key === 'Escape') { e.preventDefault(); const b = aberto.botao; fecharMenu(); b.focus(); }
    else if (e.key === 'ArrowDown') { e.preventDefault(); itens[(i + 1) % itens.length].focus(); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); itens[(i - 1 + itens.length) % itens.length].focus(); }
  }

  /** Liga o botão "Saídas ▾" da tela. acoes = Set das ações da tela (Layout.iniciar). */
  function ligar(botao, acoes, modelo, opcoes = {}) {
    if (!botao) return;
    const itens = ITENS.filter((i) => acoes.has(i.acao));
    botao.hidden = itens.length === 0;
    if (!itens.length) return;
    botao.setAttribute('aria-haspopup', 'menu');
    botao.setAttribute('aria-expanded', 'false');
    if (!botao.dataset.dica) botao.dataset.dica = 'Imprimir, baixar em PDF ou Excel, ou enviar por e-mail o que está na tela.';
    botao.addEventListener('click', () => {
      if (aberto && aberto.botao === botao) { fecharMenu(); return; }
      fecharMenu();
      const menu = Util.el('div', 'menu-saidas');
      menu.setAttribute('role', 'menu');
      for (const item of itens) {
        const b = Util.el('button', 'menu-saidas-item', item.texto);
        b.type = 'button';
        b.setAttribute('role', 'menuitem');
        b.dataset.dica = item.dica;
        b.addEventListener('click', () => { fecharMenu(); executar(item.id, botao, modelo, opcoes); });
        menu.append(b);
      }
      document.body.append(menu);
      const r = botao.getBoundingClientRect();
      menu.style.top = (window.scrollY + r.bottom + 4) + 'px';
      menu.style.left = Math.max(8, window.scrollX + r.right - menu.offsetWidth) + 'px';
      aberto = { botao, menu };
      botao.setAttribute('aria-expanded', 'true');
      document.addEventListener('mousedown', foraDoMenu, true);
      document.addEventListener('keydown', teclaMenu, true);
      menu.querySelector('button').focus();
    });
  }

  async function montar(modelo, opcoes, formato) {
    if (opcoes.antes && !(await opcoes.antes())) return null;
    const m = await modelo(formato);
    if (!m) return null;
    if (!m.colunas || !m.colunas.length) { await Mensagens.alerta('Não há o que imprimir ou exportar nesta tela.'); return null; }
    if (!m.linhas || !m.linhas.length) {
      if (!(await Mensagens.confirmar('Nenhuma linha', 'A lista está vazia com os filtros usados. Tirar assim mesmo?', 'Tirar assim mesmo'))) return null;
    }
    return m;
  }

  async function executar(tipo, botao, modelo, opcoes) {
    if (tipo === 'EMAIL') {
      const cab = opcoes.cabecalho ? await opcoes.cabecalho() : await montar(modelo, opcoes, 'PDF');
      if (cab) await janelaEmail(cab, opcoes, opcoes.cabecalho ? (formato) => montar(modelo, opcoes, formato) : null);
      return;
    }
    const textoAntes = botao.textContent;
    botao.disabled = true;
    botao.textContent = 'Gerando…';
    try {
      const m = await montar(modelo, opcoes, tipo === 'XLSX' ? 'XLSX' : 'PDF');
      if (!m) return;
      const r = await Api.baixar('/api/saidas/arquivo', {
        tela: telaAtual(), acao: tipo === 'IMPRIMIR' ? 'IMPRIMIR' : 'EXPORTAR', formato: tipo === 'XLSX' ? 'XLSX' : 'PDF', modelo: m
      });
      if (!r.arquivo) { await Mensagens.tratar(r); return; }
      if (tipo === 'IMPRIMIR') imprimir(r.arquivo);
      else salvar(r.arquivo, r.nome);
    } finally {
      botao.disabled = false;
      botao.textContent = textoAntes;
    }
  }

  function salvar(blob, nome) {
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = nome || 'relatorio';
    document.body.append(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 60000);
  }

  /** Abre a impressão do PDF sem sair da tela; se o navegador não deixar, abre o PDF numa aba (Ctrl+P lá). */
  function imprimir(blob, onde = document.body) {
    const url = URL.createObjectURL(blob);
    const quadro = document.createElement('iframe');
    quadro.className = 'quadro-impressao';
    quadro.title = 'Impressão';
    quadro.src = url;
    return new Promise((pronto) => {
      quadro.addEventListener('load', () => {
        setTimeout(() => {
          try { quadro.contentWindow.focus(); quadro.contentWindow.print(); }
          catch { window.open(url, '_blank'); }
          pronto();
        }, 300);
        setTimeout(() => { quadro.remove(); URL.revokeObjectURL(url); }, 120000);
      }, { once: true });
      onde.append(quadro);
      setTimeout(pronto, 10000); // o navegador não carregou o PDF no quadro: não prende quem espera
    });
  }

  // ------------------------------------------------------------------ e-mail

  function separar(texto) {
    return String(texto || '').split(/[;,]/).map((s) => s.trim()).filter(Boolean);
  }

  /** m = modelo pronto ou, com montarNoEnvio, só o cabeçalho (as linhas vêm ao enviar, no formato escolhido). */
  async function janelaEmail(m, opcoes, montarNoEnvio) {
    const doc = opcoes.documento || null;
    const idPessoa = doc ? doc.idPessoa : (opcoes.idPessoa ? opcoes.idPessoa() : null);
    const rDest = await Api.get('/api/saidas/destinatarios', { tela: doc ? doc.tela : telaAtual(), idPessoa });
    if (!(await Mensagens.tratar(rDest))) return;
    const sugestoes = rDest.dados || [];

    const janela = document.createElement('dialog');
    janela.className = 'janela janela-larga janela-email-saida';
    janela.setAttribute('aria-labelledby', 'janela-saida-email-titulo');
    const topo = Util.el('div', 'janela-topo');
    const h2 = Util.el('h2', null, doc ? doc.titulo : 'Enviar por e-mail');
    h2.id = 'janela-saida-email-titulo';
    topo.append(h2);
    const grade = Util.el('div', 'grade');

    function campo(rotulo, el, classe, dica) {
      const lab = Util.el('label', 'campo' + (classe ? ' ' + classe : ''));
      lab.append(rotulo, el);
      if (dica) lab.dataset.dica = dica;
      grade.append(lab);
      return lab;
    }
    const formato = document.createElement('select');
    for (const [v, t] of [['PDF', 'PDF (para ler e imprimir)'], ['XLSX', 'Excel (para trabalhar os números)']]) {
      const o = document.createElement('option'); o.value = v; o.textContent = t; formato.append(o);
    }
    if (!doc) campo('Arquivo anexado', formato, 's-2', 'PDF: no padrão dos relatórios, para ler e imprimir. Excel: para quem vai somar, filtrar ou trabalhar os números.');
    const assunto = document.createElement('input');
    assunto.type = 'text'; assunto.maxLength = 200;
    assunto.value = doc ? doc.assunto : [m.titulo, m.subtitulo].filter(Boolean).join(' - ');
    campo('Assunto *', assunto, doc ? 's-4' : 's-2', doc ? 'Assunto do e-mail. Já vem preenchido; pode mudar.' : 'Assunto do e-mail. Já vem com o nome do relatório.');
    const para = document.createElement('input');
    para.type = 'text'; para.maxLength = 2000; para.placeholder = 'nome@empresa.com.br; outro@empresa.com.br';
    if (doc) para.value = doc.para || '';
    campo('Para *', para, 's-4', 'Endereços separados por ponto e vírgula. Marque na lista abaixo ou digite qualquer endereço.').dataset.parametro = 'SAIDA_EMAIL_MAX_DESTINATARIOS';
    const cc = document.createElement('input');
    cc.type = 'text'; cc.maxLength = 2000;
    campo('Cópia (Cc)', cc, 's-4', 'Opcional. Endereços que recebem uma cópia, separados por ponto e vírgula.');

    // lista de sugestões
    const quadroLista = Util.el('div', 'campo s-4');
    const busca = document.createElement('input');
    busca.type = 'search'; busca.placeholder = 'Procurar na lista (nome ou e-mail)';
    busca.setAttribute('aria-label', 'Procurar destinatário');
    const lista = Util.el('div', 'lista-destinatarios');
    lista.setAttribute('role', 'group');
    lista.setAttribute('aria-label', 'Destinatários sugeridos');
    quadroLista.append(Util.el('span', null, 'Escolher na lista'), busca, lista);
    quadroLista.dataset.dica = 'Marque para colocar no "Para". Contatos do parceiro aparecem primeiro, depois os usuários e os grupos de e-mail.';
    grade.append(quadroLista);
    const ROTULO = { CONTATO: 'Contato', USUARIO: 'Usuário', GRUPO: 'Grupo' };
    const marcas = [];
    const jaNoPara = separar(para.value).map((x) => x.toLowerCase());
    for (const s of sugestoes) {
      const lab = Util.el('label', 'destinatario');
      const ck = document.createElement('input');
      ck.type = 'checkbox';
      ck.checked = jaNoPara.length > 0 && separar(s.EMAIL).every((e) => jaNoPara.includes(e.toLowerCase()));
      ck.addEventListener('change', () => {
        const atuais = separar(para.value);
        const emails = separar(s.EMAIL);
        const minusc = (x) => x.toLowerCase();
        const novos = ck.checked
          ? atuais.concat(emails.filter((e) => !atuais.map(minusc).includes(minusc(e))))
          : atuais.filter((a) => !emails.map(minusc).includes(minusc(a)));
        para.value = novos.join('; ');
      });
      const nome = Util.el('span', 'destinatario-nome', s.NOME);
      const email = Util.el('span', 'destinatario-email', s.EMAIL);
      const tipo = Util.el('span', 'pilula', ROTULO[s.TIPO] || s.TIPO);
      if (s.DETALHE) lab.dataset.dica = s.DETALHE;
      lab.append(ck, nome, email, tipo);
      lista.append(lab);
      marcas.push({ lab, texto: (s.NOME + ' ' + s.EMAIL).toLowerCase() });
    }
    if (!sugestoes.length) lista.append(Util.el('p', 'subtitulo', 'Nenhuma sugestão: digite os endereços no "Para".'));
    busca.addEventListener('input', () => {
      const t = busca.value.trim().toLowerCase();
      for (const x of marcas) x.lab.hidden = t !== '' && !x.texto.includes(t);
    });

    const mensagem = document.createElement('textarea');
    mensagem.rows = doc ? 7 : 4; mensagem.maxLength = (doc && doc.mensagemMax) || 4000;
    if (doc) mensagem.value = doc.mensagem || '';
    campo('Mensagem', mensagem, 's-4', 'Opcional. Texto que vai no corpo do e-mail, antes do aviso do anexo.');
    const copia = document.createElement('input');
    copia.type = 'checkbox';
    const labCopia = Util.el('label', 'campo-marca s-4');
    labCopia.append(copia, ' Enviar uma cópia para mim');
    labCopia.dataset.dica = 'Você recebe uma cópia no e-mail do seu usuário.';
    grade.append(labCopia);
    const nota = Util.el('p', 'subtitulo', doc ? doc.nota : (montarNoEnvio
      ? 'Vão anexadas todas as linhas dos filtros da última busca: ' + Number(m.quantidade || 0).toLocaleString('pt-BR') + ' linha(s)'
      : 'Vai anexado o que está na tela agora: ' + (m.linhas ? m.linhas.length : 0) + ' linha(s)')
      + ((m.filtros || []).some((f) => f.valor) ? ', com os filtros usados.' : '.'));

    const barra = Util.el('div', 'janela-botoes');
    const cancelar = Util.el('button', 'botao', 'Cancelar');
    cancelar.type = 'button';
    cancelar.dataset.dica = 'Fecha sem enviar (Esc).';
    const enviar = Util.el('button', 'botao botao-principal', 'Enviar');
    enviar.type = 'button';
    enviar.dataset.dica = 'Coloca o e-mail na fila de envio (sai em instantes). Fica registrado quem enviou, o quê e para quem.';
    barra.append(cancelar, enviar);
    janela.append(topo, grade, nota, barra);
    document.body.append(janela);

    return new Promise((resolver) => {
      function fechar(ok) { janela.close(); janela.remove(); resolver(ok); }
      cancelar.addEventListener('click', () => fechar(false));
      janela.addEventListener('cancel', (e) => { e.preventDefault(); fechar(false); });
      enviar.addEventListener('click', async () => {
        if (!separar(para.value).length) { await Mensagens.alerta('Informe pelo menos um destinatário no "Para".', 'ATENCAO', { foco: para }); return; }
        if (!assunto.value.trim()) { await Mensagens.alerta('Informe o assunto do e-mail.', 'ATENCAO', { foco: assunto }); return; }
        enviar.disabled = true;
        enviar.textContent = 'Enviando…';
        let r = null;
        try {
          const completo = doc ? null : (montarNoEnvio ? await montarNoEnvio(formato.value) : m);
          if (doc) {
            r = await doc.enviar({ para: para.value, cc: cc.value, copiaParaMim: copia.checked, assunto: assunto.value, mensagem: mensagem.value });
          } else if (completo) {
            r = await Api.post('/api/saidas/email', {
              tela: telaAtual(), formato: formato.value, modelo: completo, para: para.value, cc: cc.value,
              copiaParaMim: copia.checked, assunto: assunto.value, mensagem: mensagem.value, idEmpresa: empresaAtual(opcoes)
            });
          }
        } finally {
          enviar.disabled = false;
          enviar.textContent = 'Enviar';
        }
        if (!r) return;   // a tela já avisou (ex.: linhas demais para o formato)
        if (!(await Mensagens.tratar(r, { foco: para }))) return;
        fechar(para.value.trim());
        if (doc) return;   // quem abriu mostra o resultado
        Mensagens.sucesso('E-mail na fila de envio: ' + (r.dados && r.dados.arquivo ? r.dados.arquivo : 'arquivo anexado') + '.');
      });
      janela.showModal();
      para.focus();
    });
  }

  const emailDocumento = (documento) => janelaEmail(null, { documento }, null);

  // ------------------------------------------------------------------ modelo de lista simples

  const DATA_BR = /^\d{2}\/\d{2}\/\d{4}$/;
  const DATA_ISO = /^\d{4}-\d{2}-\d{2}/;

  function deduzirTipo(titulo, valores) {
    const v = valores.filter((x) => x !== null && x !== undefined && x !== '');
    if (!v.length) return 'texto';
    if (v.every((x) => typeof x === 'string' && (DATA_BR.test(x) || (DATA_ISO.test(x) && x.length <= 19)))) return 'data';
    if (v.every((x) => typeof x === 'string' && MOEDA_BR.test(x.trim()))) return 'moeda';
    if (v.every((x) => typeof x === 'number')) {
      return /valor|saldo|total|juros|multa|desconto|pago|recebid|d[ée]bito|cr[ée]dito|entrada|sa[íi]da|pre[çc]o|r\$/i.test(titulo)
        || v.some((x) => !Number.isInteger(x)) ? 'moeda' : 'numero';
    }
    return 'texto';
  }

  const MOEDA_BR = /^-?\d{1,3}(\.\d{3})*,\d{2}$/;

  function valorDe(x, tipo) {
    if (x === null || x === undefined) return null;
    if ((tipo === 'moeda' || tipo === 'numero') && typeof x === 'string' && MOEDA_BR.test(x.trim())) return Util.lerMoeda(x);
    if (tipo === 'data' && typeof x === 'string' && DATA_BR.test(x)) return x.substring(6, 10) + '-' + x.substring(3, 5) + '-' + x.substring(0, 2);
    if (tipo === 'data' && typeof x === 'string') return x.substring(0, 10);
    return x;
  }

  /** Modelo de uma lista simples (o antigo exportarCsv): cabecalho = títulos, linhas = valores. */
  function deLista(titulo, cabecalho, linhas, opcoes = {}) {
    const tipos = cabecalho.map((t, i) => (opcoes.tipos && opcoes.tipos[i]) || deduzirTipo(t, linhas.map((l) => l[i])));
    return {
      titulo,
      subtitulo: opcoes.subtitulo || '',
      arquivo: opcoes.arquivo || titulo,
      orientacao: opcoes.orientacao || 'AUTO',
      filtros: opcoes.filtros || [],
      quadros: opcoes.quadros || [],
      colunas: cabecalho.map((t, i) => ({ titulo: t, tipo: tipos[i], largura: opcoes.larguras ? opcoes.larguras[i] : undefined })),
      linhas: linhas.map((l) => l.map((x, i) => valorDe(x, tipos[i]))),
      total: opcoes.total !== false
    };
  }

  /** Filtros de um formulário de filtros: rótulo do campo + valor escolhido (texto da opção nas listas). */
  function filtrosDoForm(form) {
    const lista = [];
    if (!form) return lista;
    for (const el of form.querySelectorAll('input, select')) {
      if (el.type === 'hidden' || el.type === 'button' || el.type === 'submit' || el.closest('[hidden]')) continue;
      let valor = '';
      if (el.tagName === 'SELECT') valor = el.selectedIndex >= 0 && el.value !== '' ? el.options[el.selectedIndex].textContent.trim() : '';
      else if (el.type === 'checkbox') valor = el.checked ? 'Sim' : '';
      else if (el.type === 'date') valor = el.value ? Util.data(el.value) : '';
      else valor = el.value.trim();
      if (!valor) continue;
      const lab = el.closest('label, .campo');
      let rotulo = el.getAttribute('aria-label') || '';
      if (!rotulo && lab) rotulo = [...lab.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent.trim()).join(' ').trim();
      lista.push({ rotulo: rotulo.replace(/\s*\*$/, ''), valor });
    }
    return lista;
  }

  /**
   * Troca um botão "Exportar" antigo (que chamava Util.exportarCsv) pelo menu Saídas sem reescrever a tela:
   * gerar() é o código de antes; a chamada ao exportarCsv é capturada e vira o modelo (deLista), com os
   * filtros do formulário #filtros (ou opcoes.form). Nada é baixado em CSV.
   */
  function ligarExportar(botao, acoes, gerar, opcoes = {}) {
    if (!botao) return;
    botao.textContent = opcoes.texto || 'Saídas ▾';
    delete botao.dataset.dica;
    ligar(botao, acoes, async () => {
      let capturado = null;
      const original = Util.exportarCsv;
      Util.exportarCsv = (nome, cabecalho, linhas) => { capturado = { nome, cabecalho, linhas }; };
      try { await gerar(); } finally { Util.exportarCsv = original; }
      if (!capturado) return null;
      const titulo = opcoes.titulo || String(capturado.nome).replace(/_/g, ' ').trim();
      return deLista(titulo, capturado.cabecalho, capturado.linhas, {
        arquivo: capturado.nome, filtros: filtrosDoForm(opcoes.form || document.getElementById('filtros')), tipos: opcoes.tipos
      });
    }, opcoes);
  }

  /** Baixa um arquivo direto (sem o menu), com o mesmo registro em SIS.Saida. Devolve true se baixou. */
  async function baixar(m, formato = 'XLSX') {
    const r = await Api.baixar('/api/saidas/arquivo', { tela: telaAtual(), acao: 'EXPORTAR', formato: formato === 'PDF' ? 'PDF' : 'XLSX', modelo: m });
    if (!r.arquivo) { await Mensagens.tratar(r); return false; }
    salvar(r.arquivo, r.nome);
    return true;
  }

  return { ligar, ligarExportar, deLista, filtrosDoForm, baixar, salvar, imprimir, emailDocumento };
})();
