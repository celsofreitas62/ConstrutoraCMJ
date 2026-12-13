// =============================================================================
//  SistemaCMJ.Api - Endpoints/CustoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 13/12/2026 (P39c)
//  Descrição : Custo por empresa/obra (FIN_CUSTO), o "Custo empresa fornec."
//              do Access que a Renata usa no fechamento do mês:
//                GET /api/fin/custo/alvos   empresas e obras dos filtros
//                GET /api/fin/custo/resumo  Anterior, No período e Total
//                GET /api/fin/custo         linhas (visao = ANALITICO ou SINTETICO)
//              Imprimir, PDF, Excel e e-mail pelo menu Saídas (SaidaEndpoints).
//              Regras e permissão nas procedures FIN_Custo_*.
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public static class CustoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/custo/alvos", Alvos);
        app.MapGet("/api/fin/custo/resumo", Resumo);
        app.MapGet("/api/fin/custo", Listar);
    }

    private static Dictionary<string, object?> Filtros(Contexto usuario, int? idEmpresa, int? idCentro, DateOnly? de, DateOnly? ate) => new()
    {
        ["IdUsuario"] = usuario.IdUsuario,
        ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
        ["IdCentro"] = idCentro is > 0 ? idCentro : null,
        ["DtDe"] = de,
        ["DtAte"] = ate
    };

    private static Task<IResult> Alvos(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Custo_Alvos_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Resumo(int? idEmpresa, int? idCentro, DateOnly? de, DateOnly? ate, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Custo_Resumo", Filtros(usuario, idEmpresa, idCentro, de, ate), usuario, http.RequestAborted);
            return Resposta.Ok(linha);
        });

    private static Task<IResult> Listar(int? idEmpresa, int? idCentro, DateOnly? de, DateOnly? ate, string? visao, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var p = Filtros(usuario, idEmpresa, idCentro, de, ate);
            p["Visao"] = (visao ?? "").Trim().ToUpperInvariant() == "SINTETICO" ? "SINTETICO" : "ANALITICO";
            var linhas = await banco.ExecutarAsync("FIN.FIN_Custo_Listar", p, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });
}
