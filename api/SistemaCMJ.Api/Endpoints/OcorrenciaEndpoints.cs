// =============================================================================
//  SistemaCMJ.Api - Endpoints/OcorrenciaEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 05/12/2026 (P02d)
//  Descrição : Tela "Ocorrências mensais" (FIN_OCORRENCIA): lista, ficha,
//              próximos vencimentos (também da ficha ainda não gravada),
//              gravar, gerar (prévia e gravação) e lotes do mês (lista e
//              desfazer). A API só repassa: permissão e regras estão nas
//              procedures FIN_Ocorrencia_*.
// =============================================================================
using System.Globalization;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record OcorrenciaPedido(
    int? IdOcorrencia,
    string? Descricao,
    string? Tipo,
    int? IdCentroCusto,
    int? IdPessoa,
    int? IdPlanoConta,
    int? IdHistoricoPadrao,
    int? IdContaPrevista,
    string? Documento,
    string? Historico,
    string? Observacao,
    string? Integracao,
    decimal? Valor,
    bool ValorEstimado = false,
    string? Frequencia = "MENSAL",
    byte? DiaVencimento = null,
    byte? MesesVencimento = 0,
    string? AjusteDiaUtil = "PARAMETRO",
    string? CompetenciaInicio = null,
    string? CompetenciaFim = null,
    short? QtdVezes = null,
    bool AtualizaValor = true,
    bool GeracaoAutomatica = true,
    string? Situacao = "ATIVA",
    string? PausadaAte = null,
    string? MotivoSituacao = null);

public sealed record OcorrenciaPreviaPedido(string? Tipo, string? Frequencia, byte? DiaVencimento, byte? MesesVencimento, string? AjusteDiaUtil,
    string? CompetenciaInicio, string? CompetenciaFim, short? QtdVezes, decimal? Valor, int? Qtd);

public sealed record OcorrenciaGerarPedido(string? De, string? Ate, int? IdOcorrencia, bool SomenteConferir = true);

public sealed record OcorrenciaDesfazerPedido(string? Motivo, bool SomenteConferir = true);

