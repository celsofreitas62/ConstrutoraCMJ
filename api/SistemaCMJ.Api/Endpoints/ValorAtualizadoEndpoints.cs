// =============================================================================
//  SistemaCMJ.Api - Endpoints/ValorAtualizadoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 13/12/2026 (P44e / P41)
//  Descrição : Valor atualizado das parcelas de um lançamento a receber
//              (correção pelo índice, multa e juros numa data), só simulação:
//                GET /api/fin/lancamentos/{id}/valor-atualizado
//                    ?data=&soVencidas=&multa=&juros=&mesPartida=
//              Regras e permissão em FIN.FIN_Valor_Atualizado_Listar.
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public static class ValorAtualizadoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/lancamentos/{id:long}/valor-atualizado", Listar);
    }

    private static Task<IResult> Listar(long id, DateOnly? data, bool? soVencidas, decimal? multa, decimal? juros, DateOnly? mesPartida,
                                        HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Valor_Atualizado_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdLancamento"] = id,
                ["DtCalculo"] = data,
                ["SoVencidas"] = soVencidas ?? true,
                ["MultaPerc"] = multa,
                ["JurosMesPerc"] = juros,
                ["MesPartida"] = mesPartida
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });
}
