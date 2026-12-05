// =============================================================================
//  SistemaCMJ.Api - Endpoints/FeriadoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 05/12/2026 (P01b)
//  Descrição : Tela "Feriados" (CAD_FERIADO): lista por ano, gravar, situação
//              do calendário de dias úteis e "Refazer calendário". A API só
//              repassa: permissão e regras estão nas procedures SIS_Feriado_* e
//              SIS_Calendario_*. Feriados de fábrica são protegidos no banco.
// =============================================================================
using System.Globalization;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record FeriadoPedido(
    int? IdFeriado,
    string? Descricao,
    string? Tipo,
    byte? Dia,
    byte? Mes,
    short? DiasPascoa,
    string? DtFeriado,
    string? Abrangencia,
    string? Uf,
    string? Municipio,
    bool BancoFecha = true,
    bool EmpresaFecha = true,
    short? AnoInicio = null,
    short? AnoFim = null,
    string? Observacao = null,
    bool Ativo = true);

public static class FeriadoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/cad/feriados", Listar);
        app.MapPost("/api/cad/feriados", Gravar);
        app.MapGet("/api/cad/feriados/calendario", Situacao);
        app.MapPost("/api/cad/feriados/calendario/refazer", Refazer);
    }

    private static Task<IResult> Listar(short? ano, string? busca, bool? somenteAtivos, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("SIS.SIS_Feriado_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Ano"] = ano,
                ["Busca"] = Banco.Cortar(busca?.Trim(), 60),
                ["SomenteAtivos"] = somenteAtivos != false
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Gravar(FeriadoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            DateOnly? data = null;
            if (!string.IsNullOrWhiteSpace(p.DtFeriado))
            {
                if (!DateOnly.TryParseExact(p.DtFeriado.Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d))
                    return Resposta.Atencao("Data do feriado inválida.");
                data = d;
            }
            var resultado = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Feriado_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdFeriado"] = p.IdFeriado is > 0 ? p.IdFeriado : null,
                ["Descricao"] = Banco.Cortar(p.Descricao?.Trim(), 80),
                ["Tipo"] = Banco.Cortar(p.Tipo?.Trim().ToUpperInvariant(), 6),
                ["Dia"] = p.Dia,
                ["Mes"] = p.Mes,
                ["DiasPascoa"] = p.DiasPascoa,
                ["DtFeriado"] = data,
                ["Abrangencia"] = Banco.Cortar(p.Abrangencia?.Trim().ToUpperInvariant(), 10),
                ["Uf"] = Banco.Cortar(p.Uf?.Trim().ToUpperInvariant(), 2),
                ["Municipio"] = Banco.Cortar(p.Municipio?.Trim(), 60),
                ["BancoFecha"] = p.BancoFecha,
                ["EmpresaFecha"] = p.EmpresaFecha,
                ["AnoInicio"] = p.AnoInicio,
                ["AnoFim"] = p.AnoFim,
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 400),
                ["Ativo"] = p.Ativo
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(resultado);
        });

    private static Task<IResult> Situacao(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("SIS.SIS_Calendario_Situacao_Obter", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas.FirstOrDefault());
        });

    private static Task<IResult> Refazer(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var resultado = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Calendario_Refazer", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(resultado);
        });
}
