/* =============================================================================
   SistemaCMJ - js/api.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 16/11/2026 (fase 3b)
   Descrição : Chamada única da API pelas telas. Toda resposta tem o formato
               { sucesso, tipo, mensagem, dados } (Infra/Resposta.cs).
               - Sessão terminada  -> volta ao login (e retorna à tela depois);
               - Senha a trocar    -> vai para a troca de senha;
               - Sem comunicação   -> resposta de ERRO com texto simples.
               Cabeçalhos: X-CMJ (proteção contra envio de outro site) e
               X-Tela (tela de origem, gravada na auditoria e no log) e
               X-Tela-Codigo (código curto da tela, P34, no registro de erros).
               PF2 (24/12/2026): Api.marcarLido(url, registro, id, data) guarda a
               data da última alteração que a ficha leu; o POST nesse endereço
               leva a data (X-Registro-Lido) e, se outra pessoa mudou o registro
               no meio (tipo CONFLITO), pergunta antes de gravar por cima.
               P39a: Api.baixar(url, corpo) = POST que devolve um arquivo (menu Saídas).
   ========================================================================== */
'use strict';

const Api = (() => {
  const SEM_COMUNICACAO = {
    sucesso: false, tipo: 'ERRO', dados: null,
    mensagem: 'Sem comunicação com o servidor do sistema. Confira a rede e tente de novo.'
  };

  // Gravação sem resposta: pode ter sido gravada antes de a conexão cair (PF2)
  const SEM_RESPOSTA_GRAVACAO = {
    ...SEM_COMUNICACAO,
    mensagem: 'Sem comunicação com o servidor do sistema. Se você estava gravando, confira na lista se já foi gravado antes de tentar de novo.'
  };

  const lidos = new Map(); // url -> { valor: 'REGISTRO|id|data', porCima }
  /** PF2: a ficha avisa o que leu; sem id ou sem data, a gravação segue sem conferência. */
  function marcarLido(url, registro, id, data) {
    if (id && data) lidos.set(url, { valor: registro + '|' + id + '|' + data, porCima: false });
    else lidos.delete(url);
  }

  function irParaLogin() {
    const volta = location.pathname + location.search;
    location.href = '/login.html' + (volta && volta !== '/login.html' ? '?volta=' + encodeURIComponent(volta) : '');
  }

  async function chamar(metodo, url, corpo) {
    const opcoes = {
      method: metodo,
      credentials: 'same-origin',
      headers: { 'X-CMJ': '1', 'X-Tela': document.body.dataset.tela || '', 'X-Tela-Codigo': document.body.dataset.codigoTela || '' }
    };
    if (corpo instanceof FormData) {
      opcoes.body = corpo; // envio de arquivo (anexos): o navegador monta o multipart
    } else if (corpo !== undefined) {
      opcoes.headers['Content-Type'] = 'application/json';
      opcoes.body = JSON.stringify(corpo);
    }

    const lido = metodo === 'POST' ? lidos.get(url) : null;
    if (lido) {
      opcoes.headers['X-Registro-Lido'] = lido.valor;
      if (lido.porCima) opcoes.headers['X-Registro-Por-Cima'] = '1';
    }

    let resposta;
    try {
      resposta = await fetch(url, opcoes);
    } catch {
      return metodo === 'POST' ? SEM_RESPOSTA_GRAVACAO : SEM_COMUNICACAO;
    }

    let json = null;
    try { json = await resposta.json(); } catch { /* resposta sem JSON */ }

    if (json && json.tipo === 'CONFLITO' && lido) {
      if (!(await Mensagens.confirmar('A ficha mudou', json.mensagem, 'Gravar por cima'))) {
        return { sucesso: false, tipo: 'ATENCAO', dados: null, mensagem: 'Nada foi gravado. Para ver o que mudou, abra a ficha de novo (as suas alterações desta tela não ficam guardadas).' };
      }
      lido.porCima = true;
      return chamar(metodo, url, corpo);
    }

    if (json && json.tipo === 'SESSAO' && !document.body.dataset.publica) {
      irParaLogin();
      return new Promise(() => {}); // a página vai sair; não continua o fluxo
    }
    if (json && json.tipo === 'TROCAR_SENHA' && location.pathname !== '/trocar-senha.html') {
      location.href = '/trocar-senha.html';
      return new Promise(() => {});
    }
    return json || { ...SEM_COMUNICACAO, mensagem: 'O servidor respondeu de um jeito inesperado (código ' + resposta.status + ').' };
  }

  function montarUrl(url, parametros) {
    if (!parametros) return url;
    const q = new URLSearchParams();
    for (const [k, v] of Object.entries(parametros)) if (v !== undefined && v !== null && v !== '') q.set(k, v);
    const texto = q.toString();
    return texto ? url + '?' + texto : url;
  }

  /**
   * P39a: POST que devolve um arquivo (menu Saídas). Arquivo -> { arquivo: Blob, nome };
   * recusa ou erro -> a resposta JSON de sempre ({ sucesso: false, tipo, mensagem }).
   */
  async function baixar(url, corpo) {
    let resposta;
    try {
      resposta = await fetch(url, {
        method: 'POST',
        credentials: 'same-origin',
        headers: { 'X-CMJ': '1', 'X-Tela': document.body.dataset.tela || '', 'X-Tela-Codigo': document.body.dataset.codigoTela || '',
                   'Content-Type': 'application/json' },
        body: JSON.stringify(corpo ?? {})
      });
    } catch {
      return SEM_COMUNICACAO;
    }
    const tipo = resposta.headers.get('Content-Type') || '';
    if (resposta.ok && !tipo.includes('application/json')) {
      const disp = resposta.headers.get('Content-Disposition') || '';
      const m = /filename\*=UTF-8''([^;]+)/i.exec(disp) || /filename="?([^";]+)"?/i.exec(disp);
      return { sucesso: true, arquivo: await resposta.blob(), nome: m ? decodeURIComponent(m[1]) : '' };
    }
    let json = null;
    try { json = await resposta.json(); } catch { /* sem JSON */ }
    if (json && json.tipo === 'SESSAO') { irParaLogin(); return new Promise(() => {}); }
    return json || { ...SEM_COMUNICACAO, mensagem: 'O servidor respondeu de um jeito inesperado (código ' + resposta.status + ').' };
  }

  return {
    baixar,
    get: (url, parametros) => chamar('GET', montarUrl(url, parametros)),
    post: (url, corpo) => chamar('POST', url, corpo ?? {}),
    enviarArquivo: (url, formulario) => chamar('POST', url, formulario),
    irParaLogin,
    marcarLido
  };
})();

