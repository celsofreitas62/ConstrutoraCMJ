// =============================================================================
//  SistemaCMJ.Api - Endpoints/RenegociacaoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (P40b)
//  Descrição : Renegociação de parcelas a receber, com juros (P40). A API só
//              repassa: regras e permissão estão nas procedures FIN_Renegociacao_*.
//                GET  /api/fin/renegociacoes                 de um lançamento (idLancamento),
//                                                            de um cliente (idPessoa) ou as ativas
//                GET  /api/fin/renegociacoes/parcelas        parcelas da mesma compra (idParcela)
//                POST /api/fin/renegociacoes                 prévia (somenteConferir, o padrão) ou
//                                                            gravação, com os avisos da baixa
//                POST /api/fin/renegociacoes/{id}/desfazer   { motivo, somenteConferir }
//                POST /api/fin/renegociacoes/{id}/arquivo    { acao: IMPRIMIR | EXPORTAR } (P40c)
//                                                            demonstrativo em PDF, registrado em SIS.Saida
// =============================================================================
using System.Security.Cryptography;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record RenegociacaoPedido(long[]? Parcelas, string? DtCalculo, int? QtdParcelas, string? PrimeiroVencimento, string[]? Vencimentos, decimal? Multa, decimal? Juros,
                                        string? Motivo = null, string[]? AvisosConfirmados = null, decimal? TotalPrevia = null, bool SomenteConferir = true);
public sealed record RenegociacaoDesfazerPedido(string? Motivo, bool SomenteConferir = true);

public sealed record RenegociacaoArquivoPedido(string? Acao);

