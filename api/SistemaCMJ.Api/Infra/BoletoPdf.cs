// =============================================================================
//  SistemaCMJ.Api - Infra/BoletoPdf.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 22/12/2026 (B2a; desenho aprovado pelo Celso em 22/12/2026)
//  Descrição : Desenho do boleto Sicredi (A4 em pé, um boleto por página, vários
//              num PDF só). Os dados vêm prontos da COBR.COBR_Boleto_Obter
//              (cópia do dia da emissão); aqui só o desenho.
//              B2a: ficha de compensação, na parte de baixo da folha, no modelo e
//              nas medidas do manual CNAB 240 v2.9 do Sicredi (itens 10 a 10.8):
//                - ficha de 21 x 9,8 cm (o manual aceita 17 a 21 x 8 a 10);
//                - código de barras 2 de 5 intercalado com 103 x 13 mm, a 5 mm da
//                  borda esquerda e com o meio a 12 mm do fim da folha;
//                - tudo em texto e traço, nada de imagem (exigência da homologação);
//                - "748-X" em Arial negrito e a frase obrigatória do local de
//                  pagamento, sem acento, como o manual manda.
//              O nome "Sicredi" sai escrito até a cooperativa mandar a logomarca.
//              B2b: recibo do pagador, na parte de cima da folha:
//                - logomarca da empresa, linha digitável, os dados do boleto, a que
//                  se refere, as instruções e o aviso contra golpe (parâmetro nº 199);
//                - QR Code PIX, desenhado em traço (QRCoder só calcula), quando o banco
//                  devolveu o código e o boleto está registrado;
//                - ainda não registrado no banco: tarja "NÃO REGISTRADO, NÃO PAGAR" no
//                  recibo e no lugar do código de barras (via só de conferência);
//                - boleto de homologação: tarja só no recibo; a ficha sai limpa, porque
//                  é ela que o Sicredi confere;
//                - ambiente de teste: TESTE em cinza atrás, longe do código de barras.
//              B6c: segunda via do vencido, o mesmo boleto com o quadro "Valor para pagar em"
//              no recibo (multa, juros e total do dia). A ficha não muda: Mora/Multa e Valor
//              cobrado são do banco.
//              Última defesa: código de barras, linha digitável, valor e vencimento
//              que não batem entre si, ou código PIX estragado (CRC), não viram PDF
//              (InvalidOperationException). Vale também para a soma da segunda via.
//              Desenho em posição exata (PDFsharp), não em fluxo (MigraDoc).
// =============================================================================
using System.Globalization;
using System.Runtime.CompilerServices;
using PdfSharp.Drawing;
using PdfSharp.Pdf;
using QRCoder;

namespace SistemaCMJ.Api.Infra;

/// <summary>
/// Dados de um boleto, como a COBR_Boleto_Obter devolve (CPF e CNPJ já com pontos).
/// Registrado = o banco já aceitou. AvisoGolpe já com o nome e o CNPJ trocados; | muda de linha.
/// </summary>
public sealed record BoletoDados(string NossoNumero, string SeuNumero, DateTime Emissao, DateTime Vencimento, decimal Valor,
                                 decimal MultaPerc, decimal MultaValor, decimal JurosMesPerc, decimal JurosDiaValor,
                                 string Especie, bool Aceite, string Instrucao, string Cooperativa, string Posto, string Beneficiario,
                                 string BeneficiarioNome, string BeneficiarioCnpj, string BeneficiarioEndereco,
                                 string PagadorNome, string PagadorDoc, string PagadorEndereco, string PagadorBairro,
                                 string PagadorCep, string PagadorCidade, string PagadorUf,
                                 string CodigoBarras, string LinhaDigitavel,
                                 string Documento, int Parcela, int QtdParcelas, string Referente, string PixCopiaCola, string AvisoGolpe,
                                 bool Registrado, bool Homologacao, SegundaVia? SegundaVia = null);

/// <summary>Quanto o cliente paga pelo boleto vencido no dia Data (COBR.fn_COBR_Boleto_Segunda_Via).</summary>
public sealed record SegundaVia(DateTime Data, decimal Multa, decimal Juros, decimal Total);

