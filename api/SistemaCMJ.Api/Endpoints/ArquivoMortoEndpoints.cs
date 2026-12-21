// =============================================================================
//  SistemaCMJ.Api - Endpoints/ArquivoMortoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 21/12/2026 (AM-a, versão 3.6)
//  Descrição : Arquivo morto (FIN_ARQUIVO_MORTO): lançamentos antigos do Access,
//              consulta e, para os administradores, "Retornar ao movimento".
//                GET /api/fin/arquivo-morto/filtros  opções dos filtros
//                GET /api/fin/arquivo-morto          página da consulta e totais
//                                                    (tudo=true: todas as linhas, no
//                                                    limite do formato PDF ou XLSX)
//                POST /api/fin/arquivo-morto/retornar/previa  o que será criado (não grava)
//                POST /api/fin/arquivo-morto/retornar         grava (motivo e senha, AM-c)
//                POST /api/fin/arquivo-morto/retorno/desfazer desfaz o retorno de uma linha
//              PDF, Excel e e-mail saem pelo componente Saídas (SaidaEndpoints).
//              Regras, limites e permissão nas procedures.
// =============================================================================
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record RetornoLinha(long Id, int? IdCentroCusto, int? IdPessoa, int? IdPlanoConta, int? IdConta);
public sealed record RetornoPedido(List<RetornoLinha>? Linhas, string? Motivo, string? Senha);
public sealed record RetornoDesfazerPedido(long? Id, string? Motivo);

public static class ArquivoMortoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/arquivo-morto/filtros", Filtros);
        app.MapGet("/api/fin/arquivo-morto", Listar);
        app.MapPost("/api/fin/arquivo-morto/retornar/previa", (RetornoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) => Retornar(p, true, http, banco, logger));
        app.MapPost("/api/fin/arquivo-morto/retornar", (RetornoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) => Retornar(p, false, http, banco, logger));
        app.MapPost("/api/fin/arquivo-morto/retorno/desfazer", Desfazer);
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
                                        string? resumos, string? retorno, string? ordem, int? pagina, bool? tudo, string? formato,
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
                ["Retorno"] = Banco.Cortar(retorno, 4),
                ["Ordem"] = Banco.Cortar(ordem, 12),
                ["Pagina"] = pagina ?? 1,
                ["Tudo"] = tudo ?? false,
                ["Formato"] = Banco.Cortar(formato, 4)
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static readonly JsonSerializerOptions Camel = new(JsonSerializerDefaults.Web);

    /// <summary>Prévia ou gravação: a mesma procedure; a senha só é conferida (e exigida) na gravação.</summary>
    private static Task<IResult> Retornar(RetornoPedido p, bool previa, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var senha = p.Senha ?? "";
            if (p.Linhas is not { Count: > 0 })
                return Resposta.Atencao("Marque pelo menos uma linha.");
            if (!previa && senha.Length == 0)
                return Resposta.Atencao("Digite a sua senha para confirmar.");

            var linhas = await banco.ExecutarAsync("FIN.FIN_Arquivo_Morto_Retornar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Linhas"] = JsonSerializer.Serialize(p.Linhas, Camel),
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400),
                ["SenhaConferida"] = !previa && await SenhaUsuario.ConfereAsync(banco, usuario.Login, senha, http.RequestAborted),
                ["SomenteConferir"] = previa
            }, usuario, http.RequestAborted);
            if (linhas.Count == 0 || !linhas[0].Bool("SUCESSO"))
                return Resposta.Atencao(linhas.Count == 0 ? "Não foi possível retornar as linhas." : linhas[0].Texto("MENSAGEM"));
            if (!previa)
                logger.LogInformation("Arquivo morto: {Qtd} linha(s) retornada(s) por {Login}, lote {Lote}", linhas.Count, usuario.Login, linhas[0].Long("ID_LOTE"));
            return Resposta.Ok(linhas, linhas[0].Texto("MENSAGEM"));
        });

    private static Task<IResult> Desfazer(RetornoDesfazerPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.Id is not > 0)
                return Resposta.Atencao("Escolha a linha para desfazer.");
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync("FIN.FIN_Arquivo_Morto_Retorno_Desfazer", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdArquivoMorto"] = p.Id,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400)
            }, usuario, http.RequestAborted));
        });
}
