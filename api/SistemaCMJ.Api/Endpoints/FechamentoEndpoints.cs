// =============================================================================
//  SistemaCMJ.Api - Endpoints/FechamentoEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (P31b)
//  Descrição : Fechamento contábil do mês (FIN_FECHAMENTO, FIN-0016):
//                GET  /api/fin/fechamento                     empresas do mês, com o que falta
//                GET  /api/fin/fechamento/{idEmpresa}/casos   os casos de um item
//                POST /api/fin/fechamento/{idEmpresa}         fechar ou reabrir
//                POST /api/fin/fechamento/{idEmpresa}/pacote  .zip do mês para a contabilidade:
//                     índice, livro caixa, notas fiscais, receitas, extratos e os
//                     arquivos anexados aos pagamentos e recebimentos.
//              O livro, as notas e as receitas usam as rotinas das telas delas,
//              com a permissão de cada uma: sem permissão, a planilha fica de
//              fora e o índice diz por quê. O .zip é montado num arquivo
//              temporário (os anexos podem somar muitos MB), apagado no fim.
//              Regras e permissão nas procedures FIN_Fechamento_*.
// =============================================================================
using System.IO.Compression;
using System.Security.Cryptography;
using Microsoft.Data.SqlClient;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record FechamentoPedido(DateOnly? Mes, string? Acao, string? Motivo, bool Confirmado = false, bool SomenteConferir = false);

public sealed record FechamentoPacotePedido(DateOnly? Mes, bool ComArquivos = true);

