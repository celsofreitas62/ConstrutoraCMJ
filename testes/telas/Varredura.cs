// =============================================================================
//  SistemaCMJ - testes/telas/Varredura.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (PF3 e PF4, pente fino da 3.6)
//  Descrição : Abre todas as telas do menu e as fichas pedidas, com dois usuários
//              do LOCAL (o administrador dos testes e o que só pode ver, criado
//              por sql/local/PF3_Usuario_So_Ver_LOCAL.sql), sem clicar em nada que
//              grave, e escreve em saida/varredura.jsonl o que achou em cada uma:
//              tempo, erros, chamadas lentas, botões, campos sem nome, dica que
//              falta, texto estranho (undefined, NaN), id repetido, página que
//              rola para o lado e ajuda vazia. Quem lê decide o que é defeito.
//              Uso: testes/telas/saida/varredura.pedido (um endereço por linha,
//              além do menu; ex.: cad/pessoa.html?id=1689) e testar_telas.pedido.
// =============================================================================
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Text.Json;
using Microsoft.Playwright;

internal static class Varredura
{
    private const string Medir = """
        () => {
          const vis = (e) => { const r = e.getBoundingClientRect(); return r.width > 0 && r.height > 0 && getComputedStyle(e).visibility !== 'hidden'; };
          const nome = (e) => (e.innerText || e.value || e.getAttribute('aria-label') || '').trim().replace(/\s+/g, ' ').slice(0, 60);
          const raiz = document.querySelector('main') || document.body;
          const botoes = [...raiz.querySelectorAll('button, a.botao')].filter(vis);
          const campos = [...raiz.querySelectorAll('input:not([type=hidden]), select, textarea')].filter(vis);
          const temNome = (c) => c.labels?.length || c.getAttribute('aria-label') || c.getAttribute('aria-labelledby') || c.title;
          const ids = {}; for (const e of document.querySelectorAll('[id]')) ids[e.id] = (ids[e.id] || 0) + 1;
          const texto = raiz.innerText || '';
          const estranho = texto.split('\n').filter((l) => /\bundefined\b|\bNaN\b|\[object|\bnull\b|Invalid Date/.test(l)).slice(0, 5);
          return {
            titulo: document.querySelector('h1')?.innerText || '', codigo: document.body.dataset.codigoTela || '',
            botoes: [...new Set(botoes.map((b) => nome(b) + (b.disabled ? ' (desligado)' : '')))],
            semDica: [...new Set(botoes.filter((b) => !b.dataset.dica && !b.title && !b.closest('[data-dica]') && b.getAttribute('role') !== 'tab').map(nome))],
            camposLigados: campos.filter((c) => !c.disabled && !c.readOnly).map((c) => c.id || c.name || c.type),
            semNome: campos.filter((c) => !temNome(c)).map((c) => c.id || c.outerHTML.slice(0, 80)),
            idRepetido: Object.keys(ids).filter((k) => ids[k] > 1), estranho,
            imagemQuebrada: [...document.images].filter((i) => i.complete && !i.naturalWidth && i.src).map((i) => i.src).slice(0, 3),
            linhas: raiz.querySelectorAll('tbody tr').length
          };
        }
        """;

    // Quem passa da largura da página sem estar dentro de uma caixa que rola sozinha
    private const string Culpado = """
        () => {
          const larg = document.documentElement.clientWidth;
          const rola = (e) => { for (let p = e.parentElement; p; p = p.parentElement) { const o = getComputedStyle(p).overflowX; if (o === 'auto' || o === 'scroll' || o === 'hidden') return true; } return false; };
          return [...document.body.querySelectorAll('*')].filter((e) => e.getBoundingClientRect().right > larg + 1 && !rola(e)).slice(0, 4)
            .map((e) => e.tagName.toLowerCase() + (e.id ? '#' + e.id : '') + '.' + String(e.className).split(' ').join('.') + '=' + Math.round(e.getBoundingClientRect().right)).join(', ');
        }
        """;

