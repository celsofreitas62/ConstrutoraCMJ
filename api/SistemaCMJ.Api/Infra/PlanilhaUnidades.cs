// =============================================================================
//  SistemaCMJ.Api - Infra/PlanilhaUnidades.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 26/12/2026 (I6b)
//  Descrição : Planilha de unidades e vagas de uma obra (tela Unidades, IMB-0003),
//              sem biblioteca de fora (ZipArchive + XML):
//                Gerar  a obra como está no sistema, para completar e devolver;
//                Ler    a planilha preenchida, para a IMOB_Unidade_Carga_Gravar.
//              O formato é o das planilhas de docs/documentos/montar_planilhas_unidades.py:
//              abas Unidades e Vagas, colunas achadas PELO TÍTULO (a ordem não
//              importa; coluna que não é do sistema é ignorada). Título que falta é
//              recusado: melhor do que ignorar em silêncio o que a pessoa digitou.
//              As regras (o que entra, o que muda) ficam na procedure. Aqui só se
//              recusa o que o Excel trocou sozinho: "6/7" que virou data, "6,7" que
//              virou número quebrado e célula com erro de fórmula.
// =============================================================================
using System.Globalization;
using System.IO.Compression;
using System.Text;
using System.Text.RegularExpressions;
using System.Xml;
using System.Xml.Linq;

namespace SistemaCMJ.Api.Infra;

/// <summary>Erro preenchido = mostrar à pessoa. Obra = o nome que está no título da planilha ("" se não houver).</summary>
public sealed record PlanilhaUnidadesLida(string Erro, string Obra, List<Dictionary<string, object>> Unidades, List<Dictionary<string, object>> Vagas);

public static class PlanilhaUnidades
{
    private enum Tipo { Texto, Longo, Inteiro, Decimal, Controle }

    /// <summary>Chave = nome no JSON da carga; vazia = só para conferir, não entra no sistema. Campo = coluna que vem do banco.</summary>
    private sealed record Coluna(string Titulo, string Chave, string Campo, double Largura, Tipo Tipo = Tipo.Texto, string[]? Opcoes = null);

    private static readonly Dictionary<string, string> Tipos = new()
    {
        ["APARTAMENTO"] = "Apartamento", ["SALA"] = "Sala", ["LOJA"] = "Loja", ["CASA"] = "Casa", ["LOTE"] = "Lote"
    };
    private static readonly string[] Situacoes = { "Disponível", "Reservada", "Vendida", "Permutada", "Fora de venda" };

    private static readonly Coluna[] ColunasUnidades =
    {
        new("Bloco", "bloco", "BLOCO", 11),
        new("Tipo", "tipo", "TIPO", 14, Opcoes: Tipos.Values.ToArray()),
        new("Número", "numero", "NUMERO", 10),
        new("Unidade nº (registro)", "numeroUnidade", "NUMERO_UNIDADE", 12),
        new("Pavimento", "pavimento", "PAVIMENTO", 11, Tipo.Inteiro),
        new("Situação", "situacao", "SITUACAO_NOME", 15, Opcoes: Situacoes),
        new("Vagas (números)", "vagas", "VAGAS", 13),
        new("Dormitórios", "dormitorios", "DORMITORIOS", 12, Tipo.Inteiro),
        new("Suítes", "suites", "SUITES", 9, Tipo.Inteiro),
        new("Banheiros", "banheiros", "BANHEIROS", 11, Tipo.Inteiro),
        new("Fração ideal %", "fracaoIdeal", "FRACAO_IDEAL", 11, Tipo.Decimal),
        new("Área privativa m²", "areaPrivativa", "AREA_PRIVATIVA", 11, Tipo.Decimal),
        new("Privativa padrão m²", "areaPrivativaPadrao", "AREA_PRIVATIVA_PADRAO", 11, Tipo.Decimal),
        new("Privativa diferente m²", "areaPrivativaDiferente", "AREA_PRIVATIVA_DIFERENTE", 11, Tipo.Decimal),
        new("Varanda m²", "areaVaranda", "AREA_VARANDA", 10, Tipo.Decimal),
        new("Garagem m²", "areaGaragem", "AREA_GARAGEM", 10, Tipo.Decimal),
        new("Área comum m²", "areaComum", "AREA_COMUM", 10, Tipo.Decimal),
        new("Área total m²", "areaTotal", "AREA_TOTAL", 10, Tipo.Decimal),
        new("Área descoberta m²", "areaDescoberta", "AREA_DESCOBERTA", 12, Tipo.Decimal),
        new("Fração do terreno m²", "fracaoTerreno", "FRACAO_TERRENO", 11, Tipo.Decimal),
        new("Matrícula", "matricula", "MATRICULA", 13),
        new("Cômodos", "comodos", "COMODOS", 30, Tipo.Longo),
        new("Confrontações", "confrontacoes", "CONFRONTACOES", 30, Tipo.Longo),
        new("Observação", "observacao", "OBSERVACAO", 30, Tipo.Longo),
        new("Código Access", "codigoAccess", "CODIGO_ACCESS", 10, Tipo.Controle)
    };

