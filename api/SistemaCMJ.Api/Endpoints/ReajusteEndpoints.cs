// =============================================================================
//  SistemaCMJ.Api - Endpoints/ReajusteEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 06/12/2026 (P33a2; P33a3: lista dos índices)
//  Descrição : Reajuste das parcelas de venda (FIN_REAJUSTE) e índices de
//              reajuste (CAD_INDICE), pedido da Renata de 06/12/2026:
//                - índices: meses de um índice e gravar o mês (pela variação
//                  ou pelo número publicado);
//                - reajuste: prévia e gravação, histórico e desfazer;
//                - planilha Excel (.xlsx) das parcelas de venda de um mês
//                  (uma aba com todas e, se pedido, uma aba por empresa);
//                - R27b (23/12/2026): dados de reajuste da venda nova, na ficha
//                  do lançamento a receber (prévia, gravação, histórico e
//                  desfazer);
//                - R27c (23/12/2026): vendas com parcelas em aberto sem os
//                  dados de reajuste (lista na tela do reajuste).
//              A API só repassa: permissão e regras estão nas procedures
//              CAD_Indice_* e FIN_Reajuste_*.
// =============================================================================
using System.Globalization;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record IndiceConfigPedido(int? IdIndice, int? CasasCalculo);
public sealed record IndiceValorPedido(int? IdIndice, string? Mes, decimal? VariacaoPerc, decimal? NumeroIndice, string? Observacao, bool SomenteConferir = false);

public sealed record ReajustePedido(string? MesIndice, int? IdIndice, int? IdEmpresa, bool SomenteConferir = true);

public sealed record ReajusteDesfazerPedido(string? Motivo, bool SomenteConferir = false);

public sealed record ReajusteDadosParcela(long Id, string? Tipo, decimal? ValorContrato, int? Numero, int? Total);
public sealed record ReajusteDadosPedido(bool SofreReajuste = true, int? IdIndice = null, string? MesBase = null, string? TipoParcela = null, ReajusteDadosParcela[]? Parcelas = null,
                                         bool AplicarUltimo = false, string? Motivo = null, decimal? TotalPrevia = null, bool SomenteConferir = true);

