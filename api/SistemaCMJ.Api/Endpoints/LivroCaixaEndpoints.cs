// =============================================================================
//  SistemaCMJ.Api - Endpoints/LivroCaixaEndpoints.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 06/12/2026 (P33b3)
//  Descrição : Livro caixa contábil (FIN_LIVRO_CAIXA), pedido da Renata (P33b):
//                - livro (linhas) e resumo do período;
//                - planilha .xlsx do livro (aba Resumo + uma aba por empresa;
//                  parâmetro FIN_LIVRO_PLANILHA_ARQUIVO = POR_EMPRESA: um
//                  arquivo por empresa, juntos num .zip no download);
//                - entregas à contabilidade: lista, registrar/enviar (a planilha
//                  é gerada na hora, gravada na pasta dos anexos e guardada como
//                  anexo da entrega; forma EMAIL vai ao contador com o anexo)
//                  e cancelar;
//                - saldos de abertura: lista e gravar (incluir, alterar, excluir).
//              A API só repassa: permissão e regras estão nas procedures
//              FIN_Livro_*.
//              P33b4: a planilha confere EXPORTAR e a entrega ENVIAR no banco
//              (@Acao do FIN_Livro_Caixa_Resumo v1.1).
//              P02f3b (07/12/2026): colunas da planilha de cada empresa pelo
//              parâmetro FIN_LIVRO_PLANILHA_COLUNAS (padrão = as do Access:
//              data, histórico, documento, complemento, parceiro, débito, crédito).
// =============================================================================
using System.Globalization;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Endpoints;

public sealed record LivroEntregaCancelarPedido(string? Motivo);

public sealed record LivroEntregaPedido(int? IdEmpresa, DateOnly? De, DateOnly? Ate, string? Forma, string? Destinatario, string? EmailDestino,
                                        string? Observacao, DateTime? DtHoraEntrega);

public sealed record LivroAberturaPedido(int? IdAbertura, int? IdEmpresa, int? IdConta, DateOnly? DtAbertura, decimal? Valor, string? Observacao, bool Excluir = false);

public static class LivroCaixaEndpoints
{
    public static void Mapear(WebApplication app)
    {
        app.MapGet("/api/fin/livro-caixa", Listar);
        app.MapGet("/api/fin/livro-caixa/resumo", Resumo);
        app.MapGet("/api/fin/livro-caixa/entregas", Entregas);
        app.MapPost("/api/fin/livro-caixa/entregas", EntregaGravar);
        app.MapPost("/api/fin/livro-caixa/entregas/{id:int}/cancelar", EntregaCancelar);
        app.MapGet("/api/fin/livro-caixa/planilha", Planilha);
        app.MapGet("/api/fin/livro-caixa/aberturas", Aberturas);
        app.MapPost("/api/fin/livro-caixa/aberturas", AberturaGravar);
    }

    private static string? LerModo(string? modo)
    {
        var m = modo?.Trim().ToUpperInvariant();
        return string.IsNullOrEmpty(m) ? null : Banco.Cortar(m, 10);
    }

