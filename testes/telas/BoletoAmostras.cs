// =============================================================================
//  SistemaCMJ - testes/telas/BoletoAmostras.cs
//  Autor     : Celso de Freitas / Refatorado: Claude
//  Criação   : 22/12/2026 (B2a)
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
                                      string beneficiario = "Empresa Amostra Empreendimentos SPE Ltda", string enderecoBenef = "Avenida das Amostras, 1000 - Centro - Poços de Caldas/MG")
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
            "7489" + dv + fatorValor + livre, linha);
    }

    public static List<string> Gerar(string pasta)
    {
        if (CampoLivre("072000031")[^1] != '8') throw new Exception("conta do exemplo do manual (item 10.4) nao bate");

        var simples = Boleto(1, 1234.56m, new DateTime(2027, 1, 22));
        var amostras = new Dictionary<string, BoletoDados[]>
        {
            ["simples"] = new[] { simples },
            ["completo"] = new[] { Boleto(2, 99999999.99m, new DateTime(2030, 12, 31), "Empresa Cliente de Amostra Com Nome Bem Comprido Para Testar o Limite do Campo do Pagador Indústria e Comércio de Materiais Ltda", "45.723.174/0001-10",
                "Rodovia Governador das Amostras Compridas, quilômetro 123, 4567, bloco B, conjunto 1001, sala dos fundos", "Loteamento Industrial das Amostras",
                "Não receber após 30 dias do vencimento.|Pagamento referente à parcela 12/60 do apartamento 1001 bloco B, com duas vagas de garagem e depósito, no Residencial Amostra das Flores.|Dúvidas sobre este boleto: falar com o escritório da empresa em horário comercial, pelos contatos do contrato, antes de pagar qualquer valor diferente do que está impresso aqui.",
                beneficiario: "Empresa Amostra de Empreendimentos Imobiliários e Participações Residencial das Flores SPE Ltda",
                enderecoBenef: "Avenida Presidente das Amostras Compridas, 1000, conjunto 1501, torre norte - Jardim das Amostras do Sul - Poços de Caldas/MG") },
            ["sem_encargos"] = new[] { Boleto(3, 0.01m, new DateTime(2026, 12, 22), multa: 0, juros: 0, bairro: "") },
            ["varios"] = Enumerable.Range(1, 12).Select(i => Boleto(10 + i, 1500 + i, new DateTime(2027, 1, 10).AddMonths(i - 1))).ToArray()
        };
        var arquivos = new List<string>();
        foreach (var (nome, dados) in amostras)
        {
            var caminho = Path.Combine(pasta, "Boleto_amostra_" + nome + ".pdf");
            File.WriteAllBytes(caminho, BoletoPdf.Gerar(dados));
            if (new FileInfo(caminho).Length < 1000) throw new Exception("PDF invalido: " + nome);
            arquivos.Add(caminho);
        }

        // dados que não batem não podem virar boleto
        var ruins = new (string Nome, BoletoDados Dados)[]
        {
            ("valor", simples with { Valor = 1234.57m }), ("vencimento", simples with { Vencimento = simples.Vencimento.AddDays(1) }),
            ("linha de outro boleto", simples with { LinhaDigitavel = Boleto(4, 1234.56m, simples.Vencimento).LinhaDigitavel }), ("tamanho", simples with { CodigoBarras = simples.CodigoBarras[1..] })
        };
        foreach (var (nome, dados) in ruins)
        {
            try { BoletoPdf.Gerar(new[] { dados }); }
            catch (InvalidOperationException) { continue; }
            throw new Exception("boleto com " + nome + " errado foi desenhado");
        }
        return arquivos;
    }
}
