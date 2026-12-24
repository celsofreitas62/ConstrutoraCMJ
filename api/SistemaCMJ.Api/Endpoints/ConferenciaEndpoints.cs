// =============================================================================
//  SistemaCMJ.Api - Endpoints/ConferenciaEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (P25b)
//  Descrição : Tela "Conferência diária" (FIN_CONFERENCIA, FIN-0017). A API só
//              repassa: regras e permissão estão nas procedures FIN_Conferencia_*.
//                GET  /api/fin/conferencia            casos (situacao = ABERTO,
//                                                     RESOLVIDO, IGNORADO, TODOS)
//                GET  /api/fin/conferencia/situacao   última conferência e contagens
//                POST /api/fin/conferencia            acao CONFERIR, IGNORAR (com
//                                                     motivo) ou REABRIR
// =============================================================================
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record ConferenciaPedido(string? Acao, long[]? Ids, string? Motivo);

public static class ConferenciaEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/conferencia", Listar);
        app.MapGet("/api/fin/conferencia/situacao", Situacao);
        app.MapPost("/api/fin/conferencia", Gravar);
    }

    private static Task<IResult> Listar(string? situacao, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Conferencia_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Situacao"] = string.IsNullOrWhiteSpace(situacao) ? "ABERTO" : Banco.Cortar(situacao.Trim(), 10)
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Situacao(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Conferencia_Situacao_Obter",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            return Resposta.Ok(linha);
        });

    private static Task<IResult> Gravar(ConferenciaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            if (p.Ids is { Length: > 5000 })
                return Resposta.Atencao("Escolha até 5.000 casos de cada vez.");
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Conferencia_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Acao"] = Banco.Cortar(p.Acao?.Trim(), 10),
                ["Ids"] = p.Ids is null ? null : JsonSerializer.Serialize(p.Ids),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400)
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(linha);
        });
}
