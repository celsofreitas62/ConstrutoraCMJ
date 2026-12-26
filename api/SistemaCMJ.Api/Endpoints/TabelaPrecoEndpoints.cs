// =============================================================================
//  SistemaCMJ.Api - Endpoints/TabelaPrecoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 26/12/2026 (etapa I4b)
//  Descrição : Tela "Tabela de preços" (IMOB_TABELA_PRECO): primeira tabela da
//              obra, reajuste (conferir devolve só a prévia), preços e condição
//              de pagamento do rascunho, pôr em vigor com os avisos e descartar
//              com motivo. A API só repassa: permissão, validação e travas estão
//              nas procedures IMOB_Tabela_Preco_*, IMOB_Condicao_* e
//              IMOB_Preco_Plano_Listar. O Histórico usa o endpoint geral.
//              Número fora da faixa do banco é recusado aqui, com a frase certa.
// =============================================================================
using System.Globalization;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record TabelaPrecoPedido(int? IdTabela, int? IdEmpreendimento, string? MesBase, string? Observacao);

public sealed record TabelaPrecoItemPedido(int IdUnidade, decimal? Preco);

public sealed record TabelaPrecosPedido(TabelaPrecoItemPedido[]? Precos);

public sealed record TabelaPrecoReajustePedido(
    int? IdEmpreendimento,
    string? MesBase,
    string? Tipo,
    int? IdIndice,
    string? MesDe,
    string? MesAte,
    decimal? Percentual,
    decimal? Arredondamento,
    string? Observacao,
    TabelaPrecoItemPedido[]? Precos);

public sealed record CondicaoItemPedido(string? Tipo, int? Qtd, decimal? Percentual, int? PrimeiroMes);

public sealed record CondicaoPedido(int? IdUnidade, CondicaoItemPedido[]? Itens, string? Observacao);

public sealed record TabelaPrecoVigorarPedido(string[]? AvisosConfirmados);

public sealed record TabelaPrecoDescartarPedido(string? Motivo);

public static class TabelaPrecoEndpoints
{
    private const string Raiz = "/api/imob/tabelas-preco";
    private const decimal PrecoMax = 999_999_999_999m;
    private static readonly JsonSerializerOptions Camel = new(JsonSerializerDefaults.Web);

    public static void Mapear(WebApplication app)
    {
        app.MapGet(Raiz, Listar);
        app.MapPost(Raiz, Gravar);
        app.MapGet(Raiz + "/{id:int}", Obter);
        app.MapGet(Raiz + "/{id:int}/itens", (int id, HttpContext h, Banco b, ILogger<Program> l) => DaTabela("IMOB.IMOB_Tabela_Preco_Item_Listar", id, h, b, l));
        app.MapGet(Raiz + "/{id:int}/conferencia", (int id, HttpContext h, Banco b, ILogger<Program> l) => DaTabela("IMOB.IMOB_Tabela_Preco_Conferencia_Listar", id, h, b, l));
        app.MapGet(Raiz + "/{id:int}/condicoes", (int id, HttpContext h, Banco b, ILogger<Program> l) => DaTabela("IMOB.IMOB_Condicao_Listar", id, h, b, l));
        app.MapGet(Raiz + "/{id:int}/planos", Planos);
        app.MapPost(Raiz + "/{id:int}/precos", GravarPrecos);
        app.MapPost(Raiz + "/{id:int}/condicao", GravarCondicao);
        app.MapPost(Raiz + "/{id:int}/vigorar", Vigorar);
        app.MapPost(Raiz + "/{id:int}/descartar", Descartar);
        app.MapPost(Raiz + "/reajustar/conferir", (TabelaPrecoReajustePedido p, HttpContext h, Banco b, ILogger<Program> l) => Reajustar(p, h, b, l, true));
        app.MapPost(Raiz + "/reajustar", (TabelaPrecoReajustePedido p, HttpContext h, Banco b, ILogger<Program> l) => Reajustar(p, h, b, l, false));
    }

    private static int? Id(int? id) => id is > 0 ? id : null;

