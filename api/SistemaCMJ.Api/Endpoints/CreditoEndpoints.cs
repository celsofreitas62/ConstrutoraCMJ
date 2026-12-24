// =============================================================================
//  SistemaCMJ.Api - Endpoints/CreditoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (P09b)
//  Descrição : Créditos de clientes, a sobra de um recebimento maior que a
//              parcela (P09). A API só repassa: regras e permissão estão nas
//              procedures FIN_Credito_*. Gerar é a própria baixa ("credito" no
//              item, BaixaEndpoints); desfazer um uso é estornar a baixa dele.
//                GET  /api/fin/creditos               lista (situacao, idEmpresa,
//                                                     idPessoa, busca ou idLancamento)
//                GET  /api/fin/creditos/{id}/usos     onde já foi usado
//                GET  /api/fin/creditos/{id}/parcelas parcelas que podem receber
//                POST /api/fin/creditos/{id}/usar     mesmo contrato de avisos da baixa
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record CreditoUsoPedido(long? IdParcela, decimal? Valor, string? DtUso, string[]? AvisosConfirmados = null, string? Motivo = null);

public static class CreditoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/creditos", Listar);
        app.MapGet("/api/fin/creditos/{id:int}/usos", (int id, HttpContext h, Banco b, ILogger<Program> l) => DoCredito("FIN.FIN_Credito_Uso_Listar", id, h, b, l));
        app.MapGet("/api/fin/creditos/{id:int}/parcelas", (int id, HttpContext h, Banco b, ILogger<Program> l) => DoCredito("FIN.FIN_Credito_Parcela_Listar", id, h, b, l));
        app.MapPost("/api/fin/creditos/{id:int}/usar", Usar);
    }

    private static Task<IResult> Listar(string? situacao, int? idEmpresa, int? idPessoa, string? busca, long? idLancamento, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Credito_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Situacao"] = string.IsNullOrWhiteSpace(situacao) ? "COM_SALDO" : Banco.Cortar(situacao.Trim(), 10),
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
                ["IdPessoa"] = idPessoa is > 0 ? idPessoa : null,
                ["Busca"] = Banco.Cortar(busca?.Trim(), 100),
                ["IdLancamento"] = idLancamento is > 0 ? idLancamento : null
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> DoCredito(string procedimento, int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync(procedimento,
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario, ["IdCredito"] = id }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Usar(int id, CreditoUsoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            if (p.IdParcela is not > 0)
                return Resposta.Atencao("Escolha a parcela que vai receber o crédito.");
            if (!BaixaEndpoints.LerData(p.DtUso, out var dia))
                return Resposta.Atencao("Data do uso inválida.");
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Credito_Usar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdCredito"] = id,
                ["IdParcela"] = p.IdParcela,
                ["Valor"] = p.Valor,
                ["DtUso"] = dia,
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", (p.AvisosConfirmados ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400)
            }, usuario, http.RequestAborted);
            return BaixaEndpoints.ComAvisos(linha, false, new
            {
                id = linha.Long("ID"),
                pendente = linha.Bool("PENDENTE"),
                avisos = BaixaEndpoints.ComoJson(linha.Texto("AVISOS"))
            });
        });
}
