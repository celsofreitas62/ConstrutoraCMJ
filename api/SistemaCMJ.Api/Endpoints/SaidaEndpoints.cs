// =============================================================================
//  SistemaCMJ.Api - Endpoints/SaidaEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 13/12/2026 (P39a; pedido P42 do Celso)
//  Descrição : Menu "Saídas" de toda tela de consulta e relatório
//              (js/saidas.js): a tela manda o modelo do que está mostrando
//              (título, filtros, quadros, colunas e linhas já filtradas) e
//              a API devolve o arquivo ou põe o e-mail na fila.
//                POST /api/saidas/arquivo       PDF (imprimir ou baixar) ou Excel
//                POST /api/saidas/email         PDF ou Excel anexado, na fila de e-mail
//                GET  /api/saidas/destinatarios sugestões da janela de e-mail
//              Permissão (VER + IMPRIMIR/EXPORTAR/ENVIAR na tela) e registro
//              de toda saída (SIS.Saida) ficam no banco: SIS_Saida_Obter antes
//              de montar e SIS_Saida_Gravar depois (sem registro, o arquivo
//              não sai). O arquivo do e-mail fica na pasta dos anexos
//              (ANEXO_PASTA_RAIZ\Saidas\aaaa\mm) até o serviço enviar.
// =============================================================================
using System.Security.Cryptography;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record SaidaPedido(string? Tela, string? Formato, string? Acao, SaidaModelo? Modelo,
                                 string? Para, string? Cc, bool? CopiaParaMim, string? Assunto, string? Mensagem, int? IdEmpresa = null);

public static class SaidaEndpoints
{
    private const string TipoXlsx = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

    public static void Mapear(WebApplication app)
    {
        app.MapPost("/api/saidas/arquivo", Arquivo);
        app.MapPost("/api/saidas/email", Email);
        app.MapGet("/api/saidas/destinatarios", Destinatarios);
    }

    private static string Tela(SaidaPedido p, HttpContext http) =>
        Banco.Cortar((string.IsNullOrWhiteSpace(p.Tela) ? http.Request.Headers["X-Tela"].ToString() : p.Tela).Trim().TrimStart('/'), 200) ?? "";

    private sealed record Montado(string Nome, byte[] Conteudo, string Tipo, string Formato, int Linhas, string Filtros, string Titulo);