public static class FechamentoEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/fechamento", Listar);
        app.MapGet("/api/fin/fechamento/{idEmpresa:int}/casos", Casos);
        app.MapPost("/api/fin/fechamento/{idEmpresa:int}", Gravar);
        app.MapPost("/api/fin/fechamento/{idEmpresa:int}/pacote", Pacote);
    }

    private static Dictionary<string, object?> Parametros(Contexto usuario, int idEmpresa, DateOnly mes) => new()
    {
        ["IdUsuario"] = usuario.IdUsuario,
        ["IdEmpresa"] = idEmpresa,
        ["Mes"] = mes
    };

    private static Task<IResult> Listar(DateOnly? mes, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Fechamento_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario, ["Mes"] = mes }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Casos(int idEmpresa, DateOnly? mes, string? item, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            if (mes is null) return Resposta.Atencao("Informe o mês.");
            var usuario = http.Usuario();
            var p = Parametros(usuario, idEmpresa, mes.Value);
            p["Item"] = Banco.Cortar(item?.Trim(), 20);
            return Resposta.Ok(await banco.ExecutarAsync("FIN.FIN_Fechamento_Conferencia_Listar", p, usuario, http.RequestAborted));
        });

    /// <summary>Fecha ou reabre. Falta confirmar (pendências) volta como sucesso com PENDENTE = true, para a tela pedir o motivo.</summary>
    private static Task<IResult> Gravar(int idEmpresa, FechamentoPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            if (p.Mes is null) return Resposta.Atencao("Informe o mês.");
            var usuario = http.Usuario();
            var q = Parametros(usuario, idEmpresa, p.Mes.Value);
            q["Acao"] = Banco.Cortar(p.Acao?.Trim(), 10) ?? "";
            q["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400) ?? "";
            q["Confirmado"] = p.Confirmado;
            q["SomenteConferir"] = p.SomenteConferir;
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Fechamento_Gravar", q, usuario, http.RequestAborted);
            if (!linha.Bool("SUCESSO") && !linha.Bool("PENDENTE")) return Resposta.Atencao(linha.Texto("MENSAGEM"));
            return Resposta.Ok(linha, linha.Texto("MENSAGEM"));
        });

    // ------------------------------------------------------------------ pacote do mês

    private static readonly Dictionary<string, string> NomeItem = new()
    {
        ["EXTRATO_PENDENTE"] = "Linha do extrato sem tratar",
        ["SEM_EXTRATO"] = "Conta sem extrato importado",
        ["SEM_CONCILIAR"] = "Movimento sem conciliar",
        ["CAIXA_ABERTO"] = "Caixa sem fechar",
        ["SEM_NOTA"] = "Pagamento sem nota fiscal",
        ["LIVRO_SEM_ENTREGA"] = "Livro caixa sem entrega registrada",
        ["SEM_ARQUIVO"] = "Documento sem arquivo anexado"
    };

    private static object? V(Linha l, string coluna) => LivroCaixaEndpoints.Valor(l, coluna);

    private static ColunaPlanilha T(string titulo, double largura) => new(titulo, TipoColuna.Texto, largura);
    private static ColunaPlanilha D(string titulo) => new(titulo, TipoColuna.Data, 12);
    private static ColunaPlanilha M(string titulo, bool somar = true) => new(titulo, TipoColuna.Moeda, 15, somar);

    private static async Task GravarNoZip(ZipArchive zip, string nome, byte[] conteudo, CancellationToken ct)
    {
        await using var s = zip.CreateEntry(nome, CompressionLevel.Optimal).Open();
        await s.WriteAsync(conteudo, ct);
    }

    private static Task<IResult> Pacote(int idEmpresa, FechamentoPacotePedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            if (p.Mes is null) return Resposta.Atencao("Informe o mês.");
            var usuario = http.Usuario();
            var ct = http.RequestAborted;
            var de = new DateOnly(p.Mes.Value.Year, p.Mes.Value.Month, 1);
            var ate = de.AddMonths(1).AddDays(-1);
            var rotuloMes = de.ToString("MM/yyyy");

            // a permissão do pacote (EXPORTAR em FIN_FECHAMENTO) é conferida aqui, antes de montar qualquer coisa
            var docs = await banco.ExecutarAsync("FIN.FIN_Fechamento_Documento_Listar", Parametros(usuario, idEmpresa, de), usuario, ct);
            var extrato = await banco.ExecutarAsync("FIN.FIN_Fechamento_Extrato_Listar", Parametros(usuario, idEmpresa, de), usuario, ct);
            var casos = await banco.ExecutarAsync("FIN.FIN_Fechamento_Conferencia_Listar", Parametros(usuario, idEmpresa, de), usuario, ct);
            var lista = await banco.ExecutarAsync("FIN.FIN_Fechamento_Listar",
                new Dictionary<string, object?> { ["IdUsuario"] = usuario.IdUsuario, ["Mes"] = de }, usuario, ct);
            var linhaEmpresa = lista.FirstOrDefault(l => l.Int("ID_EMPRESA") == idEmpresa);
            var empresa = linhaEmpresa?.Texto("EMPRESA") ?? "empresa";
            var nomeEmpresa = LivroCaixaEndpoints.NomeSeguro(empresa);
            var sufixo = "_" + nomeEmpresa + "_" + de.ToString("yyyy-MM") + ".xlsx";

            var indice = new List<object?[]>();
            var temporario = new FileStream(Path.Combine(Path.GetTempPath(), "cmj_pacote_" + Guid.NewGuid().ToString("N") + ".tmp"),
                FileMode.CreateNew, FileAccess.ReadWrite, FileShare.None, 81920, FileOptions.DeleteOnClose | FileOptions.Asynchronous);
            try
            {
                using (var zip = new ZipArchive(temporario, ZipArchiveMode.Create, true))
                {
                    // planilha de outra tela: sem permissão nela (ou recusa da rotina), fica de fora e o índice explica
                    async Task Planilha(string nome, string descricao, Func<Task<(byte[]? Conteudo, string Situacao)>> montar)
                    {
                        try
                        {
                            var (conteudo, situacao) = await montar();
                            if (conteudo is not null) await GravarNoZip(zip, nome, conteudo, ct);
                            indice.Add(new object?[] { descricao, conteudo is null ? "" : nome, situacao });
                        }
                        catch (SqlException erro) when (erro.Number == 50001)
                        {
                            indice.Add(new object?[] { descricao, "", "Não incluído: " + erro.Message });
                        }
                    }

                    await Planilha("1_Livro_caixa" + sufixo, "Livro caixa contábil", async () =>
                    {
                        var (arquivos, _, _) = await LivroCaixaEndpoints.MontarAsync(banco, usuario, idEmpresa, de, ate, null, "EXPORTAR", ct);
                        return (arquivos[0].Conteudo, "Incluído");
                    });
                    await Planilha("2_Notas_fiscais" + sufixo, "Relação das notas fiscais recebidas", async () =>
                    {
                        var notas = await banco.ExecutarAsync("FIN.FIN_Nota_Fiscal_Listar", new Dictionary<string, object?>
                        { ["IdUsuario"] = usuario.IdUsuario, ["IdEmpresa"] = idEmpresa, ["DtDe"] = de, ["DtAte"] = ate }, usuario, ct);
                        if (notas.Count == 0) return (null, "Nenhuma nota no mês");
                        return (PlanilhaXlsx.Gerar(new[] { new AbaPlanilha
                        {
                            Nome = "Notas fiscais", Titulo = "Notas fiscais recebidas - " + empresa + " - " + rotuloMes,
                            Colunas = new() { D("Movimento"), D("Vencimento"), T("Nota fiscal", 18), T("Parcela", 9), T("Fornecedor", 40), T("Centro de custo", 34), M("Valor") },
                            Linhas = notas.Select(n => new[] { V(n, "DT_MOVIMENTO"), V(n, "DT_VENCIMENTO"), n.Texto("NOTA_FISCAL"), n.Texto("PARCELA"), n.Texto("PARCEIRO"), n.Texto("CENTRO"), V(n, "VALOR") }).ToList()
                        } }), notas.Count + " linha(s)");
                    });
                    await Planilha("3_Receitas_recebidas" + sufixo, "Receitas recebidas no mês", async () =>
                    {
                        var receitas = await banco.ExecutarAsync("FIN.FIN_Receitas_Recebidas_Listar", new Dictionary<string, object?>
                        { ["IdUsuario"] = usuario.IdUsuario, ["IdEmpresa"] = idEmpresa, ["Ano"] = de.Year, ["Mes"] = de.Month }, usuario, ct);
                        if (receitas.Count == 0) return (null, "Nenhuma receita recebida no mês");
                        return (PlanilhaXlsx.Gerar(new[] { new AbaPlanilha
                        {
                            Nome = "Receitas recebidas", Titulo = "Receitas recebidas - " + empresa + " - " + rotuloMes,
                            Colunas = new() { T("Cliente", 42), T("CPF/CNPJ", 19), new("Parcelas", TipoColuna.Numero, 9), M("Valor das parcelas"), M("Juros e multa"), M("Total recebido") },
                            Linhas = receitas.Select(r => new[] { r.Texto("CLIENTE"), r.Texto("CPF_CNPJ"), V(r, "QTD_PARCELAS"), V(r, "VALOR_PARCELAS"), V(r, "JUROS_MULTA"), V(r, "TOTAL") }).ToList()
                        } }), receitas.Count + " cliente(s)");
                    });
                    await Planilha("4_Extratos_bancarios" + sufixo, "Extratos bancários (importados do banco)", () =>
                    {
                        if (extrato.Count == 0) return Task.FromResult<(byte[]?, string)>((null, "Nenhum extrato importado no mês"));
                        var abas = extrato.GroupBy(x => x.Int("ID_CONTA") ?? 0).Select(g => new AbaPlanilha
                        {
                            Nome = g.First().Texto("CONTA"),
                            Titulo = "Extrato - " + g.First().Texto("CONTA") + (g.First().Texto("BANCO") != "" ? " (" + g.First().Texto("BANCO") + ")" : "") + " - " + rotuloMes,
                            Colunas = new() { D("Data"), T("Histórico do banco", 60), T("Documento", 20), M("Valor"), T("Situação", 14) },
                            Linhas = g.Select(x => new[] { V(x, "DT_LANCAMENTO"), x.Texto("HISTORICO"), x.Texto("DOCUMENTO"), V(x, "VALOR"),
                                x.Texto("SITUACAO") switch { "CONCILIADA" => "Conciliada", "IGNORADA" => "Ignorada", "PENDENTE" => "Sem tratar", var s => s } }).ToList()
                        }).ToList();
                        return Task.FromResult<(byte[]?, string)>((PlanilhaXlsx.Gerar(abas), abas.Count + " conta(s)"));
                    });

                    // documentos: cada arquivo uma vez, mesmo que o lançamento tenha mais de uma parcela paga no mês
                    var relacao = new List<object?[]>();
                    var colocados = new Dictionary<long, string>();
                    var usados = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                    foreach (var d in docs)
                    {
                        ct.ThrowIfCancellationRequested();
                        var arquivo = "";
                        var idAnexo = Convert.ToInt64(V(d, "ID_ANEXO") ?? 0L);
                        if (idAnexo == 0) arquivo = d.Bool("DISPENSA_NF") ? "(dispensa nota fiscal)" : "(sem arquivo anexado)";
                        else if (!p.ComArquivos) arquivo = d.Texto("NOME_ORIGINAL") + " (não incluído)";
                        else if (colocados.TryGetValue(idAnexo, out var ja)) arquivo = ja;
                        else
                        {
                            arquivo = await Anexar(zip, d, idAnexo, usados, ct);
                            colocados[idAnexo] = arquivo;
                        }
                        relacao.Add(new[]
                        {
                            d.Texto("TIPO") == "P" ? "Pagamento" : "Recebimento", V(d, "DT_PAGAMENTO"), d.Texto("PARCEIRO"), d.Texto("DOCUMENTO"), d.Texto("PARCELA"),
                            d.Texto("PLANO"), d.Texto("CENTRO"), d.Texto("CONTA"), V(d, "VALOR"), d.Texto("TIPO_ANEXO"), arquivo
                        });
                    }
                    var qtdArquivos = colocados.Count(c => !c.Value.StartsWith('('));
                    indice.Add(new object?[] { "Documentos anexados aos pagamentos e recebimentos", qtdArquivos > 0 ? "5_Documentos" : "",
                        !p.ComArquivos ? "Não incluídos (pacote só com as planilhas)" : qtdArquivos + " arquivo(s)" });

                    var fechado = linhaEmpresa is not null && linhaEmpresa.Bool("FECHADO");
                    indice.Add(new object?[] { "Situação do mês", "", fechado ? "Fechado" + (linhaEmpresa!.Texto("OBSERVACAO") != "" ? ": " + linhaEmpresa.Texto("OBSERVACAO") : "") : "Aberto (pode mudar)" });
                    indice.Add(new object?[] { "Gerado em", "", DateTime.Now.ToString("dd/MM/yyyy HH:mm") + " por " + usuario.Login });

                    var titulo = empresa + " - " + rotuloMes;
                    await GravarNoZip(zip, "0_Indice" + sufixo, PlanilhaXlsx.Gerar(new[]
                    {
                        new AbaPlanilha { Nome = "Conteúdo", Titulo = "Pacote da contabilidade - " + titulo, Total = false, Linhas = indice,
                                          Colunas = new() { T("O que é", 48), T("Arquivo ou pasta", 56), T("Situação", 60) } },
                        new AbaPlanilha { Nome = "Pagos e recebidos", Titulo = "Pagamentos e recebimentos do mês, com os arquivos - " + titulo, Total = false, Linhas = relacao,
                                          Colunas = new() { T("Tipo", 13), D("Data"), T("Parceiro", 38), T("Documento", 16), T("Parcela", 9), T("Conta do plano", 34), T("Centro de custo", 28), T("Conta", 24), M("Valor", false), T("Tipo do arquivo", 18), T("Arquivo", 60) } },
                        new AbaPlanilha { Nome = "O que falta", Titulo = "O que ainda falta no mês - " + titulo, Total = false,
                                          Colunas = new() { T("O que falta", 34), D("Data"), T("Descrição", 80), M("Valor", false) },
                                          Linhas = casos.Select(c => new[] { NomeItem.GetValueOrDefault(c.Texto("ITEM"), c.Texto("ITEM")), V(c, "DATA"), c.Texto("DESCRICAO"), V(c, "VALOR") }).ToList() }
                    }), ct);
                }
                temporario.Position = 0;
                return Results.File(temporario, "application/zip", "Contabilidade_" + nomeEmpresa + "_" + de.ToString("yyyy-MM") + ".zip");
            }
            catch
            {
                await temporario.DisposeAsync();
                throw;
            }
        });

    /// <summary>Põe o anexo no pacote; devolve o nome dentro dele, ou o motivo entre parênteses (arquivo sumido ou alterado no servidor).</summary>
    private static async Task<string> Anexar(ZipArchive zip, Linha d, long idAnexo, HashSet<string> usados, CancellationToken ct)
    {
        var caminho = d.Texto("CAMINHO_COMPLETO");
        if (!File.Exists(caminho)) return "(arquivo não encontrado no servidor)";
        await using var origem = File.OpenRead(caminho);
        var hash = await SHA256.HashDataAsync(origem, ct);
        if (d.Bytes("HASH_SHA256") is not { } esperado || !hash.AsSpan().SequenceEqual(esperado)) return "(arquivo alterado no servidor, não incluído)";
        origem.Position = 0;

        var data = V(d, "DT_PAGAMENTO") is DateTime dt ? dt.ToString("yyyy-MM-dd") : "sem-data";
        var partes = new[] { data, d.Texto("PARCEIRO") == "" ? "" : LivroCaixaEndpoints.NomeSeguro(d.Texto("PARCEIRO")),
                             d.Texto("DOCUMENTO") == "" ? "" : LivroCaixaEndpoints.NomeSeguro(d.Texto("DOCUMENTO")),
                             d.Texto("TIPO_ANEXO") == "" ? "" : LivroCaixaEndpoints.NomeSeguro(d.Texto("TIPO_ANEXO")) }.Where(x => x != "");
        var ext = new string(d.Texto("EXTENSAO").ToLowerInvariant().Where(char.IsAsciiLetterOrDigit).ToArray());
        var pasta = "5_Documentos/" + (d.Texto("TIPO") == "P" ? "Pagamentos/" : "Recebimentos/");
        var baseNome = pasta + string.Join("_", partes);
        var nome = baseNome + "." + ext;
        for (var k = 2; !usados.Add(nome); k++) nome = baseNome + "_" + k + "." + ext;
        await using var destino = zip.CreateEntry(nome, ext is "pdf" or "jpg" or "jpeg" or "png" or "zip" ? CompressionLevel.NoCompression : CompressionLevel.Optimal).Open();
        await origem.CopyToAsync(destino, ct);
        return nome;
    }
}
