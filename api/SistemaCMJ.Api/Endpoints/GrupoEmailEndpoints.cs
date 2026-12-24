// =============================================================================
//  SistemaCMJ.Api - Endpoints/GrupoEmailEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (P53)
//  Descrição : Tela "Grupos de e-mail" (SIS_GRUPO_EMAIL, SIS-0012): quem
//              recebe os e-mails internos do sistema. A API só repassa:
//              permissão e conferência dos endereços estão nas procedures.
//                GET  /api/sis/grupos-email   lista, com os endereços e onde
//                                             cada grupo é usado
//                POST /api/sis/grupos-email   inclui (sem id) ou altera
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record GrupoEmailPedido(int? Id, string? Codigo, string? Nome, string? Descricao, bool? Ativo, string? Destinatarios);

public static class GrupoEmailEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/sis/grupos-email", Listar);
        app.MapPost("/api/sis/grupos-email", Gravar);
    }

    private static Task<IResult> Listar(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("SIS.SIS_Grupo_Email_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Gravar(GrupoEmailPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            // a lista gravada fica igual à recebida: sem ela, ou sem a situação, não assume nada
            if (p.Destinatarios is null || p.Ativo is null)
                return Resposta.Atencao("Informe a situação e os endereços do grupo.");
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Grupo_Email_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdGrupoEmail"] = p.Id,
                ["Codigo"] = Banco.Cortar(p.Codigo?.Trim().ToUpperInvariant(), 30),
                ["Nome"] = Banco.Cortar(p.Nome?.Trim(), 80),
                ["Descricao"] = Banco.Cortar(p.Descricao?.Trim(), 400),
                ["Ativo"] = p.Ativo.Value,
                ["Destinatarios"] = p.Destinatarios
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(linha);
        });
}