    public static async Task<int> RodarAsync(IBrowser navegador, string endereco, string senha, string[] extras, string saida)
    {
        await using var arquivo = new StreamWriter(saida, false);
        var total = 0;
        foreach (var login in new[] { "claude.teste", "claude.sover" })
        {
            await using var contexto = await navegador.NewContextAsync(new() { IgnoreHTTPSErrors = true, Locale = "pt-BR", ViewportSize = new() { Width = 1366, Height = 900 } });
            var pagina = await contexto.NewPageAsync();
            var erros = new ConcurrentQueue<string>();
            var lentas = new ConcurrentQueue<string>();
            pagina.Console += (_, m) => { if (m.Type == "error") erros.Enqueue("console: " + m.Text); };
            pagina.PageError += (_, e) => erros.Enqueue("js: " + e);
            pagina.Response += (_, r) => { if (r.Status >= 400) erros.Enqueue(r.Status + " " + new Uri(r.Url).PathAndQuery); };
            pagina.RequestFinished += (_, r) => { if (r.Url.Contains("/api/") && r.Timing.ResponseEnd > 1000) lentas.Enqueue((int)r.Timing.ResponseEnd + " ms " + new Uri(r.Url).PathAndQuery); };

            await pagina.GotoAsync(endereco + "/login.html");
            await pagina.Locator("input[type=text]").First.FillAsync(login);
            await pagina.Locator("input[type=password]").First.FillAsync(senha);
            await pagina.Locator("input[type=password]").First.PressAsync("Enter");
            await pagina.WaitForURLAsync(u => !u.Contains("/login.html"), new() { Timeout = 15000 });
            var menu = await pagina.EvaluateAsync<JsonElement>("async () => (await fetch('/api/menu', { headers: { 'X-CMJ': '1' }, credentials: 'same-origin' })).json()");
            var telas = new List<string> { "" };
            foreach (var i in menu.GetProperty("dados").EnumerateArray())
                if (i.GetProperty("TIPO").GetString() == "TELA" && i.TryGetProperty("CAMINHO", out var c) && c.GetString() is { Length: > 0 } caminho) telas.Add(caminho);
            telas.AddRange(extras.Where(e => !telas.Contains(e)));

            foreach (var tela in telas)
            {
                erros.Clear(); lentas.Clear();
                object? medida = null;
                var janela = ""; var ajuda = 0; var falha = ""; var culpado = ""; var larguras = new List<int>();
                var relogio = Stopwatch.StartNew();
                try
                {
                    await pagina.SetViewportSizeAsync(1366, 900);
                    await pagina.GotoAsync("about:blank");
                    relogio.Restart();
                    await pagina.GotoAsync(endereco + "/" + tela, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 40000 });
                    relogio.Stop();
                    await pagina.WaitForTimeoutAsync(250);
                    if (await pagina.Locator("dialog[open]").CountAsync() > 0)
                    {
                        janela = (await pagina.Locator("dialog[open]").First.InnerTextAsync()).ReplaceLineEndings(" ");
                        await pagina.Locator("dialog[open] .botao-principal").First.ClickAsync(new() { Timeout = 3000 });
                    }
                    medida = await pagina.EvaluateAsync<JsonElement>(Medir);
                    foreach (var l in new[] { 1366, 1280, 390 })
                    {
                        await pagina.SetViewportSizeAsync(l, 800);
                        if (await pagina.EvaluateAsync<bool>("() => document.documentElement.scrollWidth > document.documentElement.clientWidth + 1")) { larguras.Add(l); culpado += l + ": " + await pagina.EvaluateAsync<string>(Culpado) + " "; }
                    }
                    await pagina.SetViewportSizeAsync(1366, 900);
                    if (await pagina.Locator("#botao-ajuda").CountAsync() > 0)
                    {
                        await pagina.Locator("#botao-ajuda").ClickAsync(new() { Timeout = 3000 });
                        await pagina.WaitForTimeoutAsync(300);
                        ajuda = (await pagina.Locator("#ajuda").InnerTextAsync(new() { Timeout = 3000 })).Length;
                    }
                }
                catch (Exception erro) { falha = erro.Message.Split('\n')[0]; }
                total++;
                await arquivo.WriteLineAsync(JsonSerializer.Serialize(new
                {
                    login, tela, final = pagina.Url.Replace(endereco, ""), ms = relogio.ElapsedMilliseconds, falha, janela,
                    erros = erros.Distinct().ToArray(), lentas = lentas.ToArray(), rolaPara = larguras, culpado, ajuda, medida
                }, new JsonSerializerOptions { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping }));
            }
        }
        return total;
    }
}