    /// <summary>"2026-12" vira o dia 1º; vazio = null.</summary>
    private static bool LerMes(string? texto, out DateOnly? mes)
    {
        mes = null;
        if (string.IsNullOrWhiteSpace(texto)) return true;
        if (!DateOnly.TryParseExact(texto.Trim() + "-01", "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)) return false;
        mes = d;
        return true;
    }

    private static bool PrecoInvalido(TabelaPrecoItemPedido[]? precos) => (precos ?? []).Any(p => p.Preco is <= 0 or > PrecoMax);
    private static string? Json(TabelaPrecoItemPedido[]? precos) => precos is null ? null : JsonSerializer.Serialize(precos, Camel);

    private static Task<IResult> Listar(int? idEmpreendimento, bool? comDescartadas, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("IMOB.IMOB_Tabela_Preco_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = Id(idEmpreendimento),
                ["ComCanceladas"] = comDescartadas == true
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Obter(int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Tabela_Preco_Obter", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdTabela"] = id
            }, usuario, http.RequestAborted));
        });

    /// <summary>Listas de uma tabela: preços, conferência e condições.</summary>
    private static Task<IResult> DaTabela(string procedure, int id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync(procedure, new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdTabela"] = id
            }, usuario, http.RequestAborted));
        });

    /// <summary>Condição em reais, de uma unidade ou de todas (sem idUnidade).</summary>
    private static Task<IResult> Planos(int id, int? idUnidade, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("IMOB.IMOB_Preco_Plano_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdTabela"] = id,
                ["IdUnidade"] = Id(idUnidade)
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Gravar(TabelaPrecoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!LerMes(p.MesBase, out var mes)) return Resposta.Atencao("Mês-base inválido.");
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Tabela_Preco_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdTabela"] = Id(p.IdTabela),
                ["IdEmpreendimento"] = Id(p.IdEmpreendimento),
                ["MesBase"] = mes,
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 1000)
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> GravarPrecos(int id, TabelaPrecosPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (PrecoInvalido(p.Precos)) return Resposta.Atencao("O preço tem de ser um valor maior que zero.");
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Tabela_Preco_Item_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdTabela"] = id,
                ["Precos"] = Json(p.Precos ?? [])
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> GravarCondicao(int id, CondicaoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var itens = p.Itens ?? [];
            if (itens.Length > 60) return Resposta.Atencao("A condição de pagamento aceita até 60 partes.");
            if (itens.Any(i => i.Percentual is <= 0 or > 100)) return Resposta.Atencao("O percentual de cada parte vai de 0,0001 a 100.");
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Condicao_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdTabela"] = id,
                ["IdUnidade"] = Id(p.IdUnidade),
                ["Itens"] = JsonSerializer.Serialize(itens, Camel),
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 400)
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Vigorar(int id, TabelaPrecoVigorarPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Tabela_Preco_Vigorar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdTabela"] = id,
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", (p.AvisosConfirmados ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000)
            }, usuario, http.RequestAborted);
            return BaixaEndpoints.ComAvisos(linha, false, new
            {
                id = linha.Long("ID"),
                pendente = linha.Bool("PENDENTE"),
                avisos = BaixaEndpoints.ComoJson(linha.Texto("AVISOS"))
            });
        });

    private static Task<IResult> Descartar(int id, TabelaPrecoDescartarPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.DeGravacao(await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Tabela_Preco_Cancelar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdTabela"] = id,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400)
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Reajustar(TabelaPrecoReajustePedido p, HttpContext http, Banco banco, ILogger<Program> logger, bool conferir) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!LerMes(p.MesBase, out var mes)) return Resposta.Atencao("Mês-base inválido.");
            if (!LerMes(p.MesDe, out var de) || !LerMes(p.MesAte, out var ate)) return Resposta.Atencao("Mês do índice inválido.");
            if (p.Percentual is <= -100 or > 1000) return Resposta.Atencao("Percentual: informe um valor maior que -100 e até 1.000.");
            if (p.Arredondamento is < 0.01m or > 100_000m) return Resposta.Atencao("Arredondamento: informe um valor de R$ 0,01 a R$ 100.000,00.");
            if (PrecoInvalido(p.Precos)) return Resposta.Atencao("O preço tem de ser um valor maior que zero.");
            var linha = await banco.ExecutarUmaLinhaAsync("IMOB.IMOB_Tabela_Preco_Reajustar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpreendimento"] = Id(p.IdEmpreendimento),
                ["MesBase"] = mes,
                ["Tipo"] = Banco.Cortar(p.Tipo?.Trim(), 10),
                ["IdIndice"] = Id(p.IdIndice),
                ["MesDe"] = de,
                ["MesAte"] = ate,
                ["Percentual"] = p.Percentual,
                ["Precos"] = Json(p.Precos),
                ["Arredondamento"] = p.Arredondamento,
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 1000),
                ["SomenteConferir"] = conferir
            }, usuario, http.RequestAborted);
            return BaixaEndpoints.ComAvisos(linha, conferir, new
            {
                id = linha.Long("ID"),
                qtd = linha.Long("QTD"),
                fator = linha.GetValueOrDefault("FATOR"),
                totalAntes = linha.GetValueOrDefault("TOTAL_ANTES"),
                totalDepois = linha.GetValueOrDefault("TOTAL_DEPOIS"),
                itens = BaixaEndpoints.ComoJson(linha.Texto("ITENS"))
            });
        });
}
