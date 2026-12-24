// =============================================================================
//  SistemaCMJ.Api - Infra/CofreSicredi.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b1)
//  Revisão   : 24/12/2026 (B7g1) - chave do sistema (x-api-key) por empresa: o
//              Sicredi exige uma aplicação por CNPJ.
//  Descrição : Guarda das credenciais da API do Sicredi (regra 5 aprovada pelo
//              Celso: só no servidor, protegidas pelo Windows; nunca no banco,
//              nas telas, no Git ou no registro).
//                Arquivo : %ProgramData%\SisCMJ\sicredi.cofre
//                          (outro caminho em Sicredi:ArquivoCofre);
//                Proteção: o conteúdo inteiro é cifrado pelo Windows (DPAPI, chave
//                          DESTE computador: copiado para outro, não abre) e o
//                          arquivo só pode ser lido pelos administradores e pela
//                          conta do serviço. A chave é do computador, e não da
//                          pessoa, porque quem digita (Celso) e quem usa (serviço)
//                          são contas diferentes do Windows: por isso a permissão
//                          do arquivo faz parte da proteção.
//                Conteúdo: de cada empresa (cooperativa + beneficiário), a chave do
//                          sistema (x-api-key), uma por ambiente, e o código de acesso.
//              O arquivo é lido de novo quando muda: trocar uma credencial não
//              pede reiniciar o serviço. Quem grava é o Ferramentas/CredenciaisSicredi.cs.
//              Nenhuma mensagem de erro daqui traz credencial.
// =============================================================================
using System.Runtime.Versioning;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Configuration;

namespace SistemaCMJ.Api.Infra;

/// <summary>Problema no cofre, com frase pronta para mostrar (nunca traz credencial).</summary>
public sealed class CofreSicrediErro(string mensagem) : Exception(mensagem);

[SupportedOSPlatform("windows")]
public sealed class CofreSicredi(string arquivo, string? contaServico = null, SecurityIdentifier? contaExtra = null) : ICredenciaisSicredi
{
    public const string Teste = SicrediConta.Teste;
    public const string Producao = SicrediConta.Producao;

    // Separa este arquivo de qualquer outro dado cifrado no mesmo computador. Não é segredo.
    private static readonly byte[] Uso = Encoding.UTF8.GetBytes("SisCMJ.CofreSicredi.v1");

    private sealed class Item
    {
        public string Valor { get; set; } = "";
        public DateTime Em { get; set; }
    }

    private sealed class Conteudo
    {
        public Dictionary<string, Item> Itens { get; set; } = [];
    }

    private readonly object trava = new();
    private Conteudo? lido;
    private (DateTime Quando, long Tamanho) lidoDe;   // a data sozinha não basta: duas gravações podem cair no mesmo instante

    public string Arquivo => arquivo;

