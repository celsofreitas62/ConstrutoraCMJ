/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Sem_Dados_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Vendas com parcelas em aberto sem os dados de reajuste (R27c):
                uma linha por lançamento a receber, com a quantidade de
                parcelas, o primeiro e o último vencimento e o total. Aparece
                na tela Reajuste das parcelas de venda, para ninguém esquecer.
                Regra em FIN.fn_FIN_Reajuste_Sem_Dados.
                Permissão: VER em FIN_REAJUSTE. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27c).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Reajuste_Sem_Dados_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Sem_Dados_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Sem_Dados_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os reajustes.', 1;

        SELECT l.ID_LANCAMENTO, l.ID_EMPRESA,
               ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)                      AS EMPRESA,
               ISNULL(CONVERT(NVARCHAR(20), c.CODIGO) + N' - ' + c.DESCRICAO, N'')       AS OBRA,
               ISNULL(pe.NOME, N'')                                                      AS CLIENTE,
               l.HISTORICO, s.QTD_PARCELAS, s.PRIMEIRO_VENCIMENTO, s.ULTIMO_VENCIMENTO, s.TOTAL
        FROM FIN.Lancamento l WITH (NOLOCK)
        CROSS APPLY (SELECT COUNT(*) AS QTD_PARCELAS, MIN(x.DT_VENCIMENTO) AS PRIMEIRO_VENCIMENTO, MAX(x.DT_VENCIMENTO) AS ULTIMO_VENCIMENTO, SUM(x.VALOR) AS TOTAL
                     FROM FIN.fn_FIN_Reajuste_Sem_Dados(l.ID_LANCAMENTO) x) s
        INNER JOIN CAD.Empresa e     WITH (NOLOCK) ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT JOIN CAD.Centro_Custo c WITH (NOLOCK) ON c.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT JOIN CAD.Pessoa pe      WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        WHERE l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
          AND EXISTS (SELECT 1 FROM FIN.Parcela p WITH (NOLOCK) WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL'))
          AND s.QTD_PARCELAS > 0
          AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
        ORDER BY s.PRIMEIRO_VENCIMENTO, l.ID_LANCAMENTO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar as vendas sem os dados de reajuste. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