    private static readonly Coluna[] ColunasVagas =
    {
        new("Bloco", "bloco", "BLOCO", 11),
        new("Número", "numero", "NUMERO", 10),
        new("Local", "local", "LOCAL_VAGA", 22),
        new("Coberta", "coberta", "COBERTA", 11, Opcoes: new[] { "Sim", "Não" }),
        new("Área m²", "area", "AREA", 11, Tipo.Decimal),
        new("Da unidade (só para conferir)", "", "UNIDADE", 22, Tipo.Controle)
    };

    // ------------------------------------------------------------------ Gerar

    /// <summary>unidades: IMOB_Unidade_Planilha_Listar (obra vazia vem com uma linha sem ID_UNIDADE); vagas: IMOB_Vaga_Listar.</summary>
    public static byte[] Gerar(string obra, IReadOnlyList<Linha> unidades, IReadOnlyList<Linha> vagas)
    {
        var linhasUnidades = unidades.Where(u => u.Int("ID_UNIDADE") is not null).Select(u => ColunasUnidades.Select(c => c.Campo switch
        {
            "TIPO" => Tipos.GetValueOrDefault(u.Texto("TIPO"), u.Texto("TIPO")),
            "PAVIMENTO" => u.Int("PAVIMENTO") == 0 ? "Térreo" : u.GetValueOrDefault("PAVIMENTO"),
            "VAGAS" => VagasDa(u, vagas),
            _ => u.GetValueOrDefault(c.Campo)
        }).ToArray()).ToList();
        var linhasVagas = vagas.Select(v => ColunasVagas.Select(c => c.Campo == "COBERTA" ? v.Bool("COBERTA") ? "Sim" : "Não" : v.GetValueOrDefault(c.Campo)).ToArray()).ToList();

        var instrucoes = new[]
        {
            obra + ": unidades e vagas",
            "Uma linha por apartamento, sala ou loja, na aba Unidades. Para acrescentar, use as linhas em branco logo abaixo.",
            "Unidade nova sem Situação não entra no sistema: use Disponível, Reservada, Vendida, Permutada ou Fora de venda.",
            "Célula em branco não apaga o que já está no sistema.",
            "A situação de unidade que já está no sistema não muda por aqui: mude na ficha da unidade, com o motivo.",
            "Em unidade vendida ou permutada, o que é do contrato (número no registro, áreas e frações) só entra se estiver em branco no sistema.",
            "Vagas: os números separados por vírgula (ex.: 6, 7). Na aba Vagas ficam o local, se é coberta e as vagas livres.",
            "Não mude os títulos das colunas nem o nome das abas. As colunas cinza são só para conferir.",
            "Depois, na tela Unidades: botão Planilha › Importar planilha. O sistema mostra tudo antes de gravar."
        };
        var abas = new[]
        {
            ("Leia primeiro", FolhaInstrucoes(instrucoes)),
            ("Unidades", Folha(obra + ": unidades", "Uma linha por unidade. Célula em branco não apaga nada no sistema.", ColunasUnidades, linhasUnidades, 3)),
            ("Vagas", Folha(obra + ": vagas de garagem", "De qual unidade é a vaga se informa na aba Unidades. Vaga que não estiver em nenhuma unidade fica livre.", ColunasVagas, linhasVagas, 2))
        };

        const string declaracao = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>""";
        const string rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships";
        const string pacote = "http://schemas.openxmlformats.org/package/2006";
        using var ms = new MemoryStream();
        using (var zip = new ZipArchive(ms, ZipArchiveMode.Create, true))
        {
            var tipos = new StringBuilder();
            var folhas = new StringBuilder();
            var ligacoes = new StringBuilder();
            for (var n = 1; n <= abas.Length; n++)
            {
                tipos.Append($"""<Override PartName="/xl/worksheets/sheet{n}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>""");
                folhas.Append($"""<sheet name="{abas[n - 1].Item1}" sheetId="{n}" r:id="rId{n}"/>""");
                ligacoes.Append($"""<Relationship Id="rId{n}" Type="{rel}/worksheet" Target="worksheets/sheet{n}.xml"/>""");
                Escrever(zip, $"xl/worksheets/sheet{n}.xml", declaracao + abas[n - 1].Item2);
            }
            Escrever(zip, "[Content_Types].xml", declaracao + $"""<Types xmlns="{pacote}/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>{tipos}</Types>""");
            Escrever(zip, "_rels/.rels", declaracao + $"""<Relationships xmlns="{pacote}/relationships"><Relationship Id="rId1" Type="{rel}/officeDocument" Target="xl/workbook.xml"/></Relationships>""");
            // abre direto na aba Unidades
            Escrever(zip, "xl/workbook.xml", declaracao + $"""<workbook xmlns="{Principal}" xmlns:r="{rel}"><bookViews><workbookView activeTab="1"/></bookViews><sheets>{folhas}</sheets></workbook>""");
            Escrever(zip, "xl/_rels/workbook.xml.rels", declaracao + $"""<Relationships xmlns="{pacote}/relationships">{ligacoes}<Relationship Id="rId{abas.Length + 1}" Type="{rel}/styles" Target="styles.xml"/></Relationships>""");
            Escrever(zip, "xl/styles.xml", declaracao + Estilos);
        }
        return ms.ToArray();
    }

    private const string Principal = "http://schemas.openxmlformats.org/spreadsheetml/2006/main";
    private const int UltimaLinhaComLista = 2000;

    // 0 normal, 1 cabeçalho, 2 título, 3 texto, 4 decimal, 5 controle (cinza), 6 texto longo, 7 instrução
    private const string Estilos = $"""
<styleSheet xmlns="{Principal}"><numFmts count="1"><numFmt numFmtId="164" formatCode="0.00####"/></numFmts><fonts count="3"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font><font><b/><sz val="14"/><name val="Calibri"/></font></fonts><fills count="4"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF1F4E78"/></patternFill></fill><fill><patternFill patternType="solid"><fgColor rgb="FFEDEDED"/></patternFill></fill></fills><borders count="1"><border/></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="8"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf><xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/><xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment vertical="top"/></xf><xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment vertical="top"/></xf><xf numFmtId="0" fontId="0" fillId="3" borderId="0" xfId="0" applyFill="1" applyAlignment="1"><alignment vertical="top"/></xf><xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top" horizontal="left" wrapText="1"/></xf></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>
""";

    private static int EstiloDe(Coluna c) => c.Tipo switch { Tipo.Decimal => 4, Tipo.Controle => 5, Tipo.Longo => 6, Tipo.Inteiro => 7, _ => 3 };

    /// <summary>
    /// Vagas que a coluna da unidade pode levar: a do bloco dela ou, sem bloco, a da obra — a mesma regra da carga. A vaga que é
    /// de outro bloco fica só na aba Vagas: na coluna, a volta da planilha criaria outra com o mesmo número.
    /// </summary>
    private static string VagasDa(Linha u, IReadOnlyList<Linha> vagas)
    {
        var id = u.Int("ID_UNIDADE");
        var bloco = u.Int("ID_BLOCO");
        var numeros = new List<string>();
        foreach (var v in vagas.Where(v => v.Int("ID_UNIDADE") == id))
        {
            var numero = v.Texto("NUMERO");
            if (v.Int("ID_BLOCO") == bloco || (v.Int("ID_BLOCO") is null && !vagas.Any(o => o.Int("ID_BLOCO") == bloco && o.Texto("NUMERO") == numero)))
                numeros.Add(numero);
        }
        return string.Join(", ", numeros);
    }

    private static string Folha(string titulo, string nota, Coluna[] colunas, List<object?[]> linhas, int colunasFixas)
    {
        var sb = new StringBuilder($"""<worksheet xmlns="{Principal}"><sheetPr><pageSetUpPr fitToPage="1"/></sheetPr><sheetViews><sheetView workbookViewId="0"><pane xSplit="{colunasFixas}" ySplit="4" topLeftCell="{Letra(colunasFixas)}5" activePane="bottomRight" state="frozen"/></sheetView></sheetViews><cols>""");
        for (var c = 0; c < colunas.Length; c++)
            sb.Append($"""<col min="{c + 1}" max="{c + 1}" width="{colunas[c].Largura.ToString(CultureInfo.InvariantCulture)}" style="{EstiloDe(colunas[c])}" customWidth="1"/>""");
        sb.Append("</cols><sheetData>");
        sb.Append("""<row r="1">""").Append(Celula(0, 1, titulo, 2)).Append("</row>");
        sb.Append("""<row r="2">""").Append(Celula(0, 2, nota, 0)).Append("</row>");
        sb.Append("""<row r="4" ht="48" customHeight="1">""");
        for (var c = 0; c < colunas.Length; c++) sb.Append(Celula(c, 4, colunas[c].Titulo, 1));
        sb.Append("</row>");
        for (var i = 0; i < linhas.Count; i++)
        {
            sb.Append($"""<row r="{i + 5}">""");
            for (var c = 0; c < colunas.Length; c++) sb.Append(Celula(c, i + 5, linhas[i][c], EstiloDe(colunas[c])));
            sb.Append("</row>");
        }
        sb.Append("</sheetData>");
        var comLista = colunas.Select((c, i) => (c.Opcoes, i)).Where(x => x.Opcoes is not null).ToList();
        sb.Append($"""<dataValidations count="{comLista.Count}">""");
        foreach (var (opcoes, i) in comLista)
            sb.Append($"""<dataValidation type="list" allowBlank="1" showErrorMessage="1" errorTitle="Escolha na lista" error="Use uma das opções da lista." sqref="{Letra(i)}5:{Letra(i)}{UltimaLinhaComLista}"><formula1>"{string.Join(",", opcoes!)}"</formula1></dataValidation>""");
        sb.Append("""</dataValidations><pageMargins left="0.4" right="0.4" top="0.5" bottom="0.5" header="0.3" footer="0.3"/><pageSetup orientation="landscape" paperSize="9" fitToWidth="1" fitToHeight="0"/></worksheet>""");
        return sb.ToString();
    }

    private static string FolhaInstrucoes(string[] textos)
    {
        var sb = new StringBuilder($"""<worksheet xmlns="{Principal}"><cols><col min="1" max="1" width="110" customWidth="1"/></cols><sheetData>""");
        for (var i = 0; i < textos.Length; i++)
            sb.Append($"""<row r="{i + 1}" ht="{(i == 0 ? 24 : 34)}" customHeight="1">""").Append(Celula(0, i + 1, textos[i], i == 0 ? 2 : 7)).Append("</row>");
        return sb.Append("</sheetData></worksheet>").ToString();
    }

    private static string Celula(int c, int r, object? valor, int estilo)
    {
        var onde = Letra(c) + r;
        if (valor is decimal or double or int or long or short or byte)
            return $"""<c r="{onde}" s="{estilo}"><v>{Convert.ToDecimal(valor).ToString("0.######", CultureInfo.InvariantCulture)}</v></c>""";
        var texto = Convert.ToString(valor, CultureInfo.InvariantCulture) ?? "";
        if (texto.Length == 0) return "";
        texto = new string(texto.Replace("\r\n", "\n").Where(XmlConvert.IsXmlChar).ToArray());
        return $"""<c r="{onde}" s="{estilo}" t="inlineStr"><is><t xml:space="preserve">{System.Security.SecurityElement.Escape(texto)}</t></is></c>""";
    }

    private static string Letra(int indice) => indice < 26 ? ((char)('A' + indice)).ToString() : Letra(indice / 26 - 1) + (char)('A' + indice % 26);

    private static void Escrever(ZipArchive zip, string caminho, string conteudo)
    {
        using var w = new StreamWriter(zip.CreateEntry(caminho, CompressionLevel.Optimal).Open(), new UTF8Encoding(false));
        w.Write(conteudo.Trim());
    }

    // -------------------------------------------------------------------- Ler

    private const string Escolha = "Escolha a planilha de unidades, no formato do Excel (.xlsx).";
    private const int MaximoErros = 6;

    public static PlanilhaUnidadesLida Ler(byte[] arquivo)
    {
        static PlanilhaUnidadesLida Recusa(string erro) => new(erro, "", new(), new());
        // D0CF11E0: Excel antigo (.xls) ou .xlsx com senha
        if (arquivo.Length > 8 && arquivo[0] == 0xD0 && arquivo[1] == 0xCF && arquivo[2] == 0x11 && arquivo[3] == 0xE0)
            return Recusa("A planilha está no formato antigo do Excel (.xls) ou tem senha. Salve como \"Pasta de Trabalho do Excel (.xlsx)\", sem senha, e escolha de novo.");
        try
        {
            using var zip = new ZipArchive(new MemoryStream(arquivo), ZipArchiveMode.Read);
            var livro = Abrir(zip, "xl/workbook.xml");
            if (livro is null) return Recusa(Escolha);
            var ligacoes = new Dictionary<string, (string Tipo, string Caminho)>();
            foreach (var l in Filhos(Abrir(zip, "xl/_rels/workbook.xml.rels"), "Relationship"))
            {
                var alvo = (string?)l.Attribute("Target") ?? "";
                ligacoes[(string?)l.Attribute("Id") ?? ""] = ((string?)l.Attribute("Type") ?? "", alvo.StartsWith('/') ? alvo[1..] : "xl/" + alvo);
            }
            string Parte(string fim) => ligacoes.Values.Where(x => x.Tipo.EndsWith(fim, StringComparison.Ordinal)).Select(x => x.Caminho).FirstOrDefault() ?? "";
            var textos = Filhos(Abrir(zip, Parte("/sharedStrings")), "si").Select(TextoRico).ToList();
            var formatos = LerFormatos(Abrir(zip, Parte("/styles")));

            XElement? Aba(string nome)
            {
                var folha = livro.Descendants().FirstOrDefault(e => e.Name.LocalName == "sheet" && Simples((string?)e.Attribute("name") ?? "") == nome);
                var id = folha?.Attributes().FirstOrDefault(a => a.Name.LocalName == "id" && a.Name.NamespaceName.Length > 0)?.Value ?? "";
                return ligacoes.TryGetValue(id, out var x) ? Abrir(zip, x.Caminho) : null;
            }
            var unidades = Aba("unidades");
            var vagas = Aba("vagas");
            if (unidades is null || vagas is null)
                return Recusa("A planilha não tem a aba " + (unidades is null ? "Unidades" : "Vagas") + ". Use a planilha baixada nesta tela (Baixar planilha), sem mudar o nome das abas.");

            var erros = new List<string>();
            var (listaUnidades, obra) = LerAba(unidades, "Unidades", ColunasUnidades, textos, formatos, erros);
            var (listaVagas, _) = LerAba(vagas, "Vagas", ColunasVagas, textos, formatos, erros);
            if (erros.Count > 0)
                return Recusa("Corrija na planilha e escolha de novo:\n" + string.Join("\n", erros.Take(MaximoErros)) + (erros.Count > MaximoErros ? $"\nE mais {erros.Count - MaximoErros}." : ""));
            return new("", obra, listaUnidades, listaVagas);
        }
        catch (Exception e) when (e is InvalidDataException or XmlException or FormatException)
        {
            return Recusa("Não foi possível ler a planilha. " + Escolha);
        }
    }

    private static (List<Dictionary<string, object>> Linhas, string Obra) LerAba(XElement folha, string nome, Coluna[] colunas, List<string> textos, List<(bool Data, bool Percentual)> formatos, List<string> erros)
    {
        var saida = new List<Dictionary<string, object>>();
        var obra = "";
        Dictionary<int, Coluna>? cabecalho = null;
        var numeroLinha = 0;
        foreach (var linha in folha.Descendants().Where(e => e.Name.LocalName == "row"))
        {
            numeroLinha = int.TryParse((string?)linha.Attribute("r"), out var r) ? r : numeroLinha + 1;
            var celulas = new List<(int Coluna, XElement El)>();
            var posicao = -1;
            foreach (var c in Filhos(linha, "c"))
            {
                posicao = Indice((string?)c.Attribute("r")) ?? posicao + 1;
                celulas.Add((posicao, c));
            }

            if (cabecalho is null)
            {
                var titulos = celulas.Select(c => (c.Coluna, Texto: Valor(c.El, textos))).Where(c => c.Texto.Length > 0).ToList();
                if (titulos.All(t => Simples(t.Texto) != "numero"))
                {
                    var m = titulos.Select(t => Regex.Match(t.Texto, "^(.+): unidades$", RegexOptions.IgnoreCase)).FirstOrDefault(x => x.Success);
                    if (m is not null) obra = m.Groups[1].Value.Trim();
                    continue;
                }
                cabecalho = new();
                foreach (var (coluna, texto) in titulos)
                {
                    var achada = colunas.FirstOrDefault(c => c.Chave.Length > 0 && Simples(c.Titulo) == Simples(texto));
                    if (achada is not null && !cabecalho.ContainsValue(achada)) cabecalho[coluna] = achada;
                }
                var faltam = colunas.Where(c => c.Chave.Length > 0 && !cabecalho.ContainsValue(c)).Select(c => c.Titulo).ToList();
                if (faltam.Count == 0) continue;
                erros.Add($"Aba {nome}: não achei as colunas {string.Join(", ", faltam)}. Não mude os títulos.");
                return (saida, obra);
            }

            var dados = new Dictionary<string, object>();
            foreach (var (posicaoColuna, el) in celulas)
            {
                if (!cabecalho.TryGetValue(posicaoColuna, out var coluna)) continue;
                var texto = Valor(el, textos).Trim();
                if (texto.Length == 0) continue;
                var tipo = (string?)el.Attribute("t") ?? "n";
                var problema = tipo == "e" ? "a célula tem um erro de fórmula (" + texto + ")" : "";
                if (tipo == "n" && double.TryParse(texto, NumberStyles.Float, CultureInfo.InvariantCulture, out var n))
                {
                    var formato = int.TryParse((string?)el.Attribute("s"), out var s) && s >= 0 && s < formatos.Count ? formatos[s] : default;
                    if (formato.Percentual && coluna.Chave == "fracaoIdeal") n *= 100;
                    if (Math.Abs(n) < 1e15) texto = Math.Round((decimal)n, 8).ToString("0.########", CultureInfo.InvariantCulture);
                    if (formato.Data) problema = "o Excel transformou em data. Formate a célula como Texto e digite de novo";
                    else if (coluna.Chave is "vagas" or "numero" or "numeroUnidade" && texto.Contains('.'))
                        problema = "o Excel transformou em número com vírgula. Formate a célula como Texto e digite de novo";
                }
                if (problema.Length > 0) erros.Add($"Aba {nome}, linha {numeroLinha}, coluna {coluna.Titulo}: {problema}.");
                else dados[coluna.Chave] = texto;
            }
            if (dados.Count == 0) continue;
            dados["linha"] = numeroLinha;
            saida.Add(dados);
        }
        if (cabecalho is null) erros.Add($"Aba {nome}: não achei a linha dos títulos das colunas.");
        return (saida, obra);
    }

    /// <summary>Texto da célula como está no arquivo; número continua com ponto.</summary>
    private static string Valor(XElement c, List<string> textos)
    {
        var tipo = (string?)c.Attribute("t") ?? "n";
        if (tipo == "inlineStr") return TextoRico(Filhos(c, "is").FirstOrDefault());
        var v = Filhos(c, "v").FirstOrDefault()?.Value ?? "";
        return tipo switch
        {
            "s" => int.TryParse(v, out var i) && i >= 0 && i < textos.Count ? textos[i] : "",
            "b" => v == "1" ? "Sim" : "Não",
            _ => v
        };
    }

    /// <summary>Junta os pedaços do texto (a célula pode ter parte em negrito); a leitura fonética (rPh) fica de fora.</summary>
    private static string TextoRico(XElement? e) => e is null ? "" : string.Concat(e.Descendants().Where(t => t.Name.LocalName == "t" && t.Parent!.Name.LocalName != "rPh").Select(t => t.Value));

    /// <summary>Por estilo de célula: o formato é de data? É de porcentagem?</summary>
    private static List<(bool Data, bool Percentual)> LerFormatos(XElement? estilos)
    {
        if (estilos is null) return new();
        var proprios = estilos.Descendants().Where(e => e.Name.LocalName == "numFmt")
            .GroupBy(e => (string?)e.Attribute("numFmtId") ?? "").ToDictionary(g => g.Key, g => (string?)g.First().Attribute("formatCode") ?? "");
        var usos = estilos.Elements().FirstOrDefault(e => e.Name.LocalName == "cellXfs");
        return Filhos(usos, "xf").Select(x =>
        {
            var id = (string?)x.Attribute("numFmtId") ?? "0";
            if (proprios.TryGetValue(id, out var codigo))
            {
                var limpo = Regex.Replace(codigo, "\"[^\"]*\"|\\[[^\\]]*\\]|\\\\.|_.|\\*.", "").Replace("General", "", StringComparison.OrdinalIgnoreCase);
                return (Regex.IsMatch(limpo, "[dmyhs]", RegexOptions.IgnoreCase), limpo.Contains('%'));
            }
            var n = int.TryParse(id, out var k) ? k : 0;
            return (n is (>= 14 and <= 22) or (>= 27 and <= 36) or (>= 45 and <= 47) or (>= 50 and <= 58), n is 9 or 10);
        }).ToList();
    }

    private static IEnumerable<XElement> Filhos(XElement? pai, string nome) => pai?.Elements().Where(e => e.Name.LocalName == nome) ?? Enumerable.Empty<XElement>();

    private static XElement? Abrir(ZipArchive zip, string caminho)
    {
        var entrada = caminho.Length == 0 ? null : zip.GetEntry(caminho);
        if (entrada is null) return null;
        using var origem = entrada.Open();
        // sem DTD e com teto: arquivo montado para travar o servidor não passa
        using var leitor = XmlReader.Create(origem, new XmlReaderSettings { DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null, MaxCharactersInDocument = 40_000_000 });
        return XDocument.Load(leitor).Root;
    }

    /// <summary>"AB12" → 27; sem referência → null.</summary>
    private static int? Indice(string? referencia)
    {
        var n = 0;
        foreach (var ch in referencia ?? "")
        {
            if (ch is < 'A' or > 'Z') break;
            n = n * 26 + (ch - 'A' + 1);
        }
        return n == 0 ? null : n - 1;
    }

    /// <summary>Para comparar títulos e nomes: sem acento, minúsculas e um espaço só.</summary>
    public static string Simples(string texto)
    {
        var junto = string.Join(' ', texto.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)).ToLowerInvariant().Normalize(NormalizationForm.FormD);
        return new string(junto.Where(ch => CharUnicodeInfo.GetUnicodeCategory(ch) != UnicodeCategory.NonSpacingMark).ToArray());
    }
}
