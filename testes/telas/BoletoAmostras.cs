// =============================================================================
//  SistemaCMJ - testes/telas/BoletoAmostras.cs
//  Autor     : Celso de Freitas / Refatorado: Claude
//  Criação   : 22/12/2026 (B2a; recibo do pagador, PIX e tarjas no B2b)
//  Descrição : Desenha boletos de amostra com dados inventados, com o mesmo código
//              da API (Infra/BoletoPdf.cs), sem banco e sem gastar nosso número:
//              Boleto_amostra_*.pdf em pastaSaida. Cooperativa, posto e
//              beneficiário são os do exemplo do manual do Sicredi (0165.02.00623):
//              não é boleto que se pague. Também confere que boleto com dados que
//              não batem é recusado.
// =============================================================================
using System.Globalization;
using SistemaCMJ.Api.Infra;

static class BoletoAmostras
{
    private const string Cooperativa = "0165", Posto = "02", Beneficiario = "00623";

    private static int Soma11(string n)
    {
        int soma = 0, peso = 2;
        for (var i = n.Length - 1; i >= 0; i--) { soma += (n[i] - '0') * peso; peso = peso == 9 ? 2 : peso + 1; }
        return 11 - soma % 11;
    }
    private static string Dv10(string n)
    {
        int soma = 0, peso = 2;
        for (var i = n.Length - 1; i >= 0; i--) { var p = (n[i] - '0') * peso; soma += p / 10 + p % 10; peso = 3 - peso; }
        return ((10 - soma % 10) % 10).ToString(CultureInfo.InvariantCulture);
    }
    private static string CampoLivre(string nosso)
    {
        var x = "11" + nosso + Cooperativa + Posto + Beneficiario + "10";
        var dv = Soma11(x);
        return x + (dv > 9 ? 0 : dv);
    }

    private static BoletoDados Boleto(int seq, decimal valor, DateTime vencimento, string pagador = "Cliente de Amostra", string doc = "529.982.247-25",
                                      string endereco = "Rua das Amostras, 100", string bairro = "Centro", string instrucao = "", decimal multa = 2, decimal juros = 1,
                                      string beneficiario = "Empresa Amostra Empreendimentos SPE Ltda", string enderecoBenef = "Avenida das Amostras, 1000 - Centro - Poços de Caldas/MG",
                                      string documento = "CT 2026/0001", int parcela = 1, int parcelas = 60, string referente = "Apartamento 101 - Residencial Amostra", string pix = Pix,
                                      bool registrado = true, bool homologacao = false)
    {
        var emissao = new DateTime(2026, 12, 22);
        var n = "262" + seq.ToString("00000", CultureInfo.InvariantCulture);
        var dvn = Soma11(Cooperativa + Posto + Beneficiario + n);
        var nosso = n + (dvn > 9 ? 0 : dvn);
        var dias = (vencimento - new DateTime(1997, 10, 7)).Days;
        var fatorValor = (dias <= 9999 ? dias : (dias - 1000) % 9000 + 1000).ToString("0000", CultureInfo.InvariantCulture) + ((long)(valor * 100)).ToString("0000000000", CultureInfo.InvariantCulture);
        var livre = CampoLivre(nosso);
        var dvg = Soma11("7489" + fatorValor + livre);
        var dv = (dvg > 9 ? 1 : dvg).ToString(CultureInfo.InvariantCulture);
        var c1 = "7489" + livre[..5];
        var linha = c1 + Dv10(c1) + livre[5..15] + Dv10(livre[5..15]) + livre[15..] + Dv10(livre[15..]) + dv + fatorValor;
        return new BoletoDados(nosso[..2] + "/" + nosso[2..8] + "-" + nosso[8..], seq.ToString(CultureInfo.InvariantCulture), emissao, vencimento, valor,
            multa, Math.Round(valor * multa / 100, 2), juros, Math.Round(valor * juros / 100 / 30, 2), "DMI", false, instrucao, Cooperativa, Posto, Beneficiario,
            beneficiario, "11.222.333/0001-81", enderecoBenef, pagador, doc, endereco, bairro, "37701000", "Poços de Caldas", "MG",
            "7489" + dv + fatorValor + livre, linha, documento, parcela, parcelas, referente, pix,
            "Na tela do seu banco, antes de confirmar, veja se o beneficiário é " + beneficiario + ", CNPJ 11.222.333/0001-81, e se o banco é Sicredi (748).|Apareceu outro nome? Não pague e fale com a empresa pelos contatos que você já conhece.|Desconfie de boleto trocado por telefone, e-mail ou mensagem.",
            registrado, homologacao);
    }

    // exemplo de BR Code do manual CNAB 240 v2.9, capítulo 12 (não é cobrança de ninguém)
    private const string Pix = "00020126910014br.gov.bcb.pix2569pix-qrcode.sicredi.com.br/qr/v2/cobv/c1f7e23631cd49c8be2ec56551f129775204000053039865802BR5903PIX6006Cidade62070503***63048A39";

    private static BoletoDados Segunda(BoletoDados b, DateTime data)
    {
        decimal multa = Math.Round(b.Valor * b.MultaPerc / 100, 2), juros = Math.Round(b.Valor * b.JurosMesPerc / 100 / 30 * (data - b.Vencimento).Days, 2);
        return b with { SegundaVia = new SegundaVia(data, multa, juros, b.Valor + multa + juros) };
    }