public static class RenegociacaoEndpoints
{
    private const string Tela = "fin/lancamentos.html?tipo=R";
    private static readonly JsonSerializerOptions Opcoes = new() { PropertyNameCaseInsensitive = true };

    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/renegociacoes", Listar);
        app.MapGet("/api/fin/renegociacoes/parcelas", Parcelas);
        app.MapPost("/api/fin/renegociacoes", Gravar);
        app.MapPost("/api/fin/renegociacoes/{id:int}/desfazer", Desfazer);
        app.MapPost("/api/fin/renegociacoes/{id:int}/arquivo", Arquivo);
    }

    private static Task<IResult> Listar(long? idLancamento, int? idPessoa, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Renegociacao_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdLancamento"] = idLancamento is > 0 ? idLancamento : null,
                ["IdPessoa"] = idPessoa is > 0 ? idPessoa : null
            }, usuario, http.RequestAborted);
            foreach (var l in linhas)
            {
                l["ORIGENS"] = BaixaEndpoints.ComoJson(l.Texto("ORIGENS"));
                l["PARCELAS"] = BaixaEndpoints.ComoJson(l.Texto("PARCELAS"));
            }
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Parcelas(long? idParcela, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            if (idParcela is not > 0) return Resposta.Atencao("Escolha a parcela a renegociar.");
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Renegociacao_Parcela_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdParcela"] = idParcela
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Gravar(RenegociacaoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            if (!BaixaEndpoints.LerData(p.DtCalculo, out var calculo)) return Resposta.Atencao("Data do cálculo inválida.");
            if (!BaixaEndpoints.LerData(p.PrimeiroVencimento, out var primeiro)) return Resposta.Atencao("Primeiro vencimento inválido.");
            if (p.Multa is > 999_999_999_999m || p.Juros is > 999_999_999_999m) return Resposta.Atencao("Confira a multa e os juros.");
            if (!p.SomenteConferir && p.TotalPrevia is null) return Resposta.Atencao("Confira a prévia antes de gravar.");
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Renegociacao_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Parcelas"] = JsonSerializer.Serialize((p.Parcelas ?? []).Distinct().Take(500)),
                ["DtCalculo"] = calculo,
                ["QtdParcelas"] = p.QtdParcelas,
                ["PrimeiroVencimento"] = primeiro,
                ["Vencimentos"] = p.Vencimentos is { Length: > 0 } v ? JsonSerializer.Serialize(v) : null,
                ["Multa"] = p.Multa,
                ["Juros"] = p.Juros,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400) ?? "",
                ["AvisosConfirmados"] = Banco.Cortar(string.Join(",", (p.AvisosConfirmados ?? []).Select(a => a.Trim().ToUpperInvariant())), 1000),
                ["TotalPrevia"] = p.TotalPrevia,
                ["SomenteConferir"] = p.SomenteConferir
            }, usuario, http.RequestAborted);
            var geral = linhas.Count > 0 ? linhas[0] : null;
            if (geral is null) return Resposta.Atencao("Não foi possível ler as parcelas. Abra a ficha de novo.");
            var mensagem = geral.Texto("MENSAGEM_GERAL");
            var dados = new
            {
                parcelas = linhas.Where(l => l.Int("NUMERO") is not null).Select(l => new
                {
                    numero = l.Int("NUMERO"), vencimento = l["DT_VENCIMENTO"], principal = l["PRINCIPAL"], encargos = l["ENCARGOS"], valor = l["VALOR"]
                }),
                saldo = geral["SALDO"], encargosAnteriores = geral["ENCARGOS_ANTERIORES"], multa = geral["MULTA"], juros = geral["JUROS"], multaCalculada = geral["MULTA_CALCULADA"], jurosCalculados = geral["JUROS_CALCULADOS"],
                total = geral["TOTAL"], dias = geral.Int("DIAS_ATRASO"), pedeMotivo = geral.Bool("PEDE_MOTIVO"), pendente = geral.Bool("PENDENTE"), avisos = BaixaEndpoints.ComoJson(geral.Texto("AVISOS")),
                id = geral.Int("ID_RENEGOCIACAO"), idLancamento = geral.Long("ID_LANCAMENTO")
            };
            if (!geral.Bool("SUCESSO_GERAL"))
                return Results.Json(new { sucesso = false, tipo = geral.Bool("PENDENTE") ? "PENDENTE" : "ATENCAO", mensagem, dados });
            return Resposta.Ok(dados, mensagem);
        });

    private static Task<IResult> Desfazer(int id, RenegociacaoDesfazerPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Renegociacao_Desfazer", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdRenegociacao"] = id,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400) ?? "",
                ["SomenteConferir"] = p.SomenteConferir
            }, usuario, http.RequestAborted);
            if (!linha.Bool("SUCESSO")) return Resposta.Atencao(linha.Texto("MENSAGEM"));
            return Resposta.Ok(linha, linha.Texto("MENSAGEM"));
        });

    private static Task<IResult> Arquivo(int id, RenegociacaoArquivoPedido p, HttpContext http, Banco banco, IConfiguration configuracao, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var acao = (p.Acao ?? "IMPRIMIR").Trim().ToUpperInvariant();
            if (acao is not ("IMPRIMIR" or "EXPORTAR")) return Resposta.Atencao("Saída inválida.");
            var tela = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Saida_Obter", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Tela"] = Tela,
                ["Acao"] = acao
            }, usuario, http.RequestAborted);
            if (!tela.Bool("SUCESSO")) return Resposta.Atencao(tela.Texto("MENSAGEM"));

            var linhas = await banco.ExecutarAsync("FIN.FIN_Renegociacao_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdRenegociacao"] = id
            }, usuario, http.RequestAborted);
            var l = linhas.FirstOrDefault();
            if (l is null) return Resposta.Atencao("Renegociação não encontrada.");
            if (l.Texto("SITUACAO") != "ATIVA") return Resposta.Atencao("Esta renegociação foi desfeita: não há demonstrativo para assinar.");
            var r = new RenegociacaoDados(id, Convert.ToDateTime(l["DT_RENEGOCIACAO"]), Convert.ToDateTime(l["DT_CALCULO"]), Convert.ToDecimal(l["VALOR_SALDO"]),
                Convert.ToDecimal(l["MULTA"]), Convert.ToDecimal(l["JUROS"]), Convert.ToDecimal(l["VALOR_TOTAL"]), l.Texto("CLIENTE"), l.Texto("CPF_CNPJ"), l.Texto("EMPRESA"),
                l.Texto("EMPRESA_CNPJ"), l.Texto("CIDADE"), l.Texto("CENTRO"), l.Texto("INDICE"),
                JsonSerializer.Deserialize<List<RenegociacaoOrigem>>(l.Texto("ORIGENS"), Opcoes) ?? new(),
                JsonSerializer.Deserialize<List<RenegociacaoParcela>>(l.Texto("PARCELAS"), Opcoes) ?? new());

            var conteudo = RenegociacaoPdf.Gerar(r, SaidaEndpoints.Identidade(tela, configuracao));
            var nome = RelatorioSaida.NomeSeguro("Renegociacao_" + id + "_" + r.Cliente, "Renegociacao") + ".pdf";
            var reg = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Saida_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Tela"] = Tela,
                ["Acao"] = acao,
                ["Formato"] = "PDF",
                ["Titulo"] = "Demonstrativo da renegociação nº " + id,
                ["Filtros"] = Banco.Cortar("Empresa: " + r.Empresa + " · Cliente: " + r.Cliente, 1000),
                ["QtdLinhas"] = r.Parcelas.Count,
                ["Arquivo"] = nome,
                ["Tamanho"] = (long)conteudo.Length,
                ["Hash"] = Convert.ToHexString(SHA256.HashData(conteudo))
            }, usuario, http.RequestAborted);
            if (!reg.Bool("SUCESSO")) return Resposta.Atencao(reg.Texto("MENSAGEM"));
            return Results.File(conteudo, "application/pdf", nome);
        });
}