public static class BoletoPdf
{
    private const string LocalPagamento = "PAGAVEL PREFERENCIALMENTE EM CANAIS ELETRONICOS DA SUA INSTITUICAO FINANCEIRA"; // texto do manual, sem acento

    // medidas em milímetros, a partir do canto de cima da folha
    private const double Folha = 297, Esq = 5, Dir = 205, Coluna = 157, Corte = 199;
    private const double BarrasLargura = 103, BarrasAltura = 13, BarrasTopo = Folha - 12 - BarrasAltura / 2;

    private static readonly CultureInfo Br = CultureInfo.GetCultureInfo("pt-BR");
    private static readonly string[] Barras = { "00110", "10001", "01001", "11000", "00101", "10100", "01100", "00011", "10010", "01010" };

    public static byte[] Gerar(IReadOnlyList<BoletoDados> boletos, SaidaIdentidade id)
    {
        if (boletos.Count == 0) throw new InvalidOperationException("Nenhum boleto para desenhar.");
        foreach (var b in boletos) Conferir(b);
        RuntimeHelpers.RunClassConstructor(typeof(RelatorioSaida).TypeHandle); // liga as fontes do Windows antes do primeiro PDF

        var cor = RelatorioSaida.Cor(id.CorPrincipal, new MigraDoc.DocumentObjectModel.Color(0xD4, 0x34, 0x14));
        var principal = XColor.FromArgb((int)cor.R, (int)cor.G, (int)cor.B);
        using var logo = id.Logo is null ? null : XImage.FromFile(id.Logo);

        using var doc = new PdfDocument();
        doc.Info.Title = boletos.Count == 1 ? "Boleto " + boletos[0].NossoNumero : "Boletos (" + boletos.Count + ")";
        doc.Info.Author = boletos[0].BeneficiarioNome;
        doc.Info.Subject = "Boleto de cobrança";
        foreach (var b in boletos)
        {
            var pagina = doc.AddPage();
            pagina.Size = PdfSharp.PageSize.A4;
            using var g = XGraphics.FromPdfPage(pagina);
            if (id.Teste) MarcaTeste(g);
            Recibo(g, b, logo, principal);
            Ficha(g, b);
        }
        using var ms = new MemoryStream();
        doc.Save(ms, false);
        return ms.ToArray();
    }

    /// <summary>Linha digitável com pontos e espaços: 00000.00000 00000.000000 00000.000000 0 00000000000000.</summary>
    public static string TextoLinha(string l) =>
        l[..5] + "." + l[5..10] + " " + l[10..15] + "." + l[15..21] + " " + l[21..26] + "." + l[26..32] + " " + l[32..33] + " " + l[33..];

    /// <summary>Código, linha, valor e vencimento contam a mesma história? Se não, o boleto não é desenhado.</summary>
    public static void Conferir(BoletoDados b)
    {
        var c = b.CodigoBarras;
        var l = b.LinhaDigitavel;
        if (c.Length != 44 || l.Length != 47 || !c.All(char.IsAsciiDigit) || !l.All(char.IsAsciiDigit))
            throw new InvalidOperationException("Boleto " + b.NossoNumero + ": código de barras ou linha digitável com tamanho errado.");
        if (l[..4] != c[..4] || l[4..9] != c[19..24] || l[10..20] != c[24..34] || l[21..31] != c[34..44] || l[32] != c[4] || l[33..] != c[5..19])
            throw new InvalidOperationException("Boleto " + b.NossoNumero + ": a linha digitável não é a do código de barras.");
        if (c[9..19] != ((long)(b.Valor * 100)).ToString("0000000000", CultureInfo.InvariantCulture))
            throw new InvalidOperationException("Boleto " + b.NossoNumero + ": o valor não é o do código de barras.");
        var dias = (b.Vencimento.Date - new DateTime(1997, 10, 7)).Days;
        if (int.Parse(c[5..9], CultureInfo.InvariantCulture) != (dias <= 9999 ? dias : (dias - 1000) % 9000 + 1000))
            throw new InvalidOperationException("Boleto " + b.NossoNumero + ": o vencimento não é o do código de barras.");
        if (b.PixCopiaCola != "" && !PixInteiro(b.PixCopiaCola))
            throw new InvalidOperationException("Boleto " + b.NossoNumero + ": o código PIX que veio do banco está incompleto ou alterado.");
        if (b.SegundaVia is { } s && (!b.Registrado || b.Homologacao || s.Data.Date <= b.Vencimento.Date || s.Multa < 0 || s.Juros < 0 || s.Total != b.Valor + s.Multa + s.Juros))
            throw new InvalidOperationException("Boleto " + b.NossoNumero + ": a conta da segunda via não bate.");
    }

