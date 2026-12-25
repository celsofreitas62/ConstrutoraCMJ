// =============================================================================
//  SistemaCMJ.Api - Infra/RenegociacaoPdf.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 24/12/2026 (P40c; desenho aprovado pelo Celso em 24/12/2026)
//  Descrição : Demonstrativo da renegociação (A4 em pé, PDFsharp/MigraDoc), para
//              o cliente conferir e assinar. Os dados vêm da
//              FIN.FIN_Renegociacao_Listar; aqui só o desenho:
//                - logomarca, número, empresa, cliente e o total em destaque;
//                - parcelas que saem, a conta (em aberto + multa + juros) e as
//                  parcelas novas, com os valores do dia do acordo;
//                - correção (só sobre o principal), lugar e data e as linhas de
//                  assinatura da empresa e do cliente.
//              O motivo da multa/juros mudados é interno: não sai aqui.
//              Marca d'água TESTE no ambiente de teste.
// =============================================================================
using System.Globalization;
using MigraDoc.DocumentObjectModel;
using MigraDoc.DocumentObjectModel.Tables;

namespace SistemaCMJ.Api.Infra;

/// <summary>Parcela antiga (item de ORIGENS).</summary>
public sealed record RenegociacaoOrigem(int Numero, int Qtd, string? Tipo, DateTime Vencimento, decimal Saldo, int Dias, string? Historico);

/// <summary>Parcela nova, com os valores do dia do acordo (item de PARCELAS).</summary>
public sealed record RenegociacaoParcela(int Numero, int Qtd, DateTime Vencimento, decimal Principal, decimal Encargos, decimal ValorInicial, bool Reajusta);

public sealed record RenegociacaoDados(int Numero, DateTime Data, DateTime Calculo, decimal Saldo, decimal Multa, decimal Juros, decimal Total, string Cliente, string ClienteDoc,
                                       string Empresa, string EmpresaCnpj, string Cidade, string Centro, string Indice,
                                       IReadOnlyList<RenegociacaoOrigem> Origens, IReadOnlyList<RenegociacaoParcela> Parcelas);

public static class RenegociacaoPdf
{
    private static readonly CultureInfo Br = CultureInfo.GetCultureInfo("pt-BR");
    private const double Util = 17.0; // cm (A4 com margens de 2 cm)
    private static readonly Color CinzaTexto = new(0x55, 0x55, 0x55);
    private static readonly Color CinzaCab = new(0xE9, 0xE9, 0xE9);

    private static string Moeda(decimal v) => v.ToString("#,##0.00", Br);
    private static string Data(DateTime d) => d.ToString("dd/MM/yyyy", Br);

    /// <summary>CNPJ ou CPF com pontos; outro tamanho sai como está.</summary>
    public static string Documento(string? doc)
    {
        var d = (doc ?? "").Trim();
        return d.Length switch
        {
            14 => "CNPJ " + d[..2] + "." + d[2..5] + "." + d[5..8] + "/" + d[8..12] + "-" + d[12..],
            11 => "CPF " + d[..3] + "." + d[3..6] + "." + d[6..9] + "-" + d[9..],
            _ => d
        };
    }

