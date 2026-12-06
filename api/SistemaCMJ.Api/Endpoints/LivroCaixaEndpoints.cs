// =============================================================================
//  SistemaCMJ.Api - Endpoints/LivroCaixaEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 06/12/2026 (P33b3)
//  Descrição : Livro caixa contábil (FIN_LIVRO_CAIXA), pedido da Renata (P33b):
//                - livro (linhas) e resumo do período;
//                - entregas à contabilidade: lista e cancelar;
//                - saldos de abertura: lista e gravar (incluir, alterar, excluir).
//              A API só repassa: permissão e regras estão nas procedures
//              FIN_Livro_*.
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record LivroEntregaCancelarPedido(string? Motivo);

public sealed record LivroAberturaPedido(int? IdAbertura, int? IdEmpresa, int? IdConta, DateOnly? DtAbertura, decimal? Valor, string? Observacao, bool Excluir = false);

public static class LivroCaixaEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/livro-caixa", Listar);
        app.MapGet("/api/fin/livro-caixa/resumo", Resumo);
        app.MapGet("/api/fin/livro-caixa/entregas", Entregas);
        app.MapPost("/api/fin/livro-caixa/entregas/{id:int}/cancelar", EntregaCancelar);
        app.MapGet("/api/fin/livro-caixa/aberturas", Aberturas);
        app.MapPost("/api/fin/livro-caixa/aberturas", AberturaGravar);
    }

    private static string? LerModo(string? modo)
    {
        var m = modo?.Trim().ToUpperInvariant();
        return string.IsNullOrEmpty(m) ? null : Banco.Cortar(m, 10);
    }

    internal static Task<List<Linha>> LinhasAsync(Banco banco, Contexto usuario, int? idEmpresa, DateOnly? de, DateOnly? ate, int? idConta,
                                                  bool ocultarEstornados, string? texto, string? modo, CancellationToken ct) =>
        banco.ExecutarAsync("FIN.FIN_Livro_Caixa_Listar", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
            ["DtDe"] = de,
            ["DtAte"] = ate,
            ["IdConta"] = idConta is > 0 ? idConta : null,
            ["OcultarEstornados"] = ocultarEstornados,
            ["Texto"] = Banco.Cortar(texto?.Trim(), 100),
            ["Modo"] = LerModo(modo)
        }, usuario, ct);

    internal static Task<List<Linha>> ResumoAsync(Banco banco, Contexto usuario, int? idEmpresa, DateOnly? de, DateOnly? ate, string? modo, CancellationToken ct) =>
        banco.ExecutarAsync("FIN.FIN_Livro_Caixa_Resumo", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
            ["DtDe"] = de,
            ["DtAte"] = ate,
            ["Modo"] = LerModo(modo)
        }, usuario, ct);

    private static Task<IResult> Listar(int? idEmpresa, DateOnly? de, DateOnly? ate, int? idConta, bool? ocultarEstornados, string? texto, string? modo,
                                        HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await LinhasAsync(banco, usuario, idEmpresa, de, ate, idConta, ocultarEstornados == true, texto, modo, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Resumo(int? idEmpresa, DateOnly? de, DateOnly? ate, string? modo, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await ResumoAsync(banco, usuario, idEmpresa, de, ate, modo, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Entregas(int? idEmpresa, int? meses, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Livro_Entrega_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
                ["Meses"] = meses ?? 24
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> EntregaCancelar(int id, LivroEntregaCancelarPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Livro_Entrega_Cancelar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEntrega"] = id,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400) ?? ""
            }, usuario, http.RequestAborted);
            if (!linha.Bool("SUCESSO")) return Resposta.Atencao(linha.Texto("MENSAGEM"));
            return Resposta.Ok(linha, linha.Texto("MENSAGEM"));
        });

    private static Task<IResult> Aberturas(int? idEmpresa, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Livro_Abertura_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> AberturaGravar(LivroAberturaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Livro_Abertura_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdAbertura"] = p.IdAbertura is > 0 ? p.IdAbertura : null,
                ["IdEmpresa"] = p.IdEmpresa is > 0 ? p.IdEmpresa : null,
                ["IdConta"] = p.IdConta is > 0 ? p.IdConta : null,
                ["DtAbertura"] = p.DtAbertura,
                ["Valor"] = p.Valor,
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 400) ?? "",
                ["Excluir"] = p.Excluir
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(linha);
        });
}