    /// <summary>Código PIX (BR Code): começa com 000201 e termina com o CRC-16 (CCITT, início FFFF) de tudo o que vem antes.</summary>
    public static bool PixInteiro(string pix)
    {
        if (pix.Length < 20 || !pix.All(char.IsAscii) || !pix.StartsWith("000201", StringComparison.Ordinal) || pix[^8..^4] != "6304") return false;
        var crc = 0xFFFF;
        foreach (var c in pix[..^4])
        {
            crc ^= c << 8;
            for (var i = 0; i < 8; i++) crc = ((crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1) & 0xFFFF;
        }
        return string.Equals(crc.ToString("X4", CultureInfo.InvariantCulture), pix[^4..], StringComparison.OrdinalIgnoreCase);
    }

    // ---------------------------------------------------------- recibo do pagador

    private static void Recibo(XGraphics g, BoletoDados b, XImage? logo, XColor principal)
    {
        var fino = new XPen(XColors.Black, 0.5);

        // ---- logomarca (ou o nome da empresa) e título
        const double altoLogo = 13, largoLogo = 80;
        if (logo is not null)
        {
            var escala = Math.Min(largoLogo / logo.PixelWidth, altoLogo / logo.PixelHeight);
            double w = logo.PixelWidth * escala, alt = logo.PixelHeight * escala;
            g.DrawImage(logo, Pt(Esq), Pt(8 + (altoLogo - alt) / 2), Pt(w), Pt(alt));
        }
        else TextoAjustado(g, b.BeneficiarioNome, 12, true, Esq, 17, 115);
        g.DrawString("RECIBO DO PAGADOR", Fonte(14, true), new XSolidBrush(principal), new XPoint(Pt(Dir), Pt(14.5)), XStringFormats.BaseLineRight);
        Texto(g, "Boleto " + b.NossoNumero + (b.SegundaVia is null ? "" : " - segunda via atualizada"), Fonte(9), Dir, 19.5, XStringFormats.BaseLineRight);
        Linha(g, new XPen(principal, 1.5), Esq, 23, Dir, 23);

        // ---- banco e linha digitável
        const double topo = 33;
        Texto(g, "Sicredi", Fonte(13, true), Esq, topo - 2, XStringFormats.BaseLineLeft);
        Linha(g, fino, 25, topo - 6, 25, topo);
        Texto(g, "748-X", Fonte(13, true), 34, topo - 2, XStringFormats.BaseLineCenter);
        Linha(g, fino, 43, topo - 6, 43, topo);
        Texto(g, TextoLinha(b.LinhaDigitavel), Fonte(12, true), Dir, topo - 2, XStringFormats.BaseLineRight);

        // ---- dados do boleto
        double y = topo, h = 10;
        Quadro(g, fino, "Beneficiário", Esq, y, Coluna, h);
        TextoAjustado(g, b.BeneficiarioNome + (b.BeneficiarioCnpj != "" ? " - CNPJ: " + b.BeneficiarioCnpj : ""), 8, true, Esq + 1.2, y + 5.7, Coluna - Esq - 2.4);
        TextoAjustado(g, b.BeneficiarioEndereco, 7, false, Esq + 1.2, y + 8.9, Coluna - Esq - 2.4);
        Campo(g, fino, "Vencimento", b.Vencimento.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture), Coluna, y, Dir, h, 12, true, true);
        y += h;
        h = 8;
        Campo(g, fino, "Pagador", b.PagadorNome + Documento(b.PagadorDoc), Esq, y, Coluna, h, 8, true);
        Campo(g, fino, "Valor do documento", "R$ " + b.Valor.ToString("#,##0.00", Br), Coluna, y, Dir, h, 12, true, true);
        y += h;
        Campo(g, fino, "Referente a", b.Referente, Esq, y, Coluna, h, 8);
        Campo(g, fino, "Nosso número", b.NossoNumero, Coluna, y, Dir, h, 9, false, true);
        y += h;
        Campo(g, fino, "Data do documento", b.Emissao.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture), Esq, y, 35, h, 8);
        Campo(g, fino, "Nº do documento", b.SeuNumero, 35, y, 70, h, 8);
        Campo(g, fino, "Parcela", b.QtdParcelas > 1 ? b.Parcela + "/" + b.QtdParcelas : "Única", 70, y, 92, h, 8);
        Campo(g, fino, "Contrato ou nota", b.Documento, 92, y, Coluna, h, 8);
        Campo(g, fino, "Agência / Código do beneficiário", b.Cooperativa + "." + b.Posto + "." + b.Beneficiario, Coluna, y, Dir, h, 9, false, true);
        y += h + 4;