    public static byte[] Gerar(RenegociacaoDados r, SaidaIdentidade id)
    {
        var principal = RelatorioSaida.Cor(id.CorPrincipal, new Color(0xD4, 0x34, 0x14));
        var doc = new Document();
        doc.Info.Title = "Demonstrativo da renegociação nº " + r.Numero;
        doc.Info.Author = r.Empresa;
        doc.Info.Subject = "Demonstrativo de renegociação";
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

        // ---- cabeçalho (toda página)
        var cab = secao.Headers.Primary;
        if (id.Teste) RelatorioSaida.MarcaTeste(cab);
        var tc = cab.AddTable();
        tc.Borders.Width = 0;
        tc.AddColumn(Unit.FromCentimeter(6.0));
        tc.AddColumn(Unit.FromCentimeter(Util - 6.0));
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
        var pt = rc.Cells[1].AddParagraph((id.Teste ? "[TESTE] " : "") + "RENEGOCIAÇÃO");
        pt.Format.Alignment = ParagraphAlignment.Right;
        pt.Format.Font.Size = 17;
        pt.Format.Font.Bold = true;
        pt.Format.Font.Color = principal;
        var pn = rc.Cells[1].AddParagraph("Demonstrativo nº " + r.Numero + ", de " + Data(r.Data));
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
        rr.Borders.Top.Color = CinzaCab;
        rr.Format.Font.Size = 7;
        rr.Format.Font.Color = CinzaTexto;
        rr.Cells[0].AddParagraph(r.Empresa + (r.EmpresaCnpj != "" ? " - " + Documento(r.EmpresaCnpj) : "") + "  |  Renegociação nº " + r.Numero);
        var pp = rr.Cells[1].AddParagraph();
        pp.Format.Alignment = ParagraphAlignment.Right;
        pp.AddText("Página ");
        pp.AddPageField();
        pp.AddText(" de ");
        pp.AddNumPagesField();

        // ---- partes e total em destaque
        var te = secao.AddTable();
        te.Borders.Width = 0;
        te.AddColumn(Unit.FromCentimeter(Util - 5.2));
        te.AddColumn(Unit.FromCentimeter(5.2));
        var re = te.AddRow();
        re.VerticalAlignment = VerticalAlignment.Center;
        void Parte(string rotulo, string texto)
        {
            if (texto == "") return;
            var p = re.Cells[0].AddParagraph();
            p.Format.SpaceAfter = Unit.FromPoint(3);
            p.AddFormattedText(rotulo + ": ", TextFormat.Bold);
            p.AddText(texto);
        }
        static string ComDoc(string nome, string doc) => nome + (Documento(doc) is { Length: > 0 } d ? ", " + d : "");
        Parte("Empresa", ComDoc(r.Empresa, r.EmpresaCnpj));
        Parte("Cliente", ComDoc(r.Cliente, r.ClienteDoc));
        Parte("Referente a", r.Centro);
        var cv = re.Cells[1];
        cv.Shading.Color = CinzaCab;
        cv.Borders.Width = Unit.FromPoint(0.75);
        cv.Borders.Color = principal;
        var pr = cv.AddParagraph("Total do acordo");
        pr.Format.Alignment = ParagraphAlignment.Center;
        pr.Format.Font.Size = 9;
        pr.Format.SpaceBefore = Unit.FromPoint(5);
        var pv = cv.AddParagraph("R$ " + Moeda(r.Total));
        pv.Format.Alignment = ParagraphAlignment.Center;
        pv.Format.Font.Size = 15;
        pv.Format.Font.Bold = true;
        pv.Format.SpaceAfter = Unit.FromPoint(5);

        // ---- o que sai
        Titulo(secao, r.Origens.Count == 1 ? "Parcela renegociada" : "Parcelas renegociadas", principal);
        Tabela(secao, principal, r.Origens, r.Origens.Count > 1 ? "Total (" + r.Origens.Count + " parcelas)" : "", new (string, double, ParagraphAlignment, Func<RenegociacaoOrigem, string>, decimal?)[]
        {
            ("Parcela", 3.4, ParagraphAlignment.Left, o => ((o.Tipo ?? "").Trim() + " " + o.Numero + "/" + o.Qtd).Trim(), null),
            ("Histórico", 5.7, ParagraphAlignment.Left, o => (o.Historico ?? "").Trim(), null),
            ("Vencimento", 2.4, ParagraphAlignment.Center, o => Data(o.Vencimento), null),
            ("Dias de atraso", 2.9, ParagraphAlignment.Center, o => o.Dias > 0 ? o.Dias.ToString(Br) : "-", null),
            ("Em aberto", 2.6, ParagraphAlignment.Right, o => Moeda(o.Saldo), r.Origens.Sum(o => o.Saldo))
        });

        // ---- a conta
        Titulo(secao, "Conta do acordo", principal);
        var ts = secao.AddTable();
        ts.Borders.Width = Unit.FromPoint(0.5);
        ts.Borders.Color = CinzaCab;
        ts.AddColumn(Unit.FromCentimeter(Util - 3.6));
        ts.AddColumn(Unit.FromCentimeter(3.6)).Format.Alignment = ParagraphAlignment.Right;
        void Soma(string texto, decimal valor, bool forte = false)
        {
            var row = ts.AddRow();
            row.TopPadding = row.BottomPadding = Unit.FromPoint(2.5);
            row.Format.Font.Bold = forte;
            row.Cells[0].AddParagraph(texto);
            row.Cells[1].AddParagraph(Moeda(valor));
        }
        Soma("Valor em aberto", r.Saldo);
        Soma("Multa pelo atraso", r.Multa);
        Soma("Juros do atraso, até " + Data(r.Calculo), r.Juros);
        Soma("Total do acordo", r.Total, true);

        // ---- o que entra
        Titulo(secao, r.Parcelas.Count == 1 ? "Parcela nova" : "Parcelas novas", principal);
        Tabela(secao, principal, r.Parcelas, r.Parcelas.Count > 1 ? "Total" : "", new (string, double, ParagraphAlignment, Func<RenegociacaoParcela, string>, decimal?)[]
        {
            ("Parcela", 3.0, ParagraphAlignment.Left, n => n.Numero + "/" + n.Qtd, null),
            ("Vencimento", 3.5, ParagraphAlignment.Center, n => Data(n.Vencimento), null),
            ("Principal", 3.5, ParagraphAlignment.Right, n => Moeda(n.Principal), r.Parcelas.Sum(n => n.Principal)),
            ("Multa e juros", 3.5, ParagraphAlignment.Right, n => Moeda(n.Encargos), r.Parcelas.Sum(n => n.Encargos)),
            ("Valor", 3.5, ParagraphAlignment.Right, n => Moeda(n.ValorInicial), r.Parcelas.Sum(n => n.ValorInicial))
        });

        var notas = new List<string>();
        if (r.Parcelas.Any(n => n.Reajusta))
            notas.Add("A correção do contrato" + (r.Indice != "" ? " (" + r.Indice + ")" : "") + " continua, só sobre o principal: os valores acima são os da data do acordo. A multa e os juros já incluídos não mudam.");
        notas.Add("Parcela nova paga depois do vencimento tem multa e juros sobre o valor inteiro dela.");
        foreach (var nota in notas)
        {
            var ps = secao.AddParagraph(nota);
            ps.Format.SpaceBefore = Unit.FromPoint(8);
            ps.Format.Font.Size = 9;
            ps.Format.Font.Color = CinzaTexto;
        }

        // ---- lugar, data e assinaturas (juntos na mesma página)
        var ta = secao.AddTable();
        ta.Borders.Width = 0;
        ta.AddColumn(Unit.FromCentimeter(8));
        ta.AddColumn(Unit.FromCentimeter(1));
        ta.AddColumn(Unit.FromCentimeter(8));
        var rl = ta.AddRow();
        rl.KeepWith = 2;
        rl.Cells[0].MergeRight = 2;
        var pd = rl.Cells[0].AddParagraph((r.Cidade != "" ? r.Cidade + ", " : "") + r.Data.ToString("d 'de' MMMM 'de' yyyy", Br) + ".");
        pd.Format.Alignment = ParagraphAlignment.Right;
        pd.Format.SpaceBefore = Unit.FromPoint(20);
        // espaço para assinar numa linha própria: debaixo da célula mesclada, os dois traços sairiam emendados
        var re2 = ta.AddRow();
        re2.HeightRule = RowHeightRule.Exactly;
        re2.Height = Unit.FromCentimeter(1.8);
        var ra = ta.AddRow();
        ra.Format.Alignment = ParagraphAlignment.Center;
        foreach (var (coluna, nome, documento) in new[] { (0, r.Empresa, r.EmpresaCnpj), (2, r.Cliente, r.ClienteDoc) })
        {
            ra.Cells[coluna].Borders.Top.Width = Unit.FromPoint(0.75);
            var pa = ra.Cells[coluna].AddParagraph(nome);
            pa.Format.Font.Bold = true;
            pa.Format.SpaceBefore = Unit.FromPoint(3);
            if (Documento(documento) is { Length: > 0 } d) ra.Cells[coluna].AddParagraph(d).Format.Font.Size = 9;
        }
        return RelatorioSaida.Render(doc);
    }

