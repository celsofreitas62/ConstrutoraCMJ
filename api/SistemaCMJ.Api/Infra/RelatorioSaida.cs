// =============================================================================
//  SistemaCMJ.Api - Infra/RelatorioSaida.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 13/12/2026 (P39a; pedido P42 do Celso: imprimir, Excel, PDF e
//              e-mail em todo relatório e tela de consulta)
//  Descrição : Monta o arquivo do menu "Saídas" a partir do modelo que a tela
//              manda (título, filtros usados, quadros de resumo, colunas e as
//              linhas que estão na tela, já filtradas):
//                - PDF (PDFsharp/MigraDoc, MIT): A4 retrato ou paisagem
//                  (automático pela largura das colunas), logomarca
//                  horizontal, título na cor principal, filtros e data/hora
//                  no cabeçalho de toda página, quadros de resumo, tabela
//                  zebrada com o cabeçalho das colunas repetido em toda
//                  página, linhas de subtotal em negrito, total geral, rodapé
//                  com razão social, CNPJ, usuário, tela (código curto) e
//                  "Página X de Y"; marca d'água TESTE no ambiente de teste
//                  (padroes/PADRAO_RELATORIOS.md). A impressão usa o mesmo PDF:
//                  um layout só para imprimir, baixar e enviar.
//                - Excel (.xlsx, Infra/PlanilhaXlsx): aba com as linhas de
//                  detalhe (números como número, datas como data, filtro e
//                  total com fórmula; linhas de subtotal ficam de fora para
//                  não somar em dobro) e aba "Filtros e resumo".
//              A permissão e o registro são do banco (SIS_Saida_Obter e
//              SIS_Saida_Gravar); aqui só o desenho.
// =============================================================================
using System.Globalization;
using System.Text;
using System.Text.Json;
using MigraDoc.DocumentObjectModel;
using MigraDoc.DocumentObjectModel.Shapes;
using MigraDoc.DocumentObjectModel.Tables;
using MigraDoc.Rendering;
using PdfSharp.Fonts;

namespace SistemaCMJ.Api.Infra;

public sealed record SaidaColuna(string? Titulo, string? Tipo, double? Largura, bool? Somar);
public sealed record SaidaFiltro(string? Rotulo, string? Valor);
public sealed record SaidaQuadro(string? Rotulo, JsonElement Valor, string? Tipo);

/// <summary>Modelo que a tela manda. Linha = lista de valores ou { valores: [...], subtotal: true }.</summary>
public sealed record SaidaModelo(string? Titulo, string? Subtitulo, string? Arquivo, string? Orientacao, List<SaidaFiltro>? Filtros,
                                 List<SaidaQuadro>? Quadros, List<SaidaColuna>? Colunas, List<JsonElement>? Linhas, bool? Total);

/// <summary>Dados do cabeçalho e do rodapé (vêm do SIS_Saida_Obter).</summary>
public sealed record SaidaIdentidade(string RazaoSocial, string Cnpj, string Usuario, string TelaNome, string CodigoTela, string Sistema,
                                     string CorPrincipal, string? Logo, bool Teste);

public sealed class SaidaLinha
{
    public object?[] Valores { get; init; } = Array.Empty<object?>();
    public bool Subtotal { get; init; }
}

public static class RelatorioSaida
{
    public const int MaxColunas = 30;
    public const int MaxLinhasPlanilha = 100_000;

    private static readonly CultureInfo Br = CultureInfo.GetCultureInfo("pt-BR");
    private static readonly string[] Tipos = { "TEXTO", "CENTRO", "MOEDA", "NUMERO", "DATA" };

    static RelatorioSaida()
    {
        // fontes do Windows (Arial) no servidor e no notebook; precisa ser antes do primeiro PDF
        try { if (OperatingSystem.IsWindows()) GlobalFontSettings.UseWindowsFontsUnderWindows = true; }
        catch (InvalidOperationException) { /* já ligado */ }
    }

