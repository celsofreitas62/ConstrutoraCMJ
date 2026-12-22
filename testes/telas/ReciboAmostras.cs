// =============================================================================
//  SistemaCMJ - testes/telas/ReciboAmostras.cs
//  Autor     : Celso de Freitas / Refatorado: Claude
//  Criação   : 22/12/2026 (P29b)
//  Descrição : Desenha recibos de amostra com dados inventados, com o mesmo
//              código da API (Infra/ReciboPdf.cs), sem banco e sem gastar
//              número: Recibo_amostra_*.pdf em pastaSaida, para conferir o
//              desenho nos casos que o LOCAL não tem.
// =============================================================================
using SistemaCMJ.Api.Infra;

static class ReciboAmostras
{
    public static List<string> Gerar(string pasta, string? logo)
    {
        var id = new SaidaIdentidade("Construtora Amostra Ltda", "11.222.333/0001-81", "teste", "Contas a receber", "FIN-0003", "SisCMJ", "#D43414", logo, false);
        var dia = new DateTime(2026, 12, 22);
        ReciboItem Item(int n, int de, decimal principal, decimal acrescimo = 0, decimal desconto = 0, decimal retencao = 0, bool parcial = false, string doc = "", string? referente = null) =>
            new(n, de, dia.AddMonths(n - 1), doc, referente ?? "Apartamento 101 - Residencial Amostra", principal, acrescimo, desconto, retencao, principal + acrescimo - desconto - retencao, parcial);
        ReciboDados Recibo(string numero, int via, string forma, string extenso, string cidade, string endereco, string assinante, string cheque, string pessoa, string docPessoa, params ReciboItem[] itens) =>
            new(numero, via, dia, dia, forma, itens.Sum(i => i.Recebido), extenso, "Empresa Amostra Empreendimentos SPE Ltda", "11.222.333/0001-81", endereco, cidade, pessoa, docPessoa,
                "Este recibo quita somente as parcelas e os valores listados acima.", assinante, cheque, itens);

        var amostras = new Dictionary<string, ReciboDados>
        {
            ["simples"] = Recibo("000001/2026", 1, "PIX", "mil duzentos e trinta e quatro reais e cinquenta e seis centavos", "Poços de Caldas/MG", "Rua das Amostras, 100 - Centro", "", "",
                "Cliente de Amostra", "529.982.247-25", Item(1, 1, 1234.56m)),
            ["completo"] = Recibo("000002/2026", 2, "CHEQUE", "cinco mil cento e quarenta e um reais e cinquenta centavos", "Poços de Caldas/MG", "Rua das Amostras, 100 - Centro", "Maria de Amostra - Administradora",
                "Pagamento em cheque: este recibo só vale depois da compensação do cheque.", "Empresa Cliente de Amostra Com Nome Bem Comprido Para Quebrar a Linha Ltda", "45.723.174/0001-10",
                Item(1, 60, 2500, 85.5m, 10, 37.5m, doc: "CT 2026/0001", referente: "Apartamento 1001 bloco B com duas vagas de garagem e depósito - Residencial Amostra das Flores"),
                Item(2, 60, 2600, 3.5m, parcial: true, doc: "CT 2026/0001")),
            ["access_sem_dados"] = Recibo("000003/2026", 1, "OUTRA", "um real", "", "", "", "", "Cliente Sem Documento", "", Item(1, 1, 1)),
            ["muitas"] = Recibo("000004/2026", 1, "TED", "quarenta e oito mil reais", "Poços de Caldas/MG", "", "", "", "Cliente de Amostra", "529.982.247-25",
                Enumerable.Range(1, 48).Select(n => Item(n, 48, 1000)).ToArray())
        };
        var arquivos = new List<string>();
        foreach (var (nome, dados) in amostras)
        {
            var caminho = Path.Combine(pasta, "Recibo_amostra_" + nome + ".pdf");
            File.WriteAllBytes(caminho, ReciboPdf.Gerar(dados, id));
            if (new FileInfo(caminho).Length < 1000) throw new Exception("PDF invalido: " + nome);
            arquivos.Add(caminho);
        }
        return arquivos;
    }
}
