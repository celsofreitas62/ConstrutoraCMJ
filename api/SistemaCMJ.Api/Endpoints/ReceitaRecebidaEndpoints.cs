// =============================================================================
//  SistemaCMJ.Api - Endpoints/ReceitaRecebidaEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 19/12/2026 (R16 da Renata, M4b)
//  Descrição : Receitas recebidas no mês (FIN_RECEITAS_RECEBIDAS), a planilha
//              mensal por empresa que a Renata manda ao fiscal do contador:
//                GET /api/fin/receitas-recebidas/empresas  empresas do filtro
//                GET /api/fin/receitas-recebidas           linhas do mês
//              Imprimir, PDF, Excel e e-mail pelo menu Saídas (SaidaEndpoints).
//              Regras e permissão nas procedures.
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public static class ReceitaRecebidaEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/receitas-recebidas/empresas", Empresas);
        app.MapGet("/api/fin/receitas-recebidas", Listar);
    }

    private static Task<IResult> Empresas(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Custo_Alvos_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario, ["Tela"] = "FIN_RECEITAS_RECEBIDAS" }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Listar(int? idEmpresa, short? ano, byte? mes, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Receitas_Recebidas_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
                ["Ano"] = ano,
                ["Mes"] = mes
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });
}