        // ---- PIX à direita (só boleto que já se pode pagar); instruções e aviso à esquerda
        // o vencido já vem sem o código PIX (vw_COBR_Boleto_Documento); a segunda via confere de novo (B7g2)
        var pix = b.PixCopiaCola != "" && b.Registrado && b.SegundaVia is null;
        var fim = pix ? 137 : Dir;
        const double altoInstrucoes = 28, altoAviso = 34, vao = 4;
        if (pix) Pix(g, b.PixCopiaCola, fim + 4, y, Dir, altoInstrucoes + vao + altoAviso, principal);
        Quadro(g, fino, "Instruções", Esq, y, fim, altoInstrucoes);
        Bloco(g, Instrucoes(b), 8.5, Esq + 1.2, y + 3.2, fim - Esq - 2.4, altoInstrucoes - 4);
        y += altoInstrucoes + vao;
        if (b.AvisoGolpe != "")
        {
            g.DrawRectangle(new XPen(principal, 1.2), Pt(Esq), Pt(y), Pt(fim - Esq), Pt(altoAviso));
            g.DrawString("CONFIRA ANTES DE PAGAR", Fonte(10, true), new XSolidBrush(principal), new XPoint(Pt(Esq + 2.5), Pt(y + 6)), XStringFormats.BaseLineLeft);
            Bloco(g, Paragrafos(b.AvisoGolpe), 9.5, Esq + 2.5, y + 8, fim - Esq - 5, altoAviso - 9.5);
        }
        y += altoAviso + vao;