    // ------------------------------------------------------------------ modelo

    public static string TipoDe(SaidaColuna c)
    {
        var t = (c.Tipo ?? "").Trim().ToUpperInvariant();
        return Tipos.Contains(t) ? t : "TEXTO";
    }

    public static List<SaidaLinha> Linhas(SaidaModelo m)
    {
        var colunas = m.Colunas ?? new();
        var lista = new List<SaidaLinha>();
        foreach (var l in m.Linhas ?? new())
        {
            JsonElement valores = l;
            var subtotal = false;
            if (l.ValueKind == JsonValueKind.Object)
            {
                subtotal = l.TryGetProperty("subtotal", out var s) && s.ValueKind == JsonValueKind.True;
                if (!l.TryGetProperty("valores", out valores)) continue;
            }
            if (valores.ValueKind != JsonValueKind.Array) continue;
            var arr = new object?[colunas.Count];
            var i = 0;
            foreach (var v in valores.EnumerateArray())
            {
                if (i >= colunas.Count) break;
                arr[i] = Valor(v, TipoDe(colunas[i]));
                i++;
            }
            lista.Add(new SaidaLinha { Valores = arr, Subtotal = subtotal });
        }
        return lista;
    }

    /// <summary>Valor do JSON no tipo da coluna: número para MOEDA/NUMERO, data para DATA, texto para o resto.</summary>
    public static object? Valor(JsonElement v, string tipo)
    {
        if (v.ValueKind is JsonValueKind.Null or JsonValueKind.Undefined) return null;
        switch (tipo)
        {
            case "MOEDA":
            case "NUMERO":
                if (v.ValueKind == JsonValueKind.Number && v.TryGetDecimal(out var n)) return n;
                if (v.ValueKind == JsonValueKind.String)
                {
                    var t = v.GetString() ?? "";
                    if (decimal.TryParse(t, NumberStyles.Number, CultureInfo.InvariantCulture, out var x)) return x;
                    if (decimal.TryParse(t, NumberStyles.Number, Br, out var y)) return y;
                    return t;
                }
                break;
            case "DATA":
                if (v.ValueKind == JsonValueKind.String)
                {
                    var t = v.GetString() ?? "";
                    if (t.Length >= 10 && DateTime.TryParseExact(t[..10], "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)) return d;
                    if (DateTime.TryParseExact(t, "dd/MM/yyyy", CultureInfo.InvariantCulture, DateTimeStyles.None, out var e)) return e;
                    return t == "" ? null : t;
                }
                break;
        }
        return v.ValueKind switch
        {
            JsonValueKind.String => v.GetString(),
            JsonValueKind.True => "Sim",
            JsonValueKind.False => "Não",
            _ => v.GetRawText()
        };
    }

    public static string Texto(object? v, string tipo) => v switch
    {
        null => "",
        decimal d when tipo == "MOEDA" => d.ToString("#,##0.00", Br),
        decimal d => d.ToString("#,##0.##", Br),
        DateTime d => d.ToString("dd/MM/yyyy"),
        _ => Convert.ToString(v, Br) ?? ""
    };

    private static decimal? Numero(object? v) => v is decimal d ? d : null;

    public static string Filtros(SaidaModelo m) =>
        string.Join(" · ", (m.Filtros ?? new()).Where(f => !string.IsNullOrWhiteSpace(f.Valor))
                                               .Select(f => (string.IsNullOrWhiteSpace(f.Rotulo) ? "" : f.Rotulo!.Trim() + ": ") + f.Valor!.Trim()));

    private static string ValorQuadro(SaidaQuadro q)
    {
        var tipo = (q.Tipo ?? "").Trim().ToUpperInvariant();
        var v = Valor(q.Valor, tipo is "MOEDA" or "NUMERO" or "DATA" ? tipo : "TEXTO");
        return Texto(v, tipo == "" ? "TEXTO" : tipo);
    }

    // ------------------------------------------------------------------ Excel

    public static byte[] Planilha(SaidaModelo m, List<SaidaLinha> linhas, SaidaIdentidade id)
    {
        var colunas = (m.Colunas ?? new()).Select(c => new ColunaPlanilha(
            (c.Titulo ?? "").Trim(),
            TipoDe(c) switch { "MOEDA" => TipoColuna.Moeda, "NUMERO" => TipoColuna.Numero, "DATA" => TipoColuna.Data, _ => TipoColuna.Texto },
            Math.Clamp(c.Largura ?? LarguraPadrao(TipoDe(c)), 6, 80),
            c.Somar ?? true)).ToList();
        var titulo = (id.Teste ? "[TESTE] " : "") + (m.Titulo ?? "").Trim() + (string.IsNullOrWhiteSpace(m.Subtitulo) ? "" : " - " + m.Subtitulo!.Trim());
        var abas = new List<AbaPlanilha>
        {
            new()
            {
                Nome = "Dados",
                Titulo = titulo,
                Colunas = colunas,
                Linhas = linhas.Where(l => !l.Subtotal).Select(l => l.Valores).ToList(),
                Total = m.Total ?? true
            }
        };
        var info = new List<object?[]>();
        info.Add(new object?[] { "Relatório", titulo });
        foreach (var f in m.Filtros ?? new())
            if (!string.IsNullOrWhiteSpace(f.Valor)) info.Add(new object?[] { (f.Rotulo ?? "").Trim(), f.Valor!.Trim() });
        foreach (var q in m.Quadros ?? new())
            info.Add(new object?[] { (q.Rotulo ?? "").Trim(), ValorQuadro(q) });
        info.Add(new object?[] { "Emitido em", DateTime.Now.ToString("dd/MM/yyyy HH:mm") });
        info.Add(new object?[] { "Emitido por", id.Usuario });
        info.Add(new object?[] { "Tela", id.TelaNome + (id.CodigoTela != "" ? " (" + id.CodigoTela + ")" : "") });
        info.Add(new object?[] { "Empresa", id.RazaoSocial + (id.Cnpj != "" ? " - CNPJ " + id.Cnpj : "") });
        abas.Add(new AbaPlanilha
        {
            Nome = "Filtros e resumo",
            Colunas = new() { new("Item", TipoColuna.Texto, 22), new("Valor", TipoColuna.Texto, 70) },
            Linhas = info,
            Total = false
        });
        return PlanilhaXlsx.Gerar(abas);
    }

    private static double LarguraPadrao(string tipo) => tipo switch
    {
        "DATA" => 11, "MOEDA" => 15, "NUMERO" => 9, "CENTRO" => 10, _ => 28
    };

    // ------------------------------------------------------------------ PDF

    internal static Color Cor(string hex, Color padrao)
    {
        if (hex.Length == 7 && hex[0] == '#'
            && byte.TryParse(hex.AsSpan(1, 2), NumberStyles.HexNumber, null, out var r)
            && byte.TryParse(hex.AsSpan(3, 2), NumberStyles.HexNumber, null, out var g)
            && byte.TryParse(hex.AsSpan(5, 2), NumberStyles.HexNumber, null, out var b))
            return new Color(r, g, b);
        return padrao;
    }

    public static byte[] Pdf(SaidaModelo m, List<SaidaLinha> linhas, SaidaIdentidade id)
    {
        var colunas = m.Colunas ?? new();
        var tipos = colunas.Select(TipoDe).ToList();
        var pesos = colunas.Select((c, i) => Math.Clamp(c.Largura ?? LarguraPadrao(tipos[i]), 6, 80)).ToList();
        var orient = (m.Orientacao ?? "").Trim().ToUpperInvariant();
        var paisagem = orient == "PAISAGEM" || (orient != "RETRATO" && pesos.Sum() > 105);

        var principal = Cor(id.CorPrincipal, new Color(0xD4, 0x34, 0x14));
        var cinzaTexto = new Color(0x55, 0x55, 0x55);
        var cinzaCab = new Color(0xE9, 0xE9, 0xE9);
        var zebra = new Color(0xF6, 0xF6, 0xF6);

        var doc = new Document();
        doc.Info.Title = (m.Titulo ?? "").Trim();
        doc.Info.Author = id.Usuario;
        doc.Info.Subject = id.Sistema + " - " + id.TelaNome;
        var normal = doc.Styles[StyleNames.Normal]!;
        normal.Font.Name = "Arial";
        normal.Font.Size = 8;

        var secao = doc.AddSection();
        secao.PageSetup = doc.DefaultPageSetup.Clone();
        // A4 pelo tamanho da folha (largura e altura trocadas na paisagem): com Orientation.Landscape o
        // MigraDoc desenha numa folha em pé (ensaio de 13/12/2026)
        secao.PageSetup.PageWidth = Unit.FromCentimeter(paisagem ? 29.7 : 21.0);
        secao.PageSetup.PageHeight = Unit.FromCentimeter(paisagem ? 21.0 : 29.7);
        secao.PageSetup.LeftMargin = Unit.FromCentimeter(1.2);
        secao.PageSetup.RightMargin = Unit.FromCentimeter(1.2);
        secao.PageSetup.TopMargin = Unit.FromCentimeter(3.0);
        secao.PageSetup.BottomMargin = Unit.FromCentimeter(1.7);
        secao.PageSetup.HeaderDistance = Unit.FromCentimeter(0.7);
        secao.PageSetup.FooterDistance = Unit.FromCentimeter(0.6);
        var util = (paisagem ? 29.7 : 21.0) - 2.4; // cm

        // ---- cabeçalho (toda página)
        var cab = secao.Headers.Primary;
        if (id.Teste) MarcaTeste(cab);
        var tc = cab.AddTable();
        tc.Borders.Width = 0;
        tc.AddColumn(Unit.FromCentimeter(5.2));
        tc.AddColumn(Unit.FromCentimeter(util - 5.2));
        var rc = tc.AddRow();
        rc.VerticalAlignment = VerticalAlignment.Center;
        if (id.Logo is not null)
        {
            var img = rc.Cells[0].AddParagraph().AddImage(id.Logo);
            img.Height = Unit.FromCentimeter(1.1);
            img.LockAspectRatio = true;
        }
        else
        {
            var pr = rc.Cells[0].AddParagraph(id.RazaoSocial);
            pr.Format.Font.Bold = true;
            pr.Format.Font.Size = 9;
        }
        var pt = rc.Cells[1].AddParagraph((id.Teste ? "[TESTE] " : "") + (m.Titulo ?? "").Trim());
        pt.Format.Alignment = ParagraphAlignment.Right;
        pt.Format.Font.Size = 13;
        pt.Format.Font.Bold = true;
        pt.Format.Font.Color = principal;
        if (!string.IsNullOrWhiteSpace(m.Subtitulo))
        {
            var ps = rc.Cells[1].AddParagraph(m.Subtitulo!.Trim());
            ps.Format.Alignment = ParagraphAlignment.Right;
            ps.Format.Font.Size = 9;
        }
        var pe = rc.Cells[1].AddParagraph("Emitido em " + DateTime.Now.ToString("dd/MM/yyyy 'às' HH:mm") + " por " + id.Usuario);
        pe.Format.Alignment = ParagraphAlignment.Right;
        pe.Format.Font.Size = 7;
        pe.Format.Font.Color = cinzaTexto;
        var filtros = Filtros(m);
        var pf = cab.AddParagraph(filtros);
        pf.Format.Font.Size = 7;
        pf.Format.Font.Color = cinzaTexto;
        pf.Format.SpaceBefore = Unit.FromPoint(3);
        pf.Format.Borders.Bottom.Width = Unit.FromPoint(1);
        pf.Format.Borders.Bottom.Color = principal;
        pf.Format.Borders.DistanceFromBottom = Unit.FromPoint(2);

        // ---- rodapé (toda página)
        var rod = secao.Footers.Primary;
        var tr = rod.AddTable();
        tr.Borders.Width = 0;
        tr.AddColumn(Unit.FromCentimeter(util - 3));
        tr.AddColumn(Unit.FromCentimeter(3));
        var rr = tr.AddRow();
        rr.Borders.Top.Width = Unit.FromPoint(0.5);
        rr.Borders.Top.Color = cinzaCab;
        var p1 = rr.Cells[0].AddParagraph(id.RazaoSocial + (id.Cnpj != "" ? " - CNPJ " + id.Cnpj : "")
                                           + "  |  " + id.Sistema + " - " + id.TelaNome + (id.CodigoTela != "" ? " (" + id.CodigoTela + ")" : "")
                                           + "  |  " + id.Usuario);
        p1.Format.Font.Size = 6.5;
        p1.Format.Font.Color = cinzaTexto;
        var p2 = rr.Cells[1].AddParagraph();
        p2.Format.Alignment = ParagraphAlignment.Right;
        p2.Format.Font.Size = 7;
        p2.AddText("Página ");
        p2.AddPageField();
        p2.AddText(" de ");
        p2.AddNumPagesField();

        // ---- quadros de resumo (só no começo)
        var quadros = (m.Quadros ?? new()).Where(q => !string.IsNullOrWhiteSpace(q.Rotulo)).Take(6).ToList();
        if (quadros.Count > 0)
        {
            var tq = secao.AddTable();
            tq.Borders.Width = Unit.FromPoint(0.5);
            tq.Borders.Color = cinzaCab;
            var larg = Math.Min(5.0, util / quadros.Count);
            foreach (var _ in quadros) tq.AddColumn(Unit.FromCentimeter(larg));
            var r1 = tq.AddRow();
            r1.Shading.Color = cinzaCab;
            var r2 = tq.AddRow();
            for (var i = 0; i < quadros.Count; i++)
            {
                var a = r1.Cells[i].AddParagraph(quadros[i].Rotulo!.Trim());
                a.Format.Alignment = ParagraphAlignment.Center;
                a.Format.Font.Size = 7;
                var b = r2.Cells[i].AddParagraph(ValorQuadro(quadros[i]));
                b.Format.Alignment = ParagraphAlignment.Center;
                b.Format.Font.Size = 10;
                b.Format.Font.Bold = true;
            }
            secao.AddParagraph().Format.SpaceAfter = Unit.FromPoint(4);
        }

        // ---- tabela
        if (colunas.Count == 0) { secao.AddParagraph("Sem dados."); return Render(doc); }
        var t = secao.AddTable();
        t.Borders.Width = 0;
        t.Format.Font.Size = colunas.Count > 10 ? 7 : 8;
        var soma = pesos.Sum();
        for (var i = 0; i < colunas.Count; i++)
        {
            var c = t.AddColumn(Unit.FromCentimeter(util * pesos[i] / soma));
            c.Format.Alignment = tipos[i] switch
            {
                "MOEDA" or "NUMERO" => ParagraphAlignment.Right,
                "DATA" or "CENTRO" => ParagraphAlignment.Center,
                _ => ParagraphAlignment.Left
            };
        }
        var rcab = t.AddRow();
        rcab.HeadingFormat = true;
        rcab.Shading.Color = cinzaCab;
        rcab.Format.Font.Bold = true;
        rcab.TopPadding = Unit.FromPoint(2);
        rcab.BottomPadding = Unit.FromPoint(2);
        for (var i = 0; i < colunas.Count; i++) rcab.Cells[i].AddParagraph((colunas[i].Titulo ?? "").Trim());

        var n = 0;
        foreach (var l in linhas)
        {
            var row = t.AddRow();
            row.TopPadding = Unit.FromPoint(1);
            row.BottomPadding = Unit.FromPoint(1);
            if (l.Subtotal)
            {
                row.Format.Font.Bold = true;
                row.Borders.Top.Width = Unit.FromPoint(0.5);
                row.Borders.Top.Color = cinzaTexto;
                n = 0;
            }
            else if (n++ % 2 == 1)
                row.Shading.Color = zebra;
            for (var i = 0; i < colunas.Count; i++)
                row.Cells[i].AddParagraph(Texto(l.Valores[i], tipos[i]));
        }

        // ---- total geral
        var somaveis = Enumerable.Range(0, colunas.Count).Where(i => tipos[i] == "MOEDA" && (colunas[i].Somar ?? true)).ToList();
        var detalhe = linhas.Where(l => !l.Subtotal).ToList();
        if ((m.Total ?? true) && somaveis.Count > 0 && detalhe.Count > 0)
        {
            var rt = t.AddRow();
            rt.Format.Font.Bold = true;
            rt.Borders.Top.Width = Unit.FromPoint(1);
            rt.Borders.Top.Color = principal;
            rt.TopPadding = Unit.FromPoint(2);
            var rotulo = Enumerable.Range(0, colunas.Count).FirstOrDefault(i => !somaveis.Contains(i), -1);
            if (rotulo >= 0)
                rt.Cells[rotulo].AddParagraph("Total (" + detalhe.Count + " linha" + (detalhe.Count == 1 ? "" : "s") + ")");
            foreach (var i in somaveis)
                rt.Cells[i].AddParagraph(detalhe.Sum(l => Numero(l.Valores[i]) ?? 0m).ToString("#,##0.00", Br));
        }
        else if (linhas.Count == 0)
        {
            var rv = t.AddRow();
            rv.Cells[0].MergeRight = colunas.Count - 1;
            rv.Cells[0].AddParagraph("Nenhuma linha com os filtros usados.");
        }
        return Render(doc);
    }

    /// <summary>Marca d'água TESTE no meio da página (cabeçalho: repete em todas). Também no recibo (ReciboPdf).</summary>
    internal static void MarcaTeste(HeaderFooter cab)
    {
        var marca = cab.AddTextFrame();
        marca.RelativeHorizontal = RelativeHorizontal.Page;
        marca.RelativeVertical = RelativeVertical.Page;
        marca.Left = ShapePosition.Center;
        marca.Top = ShapePosition.Center;
        marca.Width = Unit.FromCentimeter(18);
        marca.Height = Unit.FromCentimeter(5);
        marca.WrapFormat.Style = WrapStyle.Through;
        var pm = marca.AddParagraph("TESTE");
        pm.Format.Alignment = ParagraphAlignment.Center;
        pm.Format.Font.Size = 110;
        pm.Format.Font.Bold = true;
        pm.Format.Font.Color = new Color(0xEE, 0xEE, 0xEE);
    }

    internal static byte[] Render(Document doc)
    {
        var renderer = new PdfDocumentRenderer { Document = doc };
        renderer.RenderDocument();
        using var ms = new MemoryStream();
        renderer.PdfDocument.Save(ms, false);
        return ms.ToArray();
    }

    /// <summary>Só letras sem acento, números e "_" (nomes de arquivo entregues).</summary>
    public static string NomeSeguro(string texto, string padrao = "relatorio")
    {
        var sb = new StringBuilder();
        foreach (var ch in (texto ?? "").Normalize(NormalizationForm.FormD))
        {
            if (CharUnicodeInfo.GetUnicodeCategory(ch) == UnicodeCategory.NonSpacingMark) continue;
            if (char.IsAsciiLetterOrDigit(ch)) sb.Append(ch);
            else if (sb.Length > 0 && sb[^1] != '_') sb.Append('_');
        }
        var s = sb.ToString().Trim('_');
        return s.Length == 0 ? padrao : (s.Length > 60 ? s[..60].TrimEnd('_') : s);
    }
}
