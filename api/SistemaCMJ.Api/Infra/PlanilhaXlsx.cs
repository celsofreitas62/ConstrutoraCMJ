// =============================================================================
//  SistemaCMJ.Api - Infra/PlanilhaXlsx.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 06/12/2026 (P33a2)
//  Descrição : Gera uma planilha Excel (.xlsx) de verdade, sem pacote de fora
//              (só System.IO.Compression e o formato Office Open XML), para os
//              arquivos que a CMJ manda adiante (planilha das parcelas do mês;
//              depois o livro caixa da contabilidade, P33b). Cada aba tem um
//              título opcional, a linha de cabeçalho em negrito com filtro e
//              congelada, e colunas de texto, número, moeda (#.##0,00) e data
//              (dd/mm/aaaa). Linha de total opcional (soma das colunas de moeda).
//  P33b3     : coluna de moeda com Somar = false fica fora do total (saldo).
// =============================================================================
using System.Globalization;
using System.IO.Compression;
using System.Security;
using System.Text;

namespace SistemaCMJ.Api.Infra;

public enum TipoColuna { Texto, Numero, Moeda, Data }

/// <summary>Somar = false: coluna de moeda que não entra na linha de total (ex.: saldo acumulado).</summary>
public sealed record ColunaPlanilha(string Titulo, TipoColuna Tipo, double Largura = 14, bool Somar = true);

public sealed class AbaPlanilha
{
    public string Nome { get; init; } = "Planilha";
    public string Titulo { get; init; } = "";
    public List<ColunaPlanilha> Colunas { get; init; } = new();
    public List<object?[]> Linhas { get; init; } = new();
    public bool Total { get; init; } = true;
}

public static class PlanilhaXlsx
{
    // estilos: 0 normal, 1 cabeçalho (negrito, fundo), 2 moeda, 3 data, 4 título (negrito maior), 5 total texto, 6 total moeda
    private const string Estilos = """
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<numFmts count="2"><numFmt numFmtId="164" formatCode="#,##0.00"/><numFmt numFmtId="165" formatCode="dd/mm/yyyy"/></numFmts>
<fonts count="3"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="13"/><name val="Calibri"/></font></fonts>
<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FFD9E2F3"/><bgColor indexed="64"/></patternFill></fill></fills>
<borders count="2"><border/><border><top style="thin"/></border></borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="7">
<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>
<xf numFmtId="0" fontId="1" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1"/>
<xf numFmtId="164" fontId="1" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyNumberFormat="1"/>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>
""";