/* Utilidades de tela usadas por todas as páginas. */
const Util = {
  el(tag, classe, texto) {
    const e = document.createElement(tag);
    if (classe) e.className = classe;
    if (texto !== undefined && texto !== null) e.textContent = texto;
    return e;
  },
  dataHora(valor) {
    if (!valor) return '';
    const d = new Date(valor);
    if (isNaN(d)) return String(valor);
    return d.toLocaleDateString('pt-BR') + ' ' + d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
  },
  data(valor) {
    if (!valor) return '';
    // "2026-12-04" (só a data) seria lida como meia-noite UTC e, no Brasil, viraria o dia anterior:
    // lê como data local (achado 03 do teste da 3.4, 15/12/2026).
    const texto = String(valor);
    const d = /^\d{4}-\d{2}-\d{2}$/.test(texto) ? new Date(texto + 'T00:00:00') : new Date(valor);
    return isNaN(d) ? String(valor) : d.toLocaleDateString('pt-BR');
  },
  /** "2026-03-14T00:00:00" -> "2026-03-14" (campo type=date) */
  dataIso(valor) { return valor ? String(valor).substring(0, 10) : ''; },
  parametro(nome) { return new URLSearchParams(location.search).get(nome); },
  /** Abre o endereço recarregando a página mesmo quando só muda o "#" (ex.: ficha?id=1#permissoes). */
  recarregar(destino) {
    const alvo = new URL(destino, location.href);
    if (alvo.pathname === location.pathname && alvo.search === location.search) {
      history.replaceState(null, '', alvo.href);
      location.reload();
    } else {
      location.replace(alvo.href);
    }
  },
  atrasar(fn, ms = 300) {
    let t;
    return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); };
  },
  /** 1234.5 -> "1.234,50" (04e). */
  moeda(valor) {
    return new Intl.NumberFormat('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: 2 }).format(Number(valor || 0));
  },
  /** "1.234,50" ou "1234.5" -> 1234.5; vazio -> 0; inválido -> NaN (04e). */
  lerMoeda(texto) {
    const t = String(texto ?? '').trim().replace(/\s/g, '').replace(/^R\$/, '');
    if (!t) return 0;
    const n = t.includes(',') ? t.replace(/\./g, '').replace(',', '.') : t;
    return /^-?\d+(\.\d+)?$/.test(n) ? Number(n) : NaN;
  },
  /** Baixa um CSV (separador ";", UTF-8 com BOM) que o Excel abre (04e: padrão das listas). */
  exportarCsv(nome, cabecalho, linhas) {
    const campo = (v) => {
      const t = v === null || v === undefined ? '' : String(v);
      return /[";\n\r]/.test(t) ? '"' + t.replace(/"/g, '""') + '"' : t;
    };
    const texto = '\ufeff' + [cabecalho.map(campo).join(';'), ...linhas.map((l) => l.map(campo).join(';'))].join('\r\n');
    const url = URL.createObjectURL(new Blob([texto], { type: 'text/csv;charset=utf-8' }));
    const a = document.createElement('a');
    a.href = url;
    a.download = nome.replace(/\s+/g, '_') + '_' + new Date().toISOString().substring(0, 10) + '.csv';
    document.body.append(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  }
};
