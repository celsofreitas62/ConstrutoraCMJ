// =============================================================================
//  SistemaCMJ.Api - Ferramentas/CredenciaisSicredi.Menu.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b1)
//  Revisão   : 24/12/2026 (B7g1) - as chaves também são por empresa: o Sicredi
//              exige uma aplicação por CNPJ.
//  Descrição : Menu do cadastro das credenciais do Sicredi (ver
//              CredenciaisSicredi.cs). Só depende do cofre: os testes
//              (testes/telas/CofreTestes.cs) respondem no lugar da pessoa.
// =============================================================================
using System.Runtime.Versioning;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Ferramentas;

public sealed record ContaSicredi(string Empresa, string Cooperativa, string Beneficiario);

/// <summary>Uma das três credenciais de cada empresa: como se chama, quando foi guardada e como guardar (vazio apaga).</summary>
internal sealed record TipoCredencial(string Nome, Func<CofreSicredi, ContaSicredi, DateTime?> Em, Func<CofreSicredi, ContaSicredi, string, string> Guardar);

[SupportedOSPlatform("windows")]
public static partial class CredenciaisSicredi
{
    private static readonly TipoCredencial ChaveTeste = new("chave de testes",
        (cofre, c) => cofre.ChaveEm(CofreSicredi.Teste, c.Cooperativa, c.Beneficiario),
        (cofre, c, valor) => cofre.GuardarChave(CofreSicredi.Teste, c.Cooperativa, c.Beneficiario, valor));
    private static readonly TipoCredencial ChaveProducao = new("chave de produção",
        (cofre, c) => cofre.ChaveEm(CofreSicredi.Producao, c.Cooperativa, c.Beneficiario),
        (cofre, c, valor) => cofre.GuardarChave(CofreSicredi.Producao, c.Cooperativa, c.Beneficiario, valor));
    private static readonly TipoCredencial CodigoAcesso = new("código de acesso",
        (cofre, c) => cofre.CodigoAcessoEm(CofreSicredi.Producao, c.Cooperativa, c.Beneficiario),
        (cofre, c, valor) => cofre.GuardarCodigoAcesso(CofreSicredi.Producao, c.Cooperativa, c.Beneficiario, valor));

    public static int Menu(CofreSicredi cofre, IReadOnlyList<ContaSicredi> contas, string computador,
                           Func<string, string?> ler, Func<string, string> lerSegredo, Action<string> escrever, Action<string> registrar)
    {
        escrever("");
        escrever("Credenciais do Sicredi - computador " + computador);
        escrever("Use só no servidor oficial. Não mande chave nem código por mensagem, e-mail ou foto.");
        escrever("No portal do Sicredi, cada empresa (CNPJ) tem a sua aplicação e as suas chaves.");
        while (true)
        {
            try
            {
                Situacao(cofre, contas, escrever);
                escrever("");
                escrever("  1  Chave de TESTES de uma empresa (portal do desenvolvedor)");
                escrever("  2  Chave de PRODUÇÃO de uma empresa (portal do desenvolvedor)");
                escrever("  3  Código de acesso de uma empresa (internet banking)");
                escrever("  4  Apagar uma credencial");
                escrever("  0  Sair");
                switch (ler("Escolha: ")?.Trim())
                {
                    case "1": Credencial(cofre, contas, ChaveTeste, false, ler, lerSegredo, escrever, registrar); break;
                    case "2": Credencial(cofre, contas, ChaveProducao, false, ler, lerSegredo, escrever, registrar); break;
                    case "3": Credencial(cofre, contas, CodigoAcesso, false, ler, lerSegredo, escrever, registrar); break;
                    case "4":
                        switch (ler("Apagar: 1 = chave de testes, 2 = chave de produção, 3 = código de acesso, Enter = voltar: ")?.Trim())
                        {
                            case "1": Credencial(cofre, contas, ChaveTeste, true, ler, lerSegredo, escrever, registrar); break;
                            case "2": Credencial(cofre, contas, ChaveProducao, true, ler, lerSegredo, escrever, registrar); break;
                            case "3": Credencial(cofre, contas, CodigoAcesso, true, ler, lerSegredo, escrever, registrar); break;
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
        // As contas dos convênios e as que só existem no arquivo (digitadas, ou de convênio que mudou)
        var todas = contas.Concat(cofre.Contas().Where(g => !contas.Any(c => c.Cooperativa == g.Cooperativa && c.Beneficiario == g.Beneficiario))
            .Select(g => new ContaSicredi("Conta", g.Cooperativa, g.Beneficiario))).ToList();
        escrever("");
        if (todas.Count == 0) escrever("Nenhuma credencial guardada.");
        foreach (var c in todas)
        {
            escrever(Nome(c));
            foreach (var tipo in new[] { ChaveTeste, ChaveProducao, CodigoAcesso })
                escrever("  " + tipo.Nome.PadRight(17) + ": " + (tipo.Em(cofre, c) is { } em ? "cadastro de " + em.ToString("dd/MM/yyyy HH:mm") : "falta"));
        }
    }

    private static string Nome(ContaSicredi c) => c.Empresa + " (cooperativa " + c.Cooperativa + ", beneficiário " + c.Beneficiario + ")";

    private static void Credencial(CofreSicredi cofre, IReadOnlyList<ContaSicredi> contas, TipoCredencial tipo, bool apagar, Func<string, string?> ler, Func<string, string> lerSegredo, Action<string> escrever, Action<string> registrar)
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
        var nome = tipo.Nome + " de " + Nome(conta);
        if (Valor(nome, apagar, tipo.Em(cofre, conta) is not null, ler, lerSegredo, escrever) is not { } valor) return;
        Concluir(tipo.Guardar(cofre, conta, valor), nome, apagar, escrever, registrar);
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
