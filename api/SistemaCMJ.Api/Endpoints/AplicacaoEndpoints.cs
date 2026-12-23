// =============================================================================
//  SistemaCMJ.Api - Endpoints/AplicacaoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 19/12/2026 (R10 da Renata, M9b)
//  Descrição : Aplicações financeiras (FIN_APLICACOES, FIN-0015):
//                GET  /api/fin/aplicacoes/contas               contas de aplicação e sugestões
//                GET  /api/fin/aplicacoes/rendimentos          demonstrativo do trimestre
//                POST /api/fin/aplicacoes/resgate(/conferir)   resgate numa só gravação;
//                     com creditado (o valor do extrato, R31) o principal é calculado no banco
//              Imprimir, PDF, Excel e e-mail pelo menu Saídas (SaidaEndpoints).
//              Regras e permissão nas procedures.
// =============================================================================
using System.Globalization;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record AplicacaoResgatePedido(int? IdContaAplicacao, int? IdContaCorrente, DateOnly? DtResgate, decimal? Principal, decimal? Rendimento,
                                            decimal? IrRetido, int? IdCentroCusto, int? IdPessoa, string? Documento = null, long? IdExtratoLinha = null,
                                            string[]? AvisosConfirmados = null, string? Motivo = null, decimal? Creditado = null);

public static class AplicacaoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/aplicacoes/contas", Contas);
        app.MapGet("/api/fin/aplicacoes/rendimentos", Rendimentos);
        app.MapPost("/api/fin/aplicacoes/resgate/conferir", (AplicacaoResgatePedido p, HttpContext h, Banco b, ILogger<Program> l) => Resgate(p, h, b, l, conferir: true));
        app.MapPost("/api/fin/aplicacoes/resgate", (AplicacaoResgatePedido p, HttpContext h, Banco b, ILogger<Program> l) => Resgate(p, h, b, l, conferir: false));
    }

    private static Task<IResult> Contas(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Aplicacao_Contas_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Rendimentos(int? idEmpresa, short? ano, byte? trimestre, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Aplicacao_Rendimentos_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
                ["Ano"] = ano,
                ["Trimestre"] = trimestre
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Resgate(AplicacaoResgatePedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Aplicacao_Resgate_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdContaAplicacao"] = p.IdContaAplicacao is > 0 ? p.IdContaAplicacao : null,
                ["IdContaCorrente"] = p.IdContaCorrente is > 0 ? p.IdContaCorrente : null,
                ["DtResgate"] = p.DtResgate,
                ["Principal"] = p.Principal,
                ["Creditado"] = p.Creditado,
                ["Rendimento"] = p.Rendimento,
                ["IrRetido"] = p.IrRetido,
                ["IdCentroCusto"] = p.IdCentroCusto is > 0 ? p.IdCentroCusto : null,
                ["IdPessoa"] = p.IdPessoa is > 0 ? p.IdPessoa : null,
                ["Documento"] = Banco.Cortar(p.Documento?.Trim(), 40),
                ["IdExtratoLinha"] = p.IdExtratoLinha is > 0 ? p.IdExtratoLinha : null,
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", (p.AvisosConfirmados ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400),
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted);
            var avisosTexto = linha.Texto("AVISOS");
            var dados = new
            {
                idTransferencia = linha.GetValueOrDefault("ID_TRANSFERENCIA"),
                idLancamentoRendimento = linha.GetValueOrDefault("ID_LANCAMENTO_RENDIMENTO"),
                idLancamentoIr = linha.GetValueOrDefault("ID_LANCAMENTO_IR"),
                liquido = linha.GetValueOrDefault("LIQUIDO"),
                principal = linha.GetValueOrDefault("PRINCIPAL"),
                pendente = linha.Bool("PENDENTE"),
                avisos = string.IsNullOrWhiteSpace(avisosTexto) ? JsonDocument.Parse("[]").RootElement : JsonDocument.Parse(avisosTexto).RootElement
            };
            var mensagem = linha.Texto("MENSAGEM");
            if (!linha.Bool("SUCESSO"))
                return Results.Json(new { sucesso = false, tipo = linha.Bool("PENDENTE") ? "PENDENTE" : "ATENCAO", mensagem, dados });
            if (conferir && linha.Bool("PENDENTE"))
                return Results.Json(new { sucesso = true, tipo = "PENDENTE", mensagem, dados });
            return Resposta.Ok(dados, mensagem);
        });
}
