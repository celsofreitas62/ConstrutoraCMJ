// =============================================================================
//  SistemaCMJ.Api - Endpoints/RetornoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B4e)
//  Descrição : Retorno de boletos do Sicredi (arquivo CNAB 240).
//                POST /api/cob/retornos/previa    formulário: arquivo
//                     o que vai acontecer com cada boleto; não grava nada
//                POST /api/cob/retornos           formulário: arquivo, hash, qtdPagos, valorPagos (com ponto)
//                     os três são os da prévia que a pessoa viu e são obrigatórios: se o arquivo ou os
//                     pagamentos mudaram, o banco recusa. Grava o retorno e, em seguida, baixa os pagos
//                     (também os de retornos anteriores que esperavam). São duas transações: se a baixa
//                     falhar, o retorno continua gravado e a resposta diz isso em "baixa"
//                POST /api/cob/retornos/baixar    { idRetorno, motivo, somenteConferir }
//                     repete a baixa dos pagos que ficaram pendentes; idRetorno vazio = todos
//                GET  /api/cob/retornos/de-fora?idRetorno=      pagos de boletos emitidos fora do SisCMJ
//                POST /api/cob/retornos/de-fora/{idItem}/baixar { idParcela, confirmado, motivo, somenteConferir }
//                     um a um; com aviso e sem confirmado, volta pendente = true e nada é gravado
//              O arquivo é lido como Latin-1 (os nomes podem vir com acento). Regras e
//              permissões ficam nas procedures COBR_Retorno_*. Os botões são do módulo B5.
// =============================================================================
using System.Globalization;
using System.Text;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record RetornoBaixarPedido(long? IdRetorno, string? Motivo, bool? SomenteConferir);
public sealed record RetornoDeForaPedido(long? IdParcela, bool? Confirmado, string? Motivo, bool? SomenteConferir);

public static class RetornoEndpoints
{
    // proteção técnica, não regra de negócio: são mais de 20 mil linhas, e um retorno real tem algumas dezenas
    private const int TamanhoMaximoMb = 5;

    public static void Mapear(WebApplication app)
    {
        app.MapPost("/api/cob/retornos/previa", Previa);
        app.MapPost("/api/cob/retornos", Gravar);
        app.MapPost("/api/cob/retornos/baixar", Baixar);
        app.MapGet("/api/cob/retornos/de-fora", DeForaListar);
        app.MapPost("/api/cob/retornos/de-fora/{idItem:long}/baixar", DeForaBaixar);
    }

    /// <summary>Lê o arquivo do formulário. Erro preenchido = mostrar à pessoa.</summary>
    private static async Task<(string Erro, string Nome, string Conteudo, IFormCollection? Form)> LerArquivo(HttpContext http)
    {
        const string escolha = "Escolha o arquivo de retorno do banco.";
        if (!http.Request.HasFormContentType) return (escolha, "", "", null);
        var form = await http.Request.ReadFormAsync(http.RequestAborted);
        var arquivo = form.Files.GetFile("arquivo");
        if (arquivo is null || arquivo.Length == 0) return (escolha, "", "", form);
        if (arquivo.Length > TamanhoMaximoMb * 1048576L) return ("O arquivo é grande demais para um retorno do banco. Confira se escolheu o arquivo certo.", "", "", form);

        await using var origem = arquivo.OpenReadStream();
        using var memoria = new MemoryStream();
        await origem.CopyToAsync(memoria, http.RequestAborted);
        return ("", Banco.Cortar(Path.GetFileName(arquivo.FileName ?? "").Trim(), 260), Encoding.Latin1.GetString(memoria.ToArray()), form);
    }

    private static string Dia(object? valor) => valor is null ? "" : Convert.ToDateTime(valor).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    private static JsonElement Json(string texto)
    {
        using var doc = JsonDocument.Parse(texto.Length == 0 ? "[]" : texto);
        return doc.RootElement.Clone();
    }

