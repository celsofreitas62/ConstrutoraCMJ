// =============================================================================
//  SistemaCMJ.Api - Endpoints/BoletoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 22/12/2026 (B2c)
//  Descrição : Boletos Sicredi (tela COB-0001). Lista e ficha (B5c1):
//                GET  /api/cob/boletos               uma página da lista; tudo=true (menu Saídas) traz todas
//                GET  /api/cob/boletos/resumo        quadros do alto e as empresas do filtro
//                GET  /api/cob/boletos/{id}          um boleto, com a linha do tempo (HISTORICO e SAIDAS em JSON)
//                     pagarEm=AAAA-MM-DD: a segunda via do vencido nessa data (SEGUNDA_VIA; sem ela, hoje)
//              Emitir e cancelar (B5c2):
//                GET  /api/cob/boletos/a-emitir      parcelas que podem ser escolhidas e as empresas ligadas
//                POST /api/cob/boletos/emitir        { parcelas: [1,2], avisos, somenteConferir, qtdPrevia, totalPrevia }
//                     prévia por padrão, uma linha por parcela com o motivo; para gravar, a
//                     quantidade e o total da prévia são obrigatórios (mudou = nada é emitido)
//                POST /api/cob/boletos/{id}/cancelar { motivo }: cancela o que não foi ao banco ou
//                     pede a baixa do que já foi
//              PDF, um por página, vários num arquivo só:
//                POST /api/cob/boletos/pdf/conferir  { boletos: [1,2], acao, conferencia }
//                     o que pode sair, com o motivo dos outros e os avisos; nada gravado
//                POST /api/cob/boletos/pdf           o mesmo pedido, acao IMPRIMIR ou EXPORTAR
//                     devolve o PDF. Aqui é tudo ou nada: a tela manda só os que a
//                     conferência liberou; se um deles não pode mais sair, recusa
//                     (nunca sai um PDF com boleto faltando sem ninguém ver)
//              conferencia = true: aceita o que o banco ainda não confirmou e o de
//              homologação, que saem com tarja e não se pagam.
//              Regras, permissão e limite ficam na COBR_Boleto_Impressao_Listar; o
//              desenho, no Infra/BoletoPdf.cs. Toda saída é registrada em SIS.Saida
//              (tela Boletos) e, boleto a boleto, em COBR.Boleto_Saida; sem registro o
//              arquivo não sai.
//              E-mail ao cliente (B6b), um por cliente e empresa:
//                POST /api/cob/boletos/email/conferir { boletos: [1,2] }
//                     os e-mails como sairiam (destinatários, assunto e texto prontos), com
//                     o que vai e o que fica de fora; nada gravado
//                POST /api/cob/boletos/email { boletos, para, cc, copiaParaMim, assunto, mensagem }
//                     um e-mail, com os boletos num PDF. Fila de e-mail e registro de cada
//                     boleto na mesma transação (COBR_Boleto_Email_Enviar)
//              Segunda via do vencido (B6c): no PDF e no e-mail, dataPagamento (vazia = hoje) é o
//              dia em que o cliente vai pagar. O boleto é o mesmo; o PDF mostra a mais o valor com
//              multa e juros nesse dia (COBR.fn_COBR_Boleto_Segunda_Via).
// =============================================================================
using System.Globalization;
using System.Security.Cryptography;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record BoletoPdfPedido(long[]? Boletos, string? Acao, bool? Conferencia, DateOnly? DataPagamento);

public sealed record BoletoEmitirPedido(long[]? Parcelas, string? Avisos, bool? SomenteConferir, int? QtdPrevia, decimal? TotalPrevia);
public sealed record BoletoCancelarPedido(string? Motivo);
public sealed record BoletoEmailPedido(long[]? Boletos, string? Para, string? Cc, bool? CopiaParaMim, string? Assunto, string? Mensagem, DateOnly? DataPagamento);