        // ---- via que não se paga
        if (b.Homologacao) Tarja(g, "HOMOLOGAÇÃO, NÃO PAGAR", "Boleto emitido só para os testes com o banco. Não tem valor de cobrança.", Esq, y, Dir - Esq, 16);
        else if (!b.Registrado) Tarja(g, "NÃO REGISTRADO, NÃO PAGAR", "Via só para conferência: o banco ainda não confirmou este boleto.", Esq, y, Dir - Esq, 16);
        if (b.SegundaVia is not null) Atualizado(g, b, b.SegundaVia, y, principal);
        Texto(g, "Autenticação mecânica", Fonte(6), Dir, y + (b.SegundaVia is null ? 20 : 33), XStringFormats.BaseLineRight);
    }

    /// <summary>Segunda via do vencido: quanto pagar no dia escolhido. O código de barras continua o mesmo.</summary>
    private static void Atualizado(XGraphics g, BoletoDados b, SegundaVia s, double y, XColor principal)
    {
        const double alto = 28, total = 143;
        var cor = new XSolidBrush(principal);
        string Moeda(decimal v) => "R$ " + v.ToString("#,##0.00", Br);
        g.DrawRectangle(new XPen(principal, 1.2), Pt(Esq), Pt(y), Pt(Dir - Esq), Pt(alto));
        g.DrawString("VALOR PARA PAGAR EM " + s.Data.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture), Fonte(11, true), cor, new XPoint(Pt(Esq + 2.5), Pt(y + 6)), XStringFormats.BaseLineLeft);
        Texto(g, "Boleto vencido em " + b.Vencimento.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture), Fonte(9), Dir - 2.5, y + 6, XStringFormats.BaseLineRight);
        var partes = new (string Titulo, string Valor)[] { ("Valor do boleto", Moeda(b.Valor)), ("(+) Multa", Moeda(s.Multa)), ("(+) Juros até esse dia", Moeda(s.Juros)) };
        double largura = (total - Esq - 2.5) / partes.Length, x = Esq + 2.5;
        foreach (var (titulo, valor) in partes)
        {
            Texto(g, titulo, Fonte(7), x, y + 11.5, XStringFormats.BaseLineLeft);
            TextoAjustado(g, valor, 11, false, x, y + 17, largura - 2);
            x += largura;
        }
        Texto(g, "(=) Total", Fonte(7, true), total, y + 11.5, XStringFormats.BaseLineLeft);
        TextoAjustado(g, Moeda(s.Total), 15, true, total, y + 17.3, Dir - total - 2.5);
        TextoAjustado(g, "Pague pelo código de barras deste mesmo boleto. Quem cobra o valor certo é o banco, na hora. Em outro dia, os juros mudam.", 8.5, false, Esq + 2.5, y + 24.5, Dir - Esq - 5);
    }

    private static void Pix(XGraphics g, string codigo, double x1, double y, double x2, double h, XColor principal)
    {
        g.DrawRectangle(new XPen(principal, 1.2), Pt(x1), Pt(y), Pt(x2 - x1), Pt(h));
        var meio = (x1 + x2) / 2;
        g.DrawString("PAGUE COM PIX", Fonte(10, true), new XSolidBrush(principal), new XPoint(Pt(meio), Pt(y + 6)), XStringFormats.BaseLineCenter);

        // a matriz já vem com a margem branca de 4 módulos que a leitura exige
        const double lado = 48;
        using var dados = QRCodeGenerator.GenerateQrCode(codigo, QRCodeGenerator.ECCLevel.M);
        var matriz = dados.ModuleMatrix;
        var m = lado / matriz.Count;
        double qx = meio - lado / 2, qy = y + 7;
        for (var i = 0; i < matriz.Count; i++)
            for (var j = 0; j < matriz.Count; j++)
            {
                if (!matriz[i][j]) continue;
                var ini = j;
                while (j + 1 < matriz.Count && matriz[i][j + 1]) j++; // módulos vizinhos num traço só, sem risco branco entre eles
                g.DrawRectangle(XBrushes.Black, Pt(qx + ini * m), Pt(qy + i * m), Pt((j - ini + 1) * m), Pt(m) + 0.05);
            }
        Texto(g, "Leia com a câmera no aplicativo do seu banco.", Fonte(7), meio, y + h - 6, XStringFormats.BaseLineCenter);
        Texto(g, "Pague pelo PIX ou pelo código de barras, só um.", Fonte(7, true), meio, y + h - 2.5, XStringFormats.BaseLineCenter);
    }

    private static void Tarja(XGraphics g, string titulo, string texto, double x, double y, double largura, double altura)
    {
        g.DrawRectangle(XBrushes.Black, Pt(x), Pt(y), Pt(largura), Pt(altura));
        g.DrawString(titulo, Fonte(altura * 1.15, true), XBrushes.White, new XPoint(Pt(x + largura / 2), Pt(y + altura * 0.56)), XStringFormats.BaseLineCenter);
        g.DrawString(texto, Fonte(altura * 0.55), XBrushes.White, new XPoint(Pt(x + largura / 2), Pt(y + altura * 0.85)), XStringFormats.BaseLineCenter);
    }

    private static void MarcaTeste(XGraphics g)
    {
        var cinza = new XSolidBrush(XColor.FromArgb(0xE4, 0xE4, 0xE4));
        g.DrawString("TESTE", Fonte(110, true), cinza, new XPoint(Pt(105), Pt(190)), XStringFormats.BaseLineCenter);
        g.DrawString("TESTE", Fonte(110, true), cinza, new XPoint(Pt(105), Pt(255)), XStringFormats.BaseLineCenter);
    }

    // ---------------------------------------------------------- ficha de compensação

    private static void Ficha(XGraphics g, BoletoDados b)
    {
        var fino = new XPen(XColors.Black, 0.5);
        var grosso = new XPen(XColors.Black, 1.5);

        // ---- linha de corte
        var corte = new XPen(XColors.Gray, 0.6) { DashStyle = XDashStyle.Dash };
        Linha(g, corte, 0, Corte, 210, Corte);
        Texto(g, "Corte aqui", Fonte(6), Dir, Corte - 0.8, XStringFormats.BaseLineRight);

        // ---- banco, código e linha digitável
        const double topo = 209;
        Texto(g, "Sicredi", Fonte(17, true), Esq, topo - 2, XStringFormats.BaseLineLeft);
        Linha(g, fino, 31, topo - 7.5, 31, topo);
        Texto(g, "748-X", Fonte(17, true), 42, topo - 2, XStringFormats.BaseLineCenter);
        Linha(g, fino, 53, topo - 7.5, 53, topo);
        Texto(g, TextoLinha(b.LinhaDigitavel), Fonte(12.5, true), Dir, topo - 2, XStringFormats.BaseLineRight);
        Linha(g, grosso, Esq, topo, Dir, topo);

        // ---- local de pagamento e vencimento
        double y = topo, h = 7;
        Campo(g, fino, "Local de pagamento", LocalPagamento, Esq, y, Coluna, h, 8, true);
        Campo(g, fino, "Vencimento", b.Vencimento.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture), Coluna, y, Dir, h, 10, true, true);
        y += h;

        // ---- beneficiário (o endereço é obrigatório no boleto) e agência/código
        h = 9;
        Quadro(g, fino, "Beneficiário", Esq, y, Coluna, h);
        TextoAjustado(g, b.BeneficiarioNome + (b.BeneficiarioCnpj != "" ? " - CNPJ: " + b.BeneficiarioCnpj : ""), 8, true, Esq + 1.2, y + 5.2, Coluna - Esq - 2.4);
        TextoAjustado(g, b.BeneficiarioEndereco, 7, false, Esq + 1.2, y + 8.1, Coluna - Esq - 2.4);
        Campo(g, fino, "Agência / Código do beneficiário", b.Cooperativa + "." + b.Posto + "." + b.Beneficiario, Coluna, y, Dir, h, 9, true, true);
        y += h;

        // ---- documento
        h = 6.5;
        var emissao = b.Emissao.ToString("dd/MM/yyyy", CultureInfo.InvariantCulture);
        Campo(g, fino, "Data do documento", emissao, Esq, y, 35, h, 8);
        Campo(g, fino, "Nº do documento", b.SeuNumero, 35, y, 77, h, 8);
        Campo(g, fino, "Espécie doc.", b.Especie, 77, y, 103, h, 8);
        Campo(g, fino, "Aceite", b.Aceite ? "S" : "N", 103, y, 121, h, 8);
        Campo(g, fino, "Data processamento", emissao, 121, y, Coluna, h, 8);
        Campo(g, fino, "Nosso número", b.NossoNumero, Coluna, y, Dir, h, 9, true, true);
        y += h;
        Campo(g, fino, "Uso do banco", "", Esq, y, 35, h, 8);
        Campo(g, fino, "Carteira", "1", 35, y, 56, h, 8);
        Campo(g, fino, "Espécie", "REAL", 56, y, 77, h, 8);
        Campo(g, fino, "Quantidade moeda", "", 77, y, 121, h, 8);
        Campo(g, fino, "Valor moeda", "", 121, y, Coluna, h, 8);
        Campo(g, fino, "(=) Valor do documento", "R$ " + b.Valor.ToString("#,##0.00", Br), Coluna, y, Dir, h, 9, true, true);
        y += h;

        // ---- instruções, com os campos de valor ao lado (em branco: quem preenche é o banco)
        const double passo = 4.4;
        h = passo * 5;
        Quadro(g, fino, "Instruções (texto de responsabilidade do beneficiário)", Esq, y, Coluna, h);
        Bloco(g, Instrucoes(b), 8, Esq + 1.2, y + 3, Coluna - Esq - 2.4, h - 3.6);
        var lado = new[] { "(-) Desconto / Abatimento", "(-) Outras deduções", "(+) Mora / Multa", "(+) Outros acréscimos", "(=) Valor cobrado" };
        for (var i = 0; i < lado.Length; i++) Quadro(g, fino, lado[i], Coluna, y + i * passo, Dir, passo);
        y += h;

        // ---- pagador
        h = 15.5;
        Quadro(g, fino, "Pagador", Esq, y, Dir, h);
        var util = Dir - Esq - 2.4;
        TextoAjustado(g, b.PagadorNome + Documento(b.PagadorDoc), 8, true, Esq + 1.2, y + 5.3, util);
        TextoAjustado(g, b.PagadorEndereco + (b.PagadorBairro != "" ? " - " + b.PagadorBairro : ""), 8, false, Esq + 1.2, y + 8.7, util);
        TextoAjustado(g, b.PagadorCidade + "/" + b.PagadorUf + " - CEP " + (b.PagadorCep.Length == 8 ? b.PagadorCep[..5] + "-" + b.PagadorCep[5..] : b.PagadorCep), 8, false, Esq + 1.2, y + 12.1, util);
        Texto(g, "Sacador / Avalista", Fonte(6), Esq + 0.8, y + h - 0.9, XStringFormats.BaseLineLeft);
        Texto(g, "Código de baixa:", Fonte(6), Coluna + 0.8, y + h - 0.9, XStringFormats.BaseLineLeft);
        y += h;

        // ---- código de barras e autenticação
        if (b.Registrado || b.Homologacao) CodigoBarras(g, b.CodigoBarras, Esq, BarrasTopo);
        else Tarja(g, "NÃO REGISTRADO, NÃO PAGAR", "O código de barras só sai depois que o banco confirmar o boleto.", Esq, BarrasTopo, BarrasLargura, BarrasAltura);
        Texto(g, "Autenticação mecânica", Fonte(6), Dir, y + 3, XStringFormats.BaseLineRight);
        Texto(g, "FICHA DE COMPENSAÇÃO", Fonte(10, true), Dir, BarrasTopo + BarrasAltura, XStringFormats.BaseLineRight);
    }

    private static List<string> Instrucoes(BoletoDados b)
    {
        string Perc(decimal v) => v.ToString("0.####", Br) + "%";
        string Moeda(decimal v) => "R$ " + v.ToString("#,##0.00", Br);
        var linhas = new List<string>();
        if (b.MultaPerc > 0) linhas.Add("Após o vencimento, cobrar multa de " + Perc(b.MultaPerc) + (b.MultaValor > 0 ? " (" + Moeda(b.MultaValor) + ")." : "."));
        if (b.JurosMesPerc > 0) linhas.Add("Após o vencimento, cobrar juros de " + Perc(b.JurosMesPerc) + " ao mês" + (b.JurosDiaValor > 0 ? " (" + Moeda(b.JurosDiaValor) + " por dia)." : "."));
        linhas.AddRange(Paragrafos(b.Instrucao));
        return linhas;
    }

    private static List<string> Paragrafos(string? texto) =>
        (texto ?? "").Split(new[] { '|', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).ToList();

    private static string Documento(string doc) => doc == "" ? "" : (doc.Length > 14 ? " - CNPJ: " : " - CPF: ") + doc;

    /// <summary>2 de 5 intercalado: barra larga = 3 estreitas; início estreitas, fim larga e estreita. Ocupa exatos 103 mm.</summary>
    private static void CodigoBarras(XGraphics g, string codigo, double x, double y)
    {
        var elementos = new List<int> { 1, 1, 1, 1 }; // barra, espaço, barra, espaço
        for (var i = 0; i < codigo.Length; i += 2)
            for (var j = 0; j < 5; j++)
            {
                elementos.Add(Barras[codigo[i] - '0'][j] == '1' ? 3 : 1);
                elementos.Add(Barras[codigo[i + 1] - '0'][j] == '1' ? 3 : 1);
            }
        elementos.AddRange(new[] { 3, 1, 1 });
        var modulo = BarrasLargura / elementos.Sum();
        for (var i = 0; i < elementos.Count; i++)
        {
            if (i % 2 == 0) g.DrawRectangle(XBrushes.Black, Pt(x), Pt(y), Pt(elementos[i] * modulo), Pt(BarrasAltura));
            x += elementos[i] * modulo;
        }
    }

    // ---------------------------------------------------------- desenho (tudo em milímetros)

    private static double Pt(double mm) => mm * 72 / 25.4;
    private static XFont Fonte(double tamanho, bool negrito = false) => new("Arial", tamanho, negrito ? XFontStyleEx.Bold : XFontStyleEx.Regular);
    private static void Linha(XGraphics g, XPen pena, double x1, double y1, double x2, double y2) => g.DrawLine(pena, Pt(x1), Pt(y1), Pt(x2), Pt(y2));
    private static void Texto(XGraphics g, string texto, XFont fonte, double x, double y, XStringFormat lado) => g.DrawString(texto, fonte, XBrushes.Black, new XPoint(Pt(x), Pt(y)), lado);

    private static void Quadro(XGraphics g, XPen pena, string titulo, double x1, double y, double x2, double h)
    {
        g.DrawRectangle(pena, Pt(x1), Pt(y), Pt(x2 - x1), Pt(h));
        Texto(g, titulo, Fonte(6), x1 + 0.8, y + 2.3, XStringFormats.BaseLineLeft);
    }

    private static void Campo(XGraphics g, XPen pena, string titulo, string valor, double x1, double y, double x2, double h, double tamanho, bool negrito = false, bool direita = false)
    {
        Quadro(g, pena, titulo, x1, y, x2, h);
        if (valor != "") TextoAjustado(g, valor, tamanho, negrito, direita ? x2 - 1.2 : x1 + 1.2, y + h - 1.1, x2 - x1 - 2.4, direita);
    }

    /// <summary>Uma linha: diminui a letra até caber (mínimo 5); se nem assim, corta com reticências.</summary>
    private static void TextoAjustado(XGraphics g, string texto, double tamanho, bool negrito, double x, double y, double largura, bool direita = false)
    {
        while (tamanho > 5 && g.MeasureString(texto, Fonte(tamanho, negrito)).Width > Pt(largura)) tamanho -= 0.25;
        var fonte = Fonte(tamanho, negrito);
        if (g.MeasureString(texto, fonte).Width > Pt(largura))
        {
            while (texto.Length > 1 && g.MeasureString(texto + "...", fonte).Width > Pt(largura)) texto = texto[..^1];
            texto += "...";
        }
        Texto(g, texto, fonte, x, y, direita ? XStringFormats.BaseLineRight : XStringFormats.BaseLineLeft);
    }

    /// <summary>Várias linhas, quebradas nas palavras; diminui a letra até o texto todo caber na altura.</summary>
    private static void Bloco(XGraphics g, List<string> paragrafos, double tamanho, double x, double y, double largura, double altura)
    {
        while (true)
        {
            var fonte = Fonte(tamanho);
            var linhas = new List<string>();
            foreach (var paragrafo in paragrafos)
            {
                var atual = "";
                foreach (var palavra in paragrafo.Split(' ', StringSplitOptions.RemoveEmptyEntries))
                {
                    var tentativa = atual == "" ? palavra : atual + " " + palavra;
                    if (atual != "" && g.MeasureString(tentativa, fonte).Width > Pt(largura)) { linhas.Add(atual); atual = palavra; }
                    else atual = tentativa;
                }
                if (atual != "") linhas.Add(atual);
            }
            var passo = tamanho * 1.2 * 25.4 / 72;
            if (linhas.Count * passo > altura && tamanho > 5) { tamanho -= 0.25; continue; }
            for (var i = 0; i < linhas.Count; i++) TextoAjustado(g, linhas[i], tamanho, false, x, y + (i + 0.85) * passo, largura);
            return;
        }
    }
}
