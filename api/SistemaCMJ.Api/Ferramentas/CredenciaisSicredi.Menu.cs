// =============================================================================
//  SistemaCMJ.Api - Ferramentas/CredenciaisSicredi.Menu.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b1)
//  Descrição : Menu do cadastro das credenciais do Sicredi (ver
//              CredenciaisSicredi.cs). Só depende do cofre: os testes
//              (testes/telas/CofreTestes.cs) respondem no lugar da pessoa.
// =============================================================================
using System.Runtime.Versioning;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Ferramentas;

public sealed record ContaSicredi(string Empresa, string Cooperativa, string Beneficiario);

[SupportedOSPlatform("windows")]
public static partial class CredenciaisSicredi
{
    public static int Menu(CofreSicredi cofre, IReadOnlyList<ContaSicredi> contas, string computador,
                           Func<string, string?> ler, Func<string, string> lerSegredo, Action<string> escrever, Action<string> registrar)
    {
        escrever("");
        escrever("Credenciais do Sicredi - computador " + computador);
        escrever("Use só no servidor oficial. Não mande chave nem código por mensagem, e-mail ou foto.");
        while (true)
        {
            try
            {
                Situacao(cofre, contas, escrever);
                escrever("");
                escrever("  1  Chave de TESTES (portal do desenvolvedor)");
                escrever("  2  Chave de PRODUÇÃO (portal do desenvolvedor)");
                escrever("  3  Código de acesso de uma empresa (internet banking)");
                escrever("  4  Apagar uma credencial");
                escrever("  0  Sair");
                switch (ler("Escolha: ")?.Trim())
                {
                    case "1": Chave(cofre, CofreSicredi.Teste, false, ler, lerSegredo, escrever, registrar); break;
                    case "2": Chave(cofre, CofreSicredi.Producao, false, ler, lerSegredo, escrever, registrar); break;
                    case "3": Codigo(cofre, contas, false, ler, lerSegredo, escrever, registrar); break;
                    case "4":
                        switch (ler("Apagar: 1 = chave de testes, 2 = chave de produção, 3 = código de uma empresa, Enter = voltar: ")?.Trim())
                        {
                            case "1": Chave(cofre, CofreSicredi.Teste, true, ler, lerSegredo, escrever, registrar); break;
                            case "2": Chave(cofre, CofreSicredi.Producao, true, ler, lerSegredo, escrever, registrar); break;
                            case "3": Codigo(cofre, contas, true, ler, lerSegredo, escrever, registrar); break;
                        }
                        break;
                    case "0" or null: return 0;
                    default: escrever("Escolha um número da lista."); break;
                }
            }
            catch (CofreSicrediErro erro)
            {
                escrever("");
                escrever("ATENÇÃO: " + erro.Message);
                if (!File.Exists(cofre.Arquivo) || ler("Começar um arquivo novo? O atual fica guardado ao lado. Digite SIM: ")?.Trim() != "SIM") return 1;
                File.Move(cofre.Arquivo, cofre.Arquivo + ".antigo", overwrite: true);
                registrar("Credenciais do Sicredi: arquivo que não abria foi separado; começou um novo.");
            }
        }
    }

    private static void Situacao(CofreSicredi cofre, IReadOnlyList<ContaSicredi> contas, Action<string> escrever)
    {
        static string Quando(DateTime? em) => em is { } d ? "guardada em " + d.ToString("dd/MM/yyyy HH:mm") : "falta";
        escrever("");
        escrever("Chave de testes  : " + Quando(cofre.ChaveEm(CofreSicredi.Teste)));
        escrever("Chave de produção: " + Quando(cofre.ChaveEm(CofreSicredi.Producao)));
        escrever("Códigos de acesso (produção):");
        foreach (var c in contas)
            escrever("  " + Nome(c) + ": " + (cofre.CodigoAcessoEm(CofreSicredi.Producao, c.Cooperativa, c.Beneficiario) is { } em ? "guardado em " + em.ToString("dd/MM/yyyy HH:mm") : "falta"));
        var fora = cofre.Contas(CofreSicredi.Producao).Where(g => !contas.Any(c => c.Cooperativa == g.Cooperativa && c.Beneficiario == g.Beneficiario)).ToList();
        foreach (var g in fora)
            escrever("  cooperativa " + g.Cooperativa + ", beneficiário " + g.Beneficiario + ": guardado em " + g.Em.ToString("dd/MM/yyyy HH:mm"));
        if (contas.Count == 0 && fora.Count == 0) escrever("  nenhum");
    }