    internal static Task<List<Linha>> LinhasAsync(Banco banco, Contexto usuario, int? idEmpresa, DateOnly? de, DateOnly? ate, int? idConta,
                                                  bool ocultarEstornados, string? texto, string? modo, CancellationToken ct) =>
        banco.ExecutarAsync("FIN.FIN_Livro_Caixa_Listar", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
            ["DtDe"] = de,
            ["DtAte"] = ate,
            ["IdConta"] = idConta is > 0 ? idConta : null,
            ["OcultarEstornados"] = ocultarEstornados,
            ["Texto"] = Banco.Cortar(texto?.Trim(), 100),
            ["Modo"] = LerModo(modo)
        }, usuario, ct);

    internal static Task<List<Linha>> ResumoAsync(Banco banco, Contexto usuario, int? idEmpresa, DateOnly? de, DateOnly? ate, string? modo, CancellationToken ct,
                                                  string acao = "VER") =>
        banco.ExecutarAsync("FIN.FIN_Livro_Caixa_Resumo", new Dictionary<string, object?>
        {
            ["IdUsuario"] = usuario.IdUsuario,
            ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
            ["DtDe"] = de,
            ["DtAte"] = ate,
            ["Modo"] = LerModo(modo),
            ["Acao"] = acao
        }, usuario, ct);

    private static Task<IResult> Listar(int? idEmpresa, DateOnly? de, DateOnly? ate, int? idConta, bool? ocultarEstornados, string? texto, string? modo,
                                        HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await LinhasAsync(banco, usuario, idEmpresa, de, ate, idConta, ocultarEstornados == true, texto, modo, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Resumo(int? idEmpresa, DateOnly? de, DateOnly? ate, string? modo, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await ResumoAsync(banco, usuario, idEmpresa, de, ate, modo, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> Entregas(int? idEmpresa, int? meses, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Livro_Entrega_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null,
                ["Meses"] = meses ?? 24
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> EntregaCancelar(int id, LivroEntregaCancelarPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Livro_Entrega_Cancelar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEntrega"] = id,
                ["Motivo"] = Banco.Cortar(p.Motivo?.Trim(), 400) ?? ""
            }, usuario, http.RequestAborted);
            if (!linha.Bool("SUCESSO")) return Resposta.Atencao(linha.Texto("MENSAGEM"));
            return Resposta.Ok(linha, linha.Texto("MENSAGEM"));
        });

    private static Task<IResult> Aberturas(int? idEmpresa, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linhas = await banco.ExecutarAsync("FIN.FIN_Livro_Abertura_Listar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdEmpresa"] = idEmpresa is > 0 ? idEmpresa : null
            }, usuario, http.RequestAborted);
            return Resposta.Ok(linhas);
        });

    private static Task<IResult> AberturaGravar(LivroAberturaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Livro_Abertura_Gravar", new Dictionary<string, object?>
            {
                ["IdUsuario"] = usuario.IdUsuario,
                ["IdAbertura"] = p.IdAbertura is > 0 ? p.IdAbertura : null,
                ["IdEmpresa"] = p.IdEmpresa is > 0 ? p.IdEmpresa : null,
                ["IdConta"] = p.IdConta is > 0 ? p.IdConta : null,
                ["DtAbertura"] = p.DtAbertura,
                ["Valor"] = p.Valor,
                ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 400) ?? "",
                ["Excluir"] = p.Excluir
            }, usuario, http.RequestAborted);
            return Resposta.DeGravacao(linha);
        });

    // ------------------------------------------------------------------ planilha

    private const string TipoXlsx = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

    internal sealed record ArquivoLivro(string Nome, byte[] Conteudo);

    private static readonly List<ColunaPlanilha> ColunasResumo = new()
    {
        new("Nível", TipoColuna.Texto, 16),
        new("Empresa", TipoColuna.Texto, 30),
        new("Conta", TipoColuna.Texto, 30),
        new("Saldo anterior", TipoColuna.Moeda, 15),
        new("Entradas", TipoColuna.Moeda, 15),
        new("Saídas", TipoColuna.Moeda, 15),
        new("Saldo de abertura", TipoColuna.Moeda, 15),
        new("Saldo final", TipoColuna.Moeda, 15),
        new("Lançamentos", TipoColuna.Numero, 12),
        new("Saldo no sistema", TipoColuna.Moeda, 15),
        new("Diferença", TipoColuna.Moeda, 13),
        new("Saldo do último extrato", TipoColuna.Moeda, 15),
        new("Data do extrato", TipoColuna.Data, 12)
    };

    /// <summary>Catálogo das colunas da planilha de cada empresa (FIN_LIVRO_PLANILHA_COLUNAS escolhe e ordena).</summary>
    private static readonly Dictionary<string, (ColunaPlanilha Coluna, Func<Linha, object?> Valor)> CatalogoLivro = new(StringComparer.OrdinalIgnoreCase)
    {
        ["DATA"] = (new("Data pagamento", TipoColuna.Data, 12), l => Valor(l, "DATA")),
        ["CONTA"] = (new("Conta", TipoColuna.Texto, 24), l => l.Texto("CONTA")),
        ["HISTORICO_PADRAO"] = (new("Histórico", TipoColuna.Texto, 28), l => l.Texto("HISTORICO_PADRAO")),
        ["DOCUMENTO"] = (new("Número documento", TipoColuna.Texto, 16), l => l.Texto("DOCUMENTO")),
        ["COMPLEMENTO"] = (new("Complemento", TipoColuna.Texto, 44), l =>
            l.Texto("HISTORICO") + (l.Texto("OUTRA_CONTA") != "" ? " (" + l.Texto("OUTRA_CONTA") + ")" : "") + (l.Bool("ESTORNADO") ? " [estornado]" : "")),
        ["PARCELA"] = (new("Parcela", TipoColuna.Texto, 8), l => l.Texto("PARCELA")),
        ["PARCEIRO"] = (new("Parceiro", TipoColuna.Texto, 32), l => l.Texto("PARCEIRO")),
        ["PLANO"] = (new("Conta do plano", TipoColuna.Texto, 30), l => l.Texto("PLANO")),
        ["CODIGO_CONTABIL"] = (new("Código contábil", TipoColuna.Texto, 14), l => l.Texto("CONTA_CONTABIL_REF")),
        ["CENTRO"] = (new("Centro de custo", TipoColuna.Texto, 26), l => l.Texto("CENTRO")),
        ["DEBITO"] = (new("Valor débito", TipoColuna.Moeda, 14), l => Valor(l, "SAIDA")),
        ["CREDITO"] = (new("Valor crédito", TipoColuna.Moeda, 14), l => Valor(l, "ENTRADA")),
        ["SALDO"] = (new("Saldo", TipoColuna.Moeda, 15, Somar: false), l => Valor(l, "SALDO_EMPRESA"))
    };

    /// <summary>Colunas escolhidas no parâmetro; chave desconhecida é ignorada; nenhuma válida = todas do Access.</summary>
    private static List<string> ColunasEscolhidas(string parametro)
    {
        var lista = (parametro ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                                     .Where(CatalogoLivro.ContainsKey).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        return lista.Count > 0 ? lista : new() { "DATA", "HISTORICO_PADRAO", "DOCUMENTO", "COMPLEMENTO", "PARCEIRO", "DEBITO", "CREDITO" };
    }

    internal static object? Valor(Linha l, string coluna) => l.TryGetValue(coluna, out var v) && v is not DBNull ? v : null;

    private static DateOnly? Data(Linha l, string coluna) => Valor(l, coluna) switch
    {
        DateTime d => DateOnly.FromDateTime(d),
        DateOnly d => d,
        _ => null
    };

    private static string Periodo(DateOnly de, DateOnly ate) => de.ToString("dd/MM/yyyy") + " a " + ate.ToString("dd/MM/yyyy");

    private static string PeriodoArquivo(DateOnly de, DateOnly ate) =>
        de.Day == 1 && ate == new DateOnly(ate.Year, ate.Month, DateTime.DaysInMonth(ate.Year, ate.Month)) && de.Year == ate.Year && de.Month == ate.Month
            ? ate.ToString("yyyy-MM")
            : de.ToString("yyyy-MM-dd") + "_a_" + ate.ToString("yyyy-MM-dd");

    /// <summary>Só letras sem acento, números e "_" (regra dos nomes de arquivo entregues).</summary>
    internal static string NomeSeguro(string texto)
    {
        var sb = new StringBuilder();
        foreach (var ch in texto.Normalize(NormalizationForm.FormD))
        {
            if (CharUnicodeInfo.GetUnicodeCategory(ch) == UnicodeCategory.NonSpacingMark) continue;
            if (char.IsAsciiLetterOrDigit(ch)) sb.Append(ch);
            else if (sb.Length > 0 && sb[^1] != '_') sb.Append('_');
        }
        var s = sb.ToString().Trim('_');
        return s.Length == 0 ? "empresa" : (s.Length > 40 ? s[..40].TrimEnd('_') : s);
    }

    private static object?[] LinhaResumo(Linha l) => new[]
    {
        (object?)(l.Texto("NIVEL") switch { "CONTA" => "Conta", "EMPRESA" => "Total da empresa", "GERAL" => "Total geral", var n => n }),
        l.Texto("EMPRESA"), l.Texto("CONTA"),
        Valor(l, "SALDO_ANTERIOR"), Valor(l, "ENTRADAS"), Valor(l, "SAIDAS"), Valor(l, "ABERTURA"), Valor(l, "SALDO_FINAL"),
        Valor(l, "QTD_LINHAS"), Valor(l, "SALDO_SISTEMA"), Valor(l, "DIFERENCA_SISTEMA"), Valor(l, "SALDO_EXTRATO"), Valor(l, "DT_SALDO_EXTRATO")
    };

    private static AbaPlanilha AbaEmpresa(string empresa, List<Linha> linhas, Linha? resumoEmpresa, DateOnly de, DateOnly ate, string modo, List<string> colunas)
    {
        var dados = new List<object?[]>();
        // saldo anterior: só quando a planilha mostra a coluna do saldo
        var iSaldo = colunas.FindIndex(c => c.Equals("SALDO", StringComparison.OrdinalIgnoreCase));
        if (resumoEmpresa is not null && iSaldo >= 0)
        {
            var linha = new object?[colunas.Count];
            var iData = colunas.FindIndex(c => c.Equals("DATA", StringComparison.OrdinalIgnoreCase));
            if (iData >= 0) linha[iData] = de.ToDateTime(TimeOnly.MinValue);
            var iTexto = colunas.FindIndex(c => CatalogoLivro[c].Coluna.Tipo == TipoColuna.Texto);
            if (iTexto >= 0) linha[iTexto] = "Saldo anterior";
            linha[iSaldo] = Valor(resumoEmpresa, "SALDO_ANTERIOR");
            dados.Add(linha);
        }
        foreach (var l in linhas)
            dados.Add(colunas.Select(c => CatalogoLivro[c].Valor(l)).ToArray());
        return new AbaPlanilha
        {
            Nome = empresa,
            Titulo = "Livro caixa contábil - " + empresa + " - " + Periodo(de, ate) + (modo == "REAL" ? " (movimento real das contas)" : ""),
            Colunas = colunas.Select(c => CatalogoLivro[c].Coluna).ToList(),
            Linhas = dados
        };
    }

    /// <summary>Monta o(s) arquivo(s) do livro: um só (Resumo + aba por empresa) ou um por empresa (POR_EMPRESA, só com todas as empresas).</summary>
    internal static async Task<(List<ArquivoLivro> Arquivos, DateOnly De, DateOnly Ate)> MontarAsync(Banco banco, Contexto usuario, int? idEmpresa,
                                                                                               DateOnly? de, DateOnly? ate, string? modo, string acao, CancellationToken ct)
    {
        // a permissão da ação (EXPORTAR na planilha, ENVIAR na entrega) é conferida no banco pelo resumo (P33b4)
        var resumo = await ResumoAsync(banco, usuario, idEmpresa, de, ate, modo, ct, acao);
        var linhas = await LinhasAsync(banco, usuario, idEmpresa, de, ate, null, false, null, modo, ct);
        var primeira = resumo.FirstOrDefault();
        var dDe = (primeira is null ? null : Data(primeira, "DT_DE")) ?? de ?? DateOnly.FromDateTime(DateTime.Today);
        var dAte = (primeira is null ? null : Data(primeira, "DT_ATE")) ?? ate ?? dDe;
        var modoAtual = primeira?.Texto("MODO") ?? "";
        var colunas = ColunasEscolhidas(await banco.ParametroAsync("FIN_LIVRO_PLANILHA_COLUNAS", ct));
        var porEmpresa = idEmpresa is not > 0
                         && string.Equals((await banco.ParametroAsync("FIN_LIVRO_PLANILHA_ARQUIVO", ct)).Trim(), "POR_EMPRESA", StringComparison.OrdinalIgnoreCase);

        var empresas = resumo.Where(r => r.Texto("NIVEL") == "EMPRESA").OrderBy(r => r.Texto("EMPRESA")).ToList();
        var porId = linhas.GroupBy(l => l.Int("ID_EMPRESA") ?? 0).ToDictionary(g => g.Key, g => g.ToList());
        // empresa com linha mas sem total no resumo (não deveria acontecer): entra também
        foreach (var g in porId.Where(g => empresas.All(e => (e.Int("ID_EMPRESA") ?? 0) != g.Key)))
            empresas.Add(new Linha { ["ID_EMPRESA"] = g.Key, ["EMPRESA"] = g.Value[0].Texto("EMPRESA"), ["NIVEL"] = "EMPRESA" });

        AbaPlanilha AbaResumo(IEnumerable<Linha> rs, string sobre) => new()
        {
            Nome = "Resumo",
            Titulo = "Livro caixa contábil - " + sobre + " - " + Periodo(dDe, dAte) + " - resumo",
            Colunas = ColunasResumo,
            Linhas = rs.Select(LinhaResumo).ToList(),
            Total = false
        };

        var arquivos = new List<ArquivoLivro>();
        var sufixo = PeriodoArquivo(dDe, dAte) + ".xlsx";
        if (!porEmpresa)
        {
            var sobre = idEmpresa is > 0 ? (empresas.FirstOrDefault()?.Texto("EMPRESA") ?? "empresa") : "todas as empresas";
            var abas = new List<AbaPlanilha> { AbaResumo(resumo, sobre) };
            foreach (var e in empresas)
                abas.Add(AbaEmpresa(e.Texto("EMPRESA"), porId.GetValueOrDefault(e.Int("ID_EMPRESA") ?? 0) ?? new(), e, dDe, dAte, modoAtual, colunas));
            var nome = "Livro_caixa_" + (idEmpresa is > 0 ? NomeSeguro(sobre) : "todas") + "_" + sufixo;
            arquivos.Add(new ArquivoLivro(nome, PlanilhaXlsx.Gerar(abas)));
        }
        else
        {
            foreach (var e in empresas)
            {
                var id = e.Int("ID_EMPRESA") ?? 0;
                var nomeEmp = e.Texto("EMPRESA");
                var abas = new List<AbaPlanilha>
                {
                    AbaResumo(resumo.Where(r => (r.Int("ID_EMPRESA") ?? 0) == id && r.Texto("NIVEL") != "GERAL"), nomeEmp),
                    AbaEmpresa(nomeEmp, porId.GetValueOrDefault(id) ?? new(), e, dDe, dAte, modoAtual, colunas)
                };
                arquivos.Add(new ArquivoLivro("Livro_caixa_" + NomeSeguro(nomeEmp) + "_" + sufixo, PlanilhaXlsx.Gerar(abas)));
            }
            if (arquivos.Count == 0)
                arquivos.Add(new ArquivoLivro("Livro_caixa_todas_" + sufixo, PlanilhaXlsx.Gerar(new[] { AbaResumo(resumo, "todas as empresas") })));
        }
        // nomes repetidos (duas empresas com o mesmo nome): numera
        var vistos = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        for (var i = 0; i < arquivos.Count; i++)
        {
            var n = arquivos[i].Nome;
            for (var k = 2; !vistos.Add(n); k++) n = Path.GetFileNameWithoutExtension(arquivos[i].Nome) + "_" + k + ".xlsx";
            arquivos[i] = arquivos[i] with { Nome = n };
        }
        return (arquivos, dDe, dAte);
    }

    private static Task<IResult> Planilha(int? idEmpresa, DateOnly? de, DateOnly? ate, string? modo, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var (arquivos, dDe, dAte) = await MontarAsync(banco, usuario, idEmpresa, de, ate, modo, "EXPORTAR", http.RequestAborted);
            if (arquivos.Count == 1)
                return Results.File(arquivos[0].Conteudo, TipoXlsx, arquivos[0].Nome);
            using var ms = new MemoryStream();
            using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, true))
                foreach (var a in arquivos)
                {
                    var entrada = zip.CreateEntry(a.Nome, CompressionLevel.Optimal);
                    await using var s = entrada.Open();
                    await s.WriteAsync(a.Conteudo, http.RequestAborted);
                }
            return Results.File(ms.ToArray(), "application/zip", "Livro_caixa_" + PeriodoArquivo(dDe, dAte) + ".zip");
        });

    // ------------------------------------------------------------------ entrega

    private static void ApagarSemErro(IEnumerable<string> caminhos)
    {
        foreach (var c in caminhos)
            try { if (File.Exists(c)) File.Delete(c); } catch { /* sobra um arquivo órfão; não atrapalha */ }
    }

    private static Task<IResult> EntregaGravar(LivroEntregaPedido p, HttpContext http, Banco banco, ILogger<Program> logger) =>
        Resposta.Rodar(http, banco, logger, async () =>
        {
            var usuario = http.Usuario();
            var forma = (p.Forma ?? "").Trim().ToUpperInvariant();
            if (forma is not ("EMAIL" or "MANUAL")) return Resposta.Atencao("Escolha como o livro foi ou vai ser entregue.");

            var raiz = (await banco.ParametroAsync("ANEXO_PASTA_RAIZ", http.RequestAborted)).Trim();
            if (raiz.Length == 0)
                return Resposta.Atencao("A pasta dos anexos não está configurada (parâmetro ANEXO_PASTA_RAIZ).");

            // modo sempre o do parâmetro: a entrega guarda as regras do momento
            var (arquivos, dDe, dAte) = await MontarAsync(banco, usuario, p.IdEmpresa, p.De, p.Ate, null, "ENVIAR", http.RequestAborted);

            var agora = DateTime.Now;
            var pastaRelativa = agora.ToString("yyyy") + "\\" + agora.ToString("MM");
            var pasta = Path.Combine(raiz, agora.ToString("yyyy"), agora.ToString("MM"));
            Directory.CreateDirectory(pasta);
            var gravados = new List<string>();
            var lista = new List<Dictionary<string, object>>();
            try
            {
                foreach (var a in arquivos)
                {
                    var nomeArquivo = Guid.NewGuid().ToString("N") + ".xlsx";
                    var caminho = Path.Combine(pasta, nomeArquivo);
                    await File.WriteAllBytesAsync(caminho, a.Conteudo, http.RequestAborted);
                    gravados.Add(caminho);
                    lista.Add(new Dictionary<string, object>
                    {
                        ["nomeOriginal"] = a.Nome,
                        ["nomeArquivo"] = nomeArquivo,
                        ["pasta"] = pastaRelativa,
                        ["caminho"] = caminho,
                        ["tamanho"] = (long)a.Conteudo.Length,
                        ["hash"] = Convert.ToHexString(SHA256.HashData(a.Conteudo))
                    });
                }

                var linha = await banco.ExecutarUmaLinhaAsync("FIN.FIN_Livro_Entrega_Gravar", new Dictionary<string, object?>
                {
                    ["IdUsuario"] = usuario.IdUsuario,
                    ["IdEmpresa"] = p.IdEmpresa is > 0 ? p.IdEmpresa : null,
                    ["DtDe"] = dDe,
                    ["DtAte"] = dAte,
                    ["Forma"] = forma,
                    ["Destinatario"] = Banco.Cortar(p.Destinatario?.Trim(), 200) ?? "",
                    ["EmailDestino"] = Banco.Cortar(p.EmailDestino?.Trim(), 400) ?? "",
                    ["Observacao"] = Banco.Cortar(p.Observacao?.Trim(), 400) ?? "",
                    ["DtHoraEntrega"] = forma == "MANUAL" ? p.DtHoraEntrega : null,
                    ["Arquivos"] = JsonSerializer.Serialize(lista)
                }, usuario, http.RequestAborted);
                if (!linha.Bool("SUCESSO")) ApagarSemErro(gravados);
                return Resposta.DeGravacao(linha);
            }
            catch
            {
                ApagarSemErro(gravados);
                throw;
            }
        });
}
