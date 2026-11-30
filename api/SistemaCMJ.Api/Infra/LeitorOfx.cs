// =============================================================================
//  SistemaCMJ.Api - Infra/LeitorOfx.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 30/11/2026 (etapa 04i1)
//  Descrição : Lê um extrato OFX (o arquivo que o internet banking gera) e
//              devolve o cabeçalho (banco, agência, conta, período, saldo) e
//              as linhas. Aceita o OFX 1.x (SGML, tags sem fechamento, o que
//              o Sicredi e a maioria dos bancos brasileiros geram) e o 2.x
//              (XML). Só lê: regras e gravação ficam na procedure
//              BANCO.BANCO_Extrato_Importar.
//              Cuidados de mercado:
//                - texto em UTF-8 quando válido, senão Latin-1 (os bancos
//                  mandam CHARSET 1252, que é o Latin-1 nos acentos);
//                - valor com vírgula ou ponto decimal;
//                - débito com valor positivo (alguns bancos mandam o sinal
//                  só no TRNTYPE) vira negativo;
//                - data pelos 8 primeiros dígitos (aaaammdd), sem fuso;
//                - histórico = MEMO, e o NAME junto quando traz algo a mais;
//                - documento = CHECKNUM, senão REFNUM;
//                - arquivo com mais de uma conta é recusado (um extrato por
//                  arquivo).
// =============================================================================
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace SistemaCMJ.Api.Infra;

public sealed record OfxLinha(string Fitid, DateOnly Data, decimal Valor, string Tipo, string Documento, string Historico);

public sealed record OfxExtrato(string Banco, string Agencia, string Conta, DateOnly? DtInicio, DateOnly? DtFim,
                                decimal? Saldo, DateOnly? DtSaldo, IReadOnlyList<OfxLinha> Linhas);

public sealed class OfxInvalidoException(string mensagem) : Exception(mensagem);

public static partial class LeitorOfx
{
    private static readonly HashSet<string> TiposDebito = new(StringComparer.OrdinalIgnoreCase)
    { "DEBIT", "PAYMENT", "CHECK", "FEE", "SRVCHG", "ATM", "POS", "CASH", "DIRECTDEBIT", "REPEATPMT" };

    [GeneratedRegex(@"<(/?)([A-Za-z0-9.]+)>([^<]*)", RegexOptions.CultureInvariant)]
    private static partial Regex Tag();

    public static string Texto(byte[] conteudo)
    {
        try
        {
            return new UTF8Encoding(false, true).GetString(conteudo).TrimStart('﻿');
        }
        catch (DecoderFallbackException)
        {
            return Encoding.Latin1.GetString(conteudo);
        }
    }

    public static OfxExtrato Ler(byte[] conteudo)
    {
        var texto = Texto(conteudo);
        var inicio = texto.IndexOf("<OFX>", StringComparison.OrdinalIgnoreCase);
        if (inicio < 0)
            throw new OfxInvalidoException("O arquivo não é um extrato OFX (não tem a marca <OFX>).");

        string banco = "", agencia = "", conta = "";
        int qtdContas = 0;
        DateOnly? dtInicio = null, dtFim = null, dtSaldo = null;
        decimal? saldo = null;
        var linhas = new List<OfxLinha>();
        var pilha = new List<string>();
        Dictionary<string, string>? trn = null;

        foreach (Match m in Tag().Matches(texto, inicio))
        {
            var fecha = m.Groups[1].Value == "/";
            var nome = m.Groups[2].Value.ToUpperInvariant();
            var valor = m.Groups[3].Value.Trim();

            if (fecha)
            {
                if (nome == "STMTTRN" && trn is not null)
                {
                    linhas.Add(Linha(trn));
                    trn = null;
                }
                var pos = pilha.LastIndexOf(nome);
                if (pos >= 0) pilha.RemoveRange(pos, pilha.Count - pos);
                continue;
            }

            if (valor.Length == 0)
            {
                // tag de grupo (abre um bloco)
                if (nome == "STMTTRN")
                {
                    if (trn is not null) linhas.Add(Linha(trn));
                    trn = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                }
                if (nome is "BANKACCTFROM" or "CCACCTFROM") qtdContas++;
                pilha.Add(nome);
                continue;
            }

            // tag de valor (no SGML não tem fechamento)
            valor = System.Net.WebUtility.HtmlDecode(valor);
            var pai = pilha.Count > 0 ? pilha[^1] : "";
            if (trn is not null && pai == "STMTTRN")
            {
                trn[nome] = valor;
                continue;
            }
            switch (nome)
            {
                case "BANKID" when pai is "BANKACCTFROM": banco = valor; break;
                case "BRANCHID" when pai is "BANKACCTFROM": agencia = valor; break;
                case "ACCTID" when pai is "BANKACCTFROM" or "CCACCTFROM": conta = valor; break;
                case "DTSTART" when pai == "BANKTRANLIST": dtInicio = Data(valor); break;
                case "DTEND" when pai == "BANKTRANLIST": dtFim = Data(valor); break;
                case "BALAMT" when pai == "LEDGERBAL": saldo = Valor(valor); break;
                case "DTASOF" when pai == "LEDGERBAL": dtSaldo = Data(valor); break;
            }
        }
        if (trn is not null) linhas.Add(Linha(trn));

        if (qtdContas > 1)
            throw new OfxInvalidoException("O arquivo tem extrato de mais de uma conta. Gere um arquivo por conta no internet banking.");
        if (conta.Length == 0)
            throw new OfxInvalidoException("O arquivo não traz o número da conta (ACCTID).");

        return new OfxExtrato(banco, agencia, conta, dtInicio, dtFim, saldo, dtSaldo, linhas);
    }

    private static OfxLinha Linha(Dictionary<string, string> t)
    {
        string V(string chave) => t.TryGetValue(chave, out var x) ? x.Trim() : "";
        var tipo = V("TRNTYPE").ToUpperInvariant();
        var data = Data(V("DTPOSTED")) ?? throw new OfxInvalidoException("Lançamento do extrato sem data válida (DTPOSTED).");
        var valor = Valor(V("TRNAMT")) ?? throw new OfxInvalidoException("Lançamento do extrato sem valor válido (TRNAMT).");
        if (valor > 0 && TiposDebito.Contains(tipo))
            valor = -valor;
        var memo = V("MEMO");
        var nome = V("NAME");
        var historico = memo.Length == 0 ? nome
                      : nome.Length == 0 || memo.Contains(nome, StringComparison.OrdinalIgnoreCase) ? memo
                      : memo + " - " + nome;
        var documento = V("CHECKNUM").Length > 0 ? V("CHECKNUM") : V("REFNUM");
        return new OfxLinha(V("FITID"), data, valor, tipo, Cortar(documento, 40), Cortar(historico, 255));
    }

    private static DateOnly? Data(string texto)
    {
        var d = texto.Trim();
        if (d.Length < 8) return null;
        return DateOnly.TryParseExact(d[..8], "yyyyMMdd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var r) ? r : null;
    }

    private static decimal? Valor(string texto)
    {
        var v = texto.Trim().Replace(" ", "");
        if (v.Length == 0) return null;
        if (v.Contains(',') && v.Contains('.'))
            v = v.Replace(".", "").Replace(',', '.');
        else if (v.Contains(','))
            v = v.Replace(',', '.');
        return decimal.TryParse(v, NumberStyles.AllowLeadingSign | NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var r)
            ? Math.Round(r, 2, MidpointRounding.AwayFromZero) : null;
    }

    private static string Cortar(string texto, int tamanho) => texto.Length <= tamanho ? texto : texto[..tamanho];
}