    private static string Nome(ContaSicredi c) => c.Empresa + " (cooperativa " + c.Cooperativa + ", beneficiário " + c.Beneficiario + ")";

    private static void Chave(CofreSicredi cofre, string ambiente, bool apagar, Func<string, string?> ler, Func<string, string> lerSegredo, Action<string> escrever, Action<string> registrar)
    {
        var nome = ambiente == CofreSicredi.Teste ? "chave de testes" : "chave de produção";
        if (Valor(nome, apagar, cofre.ChaveEm(ambiente) is not null, ler, lerSegredo, escrever) is not { } valor) return;
        Concluir(cofre.GuardarChave(ambiente, valor), nome, apagar, escrever, registrar);
    }

    private static void Codigo(CofreSicredi cofre, IReadOnlyList<ContaSicredi> contas, bool apagar, Func<string, string?> ler, Func<string, string> lerSegredo, Action<string> escrever, Action<string> registrar)
    {
        for (var i = 0; i < contas.Count; i++) escrever("  " + (i + 1) + "  " + Nome(contas[i]));
        ContaSicredi conta;
        var resposta = contas.Count == 0 ? "" : ler("Número da empresa (Enter = digitar os códigos): ")?.Trim() ?? "";
        if (resposta.Length > 0)
        {
            if (!int.TryParse(resposta, out var n) || n < 1 || n > contas.Count) { escrever("Número fora da lista."); return; }
            conta = contas[n - 1];
        }
        else
        {
            var cooperativa = ler("Cooperativa (4 números): ")?.Trim() ?? "";
            var beneficiario = ler("Beneficiário (5 números): ")?.Trim() ?? "";
            if (cooperativa.Length != 4 || beneficiario.Length != 5 || !(cooperativa + beneficiario).All(char.IsAsciiDigit))
            {
                escrever("Cooperativa tem 4 números e beneficiário tem 5. Nada foi gravado.");
                return;
            }
            conta = new ContaSicredi("Conta", cooperativa, beneficiario);
        }
        var nome = "código de acesso de " + Nome(conta);
        var tem = cofre.CodigoAcessoEm(CofreSicredi.Producao, conta.Cooperativa, conta.Beneficiario) is not null;
        if (Valor(nome, apagar, tem, ler, lerSegredo, escrever) is not { } valor) return;
        Concluir(cofre.GuardarCodigoAcesso(CofreSicredi.Producao, conta.Cooperativa, conta.Beneficiario, valor), nome, apagar, escrever, registrar);
    }

    /// <summary>O valor a guardar; vazio = apagar; nulo = desistiu ou não serve.</summary>
    private static string? Valor(string nome, bool apagar, bool tem, Func<string, string?> ler, Func<string, string> lerSegredo, Action<string> escrever)
    {
        if (apagar)
        {
            if (!tem) { escrever("Não há " + nome + " para apagar."); return null; }
            if (ler("Apagar " + nome + "? Digite SIM: ")?.Trim() == "SIM") return "";
            escrever("Nada foi apagado.");
            return null;
        }
        if (tem && ler("Já existe " + nome + ". Trocar? Digite SIM: ")?.Trim() != "SIM") { escrever("Nada mudou."); return null; }
        var valor = lerSegredo("Cole ou digite (" + nome + "), Enter para desistir: ").Trim();
        if (valor.Length == 0) { escrever("Nada mudou."); return null; }
        if (CofreSicredi.Conferir(valor) is { Length: > 0 } recusa) { escrever(recusa + " Nada foi gravado."); return null; }
        escrever(valor.Length + " caracteres recebidos.");
        return valor;
    }

    private static void Concluir(string aviso, string nome, bool apagar, Action<string> escrever, Action<string> registrar)
    {
        escrever(apagar ? "Apagado: " + nome + "." : "Guardado: " + nome + ".");
        if (aviso.Length > 0) escrever("ATENÇÃO: " + aviso);
        registrar("Credenciais do Sicredi: " + (apagar ? "apagado: " : "guardado: ") + nome + ".");
    }
}
