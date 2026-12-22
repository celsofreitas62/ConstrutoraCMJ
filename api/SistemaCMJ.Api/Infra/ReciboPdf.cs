// =============================================================================
//  SistemaCMJ.Api - Infra/ReciboPdf.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 22/12/2026 (P29b; desenho aprovado pelo Celso em 22/12/2026)
//  Descrição : Desenho do recibo de recebimento (A4 em pé, PDFsharp/MigraDoc).
//              Um layout só para imprimir, baixar e enviar por e-mail.
//              Os dados vêm prontos da FIN.FIN_Recibo_Emitir (cópia do dia da
//              emissão: a 2ª via sai igual); aqui só o desenho:
//                - logomarca, empresa que recebeu (razão social, CNPJ,
//                  endereço), número, "2ª via" e o valor em destaque;
//                - "Recebemos de ... a importância de ...", por extenso, data e
//                  forma do pagamento;
//                - tabela das parcelas; juros/multa, desconto e retenção só
//                  aparecem quando alguma linha tem;
//                - aviso do cheque não compensado, ressalva, lugar e data e a
//                  linha para assinar à mão com o nome da empresa.
//              Forma OUTRA (baixas que vieram do Access) não é escrita.
//              Marca d'água TESTE no ambiente de teste. Rodapé sem detalhe
//              técnico: o documento vai para o cliente (PADRAO_RELATORIOS).
// =============================================================================
using System.Globalization;
using MigraDoc.DocumentObjectModel;
using MigraDoc.DocumentObjectModel.Tables;

namespace SistemaCMJ.Api.Infra;

/// <summary>Uma parcela recebida (item do JSON da FIN_Recibo_Emitir).</summary>
public sealed record ReciboItem(int Parcela, int QtdParcelas, DateTime Vencimento, string? Documento, string? Referente, decimal Principal,
                                decimal Acrescimo, decimal Desconto, decimal Retencao, decimal Recebido, bool Parcial);

/// <summary>Dados do recibo, como a FIN_Recibo_Emitir devolve (CNPJ e CPF já com pontos).</summary>
public sealed record ReciboDados(string Numero, int Via, DateTime Emissao, DateTime Pagamento, string Forma, decimal Valor, string Extenso,
                                 string EmpresaNome, string EmpresaCnpj, string EmpresaEndereco, string Cidade, string PessoaNome, string PessoaDoc,
                                 string Ressalva, string Assinante, string ChequeTexto, IReadOnlyList<ReciboItem> Itens);

public static class ReciboPdf
{
    private static readonly CultureInfo Br = CultureInfo.GetCultureInfo("pt-BR");
    private const double Util = 17.0; // cm (A4 com margens de 2 cm)

    /// <summary>Como o pagamento foi feito, dentro da frase; OUTRA ou forma desconhecida não aparece.</summary>
    public static string TextoForma(string? forma) => (forma ?? "").Trim().ToUpperInvariant() switch
    {
        "PIX" => "por PIX",
        "BOLETO" => "por boleto bancário",
        "TED" => "por TED",
        "DOC" => "por DOC",
        "DEBITO" => "por débito em conta",
        "DINHEIRO" => "em dinheiro",
        "CHEQUE" => "em cheque",
        "PERMUTA" => "por permuta",
        "CARTAO" => "por cartão",
        _ => ""
    };

    /// <summary>"CNPJ 11.222.333/0001-81" ou "CPF 529.982.247-25"; vazio sem o documento.</summary>
    public static string TextoDocumento(string? doc)
    {
        var d = (doc ?? "").Trim();
        return d == "" ? "" : (d.Length > 14 ? "CNPJ " : "CPF ") + d;
    }

    private static string TextoParcela(ReciboItem i) =>
        (i.QtdParcelas > 1 ? i.Parcela + "/" + i.QtdParcelas : "Única") + (i.Parcial ? " (parcial)" : "");

    private static string TextoReferente(ReciboItem i) =>
        string.Join(" - ", new[] { (i.Referente ?? "").Trim(), string.IsNullOrWhiteSpace(i.Documento) ? "" : "documento " + i.Documento.Trim() }.Where(x => x != ""));

    private static string Moeda(decimal v) => v.ToString("#,##0.00", Br);

