// =============================================================================
//  SistemaCMJ.Api - Endpoints/BoletoSiteEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B5a)
//  Descrição : Marca "Boleto feito no site do Sicredi" nas parcelas a receber: parcela
//              marcada não gera boleto no SisCMJ.
//                GET  /api/cob/lancamentos/{id}/boletos-site   { parcelas, historico }
//                POST /api/cob/lancamentos/{id}/boletos-site   { itens: [{ id, marcado, nossoNumero }] }
//                     só as parcelas mexidas; tudo ou nada
//              Regras e permissão (VER e INCLUIR em COBR_BOLETO) ficam nas procedures.
// =============================================================================
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record BoletoSiteItem(long Id, bool Marcado, string? NossoNumero);
public sealed record BoletoSitePedido(BoletoSiteItem[]? Itens);

public static class BoletoSiteEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/cob/lancamentos/{id:long}/boletos-site", Listar);
        app.MapPost("/api/cob/lancamentos/{id:long}/boletos-site", Gravar);
    }

    private static Task<IResult> Listar(long id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            Task<List<Linha>> Ler(bool historico) => banco.ExecutarAsync("COBR.COBR_Boleto_Site_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdLancamento"] = id,
                ["Historico"] = historico
            }, usuario, http.RequestAborted);
            var parcelas = await Ler(false);
            var historico = await Ler(true);
            return Resposta.Ok(new { parcelas, historico });
        });

    private static Task<IResult> Gravar(long id, BoletoSitePedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.Itens?.Any(x => x is null) == true) return Resposta.Atencao("A lista de parcelas veio com erro. Abra a janela de novo.");
            var linha = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Boleto_Site_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdLancamento"] = id,
                ["Itens"] = JsonSerializer.Serialize((p.Itens ?? Array.Empty<BoletoSiteItem>()).Select(x => new { id = x.Id, marcado = x.Marcado, nossoNumero = Banco.Cortar(x.NossoNumero?.Trim(), 50) }))
            }, usuario, http.RequestAborted);
            return linha.Bool("SUCESSO") ? Resposta.Ok(linha, linha.Texto("MENSAGEM")) : Resposta.Atencao(linha.Texto("MENSAGEM"));
        });
}
