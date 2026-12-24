// =============================================================================
//  SistemaCMJ - testes/telas/CofreTestes.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b1)
//  Descrição : Confere a guarda das credenciais do Sicredi (Infra/CofreSicredi.cs)
//              e o menu (Ferramentas/CredenciaisSicredi.Menu.cs) com valores
//              inventados, numa pasta temporária que é apagada no fim.
//              Devolve quantas conferências passaram; a primeira falha para tudo.
// =============================================================================
using System.Runtime.Versioning;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using SistemaCMJ.Api.Ferramentas;
using SistemaCMJ.Api.Infra;

[SupportedOSPlatform("windows")]
public static class CofreTestes
{
    public static int Rodar()
    {
        var total = 0;
        void Conferir(bool ok, string oque) { if (!ok) throw new Exception("falhou: " + oque); total++; }
        string Recusa(Action acao) { try { acao(); return ""; } catch (CofreSicrediErro erro) { return erro.Message; } }

        const string chave = "11111111-aaaa-bbbb-cccc-222222222222", codigo = "CODIGO-INVENTADO-ORION-98765";
        var pasta = Path.Combine(Path.GetTempPath(), "SisCMJ_cofre_" + Guid.NewGuid().ToString("N"));
        var arquivo = Path.Combine(pasta, "sicredi.cofre");
        using var identidade = WindowsIdentity.GetCurrent();
        var eu = identidade.User!;
        // Conta de serviço que existe em todo Windows, no papel da conta do SisCMJ (o nome muda com o idioma do Windows).
        var contaLocal = new SecurityIdentifier(WellKnownSidType.LocalServiceSid, null).Translate(typeof(NTAccount)).Value;
        CofreSicredi Abrir(string? servico = null) => new(arquivo, servico ?? contaLocal, eu);
        try
        {
            // 1) vazio, guardar, ler por outra instância (como o serviço faz)
            var cofre = Abrir();
            Conferir(cofre.Chave(CofreSicredi.Producao, "0217", "73623") == "" && cofre.ChaveEm(CofreSicredi.Producao, "0217", "73623") is null, "sem arquivo, sem credencial");
            Conferir(cofre.GuardarChave(CofreSicredi.Producao, "0217", "73623", chave) == "", "guardar a chave sem aviso");
            Conferir(cofre.GuardarCodigoAcesso(CofreSicredi.Producao, "0217", "73623", codigo) == "", "guardar o codigo sem aviso");
            var servico = Abrir();
            Conferir(servico.Chave(CofreSicredi.Producao, "0217", "73623") == chave, "ler a chave");
            Conferir(servico.CodigoAcesso(CofreSicredi.Producao, "0217", "73623") == codigo, "ler o codigo");
            Conferir(servico.Chave(CofreSicredi.Teste, "0217", "73623") == "", "ambiente de testes separado");
            Conferir(servico.CodigoAcesso(CofreSicredi.Producao, "0217", "77315") == "", "outra empresa nao tem o codigo");
            Conferir(servico.Chave(CofreSicredi.Producao, "0217", "77315") == "" && servico.ChaveEm(CofreSicredi.Producao, "0217", "77315") is null, "outra empresa nao tem a chave (B7g1)");
            Conferir(servico.Contas() is [("0217", "73623")], "lista das contas");

            // 2) nada legível no arquivo, e nenhum resto ao lado
            var bytes = File.ReadAllBytes(arquivo);
            foreach (var segredo in new[] { chave, codigo, "73623" })
                Conferir(bytes.AsSpan().IndexOf(Encoding.UTF8.GetBytes(segredo)) < 0 && bytes.AsSpan().IndexOf(Encoding.Unicode.GetBytes(segredo)) < 0, "arquivo cifrado");
            Conferir(Directory.GetFiles(pasta).Length == 1, "sem arquivo temporario");

            // 3) permissão: só administradores, SYSTEM, a conta do serviço (leitura) e, no teste, quem roda
            var regras = new FileInfo(arquivo).GetAccessControl().GetAccessRules(true, true, typeof(SecurityIdentifier)).Cast<FileSystemAccessRule>().ToList();
            var admin = new SecurityIdentifier(WellKnownSidType.BuiltinAdministratorsSid, null);
            var system = new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null);
            var local = new SecurityIdentifier(WellKnownSidType.LocalServiceSid, null);
            Conferir(regras.All(r => !r.IsInherited), "nao herda a permissao da pasta");
            Conferir(regras.Select(r => (SecurityIdentifier)r.IdentityReference).ToHashSet().SetEquals([admin, system, local, eu]), "so as contas previstas");
            Conferir(regras.Where(r => r.IdentityReference.Equals(local)).All(r => (r.FileSystemRights & (FileSystemRights.WriteData | FileSystemRights.Delete | FileSystemRights.ChangePermissions)) == 0), "servico so le");
            Conferir(Abrir(@"NT SERVICE\SisCMJ_nao_existe").GuardarChave(CofreSicredi.Teste, "0217", "73623", "chave-de-teste").Contains("não existe"), "avisa se a conta do servico nao existe");

            // 4) trocar e apagar não mexem nas outras; quem já estava aberto vê a mudança
            Conferir(servico.Chave(CofreSicredi.Teste, "0217", "73623") == "chave-de-teste", "ve a mudanca sem reabrir");
            cofre.GuardarChave(CofreSicredi.Producao, "0217", "73623", "outra-chave-inventada");
            Conferir(servico.Chave(CofreSicredi.Producao, "0217", "73623") == "outra-chave-inventada" && servico.CodigoAcesso(CofreSicredi.Producao, "0217", "73623") == codigo, "trocar uma so");
            cofre.GuardarChave(CofreSicredi.Teste, "0217", "73623", "");
            Conferir(servico.Chave(CofreSicredi.Teste, "0217", "73623") == "" && servico.Chave(CofreSicredi.Producao, "0217", "73623").Length > 0, "apagar uma so");

            // 5) recusas
            Conferir(Recusa(() => cofre.GuardarChave(CofreSicredi.Producao, "0217", "73623", "com espaço no meio")).Length > 0, "recusa espaco e acento");
            Conferir(Recusa(() => cofre.GuardarChave(CofreSicredi.Producao, "0217", "73623", "abc")).Length > 0, "recusa curta");
            Conferir(Recusa(() => cofre.GuardarChave("SIMULADOR", "0217", "73623", chave)).Length > 0, "recusa ambiente");
            Conferir(Recusa(() => cofre.GuardarCodigoAcesso(CofreSicredi.Producao, "217", "73623", codigo)).Length > 0, "recusa cooperativa sem o zero");
            Conferir(servico.Chave(CofreSicredi.Producao, "0217", "73623") == "outra-chave-inventada", "recusa nao muda nada");

            // 6) menu, respondendo no lugar da pessoa
            var contas = new[] { new ContaSicredi("Orion", "0217", "73623"), new ContaSicredi("Opera", "0217", "77315") };
            var tela = new List<string>();
            var registro = new List<string>();
            int Menu(string[] respostas, params string[] segredos)
            {
                var r = new Queue<string>(respostas);
                var s = new Queue<string>(segredos);
                tela.Clear();
                var fim = CredenciaisSicredi.Menu(Abrir(), contas, "TESTE", p => { tela.Add(p); return r.Count > 0 ? r.Dequeue() : null; },
                    p => { tela.Add(p); return s.Dequeue(); }, tela.Add, registro.Add);
                Conferir(r.Count == 0 && s.Count == 0, "o menu fez todas as perguntas");
                return fim;
            }
            Conferir(Menu(["3", "2", "0"], "  codigo-inventado-opera  ") == 0 && servico.CodigoAcesso(CofreSicredi.Producao, "0217", "77315") == "codigo-inventado-opera", "menu guarda pelo numero, sem os espacos das pontas");
            Menu(["2", "1", "NAO", "0"]);
            Conferir(servico.Chave(CofreSicredi.Producao, "0217", "73623") == "outra-chave-inventada", "menu so troca com SIM");
            Menu(["2", "1", "SIM", "1", "1", "0"], "chave-producao-nova", "");
            Conferir(servico.Chave(CofreSicredi.Producao, "0217", "73623") == "chave-producao-nova" && servico.Chave(CofreSicredi.Teste, "0217", "73623") == "", "menu troca com SIM; Enter desiste");
            Menu(["1", "2", "0"], "chave-inventada-opera");
            Conferir(servico.Chave(CofreSicredi.Teste, "0217", "77315") == "chave-inventada-opera" && servico.Chave(CofreSicredi.Teste, "0217", "73623") == ""
                  && servico.Chave(CofreSicredi.Producao, "0217", "73623") == "chave-producao-nova", "menu guarda a chave so da empresa escolhida (B7g1)");
            Menu(["3", "", "0217", "94652", "0"], "codigo-inventado-music");
            Conferir(servico.CodigoAcesso(CofreSicredi.Producao, "0217", "94652") == "codigo-inventado-music", "menu aceita os codigos digitados");
            Menu(["4", "3", "2", "SIM", "9", "0"]);
            Conferir(servico.CodigoAcesso(CofreSicredi.Producao, "0217", "77315") == "", "menu apaga");
            Conferir(!tela.Concat(registro).Any(t => t.Contains("inventad") || t.Contains("producao-nova")), "tela e registro sem credencial");
            Conferir(registro.Count == 5, "cada mudanca fica no registro");

            // 7) arquivo estragado ou de outro computador: frase clara, sem detalhe técnico
            File.WriteAllBytes(arquivo, [1, 2, 3, 4, 5]);
            Conferir(Recusa(() => servico.Chave(CofreSicredi.Producao, "0217", "73623")).Contains("outro computador"), "arquivo que nao abre");
            Conferir(Menu(["NAO"]) == 1 && File.Exists(arquivo), "sem SIM, nao mexe no arquivo que nao abre");
            Conferir(Menu(["SIM", "0"]) == 0 && File.Exists(arquivo + ".antigo") && servico.Chave(CofreSicredi.Producao, "0217", "73623") == "", "com SIM, separa e comeca outro");
        }
        finally
        {
            if (Directory.Exists(pasta)) Directory.Delete(pasta, true);
        }
        return total;
    }
}