    public static byte[] Gerar(ReciboDados r, SaidaIdentidade id)
    {
        var principal = RelatorioSaida.Cor(id.CorPrincipal, new Color(0xD4, 0x34, 0x14));
        var cinzaTexto = new Color(0x55, 0x55, 0x55);
        var cinzaCab = new Color(0xE9, 0xE9, 0xE9);

        var doc = new Document();
        doc.Info.Title = "Recibo nº " + r.Numero;
        doc.Info.Author = r.EmpresaNome;
        doc.Info.Subject = "Recibo de recebimento";
        var normal = doc.Styles[StyleNames.Normal]!;
        normal.Font.Name = "Arial";
        normal.Font.Size = 10;

        var secao = doc.AddSection();
        secao.PageSetup = doc.DefaultPageSetup.Clone();
        secao.PageSetup.PageWidth = Unit.FromCentimeter(21.0);
        secao.PageSetup.PageHeight = Unit.FromCentimeter(29.7);
        secao.PageSetup.LeftMargin = Unit.FromCentimeter(2.0);
        secao.PageSetup.RightMargin = Unit.FromCentimeter(2.0);
        secao.PageSetup.TopMargin = Unit.FromCentimeter(3.2);
        secao.PageSetup.BottomMargin = Unit.FromCentimeter(1.9);
        secao.PageSetup.HeaderDistance = Unit.FromCentimeter(1.0);
        secao.PageSetup.FooterDistance = Unit.FromCentimeter(0.8);

        // ---- cabeçalho (toda página): logomarca, título, número e via
        var cab = secao.Headers.Primary;
        if (id.Teste) RelatorioSaida.MarcaTeste(cab);
        var tc = cab.AddTable();
        tc.Borders.Width = 0;
        tc.AddColumn(Unit.FromCentimeter(8.0));
        tc.AddColumn(Unit.FromCentimeter(Util - 8.0));
        var rc = tc.AddRow();
        rc.VerticalAlignment = VerticalAlignment.Center;
        rc.Borders.Bottom.Width = Unit.FromPoint(1.5);
        rc.Borders.Bottom.Color = principal;
        rc.BottomPadding = Unit.FromPoint(5);
        if (id.Logo is not null)
        {
            var img = rc.Cells[0].AddParagraph().AddImage(id.Logo);
            img.Height = Unit.FromCentimeter(1.3);
            img.LockAspectRatio = true;
        }
        var pt = rc.Cells[1].AddParagraph((id.Teste ? "[TESTE] " : "") + "RECIBO");
        pt.Format.Alignment = ParagraphAlignment.Right;
        pt.Format.Font.Size = 17;
        pt.Format.Font.Bold = true;
        pt.Format.Font.Color = principal;
        var pn = rc.Cells[1].AddParagraph("Nº " + r.Numero + (r.Via > 1 ? "  -  " + r.Via + "ª via" : ""));
        pn.Format.Alignment = ParagraphAlignment.Right;
        pn.Format.Font.Size = 11;
        pn.Format.Font.Bold = true;

        // ---- rodapé (toda página)
        var tr = secao.Footers.Primary.AddTable();
        tr.Borders.Width = 0;
        tr.AddColumn(Unit.FromCentimeter(Util - 3));
        tr.AddColumn(Unit.FromCentimeter(3));
        var rr = tr.AddRow();
        rr.Borders.Top.Width = Unit.FromPoint(0.5);
        rr.Borders.Top.Color = cinzaCab;
        rr.Format.Font.Size = 7;
        rr.Format.Font.Color = cinzaTexto;
        rr.Cells[0].AddParagraph(r.EmpresaNome + (r.EmpresaCnpj != "" ? " - CNPJ " + r.EmpresaCnpj : "") + "  |  Recibo nº " + r.Numero);
        var pp = rr.Cells[1].AddParagraph();
        pp.Format.Alignment = ParagraphAlignment.Right;
        pp.AddText("Página ");
        pp.AddPageField();
        pp.AddText(" de ");
        pp.AddNumPagesField();

        // ---- empresa que recebeu e valor em destaque
        var te = secao.AddTable();
        te.Borders.Width = 0;
        te.AddColumn(Unit.FromCentimeter(Util - 5.2));
        te.AddColumn(Unit.FromCentimeter(5.2));
        var re = te.AddRow();
        re.VerticalAlignment = VerticalAlignment.Center;
        var en = re.Cells[0].AddParagraph(r.EmpresaNome);
        en.Format.Font.Bold = true;
        en.Format.Font.Size = 11;
        foreach (var texto in new[] { r.EmpresaCnpj == "" ? "" : "CNPJ " + r.EmpresaCnpj, r.EmpresaEndereco, r.Cidade }.Where(x => x != ""))
        {
            var pl = re.Cells[0].AddParagraph(texto);
            pl.Format.Font.Size = 9;
            pl.Format.Font.Color = cinzaTexto;
        }
        var cv = re.Cells[1];
        cv.Shading.Color = cinzaCab;
        cv.Borders.Width = Unit.FromPoint(0.75);
        cv.Borders.Color = principal;
        var pv = cv.AddParagraph("R$ " + Moeda(r.Valor));
        pv.Format.Alignment = ParagraphAlignment.Center;
        pv.Format.Font.Size = 15;
        pv.Format.Font.Bold = true;
        pv.Format.SpaceBefore = Unit.FromPoint(6);
        pv.Format.SpaceAfter = Unit.FromPoint(6);

        // ---- texto
        var p = secao.AddParagraph();
        p.Format.SpaceBefore = Unit.FromPoint(20);
        p.Format.SpaceAfter = Unit.FromPoint(12);
        p.Format.Font.Size = 11;
        p.Format.Alignment = ParagraphAlignment.Justify;
        p.Format.LineSpacingRule = LineSpacingRule.Multiple;
        p.Format.LineSpacing = 1.35;
        p.AddText("Recebemos de ");
        p.AddFormattedText(r.PessoaNome, TextFormat.Bold);
        var documento = TextoDocumento(r.PessoaDoc);
        if (documento != "") p.AddText(", " + documento);
        p.AddText(", a importância de ");
        p.AddFormattedText("R$ " + Moeda(r.Valor), TextFormat.Bold);
        if (r.Extenso != "") p.AddText(" (" + r.Extenso + ")");
        p.AddText(", paga em " + r.Pagamento.ToString("dd/MM/yyyy"));
        var forma = TextoForma(r.Forma);
        if (forma != "") p.AddText(" " + forma);
        p.AddText(r.Itens.Count == 1 ? ", referente à parcela abaixo:" : ", referente às parcelas abaixo:");

        Tabela(secao, r, principal, cinzaTexto, cinzaCab);

        if (r.ChequeTexto != "")
        {
            var pc = secao.AddParagraph(r.ChequeTexto);
            pc.Format.SpaceBefore = Unit.FromPoint(12);
            pc.Format.Font.Bold = true;
            pc.Format.Borders.Width = Unit.FromPoint(0.75);
            pc.Format.Borders.Color = cinzaTexto;
            pc.Format.Borders.Distance = Unit.FromPoint(5);
            pc.Format.LeftIndent = Unit.FromPoint(6);
            pc.Format.RightIndent = Unit.FromPoint(6);
        }
        if (r.Ressalva != "")
        {
            var ps = secao.AddParagraph(r.Ressalva);
            ps.Format.SpaceBefore = Unit.FromPoint(12);
            ps.Format.Font.Size = 9;
            ps.Format.Font.Color = cinzaTexto;
        }

        // ---- lugar, data e assinatura (juntos na mesma página)
        var ta = secao.AddTable();
        ta.Borders.Width = 0;
        ta.AddColumn(Unit.FromCentimeter((Util - 11) / 2));
        ta.AddColumn(Unit.FromCentimeter(11));
        ta.AddColumn(Unit.FromCentimeter((Util - 11) / 2));
        var rl = ta.AddRow();
        rl.KeepWith = 1;
        rl.Cells[0].MergeRight = 2;
        var pd = rl.Cells[0].AddParagraph((r.Cidade != "" ? r.Cidade + ", " : "") + r.Emissao.ToString("d 'de' MMMM 'de' yyyy", Br) + ".");
        pd.Format.Alignment = ParagraphAlignment.Right;
        pd.Format.SpaceBefore = Unit.FromPoint(24);
        pd.Format.SpaceAfter = Unit.FromCentimeter(1.8); // espaço para assinar
        var ra = ta.AddRow();
        ra.Cells[1].Borders.Top.Width = Unit.FromPoint(0.75);
        ra.Format.Alignment = ParagraphAlignment.Center;
        var pa = ra.Cells[1].AddParagraph(r.EmpresaNome);
        pa.Format.Font.Bold = true;
        pa.Format.SpaceBefore = Unit.FromPoint(3);
        if (r.EmpresaCnpj != "") ra.Cells[1].AddParagraph("CNPJ " + r.EmpresaCnpj).Format.Font.Size = 9;
        if (r.Assinante != "") ra.Cells[1].AddParagraph(r.Assinante).Format.Font.Size = 9;

        return RelatorioSaida.Render(doc);
    }

