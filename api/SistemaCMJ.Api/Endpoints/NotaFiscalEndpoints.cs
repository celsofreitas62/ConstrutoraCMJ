// =============================================================================
//  SistemaCMJ.Api - Endpoints/NotaFiscalEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 13/12/2026 (P44b / P46)
//  Descrição : Notas fiscais recebidas (FIN_NOTAS_FISCAIS), a "Relação das
//              Notas Fiscais Recebidas no Período" do Access, que a Renata
//              manda ao contador:
//                GET /api/fin/notas-fiscais/alvos  empresas e obras dos filtros
//                GET /api/fin/notas-fiscais        linhas do período
//              Imprimir, PDF, Excel e e-mail pelo menu Saídas (SaidaEndpoints).
//              Regras e permissão nas procedures.
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public static class NotaFiscalEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/notas-fiscais/alvos", Alvos);
        app.MapGet("/api/fin/notas-fiscais", Listar);
    }

    private static Task<IResult> Alvos(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Custo_Alvos_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario, ["Tela"] = "FIN_NOTAS_FISCAIS" }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Listar(int? idEmpresa, int? idCentro, DateOnly? de, DateOnly? ate, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Nota_Fiscal_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
                ["IdCentro"] = idCentro is > 0 ? idCentro : null,
                ["DtDe"] = de,
                ["DtAte"] = ate
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });
}
