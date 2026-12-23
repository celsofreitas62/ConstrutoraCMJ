/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Reajuste_Sem_Dados]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas de venda em aberto que ainda não têm os dados de
                reajuste (FIN.Parcela_Reajuste) e por isso ficam fora do
                reajuste do mês, sem aviso (R27c, regra 6 do desenho). Regra
                única: aviso na ficha do lançamento (FIN_Lancamento_Obter) e
                lista na tela do reajuste (FIN_Reajuste_Sem_Dados_Listar).
                É venda o lançamento a receber cuja conta do plano está em
                FIN_REAJUSTE_CONTAS_VENDA (códigos separados por ';'; o código
                do grupo ou subgrupo vale para todas as contas dele; vazio =
                nenhuma, desliga o aviso). Só contábil fica de fora: não é
                conta do cliente. Parcela de valor fixo tem os dados gravados
                (SOFRE_REAJUSTE = 0) e não aparece aqui.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27c).

  Homologação (LOCAL):
    -- SELECT * FROM FIN.fn_FIN_Reajuste_Sem_Dados(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Reajuste_Sem_Dados] (@IdLancamento BIGINT)
RETURNS TABLE
AS
RETURN
(
    SELECT p.ID_PARCELA, p.NUMERO, p.DT_VENCIMENTO, p.VALOR, p.SALDO
    FROM FIN.Lancamento l
    INNER JOIN FIN.Parcela p            ON p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
    INNER JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = l.ID_PLANO_CONTA
    WHERE l.ID_LANCAMENTO = @IdLancamento
      AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
      AND l.INTEGRACAO <> 'SO_CONTABIL'
      AND NOT EXISTS (SELECT 1 FROM FIN.Parcela_Reajuste r WHERE r.ID_PARCELA = p.ID_PARCELA)
      AND EXISTS (SELECT 1 FROM STRING_SPLIT(CAST(ISNULL(SIS.fn_SIS_Parametro('FIN_REAJUSTE_CONTAS_VENDA'), N'') AS NVARCHAR(400)), N';') s
                  WHERE LTRIM(RTRIM(s.value)) <> N''
                    AND (v.CODIGO = LTRIM(RTRIM(s.value)) OR v.CODIGO LIKE LTRIM(RTRIM(s.value)) + N'.%'))
);
GO
