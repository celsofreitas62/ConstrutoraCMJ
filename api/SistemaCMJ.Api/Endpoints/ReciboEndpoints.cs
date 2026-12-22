// =============================================================================
//  SistemaCMJ.Api - Endpoints/ReciboEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 22/12/2026 (P29b)
//  Descrição : Recibo de recebimento (P29). {idBaixa} é qualquer baixa do
//              recebimento: parcelas do mesmo cliente e da mesma empresa
//              recebidas juntas saem num recibo só.
//                POST /api/fin/recibos/{idBaixa}/conferir  o recibo como sairia
//                     (número vazio se ainda não existe) e o aviso; nada gravado
//                POST /api/fin/recibos/{idBaixa}/arquivo   { acao: IMPRIMIR | EXPORTAR }
//                     emite (ou reemite como 2ª via) e devolve o PDF
//              Regras, permissão e numeração ficam na FIN.FIN_Recibo_Emitir;
//              o desenho, no Infra/ReciboPdf.cs. Toda saída é registrada em
//              SIS.Saida (tela Contas a receber), como no menu "Saídas".
//              O PDF é montado uma vez ANTES de emitir: se o desenho falhar,
//              nenhum número é gasto.
// =============================================================================
using System.Security.Cryptography;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record ReciboPedido(string? Acao);

public static class ReciboEndpoints
{
    private const string Tela = "fin/lancamentos.html?tipo=R";
    private static readonly JsonSerializerOptions Opcoes = new() { PropertyNameCaseInsensitive = true };

    public static void Mapear(WebApplication app)
    {
        app.MapPost("/api/fin/recibos/{idBaixa:long}/conferir", Conferir);
        app.MapPost("/api/fin/recibos/{idBaixa:long}/arquivo", Arquivo);
    }

    private static Task<Linha> EmitirAsync(long idBaixa, string acao, bool conferir, Banco banco, Contexto usuario, HttpContext http) =>
        banco.ExecutarUmaLinhaAsync("FIN.FIN_Recibo_Emitir", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["IdBaixa"] = idBaixa,
            ["Acao"] = acao,
            ["SomenteConferir"] = conferir
        }, usuario, http.RequestAborted);

    private static ReciboDados Dados(Linha l) => new(
        l.Texto("NUMERO"), l.Int("VIA") ?? 1, Convert.ToDateTime(l["DT_EMISSAO"]), Convert.ToDateTime(l["DT_PAGAMENTO"]), l.Texto("FORMA"),
        Convert.ToDecimal(l["VALOR"]), l.Texto("VALOR_EXTENSO"), l.Texto("EMPRESA_NOME"), l.Texto("EMPRESA_CNPJ"), l.Texto("EMPRESA_ENDERECO"),
        l.Texto("CIDADE"), l.Texto("PESSOA_NOME"), l.Texto("PESSOA_CPF_CNPJ"), l.Texto("RESSALVA"), l.Texto("ASSINANTE"), l.Texto("CHEQUE_TEXTO"),
        JsonSerializer.Deserialize<List<ReciboItem>>(l.Texto("ITENS"), Opcoes) ?? new());

    private static Task<IResult> Conferir(long idBaixa, ReciboPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var l = await EmitirAsync(idBaixa, Acao(p), true, banco, http.Usuario(), http);
            if (!l.Bool("SUCESSO")) return Resposta.Atencao(l.Texto("MENSAGEM"));
            var r = Dados(l);
            return Resposta.Ok(new
            {
                numero = r.Numero, via = r.Via, valor = r.Valor, dtPagamento = r.Pagamento.ToString("yyyy-MM-dd"), empresa = r.EmpresaNome,
                cliente = r.PessoaNome, idPessoa = l.Int("ID_PESSOA"), idEmpresa = l.Int("ID_EMPRESA"), parcelas = r.Itens.Count, aviso = l.Texto("AVISO")
            }, l.Texto("MENSAGEM"));
        });

    private static string Acao(ReciboPedido p) => (p.Acao ?? "IMPRIMIR").Trim().ToUpperInvariant();

    private sealed record Montado(byte[] Conteudo, string Nome, ReciboDados Dados);

    /// <summary>Confere a permissão, monta uma vez sem gravar, emite e monta o definitivo; devolve a recusa em texto quando não pode.</summary>
    private static async Task<(Montado? Recibo, string Recusa)> MontarAsync(long idBaixa, string acao, Banco banco, Contexto usuario,
                                                                            IConfiguration configuracao, HttpContext http)
    {
        var tela = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Saida_Obter", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["Tela"] = Tela,
            ["Acao"] = acao
        }, usuario, http.RequestAborted);
        if (!tela.Bool("SUCESSO")) return (null, tela.Texto("MENSAGEM"));
        var id = SaidaEndpoints.Identidade(tela, configuracao);

        var ensaio = await EmitirAsync(idBaixa, acao, true, banco, usuario, http);
        if (!ensaio.Bool("SUCESSO")) return (null, ensaio.Texto("MENSAGEM"));
        ReciboPdf.Gerar(Dados(ensaio), id);

        var emitido = await EmitirAsync(idBaixa, acao, false, banco, usuario, http);
        if (!emitido.Bool("SUCESSO")) return (null, emitido.Texto("MENSAGEM"));
        var r = Dados(emitido);
        var nome = RelatorioSaida.NomeSeguro("Recibo_" + r.Numero + "_" + r.PessoaNome, "Recibo") + ".pdf";
        return (new Montado(ReciboPdf.Gerar(r, id), nome, r), "");
    }

    private static Task<IResult> Arquivo(long idBaixa, ReciboPedido p, HttpContext http, Banco banco, IConfiguration configuracao, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var acao = Acao(p);
            if (acao is not ("IMPRIMIR" or "EXPORTAR")) return Resposta.Atencao("Saída inválida.");
            var (m, recusa) = await MontarAsync(idBaixa, acao, banco, usuario, configuracao, http);
            if (m is null) return Resposta.Atencao(recusa);

            var reg = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Saida_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Tela"] = Tela,
                ["Acao"] = acao,
                ["Formato"] = "PDF",
                ["Titulo"] = Banco.Cortar("Recibo nº " + m.Dados.Numero + (m.Dados.Via > 1 ? " (" + m.Dados.Via + "ª via)" : ""), 200),
                ["Filtros"] = Banco.Cortar("Empresa: " + m.Dados.EmpresaNome + " · Cliente: " + m.Dados.PessoaNome, 1000),
                ["QtdLinhas"] = m.Dados.Itens.Count,
                ["Arquivo"] = m.Nome,
                ["Tamanho"] = (long)m.Conteudo.Length,
                ["Hash"] = Convert.ToHexString(SHA256.HashData(m.Conteudo))
            }, usuario, http.RequestAborted);
            if (!reg.Bool("SUCESSO")) return Resposta.Atencao(reg.Texto("MENSAGEM"));
            return Results.File(m.Conteudo, "application/pdf", m.Nome);
        });
}