public static class BoletoEndpoints
{
    private const string Tela = "cob/boletos.html";
    /// <summary>Limite técnico do texto do e-mail: cabe o máximo de boletos por PDF, cada um com o código PIX. Acima, recusa em vez de cortar.</summary>
    private const int MensagemMax = 100_000;

    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/cob/boletos", Listar);
        app.MapGet("/api/cob/boletos/resumo", Resumo);
        app.MapGet("/api/cob/boletos/{id:long}", Obter);
        app.MapGet("/api/cob/boletos/a-emitir", AEmitir);
        app.MapPost("/api/cob/boletos/emitir", Emitir);
        app.MapPost("/api/cob/boletos/{id:long}/cancelar", Cancelar);
        app.MapPost("/api/cob/boletos/pdf/conferir", Conferir);
        app.MapPost("/api/cob/boletos/pdf", Pdf);
        app.MapPost("/api/cob/boletos/email/conferir", EmailConferir);
        app.MapPost("/api/cob/boletos/email", Email);
    }

    private static Task<IResult> Listar(string? situacao, int? empresa, string? campoData, DateOnly? de, DateOnly? ate, string? ambiente, string? busca, string? ordem, int? pagina, bool? tudo, string? formato,
                                        HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarAsync("COBR.COBR_Boleto_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Situacao"] = Banco.Cortar(situacao, 15),
                ["IdEmpresa"] = empresa,
                ["CampoData"] = Banco.Cortar(campoData, 12),
                ["De"] = de,
                ["Ate"] = ate,
                ["Ambiente"] = Banco.Cortar(ambiente, 12),
                ["Busca"] = Banco.Cortar(busca, 100),
                ["Ordem"] = Banco.Cortar(ordem, 12),
                ["Pagina"] = pagina ?? 1,
                ["Tudo"] = tudo ?? false,
                ["Formato"] = Banco.Cortar(formato, 4)
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Resumo(int? empresa, string? campoData, DateOnly? de, DateOnly? ate, string? ambiente, string? busca, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            return Resposta.Ok(await banco.ExecutarUmaLinhaAsync("COBR.COBR_Boleto_Resumo", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = empresa,
                ["CampoData"] = Banco.Cortar(campoData, 12),
                ["De"] = de,
                ["Ate"] = ate,
                ["Ambiente"] = Banco.Cortar(ambiente, 12),
                ["Busca"] = Banco.Cortar(busca, 100)
            }, usuario, http.RequestAborted));
        });

    private static Task<IResult> Obter(long id, DateOnly? pagarEm, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("COBR.COBR_Boleto_Obter", new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario, ["IdBoleto"] = id, ["DataPagamento"] = pagarEm }, usuario, http.RequestAborted);
            if (linhas.Count == 0) return Resposta.Atencao("Boleto não encontrado, ou você não tem permissão para ver os boletos.");
            return linhas[0].Texto("RECUSA_DATA") is { Length: > 0 } recusa ? Resposta.Atencao(recusa) : Resposta.Ok(linhas[0]);
        });

    private static Task<IResult> AEmitir(int? empresa, DateOnly? de, DateOnly? ate, string? busca, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("COBR.COBR_Boleto_A_Emitir_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = empresa,
                ["De"] = de,
                ["Ate"] = ate,
                ["Busca"] = Banco.Cortar(busca, 100)
            }, usuario, http.RequestAborted);
            // sem parcela, a procedure devolve uma linha só com as empresas
            var parcelas = linhas.Where(l => l.Long("ID_PARCELA") is not null).Select(l => new
            {
                id = l.Long("ID_PARCELA"), idLancamento = l.Long("ID_LANCAMENTO"), empresa = l.Texto("EMPRESA"), producao = l.Bool("PRODUCAO"), parcela = l.Int("NUMERO"), qtdParcelas = l.Int("QTD_PARCELAS"),
                vencimento = Dia(l["DT_VENCIMENTO"]), saldo = l["SALDO"], historico = l.Texto("HISTORICO"), documento = l.Texto("DOCUMENTO"), cliente = l.Texto("CLIENTE")
            }).ToList();
            var empresas = linhas.Count == 0 ? "[]" : linhas[0].Texto("EMPRESAS");
            return Resposta.Ok(new { empresas = JsonSerializer.Deserialize<JsonElement>(empresas == "" ? "[]" : empresas), total = linhas.Count == 0 ? 0 : linhas[0].Int("TOTAL_LINHAS") ?? 0, parcelas });
        });

    private static string Dia(object? valor) => valor is null ? "" : Convert.ToDateTime(valor, CultureInfo.InvariantCulture).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    private static Task<IResult> Emitir(BoletoEmitirPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var conferir = p.SomenteConferir ?? true;
            if (!conferir && (p.QtdPrevia is null || p.TotalPrevia is null)) return Resposta.Atencao("Confira os boletos antes de emitir.");
            var linhas = await banco.ExecutarAsync("COBR.COBR_Boleto_Emitir", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Parcelas"] = JsonSerializer.Serialize(p.Parcelas ?? Array.Empty<long>()),
                ["AvisosConfirmados"] = Banco.Cortar(p.Avisos, 1000),
                ["SomenteConferir"] = conferir,
                ["QtdPrevia"] = conferir ? null : p.QtdPrevia,
                ["TotalPrevia"] = conferir ? null : p.TotalPrevia
            }, usuario, http.RequestAborted);
            if (linhas.Count == 0) return Resposta.Atencao("Escolha pelo menos uma parcela.");
            var mensagem = linhas[0].Texto("MENSAGEM_GERAL");
            // pedido recusado inteiro (permissão, lista vazia, erro) ou gravação que não emitiu nada
            if (linhas[0].Long("ID_PARCELA") is null || (!conferir && !linhas[0].Bool("SUCESSO_GERAL"))) return Resposta.Atencao(mensagem);
            if (!conferir) http.RequestServices.GetService<SicrediFila>()?.Acordar();   // canal API: registra já (B7c2)
            return Resposta.Ok(new
            {
                boletos = linhas.Select(l => new
                {
                    idParcela = l.Long("ID_PARCELA"), idBoleto = l.Long("ID_BOLETO"), situacao = l.Texto("SITUACAO"), codigo = l.Texto("CODIGO"), mensagem = l.Texto("MENSAGEM"), cliente = l.Texto("CLIENTE"),
                    parcela = l.Int("PARCELA"), qtdParcelas = l.Int("QTD_PARCELAS"), vencimento = Dia(l["DT_VENCIMENTO"]), valor = l["VALOR"], nossoNumero = l.Texto("NOSSO_NUMERO")
                }).ToList()
            }, mensagem);
        });

    private static Task<IResult> Cancelar(long id, BoletoCancelarPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Boleto_Cancelar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdBoleto"] = id,
                ["Motivo"] = Banco.Cortar(p.Motivo, 400)
            }, usuario, http.RequestAborted);
            http.RequestServices.GetService<SicrediFila>()?.Acordar();
            return Resposta.DeGravacao(linha);
        });

    private static string Acao(BoletoPdfPedido p) => (p.Acao ?? "IMPRIMIR").Trim().ToUpperInvariant();

    private static Task<List<Linha>> ListarAsync(BoletoPdfPedido p, string acao, Banco banco, Contexto usuario, HttpContext http) =>
        banco.ExecutarAsync("COBR.COBR_Boleto_Impressao_Listar", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["Boletos"] = JsonSerializer.Serialize(p.Boletos ?? Array.Empty<long>()),
            ["Acao"] = Banco.Cortar(acao, 20),
            ["Conferencia"] = p.Conferencia == true,
            ["DataPagamento"] = p.DataPagamento
        }, usuario, http.RequestAborted);

    private static SegundaVia? Segunda(Linha l) => l["SEGUNDA_VIA_DATA"] is null ? null : new(
        Convert.ToDateTime(l["SEGUNDA_VIA_DATA"]), Convert.ToDecimal(l["SEGUNDA_VIA_MULTA"]), Convert.ToDecimal(l["SEGUNDA_VIA_JUROS"]), Convert.ToDecimal(l["SEGUNDA_VIA_TOTAL"]));

    private static BoletoDados Dados(Linha l) => new(
        l.Texto("NOSSO_NUMERO_TEXTO"), l.Texto("SEU_NUMERO"), Convert.ToDateTime(l["DT_EMISSAO"]), Convert.ToDateTime(l["DT_VENCIMENTO"]), Convert.ToDecimal(l["VALOR"]),
        Convert.ToDecimal(l["MULTA_PERC"]), Convert.ToDecimal(l["MULTA_VALOR"]), Convert.ToDecimal(l["JUROS_MES_PERC"]), Convert.ToDecimal(l["JUROS_DIA_VALOR"]),
        l.Texto("ESPECIE"), l.Bool("ACEITE"), l.Texto("INSTRUCAO"), l.Texto("COOPERATIVA"), l.Texto("POSTO"), l.Texto("BENEFICIARIO"),
        l.Texto("BENEFICIARIO_NOME"), l.Texto("BENEFICIARIO_CNPJ"), l.Texto("BENEFICIARIO_ENDERECO"),
        l.Texto("PAGADOR_NOME"), l.Texto("PAGADOR_CPF_CNPJ"), l.Texto("PAGADOR_ENDERECO"), l.Texto("PAGADOR_BAIRRO"),
        l.Texto("PAGADOR_CEP"), l.Texto("PAGADOR_CIDADE"), l.Texto("PAGADOR_UF"), l.Texto("CODIGO_BARRAS"), l.Texto("LINHA_DIGITAVEL"),
        l.Texto("DOCUMENTO"), l.Int("PARCELA") ?? 1, l.Int("QTD_PARCELAS") ?? 1, l.Texto("REFERENTE"), l.Texto("PIX_COPIA_COLA"), l.Texto("AVISO_GOLPE"),
        l.Bool("REGISTRADO"), l.Bool("HOMOLOGACAO"), Segunda(l));

    /// <summary>Código, linha, valor, vencimento ou PIX que não batem: a frase para a tela; o erro vai também para o log, porque é defeito de dados.</summary>
    private static async Task<string> DefeitoAsync(Linha l, Banco banco)
    {
        try
        {
            BoletoPdf.Conferir(Dados(l));
            return "";
        }
        catch (InvalidOperationException erro)
        {
            await banco.RegistrarErroAsync("API PDF do boleto", "Conferir o boleto " + l.Texto("ID_BOLETO"), erro);
            return erro.Message;
        }
    }

    private static Task<IResult> Conferir(BoletoPdfPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var linhas = await ListarAsync(p, Acao(p), banco, http.Usuario(), http);
            // pedido recusado inteiro (permissão, lista vazia, limite): uma linha sem boleto
            if (linhas.Count == 0 || linhas[0].Long("ID_BOLETO") is null) return Resposta.Atencao(linhas.Count == 0 ? "Escolha pelo menos um boleto." : linhas[0].Texto("MENSAGEM_GERAL"));

            var boletos = new List<object>();
            int saem = 0, tarja = 0, defeitos = 0;
            foreach (var l in linhas)
            {
                string codigo = l.Texto("CODIGO"), motivo = l.Texto("MENSAGEM");
                if (codigo == "" && await DefeitoAsync(l, banco) is { Length: > 0 } defeito) { codigo = "DADOS_NAO_BATEM"; motivo = defeito; defeitos++; }
                var pode = codigo == "";
                if (pode) saem++;
                if (pode && l.Bool("VIA_CONFERENCIA")) tarja++;
                boletos.Add(new
                {
                    id = l.Long("ID_BOLETO"), pode, codigo, mensagem = motivo, aviso = l.Texto("AVISO").Trim(), viaConferencia = l.Bool("VIA_CONFERENCIA"),
                    situacao = l.Texto("SITUACAO"), nossoNumero = l.Texto("NOSSO_NUMERO_TEXTO"), cliente = l.Texto("PAGADOR_NOME"), idPessoa = l.Int("ID_PESSOA"), idEmpresa = l.Int("ID_EMPRESA"),
                    vencimento = l["DT_VENCIMENTO"] is null ? "" : Convert.ToDateTime(l["DT_VENCIMENTO"]).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), valor = l["VALOR"]
                });
            }
            var mensagem = defeitos == 0 ? linhas[0].Texto("MENSAGEM_GERAL") : saem + " de " + linhas.Count + " prontos: veja o motivo dos outros.";
            return Resposta.Ok(new { boletos, saem, fora = linhas.Count - saem, viasConferencia = tarja }, mensagem);
        });

    private sealed record Montado(byte[] Conteudo, string Nome, string Titulo, string Filtros, List<Linha> Boletos, string PastaAnexos);

    /// <summary>Confere permissão e regras e desenha; devolve a recusa em texto quando um boleto que seja não pode sair.</summary>
    private static async Task<(Montado? Pdf, string Recusa)> MontarAsync(BoletoPdfPedido p, string acao, Banco banco, Contexto usuario, IConfiguration configuracao, HttpContext http)
    {
        var tela = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Saida_Obter", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["Tela"] = Tela,
            ["Acao"] = acao
        }, usuario, http.RequestAborted);
        if (!tela.Bool("SUCESSO")) return (null, tela.Texto("MENSAGEM"));
        var pasta = tela.Texto("PASTA_ANEXOS").Trim();
        if (acao == "ENVIAR" && pasta.Length == 0) return (null, SaidaEndpoints.SemPastaAnexos);

        var linhas = await ListarAsync(p, acao, banco, usuario, http);
        if (linhas.Count == 0 || !linhas[0].Bool("SUCESSO_GERAL")) return (null, linhas.Count == 0 ? "Escolha pelo menos um boleto." : linhas[0].Texto("MENSAGEM_GERAL"));
        foreach (var l in linhas)
        {
            var numero = l.Texto("NOSSO_NUMERO_TEXTO");
            if (l.Texto("CODIGO") != "") return (null, "Nada saiu. " + (numero == "" ? "" : "Boleto " + numero + ": ") + l.Texto("MENSAGEM"));
            if (await DefeitoAsync(l, banco) is { Length: > 0 } defeito) return (null, "Nada saiu. " + defeito);
        }

        var conteudo = BoletoPdf.Gerar(linhas.Select(Dados).ToList(), SaidaEndpoints.Identidade(tela, configuracao));
        var tarja = linhas.Count(l => l.Bool("VIA_CONFERENCIA"));
        var um = linhas.Count == 1;
        var prefixo = tarja == linhas.Count ? "Conferencia_" : "";
        var nome = RelatorioSaida.NomeSeguro(prefixo + (um ? "Boleto_" + linhas[0].Texto("NOSSO_NUMERO_TEXTO") + "_" + linhas[0].Texto("PAGADOR_NOME")
                                                           : "Boletos_" + linhas.Count + "_" + (acao == "ENVIAR" ? linhas[0].Texto("PAGADOR_NOME") : DateTime.Now.ToString("yyyy-MM-dd_HHmm", CultureInfo.InvariantCulture))), "Boleto") + ".pdf";
        var titulo = (um ? "Boleto " + linhas[0].Texto("NOSSO_NUMERO_TEXTO") : linhas.Count + " boletos") + (tarja == 0 ? "" : um ? " (via de conferência)" : " (" + tarja + " em via de conferência)");
        var filtros = um ? "Empresa: " + linhas[0].Texto("BENEFICIARIO_NOME") + " · Cliente: " + linhas[0].Texto("PAGADOR_NOME")
                         : "Boletos: " + string.Join(", ", linhas.Select(l => l.Texto("NOSSO_NUMERO_TEXTO")));
        // no registro da saída, o que o cliente viu: a data e, num boleto só, o total
        if (linhas.Select(Segunda).FirstOrDefault(s => s is not null) is { } via)
            filtros += " · " + (um ? "Segunda via" : "Vencidos com o valor") + " para pagar em " + via.Data.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture)
                     + (um ? ": R$ " + via.Total.ToString("#,##0.00", CultureInfo.GetCultureInfo("pt-BR")) : "");
        return (new Montado(conteudo, nome, titulo, filtros, linhas, pasta), "");
    }

    private static Task<IResult> Pdf(BoletoPdfPedido p, HttpContext http, Banco banco, IConfiguration configuracao, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var acao = Acao(p);
            if (acao is not ("IMPRIMIR" or "EXPORTAR")) return Resposta.Atencao("Saída inválida.");
            var (m, recusa) = await MontarAsync(p, acao, banco, usuario, configuracao, http);
            if (m is null) return Resposta.Atencao(recusa);

            var reg = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Saida_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Tela"] = Tela,
                ["Acao"] = acao,
                ["Formato"] = "PDF",
                ["Titulo"] = Banco.Cortar(m.Titulo, 200),
                ["Filtros"] = Banco.Cortar(m.Filtros, 1000),
                ["QtdLinhas"] = m.Boletos.Count,
                ["Arquivo"] = Banco.Cortar(m.Nome, 200),
                ["Tamanho"] = (long)m.Conteudo.Length,
                ["Hash"] = Convert.ToHexString(SHA256.HashData(m.Conteudo))
            }, usuario, http.RequestAborted);
            if (!reg.Bool("SUCESSO")) return Resposta.Atencao(reg.Texto("MENSAGEM"));

            // boleto a boleto; confere de novo a situação (pago ou cancelado enquanto o PDF era montado = não entrega)
            var ligado = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Boleto_Saida_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdSaida"] = reg.Long("ID_SAIDA"),
                ["Boletos"] = JsonSerializer.Serialize(m.Boletos.Select(l => l.Long("ID_BOLETO"))),
                ["Conferencia"] = p.Conferencia == true
            }, usuario, http.RequestAborted);
            if (!ligado.Bool("SUCESSO")) return Resposta.Atencao(ligado.Texto("MENSAGEM"));
            return Results.File(m.Conteudo, "application/pdf", m.Nome);
        });

    private static JsonElement Lista(string json) => JsonSerializer.Deserialize<JsonElement>(json == "" ? "[]" : json);

    private static Task<IResult> EmailConferir(BoletoPdfPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("COBR.COBR_Boleto_Email_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Boletos"] = JsonSerializer.Serialize(p.Boletos ?? Array.Empty<long>()),
                ["DataPagamento"] = p.DataPagamento
            }, usuario, http.RequestAborted);
            // pedido recusado inteiro (permissão, lista vazia): uma linha sem cliente
            if (linhas.Count == 0 || linhas[0].Int("ID_PESSOA") is null) return Resposta.Atencao(linhas.Count == 0 ? "Escolha pelo menos um boleto." : linhas[0].Texto("MENSAGEM_GERAL"));
            return Resposta.Ok(new
            {
                emails = linhas.Select(l => new
                {
                    idEmpresa = l.Int("ID_EMPRESA"), empresa = l.Texto("EMPRESA"), idPessoa = l.Int("ID_PESSOA"), cliente = l.Texto("CLIENTE"), codigo = l.Texto("CODIGO"), mensagem = l.Texto("MENSAGEM"),
                    qtd = l.Int("QTD"), vencidos = l.Int("QTD_VENCIDOS"), total = l["TOTAL"], boletos = Lista(l.Texto("BOLETOS")), fora = Lista(l.Texto("FORA")),
                    para = l.Texto("EMAIL_PARA"), assunto = l.Texto("EMAIL_ASSUNTO"), texto = l.Texto("EMAIL_TEXTO")
                }).ToList()
            }, linhas[0].Texto("MENSAGEM_GERAL"));
        });

    private static Task<IResult> Email(BoletoEmailPedido p, HttpContext http, Banco banco, IConfiguration configuracao, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var mensagem = p.Mensagem?.Trim() ?? "";
            if (mensagem.Length > MensagemMax) return Resposta.Atencao("A mensagem está comprida demais. Envie menos boletos de cada vez.");
            var ids = p.Boletos ?? Array.Empty<long>();
            Dictionary<string, object?> Pedido(bool conferir) => new()
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["Boletos"] = JsonSerializer.Serialize(ids),
                ["Para"] = Banco.Cortar(p.Para?.Trim(), 2000),
                ["Cc"] = Banco.Cortar(p.Cc?.Trim(), 2000),
                ["CopiaParaMim"] = p.CopiaParaMim == true,
                ["Assunto"] = Banco.Cortar(p.Assunto?.Trim(), 200),
                ["Mensagem"] = mensagem,
                ["SomenteConferir"] = conferir
            };

            // boletos, permissão e destinatários antes de montar o PDF
            var conferido = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Boleto_Email_Enviar", Pedido(true), usuario, http.RequestAborted);
            if (!conferido.Bool("SUCESSO")) return Resposta.Atencao(conferido.Texto("MENSAGEM"));
            var (m, recusa) = await MontarAsync(new BoletoPdfPedido(ids, "ENVIAR", false, p.DataPagamento), "ENVIAR", banco, usuario, configuracao, http);
            if (m is null) return Resposta.Atencao(recusa);

            var caminho = await SaidaEndpoints.GuardarAnexoAsync(m.PastaAnexos, m.Nome, m.Conteudo, http.RequestAborted);
            try
            {
                var parametros = Pedido(false);
                parametros["Titulo"] = Banco.Cortar(m.Titulo, 200);
                parametros["Filtros"] = Banco.Cortar(m.Filtros, 1000);
                parametros["Arquivo"] = Banco.Cortar(m.Nome, 200);
                parametros["Caminho"] = caminho;
                parametros["Tamanho"] = (long)m.Conteudo.Length;
                parametros["Hash"] = Convert.ToHexString(SHA256.HashData(m.Conteudo));
                // sem o cancelamento do navegador: daqui em diante, ou grava tudo, ou nada
                var reg = await banco.ExecutarUmaLinhaAsync("COBR.COBR_Boleto_Email_Enviar", parametros, usuario, CancellationToken.None);
                if (!reg.Bool("SUCESSO"))
                {
                    SaidaEndpoints.ApagarSemErro(caminho);
                    return Resposta.Atencao(reg.Texto("MENSAGEM"));
                }
                return Resposta.Ok(new { idEmail = reg.Long("ID_EMAIL"), arquivo = m.Nome, qtd = reg.Int("QTD") }, reg.Texto("MENSAGEM"));
            }
            catch
            {
                SaidaEndpoints.ApagarSemErro(caminho);
                throw;
            }
        });
}