    private static Task<IResult> Previa(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var (erro, nome, conteudo, _) = await LerArquivo(http);
            if (erro.Length > 0) return Resposta.Atencao(erro);
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("COBR.COBR_Retorno_Previa_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Conteudo"] = conteudo
            }, usuario, http.RequestAborted);
            var geral = linhas[0];
            if (!geral.Bool("SUCESSO_GERAL")) return Resposta.Atencao(geral.Texto("MENSAGEM_GERAL"));
            return Resposta.Ok(new
            {
                arquivo = nome, hash = geral.Texto("HASH_SHA256"), aviso = geral.Texto("AVISO_GERAL"), idConvenio = geral.Int("ID_CONVENIO"), empresa = geral.Texto("EMPRESA"),
                homologacao = geral.Bool("HOMOLOGACAO"), numero = geral.Int("NUMERO"), geracao = geral["DT_GERACAO"], qtdTitulos = geral.Int("QTD_TITULOS"),
                qtdPagos = geral.Int("QTD_PAGOS"), valorPagos = geral["VALOR_PAGOS"], qtdRegistrados = geral.Int("QTD_REGISTRADOS"), qtdRecusados = geral.Int("QTD_RECUSADOS"),
                qtdBaixados = geral.Int("QTD_BAIXADOS"), qtdConferir = geral.Int("QTD_CONFERIR"), qtdDeFora = geral.Int("QTD_DE_FORA"), valorTarifas = geral["VALOR_TARIFAS"],
                titulos = linhas.Where(l => l.Int("LINHA") is not null).Select(l => new
                {
                    linha = l.Int("LINHA"), acao = l.Texto("ACAO"), codigo = l.Texto("CODIGO"), mensagem = l.Texto("MENSAGEM"), aviso = l.Texto("AVISO").Trim(), movimento = l.Texto("MOVIMENTO"),
                    idBoleto = l.Long("ID_BOLETO"), idLancamento = l.Long("ID_LANCAMENTO"), idParcela = l.Long("ID_PARCELA"), nossoNumero = l.Texto("NOSSO_NUMERO"),
                    cliente = l.Texto("CLIENTE"), cpfCnpj = l.Texto("CPF_CNPJ"), parcela = l.Int("PARCELA"), qtdParcelas = l.Int("QTD_PARCELAS"), vencimento = Dia(l["DT_VENCIMENTO"]),
                    valor = l["VALOR"], multa = l["MULTA"], juros = l["JUROS"], valorPago = l["VALOR_PAGO"], pagamento = Dia(l["DT_OCORRENCIA"]), credito = Dia(l["DT_CREDITO"]), tarifa = l["TARIFA"]
                }).ToList()
            }, geral.Texto("MENSAGEM_GERAL"));
        });

    private static Task<IResult> Gravar(HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var (erro, nome, conteudo, form) = await LerArquivo(http);
            if (erro.Length > 0) return Resposta.Atencao(erro);
            var hash = form!["hash"].ToString().Trim().ToUpperInvariant();
            if (hash.Length != 64 || !int.TryParse(form["qtdPagos"], NumberStyles.None, CultureInfo.InvariantCulture, out var qtdPagos)
                || !decimal.TryParse(form["valorPagos"], NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var valorPagos))
                return Resposta.Atencao("Confira a prévia antes de gravar o retorno.");

            // daqui em diante não se cancela: a pessoa sair da tela não pode parar a gravação no meio
            var usuario = http.Usuario();
            var l = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Retorno_Processar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Conteudo"] = conteudo,
                ["Hash"] = hash,
                ["Arquivo"] = nome,
                ["QtdPagos"] = qtdPagos,
                ["ValorPagos"] = valorPagos
            }, usuario);
            if (!l.Bool("SUCESSO")) return Resposta.Atencao(l.Texto("MENSAGEM"));

            // o retorno já está gravado: falha na baixa não pode parecer que nada foi feito
            Linha baixa;
            try { baixa = await BaixarPagos(banco, usuario, null, null, false); }
            catch (Exception e)
            {
                logger.LogError(e, "Retorno {Id} gravado, mas a baixa dos pagos falhou.", l.Long("ID"));
                await banco.RegistrarErroAsync("POST /api/cob/retornos", "Baixa dos pagos, retorno " + l.Long("ID"), e);
                baixa = new Linha { ["SUCESSO"] = false, ["MENSAGEM"] = "Não foi possível baixar os boletos pagos. O erro foi registrado para análise." };
            }
            var temPagos = l.Int("QTD_PAGOS") > 0;
            var teveBaixa = baixa.Bool("SUCESSO") && (baixa.Int("QTD_BAIXADOS") ?? 0) + (baixa.Int("QTD_JA_BAIXADOS") ?? 0) + (baixa.Int("QTD_FORA") ?? 0) + (baixa.Int("QTD_ESPERA") ?? 0) > 0;
            var frase = teveBaixa ? " " + baixa.Texto("MENSAGEM")
                      : !baixa.Bool("SUCESSO") && temPagos ? " O retorno ficou gravado, mas os pagamentos não foram baixados: " + baixa.Texto("MENSAGEM") : "";
            return Resposta.Ok(new
            {
                id = l.Long("ID"), numero = l.Int("NUMERO"), aviso = l.Texto("AVISO"), qtdTitulos = l.Int("QTD_TITULOS"), qtdRegistrados = l.Int("QTD_REGISTRADOS"), qtdRecusados = l.Int("QTD_RECUSADOS"),
                qtdBaixados = l.Int("QTD_BAIXADOS"), qtdPix = l.Int("QTD_PIX"), qtdPagos = l.Int("QTD_PAGOS"), valorPagos = l["VALOR_PAGOS"], qtdConferir = l.Int("QTD_CONFERIR"), qtdDeFora = l.Int("QTD_DE_FORA"),
                baixa = DadosDaBaixa(baixa)
            }, l.Texto("MENSAGEM") + frase);
        });

    private static Task<Linha> BaixarPagos(Banco banco, Contexto usuario, long? idRetorno, string? motivo, bool conferir) =>
        banco.ExecutarUmaLinhaAsync("COBR.COBR_Retorno_Baixar", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["IdRetorno"] = idRetorno,
            ["Motivo"] = Banco.Cortar(motivo?.Trim(), 400),
            ["SomenteConferir"] = conferir
        }, usuario);

    private static object DadosDaBaixa(Linha l) => new
    {
        sucesso = l.Bool("SUCESSO"), mensagem = l.Texto("MENSAGEM"), qtdBaixados = l.Int("QTD_BAIXADOS") ?? 0, valorBaixados = l.GetValueOrDefault("VALOR_BAIXADOS") ?? 0m,
        qtdJaBaixados = l.Int("QTD_JA_BAIXADOS") ?? 0, qtdFora = l.Int("QTD_FORA") ?? 0, qtdEspera = l.Int("QTD_ESPERA") ?? 0, itens = Json(l.Texto("ITENS"))
    };

    private static Task<IResult> Baixar(RetornoBaixarPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var l = await BaixarPagos(banco, http.Usuario(), p.IdRetorno, p.Motivo, p.SomenteConferir ?? false);
            return l.Bool("SUCESSO") ? Resposta.Ok(DadosDaBaixa(l), l.Texto("MENSAGEM")) : Resposta.Atencao(l.Texto("MENSAGEM"));
        });

    private static Task<IResult> DeForaListar(long? idRetorno, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("COBR.COBR_Retorno_De_Fora_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdRetorno"] = idRetorno
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas.Select(l => new
            {
                id = l.Long("ID_RETORNO_ITEM"), idRetorno = l.Long("ID_RETORNO"), retorno = l.Int("RETORNO"), empresa = l.Texto("EMPRESA"), nossoNumero = l.Texto("NOSSO_NUMERO"),
                cliente = l.Texto("CLIENTE"), cpfCnpj = l.Texto("CPF_CNPJ"), vencimento = Dia(l["DT_VENCIMENTO"]), valor = l["VALOR"], multa = l["MULTA"], juros = l["JUROS"], valorPago = l["VALOR_PAGO"],
                pagamento = Dia(l["DT_OCORRENCIA"]), credito = Dia(l["DT_CREDITO"]), codigo = l.Texto("CODIGO"), mensagem = l.Texto("MENSAGEM"), idParcelaSugerida = l.Long("ID_PARCELA_SUGERIDA"),
                parcelas = Json(l.Texto("PARCELAS"))
            }).ToList());
        });

    private static Task<IResult> DeForaBaixar(long idItem, RetornoDeForaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            if (p.IdParcela is null) return Resposta.Atencao("Escolha a parcela que este boleto pagou.");
            var usuario = http.Usuario();
            var l = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Retorno_De_Fora_Baixar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdRetornoItem"] = idItem,
                ["IdParcela"] = p.IdParcela,
                ["Confirmado"] = p.Confirmado ?? false,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400),
                ["SomenteConferir"] = p.SomenteConferir ?? false
            }, usuario);
            // pendente = falta só a pessoa confirmar o aviso: não é erro, mas nada foi gravado
            if (!l.Bool("SUCESSO") && !l.Bool("PENDENTE")) return Resposta.Atencao(l.Texto("MENSAGEM"));
            return Resposta.Ok(new { pendente = l.Bool("PENDENTE"), aviso = l.Texto("AVISO"), idBaixa = l.Long("ID_BAIXA"), idLancamento = l.Long("ID_LANCAMENTO") }, l.Texto("MENSAGEM"));
        });
}