    /// <summary>Confere a permissão (banco) e monta o arquivo; devolve a recusa em texto quando não pode.</summary>
    private static async Task<(Montado? Arquivo, string Recusa, Linha? Dados)> MontarAsync(SaidaPedido p, string acao, Banco banco, Contexto usuario,
                                                                                         IConfiguration configuracao, HttpContext http)
    {
        var formato = (p.Formato ?? "").Trim().ToUpperInvariant();
        if (acao == "IMPRIMIR") formato = "PDF";
        if (formato is not ("PDF" or "XLSX")) return (null, "Escolha PDF ou Excel.", null);
        var m = p.Modelo;
        if (m is null || m.Colunas is null || m.Colunas.Count == 0) return (null, "Não há o que imprimir ou exportar nesta tela.", null);
        if (m.Colunas.Count > RelatorioSaida.MaxColunas) return (null, "Colunas demais para o relatório (máximo " + RelatorioSaida.MaxColunas + ").", null);

        var dados = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Saida_Obter", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["Tela"] = Tela(p, http),
            ["Acao"] = acao
        }, usuario, http.RequestAborted);
        if (!dados.Bool("SUCESSO")) return (null, dados.Texto("MENSAGEM"), null);

        var linhas = RelatorioSaida.Linhas(m);
        if (linhas.Count > RelatorioSaida.MaxLinhasPlanilha)
            return (null, "Linhas demais (" + linhas.Count.ToString("N0") + "). Filtre mais antes de exportar.", null);
        var maxPdf = dados.Int("PDF_MAX_LINHAS") ?? 3000;
        if (formato == "PDF" && maxPdf > 0 && linhas.Count > maxPdf)
            return (null, "São " + linhas.Count.ToString("N0") + " linhas, mais que o limite de " + maxPdf.ToString("N0")
                          + " para PDF e impressão. Use o Excel ou filtre mais.", null);

        var id = Identidade(dados, configuracao);

        var titulo = (m.Titulo ?? "").Trim();
        if (titulo == "") titulo = id.TelaNome;
        m = m with { Titulo = titulo };
        var baseNome = RelatorioSaida.NomeSeguro(string.IsNullOrWhiteSpace(m.Arquivo) ? titulo : m.Arquivo!) + "_" + DateTime.Now.ToString("yyyy-MM-dd_HHmm");
        var conteudo = formato == "PDF" ? RelatorioSaida.Pdf(m, linhas, id) : RelatorioSaida.Planilha(m, linhas, id);
        var arquivo = new Montado(baseNome + (formato == "PDF" ? ".pdf" : ".xlsx"), conteudo, formato == "PDF" ? "application/pdf" : TipoXlsx,
                                  formato, linhas.Count(l => !l.Subtotal), RelatorioSaida.Filtros(m), titulo);
        return (arquivo, "", dados);
    }

    /// <summary>Cabeçalho e rodapé a partir da linha do SIS_Saida_Obter (também no recibo, ReciboEndpoints).</summary>
    internal static SaidaIdentidade Identidade(Linha dados, IConfiguration configuracao) => new(
        dados.Texto("RAZAO_SOCIAL"), dados.Texto("CNPJ"), dados.Texto("USUARIO_NOME"), dados.Texto("TELA_NOME"), dados.Texto("CODIGO_CURTO"),
        dados.Texto("SISTEMA_NOME"), dados.Texto("COR_PRINCIPAL"), Logo(dados, configuracao), dados.Bool("AMBIENTE_TESTE"));

    /// <summary>Logomarca horizontal (pasta de identidade ou a reserva da configuração); só PNG/JPG, que o PDF aceita.</summary>
    private static string? Logo(Linha dados, IConfiguration configuracao)
    {
        var nome = dados.Texto("LOGO_ARQUIVO");
        var ext = Path.GetExtension(nome).ToLowerInvariant();
        if (nome == "" || Path.GetFileName(nome) != nome || ext is not (".png" or ".jpg" or ".jpeg")) return null;
        foreach (var pasta in new[] { dados.Texto("IDENTIDADE_PASTA"), configuracao["Identidade:PastaReserva"] ?? "" }.Where(x => x.Length > 0))
        {
            var caminho = Path.Combine(pasta, nome);
            if (File.Exists(caminho)) return caminho;
        }
        return null;
    }

    private static Dictionary<string, object?> Registro(SaidaPedido p, string acao, Montado a, Contexto usuario, HttpContext http) => new()
    {
        ["IdUsuario"] = usuario.IdUsuario,
        ["Tela"] = Tela(p, http),
        ["Acao"] = acao,
        ["Formato"] = a.Formato,
        ["Titulo"] = Banco.Cortar(a.Titulo, 200) ?? "",
        ["Filtros"] = Banco.Cortar(a.Filtros, 1000) ?? "",
        ["QtdLinhas"] = a.Linhas,
        ["Arquivo"] = a.Nome,
        ["Tamanho"] = (long)a.Conteudo.Length,
        ["Hash"] = Convert.ToHexString(SHA256.HashData(a.Conteudo))
    };

    private static Task<IResult> Arquivo(SaidaPedido p, HttpContext http, Banco banco, IConfiguration configuracao, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var acao = (p.Acao ?? "").Trim().ToUpperInvariant() == "IMPRIMIR" ? "IMPRIMIR" : "EXPORTAR";
            var (a, recusa, _) = await MontarAsync(p, acao, banco, usuario, configuracao, http);
            if (a is null) return Resposta.Atencao(recusa);
            var reg = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Saida_Gravar", Registro(p, acao, a, usuario, http), usuario, http.RequestAborted);
            if (!reg.Bool("SUCESSO")) return Resposta.Atencao(reg.Texto("MENSAGEM"));
            return Results.File(a.Conteudo, a.Tipo, a.Nome);
        });

    private static Task<IResult> Email(SaidaPedido p, HttpContext http, Banco banco, IConfiguration configuracao, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (string.IsNullOrWhiteSpace(p.Para)) return Resposta.Atencao("Informe pelo menos um destinatário no campo \"Para\".");
            var (a, recusa, dados) = await MontarAsync(p, "ENVIAR", banco, usuario, configuracao, http);
            if (a is null || dados is null) return Resposta.Atencao(recusa);

            var raiz = dados.Texto("PASTA_ANEXOS").Trim();
            if (raiz.Length == 0) return Resposta.Atencao(SemPastaAnexos);
            var caminho = await GuardarAnexoAsync(raiz, a.Nome, a.Conteudo, http.RequestAborted);
            try
            {
                var parametros = Registro(p, "ENVIAR", a, usuario, http);
                parametros["Para"] = Banco.Cortar(p.Para?.Trim(), 2000) ?? "";
                parametros["Cc"] = Banco.Cortar(p.Cc?.Trim(), 2000) ?? "";
                parametros["CopiaParaMim"] = p.CopiaParaMim == true;
                parametros["Assunto"] = Banco.Cortar(p.Assunto?.Trim(), 400) ?? "";
                parametros["Mensagem"] = Banco.Cortar(p.Mensagem?.Trim(), 4000) ?? "";
                parametros["Caminho"] = caminho;
                parametros["IdEmpresa"] = p.IdEmpresa is > 0 ? p.IdEmpresa : null;   // P11: contatos no fim do e-mail
                var reg = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Saida_Gravar", parametros, usuario, http.RequestAborted);
                if (!reg.Bool("SUCESSO"))
                {
                    ApagarSemErro(caminho);
                    return Resposta.Atencao(reg.Texto("MENSAGEM"));
                }
                return Resposta.Ok(new { idEmail = reg.Long("ID_EMAIL"), arquivo = a.Nome, linhas = a.Linhas }, reg.Texto("MENSAGEM"));
            }
            catch
            {
                ApagarSemErro(caminho);
                throw;
            }
        });

    internal const string SemPastaAnexos = "A pasta dos anexos não está configurada (parâmetro ANEXO_PASTA_RAIZ).";

    /// <summary>Guarda o anexo do e-mail em ANEXO_PASTA_RAIZ\Saidas\aaaa\mm até o serviço enviar; devolve o caminho (também no recibo).</summary>
    internal static async Task<string> GuardarAnexoAsync(string raiz, string nome, byte[] conteudo, CancellationToken cancelar)
    {
        var agora = DateTime.Now;
        var pasta = Path.Combine(raiz, "Saidas", agora.ToString("yyyy"), agora.ToString("MM"));
        Directory.CreateDirectory(pasta);
        var caminho = Path.Combine(pasta, Guid.NewGuid().ToString("N") + Path.GetExtension(nome));
        await File.WriteAllBytesAsync(caminho, conteudo, cancelar);
        return caminho;
    }

    internal static void ApagarSemErro(string caminho)
    {
        try { if (File.Exists(caminho)) File.Delete(caminho); } catch { /* sobra um arquivo órfão; não atrapalha */ }
    }

    private static Task<IResult> Destinatarios(string? tela, int? idPessoa, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("SIS.SIS_Saida_Destinatarios_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Tela"] = Banco.Cortar((tela ?? http.Request.Headers["X-Tela"].ToString()).Trim().TrimStart('/'), 200) ?? "",
                ["IdPessoa"] = idPessoa is > 0 ? idPessoa : null
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });
}
