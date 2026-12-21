// =============================================================================
//  SistemaCMJ.Api - Infra/SenhaUsuario.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 21/12/2026 (AM-c2, versão 3.6)
//  Descrição : Confere de novo a senha de quem já está no sistema (restaurar
//              backup, retornar do arquivo morto). A procedure recebe só o
//              resultado; a senha nunca vai para o banco nem para o log.
// =============================================================================
namespace SistemaCMJ.Api.Infra;

public static class SenhaUsuario
{
    public static async Task<bool> ConfereAsync(Banco banco, string login, string senha, CancellationToken ct)
    {
        if (senha.Length is 0 or > 128)
            return false;
        var dados = await banco.ExecutarUmaLinhaAsync("SIS.SIS_Usuario_Login_Obter",
            new Dictionary<string, object?> { ["Login"] = login }, null, ct);
        var hash = dados.Bytes("SENHA_HASH");
        var salt = dados.Bytes("SENHA_SALT");
        var iteracoes = dados.Int("SENHA_ITERACOES") ?? 0;
        if (hash is { Length: 32 } && salt is { Length: >= 16 } && iteracoes >= Seguranca.IteracoesMinimas
            && dados.Texto("SENHA_ALGORITMO") == Seguranca.Algoritmo)
            return Seguranca.SenhaConfere(senha, salt, iteracoes, hash);
        Seguranca.SimularConferencia(senha, Seguranca.IteracoesMinimas);
        return false;
    }
}
