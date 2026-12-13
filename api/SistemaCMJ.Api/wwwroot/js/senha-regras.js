/* =============================================================================
   SistemaCMJ - js/senha-regras.js
   Autor     : Celso de Freitas
   Refatorado: Claude
   Criação   : 13/12/2026 (P44g1, telas de primeiro acesso)
   Descrição : Componente ÚNICO das regras da senha nova, conferidas enquanto a
               pessoa digita (boa prática de mercado: a lista mostra o que
               falta antes de gravar, em vez de recusar depois):
                 - pelo menos N caracteres (SENHA_TAMANHO_MINIMO, mínimo 8);
                 - letras e números;
                 - igual nas duas vezes (quando há o campo de repetição);
                 - diferente da senha atual (quando há o campo da atual).
               As mesmas regras são conferidas de novo pela API
               (Seguranca.ConferirRegras); esta lista é só conforto.
               Uso: const r = RegrasSenha.ligar({ senha, repeticao, atual,
               minimo, depoisDe }); r.ok() diz se todas estão cumpridas.
               Mostrar senha: RegrasSenha.mostrarSenhas(caixa, [campos]).
   ========================================================================== */
'use strict';

const RegrasSenha = (() => {
  function ligar({ senha, repeticao = null, atual = null, minimo = 8, depoisDe = null }) {
    const min = Math.max(Number(minimo) || 8, 8);
    const regras = [
      { texto: 'Pelo menos ' + min + ' caracteres', ok: () => senha.value.length >= min && senha.value.length <= 128 },
      { texto: 'Letras e números', ok: () => /\p{L}/u.test(senha.value) && /\d/.test(senha.value) }
    ];
    if (atual) regras.push({ texto: 'Diferente da senha atual', ok: () => senha.value !== '' && senha.value !== atual.value });
    if (repeticao) regras.push({ texto: 'Igual nas duas vezes', ok: () => repeticao.value !== '' && repeticao.value === senha.value });

    const lista = document.createElement('ul');
    lista.className = 'regras-senha';
    lista.setAttribute('aria-live', 'polite');
    lista.setAttribute('aria-label', 'Regras da senha');
    const itens = regras.map((r) => {
      const li = document.createElement('li');
      li.textContent = r.texto;
      lista.append(li);
      return li;
    });
    (depoisDe || repeticao || senha).after(lista);

    function atualizar() {
      regras.forEach((r, i) => {
        const ok = r.ok();
        itens[i].classList.toggle('regra-ok', ok);
        itens[i].setAttribute('aria-label', r.texto + (ok ? ': cumprida' : ': falta'));
      });
    }
    for (const c of [senha, repeticao, atual]) if (c) c.addEventListener('input', atualizar);
    atualizar();
    return { ok: () => regras.every((r) => r.ok()), atualizar };
  }

  function mostrarSenhas(caixa, campos) {
    caixa.addEventListener('change', () => { for (const c of campos) c.type = caixa.checked ? 'text' : 'password'; });
  }

  return { ligar, mostrarSenhas };
})();
