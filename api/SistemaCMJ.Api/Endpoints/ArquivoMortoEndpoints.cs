// =============================================================================
//  SistemaCMJ.Api - Endpoints/ArquivoMortoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 21/12/2026 (AM-a, versão 3.6)
//  Descrição : Arquivo morto (FIN_ARQUIVO_MORTO): lançamentos antigos do Access,
//              só consulta.
//                GET /api/fin/arquivo-morto/filtros  opções dos filtros
//                GET /api/fin/arquivo-morto          página da consulta e totais
//                                                    (tudo=true: todas as linhas, no
//                                                    limite do formato PDF ou XLSX)
//              PDF, Excel e e-mail saem pelo componente Saídas (SaidaEndpoints).
//              Regras, limites e permissão nas procedures.
// =============================================================================
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public static class ArquivoMortoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/arquivo-morto/filtros", Filtros);
        app.MapGet("/api/fin/arquivo-morto", Listar);
    }

    private static Task<IResult> Filtros(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Arquivo_Morto_Filtros_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Listar(string? campoData, DateOnly? de, DateOnly? ate, string? empresa, string? obra, string? parceiro, string? conta,
                                        string? plano1, string? plano2, string? plano3, decimal? valorDe, decimal? valorAte, string? busca,
                                        string? resumos, string? ordem, int? pagina, bool? tudo, string? formato,
                                        HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Arquivo_Morto_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["CampoData"] = Banco.Cortar(campoData, 12),
                ["DtInicio"] = de,
                ["DtFim"] = ate,
                ["Empresa"] = Banco.Cortar(empresa, 150),
                ["Obra"] = Banco.Cortar(obra, 150),
                ["Pessoa"] = Banco.Cortar(parceiro, 100),
                ["Conta"] = Banco.Cortar(conta, 80),
                ["Plano1"] = Banco.Cortar(plano1, 80),
                ["Plano2"] = Banco.Cortar(plano2, 80),
                ["Plano3"] = Banco.Cortar(plano3, 120),
                ["ValorDe"] = valorDe,
                ["ValorAte"] = valorAte,
                ["Busca"] = Banco.Cortar(busca, 100),
                ["Resumos"] = Banco.Cortar(resumos, 4),
                ["Ordem"] = Banco.Cortar(ordem, 12),
                ["Pagina"] = pagina ?? 1,
                ["Tudo"] = tudo ?? false,
                ["Formato"] = Banco.Cortar(formato, 4)
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });
}