public static class ReajusteEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/cad/indices", Indices);
        app.MapGet("/api/cad/indices/valores", IndiceValores);
        app.MapPost("/api/cad/indices/valores", IndiceGravar);
        app.MapPost("/api/cad/indices/configuracao", IndiceConfigurar);
        app.MapPost("/api/fin/reajuste/aplicar", Aplicar);
        app.MapGet("/api/fin/reajuste", Listar);
        app.MapPost("/api/fin/reajuste/{id:int}/desfazer", Desfazer);
        app.MapGet("/api/fin/reajuste/planilha", Planilha);
        app.MapGet("/api/fin/reajuste/sem-dados", SemDados);
        app.MapGet("/api/fin/lancamentos/{id:long}/reajuste-dados", DadosListar);
        app.MapPost("/api/fin/lancamentos/{id:long}/reajuste-dados", DadosGravar);
        app.MapPost("/api/fin/reajuste-dados/{id:int}/desfazer", DadosDesfazer);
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

    private static Task<IResult> Indices(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("CAD.CAD_Indice_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> IndiceValores(int? idIndice, int? meses, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("CAD.CAD_Indice_Valor_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdIndice"] = idIndice is > 0 ? idIndice : null,
                ["Meses"] = meses ?? 36
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    /// <summary>P02f3f: configuração do índice pela tela (casas do número-índice calculado).</summary>
    private static Task<IResult> IndiceConfigurar(IndiceConfigPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (p.IdIndice is not > 0) return Resposta.Atencao("Escolha o índice.");
            if (p.CasasCalculo is null) return Resposta.Atencao("Escolha as casas no cálculo.");
            var linha = await banco.ExecutarUmaLinhaAsync("CAD.CAD_Indice_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdIndice"] = p.IdIndice,
                ["CasasCalculo"] = p.CasasCalculo
            }, usuario, http.RequestAborted);
            if (!linha.Bool("SUCESSO")) return Resposta.Atencao(linha.Texto("MENSAGEM"));
            return Resposta.Ok(linha, linha.Texto("MENSAGEM"));
        });

    private static Task<IResult> IndiceGravar(IndiceValorPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!LerMes(p.Mes, out var mes) || mes is null) return Resposta.Atencao("Informe o mês do índice.");
            if (p.IdIndice is not > 0) return Resposta.Atencao("Escolha o índice.");
            var linha = await banco.ExecutarUmaLinhaAsync("CAD.CAD_Indice_Valor_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdIndice"] = p.IdIndice,
                ["Mes"] = mes,
                ["VariacaoPerc"] = p.VariacaoPerc,
                ["NumeroIndice"] = p.NumeroIndice,
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 400) ?? "",
                ["SomenteConferir"] = p.SomenteConferir
            }, usuario, http.RequestAborted);
            if (!linha.Bool("SUCESSO")) return Resposta.Atencao(linha.Texto("MENSAGEM"));
            return Resposta.Ok(linha, linha.Texto("MENSAGEM"));
        });

    private static Task<IResult> Aplicar(ReajustePedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!LerMes(p.MesIndice, out var mes) || mes is null) return Resposta.Atencao("Informe o mês do índice.");
            var linhas = await banco.ExecutarAsync("FIN.FIN_Reajuste_Aplicar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["MesIndice"] = mes,
                ["IdIndice"] = p.IdIndice is > 0 ? p.IdIndice : null,
                ["IdEmpresa"] = p.IdEmpresa is > 0 ? p.IdEmpresa : null,
                ["SomenteConferir"] = p.SomenteConferir
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Listar(int? meses, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Reajuste_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Meses"] = meses ?? 24
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    /// <summary>R27c: vendas com parcelas em aberto sem os dados de reajuste (uma linha por lançamento).</summary>
    private static Task<IResult> SemDados(int? idEmpresa, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Reajuste_Sem_Dados_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Desfazer(int id, ReajusteDesfazerPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Reajuste_Desfazer", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdReajuste"] = id,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400) ?? "",
                ["SomenteConferir"] = p.SomenteConferir
            }, usuario, http.RequestAborted);
            if (!linha.Bool("SUCESSO")) return Resposta.Atencao(linha.Texto("MENSAGEM"));
            return Resposta.Ok(linha, linha.Texto("MENSAGEM"));
        });

    /// <summary>R27b: gravações dos dados de reajuste de um lançamento, da mais nova para a mais antiga.</summary>
    private static Task<IResult> DadosListar(long id, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Reajuste_Dados_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdLancamento"] = id
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    /// <summary>R27b: prévia (somenteConferir, o padrão) ou gravação. Na prévia, o que falta preencher vem com a lista
    /// (SUCESSO_GERAL = 0 e MENSAGEM_GERAL). Para gravar, o total da prévia é obrigatório: se alguma parcela mudou, o banco recusa.</summary>
    private static Task<IResult> DadosGravar(long id, ReajusteDadosPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!LerMes(p.MesBase, out var mes)) return Resposta.Atencao("Mês da data-base inválido.");
            if (!p.SomenteConferir && p.TotalPrevia is null) return Resposta.Atencao("Confira a prévia antes de gravar.");
            if (p.Parcelas?.Any(x => x is null || x.ValorContrato is > 999_999_999_999m or < 0m) == true) return Resposta.Atencao("Confira o valor do contrato das parcelas.");
            var linhas = await banco.ExecutarAsync("FIN.FIN_Reajuste_Dados_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdLancamento"] = id,
                ["SofreReajuste"] = p.SofreReajuste,
                ["IdIndice"] = p.IdIndice is > 0 ? p.IdIndice : null,
                ["MesBase"] = mes,
                ["TipoParcela"] = Banco.Cortar(p.TipoParcela?.Trim(), 30),
                ["Parcelas"] = p.Parcelas is null ? null : JsonSerializer.Serialize(p.Parcelas.Select(x => new
                {
                    id = x.Id, tipo = Banco.Cortar(x.Tipo?.Trim(), 30), valorContrato = x.ValorContrato, numero = x.Numero, total = x.Total
                })),
                ["AplicarUltimo"] = p.AplicarUltimo,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400) ?? "",
                ["TotalPrevia"] = p.TotalPrevia,
                ["SomenteConferir"] = p.SomenteConferir
            }, usuario, http.RequestAborted);
            var geral = linhas.Count > 0 ? linhas[0] : null;
            if (geral is null) return Resposta.Atencao("Não foi possível ler as parcelas. Abra a ficha de novo.");
            // sem parcela na linha não há prévia para mostrar; na gravação, qualquer recusa é recusa
            if (!geral.Bool("SUCESSO_GERAL") && (!p.SomenteConferir || geral.GetValueOrDefault("ID_PARCELA") is null))
                return Resposta.Atencao(geral.Texto("MENSAGEM_GERAL"));
            return Resposta.Ok(linhas, geral.Texto("MENSAGEM_GERAL"));
        });

    private static Task<IResult> DadosDesfazer(int id, ReajusteDesfazerPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Reajuste_Dados_Desfazer", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdReajusteDados"] = id,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400) ?? "",
                ["SomenteConferir"] = p.SomenteConferir
            }, usuario, http.RequestAborted);
            if (!linha.Bool("SUCESSO")) return Resposta.Atencao(linha.Texto("MENSAGEM"));
            return Resposta.Ok(linha, linha.Texto("MENSAGEM"));
        });

    /// <summary>Planilha das parcelas de venda do mês: formato=json (para a tela) ou xlsx (arquivo).
    /// porEmpresa=true: além da aba com todas, uma aba por empresa.</summary>
    private static Task<IResult> Planilha(string? mes, int? idEmpresa, string? formato, bool? porEmpresa, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            if (!LerMes(mes, out var m)) return Resposta.Atencao("Mês inválido.");
            var linhas = await banco.ExecutarAsync("FIN.FIN_Reajuste_Planilha_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["MesVencimento"] = m,
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null
            }, usuario, http.RequestAborted);
            if (!string.Equals(formato, "xlsx", StringComparison.OrdinalIgnoreCase)) return Resposta.Ok(linhas);

            var mesRef = m ?? DateOnly.FromDateTime(DateTime.Today.AddMonths(1));
            var rotuloMes = mesRef.ToString("MM/yyyy");
            var colunas = new List<ColunaPlanilha>
            {
                new("Vencimento", TipoColuna.Data, 12),
                new("Tipo de parcela", TipoColuna.Texto, 16),
                new("Nº da parcela", TipoColuna.Texto, 12),
                new("Cliente", TipoColuna.Texto, 42),
                new("Valor", TipoColuna.Moeda, 14),
                new("Empresa", TipoColuna.Texto, 24),
                new("Obra", TipoColuna.Texto, 30),
                new("Unidade", TipoColuna.Texto, 16)
            };
            object?[] Linha(Linha l) => new object?[]
            {
                l.GetValueOrDefault("DT_VENCIMENTO"), l.Texto("TIPO_PARCELA"), l.Texto("NUMERO_PARCELA"), l.Texto("CLIENTE"),
                l.GetValueOrDefault("VALOR"), l.Texto("EMPRESA"), l.Texto("OBRA"), l.Texto("UNIDADE")
            };
            var abas = new List<AbaPlanilha>
            {
                new() { Nome = "Parcelas " + mesRef.ToString("MM-yyyy"), Titulo = "Parcelas de venda a vencer em " + rotuloMes, Colunas = colunas, Linhas = linhas.Select(Linha).ToList() }
            };
            if (porEmpresa == true)
                foreach (var g in linhas.GroupBy(l => l.Texto("EMPRESA")).OrderBy(g => g.Key))
                    abas.Add(new AbaPlanilha { Nome = g.Key, Titulo = g.Key + " - parcelas de venda a vencer em " + rotuloMes, Colunas = colunas, Linhas = g.Select(Linha).ToList() });

            var bytes = PlanilhaXlsx.Gerar(abas);
            return Results.File(bytes, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                "Parcelas_venda_" + mesRef.ToString("yyyy-MM") + ".xlsx");
        });
}