    private static void Titulo(Section secao, string texto, Color cor)
    {
        var p = secao.AddParagraph(texto);
        p.Format.SpaceBefore = Unit.FromPoint(16);
        p.Format.SpaceAfter = Unit.FromPoint(5);
        p.Format.Font.Size = 11;
        p.Format.Font.Bold = true;
        p.Format.Font.Color = cor;
        p.Format.KeepWithNext = true;
    }

    private static void Tabela<T>(Section secao, Color cor, IReadOnlyList<T> itens, string rotuloTotal,
                                  (string Titulo, double Largura, ParagraphAlignment Lado, Func<T, string> Texto, decimal? Total)[] colunas)
    {
        var t = secao.AddTable();
        t.Borders.Width = Unit.FromPoint(0.5);
        t.Borders.Color = CinzaCab;
        t.Format.Font.Size = 9;
        foreach (var c in colunas) t.AddColumn(Unit.FromCentimeter(c.Largura)).Format.Alignment = c.Lado;
        var rcab = t.AddRow();
        rcab.HeadingFormat = true;
        rcab.Shading.Color = CinzaCab;
        rcab.Format.Font.Bold = true;
        rcab.TopPadding = rcab.BottomPadding = Unit.FromPoint(3);
        for (var i = 0; i < colunas.Length; i++) rcab.Cells[i].AddParagraph(colunas[i].Titulo);
        foreach (var item in itens)
        {
            var row = t.AddRow();
            row.VerticalAlignment = VerticalAlignment.Center;
            row.TopPadding = row.BottomPadding = Unit.FromPoint(2.5);
            for (var i = 0; i < colunas.Length; i++) row.Cells[i].AddParagraph(colunas[i].Texto(item));
        }
        if (rotuloTotal == "") return; // uma parcela só: o total seria a própria linha
        t.Rows[t.Rows.Count - 1].KeepWith = 1; // o total nunca fica sozinho na página seguinte
        var rt = t.AddRow();
        rt.Format.Font.Bold = true;
        rt.TopPadding = rt.BottomPadding = Unit.FromPoint(3);
        rt.Borders.Top.Width = Unit.FromPoint(1);
        rt.Borders.Top.Color = cor;
        rt.Cells[0].AddParagraph(rotuloTotal);
        for (var i = 0; i < colunas.Length; i++)
            if (colunas[i].Total is { } total) rt.Cells[i].AddParagraph(Moeda(total));
    }
}
