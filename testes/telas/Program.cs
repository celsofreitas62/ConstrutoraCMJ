// =============================================================================
//  SistemaCMJ - testes/telas/Program.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 22/11/2026 (fase 4, conversa 04a; sugestão aprovada pelo Celso
//              na 03h: testes automáticos das telas antes de cada publicação)
//  Descrição : Abre o sistema num Edge invisível e confere, tela por tela:
//                1) entrar (login do usuário de teste do LOCAL);
//                2) abrir cada tela do menu e cada ficha: a página carrega,
//                   tem título, não abre janela de erro/recusa, não tem erro
//                   de JavaScript e nenhuma chamada da API responde 500;
//                3) gravar um registro de teste de verdade, pelo caminho do
//                   usuário (usuário "teste.automatico", inativo, só LOCAL):
//                   Gravar -> "Gravar?" -> Confirmar -> "Concluído";
//                1b) aviso "O que há de novo" (Entendi) e versão no topo (04c2);
//                4) desfazer essa gravação pela aba Histórico (04b2, 23/11/2026):
//                   "Desfazer esta operação" -> prévia -> motivo -> "Concluído"
//                   e o nome volta a ser o de antes;
//                5) consultas de CEP e CNPJ (04d2); 6) anexar e excluir um
//                   arquivo de teste na ficha do parceiro (04d2);
//                7) fichas de empresa, conta e centro; escolha com busca e
//                   plano de contas em árvore (04e, só leitura);
//                8) contas a pagar e a receber: contadores, filtro e filtro
//                   salvo (04f2a); 9) ficha do lançamento (04f2b);
//                10) pendências (04f2c2): + Pendência no lançamento de teste,
//                   resolver, reabrir; contador "Com pendência" na lista.
//                11) Movimentação do Parceiro (resumo e filtro pelo contador) e
//                   Parâmetros de uso (prévia do efeito, motivo ao afrouxar uma
//                   regra, volta ao valor de antes) (04f2d).
//                12) baixa e estorno (04g3d): receber 0,10 do lançamento fixo de
//                   teste pela janela de baixa, estornar pela aba Baixas e
//                   marcar a parcela na lista ("Baixar marcadas" abre a janela).
//                13) caixa (04g4d): transferir 0,10 entre as contas de teste e estornar,
//                   extrato do dia, fechar o caixa B com a contagem por cedulas e reabrir.
//                17) tema claro/escuro (04h4): contraste WCAG AA nas telas principais nos dois
//                   temas, impressao sempre clara, preferencia Tema pelo caminho do usuario;
//                18) ajudas (04h4): toda tela tem a sua ajuda e os links das ajudas existem.
//                19) ambiente de teste (P28d): no LOCAL a API diz PRODUCAO e não há faixa;
//                   com a resposta do /api/identidade trocada para TESTE (só no navegador
//                   do teste, o banco não muda), a faixa aparece no alto, fica parada ao
//                   rolar, o topo desce, "[TESTE]" no título, também no login.
//                20) conciliação (04i4d): "Lançar" na linha sem par da Orion abre a ficha
//                   com o histórico (Cancelar, nada gravado), "Lançar pelas regras" com a
//                   contagem, cartão "Regras de classificação" e janela "Nova regra".
//                21) Módulos e telas só do nível 2 (P30).
//                22) índices e reajuste (P33a3): "Informar o mês" com "Ver o número" (nada
//                   gravado), prévia do reajuste com a lista, e a planilha .xlsx baixada
//                   (abas, cabeçalho, linhas) em pastaSaida (config.json) para conferência.
//                23) livro caixa contábil (P33b4): livro, planilha (.xlsx ou .zip), saldo de
//                   abertura de teste (incluir, alterar com Ctrl+S, excluir), entrega MANUAL
//                   (baixar o arquivo entregue e cancelar); EMAIL só com livroTestarEmail.
//                24) código curto das telas (P34); 25) Enter passa de campo (P36);
//                26) projeção das ocorrências na tela inicial (P02e3): lista, calendário,
//                   ficha da ocorrência e volta, caixa "Incluir projeção".
//                27) menu Saídas (P39a): menu, PDF e Excel baixados, janela do e-mail.
//                28) custo por empresa/obra (P39c): Orion nov/2026, analítico, sintético, PDF;
//                   aba por plano (P44a2): posição com a receita acumulada do Access,
//                   grupos, esconder parceiros e PDF da aba.
//                29) notas fiscais recebidas (P44b): Orion nov/2026, total, PDF.
//                30) troca de senha (P44g1): dicas fixas abaixo dos campos e regras da senha
//                   conferidas enquanto digita (sem gravar).
//                31) valor atualizado (P44e): botão na ficha de um lançamento a receber vencido, cálculo,
//                   quadro e PDF (só simulação).
//                32) dica "Obrigatório" (R14): na ficha nova da conta bancária, a dica da Descrição
//                   começa com "Obrigatório." vazia e não traz mais isso depois de preenchida (sem gravar).
//                33) receitas recebidas (R16): nov/2026, todas as empresas, total = soma das linhas,
//                   Excel da tela e "Excel por empresa" (um arquivo por empresa).
//                34) aplicações financeiras (R10): contas, demonstrativo do trimestre, PDF e a janela
//                   do resgate abre com as sugestões (sem gravar).
//              Resultado: uma linha por conferência, "RESULTADO: OK" ou
//              "RESULTADO: FALHAS (n)" no fim; código de saída = falhas.
//              Foto da tela em cada falha em %LOCALAPPDATA%\SistemaCMJ\testes_telas.
//              Pré-requisito: o sistema rodando no notebook (api\rodar.cmd).
//  Uso       : pelo executor (entrada\testar_telas.pedido) ou
//              dotnet run --project testes\telas
// =============================================================================
using System.Diagnostics;
using System.Text.Json;
using Microsoft.Playwright;

var config = JsonDocument.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "config.json"))).RootElement;
var endereco = config.GetProperty("endereco").GetString()!.TrimEnd('/');
var login = config.GetProperty("login").GetString()!;
var senha = config.GetProperty("senha").GetString()!;
var loginGravacao = config.GetProperty("loginGravacao").GetString()!;
var fichas = config.GetProperty("fichasSemMenu").EnumerateArray().Select(e => e.GetString()!).ToList();
var pastaFotos = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "SistemaCMJ", "testes_telas");
Directory.CreateDirectory(pastaFotos);
foreach (var antiga in Directory.GetFiles(pastaFotos, "*.png")) File.Delete(antiga);

// Teste com o ambiente de testes do Sicredi (B8a): pelo CELSO_03_Conferir_Sicredi.cmd ou por saida/homologar_sicredi.pedido. Não abre tela nenhuma.
if (OperatingSystem.IsWindows() && config.TryGetProperty("pastaSaida", out var psh)
    && (args.Contains("homologar-sicredi") || File.Exists(Path.Combine(psh.GetString()!, "homologar_sicredi.pedido"))))
    return await HomologacaoSicredi.RodarAsync(Path.GetFullPath(Path.Combine(psh.GetString()!, "..", "..", "..", "API_Sicredi")));

var falhas = 0;
var total = 0;
void Linha(bool ok, string oque, string detalhe = "")
{
    total++;
    if (!ok) falhas++;
    Console.WriteLine((ok ? "OK    " : "FALHA ") + oque + (detalhe.Length > 0 ? "  -> " + detalhe : ""));
}

Console.WriteLine("SistemaCMJ - testes automaticos das telas (v1.0)");
Console.WriteLine("Endereco: " + endereco + "   usuario: " + login + "   inicio: " + DateTime.Now.ToString("dd/MM/yyyy HH:mm:ss"));
Console.WriteLine(new string('=', 70));

using var playwright = await Playwright.CreateAsync();
await using var navegador = await playwright.Chromium.LaunchAsync(new() { Channel = "msedge", Headless = true });
// Varredura das telas (PF3 e PF4): com testes/telas/saida/varredura.pedido, só ela. Resultado PARCIAL.
if (config.TryGetProperty("pastaSaida", out var psv) && File.Exists(Path.Combine(psv.GetString()!, "varredura.pedido")))
{
    var extras = File.ReadAllLines(Path.Combine(psv.GetString()!, "varredura.pedido")).Select(l => l.Trim()).Where(l => l.Length > 0).ToArray();
    Console.WriteLine("Varredura: " + await Varredura.RodarAsync(navegador, endereco, senha, extras, Path.Combine(psv.GetString()!, "varredura.jsonl")) + " telas em saida/varredura.jsonl");
    Console.WriteLine("RESULTADO: PARCIAL (so a varredura)");
    return 2;
}
var contexto = await navegador.NewContextAsync(new() { IgnoreHTTPSErrors = true, Locale = "pt-BR", ViewportSize = new() { Width = 1366, Height = 900 } });
var pagina = await contexto.NewPageAsync();

// Erros colhidos durante cada tela
var errosJs = new List<string>();
var errosApi = new List<string>();
pagina.Console += (_, m) => { if (m.Type == "error") errosJs.Add(m.Text); };
pagina.PageError += (_, e) => errosJs.Add(e);
pagina.Response += (_, r) => { if (r.Status >= 500 && r.Url.Contains("/api/")) errosApi.Add(r.Status + " " + new Uri(r.Url).AbsolutePath); };

async Task Foto(string nome)
{
    // as da ultima secao vao para pastaSaida, para conferir sem copiar
    var pasta = (nome.Contains("sicredi") || nome.Contains("rotinas") || nome.Contains("imoveis")) && config.TryGetProperty("pastaSaida", out var ps0) ? ps0.GetString()! : pastaFotos;
    var arquivo = Path.Combine(pasta, string.Concat(nome.Select(c => char.IsLetterOrDigit(c) ? c : '_')) + ".png");
    try { await pagina.ScreenshotAsync(new() { Path = arquivo, FullPage = true }); Console.WriteLine("       foto: " + arquivo); } catch { }
}

/// <summary>Janela de mensagem aberta (dialog.janela): título e texto, ou null.</summary>
async Task<(string Titulo, string Texto)?> JanelaAberta()
{
    var janela = pagina.Locator("dialog.janela");
    if (await janela.CountAsync() == 0) return null;
    return ((await janela.Locator("h2").First.InnerTextAsync()).Trim(), (await janela.Locator(".janela-texto").First.InnerTextAsync()).Trim());
}

async Task<JsonElement> Api(string caminho) =>
    await pagina.EvaluateAsync<JsonElement>("async (u) => (await fetch(u, { headers: { 'X-CMJ': '1' }, credentials: 'same-origin' })).json()", caminho);

// ---------------------------------------------------------------- 0) Desenho do recibo (P29b, 22/12/2026): amostras sem banco
try
{
    var pastaRecibo = config.TryGetProperty("pastaSaida", out var psr) ? psr.GetString()! : pastaFotos;
    var logoRecibo = Path.GetFullPath(Path.Combine(pastaRecibo, "..", "..", "..", "docs", "identidade", "logo_horizontal.png"));
    Linha(true, "desenho do recibo: " + ReciboAmostras.Gerar(pastaRecibo, File.Exists(logoRecibo) ? logoRecibo : null).Count + " amostras em PDF");
}
catch (Exception erro) { Linha(false, "desenho do recibo", erro.Message.Split('\n')[0]); }
try // desenho do boleto (B2a e B2b, 22/12/2026)
{
    var pastaBoleto = config.TryGetProperty("pastaSaida", out var psb) ? psb.GetString()! : pastaFotos;
    var logoBoleto = Path.GetFullPath(Path.Combine(pastaBoleto, "..", "..", "..", "docs", "identidade", "logo_horizontal.png"));
    Linha(true, "desenho do boleto: " + BoletoAmostras.Gerar(pastaBoleto, File.Exists(logoBoleto) ? logoBoleto : null).Count + " amostras em PDF");
}
catch (Exception erro) { Linha(false, "desenho do boleto", erro.Message.Split('\n')[0]); }
try // credenciais do Sicredi (B7b1, 23/12/2026): pasta temporaria, nada de verdade
{
    if (OperatingSystem.IsWindows()) Linha(true, "credenciais do Sicredi (B7b1): " + CofreTestes.Rodar() + " conferencias do cofre e do menu");
}
catch (Exception erro) { Linha(false, "credenciais do Sicredi (B7b1)", erro.GetType().Name + ": " + erro.Message.Split('\n')[0]); }
try // login na API do Sicredi e simulador (B7b2, 23/12/2026): nada sai do computador
{
    Linha(true, "login e boleto do Sicredi (B7b2, B7c1): " + await SicrediTestes.RodarAsync() + " conferencias com o simulador");
}
catch (Exception erro) { Linha(false, "login e boleto do Sicredi (B7b2, B7c1)", erro.GetType().Name + ": " + erro.Message.Split('\n')[0]); }
// Modo rapido (B7b1): com testes/telas/saida/so_desenhos.pedido, para aqui. Resultado PARCIAL: o publicar.ps1 nao aceita.
if (config.TryGetProperty("pastaSaida", out var psp) && File.Exists(Path.Combine(psp.GetString()!, "so_desenhos.pedido")))
{
    Console.WriteLine("RESULTADO: PARCIAL (so as conferencias sem tela)");
    return 2;
}

// ---------------------------------------------------------------- 1) Entrar
var relogio = Stopwatch.StartNew();
try
{
    await pagina.GotoAsync(endereco + "/login.html");
    await pagina.Locator("input[type=text]").First.FillAsync(login);
    await pagina.Locator("input[type=password]").First.FillAsync(senha);
    await pagina.Locator("input[type=password]").First.PressAsync("Enter");
    await pagina.WaitForURLAsync(u => !u.Contains("/login.html"), new() { Timeout = 15000 });
    Linha(!pagina.Url.Contains("trocar-senha"), "entrar no sistema", pagina.Url.Contains("trocar-senha") ? "o usuario de teste pediu troca de senha (rode sql/local/04a_Usuario_Teste_Telas_LOCAL.sql)" : "");
}
catch (Exception erro)
{
    Linha(false, "entrar no sistema", "o sistema esta rodando (api\\rodar.cmd)? " + erro.Message.Split('\n')[0]);
    await Foto("login");
    Console.WriteLine(new string('=', 70));
    Console.WriteLine("RESULTADO: FALHAS (" + falhas + ")");
    return falhas;
}

// Modo rapido da ultima secao (B7f): com testes/telas/saida/so_ultima.pedido, entra e pula para a secao nova, no fim. Tambem PARCIAL.
var soUltima = config.TryGetProperty("pastaSaida", out var psu) && File.Exists(Path.Combine(psu.GetString()!, "so_ultima.pedido"));
if (soUltima) goto UltimaSecao;

// ---------------------------------------------------------------- 1b) "O que há de novo" e versão no topo (04c2, 25/11/2026)
// Depois de uma versão nova o aviso aparece uma vez: confere o conteúdo e clica em Entendi
// (fica marcado no banco; nas rodadas seguintes não aparece mais, e tudo bem).
try
{
    var aviso = pagina.Locator("dialog.janela-novidades");
    try { await aviso.WaitForAsync(new() { Timeout = 4000 }); } catch (TimeoutException) { }
    if (await aviso.CountAsync() > 0)
    {
        var titulo = (await aviso.Locator("h2").First.InnerTextAsync()).Trim();
        var itens = await aviso.Locator("li").CountAsync();
        await aviso.Locator(".botao-principal").ClickAsync();
        await aviso.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
        Linha(titulo == "O que há de novo" && itens > 0, "aviso O que ha de novo (Entendi)", titulo + ", " + itens + " itens");
    }
    else Linha(true, "aviso O que ha de novo", "nenhuma novidade pendente para o usuario de teste");
    var versao = (await pagina.Locator("a.topo-versao").First.InnerTextAsync(new() { Timeout = 5000 })).Trim();
    Linha(versao.StartsWith("v"), "versao no topo (atalho para Versoes)", versao);
}
catch (Exception erro)
{
    Linha(false, "aviso O que ha de novo / versao no topo", erro.Message.Split('\n')[0]);
    await Foto("novidades");
}

// ---------------------------------------------------------------- 2) Abrir cada tela
var menu = await Api("/api/menu");
var telas = new List<string>();
if (menu.GetProperty("sucesso").GetBoolean())
    foreach (var item in menu.GetProperty("dados").EnumerateArray())
        if (item.GetProperty("TIPO").GetString() == "TELA" && item.TryGetProperty("CAMINHO", out var c) && c.GetString() is { Length: > 0 } caminho)
            telas.Add(caminho); // tela sem página nem aparece no menu (SoTelasProntas)
Linha(telas.Count > 0, "menu carregado", telas.Count + " telas");
foreach (var ficha in fichas) if (!telas.Contains(ficha)) telas.Add(ficha);

foreach (var tela in telas)
{
    errosJs.Clear();
    errosApi.Clear();
    relogio.Restart();
    var motivo = "";
    try
    {
        await pagina.GotoAsync(endereco + "/" + tela, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.WaitForTimeoutAsync(300);
        if (await JanelaAberta() is { } j) motivo = "janela \"" + j.Titulo + "\": " + j.Texto;
        else if (!pagina.Url.EndsWith(tela, StringComparison.OrdinalIgnoreCase) && !pagina.Url.Contains("/" + tela + "?")) motivo = "foi parar em " + pagina.Url;
        else if ((await pagina.Locator("h1").CountAsync()) == 0 || (await pagina.Locator("h1").First.InnerTextAsync()).Trim().Length == 0) motivo = "pagina sem titulo (h1)";
        if (motivo.Length == 0 && errosJs.Count > 0) motivo = "erro de JavaScript: " + errosJs[0];
        if (motivo.Length == 0 && errosApi.Count > 0) motivo = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo = erro.Message.Split('\n')[0]; }
    Linha(motivo.Length == 0, "abrir " + tela + " (" + relogio.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo);
    if (motivo.Length > 0) await Foto(tela);
    if (await JanelaAberta() is not null) await pagina.Locator("dialog.janela .botao-principal").First.ClickAsync();
}

// ---------------------------------------------------------------- 3) Gravar um registro de teste
errosJs.Clear();
errosApi.Clear();
relogio.Restart();
var motivoGravar = "";
var nomeAntes = "";
var idTeste = 0;
try
{
    var busca = await Api("/api/sis/usuarios?busca=" + Uri.EscapeDataString(loginGravacao) + "&situacao=TODOS");
    var idExistente = busca.GetProperty("dados").EnumerateArray()
        .Where(u => u.GetProperty("LOGIN").GetString() == loginGravacao).Select(u => u.GetProperty("ID_USUARIO").GetInt32()).FirstOrDefault();
    await pagina.GotoAsync(endereco + "/sis/usuario.html" + (idExistente > 0 ? "?id=" + idExistente : ""), new() { WaitUntil = WaitUntilState.NetworkIdle });
    if (idExistente == 0) await pagina.Locator("#login").FillAsync(loginGravacao);
    idTeste = idExistente;
    nomeAntes = (await pagina.Locator("#nome").InputValueAsync()).Trim();
    var nome = "Teste automatico das telas " + DateTime.Now.ToString("dd/MM/yyyy HH:mm:ss");
    await pagina.Locator("#nome").FillAsync(nome);
    await pagina.Locator("#perfil").SelectOptionAsync(new SelectOptionValue { Label = "Consulta" });
    await pagina.Locator("#ativo").SetCheckedAsync(false);
    await pagina.Locator("#botao-gravar").ClickAsync();
    await pagina.Locator("dialog.janela").WaitForAsync(new() { Timeout = 5000 });
    var pergunta = await JanelaAberta();
    if (pergunta?.Titulo != "Gravar?") motivoGravar = "esperava a janela \"Gravar?\", veio " + (pergunta?.Titulo ?? "nada");
    else
    {
        await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
        await pagina.WaitForFunctionAsync("() => { const h = document.querySelector('dialog.janela h2'); return h && h.textContent !== 'Gravar?'; }", null, new() { Timeout = 15000 });
        var resposta = await JanelaAberta();
        if (resposta?.Titulo != "Concluído") motivoGravar = "janela \"" + resposta?.Titulo + "\": " + resposta?.Texto;
        else
        {
            await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            var gravado = (await pagina.Locator("#nome").InputValueAsync()).Trim();
            if (gravado != nome) motivoGravar = "depois de gravar, o nome na ficha e \"" + gravado + "\"";
        }
    }
    if (motivoGravar.Length == 0 && errosJs.Count > 0) motivoGravar = "erro de JavaScript: " + errosJs[0];
    if (motivoGravar.Length == 0 && errosApi.Count > 0) motivoGravar = "API respondeu " + errosApi[0];
}
catch (Exception erro) { motivoGravar = erro.Message.Split('\n')[0]; }
Linha(motivoGravar.Length == 0, "gravar usuario de teste " + loginGravacao + " (" + relogio.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivoGravar);
if (motivoGravar.Length > 0) await Foto("gravar");

// ---------------------------------------------------------------- 4) Desfazer pela aba Histórico
if (motivoGravar.Length == 0 && idTeste > 0)
{
    errosJs.Clear();
    errosApi.Clear();
    relogio.Restart();
    var motivoDesfazer = "";
    try
    {
        await pagina.Locator("#aba-historico").ClickAsync();
        var botaoDesfazer = pagina.Locator("#historico tr.linha-grupo").First.Locator("button", new() { HasText = "Desfazer esta operação" });
        await botaoDesfazer.WaitForAsync(new() { Timeout = 10000 });
        await botaoDesfazer.ClickAsync();
        await pagina.Locator("dialog.janela textarea").WaitForAsync(new() { Timeout = 10000 });
        await pagina.Locator("dialog.janela textarea").FillAsync("teste automatico das telas");
        await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
        await pagina.WaitForFunctionAsync("() => { const h = document.querySelector('dialog.janela h2'); return h && (h.textContent === 'Concluído' || h.textContent === 'Atenção' || h.textContent === 'Erro'); }", null, new() { Timeout = 15000 });
        var resposta = await JanelaAberta();
        if (resposta?.Titulo != "Concluído") motivoDesfazer = "janela \"" + resposta?.Titulo + "\": " + resposta?.Texto;
        else
        {
            await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            await pagina.WaitForTimeoutAsync(500);
            var voltou = (await pagina.Locator("#nome").InputValueAsync()).Trim();
            if (voltou != nomeAntes) motivoDesfazer = "depois de desfazer, o nome e \"" + voltou + "\" (esperado \"" + nomeAntes + "\")";
        }
        if (motivoDesfazer.Length == 0 && errosJs.Count > 0) motivoDesfazer = "erro de JavaScript: " + errosJs[0];
        if (motivoDesfazer.Length == 0 && errosApi.Count > 0) motivoDesfazer = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivoDesfazer = erro.Message.Split('\n')[0]; }
    Linha(motivoDesfazer.Length == 0, "desfazer a gravacao pela aba Historico (" + relogio.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivoDesfazer);
    if (motivoDesfazer.Length > 0) await Foto("desfazer");
}

// ---------------------------------------------------------------- 5) Consultas de CEP e CNPJ (04d2, 25/11/2026)
// Dependem da internet: falha de comunicação com o serviço aparece como aviso (ATENCAO), não como erro da tela.
foreach (var (rota, oque) in new[] { ("/api/cad/consulta/cep/37701000", "consulta de CEP 37701-000"), ("/api/cad/consulta/cnpj/25686528000197", "consulta de CNPJ da CMJ") })
{
    try
    {
        var r = await Api(rota);
        var ok = r.GetProperty("sucesso").GetBoolean();
        Linha(ok, oque, ok ? "" : r.GetProperty("mensagem").GetString() ?? "");
    }
    catch (Exception erro) { Linha(false, oque, erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 6) Anexar e excluir um arquivo de teste (04d2, 25/11/2026)
// No primeiro parceiro ativo da lista: + Anexar arquivo -> tipo Outro -> arquivo .txt -> Anexar -> "Concluído";
// depois Excluir (motivo) -> "Concluído". O arquivo fica guardado como excluído (não atrapalha).
{
    errosJs.Clear();
    errosApi.Clear();
    relogio.Restart();
    var motivoAnexo = "";
    try
    {
        var lista = await Api("/api/cad/pessoas?situacao=ATIVOS");
        var idParceiro = lista.GetProperty("dados").EnumerateArray().Select(p => p.GetProperty("ID_PESSOA").GetInt32()).FirstOrDefault();
        if (idParceiro == 0) motivoAnexo = "nenhum parceiro ativo para anexar";
        else
        {
            await pagina.GotoAsync(endereco + "/cad/pessoa.html?id=" + idParceiro + "#anexos", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            var anexar = pagina.Locator("#anexos button", new() { HasText = "+ Anexar arquivo" });
            await anexar.WaitForAsync(new() { Timeout = 10000 });
            await anexar.ClickAsync();
            var janela = pagina.Locator("dialog.janela");
            await janela.Locator("select").WaitForAsync(new() { Timeout = 10000 });
            await janela.Locator("select").SelectOptionAsync("OUTRO");
            var nomeArquivo = "teste-automatico-" + DateTime.Now.ToString("yyyyMMddHHmmss") + ".txt";
            await janela.Locator("input[type=file]").SetInputFilesAsync(new FilePayload { Name = nomeArquivo, MimeType = "text/plain", Buffer = System.Text.Encoding.UTF8.GetBytes("Teste automatico das telas " + Guid.NewGuid()) });
            await janela.Locator(".botao-principal").ClickAsync();
            await pagina.WaitForFunctionAsync("() => { const h = document.querySelector('dialog.janela h2'); return (h && h.textContent === 'Concluído') || [...document.querySelectorAll('dialog.janela .aviso-revisar')].some(a => !a.hidden); }", null, new() { Timeout = 20000 });
            var resposta = await JanelaAberta();
            if (resposta?.Titulo != "Concluído") motivoAnexo = "anexar: " + (await janela.Locator(".aviso-revisar").First.InnerTextAsync()).Trim();
            else
            {
                await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
                var linha = pagina.Locator("#anexos tr", new() { HasText = nomeArquivo });
                await linha.WaitForAsync(new() { Timeout = 10000 });
                await linha.Locator("button", new() { HasText = "Excluir" }).ClickAsync();
                await pagina.Locator("dialog.janela input").FillAsync("teste automatico das telas");
                await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
                await pagina.WaitForFunctionAsync("() => { const h = document.querySelector('dialog.janela h2'); return h && (h.textContent === 'Concluído' || h.textContent === 'Atenção' || h.textContent === 'Erro'); }", null, new() { Timeout = 15000 });
                var r2 = await JanelaAberta();
                if (r2?.Titulo != "Concluído") motivoAnexo = "excluir: janela \"" + r2?.Titulo + "\": " + r2?.Texto;
                else await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
            }
        }
        if (motivoAnexo.Length == 0 && errosJs.Count > 0) motivoAnexo = "erro de JavaScript: " + errosJs[0];
        if (motivoAnexo.Length == 0 && errosApi.Count > 0) motivoAnexo = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivoAnexo = erro.Message.Split('\n')[0]; }
    Linha(motivoAnexo.Length == 0, "anexar e excluir arquivo de teste na ficha do parceiro (" + relogio.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivoAnexo);
    if (motivoAnexo.Length > 0) await Foto("anexos");
}

// ---------------------------------------------------------------- 7) Escolha com busca e plano de contas (04e, 25/11/2026)
// Só leitura: na ficha do primeiro parceiro ativo, digita no centro de custo padrão e confere que a lista
// aparece e que escolher preenche o campo (sai sem gravar); no plano de contas, busca, abre e escolhe uma conta.
// Também abre a ficha da primeira empresa, conta bancária e centro de custo pelo id.
{
    errosJs.Clear();
    errosApi.Clear();
    relogio.Restart();
    var motivo7 = "";
    try
    {
        foreach (var (lista, coluna, ficha) in new[] { ("/api/cad/empresas", "ID_EMPRESA", "cad/empresa.html"), ("/api/banco/contas", "ID_CONTA", "banco/conta.html"), ("/api/cad/centros-custo", "ID_CENTRO_CUSTO", "cad/centro-custo.html") })
        {
            var r = await Api(lista);
            var id = r.GetProperty("dados").EnumerateArray().Select(x => x.GetProperty(coluna).GetInt32()).FirstOrDefault();
            if (id == 0) continue;
            await pagina.GotoAsync(endereco + "/" + ficha + "?id=" + id, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            if (await JanelaAberta() is { } j) { motivo7 = ficha + "?id=" + id + ": janela \"" + j.Titulo + "\": " + j.Texto; break; }
            if ((await pagina.Locator("#titulo").InnerTextAsync()).Trim().StartsWith("Nov")) { motivo7 = ficha + "?id=" + id + " abriu como ficha nova"; break; }
        }
        if (motivo7.Length == 0)
        {
            var parceiros = await Api("/api/cad/pessoas?situacao=ATIVOS");
            var idParceiro = parceiros.GetProperty("dados").EnumerateArray().Select(p => p.GetProperty("ID_PESSOA").GetInt32()).FirstOrDefault();
            await pagina.GotoAsync(endereco + "/cad/pessoa.html?id=" + idParceiro, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            var campo = pagina.Locator("#seletor-centro input.seletor-campo");
            await campo.ClickAsync();
            await campo.FillAsync("a");
            var opcao = pagina.Locator("#seletor-centro .seletor-opcao").First;
            await opcao.WaitForAsync(new() { Timeout = 10000 });
            var texto = (await opcao.Locator(".seletor-descricao").InnerTextAsync()).Trim();
            await opcao.DispatchEventAsync("mousedown");
            if ((await campo.InputValueAsync()).Trim() != texto) motivo7 = "escolher na lista nao preencheu o centro de custo";
            await pagina.Locator("#botao-cancelar").ClickAsync();
            if (await JanelaAberta() is not null) await pagina.Locator("dialog.janela .botao-principal").First.ClickAsync(); // descartar
        }
        if (motivo7.Length == 0)
        {
            await pagina.GotoAsync(endereco + "/cad/plano-contas.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#abrir-tudo").ClickAsync();
            var conta = pagina.Locator("#arvore .plano-n3").First;
            await conta.WaitForAsync(new() { Timeout = 10000 });
            var codigo = (await conta.Locator(".plano-codigo").InnerTextAsync()).Trim();
            await pagina.Locator("#busca").FillAsync(codigo);
            await pagina.WaitForTimeoutAsync(500);
            await pagina.Locator("#arvore .plano-n3").First.ClickAsync();
            var titulo = (await pagina.Locator("#ficha-titulo").InnerTextAsync()).Trim();
            if (!titulo.StartsWith(codigo)) motivo7 = "plano: a ficha mostrou \"" + titulo + "\" em vez da conta " + codigo;
        }
        if (motivo7.Length == 0 && errosJs.Count > 0) motivo7 = "erro de JavaScript: " + errosJs[0];
        if (motivo7.Length == 0 && errosApi.Count > 0) motivo7 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo7 = erro.Message.Split('\n')[0]; }
    Linha(motivo7.Length == 0, "fichas de empresa, conta e centro; escolha com busca; plano de contas (" + relogio.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo7);
    if (motivo7.Length > 0) await Foto("cadastros_base");
}

// ---------------------------------------------------------------- 8) Contas a pagar e a receber (04f2a, 25/11/2026)
// Nas duas telas: contadores carregados; clicar em "Vencidas" marca a situação; salvar um filtro de
// teste (nome "teste automatico", sem abrir com ele), escolher, conferir que voltou, e apagar.
{
    errosJs.Clear();
    errosApi.Clear();
    relogio.Restart();
    var motivo8 = "";
    try
    {
        foreach (var tipo in new[] { "P", "R" })
        {
            await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=" + tipo, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            if (await JanelaAberta() is { } j) { motivo8 = tipo + ": janela \"" + j.Titulo + "\": " + j.Texto; break; }
            if ((await pagina.Locator("#valor-aberto").InnerTextAsync()).Trim() == "–") { motivo8 = tipo + ": contadores nao carregaram"; break; }
            await pagina.Locator(".contador-vencidas").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            if (await pagina.Locator("#situacao").InputValueAsync() != "VENCIDA") { motivo8 = tipo + ": clicar em Vencidas nao filtrou"; break; }
            await pagina.Locator("#botao-salvar-filtro").ClickAsync();
            await pagina.Locator("dialog.janela input").First.FillAsync("teste automatico");
            await pagina.Locator("dialog.janela .botao-principal").First.ClickAsync();
            await pagina.Locator("dialog.janela .botao:not(.botao-principal)").First.ClickAsync(); // nao abrir com ele
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            if (await JanelaAberta() is { } j2) { motivo8 = tipo + ": salvar filtro abriu \"" + j2.Titulo + "\": " + j2.Texto; break; }
            await pagina.Locator("#botao-limpar").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            var opcaoSalva = pagina.Locator("#filtro-salvo option", new() { HasText = "teste automatico" });
            await opcaoSalva.WaitForAsync(new() { State = WaitForSelectorState.Attached, Timeout = 10000 });
            var opcao = await opcaoSalva.GetAttributeAsync("value");
            if (string.IsNullOrEmpty(opcao)) { motivo8 = tipo + ": filtro salvo nao apareceu em Meus filtros"; break; }
            await pagina.Locator("#filtro-salvo").SelectOptionAsync(opcao);
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            if (await pagina.Locator("#situacao").InputValueAsync() != "VENCIDA") { motivo8 = tipo + ": aplicar o filtro salvo nao voltou a situacao"; break; }
            await pagina.Locator("#botao-apagar-filtro").ClickAsync();
            await pagina.Locator("dialog.janela .botao-principal").First.ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            try { await pagina.Locator("#filtro-salvo option", new() { HasText = "teste automatico" }).WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 }); }
            catch (TimeoutException) { motivo8 = tipo + ": filtro nao foi apagado"; break; }
            await pagina.Locator("#botao-limpar").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        }
        if (motivo8.Length == 0 && errosJs.Count > 0) motivo8 = "erro de JavaScript: " + errosJs[0];
        if (motivo8.Length == 0 && errosApi.Count > 0) motivo8 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo8 = erro.Message.Split('\n')[0]; }
    Linha(motivo8.Length == 0, "contas a pagar e a receber: contadores, filtro pela situacao, filtro salvo (" + relogio.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo8);
    if (motivo8.Length > 0) await Foto("fin_lancamentos");
}

// ---------------------------------------------------------------- 9) Ficha do lançamento (04f2b, 26/11/2026)
// Contas a pagar: incluir um lançamento de teste pelo caminho do usuário (escolhas com busca, gerar
// 2 parcelas, Gravar? > janela de avisos do P17, se vier: marca "Estou ciente", NÃO marca o parceiro >
// Concluído), conferir a ficha gravada, abrir Copiar e descartar, e excluir o lançamento (lixeira).
{
    errosJs.Clear();
    errosApi.Clear();
    relogio.Restart();
    var motivo9 = "";
    var avisos9 = 0;
    try
    {
        async Task Escolher(string seletor, bool pularEncerrado = false)
        {
            var campo = pagina.Locator(seletor + " input.seletor-campo");
            if ((await campo.InputValueAsync()).Trim().Length > 0) return;
            await campo.ClickAsync();
            await campo.FillAsync("a");
            var opcoes = pagina.Locator(seletor + " .seletor-opcao");
            await opcoes.First.WaitForAsync(new() { Timeout = 10000 });
            var qtd = await opcoes.CountAsync();
            for (var i = 0; i < qtd; i++)
            {
                var comp = opcoes.Nth(i).Locator(".seletor-complemento");
                var complemento = await comp.CountAsync() > 0 ? await comp.InnerTextAsync() : "";
                if (pularEncerrado && complemento.Contains("encerrado")) continue;
                await opcoes.Nth(i).DispatchEventAsync("mousedown");
                return;
            }
            throw new Exception("nenhuma opcao valida em " + seletor);
        }
        await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=P", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (await JanelaAberta() is { } j0) motivo9 = "abrir: janela \"" + j0.Titulo + "\": " + j0.Texto;
        if (motivo9.Length == 0)
        {
            await Escolher("#seletor-pessoa");
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            await pagina.WaitForTimeoutAsync(500);
            await Escolher("#seletor-centro", pularEncerrado: true);
            await Escolher("#seletor-plano");
            var historico = "Teste automatico das telas " + DateTime.Now.ToString("dd/MM/yyyy HH:mm:ss");
            await pagina.Locator("#historico").FillAsync(historico);
            await pagina.Locator("#valorTotal").FillAsync("1,01");
            await pagina.Locator("#valorTotal").DispatchEventAsync("change");
            await pagina.Locator("#qtdParcelas").FillAsync("2");
            await pagina.Locator("#primeiroVencimento").FillAsync(DateTime.Today.AddDays(30).ToString("yyyy-MM-dd"));
            await pagina.Locator("#botao-gerar").ClickAsync();
            if (await JanelaAberta() is { } jg) motivo9 = "gerar parcelas: janela \"" + jg.Titulo + "\": " + jg.Texto;
            else if (await pagina.Locator("#linhas-parcelas tr").CountAsync() != 2) motivo9 = "gerar parcelas nao montou 2 parcelas";
            else if ((await pagina.Locator("#soma-parcelas").InnerTextAsync()).Trim() != "1,01") motivo9 = "soma das parcelas diferente de 1,01";
        }
        if (motivo9.Length == 0)
        {
            await pagina.Locator("#botao-gravar").ClickAsync();
            await pagina.Locator("dialog.janela").WaitForAsync(new() { Timeout = 5000 });
            if ((await JanelaAberta())?.Titulo != "Gravar?") motivo9 = "esperava a janela \"Gravar?\"";
            else
            {
                await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
                await pagina.WaitForFunctionAsync("() => { const h = document.querySelector('dialog.janela h2'); return h && h.textContent !== 'Gravar?'; }", null, new() { Timeout = 15000 });
                var janelaAvisos = pagina.Locator("dialog.janela-avisos");
                if (await janelaAvisos.CountAsync() > 0)
                {
                    var titulo = (await janelaAvisos.Locator("h2").InnerTextAsync()).Trim();
                    if (titulo == "Não dá para gravar") motivo9 = "bloqueio: " + (await janelaAvisos.Locator(".lista-avisos").InnerTextAsync()).Replace("\n", " | ");
                    else
                    {
                        var marcas = janelaAvisos.Locator(".aviso-aviso input[type=checkbox]");
                        var n = await marcas.CountAsync();
                        for (var i = 0; i < n; i++)
                        {
                            var rotulo = (await marcas.Nth(i).Locator("xpath=..").InnerTextAsync()).Trim();
                            await marcas.Nth(i).SetCheckedAsync(rotulo == "Estou ciente"); // nao marca o tipo do parceiro
                            if (rotulo == "Estou ciente") avisos9++;
                        }
                        if (await janelaAvisos.Locator("textarea").CountAsync() > 0) await janelaAvisos.Locator("textarea").FillAsync("Teste automatico das telas");
                        await janelaAvisos.Locator(".botao-principal").ClickAsync();
                        await pagina.WaitForFunctionAsync("() => { const h = document.querySelector('dialog.janela h2'); return h && h.textContent === 'Concluído'; }", null, new() { Timeout = 15000 });
                    }
                }
                if (motivo9.Length == 0)
                {
                    var r = await JanelaAberta();
                    if (r?.Titulo != "Concluído") motivo9 = "janela \"" + r?.Titulo + "\": " + r?.Texto;
                    else
                    {
                        await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
                        await pagina.WaitForURLAsync(new System.Text.RegularExpressions.Regex("id=\\d+"), new() { Timeout = 15000 });
                        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                        if (!(await pagina.Locator("#titulo").InnerTextAsync()).Contains("nº")) motivo9 = "depois de gravar, a ficha nao abriu o lancamento";
                        else if (await pagina.Locator("#linhas-parcelas tr").CountAsync() != 2) motivo9 = "depois de gravar, a ficha nao tem 2 parcelas";
                    }
                }
            }
        }
        var url9 = pagina.Url;
        if (motivo9.Length == 0)
        {
            await pagina.Locator("#botao-copiar").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            if (!(await pagina.Locator("#titulo").InnerTextAsync()).Contains("cópia")) motivo9 = "Copiar nao abriu a copia";
            else
            {
                await pagina.Locator("#botao-voltar").ClickAsync();
                if (await JanelaAberta() is not null) await pagina.Locator("dialog.janela .botao-principal").First.ClickAsync(); // descartar
                await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            }
        }
        // ------------------------------------------------------------ 10) Pendências (04f2c2, 26/11/2026)
        // No lançamento de teste: quadro aparece, "+ Pendência" (1º tipo da lista, previsão "+7 dias") >
        // Incluir > item manual aparece > Resolver (nota) > vai para "Resolvidas" > Reabrir > volta a aberta.
        // Na lista: clicar em "Com pendência" filtra por pendência e passa para "por lançamento".
        if (motivo9.Length == 0)
        {
            var relogio10 = Stopwatch.StartNew();
            var motivo10 = "";
            try
            {
                await pagina.GotoAsync(url9, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                var quadro = pagina.Locator("#quadro-pendencias");
                if (!await quadro.IsVisibleAsync()) motivo10 = "o quadro de Pendencias nao apareceu na ficha";
                else if (!await quadro.Locator(".quadro-pendencias-topo .botao").IsVisibleAsync()) motivo10 = "botao + Pendencia nao apareceu (acao PENDENCIA?)";
                if (motivo10.Length == 0)
                {
                    var manuaisAntes = await quadro.Locator(".pendencia-item:not(.resolvida) .pendencia-origem", new() { HasText = "Manual" }).CountAsync();
                    await quadro.Locator(".quadro-pendencias-topo .botao").ClickAsync();
                    var janela = pagina.Locator("dialog.janela-larga");
                    await janela.WaitForAsync(new() { Timeout = 10000 });
                    await janela.Locator("select").First.SelectOptionAsync(new SelectOptionValue { Index = 1 });
                    await janela.Locator(".atalhos-data-botoes .botao", new() { HasText = "+7 dias" }).ClickAsync();
                    await janela.Locator("textarea").FillAsync("Teste automatico das telas");
                    await janela.Locator(".botao-principal").ClickAsync();
                    await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                    if (await JanelaAberta() is { } jp) motivo10 = "incluir: janela \"" + jp.Titulo + "\": " + jp.Texto;
                    else
                    {
                        var abertas = quadro.Locator(".pendencia-item:not(.resolvida)", new() { HasText = "Teste automatico das telas" });
                        await abertas.First.WaitForAsync(new() { Timeout = 10000 });
                        if (await quadro.Locator(".pendencia-item:not(.resolvida) .pendencia-origem", new() { HasText = "Manual" }).CountAsync() != manuaisAntes + 1) motivo10 = "a pendencia incluida nao apareceu no quadro";
                    }
                }
                if (motivo10.Length == 0)
                {
                    var item = quadro.Locator(".pendencia-item:not(.resolvida)", new() { HasText = "Teste automatico das telas" }).First;
                    await item.Locator(".botao", new() { HasText = "Resolver" }).ClickAsync();
                    await pagina.Locator("dialog.janela textarea").FillAsync("Resolvida pelo teste automatico");
                    await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
                    await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                    if (await JanelaAberta() is { } jr) motivo10 = "resolver: janela \"" + jr.Titulo + "\": " + jr.Texto;
                    else
                    {
                        var resolvida = quadro.Locator(".pendencias-resolvidas .pendencia-item", new() { HasText = "Teste automatico das telas" }).First;
                        await quadro.Locator(".pendencias-resolvidas summary").ClickAsync();
                        await resolvida.WaitForAsync(new() { Timeout = 10000 });
                        await resolvida.Locator(".botao", new() { HasText = "Reabrir" }).ClickAsync();
                        await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
                        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                        if (await JanelaAberta() is { } jb) motivo10 = "reabrir: janela \"" + jb.Titulo + "\": " + jb.Texto;
                        else
                        {
                            try { await quadro.Locator(".pendencia-item:not(.resolvida)", new() { HasText = "Teste automatico das telas" }).First.WaitForAsync(new() { Timeout = 10000 }); }
                            catch (TimeoutException) { motivo10 = "depois de reabrir, a pendencia nao voltou para aberta"; }
                        }
                    }
                }
                if (motivo10.Length == 0)
                {
                    await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=P", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 60000 });
                    if ((await pagina.Locator("#qtd-pendencia").InnerTextAsync()).Trim() is "–" or "0") motivo10 = "contador Com pendencia nao carregou (ou zero com a pendencia de teste aberta)";
                    else
                    {
                        await pagina.Locator(".contador-pendencia").ClickAsync();
                        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                        if (await pagina.Locator("#pendencia").InputValueAsync() != "COM" || await pagina.Locator("#visao").InputValueAsync() != "LANCAMENTO")
                            motivo10 = "clicar em Com pendencia nao filtrou";
                        else if (await pagina.Locator("#linhas .etiqueta-pendencia").CountAsync() == 0) motivo10 = "lista filtrada sem etiqueta de pendencia";
                        await pagina.Locator("#botao-limpar").ClickAsync();
                        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                    }
                }
                if (motivo10.Length == 0 && errosJs.Count > 0) motivo10 = "erro de JavaScript: " + errosJs[0];
                if (motivo10.Length == 0 && errosApi.Count > 0) motivo10 = "API respondeu " + errosApi[0];
            }
            catch (Exception erro) { motivo10 = erro.Message.Split('\n')[0]; }
            Linha(motivo10.Length == 0, "pendencias: incluir, resolver, reabrir e contador na lista (" + relogio10.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo10);
            if (motivo10.Length > 0) await Foto("fin_pendencias");
        }

        if (motivo9.Length == 0)
        {
            await pagina.GotoAsync(url9, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#botao-excluir").ClickAsync();
            await pagina.Locator("dialog.janela textarea").FillAsync("Teste automatico das telas");
            await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
            await pagina.WaitForFunctionAsync("() => { const h = document.querySelector('dialog.janela h2'); return h && h.textContent !== 'Excluir lançamento?'; }", null, new() { Timeout = 15000 });
            var r = await JanelaAberta();
            if (r?.Titulo != "Concluído") motivo9 = "excluir: janela \"" + r?.Titulo + "\": " + r?.Texto;
            else await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
        }
        if (motivo9.Length == 0 && errosJs.Count > 0) motivo9 = "erro de JavaScript: " + errosJs[0];
        if (motivo9.Length == 0 && errosApi.Count > 0) motivo9 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo9 = erro.Message.Split('\n')[0]; }
    Linha(motivo9.Length == 0, "ficha do lancamento: incluir com 2 parcelas, avisos do P17 (" + avisos9 + "), copiar, excluir (" + relogio.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo9);
    if (motivo9.Length > 0) await Foto("fin_lancamento");
}

// ---------------------------------------------------------------- 11) Movimentação do Parceiro e Parâmetros de uso (04f2d, 26/11/2026)
// a) ficha de um parceiro com conta a receber em aberto: aba Movimentação, resumo (contadores) e grade com linha;
//    clicar no contador "A receber em aberto" filtra a grade.
// b) Parâmetros de uso: prévia do efeito de um parâmetro de pendência (FIN_PEND_VENCIDA_DIAS, cancelada, nada gravado);
//    afrouxar uma regra (FIN_REGRA_DUPLIC_DOCUMENTO para "Não confere") pede o motivo e grava; depois volta ao valor de antes.
{
    errosJs.Clear();
    errosApi.Clear();
    var relogio11 = Stopwatch.StartNew();
    var motivo11 = "";
    try
    {
        var aberto = await Api("/api/fin/lancamentos?tipo=R&situacao=EM_ABERTO&porPagina=10");
        var idPessoa = 0;
        if (aberto.GetProperty("sucesso").GetBoolean())
            foreach (var l in aberto.GetProperty("dados").EnumerateArray())
                if (l.TryGetProperty("ID_PESSOA", out var ip) && ip.ValueKind == JsonValueKind.Number) { idPessoa = ip.GetInt32(); break; }
        if (idPessoa == 0) motivo11 = "nenhum parceiro com conta a receber em aberto no LOCAL";
        else
        {
            await pagina.GotoAsync(endereco + "/cad/pessoa.html?id=" + idPessoa, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            var aba = pagina.Locator("#aba-movimentacao");
            if (!await aba.IsVisibleAsync()) motivo11 = "aba Movimentacao nao apareceu";
            else
            {
                await aba.ClickAsync();
                await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                var painel = pagina.Locator("#movimentacao");
                await painel.Locator("tbody tr").First.WaitForAsync(new() { Timeout = 30000 });
                if (await painel.Locator(".contador").CountAsync() < 3) motivo11 = "resumo da Movimentacao sem os contadores";
                else if (await painel.Locator("tbody tr.clicavel").CountAsync() == 0) motivo11 = "grade da Movimentacao sem lancamento (o parceiro tem conta em aberto)";
                else
                {
                    await painel.Locator(".contador", new() { HasText = "A receber em aberto" }).ClickAsync();
                    await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                    var tipos = await painel.Locator("tbody tr.clicavel td:first-child").AllInnerTextsAsync();
                    if (tipos.Count == 0 || tipos.Any(t => t.Trim() != "A receber")) motivo11 = "contador A receber em aberto nao filtrou a grade";
                }
            }
        }

        if (motivo11.Length == 0)
        {
            await pagina.GotoAsync(endereco + "/sis/parametros.html?uso=1", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            // prévia do efeito, cancelada
            var linhaPend = pagina.Locator(".tabela-parametros tbody tr", new() { HasText = "FIN_PEND_VENCIDA_DIAS" }).First;
            var campoPend = linhaPend.Locator("input");
            var dias = await campoPend.InputValueAsync();
            await campoPend.FillAsync(((int.TryParse(dias, out var diasNum) ? diasNum : 30) + 5).ToString());
            await linhaPend.Locator(".botao", new() { HasText = "Gravar" }).ClickAsync();
            await pagina.Locator("dialog.janela").WaitForAsync(new() { Timeout = 60000 });
            var previa = await JanelaAberta();
            if (previa is null || !previa.Value.Texto.Contains("lançamentos em aberto")) motivo11 = "previa do parametro de pendencia sem o efeito: " + previa?.Texto;
            await pagina.Locator("dialog.janela .botao:not(.botao-principal)").First.ClickAsync();
            await campoPend.FillAsync(dias);

            // P50: número único, busca pelo número, filtro por módulo e endereço ?numero=
            if (motivo11.Length == 0)
            {
                var numPend = (await linhaPend.Locator(".parametro-numero").InnerTextAsync()).Trim();
                if (!int.TryParse(numPend, out _)) motivo11 = "parametro sem numero na coluna N.: " + numPend;
                else
                {
                    async Task<string> SoUm(string onde)
                    {
                        await pagina.WaitForTimeoutAsync(500);
                        var linhas = pagina.Locator(".tabela-parametros tbody tr");
                        var qtd = await linhas.CountAsync();
                        return qtd == 1 && (await linhas.First.InnerTextAsync()).Contains("FIN_PEND_VENCIDA_DIAS") ? "" : onde + ": esperava so o parametro " + numPend + ", vieram " + qtd;
                    }
                    await pagina.Locator("#busca").FillAsync(numPend);
                    motivo11 = await SoUm("busca pelo numero");
                    if (motivo11.Length == 0) { await pagina.Locator("#busca").FillAsync("nº " + numPend); motivo11 = await SoUm("busca por nº"); }
                    if (motivo11.Length == 0)
                    {
                        await pagina.Locator("#busca").FillAsync("");
                        await pagina.Locator("#modulo").SelectOptionAsync("CAD");
                        await pagina.WaitForTimeoutAsync(500);
                        if (await pagina.Locator(".tabela-parametros tbody tr", new() { HasText = "FIN_PEND_VENCIDA_DIAS" }).CountAsync() > 0) motivo11 = "filtro por modulo nao tirou o financeiro";
                        else if (await pagina.Locator(".tabela-parametros tbody tr").CountAsync() == 0) motivo11 = "filtro por modulo Cadastros vazio";
                    }
                    if (motivo11.Length == 0)
                    {
                        await pagina.GotoAsync(endereco + "/sis/parametros.html?uso=1&numero=" + numPend, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                        motivo11 = await SoUm("endereco com ?numero=");
                    }
                    await pagina.GotoAsync(endereco + "/sis/parametros.html?uso=1", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                }
            }

            // afrouxar com motivo e voltar
            if (motivo11.Length == 0)
            {
                var linhaRegra = pagina.Locator(".tabela-parametros tbody tr", new() { HasText = "FIN_REGRA_DUPLIC_DOCUMENTO" }).First;
                var antes = await linhaRegra.Locator("select").InputValueAsync();
                if (antes != "NAO")
                {
                    await linhaRegra.Locator("select").SelectOptionAsync("NAO");
                    await linhaRegra.Locator(".botao", new() { HasText = "Gravar" }).ClickAsync();
                    var textoMotivo = pagina.Locator("dialog.janela textarea");
                    try { await textoMotivo.WaitForAsync(new() { Timeout = 15000 }); }
                    catch (TimeoutException) { motivo11 = "afrouxar a regra nao pediu o motivo"; }
                    if (motivo11.Length == 0)
                    {
                        await textoMotivo.FillAsync("Teste automatico das telas");
                        await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
                        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                        await pagina.WaitForTimeoutAsync(500);
                        if (await JanelaAberta() is { } jg) motivo11 = "gravar com motivo: janela \"" + jg.Titulo + "\": " + jg.Texto;
                        linhaRegra = pagina.Locator(".tabela-parametros tbody tr", new() { HasText = "FIN_REGRA_DUPLIC_DOCUMENTO" }).First;
                        if (motivo11.Length == 0 && await linhaRegra.Locator("select").InputValueAsync() != "NAO") motivo11 = "a regra nao ficou gravada como Nao confere";
                        // volta ao valor de antes (aperta: sem motivo)
                        await linhaRegra.Locator("select").SelectOptionAsync(antes);
                        await linhaRegra.Locator(".botao", new() { HasText = "Gravar" }).ClickAsync();
                        await pagina.Locator("dialog.janela .botao-principal").ClickAsync();
                        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                        await pagina.WaitForTimeoutAsync(500);
                        linhaRegra = pagina.Locator(".tabela-parametros tbody tr", new() { HasText = "FIN_REGRA_DUPLIC_DOCUMENTO" }).First;
                        if (motivo11.Length == 0 && await linhaRegra.Locator("select").InputValueAsync() != antes) motivo11 = "a regra nao voltou para " + antes;
                    }
                }
            }
        }
        if (motivo11.Length == 0 && errosJs.Count > 0) motivo11 = "erro de JavaScript: " + errosJs[0];
        if (motivo11.Length == 0 && errosApi.Count > 0) motivo11 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo11 = erro.Message.Split('\n')[0]; }
    Linha(motivo11.Length == 0, "movimentacao do parceiro e parametros de uso: previa do efeito, motivo ao afrouxar (" + relogio11.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo11);
    if (motivo11.Length > 0) await Foto("movimentacao_parametros");
}

// ---------------------------------------------------------------- 12) Baixa e estorno (04g3d, 27/11/2026)
// Conta a receber fixa do LOCAL (sql/local/04g3_Lancamento_Teste_Telas_LOCAL.sql): na aba Parcelas,
// Receber > janela de baixa (conta e forma já vêm escolhidas) > valor 0,10 > Receber > Gravar? >
// avisos, se vierem > Concluído > saldo 999,90; aba Baixas > Estornar > data e motivo, prévia >
// Estornar? > Concluído > saldo volta a 1.000,00. Na lista (visão por parcela), marcar a parcela
// mostra a barra "1 parcela marcada" e "Baixar marcadas" abre a mesma janela (fecha sem gravar).
{
    errosJs.Clear();
    errosApi.Clear();
    var relogio12 = Stopwatch.StartNew();
    var motivo12 = "";
    try
    {
        var busca = await Api("/api/fin/lancamentos?tipo=R&visao=LANCAMENTO&situacao=&texto=" + Uri.EscapeDataString("Teste automatico das telas - baixa"));
        long idLanc = 0;
        if (busca.TryGetProperty("dados", out var dadosBusca) && dadosBusca.ValueKind == JsonValueKind.Array && dadosBusca.GetArrayLength() > 0)
            idLanc = dadosBusca[0].GetProperty("ID_LANCAMENTO").GetInt64();
        if (idLanc == 0) motivo12 = "lancamento de teste nao encontrado: rodar sql/local/04g3_Lancamento_Teste_Telas_LOCAL.sql";

        async Task<decimal> Saldo()
        {
            var l = await Api("/api/fin/lancamentos/" + idLanc);
            return l.GetProperty("dados").GetProperty("PARCELAS")[0].GetProperty("saldo").GetDecimal();
        }
        async Task<string> Recibo12(long id)
        {
            async Task<JsonElement> Pedir(string caminho, string acao) =>
                await pagina.EvaluateAsync<JsonElement>(@"async ([u, a]) => {
                    const r = await fetch(u, { method: 'POST', credentials: 'same-origin', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, body: JSON.stringify({ acao: a }) });
                    if (!(r.headers.get('content-type') || '').includes('pdf')) return { pdf: false, corpo: await r.json() };
                    const b = new Uint8Array(await r.arrayBuffer()); let s = ''; for (const x of b) s += String.fromCharCode(x);
                    return { pdf: true, nome: r.headers.get('content-disposition') || '', base64: btoa(s) }; }", new object[] { caminho, acao });
            var baixas = (await Api("/api/fin/lancamentos/" + id)).GetProperty("dados").GetProperty("BAIXAS");
            var ultima = baixas.EnumerateArray().Max(b => b.GetProperty("id").GetInt64());
            var raiz = "/api/fin/recibos/" + ultima;
            var previa = (await Pedir(raiz + "/conferir", "IMPRIMIR")).GetProperty("corpo");
            if (!previa.GetProperty("sucesso").GetBoolean()) return "recibo, conferir: " + previa.GetProperty("mensagem").GetString();
            if (previa.GetProperty("dados").GetProperty("numero").GetString() != "" || previa.GetProperty("dados").GetProperty("valor").GetDecimal() != 0.10m)
                return "recibo: a conferencia devia vir sem numero e com 0,10";
            if ((await Pedir(raiz + "/arquivo", "OUTRA")).GetProperty("pdf").GetBoolean()) return "recibo: saida invalida foi aceita";
            var pasta = config.TryGetProperty("pastaSaida", out var ps) ? ps.GetString()! : pastaFotos;
            foreach (var (acao, arquivo) in new[] { ("EXPORTAR", "Recibo_teste.pdf"), ("IMPRIMIR", "Recibo_teste_2a_via.pdf") })
            {
                var r = await Pedir(raiz + "/arquivo", acao);
                if (!r.GetProperty("pdf").GetBoolean()) return "recibo, " + acao + ": " + r.GetProperty("corpo").GetProperty("mensagem").GetString();
                if (!r.GetProperty("nome").GetString()!.Contains("Recibo_0")) return "recibo: nome do arquivo " + r.GetProperty("nome").GetString();
                var bytes = Convert.FromBase64String(r.GetProperty("base64").GetString()!);
                if (bytes.Length < 1000 || bytes[0] != '%' || bytes[1] != 'P') return "recibo: PDF invalido";
                await File.WriteAllBytesAsync(Path.Combine(pasta, arquivo), bytes);
            }
            // P29d: endereço errado é recusado antes de emitir (a via continua a 3ª, conferida logo abaixo)
            var recusaEmail = await pagina.EvaluateAsync<JsonElement>(@"async (u) => (await fetch(u, { method: 'POST', credentials: 'same-origin', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' },
                body: JSON.stringify({ para: 'isso-nao', assunto: 'x', mensagem: '' }) })).json()", raiz + "/email");
            if (recusaEmail.GetProperty("sucesso").GetBoolean() || !recusaEmail.GetProperty("mensagem").GetString()!.Contains("isso-nao")) return "recibo por e-mail: endereco errado foi aceito";
            var depois = (await Pedir(raiz + "/conferir", "IMPRIMIR")).GetProperty("corpo").GetProperty("dados");
            return depois.GetProperty("via").GetInt32() == 3 && depois.GetProperty("numero").GetString() != "" ? "" : "recibo: a 2a via nao foi contada";
        }
        // P29c: janela do recibo aberta; confere o número, baixa o PDF se pedido, e fecha
        async Task<string> JanelaRecibo12(string numero, bool baixar, string foto)
        {
            var jr = pagina.Locator("dialog.janela-recibo");
            await jr.WaitForAsync(new() { Timeout = 15000 });
            var dadosRecibo = await jr.Locator(".recibo-dados").InnerTextAsync();
            if (!dadosRecibo.Contains(numero) || !dadosRecibo.Contains("0,10")) return "janela do recibo: esperava '" + numero + "' e 0,10, veio " + dadosRecibo.Replace("\n", " | ");
            if (await jr.Locator(".botao", new() { HasText = "Imprimir" }).CountAsync() != 1) return "janela do recibo: falta o botao Imprimir";
            if (baixar)
            {
                var pastaR = config.TryGetProperty("pastaSaida", out var psr12) ? psr12.GetString()! : pastaFotos;
                var d = await pagina.RunAndWaitForDownloadAsync(() => jr.Locator(".botao", new() { HasText = "Baixar PDF" }).ClickAsync(), new() { Timeout = 60000 });
                var pdf = Path.Combine(pastaR, "Recibo_teste_janela.pdf");
                await d.SaveAsAsync(pdf);
                var ini = await File.ReadAllBytesAsync(pdf);
                if (ini.Length < 1000 || ini[0] != '%' || ini[1] != 'P' || !d.SuggestedFilename.StartsWith("Recibo_0")) return "janela do recibo: PDF invalido (" + d.SuggestedFilename + ")";
                await jr.Locator(".faixa-ok", new() { HasText = "3ª via" }).WaitForAsync(new() { Timeout = 15000 });
                if (!(await jr.Locator(".recibo-dados").InnerTextAsync()).Contains("4ª via")) return "janela do recibo: depois de baixar, nao mostrou a proxima via";
                // imprimir pela janela: emite a 4a via e a janela volta a responder
                await jr.Locator(".botao", new() { HasText = "Imprimir" }).ClickAsync();
                await jr.Locator(".faixa-ok", new() { HasText = "4ª via) enviado para a impressão" }).WaitForAsync(new() { Timeout = 30000 });
                if (await jr.Locator(".botao", new() { HasText = "Fechar" }).IsDisabledAsync()) return "janela do recibo: ficou presa depois de imprimir";
                // P29d: e-mail ao cliente já preenchido; cancelar não emite. O envio é interceptado, salvo "reciboTestarEmail": true (vai ao EMAIL_TESTE)
                var emailReal = config.TryGetProperty("reciboTestarEmail", out var er12) && er12.ValueKind == JsonValueKind.True;
                var corpoEmail = "";
                if (!emailReal) await pagina.RouteAsync("**/api/fin/recibos/*/email", async rota =>
                {
                    corpoEmail = rota.Request.PostData ?? "";
                    await rota.FulfillAsync(new() { Status = 200, ContentType = "application/json", Body = "{\"sucesso\":true,\"mensagem\":\"\",\"dados\":{\"via\":5}}" });
                });
                var je12 = pagina.Locator("dialog.janela-email-saida");
                foreach (var enviar in new[] { false, true })
                {
                    await jr.Locator(".botao", new() { HasText = "Enviar por e-mail" }).ClickAsync();
                    await je12.WaitForAsync(new() { Timeout = 15000 });
                    if (await je12.Locator("select").CountAsync() != 0) return "recibo por e-mail: a janela nao devia pedir o formato";
                    var assunto12 = await je12.Locator("label.campo", new() { HasText = "Assunto" }).Locator("input").InputValueAsync();
                    var texto12 = await je12.Locator("textarea").InputValueAsync();
                    if (assunto12.Length == 0 || assunto12.Contains('{') || !texto12.Contains("0,10") || texto12.Contains('{') || texto12.Contains('|')) return "recibo por e-mail: assunto ou mensagem: " + assunto12 + " / " + texto12;
                    if (!enviar)
                    {
                        await je12.Locator(".janela-botoes .botao", new() { HasText = "Cancelar" }).ClickAsync();
                        await je12.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
                        if (!(await jr.Locator(".recibo-dados").InnerTextAsync()).Contains("5ª via")) return "recibo por e-mail: cancelar gastou uma via";
                        continue;
                    }
                    await je12.Locator("label.campo", new() { HasText = "Para *" }).Locator("input").FillAsync("teste@exemplo.com.br");
                    await pagina.ScreenshotAsync(new() { Path = Path.Combine(pastaR, "Recibo_janela_email.png") });
                    await je12.Locator(".janela-botoes .botao-principal").ClickAsync();
                    await jr.Locator(".faixa-ok", new() { HasText = "5ª via) na fila de e-mail para teste@exemplo.com.br" }).WaitForAsync(new() { Timeout = 30000 });
                    if (!emailReal && (!corpoEmail.Contains("teste@exemplo.com.br") || !corpoEmail.Contains("0,10"))) return "recibo por e-mail: pedido errado: " + corpoEmail;
                    if (emailReal && !(await jr.Locator(".recibo-dados").InnerTextAsync()).Contains("6ª via")) return "recibo por e-mail: a via do e-mail nao foi contada";
                }
                if (!emailReal) await pagina.UnrouteAsync("**/api/fin/recibos/*/email");
            }
            await pagina.ScreenshotAsync(new() { Path = Path.Combine(config.TryGetProperty("pastaSaida", out var psf12) ? psf12.GetString()! : pastaFotos, foto + ".png") });
            await jr.Locator(".botao", new() { HasText = "Fechar" }).ClickAsync();
            await jr.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
            return "";
        }
        // conclui a gravação: avisos (Estou ciente + motivo), se vierem, e a janela "Concluído"
        async Task<string> Concluir(string acao)
        {
            await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && !['Gravar?', 'Estornar?'].includes(h.textContent); }", null, new() { Timeout = 15000 });
            var avisos = pagina.Locator("dialog.janela-avisos");
            if (await avisos.CountAsync() > 0)
            {
                if ((await avisos.Locator("h2").InnerTextAsync()).Trim() == "Não dá para gravar")
                    return acao + ": bloqueio: " + (await avisos.Locator(".lista-avisos").InnerTextAsync()).Replace("\n", " | ");
                var marcas = avisos.Locator(".aviso-aviso input[type=checkbox]");
                for (var i = 0; i < await marcas.CountAsync(); i++) await marcas.Nth(i).SetCheckedAsync(true);
                if (await avisos.Locator("textarea").CountAsync() > 0) await avisos.Locator("textarea").FillAsync("Teste automatico das telas");
                await avisos.Locator(".botao-principal").ClickAsync();
            }
            await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === 'Concluído'; }", null, new() { Timeout = 15000 });
            // P29c: a baixa a receber oferece o recibo; abrir e fechar não gasta número
            var botaoRecibo = pagina.Locator("dialog.janela").Last.Locator(".botao", new() { HasText = "Recibo" });
            var temRecibo = await botaoRecibo.CountAsync() > 0;
            if (temRecibo != (acao == "baixa")) return acao + ": botao Recibo na janela Concluido = " + temRecibo;
            if (temRecibo)
            {
                await botaoRecibo.ClickAsync();
                var falhaRecibo = await JanelaRecibo12("sai ao emitir", false, "Recibo_janela_concluido");
                if (falhaRecibo.Length > 0) return falhaRecibo;
            }
            else await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            await pagina.WaitForTimeoutAsync(500);
            return "";
        }

        if (motivo12.Length == 0)
        {
            var antes = await Saldo();
            if (antes < 0.10m) motivo12 = "a parcela de teste esta sem saldo (" + antes + ")";
            else
            {
                await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + idLanc + "#parcelas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                await pagina.Locator("#linhas-parcelas .col-baixar .botao", new() { HasText = "Receber" }).First.ClickAsync();
                var janela = pagina.Locator("dialog.janela-baixa");
                await janela.WaitForAsync(new() { Timeout = 10000 });
                await pagina.WaitForFunctionAsync("() => { const c = document.querySelector('dialog.janela-baixa input.seletor-campo'); return c && c.value.trim().length > 0; }", null, new() { Timeout = 10000 });
                if (await janela.Locator("#baixa-forma").InputValueAsync() == "") motivo12 = "a forma padrao nao veio escolhida";
                else
                {
                    var valor = janela.Locator("input[aria-label^='Valor quitado']").First;
                    await valor.FillAsync("0,10");
                    await valor.DispatchEventAsync("change");
                    if (!(await janela.Locator(".baixa-rodape").InnerTextAsync()).Contains("0,10")) motivo12 = "o total da janela nao mostrou 0,10";
                    else
                    {
                        await janela.Locator(".janela-botoes .botao-principal").ClickAsync();
                        await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); return d && d.querySelector('h2').textContent === 'Gravar?'; }", null, new() { Timeout = 5000 });
                        await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
                        motivo12 = await Concluir("baixa");
                        if (motivo12.Length == 0 && await Saldo() != antes - 0.10m) motivo12 = "depois da baixa, o saldo nao baixou 0,10";
                    }
                }
            }
        }
        // P29b: recibo da baixa que acabou de entrar (conferir, emitir e 2a via); o estorno logo abaixo cancela o recibo
        if (motivo12.Length == 0) motivo12 = await Recibo12(idLanc);
        if (motivo12.Length == 0)
        {
            var antes = await Saldo();
            await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + idLanc + "#baixas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            // P29c: o botão Recibo da aba Baixas; as duas vias já saíram pela API, esta é a 3ª
            var recibosAba = pagina.Locator("#linhas-baixas .botao", new() { HasText = "Recibo" });
            if (await recibosAba.CountAsync() != 1) throw new Exception("aba Baixas: esperava 1 botao Recibo, ha " + await recibosAba.CountAsync());
            await pagina.ScreenshotAsync(new() { Path = Path.Combine(config.TryGetProperty("pastaSaida", out var psb12) ? psb12.GetString()! : pastaFotos, "Recibo_aba_baixas.png") });
            await recibosAba.First.ClickAsync();
            var falhaAba = await JanelaRecibo12("3ª via", true, "Recibo_janela_emitido");
            if (falhaAba.Length > 0) throw new Exception(falhaAba);
            await pagina.Locator("#linhas-baixas .botao", new() { HasText = "Estornar" }).First.ClickAsync();
            var janela = pagina.Locator("dialog.janela", new() { HasText = "Estornar baixa" });
            await janela.WaitForAsync(new() { Timeout = 10000 });
            await janela.Locator("textarea").FillAsync("Teste automatico das telas");
            var botao = janela.Locator(".botao-perigo");
            await pagina.WaitForFunctionAsync("() => { const b = document.querySelector('dialog.janela .botao-perigo'); return b && !b.disabled; }", null, new() { Timeout = 10000 });
            // PF1: data antes da baixa é recusada na própria janela; volta para hoje e libera o botão
            await janela.Locator("input[type=date]").FillAsync(DateTime.Today.AddDays(-1).ToString("yyyy-MM-dd"));
            await janela.Locator("input[type=date]").DispatchEventAsync("change");
            await janela.GetByText("não pode ser anterior à da baixa").WaitForAsync(new() { Timeout = 8000 });
            if (!await botao.IsDisabledAsync()) throw new Exception("estorno com data antes da baixa deixou o botao ligado");
            await janela.Locator("input[type=date]").FillAsync(DateTime.Today.ToString("yyyy-MM-dd"));
            await janela.Locator("input[type=date]").DispatchEventAsync("change");
            await pagina.WaitForFunctionAsync("() => { const b = document.querySelector('dialog.janela .botao-perigo'); return b && !b.disabled; }", null, new() { Timeout = 10000 });
            // PF1: a prévia com data sugerida mostra o botão, e ele põe a data no campo
            var previa12 = await pagina.EvaluateAsync<string>("() => { const f = document.createElement('div'); const d = document.createElement('input'); d.type = 'date'; let n = 0; Mensagens.previaEstorno(f, ['Valor.'], [{ codigo: 'DATA_ORIGINAL', nivel: 'INFO', mensagem: 'Aviso.', dataSugerida: '2026-12-21' }], d, () => { n += 1; }); const b = f.querySelector('button'); if (!b) return 'sem botao'; b.click(); return f.textContent + '|' + d.value + '|' + n; }");
            if (previa12 != "Valor. Aviso. Usar 21/12/2026|2026-12-21|1") throw new Exception("previa do estorno: " + previa12);
            await botao.ClickAsync();
            await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); return d && d.querySelector('h2').textContent === 'Estornar?'; }", null, new() { Timeout = 5000 });
            await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
            motivo12 = await Concluir("estorno");
            if (motivo12.Length == 0 && await Saldo() != antes + 0.10m) motivo12 = "depois do estorno, o saldo nao voltou";
            if (motivo12.Length == 0 && await recibosAba.CountAsync() != 0) motivo12 = "baixa estornada continua com o botao Recibo";
        }
        if (motivo12.Length == 0)
        {
            await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R&visao=PARCELA&situacao=", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 60000 });
            await pagina.Locator("#texto").FillAsync("Teste automatico das telas - baixa");
            await pagina.WaitForTimeoutAsync(800);
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            var marca = pagina.Locator("#linhas .col-marcar input[type=checkbox]").First;
            await marca.CheckAsync();
            if (!(await pagina.Locator("#marcadas-texto").InnerTextAsync()).StartsWith("1 parcela marcada")) motivo12 = "lista: a barra das marcadas nao mostrou 1 parcela";
            else if (!pagina.Url.Contains("lancamentos.html")) motivo12 = "lista: marcar a parcela abriu a ficha";
            else
            {
                await pagina.Locator("#botao-baixar").ClickAsync();
                await pagina.Locator("dialog.janela-baixa").WaitForAsync(new() { Timeout = 10000 });
                await pagina.Locator("dialog.janela-baixa .janela-botoes .botao", new() { HasText = "Cancelar" }).ClickAsync();
                await pagina.WaitForTimeoutAsync(300);
                if (await pagina.Locator("dialog.janela").CountAsync() > 0) motivo12 = "lista: a janela de baixa nao fechou com Cancelar";
                await pagina.Locator("#botao-limpar").ClickAsync();
                await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            }
        }
        if (motivo12.Length == 0 && errosJs.Count > 0) motivo12 = "erro de JavaScript: " + errosJs[0];
        if (motivo12.Length == 0 && errosApi.Count > 0) motivo12 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo12 = erro.Message.Split('\n')[0]; }
    Linha(motivo12.Length == 0, "baixa e estorno: receber 0,10 pela ficha, recibo (janela Concluido, aba Baixas, PDF, vias e e-mail ao cliente), estornar, marcar na lista (" + relogio12.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo12);
    if (motivo12.Length > 0) await Foto("fin_baixa");
}

// ---------------------------------------------------------------- 13) Caixa: transferência, extrato e fechamento (04g4d, 27/11/2026)
// Contas fixas do LOCAL (sql/local/04g3_Lancamento_Teste_Telas_LOCAL.sql v1.1): "Caixa Teste telas" e
// "Caixa Teste telas B". + Transferir 0,10 de uma para a outra (avisos, se vierem: saldo insuficiente) >
// Concluído; Estornar pela lista (data e motivo, prévia) > Concluído; extrato do dia mostra a transferência
// estornada; fechamento do caixa B com a contagem por cédulas (1 moeda de 0,10 = sobra de 0,10, motivo, sem
// ajuste) > Concluído; Reabrir esse fechamento > Concluído (o caixa B fica aberto para a próxima rodada).
{
    errosJs.Clear();
    errosApi.Clear();
    var relogio13 = Stopwatch.StartNew();
    var motivo13 = "";
    var hoje13 = DateTime.Today.ToString("yyyy-MM-dd");
    try
    {
        async Task<JsonElement> Post(string caminho, string corpo) =>
            await pagina.EvaluateAsync<JsonElement>("async ([u, b]) => (await fetch(u, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { caminho, corpo });
        // espera a próxima janela depois da confirmação; trata os avisos (Estou ciente + motivo) e fecha o "Concluído"
        async Task<string> Concluir13(string acao, string confirmacao)
        {
            await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela')].pop(); return d && d.querySelector('h2').textContent === t; }", confirmacao, new() { Timeout = 10000 });
            await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
            try
            {
                await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); if (!d) return false; if (d.classList.contains('janela-avisos')) return true; const h = d.querySelector('h2'); return h && ['Concluído', 'Atenção', 'Erro'].includes(h.textContent.trim()); }", null, new() { Timeout = 15000 });
            }
            catch (TimeoutException) { }
            var avisos = pagina.Locator("dialog.janela-avisos");
            if (await avisos.CountAsync() > 0)
            {
                if ((await avisos.Locator("h2").InnerTextAsync()).Trim() == "Não dá para gravar")
                    return acao + ": bloqueio: " + (await avisos.Locator(".lista-avisos").InnerTextAsync()).Replace("\n", " | ");
                var marcas = avisos.Locator(".aviso-aviso input[type=checkbox]");
                for (var i = 0; i < await marcas.CountAsync(); i++) await marcas.Nth(i).SetCheckedAsync(true);
                if (await avisos.Locator("textarea").CountAsync() > 0) await avisos.Locator("textarea").FillAsync("Teste automatico das telas");
                await avisos.Locator(".botao-principal").ClickAsync();
            }
            try
            {
                await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === 'Concluído'; }", null, new() { Timeout = 15000 });
            }
            catch (TimeoutException)
            {
                var j = await JanelaAberta();
                return acao + ": nao chegou ao Concluido" + (j is null ? "" : " (" + j.Value.Titulo + ": " + j.Value.Texto + ")");
            }
            await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            await pagina.WaitForTimeoutAsync(500);
            return "";
        }
        async Task Escolher13(string seletor, string descricao)
        {
            var campo = pagina.Locator(seletor + " input.seletor-campo");
            await campo.ClickAsync();
            await campo.FillAsync(descricao);
            var opcao = pagina.Locator(seletor + " .seletor-opcao").Filter(new() { Has = pagina.Locator(".seletor-descricao", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^" + System.Text.RegularExpressions.Regex.Escape(descricao) + "$") }) });
            await opcao.First.WaitForAsync(new() { Timeout = 10000 });
            await opcao.First.DispatchEventAsync("mousedown");
        }

        long idA = 0, idB = 0;
        var saldos = await Api("/api/banco/saldos?todas=true&inativas=true");
        foreach (var s in saldos.GetProperty("dados").EnumerateArray())
        {
            var d = s.GetProperty("DESCRICAO").GetString();
            if (d == "Caixa Teste telas") idA = s.GetProperty("ID_CONTA").GetInt64();
            if (d == "Caixa Teste telas B") idB = s.GetProperty("ID_CONTA").GetInt64();
        }
        if (idA == 0 || idB == 0) motivo13 = "contas de teste nao encontradas: rodar sql/local/04g3_Lancamento_Teste_Telas_LOCAL.sql (v1.1)";

        // limpeza de uma rodada que parou no meio: caixa B fechado volta a abrir
        if (motivo13.Length == 0)
        {
            var abertos = await Api("/api/banco/caixa?idConta=" + idB + "&situacao=FECHADO");
            foreach (var f in abertos.GetProperty("dados").EnumerateArray())
                if (f.GetProperty("PODE_REABRIR").GetBoolean())
                    await Post("/api/banco/caixa/" + f.GetProperty("ID_CAIXA_FECHAMENTO").GetInt64() + "/reabrir", "{\"motivo\":\"Teste automatico das telas (limpeza)\"}");
        }

        // a) + Transferir
        long idTransf = 0;
        if (motivo13.Length == 0)
        {
            await pagina.GotoAsync(endereco + "/banco/transferencias.html?idConta=" + idA + "&de=" + hoje13 + "&ate=" + hoje13, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#botao-incluir").ClickAsync();
            var janela = pagina.Locator("dialog.janela", new() { HasText = "Nova transferência" });
            await janela.WaitForAsync(new() { Timeout = 10000 });
            await pagina.WaitForFunctionAsync("() => { const c = document.querySelector('#tr-origem input.seletor-campo'); return c && c.value.trim().length > 0; }", null, new() { Timeout = 10000 });
            if ((await pagina.Locator("#tr-origem input.seletor-campo").InputValueAsync()).Trim() != "Caixa Teste telas") await Escolher13("#tr-origem", "Caixa Teste telas");
            await Escolher13("#tr-destino", "Caixa Teste telas B");
            await janela.Locator("#tr-valor").FillAsync("0,10");
            await janela.Locator("#tr-historico").FillAsync("Teste automatico das telas");
            await janela.Locator(".janela-botoes .botao-principal").ClickAsync();
            motivo13 = await Concluir13("transferencia", "Gravar?");
            if (motivo13.Length == 0)
            {
                var lista = await Api("/api/banco/transferencias?idConta=" + idA + "&de=" + hoje13 + "&ate=" + hoje13 + "&situacao=ATIVA&texto=" + Uri.EscapeDataString("Teste automatico das telas"));
                var dados = lista.GetProperty("dados");
                if (dados.GetArrayLength() == 0) motivo13 = "a transferencia nao apareceu na lista";
                else
                {
                    idTransf = dados[0].GetProperty("ID_TRANSFERENCIA").GetInt64();
                    if (dados[0].GetProperty("VALOR").GetDecimal() != 0.10m || dados[0].GetProperty("ID_CONTA_DESTINO").GetInt64() != idB) motivo13 = "a transferencia gravada nao bate (valor ou destino)";
                }
            }
        }

        // b) Estornar pela lista
        if (motivo13.Length == 0)
        {
            await pagina.GotoAsync(endereco + "/banco/transferencias.html?idConta=" + idA + "&de=" + hoje13 + "&ate=" + hoje13, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#linhas tr.linha-marcada, #linhas tr").Filter(new() { HasText = "Teste automatico das telas" }).Locator(".botao", new() { HasText = "Estornar" }).First.ClickAsync();
            var janela = pagina.Locator("dialog.janela", new() { HasText = "Estornar transferência" });
            await janela.WaitForAsync(new() { Timeout = 10000 });
            await janela.Locator("textarea").FillAsync("Teste automatico das telas");
            await pagina.WaitForFunctionAsync("() => { const b = document.querySelector('dialog.janela .botao-perigo'); return b && !b.disabled; }", null, new() { Timeout = 10000 });
            await janela.Locator(".botao-perigo").ClickAsync();
            motivo13 = await Concluir13("estorno da transferencia", "Estornar?");
            if (motivo13.Length == 0)
            {
                var lista = await Api("/api/banco/transferencias?idConta=" + idA + "&de=" + hoje13 + "&ate=" + hoje13 + "&situacao=ESTORNADA&texto=" + Uri.EscapeDataString("Teste automatico das telas"));
                var achou = lista.GetProperty("dados").EnumerateArray().Any(t => t.GetProperty("ID_TRANSFERENCIA").GetInt64() == idTransf);
                if (!achou) motivo13 = "depois do estorno, a transferencia nao ficou ESTORNADA";
            }
        }

        // c) Extrato do dia da conta de origem
        if (motivo13.Length == 0)
        {
            await pagina.GotoAsync(endereco + "/banco/extrato.html?conta=" + idA + "&de=" + hoje13 + "&ate=" + hoje13, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#extrato-resumo").WaitForAsync(new() { Timeout = 10000 });
            var texto = await pagina.Locator("#extrato").InnerTextAsync();
            if (!texto.Contains("Saldo anterior")) motivo13 = "extrato: sem a linha de saldo anterior";
            else if (!texto.Contains("Transferência para Caixa Teste telas B")) motivo13 = "extrato: a transferencia nao apareceu";
            else if (!texto.Contains("Estornado")) motivo13 = "extrato: a etiqueta Estornado nao apareceu";
            else if ((await pagina.Locator("#saldos tr").CountAsync()) == 0) motivo13 = "extrato: o quadro de saldos ficou vazio";
        }

        // d) Fechamento do caixa B com a contagem por cédulas (sobra de 0,10, sem ajuste)
        if (motivo13.Length == 0)
        {
            await pagina.GotoAsync(endereco + "/banco/caixa.html?conta=" + idB, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.WaitForFunctionAsync("() => !document.getElementById('previa').hidden || !document.getElementById('previa-erro').hidden", null, new() { Timeout = 10000 });
            if (await pagina.Locator("#previa-erro").IsVisibleAsync()) motivo13 = "fechamento: " + await pagina.Locator("#previa-erro").InnerTextAsync();
            else
            {
                var sistema = (await pagina.Locator("#p-sistema").InnerTextAsync()).Trim();
                await pagina.Locator("#usar-contagem").CheckAsync();
                var moeda10 = pagina.Locator("input[aria-label='Quantidade: Moeda de 0,10']");
                await moeda10.FillAsync("1");
                await moeda10.DispatchEventAsync("input");
                var contado = await pagina.Locator("#saldoContado").InputValueAsync();
                if (contado != "0,10") motivo13 = "fechamento: a contagem nao levou 0,10 ao saldo contado (" + contado + ")";
                else
                {
                    if (sistema != "0,10") await pagina.Locator("#motivo").FillAsync("Teste automatico das telas");
                    await pagina.Locator("#botao-fechar").ClickAsync();
                    motivo13 = await Concluir13("fechamento", "Gravar?");
                }
                if (motivo13.Length == 0)
                {
                    var f = (await Api("/api/banco/caixa?idConta=" + idB + "&situacao=FECHADO")).GetProperty("dados");
                    if (f.GetArrayLength() == 0) motivo13 = "fechamento: nao apareceu na lista";
                    else if (f[0].GetProperty("SALDO_CONTADO").GetDecimal() != 0.10m || !(f[0].GetProperty("OBSERVACAO").GetString() ?? "").StartsWith("Contagem:"))
                        motivo13 = "fechamento: contado ou contagem nao gravados";
                }
            }
        }

        // e) Reabrir o fechamento pela lista
        if (motivo13.Length == 0)
        {
            await pagina.Locator("#linhas .botao", new() { HasText = "Reabrir" }).First.ClickAsync();
            var janela = pagina.Locator("dialog.janela", new() { HasText = "Reabrir fechamento de caixa" });
            await janela.WaitForAsync(new() { Timeout = 10000 });
            await janela.Locator("textarea").FillAsync("Teste automatico das telas");
            await pagina.WaitForFunctionAsync("() => { const b = document.querySelector('dialog.janela .botao-perigo'); return b && !b.disabled; }", null, new() { Timeout = 10000 });
            await janela.Locator(".botao-perigo").ClickAsync();
            motivo13 = await Concluir13("reabertura", "Reabrir?");
            if (motivo13.Length == 0 && (await Api("/api/banco/caixa?idConta=" + idB + "&situacao=FECHADO")).GetProperty("dados").GetArrayLength() > 0)
                motivo13 = "reabertura: o caixa B continua fechado";
        }
        if (motivo13.Length == 0 && errosJs.Count > 0) motivo13 = "erro de JavaScript: " + errosJs[0];
        if (motivo13.Length == 0 && errosApi.Count > 0) motivo13 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo13 = erro.Message.Split('\n')[0]; }
    Linha(motivo13.Length == 0, "caixa: transferir 0,10 e estornar, extrato, fechar o caixa com a contagem e reabrir (" + relogio13.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo13);
    if (motivo13.Length > 0) await Foto("banco_caixa");
}

// ---------------------------------------------------------------- 14) Tela inicial e Preferências (04h2, 27/11/2026)
// Agenda financeira: trocar o período (Mês, ▶, Hoje), conferir o D da barra com o /api/fin/agenda/resumo (ou "—"
// sem a permissão Ver totais), abrir um lançamento pela lista e voltar pelo Voltar da ficha (mesmo período);
// Minhas preferências: mudar "Período ao abrir" > Gravar? > Concluído, conferir pela API, Voltar ao padrão > gravar.
{
    errosJs.Clear();
    errosApi.Clear();
    var relogio14 = Stopwatch.StartNew();
    var motivo14 = "";
    var br = new System.Globalization.CultureInfo("pt-BR");
    try
    {
        async Task<string> Gravar14(string acao)
        {
            await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); return d && d.querySelector('h2').textContent === 'Gravar?'; }", null, new() { Timeout = 10000 });
            await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
            try { await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === 'Concluído'; }", null, new() { Timeout = 15000 }); }
            catch (TimeoutException) { var j = await JanelaAberta(); return acao + ": nao chegou ao Concluido" + (j is null ? "" : " (" + j.Value.Titulo + ": " + j.Value.Texto + ")"); }
            await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            return "";
        }
        async Task EsperarLista14() =>
            await pagina.WaitForFunctionAsync("() => { const c = document.getElementById('contagem'); return c && c.textContent && c.textContent !== 'Buscando…'; }", null, new() { Timeout = 20000 });

        // a) período
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (await pagina.Locator("#agenda").IsHiddenAsync()) motivo14 = "o usuario de teste nao ve a agenda (VER em FIN_AGENDA)";
        if (motivo14.Length == 0)
        {
            // 04h3: a tela pode abrir em calendário (preferência INICIO_VISAO); este passo confere a lista.
            if (await pagina.Locator("#visao-lista").GetAttributeAsync("aria-pressed") != "true") await pagina.Locator("#visao-lista").ClickAsync();
            await pagina.Locator("#periodo").SelectOptionAsync("MES");
            await EsperarLista14();
            var mes = (await pagina.Locator("#periodo-texto").InnerTextAsync()).Trim();
            var esperado = DateTime.Today.ToString("MMMM 'de' yyyy", br);
            if (mes != esperado) motivo14 = "periodo: esperava '" + esperado + "', veio '" + mes + "'";
            else
            {
                await pagina.Locator("#periodo-proximo").ClickAsync();
                await EsperarLista14();
                var prox = (await pagina.Locator("#periodo-texto").InnerTextAsync()).Trim();
                if (prox != DateTime.Today.AddMonths(1).ToString("MMMM 'de' yyyy", br)) motivo14 = "seta proximo: veio '" + prox + "'";
                await pagina.Locator("#periodo-hoje").ClickAsync();
                await EsperarLista14();
            }
        }
        // b) barra D contra a API
        if (motivo14.Length == 0)
        {
            var ini = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1);
            var r = (await Api("/api/fin/agenda/resumo?de=" + ini.ToString("yyyy-MM-dd") + "&ate=" + ini.AddMonths(1).AddDays(-1).ToString("yyyy-MM-dd"))).GetProperty("dados");
            var tela = (await pagina.Locator("#valor-d").InnerTextAsync()).Trim();
            var td = r.GetProperty("TOTAL_D");
            var esperadoD = td.ValueKind == JsonValueKind.Null ? "—" : td.GetDecimal().ToString("N2", br);
            if (r.GetProperty("VER_PAGAR").GetBoolean() && tela != esperadoD) motivo14 = "barra D: tela '" + tela + "', API '" + esperadoD + "'";
        }
        // b2) quadro Documentos (P37 e P38): confere com a API e abre a janela
        if (motivo14.Length == 0)
        {
            var docs14 = (await Api("/api/fin/agenda/documentos")).GetProperty("dados").GetArrayLength();
            var quadro14 = pagina.Locator("#quadro-documentos");
            if (await quadro14.IsVisibleAsync() != docs14 > 0) motivo14 = "Documentos: quadro visivel diferente da API (" + docs14 + ")";
            else if (docs14 > 0)
            {
                await quadro14.ClickAsync();
                var janela14 = pagina.Locator("#janela-documentos");
                var n14 = await janela14.Locator("tbody tr").CountAsync();
                await pagina.ScreenshotAsync(new() { Path = Path.Combine(@"C:\SistemaCMJ\testes\telas\saida", "Documentos.png") });
                if (n14 != docs14) motivo14 = "Documentos: " + n14 + " linhas na janela, " + docs14 + " na API";
                await janela14.Locator(".botao-principal").ClickAsync();
            }
        }
        // b3) sair no meio da consulta: cancela pedidos de propósito (não pode ir para SIS.Log_Erro; conferir no banco)
        if (motivo14.Length == 0)
            await pagina.EvaluateAsync("async () => { for (let i = 0; i < 60; i++) { const c = new AbortController(); const f = fetch('/api/fin/agenda/resumo?de=2022-01-01&ate=2030-12-31&incluiRealizado=true&n=' + i, { headers: { 'X-CMJ': '1' }, signal: c.signal }).catch(() => {}); await new Promise((r) => setTimeout(r, 5 + i * 4)); c.abort(); await f; } }");
        // c) abrir um lançamento e voltar
        if (motivo14.Length == 0)
        {
            var antes = (await pagina.Locator("#periodo-texto").InnerTextAsync()).Trim();
            var linhas = pagina.Locator("#linhas tr.clicavel");
            if (await linhas.CountAsync() == 0 && await pagina.Locator("#quadro-atraso").IsVisibleAsync())
            {
                await pagina.Locator("#quadro-atraso").ClickAsync();
                await EsperarLista14();
            }
            if (await linhas.CountAsync() > 0)
            {
                await linhas.First.ClickAsync();
                await pagina.WaitForURLAsync(u => u.Contains("/fin/lancamento.html") && u.Contains("voltar=%2F"), new() { Timeout = 15000 });
                await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                if (!(await pagina.Locator("#link-voltar").InnerTextAsync()).Contains("agenda")) motivo14 = "ficha: o link nao diz 'Voltar para a agenda'";
                await pagina.Locator("#botao-voltar").ClickAsync();
                await pagina.WaitForURLAsync(u => new Uri(u).AbsolutePath == "/", new() { Timeout = 15000 });
                await EsperarLista14();
                var depois = (await pagina.Locator("#periodo-texto").InnerTextAsync()).Trim();
                if (motivo14.Length == 0 && depois != antes) motivo14 = "voltar: o periodo mudou ('" + antes + "' > '" + depois + "')";
            }
            if (await pagina.Locator("#barra-atraso").IsVisibleAsync()) await pagina.Locator("#botao-sair-atraso").ClickAsync();
        }
        // d) preferências
        if (motivo14.Length == 0)
        {
            await pagina.Locator("a.topo-preferencias").ClickAsync();
            await pagina.WaitForURLAsync(u => u.Contains("/sis/preferencias.html"), new() { Timeout = 15000 });
            await pagina.Locator("#pref-INICIO_PERIODO").WaitForAsync(new() { Timeout = 10000 });
            var atual = await pagina.Locator("#pref-INICIO_PERIODO").InputValueAsync();
            var novo = atual == "SEMANA" ? "QUINZENA" : "SEMANA";
            await pagina.Locator("#pref-INICIO_PERIODO").SelectOptionAsync(novo);
            await pagina.Locator("#botao-gravar").ClickAsync();
            motivo14 = await Gravar14("preferencia");
            JsonElement Pref(JsonElement d) => d.GetProperty("dados").EnumerateArray().First(p => p.GetProperty("CODIGO").GetString() == "INICIO_PERIODO");
            if (motivo14.Length == 0)
            {
                var p = Pref(await Api("/api/sis/preferencias"));
                if (!p.GetProperty("PERSONALIZADA").GetBoolean() || p.GetProperty("VALOR").GetString() != novo) motivo14 = "preferencia: nao gravou " + novo;
            }
            if (motivo14.Length == 0)
            {
                await pagina.Locator(".linha-preferencia", new() { Has = pagina.Locator("#pref-INICIO_PERIODO") }).Locator(".botao", new() { HasText = "Voltar ao padrão" }).ClickAsync();
                await pagina.Locator("#botao-gravar").ClickAsync();
                motivo14 = await Gravar14("voltar ao padrao");
                if (motivo14.Length == 0 && Pref(await Api("/api/sis/preferencias")).GetProperty("PERSONALIZADA").GetBoolean()) motivo14 = "voltar ao padrao: a preferencia continuou personalizada";
            }
        }
        if (motivo14.Length == 0 && errosJs.Count > 0) motivo14 = "erro de JavaScript: " + errosJs[0];
        if (motivo14.Length == 0 && errosApi.Count > 0) motivo14 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo14 = erro.Message.Split('\n')[0]; }
    Linha(motivo14.Length == 0, "tela inicial e preferencias: periodo, barra D, abrir lancamento e voltar, gravar e voltar ao padrao (" + relogio14.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo14);
    if (motivo14.Length > 0) await Foto("inicio_preferencias");
}

// ---------------------------------------------------------------- 15) Telas menores, menu recolhível e tamanho das letras (04h2e, 27/11/2026)
// Em 1366 x 768 e 1280 x 720 (notebooks comuns), com o menu aberto e recolhido pelo ☰, as telas principais não
// podem ficar mais largas que a janela (as tabelas rolam por dentro). Depois, a preferência "Tamanho das letras" =
// Grande põe a classe fonte-grande na tela e "Voltar ao padrão" tira. Fotos da tela inicial ficam na pasta das fotos.
{
    errosJs.Clear();
    errosApi.Clear();
    var relogio15 = Stopwatch.StartNew();
    var motivo15 = "";
    try
    {
        var telas15 = new[] { "/", "/fin/lancamentos.html?tipo=P", "/fin/lancamento.html?tipo=P", "/banco/extrato.html", "/banco/caixa.html", "/cad/pessoas.html", "/sis/parametros.html?uso=1", "/sis/preferencias.html" };
        foreach (var (larg, alt) in new[] { (1366, 768), (1280, 720) })
        {
            await pagina.SetViewportSizeAsync(larg, alt);
            foreach (var recolhido in new[] { false, true })
            {
                foreach (var tela in telas15)
                {
                    await pagina.GotoAsync(endereco + tela, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                    var esta = await pagina.EvaluateAsync<bool>("() => document.documentElement.classList.contains('menu-recolhido')");
                    if (esta != recolhido) { await pagina.Locator("button.topo-menu").ClickAsync(); }
                    var sobra = await pagina.EvaluateAsync<int>("() => document.documentElement.scrollWidth - document.documentElement.clientWidth");
                    if (sobra > 2 && motivo15.Length == 0) motivo15 = tela + " em " + larg + "x" + alt + (recolhido ? " (menu recolhido)" : "") + " fica " + sobra + " px mais larga que a janela";
                }
                if (tela15Foto(larg, recolhido)) { await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle }); await Foto("visual_inicio_" + larg + (recolhido ? "_recolhido" : "")); }
            }
        }
        bool tela15Foto(int larg, bool recolhido) => larg == 1366;
        // deixa o menu aberto e a janela como estava
        if (await pagina.EvaluateAsync<bool>("() => document.documentElement.classList.contains('menu-recolhido')")) await pagina.Locator("button.topo-menu").ClickAsync();
        await pagina.SetViewportSizeAsync(1366, 900);

        // tamanho das letras
        if (motivo15.Length == 0)
        {
            await pagina.GotoAsync(endereco + "/sis/preferencias.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#pref-FONTE_TAMANHO").SelectOptionAsync("GRANDE");
            await pagina.Locator("#botao-gravar").ClickAsync();
            async Task<string> Ok15(string acao)
            {
                await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); return d && d.querySelector('h2').textContent === 'Gravar?'; }", null, new() { Timeout = 10000 });
                await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
                try { await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === 'Concluído'; }", null, new() { Timeout = 15000 }); }
                catch (TimeoutException) { return acao + ": nao chegou ao Concluido"; }
                await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
                await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                return "";
            }
            motivo15 = await Ok15("letras grandes");
            if (motivo15.Length == 0)
            {
                await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                if (!await pagina.EvaluateAsync<bool>("() => document.documentElement.classList.contains('fonte-grande')")) motivo15 = "letras grandes: a tela nao aumentou";
                else await Foto("visual_inicio_letras_grandes");
            }
            if (motivo15.Length == 0)
            {
                await pagina.GotoAsync(endereco + "/sis/preferencias.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                await pagina.Locator(".linha-preferencia", new() { Has = pagina.Locator("#pref-FONTE_TAMANHO") }).Locator(".botao", new() { HasText = "Voltar ao padrão" }).ClickAsync();
                await pagina.Locator("#botao-gravar").ClickAsync();
                motivo15 = await Ok15("letras ao padrao");
                if (motivo15.Length == 0 && await pagina.EvaluateAsync<bool>("() => document.documentElement.classList.contains('fonte-grande')")) motivo15 = "voltar ao padrao: as letras continuaram grandes";
            }
        }
        if (motivo15.Length == 0 && errosJs.Count > 0) motivo15 = "erro de JavaScript: " + errosJs[0];
        if (motivo15.Length == 0 && errosApi.Count > 0) motivo15 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo15 = erro.Message.Split('\n')[0]; }
    Linha(motivo15.Length == 0, "telas menores (1366x768 e 1280x720, menu aberto e recolhido), tamanho das letras (" + relogio15.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo15);
    if (motivo15.Length > 0) await Foto("telas_menores");
}

// ---------------------------------------------------------------- 16) Calendário da agenda (04h3, 27/11/2026)
// Lista > Calendário; no Mês, a grade de segunda a domingo tem 1 quadro por dia do mês e a soma do D dos quadros bate
// com o D da barra; clique num quadro com conta abre a lista só dele (barra "Mostrando") e Voltar ao calendário volta;
// abrir o lançamento pela lista do quadro e voltar pela ficha cai de novo na lista do quadro, e Esc volta ao calendário;
// Ano = 12 quadros; Vários anos = uma faixa por ano; a dica do quadro traz "Maiores contas". Fotos em 1366 x 768.
{
    errosJs.Clear();
    errosApi.Clear();
    var relogio16 = Stopwatch.StartNew();
    var motivo16 = "";
    try
    {
        async Task EsperarCal16() =>
            await pagina.WaitForFunctionAsync("() => { const c = document.getElementById('contagem-calendario'); return c && c.textContent && c.textContent !== 'Buscando…' && !document.getElementById('cartao-calendario').hidden; }", null, new() { Timeout = 20000 });
        async Task EsperarLista16() =>
            await pagina.WaitForFunctionAsync("() => { const c = document.getElementById('contagem'); return c && c.textContent && c.textContent !== 'Buscando…' && !document.getElementById('cartao-lista').hidden; }", null, new() { Timeout = 20000 });

        await pagina.SetViewportSizeAsync(1366, 768);
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (await pagina.Locator("#visao-lista").GetAttributeAsync("aria-pressed") != "true") { await pagina.Locator("#visao-lista").ClickAsync(); await EsperarLista16(); }
        await pagina.Locator("#periodo").SelectOptionAsync("MES");
        await pagina.Locator("#periodo-hoje").ClickAsync();
        await EsperarLista16();
        await pagina.Locator("#visao-calendario").ClickAsync();
        await EsperarCal16();

        // a) mês: um quadro por dia e o D bate com a barra
        var diasMes = DateTime.DaysInMonth(DateTime.Today.Year, DateTime.Today.Month);
        var quadros = await pagina.Locator("#calendario .cal-quadro:not(.cal-fora)").CountAsync();
        if (quadros != diasMes) motivo16 = "mes: esperava " + diasMes + " quadros, vieram " + quadros;
        if (motivo16.Length == 0 && await pagina.Locator("#calendario .cal-hoje").CountAsync() != 1) motivo16 = "mes: o dia de hoje nao esta em destaque";
        if (motivo16.Length == 0)
        {
            var barraD = (await pagina.Locator("#valor-d").InnerTextAsync()).Trim();
            if (barraD != "—" && !await pagina.Locator("#quadro-d").IsHiddenAsync())
            {
                var somaD = await pagina.EvaluateAsync<string>("() => { let t = 0; for (const e of document.querySelectorAll('#calendario .cal-linha')) if (e.firstChild.textContent === 'D') t += Util.lerMoeda(e.lastChild.textContent); return Util.moeda(t); }");
                if (somaD != barraD) motivo16 = "mes: soma do D dos quadros " + somaD + " diferente da barra " + barraD;
            }
        }
        if (motivo16.Length == 0) await Foto("visual_calendario_mes_1366");

        // b) clique num quadro com conta > lista do quadro > lançamento > voltar > Esc
        var comConta = pagina.Locator("#calendario button.cal-quadro");
        if (motivo16.Length == 0 && await comConta.CountAsync() > 0)
        {
            var de = await comConta.First.GetAttributeAsync("data-de");
            await pagina.WaitForFunctionAsync("() => { const b = document.querySelector('#calendario button.cal-quadro'); return b && b.dataset.dica && b.dataset.dica.startsWith('Maiores contas'); }", null, new() { Timeout = 20000 });
            await comConta.First.ClickAsync();
            await EsperarLista16();
            if (await pagina.Locator("#barra-recorte").IsHiddenAsync()) motivo16 = "quadro: a barra 'Mostrando' nao apareceu";
            var fora = await pagina.EvaluateAsync<int>("(de) => [...document.querySelectorAll('#linhas tr.linha-dia .dia-titulo')].filter(e => !e.textContent.includes(de.split('-').reverse().join('/'))).length", de);
            if (motivo16.Length == 0 && fora > 0) motivo16 = "quadro: a lista trouxe outros dias alem de " + de;
            if (motivo16.Length == 0)
            {
                await pagina.Locator("#linhas tr.clicavel").First.ClickAsync();
                await pagina.WaitForURLAsync("**/fin/lancamento.html**", new() { Timeout = 20000 });
                await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                await pagina.Locator("#link-voltar").ClickAsync();
                await pagina.WaitForURLAsync(endereco + "/", new() { Timeout = 20000 });
                await EsperarLista16();
                if (await pagina.Locator("#barra-recorte").IsHiddenAsync()) motivo16 = "voltar da ficha: nao caiu na lista do quadro";
            }
            if (motivo16.Length == 0)
            {
                await pagina.EvaluateAsync("() => document.getElementById('contagem-calendario').textContent = ''");
                await pagina.Keyboard.PressAsync("Escape");
                await EsperarCal16();
            }
        }

        // c) ano e vários anos
        if (motivo16.Length == 0)
        {
            await pagina.EvaluateAsync("() => document.getElementById('contagem-calendario').textContent = ''");
            await pagina.Locator("#periodo").SelectOptionAsync("ANO");
            await EsperarCal16();
            var meses = await pagina.Locator("#calendario .cal-mes").CountAsync();
            if (meses != 12) motivo16 = "ano: esperava 12 quadros, vieram " + meses;
            else await Foto("visual_calendario_ano_1366");
        }
        if (motivo16.Length == 0)
        {
            await pagina.EvaluateAsync("() => document.getElementById('contagem-calendario').textContent = ''");
            await pagina.Locator("#periodo").SelectOptionAsync("ANOS");
            await EsperarCal16();
            var anos = await pagina.Locator("#anos").InputValueAsync();
            var faixas = await pagina.Locator("#calendario .cal-faixa-ano").CountAsync();
            if (faixas.ToString() != anos) motivo16 = "varios anos: esperava " + anos + " faixas, vieram " + faixas;
            else await Foto("visual_calendario_anos_1366");
        }
        // deixa como estava: mês, em lista
        await pagina.Locator("#periodo").SelectOptionAsync("MES");
        await pagina.Locator("#visao-lista").ClickAsync();
        await pagina.SetViewportSizeAsync(1366, 900);
        if (motivo16.Length == 0 && errosJs.Count > 0) motivo16 = "erro de JavaScript: " + errosJs[0];
        if (motivo16.Length == 0 && errosApi.Count > 0) motivo16 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo16 = erro.Message.Split('\n')[0]; }
    Linha(motivo16.Length == 0, "calendario da agenda: mes, clique no quadro, voltar por nivel, ano e varios anos (" + relogio16.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo16);
    if (motivo16.Length > 0) await Foto("calendario");
}

// ---------------------------------------------------------------- 17) Tema claro/escuro e contraste (04h4, 27/11/2026)
// Cada tela principal, nos dois temas: todo texto visível tem contraste WCAG AA com o fundo real atrás dele
// (4,5:1 texto comum, 3:1 texto grande). Depois, a preferência Tema = Sempre escuro pelo caminho do usuário põe
// data-tema="escuro" na tela (fotos no escuro) e "Voltar ao padrão" devolve. Na impressão vale sempre o claro.
{
    errosJs.Clear();
    errosApi.Clear();
    var relogio17 = Stopwatch.StartNew();
    var motivo17 = "";
    const string auditoria17 = """
        () => {
          const rgb = (s) => { const m = s.match(/[\d.]+/g); if (!m) return null; const v = m.map(Number);
            if (s.startsWith('color(')) { const a = v.slice(0, 3).map((x) => x * 255); return v.length > 3 ? [...a, v[3]] : a; } return v; };
          const lin = (c) => { c /= 255; return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; };
          const L = (c) => 0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2]);
          const fundo = (el) => { for (let e = el; e; e = e.parentElement) { const b = rgb(getComputedStyle(e).backgroundColor); if (b && (b.length < 4 || b[3] > 0.5)) return b; } return [255, 255, 255]; };
          for (const el of document.querySelectorAll('body *')) {
            if (![...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim())) continue;
            const cs = getComputedStyle(el); const r = el.getBoundingClientRect();
            if (cs.visibility === 'hidden' || cs.display === 'none' || r.width === 0 || r.height === 0 || +cs.opacity < 0.6) continue;
            if (el.closest('[disabled], .cal-fora, .cal-zero, option, .linha-estornada, .plano-inativo')) continue;
            const a = L(rgb(cs.color)), c = L(fundo(el)); const razao = (Math.max(a, c) + 0.05) / (Math.min(a, c) + 0.05);
            const grande = parseFloat(cs.fontSize) >= 18.6 || (parseFloat(cs.fontSize) >= 14 && +cs.fontWeight >= 700);
            if (razao < (grande ? 3 : 4.5)) return '"' + el.textContent.trim().slice(0, 30) + '" (' + (String(el.className) || el.tagName) + ') contraste ' + razao.toFixed(2);
          }
          return '';
        }
        """;
    try
    {
        var telas17 = new[] { "/", "/fin/lancamentos.html?tipo=P", "/fin/lancamentos.html?tipo=R", "/fin/lancamento.html?tipo=R", "/banco/extrato.html", "/banco/transferencias.html", "/banco/caixa.html", "/cad/pessoas.html", "/cad/plano-contas.html", "/sis/usuarios.html", "/sis/parametros.html?uso=1", "/sis/versoes.html", "/sis/preferencias.html" };
        foreach (var tela in telas17)
        {
            await pagina.GotoAsync(endereco + tela, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.WaitForTimeoutAsync(300);
            foreach (var tema in new[] { "claro", "escuro" })
            {
                await pagina.EvaluateAsync("(t) => document.documentElement.dataset.tema = t", tema);
                var achado = await pagina.EvaluateAsync<string>(auditoria17);
                if (achado.Length > 0 && motivo17.Length == 0) motivo17 = tela + " no tema " + tema + ": " + achado;
            }
        }
        // impressão: o escuro só vale na tela
        if (motivo17.Length == 0)
        {
            await pagina.EmulateMediaAsync(new() { Media = Media.Print });
            var fundoImpresso = await pagina.EvaluateAsync<string>("() => getComputedStyle(document.body).backgroundColor");
            await pagina.EmulateMediaAsync(new() { Media = Media.Screen });
            if (fundoImpresso != "rgb(244, 244, 243)") motivo17 = "impressao no tema escuro nao saiu clara (fundo " + fundoImpresso + ")";
        }
        // preferência Tema = Sempre escuro, pelo caminho do usuário, e volta ao padrão
        async Task<string> Ok17(string acao)
        {
            await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); return d && d.querySelector('h2').textContent === 'Gravar?'; }", null, new() { Timeout = 10000 });
            await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
            try { await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === 'Concluído'; }", null, new() { Timeout = 15000 }); }
            catch (TimeoutException) { return acao + ": nao chegou ao Concluido"; }
            await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            return "";
        }
        if (motivo17.Length == 0)
        {
            await pagina.EmulateMediaAsync(new() { ColorScheme = ColorScheme.Light });
            await pagina.GotoAsync(endereco + "/sis/preferencias.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#pref-TEMA").SelectOptionAsync("ESCURO");
            await pagina.Locator("#botao-gravar").ClickAsync();
            motivo17 = await Ok17("tema escuro");
            if (motivo17.Length == 0 && await pagina.EvaluateAsync<string>("() => document.documentElement.dataset.tema") != "escuro") motivo17 = "tema escuro: a tela nao trocou ao gravar";
        }
        if (motivo17.Length == 0)
        {
            foreach (var (tela, foto) in new[] { ("/", "visual_escuro_inicio"), ("/fin/lancamentos.html?tipo=R", "visual_escuro_lista"), ("/fin/lancamento.html?tipo=R", "visual_escuro_ficha") })
            {
                await pagina.GotoAsync(endereco + tela, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                if (await pagina.EvaluateAsync<string>("() => document.documentElement.dataset.tema") != "escuro" && motivo17.Length == 0) motivo17 = tela + ": abriu fora do tema escuro";
                await Foto(foto);
            }
            await pagina.GotoAsync(endereco + "/sis/preferencias.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator(".linha-preferencia", new() { Has = pagina.Locator("#pref-TEMA") }).Locator(".botao", new() { HasText = "Voltar ao padrão" }).ClickAsync();
            await pagina.Locator("#botao-gravar").ClickAsync();
            var volta = await Ok17("tema ao padrao");
            if (motivo17.Length == 0) motivo17 = volta;
            if (motivo17.Length == 0 && await pagina.EvaluateAsync<string>("() => document.documentElement.dataset.tema") != "claro") motivo17 = "voltar ao padrao (Windows claro): a tela continuou escura";
        }
        if (motivo17.Length == 0 && errosJs.Count > 0) motivo17 = "erro de JavaScript: " + errosJs[0];
        if (motivo17.Length == 0 && errosApi.Count > 0) motivo17 = "API respondeu " + errosApi[0];
    }
    catch (Exception erro) { motivo17 = erro.Message.Split('\n')[0]; }
    Linha(motivo17.Length == 0, "tema claro/escuro: contraste em " + 13 + " telas nos dois temas, impressao clara, preferencia Tema (" + relogio17.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo17);
    if (motivo17.Length > 0) await Foto("tema");
}

// ---------------------------------------------------------------- 18) Ajudas e links (04h4, 27/11/2026)
// Toda tela do menu e toda ficha tem a sua ajuda (data-ajuda no <body>) e o arquivo existe; os links dentro das
// ajudas levam a uma página que existe. A ajuda exclusiva do administrador geral (geral:...) sai pela API e fica fora.
{
    var relogio18 = Stopwatch.StartNew();
    var motivos18 = new List<string>();
    try
    {
        var ajudas = new HashSet<string>();
        foreach (var tela in telas)
        {
            var caminho = "/" + tela.Split('?')[0];
            var ajuda = await pagina.EvaluateAsync<string>("""
                async (u) => { const t = await (await fetch(u)).text(); const m = t.match(/<body[^>]*data-ajuda="([^"]*)"/); return m ? m[1] : ''; }
                """, caminho);
            if (ajuda.Length == 0) motivos18.Add(caminho + " sem ajuda (data-ajuda)");
            else if (!ajuda.StartsWith("geral:")) ajudas.Add(ajuda);
        }
        foreach (var ajuda in ajudas)
        {
            var erro = await pagina.EvaluateAsync<string>("""
                async (nome) => {
                  const r = await fetch('/ajuda/' + nome + '.html'); if (!r.ok) return 'ajuda ' + nome + ' nao existe (' + r.status + ')';
                  const t = await r.text(); const ruins = [];
                  for (const m of t.matchAll(/href="([^"#]+)/g)) {
                    const u = m[1]; if (/^(https?:|mailto:)/.test(u)) continue;
                    const alvo = new URL(u, location.origin + '/ajuda/').pathname;
                    const s = await fetch(alvo, { method: 'HEAD' }); if (!s.ok) ruins.push(u);
                  }
                  return ruins.length ? 'ajuda ' + nome + ': link quebrado ' + ruins.join(', ') : '';
                }
                """, ajuda);
            if (erro.Length > 0) motivos18.Add(erro);
        }
        Linha(motivos18.Count == 0, "ajudas: " + telas.Count + " telas com ajuda, " + ajudas.Count + " paginas e seus links (" + relogio18.Elapsed.TotalSeconds.ToString("0.0") + " s)", string.Join("; ", motivos18));
    }
    catch (Exception erro) { Linha(false, "ajudas e links", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 19) Ambiente de teste (P28d, 28/11/2026)
// A faixa depende do parâmetro AMBIENTE (banco). Para não mexer no banco, o teste troca só no navegador a resposta
// do /api/identidade para "TESTE" e confere a tela; depois tira a troca e confere que a faixa some.
{
    try
    {
        var ident = await Api("/api/identidade");
        var ambienteReal = ident.GetProperty("dados").TryGetProperty("ambiente", out var amb) ? amb.GetString() ?? "" : "";
        Linha(ambienteReal == "PRODUCAO", "ambiente: /api/identidade do LOCAL responde PRODUCAO", ambienteReal);
        await pagina.GotoAsync(endereco + "/");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        Linha(await pagina.Locator("#faixa-ambiente").CountAsync() == 0, "ambiente: sem faixa em PRODUCAO");

        await pagina.RouteAsync("**/api/identidade", async rota =>
        {
            var resposta = await rota.FetchAsync();
            var json = System.Text.Json.Nodes.JsonNode.Parse(await resposta.TextAsync())!;
            json["dados"]!["ambiente"] = "TESTE";
            await rota.FulfillAsync(new() { Response = resposta, Body = json.ToJsonString() });
        });
        foreach (var (caminho, nome) in new[] { ("/", "inicio"), ("/fin/lancamentos.html?tipo=R", "lista"), ("/login.html", "login") })
        {
            await pagina.GotoAsync(endereco + caminho);
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            var faixa = pagina.Locator("#faixa-ambiente");
            var temFaixa = await faixa.CountAsync() == 1 && await faixa.IsVisibleAsync();
            var texto = temFaixa ? (await faixa.InnerTextAsync()).Trim() : "";
            var titulo = await pagina.TitleAsync();
            Linha(temFaixa && texto.StartsWith("AMBIENTE DE TESTE") && titulo.StartsWith("[TESTE] "), "ambiente TESTE (" + nome + "): faixa e [TESTE] no titulo", texto + " | " + titulo);
            if (nome == "lista" && temFaixa)
            {
                await pagina.EvaluateAsync("() => window.scrollTo(0, 600)");
                await pagina.WaitForTimeoutAsync(300);
                var caixaFaixa = await faixa.BoundingBoxAsync();
                var caixaTopo = await pagina.Locator("#topo").BoundingBoxAsync();
                var ok = caixaFaixa is not null && Math.Abs(caixaFaixa.Y) < 1 && caixaTopo is not null && caixaTopo.Y >= caixaFaixa.Height - 1;
                Linha(ok, "ambiente TESTE: faixa parada no alto ao rolar e o topo logo abaixo",
                      "faixa y=" + caixaFaixa?.Y.ToString("0") + " alt=" + caixaFaixa?.Height.ToString("0") + " topo y=" + caixaTopo?.Y.ToString("0"));
                await pagina.EvaluateAsync("() => window.scrollTo(0, 0)");
                await Foto("visual_ambiente_teste_lista");
            }
        }
        await pagina.UnrouteAsync("**/api/identidade");
        await pagina.GotoAsync(endereco + "/");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        Linha(await pagina.Locator("#faixa-ambiente").CountAsync() == 0 && !(await pagina.TitleAsync()).StartsWith("[TESTE]"), "ambiente: sem a troca, a faixa some");
    }
    catch (Exception erro) { Linha(false, "ambiente de teste (faixa)", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 20) Conciliação: lançar pela linha e regras (04i4d, 02/12/2026)
// Só leitura (não grava: o LOCAL tem o extrato real da Orion e a gravação já é conferida pelo teste SQL
// sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql). Conta "Sicredi Orion", ago a out/2026, "Sem par":
// abre a primeira linha, "Lançar" abre a ficha com o histórico do extrato, Cancelar; botão "Lançar pelas
// regras" com a contagem; cartão "Regras de classificação" carrega; "Nova regra" abre a janela, Cancelar.
{
    errosJs.Clear();
    errosApi.Clear();
    var relogio20 = Stopwatch.StartNew();
    var motivo20 = "";
    try
    {
        long idOrion = 0;
        var saldos20 = await Api("/api/banco/saldos?todas=true&inativas=true");
        foreach (var s in saldos20.GetProperty("dados").EnumerateArray())
            if (s.GetProperty("DESCRICAO").GetString() == "Sicredi Orion") idOrion = s.GetProperty("ID_CONTA").GetInt64();
        if (idOrion == 0) motivo20 = "conta Sicredi Orion nao encontrada (OFX reais do LOCAL: testes/api/04i3b_Importar_OFX_LOCAL.cmd)";

        if (motivo20.Length == 0)
        {
            await pagina.GotoAsync(endereco + "/banco/conciliacao.html?conta=" + idOrion + "&de=2026-08-01&ate=2026-10-31", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#situacoes [data-situacao=SEM_PAR]").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            var primeira = pagina.Locator("#linhas tr.clicavel").First;
            if (await pagina.Locator("#linhas tr.clicavel").CountAsync() == 0) motivo20 = "nenhuma linha sem par na Orion (ago a out/2026)";
            else
            {
                await primeira.ClickAsync();
                var lancar = pagina.Locator("#linhas tr.linha-detalhe button", new() { HasText = "Lançar" });
                await lancar.First.ClickAsync();
                var ficha = pagina.Locator("dialog.janela", new() { HasText = "Lançar " });
                await ficha.WaitForAsync(new() { Timeout = 10000 });
                await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                var historico = await ficha.Locator("label.campo", new() { HasText = "Histórico *" }).Locator("input").InputValueAsync();
                if (historico.Trim().Length == 0) motivo20 = "ficha do lancar sem o historico do extrato";
                await Foto("visual_conciliacao_lancar");
                await ficha.Locator(".janela-botoes .botao", new() { HasText = "Cancelar" }).ClickAsync();
                if (await pagina.Locator("dialog.janela").CountAsync() > 0) motivo20 = motivo20.Length > 0 ? motivo20 : "a ficha do lancar nao fechou no Cancelar";
            }
        }
        if (motivo20.Length == 0 && !(await pagina.Locator("#lancar-regras").InnerTextAsync()).StartsWith("Lançar pelas regras ("))
            motivo20 = "botao Lancar pelas regras sem a contagem";
        if (motivo20.Length == 0)
        {
            await pagina.Locator("#mostrar-regras").ClickAsync();
            await pagina.Locator("#cartao-regras").WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 10000 });
            await pagina.WaitForFunctionAsync("() => document.querySelector('#contagem-regras').textContent !== 'Buscando…'", null, new() { Timeout = 10000 });
            if (await pagina.Locator("#nova-regra").IsVisibleAsync())
            {
                await pagina.Locator("#nova-regra").ClickAsync();
                var janelaRegra = pagina.Locator("dialog.janela", new() { HasText = "Nova regra de classificação" });
                await janelaRegra.WaitForAsync(new() { Timeout = 10000 });
                await janelaRegra.Locator(".janela-botoes .botao", new() { HasText = "Cancelar" }).ClickAsync();
            }
            var j20 = await JanelaAberta();
            if (j20 is not null) motivo20 = "janela aberta: " + j20.Value.Titulo + ": " + j20.Value.Texto;
        }
        if (motivo20.Length == 0 && errosJs.Count > 0) motivo20 = "erro de JavaScript: " + errosJs[0];
        if (motivo20.Length == 0 && errosApi.Count > 0) motivo20 = "API respondeu " + errosApi[0];
        if (motivo20.Length > 0) await Foto("falha_conciliacao_04i4");
        Linha(motivo20.Length == 0, "conciliacao: Lancar pela linha (ficha), Lancar pelas regras e Regras de classificacao (" + relogio20.Elapsed.TotalSeconds.ToString("0.0") + " s)", motivo20);
    }
    catch (Exception erro) { await Foto("falha_conciliacao_04i4"); Linha(false, "conciliacao: lancar e regras", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 21) Módulos e telas só do nível 2 (P30, 05/12/2026)
// O usuário dos testes é nível 1: a tela Sistema › Módulos e telas não está no menu dele, a API recusa a
// lista, a gravação e o histórico, e o aviso de telas novas vem vazio. Não grava nada (a gravação é conferida
// pelo teste SQL sql/testes/SIS/P30_Homologacao_Modulos.sql; a tela em si o Celso confere como nível 2).
{
    errosJs.Clear();
    errosApi.Clear();
    var motivo21 = "";
    try
    {
        var menu21 = await Api("/api/menu");
        foreach (var l in menu21.GetProperty("dados").EnumerateArray())
            if (l.TryGetProperty("CAMINHO", out var c) && c.GetString() == "sis/modulos.html") motivo21 = "Modulos e telas aparece no menu do nivel 1";
        var lista21 = await Api("/api/sis/modulos");
        if (motivo21.Length == 0 && lista21.GetProperty("sucesso").GetBoolean()) motivo21 = "a lista de modulos respondeu para o nivel 1";
        var hist21 = await Api("/api/sis/modulos/historico");
        if (motivo21.Length == 0 && hist21.GetProperty("sucesso").GetBoolean()) motivo21 = "o historico respondeu para o nivel 1";
        var pend21 = await Api("/api/sis/modulos/pendentes");
        if (motivo21.Length == 0 && (!pend21.GetProperty("sucesso").GetBoolean() || pend21.GetProperty("dados").GetArrayLength() != 0))
            motivo21 = "aviso de telas novas nao veio vazio para o nivel 1";
        var grava21 = await pagina.EvaluateAsync<JsonElement>(@"async () => {
            const r = await fetch('/api/sis/modulos/gravar/conferir', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-CMJ': '1' },
              body: JSON.stringify({ tipo: 'MODULO', codigo: 'FIN', habilitado: false, soTeste: false, motivo: 'teste', cascata: false }) });
            return await r.json(); }");
        if (motivo21.Length == 0 && grava21.GetProperty("sucesso").GetBoolean()) motivo21 = "a previa de desligar respondeu para o nivel 1";
        if (motivo21.Length == 0 && errosApi.Count > 0) motivo21 = "API respondeu " + errosApi[0];
        Linha(motivo21.Length == 0, "modulos e telas: so o nivel 2 (menu, lista, historico, previa e aviso de telas novas)", motivo21);
    }
    catch (Exception erro) { Linha(false, "modulos e telas: so o nivel 2", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 22) Índices e reajuste das parcelas de venda (P33a3, 06/12/2026)
// Não grava nada: na tela de índices abre "Informar o mês", digita a variação e confere o número (prévia);
// na tela de reajuste faz a prévia do último mês do índice e baixa a planilha do mês seguinte (uma aba por
// empresa), que fica em pastaSaida para conferência e é aberta aqui (abas, cabeçalho e linhas).
{
    errosJs.Clear();
    errosApi.Clear();
    var motivo22 = "";
    try
    {
        await pagina.GotoAsync(endereco + "/cad/indices.html");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        await pagina.WaitForFunctionAsync("() => document.querySelector('#contagem').textContent !== 'Buscando…' && document.querySelector('#contagem').textContent !== ''", null, new() { Timeout = 15000 });
        if (await pagina.Locator("#linhas tr").CountAsync() == 0) motivo22 = "lista de meses do indice vazia";
        if (motivo22.Length == 0 && await pagina.Locator("#botao-informar").IsVisibleAsync())
        {
            await pagina.Locator("#botao-informar").ClickAsync();
            var jan = pagina.Locator("dialog.janela", new() { HasText = "Informar" });
            await jan.WaitForAsync(new() { Timeout = 10000 });
            await jan.Locator("label.campo", new() { HasText = "Variação do mês" }).Locator("input").FillAsync("0,25");
            await jan.Locator(".janela-botoes .botao", new() { HasText = "Ver o número" }).ClickAsync();
            await jan.Locator(".aviso-faixa").WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 10000 });
            var txt = await jan.Locator(".aviso-faixa").InnerTextAsync();
            if (!txt.Contains("nada foi gravado")) motivo22 = "previa do indice sem o numero: " + txt;
            await Foto("visual_indices_informar");
            await jan.Locator(".janela-botoes .botao", new() { HasText = "Cancelar" }).ClickAsync();
        }
        await pagina.GotoAsync(endereco + "/fin/reajuste.html");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        if (motivo22.Length == 0)
        {
            await pagina.Locator("#botao-previa").ClickAsync();
            await pagina.Locator("#previa-mensagem").WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 30000 });
            var j22 = await JanelaAberta();
            if (j22 is not null) motivo22 = "janela aberta na previa: " + j22.Value.Titulo + ": " + j22.Value.Texto;
            else if (await pagina.Locator("#quadro-lista").IsVisibleAsync() && await pagina.Locator("#linhas tr").CountAsync() == 0) motivo22 = "previa sem linhas";
            await Foto("visual_reajuste_previa");
        }
        if (motivo22.Length == 0 && await pagina.Locator("#botao-planilha").IsVisibleAsync())
        {
            await pagina.Locator("#mes-planilha").FillAsync(DateTime.Today.AddMonths(1).ToString("yyyy-MM"));
            await pagina.Locator("#por-empresa").CheckAsync();
            var baixado = await pagina.RunAndWaitForDownloadAsync(() => pagina.Locator("#botao-planilha").ClickAsync(), new() { Timeout = 30000 });
            var pastaSaida = config.TryGetProperty("pastaSaida", out var ps) ? ps.GetString()! : pastaFotos;
            Directory.CreateDirectory(pastaSaida);
            var arquivo22 = Path.Combine(pastaSaida, "Parcelas_venda_teste.xlsx");
            await baixado.SaveAsAsync(arquivo22);
            using var zip = System.IO.Compression.ZipFile.OpenRead(arquivo22);
            var abas = zip.Entries.Count(e => e.FullName.StartsWith("xl/worksheets/sheet"));
            string Ler(string nome) { using var s = new StreamReader(zip.GetEntry(nome)!.Open()); return s.ReadToEnd(); }
            var aba1 = zip.GetEntry("xl/worksheets/sheet1.xml") is null ? "" : Ler("xl/worksheets/sheet1.xml");
            if (abas < 1 || !aba1.Contains("Cliente") || !aba1.Contains("Vencimento")) motivo22 = "planilha sem a aba ou sem o cabecalho";
            Console.WriteLine("       planilha: " + arquivo22 + " (" + abas + " aba(s), " + new FileInfo(arquivo22).Length + " bytes)");
        }
        if (motivo22.Length == 0 && errosJs.Count > 0) motivo22 = "erro de JavaScript: " + errosJs[0];
        if (motivo22.Length == 0 && errosApi.Count > 0) motivo22 = "API respondeu " + errosApi[0];
        if (motivo22.Length > 0) await Foto("falha_reajuste_p33a3");
        Linha(motivo22.Length == 0, "indices e reajuste: informar o mes (previa), previa do reajuste e planilha .xlsx", motivo22);
    }
    catch (Exception erro) { await Foto("falha_reajuste_p33a3"); Linha(false, "indices e reajuste", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 23) Livro caixa contábil (P33b4, 06/12/2026)
// Pelo caminho do usuário, no mês anterior: o livro carrega; a planilha baixa e abre (aba Resumo, ou .zip com
// um .xlsx por empresa); saldo de abertura de teste (empresa sem saldo, 31/12/2021): incluir, alterar e
// excluir (sobra só a auditoria); entrega MANUAL de uma empresa com anexo: gravar, baixar o arquivo entregue
// e cancelar com motivo (fica cancelada). Entrega por EMAIL só com "livroTestarEmail": true no config.json
// (no LOCAL vai só para o EMAIL_TESTE; ligar só para uma conferência pontual).
{
    errosJs.Clear();
    errosApi.Clear();
    var motivo23 = "";
    var passo23 = "abrir";
    var pastaSaida23 = config.TryGetProperty("pastaSaida", out var ps23) ? ps23.GetString()! : pastaFotos;
    Directory.CreateDirectory(pastaSaida23);
    async Task<string> Ok23(string acao, string pergunta)
    {
        try { await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === t; }", pergunta, new() { Timeout = 10000 }); }
        catch (TimeoutException) { var j = await JanelaAberta(); return acao + ": esperava \"" + pergunta + "\", veio " + (j is null ? "nada" : j.Value.Titulo + ": " + j.Value.Texto); }
        await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
        try { await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && ['Concluído', 'Atenção', 'Erro'].includes(h.textContent); }", null, new() { Timeout = 30000 }); }
        catch (TimeoutException) { return acao + ": nao chegou ao Concluido"; }
        var fim = await JanelaAberta();
        await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        await pagina.WaitForTimeoutAsync(300);
        return fim?.Titulo == "Concluído" ? "" : acao + ": " + fim?.Titulo + ": " + fim?.Texto;
    }
    // baixa pelo botão; se em vez do download abrir uma janela (recusa, erro), devolve o texto dela
    async Task<(string Arquivo, string Motivo)> Baixar23(ILocator botao, string nome)
    {
        var espera = pagina.WaitForDownloadAsync(new() { Timeout = 90000 });
        await botao.ClickAsync();
        for (var i = 0; i < 180 && !espera.IsCompleted; i++)
        {
            var j = await JanelaAberta();
            if (j is not null) return ("", nome + ": janela " + j.Value.Titulo + ": " + j.Value.Texto);
            await Task.WhenAny(espera, Task.Delay(500));
        }
        if (!espera.IsCompleted) return ("", nome + ": o download nao veio em 90 s");
        var d = await espera;
        var arq = Path.Combine(pastaSaida23, nome + Path.GetExtension(d.SuggestedFilename));
        await d.SaveAsAsync(arq);
        Console.WriteLine("       " + nome + ": " + arq + " (" + new FileInfo(arq).Length + " bytes)");
        return (arq, "");
    }
    string AbrirXlsx(string arquivo)
    {
        using var zip = System.IO.Compression.ZipFile.OpenRead(arquivo);
        if (zip.Entries.Any(e => e.FullName.EndsWith(".xlsx")))   // .zip com um arquivo por empresa
            return zip.Entries.All(e => e.FullName.EndsWith(".xlsx")) ? "" : "zip com arquivo que nao e .xlsx";
        var wb = zip.GetEntry("xl/workbook.xml");
        if (wb is null) return "arquivo nao e .xlsx";
        using var s = new StreamReader(wb.Open());
        return s.ReadToEnd().Contains("name=\"Resumo\"") ? "" : "planilha sem a aba Resumo";
    }
    try
    {
        await pagina.GotoAsync(endereco + "/fin/livro-caixa.html");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var j0 = await JanelaAberta();
        if (j0 is not null) motivo23 = "janela ao abrir: " + j0.Value.Titulo + ": " + j0.Value.Texto;
        else if (await pagina.Locator("#linhas tr").CountAsync() == 0) motivo23 = "livro sem linhas";

        // planilha do livro
        if (motivo23.Length == 0 && await pagina.Locator("#botao-planilha").IsVisibleAsync())
        {
            var (arq, m) = await Baixar23(pagina.Locator("#botao-planilha"), "Livro_caixa_teste");
            motivo23 = m.Length > 0 ? m : AbrirXlsx(arq);
            if (m.Length > 0)
            {
                if (await pagina.Locator("dialog.janela").CountAsync() > 0) await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
                var cru = await pagina.EvaluateAsync<string>("async () => { const q = new URLSearchParams({ de: document.querySelector('#de').value, ate: document.querySelector('#ate').value }); if (document.querySelector('#empresa').value) q.set('idEmpresa', document.querySelector('#empresa').value); const r = await fetch('/api/fin/livro-caixa/planilha?' + q, { headers: { 'X-CMJ': '1' }, credentials: 'same-origin' }); return r.status + ' ' + (r.headers.get('Content-Type') || '') + ' ' + (await r.text()).substring(0, 300); }");
                Console.WriteLine("       resposta da planilha: " + cru);
            }
        }

        passo23 = "abertura: incluir";
        // saldo de abertura de teste: incluir, alterar, excluir
        if (motivo23.Length == 0 && await pagina.Locator("#aba-aberturas").IsVisibleAsync())
        {
            await pagina.Locator("#aba-aberturas").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            if (await pagina.Locator("#botao-abertura-incluir").IsVisibleAsync())
            {
                var ab = await Api("/api/fin/livro-caixa/aberturas");
                var comSaldo = ab.GetProperty("dados").EnumerateArray()
                    .Where(x => !x.TryGetProperty("ID_CONTA", out var c) || c.ValueKind == JsonValueKind.Null || (c.ValueKind == JsonValueKind.Number && c.GetInt32() == 0))
                    .Select(x => x.GetProperty("ID_EMPRESA").GetInt32().ToString()).ToHashSet();
                await pagina.Locator("#botao-abertura-incluir").ClickAsync();
                var jan = pagina.Locator("dialog.janela", new() { HasText = "Novo saldo de abertura" });
                await jan.WaitForAsync(new() { Timeout = 15000 });
                var selEmp = jan.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^Empresa") }).Locator("select");
                var opcoes = await selEmp.Locator("option").EvaluateAllAsync<string[]>("os => os.map(o => o.value)");
                var livre = opcoes.FirstOrDefault(v => v.Length > 0 && !comSaldo.Contains(v));
                if (livre is null) { motivo23 = "nenhuma empresa sem saldo de abertura para o teste"; await jan.Locator(".janela-botoes .botao", new() { HasText = "Cancelar" }).ClickAsync(); }
                else
                {
                    await selEmp.SelectOptionAsync(livre);
                    await jan.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^Data do saldo") }).Locator("input").FillAsync("2021-12-31");
                    await jan.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^Valor") }).Locator("input").FillAsync("1,23");
                    await jan.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^Observação") }).Locator("input").FillAsync("Teste automatico das telas");
                    await jan.Locator(".janela-botoes .botao-principal").ClickAsync();
                    motivo23 = await Ok23("incluir saldo de abertura", "Gravar?");
                    var linhaAb = pagina.Locator("#aberturas-linhas tr", new() { HasText = "Teste automatico das telas" });
                    if (motivo23.Length == 0 && await linhaAb.CountAsync() != 1) motivo23 = "saldo de abertura incluido nao aparece na lista";
                    if (motivo23.Length == 0)
                    {
                        passo23 = "abertura: alterar";
                        await linhaAb.Locator(".botao", new() { HasText = "Alterar" }).ClickAsync();
                        var jan2 = pagina.Locator("dialog.janela", new() { HasText = "Saldo de abertura:" });
                        await jan2.WaitForAsync(new() { Timeout = 15000 });
                        await jan2.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^Valor") }).Locator("input").FillAsync("2,34");
                        await pagina.Keyboard.PressAsync("Control+s");
                        motivo23 = await Ok23("alterar saldo de abertura (Ctrl+S)", "Gravar?");
                        if (motivo23.Length == 0 && !(await linhaAb.InnerTextAsync()).Contains("2,34")) motivo23 = "valor alterado nao aparece na lista";
                    }
                    if (await linhaAb.CountAsync() == 1)
                    {
                        passo23 = "abertura: excluir";
                        await linhaAb.Locator(".botao", new() { HasText = "Excluir" }).ClickAsync();
                        var m = await Ok23("excluir saldo de abertura", "Excluir o saldo de abertura?");
                        if (motivo23.Length == 0) motivo23 = m;
                        if (motivo23.Length == 0 && await linhaAb.CountAsync() != 0) motivo23 = "saldo de abertura excluido continua na lista";
                    }
                }
            }
        }

        passo23 = "entrega manual";
        // entrega MANUAL (uma empresa), baixar o arquivo entregue e cancelar
        if (motivo23.Length == 0 && await pagina.Locator("#aba-entregas").IsVisibleAsync())
        {
            await pagina.Locator("#aba-livro").ClickAsync();
            var empresas23 = await pagina.Locator("#empresa option").EvaluateAllAsync<string[]>("os => os.map(o => o.value).filter(v => v)");
            if (empresas23.Length == 0) motivo23 = "nenhuma empresa no filtro do livro";
            else
            {
                // espera o livro da empresa voltar (sem isso, "Registrar" vem antes do Mostrar e a tela recusa, com razão)
                // espera o resumo E o livro (o livro pode vir depois do resumo; antes so o resumo era esperado: falha intermitente em 08/12/2026)
                // so a resposta da empresa escolhida: a de uma busca anterior ainda no caminho contava como sendo desta (24/12/2026)
                var espResumo = pagina.WaitForResponseAsync(r => r.Url.Contains("/api/fin/livro-caixa/resumo") && r.Url.Contains("idEmpresa=" + empresas23[0]), new() { Timeout = 30000 });
                var espLivro = pagina.WaitForResponseAsync(r => r.Url.Contains("/api/fin/livro-caixa?") && r.Url.Contains("idEmpresa=" + empresas23[0]), new() { Timeout = 30000 });
                await pagina.Locator("#empresa").SelectOptionAsync(empresas23[0]);
                await Task.WhenAll(espResumo, espLivro);
                await pagina.WaitForTimeoutAsync(800);
                await pagina.Locator("#aba-entregas").ClickAsync();
                await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                if (await pagina.Locator("#botao-entregar").IsVisibleAsync())
                {
                    await pagina.Locator("#botao-entregar").ClickAsync();
                    var jan = pagina.Locator("dialog.janela", new() { HasText = "Entregar o livro caixa" });
                    await jan.WaitForAsync(new() { Timeout = 15000 });
                    await jan.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^Como entregar") }).Locator("select").SelectOptionAsync("MANUAL");
                    await jan.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^Destinatário") }).Locator("input").FillAsync("Teste automatico das telas");
                    await jan.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^Observação") }).Locator("input").FillAsync("Teste automatico das telas");
                    await jan.Locator(".janela-botoes .botao-principal").ClickAsync();
                    motivo23 = await Ok23("entrega MANUAL", "Gravar?");
                    var linhaEn = pagina.Locator("#entregas-linhas tr", new() { HasText = "Teste automatico das telas" }).Filter(new() { Has = pagina.Locator(".situacao-ativo, .situacao-pendente") });
                    if (motivo23.Length == 0 && await linhaEn.CountAsync() < 1) motivo23 = "entrega gravada nao aparece como Entregue";
                    if (motivo23.Length == 0)
                    {
                        var linha1 = linhaEn.First;
                        var (arq, m) = await Baixar23(linha1.Locator(".botao", new() { HasText = "Baixar" }), "Livro_caixa_entregue_teste");
                        motivo23 = m.Length > 0 ? m : AbrirXlsx(arq);
                        await Foto("visual_livro_entregas");
                        if (await linha1.Locator(".botao", new() { HasText = "Cancelar" }).CountAsync() > 0)
                        {
                            passo23 = "entrega: cancelar";
                            await linha1.Locator(".botao", new() { HasText = "Cancelar" }).ClickAsync();
                            var jm = pagina.Locator("dialog.janela", new() { HasText = "Cancelar a entrega?" });
                            await jm.WaitForAsync(new() { Timeout = 10000 });
                            await jm.Locator("textarea").FillAsync("Teste automatico das telas");
                            await jm.Locator(".janela-botoes .botao-principal").ClickAsync();
                            await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && ['Concluído', 'Atenção', 'Erro'].includes(h.textContent); }", null, new() { Timeout = 15000 });
                            var fim = await JanelaAberta();
                            await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
                            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
                            if (motivo23.Length == 0 && fim?.Titulo != "Concluído") motivo23 = "cancelar entrega: " + fim?.Titulo + ": " + fim?.Texto;
                        }
                    }
                    passo23 = "entrega por e-mail";
                    // entrega por EMAIL, só quando pedido no config.json
                    if (motivo23.Length == 0 && config.TryGetProperty("livroTestarEmail", out var te) && te.ValueKind == JsonValueKind.True)
                    {
                        await pagina.Locator("#botao-entregar").ClickAsync();
                        var jan3 = pagina.Locator("dialog.janela", new() { HasText = "Entregar o livro caixa" });
                        await jan3.WaitForAsync(new() { Timeout = 15000 });
                        await jan3.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^E-mails") }).Locator("input").FillAsync("celsofreitas62@gmail.com");
                        await jan3.Locator("label.campo", new() { HasTextRegex = new System.Text.RegularExpressions.Regex("^Observação") }).Locator("input").FillAsync("Teste automatico das telas (e-mail)");
                        await jan3.Locator(".janela-botoes .botao-principal").ClickAsync();
                        motivo23 = await Ok23("entrega por EMAIL", "Enviar?");
                        Console.WriteLine("       entrega por e-mail: " + (motivo23.Length == 0 ? "gravada e na fila (LOCAL: vai so para o EMAIL_TESTE)" : motivo23));
                    }
                }
            }
        }
        if (motivo23.Length == 0 && errosJs.Count > 0) motivo23 = "erro de JavaScript: " + errosJs[0];
        if (motivo23.Length == 0 && errosApi.Count > 0) motivo23 = "API respondeu " + errosApi[0];
        if (motivo23.Length > 0) await Foto("falha_livro_caixa_p33b4");
        Linha(motivo23.Length == 0, "livro caixa: livro, planilha, saldo de abertura (incluir, alterar, excluir), entrega manual (baixar e cancelar)", motivo23);
    }
    catch (Exception erro)
    {
        await Foto("falha_livro_caixa_p33b4");
        try { await pagina.ScreenshotAsync(new() { Path = Path.Combine(pastaSaida23, "falha_livro_caixa_p33b4.png"), FullPage = true }); } catch { }
        try
        {
            var estado = await pagina.EvaluateAsync<string>("() => [...document.querySelectorAll('dialog')].map(d => (d.querySelector('h2') || {}).textContent + ' | ' + d.innerText.substring(0, 200).replace(/\\s+/g, ' ')).join(' || ') + ' ## aba=' + (document.querySelector('.aba[aria-selected=true]') || {}).id + ' entregar visivel=' + !(document.querySelector('#botao-entregar') || {}).hidden + ' empresa=' + document.querySelector('#empresa').value");
            Console.WriteLine("       estado: " + estado);
        }
        catch { }
        Linha(false, "livro caixa (passo: " + passo23 + ")", erro.Message.Split('\n')[0]);
    }
}

// ---------------------------------------------------------------- 24) Código curto das telas e busca do topo (P34, 07/12/2026)
// Pelo caminho do usuário: o Livro caixa mostra FIN-0008 ao lado do caminho e no registro (X-Tela-Codigo);
// Minhas preferências (ficha sem lista) mostra SIS-0022 ao lado do "‹ Voltar"; a busca do topo abre o Livro caixa por "fin8" (Enter)
// e por parte do nome ("livro caixa"); uma tela só do nível 2 (SIS-0004, Módulos e telas) não aparece.
// Não grava nada.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo24 = "livro caixa";
    try
    {
        await pagina.GotoAsync(endereco + "/fin/livro-caixa.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var cod24 = await pagina.Locator(".cabecalho .caminho .codigo-curto-tela").TextContentAsync(new() { Timeout = 10000 });
        if (cod24 != "FIN-0008") throw new Exception("codigo ao lado do caminho = " + cod24);
        var dado24 = await pagina.EvaluateAsync<string>("() => document.body.dataset.codigoTela");
        if (dado24 != "FIN-0008") throw new Exception("data-codigo-tela = " + dado24);

        passo24 = "ficha sem lista";
        await pagina.GotoAsync(endereco + "/sis/preferencias.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var codPref = await pagina.Locator(".cabecalho .codigo-curto-tela").TextContentAsync(new() { Timeout = 10000 });
        if (codPref != "SIS-0022") throw new Exception("preferencias = " + codPref);

        passo24 = "busca pelo codigo";
        var busca24 = pagina.Locator(".topo-busca input");
        await busca24.FillAsync("fin8");
        await pagina.Locator("#busca-telas .busca-telas-item").First.WaitForAsync(new() { Timeout = 5000 });
        await busca24.PressAsync("Enter");
        await pagina.WaitForURLAsync(u => u.Contains("/fin/livro-caixa.html"), new() { Timeout = 15000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);

        passo24 = "busca pelo nome";
        busca24 = pagina.Locator(".topo-busca input");
        await busca24.FillAsync("livro caixa");
        var achou24 = await pagina.Locator("#busca-telas .busca-telas-codigo").AllTextContentsAsync();
        if (!achou24.Contains("FIN-0008")) throw new Exception("nome nao achou FIN-0008: " + string.Join(",", achou24));

        passo24 = "tela nao liberada";
        await busca24.FillAsync("sis-4");
        var vazio24 = await pagina.Locator("#busca-telas .busca-telas-vazio").TextContentAsync(new() { Timeout = 5000 });
        if (vazio24 == null || !vazio24.Contains("SIS-0004")) throw new Exception("SIS-0004 deveria ficar fora: " + vazio24);
        await busca24.PressAsync("Escape");

        var motivo24 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo24.Length == 0, "codigo curto: caminho (FIN-0008), ficha (SIS-0022), busca do topo por codigo e nome, tela nao liberada fora", motivo24);
    }
    catch (Exception erro) { await Foto("falha_codigo_tela_p34"); Linha(false, "codigo curto (passo: " + passo24 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 25) Enter passa para o próximo campo (P36, 07/12/2026)
// Em Minhas preferências (ficha de todos os usuários): Enter no 1º campo vai de campo em campo até o botão
// Gravar, sem abrir janela nem gravar (a preferência ENTER_PROXIMO_CAMPO nasce S). No filtro de uma lista
// (Parceiros), o Enter continua no mesmo campo (Enter = Mostrar). Não grava nada.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo25 = "preferencias";
    try
    {
        await pagina.GotoAsync(endereco + "/sis/preferencias.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var primeiro25 = pagina.Locator("#form-preferencias select, #form-preferencias input").First;
        await primeiro25.WaitForAsync(new() { Timeout = 10000 });
        await primeiro25.FocusAsync();
        var vistos25 = new List<string>();
        var chegou25 = false;
        for (var i = 0; i < 40 && !chegou25; i++)
        {
            await pagina.Keyboard.PressAsync("Enter");
            var ativo25 = await pagina.EvaluateAsync<string>("() => { const a = document.activeElement; return (a.id || a.name || a.tagName) + '|' + (a.matches('button[type=submit]') ? 'GRAVAR' : ''); }");
            if (ativo25.EndsWith("|GRAVAR")) chegou25 = true; else vistos25.Add(ativo25);
            if (await pagina.Locator("dialog[open]").CountAsync() > 0) throw new Exception("o Enter abriu uma janela (gravou?) no campo " + ativo25);
        }
        if (!chegou25) throw new Exception("nao chegou ao Gravar: " + string.Join(", ", vistos25.Take(6)));
        if (vistos25.Count < 2 || vistos25.Distinct().Count() != vistos25.Count) throw new Exception("campos visitados: " + string.Join(", ", vistos25));
        if (!pagina.Url.Contains("/sis/preferencias.html")) throw new Exception("saiu da tela: " + pagina.Url);

        passo25 = "filtro da lista";
        await pagina.GotoAsync(endereco + "/cad/pessoas.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var filtro25 = pagina.Locator("#filtros input[type=search], #filtros input[type=text]").First;
        await filtro25.FocusAsync();
        var antes25 = await pagina.EvaluateAsync<string>("() => document.activeElement.id");
        await pagina.Keyboard.PressAsync("Enter");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var depois25 = await pagina.EvaluateAsync<string>("() => document.activeElement.id");
        if (antes25 != depois25) throw new Exception("no filtro o Enter mudou de campo (" + antes25 + " -> " + depois25 + ")");

        var motivo25 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo25.Length == 0, "enter: passa de campo ate o Gravar sem gravar (" + vistos25.Count + " campos); no filtro continua Mostrar", motivo25);
    }
    catch (Exception erro) { await Foto("falha_enter_p36"); Linha(false, "enter passa de campo (passo: " + passo25 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 26) Projeção das ocorrências na tela inicial (P02e3, 07/12/2026)
// Pelo caminho do usuário, na agenda do mês que vem: caixa "Incluir projeção" marcada (grava a preferência), linhas
// "Projeção" na lista, marca de projeções no calendário, a linha abre a ficha da ocorrência e o "‹ Voltar para a agenda"
// devolve à tela inicial; desmarcada, nenhuma projeção. No fim a preferência volta a ser a de antes. Não grava lançamento.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo26 = "abrir a agenda";
    bool? antes26 = null;
    try
    {
        var mes26 = DateTime.Today.AddMonths(1);
        var estado26 = "{\"visao\":\"LISTA\",\"periodo\":\"MES\",\"ref\":\"" + mes26.ToString("yyyy-MM-05") + "\",\"anos\":2,\"de\":\"\",\"ate\":\"\",\"tipo\":\"\",\"texto\":\"\",\"dia\":\"" + DateTime.Today.ToString("yyyy-MM-dd") + "\"}";
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.EvaluateAsync("(e) => localStorage.setItem('cmj.inicio.estado', e)", estado26);
        await pagina.ReloadAsync(new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var caixa26 = pagina.Locator("#incluir-projecao");
        await caixa26.WaitForAsync(new() { Timeout = 10000 });
        antes26 = await caixa26.IsCheckedAsync();
        if (antes26 != true)
        {
            passo26 = "marcar Incluir projecao";
            await caixa26.CheckAsync();
        }

        passo26 = "linhas de projecao";
        var linha26 = pagina.Locator("#linhas tr.linha-projecao");
        await linha26.First.WaitForAsync(new() { Timeout = 15000 });
        var qtd26 = await linha26.CountAsync();
        var sit26 = await linha26.First.Locator(".situacao-projecao").TextContentAsync();
        if (sit26 != "Projeção") throw new Exception("situacao = " + sit26);
        var num26 = await linha26.First.InnerTextAsync();
        if (!num26.Contains("ocorrência nº")) throw new Exception("linha sem o nº da ocorrencia: " + num26.Replace("\n", " | "));

        passo26 = "calendario";
        await pagina.Locator("#visao-calendario").ClickAsync();
        await pagina.Locator("#calendario .cal-marca-projecao").First.WaitForAsync(new() { Timeout = 15000 });
        await pagina.Locator("#visao-lista").ClickAsync();
        await linha26.First.WaitForAsync(new() { Timeout = 15000 });

        passo26 = "abrir a ficha da ocorrencia";
        await pagina.Locator("#linhas tr.linha-projecao.clicavel").First.ClickAsync();
        await pagina.WaitForURLAsync(u => u.Contains("/fin/ocorrencia.html") && u.Contains("voltar="), new() { Timeout = 15000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var voltar26 = await pagina.Locator("#link-voltar").TextContentAsync(new() { Timeout = 10000 });
        if (voltar26 == null || !voltar26.Contains("agenda")) throw new Exception("link voltar = " + voltar26);
        await pagina.Locator("#link-voltar").ClickAsync();
        await pagina.WaitForURLAsync(u => !u.Contains("/fin/"), new() { Timeout = 15000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        await pagina.Locator("#linhas tr.linha-projecao").First.WaitForAsync(new() { Timeout = 15000 });

        passo26 = "desmarcar Incluir projecao";
        // a lista só é redesenhada depois dos totais de cada dia: espera as linhas de projeção sumirem
        await pagina.Locator("#incluir-projecao").UncheckAsync();
        try { await pagina.Locator("#linhas tr.linha-projecao").First.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 20000 }); }
        catch (TimeoutException) { throw new Exception("desmarcada ainda mostra " + await pagina.Locator("#linhas tr.linha-projecao").CountAsync() + " projecao(oes)"); }
        if (await pagina.Locator("#incluir-projecao").IsCheckedAsync()) throw new Exception("a caixa voltou a ficar marcada");

        var motivo26 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo26.Length == 0, "projecao na tela inicial: " + qtd26 + " linha(s) no mes que vem, calendario, ficha da ocorrencia e volta, desmarcada some", motivo26);
    }
    catch (Exception erro) { await Foto("falha_projecao_p02e3"); Linha(false, "projecao na tela inicial (passo: " + passo26 + ")", erro.Message.Split('\n')[0]); }
    finally
    {
        // a preferência e o período voltam a ser os de antes
        try
        {
            if (antes26 != null)
                await pagina.EvaluateAsync("(v) => fetch('/api/sis/preferencias', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-CMJ': '1' }, body: JSON.stringify({ preferencias: [{ codigo: 'INICIO_INCLUI_PROJECAO', valor: v ? 'S' : 'N' }] }) })", antes26.Value);
            await pagina.EvaluateAsync("() => localStorage.removeItem('cmj.inicio.estado')");
        }
        catch { }
    }
}

// ---------------------------------------------------------------- 27) Menu Saídas (P39a, P42, 13/12/2026)
// Na tela de Feriados, pelo caminho do usuário: o botão "Saídas ▾" abre o menu com Imprimir, Baixar PDF, Baixar Excel e
// Enviar por e-mail; o PDF baixa e começa com %PDF; o Excel baixa com a aba de dados (cabeçalho "Feriado") e a aba de
// filtros; a janela do e-mail abre com a lista de destinatários e é cancelada (nada é enviado). Os arquivos ficam em
// pastaSaida para conferência (Saidas_teste.pdf e .xlsx). A impressão não é clicada (abriria a janela da impressora).
{
    errosJs.Clear();
    errosApi.Clear();
    var passo27 = "abrir feriados";
    try
    {
        var pastaSaida27 = config.TryGetProperty("pastaSaida", out var ps27) ? ps27.GetString()! : pastaFotos;
        Directory.CreateDirectory(pastaSaida27);
        await pagina.GotoAsync(endereco + "/cad/feriados.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var botao27 = pagina.Locator("#botao-saidas");
        await botao27.WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 10000 });
        async Task<ILocator> Menu27()
        {
            await botao27.ClickAsync();
            var m = pagina.Locator(".menu-saidas");
            await m.WaitForAsync(new() { Timeout = 5000 });
            return m;
        }
        passo27 = "menu";
        var menu27 = await Menu27();
        var itens27 = await menu27.Locator(".menu-saidas-item").AllInnerTextsAsync();
        if (itens27.Count != 4) throw new Exception("menu com " + itens27.Count + " item(ns): " + string.Join(", ", itens27));
        await Foto("visual_saidas_menu");

        passo27 = "baixar PDF";
        var d1 = await pagina.RunAndWaitForDownloadAsync(() => menu27.Locator(".menu-saidas-item", new() { HasText = "Baixar PDF" }).ClickAsync(), new() { Timeout = 60000 });
        var pdf27 = Path.Combine(pastaSaida27, "Saidas_teste.pdf");
        await d1.SaveAsAsync(pdf27);
        var ini27 = File.ReadAllBytes(pdf27);
        if (ini27.Length < 1000 || System.Text.Encoding.ASCII.GetString(ini27, 0, 4) != "%PDF") throw new Exception("PDF invalido (" + ini27.Length + " bytes)");
        if (!d1.SuggestedFilename.StartsWith("Feriados_")) throw new Exception("nome do PDF = " + d1.SuggestedFilename);

        passo27 = "baixar Excel";
        menu27 = await Menu27();
        var d2 = await pagina.RunAndWaitForDownloadAsync(() => menu27.Locator(".menu-saidas-item", new() { HasText = "Baixar Excel" }).ClickAsync(), new() { Timeout = 60000 });
        var xlsx27 = Path.Combine(pastaSaida27, "Saidas_teste.xlsx");
        await d2.SaveAsAsync(xlsx27);
        using (var zip27 = System.IO.Compression.ZipFile.OpenRead(xlsx27))
        {
            var abas27 = zip27.Entries.Count(e => e.FullName.StartsWith("xl/worksheets/sheet"));
            using var s27 = new StreamReader(zip27.GetEntry("xl/worksheets/sheet1.xml")!.Open());
            var aba27 = s27.ReadToEnd();
            if (abas27 != 2 || !aba27.Contains("Feriado")) throw new Exception("planilha com " + abas27 + " aba(s) ou sem o cabecalho");
        }

        passo27 = "janela do e-mail";
        menu27 = await Menu27();
        await menu27.Locator(".menu-saidas-item", new() { HasText = "Enviar por e-mail" }).ClickAsync();
        var jan27 = pagina.Locator("dialog.janela-email-saida");
        await jan27.WaitForAsync(new() { Timeout = 10000 });
        var sug27 = await jan27.Locator(".destinatario").CountAsync();
        if (sug27 == 0) throw new Exception("lista de destinatarios vazia");
        await jan27.Locator(".destinatario input[type=checkbox]").First.CheckAsync();
        var para27 = await jan27.Locator("label.campo", new() { HasText = "Para" }).Locator("input").First.InputValueAsync();
        if (!para27.Contains("@")) throw new Exception("marcar na lista nao preencheu o Para");
        await Foto("visual_saidas_email");
        await jan27.Locator(".janela-botoes .botao", new() { HasText = "Cancelar" }).ClickAsync();
        await jan27.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });

        passo27 = "contas a pagar (P39d: Exportar antigo virou Saidas)";
        await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=P", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var botaoP27 = pagina.Locator("#botao-exportar");
        await botaoP27.WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 10000 });
        if (!(await botaoP27.InnerTextAsync()).StartsWith("Saídas")) throw new Exception("botao = " + await botaoP27.InnerTextAsync());
        await botaoP27.ClickAsync();
        var d3 = await pagina.RunAndWaitForDownloadAsync(() => pagina.Locator(".menu-saidas-item", new() { HasText = "Baixar Excel" }).ClickAsync(), new() { Timeout = 90000 });
        if (!d3.SuggestedFilename.StartsWith("Contas_a_pagar") || !d3.SuggestedFilename.EndsWith(".xlsx")) throw new Exception("arquivo = " + d3.SuggestedFilename);
        await d3.SaveAsAsync(Path.Combine(pastaSaida27, "Saidas_contas_a_pagar_teste.xlsx"));

        var motivo27 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Console.WriteLine("       saidas: " + pdf27 + " (" + ini27.Length + " bytes) e " + xlsx27 + "; " + sug27 + " destinatario(s) sugerido(s)");
        Linha(motivo27.Length == 0, "menu Saidas: menu com 4 itens, PDF e Excel baixados, janela do e-mail com a lista (cancelada); contas a pagar com Saidas (Excel)", motivo27);
    }
    catch (Exception erro) { await Foto("falha_saidas_p39a"); Linha(false, "menu Saidas (passo: " + passo27 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 28) Custo por empresa/obra (P39c, 13/12/2026)
// Orion (obra "67 - Orion"), novembro/2026: o quadro mostra o Anterior igual ao Access (R$ 6.877.460,42), o analítico tem
// linhas com acumulado, o sintético tem grupos, e o PDF do analítico baixa pelo menu Saídas (Custo_teste.pdf em pastaSaida).
{
    errosJs.Clear();
    errosApi.Clear();
    var passo28 = "abrir";
    try
    {
        var pastaSaida28 = config.TryGetProperty("pastaSaida", out var ps28) ? ps28.GetString()! : pastaFotos;
        await pagina.GotoAsync(endereco + "/fin/custo.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        passo28 = "filtros";
        var opcao28 = await pagina.EvaluateAsync<string>("() => { const o = [...document.querySelectorAll('#centro option')].find(x => x.textContent.startsWith('67 - Orion')); return o ? o.value : ''; }");
        if (opcao28 == "") throw new Exception("obra 67 - Orion fora da lista");
        await pagina.Locator("#centro").SelectOptionAsync(opcao28);
        await pagina.Locator("#mes").FillAsync("2026-11");
        await pagina.Locator("#mes").DispatchEventAsync("change");
        await pagina.Locator("#botao-mostrar").ClickAsync();
        await pagina.Locator("#quadro").WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 30000 });
        var ant28 = await pagina.Locator("#valor-anterior").InnerTextAsync();
        if (!ant28.Contains("6.877.460,42")) throw new Exception("Anterior = " + ant28);
        var lin28 = await pagina.Locator("#linhas tr").CountAsync();
        if (lin28 < 2) throw new Exception("analitico com " + lin28 + " linha(s)");
        await Foto("visual_custo_analitico");
        passo28 = "sintetico";
        await pagina.Locator("#aba-sintetico").ClickAsync();
        var grp28 = await pagina.Locator("#sintetico tr.linha-grupo").CountAsync();
        if (grp28 < 1) throw new Exception("sintetico sem grupos");
        await Foto("visual_custo_sintetico");
        passo28 = "por plano";
        await pagina.Locator("#aba-plano").ClickAsync();
        var pos28 = await pagina.Locator("#posicao tr").CountAsync();
        if (pos28 != 4) throw new Exception("posicao com " + pos28 + " linha(s)");
        var rec28 = await pagina.Locator("#posicao tr").First.InnerTextAsync();
        if (!rec28.Contains("9.447.244,65")) throw new Exception("receita acumulada = " + rec28);
        var gp28 = await pagina.Locator("#plano tr.linha-grupo").CountAsync();
        var com28 = await pagina.Locator("#plano tr").CountAsync();
        if (gp28 < 2) throw new Exception("por plano com " + gp28 + " grupo(s)");
        await Foto("visual_custo_plano");
        await pagina.Locator("#mostrar-parceiros").UncheckAsync();
        var sem28 = await pagina.Locator("#plano tr").CountAsync();
        if (sem28 >= com28 || await pagina.Locator("#plano tr.linha-parceiro").CountAsync() > 0) throw new Exception("esconder parceiros nao funcionou");
        await Foto("visual_custo_plano_sem_parceiros");
        await pagina.Locator("#mostrar-parceiros").CheckAsync();
        await pagina.Locator("#botao-saidas").ClickAsync();
        var dp28 = await pagina.RunAndWaitForDownloadAsync(() => pagina.Locator(".menu-saidas-item", new() { HasText = "Baixar PDF" }).ClickAsync(), new() { Timeout = 60000 });
        var pdfp28 = Path.Combine(pastaSaida28, "Custo_plano_teste.pdf");
        await dp28.SaveAsAsync(pdfp28);
        if (new FileInfo(pdfp28).Length < 1000) throw new Exception("PDF da aba por plano invalido");
        await pagina.Locator("#aba-analitico").ClickAsync();
        passo28 = "PDF";
        await pagina.Locator("#botao-saidas").ClickAsync();
        var d28 = await pagina.RunAndWaitForDownloadAsync(() => pagina.Locator(".menu-saidas-item", new() { HasText = "Baixar PDF" }).ClickAsync(), new() { Timeout = 60000 });
        var pdf28 = Path.Combine(pastaSaida28, "Custo_teste.pdf");
        await d28.SaveAsAsync(pdf28);
        var b28 = File.ReadAllBytes(pdf28);
        if (b28.Length < 1000 || System.Text.Encoding.ASCII.GetString(b28, 0, 4) != "%PDF") throw new Exception("PDF invalido");
        var motivo28 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo28.Length == 0, "custo por empresa/obra: Orion nov/2026 com Anterior do Access, " + (lin28) + " linha(s), " + grp28 + " grupo(s) no sintetico, " + gp28 + " grupo(s) por plano (" + com28 + "/" + sem28 + " linhas com/sem parceiros), PDFs", motivo28);
    }
    catch (Exception erro) { await Foto("falha_custo_p39c"); Linha(false, "custo por empresa/obra (passo: " + passo28 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 29) Notas fiscais recebidas (P44b, 13/12/2026)
// Orion (obra "67 - Orion"), novembro/2026: a relação traz linhas com o total no quadro igual à soma da lista e o PDF baixa
// pelo menu Saídas (Notas_teste.pdf em pastaSaida).
{
    errosJs.Clear();
    errosApi.Clear();
    var passo29 = "abrir";
    try
    {
        var pastaSaida29 = config.TryGetProperty("pastaSaida", out var ps29) ? ps29.GetString()! : pastaFotos;
        await pagina.GotoAsync(endereco + "/fin/notas-fiscais.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        passo29 = "filtros";
        var opcao29 = await pagina.EvaluateAsync<string>("() => { const o = [...document.querySelectorAll('#centro option')].find(x => x.textContent.startsWith('67 - Orion')); return o ? o.value : ''; }");
        if (opcao29 == "") throw new Exception("obra 67 - Orion fora da lista");
        await pagina.Locator("#centro").SelectOptionAsync(opcao29);
        await pagina.Locator("#mes").FillAsync("2026-11");
        await pagina.Locator("#mes").DispatchEventAsync("change");
        await pagina.Locator("#botao-mostrar").ClickAsync();
        await pagina.Locator("#quadro").WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 30000 });
        var lin29 = await pagina.Locator("#linhas tr:not(.linha-total-grupo):not(.linha-grupo)").CountAsync();
        if (lin29 < 2) throw new Exception("relacao com " + lin29 + " linha(s)");
        var tot29 = await pagina.Locator("#valor-total").InnerTextAsync();
        var totLista29 = await pagina.Locator("#linhas tr.linha-total-grupo td.numero").Last.InnerTextAsync();
        if (!tot29.EndsWith(totLista29.Trim())) throw new Exception("total do quadro " + tot29 + " diferente da lista " + totLista29);
        await Foto("visual_notas_fiscais");
        passo29 = "PDF";
        await pagina.Locator("#botao-saidas").ClickAsync();
        var d29 = await pagina.RunAndWaitForDownloadAsync(() => pagina.Locator(".menu-saidas-item", new() { HasText = "Baixar PDF" }).ClickAsync(), new() { Timeout = 60000 });
        var pdf29 = Path.Combine(pastaSaida29, "Notas_teste.pdf");
        await d29.SaveAsAsync(pdf29);
        if (new FileInfo(pdf29).Length < 1000) throw new Exception("PDF invalido");
        var motivo29 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo29.Length == 0, "notas fiscais recebidas: Orion nov/2026, " + lin29 + " linha(s), total " + tot29 + ", PDF", motivo29);
    }
    catch (Exception erro) { await Foto("falha_notas_p44b"); Linha(false, "notas fiscais recebidas (passo: " + passo29 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 30) Troca de senha (P44g1, 13/12/2026)
// Só leitura: abre a troca de senha, confere as dicas fixas abaixo dos campos (nenhuma dica flutuante aberta), digita uma
// senha fraca (regras pendentes) e uma boa repetida igual (regras cumpridas), mostra as senhas e sai sem gravar.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo30 = "abrir";
    try
    {
        await pagina.GotoAsync(endereco + "/trocar-senha.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        passo30 = "dicas fixas";
        var fixas30 = await pagina.Locator(".ajuda-campo").CountAsync();
        if (fixas30 < 1) throw new Exception("sem dica fixa abaixo do campo");
        if (await pagina.Locator("#dica-flutuante:not([hidden])").CountAsync() > 0) throw new Exception("dica flutuante aberta");
        passo30 = "regras";
        await pagina.Locator("#nova-senha").FillAsync("abc");
        var ok30a = await pagina.Locator(".regras-senha li.regra-ok").CountAsync();
        var total30 = await pagina.Locator(".regras-senha li").CountAsync();
        await pagina.Locator("#senha-atual").FillAsync("SenhaAtual1");
        await pagina.Locator("#nova-senha").FillAsync("NovaSenha2026");
        await pagina.Locator("#confirmacao").FillAsync("NovaSenha2026");
        var ok30b = await pagina.Locator(".regras-senha li.regra-ok").CountAsync();
        if (total30 != 4 || ok30a >= total30 || ok30b != total30) throw new Exception("regras " + ok30a + "/" + ok30b + " de " + total30);
        await pagina.Locator("#mostrar-senhas").CheckAsync();
        if (await pagina.Locator("#nova-senha").GetAttributeAsync("type") != "text") throw new Exception("mostrar senhas nao funcionou");
        await Foto("visual_troca_senha");
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var motivo30 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo30.Length == 0, "troca de senha: " + fixas30 + " dica(s) fixa(s), regras " + ok30a + " e " + ok30b + " de " + total30 + ", mostrar senhas (sem gravar)", motivo30);
    }
    catch (Exception erro) { await Foto("falha_troca_senha_p44g1"); Linha(false, "troca de senha (passo: " + passo30 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 31) Valor atualizado das parcelas (P44e, 13/12/2026)
// Só leitura: acha um lançamento a receber com parcela vencida, abre a ficha, clica em "Valor atualizado", confere o quadro
// (total = soma da coluna Total) e baixa o PDF (Valor_atualizado_teste.pdf em pastaSaida).
{
    errosJs.Clear();
    errosApi.Clear();
    var passo31 = "achar lancamento";
    try
    {
        var pastaSaida31 = config.TryGetProperty("pastaSaida", out var ps31) ? ps31.GetString()! : pastaFotos;
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var id31 = await pagina.EvaluateAsync<long>(@"async () => {
            const r = await fetch('/api/fin/lancamentos?tipo=R&visao=PARCELA&situacao=VENCIDA');
            const j = await r.json();
            const l = (j.dados || []).find(x => x.ID_LANCAMENTO);
            return l ? l.ID_LANCAMENTO : 0; }");
        if (id31 == 0) throw new Exception("nenhum lancamento a receber vencido");
        passo31 = "ficha";
        await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + id31, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#botao-valor-atualizado").ClickAsync();
        await pagina.WaitForURLAsync("**/fin/valor-atualizado.html?id=" + id31, new() { Timeout = 30000 });
        passo31 = "calculo";
        await pagina.Locator("#quadro").WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 30000 });
        var lin31 = await pagina.Locator("#linhas tr:not(:has(td.vazio))").CountAsync();
        if (lin31 < 1) throw new Exception("nenhuma parcela no calculo");
        var tot31 = await pagina.Locator("#q-total").InnerTextAsync();
        var soma31 = await pagina.EvaluateAsync<double>("() => [...document.querySelectorAll('#linhas tr')].reduce((s, tr) => { const c = tr.cells[8]; return c ? s + Number(c.textContent.replace(/\\./g, '').replace(',', '.')) : s; }, 0)");
        var totNum31 = double.Parse(tot31.Replace("R$", "").Replace(".", "").Replace(",", ".").Trim(), System.Globalization.CultureInfo.InvariantCulture);
        if (Math.Abs(totNum31 - soma31) > 0.05) throw new Exception("total " + tot31 + " diferente da soma " + soma31);
        await Foto("visual_valor_atualizado");
        passo31 = "PDF";
        await pagina.Locator("#botao-saidas").ClickAsync();
        var d31 = await pagina.RunAndWaitForDownloadAsync(() => pagina.Locator(".menu-saidas-item", new() { HasText = "Baixar PDF" }).ClickAsync(), new() { Timeout = 60000 });
        var pdf31 = Path.Combine(pastaSaida31, "Valor_atualizado_teste.pdf");
        await d31.SaveAsAsync(pdf31);
        if (new FileInfo(pdf31).Length < 1000) throw new Exception("PDF invalido");
        var motivo31 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo31.Length == 0, "valor atualizado: lancamento " + id31 + ", " + lin31 + " parcela(s), total " + tot31 + ", PDF (so simulacao)", motivo31);
    }
    catch (Exception erro) { await Foto("falha_valor_atualizado_p44e"); Linha(false, "valor atualizado (passo: " + passo31 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 32) Dica "Obrigatório" com campo preenchido (R14, 19/12/2026)
// Só leitura: ficha nova da conta bancária; foco na Descrição vazia (dica com "Obrigatório."), digita e confere a dica sem ele.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo32 = "abrir";
    try
    {
        await pagina.GotoAsync(endereco + "/banco/conta.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        passo32 = "vazio";
        await pagina.Locator("#descricao").FillAsync("");
        await pagina.Locator("#descricao").FocusAsync();
        var dica = pagina.Locator("#dica-flutuante");
        await dica.WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 5000 });
        var vazio32 = await dica.InnerTextAsync();
        if (!vazio32.StartsWith("Obrigatório.")) throw new Exception("vazio sem 'Obrigatório.': " + vazio32);
        passo32 = "preenchido";
        await pagina.Locator("#descricao").PressSequentiallyAsync("Teste R14");
        var cheio32 = await dica.InnerTextAsync();
        if (cheio32.Contains("Obrigatório.")) throw new Exception("preenchido ainda com 'Obrigatório.': " + cheio32);
        await pagina.Locator("#descricao").FillAsync("");
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var motivo32 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo32.Length == 0, "dica Obrigatório (R14): some com a Descrição preenchida (sem gravar)", motivo32);
    }
    catch (Exception erro) { await Foto("falha_dica_r14"); Linha(false, "dica Obrigatório R14 (passo: " + passo32 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 33) Receitas recebidas (R16, 19/12/2026)
// Só leitura: nov/2026, todas as empresas; quadro = soma da coluna Total; Excel da tela e Excel por empresa.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo33 = "abrir";
    try
    {
        var pastaSaida33 = config.TryGetProperty("pastaSaida", out var ps33) ? ps33.GetString()! : pastaFotos;
        await pagina.GotoAsync(endereco + "/fin/receitas-recebidas.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        passo33 = "mostrar";
        await pagina.Locator("#mes").FillAsync("2026-11");
        await pagina.Locator("#botao-mostrar").ClickAsync();
        await pagina.Locator("#quadro").WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 30000 });
        await pagina.WaitForFunctionAsync("() => !document.querySelector('#botao-mostrar').disabled", null, new() { Timeout = 30000 });
        var tot33 = await pagina.Locator("#valor-total").InnerTextAsync();
        var soma33 = await pagina.EvaluateAsync<double>("() => [...document.querySelectorAll('#linhas tr:not(.linha-grupo):not(.linha-total-grupo)')].reduce((s, tr) => { const c = tr.cells[5]; return c ? s + Number(c.textContent.replace(/\\./g, '').replace(',', '.')) : s; }, 0)");
        var totNum33 = double.Parse(tot33.Replace("R$", "").Replace(".", "").Replace(",", ".").Trim(), System.Globalization.CultureInfo.InvariantCulture);
        if (totNum33 <= 0) throw new Exception("nenhuma receita em nov/2026");
        if (Math.Abs(totNum33 - soma33) > 0.05) throw new Exception("total " + tot33 + " diferente da soma " + soma33);
        var emp33 = await pagina.Locator("#linhas tr.linha-grupo").CountAsync();
        await Foto("visual_receitas_recebidas");
        passo33 = "Excel da tela";
        await pagina.Locator("#botao-saidas").ClickAsync();
        var d33 = await pagina.RunAndWaitForDownloadAsync(() => pagina.Locator(".menu-saidas-item", new() { HasText = "Baixar Excel" }).ClickAsync(), new() { Timeout = 60000 });
        var x33 = Path.Combine(pastaSaida33, "Receitas_recebidas_teste.xlsx");
        await d33.SaveAsAsync(x33);
        if (new FileInfo(x33).Length < 1000) throw new Exception("Excel invalido");
        passo33 = "Excel por empresa";
        var baixados33 = 0;
        pagina.Download += Contar33;
        void Contar33(object? s, IDownload d) { baixados33++; }
        await pagina.Locator("#botao-excel-empresas").ClickAsync();
        await pagina.WaitForFunctionAsync("() => !document.querySelector('#botao-excel-empresas').disabled", null, new() { Timeout = 120000 });
        await pagina.WaitForTimeoutAsync(1500);
        pagina.Download -= Contar33;
        if (baixados33 != emp33) throw new Exception("Excel por empresa: " + baixados33 + " arquivo(s) para " + emp33 + " empresa(s)");
        var motivo33 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo33.Length == 0, "receitas recebidas (R16): nov/2026, " + emp33 + " empresa(s), total " + tot33 + ", Excel e Excel por empresa", motivo33);
    }
    catch (Exception erro) { await Foto("falha_receitas_r16"); Linha(false, "receitas recebidas R16 (passo: " + passo33 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 34) Aplicações financeiras (R10, 19/12/2026)
// Só leitura: abre a tela, mostra o trimestre anterior, baixa o PDF e abre/fecha a janela do resgate (se houver conta de aplicação).
{
    errosJs.Clear();
    errosApi.Clear();
    var passo34 = "abrir";
    try
    {
        var pastaSaida34 = config.TryGetProperty("pastaSaida", out var ps34) ? ps34.GetString()! : pastaFotos;
        await pagina.GotoAsync(endereco + "/fin/aplicacoes.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        passo34 = "mostrar";
        await pagina.Locator("#botao-mostrar").ClickAsync();
        await pagina.Locator("#quadro").WaitForAsync(new() { State = WaitForSelectorState.Visible, Timeout = 30000 });
        var contas34 = await pagina.Locator("#contas tr:not(:has(td.vazio))").CountAsync();
        await Foto("visual_aplicacoes");
        passo34 = "PDF";
        await pagina.Locator("#botao-saidas").ClickAsync();
        var d34 = await pagina.RunAndWaitForDownloadAsync(async () =>
        {
            await pagina.Locator(".menu-saidas-item", new() { HasText = "Baixar PDF" }).ClickAsync();
            var botaoTirar = pagina.Locator("dialog[open] button", new() { HasText = "Tirar assim mesmo" });
            try { await botaoTirar.ClickAsync(new() { Timeout = 3000 }); } catch { }
        }, new() { Timeout = 60000 });
        var pdf34 = Path.Combine(pastaSaida34, "Aplicacoes_teste.pdf");
        await d34.SaveAsAsync(pdf34);
        if (new FileInfo(pdf34).Length < 1000) throw new Exception("PDF invalido");
        if (contas34 > 0)
        {
            passo34 = "janela do resgate";
            await pagina.Locator("#botao-resgate").ClickAsync();
            await pagina.Locator("dialog[open] h2", new() { HasText = "Resgate de aplicação" }).WaitForAsync(new() { Timeout = 10000 });
            // R31: digita o creditado; o principal é calculado (caso da R30); nada é gravado
            await pagina.Locator("#rg-creditado").FillAsync("3.200,00");
            await pagina.Locator("#rg-rendimento").FillAsync("273,61");
            await pagina.Locator("#rg-ir").FillAsync("54,72");
            if (await pagina.Locator("#rg-principal").InnerTextAsync() != "R$ 2.981,11") throw new Exception("principal calculado: " + await pagina.Locator("#rg-principal").InnerTextAsync());
            await Foto("visual_resgate_creditado");
            await pagina.Keyboard.PressAsync("Escape");
        }
        var motivo34 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo34.Length == 0, "aplicações financeiras (R10): " + contas34 + " conta(s) de aplicação, trimestre, PDF" + (contas34 > 0 ? ", janela do resgate" : ""), motivo34);
    }
    catch (Exception erro) { await Foto("falha_aplicacoes_r10"); Linha(false, "aplicações financeiras R10 (passo: " + passo34 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 35) Baixa automática na conciliação (BA-b e BA-c, 19/12/2026)
// Só leitura: botão "Baixa automática" abre a lista ou o aviso (fecha sem gravar), aba "Baixas automáticas" e prévia da baixa automática da conta "Sicredi Orion" (POST /api/banco/conciliacao/baixa-auto/conferir)
// e a gravação sem linhas marcadas (recusada). A gravação de verdade é conferida pelo teste SQL
// sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo35 = "conta";
    try
    {
        long idOrion35 = 0;
        var saldos35 = await Api("/api/banco/saldos?todas=true&inativas=true");
        foreach (var s in saldos35.GetProperty("dados").EnumerateArray())
            if (s.GetProperty("DESCRICAO").GetString() == "Sicredi Orion") idOrion35 = s.GetProperty("ID_CONTA").GetInt64();
        if (idOrion35 == 0) throw new Exception("conta Sicredi Orion nao encontrada");
        await pagina.GotoAsync(endereco + "/banco/conciliacao.html?conta=" + idOrion35 + "&de=2026-08-01&ate=2026-10-31", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        passo35 = "prévia";
        var previa35 = await pagina.EvaluateAsync<JsonElement>("async (c) => (await fetch('/api/banco/conciliacao/baixa-auto/conferir', { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: JSON.stringify({ idConta: c }) })).json()", idOrion35);
        if (!previa35.GetProperty("sucesso").GetBoolean()) throw new Exception("prévia recusada: " + previa35.GetProperty("mensagem").GetString());
        var dados35 = previa35.GetProperty("dados");
        if (dados35.GetProperty("itens").ValueKind != JsonValueKind.Array) throw new Exception("prévia sem a lista de itens");
        var aptas35 = dados35.GetProperty("qtdAptas").GetInt32();
        var fora35 = dados35.GetProperty("qtdFora").GetInt32();
        passo35 = "gravar sem linhas";
        var vazio35 = await pagina.EvaluateAsync<JsonElement>("async (c) => (await fetch('/api/banco/conciliacao/baixa-auto', { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: JSON.stringify({ idConta: c, linhas: [] }) })).json()", idOrion35);
        if (vazio35.GetProperty("sucesso").GetBoolean()) throw new Exception("gravar sem linhas foi aceito");
        passo35 = "botão Baixa automática";
        await pagina.Locator("#baixa-auto").ClickAsync();
        await pagina.Locator("dialog[open]").First.WaitForAsync(new() { Timeout = 15000 });
        await Foto("visual_baixa_auto");
        var cancelar35 = pagina.Locator("dialog[open] button", new() { HasText = "Cancelar" });
        if (await cancelar35.CountAsync() > 0) await cancelar35.First.ClickAsync();
        else await pagina.Locator("dialog[open] button", new() { HasText = "OK" }).First.ClickAsync();
        await pagina.Locator("dialog[open]").WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
        passo35 = "aba Baixas automáticas";
        await pagina.Locator("#situacoes button[data-situacao=BAIXA_AUTO]").ClickAsync();
        await pagina.WaitForFunctionAsync("() => document.querySelector('#situacoes button[data-situacao=BAIXA_AUTO]').getAttribute('aria-pressed') === 'true'", null, new() { Timeout = 15000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var qtdAuto35 = await pagina.Locator("#linhas tr.clicavel").CountAsync();
        var motivo35 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : "";
        Linha(motivo35.Length == 0, "baixa automática (BA-b/BA-c): prévia da Sicredi Orion com " + aptas35 + " apta(s) e " + fora35 + " para baixar pela linha; gravar sem linhas recusado; botão abre a janela; aba com " + qtdAuto35 + " linha(s)", motivo35);
    }
    catch (Exception erro) { await Foto("falha_baixa_auto_ba"); Linha(false, "baixa automática BA-b (passo: " + passo35 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 36) Corrigir saldo inicial da conta (P49, 21/12/2026)
// Só leitura: ficha da conta "Sicredi Orion", saldo inicial travado, botão "Corrigir saldo inicial", prévia ao mudar o
// valor e recusa sem motivo; cancela sem gravar. A gravação é conferida pelo teste SQL
// sql/testes/BANCO/P49_Homologacao_Saldo_Inicial.sql.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo36 = "conta";
    try
    {
        long id36 = 0;
        var saldos36 = await Api("/api/banco/saldos?todas=true&inativas=true");
        foreach (var s in saldos36.GetProperty("dados").EnumerateArray())
            if (s.GetProperty("DESCRICAO").GetString() == "Sicredi Orion") id36 = s.GetProperty("ID_CONTA").GetInt64();
        if (id36 == 0) throw new Exception("conta Sicredi Orion nao encontrada");
        var antes36 = (await Api("/api/banco/contas/" + id36)).GetProperty("dados").GetProperty("SALDO_INICIAL").GetDecimal();
        await pagina.GotoAsync(endereco + "/banco/conta.html?id=" + id36, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (!await pagina.Locator("#saldoInicial").IsDisabledAsync()) throw new Exception("o campo do saldo inicial devia estar travado");
        passo36 = "abrir a janela";
        await pagina.Locator("#botao-saldo-inicial").ClickAsync(new() { Timeout = 5000 });
        await pagina.Locator("#correcao-saldo").WaitForAsync(new() { Timeout = 5000 });
        passo36 = "prévia";
        if (await pagina.Locator("#correcao-data").InputValueAsync() == "") await pagina.Locator("#correcao-data").FillAsync(DateTime.Today.AddDays(-1).ToString("yyyy-MM-dd"));
        await pagina.Locator("#correcao-saldo").FillAsync("1.234,56");
        await pagina.Locator("#correcao-previa").WaitForAsync(new() { Timeout = 10000 });
        var previa36 = await pagina.Locator("#correcao-previa").InnerTextAsync();
        if (!previa36.Contains("1.234,56") || !previa36.Contains("Saldo de hoje")) throw new Exception("prévia inesperada: " + previa36);
        passo36 = "sem motivo";
        await pagina.Locator("dialog[open] .botao-principal").ClickAsync();
        var erro36 = await pagina.Locator("dialog[open] .aviso-revisar").InnerTextAsync();
        if (!erro36.Contains("motivo")) throw new Exception("esperava pedir o motivo: " + erro36);
        await Foto("visual_saldo_inicial");
        passo36 = "cancelar";
        await pagina.Locator("dialog[open] button", new() { HasText = "Cancelar" }).ClickAsync();
        await pagina.Locator("dialog[open]").WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
        var depois36 = (await Api("/api/banco/contas/" + id36)).GetProperty("dados").GetProperty("SALDO_INICIAL").GetDecimal();
        if (depois36 != antes36) throw new Exception("o saldo inicial mudou sem gravar");
        var motivo36 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo36.Length == 0, "corrigir saldo inicial (P49): campo travado, botão, prévia, motivo obrigatório e cancelar sem gravar", motivo36);
    }
    catch (Exception erro) { await Foto("falha_saldo_inicial_p49"); Linha(false, "corrigir saldo inicial P49 (passo: " + passo36 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 36b) Cheque em trânsito (R24, 22/12/2026)
// Usa a "Conta das telas R24" (sql/local/R24_Conta_Das_Telas_LOCAL.sql, só no LOCAL): abre a janela, cancela, marca o cheque e tira de novo.
// As regras estão em sql/testes/BANCO/R24_Homologacao_Cheque_Transito.sql.
{
    errosJs.Clear(); errosApi.Clear();
    var passo36b = "procurar";
    try
    {
        var achou36b = "";
        long idMov36b = 0;
        foreach (var c in (await Api("/api/banco/contas")).GetProperty("dados").EnumerateArray())
        {
            if (c.GetProperty("DESCRICAO").GetString() != "Conta das telas R24") continue;
            if (c.GetProperty("DT_SALDO_INICIAL").ValueKind != JsonValueKind.String) continue;
            var ini = DateTime.Parse(c.GetProperty("DT_SALDO_INICIAL").GetString()![..10]);
            var trecho = "&de=" + ini.AddDays(-60).ToString("yyyy-MM-dd") + "&ate=" + ini.AddDays(5).ToString("yyyy-MM-dd");
            var idConta36b = c.GetProperty("ID_CONTA").GetInt32();
            var ext = await Api("/api/banco/extrato?idConta=" + idConta36b + trecho);
            if (!ext.TryGetProperty("dados", out var linhas36b) || linhas36b.ValueKind != JsonValueKind.Array) continue;
            var l = linhas36b.EnumerateArray().FirstOrDefault(x => x.GetProperty("PODE_TRANSITO").GetBoolean() && !x.GetProperty("EM_TRANSITO").GetBoolean());
            if (l.ValueKind != JsonValueKind.Object) continue;
            idMov36b = l.GetProperty("ID_MOVIMENTO").GetInt64();
            achou36b = endereco + "/banco/extrato.html?conta=" + idConta36b + trecho;
            break;
        }
        if (achou36b == "") Linha(false, "cheque em trânsito (R24)", "conta das telas não encontrada ou cheque já marcado: rodar sql/local/R24_Conta_Das_Telas_LOCAL.sql");
        else
        {
            passo36b = "abrir a janela";
            await pagina.GotoAsync(achou36b, new() { WaitUntil = WaitUntilState.NetworkIdle });
            await pagina.Locator("[data-transito='" + idMov36b + "']").ClickAsync(new() { Timeout = 10000 });
            var janela36b = pagina.Locator("dialog[open]");
            await janela36b.WaitForAsync(new() { Timeout = 5000 });
            var texto36b = await janela36b.InnerTextAsync();
            if (!texto36b.Contains("Marcar como cheque em trânsito") || !texto36b.Contains("Saldo de hoje da conta")) throw new Exception("janela inesperada: " + texto36b);
            await Foto("visual_cheque_transito");
            passo36b = "cancelar";
            await janela36b.Locator("button", new() { HasText = "Cancelar" }).ClickAsync();
            await janela36b.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
            var botao36b = pagina.Locator("[data-transito='" + idMov36b + "']");
            async Task Mudar36b(string acao)
            {
                passo36b = acao;
                await botao36b.ClickAsync(new() { Timeout = 10000 });
                await janela36b.Locator("textarea").FillAsync("Teste das telas R24");
                await janela36b.Locator("button", new() { HasText = acao }).ClickAsync();
                await janela36b.Filter(new() { HasText = "Conclu" }).WaitForAsync(new() { Timeout = 10000 });
                await janela36b.Locator("button").First.ClickAsync();
                await janela36b.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
                // a tela busca o extrato de novo: espera a etiqueta mudar
                await pagina.Locator(acao == "Marcar" ? "#extrato .etiqueta-correcao" : "#extrato .etiqueta:not(.etiqueta-correcao)").First.WaitForAsync(new() { Timeout = 10000 });
            }
            await Mudar36b("Marcar");
            var linha36b = await pagina.Locator("#extrato tr", new() { Has = botao36b }).InnerTextAsync();
            if (!linha36b.Contains("Em trânsito") || !linha36b.Contains("700,00")) throw new Exception("linha inesperada depois de marcar: " + linha36b);
            await pagina.ScreenshotAsync(new() { Path = Path.Combine(config.TryGetProperty("pastaSaida", out var ps36b) ? ps36b.GetString()! : pastaFotos, "Cheque_em_transito.png") });
            await Mudar36b("Tirar do trânsito");
            linha36b = await pagina.Locator("#extrato tr", new() { Has = botao36b }).InnerTextAsync();
            if (!linha36b.Contains("Histórico")) throw new Exception("linha inesperada depois de tirar: " + linha36b);
            var motivo36b = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
            Linha(motivo36b.Length == 0, "cheque em trânsito (R24): prévia, cancelar, marcar (saldo 700,00) e tirar do trânsito", motivo36b);
        }
    }
    catch (Exception erro) { await Foto("falha_cheque_transito"); Linha(false, "cheque em trânsito R24 (passo: " + passo36b + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 37) Número do parâmetro nos campos e telas (P50b-1, 21/12/2026)
// Só leitura: em cada tela com data-parametro, toda chave tem número no banco, o número aparece, não cobre o texto do
// rótulo (1280 x 720) e o link abre a tela de parâmetros só com ele; a dica mostra o número no lugar da chave.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo37 = "números";
    try
    {
        var numeros37 = new Dictionary<string, int>();
        foreach (var p in (await Api("/api/sis/parametros/numeros")).GetProperty("dados").EnumerateArray())
            numeros37[p.GetProperty("CHAVE").GetString()!] = p.GetProperty("NUMERO").GetInt32();
        if (numeros37.Count == 0) throw new Exception("a API nao devolveu numeros");
        var tamanho37 = pagina.ViewportSize;
        await pagina.SetViewportSizeAsync(1280, 720);
        var problemas37 = new List<string>();
        var marcados37 = 0;
        foreach (var tela in telas)
        {
            passo37 = tela;
            await pagina.GotoAsync(endereco + "/" + tela, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.WaitForTimeoutAsync(300);
            var r = await pagina.EvaluateAsync<string[]>(@"() => {
                const saida = [];
                for (const el of document.querySelectorAll('[data-parametro]')) {
                    const caixa = el.matches('button') ? el.nextElementSibling : el.querySelector(':scope > .parametro-numeros');
                    const nome = el.dataset.parametro;
                    if (!caixa || !caixa.matches('.parametro-numeros')) { saida.push('SEM|' + nome); continue; }
                    saida.push('OK|' + nome + '|' + [...caixa.children].map((n) => n.textContent.replace(/\D/g, '')).join(' '));
                    if (!caixa.matches('.parametro-canto') || !caixa.offsetWidth) continue;
                    const c = caixa.getBoundingClientRect();
                    const textos = [...el.childNodes].filter((n) => (n.nodeType === 3 && n.textContent.trim()) || (n.nodeType === 1 && n.matches('span:not(.parametro-numeros)')));
                    for (const n of textos) {
                        const faixa = document.createRange();
                        faixa.selectNodeContents(n);
                        const t = faixa.getBoundingClientRect();
                        if (t.width && t.right > c.left + 1 && t.left < c.right && t.bottom > c.top + 1 && t.top < c.bottom - 1) saida.push('COBRE|' + n.textContent.trim());
                    }
                }
                return saida;
            }");
            foreach (var linha in r)
            {
                var partes = linha.Split('|');
                if (partes[0] != "OK") { problemas37.Add(tela + " " + linha); continue; }
                marcados37++;
                var esperado = string.Join(" ", partes[1].Split(' ', StringSplitOptions.RemoveEmptyEntries).Select(k => numeros37.TryGetValue(k, out var n) ? n.ToString() : "?" + k));
                if (esperado != partes[2]) problemas37.Add(tela + " esperava " + esperado + " e veio " + partes[2]);
            }
            if (tela.Split('?')[0] is "fin/lancamento.html" or "index.html" or "banco/conciliacao.html" or "fin/livro-caixa.html" or "fin/lancamentos.html" or "sis/preferencias.html" or "fin/valor-atualizado.html")
            {
                // na pastaSaida (fora do Git), para conferir o visual
                var pasta37 = config.TryGetProperty("pastaSaida", out var ps37) ? ps37.GetString()! : pastaFotos;
                Directory.CreateDirectory(pasta37);
                await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta37, "Numero_parametro_" + string.Concat(tela.Replace(".html", "").Select(c => char.IsLetterOrDigit(c) || c == '-' ? c : '_')) + ".png") });
            }
        }
        if (tamanho37 is not null) await pagina.SetViewportSizeAsync(tamanho37.Width, tamanho37.Height);

        passo37 = "link e dica";
        await pagina.GotoAsync(endereco + "/banco/extrato.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var num37 = numeros37["BANCO_EXTRATO_MAX_DIAS"];
        await pagina.Locator("#extrato-ate").HoverAsync();
        await pagina.WaitForTimeoutAsync(600);
        var dica37 = await pagina.Locator("#dica-flutuante").InnerTextAsync();
        if (!dica37.Contains("nº " + num37) || dica37.Contains("BANCO_EXTRATO")) problemas37.Add("dica sem o numero: " + dica37);
        var link37 = pagina.Locator("label:has(#extrato-ate) .parametro-numero-link");
        var href37 = await link37.GetAttributeAsync("href");
        if (href37 is not null)
        {
            await pagina.GotoAsync(endereco + href37, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.WaitForTimeoutAsync(500);
            var linhas37 = pagina.Locator(".tabela-parametros tbody tr");
            if (await linhas37.CountAsync() != 1 || !(await linhas37.First.InnerTextAsync()).Contains("BANCO_EXTRATO_MAX_DIAS")) problemas37.Add("o link nao abriu so o parametro " + num37);
        }
        if (errosJs.Count > 0) problemas37.Add("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) problemas37.Add("API respondeu " + errosApi[0]);
        Linha(problemas37.Count == 0 && marcados37 > 0, "número do parâmetro nas telas (P50b-1): " + marcados37 + " campos marcados, link " + (href37 ?? "(sem permissão: só o número)"), string.Join("; ", problemas37.Take(12)));
    }
    catch (Exception erro) { await Foto("falha_p50b1"); Linha(false, "número do parâmetro nas telas P50b-1 (passo: " + passo37 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 38) Parâmetros que esta tela usa, na ajuda (P50b-2a, 21/12/2026)
// Só leitura: abre a ajuda de cada tela; toda chave de data-parametro da tela tem de estar no quadro dela; o quadro tem o
// total que o banco devolveu; e no texto da ajuda não sobra chave de parâmetro sem virar número.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo38 = "números";
    try
    {
        var numeros38 = new Dictionary<string, int>();
        foreach (var p in (await Api("/api/sis/parametros/numeros")).GetProperty("dados").EnumerateArray())
            numeros38[p.GetProperty("CHAVE").GetString()!] = p.GetProperty("NUMERO").GetInt32();
        var problemas38 = new List<string>();
        var quadros38 = 0;
        foreach (var tela in telas)
        {
            passo38 = tela;
            await pagina.GotoAsync(endereco + "/" + tela, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            var ajuda38 = await pagina.EvaluateAsync<string>("() => document.body.dataset.ajuda || ''");
            if (ajuda38.Length == 0 || ajuda38.StartsWith("geral:") || await pagina.Locator("#botao-ajuda").CountAsync() == 0) continue;
            var codigo38 = await pagina.EvaluateAsync<string>("() => document.body.dataset.codigoTela || ''");
            if (await pagina.Locator("#ajuda").CountAsync() == 0) { problemas38.Add(tela + ": botao ? sem o painel da ajuda (aside id=ajuda)"); continue; }
            // ficha#aba na mesma página: a ajuda pode ter ficado aberta
            if (!await pagina.Locator("#ajuda").IsVisibleAsync()) await pagina.Locator("#botao-ajuda").ClickAsync();
            try { await pagina.Locator("#ajuda .ajuda-topo").WaitForAsync(new() { Timeout = 10000 }); }
            catch (TimeoutException) { problemas38.Add(tela + ": a ajuda nao abriu"); continue; }
            var daTela38 = (await Api("/api/sis/parametros/tela?codigo=" + codigo38)).GetProperty("dados").EnumerateArray().Select(p => p.GetProperty("NUMERO").GetInt32()).ToList();
            var mostrados38 = await pagina.EvaluateAsync<int[]>("""
                () => {
                  const q = document.querySelector('#ajuda .ajuda-parametros'); if (!q) return [];
                  const n = [...q.querySelectorAll('li > :first-child')].map((x) => x.textContent);
                  const g = q.querySelector('.ajuda-parametros-geral'); if (g) n.push(...(g.textContent.match(/nº \d+/g) || []));
                  return n.map((x) => Number(x.replace(/\D/g, '')));
                }
                """);
            if (mostrados38.Length > 0) quadros38++;
            if (!mostrados38.OrderBy(n => n).SequenceEqual(daTela38.OrderBy(n => n))) problemas38.Add(tela + ": quadro com " + mostrados38.Length + " e banco com " + daTela38.Count);
            var chaves38 = await pagina.EvaluateAsync<string[]>("() => [...document.querySelectorAll('[data-parametro]')].flatMap((e) => e.dataset.parametro.split(/\\s+/)).filter(Boolean)");
            foreach (var chave in chaves38.Distinct())
                if (!numeros38.TryGetValue(chave, out var n38) || !daTela38.Contains(n38)) problemas38.Add(tela + " (" + codigo38 + "): falta " + chave + " na Carga_SIS_Tela_Parametro");
            var texto38 = await pagina.Locator("#ajuda").EvaluateAsync<string>("e => e.textContent");
            foreach (var chave in numeros38.Keys)
                if (chave.Contains('_') && System.Text.RegularExpressions.Regex.IsMatch(texto38, "\\b" + chave + "\\b")) problemas38.Add(tela + ": a ajuda mostra a chave " + chave);
            if (tela.Split('?')[0] is "fin/lancamento.html" or "banco/conciliacao.html")
            {
                await pagina.Locator("#ajuda .ajuda-parametros summary").ClickAsync();
                await pagina.Locator("#ajuda .ajuda-parametros").ScrollIntoViewIfNeededAsync();
                var pasta38 = config.TryGetProperty("pastaSaida", out var ps38) ? ps38.GetString()! : pastaFotos;
                Directory.CreateDirectory(pasta38);
                await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta38, "Ajuda_parametros_" + tela.Split('?')[0].Replace("/", "_").Replace(".html", "") + ".png") });
            }
        }
        if (errosJs.Count > 0) problemas38.Add("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) problemas38.Add("API respondeu " + errosApi[0]);
        Linha(problemas38.Count == 0 && quadros38 > 0, "parâmetros que a tela usa, na ajuda (P50b-2a): " + quadros38 + " telas com quadro", string.Join("; ", problemas38.Distinct().Take(20)));
    }
    catch (Exception erro) { await Foto("falha_p50b2a"); Linha(false, "parâmetros da tela na ajuda P50b-2a (passo: " + passo38 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 39) Arquivo morto (AM-a e AM-b, 21/12/2026)
// Só leitura: 2010, página com até 100 linhas, segunda página, todos os campos da linha, filtro do plano; menu Saídas: Excel de
// 2010, recusa do PDF de 2010 (limite próprio), PDF de janeiro, e-mail (o envio é interceptado: confere o que iria, nada sai) e o limite.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo39 = "abrir";
    try
    {
        var pasta39 = config.TryGetProperty("pastaSaida", out var ps39) ? ps39.GetString()! : pastaFotos;
        Directory.CreateDirectory(pasta39);
        async Task Mostrar39()
        {
            var resposta = pagina.WaitForResponseAsync(r => r.Url.Contains("/api/fin/arquivo-morto?"), new() { Timeout = 30000 });
            await pagina.Locator("#botao-mostrar").ClickAsync();
            await resposta;
            await pagina.WaitForFunctionAsync("() => !document.querySelector('#botao-mostrar').disabled", null, new() { Timeout = 30000 });
        }
        async Task<int> Total39() => int.Parse((await pagina.Locator("#total-linhas").InnerTextAsync()).Replace(".", "").Trim());
        await pagina.GotoAsync(endereco + "/fin/arquivo-morto.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (await pagina.Locator("#empresa option").CountAsync() < 20) throw new Exception("lista de empresas incompleta");
        passo39 = "mostrar 2010";
        await pagina.Locator("#de").FillAsync("2010-01-01");
        await pagina.Locator("#ate").FillAsync("2010-12-31");
        await Mostrar39();
        var total39 = await Total39();
        var naTela39 = await pagina.Locator("#linhas tr.clicavel").CountAsync();
        if (total39 <= naTela39 || naTela39 == 0) throw new Exception("esperava mais de uma pagina: " + total39 + " linhas, " + naTela39 + " na tela");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta39, "Arquivo_morto_lista.png") });
        passo39 = "segunda pagina";
        var antes39 = await pagina.Locator("#linhas").InnerTextAsync();
        await pagina.Locator("#pagina-proxima").ClickAsync();
        await pagina.WaitForFunctionAsync("() => document.querySelector('#pagina-texto').textContent.startsWith('Página 2 ')", null, new() { Timeout = 30000 });
        if (await pagina.Locator("#linhas").InnerTextAsync() == antes39) throw new Exception("a pagina 2 mostra as mesmas linhas");
        passo39 = "campos da linha";
        await pagina.Locator("#linhas tr.clicavel").First.ClickAsync();
        await pagina.Locator("#janela-linha[open]").WaitForAsync(new() { Timeout = 5000 });
        if (!(await pagina.Locator("#janela-linha").InnerTextAsync()).Contains("Origem no Access")) throw new Exception("janela sem os campos");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta39, "Arquivo_morto_linha.png") });
        await pagina.Keyboard.PressAsync("Escape");
        passo39 = "filtro do plano";
        await pagina.Locator("#plano1").SelectOptionAsync(new SelectOptionValue { Label = "Despesas" });
        await pagina.Locator("#plano3").SelectOptionAsync(new SelectOptionValue { Index = 1 });
        await pagina.Locator("#de").FillAsync("");
        await pagina.Locator("#ate").FillAsync("");
        await Mostrar39();
        var plano39 = await Total39();
        if (plano39 == 0) throw new Exception("conta do plano sem linhas");
        passo39 = "Excel de 2010";
        await pagina.Locator("#botao-limpar").ClickAsync();
        await pagina.Locator("#de").FillAsync("2010-01-01");
        await pagina.Locator("#ate").FillAsync("2010-12-31");
        await Mostrar39();
        async Task Saida39(string item)
        {
            await pagina.Locator("#botao-saidas:not([disabled])").ClickAsync();
            await pagina.Locator(".menu-saidas-item", new() { HasText = item }).ClickAsync();
        }
        async Task Aviso39(string contem)
        {
            var j = pagina.Locator("dialog[open]:not(#janela-retorno):not(#janela-linha)").Last;
            await j.WaitForAsync(new() { Timeout = 30000 });
            var t = await j.InnerTextAsync();
            if (!t.Contains(contem) || t.Contains("_MAX_")) throw new Exception("aviso: " + t.Replace('\n', ' '));
            await j.Locator("button").Last.ClickAsync();
        }
        var d39 = await pagina.RunAndWaitForDownloadAsync(() => Saida39("Baixar Excel"), new() { Timeout = 90000 });
        var x39 = Path.Combine(pasta39, "Arquivo_morto_teste.xlsx");
        await d39.SaveAsAsync(x39);
        if (new FileInfo(x39).Length < 50000) throw new Exception("Excel pequeno demais para " + total39 + " linhas");
        passo39 = "PDF de 2010 acima do limite";
        await Saida39("Baixar PDF");
        await Aviso39("PDF e impressão");
        passo39 = "PDF de janeiro de 2010";
        await pagina.Locator("#ate").FillAsync("2010-01-31");
        await Mostrar39();
        var jan39 = await Total39();
        var dp39 = await pagina.RunAndWaitForDownloadAsync(() => Saida39("Baixar PDF"), new() { Timeout = 90000 });
        var p39 = Path.Combine(pasta39, "Arquivo_morto_teste.pdf");
        await dp39.SaveAsAsync(p39);
        var b39 = File.ReadAllBytes(p39);
        if (b39.Length < 5000 || System.Text.Encoding.ASCII.GetString(b39, 0, 4) != "%PDF") throw new Exception("PDF invalido (" + b39.Length + " bytes)");
        passo39 = "e-mail (interceptado)";
        var corpo39 = "";
        await pagina.RouteAsync("**/api/saidas/email", async rota =>
        {
            corpo39 = rota.Request.PostData ?? "";
            await rota.FulfillAsync(new() { Status = 200, ContentType = "application/json", Body = "{\"sucesso\":true,\"mensagem\":\"\",\"dados\":{\"arquivo\":\"teste\"}}" });
        });
        foreach (var (formato39, colunas39) in new[] { ("PDF", 8), ("XLSX", 19) })
        {
            await Saida39("Enviar por e-mail");
            var je39 = pagina.Locator("dialog.janela-email-saida");
            await je39.WaitForAsync(new() { Timeout = 10000 });
            if (!(await je39.InnerTextAsync()).Contains(jan39.ToString("N0", System.Globalization.CultureInfo.GetCultureInfo("pt-BR")) + " linha(s)")) throw new Exception("janela sem a quantidade de linhas");
            await je39.Locator("select").First.SelectOptionAsync(formato39);
            await je39.Locator("label.campo", new() { HasText = "Para" }).Locator("input").First.FillAsync("teste@exemplo.com.br");
            if (formato39 == "PDF") await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta39, "Arquivo_morto_email.png") });
            corpo39 = "";
            await je39.Locator(".janela-botoes .botao-principal").ClickAsync();
            await je39.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 30000 });
            using var j39 = System.Text.Json.JsonDocument.Parse(corpo39);
            if (!j39.RootElement.TryGetProperty("idEmpresa", out _)) throw new Exception("e-mail sem a empresa do filtro (P11)");
            var m39 = j39.RootElement.GetProperty("modelo");
            var nc39 = m39.GetProperty("colunas").GetArrayLength();
            var nl39 = m39.GetProperty("linhas").GetArrayLength();
            if (j39.RootElement.GetProperty("formato").GetString() != formato39 || nc39 != colunas39 || nl39 != jan39)
                throw new Exception("e-mail " + formato39 + ": " + nc39 + " colunas e " + nl39 + " linhas (esperava " + colunas39 + " e " + jan39 + ")");
        }
        await pagina.UnrouteAsync("**/api/saidas/email");
        passo39 = "limite da planilha";
        await pagina.Locator("#botao-limpar").ClickAsync();
        await Mostrar39();
        await Saida39("Baixar Excel");
        await Aviso39("limite");
        // AM-c2: marcar, prévia, escolhas, motivo e senha; a gravação é interceptada (confere o pedido, nada é gravado)
        passo39 = "retornar: marcar e previa";
        await pagina.Locator("#botao-limpar").ClickAsync();
        await pagina.Locator("#de").FillAsync("2010-01-01");
        await pagina.Locator("#ate").FillAsync("2010-01-31");
        await Mostrar39();
        await pagina.Locator("#linhas .col-marcar input").Nth(0).CheckAsync();
        await pagina.Locator("#pagina-proxima").ClickAsync();
        await pagina.WaitForFunctionAsync("() => document.querySelector('#pagina-texto').textContent.startsWith('Página 2 ')", null, new() { Timeout = 30000 });
        await pagina.Locator("#linhas .col-marcar input").Nth(0).CheckAsync();
        if (await pagina.Locator("#retorno-contagem").InnerTextAsync() != "2 linhas marcadas") throw new Exception("contagem das marcadas");
        await pagina.Locator("#botao-retornar").ClickAsync();
        var jr39 = pagina.Locator("#janela-retorno[open]");
        await jr39.WaitForAsync(new() { Timeout = 30000 });
        if (await jr39.Locator(".retorno-linha").CountAsync() != 2) throw new Exception("previa sem as 2 linhas");
        foreach (var campo39 in await jr39.Locator(".seletor-campo").AllAsync())
        {
            await campo39.ClickAsync();
            await jr39.Locator(".seletor-lista:not([hidden]) .seletor-opcao").First.ClickAsync(new() { Timeout = 10000 });
        }
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta39, "Arquivo_morto_retornar.png") });
        passo39 = "retornar: sem motivo";
        await jr39.Locator("#retorno-confirmar").ClickAsync();
        await Aviso39("motivo");
        passo39 = "retornar: senha errada (de verdade)";
        await jr39.Locator("#retorno-motivo").FillAsync("teste automatico");
        await jr39.Locator("#retorno-senha").FillAsync("senha-errada-de-teste");
        await jr39.Locator("#retorno-confirmar").ClickAsync();
        await Aviso39("Senha não confere");
        passo39 = "retornar: gravacao (interceptada)";
        var pedido39 = "";
        await pagina.RouteAsync("**/api/fin/arquivo-morto/retornar", async rota =>
        {
            pedido39 = rota.Request.PostData ?? "";
            await rota.FulfillAsync(new() { Status = 200, ContentType = "application/json", Body = "{\"sucesso\":true,\"mensagem\":\"2 linhas retornadas ao movimento.\",\"dados\":[]}" });
        });
        await jr39.Locator("#retorno-senha").FillAsync("interceptada");
        await jr39.Locator("#retorno-confirmar").ClickAsync();
        await Aviso39("2 linhas retornadas");
        using (var jp39 = System.Text.Json.JsonDocument.Parse(pedido39))
            if (jp39.RootElement.GetProperty("linhas").GetArrayLength() != 2 || jp39.RootElement.GetProperty("motivo").GetString() != "teste automatico") throw new Exception("pedido do retorno incompleto");
        await pagina.UnrouteAsync("**/api/fin/arquivo-morto/retornar");
        if (await pagina.Locator("#barra-retorno").IsVisibleAsync()) throw new Exception("as linhas continuaram marcadas");
        passo39 = "retornar 1 linha de verdade e desfazer";
        await pagina.WaitForTimeoutAsync(1500);
        await pagina.Locator("#linhas .col-marcar input").Nth(0).CheckAsync();
        await pagina.Locator("#botao-retornar").ClickAsync();
        await jr39.WaitForAsync(new() { Timeout = 30000 });
        foreach (var campo39 in await jr39.Locator(".seletor-campo").AllAsync())
        {
            await campo39.ClickAsync();
            await jr39.Locator(".seletor-lista:not([hidden]) .seletor-opcao").First.ClickAsync(new() { Timeout = 10000 });
        }
        await jr39.Locator("#retorno-motivo").FillAsync("teste automatico das telas");
        await jr39.Locator("#retorno-senha").FillAsync(senha);
        await jr39.Locator("#retorno-confirmar").ClickAsync();
        await Aviso39("1 linha retornada");
        await pagina.Locator("#botao-limpar").ClickAsync();
        await pagina.Locator("#retorno").SelectOptionAsync("SO");
        await Mostrar39();
        if (await Total39() < 1 || await pagina.Locator("#linhas .etiqueta-novo").CountAsync() < 1 || await pagina.Locator("#linhas .col-marcar input").CountAsync() != 0) throw new Exception("filtro das retornadas");
        await pagina.Locator("#linhas tr.clicavel").First.ClickAsync();
        await pagina.Locator("#botao-desfazer-retorno").ClickAsync();
        var jd39 = pagina.Locator("dialog[open]:not(#janela-linha)").Last;
        await jd39.Locator("input").FillAsync("teste automatico das telas");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta39, "Arquivo_morto_desfazer.png") });
        await jd39.Locator(".botao-principal").ClickAsync();
        await Aviso39("Retorno desfeito");
        var motivo39 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo39.Length == 0, "arquivo morto (AM-a/AM-b/AM-c): 2010 com " + total39 + " linhas, paginas, campos da linha, plano (" + plano39 + "), Excel, PDF de janeiro (" + jan39 + " linhas), e-mail com PDF e Excel, limites, retornar ao movimento (previa, senha, pedido)", motivo39);
    }
    catch (Exception erro) { await Foto("falha_arquivo_morto"); Linha(false, "arquivo morto AM-a (passo: " + passo39 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 40) R1: voltar para a movimentação do parceiro e corrigir o parceiro (21/12/2026)
// a) ficha do parceiro > Movimentação > Quitada > lançamento > Voltar: mesmo parceiro, mesma aba e mesmo filtro;
// b) lançamento pago: Corrigir parceiro sem motivo (recusa), com motivo (grava de verdade no LOCAL), a baixa não muda;
//    no fim volta ao parceiro de antes pela API.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo40 = "escolher o lancamento";
    long id40 = 0;
    var antigo40 = 0;
    var corrigido40 = false;
    async Task<JsonElement> Corrigir40(int idPessoa, bool conferir) =>
        await pagina.EvaluateAsync<JsonElement>("async (a) => (await fetch('/api/fin/lancamentos/' + a[0] + '/corrigir-parceiro', { method: 'POST', credentials: 'same-origin', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, body: JSON.stringify({ idPessoa: a[1], motivo: 'teste automatico das telas', somenteConferir: a[2] }) })).json()", new object[] { id40, idPessoa, conferir });
    try
    {
        await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=P", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var pagas = (await Api("/api/fin/lancamentos?tipo=P&situacao=PAGA&porPagina=30")).GetProperty("dados").EnumerateArray()
            .Where(l => l.GetProperty("ID_PESSOA").ValueKind == JsonValueKind.Number).Select(l => (Id: l.GetProperty("ID_LANCAMENTO").GetInt64(), Pessoa: l.GetProperty("ID_PESSOA").GetInt32())).ToList();
        foreach (var l in pagas)
        {
            var ficha = (await Api("/api/fin/lancamentos/" + l.Id)).GetProperty("dados");
            if (ficha.GetProperty("PODE_CORRIGIR_PARCEIRO").GetBoolean()) { id40 = l.Id; antigo40 = l.Pessoa; break; }
        }
        if (id40 == 0) throw new Exception("nenhum lancamento pago que possa ter o parceiro corrigido");
        var baixasAntes = (await Api("/api/fin/lancamentos/" + id40)).GetProperty("dados").GetProperty("BAIXAS").GetRawText();

        passo40 = "movimentacao > lancamento > voltar";
        await pagina.GotoAsync(endereco + "/cad/pessoa.html?id=" + antigo40 + "#movimentacao", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var mov40 = pagina.Locator("#movimentacao");
        await mov40.Locator("tbody tr").First.WaitForAsync(new() { Timeout = 30000 });
        await mov40.Locator(".movimentacao-filtros select").Nth(1).SelectOptionAsync("PAGA");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        await mov40.Locator("tbody tr.clicavel").First.WaitForAsync(new() { Timeout = 30000 });
        await mov40.Locator("tbody tr.clicavel").First.ClickAsync();
        await pagina.WaitForURLAsync(u => u.Contains("/fin/lancamento.html"), new() { Timeout = 15000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        if (!(await pagina.Locator("#link-voltar").InnerTextAsync()).Contains("movimentação do parceiro")) throw new Exception("o link nao diz movimentacao do parceiro");
        async Task ConferirVolta40(string como)
        {
            await pagina.WaitForURLAsync(u => u.Contains("/cad/pessoa.html?id=" + antigo40 + "&"), new() { Timeout = 15000 });
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            await mov40.Locator("tbody tr.clicavel").First.WaitForAsync(new() { Timeout = 30000 });
            if (await mov40.Locator(".movimentacao-filtros select").Nth(1).InputValueAsync() != "PAGA") throw new Exception(como + ": o filtro se perdeu");
        }
        await pagina.Locator("#botao-voltar").ClickAsync();
        await ConferirVolta40("botao Voltar");
        await mov40.Locator("tbody tr.clicavel").First.ClickAsync();
        await pagina.WaitForURLAsync(u => u.Contains("/fin/lancamento.html"), new() { Timeout = 15000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        await pagina.GoBackAsync(new() { WaitUntil = WaitUntilState.NetworkIdle });
        await ConferirVolta40("voltar do navegador");

        passo40 = "corrigir parceiro: janela";
        await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=P&id=" + id40, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#botao-corrigir-parceiro").ClickAsync();
        var j40 = pagina.Locator("#janela-corrigir-parceiro[open]");
        await j40.WaitForAsync(new() { Timeout = 15000 });
        var ok40 = j40.Locator(".janela-botoes .botao-principal");
        for (var n = 0; n < 5 && !await ok40.IsEnabledAsync(); n++)
        {
            var campo40 = j40.Locator(".seletor-campo");
            await campo40.FillAsync("");
            await campo40.PressSequentiallyAsync("ltda");
            await j40.Locator(".seletor-lista:not([hidden]) .seletor-opcao").Nth(n).ClickAsync(new() { Timeout = 10000 });
            await pagina.WaitForTimeoutAsync(1200);
        }
        if (!await ok40.IsEnabledAsync()) throw new Exception("a previa nao liberou o botao: " + await j40.Locator("#corrigir-erro").InnerTextAsync());
        await ok40.ClickAsync();
        if (!(await j40.Locator("#corrigir-erro").InnerTextAsync()).Contains("motivo")) throw new Exception("sem motivo nao recusou");
        await j40.Locator("#corrigir-motivo").FillAsync("teste automatico das telas");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(@"C:\SistemaCMJ\testes\telas\saida", "Corrigir_parceiro_janela.png") });

        passo40 = "corrigir parceiro: gravar";
        await ok40.ClickAsync();
        await pagina.Locator("dialog.janela").Last.Locator(".botao-principal", new() { HasText = "Gravar" }).ClickAsync();
        corrigido40 = true;
        await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === 'Concluído'; }", null, new() { Timeout = 15000 });
        await pagina.Locator("dialog.janela").Last.Locator(".botao-principal").ClickAsync();
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var depois40 = (await Api("/api/fin/lancamentos/" + id40)).GetProperty("dados");
        if (depois40.GetProperty("ID_PESSOA").GetInt32() == antigo40) throw new Exception("o parceiro nao mudou");
        if (depois40.GetProperty("BAIXAS").GetRawText() != baixasAntes) throw new Exception("a baixa mudou");
        await pagina.Locator("#bloco-confirmados", new() { HasText = "Parceiro corrigido" }).WaitForAsync(new() { Timeout = 15000 });
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(@"C:\SistemaCMJ\testes\telas\saida", "Corrigir_parceiro_ficha.png") });
        var motivo40 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo40.Length == 0, "R1: voltar para a movimentacao do parceiro (botao e navegador) e corrigir o parceiro do lancamento pago nº " + id40, motivo40);
    }
    catch (Exception erro) { await Foto("falha_r1"); Linha(false, "R1 (passo: " + passo40 + ")", erro.Message.Split('\n')[0]); }
    if (corrigido40)
    {
        var volta40 = await Corrigir40(antigo40, false);
        Linha(volta40.GetProperty("sucesso").GetBoolean(), "R1: parceiro de antes devolvido ao lancamento nº " + id40, volta40.GetProperty("mensagem").GetString() ?? "");
    }
}

// ---------------------------------------------------------------- 41) PDF dos boletos pela API (B2c, 22/12/2026)
// Boletos inventados do sql/local/B2c_Boletos_Das_Telas_LOCAL.sql. A Cobrança fica desligada no LOCAL até o B5: nesse estado confere só a
// recusa; para o teste completo, ligar antes com o sql/local/B2c_Ligar_Cobranca_LOCAL.sql e desligar depois.
{
    var passo41 = "conferir";
    try
    {
        async Task<JsonElement> Boleto41(string caminho, object pedido) =>
            await pagina.EvaluateAsync<JsonElement>(@"async ([u, p]) => {
                const r = await fetch(u, { method: 'POST', credentials: 'same-origin', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, body: p });
                if (!(r.headers.get('content-type') || '').includes('pdf')) return { pdf: false, corpo: await r.json() };
                const b = new Uint8Array(await r.arrayBuffer()); let s = ''; for (const x of b) s += String.fromCharCode(x);
                return { pdf: true, nome: r.headers.get('content-disposition') || '', base64: btoa(s) }; }", new object[] { caminho, JsonSerializer.Serialize(pedido) });
        const string conferir41 = "/api/cob/boletos/pdf/conferir", pdf41 = "/api/cob/boletos/pdf";
        static string Msg41(JsonElement r) => r.GetProperty("pdf").GetBoolean() ? "(veio PDF)" : r.GetProperty("corpo").GetProperty("mensagem").GetString() ?? "";

        var primeiro41 = await Boleto41(conferir41, new { boletos = new long[] { 1 } });
        if (Msg41(primeiro41).Contains("não tem permissão"))
        {
            var recusa41 = await Boleto41(pdf41, new { boletos = new long[] { 1 }, acao = "IMPRIMIR" });
            Linha(!recusa41.GetProperty("pdf").GetBoolean() && Msg41(recusa41).Contains("não tem permissão"), "PDF dos boletos (B2c): Cobranca desligada, a API recusa", Msg41(recusa41));
        }
        else
        {
            passo41 = "achar os boletos das telas";
            var b41 = new Dictionary<int, long>();   // número da parcela inventada (= valor - 100) -> boleto
            for (long ini = 1; ini < 5000 && b41.Count < 9; ini += 100)
            {
                var r = await Boleto41(conferir41, new { boletos = Enumerable.Range(0, 100).Select(i => ini + i).ToArray(), conferencia = true });
                if (!r.GetProperty("corpo").GetProperty("sucesso").GetBoolean()) throw new Exception(Msg41(r));
                foreach (var x in r.GetProperty("corpo").GetProperty("dados").GetProperty("boletos").EnumerateArray())
                    if (x.GetProperty("cliente").GetString() == "Cliente das telas B2c") b41[(int)x.GetProperty("valor").GetDecimal() - 100] = x.GetProperty("id").GetInt64();
            }
            if (b41.Count != 9) throw new Exception("esperava 9 boletos, achei " + b41.Count + ": rodar sql/local/B2c_Boletos_Das_Telas_LOCAL.sql");
            var todos41 = Enumerable.Range(1, 9).Select(i => b41[i]).ToArray();

            passo41 = "regras";
            string Codigos(JsonElement r) => string.Join(",", r.GetProperty("corpo").GetProperty("dados").GetProperty("boletos").EnumerateArray().Select(x => x.GetProperty("codigo").GetString()));
            var cliente41 = Codigos(await Boleto41(conferir41, new { boletos = todos41 }));
            if (cliente41 != ",,NAO_REGISTRADO,HOMOLOGACAO,LIQUIDADO,BAIXA_PEDIDA,CANCELADO,RECUSADO,DADOS_NAO_BATEM") throw new Exception("via do cliente: " + cliente41);
            var via41 = Codigos(await Boleto41(conferir41, new { boletos = todos41, conferencia = true }));
            if (via41 != ",,,,LIQUIDADO,BAIXA_PEDIDA,CANCELADO,RECUSADO,DADOS_NAO_BATEM") throw new Exception("via de conferencia: " + via41);

            passo41 = "recusas do PDF";
            foreach (var (nome, pedido, frase) in new (string, object, string)[]
            {
                ("lista vazia", new { boletos = Array.Empty<long>(), acao = "IMPRIMIR" }, "pelo menos um boleto"),
                ("acao errada", new { boletos = new[] { b41[1] }, acao = "ENVIAR" }, "inválida"),
                ("nao registrado", new { boletos = new[] { b41[3] }, acao = "IMPRIMIR" }, "ainda não confirmou"),
                ("um bom e um pago", new { boletos = new[] { b41[1], b41[5] }, acao = "IMPRIMIR" }, "Nada saiu"),
                ("codigo de barras estragado", new { boletos = new[] { b41[9] }, acao = "IMPRIMIR" }, "não é a do código de barras")
            })
            {
                var r = await Boleto41(pdf41, pedido);
                if (r.GetProperty("pdf").GetBoolean() || !Msg41(r).Contains(frase)) throw new Exception(nome + ": " + Msg41(r));
            }

            passo41 = "PDF";
            foreach (var (arquivo, pedido, comeco, paginas) in new (string, object, string, int)[]
            {
                ("Boleto_api_um.pdf", new { boletos = new[] { b41[1] }, acao = "EXPORTAR" }, "Boleto_26_2", 1),
                ("Boleto_api_varios.pdf", new { boletos = new[] { b41[2], b41[1] }, acao = "IMPRIMIR" }, "Boletos_2_", 2),
                ("Boleto_api_conferencia.pdf", new { boletos = new[] { b41[3], b41[4] }, acao = "IMPRIMIR", conferencia = true }, "Conferencia_Boletos_2_", 2)
            })
            {
                var r = await Boleto41(pdf41, pedido);
                if (!r.GetProperty("pdf").GetBoolean()) throw new Exception(arquivo + ": " + Msg41(r));
                if (!r.GetProperty("nome").GetString()!.Contains("filename=" + comeco)) throw new Exception(arquivo + ": nome " + r.GetProperty("nome").GetString());
                var bytes = Convert.FromBase64String(r.GetProperty("base64").GetString()!);
                var qtd = System.Text.RegularExpressions.Regex.Matches(System.Text.Encoding.Latin1.GetString(bytes), @"/Type\s*/Page\b(?!s)").Count;
                if (bytes.Length < 1000 || bytes[0] != '%' || (qtd > 0 && qtd != paginas)) throw new Exception(arquivo + ": PDF invalido (" + qtd + " paginas)");
                await File.WriteAllBytesAsync(Path.Combine(config.TryGetProperty("pastaSaida", out var ps41) ? ps41.GetString()! : pastaFotos, arquivo), bytes);
            }
            Linha(true, "PDF dos boletos (B2c): regras, recusas, um, varios num PDF e via de conferencia");
        }
    }
    catch (Exception erro) { Linha(false, "PDF dos boletos B2c (passo: " + passo41 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 42) Remessa dos boletos pela API (B3c, 23/12/2026)
// Convênio de homologação inventado: sql/local/B3c_Remessa_Das_Telas_LOCAL.sql, rodado antes de cada teste completo (com a Cobrança ligada).
// Cobrança desligada: confere só a recusa.
{
    var passo42 = "previa";
    try
    {
        async Task<JsonElement> Api42(string metodo, string caminho, object? pedido = null) =>
            await pagina.EvaluateAsync<JsonElement>(@"async ([m, u, p]) => {
                const r = await fetch(u, { method: m, credentials: 'same-origin', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, body: m === 'GET' ? undefined : p });
                if ((r.headers.get('content-type') || '').includes('json')) return { arquivo: false, corpo: await r.json() };
                const b = new Uint8Array(await r.arrayBuffer()); let s = ''; for (const x of b) s += String.fromCharCode(x);
                return { arquivo: true, nome: r.headers.get('content-disposition') || '', texto: s }; }", new object[] { metodo, caminho, JsonSerializer.Serialize(pedido ?? new { }) });
        static string Msg42(JsonElement r) => r.GetProperty("arquivo").GetBoolean() ? "(veio arquivo)" : r.GetProperty("corpo").GetProperty("mensagem").GetString() ?? "";
        static bool Ok42(JsonElement r) => !r.GetProperty("arquivo").GetBoolean() && r.GetProperty("corpo").GetProperty("sucesso").GetBoolean();
        static JsonElement Dados42(JsonElement r) => Ok42(r) ? r.GetProperty("corpo").GetProperty("dados") : throw new Exception(Msg42(r));
        async Task Recusa42(string nome, Task<JsonElement> chamada, string frase)
        {
            var r = await chamada;
            if (Ok42(r) || !Msg42(r).Contains(frase)) throw new Exception(nome + ": " + Msg42(r));
        }

        if (Msg42(await Api42("GET", "/api/cob/remessas/previa?idConvenio=1")).Contains("não tem permissão"))
        {
            await Recusa42("lista", Api42("GET", "/api/cob/remessas"), "não tem permissão");
            await Recusa42("gerar", Api42("POST", "/api/cob/remessas", new { idConvenio = 1, qtdEntradas = 1, qtdBaixas = 0, valorEntradas = 1 }), "não tem permissão");
            await Recusa42("arquivo", Api42("POST", "/api/cob/remessas/1/arquivo"), "não tem permissão");
            await Recusa42("enviada", Api42("POST", "/api/cob/remessas/1/enviada"), "não tem permissão");
            await Recusa42("desfazer", Api42("POST", "/api/cob/remessas/1/desfazer", new { motivo = "teste das telas" }), "não tem permissão");
            Linha(true, "Remessa (B3c): Cobranca desligada, a API recusa tudo");
        }
        else
        {
            var convenio42 = 0; JsonElement previa42 = default;
            for (var i = 1; i <= 60 && convenio42 == 0; i++)
            {
                var r = await Api42("GET", "/api/cob/remessas/previa?idConvenio=" + i);
                if (Ok42(r) && Dados42(r).GetProperty("boletos").EnumerateArray().Any(b => b.GetProperty("cliente").GetString() == "Cliente das telas B3c")) { convenio42 = i; previa42 = Dados42(r); }
            }
            if (convenio42 == 0) throw new Exception("nao achei os boletos: rodar sql/local/B3c_Remessa_Das_Telas_LOCAL.sql");
            var q42 = previa42.GetProperty("qtdEntradas").GetInt32(); var v42 = previa42.GetProperty("valorEntradas").GetDecimal();
            if (q42 != 2 || v42 != 403m || !previa42.GetProperty("homologacao").GetBoolean()) throw new Exception("previa: " + previa42.GetRawText());
            var pedido42 = new { idConvenio = convenio42, qtdEntradas = q42, qtdBaixas = 0, valorEntradas = v42 };

            passo42 = "gerar";
            await Recusa42("sem os totais", Api42("POST", "/api/cob/remessas", new { idConvenio = convenio42 }), "Confira a prévia");
            await Recusa42("total errado", Api42("POST", "/api/cob/remessas", new { idConvenio = convenio42, qtdEntradas = 1, qtdBaixas = 0, valorEntradas = v42 }), "A lista mudou");
            var g42 = Dados42(await Api42("POST", "/api/cob/remessas", pedido42));
            long id42 = g42.GetProperty("id").GetInt64(); var numero42 = g42.GetProperty("numero").GetInt32(); var arq42 = g42.GetProperty("arquivo").GetString()!;
            await Recusa42("previa vazia", Api42("GET", "/api/cob/remessas/previa?idConvenio=" + convenio42), "Não há nada para enviar");
            await Recusa42("marcar sem baixar", Api42("POST", $"/api/cob/remessas/{id42}/enviada"), "ainda não foi baixado");

            passo42 = "baixar";
            var a42 = await Api42("POST", $"/api/cob/remessas/{id42}/arquivo"); var b42 = await Api42("POST", $"/api/cob/remessas/{id42}/arquivo");
            if (!a42.GetProperty("arquivo").GetBoolean()) throw new Exception(Msg42(a42));
            var texto42 = a42.GetProperty("texto").GetString()!;
            if (texto42 != b42.GetProperty("texto").GetString()) throw new Exception("baixar de novo trouxe outro arquivo");
            if (texto42.Length % 242 != 0 || !texto42.StartsWith("748") || texto42.Split("\r\n").Any(l => l.Length is not (0 or 240))) throw new Exception("arquivo fora do formato: " + texto42.Length);
            if (!a42.GetProperty("nome").GetString()!.Contains(arq42)) throw new Exception("nome: " + a42.GetProperty("nome").GetString());
            await File.WriteAllTextAsync(Path.Combine(config.TryGetProperty("pastaSaida", out var ps42) ? ps42.GetString()! : pastaFotos, "Remessa_api_teste.txt"), texto42, System.Text.Encoding.ASCII);

            passo42 = "lembrete";
            var pend42 = Dados42(await Api42("GET", "/api/cob/remessas/pendentes")).EnumerateArray().Where(x => x.GetProperty("ID_REMESSA").GetInt64() == id42).ToList();
            if (pend42.Count != 1 || !pend42[0].GetProperty("LEMBRETE").GetString()!.Contains("homologação") || !pend42[0].GetProperty("PODE_MARCAR").GetBoolean() || !pend42[0].GetProperty("PODE_DESFAZER").GetBoolean()) throw new Exception("pendentes: " + pend42.Count);

            passo42 = "desfazer";
            await Recusa42("sem motivo", Api42("POST", $"/api/cob/remessas/{id42}/desfazer", new { motivo = "" }), "Informe o motivo");
            var d42 = await Api42("POST", $"/api/cob/remessas/{id42}/desfazer", new { motivo = "teste das telas" });
            if (!Ok42(d42) || !Msg42(d42).Contains("Apague o arquivo " + arq42)) throw new Exception(Msg42(d42));
            await Recusa42("arquivo desfeito", Api42("POST", $"/api/cob/remessas/{id42}/arquivo"), "foi desfeita");

            passo42 = "gerar de novo e marcar";
            var g2 = Dados42(await Api42("POST", "/api/cob/remessas", pedido42)); id42 = g2.GetProperty("id").GetInt64();
            if (g2.GetProperty("numero").GetInt32() != numero42 || g2.GetProperty("arquivo").GetString() == arq42) throw new Exception("numero ou nome: " + g2.GetRawText());
            if (!(await Api42("POST", $"/api/cob/remessas/{id42}/arquivo")).GetProperty("arquivo").GetBoolean()) throw new Exception("nao baixou a segunda");
            var m42 = await Api42("POST", $"/api/cob/remessas/{id42}/enviada");
            if (!Ok42(m42)) throw new Exception(Msg42(m42));
            await Recusa42("marcar de novo", Api42("POST", $"/api/cob/remessas/{id42}/enviada"), "já foi marcada");
            await Recusa42("desfazer enviada", Api42("POST", $"/api/cob/remessas/{id42}/desfazer", new { motivo = "teste das telas" }), "já foi marcada");
            var lista42 = Dados42(await Api42("GET", "/api/cob/remessas?idConvenio=" + convenio42)).EnumerateArray().Select(x => x.GetProperty("SITUACAO").GetString()).ToList();
            if (string.Join(",", lista42) != "ENVIADA,DESFEITA") throw new Exception("lista: " + string.Join(",", lista42));
            Linha(true, "Remessa (B3c): previa, gerar, baixar duas vezes, lembrete, desfazer, gerar de novo e Ja enviei");
        }
    }
    catch (Exception erro) { Linha(false, "Remessa B3c (passo: " + passo42 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 43) Conciliação: linha que é a soma de vários recebimentos (B4d2b, 23/12/2026)
// Conta "Sicredi Orion", ago a out/2026 (extrato real no LOCAL): etiqueta "Soma de N", detalhe com a soma, "Conferir ou
// trocar" abre com os recebimentos já marcados (Cancelar) e "Conciliar com estes N" concilia de verdade; no fim, desfaz.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo43 = "conta";
    long idConta43 = 0, idLinha43 = 0;
    async Task<JsonElement> Post43(string caminho, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { caminho, JsonSerializer.Serialize(corpo) });
    async Task<JsonElement?> Linha43()
    {
        var r = await Api("/api/banco/conciliacao/linhas?idConta=" + idConta43 + "&de=2026-08-01&ate=2026-10-31&situacao=TODAS");
        foreach (var l in r.GetProperty("dados").EnumerateArray())
            if (idLinha43 == 0 ? l.GetProperty("QTD_CONJUNTO").GetInt32() > 0 : l.GetProperty("ID_EXTRATO_LINHA").GetInt64() == idLinha43) return l;
        return null;
    }
    try
    {
        var saldos43 = await Api("/api/banco/saldos?todas=true&inativas=true");
        foreach (var s in saldos43.GetProperty("dados").EnumerateArray())
            if (s.GetProperty("DESCRICAO").GetString() == "Sicredi Orion") idConta43 = s.GetProperty("ID_CONTA").GetInt64();
        if (idConta43 == 0) throw new Exception("conta Sicredi Orion nao encontrada");
        var antes43 = await Linha43() ?? throw new Exception("nenhuma linha com conjunto na Orion (ago a out/2026)");
        idLinha43 = antes43.GetProperty("ID_EXTRATO_LINHA").GetInt64();
        var qtd43 = antes43.GetProperty("QTD_CONJUNTO").GetInt32();

        passo43 = "etiqueta";
        await pagina.GotoAsync(endereco + "/banco/conciliacao.html?conta=" + idConta43 + "&de=2026-08-01&ate=2026-10-31", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#situacoes [data-situacao=SUGESTAO]").ClickAsync();
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var linha43 = pagina.Locator("#linhas tr.clicavel", new() { HasText = "Soma de " }).First;
        await linha43.WaitForAsync(new() { Timeout = 10000 });
        if (!(await linha43.InnerTextAsync()).Contains("Soma de " + qtd43)) throw new Exception("etiqueta: " + await linha43.InnerTextAsync());

        passo43 = "detalhe";
        await linha43.ClickAsync();
        var bloco43 = pagina.Locator("#linhas .conjunto");
        await bloco43.WaitForAsync(new() { Timeout = 10000 });
        if (await bloco43.Locator("li").CountAsync() != qtd43) throw new Exception("detalhe sem os " + qtd43 + " recebimentos");
        var soma43 = (await bloco43.Locator(".conjunto-soma").InnerTextAsync()).Replace("Soma: ", "").Split(" · valor da linha: ");
        if (soma43.Length != 2 || soma43[0].Trim() != soma43[1].Trim()) throw new Exception("soma: " + string.Join(" / ", soma43));
        await Foto("visual_conciliacao_soma");

        passo43 = "conferir ou trocar";
        await bloco43.Locator("button", new() { HasText = "Conferir ou trocar" }).ClickAsync();
        var janela43 = pagina.Locator("dialog.janela[open]");
        await janela43.WaitForAsync(new() { Timeout = 10000 });
        if (await janela43.Locator(".lista-escolha input:checked").CountAsync() != qtd43) throw new Exception("a janela nao abriu com os " + qtd43 + " marcados");
        if (!(await janela43.Locator(".soma-escolha").InnerTextAsync()).Contains("confere")) throw new Exception("a soma da janela nao confere");
        await janela43.Locator("button", new() { HasText = "Cancelar" }).ClickAsync();

        passo43 = "conciliar com um clique";
        await bloco43.Locator("button", new() { HasText = "Conciliar com estes " + qtd43 }).ClickAsync();
        await pagina.WaitForFunctionAsync("() => document.querySelector('dialog.janela[open] h2')", null, new() { Timeout = 15000 });
        if ((await JanelaAberta())?.Titulo != "Concluído") throw new Exception("esperava \"Concluído\": " + (await JanelaAberta())?.Texto);
        await pagina.Locator("dialog.janela[open] button", new() { HasText = "OK" }).First.ClickAsync();
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var feita43 = await Linha43();
        if (feita43?.GetProperty("SITUACAO").GetString() != "CONCILIADA") throw new Exception("a linha nao ficou conciliada");
        if (JsonDocument.Parse(feita43.Value.GetProperty("MOVIMENTOS").GetString()!).RootElement.GetArrayLength() != qtd43) throw new Exception("quantidade de movimentos ligados");

        passo43 = "desfazer";
        var d43 = await Post43("/api/banco/conciliacao/situacao", new { acao = "DESFAZER", linhas = new[] { idLinha43 }, motivo = "teste das telas B4d2b" });
        if (!d43.GetProperty("sucesso").GetBoolean()) throw new Exception(d43.GetProperty("mensagem").GetString());
        var volta43 = await Linha43();
        if (volta43?.GetProperty("SITUACAO").GetString() != "PENDENTE" || volta43.Value.GetProperty("QTD_CONJUNTO").GetInt32() != qtd43) throw new Exception("a sugestao nao voltou depois de desfazer");
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "conciliacao, soma de recebimentos (B4d2b): " + qtd43 + " recebimentos, janela ja marcada, um clique concilia, desfazer devolve a sugestao");
    }
    catch (Exception erro)
    {
        await Foto("falha_conciliacao_soma");
        Linha(false, "conciliacao, soma de recebimentos B4d2b (passo: " + passo43 + ")", erro.Message.Split('\n')[0]);
        try { if (idLinha43 > 0 && (await Linha43())?.GetProperty("SITUACAO").GetString() == "CONCILIADA") await Post43("/api/banco/conciliacao/situacao", new { acao = "DESFAZER", linhas = new[] { idLinha43 }, motivo = "teste das telas B4d2b" }); } catch { }
    }
}

// ---------------------------------------------------------------- 44) Intervalo Semestral nas parcelas (R28, 23/12/2026; nada gravado)
{
    errosJs.Clear();
    try
    {
        await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#valorTotal").FillAsync("100,00");
        await pagina.Locator("#valorTotal").DispatchEventAsync("change");
        await pagina.Locator("#qtdParcelas").FillAsync("3");
        await pagina.Locator("#primeiroVencimento").FillAsync("2027-08-31");
        await pagina.Locator("#intervalo").SelectOptionAsync(new SelectOptionValue { Label = "Semestral" });
        await pagina.Locator("#botao-gerar").ClickAsync();
        var datas44 = await pagina.EvaluateAsync<string>("() => [...document.querySelectorAll('#linhas-parcelas input[type=date]')].map((x) => x.value).join(',')");
        if (datas44 != "2027-08-31,2028-02-29,2028-08-31") throw new Exception("vencimentos: " + datas44);
        if ((await pagina.Locator("#soma-parcelas").InnerTextAsync()).Trim() != "100,00") throw new Exception("soma das parcelas");
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        Linha(true, "parcelas com intervalo Semestral (R28): 31/08/2027, 29/02/2028, 31/08/2028");
    }
    catch (Exception erro) { await Foto("falha_semestral"); Linha(false, "intervalo Semestral (R28)", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 45) Dados de reajuste na venda nova (R27b, 23/12/2026)
// Conta a receber de teste (3 parcelas de 333,33, vencimentos em 2035; criada uma vez, só no LOCAL): a janela pede a data-base,
// refaz a prévia, desmarca uma parcela, grava de verdade, abre de novo com os dados e desfaz. A oferta de atualizar pelo último
// índice e o motivo são conferidos com a resposta da prévia trocada no caminho (nenhum reajuste é aplicado no LOCAL).
{
    errosJs.Clear();
    errosApi.Clear();
    var passo45 = "conta de teste";
    const string hist45 = "Mensal - Teste das telas R27b";
    long id45 = 0;
    async Task<JsonElement> Post45(string caminho, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { caminho, JsonSerializer.Serialize(corpo) });
    async Task<List<JsonElement>> Gravados45() => (await Api("/api/fin/lancamentos/" + id45 + "/reajuste-dados")).GetProperty("dados").EnumerateArray().Where(x => x.GetProperty("SITUACAO").GetString() == "GRAVADO").ToList();
    async Task Desfazer45() { foreach (var g in await Gravados45()) await Post45("/api/fin/reajuste-dados/" + g.GetProperty("ID_REAJUSTE_DADOS").GetInt32() + "/desfazer", new { motivo = "teste das telas R27b" }); }
    try
    {
        await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        async Task<long> Achar45() => (await Api("/api/fin/lancamentos?tipo=R&texto=" + Uri.EscapeDataString(hist45))).GetProperty("dados").EnumerateArray().Select(x => x.GetProperty("ID_LANCAMENTO").GetInt64()).FirstOrDefault();
        id45 = await Achar45();
        if (id45 == 0)
        {
            var modelo45 = (await Api("/api/fin/lancamentos?tipo=R&situacao=ABERTA&porPagina=30")).GetProperty("dados").EnumerateArray().First(x => x.GetProperty("ID_PESSOA").ValueKind == JsonValueKind.Number).GetProperty("ID_LANCAMENTO").GetInt64();
            var m45 = (await Api("/api/fin/lancamentos/" + modelo45)).GetProperty("dados");
            var hoje45 = DateTime.Today.ToString("yyyy-MM-dd");
            object Corpo45(string[] avisos) => new
            {
                tipo = "R", idPessoa = m45.GetProperty("ID_PESSOA").GetInt32(), idCentroCusto = m45.GetProperty("ID_CENTRO_CUSTO").GetInt32(), idPlanoConta = m45.GetProperty("ID_PLANO_CONTA").GetInt32(),
                historico = hist45, observacao = "Conta usada pelos testes automaticos das telas (so no LOCAL).", dtEmissao = hoje45, valorTotal = 999.99m, previsao = false, integracao = "COMPLETA",
                parcelas = new[] { "2035-01-10", "2035-02-12", "2035-03-12" }.Select(v => new { vencimento = v, valor = 333.33m }).ToArray(), avisosConfirmados = avisos
            };
            var g45 = await Post45("/api/fin/lancamentos", Corpo45(Array.Empty<string>()));
            if (!g45.GetProperty("sucesso").GetBoolean() && g45.GetProperty("dados").ValueKind == JsonValueKind.Object && g45.GetProperty("dados").TryGetProperty("avisos", out var av45))
                g45 = await Post45("/api/fin/lancamentos", Corpo45(av45.EnumerateArray().Select(a => a.GetProperty("codigo").GetString()!).ToArray()));
            if (!g45.GetProperty("sucesso").GetBoolean()) throw new Exception("criar: " + g45.GetProperty("mensagem").GetString());
            id45 = await Achar45();
            if (id45 == 0) throw new Exception("a conta criada nao apareceu na lista");
        }
        await Desfazer45();
        var antes45 = (await Api("/api/fin/lancamentos/" + id45)).GetProperty("dados").GetProperty("PARCELAS").GetRawText();

        passo45 = "abrir a janela";
        var ficha45 = endereco + "/fin/lancamento.html?tipo=R&id=" + id45 + "#parcelas";
        async Task<ILocator> Abrir45()
        {
            await pagina.GotoAsync("about:blank");
            await pagina.GotoAsync(ficha45, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#botao-reajuste-dados").ClickAsync();
            var j = pagina.Locator("#janela-reajuste-dados[open]");
            await j.WaitForAsync(new() { Timeout = 15000 });
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            await pagina.WaitForFunctionAsync("() => { const c = document.querySelector('#rd-linhas input[data-campo=valorContrato]'); return c && c.value; }", null, new() { Timeout = 15000 });
            return j;
        }
        async Task Aviso45(string texto)
        {
            try { await pagina.Locator("#rd-aviso", new() { HasText = texto }).WaitForAsync(new() { Timeout = 10000 }); }
            catch (TimeoutException) { throw new Exception("esperava \"" + texto + "\", veio \"" + await pagina.Locator("#rd-aviso").InnerTextAsync() + "\""); }
        }
        async Task Confirmar45(string titulo, string botao)
        {
            await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === t; }", titulo, new() { Timeout = 15000 });
            await pagina.Locator("dialog.janela[open]").Last.Locator(".janela-botoes .botao-principal", new() { HasText = botao }).ClickAsync();
        }
        var j45 = await Abrir45();
        await Aviso45("Informe o mês da data-base.");
        if (await j45.Locator("#rd-linhas tr").CountAsync() != 3) throw new Exception("a janela nao trouxe as 3 parcelas");
        if (await j45.Locator("#rd-linhas input[data-campo=tipo]").First.InputValueAsync() != "Mensal") throw new Exception("tipo nao veio do historico");
        await j45.Locator("#janela-reajuste-dados .janela-botoes .botao-principal, .janela-botoes .botao-principal").First.ClickAsync();
        await Confirmar45("Atenção", "OK");

        passo45 = "previa";
        var base45 = DateTime.Today.AddMonths(-3).ToString("yyyy-MM");
        await j45.Locator("#rd-mes").FillAsync(base45);
        await j45.Locator("#rd-mes").DispatchEventAsync("change");
        await Aviso45("3 parcela(s) vão receber os dados.");
        var valor45 = j45.Locator("#rd-linhas input[data-campo=valorContrato]").First;
        await valor45.FillAsync("abc");
        await valor45.DispatchEventAsync("change");
        await Aviso45("Parcela 1: número inválido");
        await valor45.FillAsync("300,00");
        await valor45.DispatchEventAsync("change");
        await Aviso45("3 parcela(s) vão receber os dados.");
        await j45.Locator("#rd-linhas input[type=checkbox]").Nth(2).UncheckAsync();
        await Aviso45("2 parcela(s) vão receber os dados.");
        await j45.Locator("#rd-sofre").SelectOptionAsync("N");
        if (await j45.Locator("#rd-mes").IsVisibleAsync()) throw new Exception("valor fixo ainda pede a data-base");
        await j45.Locator("#rd-sofre").SelectOptionAsync("S");
        await Aviso45("2 parcela(s) vão receber os dados.");
        if (await valor45.InputValueAsync() != "300,00") throw new Exception("a previa apagou o valor digitado");
        await Foto("visual_reajuste_dados");
        if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-reajuste-dados'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado");

        passo45 = "gravar";
        await j45.Locator(".janela-botoes .botao-principal").ClickAsync();
        await Confirmar45("Gravar?", "Gravar");
        await Confirmar45("Concluído", "OK");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var feitos45 = await Gravados45();
        if (feitos45.Count != 1 || feitos45[0].GetProperty("QTD_PARCELAS").GetInt32() != 2 || feitos45[0].GetProperty("INDICE").GetString() != "INCC-M") throw new Exception("gravacao: " + feitos45.Count);
        if ((await Api("/api/fin/lancamentos/" + id45)).GetProperty("dados").GetProperty("PARCELAS").GetRawText() != antes45) throw new Exception("as parcelas mudaram de valor");

        passo45 = "abrir com os dados";
        j45 = await Abrir45();
        await Aviso45("1 parcela(s) vão receber os dados.");   // só a que ficou de fora
        if (await j45.Locator("#rd-mes").InputValueAsync() != base45) throw new Exception("a data-base gravada nao voltou");
        if (await j45.Locator("#rd-linhas input[data-campo=valorContrato]").First.InputValueAsync() != "300,00") throw new Exception("o valor do contrato gravado nao voltou");

        passo45 = "oferta e motivo (resposta trocada)";
        await pagina.RouteAsync("**/reajuste-dados", async rota =>
        {
            if (rota.Request.Method != "POST") { await rota.ContinueAsync(); return; }
            var resposta = await rota.FetchAsync();
            var texto = (await resposta.TextAsync()).Replace("\"OFERECE_ATUALIZAR\":false", "\"OFERECE_ATUALIZAR\":true").Replace("\"PEDE_MOTIVO\":false", "\"PEDE_MOTIVO\":true").Replace("\"MES_ULTIMO_INDICE\":null", "\"MES_ULTIMO_INDICE\":\"2026-11-01\"");
            await rota.FulfillAsync(new() { Response = resposta, Body = texto });
        });
        await j45.Locator("#rd-linhas input[type=checkbox]").Nth(2).UncheckAsync();
        await j45.Locator("#rd-linhas input[type=checkbox]").Nth(2).CheckAsync();
        await j45.Locator("#rd-oferta", new() { HasText = "O índice de 11/2026 já foi aplicado" }).WaitForAsync(new() { Timeout = 10000 });
        var pedido45 = await pagina.RunAndWaitForRequestAsync(() => j45.Locator("#rd-aplicar").CheckAsync(), r => r.Url.EndsWith("/reajuste-dados") && r.Method == "POST");
        if (!(pedido45.PostData ?? "").Contains("\"aplicarUltimo\":true")) throw new Exception("a marca de atualizar nao foi enviada");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        await j45.Locator(".janela-botoes .botao-principal").ClickAsync();
        await pagina.Locator("dialog.janela[open]", new() { HasText = "informe o motivo da correção" }).Last.WaitForAsync(new() { Timeout = 10000 });
        await Confirmar45("Atenção", "OK");
        await Foto("visual_reajuste_dados_oferta");
        await pagina.UnrouteAsync("**/reajuste-dados");

        passo45 = "desfazer pela janela";
        await j45.Locator("#rd-historico summary").ClickAsync();
        await j45.Locator("#rd-historico button", new() { HasText = "Desfazer" }).First.ClickAsync();
        var motivo45j = pagina.Locator("dialog.janela[open]", new() { HasText = "Desfazer os dados de reajuste?" }).Last;
        await motivo45j.Locator("textarea").FillAsync("teste das telas R27b");
        await motivo45j.Locator(".botao-principal").ClickAsync();
        await Confirmar45("Concluído", "OK");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        if ((await Gravados45()).Count != 0) throw new Exception("nao desfez");

        passo45 = "API e descarte";
        var sem45 = await Post45("/api/fin/lancamentos/" + id45 + "/reajuste-dados", new { mesBase = base45, somenteConferir = false });
        if (sem45.GetProperty("sucesso").GetBoolean() || !sem45.GetProperty("mensagem").GetString()!.Contains("prévia")) throw new Exception("gravou sem o total da previa");
        var tot45 = await Post45("/api/fin/lancamentos/" + id45 + "/reajuste-dados", new { mesBase = base45, somenteConferir = false, totalPrevia = 1m });
        if (tot45.GetProperty("sucesso").GetBoolean() || (await Gravados45()).Count != 0) throw new Exception("gravou com o total da previa diferente");
        j45 = await Abrir45();
        await j45.Locator("#rd-mes").FillAsync(base45);
        await j45.Locator("#rd-mes").DispatchEventAsync("change");
        await Aviso45("3 parcela(s) vão receber os dados.");
        await pagina.Keyboard.PressAsync("Escape");
        await Confirmar45("Descartar alterações?", "Descartar");
        await j45.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
        await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=P", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (!await pagina.Locator("#botao-reajuste-dados").EvaluateAsync<bool>("(b) => b.hidden")) throw new Exception("o botao aparece na conta a pagar");
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "dados de reajuste (R27b): previa, gravar 2 de 3 parcelas, abrir com os dados, oferta e motivo, desfazer e descarte (conta nº " + id45 + ")");
    }
    catch (Exception erro)
    {
        await Foto("falha_reajuste_dados");
        Linha(false, "dados de reajuste R27b (passo: " + passo45 + ")", erro.Message.Split('\n')[0]);
        try { await pagina.UnrouteAsync("**/reajuste-dados"); if (id45 > 0) await Desfazer45(); } catch { }
    }
}

// ---------------------------------------------------------------- 46) Vendas sem os dados de reajuste e valor mudado à mão (R27c, 23/12/2026)
// Usa a conta de teste da seção 45: o aviso na ficha, o quadro na tela do reajuste e o atalho "Informar"; grava os dados com o valor
// do contrato diferente do valor da parcela (como numa parcela já reajustada), confere que o aviso e o quadro somem, muda o valor à
// mão, vê o aviso, volta sem gravar e desfaz os dados. O valor da parcela nunca é gravado.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo46 = "conta de teste";
    long id46 = 0;
    async Task<JsonElement> Post46(string caminho, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { caminho, JsonSerializer.Serialize(corpo) });
    async Task Desfazer46()
    {
        foreach (var g in (await Api("/api/fin/lancamentos/" + id46 + "/reajuste-dados")).GetProperty("dados").EnumerateArray().Where(x => x.GetProperty("SITUACAO").GetString() == "GRAVADO").ToList())
            await Post46("/api/fin/reajuste-dados/" + g.GetProperty("ID_REAJUSTE_DADOS").GetInt32() + "/desfazer", new { motivo = "teste das telas R27c" });
    }
    async Task Ir46(string caminho)
    {
        await pagina.GotoAsync("about:blank");
        await pagina.GotoAsync(endereco + caminho, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
    }
    try
    {
        await Ir46("/fin/lancamentos.html?tipo=R");
        id46 = (await Api("/api/fin/lancamentos?tipo=R&texto=" + Uri.EscapeDataString("Mensal - Teste das telas R27b"))).GetProperty("dados").EnumerateArray().Select(x => x.GetProperty("ID_LANCAMENTO").GetInt64()).FirstOrDefault();
        if (id46 == 0) throw new Exception("a conta da secao 45 nao existe");
        await Desfazer46();
        var ficha46 = "/fin/lancamento.html?tipo=R&id=" + id46;

        passo46 = "quadro na tela do reajuste";
        await Ir46("/fin/reajuste.html");
        var linha46 = pagina.Locator("#linhas-sem-dados tr", new() { HasText = "Mensal - Teste das telas R27b" });
        await linha46.WaitForAsync(new() { Timeout = 10000 });
        if (!(await linha46.InnerTextAsync()).Contains("999,99")) throw new Exception("total da venda: " + await linha46.InnerTextAsync());
        await pagina.Locator("#titulo-sem-dados .parametro-numeros, #titulo-sem-dados", new() { HasText = "nº 203" }).First.WaitForAsync(new() { Timeout = 10000 });
        await Foto("visual_reajuste_sem_dados");
        if (await pagina.EvaluateAsync<bool>("() => document.documentElement.scrollWidth > document.documentElement.clientWidth + 1")) throw new Exception("a tela rola para o lado");
        await linha46.Locator("a.botao", new() { HasText = "Informar" }).ClickAsync();
        await pagina.WaitForURLAsync("**/fin/lancamento.html?tipo=R&id=" + id46 + "*", new() { Timeout = 15000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        if (!await pagina.Locator("#painel-parcelas").IsVisibleAsync()) throw new Exception("a ficha nao abriu na aba Parcelas");

        passo46 = "aviso na ficha";
        await pagina.Locator("#aviso-reajuste", new() { HasText = "3 parcelas desta venda estão sem os dados de reajuste" }).WaitForAsync(new() { Timeout = 10000 });
        await Foto("visual_ficha_sem_reajuste");
        await pagina.Locator("#botao-aviso-reajuste").ClickAsync();
        var j46 = pagina.Locator("#janela-reajuste-dados[open]");
        await j46.WaitForAsync(new() { Timeout = 15000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        await pagina.Keyboard.PressAsync("Escape");
        await j46.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });

        passo46 = "com os dados, o aviso some";
        var parc46 = (await Api("/api/fin/lancamentos/" + id46)).GetProperty("dados").GetProperty("PARCELAS");
        var ids46 = (parc46.ValueKind == JsonValueKind.String ? JsonDocument.Parse(parc46.GetString()!).RootElement : parc46).EnumerateArray().Select(p => p.GetProperty("id").GetInt64()).ToArray();
        var gr46 = await Post46("/api/fin/lancamentos/" + id46 + "/reajuste-dados", new { mesBase = DateTime.Today.AddMonths(-3).ToString("yyyy-MM"), parcelas = ids46.Select(i => new { id = i, valorContrato = 300m }).ToArray(), totalPrevia = 999.99m, somenteConferir = false });
        if (!gr46.GetProperty("sucesso").GetBoolean()) throw new Exception("gravar os dados: " + gr46.GetProperty("mensagem").GetString());
        await Ir46("/fin/reajuste.html");
        if (await pagina.Locator("#linhas-sem-dados tr", new() { HasText = "Mensal - Teste das telas R27b" }).CountAsync() != 0) throw new Exception("a venda com os dados continua no quadro");
        await Ir46(ficha46 + "#parcelas");
        if (await pagina.Locator("#aviso-reajuste").IsVisibleAsync()) throw new Exception("o aviso continua na ficha");

        passo46 = "valor mudado a mao";
        var antes46 = (await Api("/api/fin/lancamentos/" + id46)).GetProperty("dados").GetProperty("VALOR_TOTAL").GetDecimal();
        foreach (var (n46, v46) in new[] { (0, "343,33"), (1, "323,33") })
        {
            var campo46 = pagina.Locator("#linhas-parcelas input[inputmode=decimal]").Nth(n46);
            await campo46.FillAsync(v46);
            await campo46.DispatchEventAsync("change");
        }
        await pagina.Locator("#botao-gravar").ClickAsync();
        await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === 'Gravar?'; }", null, new() { Timeout = 15000 });
        await pagina.Locator("dialog.janela[open]").Last.Locator(".janela-botoes .botao-principal").ClickAsync();
        var av46 = pagina.Locator("dialog.janela-avisos[open]");
        await av46.WaitForAsync(new() { Timeout = 15000 });
        if (!(await av46.InnerTextAsync()).Contains("2 parcelas já foram reajustadas")) throw new Exception("aviso: " + (await av46.InnerTextAsync()).Replace('\n', ' '));
        await Foto("visual_valor_mudado_reajustada");
        await av46.Locator("button", new() { HasText = "Voltar e corrigir" }).ClickAsync();
        await av46.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
        var depois46 = (await Api("/api/fin/lancamentos/" + id46)).GetProperty("dados");
        if (depois46.GetProperty("VALOR_TOTAL").GetDecimal() != antes46 || !depois46.GetProperty("PARCELAS").GetRawText().Contains("333.33") || depois46.GetProperty("PARCELAS").GetRawText().Contains("343.33")) throw new Exception("gravou sem confirmar");
        await Desfazer46();

        passo46 = "conta a pagar e conta nova";
        await Ir46("/fin/lancamento.html?tipo=R");
        if (await pagina.Locator("#aviso-reajuste").IsVisibleAsync()) throw new Exception("o aviso aparece na conta nova");
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "vendas sem os dados de reajuste (R27c): quadro, atalho, aviso na ficha e aviso ao mudar o valor de parcela reajustada");
    }
    catch (Exception erro)
    {
        await Foto("falha_sem_reajuste");
        Linha(false, "vendas sem os dados de reajuste R27c (passo: " + passo46 + ")", erro.Message.Split('\n')[0]);
        try { if (id46 > 0) await Desfazer46(); } catch { }
    }
}

// Arquivo de retorno CNAB 240 do convênio inventado do B4e (seções 47 e 53); cnpjRetorno = o da empresa dele, achado na seção 47
var cnpjRetorno = "";
static string NossoB4e(int tipo, int seq)
{
    var b = "26" + tipo + seq.ToString("D5"); var t = "09971399997" + b; var soma = 0;
    for (var i = 0; i < t.Length; i++) soma += (t[t.Length - 1 - i] - '0') * (2 + i % 8);
    var dv = 11 - soma % 11;
    return b + (dv > 9 ? 0 : dv);
}
static string ArquivoRetorno(string cnpj, int numero, params (string Mov, string Nosso, DateTime Venc, decimal Valor, decimal Acrescimo, bool Pago, string Pix)[] titulos)
{
    static string Reg(params (int Pos, string Texto)[] campos)
    {
        var l = new string(' ', 240).ToCharArray();
        foreach (var (pos, t) in campos) t.CopyTo(0, l, pos - 1, t.Length);
        return new string(l);
    }
    static string Valor(decimal v) => ((long)(v * 100)).ToString("D15");
    static string Dia(DateTime? d) => d is null ? "00000000" : d.Value.ToString("ddMMyyyy");
    var hoje = DateTime.Today;
    var ls = new List<string>
    {
        Reg((1, "74800000"), (18, "2" + cnpj), (53, "00997"), (59, "000000099997" + "5"), (73, "EMPRESA DAS TELAS B4E"), (103, "SICREDI"), (143, "2" + Dia(hoje) + "063000" + numero.ToString("D6") + "081" + "01600")),
        Reg((1, "74800011T01"), (14, "040"), (18, "2" + cnpj.PadLeft(15, '0')), (54, "00997"), (60, "000000099997" + "5"), (184, numero.ToString("D8") + Dia(hoje)))
    };
    var seq = 0;
    foreach (var (mov, nosso, venc, valor, acrescimo, pago, pix) in titulos)
    {
        string Det(string seg) => "74800013" + (++seq).ToString("D5") + seg + " " + mov;
        ls.Add(Reg((1, Det("T")), (18, "00997"), (24, "000000099997" + "5"), (38, nosso), (58, "1"), (74, Dia(venc)), (82, Valor(valor)), (131, "09" + "1" + "39053344705".PadLeft(15, '0')), (149, "JOSÉ DAS TELAS B4E"), (199, Valor(0)), (214, "00")));
        var total = pago ? valor + acrescimo : 0m;
        ls.Add(Reg((1, Det("U")), (18, Valor(acrescimo) + Valor(0) + Valor(0) + Valor(0) + Valor(total) + Valor(total) + Valor(0) + Valor(0)), (138, Dia(hoje) + Dia(pago ? hoje : null))));
        if (pix.Length > 0) ls.Add(Reg((1, Det("Y")), (18, "04"), (82, pix), (159, "TXIDB4E")));
    }
    ls.Add(Reg((1, "74800015"), (18, ls.Count.ToString("D6"))));
    ls.Add(Reg((1, "74899999"), (18, "000001" + (ls.Count + 1).ToString("D6"))));
    return string.Join("\r\n", ls) + "\r\n";
}

// ---------------------------------------------------------------- 47) Retorno dos boletos pela API (B4e, 23/12/2026)
// Convênio, parcelas e boletos inventados: sql/local/B4e_Retorno_Das_Telas_LOCAL.sql, rodado antes de cada teste completo (com a
// Cobrança ligada). O arquivo é montado aqui; duas parcelas são baixadas de verdade e estornadas no fim.
// Cobrança desligada: confere só a recusa.
{
    var passo47 = "recusas";
    var baixas47 = new List<long>();
    async Task<JsonElement> Post47(string caminho, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { caminho, JsonSerializer.Serialize(corpo) });
    async Task Estornar47(long id)
    {
        var r = await Post47("/api/fin/baixas/" + id + "/estornar", new { motivo = "teste das telas B4e" });
        if (!r.GetProperty("sucesso").GetBoolean()) throw new Exception("estorno da baixa " + id + ": " + r.GetRawText());
        baixas47.Remove(id);
    }
    try
    {
        // cada letra vira um byte: é assim que o banco grava o arquivo (Latin-1)
        async Task<JsonElement> Enviar47(string caminho, string texto, object? campos = null) =>
            await pagina.EvaluateAsync<JsonElement>(@"async ([u, t, c]) => {
                const f = new FormData();
                if (t) f.append('arquivo', new Blob([Uint8Array.from(t, x => x.charCodeAt(0))]), 'teste.CRT');
                for (const [k, v] of Object.entries(JSON.parse(c))) f.append(k, v);
                return (await fetch(u, { method: 'POST', credentials: 'same-origin', headers: { 'X-CMJ': '1' }, body: f })).json(); }", new object[] { caminho, texto, JsonSerializer.Serialize(campos ?? new { }) });
        static string Msg47(JsonElement r) => r.GetProperty("mensagem").GetString() ?? "";
        static JsonElement Dados47(JsonElement r) => r.GetProperty("sucesso").GetBoolean() ? r.GetProperty("dados") : throw new Exception(Msg47(r));
        static void Recusa47(string nome, JsonElement r, string frase)
        {
            if (r.GetProperty("sucesso").GetBoolean() || !Msg47(r).Contains(frase)) throw new Exception(nome + ": " + Msg47(r));
        }
        const string url47 = "/api/cob/retornos";

        var primeira47 = await Enviar47(url47 + "/previa", "isto nao e um retorno");
        if (Msg47(primeira47).Contains("não tem permissão"))
        {
            Recusa47("gravar", await Enviar47(url47, "x", new { hash = new string('A', 64), qtdPagos = "0", valorPagos = "0" }), "não tem permissão");
            Recusa47("baixar", await Post47(url47 + "/baixar", new { somenteConferir = true }), "não tem permissão");
            Recusa47("baixar de fora", await Post47(url47 + "/de-fora/1/baixar", new { idParcela = 1, somenteConferir = true }), "não tem permissão");
            if (Dados47(await Api(url47 + "/de-fora")).GetArrayLength() != 0) throw new Exception("a lista de fora veio sem permissao");
            Linha(true, "Retorno (B4e): Cobranca desligada, a API recusa tudo");
        }
        else
        {
            Recusa47("texto qualquer", primeira47, "não é um arquivo de retorno");
            Recusa47("sem arquivo", await Enviar47(url47 + "/previa", ""), "Escolha o arquivo");
            Recusa47("sem formulario", await Post47(url47 + "/previa", new { }), "Escolha o arquivo");

            passo47 = "montar o arquivo";
            var hoje47 = DateTime.Today;
            string Arquivo47(string cnpj) => ArquivoRetorno(cnpj, 1,
                ("02", NossoB4e(2, 1), hoje47.AddDays(30), 503m, 0m, false, "pix-qrcode.sicredi.com.br/qr/v2/cobv/00000000000000000000000000000b4e"),
                ("06", NossoB4e(2, 2), hoje47.AddDays(-10), 502m, 10.04m, true, ""),
                ("06", NossoB4e(1, 1), hoje47, 503m, 0m, true, ""));

            passo47 = "previa";
            string arq47 = ""; JsonElement previa47 = default; var ultima47 = "";
            foreach (var cnpj in Dados47(await Api("/api/cad/empresas")).EnumerateArray().Select(e => new string((e.GetProperty("CNPJ").GetString() ?? "").Where(char.IsDigit).ToArray())).Where(c => c.Length == 14).Distinct())
            {
                var r = await Enviar47(url47 + "/previa", Arquivo47(cnpj));
                if (r.GetProperty("sucesso").GetBoolean()) { cnpjRetorno = cnpj; arq47 = Arquivo47(cnpj); previa47 = r.GetProperty("dados"); break; }
                ultima47 = Msg47(r);
                if (!ultima47.Contains("sem convênio")) break;
            }
            if (arq47 == "") throw new Exception(ultima47 + " (rodar sql/local/B4e_Retorno_Das_Telas_LOCAL.sql)");
            var hash47 = previa47.GetProperty("hash").GetString()!;
            var resumo47 = string.Join("|", new[] { "qtdTitulos", "qtdRegistrados", "qtdPagos", "valorPagos", "qtdDeFora", "qtdConferir", "homologacao" }.Select(k => previa47.GetProperty(k).ToString()));
            if (!resumo47.Replace(",", ".").StartsWith("3|1|1|512.04|1|0|") || previa47.GetProperty("homologacao").GetBoolean() || hash47.Length != 64) throw new Exception("previa: " + resumo47 + " " + previa47.GetProperty("titulos").GetRawText());
            var t47 = previa47.GetProperty("titulos").EnumerateArray().ToDictionary(t => t.GetProperty("acao").GetString()!);
            if (t47["DE_FORA"].GetProperty("cliente").GetString() != "JOSÉ DAS TELAS B4E") throw new Exception("acento: " + t47["DE_FORA"].GetProperty("cliente").GetString());
            if (t47["PAGAR"].GetProperty("multa").GetDecimal() != 10.04m || t47["PAGAR"].GetProperty("credito").GetString() != hoje47.ToString("yyyy-MM-dd")) throw new Exception("pago: " + t47["PAGAR"].GetRawText());

            passo47 = "gravar sem a previa";
            Recusa47("sem os totais", await Enviar47(url47, arq47, new { hash = hash47 }), "Confira a prévia");
            Recusa47("total diferente", await Enviar47(url47, arq47, new { hash = hash47, qtdPagos = "1", valorPagos = "512.05" }), "mudaram depois da prévia");
            Recusa47("outro arquivo", await Enviar47(url47, arq47.Replace("063000", "063001"), new { hash = hash47, qtdPagos = "1", valorPagos = "512.04" }), "não é o mesmo da prévia");

            passo47 = "gravar e baixar";
            var gr47 = await Enviar47(url47, arq47, new { hash = hash47, qtdPagos = "1", valorPagos = "512.04" });
            var g47 = Dados47(gr47); var idRet47 = g47.GetProperty("id").GetInt64(); var bx47 = g47.GetProperty("baixa");
            foreach (var i in bx47.GetProperty("itens").EnumerateArray().Where(i => i.GetProperty("idBaixa").ValueKind == JsonValueKind.Number)) baixas47.Add(i.GetProperty("idBaixa").GetInt64());
            var meu47 = bx47.GetProperty("itens").EnumerateArray().Where(i => i.GetProperty("idBoleto").GetInt64() == t47["PAGAR"].GetProperty("idBoleto").GetInt64()).ToList();
            if (meu47.Count != 1 || meu47[0].GetProperty("resultado").GetString() != "BAIXADO" || g47.GetProperty("qtdPix").GetInt32() != 1) throw new Exception("gravar: " + gr47.GetRawText());
            if (!Msg47(gr47).Contains("gravado") || !Msg47(gr47).Contains("baixado")) throw new Exception("mensagem: " + Msg47(gr47));
            var lanc47 = t47["PAGAR"].GetProperty("idLancamento").GetInt64();
            async Task<Dictionary<int, (long Id, decimal Saldo)>> Parcelas47()
            {
                var ps = Dados47(await Api("/api/fin/lancamentos/" + lanc47)).GetProperty("PARCELAS");
                return (ps.ValueKind == JsonValueKind.String ? JsonDocument.Parse(ps.GetString()!).RootElement : ps).EnumerateArray().ToDictionary(p => p.GetProperty("numero").GetInt32(), p => (p.GetProperty("id").GetInt64(), p.GetProperty("saldo").GetDecimal()));
            }
            var par47 = await Parcelas47();
            if (par47[2].Saldo != 0m || par47[1].Saldo != 503m || par47[3].Saldo != 503m) throw new Exception("saldos depois da baixa: " + string.Join(", ", par47));

            passo47 = "nao grava nem baixa duas vezes";
            Recusa47("previa de novo", await Enviar47(url47 + "/previa", arq47), "já foi processado");
            Recusa47("gravar de novo", await Enviar47(url47, arq47, new { hash = hash47, qtdPagos = "1", valorPagos = "512.04" }), "já foi processado");
            var dn47 = await Post47(url47 + "/baixar", new { idRetorno = idRet47 });
            if (!Msg47(dn47).Contains("Nenhum pagamento")) throw new Exception("baixar de novo: " + Msg47(dn47));

            passo47 = "boleto de fora";
            var df47 = Dados47(await Api(url47 + "/de-fora?idRetorno=" + idRet47));
            if (df47.GetArrayLength() != 1 || df47[0].GetProperty("idParcelaSugerida").ToString() != par47[3].Id.ToString() || df47[0].GetProperty("parcelas").GetArrayLength() < 2) throw new Exception("lista: " + df47.GetRawText());
            var item47 = url47 + "/de-fora/" + df47[0].GetProperty("id").GetInt64() + "/baixar";
            Recusa47("sem parcela", await Post47(item47, new { }), "Escolha a parcela");
            var av47 = await Post47(item47, new { idParcela = par47[1].Id });
            if (!Dados47(av47).GetProperty("pendente").GetBoolean() || !Dados47(av47).GetProperty("aviso").GetString()!.Contains("boleto do SisCMJ valendo")) throw new Exception("aviso: " + av47.GetRawText());
            if (Dados47(await Post47(item47, new { idParcela = par47[3].Id, somenteConferir = true })).GetProperty("pendente").GetBoolean()) throw new Exception("a sugerida pediu confirmacao");
            if ((await Parcelas47()).Values.Sum(p => p.Saldo) != 1006m) throw new Exception("o aviso ou a conferencia gravou");
            var ok47 = Dados47(await Post47(item47, new { idParcela = par47[3].Id }));
            var bf47 = ok47.GetProperty("idBaixa").GetInt64(); baixas47.Add(bf47);
            if ((await Parcelas47())[3].Saldo != 0m || Dados47(await Api(url47 + "/de-fora?idRetorno=" + idRet47)).GetArrayLength() != 0) throw new Exception("a baixa do boleto de fora nao valeu");

            passo47 = "estornar";
            await Estornar47(bf47);
            if (Dados47(await Api(url47 + "/de-fora?idRetorno=" + idRet47)).GetArrayLength() != 1) throw new Exception("o estorno nao devolveu o pagamento para a lista");
            foreach (var id in baixas47.ToArray()) await Estornar47(id);
            if ((await Parcelas47()).Values.Sum(p => p.Saldo) != 1508m) throw new Exception("as parcelas nao voltaram a ficar em aberto");
            Linha(true, "Retorno (B4e): previa, recusas, gravar com baixa, nao repete, boleto de fora com aviso e estorno");
        }
    }
    catch (Exception erro)
    {
        Linha(false, "Retorno B4e (passo: " + passo47 + ")", erro.Message.Split('\n')[0]);
        foreach (var id in baixas47.ToArray()) try { await Estornar47(id); } catch { }
    }
}

// ---------------------------------------------------------------- 48) Boleto feito no site do Sicredi (B5a, 23/12/2026)
// Usa a conta de teste da seção 45 (só no LOCAL). Cobrança desligada: o botão não aparece e a API recusa. Ligada
// (sql/local/B2c_Ligar_Cobranca_LOCAL.sql): marca, confere a etiqueta e o histórico, recusa o número errado e tira as marcas.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo48 = "achar a conta";
    long id48 = 0;
    async Task<JsonElement> Post48(object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { "/api/cob/lancamentos/" + id48 + "/boletos-site", JsonSerializer.Serialize(corpo) });
    async Task<List<JsonElement>> Marcadas48() => (await Api("/api/cob/lancamentos/" + id48 + "/boletos-site")).GetProperty("dados").GetProperty("parcelas").EnumerateArray().Where(x => x.GetProperty("MARCADA").GetBoolean()).ToList();
    async Task Limpar48() { var m = await Marcadas48(); if (m.Count > 0) await Post48(new { itens = m.Select(x => new { id = x.GetProperty("ID_PARCELA").GetInt64(), marcado = false }).ToArray() }); }
    try
    {
        await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        id48 = (await Api("/api/fin/lancamentos?tipo=R&texto=" + Uri.EscapeDataString("Mensal - Teste das telas R27b"))).GetProperty("dados").EnumerateArray().Select(x => x.GetProperty("ID_LANCAMENTO").GetInt64()).FirstOrDefault();
        if (id48 == 0) throw new Exception("a conta de teste da secao 45 nao existe");
        async Task Ficha48()
        {
            await pagina.GotoAsync("about:blank");
            await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + id48 + "#parcelas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        }
        var primeiro48 = await pagina.EvaluateAsync<JsonElement>("async (c) => (await fetch(c, { headers: { 'X-CMJ': '1' }, credentials: 'same-origin' })).json()", "/api/cob/lancamentos/" + id48 + "/boletos-site");
        if (!primeiro48.GetProperty("sucesso").GetBoolean() && (primeiro48.GetProperty("mensagem").GetString() ?? "").Contains("não tem permissão"))
        {
            passo48 = "Cobranca desligada";
            await Ficha48();
            if (await pagina.Locator("#botao-boleto-site").IsVisibleAsync()) throw new Exception("o botao aparece sem permissao");
            var rec48 = await Post48(new { itens = new[] { new { id = 1, marcado = true } } });
            if (rec48.GetProperty("sucesso").GetBoolean() || !rec48.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception("gravou sem permissao");
            Linha(true, "boleto do site (B5a): Cobranca desligada, sem botao e a API recusa");
        }
        else
        {
            await Limpar48();
            async Task<ILocator> Abrir48()
            {
                await Ficha48();
                await pagina.Locator("#botao-boleto-site").ClickAsync();
                var j = pagina.Locator("#janela-boleto-site[open]");
                await j.WaitForAsync(new() { Timeout = 15000 });
                return j;
            }
            async Task Confirmar48(string titulo, string botao)
            {
                await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === t; }", titulo, new() { Timeout = 15000 });
                await pagina.Locator("dialog.janela[open]").Last.Locator(".janela-botoes .botao-principal", new() { HasText = botao }).ClickAsync();
            }
            passo48 = "marcar";
            var antes48 = (await Api("/api/fin/lancamentos/" + id48)).GetProperty("dados").GetProperty("VALOR_TOTAL").GetDecimal();
            var j48 = await Abrir48();
            if (await j48.Locator("#bs-linhas tr").CountAsync() != 3) throw new Exception("a janela nao trouxe as 3 parcelas");
            await j48.Locator("#bs-linhas input[type=checkbox]").Nth(0).CheckAsync();
            await j48.Locator("#bs-linhas input[type=checkbox]").Nth(1).CheckAsync();
            var nosso48 = j48.Locator("#bs-linhas input:not([type=checkbox])").Nth(0);
            await nosso48.FillAsync("35/12");
            await j48.Locator(".janela-botoes .botao-principal").ClickAsync();
            await pagina.Locator("dialog.janela[open]", new() { HasText = "o nosso número tem 9 números" }).Last.WaitForAsync(new() { Timeout = 10000 });
            await Confirmar48("Atenção", "OK");
            await nosso48.FillAsync("35/100001-2");
            await Foto("visual_boleto_site");
            if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-boleto-site'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado");
            await j48.Locator(".janela-botoes .botao-principal").ClickAsync();
            await Confirmar48("Gravar?", "Gravar");
            await Confirmar48("Concluído", "OK");
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            var m48 = await Marcadas48();
            if (m48.Count != 2 || m48[0].GetProperty("NOSSO_NUMERO").GetString() != "351000012") throw new Exception("marcas gravadas: " + m48.Count);

            passo48 = "etiqueta na ficha";
            await Ficha48();
            if (await pagina.Locator("#linhas-parcelas .situacao", new() { HasText = "Boleto no site" }).CountAsync() != 2) throw new Exception("a etiqueta nao apareceu nas 2 parcelas");
            await Foto("visual_boleto_site_ficha");
            if ((await Api("/api/fin/lancamentos/" + id48)).GetProperty("dados").GetProperty("VALOR_TOTAL").GetDecimal() != antes48) throw new Exception("o valor mudou");

            passo48 = "descartar e tirar as marcas";
            j48 = await Abrir48();
            if (await j48.Locator("#bs-linhas input:not([type=checkbox])").Nth(0).InputValueAsync() != "35/100001-2") throw new Exception("o nosso numero nao voltou");
            await j48.Locator("#bs-linhas input[type=checkbox]").Nth(2).CheckAsync();
            await pagina.Keyboard.PressAsync("Escape");
            await Confirmar48("Descartar alterações?", "Descartar");
            await j48.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            if ((await Marcadas48()).Count != 2) throw new Exception("o descarte gravou");
            j48 = await Abrir48();
            await j48.Locator("#bs-linhas input[type=checkbox]").Nth(0).UncheckAsync();
            await j48.Locator("#bs-linhas input[type=checkbox]").Nth(1).UncheckAsync();
            await j48.Locator(".janela-botoes .botao-principal").ClickAsync();
            await pagina.Locator("dialog.janela[open]", new() { HasText = "Tirar a marca de 2 parcela(s)" }).Last.WaitForAsync(new() { Timeout = 10000 });
            await Confirmar48("Gravar?", "Gravar");
            await Confirmar48("Concluído", "OK");
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            if ((await Marcadas48()).Count != 0) throw new Exception("as marcas nao sairam");
            j48 = await Abrir48();
            await j48.Locator("#bs-historico summary").ClickAsync();
            if (await j48.Locator("#bs-historico tbody tr").CountAsync() < 2) throw new Exception("o historico nao guardou as marcas");
            await pagina.Keyboard.PressAsync("Escape");
            await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=P", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            if (await pagina.Locator("#botao-boleto-site").IsVisibleAsync()) throw new Exception("o botao aparece na conta a pagar");
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "boleto do site (B5a): marcar 2 parcelas, numero errado, etiqueta, descarte, tirar e historico");
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_boleto_site");
        Linha(false, "boleto do site B5a (passo: " + passo48 + ")", erro.Message.Split('\n')[0]);
        try { if (id48 > 0) await Limpar48(); } catch { }
    }
}

// ---------------------------------------------------------------- 49) Convênios de cobrança e valor mudado com boleto do site (B5b, 23/12/2026)
// Cobrança desligada: a tela não está no menu e a API recusa. Ligada: usa a empresa, o convênio (desligado) e as parcelas inventadas do
// sql/local/B5b_Convenio_Das_Telas_LOCAL.sql, rodado antes de cada teste completo, e a conta de teste da seção 45. No fim, o convênio volta a desligado e as marcas do teste saem.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo49 = "ler os convenios";
    long id49 = 0;
    var marcadas49 = new List<(long Lancamento, long Parcela)>();
    async Task<JsonElement> Post49(string url, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { url, JsonSerializer.Serialize(corpo) });
    async Task<JsonElement?> Convenio49()
    {
        foreach (var x in (await Api("/api/cob/convenios")).GetProperty("dados").EnumerateArray()) if (x.GetProperty("CONTA").GetString() == "Conta das telas B5b") return x;
        return null;
    }
    async Task Situacao49(string situacao, int? qtd)
    {
        var c = (await Convenio49())!.Value;
        var r = await Post49("/api/cob/convenios", new { idConvenio = c.GetProperty("ID_CONVENIO").GetInt32(), idConta = c.GetProperty("ID_CONTA").GetInt32(), cooperativa = c.GetProperty("COOPERATIVA").GetString(), posto = c.GetProperty("POSTO").GetString(),
            beneficiario = c.GetProperty("BENEFICIARIO").GetString(), canal = "CNAB240", situacao, byteCnab = 2, byteApi = 3, hibrido = true, especie = situacao == "DESLIGADO" ? "" : "DMI", aceite = false, instrucao = "", chavePix = "", qtdSemBoleto = qtd });
        if (!r.GetProperty("sucesso").GetBoolean()) throw new Exception(r.GetProperty("mensagem").GetString());
    }
    async Task Limpar49()
    {
        foreach (var g in marcadas49.GroupBy(x => x.Lancamento).ToList()) await Post49("/api/cob/lancamentos/" + g.Key + "/boletos-site", new { itens = g.Select(x => new { id = x.Parcela, marcado = false }).ToArray() });
        marcadas49.Clear();
        if (await Convenio49() is { } c && c.GetProperty("SITUACAO").GetString() != "DESLIGADO") await Situacao49("DESLIGADO", null);
    }
    async Task Confirmar49(string titulo, string botao)
    {
        await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === t; }", titulo, new() { Timeout = 15000 });
        await pagina.Locator("dialog.janela[open]").Last.Locator(".janela-botoes .botao-principal", new() { HasText = botao }).ClickAsync();
    }
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var contas49 = await Api("/api/cob/convenios/contas");
        if (!contas49.GetProperty("sucesso").GetBoolean())
        {
            if (!contas49.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception(contas49.GetProperty("mensagem").GetString());
            var rec49 = await Post49("/api/cob/convenios", new { idConvenio = 1, idConta = 1, situacao = "PRODUCAO" });
            if (rec49.GetProperty("sucesso").GetBoolean() || !rec49.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception("gravou sem permissao");
            rec49 = await Post49("/api/cob/convenios/1/testar-conexao", new { ambiente = "SIMULADOR" });
            if (rec49.GetProperty("sucesso").GetBoolean() || !rec49.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception("testou a conexao sem permissao");
            if (telas.Contains("cob/convenios.html")) throw new Exception("a tela aparece no menu com a Cobranca desligada");
            Linha(true, "convenios (B5b): Cobranca desligada, fora do menu e a API recusa");
        }
        else
        {
            if (!telas.Contains("cob/convenios.html")) throw new Exception("a tela nao esta no menu");
            if (await Convenio49() is null) throw new Exception("falta o convenio das telas (sql/local/B5b_Convenio_Das_Telas_LOCAL.sql)");
            await Limpar49();
            var c49 = (await Convenio49())!.Value;
            var idc49 = c49.GetProperty("ID_CONVENIO").GetInt32();
            passo49 = "lista e foto";
            await pagina.GotoAsync(endereco + "/cob/convenios.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            var linha49 = pagina.Locator("#linhas tr[data-id='" + idc49 + "']");
            if (!(await linha49.InnerTextAsync()).Contains("Desligado")) throw new Exception("situacao errada na lista");
            await Foto("visual_convenios");
            passo49 = "numero do parametro e recusa sem especie";
            await linha49.Locator("button", new() { HasText = "Alterar" }).ClickAsync();
            var j49 = pagina.Locator("#janela-convenio[open]");
            await j49.WaitForAsync(new() { Timeout = 10000 });
            await pagina.WaitForTimeoutAsync(400);
            if (await j49.Locator(".parametro-canto").CountAsync() < 2) throw new Exception("faltou o numero do parametro na multa e nos juros");
            await Foto("visual_convenio");
            if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-convenio'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado");
            await j49.Locator("#cv-situacao").SelectOptionAsync("HOMOLOGACAO");
            await pagina.Keyboard.PressAsync("Control+s");
            await pagina.Locator("dialog.janela[open]", new() { HasText = "informe a espécie" }).Last.WaitForAsync(new() { Timeout = 10000 });
            await Confirmar49("Atenção", "OK");
            passo49 = "conferir antes de ligar";
            var lista49 = (await Api("/api/cob/convenios/" + idc49 + "/sem-boleto")).GetProperty("dados").EnumerateArray().ToList();
            if (lista49.Count < 2) throw new Exception("a empresa das telas precisa de 2 parcelas sem boleto, tem " + lista49.Count);
            await j49.Locator("#cv-especie").SelectOptionAsync("DMI");
            await j49.Locator(".janela-botoes .botao-principal").ClickAsync();
            var s49 = pagina.Locator("#janela-sem-boleto[open]");
            await s49.WaitForAsync(new() { Timeout = 10000 });
            if (await s49.Locator("#sb-linhas tr").CountAsync() != lista49.Count) throw new Exception("a conferencia nao mostrou as " + lista49.Count + " parcelas");
            await s49.Locator("#sb-linhas input[type=checkbox]").Nth(0).CheckAsync();
            await Foto("visual_convenio_conferir");
            if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-sem-boleto'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a conferencia rola para o lado");
            await s49.Locator("#sb-continuar").ClickAsync();
            await pagina.Locator("dialog.janela[open]", new() { HasText = "ainda não marcadas" }).Last.WaitForAsync(new() { Timeout = 10000 });
            await Confirmar49("Atenção", "OK");
            marcadas49.Add((lista49[0].GetProperty("ID_LANCAMENTO").GetInt64(), lista49[0].GetProperty("ID_PARCELA").GetInt64()));
            await s49.Locator("#sb-marcar").ClickAsync();
            await Confirmar49("Gravar?", "Gravar");
            await Confirmar49("Concluído", "OK");
            await pagina.WaitForFunctionAsync("(n) => document.querySelectorAll('#sb-linhas input[type=checkbox]').length === n", lista49.Count - 1, new() { Timeout = 10000 });
            await s49.Locator("#sb-busca").FillAsync("zzzz nada");
            await pagina.WaitForFunctionAsync("() => document.querySelector('#sb-linhas .vazio')", null, new() { Timeout = 5000 });
            await s49.Locator("#sb-continuar").ClickAsync();
            await pagina.Locator("dialog.janela[open]", new() { HasText = (lista49.Count - 1) + " parcela(s) em aberto ficaram sem marca" }).Last.WaitForAsync(new() { Timeout = 10000 });
            await Confirmar49("Gravar?", "Gravar");
            await Confirmar49("Concluído", "OK");
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            try { await linha49.GetByText("Homologação").First.WaitForAsync(new() { Timeout = 10000 }); }
            catch (TimeoutException) { throw new Exception("o convenio nao ligou"); }
            passo49 = "historico e desligar";
            await linha49.Locator("button", new() { HasText = "Alterar" }).ClickAsync();
            await j49.WaitForAsync(new() { Timeout = 10000 });
            await j49.Locator("#cv-historico summary").ClickAsync();
            await j49.Locator("#cv-historico tr.linha-grupo").First.WaitForAsync(new() { Timeout = 10000 });
            await j49.Locator("#cv-situacao").SelectOptionAsync("DESLIGADO");
            await j49.Locator(".janela-botoes .botao-principal").Last.ClickAsync();
            await pagina.Locator("dialog.janela[open]", new() { HasText = "Os já emitidos continuam valendo" }).Last.WaitForAsync(new() { Timeout = 10000 });
            await Confirmar49("Gravar?", "Gravar");
            await Confirmar49("Concluído", "OK");
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            passo49 = "testar conexao (B7b3)";
            foreach (var amb in new[] { "PRODUCAO", "TESTE", "" })
            {
                var r = await Post49("/api/cob/convenios/" + idc49 + "/testar-conexao", new { ambiente = amb });
                if (r.GetProperty("sucesso").GetBoolean() || !r.GetProperty("mensagem").GetString()!.Contains("não pode usar esse ambiente")) throw new Exception("aceitou o ambiente '" + amb + "' no LOCAL");
            }
            await linha49.Locator("button", new() { HasText = "Alterar" }).ClickAsync();
            await j49.WaitForAsync(new() { Timeout = 10000 });
            var testar49 = j49.Locator("#cv-conexao button");
            if (await testar49.CountAsync() != 1 || await testar49.GetAttributeAsync("data-ambiente") != "SIMULADOR") throw new Exception("no LOCAL so pode haver o botao do simulador");
            await testar49.ClickAsync();
            await pagina.Locator("dialog.janela[open]", new() { HasText = "Conexão certa com o simulador" }).Last.WaitForAsync(new() { Timeout = 10000 });
            await Foto("visual_convenio_conexao");
            await Confirmar49("Concluído", "OK");
            await j49.Locator("#cv-multa").FillAsync("1,00");
            await testar49.ClickAsync();
            await pagina.Locator("dialog.janela[open]", new() { HasText = "antes de testar" }).Last.WaitForAsync(new() { Timeout = 10000 });
            await Confirmar49("Atenção", "OK");
            await pagina.Keyboard.PressAsync("Escape");
            await Confirmar49("Descartar alterações?", "Descartar");
            await j49.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            passo49 = "testar conexao com recusa do banco (beneficiario 99401 do simulador)";
            async Task Beneficiario49(string numero)
            {
                var r = await Post49("/api/cob/convenios", new { idConvenio = idc49, idConta = c49.GetProperty("ID_CONTA").GetInt32(), cooperativa = c49.GetProperty("COOPERATIVA").GetString(), posto = c49.GetProperty("POSTO").GetString(),
                    beneficiario = numero, canal = "CNAB240", situacao = "DESLIGADO", byteCnab = 2, byteApi = 3, hibrido = true, especie = "", aceite = false, instrucao = "", chavePix = "" });
                if (!r.GetProperty("sucesso").GetBoolean()) throw new Exception(r.GetProperty("mensagem").GetString());
            }
            try
            {
                foreach (var (numero, frase) in new[] { ("99401", "não aceitou o código de acesso"), ("99504", "Tente de novo daqui a pouco") })
                {
                    await Beneficiario49(numero);
                    var r = await Post49("/api/cob/convenios/" + idc49 + "/testar-conexao", new { ambiente = "SIMULADOR" });
                    if (r.GetProperty("sucesso").GetBoolean() || r.GetProperty("tipo").GetString() != "ATENCAO" || !r.GetProperty("mensagem").GetString()!.Contains(frase)) throw new Exception(numero + ": " + r.GetProperty("mensagem").GetString());
                }
            }
            finally { await Beneficiario49(c49.GetProperty("BENEFICIARIO").GetString()!); }
            passo49 = "incluir: contas sem convenio";
            await pagina.Locator("#botao-incluir").ClickAsync();
            await j49.WaitForAsync(new() { Timeout = 10000 });
            if (await j49.Locator("#cv-conta option").CountAsync() < 2) throw new Exception("nao trouxe as contas sem convenio");
            await pagina.Keyboard.PressAsync("Escape");
            await j49.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            await Limpar49();

            passo49 = "valor mudado na ficha";
            id49 = (await Api("/api/fin/lancamentos?tipo=R&texto=" + Uri.EscapeDataString("Mensal - Teste das telas R27b"))).GetProperty("dados").EnumerateArray().Select(x => x.GetProperty("ID_LANCAMENTO").GetInt64()).FirstOrDefault();
            if (id49 == 0) throw new Exception("a conta de teste da secao 45 nao existe");
            var p49 = (await Api("/api/cob/lancamentos/" + id49 + "/boletos-site")).GetProperty("dados").GetProperty("parcelas").EnumerateArray().First();
            marcadas49.Add((id49, p49.GetProperty("ID_PARCELA").GetInt64()));
            var m49 = await Post49("/api/cob/lancamentos/" + id49 + "/boletos-site", new { itens = new[] { new { id = p49.GetProperty("ID_PARCELA").GetInt64(), marcado = true, nossoNumero = "" } } });
            if (!m49.GetProperty("sucesso").GetBoolean()) throw new Exception(m49.GetProperty("mensagem").GetString());
            var f49 = (await Api("/api/fin/lancamentos/" + id49)).GetProperty("dados");
            await pagina.GotoAsync("about:blank");
            await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + id49 + "#parcelas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            // passa 10,00 da 2ª parcela para a 1ª, só na tela
            var br49 = System.Globalization.CultureInfo.GetCultureInfo("pt-BR");
            var campos49 = pagina.Locator("#linhas-parcelas input[inputmode=decimal]");
            foreach (var (n, mais) in new[] { (0, 10m), (1, -10m) })
            {
                await campos49.Nth(n).FillAsync((decimal.Parse(await campos49.Nth(n).InputValueAsync(), br49) + mais).ToString("N2", br49));
                await campos49.Nth(n).DispatchEventAsync("change");
            }
            await pagina.Locator("#botao-gravar").ClickAsync();
            await Confirmar49("Gravar?", "Gravar");
            await pagina.Locator("dialog.janela-avisos[open]", new() { HasText = "tem boleto feito no site do Sicredi, e o boleto fica com o valor antigo" }).WaitForAsync(new() { Timeout = 15000 });
            await Foto("visual_valor_boleto_site");
            await pagina.Locator("dialog.janela-avisos[open] button", new() { HasText = "Voltar e corrigir" }).ClickAsync();
            if ((await Api("/api/fin/lancamentos/" + id49)).GetProperty("dados").GetProperty("VALOR_TOTAL").GetDecimal() != f49.GetProperty("VALOR_TOTAL").GetDecimal()) throw new Exception("gravou sem confirmar");
            await pagina.GotoAsync("about:blank");
            await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await Limpar49();
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "convenios (B5b): recusa sem especie, conferir e marcar antes de ligar, ligar, historico, desligar, testar conexao (B7b3), incluir e aviso de valor mudado na ficha");
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_convenios");
        Linha(false, "convenios B5b (passo: " + passo49 + ")", erro.Message.Split('\n')[0]);
        try { await pagina.GotoAsync("about:blank"); await pagina.GotoAsync(endereco + "/"); await Limpar49(); } catch { }
    }
}

// ---------------------------------------------------------------- 50) Tela Boletos e aviso de vencimento mudado ou parcela retirada (B5c1, 23/12/2026)
// Cobrança desligada: fora do menu e a API recusa. Ligada: usa os boletos inventados do sql/local/B2c_Boletos_Das_Telas_LOCAL.sql e a conta de teste da
// seção 45. Nada é gravado, só a marca do site na conta de teste, que sai no fim.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo50 = "ler o resumo";
    long id50 = 0, par50 = 0;
    async Task<JsonElement> Marcar50(bool marcado) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()",
        new object[] { "/api/cob/lancamentos/" + id50 + "/boletos-site", JsonSerializer.Serialize(new { itens = new[] { new { id = par50, marcado, nossoNumero = "" } } }) });
    async Task Esperar50(int n) => await pagina.WaitForFunctionAsync("(n) => document.querySelectorAll('#linhas tr[data-id]').length === n", n, new() { Timeout = 10000 });
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var res50 = await Api("/api/cob/boletos/resumo");
        if (!res50.GetProperty("sucesso").GetBoolean())
        {
            foreach (var url in new[] { "/api/cob/boletos/resumo", "/api/cob/boletos", "/api/cob/boletos/1" })
            {
                var r = await Api(url);
                if (r.GetProperty("sucesso").GetBoolean() || !r.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception(url + ": " + r.GetProperty("mensagem").GetString());
            }
            if (telas.Contains("cob/boletos.html")) throw new Exception("a tela aparece no menu com a Cobranca desligada");
            Linha(true, "boletos (B5c1): Cobranca desligada, fora do menu e a API recusa");
        }
        else
        {
            if (!telas.Contains("cob/boletos.html")) throw new Exception("a tela nao esta no menu");
            passo50 = "lista e quadros";
            const string cli50 = "Cliente das telas B2c";
            var todos50 = (await Api("/api/cob/boletos?situacao=TODOS&busca=" + Uri.EscapeDataString(cli50))).GetProperty("dados").EnumerateArray().ToList();
            if (todos50.Count != 9) throw new Exception("esperava 9 boletos, achei " + todos50.Count + ": rodar sql/local/B2c_Boletos_Das_Telas_LOCAL.sql");
            await pagina.GotoAsync(endereco + "/cob/boletos.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#quadros .contador").First.WaitForAsync(new() { Timeout = 10000 });
            await Foto("visual_boletos");
            await pagina.Locator("#busca").FillAsync(cli50);
            await pagina.Locator("#botao-mostrar").ClickAsync();
            var ativos50 = todos50.Count(x => x.GetProperty("SITUACAO").GetString() is "EMITIDO" or "ENVIADO" or "REGISTRADO" or "BAIXA_PEDIDA");
            await Esperar50(ativos50);
            passo50 = "quadro igual a lista";
            foreach (var s in new[] { "EMITIDO", "ENVIADO", "REGISTRADO", "VENCIDOS", "BAIXA_PEDIDA", "RECUSADO" })
            {
                var quadro = pagina.Locator("#quadros [data-situacao='" + s + "']");
                var qtd = int.Parse(await quadro.Locator(".contador-valor").InnerTextAsync());
                var certo = todos50.Count(x => s == "VENCIDOS" ? x.GetProperty("VENCIDO").GetBoolean() : x.GetProperty("SITUACAO").GetString() == s);
                if (qtd != certo || qtd == 0) throw new Exception(s + ": quadro " + qtd + ", esperado " + certo);
                await quadro.ClickAsync();
                await pagina.WaitForFunctionAsync("(s) => document.querySelector('#quadros [data-situacao=\"' + s + '\"]')?.getAttribute('aria-pressed') === 'true'", s, new() { Timeout = 10000 });
                await Esperar50(certo);
            }
            await pagina.Locator("#quadros [data-situacao='RECUSADO']").ClickAsync();
            await Esperar50(ativos50);
            passo50 = "janela e linha do tempo";
            var reg50 = todos50.First(x => x.GetProperty("SITUACAO").GetString() == "REGISTRADO" && !x.GetProperty("VENCIDO").GetBoolean()).GetProperty("ID_BOLETO").GetInt64();
            var emi50 = todos50.First(x => x.GetProperty("SITUACAO").GetString() == "EMITIDO").GetProperty("ID_BOLETO").GetInt64();
            var jan50 = pagina.Locator("#janela-boleto[open]");
            await pagina.Locator("#linhas tr[data-id='" + reg50 + "']").ClickAsync();
            await jan50.WaitForAsync(new() { Timeout = 10000 });
            if (await jan50.Locator("#bo-tempo li").CountAsync() < 1 || await jan50.Locator("#bo-copiar").CountAsync() != 1) throw new Exception("faltou a linha do tempo ou a linha digitavel");
            await Foto("visual_boleto_janela");
            if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-boleto'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado");
            await pagina.Keyboard.PressAsync("Escape");
            await jan50.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            passo50 = "abrir pelo endereco, sem linha digitavel antes do registro";
            await pagina.GotoAsync(endereco + "/cob/boletos.html?id=" + emi50, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await jan50.WaitForAsync(new() { Timeout = 10000 });
            if (await jan50.Locator("#bo-copiar").CountAsync() != 0) throw new Exception("mostrou a linha digitavel de boleto nao registrado");
            await pagina.Keyboard.PressAsync("Escape");
            await jan50.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            passo50 = "periodo invertido e sem resultado";
            await pagina.Locator("#de").FillAsync("2030-02-01");
            await pagina.Locator("#ate").FillAsync("2030-01-01");
            await pagina.Locator("#botao-mostrar").ClickAsync();
            await pagina.Locator("dialog.janela[open]", new() { HasText = "depois da final" }).Last.WaitForAsync(new() { Timeout = 10000 });
            await pagina.Locator("dialog.janela[open]").Last.Locator(".janela-botoes .botao-principal").ClickAsync();
            await pagina.Locator("#botao-limpar").ClickAsync();
            await pagina.Locator("#busca").FillAsync("zzzz nada");
            await pagina.Locator("#botao-mostrar").ClickAsync();
            await pagina.Locator("#linhas .vazio").WaitForAsync(new() { Timeout = 10000 });
            passo50 = "saidas da relacao";
            await pagina.Locator("#busca").FillAsync(cli50);
            await pagina.Locator("#situacao").SelectOptionAsync("TODOS");
            await pagina.Locator("#botao-mostrar").ClickAsync();
            await Esperar50(9);
            foreach (var (texto, fim) in new[] { ("Baixar Excel", ".xlsx"), ("Baixar PDF", ".pdf") })
            {
                await pagina.Locator("#botao-saidas").ClickAsync();
                var baixa50 = await pagina.RunAndWaitForDownloadAsync(async () => await pagina.Locator(".menu-saidas-item", new() { HasText = texto }).ClickAsync(), new() { Timeout = 30000 });
                if (!baixa50.SuggestedFilename.EndsWith(fim)) throw new Exception(texto + ": veio " + baixa50.SuggestedFilename);
            }

            passo50 = "vencimento mudado e parcela retirada na ficha";
            id50 = (await Api("/api/fin/lancamentos?tipo=R&texto=" + Uri.EscapeDataString("Mensal - Teste das telas R27b"))).GetProperty("dados").EnumerateArray().Select(x => x.GetProperty("ID_LANCAMENTO").GetInt64()).FirstOrDefault();
            if (id50 == 0) throw new Exception("a conta de teste da secao 45 nao existe");
            par50 = (await Api("/api/cob/lancamentos/" + id50 + "/boletos-site")).GetProperty("dados").GetProperty("parcelas").EnumerateArray().First().GetProperty("ID_PARCELA").GetInt64();
            var m50 = await Marcar50(true);
            if (!m50.GetProperty("sucesso").GetBoolean()) throw new Exception(m50.GetProperty("mensagem").GetString());
            var antes50 = (await Api("/api/fin/lancamentos/" + id50)).GetProperty("dados").GetProperty("PARCELAS").ToString();
            foreach (var retirar in new[] { false, true })
            {
                await pagina.GotoAsync("about:blank");
                await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + id50 + "#parcelas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                var linhas50 = pagina.Locator("#linhas-parcelas tr");
                if (retirar)
                {
                    // o valor da que sai passa para a seguinte, para a soma continuar certa
                    var br50 = System.Globalization.CultureInfo.GetCultureInfo("pt-BR");
                    var valores50 = pagina.Locator("#linhas-parcelas input[inputmode=decimal]");
                    var soma50 = decimal.Parse(await valores50.Nth(0).InputValueAsync(), br50) + decimal.Parse(await valores50.Nth(1).InputValueAsync(), br50);
                    await valores50.Nth(1).FillAsync(soma50.ToString("N2", br50));
                    await valores50.Nth(1).DispatchEventAsync("change");
                    await linhas50.Nth(0).Locator(".col-acao button").ClickAsync();
                }
                else
                {
                    var data50 = linhas50.Nth(0).Locator("input[type=date]");
                    await data50.FillAsync(DateTime.Parse(await data50.InputValueAsync()).AddDays(1).ToString("yyyy-MM-dd"));
                    await data50.DispatchEventAsync("change");
                }
                await pagina.Locator("#botao-gravar").ClickAsync();
                await pagina.WaitForFunctionAsync("() => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === 'Gravar?'; }", null, new() { Timeout = 15000 });
                await pagina.Locator("dialog.janela[open]").Last.Locator(".janela-botoes .botao-principal").ClickAsync();
                await pagina.Locator("dialog.janela-avisos[open]", new() { HasText = retirar ? "vai sair da ficha, mas tem boleto feito no site" : "fica com o vencimento antigo" }).WaitForAsync(new() { Timeout = 15000 });
                await Foto(retirar ? "visual_retirada_boleto_site" : "visual_vencimento_boleto_site");
                await pagina.Locator("dialog.janela-avisos[open] button", new() { HasText = "Voltar e corrigir" }).ClickAsync();
            }
            if ((await Api("/api/fin/lancamentos/" + id50)).GetProperty("dados").GetProperty("PARCELAS").ToString() != antes50) throw new Exception("gravou sem confirmar");
            await pagina.GotoAsync("about:blank");
            await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await Marcar50(false);
            par50 = 0;
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "boletos (B5c1): quadros iguais a lista, filtros, janela com a linha do tempo, Excel e PDF da relacao, aviso de vencimento mudado e de parcela retirada");
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_boletos");
        Linha(false, "boletos B5c1 (passo: " + passo50 + ")", erro.Message.Split('\n')[0]);
        try { await pagina.GotoAsync("about:blank"); await pagina.GotoAsync(endereco + "/"); if (par50 > 0) await Marcar50(false); } catch { }
    }
}

// ---------------------------------------------------------------- 51) Emitir, imprimir e cancelar boletos, e lembrete do boleto do site (B5c2, 23/12/2026)
// Cobrança desligada: a API recusa. Ligada: usa a empresa em homologação e as parcelas inventadas do sql/local/B5c2_Emissao_Das_Telas_LOCAL.sql
// (rodar antes de cada teste completo), os boletos do B2c e a conta de teste da seção 45. Os dois boletos emitidos são cancelados no fim.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo51 = "ler as parcelas";
    long id51 = 0, par51 = 0;
    async Task<JsonElement> Post51(string url, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { url, JsonSerializer.Serialize(corpo) });
    async Task Janela51(string titulo, string botao)
    {
        await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === t; }", titulo, new() { Timeout = 15000 });
        await pagina.Locator("dialog.janela[open]").Last.Locator(".janela-botoes .botao-principal", new() { HasText = botao }).ClickAsync();
    }
    async Task SemRolagem51(string id) { if (await pagina.EvaluateAsync<bool>("(i) => { const d = document.getElementById(i); return d.scrollWidth > d.clientWidth + 1; }", id)) throw new Exception(id + " rola para o lado"); }
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var lista51 = await Api("/api/cob/boletos/a-emitir");
        if (!lista51.GetProperty("sucesso").GetBoolean())
        {
            foreach (var r in new[] { lista51, await Post51("/api/cob/boletos/emitir", new { parcelas = new[] { 1 } }), await Post51("/api/cob/boletos/1/cancelar", new { motivo = "teste das telas" }) })
                if (r.GetProperty("sucesso").GetBoolean() || !r.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception(r.GetProperty("mensagem").GetString());
            Linha(true, "emitir boletos (B5c2): Cobranca desligada, a API recusa");
        }
        else
        {
            const string emp51 = "Empresa das telas B5c2";
            var ide51 = lista51.GetProperty("dados").GetProperty("empresas").EnumerateArray().Where(x => x.GetProperty("nome").GetString() == emp51).Select(x => x.GetProperty("id").GetInt32()).FirstOrDefault();
            if (ide51 == 0) throw new Exception("falta a empresa das telas (sql/local/B5c2_Emissao_Das_Telas_LOCAL.sql)");
            passo51 = "gravar sem previa";
            var sem51 = await Post51("/api/cob/boletos/emitir", new { parcelas = new[] { 1 }, somenteConferir = false });
            if (sem51.GetProperty("sucesso").GetBoolean() || !sem51.GetProperty("mensagem").GetString()!.Contains("Confira os boletos")) throw new Exception("aceitou emitir sem a previa");

            passo51 = "escolher as parcelas";
            await pagina.GotoAsync(endereco + "/cob/boletos.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#botao-emitir").ClickAsync();
            var j51 = pagina.Locator("#janela-emitir[open]");
            await j51.WaitForAsync(new() { Timeout = 10000 });
            await j51.Locator("#em-empresa").SelectOptionAsync(ide51.ToString());
            await j51.Locator("#em-ate").FillAsync("2036-12-31");
            await j51.Locator("#em-ate").DispatchEventAsync("change");
            await pagina.WaitForFunctionAsync("() => document.querySelectorAll('#em-linhas input[type=checkbox]').length === 3", null, new() { Timeout = 10000 });
            if (!await j51.Locator("#em-conferir").IsDisabledAsync()) throw new Exception("Conferir liberado sem escolher nada");
            await j51.Locator("#em-todas").CheckAsync();
            if (!(await j51.Locator("#em-totais").InnerTextAsync()).Contains("3 escolhidas · R$ 7,00")) throw new Exception("total errado: " + await j51.Locator("#em-totais").InnerTextAsync());
            await Foto("visual_boleto_emitir");
            await SemRolagem51("janela-emitir");
            passo51 = "previa";
            await j51.Locator("#em-conferir").ClickAsync();
            await j51.Locator("#em-previa tr").First.WaitForAsync(new() { Timeout = 10000 });
            var previa51 = await j51.InnerTextAsync();
            if (!previa51.Contains("Cadastro do cliente irregular") || !previa51.Contains("2 boletos · R$ 3,00") || !previa51.Contains("1 de fora") || !previa51.Contains("homologação")) throw new Exception("previa errada");
            await Foto("visual_boleto_previa");
            await SemRolagem51("janela-emitir");
            passo51 = "voltar guarda a escolha";
            await pagina.Keyboard.PressAsync("Escape");
            await pagina.WaitForFunctionAsync("() => document.querySelectorAll('#em-linhas input:checked').length === 3", null, new() { Timeout = 10000 });
            await j51.Locator("#em-conferir").ClickAsync();
            passo51 = "emitir";
            await j51.Locator("#em-emitir").ClickAsync();
            await Janela51("Gravar?", "Emitir");
            await Janela51("Concluído", "OK");
            await j51.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            var novos51 = (await Api("/api/cob/boletos?empresa=" + ide51 + "&situacao=EMITIDO")).GetProperty("dados").EnumerateArray().Select(x => x.GetProperty("ID_BOLETO").GetInt64()).ToList();
            if (novos51.Count != 2) throw new Exception("esperava 2 boletos emitidos, achei " + novos51.Count);

            passo51 = "imprimir os marcados: aviso e via de conferencia";
            await pagina.Locator("#busca").FillAsync("Cliente das telas B2c");
            await pagina.Locator("#botao-mostrar").ClickAsync();
            await pagina.WaitForFunctionAsync("() => { const l = [...document.querySelectorAll('#linhas tr[data-id]')]; return l.length === 6 && l.every((x) => x.textContent.includes('Cliente das telas B2c')); }", null, new() { Timeout = 10000 });
            var ids51 = (await Api("/api/cob/boletos?situacao=ATIVOS&busca=" + Uri.EscapeDataString("Cliente das telas B2c"))).GetProperty("dados").EnumerateArray().ToList();
            if (await pagina.Locator("#linhas .col-marcar input").CountAsync() != ids51.Count(x => x.GetProperty("SITUACAO").GetString() != "BAIXA_PEDIDA")) throw new Exception("caixa de marcar em boleto que nao sai, ou faltando");
            // vencido (aviso), emitido (só conferência)
            foreach (var x in ids51.Where(x => x.GetProperty("VENCIDO").GetBoolean() || x.GetProperty("SITUACAO").GetString() == "EMITIDO")) await pagina.Locator("#linhas .col-marcar input[data-id='" + x.GetProperty("ID_BOLETO").GetInt64() + "']").CheckAsync();
            if (await pagina.Locator("#janela-boleto").CountAsync() != 0) throw new Exception("marcar abriu o boleto");
            await Foto("visual_boletos_marcados");
            await pagina.Locator("#marcadas-baixar").ClickAsync();
            var p51 = pagina.Locator("#janela-boleto-pdf[open]");
            await p51.WaitForAsync(new() { Timeout = 10000 });
            if (await p51.Locator("#bp-sair").InnerTextAsync() != "Baixar 1 boleto") throw new Exception("botao: " + await p51.Locator("#bp-sair").InnerTextAsync());
            await p51.Locator("#bp-via").CheckAsync();
            await Foto("visual_boleto_pdf_conferir");
            await SemRolagem51("janela-boleto-pdf");
            var pdf51 = await pagina.RunAndWaitForDownloadAsync(async () => await p51.Locator("#bp-sair", new() { HasText = "Baixar 2 boletos" }).ClickAsync(), new() { Timeout = 30000 });
            if (!pdf51.SuggestedFilename.StartsWith("Boletos_2_")) throw new Exception("arquivo: " + pdf51.SuggestedFilename);
            await pagina.WaitForFunctionAsync("() => document.getElementById('barra-marcadas').hidden", null, new() { Timeout = 10000 });

            passo51 = "janela: baixar entra na linha do tempo, cancelar";
            foreach (var (n, boleto) in novos51.Select((b, i) => (i, b)))
            {
                await pagina.GotoAsync("about:blank");
                await pagina.GotoAsync(endereco + "/cob/boletos.html?id=" + boleto, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                var b51 = pagina.Locator("#janela-boleto[open]");
                await b51.WaitForAsync(new() { Timeout = 10000 });
                if (n == 0)
                {
                    await Foto("visual_boleto_janela_botoes");
                    await SemRolagem51("janela-boleto");
                    await b51.Locator("#bo-exportar").ClickAsync();
                    await p51.WaitForAsync(new() { Timeout = 10000 });
                    await p51.Locator("#bp-via").CheckAsync();
                    await pagina.RunAndWaitForDownloadAsync(async () => await p51.Locator("#bp-sair").ClickAsync(), new() { Timeout = 30000 });
                    await b51.Locator("#bo-tempo li", new() { HasText = "Baixado em PDF (via de conferência)" }).WaitForAsync(new() { Timeout = 10000 });
                }
                await b51.Locator("#bo-cancelar").ClickAsync();
                var m51 = pagina.Locator("dialog.janela[open]").Last;
                await m51.Locator("textarea").FillAsync("teste das telas B5c2");
                await m51.Locator(".botao-principal").ClickAsync();
                await Janela51("Concluído", "OK");
                await b51.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
                if ((await Api("/api/cob/boletos/" + boleto)).GetProperty("dados").GetProperty("SITUACAO").GetString() != "CANCELADO") throw new Exception("nao cancelou");
            }

            passo51 = "lembrete do boleto do site ao cancelar e excluir";
            id51 = (await Api("/api/fin/lancamentos?tipo=R&texto=" + Uri.EscapeDataString("Mensal - Teste das telas R27b"))).GetProperty("dados").EnumerateArray().Select(x => x.GetProperty("ID_LANCAMENTO").GetInt64()).FirstOrDefault();
            if (id51 == 0) throw new Exception("a conta de teste da secao 45 nao existe");
            par51 = (await Api("/api/cob/lancamentos/" + id51 + "/boletos-site")).GetProperty("dados").GetProperty("parcelas").EnumerateArray().First().GetProperty("ID_PARCELA").GetInt64();
            foreach (var marcado in new[] { true, false })
            {
                var r51 = await Post51("/api/cob/lancamentos/" + id51 + "/boletos-site", new { itens = new[] { new { id = par51, marcado, nossoNumero = "" } } });
                if (!r51.GetProperty("sucesso").GetBoolean()) throw new Exception(r51.GetProperty("mensagem").GetString());
                await pagina.GotoAsync("about:blank");
                await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + id51, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                foreach (var botao in new[] { "#botao-cancelar-lanc", "#botao-excluir" })
                {
                    await pagina.Locator(botao).ClickAsync();
                    var c51 = pagina.Locator("dialog.janela[open]").Last;
                    await c51.Locator("textarea").WaitForAsync(new() { Timeout = 10000 });
                    if ((await c51.InnerTextAsync()).Contains("tem boleto feito no site do Sicredi, que continua valendo. Cancele também no site do banco.") != marcado) throw new Exception(botao + ": lembrete " + (marcado ? "faltou" : "sobrou"));
                    if (marcado && botao == "#botao-cancelar-lanc") await Foto("visual_cancelar_boleto_site");
                    await pagina.Keyboard.PressAsync("Escape");
                }
            }
            par51 = 0;
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "emitir boletos (B5c2): escolher, previa, voltar, emitir 2, marcados com aviso e via de conferencia, linha do tempo, cancelar e lembrete do boleto do site");
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_boleto_emitir");
        Linha(false, "emitir boletos B5c2 (passo: " + passo51 + ")", erro.Message.Split('\n')[0]);
        try { await pagina.GotoAsync("about:blank"); await pagina.GotoAsync(endereco + "/"); if (par51 > 0) await Post51("/api/cob/lancamentos/" + id51 + "/boletos-site", new { itens = new[] { new { id = par51, marcado = false, nossoNumero = "" } } }); } catch { }
    }
}

// ---------------------------------------------------------------- 52) Janela Remessa e lembrete na tela Boletos (B5d, 23/12/2026)
// Cobrança desligada: a API recusa. Ligada: emite os dois boletos da empresa em homologação do sql/local/B5c2_Emissao_Das_Telas_LOCAL.sql
// (rodar antes de cada teste completo), gera, desfaz, gera de novo, marca como enviada e, no fim, cancela os boletos.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo52 = "ler os convenios";
    var bol52 = new List<long>();
    async Task<JsonElement> Post52(string url, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { url, JsonSerializer.Serialize(corpo) });
    async Task Janela52(string titulo, string botao)
    {
        await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === t; }", titulo, new() { Timeout = 15000 });
        await pagina.Locator("dialog.janela[open]").Last.Locator(".janela-botoes .botao-principal", new() { HasText = botao }).ClickAsync();
    }
    async Task SemRolagem52() { if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-remessa'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado"); }
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var conv52 = await Api("/api/cob/remessas/convenios");
        if (!conv52.GetProperty("sucesso").GetBoolean())
        {
            if (!conv52.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception(conv52.GetProperty("mensagem").GetString());
            Linha(true, "janela Remessa (B5d): Cobranca desligada, a API recusa");
        }
        else
        {
            const string emp52 = "Empresa das telas B5c2";
            passo52 = "emitir os dois boletos";
            var par52 = (await Api("/api/cob/boletos/a-emitir?ate=2036-12-31&busca=" + Uri.EscapeDataString("Maria das telas B5c2"))).GetProperty("dados").GetProperty("parcelas").EnumerateArray().Select(x => x.GetProperty("id").GetInt64()).ToArray();
            if (par52.Length != 2) throw new Exception("esperava 2 parcelas (sql/local/B5c2_Emissao_Das_Telas_LOCAL.sql), achei " + par52.Length);
            var em52 = await Post52("/api/cob/boletos/emitir", new { parcelas = par52, somenteConferir = false, qtdPrevia = 2, totalPrevia = 3 });
            if (!em52.GetProperty("sucesso").GetBoolean()) throw new Exception(em52.GetProperty("mensagem").GetString());
            bol52 = em52.GetProperty("dados").GetProperty("boletos").EnumerateArray().Select(x => x.GetProperty("idBoleto").GetInt64()).ToList();

            passo52 = "abrir e conferir";
            await pagina.GotoAsync(endereco + "/cob/boletos.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#botao-remessa").ClickAsync();
            var j52 = pagina.Locator("#janela-remessa[open]");
            await j52.WaitForAsync(new() { Timeout = 10000 });
            var c52 = j52.Locator("#re-convenios tr", new() { HasText = emp52 });
            if (!(await c52.InnerTextAsync()).Contains("2 boletos novos") || !(await c52.InnerTextAsync()).Contains("3,00")) throw new Exception("convenio: " + await c52.InnerTextAsync());
            await Foto("visual_remessa_janela");
            await SemRolagem52();
            await c52.Locator("button").ClickAsync();
            await j52.Locator("#re-previa tr").First.WaitForAsync(new() { Timeout = 10000 });
            var previa52 = await j52.InnerTextAsync();
            if (!previa52.Contains("2 boletos novos · R$ 3,00") || !previa52.Contains("em homologação")) throw new Exception("previa: " + await j52.Locator("#re-totais").InnerTextAsync());
            await Foto("visual_remessa_previa");
            await SemRolagem52();
            await pagina.Keyboard.PressAsync("Escape");
            await c52.Locator("button").WaitForAsync(new() { Timeout = 10000 });

            async Task<IDownload> Gerar52()
            {
                await c52.Locator("button").ClickAsync();
                await j52.Locator("#re-gerar").ClickAsync();
                var d = await pagina.RunAndWaitForDownloadAsync(async () => await Janela52("Gravar?", "Gerar"), new() { Timeout = 30000 });
                await Janela52("Concluído", "OK");
                await j52.Locator("#re-lista tr", new() { HasText = d.SuggestedFilename }).WaitForAsync(new() { Timeout = 10000 });
                return d;
            }
            passo52 = "gerar e lembrete";
            var arq52 = (await Gerar52()).SuggestedFilename;
            var l52 = j52.Locator("#re-lista tr", new() { HasText = arq52 });
            if (!(await l52.InnerTextAsync()).Contains("Falta enviar") || !(await c52.InnerTextAsync()).Contains("Nada para enviar")) throw new Exception("lista: " + await l52.InnerTextAsync());
            await Foto("visual_remessa_gerada");
            await SemRolagem52();
            await j52.Locator(".janela-botoes .botao-principal", new() { HasText = "Fechar" }).ClickAsync();
            var aviso52 = pagina.Locator("#lembrete-remessa", new() { HasText = arq52 });
            await aviso52.WaitForAsync(new() { Timeout = 10000 });
            if (!(await aviso52.InnerTextAsync()).Contains("Ainda não marcada como enviada")) throw new Exception("lembrete: " + await aviso52.InnerTextAsync());
            await Foto("visual_remessa_lembrete");

            passo52 = "desfazer";
            await aviso52.Locator("button", new() { HasText = "Ver remessas" }).ClickAsync();
            await l52.Locator("button", new() { HasText = "Desfazer" }).ClickAsync();
            var m52 = pagina.Locator("dialog.janela[open]").Last;
            await m52.Locator("textarea").FillAsync("teste das telas B5d");
            await m52.Locator(".botao-principal").ClickAsync();
            await Janela52("Concluído", "OK");
            await pagina.WaitForFunctionAsync("(a) => [...document.querySelectorAll('#re-lista tr')].some((x) => x.textContent.includes(a) && x.textContent.includes('Desfeita') && !x.querySelector('button'))", arq52, new() { Timeout = 10000 });

            passo52 = "gerar de novo, baixar e Ja enviei";
            var novo52 = (await Gerar52()).SuggestedFilename;
            if (novo52 == arq52) throw new Exception("o nome do arquivo desfeito se repetiu");
            var n52 = j52.Locator("#re-lista tr", new() { HasText = novo52 });
            var outra52 = await pagina.RunAndWaitForDownloadAsync(async () => await n52.Locator("button", new() { HasText = "Baixar arquivo" }).ClickAsync(), new() { Timeout = 30000 });
            if (outra52.SuggestedFilename != novo52) throw new Exception("baixou outro arquivo: " + outra52.SuggestedFilename);
            await n52.Locator("button:not(:disabled)", new() { HasText = "Já enviei" }).ClickAsync();
            await Janela52("Já enviou ao banco?", "Já enviei");
            await Janela52("Concluído", "OK");
            await pagina.WaitForFunctionAsync("(a) => [...document.querySelectorAll('#re-lista tr')].some((x) => x.textContent.includes(a) && x.textContent.includes('Enviada') && x.querySelectorAll('button').length === 1)", novo52, new() { Timeout = 10000 });
            await pagina.Keyboard.PressAsync("Escape");
            await j52.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            await pagina.WaitForFunctionAsync("(a) => !document.getElementById('lembrete-remessa').textContent.includes(a)", novo52, new() { Timeout = 10000 });
            foreach (var b in bol52) if ((await Api("/api/cob/boletos/" + b)).GetProperty("dados").GetProperty("SITUACAO").GetString() != "ENVIADO") throw new Exception("o boleto nao ficou como enviado");
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "janela Remessa (B5d): conferir, voltar, gerar com o arquivo, lembrete, desfazer, gerar de novo, baixar e Ja enviei");
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_remessa_janela");
        Linha(false, "janela Remessa B5d (passo: " + passo52 + ")", erro.Message.Split('\n')[0]);
    }
    try { foreach (var b in bol52) await Post52("/api/cob/boletos/" + b + "/cancelar", new { motivo = "teste das telas B5d" }); } catch { }
}

// ---------------------------------------------------------------- 53) Janela Retorno na tela Boletos (B5e, 23/12/2026)
// Cobrança desligada: a API recusa. Ligada: segundo arquivo do convênio inventado da seção 47 (sql/local/B4e_Retorno_Das_Telas_LOCAL.sql):
// prévia, gravar, escolher a parcela do boleto de fora, dar por resolvido e reabrir. As duas baixas são estornadas no fim.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo53 = "ler os pendentes";
    long lanc53 = 0;
    async Task<JsonElement> Post53(string url, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { url, JsonSerializer.Serialize(corpo) });
    async Task<string> Janela53(string titulo, string botao)
    {
        await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === t; }", titulo, new() { Timeout = 20000 });
        var d = pagina.Locator("dialog.janela[open]").Last;
        var texto = await d.InnerTextAsync();
        await d.Locator(".janela-botoes .botao-principal", new() { HasText = botao }).ClickAsync();
        return texto;
    }
    async Task SemRolagem53() { if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-retorno'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado"); }
    async Task<List<JsonElement>> Itens53(long id) => (await Api("/api/cob/retornos/" + id + "/itens")).GetProperty("dados").EnumerateArray().ToList();
    long ret53 = 0;
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var pen53 = await Api("/api/cob/retornos/pendentes");
        if (!pen53.GetProperty("sucesso").GetBoolean())
        {
            if (!pen53.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception(pen53.GetProperty("mensagem").GetString());
            foreach (var u in new[] { "/api/cob/retornos", "/api/cob/retornos/1/itens", "/api/cob/retornos/de-fora/1/parcelas?busca=xx" })
                if ((await Api(u)).GetProperty("sucesso").GetBoolean()) throw new Exception("respondeu sem permissao: " + u);
            if ((await Post53("/api/cob/retornos/itens/1/resolver", new { motivo = "teste das telas" })).GetProperty("sucesso").GetBoolean()) throw new Exception("resolveu sem permissao");
            Linha(true, "janela Retorno (B5e): Cobranca desligada, a API recusa");
        }
        else
        {
            if (cnpjRetorno == "") throw new Exception("a secao 47 nao achou o convenio (rodar sql/local/B4e_Retorno_Das_Telas_LOCAL.sql)");
            var hoje53 = DateTime.Today;
            // boleto 1 pago (baixa); boleto 2 pago de novo (conferir: pago duas vezes); boleto de fora de R$ 503,00 que vence hoje (parcela 3)
            var arq53 = ArquivoRetorno(cnpjRetorno, 2, ("06", NossoB4e(2, 1), hoje53.AddDays(30), 503m, 0m, true, ""), ("06", NossoB4e(2, 2), hoje53.AddDays(-10), 502m, 10.04m, true, ""), ("06", NossoB4e(1, 2), hoje53, 503m, 0m, true, ""));

            passo53 = "escolher o arquivo e a previa";
            await pagina.GotoAsync(endereco + "/cob/boletos.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#botao-retorno").ClickAsync();
            var j53 = pagina.Locator("#janela-retorno[open]");
            await j53.WaitForAsync(new() { Timeout = 10000 });
            await SemRolagem53();
            async Task Escolher53(string nome, string texto) => await pagina.SetInputFilesAsync("#rt-arquivo", new FilePayload { Name = nome, MimeType = "application/octet-stream", Buffer = System.Text.Encoding.Latin1.GetBytes(texto) });
            await Escolher53("errado.txt", "isto nao e um retorno");
            if (!(await Janela53("Atenção", "OK")).Contains("não é um arquivo de retorno")) throw new Exception("aceitou um texto qualquer");
            await Escolher53("teste53.CRT", arq53);
            await j53.Locator("#rt-previa tr").First.WaitForAsync(new() { Timeout = 15000 });
            var pre53 = await j53.InnerTextAsync();
            if (await j53.Locator("#rt-previa tr").CountAsync() != 3 || !pre53.Contains("1 pagamento · R$ 503,00") || !pre53.Contains("pago duas vezes") || !pre53.Contains("De fora")) throw new Exception("previa: " + pre53.Replace("\n", " "));
            await Foto("visual_retorno_previa");
            await SemRolagem53();
            await pagina.Keyboard.PressAsync("Escape");
            await j53.Locator("#rt-escolher:not(:disabled)").WaitForAsync(new() { Timeout = 10000 });
            if ((await Api("/api/cob/retornos")).GetProperty("dados").EnumerateArray().Any(r => r.GetProperty("ARQUIVO").GetString() == "teste53.CRT")) throw new Exception("voltar da previa gravou");

            passo53 = "gravar";
            await Escolher53("teste53.CRT", arq53);
            await j53.Locator("#rt-gravar").ClickAsync();
            await Janela53("Gravar?", "Gravar");
            var fim53 = await Janela53("Concluído", "OK");
            if (!fim53.Contains("gravado") || !fim53.Contains("baixado")) throw new Exception("mensagem: " + fim53);
            ret53 = (await Api("/api/cob/retornos")).GetProperty("dados").EnumerateArray().First(r => r.GetProperty("ARQUIVO").GetString() == "teste53.CRT").GetProperty("ID_RETORNO").GetInt64();
            var it53 = await Itens53(ret53);
            lanc53 = it53.First(i => i.GetProperty("ID_LANCAMENTO").ValueKind == JsonValueKind.Number).GetProperty("ID_LANCAMENTO").GetInt64();
            var fora53 = it53.Single(i => i.GetProperty("TIPO").GetString() == "DE_FORA").GetProperty("ID_RETORNO_ITEM").GetInt64();
            var dois53 = it53.Single(i => i.GetProperty("TIPO").GetString() == "CONFERIR").GetProperty("ID_RETORNO_ITEM").GetInt64();
            await j53.Locator("#rt-pendentes tr[data-id='" + dois53 + "']").WaitForAsync(new() { Timeout = 10000 });
            await Foto("visual_retorno_lista");
            await SemRolagem53();

            passo53 = "escolher a parcela";
            await j53.Locator("#rt-pendentes tr[data-id='" + fora53 + "'] button", new() { HasText = "Escolher parcela" }).ClickAsync();
            await j53.Locator("#rt-parcelas tr").First.WaitForAsync(new() { Timeout = 10000 });
            if (await j53.Locator("#rt-parcelas input:checked").CountAsync() != 1 || !(await j53.Locator("#rt-parcelas tr", new() { Has = pagina.Locator("input:checked") }).InnerTextAsync()).Contains("Sugerida")) throw new Exception("nao veio a sugerida: " + await j53.Locator("#rt-parcelas").InnerTextAsync());
            await Foto("visual_retorno_parcela");
            await SemRolagem53();
            await j53.Locator("#rt-busca").FillAsync("das telas B4e");
            await j53.Locator("#rt-busca").PressAsync("Enter");
            await pagina.WaitForFunctionAsync("() => document.querySelector('#janela-retorno [role=status].suave')?.textContent.includes('encontrada')", null, new() { Timeout = 10000 });
            if (await j53.Locator("#rt-baixar").IsEnabledAsync()) throw new Exception("baixar ficou ligado sem parcela marcada depois da busca");
            await j53.Locator("#rt-parcelas tr", new() { HasText = "Pode ser" }).Filter(new() { HasText = "parcela 3/3" }).First.Locator("input").CheckAsync();
            await j53.Locator("#rt-baixar").ClickAsync();
            await Janela53("Gravar?", "Baixar");
            await Janela53("Concluído", "OK");
            await pagina.WaitForFunctionAsync("(i) => !document.querySelector(`#rt-pendentes tr[data-id='${i}']`)", fora53, new() { Timeout = 10000 });

            passo53 = "dar por resolvido e reabrir";
            await j53.Locator("#rt-pendentes tr[data-id='" + dois53 + "'] button", new() { HasText = "Dar por resolvido" }).ClickAsync();
            var m53 = pagina.Locator("dialog.janela[open]").Last;
            await m53.Locator("textarea").FillAsync("teste das telas B5e");
            await m53.Locator(".botao-principal").ClickAsync();
            if (!(await Janela53("Concluído", "OK")).Contains("Dado por resolvido")) throw new Exception("a mensagem nao disse que foi resolvido");
            await pagina.WaitForFunctionAsync("(i) => !document.querySelector(`#rt-pendentes tr[data-id='${i}']`)", dois53, new() { Timeout = 10000 });
            await j53.Locator("#rt-gravados tr[data-id='" + ret53 + "'] button", new() { HasText = "Ver" }).ClickAsync();
            var l53 = j53.Locator("#rt-itens tr[data-id='" + dois53 + "']");
            await l53.WaitForAsync(new() { Timeout = 10000 });
            if (!(await l53.InnerTextAsync()).Contains("teste das telas B5e")) throw new Exception("o motivo nao aparece: " + await l53.InnerTextAsync());
            await Foto("visual_retorno_itens");
            await SemRolagem53();
            await l53.Locator("button", new() { HasText = "Reabrir" }).ClickAsync();
            await Janela53("Reabrir?", "Reabrir");
            await Janela53("Concluído", "OK");
            await l53.Locator("button", new() { HasText = "Dar por resolvido" }).WaitForAsync(new() { Timeout = 10000 });
            await pagina.Keyboard.PressAsync("Escape");
            await j53.Locator("#rt-escolher:not(:disabled)").WaitForAsync(new() { Timeout = 10000 });
            await j53.Locator("button:not(:disabled)", new() { HasText = "Fechar" }).ClickAsync();
            await j53.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            await pagina.Locator("#lembrete-retorno", new() { HasText = "para conferir" }).WaitForAsync(new() { Timeout = 10000 });
            await Foto("visual_retorno_aviso");
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "janela Retorno (B5e): arquivo errado, previa, voltar, gravar com baixa, boleto de fora com busca, dar por resolvido, reabrir e aviso");
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_retorno_janela");
        Linha(false, "janela Retorno B5e (passo: " + passo53 + ")", erro.Message.Split('\n')[0]);
    }
    try
    {
        if (lanc53 > 0)
        {
            var bx53 = (await Api("/api/fin/lancamentos/" + lanc53)).GetProperty("dados").GetProperty("BAIXAS");
            foreach (var x in (bx53.ValueKind == JsonValueKind.String ? JsonDocument.Parse(bx53.GetString()!).RootElement : bx53).EnumerateArray().Where(x => x.GetProperty("idBaixaEstornada").ValueKind == JsonValueKind.Null && !x.GetProperty("estornada").GetBoolean()))
            {
                var r = await Post53("/api/fin/baixas/" + x.GetProperty("id").GetInt64() + "/estornar", new { motivo = "teste das telas B5e" });
                if (!r.GetProperty("sucesso").GetBoolean()) throw new Exception(r.GetProperty("mensagem").GetString());
            }
        }
    }
    catch (Exception erro) { Linha(false, "janela Retorno B5e: estornar as baixas do teste", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- 54) Ícone do boleto na movimentação (B5f, P14, 23/12/2026)
// Cobrança desligada: nenhuma linha traz boleto. Ligada: emite os dois boletos da empresa em homologação do
// sql/local/B5c2_Emissao_Das_Telas_LOCAL.sql, confere o ícone na lista, na movimentação do parceiro e na ficha, abre o boleto por ele e
// cancela os dois no fim. Tira também as fotos do tema escuro e do celular (lista, ficha e janela Retorno).
{
    errosJs.Clear();
    errosApi.Clear();
    var passo54 = "ler a lista";
    var bol54 = new List<long>();
    var pasta54 = config.TryGetProperty("pastaSaida", out var ps54) ? ps54.GetString()! : pastaFotos;
    async Task<JsonElement> Post54(string url, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { url, JsonSerializer.Serialize(corpo) });
    async Task Tema54(string tema) => await pagina.EvaluateAsync("(t) => { document.documentElement.dataset.tema = t; }", tema);
    async Task Tirar54(string nome) => await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta54, "B5f_" + nome + ".png") });
    // contraste do desenho com o fundo dele (WCAG: 3:1 para ícone), nos dois temas
    async Task Contraste54(string onde)
    {
        foreach (var tema in new[] { "claro", "escuro" })
        {
            await Tema54(tema);
            var pior = await pagina.EvaluateAsync<double>("""
                () => { const lum = (c) => { const v = c.match(/[\d.]+/g).slice(0, 3).map((x) => { x /= 255; return x <= 0.03928 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4; }); return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]; };
                        return Math.min(...[...document.querySelectorAll('.boleto-icone')].map((e) => { const s = getComputedStyle(e); const [a, b] = [lum(s.color), lum(s.backgroundColor)].sort((x, y) => y - x); return (a + 0.05) / (b + 0.05); })); }
                """);
            if (pior < 3) throw new Exception(onde + ": contraste do icone " + pior.ToString("0.00") + " no tema " + tema);
        }
        await Tema54("claro");
    }
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var ligada54 = (await Api("/api/cob/boletos/resumo")).GetProperty("sucesso").GetBoolean();
        if (!ligada54)
        {
            var l54 = (await Api("/api/fin/lancamentos?tipo=R&porPagina=1000")).GetProperty("dados").EnumerateArray().ToList();
            if (l54.Count == 0 || l54.Any(x => x.GetProperty("BOLETO").GetString() != "")) throw new Exception("a lista trouxe boleto com a Cobranca desligada");
            await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            if (await pagina.Locator(".boleto-icone").CountAsync() != 0) throw new Exception("icone com a Cobranca desligada");
            Linha(true, "icone do boleto (B5f): Cobranca desligada, nenhuma linha mostra");
        }
        else
        {
            passo54 = "emitir os dois boletos";
            var par54 = (await Api("/api/cob/boletos/a-emitir?ate=2036-12-31&busca=" + Uri.EscapeDataString("Maria das telas B5c2"))).GetProperty("dados").GetProperty("parcelas").EnumerateArray().Select(x => x.GetProperty("id").GetInt64()).ToArray();
            if (par54.Length != 2) throw new Exception("esperava 2 parcelas (sql/local/B5c2_Emissao_Das_Telas_LOCAL.sql), achei " + par54.Length);
            var em54 = await Post54("/api/cob/boletos/emitir", new { parcelas = par54, somenteConferir = false, qtdPrevia = 2, totalPrevia = 3 });
            if (!em54.GetProperty("sucesso").GetBoolean()) throw new Exception(em54.GetProperty("mensagem").GetString());
            bol54 = em54.GetProperty("dados").GetProperty("boletos").EnumerateArray().Select(x => x.GetProperty("idBoleto").GetInt64()).ToList();
            var conta54 = (await Api("/api/cob/boletos/" + bol54[0])).GetProperty("dados").GetProperty("ID_LANCAMENTO").GetInt64();
            var linha54 = (await Api("/api/fin/lancamentos?tipo=R&idLancamento=" + conta54)).GetProperty("dados").EnumerateArray().First();
            var pessoa54 = linha54.GetProperty("ID_PESSOA").GetInt32();

            passo54 = "lista de contas a receber";
            await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R&situacao=&idPessoa=" + pessoa54 + "&visao=PARCELA", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            var icones54 = pagina.Locator("#linhas a.boleto-icone");
            await icones54.First.WaitForAsync(new() { Timeout = 15000 });
            if (await icones54.CountAsync() != 2) throw new Exception("esperava 2 icones, achei " + await icones54.CountAsync());
            var dica54 = await icones54.First.GetAttributeAsync("data-dica") ?? "";
            if (!dica54.Contains("A enviar ao banco") || !dica54.Contains("homologação") || !dica54.Contains("10/01/2035")) throw new Exception("dica: " + dica54);
            await Contraste54("lista");
            await Tirar54("lista_claro");
            await Tema54("escuro");
            await Tirar54("lista_escuro");
            await Tema54("claro");

            passo54 = "clicar abre so o boleto";
            var aba54 = await pagina.Context.RunAndWaitForPageAsync(async () => await icones54.First.ClickAsync(), new() { Timeout = 15000 });
            await aba54.Locator("#janela-boleto[open]").WaitForAsync(new() { Timeout = 15000 });
            if (!aba54.Url.Contains("/cob/boletos.html?id=" + bol54.Min())) throw new Exception("abriu " + aba54.Url);
            await aba54.CloseAsync();
            if (!pagina.Url.Contains("/fin/lancamentos.html")) throw new Exception("o clique no icone abriu tambem a conta");
            passo54 = "teclado abre so o boleto";
            aba54 = await pagina.Context.RunAndWaitForPageAsync(async () => { await icones54.Nth(1).FocusAsync(); await pagina.Keyboard.PressAsync("Enter"); }, new() { Timeout = 15000 });
            await aba54.Locator("#janela-boleto[open]").WaitForAsync(new() { Timeout = 15000 });
            await aba54.CloseAsync();
            if (!pagina.Url.Contains("/fin/lancamentos.html")) throw new Exception("Enter no icone abriu tambem a conta");
            passo54 = "por lancamento: conta de 2 parcelas nao mostra";
            await pagina.Locator("#visao").SelectOptionAsync("LANCAMENTO");
            await pagina.WaitForFunctionAsync("() => document.querySelectorAll('#linhas tr').length === 1 && !document.querySelector('.boleto-icone')", null, new() { Timeout = 10000 });
            await pagina.Locator("#visao").SelectOptionAsync("PARCELA");

            passo54 = "movimentacao do parceiro";
            await pagina.GotoAsync(endereco + "/cad/pessoa.html?id=" + pessoa54 + "#movimentacao", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("a.boleto-icone").First.WaitForAsync(new() { Timeout = 15000 });
            if (await pagina.Locator("a.boleto-icone").CountAsync() != 2) throw new Exception("esperava 2 icones");
            await Tirar54("parceiro_claro");

            passo54 = "ficha";
            await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + conta54 + "#parcelas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("a.boleto-icone").First.WaitForAsync(new() { Timeout = 15000 });
            if (await pagina.Locator("a.boleto-icone").CountAsync() != 2) throw new Exception("esperava 2 icones");
            await Contraste54("ficha");
            await Tirar54("ficha_claro");
            await Tema54("escuro");
            await Tirar54("ficha_escuro");

            passo54 = "fotos: janela Retorno no escuro e no celular";
            foreach (var (nome, larg, alt, tema) in new[] { ("escuro", 1366, 900, "escuro"), ("celular", 390, 844, "claro"), ("celular_escuro", 390, 844, "escuro") })
            {
                await pagina.SetViewportSizeAsync(larg, alt);
                await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R&situacao=&idPessoa=" + pessoa54 + "&visao=PARCELA", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                await icones54.First.ScrollIntoViewIfNeededAsync(new() { Timeout = 15000 });
                await Tema54(tema);
                if (larg < 500) await Tirar54("lista_" + nome);
                await pagina.GotoAsync(endereco + "/cob/boletos.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                await Tema54(tema);
                await pagina.Locator("#botao-retorno").ClickAsync();
                var j54 = pagina.Locator("#janela-retorno[open]");
                await j54.WaitForAsync(new() { Timeout = 10000 });
                await j54.Locator("#rt-gravados tr").First.WaitForAsync(new() { Timeout = 10000 });
                await Tirar54("retorno_" + nome);
                if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-retorno'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("janela Retorno rola para o lado: " + nome);
                await j54.Locator("#rt-gravados button", new() { HasText = "Ver" }).First.ClickAsync();
                await j54.Locator("#rt-itens tr").First.WaitForAsync(new() { Timeout = 10000 });
                await Tirar54("retorno_itens_" + nome);
                if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-retorno'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("itens do retorno rolam para o lado: " + nome);
            }
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "icone do boleto (B5f): lista, parceiro e ficha, clique e teclado abrem so o boleto, contraste nos dois temas, janela Retorno no escuro e no celular");
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_boleto_icone");
        Linha(false, "icone do boleto B5f (passo: " + passo54 + ")", erro.Message.Split('\n')[0]);
    }
    try { await pagina.SetViewportSizeAsync(1366, 900); await pagina.GotoAsync("about:blank"); await pagina.GotoAsync(endereco + "/"); foreach (var b in bol54) await Post54("/api/cob/boletos/" + b + "/cancelar", new { motivo = "teste das telas B5f" }); } catch { }
}

// ---------------------------------------------------------------- 55) Boleto por e-mail (B6b, 23/12/2026)
// Cobrança desligada: a API recusa. Ligada: boletos inventados do sql/local/B2c_Boletos_Das_Telas_LOCAL.sql (dois registrados e um emitido, do mesmo
// cliente). O envio é interceptado, salvo "boletoTestarEmail": true no config.json (no LOCAL vai ao EMAIL_TESTE). A lista de vários clientes usa a
// resposta da conferência com um segundo cliente inventado.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo55 = "ler os boletos";
    async Task<JsonElement> Post55(string url, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { url, JsonSerializer.Serialize(corpo) });
    var pasta55 = config.TryGetProperty("pastaSaida", out var ps55) ? ps55.GetString()! : pastaFotos;
    async Task Tirar55(string nome) => await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta55, "B6b_" + nome + ".png") });
    async Task SemRolagem55(string seletor) { if (await pagina.EvaluateAsync<bool>("(s) => { const d = document.querySelector(s); return d.scrollWidth > d.clientWidth + 1; }", seletor)) throw new Exception(seletor + " rola para o lado"); }
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var l55 = await Api("/api/cob/boletos?situacao=ATIVOS&busca=" + Uri.EscapeDataString("CT B2c"));
        var ligada55 = (await Api("/api/cob/boletos/resumo")).GetProperty("sucesso").GetBoolean();
        if (!ligada55)
        {
            foreach (var r in new[] { await Post55("/api/cob/boletos/email/conferir", new { boletos = new[] { 1 } }), await Post55("/api/cob/boletos/email", new { boletos = new[] { 1 }, para = "teste@exemplo.com.br" }) })
                if (r.GetProperty("sucesso").GetBoolean() || !r.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception(r.GetProperty("mensagem").GetString());
            Linha(true, "boleto por e-mail (B6b): Cobranca desligada, a API recusa");
        }
        else
        {
            var bol55 = l55.GetProperty("dados").EnumerateArray().ToList();
            long Id55(int parcela) => bol55.First(x => x.GetProperty("PARCELA").GetInt32() == parcela).GetProperty("ID_BOLETO").GetInt64();
            long bom55 = Id55(1), vencido55 = Id55(2), emitido55 = Id55(3);

            passo55 = "recusas da API";
            var naoReg55 = await Post55("/api/cob/boletos/email", new { boletos = new[] { emitido55 }, para = "teste@exemplo.com.br", assunto = "x", mensagem = "x" });
            if (naoReg55.GetProperty("sucesso").GetBoolean() || !naoReg55.GetProperty("mensagem").GetString()!.Contains("ainda não confirmou")) throw new Exception("aceitou boleto nao registrado");
            var errado55 = await Post55("/api/cob/boletos/email", new { boletos = new[] { bom55 }, para = "isso-nao", assunto = "x", mensagem = "x" });
            if (errado55.GetProperty("sucesso").GetBoolean() || !errado55.GetProperty("mensagem").GetString()!.Contains("isso-nao")) throw new Exception("aceitou endereco errado");
            var estragado55 = await Post55("/api/cob/boletos/email", new { boletos = new[] { Id55(9) }, para = "teste@exemplo.com.br", assunto = "x", mensagem = "x" });
            if (estragado55.GetProperty("sucesso").GetBoolean()) throw new Exception("enviou boleto com o codigo de barras estragado");
            var conf55 = (await Post55("/api/cob/boletos/email/conferir", new { boletos = new[] { bom55, vencido55, emitido55 } })).GetProperty("dados").GetProperty("emails");
            if (conf55.GetArrayLength() != 1 || conf55[0].GetProperty("qtd").GetInt32() != 2 || conf55[0].GetProperty("fora").GetArrayLength() != 1) throw new Exception("conferencia: " + conf55);

            var real55 = config.TryGetProperty("boletoTestarEmail", out var br55) && br55.ValueKind == JsonValueKind.True;
            var corpo55 = "";
            if (!real55) await pagina.RouteAsync("**/api/cob/boletos/email", async rota =>
            {
                corpo55 = rota.Request.PostData ?? "";
                await rota.FulfillAsync(new() { Status = 200, ContentType = "application/json", Body = "{\"sucesso\":true,\"mensagem\":\"\",\"dados\":{\"qtd\":1}}" });
            });
            var je55 = pagina.Locator("dialog.janela-email-saida[open]");
            async Task Concluido55(string trecho)
            {
                var c = pagina.Locator("dialog[open]", new() { HasText = trecho }).Last;
                await c.WaitForAsync(new() { Timeout = 60000 });
                await c.Locator("button").Last.ClickAsync();
            }

            passo55 = "janela do boleto: cancelar e enviar";
            await pagina.GotoAsync(endereco + "/cob/boletos.html?id=" + bom55, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#janela-boleto[open]").WaitForAsync(new() { Timeout = 15000 });
            await SemRolagem55("#janela-boleto");
            await Tirar55("janela_boleto");
            await pagina.Locator("#bo-email").ClickAsync();
            await je55.WaitForAsync(new() { Timeout = 15000 });
            var texto55 = await je55.Locator("textarea").InputValueAsync();
            var assunto55 = await je55.Locator("label.campo", new() { HasText = "Assunto" }).Locator("input").InputValueAsync();
            if (!texto55.Contains("Linha digitável: ") || !texto55.Contains("PIX copia e cola: ") || texto55.Contains('{') || texto55.Contains('|') || !assunto55.StartsWith("Boleto ")) throw new Exception("texto: " + assunto55 + " / " + texto55);
            await je55.Locator(".janela-botoes .botao", new() { HasText = "Cancelar" }).ClickAsync();
            await je55.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
            if (corpo55 != "") throw new Exception("cancelar enviou");
            var antes55 = await pagina.Locator("#bo-tempo li", new() { HasText = "Enviado por e-mail" }).CountAsync();
            await pagina.Locator("#bo-email").ClickAsync();
            await je55.WaitForAsync(new() { Timeout = 15000 });
            await je55.Locator("label.campo", new() { HasText = "Para *" }).Locator("input").FillAsync("teste@exemplo.com.br");
            await Tirar55("janela_email");
            await je55.Locator(".janela-botoes .botao-principal").ClickAsync();
            await Concluido55("na fila de e-mail para teste@exemplo.com.br");
            if (!real55 && (!corpo55.Contains("teste@exemplo.com.br") || !corpo55.Contains("\"boletos\":[" + bom55 + "]"))) throw new Exception("pedido errado: " + corpo55);
            if (real55)
            {
                await pagina.WaitForFunctionAsync("(n) => [...document.querySelectorAll('#bo-tempo li')].filter((x) => x.textContent.includes('Enviado por e-mail')).length === n + 1", antes55, new() { Timeout = 10000 });
                await Tirar55("linha_do_tempo");
            }
            await pagina.Locator("#janela-boleto .janela-botoes .botao-principal").ClickAsync();

            passo55 = "marcados do mesmo cliente: um e-mail so, com o que fica de fora";
            await pagina.Locator("#busca").FillAsync("CT B2c");
            await pagina.RunAndWaitForResponseAsync(async () => await pagina.Locator("#botao-mostrar").ClickAsync(), r => r.Url.Contains("/api/cob/boletos/resumo"), new() { Timeout = 15000 });
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle, new() { Timeout = 15000 });
            await pagina.WaitForTimeoutAsync(500);   // a lista é redesenhada depois da resposta, e as marcas somem
            await pagina.Locator(".col-marcar input[data-id='" + emitido55 + "']").WaitForAsync(new() { Timeout = 15000 });
            foreach (var id in new[] { bom55, vencido55, emitido55 }) await pagina.Locator(".col-marcar input[data-id='" + id + "']").CheckAsync();
            await Tirar55("marcados");
            await pagina.Locator("#marcadas-email").ClickAsync();
            await je55.WaitForAsync(new() { Timeout = 15000 });
            var nota55 = await je55.InnerTextAsync();
            if (!nota55.Contains("um PDF com 2 boletos") || !nota55.Contains("Não vai:") || !(await je55.Locator("textarea").InputValueAsync()).Contains("(vencido)")) throw new Exception("nota: " + nota55);
            await Tirar55("janela_email_dois");
            await je55.Locator("label.campo", new() { HasText = "Para *" }).Locator("input").FillAsync("teste@exemplo.com.br");
            await je55.Locator(".janela-botoes .botao-principal").ClickAsync();
            await Concluido55("2 boletos colocados na fila de e-mail");
            await pagina.WaitForFunctionAsync("() => document.querySelectorAll('.col-marcar input:checked').length === 0", null, new() { Timeout = 10000 });

            passo55 = "varios clientes: lista";
            if (real55) await pagina.RouteAsync("**/api/cob/boletos/email", async rota => await rota.FulfillAsync(new() { Status = 200, ContentType = "application/json", Body = "{\"sucesso\":true,\"mensagem\":\"\",\"dados\":{\"qtd\":1}}" }));
            await pagina.RouteAsync("**/api/cob/boletos/email/conferir", async rota =>
            {
                var um = conf55[0].GetRawText();
                var outro = System.Text.Json.Nodes.JsonNode.Parse(um)!;
                outro["cliente"] = "Cliente sem e-mail das telas"; outro["para"] = ""; outro["codigo"] = "SEM_EMAIL";
                var nenhum = System.Text.Json.Nodes.JsonNode.Parse(um)!;
                nenhum["cliente"] = "Cliente sem boleto que possa ir"; nenhum["codigo"] = "NENHUM"; nenhum["qtd"] = 0; nenhum["total"] = 0;
                await rota.FulfillAsync(new() { Status = 200, ContentType = "application/json", Body = "{\"sucesso\":true,\"mensagem\":\"\",\"dados\":{\"emails\":[" + nenhum.ToJsonString() + "," + outro.ToJsonString() + "," + um + "]}}" });
            });
            await pagina.Locator(".col-marcar input[data-id='" + bom55 + "']").CheckAsync();
            await pagina.Locator("#marcadas-email").ClickAsync();
            var jl55 = pagina.Locator("#janela-boleto-email[open]");
            await jl55.WaitForAsync(new() { Timeout = 10000 });
            if (await jl55.Locator("#be-linhas tr").CountAsync() != 3 || await jl55.Locator("#be-linhas button").CountAsync() != 2) throw new Exception("esperava 3 clientes e 2 botoes");
            await jl55.Locator("#be-linhas button").First.ClickAsync();
            await je55.WaitForAsync(new() { Timeout = 15000 });
            if (!(await je55.InnerTextAsync()).Contains("não tem e-mail no cadastro")) throw new Exception("nao avisou que o cliente nao tem e-mail");
            await je55.Locator("label.campo", new() { HasText = "Para *" }).Locator("input").FillAsync("teste@exemplo.com.br");
            await je55.Locator(".janela-botoes .botao-principal").ClickAsync();
            await jl55.Locator("#be-linhas", new() { HasText = "Na fila de envio" }).WaitForAsync(new() { Timeout = 15000 });
            if (await jl55.Locator("#be-linhas button").CountAsync() != 1) throw new Exception("o enviado continuou com o botao");
            await SemRolagem55("#janela-boleto-email");
            await Tirar55("lista_claro");
            await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
            await Tirar55("lista_escuro");
            await pagina.SetViewportSizeAsync(390, 844);
            await SemRolagem55("#janela-boleto-email");
            await Tirar55("lista_celular_escuro");
            await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'claro'; }");
            await pagina.SetViewportSizeAsync(1366, 900);
            await pagina.Keyboard.PressAsync("Escape");
            await jl55.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "boleto por e-mail (B6b): recusas, janela do boleto, marcados do mesmo cliente, lista de varios clientes" + (real55 ? ", com envio de verdade ao EMAIL_TESTE" : ""));
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_boleto_email");
        Linha(false, "boleto por e-mail B6b (passo: " + passo55 + ")", erro.Message.Split('\n')[0]);
    }
    try { await pagina.UnrouteAsync("**/api/cob/boletos/email"); await pagina.UnrouteAsync("**/api/cob/boletos/email/conferir"); await pagina.SetViewportSizeAsync(1366, 900); } catch { }
}

// ---------------------------------------------------------------- 56) Segunda via do boleto vencido (B6c, 23/12/2026)
// Só com a Cobrança ligada: boleto vencido inventado do sql/local/B2c_Boletos_Das_Telas_LOCAL.sql (parcela 2). Confere a conta da tela com a feita
// aqui, a troca da data, o PDF e o e-mail (interceptado) com o mesmo dia, e que o boleto a vencer não tem o quadro.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo56 = "ler os boletos";
    var pasta56 = config.TryGetProperty("pastaSaida", out var ps56) ? ps56.GetString()! : pastaFotos;
    async Task Tirar56(string nome) => await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta56, "B6c_" + nome + ".png") });
    async Task SemRolagem56() { if (await pagina.EvaluateAsync<bool>("() => ['#janela-boleto', '#janela-boleto .rolagem', '#bo-segunda-via'].some((s) => { const d = document.querySelector(s); return d.scrollWidth > d.clientWidth + 1; })")) throw new Exception("a janela rola para o lado"); }
    var br56 = System.Globalization.CultureInfo.GetCultureInfo("pt-BR");
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if ((await Api("/api/cob/boletos/resumo")).GetProperty("sucesso").GetBoolean())
        {
            var bol56 = (await Api("/api/cob/boletos?situacao=ATIVOS&busca=" + Uri.EscapeDataString("CT B2c"))).GetProperty("dados").EnumerateArray().ToList();
            JsonElement B56(int parcela) => bol56.First(x => x.GetProperty("PARCELA").GetInt32() == parcela);
            long bom56 = B56(1).GetProperty("ID_BOLETO").GetInt64(), vencido56 = B56(2).GetProperty("ID_BOLETO").GetInt64();
            var valor56 = B56(2).GetProperty("VALOR").GetDecimal();
            var venc56 = DateTime.Parse(B56(2).GetProperty("DT_VENCIMENTO").GetString()!, System.Globalization.CultureInfo.InvariantCulture).Date;
            string Total56(DateTime dia) => (valor56 + Math.Round(valor56 * 0.02m, 2, MidpointRounding.AwayFromZero) + Math.Round(valor56 * 0.01m / 30 * (dia - venc56).Days, 2, MidpointRounding.AwayFromZero)).ToString("#,##0.00", br56);

            passo56 = "recusas da API";
            if ((await Api("/api/cob/boletos/" + vencido56 + "?pagarEm=" + DateTime.Today.AddDays(-1).ToString("yyyy-MM-dd"))).GetProperty("sucesso").GetBoolean()) throw new Exception("aceitou data que ja passou");
            var pdf56 = await pagina.EvaluateAsync<string>("async ([id, dia]) => { const r = await fetch('/api/cob/boletos/pdf', { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: JSON.stringify({ boletos: [Number(id)], acao: 'EXPORTAR', dataPagamento: dia }) }); return r.headers.get('content-type') || ''; }", new[] { vencido56.ToString(), DateTime.Today.AddDays(-1).ToString("yyyy-MM-dd") });
            if (pdf56.Contains("pdf")) throw new Exception("PDF com data que ja passou");

            passo56 = "boleto a vencer: sem o quadro";
            await pagina.GotoAsync(endereco + "/cob/boletos.html?id=" + bom56, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#janela-boleto[open]").WaitForAsync(new() { Timeout = 15000 });
            if (await pagina.Locator("#bo-segunda-via").CountAsync() != 0) throw new Exception("boleto a vencer com segunda via");

            passo56 = "vencido: conta de hoje";
            await pagina.GotoAsync(endereco + "/cob/boletos.html?id=" + vencido56, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            var total56 = pagina.Locator("#bo-segunda-via .segunda-via-total strong");
            await total56.WaitForAsync(new() { Timeout = 15000 });
            if (!(await total56.InnerTextAsync()).Contains(Total56(DateTime.Today))) throw new Exception("total de hoje: " + await total56.InnerTextAsync() + ", esperado " + Total56(DateTime.Today));
            await SemRolagem56();
            await Tirar56("janela_claro");

            passo56 = "data que nao serve";
            var dia56 = pagina.Locator("#bo-pagar-em");
            await dia56.FillAsync(DateTime.Today.AddDays(-3).ToString("yyyy-MM-dd"));
            await dia56.DispatchEventAsync("change");
            await pagina.Locator("#bo-segunda-via", new() { HasText = "Escolha um dia" }).WaitForAsync(new() { Timeout = 5000 });
            await pagina.Locator("#bo-email").ClickAsync();
            var aviso56 = pagina.Locator("dialog[open]", new() { HasText = "Escolha o dia do pagamento" }).Last;
            await aviso56.WaitForAsync(new() { Timeout = 5000 });
            await aviso56.Locator("button").Last.ClickAsync();

            passo56 = "outra data";
            var alvo56 = DateTime.Today.AddDays(10);
            await dia56.FillAsync(alvo56.ToString("yyyy-MM-dd"));
            await dia56.DispatchEventAsync("change");
            await total56.WaitForAsync(new() { Timeout = 10000 });
            if (!(await total56.InnerTextAsync()).Contains(Total56(alvo56))) throw new Exception("total em 10 dias: " + await total56.InnerTextAsync() + ", esperado " + Total56(alvo56));

            passo56 = "PDF da janela, com o dia escolhido";
            await pagina.Locator("#bo-exportar").ClickAsync();
            var jp56 = pagina.Locator("#janela-boleto-pdf[open]");
            await jp56.WaitForAsync(new() { Timeout = 15000 });
            if (!(await jp56.InnerTextAsync()).Contains("para pagar em " + alvo56.ToString("dd/MM/yyyy") + ": R$ " + Total56(alvo56))) throw new Exception("aviso do PDF: " + await jp56.InnerTextAsync());
            var baixado56 = await pagina.RunAndWaitForDownloadAsync(async () => await jp56.Locator("#bp-sair").ClickAsync(), new() { Timeout = 60000 });
            await baixado56.SaveAsAsync(Path.Combine(pasta56, "B6c_segunda_via.pdf"));
            if (new FileInfo(Path.Combine(pasta56, "B6c_segunda_via.pdf")).Length < 1000) throw new Exception("PDF vazio");

            passo56 = "e-mail do vencido, com o dia escolhido";
            var corpo56 = "";
            await pagina.RouteAsync("**/api/cob/boletos/email", async rota =>
            {
                corpo56 = rota.Request.PostData ?? "";
                await rota.FulfillAsync(new() { Status = 200, ContentType = "application/json", Body = "{\"sucesso\":true,\"mensagem\":\"\",\"dados\":{\"qtd\":1}}" });
            });
            await pagina.Locator("#bo-email").ClickAsync();
            var je56 = pagina.Locator("dialog.janela-email-saida[open]");
            await je56.WaitForAsync(new() { Timeout = 15000 });
            var texto56 = await je56.Locator("textarea").InputValueAsync();
            if (!texto56.Contains("Valor para pagar em " + alvo56.ToString("dd/MM/yyyy") + ": R$ " + Total56(alvo56)) || !texto56.Contains("Ainda não identificamos") || !(await je56.InnerTextAsync()).Contains("Está vencido")) throw new Exception("texto: " + texto56);
            await Tirar56("janela_email");
            await je56.Locator("label.campo", new() { HasText = "Para *" }).Locator("input").FillAsync("teste@exemplo.com.br");
            await je56.Locator(".janela-botoes .botao-principal").ClickAsync();
            var fim56 = pagina.Locator("dialog[open]", new() { HasText = "na fila de e-mail para teste@exemplo.com.br" }).Last;
            await fim56.WaitForAsync(new() { Timeout = 15000 });
            await fim56.Locator("button").Last.ClickAsync();
            if (!corpo56.Contains("\"dataPagamento\":\"" + alvo56.ToString("yyyy-MM-dd") + "\"")) throw new Exception("o e-mail nao levou o dia: " + corpo56);

            passo56 = "escuro e celular";
            await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
            await Tirar56("janela_escuro");
            await pagina.SetViewportSizeAsync(390, 844);
            await SemRolagem56();
            await Tirar56("janela_celular_escuro");
            await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'claro'; }");
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "segunda via do boleto vencido (B6c): conta de hoje e de outro dia, recusas, PDF e e-mail com o mesmo dia");
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_segunda_via");
        Linha(false, "segunda via B6c (passo: " + passo56 + ")", erro.Message.Split('\n')[0]);
    }
    try { await pagina.UnrouteAsync("**/api/cob/boletos/email"); await pagina.SetViewportSizeAsync(1366, 900); } catch { }
}

// ---------------------------------------------------------------- 57) Boletos de varios clientes de uma vez (B6d, 23/12/2026)
// So com a Cobranca ligada. A conferencia devolve clientes inventados; o envio e interceptado. Com "boletoTestarEmail": true, a primeira parte
// (dois e-mails) vai pela API de verdade, para o EMAIL_TESTE do LOCAL.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo57 = "ler os boletos";
    async Task<JsonElement> Post57(string url, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { url, JsonSerializer.Serialize(corpo) });
    var pasta57 = config.TryGetProperty("pastaSaida", out var ps57) ? ps57.GetString()! : pastaFotos;
    async Task Tirar57(string nome) => await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta57, "B6d_" + nome + ".png") });
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if ((await Api("/api/cob/boletos/resumo")).GetProperty("sucesso").GetBoolean())
        {
            var bol57 = (await Api("/api/cob/boletos?situacao=ATIVOS&busca=" + Uri.EscapeDataString("CT B2c"))).GetProperty("dados").EnumerateArray().ToList();
            long Id57(int parcela) => bol57.First(x => x.GetProperty("PARCELA").GetInt32() == parcela).GetProperty("ID_BOLETO").GetInt64();
            long bom57 = Id57(1), vencido57 = Id57(2);
            async Task<string> Conf57(long id) => (await Post57("/api/cob/boletos/email/conferir", new { boletos = new[] { id } })).GetProperty("dados").GetProperty("emails")[0].GetRawText();
            string umBom57 = await Conf57(bom57), umVencido57 = await Conf57(vencido57);
            string Mudar57(string json, string cliente, string para, string codigo)
            {
                var n = System.Text.Json.Nodes.JsonNode.Parse(json)!;
                n["cliente"] = cliente; n["para"] = para; n["codigo"] = codigo;
                return n.ToJsonString();
            }
            var emails57 = "";
            await pagina.RouteAsync("**/api/cob/boletos/email/conferir", async rota => await rota.FulfillAsync(new() { Status = 200, ContentType = "application/json", Body = "{\"sucesso\":true,\"mensagem\":\"\",\"dados\":{\"emails\":[" + emails57 + "]}}" }));
            var respostas57 = new Queue<string>();
            var pedidos57 = new List<string>();
            var espera57 = 0;
            Func<IRoute, Task> envio57 = async rota =>
            {
                pedidos57.Add(rota.Request.PostData ?? "");
                if (espera57 > 0) await Task.Delay(espera57);
                await rota.FulfillAsync(new() { Status = 200, ContentType = "application/json", Body = respostas57.Count > 0 ? respostas57.Dequeue() : "{\"sucesso\":true,\"mensagem\":\"\",\"dados\":{\"qtd\":1}}" });
            };
            var real57 = config.TryGetProperty("boletoTestarEmail", out var br57) && br57.ValueKind == JsonValueKind.True;
            if (!real57) await pagina.RouteAsync("**/api/cob/boletos/email", envio57);
            var jl57 = pagina.Locator("#janela-boleto-email[open]");
            var todos57 = pagina.Locator("#be-todos");
            async Task Abrir57()
            {
                foreach (var id in new[] { bom57, vencido57 }) await pagina.Locator(".col-marcar input[data-id='" + id + "']").CheckAsync();
                await pagina.Locator("#marcadas-email").ClickAsync();
                await jl57.WaitForAsync(new() { Timeout = 10000 });
            }
            async Task Janela57(string trecho, string botao)
            {
                var d = pagina.Locator("dialog[open]:not(#janela-boleto-email)", new() { HasText = trecho }).Last;
                await d.WaitForAsync(new() { Timeout = 60000 });
                await d.Locator("button", new() { HasText = botao }).Last.ClickAsync();
                await d.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
            }
            async Task Fechar57()
            {
                await jl57.Locator(".janela-botoes button").First.ClickAsync();
                await jl57.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
            }
            async Task<int> Marcados57() => await pagina.Locator(".col-marcar input:checked").CountAsync();
            await pagina.GotoAsync(endereco + "/cob/boletos.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#busca").FillAsync("CT B2c");
            await pagina.RunAndWaitForResponseAsync(async () => await pagina.Locator("#botao-mostrar").ClickAsync(), r => r.Url.Contains("/api/cob/boletos/resumo"), new() { Timeout = 15000 });
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle, new() { Timeout = 15000 });
            await pagina.WaitForTimeoutAsync(500);

            passo57 = "enviar todos: cancelar nao envia";
            emails57 = Mudar57(umBom57, "Cliente A das telas", "a@exemplo.com.br", "") + "," + Mudar57(umVencido57, "Cliente B das telas", "b@exemplo.com.br", "") + "," + Mudar57(umBom57, "Cliente C sem e-mail", "", "SEM_EMAIL");
            await Abrir57();
            if (!(await todos57.InnerTextAsync()).Contains("Enviar os 2 e-mails")) throw new Exception("botao: " + await todos57.InnerTextAsync());
            await Tirar57("lista");
            await todos57.ClickAsync();
            var pergunta57 = pagina.Locator("dialog[open]", new() { HasText = "Enviar 2 e-mails?" }).Last;
            await pergunta57.WaitForAsync(new() { Timeout = 5000 });
            if (!(await pergunta57.InnerTextAsync()).Contains("não vai: 1 cliente")) throw new Exception("nao avisou o cliente sem endereco");
            await Tirar57("pergunta");
            await Janela57("Enviar 2 e-mails?", "Cancelar");
            if (pedidos57.Count != 0 || await jl57.Locator("#be-linhas button").CountAsync() != 3) throw new Exception("cancelar enviou");

            passo57 = "enviar todos";
            await todos57.ClickAsync();
            await Janela57("Enviar 2 e-mails?", "Enviar todos");
            await Janela57("2 e-mails foram para a fila de envio.", "OK");
            if (await jl57.Locator("#be-linhas .situacao-ativo").CountAsync() != 2 || await jl57.Locator("#be-linhas button").CountAsync() != 1 || await todos57.IsVisibleAsync()) throw new Exception("lista depois do envio");
            if (!real57)
            {
                if (pedidos57.Count != 2) throw new Exception("esperava 2 pedidos, houve " + pedidos57.Count);
                var p0 = JsonDocument.Parse(pedidos57[0]).RootElement; var p1 = JsonDocument.Parse(pedidos57[1]).RootElement;
                if (p0.GetProperty("para").GetString() != "a@exemplo.com.br" || p0.GetProperty("boletos")[0].GetInt64() != bom57 || p0.TryGetProperty("dataPagamento", out _)) throw new Exception("pedido 1: " + pedidos57[0]);
                if (p1.GetProperty("para").GetString() != "b@exemplo.com.br" || p1.GetProperty("boletos")[0].GetInt64() != vencido57 || !p1.TryGetProperty("dataPagamento", out _) || p1.GetProperty("mensagem").GetString() != JsonDocument.Parse(umVencido57).RootElement.GetProperty("texto").GetString()) throw new Exception("pedido 2: " + pedidos57[1]);
            }
            await Tirar57("enviados");
            await Fechar57();
            if (await Marcados57() != 0) throw new Exception("os enviados continuaram marcados");
            if (real57) await pagina.RouteAsync("**/api/cob/boletos/email", envio57);

            passo57 = "um recusado: segue com os outros";
            pedidos57.Clear();
            const string sim57 = "{\"sucesso\":true,\"mensagem\":\"\",\"dados\":{\"qtd\":1}}";
            foreach (var r in new[] { "{\"sucesso\":false,\"tipo\":\"ATENCAO\",\"mensagem\":\"Recusa inventada.\"}", sim57 }) respostas57.Enqueue(r);
            emails57 = Mudar57(umBom57, "Cliente A das telas", "a@exemplo.com.br", "") + "," + Mudar57(umVencido57, "Cliente B das telas", "b@exemplo.com.br", "");
            await Abrir57();
            await todos57.ClickAsync();
            await Janela57("Enviar 2 e-mails?", "Enviar todos");
            await Janela57("Não saíram: 1", "OK");
            if (pedidos57.Count != 2 || !(await jl57.InnerTextAsync()).Contains("Recusa inventada.") || await jl57.Locator("#be-linhas button:enabled").CountAsync() != 1) throw new Exception("recusa: a lista nao ficou certa");
            await Tirar57("recusado");
            await Fechar57();
            if (await Marcados57() != 1 || !await pagina.Locator(".col-marcar input[data-id='" + bom57 + "']").IsCheckedAsync()) throw new Exception("o recusado tinha de continuar marcado");

            passo57 = "sem resposta certa: para e avisa";
            pedidos57.Clear();
            respostas57.Enqueue("{\"sucesso\":false,\"tipo\":\"ERRO\",\"mensagem\":\"Sem comunicação inventada.\"}");
            await Abrir57();
            await todos57.ClickAsync();
            await Janela57("Enviar 2 e-mails?", "Enviar todos");
            await Janela57("sem confirmação", "OK");
            if (pedidos57.Count != 1 || !(await jl57.InnerTextAsync()).Contains("Não confirmado") || await jl57.Locator("#be-linhas button:enabled").CountAsync() != 1) throw new Exception("continuou depois da falha");
            await Fechar57();

            passo57 = "Parar (Esc) no meio";
            pedidos57.Clear();
            espera57 = 1500;
            await Abrir57();
            await todos57.ClickAsync();
            await Janela57("Enviar 2 e-mails?", "Enviar todos");
            await pagina.WaitForTimeoutAsync(300);
            await pagina.Keyboard.PressAsync("Escape");
            await Janela57("Ainda não enviados: 1", "OK");
            if (pedidos57.Count != 1) throw new Exception("nao parou: " + pedidos57.Count + " pedidos");
            await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
            await pagina.SetViewportSizeAsync(390, 844);
            if (await pagina.EvaluateAsync<bool>("() => { const d = document.querySelector('#janela-boleto-email'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado no celular");
            await Tirar57("celular_escuro");
            await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'claro'; }");
            await pagina.SetViewportSizeAsync(1366, 900);
            await Fechar57();
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "boletos de varios clientes de uma vez (B6d): cancelar, enviar todos, recusado, sem resposta e parar" + (real57 ? ", com dois envios de verdade ao EMAIL_TESTE" : ""));
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_boleto_varios");
        Linha(false, "boletos de varios clientes B6d (passo: " + passo57 + ")", erro.Message.Split('\n')[0]);
    }
    try { await pagina.UnrouteAsync("**/api/cob/boletos/email"); await pagina.UnrouteAsync("**/api/cob/boletos/email/conferir"); await pagina.SetViewportSizeAsync(1366, 900); } catch { }
}

// ---------------------------------------------------------------- 58) API do Sicredi na tela Boletos (B7f, 24/12/2026)
// Cobrança desligada: a API recusa. Ligada: usa a empresa e o pedido parado do sql/local/B7f_Api_Das_Telas_LOCAL.sql (rodar antes de cada teste
// completo; depois, de novo com @Ligar = 0). O serviço de verdade registra no simulador: aviso, janela, Consultar agora, Reenviar, emitir pela
// API, a lista que se atualiza sozinha e o pedido de baixa.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo58 = "ler a situacao";
    async Task<JsonElement> Post58(string url, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([c, b]) => (await fetch(c, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: b })).json()", new object[] { url, JsonSerializer.Serialize(corpo) });
    async Task<string> Janela58(string titulo, string botao)
    {
        await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent === t; }", titulo, new() { Timeout = 15000 });
        var j = pagina.Locator("dialog.janela[open]").Last;
        var texto = await j.InnerTextAsync();
        await j.Locator(".janela-botoes .botao-principal", new() { HasText = botao }).ClickAsync();
        return texto;
    }
    async Task SemRolagem58(string id) { if (await pagina.EvaluateAsync<bool>("(i) => { const d = document.getElementById(i); return d.scrollWidth > d.clientWidth + 1; }", id)) throw new Exception(id + " rola para o lado"); }
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var sit58 = await Api("/api/cob/sicredi");
        if (!sit58.GetProperty("sucesso").GetBoolean())
        {
            foreach (var r in new[] { sit58, await Api("/api/cob/sicredi/boletos/1"), await Post58("/api/cob/sicredi/pedidos/1/reenviar", new { }), await Post58("/api/cob/sicredi/pagos/1/consultar", new { }) })
                if (r.GetProperty("sucesso").GetBoolean() || !r.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception(r.GetProperty("mensagem").GetString());
            Linha(true, "API do Sicredi (B7f): Cobranca desligada, a API recusa tudo");
        }
        else
        {
            const string emp58 = "Empresa das telas B7f", cli58 = "João das telas B7f";
            var parado58 = sit58.GetProperty("dados").GetProperty("pedidos").EnumerateArray().Where(p => p.GetProperty("ESTADO").GetString() == "PARADO" && p.GetProperty("EMPRESA").GetString() == emp58).ToList();
            if (parado58.Count != 1) throw new Exception("falta o pedido parado (sql/local/B7f_Api_Das_Telas_LOCAL.sql)");
            var boleto58 = parado58[0].GetProperty("ID_BOLETO").GetInt64();
            var ativos58 = "/api/cob/boletos?situacao=ATIVOS&busca=" + Uri.EscapeDataString(cli58);

            passo58 = "aviso e janela do boleto parado";
            await pagina.GotoAsync(endereco + "/cob/boletos.html?id=" + boleto58, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#janela-boleto[open] #bo-sicredi", new() { HasText = "Registro no Sicredi: parou. O Sicredi não respondeu (teste das telas)." }).WaitForAsync(new() { Timeout = 10000 });
            await pagina.Locator("#bo-reenviar").WaitForAsync(new() { Timeout = 5000 });
            await Foto("visual_sicredi_boleto_parado");
            await SemRolagem58("janela-boleto");
            await pagina.Keyboard.PressAsync("Escape");
            var aviso58 = pagina.Locator("#lembrete-sicredi");
            if (!(await aviso58.InnerTextAsync()).Contains("1 pedido parou e espera alguém.")) throw new Exception("aviso: " + await aviso58.InnerTextAsync());
            await pagina.Locator("#botao-sicredi + *", new() { HasText = "nº 209" }).WaitForAsync(new() { Timeout = 10000 });
            await Foto("visual_sicredi_aviso");

            passo58 = "consultar agora";
            await aviso58.Locator("button", new() { HasText = "Ver" }).ClickAsync();
            var j58 = pagina.Locator("#janela-sicredi[open]");
            await j58.WaitForAsync(new() { Timeout = 10000 });
            await Foto("visual_sicredi_janela");
            await SemRolagem58("janela-sicredi");
            var linha58 = j58.Locator("#sa-pagos tr", new() { HasText = emp58 });
            await linha58.Locator("button", new() { HasText = "Consultar agora" }).ClickAsync();
            await j58.Locator("p[role=status]", new() { HasText = "Consulta de " + emp58 + " feita." }).WaitForAsync(new() { Timeout = 95000 });
            if (!(await linha58.InnerTextAsync()).Contains("Em dia")) throw new Exception("pagos: " + await linha58.InnerTextAsync());

            passo58 = "reenviar";
            await j58.Locator("#sa-pedidos tr", new() { HasText = cli58 }).Locator("button", new() { HasText = "Reenviar" }).ClickAsync();
            await Janela58("Reenviar?", "Reenviar");
            await Janela58("Concluído", "OK");
            for (var i = 0; ; i++)
            {
                await j58.Locator("#sa-atualizar").ClickAsync();
                await pagina.WaitForTimeoutAsync(1500);
                if (await j58.Locator("#sa-pedidos tr", new() { HasText = cli58 }).CountAsync() == 0) break;
                if (i > 30) throw new Exception("o pedido reenviado nao terminou");
            }
            await Foto("visual_sicredi_janela_depois");
            await pagina.Keyboard.PressAsync("Escape");
            await j58.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            await pagina.WaitForFunctionAsync("() => document.getElementById('lembrete-sicredi').hidden", null, new() { Timeout = 10000 });
            if ((await Api("/api/cob/boletos/" + boleto58)).GetProperty("dados").GetProperty("SITUACAO").GetString() != "REGISTRADO") throw new Exception("o reenviado nao foi registrado");

            passo58 = "emitir pela API";
            await pagina.Locator("#busca").FillAsync(cli58);
            await pagina.RunAndWaitForResponseAsync(async () => await pagina.Locator("#botao-mostrar").ClickAsync(), r => r.Url.Contains("/api/cob/boletos/resumo"), new() { Timeout = 15000 });
            await pagina.Locator("#botao-emitir").ClickAsync();
            var e58 = pagina.Locator("#janela-emitir[open]");
            await e58.WaitForAsync(new() { Timeout = 10000 });
            await e58.Locator("#em-ate").FillAsync("2036-12-31");
            await e58.Locator("#em-ate").DispatchEventAsync("change");
            await e58.Locator("#em-busca").FillAsync(cli58);
            await pagina.WaitForFunctionAsync("(c) => { const l = [...document.querySelectorAll('#em-linhas tr')]; return l.length === 2 && l.every((x) => x.textContent.includes(c)); }", cli58, new() { Timeout = 10000 });
            await e58.Locator("#em-todas").CheckAsync();
            await e58.Locator("#em-conferir").ClickAsync();
            await e58.Locator("#em-emitir", new() { HasText = "Emitir 2 boletos" }).ClickAsync();
            await Janela58("Gravar?", "Emitir");
            var feito58 = await Janela58("Concluído", "OK");
            if (!feito58.Contains("pela API") || feito58.Contains("remessa")) throw new Exception("mensagem: " + feito58);
            passo58 = "a lista se atualiza sozinha";
            await pagina.WaitForFunctionAsync("() => { const l = [...document.querySelectorAll('#linhas tr[data-id]')]; return l.length === 3 && l.every((x) => x.querySelector('.etiquetas').textContent.includes('Registrado')); }", null, new() { Timeout = 60000 });
            await Foto("visual_sicredi_registrados");

            passo58 = "pedir a baixa pela API";
            var outro58 = (await Api(ativos58)).GetProperty("dados").EnumerateArray().Select(x => x.GetProperty("ID_BOLETO").GetInt64()).First(x => x != boleto58);
            await pagina.Locator("#linhas tr[data-id='" + outro58 + "']").ClickAsync();
            var b58 = pagina.Locator("#janela-boleto[open]");
            await b58.WaitForAsync(new() { Timeout = 10000 });
            if (await b58.Locator(".boleto-linha").CountAsync() != 1) throw new Exception("registrado sem a linha digitavel");
            await b58.Locator("#bo-cancelar", new() { HasText = "Pedir a baixa" }).ClickAsync();
            var m58 = pagina.Locator("dialog.janela[open]").Last;
            await m58.Locator("textarea").WaitForAsync(new() { Timeout = 10000 });
            var pede58 = await m58.InnerTextAsync();
            if (!pede58.Contains("vai sozinho ao Sicredi, pela API") || pede58.Contains("remessa")) throw new Exception("texto da baixa: " + pede58);
            await m58.Locator("textarea").FillAsync("teste das telas B7f");
            await m58.Locator(".botao-principal").ClickAsync();
            if ((await Janela58("Concluído", "OK")).Contains("remessa")) throw new Exception("a baixa pela API falou em remessa");
            await b58.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
            for (var i = 0; ; i++)
            {
                var p = (await Api("/api/cob/sicredi/boletos/" + outro58)).GetProperty("dados").EnumerateArray().ToList();
                if (p.Count == 1 && p[0].GetProperty("ESTADO").GetString() == "CONFIRMANDO") break;
                if (i > 40) throw new Exception("a baixa nao foi aceita");
                await pagina.WaitForTimeoutAsync(1500);
            }
            await pagina.GotoAsync("about:blank");
            await pagina.GotoAsync(endereco + "/cob/boletos.html?id=" + outro58, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await b58.Locator("#bo-sicredi", new() { HasText = "Baixa no Sicredi: falta confirmar." }).WaitForAsync(new() { Timeout = 10000 });
            if (await pagina.Locator("#bo-reenviar").CountAsync() != 0) throw new Exception("Reenviar em pedido que nao parou");
            await Foto("visual_sicredi_baixa");
            await pagina.Keyboard.PressAsync("Escape");

            passo58 = "celular";
            await pagina.SetViewportSizeAsync(390, 800);
            await pagina.Locator("#botao-sicredi").ClickAsync();
            await j58.WaitForAsync(new() { Timeout = 10000 });
            await Foto("visual_sicredi_celular");
            await SemRolagem58("janela-sicredi");
            if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
            if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
            Linha(true, "API do Sicredi (B7f): aviso, consultar agora, reenviar, emitir pela API com a lista que se atualiza, e baixa sem remessa");
        }
    }
    catch (Exception erro)
    {
        await Foto("falha_sicredi_tela");
        Linha(false, "API do Sicredi B7f (passo: " + passo58 + ")", erro.Message.Split('\n')[0]);
    }
    try { await pagina.SetViewportSizeAsync(1366, 900); await pagina.GotoAsync("about:blank"); await pagina.GotoAsync(endereco + "/"); } catch { }
}

// ---------------------------------------------------------------- 59) Rotinas automáticas (P52a e P52b, 24/12/2026)
// O usuário dos testes é nível 1: a API recusa de verdade a lista e a gravação. A tela (só do nível 2) é conferida com o menu e as
// rotinas inventados aqui, no navegador: nada chega ao banco e nenhuma rotina de verdade muda.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo59 = "nivel 1";
    var pedidos59 = new List<(string Url, JsonElement Corpo)>();
    try
    {
        await pagina.GotoAsync(endereco + "/", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if ((await Api("/api/menu")).GetProperty("dados").EnumerateArray().Any(l => l.TryGetProperty("CAMINHO", out var c) && c.GetString() == "sis/rotinas.html")) throw new Exception("a tela aparece no menu do nivel 1");
        var lista59 = await Api("/api/sis/rotinas");
        var grava59 = await pagina.EvaluateAsync<JsonElement>("async () => (await fetch('/api/sis/rotinas/LOG_LIMPEZA', { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: JSON.stringify({ ativa: true, frequencia: 'DIARIA', horario: '03:10' }) })).json()");
        var executa59 = await pagina.EvaluateAsync<JsonElement>("async () => (await fetch('/api/sis/rotinas/EMAIL_PRESOS/executar', { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: '{}' })).json()");
        var vezes59 = await Api("/api/sis/rotinas/execucoes?soErro=true&max=5");
        foreach (var r in new[] { lista59, grava59, executa59, vezes59 })
            if (r.GetProperty("sucesso").GetBoolean() || !r.GetProperty("mensagem").GetString()!.Contains("não tem permissão")) throw new Exception("resposta do nivel 1: " + r.GetProperty("mensagem").GetString());

        passo59 = "abrir a tela";
        var amanha59 = DateTime.Today.AddDays(1).ToString("yyyy-MM-dd");
        var ontem59 = DateTime.Today.AddDays(-1).ToString("yyyy-MM-dd");
        Dictionary<string, object?> Rotina59(int id, string codigo, string nome, string descricao, string freq, string agenda, string horario) => new()
        {
            ["ID_ROTINA"] = id, ["CODIGO"] = codigo, ["NOME"] = nome, ["DESCRICAO"] = descricao, ["MODULO_CODIGO"] = "SIS", ["MODULO_NOME"] = "Sistema", ["MODULO_DISPONIVEL"] = true,
            ["FREQUENCIA"] = freq, ["INTERVALO_MINUTOS"] = freq == "MINUTOS" ? 60 : 0, ["HORARIO"] = horario, ["DIAS_SEMANA"] = freq == "SEMANAL" ? "6" : "", ["DIA_MES"] = 0, ["AGENDA_TEXTO"] = agenda,
            ["TEMPO_LIMITE_MINUTOS"] = 30, ["ATIVA"] = true, ["EM_EXECUCAO"] = false, ["PROXIMA_EXECUCAO"] = amanha59 + "T" + horario + ":00", ["SOLICITADA_POR"] = "", ["ULTIMA_EXECUCAO"] = ontem59 + "T" + horario + ":00",
            ["ULTIMO_RESULTADO"] = "OK", ["ULTIMA_MENSAGEM"] = "", ["PROCEDIMENTO"] = "", ["ATRASADA"] = false, ["MANDA_EMAIL"] = false, ["AVISO_PARAMETRO"] = "", ["AVISO_GRUPO"] = "", ["AVISO_PARA"] = ""
        };
        var limpeza59 = Rotina59(1, "LOG_LIMPEZA", "Limpeza do log passo a passo", "Apaga o log mais antigo que o parâmetro LOG_PASSO_DIAS_RETENCAO.", "DIARIA", "Diária às 03:10", "03:10");
        var resumo59 = Rotina59(2, "SAUDE_DIARIA", "Resumo diário do sistema", "Manda por e-mail (SAUDE_DIARIA_GRUPO) o resumo das últimas 24 horas.", "DIARIA", "Diária às 07:30", "07:30");
        resumo59["MANDA_EMAIL"] = true; resumo59["AVISO_PARAMETRO"] = "SAUDE_DIARIA_GRUPO"; resumo59["AVISO_GRUPO"] = "SISTEMA_AVISO"; resumo59["AVISO_PARA"] = "a@exemplo.com.br; b@exemplo.com.br";
        var previa59 = Rotina59(3, "COMUNICADO_PREVIA", "Prévia dos comunicados semanais", "Monta o comunicado da semana.", "SEMANAL", "Semanal (sex) às 09:00", "09:00");
        previa59["ATIVA"] = false; previa59["PROXIMA_EXECUCAO"] = null; previa59["MANDA_EMAIL"] = true;
        var backup59 = Rotina59(4, "BACKUP_CONFERIR", "Conferir o backup", "Avisa por e-mail (EMAIL_ADMIN_ALERTA) quando o backup atrasa.", "MINUTOS", "A cada 60 min", "00:00");
        backup59["ATRASADA"] = true; backup59["ULTIMO_RESULTADO"] = "ERRO"; backup59["ULTIMA_MENSAGEM"] = "Erro inventado <b>do teste</b>"; backup59["MANDA_EMAIL"] = true; backup59["AVISO_PARAMETRO"] = "EMAIL_ADMIN_ALERTA";
        var todas59 = new[] { limpeza59, resumo59, previa59, backup59 };

        await pagina.RouteAsync("**/api/menu", async rota =>
        {
            var resposta = await rota.FetchAsync();
            var no = System.Text.Json.Nodes.JsonNode.Parse(await resposta.TextAsync())!;
            var itens = no["dados"]!.AsArray();
            var modelo = itens.First(i => i!["CAMINHO"]?.GetValue<string>() == "sis/versoes.html")!.DeepClone();
            modelo["CHAVE"] = "ITEM_P52A"; modelo["NOME"] = "Rotinas automáticas"; modelo["CAMINHO"] = "sis/rotinas.html"; modelo["ACOES"] = "VER,ALTERAR,EXECUTAR"; modelo["CODIGO_CURTO"] = "SIS-0005";
            itens.Add(modelo);
            await rota.FulfillAsync(new() { Response = resposta, Body = no.ToJsonString() });
        });
        await pagina.RouteAsync("**/api/sis/rotinas", rota => rota.FulfillAsync(new() { ContentType = "application/json", Body = JsonSerializer.Serialize(new { sucesso = true, tipo = "OK", mensagem = "", dados = todas59 }) }));
        await pagina.RouteAsync("**/api/sis/rotinas/*", async rota =>
        {
            pedidos59.Add((rota.Request.Url, JsonDocument.Parse(rota.Request.PostData!).RootElement.Clone()));
            await rota.FulfillAsync(new() { ContentType = "application/json", Body = "{\"sucesso\":true,\"tipo\":\"OK\",\"mensagem\":\"Gravada no teste.\",\"dados\":{\"id\":1}}" });
        });
        await pagina.RouteAsync("**/api/sis/rotinas/*/executar", async rota =>
        {
            var x = todas59.First(r => rota.Request.Url.Contains("/" + r["CODIGO"] + "/"));
            x["SOLICITADA_POR"] = "teste"; x["PROXIMA_EXECUCAO"] = DateTime.Now.ToString("s");
            await rota.FulfillAsync(new() { ContentType = "application/json", Body = "{\"sucesso\":true,\"tipo\":\"OK\",\"mensagem\":\"Pedido registrado: a rotina roda em até 1 minuto.\",\"dados\":{\"id\":1}}" });
        });
        var consultas59 = new List<string>();
        await pagina.RouteAsync("**/api/sis/rotinas/execucoes*", async rota =>
        {
            var url = rota.Request.Url;
            consultas59.Add(url);
            var linhas = new[]
            {
                new { ID_EXECUCAO = 3, CODIGO = "SAUDE_DIARIA", NOME = "Resumo diário do sistema", ORIGEM = "MANUAL", SOLICITANTE = "celso", DT_INICIO = ontem59 + "T08:00:00", DURACAO_SEGUNDOS = 0, RESULTADO = "OK", MENSAGEM = "" },
                new { ID_EXECUCAO = 2, CODIGO = "BACKUP_CONFERIR", NOME = "Conferir o backup", ORIGEM = "AGENDA", SOLICITANTE = "", DT_INICIO = ontem59 + "T07:00:00", DURACAO_SEGUNDOS = 125, RESULTADO = "ERRO", MENSAGEM = "Erro inventado <b>do teste</b>" }
            }.Where(l => (!url.Contains("codigo=") || url.Contains("codigo=" + l.CODIGO)) && (!url.Contains("soErro=true") || l.RESULTADO == "ERRO"));
            await rota.FulfillAsync(new() { ContentType = "application/json", Body = JsonSerializer.Serialize(new { sucesso = true, tipo = "OK", mensagem = "", dados = linhas }) });
        });
        await pagina.RouteAsync("**/api/ajuda-geral/rotinas", rota => rota.FulfillAsync(new() { ContentType = "application/json", Body = "{\"sucesso\":true,\"tipo\":\"OK\",\"mensagem\":\"\",\"dados\":{\"titulo\":\"Rotinas automáticas\",\"html\":\"<p>Ajuda do teste</p>\"}}" }));
        await pagina.GotoAsync(endereco + "/sis/rotinas.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        ILocator Linha59(string codigo) => pagina.Locator("#linhas tr[data-codigo='" + codigo + "']");
        await Linha59("BACKUP_CONFERIR").WaitForAsync(new() { Timeout = 10000 });
        if (await pagina.Locator("#linhas tr").CountAsync() != 4) throw new Exception("faltam rotinas na lista");
        var tb59 = await Linha59("BACKUP_CONFERIR").InnerTextAsync();
        foreach (var t in new[] { "Atrasada", "Deu erro", "Erro inventado <b>do teste</b>", "Ninguém" }) if (!tb59.Contains(t)) throw new Exception("backup sem \"" + t + "\": " + tb59);
        var tr59 = await Linha59("SAUDE_DIARIA").InnerTextAsync();
        foreach (var t in new[] { "Ligada", "Diária às 07:30", "a@exemplo.com.br", "b@exemplo.com.br", "Grupo SISTEMA_AVISO", "nº 177" }) if (!tr59.Contains(t)) throw new Exception("resumo sem \"" + t + "\": " + tr59);
        if (await Linha59("SAUDE_DIARIA").Locator("a[href='/sis/grupos-email.html?grupo=SISTEMA_AVISO']").CountAsync() != 1) throw new Exception("o grupo nao abre a tela Grupos de e-mail (P53)");
        if (tr59.Contains("SAUDE_DIARIA_GRUPO")) throw new Exception("a descricao mostra a chave do parametro");
        var faixa59 = await pagina.Locator("#aviso-rotinas").InnerTextAsync();
        if (!faixa59.Contains("Passou da hora") || !faixa59.Contains("Deu erro") || !faixa59.Contains("ninguém recebe")) throw new Exception("faixa: " + faixa59);
        await Foto("visual_rotinas_lista");

        passo59 = "filtros";
        await pagina.Locator("#situacao").SelectOptionAsync("PROBLEMA");
        if (await pagina.Locator("#linhas tr").CountAsync() != 1) throw new Exception("filtro Com problema");
        await pagina.Locator("#situacao").SelectOptionAsync("DESLIGADA");
        if (await Linha59("COMUNICADO_PREVIA").CountAsync() != 1 || await pagina.Locator("#linhas tr").CountAsync() != 1) throw new Exception("filtro Desligadas");
        await pagina.Locator("#situacao").SelectOptionAsync("");
        await pagina.Locator("#so-email").CheckAsync();
        if (await pagina.Locator("#linhas tr").CountAsync() != 3) throw new Exception("filtro dos e-mails");
        await pagina.Locator("#so-email").UncheckAsync();

        async Task Confirmar59(string titulo, string botao)
        {
            await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent.startsWith(t); }", titulo, new() { Timeout = 10000 });
            await pagina.Locator("dialog.janela[open]").Last.Locator(".janela-botoes .botao-principal", new() { HasText = botao }).ClickAsync();
        }
        passo59 = "desligar e ligar pela lista";
        await Linha59("SAUDE_DIARIA").Locator("button", new() { HasText = "Desligar" }).ClickAsync();
        await Confirmar59("Desligar", "Desligar");
        await Confirmar59("Concluído", "OK");
        var p59 = pedidos59.Single();
        if (!p59.Url.EndsWith("/SAUDE_DIARIA") || p59.Corpo.GetProperty("ativa").GetBoolean() || p59.Corpo.GetProperty("horario").GetString() != "07:30" || p59.Corpo.GetProperty("tempoLimite").GetInt32() != 30) throw new Exception("pedido de desligar: " + p59.Corpo);
        await Linha59("COMUNICADO_PREVIA").Locator("button", new() { HasTextRegex = new("^Ligar$") }).ClickAsync();
        await Confirmar59("Ligar", "Ligar");
        await Confirmar59("Concluído", "OK");
        if (pedidos59.Count != 2 || !pedidos59[1].Corpo.GetProperty("ativa").GetBoolean() || pedidos59[1].Corpo.GetProperty("diasSemana").GetString() != "6") throw new Exception("pedido de ligar: " + pedidos59[^1].Corpo);

        passo59 = "mudar a agenda";
        await Linha59("LOG_LIMPEZA").Locator("button", new() { HasText = "Alterar" }).ClickAsync();
        var j59 = pagina.Locator("#janela-rotina[open]");
        await j59.WaitForAsync(new() { Timeout = 10000 });
        if (await j59.Locator("#ro-dias").IsVisibleAsync() || await j59.Locator("#ro-intervalo").IsVisibleAsync() || !await j59.Locator("#ro-horario").IsVisibleAsync()) throw new Exception("campos da diaria");
        await j59.Locator("#ro-frequencia").SelectOptionAsync("SEMANAL");
        await j59.Locator("#ro-horario").FillAsync("04:20");
        await j59.Locator("#ro-gravar").ClickAsync();
        await pagina.Locator("dialog.janela[open]", new() { HasText = "Escolha ao menos um dia da semana." }).Last.Locator(".janela-botoes .botao").First.ClickAsync();
        await j59.Locator("#ro-dias label", new() { HasText = "seg" }).ClickAsync();
        await j59.Locator("#ro-dias label", new() { HasText = "qui" }).ClickAsync();
        await Foto("visual_rotinas_janela");
        if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-rotina'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado");
        await j59.Locator("#ro-gravar").ClickAsync();
        await Confirmar59("Gravar?", "Gravar");
        await Confirmar59("Concluído", "OK");
        await j59.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
        var a59 = pedidos59[^1].Corpo;
        if (pedidos59.Count != 3 || a59.GetProperty("frequencia").GetString() != "SEMANAL" || a59.GetProperty("diasSemana").GetString() != "2,5" || a59.GetProperty("horario").GetString() != "04:20" || !a59.GetProperty("ativa").GetBoolean()) throw new Exception("pedido da agenda: " + a59);

        passo59 = "executar agora, que da certo";
        await Linha59("SAUDE_DIARIA").Locator("button", new() { HasText = "Executar agora" }).ClickAsync();
        var perg59 = await pagina.Locator("dialog.janela[open]").Last.InnerTextAsync();
        if (!perg59.Contains("a@exemplo.com.br; b@exemplo.com.br") || !perg59.Contains("segue na agenda")) throw new Exception("pergunta: " + perg59);
        await Confirmar59("Executar", "Executar agora");
        await Linha59("SAUDE_DIARIA").Locator("div", new() { HasText = "Pedida por teste" }).First.WaitForAsync(new() { Timeout = 10000 });
        if (!await Linha59("SAUDE_DIARIA").Locator("button", new() { HasText = "Executar agora" }).IsDisabledAsync()) throw new Exception("da para pedir duas vezes");
        await Foto("visual_rotinas_pedida");
        resumo59["EM_EXECUCAO"] = true;
        await Linha59("SAUDE_DIARIA").Locator(".situacao", new() { HasText = "Rodando agora" }).WaitForAsync(new() { Timeout = 10000 });
        resumo59["EM_EXECUCAO"] = false; resumo59["SOLICITADA_POR"] = ""; resumo59["ULTIMA_EXECUCAO"] = DateTime.Now.ToString("s");
        await pagina.GetByText("rodou e deu certo").WaitForAsync(new() { Timeout = 10000 });
        if (await Linha59("SAUDE_DIARIA").Locator("button", new() { HasText = "Executar agora" }).IsDisabledAsync()) throw new Exception("o botao nao voltou");

        passo59 = "executar agora, que da erro, em rotina desligada";
        previa59["ATIVA"] = false;
        await Linha59("COMUNICADO_PREVIA").Locator("button", new() { HasText = "Executar agora" }).ClickAsync();
        if (!(await pagina.Locator("dialog.janela[open]").Last.InnerTextAsync()).Contains("continua desligada")) throw new Exception("nao diz que continua desligada");
        await Confirmar59("Executar", "Executar agora");
        await Linha59("COMUNICADO_PREVIA").Locator("div", new() { HasText = "Pedida por teste" }).First.WaitForAsync(new() { Timeout = 10000 });
        previa59["SOLICITADA_POR"] = ""; previa59["PROXIMA_EXECUCAO"] = null; previa59["ULTIMA_EXECUCAO"] = DateTime.Now.ToString("s"); previa59["ULTIMO_RESULTADO"] = "ERRO"; previa59["ULTIMA_MENSAGEM"] = "Falhou no teste";
        var falha59 = pagina.Locator("dialog.janela[open]", new() { HasText = "rodou, mas deu erro" }).Last;
        await falha59.WaitForAsync(new() { Timeout = 10000 });
        if (!(await falha59.InnerTextAsync()).Contains("Falhou no teste")) throw new Exception("sem o motivo do erro");
        await falha59.Locator(".janela-botoes .botao").First.ClickAsync();

        passo59 = "historico das execucoes";
        await pagina.Locator("#botao-execucoes").ClickAsync();
        var e59 = pagina.Locator("#janela-execucoes[open]");
        await e59.Locator("#ex-linhas tr", new() { HasText = "Pedida por celso" }).WaitForAsync(new() { Timeout = 10000 });
        var te59 = await e59.InnerTextAsync();
        foreach (var t in new[] { "Resumo diário do sistema", "Conferir o backup", "Pela agenda", "menos de 1 s", "2 min 05 s", "Deu certo", "Deu erro", "Erro inventado <b>do teste</b>", "2 execuções" }) if (!te59.Contains(t)) throw new Exception("historico sem \"" + t + "\": " + te59);
        await Foto("visual_rotinas_execucoes");
        await e59.Locator("#ex-erro").CheckAsync();
        await e59.Locator("#ex-contagem", new() { HasText = "1 execução" }).WaitForAsync(new() { Timeout = 10000 });
        await e59.Locator("#ex-rotina").SelectOptionAsync("LOG_LIMPEZA");
        await e59.Locator("#ex-linhas", new() { HasText = "Nenhuma execução com erro." }).WaitForAsync(new() { Timeout = 10000 });
        if (!consultas59[^1].Contains("codigo=LOG_LIMPEZA") || !consultas59[^1].Contains("soErro=true") || !consultas59[^1].Contains("max=200")) throw new Exception("consulta: " + consultas59[^1]);
        await pagina.Keyboard.PressAsync("Escape");
        await e59.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });

        passo59 = "ajuda, tema escuro e celular";
        await pagina.Locator("#botao-ajuda").ClickAsync();
        await pagina.Locator("#ajuda", new() { HasText = "Ajuda do teste" }).WaitForAsync(new() { Timeout = 10000 });
        await pagina.Locator("#botao-ajuda").ClickAsync();
        await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
        await Foto("visual_rotinas_escuro");
        foreach (var (l59, a) in new[] { (1280, 720), (390, 800) })
        {
            await pagina.SetViewportSizeAsync(l59, a);
            if (await pagina.EvaluateAsync<bool>("() => document.documentElement.scrollWidth > document.documentElement.clientWidth + 1")) throw new Exception("a pagina rola para o lado em " + l59);
        }
        await Linha59("COMUNICADO_PREVIA").Locator("button", new() { HasText = "Alterar" }).ClickAsync();
        await j59.WaitForAsync(new() { Timeout = 10000 });
        await Foto("visual_rotinas_celular");
        if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-rotina'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado no celular");
        await pagina.Keyboard.PressAsync("Escape");
        await j59.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
        await Linha59("BACKUP_CONFERIR").Locator("button", new() { HasText = "Execuções" }).ClickAsync();
        await e59.Locator("#ex-linhas tr", new() { HasText = "Deu erro" }).WaitForAsync(new() { Timeout = 10000 });
        if (await e59.Locator("#ex-rotina").InputValueAsync() != "BACKUP_CONFERIR") throw new Exception("o historico nao abriu na rotina da linha");
        await Foto("visual_rotinas_execucoes_celular");
        if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-execucoes'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("o historico rola para o lado no celular");
        await pagina.Keyboard.PressAsync("Escape");
        await e59.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "rotinas automaticas (P52a e P52b): nivel 1 recusado; lista, filtros, ligar, desligar, agenda, executar agora e execucoes (com dados inventados)");
    }
    catch (Exception erro)
    {
        await Foto("falha_rotinas");
        Linha(false, "rotinas automaticas P52a/P52b (passo: " + passo59 + ")", erro.Message.Split('\n')[0]);
    }
    try
    {
        foreach (var u in new[] { "**/api/menu", "**/api/sis/rotinas", "**/api/sis/rotinas/*", "**/api/sis/rotinas/*/executar", "**/api/sis/rotinas/execucoes*", "**/api/ajuda-geral/rotinas" }) await pagina.UnrouteAsync(u);
        await pagina.SetViewportSizeAsync(1366, 900);
        await pagina.GotoAsync("about:blank");
        await pagina.GotoAsync(endereco + "/");
    }
    catch { }
}

// ---------------------------------------------------------------- 60) Grupos de e-mail (P53, 24/12/2026)
// O nível 1 usa a tela de verdade. Grava só no grupo TESTE_AUTOMATICO (desativado, só LOCAL); os outros grupos não mudam.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo60 = "abrir a tela";
    try
    {
        await pagina.GotoAsync(endereco + "/sis/grupos-email.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        ILocator Linha60(string codigo) => pagina.Locator("#linhas tr[data-codigo='" + codigo + "']");
        await Linha60("SISTEMA_AVISO").WaitForAsync(new() { Timeout = 10000 });
        var antes60 = (await Api("/api/sis/grupos-email")).GetProperty("dados").EnumerateArray().Where(g => g.GetProperty("CODIGO").GetString() != "TESTE_AUTOMATICO").Select(g => g.GetProperty("CODIGO").GetString() + "|" + g.GetProperty("ATIVO").GetBoolean() + "|" + g.GetProperty("DESTINATARIOS").GetString()).ToList();
        var aviso60 = await Linha60("SISTEMA_AVISO").InnerTextAsync();
        if (!aviso60.Contains("@") || !aviso60.Contains("Resumo diário")) throw new Exception("grupo de avisos: " + aviso60);
        await Foto("visual_rotinas_grupos_lista");

        async Task Confirmar60(string titulo, string botao, params string[] textos)
        {
            await pagina.WaitForFunctionAsync("(t) => { const d = [...document.querySelectorAll('dialog.janela[open]')].pop(); const h = d && d.querySelector('h2'); return h && h.textContent.startsWith(t); }", titulo, new() { Timeout = 10000 });
            var d = pagina.Locator("dialog.janela[open]").Last;
            var texto = await d.InnerTextAsync();
            foreach (var t in textos) if (!texto.Contains(t)) throw new Exception("pergunta sem \"" + t + "\": " + texto);
            await d.Locator(".janela-botoes .botao-principal", new() { HasText = botao }).ClickAsync();
        }
        async Task Aviso60(string texto)
        {
            var d = pagina.Locator("dialog.janela[open]", new() { HasText = texto }).Last;
            await d.WaitForAsync(new() { Timeout = 10000 });
            await d.Locator(".janela-botoes .botao").First.ClickAsync();
        }
        var j60 = pagina.Locator("#janela-grupo[open]");

        passo60 = "preparar o grupo de teste";
        if (await Linha60("TESTE_AUTOMATICO").CountAsync() == 0)
        {
            await pagina.Locator("#botao-incluir").ClickAsync();
            await j60.Locator("#ge-nome").FillAsync("Teste automático");
            await j60.Locator("#ge-codigo").FillAsync("teste_automatico");
            await j60.Locator("#ge-descricao").FillAsync("Usado só pelos testes das telas.");
            await j60.Locator("#ge-gravar").ClickAsync();
            await Aviso60("Informe ao menos um endereço.");
        }
        else
        {
            await Linha60("TESTE_AUTOMATICO").Locator("button").ClickAsync();
            if (!await j60.Locator("#ge-codigo").IsDisabledAsync()) throw new Exception("o codigo pode ser mudado");
        }
        await j60.Locator("#ge-ativo").SelectOptionAsync("N");
        await j60.Locator("#ge-emails").FillAsync("um@exemplo.com.br\ndois@exemplo.com.br");
        await j60.Locator("#ge-gravar").ClickAsync();
        await Confirmar60("Gravar?", "Gravar");
        await Confirmar60("Concluído", "OK", "2 destinatário(s)");
        await j60.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });

        passo60 = "trocar os enderecos";
        // espera a lista atualizar: reabrir antes disso mostrava os endereços antigos (24/12/2026)
        await Linha60("TESTE_AUTOMATICO").Locator("div", new() { HasText = "dois@exemplo.com.br" }).First.WaitForAsync(new() { Timeout = 10000 });
        await Linha60("TESTE_AUTOMATICO").Locator("button").ClickAsync();
        await j60.Locator("#ge-emails").FillAsync("um@exemplo.com.br\ntres exemplo");
        await j60.Locator("#ge-gravar").ClickAsync();
        await Aviso60("Confira este endereço: tres exemplo");
        await j60.Locator("#ge-emails").FillAsync("UM@exemplo.com.br; tres@exemplo.com.br, tres@exemplo.com.br");
        await Foto("visual_rotinas_grupos_janela");
        await j60.Locator("#ge-gravar").ClickAsync();
        await Confirmar60("Gravar?", "Gravar", "Passam a receber: tres@exemplo.com.br.", "Deixam de receber: dois@exemplo.com.br.");
        await Confirmar60("Concluído", "OK");
        await j60.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
        await Linha60("TESTE_AUTOMATICO").Locator("div", new() { HasText = "tres@exemplo.com.br" }).First.WaitForAsync(new() { Timeout = 10000 });
        if ((await Linha60("TESTE_AUTOMATICO").InnerTextAsync()).Contains("dois@")) throw new Exception("o endereco retirado continua na lista");

        passo60 = "ativo nao fica sem endereco, e descartar";
        await Linha60("TESTE_AUTOMATICO").Locator("button").ClickAsync();
        await j60.Locator("#ge-ativo").SelectOptionAsync("S");
        await j60.Locator("#ge-emails").FillAsync("");
        await j60.Locator("#ge-gravar").ClickAsync();
        await Aviso60("Deixe ao menos um endereço");
        await pagina.Keyboard.PressAsync("Escape");
        await Confirmar60("Descartar", "Descartar");
        await j60.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });

        passo60 = "historico com os enderecos";
        await Linha60("TESTE_AUTOMATICO").Locator("button").ClickAsync();
        await j60.Locator("#ge-historico summary").ClickAsync();
        await j60.Locator("#ge-historico td", new() { HasText = "dois@exemplo.com.br" }).First.WaitForAsync(new() { Timeout = 10000 });
        await Foto("visual_rotinas_grupos_historico");
        await pagina.Keyboard.PressAsync("Escape");
        await j60.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });

        passo60 = "filtros";
        await pagina.Locator("#busca").FillAsync("tres@exemplo");
        await pagina.WaitForFunctionAsync("() => document.querySelectorAll('#linhas tr').length === 1", null, new() { Timeout = 5000 });
        await pagina.Locator("#situacao").SelectOptionAsync("S");
        if (!(await pagina.Locator("#linhas").InnerTextAsync()).Contains("Nenhum grupo com esses filtros")) throw new Exception("filtro da situacao");

        passo60 = "abrir pelo endereco, ajuda, tema escuro e celular";
        await pagina.GotoAsync(endereco + "/sis/grupos-email.html?grupo=SISTEMA_AVISO", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await j60.WaitForAsync(new() { Timeout = 10000 });
        if (await j60.Locator("#ge-codigo").InputValueAsync() != "SISTEMA_AVISO") throw new Exception("abriu outro grupo");
        var uso60 = await j60.Locator("#ge-uso").InnerTextAsync();
        if (!uso60.Contains("nº ") || uso60.Contains("_GRUPO")) throw new Exception("numeros dos parametros: " + uso60);
        await Foto("visual_rotinas_grupos_aviso");
        await pagina.Keyboard.PressAsync("Escape");
        await j60.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 10000 });
        await pagina.Locator("#botao-ajuda").ClickAsync();
        await pagina.Locator("#ajuda", new() { HasText = "Parar os e-mails de um grupo" }).WaitForAsync(new() { Timeout = 10000 });
        await pagina.Locator("#botao-ajuda").ClickAsync();
        await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
        await Foto("visual_rotinas_grupos_escuro");
        foreach (var (l60, a) in new[] { (1280, 720), (390, 800) })
        {
            await pagina.SetViewportSizeAsync(l60, a);
            if (await pagina.EvaluateAsync<bool>("() => document.documentElement.scrollWidth > document.documentElement.clientWidth + 1")) throw new Exception("a pagina rola para o lado em " + l60);
        }
        await Linha60("SISTEMA_AVISO").Locator("button").ClickAsync();
        await j60.WaitForAsync(new() { Timeout = 10000 });
        await Foto("visual_rotinas_grupos_celular");
        if (await pagina.EvaluateAsync<bool>("() => { const d = document.getElementById('janela-grupo'); return d.scrollWidth > d.clientWidth + 1; }")) throw new Exception("a janela rola para o lado no celular");
        await pagina.Keyboard.PressAsync("Escape");
        var depois60 = (await Api("/api/sis/grupos-email")).GetProperty("dados").EnumerateArray().Where(g => g.GetProperty("CODIGO").GetString() != "TESTE_AUTOMATICO").Select(g => g.GetProperty("CODIGO").GetString() + "|" + g.GetProperty("ATIVO").GetBoolean() + "|" + g.GetProperty("DESTINATARIOS").GetString()).ToList();
        if (!antes60.SequenceEqual(depois60)) throw new Exception("um grupo de verdade mudou");
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "grupos de e-mail (P53): lista, incluir ou alterar, recusas, historico, filtros, abrir pelo endereco");
    }
    catch (Exception erro)
    {
        await Foto("falha_rotinas_grupos");
        Linha(false, "grupos de e-mail P53 (passo: " + passo60 + ")", erro.Message.Split('\n')[0]);
    }
    try { await pagina.SetViewportSizeAsync(1366, 900); await pagina.GotoAsync(endereco + "/"); } catch { }
}

UltimaSecao:
// ---------------------------------------------------------------- Empreendimentos (I3a, 25/12/2026)
// Obra "Obra Teste telas" (centro TST-IMOB, criados na primeira vez, só no LOCAL): dados, aviso do registro da incorporação,
// prazo com a carência, blocos, conferência, logomarca, lista e telas menores. A obra termina em preparação e sem blocos.
{
    var passo63 = "preparar o centro e a obra";
    try
    {
        errosJs.Clear(); errosApi.Clear();
        async Task Janela63(string titulo, string botao, string trecho = "")
        {
            var d = pagina.Locator("dialog.janela[open]", new() { HasText = titulo }).Last;
            await d.WaitForAsync(new() { Timeout = 10000 });
            if (trecho.Length > 0 && !(await d.InnerTextAsync()).Contains(trecho)) throw new Exception("janela " + titulo + " sem: " + trecho + " -> " + await d.InnerTextAsync());
            await d.GetByRole(AriaRole.Button, new() { Name = botao, Exact = true }).ClickAsync();
        }
        async Task Aba63(string aba) => await pagina.Locator("#aba-" + aba).ClickAsync();
        async Task Gravar63() { await pagina.Locator("#botao-gravar").ClickAsync(); await Janela63("Gravar?", "Gravar"); }
        async Task Concluido63() { await Janela63("Concluído", "OK"); await pagina.WaitForTimeoutAsync(500); await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle); }
        async Task<JsonElement> Post63(string u, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([u, c]) => (await fetch(u, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: c })).json()", new[] { u, JsonSerializer.Serialize(corpo) });
        int Achar63(JsonElement lista, string coluna, string valor, string id) => lista.GetProperty("dados").EnumerateArray().Where(x => x.GetProperty(coluna).GetString() == valor).Select(x => x.GetProperty(id).GetInt32()).FirstOrDefault();

        if (Achar63(await Api("/api/cad/centros-custo"), "CODIGO", "TST-IMOB", "ID_CENTRO_CUSTO") == 0)
        {
            var emp = Achar63(await Api("/api/cad/centros-custo"), "CODIGO", "67", "ID_EMPRESA");
            var novo = await Post63("/api/cad/centros-custo", new { idEmpresa = emp, codigo = "TST-IMOB", descricao = "Obra Teste telas", tipo = "OBRA", contabil = false });
            if (!novo.GetProperty("sucesso").GetBoolean()) throw new Exception("centro de teste: " + novo.GetRawText());
        }
        var id63 = Achar63(await Api("/api/imob/empreendimentos"), "CENTRO_CODIGO", "TST-IMOB", "ID_EMPREENDIMENTO");

        passo63 = "ficha nova: centro obrigatorio e escolha so de obras";
        await pagina.GotoAsync(endereco + "/imob/empreendimento.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#nome").FillAsync("x");
        await pagina.Locator("#botao-gravar").ClickAsync();
        await Janela63("Atenção", "OK", "Escolha o centro de custo");
        var naoObra = await Api("/api/cad/seletor/CENTRO?filtro=OBRA");
        if (naoObra.GetProperty("dados").EnumerateArray().Any(x => x.GetProperty("DESCRICAO").GetString()!.Contains("Escritório"))) throw new Exception("a escolha trouxe centro que nao e obra");
        if (id63 == 0)
        {
            passo63 = "incluir a obra pela tela";
            await pagina.Locator("#nome").FillAsync("");
            await pagina.Locator("#seletor-centro input").ClickAsync();
            await pagina.Locator("#seletor-centro input").PressSequentiallyAsync("TST-IMOB");
            var opcao = pagina.Locator("#seletor-centro li.seletor-opcao", new() { HasText = "TST-IMOB" });
            await opcao.First.WaitForAsync(new() { Timeout = 10000 });
            await opcao.First.ClickAsync();
            if ((await pagina.Locator("#nome").InputValueAsync()) != "Obra Teste telas") throw new Exception("o nome nao veio do centro");
            if (!(await pagina.Locator("#empresa-obra").InnerTextAsync()).Contains("Orion")) throw new Exception("a empresa do centro nao apareceu");
            await Gravar63();
            await Concluido63();
            id63 = int.Parse(System.Text.RegularExpressions.Regex.Match(pagina.Url, "id=(\\d+)").Groups[1].Value);
        }
        var ficha63 = endereco + "/imob/empreendimento.html?id=" + id63;
        async Task Abrir63(string aba = "") => await pagina.GotoAsync("about:blank").ContinueWith(_ => pagina.GotoAsync(ficha63 + aba, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 })).Unwrap();
        async Task<JsonElement> Obra63() => (await Api("/api/imob/empreendimentos/" + id63)).GetProperty("dados");

        passo63 = "gravar os dados, com numeros, datas e carencia";
        await Abrir63();
        await pagina.Locator("#situacao").SelectOptionAsync("PREPARACAO");
        await pagina.Locator("#tipo").SelectOptionAsync("COMERCIAL");
        await pagina.Locator("#qtdUnidadesPrevista").FillAsync("36");
        await pagina.Locator("#areaTerreno").FillAsync("1.250,5075");
        await Aba63("prazos");
        await pagina.Locator("#registroIncorporacao").FillAsync("");
        await pagina.Locator("#dtInicio").FillAsync("2024-05-01");
        await pagina.Locator("#dtEntregaPrevista").FillAsync("2027-05-01");
        await pagina.Locator("#carenciaDias").FillAsync("180");
        if ((await pagina.Locator("#limite-entrega").InnerTextAsync()) != "28/10/2027") throw new Exception("limite com a carencia: " + await pagina.Locator("#limite-entrega").InnerTextAsync());
        await Aba63("contrato");
        await pagina.Locator("#idIndiceObra").SelectOptionAsync(new SelectOptionValue { Label = "INCC-M" });
        await pagina.Locator("#idIndiceApos").SelectOptionAsync(new SelectOptionValue { Label = "IGP-M" });
        await pagina.Locator("#comissaoPerc").FillAsync("4,5");
        await Gravar63();
        await Concluido63();
        if (!pagina.Url.EndsWith("#contrato")) throw new Exception("depois de gravar nao voltou na mesma aba: " + pagina.Url);
        var o63 = await Obra63();
        var lido63 = string.Join("|", o63.GetProperty("QTD_UNIDADES_PREVISTA"), o63.GetProperty("AREA_TERRENO").GetDecimal().ToString(System.Globalization.CultureInfo.InvariantCulture), o63.GetProperty("CARENCIA_DIAS"), o63.GetProperty("COMISSAO_PERC").GetDecimal().ToString("0.00", System.Globalization.CultureInfo.InvariantCulture), o63.GetProperty("INDICE_OBRA_CODIGO"), o63.GetProperty("INDICE_APOS_CODIGO"), o63.GetProperty("DT_ENTREGA_PREVISTA").GetString()![..10]);
        if (lido63 != "36|1250.5075|180|4.50|INCC-M|IGP-M|2027-05-01") throw new Exception("gravado diferente: " + lido63);
        if ((await pagina.Locator("#areaTerreno").InputValueAsync()) != "1.250,5075") throw new Exception("area na ficha: " + await pagina.Locator("#areaTerreno").InputValueAsync());

        passo63 = "numero e data errados";
        await pagina.Locator("#comissaoPerc").FillAsync("abc");
        await Aba63("obra");
        await pagina.Locator("#botao-gravar").ClickAsync();
        await Janela63("Atenção", "OK", "número inválido");
        if (!await pagina.Locator("#comissaoPerc").IsVisibleAsync()) throw new Exception("nao abriu a aba do campo errado");
        await pagina.Locator("#comissaoPerc").FillAsync("4,50");
        await Aba63("prazos");
        await pagina.Locator("#dtEntregaPrevista").FillAsync("2020-01-01");
        await Gravar63();
        await Janela63("Atenção", "OK", "não pode ser antes do início");

        passo63 = "a venda sem registro: voltar nao grava";
        await Abrir63();
        await pagina.Locator("#situacao").SelectOptionAsync("A_VENDA");
        await Gravar63();
        await Janela63("Confira antes de gravar", "Voltar e corrigir", "registro da incorporação");
        if (!await pagina.Locator("#registroIncorporacao").IsVisibleAsync()) throw new Exception("voltar nao levou ao campo do registro");
        if ((await Obra63()).GetProperty("SITUACAO").GetString() != "PREPARACAO") throw new Exception("voltar gravou");
        passo63 = "a venda sem registro: ciente grava";
        await Gravar63();
        var avisos63 = pagina.Locator("dialog.janela-avisos[open]");
        await avisos63.WaitForAsync(new() { Timeout = 10000 });
        await avisos63.Locator("input[type=checkbox]").First.CheckAsync();
        await Foto("imoveis_aviso");
        await Janela63("Confira antes de gravar", "Gravar mesmo assim");
        await Concluido63();
        if ((await Obra63()).GetProperty("SITUACAO").GetString() != "A_VENDA") throw new Exception("ciente nao gravou");

        passo63 = "conferencia";
        await Aba63("conferencia");
        var conf63 = await pagina.Locator("#lista-conferencia").InnerTextAsync();
        if (!conf63.Contains("36 unidades") || !conf63.Contains("registro da incorporação")) throw new Exception("conferencia: " + conf63);
        await Foto("imoveis_conferencia");

        passo63 = "blocos: incluir, repetir, alterar, desativar e excluir";
        var torre63 = "Torre " + DateTime.Now.ToString("HHmmss");
        async Task Bloco63(string nome, string ordem) { await pagina.Locator("#bloco-nome").FillAsync(nome); await pagina.Locator("#bloco-ordem").FillAsync(ordem); await pagina.Locator("#janela-bloco .botao-principal").ClickAsync(); await Janela63("Gravar?", "Gravar"); }
        await Aba63("blocos");
        await pagina.Locator("#incluir-bloco").ClickAsync();
        await Bloco63(torre63, "1");
        await Concluido63();
        await pagina.Locator("#incluir-bloco").ClickAsync();
        await Bloco63(torre63, "2");
        await Janela63("Atenção", "OK", "Já existe um bloco");
        await pagina.Locator("#janela-bloco").GetByRole(AriaRole.Button, new() { Name = "Cancelar", Exact = true }).ClickAsync();
        var linha63 = pagina.Locator("#linhas-blocos tr", new() { HasText = torre63 });
        await linha63.GetByText("Alterar", new() { Exact = true }).ClickAsync();
        await Bloco63(torre63 + " B", "3");
        await Concluido63();
        await Foto("imoveis_blocos");
        await linha63.GetByText("Desativar", new() { Exact = true }).ClickAsync();
        await Janela63("Desativar bloco?", "Desativar");
        await Concluido63();
        if (!(await linha63.InnerTextAsync()).Contains("Desativado")) throw new Exception("o bloco nao ficou desativado");
        await linha63.GetByText("Excluir", new() { Exact = true }).ClickAsync();
        await Janela63("Excluir bloco?", "Excluir");
        await Concluido63();
        if (await linha63.CountAsync() != 0) throw new Exception("o bloco excluido continua na lista");

        passo63 = "logomarca pelo anexo";
        await Aba63("anexos");
        await pagina.Locator("#anexos button", new() { HasText = "+ Anexar arquivo" }).ClickAsync();
        var janelaAnexo63 = pagina.Locator("dialog.janela[open]");
        await janelaAnexo63.Locator("select").WaitForAsync(new() { Timeout = 10000 });
        await janelaAnexo63.Locator("select").SelectOptionAsync("LOGOMARCA");
        var arquivo63 = "logo-teste-" + DateTime.Now.ToString("HHmmss") + ".png";
        var logo63 = Path.GetFullPath(Path.Combine(config.GetProperty("pastaSaida").GetString()!, "..", "..", "..", "docs", "identidade", "logo_horizontal.png"));
        await janelaAnexo63.Locator("input[type=file]").SetInputFilesAsync(new FilePayload { Name = arquivo63, MimeType = "image/png", Buffer = File.ReadAllBytes(logo63).Concat(Guid.NewGuid().ToByteArray()).ToArray() });
        await janelaAnexo63.Locator(".botao-principal").ClickAsync();
        await Concluido63();
        await Aba63("obra");
        await pagina.WaitForFunctionAsync("() => { const i = document.getElementById('logomarca-imagem'); return !document.getElementById('logomarca').hidden && i.complete && i.naturalWidth > 0; }", null, new() { Timeout = 10000 });
        await Foto("imoveis_ficha");

        passo63 = "lista";
        await pagina.GotoAsync(endereco + "/imob/empreendimentos.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#busca").FillAsync("obra teste tel");
        var linhaObra63 = pagina.Locator("#linhas tr", new() { HasText = "Obra Teste telas" });
        await linhaObra63.WaitForAsync(new() { Timeout = 10000 });
        var texto63 = await linhaObra63.InnerTextAsync();
        if (!texto63.Contains("À venda") || !texto63.Contains("01/05/2027")) throw new Exception("linha da lista: " + texto63);
        await pagina.Locator("#situacao").SelectOptionAsync("ENCERRADO");
        if (await linhaObra63.CountAsync() != 0) throw new Exception("o filtro de situacao nao filtrou");
        await pagina.Locator("#situacao").SelectOptionAsync("A_VENDA");
        await Foto("imoveis_lista");

        passo63 = "larguras e tema escuro";
        foreach (var (largura, altura, nome) in new[] { (1280, 720, "1280"), (390, 844, "celular") })
            foreach (var tela63 in new[] { "/imob/empreendimentos.html", "/imob/empreendimento.html?id=" + id63 })
            {
                await pagina.SetViewportSizeAsync(largura, altura);
                await pagina.GotoAsync(endereco + tela63, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
                var sobra = await pagina.EvaluateAsync<int>("() => document.documentElement.scrollWidth - document.documentElement.clientWidth");
                if (sobra > 1) throw new Exception(tela63 + " rola para o lado " + sobra + " px em " + nome);
                await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
                await Foto("imoveis_" + (tela63.Contains("?") ? "ficha_" : "lista_") + nome + "_escuro");
            }
        await pagina.SetViewportSizeAsync(1366, 900);

        passo63 = "arrumar: tirar a logomarca e voltar para preparacao";
        await Abrir63("#anexos");
        await pagina.Locator("#anexos tr", new() { HasText = arquivo63 }).Locator("button", new() { HasText = "Excluir" }).ClickAsync();
        await pagina.Locator("dialog.janela[open] input").FillAsync("teste automatico das telas");
        await pagina.Locator("dialog.janela[open] .botao-principal").ClickAsync();
        await Concluido63();
        await Aba63("obra");
        if (await pagina.Locator("#logomarca").IsVisibleAsync()) throw new Exception("a logomarca excluida continua na ficha");
        await pagina.Locator("#situacao").SelectOptionAsync("PREPARACAO");
        await Gravar63();
        await Concluido63();

        passo63 = "historico";
        await Aba63("historico");
        await pagina.WaitForTimeoutAsync(800);
        if (!(await pagina.Locator("#historico").InnerTextAsync()).Contains("SITUA", StringComparison.OrdinalIgnoreCase)) throw new Exception("historico sem a mudanca da situacao: " + (await pagina.Locator("#historico").InnerTextAsync())[..Math.Min(200, (await pagina.Locator("#historico").InnerTextAsync()).Length)]);
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "empreendimentos (I3a): ficha, aviso do registro, blocos, conferencia, logomarca, lista e larguras");
    }
    catch (Exception erro)
    {
        await Foto("falha_imoveis");
        await pagina.SetViewportSizeAsync(1366, 900);
        Linha(false, "empreendimentos I3a (passo: " + passo63 + ")", erro.Message.Split('\n')[0]);
    }
}
// ---------------------------------------------------------------- Unidades e vagas (I3b, 26/12/2026)
// Na "Obra Teste telas" (da secao da I3a): inclui unidades e vagas com numeros da hora, para nao repetir os da lixeira; ficha, areas,
// vagas, situacao com motivo, motivo da vendida, lista, filtros e larguras. No fim tudo vai para a lixeira.
{
    var passo64 = "obra e numeros do teste";
    try
    {
        errosJs.Clear(); errosApi.Clear();
        async Task Janela64(string titulo, string botao, string trecho = "")
        {
            var d = pagina.Locator("dialog.janela[open]", new() { HasText = titulo }).Last;
            await d.WaitForAsync(new() { Timeout = 10000 });
            if (trecho.Length > 0 && !(await d.InnerTextAsync()).Contains(trecho)) throw new Exception("janela " + titulo + " sem: " + trecho + " -> " + await d.InnerTextAsync());
            await d.GetByRole(AriaRole.Button, new() { Name = botao, Exact = true }).ClickAsync();
        }
        async Task Aba64(string aba) => await pagina.Locator("#aba-" + aba).ClickAsync();
        async Task Assentar64() { await pagina.WaitForTimeoutAsync(500); await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle); }
        async Task Concluido64(string trecho = "") { await Janela64("Concluído", "OK", trecho); await Assentar64(); }
        async Task Gravar64() { await pagina.Locator("#botao-gravar").ClickAsync(); await Janela64("Gravar?", "Gravar"); }
        async Task Abrir64(string u) { await pagina.GotoAsync("about:blank"); await pagina.GotoAsync(endereco + u, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 }); }
        async Task<JsonElement> Post64(string u, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([u, c]) => (await fetch(u, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: c })).json()", new[] { u, JsonSerializer.Serialize(corpo) });
        List<JsonElement> Lista64(JsonElement r) => r.GetProperty("dados").EnumerateArray().ToList();
        var br64 = System.Globalization.CultureInfo.InvariantCulture;

        await Abrir64("/imob/unidades.html");
        var obra64 = Lista64(await Api("/api/imob/empreendimentos")).Where(x => x.GetProperty("CENTRO_CODIGO").GetString() == "TST-IMOB").Select(x => x.GetProperty("ID_EMPREENDIMENTO").GetInt32()).First();
        var n64 = DateTime.Now.Hour * 10000 + DateTime.Now.Minute * 100 + DateTime.Now.Second + 100000; // 6 algarismos
        var v64 = 10000 + (int)(DateTime.Now.TimeOfDay.TotalSeconds);                                    // ate 96399
        async Task Limpar64()
        {
            foreach (var v in Lista64(await Api("/api/imob/vagas?idEmpreendimento=" + obra64)))
            {
                if (v.GetProperty("ID_UNIDADE").ValueKind == JsonValueKind.Number)
                    await Post64("/api/imob/vagas", new { idVaga = v.GetProperty("ID_VAGA").GetInt32(), idEmpreendimento = obra64, numero = v.GetProperty("NUMERO").GetString(), motivo = "limpeza do teste" });
                await Post64("/api/sis/lixeira/excluir", new { item = "IMOB_UNIDADE", tabela = "IMOB.Vaga", idRegistro = v.GetProperty("ID_VAGA").GetInt32(), motivo = "limpeza do teste" });
            }
            foreach (var u in Lista64(await Api("/api/imob/unidades?somenteAtivos=true&idEmpreendimento=" + obra64)))
            {
                var id = u.GetProperty("ID_UNIDADE").GetInt32();
                if (u.GetProperty("SITUACAO").GetString() != "DISPONIVEL") await Post64("/api/imob/unidades/" + id + "/situacao", new { situacao = "DISPONIVEL", motivo = "limpeza do teste" });
                var foi64 = await Post64("/api/sis/lixeira/excluir", new { item = "IMOB_UNIDADE", tabela = "IMOB.Unidade", idRegistro = id, motivo = "limpeza do teste" });
                if (!foi64.GetProperty("sucesso").GetBoolean()) await Post64("/api/imob/unidades/" + id + "/excluir", new { reativar = false }); // ja teve preco (I4b): so desativa
            }
        }
        await Limpar64(); // sobra de uma rodada que parou no meio

        passo64 = "vindo da obra: filtro pelo endereco";
        await Abrir64("/imob/empreendimento.html?id=" + obra64);
        await pagina.Locator("#link-unidades").ClickAsync();
        await Assentar64();
        if (!pagina.Url.Contains("/imob/unidades.html?obra=" + obra64) || await pagina.Locator("#obra").InputValueAsync() != obra64.ToString()) throw new Exception("a lista nao abriu na obra: " + pagina.Url);
        if (!(await pagina.Locator("#linhas").InnerTextAsync()).Contains("Nenhuma unidade")) throw new Exception("a obra de teste nao estava vazia");

        passo64 = "varias unidades: recusas";
        await pagina.Locator("#botao-lote").ClickAsync();
        var lote64 = pagina.Locator("#janela-lote");
        await lote64.WaitForAsync();
        if (await lote64.Locator("#lote-obra").InputValueAsync() != obra64.ToString()) throw new Exception("a janela nao trouxe a obra do filtro");
        await lote64.GetByText("Conferir", new() { Exact = true }).ClickAsync();
        await Janela64("Atenção", "OK", "primeiro pavimento");
        await lote64.Locator("#lote-tipo").SelectOptionAsync("SALA");
        await lote64.Locator("#lote-de").FillAsync("0");
        await lote64.Locator("#lote-qtd").FillAsync("2");
        await lote64.GetByText("Conferir", new() { Exact = true }).ClickAsync();
        await Janela64("Atenção", "OK", "numeração em sequência");
        passo64 = "varias unidades: previa e inclusao";
        await lote64.Locator("#lote-ate").FillAsync("1");
        await lote64.Locator("#lote-digitos").SelectOptionAsync("0");
        await lote64.Locator("#lote-numero").FillAsync(n64.ToString());
        await lote64.Locator("#lote-unidade").FillAsync(n64.ToString());
        await lote64.GetByText("Conferir", new() { Exact = true }).ClickAsync();
        await lote64.GetByText("Incluir 4", new() { Exact = true }).WaitForAsync(new() { Timeout = 10000 });
        var previa64 = await lote64.Locator(".previa-lote").InnerTextAsync();
        if (!previa64.Contains("Térreo") || !previa64.Contains("1º pavimento") || !previa64.Contains("Sala " + (n64 + 3))) throw new Exception("previa: " + previa64);
        await Foto("imoveis_un_lote");
        await lote64.Locator("#lote-qtd").FillAsync("3");
        if (await lote64.Locator(".previa-lote").InnerTextAsync() != "") throw new Exception("mudar um campo nao apagou a previa");
        await lote64.Locator("#lote-qtd").FillAsync("2");
        await lote64.GetByText("Conferir", new() { Exact = true }).ClickAsync();
        await lote64.GetByText("Incluir 4", new() { Exact = true }).ClickAsync();
        await Janela64("Gravar?", "Gravar", "4 unidades");
        await Concluido64("Incluídas 4 unidades");
        if (await pagina.Locator("#linhas tr").CountAsync() != 4) throw new Exception("a lista nao mostrou as 4 unidades");
        if (!(await pagina.Locator("#contagem").InnerTextAsync()).Contains("disponível: 4")) throw new Exception("contagem: " + await pagina.Locator("#contagem").InnerTextAsync());
        passo64 = "varias unidades: repetida barra tudo e aparece marcada";
        await pagina.Locator("#botao-lote").ClickAsync();
        await lote64.Locator("#lote-tipo").SelectOptionAsync("SALA");
        await lote64.Locator("#lote-de").FillAsync("1");
        await lote64.Locator("#lote-qtd").FillAsync("2");
        await lote64.Locator("#lote-digitos").SelectOptionAsync("0");
        await lote64.Locator("#lote-numero").FillAsync((n64 + 3).ToString());
        await lote64.GetByText("Conferir", new() { Exact = true }).ClickAsync();
        await Janela64("Atenção", "OK", "Já existem");
        if (await lote64.Locator(".previa-lote .etiqueta-apaga").CountAsync() != 1) throw new Exception("a repetida nao ficou marcada na previa");
        await lote64.GetByText("Cancelar", new() { Exact = true }).ClickAsync();

        passo64 = "varias vagas";
        await Aba64("vagas");
        await pagina.Locator("#botao-lote").ClickAsync();
        await lote64.Locator("#lote-de").FillAsync(v64.ToString());
        await lote64.Locator("#lote-ate").FillAsync((v64 + 2).ToString());
        await lote64.Locator("#lote-local").FillAsync("Subsolo 1");
        await lote64.GetByText("Conferir", new() { Exact = true }).ClickAsync();
        await lote64.GetByText("Incluir 3", new() { Exact = true }).ClickAsync();
        await Janela64("Gravar?", "Gravar", "3 vagas");
        await Concluido64("Incluídas 3 vagas");
        if (!(await pagina.Locator("#contagem").InnerTextAsync()).Contains("3 vagas · 3 livres")) throw new Exception("contagem das vagas: " + await pagina.Locator("#contagem").InnerTextAsync());

        passo64 = "ligar a vaga pela lista";
        var linhaVaga64 = pagina.Locator("#linhas-vagas tr", new() { HasText = v64.ToString() });
        await linhaVaga64.GetByText("Alterar", new() { Exact = true }).ClickAsync();
        await pagina.Locator("#vaga-unidade").SelectOptionAsync(new SelectOptionValue { Label = "Sala " + n64 });
        await pagina.Locator("#vaga-area").FillAsync("12,5");
        await Foto("imoveis_un_vaga");
        await pagina.Locator("#janela-vaga .botao-principal").ClickAsync();
        await Janela64("Gravar?", "Gravar");
        await Concluido64();
        if (!(await linhaVaga64.InnerTextAsync()).Contains("Sala " + n64) || !(await linhaVaga64.InnerTextAsync()).Contains("12,50")) throw new Exception("linha da vaga: " + await linhaVaga64.InnerTextAsync());
        await pagina.Locator("#dono").SelectOptionAsync("LIVRES");
        if (await pagina.Locator("#linhas-vagas tr").CountAsync() != 2) throw new Exception("o filtro das livres nao filtrou");
        await Foto("imoveis_un_vagas");

        passo64 = "ficha: numeros, somas e gravacao";
        var sala64 = Lista64(await Api("/api/imob/unidades?idEmpreendimento=" + obra64)).First(x => x.GetProperty("NUMERO").GetString() == n64.ToString()).GetProperty("ID_UNIDADE").GetInt32();
        var ficha64 = "/imob/unidade.html?id=" + sala64;
        async Task<JsonElement> Unidade64() => (await Api("/api/imob/unidades/" + sala64)).GetProperty("dados");
        await Abrir64(ficha64);
        await pagina.Locator("#pavimento").FillAsync("-1");
        if (await pagina.Locator("#pavimento-nome").InnerTextAsync() != "Subsolo 1") throw new Exception("nome do pavimento: " + await pagina.Locator("#pavimento-nome").InnerTextAsync());
        await pagina.Locator("#banheiros").FillAsync("1");
        await Aba64("areas");
        await pagina.Locator("#areaPrivativaPadrao").FillAsync("73,775");
        await pagina.Locator("#areaPrivativaDiferente").FillAsync("50,445");
        await pagina.Locator("#areaPrivativa").FillAsync("124,22");
        await pagina.Locator("#areaComum").FillAsync("1.030,1111");
        await pagina.Locator("#areaTotal").FillAsync("1.154,3311");
        await pagina.Locator("#fracaoIdeal").FillAsync("2,781234");
        if (await pagina.Locator("#soma-privativa").InnerTextAsync() != "Soma das partes: 124,22" || await pagina.Locator("#soma-total").InnerTextAsync() != "Soma das partes: 1.154,3311") throw new Exception("somas das areas: " + await pagina.Locator("#soma-privativa").InnerTextAsync() + " / " + await pagina.Locator("#soma-total").InnerTextAsync());
        await Foto("imoveis_un_areas");
        await Gravar64();
        await Concluido64();
        if (!pagina.Url.EndsWith("#areas")) throw new Exception("nao voltou na mesma aba: " + pagina.Url);
        var u64 = await Unidade64();
        var lido64 = string.Join("|", u64.GetProperty("PAVIMENTO"), u64.GetProperty("BANHEIROS"), u64.GetProperty("AREA_TOTAL").GetDecimal().ToString("0.0000", br64), u64.GetProperty("FRACAO_IDEAL").GetDecimal().ToString("0.000000", br64), u64.GetProperty("NUMERO_UNIDADE").GetString());
        if (lido64 != "-1|1|1154.3311|2.781234|" + n64) throw new Exception("gravado diferente: " + lido64);
        if (await pagina.Locator("#fracaoIdeal").InputValueAsync() != "2,781234") throw new Exception("fracao na ficha: " + await pagina.Locator("#fracaoIdeal").InputValueAsync());
        passo64 = "ficha: numero errado leva ao campo";
        await pagina.Locator("#areaComum").FillAsync("abc");
        await Aba64("unidade");
        await pagina.Locator("#botao-gravar").ClickAsync();
        await Janela64("Atenção", "OK", "Comum: número inválido");
        if (!await pagina.Locator("#areaComum").IsVisibleAsync()) throw new Exception("nao abriu a aba do campo errado");

        passo64 = "ficha: vagas, ligar, incluir e deixar livre";
        await Abrir64(ficha64 + "#vagas");
        if (await pagina.Locator("#linhas-vagas tr").CountAsync() != 1) throw new Exception("a vaga ligada nao apareceu na ficha");
        await pagina.Locator("#ligar-vaga").ClickAsync();
        await pagina.Locator("#ligar-vaga-id").SelectOptionAsync(new SelectOptionValue { Index = 1 });
        await pagina.Locator("#janela-ligar .botao-principal").ClickAsync();
        await Janela64("Gravar?", "Gravar");
        await Concluido64("ligada");
        await pagina.Locator("#incluir-vaga").ClickAsync();
        await pagina.Locator("#vaga-numero").FillAsync("T" + v64);
        await pagina.Locator("#janela-vaga .botao-principal").ClickAsync();
        await Janela64("Gravar?", "Gravar");
        await Concluido64();
        if (await pagina.Locator("#aba-vagas").InnerTextAsync() != "Vagas (3)") throw new Exception("contagem na aba: " + await pagina.Locator("#aba-vagas").InnerTextAsync());
        await pagina.Locator("#linhas-vagas tr", new() { HasText = "T" + v64 }).GetByText("Deixar livre", new() { Exact = true }).ClickAsync();
        await Janela64("Deixar livre?", "Deixar livre");
        await Concluido64("livre");
        if (await pagina.Locator("#aba-vagas").InnerTextAsync() != "Vagas (2)") throw new Exception("a vaga nao saiu da unidade");

        passo64 = "com vagas: nao exclui";
        await pagina.Locator("#botao-excluir").ClickAsync();
        await Janela64("Atenção", "OK", "deixe as vagas livres");

        passo64 = "situacao com motivo";
        await pagina.Locator("#botao-situacao").ClickAsync();
        await pagina.Locator("#situacao-nova").SelectOptionAsync("VENDIDA");
        await pagina.Locator("#situacao-motivo").FillAsync("abc");
        await pagina.Locator("#janela-situacao .botao-principal").ClickAsync();
        await Janela64("Atenção", "OK", "pelo menos 5 letras");
        await pagina.Locator("#situacao-motivo").FillAsync("Venda do teste automático");
        await Foto("imoveis_un_situacao");
        await pagina.Locator("#janela-situacao .botao-principal").ClickAsync();
        await Janela64("Gravar?", "Gravar", "para Vendida");
        await Concluido64("Vendida");
        if (!pagina.Url.EndsWith("#situacao")) throw new Exception("nao abriu o historico da situacao: " + pagina.Url);
        var historico64 = await pagina.Locator("#linhas-situacao").InnerTextAsync();
        if (!historico64.Contains("Venda do teste automático") || !historico64.Contains("Cadastro da unidade")) throw new Exception("historico da situacao: " + historico64);

        passo64 = "vendida: mudar area pede motivo; voltar nao grava";
        await Aba64("areas");
        await pagina.Locator("#areaTotal").FillAsync("1.154,34");
        await Gravar64();
        await Janela64("Confira antes de gravar", "Voltar e corrigir", "vendida");
        if ((await Unidade64()).GetProperty("AREA_TOTAL").GetDecimal() != 1154.3311m) throw new Exception("voltar gravou");
        await Aba64("areas");
        await Gravar64();
        await pagina.Locator("dialog.janela-avisos[open] textarea").FillAsync("Quadro de áreas corrigido");
        await Janela64("Confira antes de gravar", "Gravar mesmo assim");
        await Concluido64();
        if ((await Unidade64()).GetProperty("AREA_TOTAL").GetDecimal() != 1154.34m) throw new Exception("com o motivo nao gravou");
        passo64 = "vendida: sem Excluir e sem Desativar";
        if (await pagina.Locator("#botao-excluir").IsVisibleAsync() || await pagina.Locator("#botao-desativar").IsVisibleAsync()) throw new Exception("a vendida mostra Excluir ou Desativar");
        passo64 = "historico da ficha";
        await Aba64("historico");
        await pagina.WaitForTimeoutAsync(800);
        if (!(await pagina.Locator("#historico").InnerTextAsync()).Contains("1154")) throw new Exception("historico sem a mudanca da area");

        passo64 = "ficha nova e repetida";
        await Abrir64("/imob/unidade.html?obra=" + obra64);
        if (await pagina.Locator("#idEmpreendimento").InputValueAsync() != obra64.ToString()) throw new Exception("a ficha nova nao trouxe a obra");
        await pagina.Locator("#tipo").SelectOptionAsync("SALA");
        await pagina.Locator("#numero").FillAsync(n64.ToString());
        await Gravar64();
        await Janela64("Atenção", "OK", "Já existe Sala " + n64);
        await pagina.Locator("#tipo").SelectOptionAsync("LOJA");
        await pagina.Locator("#numeroUnidade").FillAsync("");
        await Gravar64();
        await Concluido64();
        if (await pagina.Locator("h1").InnerTextAsync() != "Loja " + n64) throw new Exception("titulo da ficha nova: " + await pagina.Locator("h1").InnerTextAsync());
        passo64 = "desativar e reativar";
        await pagina.Locator("#botao-desativar").ClickAsync();
        await Janela64("Desativar unidade?", "Desativar");
        await Concluido64();
        await pagina.Locator("#botao-reativar").ClickAsync();
        await Janela64("Reativar unidade?", "Reativar");
        await Concluido64();

        passo64 = "lista: busca, filtros e contagem";
        await Abrir64("/imob/unidades.html?obra=" + obra64);
        if (!(await pagina.Locator("#contagem").InnerTextAsync()).Contains("5 unidades") || !(await pagina.Locator("#contagem").InnerTextAsync()).Contains("vendida: 1")) throw new Exception("contagem: " + await pagina.Locator("#contagem").InnerTextAsync());
        await Foto("imoveis_un_lista");
        await pagina.Locator("#busca").FillAsync(v64.ToString()); // pela vaga
        await pagina.WaitForTimeoutAsync(500);
        if (await pagina.Locator("#linhas tr").CountAsync() != 1 || !(await pagina.Locator("#linhas").InnerTextAsync()).Contains("Sala " + n64)) throw new Exception("a busca pela vaga: " + await pagina.Locator("#linhas").InnerTextAsync());
        await pagina.Locator("#busca").FillAsync("");
        await pagina.Locator("#tipo").SelectOptionAsync("LOJA");
        await pagina.WaitForTimeoutAsync(300);
        if (await pagina.Locator("#linhas tr").CountAsync() != 1) throw new Exception("o filtro de tipo nao filtrou");
        await pagina.Locator("#tipo").SelectOptionAsync("");

        passo64 = "larguras e tema escuro";
        foreach (var (largura, altura, nome) in new[] { (1280, 720, "1280"), (390, 844, "celular") })
            foreach (var (tela64, curto) in new[] { ("/imob/unidades.html?obra=" + obra64, "lista"), ("/imob/unidades.html?obra=" + obra64 + "#vagas", "vagas"), (ficha64, "ficha") })
            {
                await pagina.SetViewportSizeAsync(largura, altura);
                await Abrir64(tela64);
                var sobra = await pagina.EvaluateAsync<int>("() => document.documentElement.scrollWidth - document.documentElement.clientWidth");
                if (sobra > 1) throw new Exception(tela64 + " rola para o lado " + sobra + " px em " + nome);
                await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
                await Foto("imoveis_un_" + curto + "_" + nome + "_escuro");
            }
        await pagina.Locator("#botao-gravar").WaitForAsync();
        await Abrir64("/imob/unidades.html?obra=" + obra64);
        await pagina.Locator("#botao-lote").ClickAsync();
        await lote64.WaitForAsync();
        await Foto("imoveis_un_lote_celular");
        await pagina.SetViewportSizeAsync(1366, 900);

        // Planilha da obra (I6b): baixar, devolver igual, completar no "Excel" e importar
        passo64 = "planilha: baixar a obra";
        await Abrir64("/imob/unidades.html?obra=" + obra64);
        var plan64 = pagina.Locator("#janela-planilha");
        var gravarPlan64 = plan64.GetByText("Gravar", new() { Exact = true });
        async Task AbrirPlan64() { await pagina.Locator("#botao-planilha").ClickAsync(); await plan64.WaitForAsync(); }
        async Task<byte[]> Baixar64(string esperado = "Unidades_Obra_Teste_telas.xlsx")
        {
            var d = await pagina.RunAndWaitForDownloadAsync(() => plan64.Locator("#planilha-baixar").ClickAsync(), new() { Timeout = 30000 });
            if (esperado != "" && d.SuggestedFilename != esperado) throw new Exception("nome da planilha: " + d.SuggestedFilename);
            return File.ReadAllBytes(await d.PathAsync());
        }
        async Task Escolher64(string nome, byte[] conteudo) => await plan64.Locator("#planilha-arquivo").SetInputFilesAsync(new FilePayload { Name = nome, MimeType = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", Buffer = conteudo });
        async Task<string> Acoes64()
        {
            await plan64.Locator("tr[data-acao]").First.WaitForAsync(new() { Timeout = 20000 });
            var lista = await plan64.Locator("tr[data-acao]").EvaluateAllAsync<string[]>("l => l.map((x) => x.dataset.acao)");
            return string.Join(",", lista.GroupBy(x => x).OrderBy(g => g.Key).Select(g => g.Key + "=" + g.Count()));
        }
        byte[] Mexer64(byte[] original, string linhas)
        {
            using var ms = new MemoryStream();
            ms.Write(original);
            using (var zip = new System.IO.Compression.ZipArchive(ms, System.IO.Compression.ZipArchiveMode.Update, true))
                foreach (var (parte, fim, antes) in new[] { ("xl/worksheets/sheet2.xml", "</sheetData>", linhas), ("xl/styles.xml", "</cellXfs>", "<xf numFmtId=\"10\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/><xf numFmtId=\"14\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/>") })
                {
                    string xml;
                    using (var l = new StreamReader(zip.GetEntry(parte)!.Open())) xml = l.ReadToEnd();
                    zip.GetEntry(parte)!.Delete();
                    using var e = new StreamWriter(zip.CreateEntry(parte).Open());
                    e.Write(xml.Replace(fim, antes + fim));
                }
            return ms.ToArray();
        }
        string Cel64(string onde, object valor, int estilo = 0) => valor is string t ? $"<c r=\"{onde}\" t=\"inlineStr\"><is><t>{t}</t></is></c>" : $"<c r=\"{onde}\" s=\"{estilo}\"><v>{Convert.ToString(valor, br64)}</v></c>";
        await AbrirPlan64();
        if (await plan64.Locator("#planilha-obra").InputValueAsync() != obra64.ToString()) throw new Exception("a janela da planilha nao trouxe a obra do filtro");
        var original64 = await Baixar64();

        passo64 = "planilha: devolvida igual nao muda nada";
        await Escolher64("igual.xlsx", original64);
        var igual64 = await Acoes64();
        if (!igual64.StartsWith("IGUAL=") || igual64.Contains(',')) throw new Exception("devolver igual mudou algo: " + igual64 + " -> " + await plan64.Locator("#planilha-previa").InnerTextAsync());
        if (!await gravarPlan64.IsDisabledAsync()) throw new Exception("sem novidade, o Gravar ficou ligado");

        passo64 = "planilha: recusas de leitura";
        await Escolher64("nota.xlsx", System.Text.Encoding.UTF8.GetBytes("isto nao e planilha"));
        await Janela64("Atenção", "OK", "Escolha a planilha de unidades");
        await Escolher64("data.xlsx", Mexer64(original64, "<row r=\"40\">" + Cel64("B40", "Sala") + Cel64("C40", "9") + Cel64("G40", 46209, 9) + "</row><row r=\"41\">" + Cel64("C41", "10") + Cel64("G41", 6.7) + "</row>"));
        await Janela64("Atenção", "OK", "linha 40, coluna Vagas (números): o Excel transformou em data");
        await Escolher64("numero.xlsx", Mexer64(original64, "<row r=\"41\">" + Cel64("C41", "10") + Cel64("G41", 6.7) + "</row>"));
        await Janela64("Atenção", "OK", "número com vírgula");
        await Escolher64("tipo.xlsx", Mexer64(original64, "<row r=\"40\">" + Cel64("B40", "Cobertura") + Cel64("C40", "9") + Cel64("F40", "Vendida") + "</row>"));
        await Janela64("Atenção", "OK", "Nada foi gravado");
        if (await plan64.Locator("tr[data-acao]").First.GetAttributeAsync("data-acao") != "ERRO") throw new Exception("a linha com erro nao veio primeiro");
        if (!await gravarPlan64.IsDisabledAsync()) throw new Exception("com erro, o Gravar ficou ligado");

        passo64 = "planilha feita no Excel (textos compartilhados) e de outra obra";
        var opera64 = @"C:\SistemaCMJ\Documentos_SisCMJ\Imoveis\RENATA_IMOVEIS_02_Unidades_Opera.xlsx";
        if (File.Exists(opera64)) // so a previa: nada e gravado
        {
            await Escolher64("opera.xlsx", File.ReadAllBytes(opera64));
            await plan64.Locator(".planilha-outra-obra", new() { HasText = "Opera" }).WaitForAsync(new() { Timeout = 20000 });
            if (!(await Acoes64()).Contains("NOVA=")) throw new Exception("previa da planilha da Opera: " + await Acoes64());
        }

        passo64 = "planilha: previa e gravacao";
        var np64 = n64 + 500000;
        var cheia64 = Mexer64(original64, "<row r=\"40\">" + Cel64("B40", "Sala") + Cel64("C40", np64) + Cel64("E40", "1º") + Cel64("F40", "Fora de venda") + Cel64("G40", (200000 + v64).ToString()) + Cel64("K40", 0.0125, 8) + Cel64("L40", 50.5) + "</row><row r=\"41\">" + Cel64("B41", "Sala") + Cel64("C41", np64 + 1) + "</row>");
        await Escolher64("cheia.xlsx", cheia64);
        await gravarPlan64.And(pagina.Locator(":enabled")).WaitForAsync(new() { Timeout = 20000 });
        var acoes64 = await Acoes64();
        if (!acoes64.Contains("FORA=1") || !acoes64.Contains("NOVA=2") || acoes64.Contains("ALTERA") || acoes64.Contains("ERRO")) throw new Exception("previa da planilha: " + acoes64); // 1 unidade e 1 vaga novas
        await Foto("imoveis_un_planilha");
        await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
        foreach (var (largura, altura, nome) in new[] { (1280, 720, "1280"), (390, 844, "celular") })
        {
            await pagina.SetViewportSizeAsync(largura, altura);
            var sobra = await plan64.EvaluateAsync<int>("(j) => Math.max(j.scrollWidth - j.clientWidth, document.documentElement.scrollWidth - document.documentElement.clientWidth)");
            if (sobra > 1) throw new Exception("a janela da planilha rola para o lado " + sobra + " px em " + nome);
            await Foto("imoveis_un_planilha_" + nome + "_escuro");
        }
        await pagina.SetViewportSizeAsync(1366, 900);
        await gravarPlan64.ClickAsync();
        await Janela64("Gravar?", "Gravar", "Obra Teste telas");
        await Concluido64("Conferência da obra");
        var gravada64 = Lista64(await Api("/api/imob/unidades?somenteAtivos=true&idEmpreendimento=" + obra64)).Where(x => x.GetProperty("NUMERO").GetString() == np64.ToString()).ToList();
        if (gravada64.Count != 1) throw new Exception("a unidade da planilha nao entrou");
        var campos64 = string.Join("|", gravada64[0].GetProperty("SITUACAO").GetString(), gravada64[0].GetProperty("PAVIMENTO").GetInt32(), gravada64[0].GetProperty("AREA_PRIVATIVA").GetDecimal().ToString("0.##", br64), gravada64[0].GetProperty("FRACAO_IDEAL").GetDecimal().ToString("0.####", br64), gravada64[0].GetProperty("VAGAS").GetString());
        if (campos64 != "FORA_VENDA|1|50.5|1.25|" + (200000 + v64)) throw new Exception("campos da planilha: " + campos64);
        if (!(await pagina.Locator("#linhas").InnerTextAsync()).Contains("Sala " + np64)) throw new Exception("a lista nao mostrou a unidade importada");
        await AbrirPlan64();
        await Escolher64("de_novo.xlsx", await Baixar64());
        igual64 = await Acoes64();
        if (!igual64.StartsWith("IGUAL=") || igual64.Contains(',')) throw new Exception("baixar depois de importar mudou algo: " + igual64);

        passo64 = "planilha: cada obra baixada e devolvida igual nao muda nada (so a previa)";
        var comUnidade64 = Lista64(await Api("/api/imob/unidades?somenteAtivos=true")).Select(x => x.GetProperty("ID_EMPREENDIMENTO").GetInt32()).Where(x => x != obra64).Distinct().ToList();
        foreach (var o in comUnidade64)
        {
            await plan64.Locator("#planilha-obra").SelectOptionAsync(o.ToString());
            var xlsx = await Baixar64("");
            if (config.TryGetProperty("pastaSaida", out var ps64)) File.WriteAllBytes(Path.Combine(ps64.GetString()!, "planilha_obra_" + o + ".xlsx"), xlsx); // para conferir fora do sistema
            await Escolher64("obra.xlsx", xlsx);
            igual64 = await Acoes64();
            if (!igual64.StartsWith("IGUAL=") || igual64.Contains(',')) throw new Exception("obra " + o + " devolvida igual: " + igual64);
            if (await plan64.Locator(".planilha-outra-obra").CountAsync() != 0) throw new Exception("obra " + o + ": aviso de outra obra sem motivo");
        }
        await plan64.GetByText("Cancelar", new() { Exact = true }).ClickAsync();

        passo64 = "arrumar: tudo para a lixeira";
        await Abrir64("/imob/unidades.html");
        await Limpar64();
        if (Lista64(await Api("/api/imob/unidades?somenteAtivos=true&idEmpreendimento=" + obra64)).Count + Lista64(await Api("/api/imob/vagas?idEmpreendimento=" + obra64)).Count != 0) throw new Exception("sobrou unidade ou vaga na obra de teste");
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "unidades e vagas (I3b): varias com previa, ficha, areas, vagas, situacao, motivo da vendida, lista, planilha (I6b) e larguras");
    }
    catch (Exception erro)
    {
        await Foto("falha_imoveis_un");
        await pagina.SetViewportSizeAsync(1366, 900);
        Linha(false, "unidades e vagas I3b (passo: " + passo64 + ")", erro.Message.Split('\n')[0]);
    }
}
// ---------------------------------------------------------------- Tabela de preços (I4b, 26/12/2026)
// Na "Obra Teste telas": 4 salas com números da hora; primeira tabela (ou cópia, quando a obra já tem uma em vigor de outra rodada),
// preços digitados e colados, condição da obra e própria, conferência, pôr em vigor, reajuste por percentual e pelo índice com prévia, descartar,
// saídas, preço na ficha da unidade e larguras. A tabela em vigor não se apaga: fica na obra de teste. No fim, a sala sem preço vai para a lixeira e as outras são desativadas.
{
    var passo65 = "obra e unidades do teste";
    try
    {
        errosJs.Clear(); errosApi.Clear();
        async Task Janela65(string titulo, string botao, string trecho = "")
        {
            var d = pagina.Locator("dialog.janela[open]", new() { HasText = titulo }).Last;
            await d.WaitForAsync(new() { Timeout = 10000 });
            if (trecho.Length > 0 && !(await d.InnerTextAsync()).Contains(trecho)) throw new Exception("janela " + titulo + " sem: " + trecho + " -> " + await d.InnerTextAsync());
            await d.GetByRole(AriaRole.Button, new() { Name = botao, Exact = true }).ClickAsync();
        }
        async Task Aba65(string aba) => await pagina.Locator("#aba-" + aba).ClickAsync();
        async Task Assentar65() { await pagina.WaitForTimeoutAsync(500); await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle); }
        async Task Concluido65(string trecho = "") { await Janela65("Concluído", "OK", trecho); await Assentar65(); }
        async Task Abrir65(string u) { await pagina.GotoAsync("about:blank"); await pagina.GotoAsync(endereco + u, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 }); }
        async Task<JsonElement> Post65(string u, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([u, c]) => (await fetch(u, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: c })).json()", new[] { u, JsonSerializer.Serialize(corpo) });
        List<JsonElement> Lista65(JsonElement r) => r.GetProperty("dados").EnumerateArray().ToList();
        async Task<string> Texto65(string s) => await pagina.Locator(s).InnerTextAsync();
        void Tem65(string texto, string trecho, string onde) { if (!texto.Contains(trecho)) throw new Exception(onde + " sem \"" + trecho + "\": " + texto); }

        await Abrir65("/imob/tabelas-preco.html");
        var obra65 = Lista65(await Api("/api/imob/empreendimentos")).Where(x => x.GetProperty("CENTRO_CODIGO").GetString() == "TST-IMOB").Select(x => x.GetProperty("ID_EMPREENDIMENTO").GetInt32()).First();
        async Task<List<JsonElement>> Tabelas65() => Lista65(await Api("/api/imob/tabelas-preco?idEmpreendimento=" + obra65));
        async Task Limpar65()
        {
            foreach (var t in (await Tabelas65()).Where(x => x.GetProperty("SITUACAO").GetString() == "RASCUNHO"))
                await Post65("/api/imob/tabelas-preco/" + t.GetProperty("ID_TABELA_PRECO").GetInt32() + "/descartar", new { motivo = "limpeza do teste" });
            foreach (var u in Lista65(await Api("/api/imob/unidades?somenteAtivos=true&idEmpreendimento=" + obra65)))
            {
                var id = u.GetProperty("ID_UNIDADE").GetInt32();
                if (u.GetProperty("SITUACAO").GetString() != "DISPONIVEL") await Post65("/api/imob/unidades/" + id + "/situacao", new { situacao = "DISPONIVEL", motivo = "limpeza do teste" });
                var foi65 = await Post65("/api/sis/lixeira/excluir", new { item = "IMOB_UNIDADE", tabela = "IMOB.Unidade", idRegistro = id, motivo = "limpeza do teste" });
                if (!foi65.GetProperty("sucesso").GetBoolean()) await Post65("/api/imob/unidades/" + id + "/excluir", new { reativar = false }); // ja teve preco: nao vai para a lixeira
            }
        }
        await Limpar65(); // sobra de uma rodada que parou no meio
        var n65 = DateTime.Now.Hour * 10000 + DateTime.Now.Minute * 100 + DateTime.Now.Second + 400000; // 6 algarismos, longe dos da I3b
        var lote65 = await Post65("/api/imob/unidades/lote", new { idEmpreendimento = obra65, tipo = "SALA", pavimentoDe = 1, pavimentoAte = 2, qtdPorPavimento = 2, digitos = 0, numeroInicial = n65 });
        if (!lote65.GetProperty("sucesso").GetBoolean()) throw new Exception("unidades: " + lote65.GetRawText());
        var ids65 = Lista65(await Api("/api/imob/unidades?somenteAtivos=true&idEmpreendimento=" + obra65)).OrderBy(x => x.GetProperty("NUMERO").GetString()).Select(x => x.GetProperty("ID_UNIDADE").GetInt32()).ToList();
        var area65 = await Post65("/api/imob/unidades", new { idUnidade = ids65[0], idEmpreendimento = obra65, tipo = "SALA", numero = n65.ToString(), pavimento = 1, areaPrivativa = 50.0 });
        if (!area65.GetProperty("sucesso").GetBoolean()) throw new Exception("area da sala: " + area65.GetRawText());

        passo65 = "vindo da obra: filtro e tabela nova";
        await Abrir65("/imob/empreendimento.html?id=" + obra65);
        await pagina.Locator("#link-precos").ClickAsync();
        await Assentar65();
        if (!pagina.Url.Contains("/imob/tabelas-preco.html?obra=" + obra65) || await pagina.Locator("#obra").InputValueAsync() != obra65.ToString()) throw new Exception("a lista nao abriu na obra: " + pagina.Url);
        var tinha65 = (await Tabelas65()).Any(x => x.GetProperty("SITUACAO").GetString() == "VIGENTE");
        await pagina.Locator("#botao-nova").ClickAsync();
        var nova65 = pagina.Locator("#janela-tabela");
        await nova65.WaitForAsync();
        await nova65.Locator("#tabela-mes").FillAsync("2026-10");
        if (tinha65)
        {
            await nova65.Locator("#tabela-tipo").SelectOptionAsync("DIGITADO");
            await nova65.GetByText("Conferir", new() { Exact = true }).ClickAsync();
            await nova65.Locator(".previa-precos p").WaitForAsync(new() { Timeout = 10000 });
        }
        else
        {
            Tem65(await nova65.InnerTextAsync(), "Primeira tabela desta obra", "janela da tabela nova");
            if (await nova65.GetByText("Conferir", new() { Exact = true }).IsVisibleAsync()) throw new Exception("a primeira tabela mostra Conferir");
        }
        await nova65.GetByText("Criar rascunho", new() { Exact = true }).ClickAsync();
        await Janela65("Gravar?", "Gravar", "10/2026");
        await Concluido65("rascunho");
        if (!pagina.Url.Contains("/imob/tabela-preco.html?id=")) throw new Exception("nao abriu a ficha: " + pagina.Url);
        var t65 = int.Parse(pagina.Url.Split("id=")[1].Split('#')[0]);
        var ficha65 = "/imob/tabela-preco.html?id=" + t65;
        Tem65(await Texto65("h1"), "Tabela de 10/2026", "titulo");
        Tem65(await Texto65("#aviso-situacao"), "ainda não vale", "faixa do rascunho");

        passo65 = "bloqueio sem preco";
        await pagina.Locator("#botao-vigorar").ClickAsync();
        await Janela65("Pôr em vigor?", "Pôr em vigor");
        await Janela65("Não dá para gravar", "OK", "não tem preço");
        passo65 = "precos: recusa, colar e gravar";
        var campo65 = (int n) => pagina.Locator("#preco-" + ids65[n]);
        await campo65(0).FillAsync("abc");
        await pagina.Locator("#botao-gravar").ClickAsync();
        await Janela65("Atenção", "OK", "maior que zero");
        await campo65(0).EvaluateAsync("(c) => { const d = new DataTransfer(); d.setData('text', '450.000,01\\r\\n300000\\r\\n250.000,00\\r\\n'); c.dispatchEvent(new ClipboardEvent('paste', { clipboardData: d, bubbles: true, cancelable: true })); }");
        if (await campo65(1).InputValueAsync() != "300.000,00" || await campo65(2).InputValueAsync() != "250.000,00") throw new Exception("colar do Excel: " + await campo65(1).InputValueAsync() + " / " + await campo65(2).InputValueAsync());
        Tem65(await Texto65("#contagem"), "3 unidades com preço · 1 sem preço · total R$ 1.000.000,01 · 3 por gravar", "contagem");
        if (await Texto65("#m2-" + ids65[0]) != "9.000,00") throw new Exception("R$/m2: " + await Texto65("#m2-" + ids65[0]));
        passo65 = "preco por gravar trava as outras acoes";
        await Aba65("condicao");
        await pagina.Locator("#mudar-condicao").ClickAsync();
        await Janela65("Atenção", "OK", "ainda não foram gravados");
        await Foto("imoveis_preco_rascunho");
        await pagina.Locator("#botao-gravar").ClickAsync();
        await Janela65("Gravar?", "Gravar", "3 preços");
        await Concluido65("Preços gravados: 3");
        if ((await Texto65("#contagem")).Contains("por gravar")) throw new Exception("continuou por gravar: " + await Texto65("#contagem"));

        passo65 = "condicao da obra: soma e gravacao";
        await Aba65("condicao");
        async Task Parte65(int linha, string tipo, string qtd, string mes, string pc)
        {
            var tr = pagina.Locator("#janela-condicao tbody tr").Nth(linha);
            await tr.Locator("select").SelectOptionAsync(tipo);
            await tr.Locator("input").Nth(0).FillAsync(qtd);
            await tr.Locator("input").Nth(1).FillAsync(mes);
            await tr.Locator("input").Nth(2).FillAsync(pc);
        }
        await pagina.Locator("#mudar-condicao").ClickAsync();
        var cond65 = pagina.Locator("#janela-condicao");
        await cond65.WaitForAsync();
        while (await cond65.Locator("tbody tr").CountAsync() > 1) await cond65.Locator("tbody tr").Last.GetByText("Tirar", new() { Exact = true }).ClickAsync();
        await Parte65(0, "ENTRADA", "1", "0", "10");
        await cond65.GetByText("+ Incluir parte").ClickAsync();
        await Parte65(1, "MENSAL", "36", "1", "60");
        Tem65(await Texto65("#condicao-soma"), "faltam 30,00%", "soma da condicao");
        await cond65.Locator(".botao-principal").ClickAsync();
        await Janela65("Gravar?", "Gravar");
        await Janela65("Atenção", "OK", "somam 70%");
        await cond65.GetByText("+ Incluir parte").ClickAsync();
        await Parte65(2, "CHAVES", "1", "37", "30");
        Tem65(await Texto65("#condicao-soma"), "fecha com o preço", "soma da condicao");
        await Foto("imoveis_preco_condicao_janela");
        await cond65.Locator(".botao-principal").ClickAsync();
        await Janela65("Gravar?", "Gravar", "da obra");
        await Concluido65("Condição");
        if (await pagina.Locator("#linhas-condicao tr").CountAsync() != 3) throw new Exception("a condicao gravada nao apareceu");
        Tem65(await Texto65("#plano"), "7.500,00", "plano em reais");
        passo65 = "condicao propria e volta para a da obra";
        async Task Propria65()
        {
            await pagina.Locator("#nova-propria").ClickAsync();
            await pagina.Locator("#propria-unidade").SelectOptionAsync(ids65[1].ToString());
            await pagina.Locator("#janela-propria .botao-principal").ClickAsync();
            await cond65.WaitForAsync();
            if (await cond65.Locator("tbody tr").CountAsync() != 3) throw new Exception("a propria nao comecou pela da obra");
            while (await cond65.Locator("tbody tr").CountAsync() > 1) await cond65.Locator("tbody tr").Last.GetByText("Tirar", new() { Exact = true }).ClickAsync();
            await Parte65(0, "AVISTA", "1", "0", "100");
            await cond65.Locator(".botao-principal").ClickAsync();
            await Janela65("Gravar?", "Gravar", "da Sala " + (n65 + 1));
            await Concluido65();
            Tem65(await Texto65("#linhas-proprias"), "Sala " + (n65 + 1), "condicoes proprias");
        }
        await Propria65();
        await pagina.Locator("#linhas-proprias").GetByText("Usar a da obra", new() { Exact = true }).ClickAsync();
        await Janela65("Usar a condição da obra?", "Usar a da obra");
        await Concluido65("condição da obra");
        Tem65(await Texto65("#linhas-proprias"), "Todas as unidades usam", "condicoes proprias");
        await Propria65();
        await Foto("imoveis_preco_condicao");

        passo65 = "ver parcelas da unidade";
        await Aba65("precos");
        await pagina.Locator("#linhas tr", new() { HasText = "Sala " + n65 }).First.GetByText("Ver parcelas").ClickAsync();
        var plano65 = await pagina.Locator("#janela-plano").InnerTextAsync();
        Tem65(plano65, "R$ 450.000,01", "janela das parcelas");
        Tem65(plano65, "Condição da obra", "janela das parcelas");
        await Foto("imoveis_preco_parcelas");
        await pagina.Locator("#janela-plano").GetByText("Fechar", new() { Exact = true }).ClickAsync();

        passo65 = "conferencia, dados e por em vigor com aviso";
        await Aba65("conferencia");
        Tem65(await Texto65("#lista-conferencia"), "sem preço: Sala " + (n65 + 3), "conferencia");
        await Aba65("dados");
        await pagina.Locator("#mudar-dados").ClickAsync();
        await pagina.Locator("#dados-observacao").FillAsync("Teste automático das telas");
        await pagina.Locator("#janela-tabela-dados .botao-principal").ClickAsync();
        await Janela65("Gravar?", "Gravar");
        await Concluido65("gravada");
        Tem65(await Texto65("#linhas-dados"), "Teste automático das telas", "dados");
        await pagina.Locator("#botao-vigorar").ClickAsync();
        await Janela65("Pôr em vigor?", "Pôr em vigor");
        var avisos65 = pagina.Locator("dialog.janela-avisos[open]");
        await avisos65.WaitForAsync(new() { Timeout = 10000 });
        foreach (var marca in await avisos65.Locator("input[type=checkbox]").AllAsync()) await marca.CheckAsync();
        await Foto("imoveis_preco_avisos");
        await avisos65.GetByText("Gravar mesmo assim").ClickAsync();
        await Concluido65("em vigor");
        await pagina.Locator("#botao-reajustar").WaitForAsync(new() { Timeout = 10000 });
        if (await pagina.Locator(".campo-preco").CountAsync() != 0 || await pagina.Locator("#botao-gravar").IsVisibleAsync() || await pagina.Locator("#botao-descartar").IsVisibleAsync()) throw new Exception("a tabela em vigor deixa mudar");
        if ((await Tabelas65()).Count(x => x.GetProperty("SITUACAO").GetString() == "VIGENTE") != 1) throw new Exception("ha mais de uma tabela em vigor");

        passo65 = "saidas: interna e para o cliente";
        async Task<string> Baixar65(string botao, string item)
        {
            await pagina.Locator(botao).ClickAsync();
            var baixou = await pagina.RunAndWaitForDownloadAsync(async () => await pagina.Locator(".menu-saidas").GetByText(item, new() { Exact = true }).ClickAsync());
            var destino = Path.Combine(config.TryGetProperty("pastaSaida", out var ps65) ? ps65.GetString()! : pastaFotos, "precos_" + botao.Trim('#') + Path.GetExtension(baixou.SuggestedFilename));
            await baixou.SaveAsAsync(destino);
            if (new FileInfo(destino).Length < 2000) throw new Exception("arquivo vazio: " + destino);
            return destino;
        }
        await Baixar65("#botao-exportar", "Baixar Excel");
        await Baixar65("#botao-exportar", "Baixar PDF");
        var excel65 = await Baixar65("#botao-cliente", "Baixar Excel");
        using (var zip65 = System.IO.Compression.ZipFile.OpenRead(excel65))
        {
            var conteudo = string.Concat(zip65.Entries.Where(e => e.FullName.EndsWith(".xml")).Select(e => { using var leitor = new StreamReader(e.Open()); return leitor.ReadToEnd(); }));
            Tem65(conteudo, "36 × 7.500,00", "Excel do cliente");
            Tem65(conteudo, "À vista: 300.000,00", "Excel do cliente");
            if (conteudo.Contains("Teste automático das telas") || conteudo.Contains("Disponível")) throw new Exception("o arquivo do cliente leva dado interno");
        }
        await Baixar65("#botao-cliente", "Baixar PDF");
        await Foto("imoveis_preco_vigente");

        passo65 = "preco na ficha da unidade";
        await Abrir65("/imob/unidade.html?id=" + ids65[1]);
        Tem65(await Texto65("#preco-vigente"), "R$ 300.000,00", "ficha da unidade");
        await pagina.Locator("#preco-vigente").GetByText("Ver parcelas").ClickAsync();
        Tem65(await pagina.Locator("#janela-plano").InnerTextAsync(), "Condição própria", "parcelas na ficha da unidade");
        await pagina.Locator("#janela-plano").GetByText("Fechar", new() { Exact = true }).ClickAsync();
        await Foto("imoveis_preco_unidade");
        await Abrir65("/imob/unidade.html?id=" + ids65[3]);
        Tem65(await Texto65("#preco-vigente"), "Sem preço em vigor", "ficha da unidade sem preco");

        passo65 = "reajuste: percentual com previa";
        await Abrir65(ficha65);
        await pagina.Locator("#botao-reajustar").ClickAsync();
        await nova65.WaitForAsync();
        await nova65.Locator("#tabela-mes").FillAsync("2026-11");
        await nova65.Locator("#tabela-tipo").SelectOptionAsync("PERCENTUAL");
        await nova65.GetByText("Conferir", new() { Exact = true }).ClickAsync();
        await Janela65("Atenção", "OK", "Informe o percentual");
        await nova65.Locator("#tabela-percentual").FillAsync("2,5");
        await nova65.Locator("#tabela-arredondar").FillAsync("100");
        await nova65.GetByText("Conferir", new() { Exact = true }).ClickAsync();
        await nova65.Locator(".previa-precos table").WaitForAsync(new() { Timeout = 10000 });
        Tem65(await nova65.Locator(".previa-precos").InnerTextAsync(), "307.500,00", "previa do percentual");
        Tem65(await nova65.Locator(".previa-precos").InnerTextAsync(), "+2,50%", "previa do percentual");
        passo65 = "reajuste: indice com previa e rascunho";
        await nova65.Locator("#tabela-tipo").SelectOptionAsync("INDICE");
        if (await nova65.Locator(".previa-precos table").CountAsync() != 0) throw new Exception("trocar a forma nao apagou a previa");
        await nova65.Locator("#tabela-indice").SelectOptionAsync(new SelectOptionValue { Index = 1 });
        await nova65.GetByText("Conferir", new() { Exact = true }).ClickAsync();
        await nova65.Locator(".previa-precos table").WaitForAsync(new() { Timeout = 10000 });
        await Foto("imoveis_preco_reajuste");
        await nova65.GetByText("Criar rascunho", new() { Exact = true }).ClickAsync();
        await Janela65("Gravar?", "Gravar", "11/2026");
        await Concluido65("rascunho");
        await Aba65("dados");
        Tem65(await Texto65("#linhas-dados"), "INCC-M de 10/2026 a 11/2026", "origem do reajuste");
        await pagina.Locator("#mudar-dados").ClickAsync();
        if (await pagina.Locator("#dados-mes").IsEnabledAsync()) throw new Exception("o mes-base do reajuste pelo indice deixa mudar");
        await pagina.Locator("#janela-tabela-dados").GetByText("Cancelar", new() { Exact = true }).ClickAsync();
        passo65 = "vendida depois do rascunho";
        await Post65("/api/imob/unidades/" + ids65[2] + "/situacao", new { situacao = "VENDIDA", motivo = "teste das telas" });
        var rascunho65 = "/imob/tabela-preco.html?id=" + pagina.Url.Split("id=")[1].Split('#')[0];
        await Abrir65(rascunho65);
        Tem65(await Texto65("#linhas"), "sai ao entrar em vigor", "vendida no rascunho");
        if (await campo65(2).CountAsync() != 0) throw new Exception("a vendida tem campo de preco");
        await Aba65("historico");
        await pagina.WaitForTimeoutAsync(800);
        if ((await Texto65("#historico")).Length < 100) throw new Exception("historico vazio");
        passo65 = "um rascunho por obra";
        await Abrir65("/imob/tabelas-preco.html?obra=" + obra65);
        if (await pagina.Locator("#linhas tr").CountAsync() != 2) throw new Exception("lista: " + await Texto65("#linhas"));
        await Foto("imoveis_preco_lista");
        await pagina.Locator("#botao-nova").ClickAsync();
        Tem65(await nova65.InnerTextAsync(), "termine ou descarte antes", "segundo rascunho");
        if (await nova65.GetByText("Criar rascunho", new() { Exact = true }).IsEnabledAsync()) throw new Exception("deixa criar o segundo rascunho");
        await nova65.GetByText("Cancelar", new() { Exact = true }).ClickAsync();

        passo65 = "larguras e tema escuro";
        foreach (var (largura, altura, nome) in new[] { (1280, 720, "1280"), (390, 844, "celular") })
            foreach (var (tela65, curto) in new[] { ("/imob/tabelas-preco.html?obra=" + obra65, "lista"), (rascunho65, "rascunho"), (ficha65 + "#condicao", "condicao") })
            {
                await pagina.SetViewportSizeAsync(largura, altura);
                await Abrir65(tela65);
                var sobra = await pagina.EvaluateAsync<int>("() => document.documentElement.scrollWidth - document.documentElement.clientWidth");
                if (sobra > 1) throw new Exception(tela65 + " rola para o lado " + sobra + " px em " + nome);
                if (await pagina.EvaluateAsync<int>("() => [...document.querySelectorAll('.campo-preco')].filter((c) => c.scrollWidth > c.clientWidth + 1).length") > 0) throw new Exception("campo de preco cortado em " + nome);
                await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
                await Foto("imoveis_preco_" + curto + "_" + nome + "_escuro");
            }
        await Abrir65(rascunho65 + "#condicao");
        await pagina.Locator("#mudar-condicao").ClickAsync();
        await cond65.WaitForAsync();
        await Foto("imoveis_preco_condicao_janela_celular");
        await pagina.SetViewportSizeAsync(1366, 900);

        passo65 = "descartar com motivo";
        await Abrir65(rascunho65);
        await pagina.Locator("#botao-descartar").ClickAsync();
        await pagina.Locator("dialog.janela[open] textarea").FillAsync("Teste automático das telas");
        await Janela65("Descartar o rascunho?", "Descartar");
        await Concluido65("descartado");
        await pagina.Locator("#situacao").SelectOptionAsync("CANCELADA");
        Tem65(await Texto65("#linhas"), "Descartada", "filtro das descartadas");

        passo65 = "arrumar: salas para a lixeira ou desativadas";
        await Limpar65();
        if (Lista65(await Api("/api/imob/unidades?somenteAtivos=true&idEmpreendimento=" + obra65)).Count != 0) throw new Exception("sobrou unidade ativa na obra de teste");
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "tabela de precos (I4b): rascunho, colar do Excel, condicoes, em vigor com avisos, cliente, reajuste com previa, descartar e larguras");
    }
    catch (Exception erro)
    {
        await Foto("falha_imoveis_preco");
        await pagina.SetViewportSizeAsync(1366, 900);
        Linha(false, "tabela de precos I4b (passo: " + passo65 + ")", erro.Message.Split('\n')[0]);
    }
}
// ---------------------------------------------------------------- Espelho de vendas (I5, 26/12/2026)
// Na "Obra Teste telas": loja no térreo e 4 salas em 2 pavimentos, com preços postos em vigor pela API (cópia da tabela da seção anterior);
// ordem do prédio, quadros e destaque, ficha e volta, posição das vendas, parcelas, mudar situação, saídas, todas as obras e larguras.
{
    var passo66 = "obra, unidades e preços do teste";
    try
    {
        errosJs.Clear(); errosApi.Clear();
        async Task Janela66(string titulo, string botao)
        {
            var d = pagina.Locator("dialog.janela[open]", new() { HasText = titulo }).Last;
            await d.WaitForAsync(new() { Timeout = 10000 });
            await d.GetByRole(AriaRole.Button, new() { Name = botao, Exact = true }).ClickAsync();
        }
        async Task Assentar66() { await pagina.WaitForTimeoutAsync(500); await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle); }
        async Task Abrir66(string u) { await pagina.GotoAsync("about:blank"); await pagina.GotoAsync(endereco + u, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 }); }
        async Task<JsonElement> Post66(string u, object corpo) => await pagina.EvaluateAsync<JsonElement>("async ([u, c]) => (await fetch(u, { method: 'POST', headers: { 'X-CMJ': '1', 'Content-Type': 'application/json' }, credentials: 'same-origin', body: c })).json()", new[] { u, JsonSerializer.Serialize(corpo) });
        async Task<JsonElement> Certo66(string u, object corpo) { var r = await Post66(u, corpo); if (!r.GetProperty("sucesso").GetBoolean()) throw new Exception(u + ": " + r.GetRawText()); return r; }
        List<JsonElement> Lista66(JsonElement r) => r.GetProperty("dados").EnumerateArray().ToList();
        async Task<string> Texto66(string s) => await pagina.Locator(s).InnerTextAsync();
        void Tem66(string texto, string trecho, string onde) { if (!texto.Contains(trecho)) throw new Exception(onde + " sem \"" + trecho + "\": " + texto); }

        await Abrir66("/imob/espelho.html");
        var obra66 = Lista66(await Api("/api/imob/empreendimentos")).Where(x => x.GetProperty("CENTRO_CODIGO").GetString() == "TST-IMOB").Select(x => x.GetProperty("ID_EMPREENDIMENTO").GetInt32()).First();
        async Task<List<JsonElement>> Ativas66() => Lista66(await Api("/api/imob/unidades?somenteAtivos=true&idEmpreendimento=" + obra66));
        async Task Limpar66()
        {
            foreach (var t in Lista66(await Api("/api/imob/tabelas-preco?idEmpreendimento=" + obra66)).Where(x => x.GetProperty("SITUACAO").GetString() == "RASCUNHO"))
                await Post66("/api/imob/tabelas-preco/" + t.GetProperty("ID_TABELA_PRECO").GetInt32() + "/descartar", new { motivo = "limpeza do teste" });
            foreach (var u in await Ativas66())
            {
                var id = u.GetProperty("ID_UNIDADE").GetInt32();
                if (u.GetProperty("SITUACAO").GetString() != "DISPONIVEL") await Post66("/api/imob/unidades/" + id + "/situacao", new { situacao = "DISPONIVEL", motivo = "limpeza do teste" });
                var foi = await Post66("/api/sis/lixeira/excluir", new { item = "IMOB_UNIDADE", tabela = "IMOB.Unidade", idRegistro = id, motivo = "limpeza do teste" });
                if (!foi.GetProperty("sucesso").GetBoolean()) await Post66("/api/imob/unidades/" + id + "/excluir", new { reativar = false }); // ja teve preco: so desativa
            }
        }
        await Limpar66(); // sobra de uma rodada que parou no meio
        var n66 = DateTime.Now.Hour * 10000 + DateTime.Now.Minute * 100 + DateTime.Now.Second + 700000; // longe dos da I3b e da I4b
        await Certo66("/api/imob/unidades/lote", new { idEmpreendimento = obra66, tipo = "SALA", pavimentoDe = 1, pavimentoAte = 2, qtdPorPavimento = 2, digitos = 0, numeroInicial = n66 });
        await Certo66("/api/imob/unidades/lote", new { idEmpreendimento = obra66, tipo = "LOJA", pavimentoDe = 0, pavimentoAte = 0, qtdPorPavimento = 1, digitos = 0, numeroInicial = n66 });
        var todas66 = await Ativas66();
        var salas66 = todas66.Where(x => x.GetProperty("TIPO").GetString() == "SALA").OrderBy(x => x.GetProperty("NUMERO").GetString()).Select(x => x.GetProperty("ID_UNIDADE").GetInt32()).ToList();
        var loja66 = todas66.Where(x => x.GetProperty("TIPO").GetString() == "LOJA").Select(x => x.GetProperty("ID_UNIDADE").GetInt32()).Single();
        await Certo66("/api/imob/unidades", new { idUnidade = salas66[0], idEmpreendimento = obra66, tipo = "SALA", numero = n66.ToString(), pavimento = 1, areaPrivativa = 50.0 });
        var copia66 = (await Certo66("/api/imob/tabelas-preco/reajustar", new { idEmpreendimento = obra66, mesBase = "2026-12", tipo = "DIGITADO" })).GetProperty("dados").GetProperty("id").GetInt32();
        await Certo66("/api/imob/tabelas-preco/" + copia66 + "/precos", new { precos = new object[] { new { idUnidade = salas66[0], preco = 100000.10m }, new { idUnidade = salas66[1], preco = 200000m }, new { idUnidade = salas66[2], preco = 300000m }, new { idUnidade = salas66[3], preco = 400000m } } });
        await Certo66("/api/imob/tabelas-preco/" + copia66 + "/condicao", new { itens = new object[] { new { tipo = "ENTRADA", qtd = 1, percentual = 40, primeiroMes = 0 }, new { tipo = "MENSAL", qtd = 10, percentual = 60, primeiroMes = 1 } } });
        var vigora66 = await Post66("/api/imob/tabelas-preco/" + copia66 + "/vigorar", new { avisosConfirmados = Array.Empty<string>() });
        if (!vigora66.GetProperty("sucesso").GetBoolean())
            await Certo66("/api/imob/tabelas-preco/" + copia66 + "/vigorar", new { avisosConfirmados = vigora66.GetProperty("dados").GetProperty("avisos").EnumerateArray().Select(a => a.GetProperty("codigo").GetString()).ToArray() });
        await Certo66("/api/imob/unidades/" + salas66[1] + "/situacao", new { situacao = "VENDIDA", motivo = "teste das telas" });
        await Certo66("/api/imob/unidades/" + salas66[2] + "/situacao", new { situacao = "RESERVADA", motivo = "teste das telas" });

        passo66 = "vindo da obra: o predio de cima para baixo";
        await Abrir66("/imob/empreendimento.html?id=" + obra66);
        await pagina.Locator("#link-espelho").ClickAsync();
        await Assentar66();
        if (!pagina.Url.Contains("/imob/espelho.html?obra=" + obra66) || await pagina.Locator("#obra").InputValueAsync() != obra66.ToString()) throw new Exception("o espelho nao abriu na obra: " + pagina.Url);
        var andares66 = string.Join(",", await pagina.Locator(".espelho-pavimento").AllInnerTextsAsync());
        if (andares66 != "2º pavimento,1º pavimento,Térreo") throw new Exception("ordem dos pavimentos: " + andares66);
        string Cela66(int id) => ".espelho-unidade[data-unidade='" + id + "']";
        Tem66(await Texto66(Cela66(salas66[0])), "R$ 100.000,10", "sala disponivel");
        Tem66(await Texto66(Cela66(salas66[0])), "Disponível", "sala disponivel");
        Tem66(await Texto66(Cela66(salas66[2])), "Reservada", "sala reservada");
        Tem66(await Texto66(Cela66(loja66)), "Sem preço", "loja sem preco");
        var vendida66 = await Texto66(Cela66(salas66[1]));
        if (!vendida66.Contains("Vendida") || vendida66.Contains("R$") || vendida66.Contains("Sem preço")) throw new Exception("sala vendida: " + vendida66);
        Tem66(await Texto66("#contagem"), "5 unidades · vendidas e permutadas: 20% · soma dos preços: R$ 800.000,10", "contagem");
        Tem66(await Texto66("#quadros [data-situacao=DISPONIVEL]"), "60% · R$ 500.000,10", "quadro das disponiveis");
        await Foto("imoveis_espelho");

        passo66 = "quadro destaca a situacao";
        await pagina.Locator("#quadros [data-situacao=RESERVADA]").ClickAsync();
        if (await pagina.Locator(".espelho-apagada").CountAsync() != 4 || await pagina.Locator(".espelho-unidade").CountAsync() != 5) throw new Exception("destaque das reservadas");
        Tem66(await Texto66("#contagem"), "Reservada: 1 unidade de 5", "contagem do destaque");

        passo66 = "ficha e volta para o espelho";
        await pagina.Locator(Cela66(salas66[2])).ClickAsync();
        await Assentar66();
        if (!pagina.Url.Contains("/imob/unidade.html?id=" + salas66[2])) throw new Exception("nao abriu a ficha: " + pagina.Url);
        Tem66(await Texto66("#link-voltar"), "Espelho de vendas", "link de volta");
        await pagina.Locator("#link-voltar").ClickAsync();
        await Assentar66();
        if (!pagina.Url.Contains("/imob/espelho.html") || await pagina.Locator("#obra").InputValueAsync() != obra66.ToString() || await pagina.Locator(".espelho-apagada").CountAsync() != 4) throw new Exception("a volta perdeu a obra ou o destaque: " + pagina.Url);

        passo66 = "posicao das vendas";
        await pagina.Locator("#aba-posicao").ClickAsync();
        if (await pagina.Locator("#linhas tr").CountAsync() != 1) throw new Exception("a posicao nao seguiu o destaque");
        await pagina.Locator("#quadros [data-situacao=RESERVADA]").ClickAsync();
        if (await pagina.Locator("#linhas tr").CountAsync() != 5) throw new Exception("posicao: " + await Texto66("#linhas"));
        var linha66 = pagina.Locator("#linhas tr", new() { HasText = "Sala " + n66 }).First;
        Tem66(await linha66.InnerTextAsync(), "2.000,00", "R$/m2");
        Tem66(await linha66.InnerTextAsync(), DateTime.Now.ToString("dd/MM/yyyy"), "desde");
        await Foto("imoveis_espelho_posicao");
        await linha66.GetByText("Ver parcelas").ClickAsync();
        Tem66(await pagina.Locator("#janela-plano").InnerTextAsync(), "R$ 100.000,10", "parcelas");
        await pagina.Locator("#janela-plano").GetByText("Fechar", new() { Exact = true }).ClickAsync();

        passo66 = "mudar a situacao pela posicao";
        await linha66.GetByText("Mudar situação").ClickAsync();
        await pagina.Locator("#situacao-nova").SelectOptionAsync("PERMUTADA");
        await pagina.Locator("#situacao-motivo").FillAsync("Teste automático das telas");
        await pagina.Locator("#janela-situacao .botao-principal").ClickAsync();
        await Janela66("Gravar?", "Gravar");
        await Janela66("Concluído", "OK");
        await Assentar66();
        Tem66(await linha66.InnerTextAsync(), "Permutada", "situacao nova");
        Tem66(await Texto66("#contagem"), "vendidas e permutadas: 40%", "contagem depois de mudar");

        passo66 = "saidas da posicao";
        async Task<string> Baixar66(string item)
        {
            await pagina.Locator("#botao-saidas").ClickAsync();
            var baixou = await pagina.RunAndWaitForDownloadAsync(async () => await pagina.Locator(".menu-saidas").GetByText(item, new() { Exact = true }).ClickAsync());
            var destino = Path.Combine(config.TryGetProperty("pastaSaida", out var ps66) ? ps66.GetString()! : pastaFotos, "posicao_vendas" + Path.GetExtension(baixou.SuggestedFilename));
            await baixou.SaveAsAsync(destino);
            if (new FileInfo(destino).Length < 2000) throw new Exception("arquivo vazio: " + destino);
            return destino;
        }
        await Baixar66("Baixar PDF");
        using (var zip66 = System.IO.Compression.ZipFile.OpenRead(await Baixar66("Baixar Excel")))
        {
            var conteudo = string.Concat(zip66.Entries.Where(e => e.FullName.EndsWith(".xml")).Select(e => { using var leitor = new StreamReader(e.Open()); return leitor.ReadToEnd(); }));
            foreach (var trecho in new[] { "Posição das vendas", "Obra Teste telas", "Permutada", "Sala " + n66, "400000" }) Tem66(conteudo.Contains(trecho) ? trecho : "", trecho, "Excel da posicao");
        }

        passo66 = "todas as obras, larguras e tema escuro";
        await pagina.Locator("#obra").SelectOptionAsync("");
        await Assentar66();
        Tem66(await Texto66("#titulos"), "Empreendimento", "posicao de todas as obras");
        await pagina.Locator("#aba-mapa").ClickAsync();
        Tem66(await pagina.Locator("#painel-mapa").InnerTextAsync(), "Obra Teste telas · 5 unidades", "espelho de todas as obras");
        foreach (var (largura, altura, nome) in new[] { (1280, 720, "1280"), (390, 844, "celular") })
            foreach (var parte in new[] { "", "#posicao" })
            {
                await pagina.SetViewportSizeAsync(largura, altura);
                await Abrir66("/imob/espelho.html?obra=" + obra66 + parte);
                var sobra = await pagina.EvaluateAsync<int>("() => document.documentElement.scrollWidth - document.documentElement.clientWidth");
                if (sobra > 1) throw new Exception("espelho" + parte + " rola para o lado " + sobra + " px em " + nome);
                if (await pagina.EvaluateAsync<int>("() => [...document.querySelectorAll('.espelho-unidade')].filter((c) => c.scrollWidth > c.clientWidth + 1).length") > 0) throw new Exception("unidade cortada em " + nome);
                await pagina.EvaluateAsync("() => { document.documentElement.dataset.tema = 'escuro'; }");
                await Foto("imoveis_espelho_" + (parte == "" ? "mapa" : "posicao") + "_" + nome + "_escuro");
            }
        await pagina.SetViewportSizeAsync(1366, 900);

        passo66 = "arrumar: unidades para a lixeira ou desativadas";
        await Limpar66();
        if ((await Ativas66()).Count != 0) throw new Exception("sobrou unidade ativa na obra de teste");
        await Abrir66("/imob/espelho.html?obra=" + obra66);
        Tem66(await Texto66("#painel-mapa"), "Nenhuma unidade cadastrada nesta obra", "espelho vazio");
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "espelho de vendas (I5): predio, quadros, ficha e volta, posicao, parcelas, situacao, saidas, todas as obras e larguras");
    }
    catch (Exception erro)
    {
        await Foto("falha_imoveis_espelho");
        await pagina.SetViewportSizeAsync(1366, 900);
        Linha(false, "espelho de vendas I5 (passo: " + passo66 + ")", erro.Message.Split('\n')[0]);
    }
}
// ---------------------------------------------------------------- Pagamento a maior e crédito do cliente (P09, 24/12/2026)
// Conta de teste nova, 50,00 e 30,00: recebe 70,00 na 1ª (a janela separa a sobra de 20,00 e pede confirmação), usa 5,00 na 2ª pela
// janela que se abre em seguida, confere a ficha, o estorno barrado, a tela Créditos de clientes, a linha do extrato e o boleto a maior. No fim estorna tudo e cancela a conta.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo64 = "criar a conta";
    long id64 = 0;
    var pasta64 = config.TryGetProperty("pastaSaida", out var ps64) ? ps64.GetString()! : pastaFotos;
    async Task Janela64(string titulo, string botao)
    {
        var j = pagina.Locator("dialog.janela[open]", new() { HasText = titulo }).Last;
        await j.WaitForAsync(new() { Timeout = 15000 });
        await j.Locator("button", new() { HasText = botao }).Last.ClickAsync();
    }
    async Task Avisos64(string contem)
    {
        var j = pagina.Locator("dialog.janela-avisos[open]");
        await j.WaitForAsync(new() { Timeout = 15000 });
        var texto = await j.InnerTextAsync();
        if (!texto.Contains(contem)) throw new Exception("avisos sem \"" + contem + "\": " + texto.Replace("\n", " | "));
        var marcas = j.Locator(".aviso-aviso input[type=checkbox]");
        for (var i = 0; i < await marcas.CountAsync(); i++) await marcas.Nth(i).SetCheckedAsync(true);
        if (await j.Locator("textarea").CountAsync() > 0) await j.Locator("textarea").FillAsync("Teste automatico das telas");
        await j.Locator(".botao-principal").ClickAsync();
    }
    async Task Limpar64()
    {
        if (id64 == 0) return;
        var falhou = await pagina.EvaluateAsync<string>("""
            async (id) => {
              const motivo = 'Teste automatico das telas';
              for (let volta = 0; volta < 6; volta++) {
                const l = (await Api.get('/api/fin/lancamentos/' + id)).dados;
                const vivas = l.BAIXAS.filter((b) => !b.estornada && !b.idBaixaEstornada).sort((a, b) => Number(a.liquido) - Number(b.liquido));
                if (!vivas.length) break;
                const r = await Api.post('/api/fin/baixas/' + vivas[0].id + '/estornar', { motivo });
                if (!r.sucesso) return 'estorno: ' + r.mensagem;
              }
              const c = await Api.post('/api/fin/lancamentos/' + id + '/cancelar', { motivo });
              return c.sucesso ? '' : 'cancelar: ' + c.mensagem;
            }
            """, id64);
        if (falhou.Length > 0) throw new Exception("limpeza: " + falhou);
        id64 = 0;
    }
    try
    {
        await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var criou64 = await pagina.EvaluateAsync<string>("""
            async () => {
              const b = await Api.get('/api/fin/lancamentos', { tipo: 'R', visao: 'LANCAMENTO', situacao: '', texto: 'Teste automatico das telas - baixa' });
              const m = (await Api.get('/api/fin/lancamentos/' + b.dados[0].ID_LANCAMENTO)).dados;
              const conta = m.PARCELAS[0].idContaPrevista;
              if (!m.ID_CENTRO_CUSTO || !m.ID_PLANO_CONTA) {   // a conta fixa de teste não tem centro: usa o de outra conta em aberto
                const o = (await Api.get('/api/fin/lancamentos', { tipo: 'R', visao: 'LANCAMENTO', situacao: 'A_VENCER', porPagina: 50 })).dados;
                for (const x of o) {
                  const y = (await Api.get('/api/fin/lancamentos/' + x.ID_LANCAMENTO)).dados;
                  if (y.ID_CENTRO_CUSTO && y.ID_PLANO_CONTA) { m.ID_CENTRO_CUSTO = y.ID_CENTRO_CUSTO; m.ID_PLANO_CONTA = y.ID_PLANO_CONTA; break; }
                }
              }
              const dia = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); };
              const pedido = { tipo: 'R', idPessoa: m.ID_PESSOA, idCentroCusto: m.ID_CENTRO_CUSTO, idPlanoConta: m.ID_PLANO_CONTA, historico: 'Teste das telas P09', dtEmissao: dia(0), valorTotal: 80, integracao: 'COMPLETA',
                parcelas: [{ vencimento: dia(30), valor: 50, idContaPrevista: conta }, { vencimento: dia(60), valor: 30, idContaPrevista: conta }], avisosConfirmados: [], motivo: 'Teste automatico das telas' };
              for (let i = 0; i < 3; i++) {
                const r = await Api.post('/api/fin/lancamentos', pedido);
                if (r.sucesso) return String(r.dados.id);
                const avisos = (r.dados && r.dados.avisos) || [];
                if (!avisos.length) return 'erro: ' + r.mensagem;
                pedido.avisosConfirmados.push(...avisos.map((a) => a.codigo));
              }
              return 'erro: avisos';
            }
            """);
        if (!long.TryParse(criou64, out id64)) throw new Exception(criou64);

        passo64 = "receber a mais";
        await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + id64 + "#parcelas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#linhas-parcelas .col-baixar .botao", new() { HasText = "Receber" }).First.ClickAsync();
        var jb64 = pagina.Locator("dialog.janela-baixa");
        await jb64.WaitForAsync(new() { Timeout = 10000 });
        await pagina.WaitForFunctionAsync("() => { const c = document.querySelector('dialog.janela-baixa input.seletor-campo'); return c && c.value.trim().length > 0; }", null, new() { Timeout = 10000 });
        var valor64 = jb64.Locator("input[aria-label^='Valor quitado']").First;
        await valor64.FillAsync("70,00");
        await valor64.DispatchEventAsync("change");
        if (!(await jb64.Locator("#baixa-sobra").InnerTextAsync()).Contains("pagou 20,00 a mais")) throw new Exception("a janela não mostrou a sobra");
        var rod64 = await jb64.Locator(".baixa-rodape").InnerTextAsync();
        if (!rod64.Contains("Entra na conta: 70,00") || !rod64.Contains("Quitado: 50,00") || !rod64.Contains("Crédito do cliente: 20,00")) throw new Exception("totais: " + rod64);
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta64, "P09_receber_a_mais.png") });
        await jb64.Locator(".janela-botoes .botao-principal").ClickAsync();
        await Janela64("com 20,00 de crédito para o cliente", "Receber");
        await Avisos64("passa da parcela em 20,00");
        await Janela64("do cliente: 20,00.", "OK");

        passo64 = "usar na hora";
        await Janela64("Usar o crédito agora?", "Usar agora");
        var jc64 = pagina.Locator("#janela-credito");
        await jc64.WaitForAsync(new() { Timeout = 10000 });
        await pagina.WaitForFunctionAsync("() => !document.getElementById('credito-usar').disabled", null, new() { Timeout = 10000 });
        var par64 = await pagina.EvaluateAsync<string>("async (id) => String((await Api.get('/api/fin/lancamentos/' + id)).dados.PARCELAS[1].id)", id64);
        await jc64.Locator("#credito-parcela").SelectOptionAsync(par64);
        if (await jc64.Locator("#credito-valor").InputValueAsync() != "20,00") throw new Exception("não sugeriu o saldo do crédito");
        await jc64.Locator("#credito-valor").FillAsync("5,00");
        var res64 = await jc64.Locator("#credito-resultado").InnerTextAsync();
        if (!res64.Contains("fica com 25,00") || !res64.Contains("restam 15,00")) throw new Exception("resultado: " + res64);
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta64, "P09_usar_credito.png") });
        await jc64.Locator("#credito-usar").ClickAsync();
        await Janela64("Abater 5,00 da parcela 2/2", "Usar crédito");
        await Janela64("5,00 abatidos da parcela. Restam 15,00", "OK");

        passo64 = "ficha";
        await pagina.Locator("#aviso-credito:not([hidden])").WaitForAsync(new() { Timeout = 20000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var faixa64 = await pagina.Locator("#aviso-credito").InnerTextAsync();
        if (!faixa64.Contains("saldo 15,00") || !faixa64.Contains("Usar crédito")) throw new Exception("faixa do crédito: " + faixa64);
        if (!(await pagina.Locator("#linhas-baixas").InnerTextAsync()).Contains("Crédito nº")) throw new Exception("a aba Baixas não diz o crédito");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta64, "P09_ficha.png") });

        passo64 = "estorno barrado";
        await pagina.Locator("#linhas-baixas tr", new() { HasText = "50,00" }).Locator("button", new() { HasText = "Estornar" }).First.ClickAsync();
        await pagina.Locator("dialog.janela", new() { HasText = "estorne primeiro o uso do crédito" }).WaitForAsync(new() { Timeout = 10000 });
        if (!await pagina.Locator("dialog.janela .botao-perigo").IsDisabledAsync()) throw new Exception("deixou estornar com o crédito usado");
        await pagina.Locator("dialog.janela .janela-botoes .botao", new() { HasText = "Cancelar" }).ClickAsync();

        passo64 = "tela Creditos de clientes";
        await pagina.GotoAsync(endereco + "/fin/creditos.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (await pagina.EvaluateAsync<string>("() => document.body.dataset.codigoTela || ''") != "FIN-0018") throw new Exception("sem o código FIN-0018");
        await pagina.Locator("#busca").FillAsync("Lançamento nº " + id64);
        await pagina.WaitForTimeoutAsync(600);
        if (await pagina.Locator("#linhas tr[data-id]").CountAsync() != 1) throw new Exception("a busca não achou o crédito");
        if (!(await pagina.Locator("#total").InnerTextAsync()).Contains("15,00")) throw new Exception("saldo da lista");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta64, "P09_creditos.png") });
        await pagina.Locator("#botao-saidas").ClickAsync();
        var d64 = await pagina.RunAndWaitForDownloadAsync(() => pagina.Locator("[role=menuitem]", new() { HasText = "Excel" }).ClickAsync(), new() { Timeout = 60000 });
        if (!d64.SuggestedFilename.EndsWith(".xlsx")) throw new Exception("a saída não é Excel");
        await pagina.Locator("#linhas tr[data-id] button", new() { HasText = "Usos" }).ClickAsync();
        var ju64 = pagina.Locator("#janela-usos");
        await ju64.WaitForAsync(new() { Timeout = 10000 });
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta64, "P09_usos.png") });
        passo64 = "desfazer o uso pela tela";
        await ju64.Locator("button", new() { HasText = "Desfazer" }).ClickAsync();
        var je64 = pagina.Locator("dialog.janela", new() { HasText = "Estornar baixa" });
        await je64.Locator("textarea").FillAsync("Teste automatico das telas");
        await je64.GetByText("voltam para o crédito do cliente").WaitForAsync(new() { Timeout = 10000 });
        await je64.Locator(".botao-perigo:not([disabled])").ClickAsync();
        await Janela64("Estornar?", "Estornar");
        await Janela64("Baixa estornada", "OK");
        await pagina.WaitForFunctionAsync("() => document.getElementById('total').textContent.includes('20,00')", null, new() { Timeout = 15000 });
        passo64 = "celular";
        await pagina.SetViewportSizeAsync(390, 800);
        await pagina.WaitForTimeoutAsync(600);
        var sobra64 = await pagina.EvaluateAsync<int>("() => document.documentElement.scrollWidth - document.documentElement.clientWidth");
        await pagina.SetViewportSizeAsync(1366, 768);
        if (sobra64 > 1) throw new Exception("no celular a página rola para o lado: " + sobra64 + " px");

        passo64 = "linha do extrato maior que a parcela";
        // linha e parcela de mentira (só no navegador): a janela aceita a sobra com uma conta marcada e avisa; nada é gravado
        await pagina.RouteAsync("**/api/banco/conciliacao/parcelas/**", r => r.FulfillAsync(new() { ContentType = "application/json", Body = "{\"sucesso\":true,\"tipo\":\"OK\",\"mensagem\":\"\",\"dados\":[{\"ID_PARCELA\":1,\"DT_VENCIMENTO\":\"2026-10-10\",\"SALDO\":0.01,\"VALOR_IGUAL\":false,\"PARCEIRO\":\"Cliente P09\",\"PARCELA\":\"1/2\",\"DOCUMENTO\":\"\",\"MESMA_EMPRESA\":true}]}" }));
        var orion64 = await pagina.EvaluateAsync<string>("""
            async () => {
              for (const c of (await Api.get('/api/banco/contas')).dados || []) {
                const id = c.ID_CONTA;
                const r = await Api.get('/api/banco/conciliacao/linhas', { idConta: id, de: '2026-08-01', ate: '2026-10-31', situacao: 'SEM_PAR' });
                if (r.sucesso && (r.dados || []).some((l) => Number(l.VALOR) > 1)) return String(id);
              }
              return '';
            }
            """);
        if (orion64.Length > 0)
        {
            await pagina.GotoAsync(endereco + "/banco/conciliacao.html?conta=" + orion64 + "&de=2026-08-01&ate=2026-10-31", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#situacoes [data-situacao=SEM_PAR]").ClickAsync();
            await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
            var linhas64 = pagina.Locator("#linhas tr.clicavel");
            var botao64 = pagina.Locator("#linhas tr.linha-detalhe button", new() { HasText = "Baixar conta a receber" });
            for (var i = 0; i < Math.Min(40, await linhas64.CountAsync()) && await botao64.CountAsync() == 0; i++) { await linhas64.Nth(i).ClickAsync(); await pagina.WaitForTimeoutAsync(150); }
            if (await botao64.CountAsync() == 0) throw new Exception("nenhuma linha de recebimento sem par");
            await botao64.First.ClickAsync();
            var jl64 = pagina.Locator("dialog.janela", new() { HasText = "Baixar pela linha de" });
            await jl64.WaitForAsync(new() { Timeout = 10000 });
            await jl64.Locator("li input[type=checkbox]").First.CheckAsync();
            if (!(await jl64.Locator(".soma-escolha").InnerTextAsync()).Contains("a mais") || await jl64.Locator(".botao-principal").IsDisabledAsync()) throw new Exception("a janela não aceitou a linha maior: " + await jl64.Locator(".soma-escolha").InnerTextAsync());
            await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta64, "P09_extrato.png") });
            await jl64.Locator("button", new() { HasText = "Cancelar" }).ClickAsync();
        }
        await pagina.UnrouteAsync("**/api/banco/conciliacao/parcelas/**");

        passo64 = "boleto pago a maior";
        var pen64 = await Api("/api/cob/retornos/pendentes");
        var semBoleto64 = !pen64.GetProperty("sucesso").GetBoolean();
        var api64 = await pagina.EvaluateAsync<string>("async () => (await Api.post('/api/cob/retornos/itens/1/a-maior', { somenteConferir: true })).mensagem");
        if (!api64.Contains(semBoleto64 ? "não tem permissão" : "não é um pagamento a maior")) throw new Exception("API do boleto a maior: " + api64);
        if (!semBoleto64)
        {
            var feito64 = false;
            await pagina.RouteAsync("**/api/cob/retornos/pendentes", r => r.FulfillAsync(new() { ContentType = "application/json", Body = "{\"sucesso\":true,\"tipo\":\"OK\",\"mensagem\":\"\",\"dados\":[" + (feito64 ? "" : "{\"ID_RETORNO_ITEM\":1,\"TIPO\":\"CONFERIR\",\"ACAO\":\"CONFERIR\",\"PAGO\":true,\"PODE_A_MAIOR\":true,\"PODE_RESOLVER\":true,\"NOSSO_NUMERO\":\"26/200001-2\",\"CLIENTE\":\"Cliente P09\",\"VALOR\":1000,\"VALOR_PAGO\":1150,\"ID_LANCAMENTO\":1,\"SALDO_PARCELA\":1000,\"MENSAGEM\":\"O valor pago nao fecha.\"}") + "]}" }));
            await pagina.RouteAsync("**/api/cob/retornos/itens/1/a-maior", async r => { var previa = (r.Request.PostData ?? "").Contains("somenteConferir\":true"); if (!previa) feito64 = true; await r.FulfillAsync(new() { ContentType = "application/json", Body = "{\"sucesso\":true,\"tipo\":\"OK\",\"dados\":{},\"mensagem\":\"" + (previa ? "Pago R$ 1.150,00: R$ 1.000,00 da parcela e R$ 150,00 de credito." : "Baixado em teste.") + "\"}" }); });
            await pagina.GotoAsync(endereco + "/cob/boletos.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("#botao-retorno").ClickAsync();
            await pagina.Locator("#rt-pendentes button", new() { HasText = "Receber com crédito" }).ClickAsync(new() { Timeout = 10000 });
            await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta64, "P09_boleto.png") });
            await Janela64("R$ 150,00 de credito", "Receber");
            await Janela64("Baixado em teste", "OK");
            await pagina.UnrouteAsync("**/api/cob/retornos/pendentes");
            await pagina.UnrouteAsync("**/api/cob/retornos/itens/1/a-maior");
            if (!feito64) throw new Exception("não gravou depois da prévia");
        }

        passo64 = "desfazer";
        await Limpar64();
        var motivo64 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo64.Length == 0, "pagamento a maior (P09): sobra vira crédito, usar na hora, ficha, estorno barrado, desfazer, tela, Excel, celular, extrato e boleto", motivo64);
    }
    catch (Exception erro)
    {
        await pagina.SetViewportSizeAsync(1366, 768);
        await Foto("falha_rotinas_credito_p09");
        try { await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R"); await Limpar64(); } catch (Exception e2) { Console.WriteLine("       limpeza do P09: " + e2.Message.Split('\n')[0]); }
        Linha(false, "pagamento a maior P09 (passo: " + passo64 + ")", erro.Message.Split('\n')[0]);
    }
}

// ---------------------------------------------------------------- Renegociação com juros (P40, 24/12/2026)
// Conta de teste nova, 90,00 e 30,00: renegocia a 1ª em 3 vezes com multa digitada (pede o motivo) e uma data trocada na lista, confere
// a ficha nova, a antiga ("Renegociada", sem Estornar), o demonstrativo, o celular e o desfazer. No fim cancela a conta.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo65 = "criar a conta";
    long id65 = 0;
    var pasta65 = config.TryGetProperty("pastaSaida", out var ps65) ? ps65.GetString()! : pastaFotos;
    async Task Janela65(string titulo, string botao)
    {
        var j = pagina.Locator("dialog.janela[open]", new() { HasText = titulo }).Last;
        await j.WaitForAsync(new() { Timeout = 15000 });
        await j.Locator("button", new() { HasText = botao }).Last.ClickAsync();
    }
    async Task Previa65(string total) =>
        await pagina.WaitForFunctionAsync("(t) => document.querySelector('#rn-totais') && document.querySelector('#rn-totais').textContent.includes('Total do acordo: ' + t)", total, new() { Timeout = 15000 });
    async Task Limpar65()
    {
        if (id65 == 0) return;
        var falhou = await pagina.EvaluateAsync<string>("""
            async (id) => {
              const motivo = 'Teste automatico das telas';
              const l = await Api.get('/api/fin/renegociacoes', { idLancamento: id });
              for (const x of (l.dados || []).filter((y) => y.SITUACAO === 'ATIVA')) {
                const r = await Api.post('/api/fin/renegociacoes/' + x.ID_RENEGOCIACAO + '/desfazer', { motivo, somenteConferir: false });
                if (!r.sucesso) return 'desfazer: ' + r.mensagem;
              }
              const c = await Api.post('/api/fin/lancamentos/' + id + '/cancelar', { motivo });
              return c.sucesso ? '' : 'cancelar: ' + c.mensagem;
            }
            """, id65);
        if (falhou.Length > 0) throw new Exception("limpeza: " + falhou);
        id65 = 0;
    }
    try
    {
        await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        var criou65 = await pagina.EvaluateAsync<string>("""
            async () => {
              const b = await Api.get('/api/fin/lancamentos', { tipo: 'R', visao: 'LANCAMENTO', situacao: '', texto: 'Teste automatico das telas - baixa' });
              const m = (await Api.get('/api/fin/lancamentos/' + b.dados[0].ID_LANCAMENTO)).dados;
              if (!m.ID_CENTRO_CUSTO || !m.ID_PLANO_CONTA) {
                const o = (await Api.get('/api/fin/lancamentos', { tipo: 'R', visao: 'LANCAMENTO', situacao: 'A_VENCER', porPagina: 50 })).dados;
                for (const x of o) {
                  const y = (await Api.get('/api/fin/lancamentos/' + x.ID_LANCAMENTO)).dados;
                  if (y.ID_CENTRO_CUSTO && y.ID_PLANO_CONTA) { m.ID_CENTRO_CUSTO = y.ID_CENTRO_CUSTO; m.ID_PLANO_CONTA = y.ID_PLANO_CONTA; break; }
                }
              }
              const dia = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); };
              const pedido = { tipo: 'R', idPessoa: m.ID_PESSOA, idCentroCusto: m.ID_CENTRO_CUSTO, idPlanoConta: m.ID_PLANO_CONTA, historico: 'Teste das telas P40', dtEmissao: dia(0), valorTotal: 120, integracao: 'COMPLETA',
                parcelas: [{ vencimento: dia(30), valor: 90 }, { vencimento: dia(60), valor: 30 }], avisosConfirmados: [], motivo: 'Teste automatico das telas' };
              for (let i = 0; i < 3; i++) {
                const r = await Api.post('/api/fin/lancamentos', pedido);
                if (r.sucesso) return String(r.dados.id);
                const avisos = (r.dados && r.dados.avisos) || [];
                if (!avisos.length) return 'erro: ' + r.mensagem;
                pedido.avisosConfirmados.push(...avisos.map((a) => a.codigo));
              }
              return 'erro: avisos';
            }
            """);
        if (!long.TryParse(criou65, out id65)) throw new Exception(criou65);

        passo65 = "janela e prévia";
        await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + id65 + "#parcelas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#botao-renegociar").ClickAsync();
        var jr65 = pagina.Locator("#janela-renegociar");
        await jr65.WaitForAsync(new() { Timeout = 10000 });
        await Previa65("90,00");
        if (await jr65.Locator("#rn-antigas input:checked").CountAsync() != 1) throw new Exception("devia abrir com a parcela mais antiga marcada");
        await jr65.Locator("#rn-vezes").FillAsync("3");
        await jr65.Locator("#rn-vezes").DispatchEventAsync("change");
        await pagina.WaitForFunctionAsync("() => document.querySelectorAll('#rn-novas tr').length === 3", null, new() { Timeout = 10000 });
        await jr65.Locator("#rn-multa").FillAsync("3,00");
        await jr65.Locator("#rn-multa").DispatchEventAsync("change");
        await Previa65("93,00");
        if (!(await jr65.Locator("#rn-novas tr").First.InnerTextAsync()).Contains("31,00")) throw new Exception("parcela nova: " + await jr65.Locator("#rn-novas tr").First.InnerTextAsync());

        passo65 = "motivo obrigatório";
        await jr65.Locator("#rn-gravar").ClickAsync();
        await Janela65("informe o motivo", "OK");
        await jr65.Locator("#rn-motivo").FillAsync("Teste automatico das telas");

        passo65 = "trocar uma data";
        var nova65 = await pagina.EvaluateAsync<string>("() => { const c = document.querySelectorAll('#rn-novas input[type=date]')[2]; const d = new Date(c.value + 'T12:00:00'); d.setDate(d.getDate() + 5); return d.toISOString().substring(0, 10); }");
        await jr65.Locator("#rn-novas input[type=date]").Nth(2).FillAsync(nova65);
        await jr65.Locator("#rn-novas input[type=date]").Nth(2).DispatchEventAsync("change");
        await pagina.WaitForTimeoutAsync(800);
        if (await jr65.Locator("#rn-novas input[type=date]").Nth(2).InputValueAsync() != nova65) throw new Exception("a data trocada se perdeu");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta65, "P40_renegociar.png") });

        passo65 = "celular";
        await pagina.SetViewportSizeAsync(390, 800);
        await pagina.WaitForTimeoutAsync(500);
        var sobra65 = await pagina.EvaluateAsync<int>("() => { const j = document.getElementById('janela-renegociar'); return Math.max(j.scrollWidth - j.clientWidth, document.documentElement.scrollWidth - document.documentElement.clientWidth); }");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta65, "P40_renegociar_celular.png") });
        await pagina.SetViewportSizeAsync(1366, 768);
        if (sobra65 > 1) throw new Exception("no celular a janela rola para o lado: " + sobra65 + " px");

        passo65 = "gravar";
        await jr65.Locator("#rn-gravar").ClickAsync();
        await Janela65("Total do acordo: 93,00", "Renegociar");
        await Janela65("gravada: 3 vez(es)", "OK");
        await pagina.Locator("#avisos-renegociacao .aviso-faixa").WaitForAsync(new() { Timeout = 20000 });
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        var faixa65 = await pagina.Locator("#avisos-renegociacao").InnerTextAsync();
        if (!faixa65.Contains("90,00 mais 3,00") || !faixa65.Contains("lançamento nº " + id65)) throw new Exception("faixa da ficha nova: " + faixa65);
        if (!(await pagina.Locator("#aba-parcelas").InnerTextAsync()).Contains("(3)")) throw new Exception("a ficha nova não tem 3 parcelas");
        if (!await pagina.Locator("#botao-gravar").IsHiddenAsync()) throw new Exception("a ficha da renegociação deixou alterar");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta65, "P40_ficha_nova.png") });
        passo65 = "demonstrativo em PDF";
        var pdf65 = await pagina.RunAndWaitForDownloadAsync(async () => await pagina.Locator("#avisos-renegociacao button", new() { HasText = "Baixar demonstrativo" }).ClickAsync(), new() { Timeout = 30000 });
        var arq65 = Path.Combine(pasta65, "P40_demonstrativo.pdf");
        await pdf65.SaveAsAsync(arq65);
        if (new FileInfo(arq65).Length < 3000 || !pdf65.SuggestedFilename.StartsWith("Renegociacao_")) throw new Exception("demonstrativo: " + pdf65.SuggestedFilename + ", " + new FileInfo(arq65).Length + " bytes");
        if (await pagina.Locator("#avisos-renegociacao button", new() { HasText = "Imprimir demonstrativo" }).CountAsync() != 1) throw new Exception("sem o botão de imprimir o demonstrativo");

        passo65 = "ficha antiga";
        await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + id65 + "#parcelas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#linhas-parcelas", new() { HasText = "Renegociada" }).WaitForAsync(new() { Timeout = 10000 });
        await pagina.Locator("#aba-baixas").ClickAsync();
        if (!(await pagina.Locator("#linhas-baixas").InnerTextAsync()).Contains("Renegociação")) throw new Exception("a aba Baixas não diz que foi renegociação");
        if (await pagina.Locator("#linhas-baixas button", new() { HasText = "Estornar" }).CountAsync() != 0) throw new Exception("ofereceu Estornar na baixa da renegociação");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta65, "P40_ficha_antiga.png") });

        passo65 = "listas";
        await pagina.EvaluateAsync("() => { for (const k of Object.keys(localStorage)) if (k.startsWith('cmj.fin.lista.')) localStorage.removeItem(k); }");
        await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R&situacao=PAGA&visao=PARCELA&idEmpresa=&idPessoa=&idCentroCusto=&pendencia=", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#texto").FillAsync("Teste das telas P40");
        await pagina.Locator("#linhas .situacao", new() { HasText = "Renegociada" }).First.WaitForAsync(new() { Timeout = 15000 });

        passo65 = "desfazer pela ficha";
        await pagina.GotoAsync(endereco + "/fin/lancamento.html?tipo=R&id=" + id65 + "#parcelas", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator("#avisos-renegociacao button", new() { HasText = "Desfazer renegociação" }).ClickAsync();
        var jd65 = pagina.Locator("dialog.janela[open]", new() { HasText = "Desfazer a renegociação" });
        await jd65.Locator("textarea").FillAsync("Teste automatico das telas");
        await jd65.Locator("button", new() { HasText = "Desfazer" }).Last.ClickAsync();
        await Janela65("desfeita. A parcela antiga voltou", "OK");
        await pagina.Locator("#avisos-renegociacao", new() { HasText = "desfeita em" }).WaitForAsync(new() { Timeout = 20000 });
        if (await pagina.Locator("#linhas-parcelas button", new() { HasText = "Receber" }).CountAsync() != 2) throw new Exception("a parcela antiga não voltou a ficar em aberto");
        passo65 = "movimentação do cliente";
        // parcela vencida de verdade do LOCAL: só a prévia (multa e juros calculados), sem gravar
        var cliente65 = await pagina.EvaluateAsync<string>("""
            async () => {
              const v = (await Api.get('/api/fin/lancamentos', { tipo: 'R', visao: 'PARCELA', situacao: 'VENCIDA', porPagina: 100 })).dados || [];
              for (const l of v.filter((x) => x.ID_PESSOA && !x.PREVISAO && x.DIAS_ATRASO > 5 && x.INTEGRACAO !== 'SO_CONTABIL')) {
                const r = await Api.get('/api/fin/renegociacoes/parcelas', { idParcela: l.ID_PARCELA });
                if (r.sucesso && (r.dados || []).some((p) => p.ID_PARCELA === l.ID_PARCELA && !p.MOTIVO)) return String(l.ID_PESSOA);
              }
              return '';
            }
            """);
        if (cliente65 == "") Console.WriteLine("       P40: sem parcela vencida no LOCAL; a janela pela movimentação não foi testada");
        else
        {
            await pagina.GotoAsync(endereco + "/cad/pessoa.html?id=" + cliente65 + "#movimentacao", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
            await pagina.Locator("button:visible", new() { HasText = "Renegociar" }).First.ClickAsync();
            await jr65.WaitForAsync(new() { Timeout = 10000 });
            await pagina.WaitForFunctionAsync("() => { const t = document.querySelector('#rn-totais'); return t && /de atraso/.test(t.textContent) && Util.lerMoeda(document.querySelector('#rn-multa').value) > 0; }", null, new() { Timeout = 15000 });
            await pagina.ScreenshotAsync(new() { Path = Path.Combine(pasta65, "P40_movimentacao.png") });
            await jr65.Locator("button", new() { HasText = "Cancelar" }).ClickAsync();
            await jr65.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 5000 });
        }
        await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await Limpar65();
        var motivo65 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo65.Length == 0, "renegociação com juros (P40): prévia, multa com motivo, trocar data, celular, gravar, demonstrativo em PDF, fichas, lista e desfazer", motivo65);
    }
    catch (Exception erro)
    {
        await pagina.SetViewportSizeAsync(1366, 768);
        await Foto("falha_rotinas_renegociacao_p40");
        try { await pagina.GotoAsync(endereco + "/fin/lancamentos.html?tipo=R"); await Limpar65(); } catch (Exception e2) { Console.WriteLine("       limpeza do P40: " + e2.Message.Split('\n')[0]); }
        Linha(false, "renegociação com juros P40 (passo: " + passo65 + ")", erro.Message.Split('\n')[0]);
    }
}

// ---------------------------------------------------------------- Conferência diária (P25b, 24/12/2026)
// Conferir agora; casos separados pela regra, com link; ignorar pede motivo; o ignorado aparece em Ignorados e volta com Reabrir;
// saída em Excel; celular. Termina como começou (o caso ignorado é reaberto).
{
    errosJs.Clear();
    errosApi.Clear();
    var passo63 = "abrir";
    try
    {
        var pastaSaida63 = config.TryGetProperty("pastaSaida", out var ps63) ? ps63.GetString()! : pastaFotos;
        await pagina.GotoAsync(endereco + "/fin/conferencia.html", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (!(await pagina.Locator("#caminho").InnerTextAsync()).Contains("FIN-0017") && await pagina.EvaluateAsync<string>("() => document.body.dataset.codigoTela || ''") != "FIN-0017") throw new Exception("sem o código FIN-0017");
        passo63 = "conferir agora";
        await pagina.Locator("#botao-conferir").ClickAsync();
        var ok63 = pagina.Locator("dialog[open]", new() { HasText = "Conferência feita" });
        await ok63.WaitForAsync(new() { Timeout = 60000 });
        await ok63.Locator("button", new() { HasText = "OK" }).ClickAsync();
        await pagina.Locator("#linhas .linha-grupo").First.WaitForAsync(new() { Timeout = 15000 });
        var casos63 = await pagina.Locator("#linhas tr[data-id]").CountAsync();
        if (casos63 == 0) throw new Exception("nenhum caso na lista");
        if (!(await pagina.Locator("#linhas .conferencia-caso a").First.GetAttributeAsync("href") ?? "").StartsWith("/fin/lancamento.html?tipo=")) throw new Exception("o caso não abre o lançamento");
        try { await pagina.WaitForFunctionAsync("() => (document.querySelector('#linhas .linha-grupo')?.innerText || '').includes('nº 2')", null, new() { Timeout = 5000 }); } catch (TimeoutException) { } // o número é posto logo depois da lista
        if (!(await pagina.Locator("#linhas .linha-grupo").First.InnerTextAsync()).Contains("nº 2")) throw new Exception("a regra não mostra o número do parâmetro");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pastaSaida63, "P25_conferencia.png"), FullPage = true });
        passo63 = "filtros";
        await pagina.Locator("#regra").SelectOptionAsync("VENC_EMISSAO");
        if (await pagina.Locator("#linhas .linha-grupo").CountAsync() != 1) throw new Exception("o filtro não separou uma regra só");
        passo63 = "ignorar";
        var id63 = await pagina.Locator("#linhas tr[data-id]").Last.GetAttributeAsync("data-id");
        await pagina.Locator("#linhas input[data-id='" + id63 + "']").CheckAsync();
        await pagina.Locator("#marcadas-ignorar").ClickAsync();
        var jan63 = pagina.Locator("dialog[open]", new() { HasText = "Ignorar o caso?" });
        await jan63.WaitForAsync(new() { Timeout = 10000 });
        await jan63.Locator("button", new() { HasText = "Ignorar" }).ClickAsync();
        if (!(await jan63.InnerTextAsync()).Contains("pelo menos 5 letras")) throw new Exception("ignorou sem pedir o motivo");
        await jan63.Locator("textarea").FillAsync("Teste automatico das telas");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pastaSaida63, "P25_ignorar.png") });
        await jan63.Locator("button", new() { HasText = "Ignorar" }).ClickAsync();
        await pagina.Locator("dialog[open]", new() { HasText = "1 caso(s) ignorado(s)" }).Locator("button", new() { HasText = "OK" }).ClickAsync();
        await pagina.Locator("#linhas tr[data-id='" + id63 + "']").WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 15000 });
        passo63 = "reabrir";
        await pagina.Locator("#situacao").SelectOptionAsync("IGNORADO");
        var lin63 = pagina.Locator("#linhas tr[data-id='" + id63 + "']");
        await lin63.WaitForAsync(new() { Timeout = 15000 });
        if (!(await lin63.InnerTextAsync()).Contains("Teste automatico das telas")) throw new Exception("o motivo não aparece");
        await lin63.Locator("input").CheckAsync();
        await pagina.Locator("#marcadas-reabrir").ClickAsync();
        await pagina.Locator("dialog[open]", new() { HasText = "Reabrir?" }).Locator("button", new() { HasText = "Reabrir" }).ClickAsync();
        await pagina.Locator("dialog[open]", new() { HasText = "1 caso(s) reaberto(s)" }).Locator("button", new() { HasText = "OK" }).ClickAsync();
        await lin63.WaitForAsync(new() { State = WaitForSelectorState.Detached, Timeout = 15000 });
        passo63 = "excel";
        await pagina.Locator("#situacao").SelectOptionAsync("ABERTO");
        await pagina.Locator("#linhas tr[data-id='" + id63 + "']").WaitForAsync(new() { Timeout = 15000 });
        await pagina.Locator("#botao-saidas").ClickAsync();
        var d63 = await pagina.RunAndWaitForDownloadAsync(() => pagina.Locator("[role=menuitem]", new() { HasText = "Excel" }).ClickAsync(), new() { Timeout = 60000 });
        if (!d63.SuggestedFilename.EndsWith(".xlsx")) throw new Exception("a saída não é Excel: " + d63.SuggestedFilename);
        passo63 = "celular";
        await pagina.SetViewportSizeAsync(390, 800);
        await pagina.WaitForTimeoutAsync(800);
        var larga63 = await pagina.EvaluateAsync<string>("() => [...document.querySelectorAll('body *')].filter((e) => e.getBoundingClientRect().right > innerWidth + 1 && !e.closest('.rolagem')).slice(0, 4).map((e) => e.tagName + '.' + e.className + '#' + e.id).join(' | ')");
        var sobra63 = await pagina.EvaluateAsync<int>("() => document.documentElement.scrollWidth - document.documentElement.clientWidth");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pastaSaida63, "P25_celular.png") });
        await pagina.SetViewportSizeAsync(1366, 768);
        if (sobra63 > 1) throw new Exception("no celular a página rola para o lado: " + sobra63 + " px " + larga63);
        var motivo63 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo63.Length == 0, "conferência diária (P25): conferir agora, " + casos63 + " caso(s), ignorar com motivo, reabrir, Excel, celular", motivo63);
    }
    catch (Exception erro) { await pagina.SetViewportSizeAsync(1366, 768); await Foto("falha_conferencia_p25"); Linha(false, "conferência diária P25 (passo: " + passo63 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- Fechamento contábil do mês (P31c, 24/12/2026)
// nov/2026: um quadro por empresa, abre os casos do primeiro item, baixa o pacote e confere o conteúdo, a janela de fechar
// com pendência exige o motivo e o Cancelar não fecha. Só grava um anexo de teste, que é excluído em seguida.
{
    errosJs.Clear();
    errosApi.Clear();
    var passo62 = "abrir";
    try
    {
        var pastaSaida62 = config.TryGetProperty("pastaSaida", out var ps62) ? ps62.GetString()! : pastaFotos;
        await pagina.GotoAsync(endereco + "/fin/fechamento.html?mes=2026-11", new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        await pagina.Locator(".fechamento-empresa").First.WaitForAsync(new() { Timeout = 30000 });
        var emp62 = await pagina.Locator(".fechamento-empresa").CountAsync();
        if (!(await pagina.Locator("#caminho").InnerTextAsync()).Contains("FIN-0016") && await pagina.EvaluateAsync<string>("() => document.body.dataset.codigoTela || ''") != "FIN-0016") throw new Exception("sem o código FIN-0016");
        passo62 = "casos";
        var q62 = pagina.Locator(".fechamento-empresa", new() { Has = pagina.Locator(".situacao-pendente") }).First;
        await q62.Locator(".fechamento-abrir").First.ClickAsync();
        await q62.Locator(".fechamento-caso").First.WaitForAsync(new() { Timeout = 15000 });
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pastaSaida62, "P31_fechamento_claro.png"), FullPage = true });
        passo62 = "anexar para o pacote";
        // um arquivo num pagamento do mês, para conferir que ele vai no pacote (é excluído no fim)
        var idEmp62 = await q62.GetAttributeAsync("data-empresa");
        var anexo62 = await pagina.EvaluateAsync<string>(@"async (emp) => {
            const c = await (await fetch('/api/fin/fechamento/' + emp + '/casos?mes=2026-11-01&item=SEM_ARQUIVO', { headers: { 'X-CMJ': '1' } })).json();
            if (!c.dados || !c.dados.length) return 'sem caso';
            const f = new FormData();
            f.append('item', 'FIN_PAGAR'); f.append('tabela', 'FIN.Lancamento'); f.append('idRegistro', c.dados[0].ID_REGISTRO); f.append('codigoTipo', 'NOTA_FISCAL');
            f.append('descricao', 'Teste automatico das telas'); f.append('arquivo', new Blob(['%PDF-1.4 teste das telas ' + Date.now()], { type: 'application/pdf' }), 'nota_teste.pdf');
            const r = await (await fetch('/api/sis/anexos', { method: 'POST', headers: { 'X-CMJ': '1' }, body: f })).json();
            if (!r.sucesso) return 'recusou: ' + r.mensagem;
            const l = await (await fetch('/api/sis/anexos?item=FIN_PAGAR&tabela=FIN.Lancamento&idRegistro=' + c.dados[0].ID_REGISTRO, { headers: { 'X-CMJ': '1' } })).json();
            return String(((l.dados || []).find((a) => a.NOME_ORIGINAL === 'nota_teste.pdf') || {}).ID_ANEXO);
        }", idEmp62);
        if (!long.TryParse(anexo62, out _)) throw new Exception("anexo de teste: " + anexo62);
        passo62 = "pacote";
        var d62 = await pagina.RunAndWaitForDownloadAsync(() => q62.Locator("button", new() { HasText = "Baixar pacote do mês" }).ClickAsync(), new() { Timeout = 120000 });
        var z62 = Path.Combine(pastaSaida62, "Contabilidade_teste.zip");
        await d62.SaveAsAsync(z62);
        using (var zip62 = System.IO.Compression.ZipFile.OpenRead(z62))
        {
            var nomes62 = zip62.Entries.Select(e => e.FullName).ToList();
            if (!nomes62.Any(n => n.StartsWith("0_Indice"))) throw new Exception("pacote sem índice: " + string.Join(", ", nomes62));
            if (nomes62.Count(n => n.StartsWith("5_Documentos/Pagamentos/2026-11-") && n.EndsWith(".pdf")) != 1) throw new Exception("pacote sem o arquivo anexado: " + string.Join(", ", nomes62));
            if (!nomes62.Any(n => n.StartsWith("1_Livro_caixa"))) throw new Exception("pacote sem livro caixa: " + string.Join(", ", nomes62));
        }
        passo62 = "excluir o anexo de teste";
        var ex62 = await pagina.EvaluateAsync<string>("async (id) => { const r = await Api.post('/api/sis/anexos/' + id + '/excluir', { item: 'FIN_PAGAR', motivo: 'Teste automatico das telas' }); return r.sucesso ? '' : r.mensagem; }", anexo62);
        if (ex62 != "") throw new Exception("excluir o anexo: " + ex62);
        passo62 = "fechar com pendência";
        await q62.Locator("button", new() { HasText = "Fechar o mês" }).ClickAsync();
        var jan62 = pagina.Locator("dialog[open]", new() { HasText = "Fechar com pendência?" });
        await jan62.WaitForAsync(new() { Timeout = 15000 });
        await jan62.Locator("button", new() { HasText = "Fechar o mês" }).ClickAsync();
        if (!(await jan62.InnerTextAsync()).Contains("pelo menos 5 letras")) throw new Exception("fechou sem pedir o motivo");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pastaSaida62, "P31_fechar_pendencia.png") });
        await jan62.Locator("button", new() { HasText = "Cancelar" }).ClickAsync();
        if (await q62.Locator(".situacao-pendente").CountAsync() != 1) throw new Exception("o Cancelar mudou a situação");
        passo62 = "celular";
        await pagina.SetViewportSizeAsync(390, 800);
        await pagina.WaitForTimeoutAsync(300);
        var sobra62 = await pagina.EvaluateAsync<int>("() => document.documentElement.scrollWidth - document.documentElement.clientWidth");
        await pagina.ScreenshotAsync(new() { Path = Path.Combine(pastaSaida62, "P31_fechamento_celular.png"), FullPage = true });
        await pagina.SetViewportSizeAsync(1366, 768);
        if (sobra62 > 1) throw new Exception("no celular a página rola para o lado: " + sobra62 + " px");
        var motivo62 = errosJs.Count > 0 ? "erro de JavaScript: " + errosJs[0] : (errosApi.Count > 0 ? "API respondeu " + errosApi[0] : "");
        Linha(motivo62.Length == 0, "fechamento contábil (P31): " + emp62 + " empresa(s), casos, pacote do mês, fechar pede motivo, celular", motivo62);
    }
    catch (Exception erro) { await Foto("falha_fechamento_p31"); Linha(false, "fechamento contábil P31 (passo: " + passo62 + ")", erro.Message.Split('\n')[0]); }
}

// ---------------------------------------------------------------- Dois usuários na mesma ficha (PF2, 24/12/2026)
// Ficha do "Cliente Teste telas": a data lida é trocada por uma antiga (como se outra pessoa tivesse gravado no meio):
// pergunta quem mudou; cancelar não grava nada; "Gravar por cima" grava. Sem mudança no meio, grava direto.
{
    var passo61 = "achar o cliente de teste";
    try
    {
        errosJs.Clear(); errosApi.Clear();
        async Task Janela61(string titulo, string botao, string trecho = "")
        {
            var d = pagina.Locator("dialog.janela[open]", new() { HasText = titulo }).Last;
            await d.WaitForAsync(new() { Timeout = 10000 });
            if (trecho.Length > 0 && !(await d.InnerTextAsync()).Contains(trecho)) throw new Exception("janela " + titulo + " sem: " + trecho + " -> " + await d.InnerTextAsync());
            await d.GetByRole(AriaRole.Button, new() { Name = botao, Exact = true }).ClickAsync();
        }
        var achado61 = (await Api("/api/cad/pessoas?busca=" + Uri.EscapeDataString("Cliente Teste telas"))).GetProperty("dados").GetRawText();
        var m61 = System.Text.RegularExpressions.Regex.Match(achado61, "\"ID_PESSOA\":\\s*(\\d+)");
        if (!m61.Success) throw new Exception("cliente de teste nao encontrado: " + achado61[..Math.Min(200, achado61.Length)]);
        var id61 = m61.Groups[1].Value;
        var ficha61 = "/cad/pessoa.html?id=" + id61;
        string Marca61(string n) => "Teste PF2 " + n + " " + DateTime.Now.ToString("HHmmss");
        async Task Mudar61(string texto) { await pagina.Locator("#observacao").FillAsync(texto); await pagina.Locator("#botao-gravar").ClickAsync(); await Janela61("Gravar?", "Gravar"); }
        async Task<string> Gravado61() => (await Api("/api/cad/pessoas/" + id61)).GetProperty("dados").GetProperty("OBSERVACAO").GetString() ?? "";

        passo61 = "sem mudanca no meio grava direto";
        await pagina.GotoAsync(endereco + ficha61, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (!await pagina.Locator("#observacao").IsVisibleAsync()) await pagina.EvaluateAsync("() => { const p = document.getElementById('observacao').closest('[role=tabpanel]'); if (p) document.getElementById(p.getAttribute('aria-labelledby')).click(); }");
        var a61 = Marca61("A");
        await Mudar61(a61);
        await Janela61("Concluído", "OK");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        if (await Gravado61() != a61) throw new Exception("a gravacao direta nao entrou");

        passo61 = "outra pessoa mudou: cancelar";
        await pagina.GotoAsync(endereco + ficha61, new() { WaitUntil = WaitUntilState.NetworkIdle, Timeout = 30000 });
        if (!await pagina.Locator("#observacao").IsVisibleAsync()) await pagina.EvaluateAsync("() => { const p = document.getElementById('observacao').closest('[role=tabpanel]'); if (p) document.getElementById(p.getAttribute('aria-labelledby')).click(); }");
        await pagina.EvaluateAsync("(id) => Api.marcarLido('/api/cad/pessoas', 'PARCEIRO', id, '2020-01-01T00:00:00')", id61);
        var b61 = Marca61("B");
        await Mudar61(b61);
        await Janela61("A ficha mudou", "Cancelar", "alterada por");
        await Janela61("Nada foi gravado", "OK");
        if (await Gravado61() != a61) throw new Exception("cancelar gravou mesmo assim");

        passo61 = "gravar por cima";
        await Mudar61(b61);
        await Foto("visual_ficha_mudou");
        await Janela61("A ficha mudou", "Gravar por cima");
        await Janela61("Concluído", "OK");
        await pagina.WaitForLoadStateAsync(LoadState.NetworkIdle);
        if (await Gravado61() != b61) throw new Exception("gravar por cima nao gravou");
        if (errosJs.Count > 0) throw new Exception("erro de JavaScript: " + errosJs[0]);
        if (errosApi.Count > 0) throw new Exception("API respondeu " + errosApi[0]);
        Linha(true, "dois usuarios na mesma ficha (PF2): grava direto, avisa quem mudou, cancelar e gravar por cima");
    }
    catch (Exception erro)
    {
        await Foto("falha_ficha_mudou");
        Linha(false, "dois usuarios na mesma ficha PF2 (passo: " + passo61 + ")", erro.Message.Split('\n')[0]);
    }
}

// ---------------------------------------------------------------- Fim
try { await pagina.EvaluateAsync("() => fetch('/api/logout', { method: 'POST', headers: { 'X-CMJ': '1' } })"); } catch { }
Console.WriteLine(new string('=', 70));
Console.WriteLine("Conferencias: " + total + "   falhas: " + falhas + "   fim: " + DateTime.Now.ToString("dd/MM/yyyy HH:mm:ss"));
if (soUltima) { Console.WriteLine("RESULTADO: PARCIAL (so a ultima secao)"); return 2; }
Console.WriteLine(falhas == 0 ? "RESULTADO: OK" : "RESULTADO: FALHAS (" + falhas + ")");
return falhas;