    public static string Caminho(IConfiguration configuracao) =>
        configuracao["Sicredi:ArquivoCofre"] is { } outro && !string.IsNullOrWhiteSpace(outro)
            ? Environment.ExpandEnvironmentVariables(outro)
            : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "SisCMJ", "sicredi.cofre");

    // ------------------------------------------------------------------ leitura
    /// <summary>Chave do sistema (x-api-key) da empresa no ambiente; vazio = não cadastrada.</summary>
    public string Chave(string ambiente, string cooperativa, string beneficiario) => Valor(NomeChave(ambiente, cooperativa, beneficiario));

    /// <summary>Código de acesso da conta; vazio = não cadastrado.</summary>
    public string CodigoAcesso(string ambiente, string cooperativa, string beneficiario) => Valor(NomeCodigo(ambiente, cooperativa, beneficiario));

    public DateTime? ChaveEm(string ambiente, string cooperativa, string beneficiario) => Em(NomeChave(ambiente, cooperativa, beneficiario));
    public DateTime? CodigoAcessoEm(string ambiente, string cooperativa, string beneficiario) => Em(NomeCodigo(ambiente, cooperativa, beneficiario));

    /// <summary>Contas com alguma credencial guardada (sem as credenciais).</summary>
    public IReadOnlyList<(string Cooperativa, string Beneficiario)> Contas()
    {
        lock (trava)
            return Ler().Itens.Keys.Select(nome => nome.Split('|')).Where(p => p.Length == 4)
                .Select(p => (p[2], p[3])).Distinct()
                .OrderBy(c => c.Item1, StringComparer.Ordinal).ThenBy(c => c.Item2, StringComparer.Ordinal).ToList();
    }

    // ----------------------------------------------------------------- gravação
    /// <summary>Guarda a chave da empresa no ambiente; vazio apaga. Devolve aviso (vazio = tudo certo).</summary>
    public string GuardarChave(string ambiente, string cooperativa, string beneficiario, string valor) =>
        Guardar(NomeChave(ambiente, cooperativa, beneficiario), valor);

    /// <summary>Guarda o código de acesso da conta; vazio apaga. Devolve aviso (vazio = tudo certo).</summary>
    public string GuardarCodigoAcesso(string ambiente, string cooperativa, string beneficiario, string valor) =>
        Guardar(NomeCodigo(ambiente, cooperativa, beneficiario), valor);

    /// <summary>Confere o que foi digitado ou colado. Vazio = pode guardar.</summary>
    public static string Conferir(string valor) =>
        valor.Length < 6 ? "Curto demais: confira se copiou tudo."
        : valor.Length > 500 ? "Comprido demais: confira o que foi colado."
        : valor.Any(c => c <= ' ' || c > '~') ? "Tem espaço, acento ou outro caractere que não faz parte: copie de novo."
        : "";

    // ------------------------------------------------------------------ interno
    private static string Ambiente(string ambiente) =>
        ambiente is Teste or Producao ? ambiente : throw new CofreSicrediErro("Ambiente do Sicredi inválido.");

    private static string NomeChave(string ambiente, string cooperativa, string beneficiario) => Nome("CHAVE", ambiente, cooperativa, beneficiario);

    private static string NomeCodigo(string ambiente, string cooperativa, string beneficiario) => Nome("CODIGO", ambiente, cooperativa, beneficiario);

    private static string Nome(string tipo, string ambiente, string cooperativa, string beneficiario) =>
        cooperativa.Length == 4 && beneficiario.Length == 5 && (cooperativa + beneficiario).All(char.IsAsciiDigit)
            ? tipo + "|" + Ambiente(ambiente) + "|" + cooperativa + "|" + beneficiario
            : throw new CofreSicrediErro("Cooperativa tem 4 números e beneficiário tem 5.");

    private string Valor(string nome) { lock (trava) return Ler().Itens.TryGetValue(nome, out var i) ? i.Valor : ""; }
    private DateTime? Em(string nome) { lock (trava) return Ler().Itens.TryGetValue(nome, out var i) ? i.Em : null; }

    private Conteudo Ler()
    {
        try
        {
            if (!File.Exists(arquivo)) { lido = null; return new Conteudo(); }
            var de = (File.GetLastWriteTimeUtc(arquivo), new FileInfo(arquivo).Length);
            if (lido is not null && de == lidoDe) return lido;
            var claro = ProtectedData.Unprotect(File.ReadAllBytes(arquivo), Uso, DataProtectionScope.LocalMachine);
            try { lido = JsonSerializer.Deserialize<Conteudo>(claro) ?? new Conteudo(); }
            finally { CryptographicOperations.ZeroMemory(claro); }
            lidoDe = de;
            return lido;
        }
        catch (Exception erro) when (erro is CryptographicException or JsonException)
        {
            lido = null;
            throw new CofreSicrediErro("As credenciais do Sicredi não abrem: o arquivo veio de outro computador ou está estragado. Cadastre de novo pelo configurar_sicredi.cmd.");
        }
        catch (Exception erro) when (erro is IOException or UnauthorizedAccessException)
        {
            lido = null;
            throw new CofreSicrediErro("O arquivo das credenciais do Sicredi não pôde ser lido (" + erro.GetType().Name + "). Confira a permissão da pasta de configuração do SisCMJ.");
        }
    }

    private string Guardar(string nome, string valor)
    {
        if (valor.Length > 0 && Conferir(valor) is { Length: > 0 } recusa) throw new CofreSicrediErro(recusa);
        lock (trava)
        {
            var atual = Ler();
            var novo = new Conteudo { Itens = new Dictionary<string, Item>(atual.Itens) };
            if (valor.Length == 0) novo.Itens.Remove(nome);
            else novo.Itens[nome] = new Item { Valor = valor, Em = DateTime.Now };
            var aviso = Gravar(novo);
            lido = null;   // a próxima leitura vem do arquivo: confere que ele abre
            return aviso;
        }
    }

    /// <summary>Grava ao lado, já com a permissão fechada, e só então troca: queda no meio não estraga o arquivo em uso.</summary>
    private string Gravar(Conteudo conteudo)
    {
        var aviso = "";
        var permissao = new FileSecurity();
        permissao.SetAccessRuleProtection(isProtected: true, preserveInheritance: false);
        void Dar(IdentityReference quem, FileSystemRights direito) => permissao.AddAccessRule(new FileSystemAccessRule(quem, direito, AccessControlType.Allow));
        Dar(new SecurityIdentifier(WellKnownSidType.BuiltinAdministratorsSid, null), FileSystemRights.FullControl);
        Dar(new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null), FileSystemRights.FullControl);
        if (contaExtra is not null) Dar(contaExtra, FileSystemRights.FullControl);
        if (!string.IsNullOrEmpty(contaServico))
        {
            try { Dar(new NTAccount(contaServico).Translate(typeof(SecurityIdentifier)), FileSystemRights.Read); }
            catch (IdentityNotMappedException) { aviso = "A conta " + contaServico + " não existe neste computador: o serviço do SisCMJ não vai conseguir ler as credenciais."; }
        }

        var claro = JsonSerializer.SerializeToUtf8Bytes(conteudo);
        byte[] cifrado;
        try { cifrado = ProtectedData.Protect(claro, Uso, DataProtectionScope.LocalMachine); }
        finally { CryptographicOperations.ZeroMemory(claro); }

        var aoLado = arquivo + ".novo";
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(arquivo))!);
        File.Delete(aoLado);
        using (var saida = new FileInfo(aoLado).Create(FileMode.CreateNew, FileSystemRights.Write | FileSystemRights.Read, FileShare.None, 4096, FileOptions.WriteThrough, permissao))
            saida.Write(cifrado);
        File.Move(aoLado, arquivo, overwrite: true);
        return aviso;
    }
}