    public static byte[] Gerar(IReadOnlyList<AbaPlanilha> abas)
    {
        if (abas.Count == 0) abas = new[] { new AbaPlanilha() };
        var nomes = NomesUnicos(abas.Select(a => a.Nome).ToList());
        using var ms = new MemoryStream();
        using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, true))
        {
            var ct = new StringBuilder("""<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>""");
            var wb = new StringBuilder("""<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>""");
            var rels = new StringBuilder("""<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">""");
            var nomesDefinidos = new StringBuilder();
            for (var i = 0; i < abas.Count; i++)
            {
                var n = i + 1;
                ct.Append($"""<Override PartName="/xl/worksheets/sheet{n}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>""");
                wb.Append($"""<sheet name="{Xml(nomes[i])}" sheetId="{n}" r:id="rId{n}"/>""");
                rels.Append($"""<Relationship Id="rId{n}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet{n}.xml"/>""");
                var (xml, filtro) = Aba(abas[i]);
                if (filtro != "")
                    nomesDefinidos.Append($"""<definedName name="_xlnm._FilterDatabase" localSheetId="{i}" hidden="1">'{Xml(nomes[i].Replace("'", "''"))}'!{filtro}</definedName>""");
                Escrever(zip, $"xl/worksheets/sheet{n}.xml", xml);
            }
            ct.Append("</Types>");
            wb.Append("</sheets>");
            if (nomesDefinidos.Length > 0) wb.Append("<definedNames>").Append(nomesDefinidos).Append("</definedNames>");
            wb.Append("</workbook>");
            rels.Append($"""<Relationship Id="rId{abas.Count + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>""");
            Escrever(zip, "[Content_Types].xml", ct.ToString());
            Escrever(zip, "_rels/.rels", """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>""");
            Escrever(zip, "xl/workbook.xml", wb.ToString());
            Escrever(zip, "xl/_rels/workbook.xml.rels", rels.ToString());
            Escrever(zip, "xl/styles.xml", Estilos.Trim());
        }
        return ms.ToArray();
    }

    private static (string Xml, string Filtro) Aba(AbaPlanilha aba)
    {
        var cols = aba.Colunas;
        var sb = new StringBuilder("""<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">""");
        var linhaCab = aba.Titulo != "" ? 3 : 1;
        sb.Append($"""<sheetViews><sheetView workbookViewId="0"><pane ySplit="{linhaCab}" topLeftCell="A{linhaCab + 1}" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>""");
        if (cols.Count > 0)
        {
            sb.Append("<cols>");
            for (var c = 0; c < cols.Count; c++)
                sb.Append($"""<col min="{c + 1}" max="{c + 1}" width="{cols[c].Largura.ToString(CultureInfo.InvariantCulture)}" customWidth="1"/>""");
            sb.Append("</cols>");
        }
        sb.Append("<sheetData>");
        var r = 1;
        if (aba.Titulo != "")
        {
            sb.Append($"""<row r="{r}">""").Append(Celula(0, r, aba.Titulo, TipoColuna.Texto, 4)).Append("</row>");
            r = 3;
        }
        sb.Append($"""<row r="{r}">""");
        for (var c = 0; c < cols.Count; c++) sb.Append(Celula(c, r, cols[c].Titulo, TipoColuna.Texto, 1));
        sb.Append("</row>");
        var primeira = r + 1;
        foreach (var linha in aba.Linhas)
        {
            r++;
            sb.Append($"""<row r="{r}">""");
            for (var c = 0; c < cols.Count && c < linha.Length; c++)
                sb.Append(Celula(c, r, linha[c], cols[c].Tipo, cols[c].Tipo switch { TipoColuna.Moeda => 2, TipoColuna.Data => 3, _ => 0 }));
            sb.Append("</row>");
        }
        var ultima = r;
        if (aba.Total && aba.Linhas.Count > 0 && cols.Any(c => c.Tipo == TipoColuna.Moeda && c.Somar))
        {
            r += 2;
            sb.Append($"""<row r="{r}">""");
            var rotulo = cols.FindIndex(c => c.Tipo != TipoColuna.Moeda);
            for (var c = 0; c < cols.Count; c++)
            {
                if (cols[c].Tipo == TipoColuna.Moeda && cols[c].Somar)
                {
                    var soma = aba.Linhas.Sum(l => c < l.Length ? Numero(l[c]) ?? 0m : 0m);
                    var letra = Coluna(c);
                    sb.Append($"""<c r="{letra}{r}" s="6"><f>SUM({letra}{primeira}:{letra}{ultima})</f><v>{soma.ToString(CultureInfo.InvariantCulture)}</v></c>""");
                }
                else if (c == rotulo)
                    sb.Append(Celula(c, r, $"Total ({aba.Linhas.Count} linha{(aba.Linhas.Count == 1 ? "" : "s")})", TipoColuna.Texto, 5));
            }
            sb.Append("</row>");
        }
        sb.Append("</sheetData>");
        var filtro = cols.Count > 0 ? $"$A${linhaCab}:${Coluna(cols.Count - 1)}${Math.Max(ultima, linhaCab)}" : "";
        if (filtro != "") sb.Append($"""<autoFilter ref="{filtro.Replace("$", "")}"/>""");
        sb.Append("""<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" header="0.3" footer="0.3"/><pageSetup orientation="landscape" paperSize="9" fitToWidth="1" fitToHeight="0"/></worksheet>""");
        return (sb.ToString(), filtro);
    }

    private static string Celula(int c, int r, object? valor, TipoColuna tipo, int estilo)
    {
        var refc = Coluna(c) + r;
        if (valor is null || valor is DBNull) return estilo == 0 ? "" : $"""<c r="{refc}" s="{estilo}"/>""";
        switch (tipo)
        {
            case TipoColuna.Numero:
            case TipoColuna.Moeda:
                var n = Numero(valor);
                if (n is not null) return $"""<c r="{refc}" s="{estilo}"><v>{n.Value.ToString(CultureInfo.InvariantCulture)}</v></c>""";
                break;
            case TipoColuna.Data:
                var d = Data(valor);
                if (d is not null) return $"""<c r="{refc}" s="{estilo}"><v>{(d.Value - new DateTime(1899, 12, 30)).TotalDays.ToString(CultureInfo.InvariantCulture)}</v></c>""";
                break;
        }
        var texto = valor switch
        {
            DateTime dt => dt.ToString("dd/MM/yyyy"),
            DateOnly dto => dto.ToString("dd/MM/yyyy"),
            _ => Convert.ToString(valor, CultureInfo.GetCultureInfo("pt-BR")) ?? ""
        };
        return $"""<c r="{refc}" s="{estilo}" t="inlineStr"><is><t xml:space="preserve">{Xml(texto)}</t></is></c>""";
    }

    private static decimal? Numero(object? v) => v switch
    {
        null or DBNull => null,
        decimal d => d,
        double db => (decimal)db,
        float f => (decimal)f,
        int i => i,
        long l => l,
        short s => s,
        byte b => b,
        string t when decimal.TryParse(t, NumberStyles.Any, CultureInfo.InvariantCulture, out var x) => x,
        _ => null
    };

    private static DateTime? Data(object? v) => v switch
    {
        DateTime d => d.Date,
        DateOnly d => d.ToDateTime(TimeOnly.MinValue),
        DateTimeOffset d => d.Date,
        string t when DateTime.TryParse(t, CultureInfo.InvariantCulture, DateTimeStyles.None, out var x) => x.Date,
        _ => null
    };

    private static string Coluna(int indice)
    {
        var s = "";
        indice++;
        while (indice > 0)
        {
            var m = (indice - 1) % 26;
            s = (char)('A' + m) + s;
            indice = (indice - 1) / 26;
        }
        return s;
    }

    private static List<string> NomesUnicos(List<string> nomes)
    {
        var usados = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var saida = new List<string>();
        foreach (var n0 in nomes)
        {
            var n = new string((n0 ?? "Planilha").Where(ch => !"[]:*?/\\".Contains(ch)).ToArray()).Trim();
            if (n == "") n = "Planilha";
            if (n.Length > 31) n = n[..31];
            var final = n;
            for (var i = 2; !usados.Add(final); i++)
                final = (n.Length > 27 ? n[..27] : n) + " (" + i + ")";
            saida.Add(final);
        }
        return saida;
    }

    private static string Xml(string s) => SecurityElement.Escape(s) ?? "";

    private static void Escrever(ZipArchive zip, string caminho, string conteudo)
    {
        var e = zip.CreateEntry(caminho, CompressionLevel.Optimal);
        using var w = new StreamWriter(e.Open(), new UTF8Encoding(false));
        w.Write(conteudo);
    }
}