public static class OcorrenciaEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/ocorrencias", Listar);
        app.MapGet("/api/fin/ocorrencias/{id:int}", Obter);
        app.MapGet("/api/fin/ocorrencias/{id:int}/previa", PreviaGravada);
        app.MapPost("/api/fin/ocorrencias/previa", PreviaSimulada);
        app.MapPost("/api/fin/ocorrencias", Gravar);
        app.MapPost("/api/fin/ocorrencias/gerar", Gerar);
        app.MapGet("/api/fin/ocorrencias/lotes", Lotes);
        app.MapPost("/api/fin/ocorrencias/lotes/{id:long}/desfazer", Desfazer);
    }

    /// <summary>"aaaa-mm" ou "aaaa-mm-dd" = 1º dia do mês; vazio = nulo; inválido = false.</summary>
    private static bool LerMes(string? texto, out DateOnly? data)
    {
        data = null;
        if (string.IsNullOrWhiteSpace(texto)) return true;
        var t = texto.Trim();
        if (t.Length == 7) t += "-01";
        if (!DateOnly.TryParseExact(t, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)) return false;
        data = new DateOnly(d.Year, d.Month, 1);
        return true;
    }

    private static Task<IResult> Listar(string? tipo, string? situacao, int? idEmpresa, string? busca, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Ocorrencia_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Tipo"] = Banco.Cortar(tipo?.Trim().ToUpperInvariant(), 1),
                ["Situacao"] = Banco.Cortar(situacao?.Trim().ToUpperInvariant(), 10),
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
                ["Busca"] = Banco.Cortar(busca?.Trim(), 60)
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Obter(int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Ocorrencia_Obter", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdOcorrencia"] = id
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linha);
        });

    private static Task<IResult> PreviaGravada(int id, int? qtd, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Ocorrencia_Previa_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdOcorrencia"] = id,
                ["Qtd"] = qtd ?? 12
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> PreviaSimulada(OcorrenciaPreviaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!LerMes(p.CompetenciaInicio, out var inicio) || !LerMes(p.CompetenciaFim, out var fim))
                return Resposta.Ok(Array.Empty<object>());
            var linhas = await banco.ExecutarAsync("FIN.FIN_Ocorrencia_Previa_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Qtd"] = p.Qtd ?? 12,
                ["Tipo"] = Banco.Cortar(p.Tipo?.Trim().ToUpperInvariant(), 1),
                ["Frequencia"] = Banco.Cortar(p.Frequencia?.Trim().ToUpperInvariant(), 10),
                ["DiaVencimento"] = p.DiaVencimento,
                ["MesesVencimento"] = p.MesesVencimento,
                ["AjusteDiaUtil"] = Banco.Cortar(p.AjusteDiaUtil?.Trim().ToUpperInvariant(), 9),
                ["CompetenciaInicio"] = inicio,
                ["CompetenciaFim"] = fim,
                ["QtdVezes"] = p.QtdVezes,
                ["Valor"] = p.Valor
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Gravar(OcorrenciaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!LerMes(p.CompetenciaInicio, out var inicio)) return Resposta.Atencao("Mês inicial inválido.");
            if (!LerMes(p.CompetenciaFim, out var fim)) return Resposta.Atencao("Mês final inválido.");
            if (!LerMes(p.PausadaAte, out var pausada)) return Resposta.Atencao("Mês de volta da pausa inválido.");
            var resultado = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Ocorrencia_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdOcorrencia"] = p.IdOcorrencia is > 0 ? p.IdOcorrencia : null,
                ["Descricao"] = Banco.Cortar(p.Descricao?.Trim(), 80),
                ["Tipo"] = Banco.Cortar(p.Tipo?.Trim().ToUpperInvariant(), 1),
                ["IdCentroCusto"] = p.IdCentroCusto is > 0 ? p.IdCentroCusto : null,
                ["IdPessoa"] = p.IdPessoa is > 0 ? p.IdPessoa : null,
                ["IdPlanoConta"] = p.IdPlanoConta is > 0 ? p.IdPlanoConta : null,
                ["IdHistoricoPadrao"] = p.IdHistoricoPadrao is > 0 ? p.IdHistoricoPadrao : null,
                ["IdContaPrevista"] = p.IdContaPrevista is > 0 ? p.IdContaPrevista : null,
                ["Documento"] = Banco.Cortar(p.Documento?.Trim(), 40),
                ["Historico"] = Banco.Cortar(p.Historico?.Trim(), 200),
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 2000),
                ["Integracao"] = string.IsNullOrWhiteSpace(p.Integracao) ? "COMPLETA" : Banco.Cortar(p.Integracao.Trim().ToUpperInvariant(), 12),
                ["Valor"] = p.Valor,
                ["ValorEstimado"] = p.ValorEstimado,
                ["Frequencia"] = Banco.Cortar(p.Frequencia?.Trim().ToUpperInvariant(), 10),
                ["DiaVencimento"] = p.DiaVencimento,
                ["MesesVencimento"] = p.MesesVencimento ?? 0,
                ["AjusteDiaUtil"] = Banco.Cortar(p.AjusteDiaUtil?.Trim().ToUpperInvariant(), 9),
                ["CompetenciaInicio"] = inicio,
                ["CompetenciaFim"] = fim,
                ["QtdVezes"] = p.QtdVezes,
                ["AtualizaValor"] = p.AtualizaValor,
                ["GeracaoAutomatica"] = p.GeracaoAutomatica,
                ["Situacao"] = Banco.Cortar(p.Situacao?.Trim().ToUpperInvariant(), 10),
                ["PausadaAte"] = pausada,
                ["MotivoSituacao"] = Banco.Cortar(p.MotivoSituacao?.Trim(), 400)
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(resultado);
        });

    private static Task<IResult> Gerar(OcorrenciaGerarPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!LerMes(p.De, out var de) || !LerMes(p.Ate, out var ate)) return Resposta.Atencao("Mês inválido.");
            var linhas = await banco.ExecutarAsync("FIN.FIN_Ocorrencia_Gerar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["CompetenciaDe"] = de,
                ["CompetenciaAte"] = ate,
                ["IdOcorrencia"] = p.IdOcorrencia is > 0 ? p.IdOcorrencia : null,
                ["SomenteConferir"] = p.SomenteConferir
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Lotes(int? meses, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Ocorrencia_Lote_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Meses"] = meses ?? 12
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Desfazer(long id, OcorrenciaDesfazerPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Ocorrencia_Lote_Desfazer", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdLote"] = id,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400),
                ["SomenteConferir"] = p.SomenteConferir
            }, usuario, http.RequestAborted);
            if (!linha.Bool("SUCESSO")) return Resposta.Atencao(linha.Texto("MENSAGEM"));
            return Resposta.Ok(linha, linha.Texto("MENSAGEM"));
        });
}