    private static void Tabela(Section secao, ReciboDados r, Color principal, Color cinzaTexto, Color cinzaCab)
    {
        // sem acréscimo, desconto e retenção, a coluna Valor repetiria a Recebido
        var valores = new List<(string Titulo, Func<ReciboItem, decimal> Valor)>
        {
            ("Valor", i => i.Principal), ("Juros/multa", i => i.Acrescimo), ("Desconto", i => i.Desconto), ("Retenção", i => i.Retencao)
        }.Where(v => v.Titulo == "Valor" ? r.Itens.Any(i => i.Principal != i.Recebido || i.Acrescimo != 0 || i.Desconto != 0 || i.Retencao != 0)
                                         : r.Itens.Any(i => v.Valor(i) != 0)).ToList();
        valores.Add(("Recebido", i => i.Recebido));
        var estreita = valores.Count > 3; // muitas colunas de valor: letra menor, para sobrar espaço ao "Referente a"

        // título, largura (cm; 0 = o que sobrar), alinhamento, texto da linha e total
        var colunas = new List<(string Titulo, double Largura, ParagraphAlignment Lado, Func<ReciboItem, string> Texto, decimal? Total)>
        {
            ("Parcela", estreita ? 1.5 : r.Itens.Any(i => i.Parcial) ? 2.3 : 1.7, ParagraphAlignment.Center, TextoParcela, null),
            ("Vencimento", estreita ? 1.85 : 2.1, ParagraphAlignment.Center, i => i.Vencimento.ToString("dd/MM/yyyy"), null),
            ("Referente a", 0, ParagraphAlignment.Left, TextoReferente, null)
        };
        foreach (var (titulo, valor) in valores)
            colunas.Add((titulo, estreita ? 1.85 : 2.2, ParagraphAlignment.Right, i => Moeda(valor(i)), r.Itens.Sum(valor)));

        var t = secao.AddTable();
        t.Borders.Width = Unit.FromPoint(0.5);
        t.Borders.Color = cinzaCab;
        t.Format.Font.Size = estreita ? 7.5 : 8.5;
        var sobra = Util - colunas.Sum(c => c.Largura);
        foreach (var c in colunas)
            t.AddColumn(Unit.FromCentimeter(c.Largura == 0 ? sobra : c.Largura)).Format.Alignment = c.Lado;

        var rcab = t.AddRow();
        rcab.HeadingFormat = true;
        rcab.Shading.Color = cinzaCab;
        rcab.Format.Font.Bold = true;
        rcab.TopPadding = rcab.BottomPadding = Unit.FromPoint(3);
        for (var i = 0; i < colunas.Count; i++) rcab.Cells[i].AddParagraph(colunas[i].Titulo);

        foreach (var item in r.Itens)
        {
            var row = t.AddRow();
            row.VerticalAlignment = VerticalAlignment.Center;
            row.TopPadding = row.BottomPadding = Unit.FromPoint(2.5);
            for (var i = 0; i < colunas.Count; i++) row.Cells[i].AddParagraph(colunas[i].Texto(item));
        }

        // o total nunca fica sozinho na página seguinte
        t.Rows[t.Rows.Count - 1].KeepWith = r.Itens.Count < 2 ? 0 : 1;
        if (r.Itens.Count < 2) return; // uma parcela só: o total seria a própria linha
        var rt = t.AddRow();
        rt.Format.Font.Bold = true;
        rt.TopPadding = rt.BottomPadding = Unit.FromPoint(3);
        rt.Borders.Top.Width = Unit.FromPoint(1);
        rt.Borders.Top.Color = principal;
        rt.Cells[2].AddParagraph("Total (" + r.Itens.Count + " parcelas)");
        for (var i = 0; i < colunas.Count; i++)
            if (colunas[i].Total is { } total) rt.Cells[i].AddParagraph(Moeda(total));
    }
}
