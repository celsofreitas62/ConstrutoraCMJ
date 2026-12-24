// =============================================================================
//  SistemaCMJ.Api - Endpoints/RotinaEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (P52a, com o P19)
//  Descrição : Tela "Rotinas automáticas" (SIS_ROTINA, SIS-0005, só o
//              administrador geral). A API só repassa: permissão, conferência
//              da agenda e próxima execução estão nas procedures SIS_Rotina_*.
//                GET  /api/sis/rotinas            lista, com a agenda, a última
//                                                 e a próxima execução e quem
//                                                 recebe o e-mail
//                POST /api/sis/rotinas/{codigo}   grava a agenda e liga/desliga
//              P52b (24/12/2026):
//                POST /api/sis/rotinas/{codigo}/executar   pede para rodar agora
//                                                 (o Agendador roda em até 1 min)
//                GET  /api/sis/rotinas/execucoes  histórico das execuções
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record RotinaPedido(bool? Ativa, string? Frequencia, int? Intervalo, string? Horario, string? DiasSemana, int? DiaMes, int? TempoLimite);

public static class RotinaEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/sis/rotinas", Listar);
        app.MapPost("/api/sis/rotinas/{codigo}", Gravar);
        app.MapPost("/api/sis/rotinas/{codigo}/executar", Executar);
        app.MapGet("/api/sis/rotinas/execucoes", Execucoes);
    }

    private static Task<IResult> Listar(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("SIS.SIS_Rotina_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Executar(string codigo, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Rotina_Executar_Agora", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Codigo"] = Banco.Cortar(codigo.Trim().ToUpperInvariant(), 40)
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(linha);
        });

    private static Task<IResult> Execucoes(string? codigo, bool? soErro, int? max, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("SIS.SIS_Rotina_Execucao_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Codigo"] = Banco.Cortar(codigo?.Trim(), 40),
                ["MaxLinhas"] = max,
                ["SoErro"] = soErro ?? false
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Gravar(string codigo, RotinaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            // sem a situação não se sabe se é para ligar ou desligar: não assume nada
            if (p.Ativa is null)
                return Resposta.Atencao("Informe se a rotina fica ligada ou desligada.");
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Rotina_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Codigo"] = Banco.Cortar(codigo.Trim().ToUpperInvariant(), 40),
                ["Ativa"] = p.Ativa.Value,
                ["Frequencia"] = Banco.Cortar(p.Frequencia?.Trim(), 10),
                ["IntervaloMinutos"] = p.Intervalo,
                ["Horario"] = Banco.Cortar(p.Horario?.Trim(), 5),
                ["DiasSemana"] = Banco.Cortar(p.DiasSemana?.Trim(), 20),
                ["DiaMes"] = p.DiaMes is >= 1 and <= 31 ? p.DiaMes : 0,   // TINYINT: fora disso a procedure recusa com a mensagem certa
                ["TempoLimiteMinutos"] = p.TempoLimite
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(linha);
        });
}
