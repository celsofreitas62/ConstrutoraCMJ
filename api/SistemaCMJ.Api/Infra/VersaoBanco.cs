﻿// =============================================================================
//  SistemaCMJ.Api - Infra/VersaoBanco.cs
//  Autor     : Celso de Freitas
//  Refatorado: Claude
//  Criação   : 20/11/2026 (fase 3d)
//  Descrição : Programa e banco na mesma versão (CLAUDE.md seção 7, fase 3d).
//              VersaoExigida é a versão do banco que ESTE programa espera; a
//              do banco vem de SIS.fn_SIS_Versao_Banco (gravada pelo MASTER em
//              sql/objetos/SIS/Carga_SIS_Versao.sql).
//              REGRA: toda mudança que vai para o MASTER sobe o número lá e
//              aqui, juntos.
//              Versão diferente: as telas recebem o aviso (só /api/saude
//              responde) e o agendador não roda rotinas nem e-mails. A
//              conferência é refeita a cada minuto: depois de rodar o MASTER,
//              o sistema volta sozinho, sem reiniciar o serviço.
// =============================================================================
namespace SistemaCMJ.Api.Infra;

public sealed class VersaoBanco(Banco banco, ILogger<VersaoBanco> logger)
{
    public const string VersaoExigida = "3.6";   // 3.6: boleto Sicredi pela API, recibo, fechamento contábil, conferência diária, crédito do cliente, renegociação com juros, dados de reajuste, arquivo morto, saldo inicial corrigível, cheque em trânsito, número dos parâmetros, rotinas automáticas, grupos de e-mail e pente fino; 3.5: versão da virada – melhorias da Renata (conciliação, receitas recebidas, aplicações, livro), baixa automática, resumo diário e rotinas; 3.4: versão da virada – custo por plano com receitas, notas fiscais, valor atualizado, só contábil, livro, reajuste com crédito, telas de senha (P44); 3.3: custo por empresa/obra e menu Saídas (P39, P42); 3.2: ajustes do teste da Renata – integração na ficha, vencimento em dia útil, livro caixa igual ao Access desde 31/10 (P02g); 3.1: feriados, ocorrências mensais, reajuste INCC-M, livro caixa contábil, código das telas, Enter, backup por mês (P02f); 3.0: 3.0: tela Módulos e telas, só para teste e telas novas (05/12/2026, P30); 2.9: conciliação pelo OFX, lançar pela linha e regras de classificação (02/12/2026, 04i a 04i5); 2.8: ambiente de teste e referência da venda do Access (28/11/2026, P28b a P28d); 2.7: agenda financeira na tela inicial, preferências e tema claro/escuro (27/11/2026, 04h a 04h4); 2.6: baixa e estorno, transferências, extrato e saldos, fechamento de caixa (27/11/2026, 04g a 04g5); 2.5: contas a pagar e a receber, pendências P27, movimentação do Parceiro e parâmetros de uso (26/11/2026, 04f a 04f2e); 2.4: empresas, contas, centros, plano em árvore e escolha com busca (25/11/2026, 04e); 2.3: Parceiros, tipos, CEP/CNPJ e anexos, P10/P12 (25/11/2026, 04d2); 2.2: Versões e O que há de novo, P22 (25/11/2026, 04c2); 2.1: telas da lixeira, histórico e auditoria (23/11/2026, 04b2); 2.0: desfazer e lixeira, P20 (22/11/2026, 04b); 1.9: Usuários e Perfis (04a)

    private readonly SemaphoreSlim trava = new(1, 1);
    private DateTime conferidaEm = DateTime.MinValue;
    private string versaoAtual = "";
    private bool ok;
    private bool avisouDiferenca;

    public string Atual => versaoAtual;

    /// <summary>true quando o banco está na versão que o programa espera.</summary>
    public async Task<bool> ConferirAsync(CancellationToken ct = default)
    {
        if (DateTime.UtcNow - conferidaEm < TimeSpan.FromMinutes(1))
            return ok;

        await trava.WaitAsync(ct);
        try
        {
            if (DateTime.UtcNow - conferidaEm < TimeSpan.FromMinutes(1))
                return ok;
            try
            {
                versaoAtual = Convert.ToString(await banco.EscalarAsync("SELECT SIS.fn_SIS_Versao_Banco()", null, ct)) ?? "";
            }
            catch (Exception erro) when (erro is not OperationCanceledException)
            {
                // Banco fora do ar ou sem a function (banco antigo): não trava as telas por isso;
                // a falha de conexão aparece nas próprias chamadas e em /api/saude.
                logger.LogWarning(erro, "Não consegui ler a versão do banco");
                versaoAtual = "";
                conferidaEm = DateTime.UtcNow.AddSeconds(-50);   // tenta de novo em 10 s
                ok = false;
                return ok;
            }
            var antes = ok;
            ok = versaoAtual == VersaoExigida;
            conferidaEm = DateTime.UtcNow;
            if (!ok && !avisouDiferenca)
            {
                logger.LogError("Versão do banco diferente da do programa: banco {Atual}, programa precisa da {Exigida}. Rode o MASTER da versão certa.",
                    versaoAtual.Length > 0 ? versaoAtual : "(sem versão)", VersaoExigida);
                avisouDiferenca = true;
            }
            if (ok && (!antes && avisouDiferenca))
            {
                logger.LogInformation("Versão do banco conferida: {Atual}.", versaoAtual);
                avisouDiferenca = false;
            }
            return ok;
        }
        finally
        {
            trava.Release();
        }
    }

    public string Mensagem() =>
        "O banco de dados está na versão " + (versaoAtual.Length > 0 ? versaoAtual : "(sem versão)") +
        " e o programa precisa da versão " + VersaoExigida + ". Peça ao administrador para atualizar o banco (rodar o MASTER).";
}