    public static List<string> Gerar(string pasta, string? logo)
    {
        var id = new SaidaIdentidade("Construtora Amostra Ltda", "11.222.333/0001-81", "teste", "Boletos", "COB-0001", "SisCMJ", "#D43414", logo, false);
        if (CampoLivre("072000031")[^1] != '8') throw new Exception("conta do exemplo do manual (item 10.4) nao bate");

        var simples = Boleto(1, 1234.56m, new DateTime(2027, 1, 22), instrucao: "Pague em qualquer banco ou aplicativo.|Depois do vencimento, use este mesmo boleto, só pelo código de barras: o banco calcula a multa e os juros."); // texto do parâmetro nº 208 (B6a)
        var amostras = new Dictionary<string, BoletoDados[]>
        {
            ["simples"] = new[] { simples },
            ["completo"] = new[] { Boleto(2, 99999999.99m, new DateTime(2030, 12, 31), "Empresa Cliente de Amostra Com Nome Bem Comprido Para Testar o Limite do Campo do Pagador Indústria e Comércio de Materiais Ltda", "45.723.174/0001-10",
                "Rodovia Governador das Amostras Compridas, quilômetro 123, 4567, bloco B, conjunto 1001, sala dos fundos", "Loteamento Industrial das Amostras",
                "Não receber após 30 dias do vencimento.|Pagamento referente à parcela 12/60 do apartamento 1001 bloco B, com duas vagas de garagem e depósito, no Residencial Amostra das Flores.|Dúvidas sobre este boleto: falar com o escritório da empresa em horário comercial, pelos contatos do contrato, antes de pagar qualquer valor diferente do que está impresso aqui.",
                beneficiario: "Empresa Amostra de Empreendimentos Imobiliários e Participações Residencial das Flores SPE Ltda",
                enderecoBenef: "Avenida Presidente das Amostras Compridas, 1000, conjunto 1501, torre norte - Jardim das Amostras do Sul - Poços de Caldas/MG") },
            ["sem_pix"] = new[] { Boleto(5, 850, new DateTime(2027, 2, 10), pix: "", parcela: 1, parcelas: 1, documento: "") },
            ["nao_registrado"] = new[] { Boleto(6, 1234.56m, new DateTime(2027, 1, 22), registrado: false) },
            ["homologacao"] = new[] { Boleto(7, 1234.56m, new DateTime(2027, 1, 22), registrado: false, homologacao: true, pix: "") },
            ["ambiente_teste"] = new[] { Boleto(8, 1234.56m, new DateTime(2027, 1, 22)), Boleto(9, 1234.56m, new DateTime(2027, 1, 22), registrado: false) },
            ["sem_encargos"] = new[] { Boleto(3, 0.01m, new DateTime(2026, 12, 22), multa: 0, juros: 0, bairro: "", referente: "") },
            ["segunda_via"] = new[] { Segunda(Boleto(30, 1234.56m, new DateTime(2026, 12, 10), instrucao: "Pague em qualquer banco ou aplicativo.|Depois do vencimento, use este mesmo boleto, só pelo código de barras: o banco calcula a multa e os juros."), new DateTime(2026, 12, 23)),
                                      Segunda(Boleto(31, 99999999.99m, new DateTime(2026, 11, 3), pix: ""), new DateTime(2027, 12, 23)) },
            ["varios"] = Enumerable.Range(1, 12).Select(i => Boleto(10 + i, 1500 + i, new DateTime(2027, 1, 10).AddMonths(i - 1))).ToArray()
        };
        var arquivos = new List<string>();
        foreach (var (nome, dados) in amostras)
        {
            var caminho = Path.Combine(pasta, "Boleto_amostra_" + nome + ".pdf");
            File.WriteAllBytes(caminho, BoletoPdf.Gerar(dados, nome == "ambiente_teste" ? id with { Teste = true } : nome == "sem_encargos" ? id with { Logo = null } : id));
            if (new FileInfo(caminho).Length < 1000) throw new Exception("PDF invalido: " + nome);
            arquivos.Add(caminho);
        }

        // dados que não batem não podem virar boleto
        var ruins = new (string Nome, BoletoDados Dados)[]
        {
            ("valor", simples with { Valor = 1234.57m }), ("vencimento", simples with { Vencimento = simples.Vencimento.AddDays(1) }),
            ("linha de outro boleto", simples with { LinhaDigitavel = Boleto(4, 1234.56m, simples.Vencimento).LinhaDigitavel }), ("tamanho", simples with { CodigoBarras = simples.CodigoBarras[1..] }),
            ("soma da segunda via", Segunda(simples, simples.Vencimento.AddDays(5)) with { Valor = simples.Valor, SegundaVia = new SegundaVia(simples.Vencimento.AddDays(5), 1, 1, simples.Valor) }),
            ("segunda via sem registro", Segunda(simples, simples.Vencimento.AddDays(5)) with { Registrado = false }),
            ("codigo PIX", simples with { PixCopiaCola = Pix.Replace("c1f7", "c1f8") }), ("codigo PIX cortado", simples with { PixCopiaCola = Pix[..^1] })
        };
        foreach (var (nome, dados) in ruins)
        {
            try { BoletoPdf.Gerar(new[] { dados }, id); }
            catch (InvalidOperationException) { continue; }
            throw new Exception("boleto com " + nome + " errado foi desenhado");
        }
        return arquivos;
    }
}
