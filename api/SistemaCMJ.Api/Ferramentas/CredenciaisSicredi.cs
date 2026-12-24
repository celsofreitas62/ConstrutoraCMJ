// =============================================================================
//  SistemaCMJ.Api - Ferramentas/CredenciaisSicredi.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 23/12/2026 (B7b1)
//  Descrição : Cadastro das credenciais da API do Sicredi, só no próprio
//              servidor, pela janela do instalacao\configurar_sicredi.cmd
//              (como administrador):
//                  SistemaCMJ.Api.exe credenciais-sicredi
//              O que é digitado ou colado aparece como ***, e o que já está
//              guardado nunca é mostrado: só a data. No registro do sistema fica
//              quem mudou o quê, sem a credencial.
//              No desenvolvimento (notebook, rodar.cmd) recusa: lá só existe o
//              simulador (regra 6 aprovada pelo Celso).
//              O menu fica em CredenciaisSicredi.Menu.cs, separado da janela e do
//              banco, para os testes rodarem sem teclado.
// =============================================================================
using System.Security.Principal;
using SistemaCMJ.Api.Infra;

namespace SistemaCMJ.Api.Ferramentas;

public static partial class CredenciaisSicredi
{
    public static async Task<int> RodarAsync(IConfiguration configuracao, bool desenvolvimento, Banco banco, Action<string> registrar)
    {
        if (desenvolvimento)
        {
            Console.WriteLine("Este é o sistema de desenvolvimento: ele só fala com o simulador do Sicredi e não guarda credenciais.");
            return 1;
        }
        using var eu = WindowsIdentity.GetCurrent();
        if (!new WindowsPrincipal(eu).IsInRole(WindowsBuiltInRole.Administrator))
        {
            Console.WriteLine("Rode como administrador: botão direito no configurar_sicredi.cmd > Executar como administrador.");
            return 1;
        }
        if (Console.IsInputRedirected)
        {
            Console.WriteLine("As credenciais só podem ser digitadas ou coladas nesta janela.");
            return 1;
        }

        var cofre = new CofreSicredi(CofreSicredi.Caminho(configuracao), @"NT SERVICE\SisCMJ");
        return Menu(cofre, await ContasAsync(banco), Environment.MachineName,
            p => { Console.Write(p); return Console.ReadLine(); }, SenhaInicial.LerSenha, Console.WriteLine,
            t => registrar(t + " Por " + eu.Name + "."));
    }

    /// <summary>Contas da tela Convênios de cobrança (COB-0002). Sem acesso ao banco, a pessoa digita os códigos.</summary>
    private static async Task<IReadOnlyList<ContaSicredi>> ContasAsync(Banco banco)
    {
        try
        {
            var celso = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Usuario_Login_Obter", new Dictionary<string, object?> { ["Login"] = "celso" }, null);
            var linhas = await banco.ExecutarAsync("COBR.COBR_Convenio_Listar", new Dictionary<string, object?> { ["IdUsuario"] = celso.Int("ID_USUARIO") ?? 0 }, null, CancellationToken.None);
            return linhas.Select(l => new ContaSicredi(l.Texto("EMPRESA"), l.Texto("COOPERATIVA").Trim(), l.Texto("BENEFICIARIO").Trim())).ToList();
        }
        catch (Exception)
        {
            return [];
        }
    }
}
