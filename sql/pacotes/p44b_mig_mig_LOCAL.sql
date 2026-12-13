/*******************************************************************************
  Pacote      : P44b - notas fiscais recebidas do Access na migracao (MIG_Nota_Fiscal_Processar); so migracao
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 13/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p44b ja rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : EXEC MIG.MIG_Nota_Fiscal_Processar (conferencia por obra).
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/MIG.MIG_Nota_Fiscal_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Nota_Fiscal_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Notas fiscais recebidas na migração (P44b / P46; mesma solução
                do custo por empresa/obra, P39b). Para cada EmpVinculada do
                Access com centro de custo no de-para (MIG.DePara_Centro):
                1) FIN.Nota_Fiscal_Migrada = movimentos do Access (atual e
                   arquivo morto) com a regra do relatório "Notas Fiscais
                   Periodo": "Referente nota fiscal" preenchido, Integracao,
                   débito <> 0, parceiro <> 1 (N/A), data do movimento até
                   @MigradoAte; parceiro pelo de-para (nome do Access quando
                   não há);
                2) parâmetro FIN_NF_MIGRADO_ATE = @MigradoAte.
                @MigradoAte vazio = o mesmo corte do custo (FIN_CUSTO_MIGRADO_ATE),
                do livro (FIN_LIVRO_MIGRADO_ATE) ou, sem eles, o último
                movimento do Access até hoje. Refaz do zero a cada rodada.
                Devolve a conferência por obra (Access × migrado) e as
                EmpVinculadas com notas que ficaram de fora (sem centro).
                @Simular = 1: só a conferência (desfaz tudo).
  Changelog:
    v1.0 (13/12/2026) - Criação (P44b).

  Homologação (ensaio SISTEMACMJ):
    -- EXEC MIG.MIG_Nota_Fiscal_Processar @Simular = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Nota_Fiscal_Processar]
    @MigradoAte  DATE = NULL,
    @Simular     BIT  = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[MIG].[MIG_Nota_Fiscal_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Corte';

    BEGIN TRY
        IF @MigradoAte IS NULL
            SET @MigradoAte = TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_CUSTO_MIGRADO_ATE'), N''))), N''), 23);
        IF @MigradoAte IS NULL
            SET @MigradoAte = TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_MIGRADO_ATE'), N''))), N''), 23);
        IF @MigradoAte IS NULL
            SELECT @MigradoAte = MAX(TRY_CONVERT(DATE, m.DataMovto))
            FROM MIG.Access_Movimento m
            WHERE TRY_CONVERT(DATE, m.DataMovto) <= CAST(SYSDATETIME() AS DATE);
        IF @MigradoAte IS NULL
            THROW 50001, N'Não há movimentos no Access.', 1;

        SET @EtapaAtual = 'Linhas do Access';
        DROP TABLE IF EXISTS #A;
        SELECT TRY_CONVERT(INT, t.NumMovimento) AS NUM, TRY_CONVERT(INT, t.EmpVinculada) AS VINC,
               TRY_CONVERT(DATE, t.DataMovto) AS DT_MOVIMENTO, TRY_CONVERT(DATE, t.DataVencto) AS DT_VENCIMENTO, TRY_CONVERT(DATE, t.DataPagto) AS DT_PAGAMENTO,
               CAST(LEFT(LTRIM(RTRIM(t.ReferenteNotaFiscal)), 60) AS NVARCHAR(60)) AS NOTA_FISCAL,
               TRY_CONVERT(INT, t.CodigoParceiro) AS PARCEIRO_ACCESS,
               ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0) AS VALOR4
        INTO #A
        FROM (SELECT NumMovimento, EmpVinculada, DataMovto, DataVencto, DataPagto, ReferenteNotaFiscal, CodigoParceiro, ValorDebito, Integracao
              FROM MIG.Access_Movimento
              UNION ALL
              SELECT NumMovimento, EmpVinculada, DataMovto, DataVencto, DataPagto, ReferenteNotaFiscal, CodigoParceiro, ValorDebito, Integracao
              FROM MIG.Access_ArquivoMorto) t
        WHERE LTRIM(RTRIM(ISNULL(t.ReferenteNotaFiscal, N''))) <> N''
          AND ISNULL(t.Integracao, N'') = N'True'
          AND ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0) <> 0
          AND ISNULL(TRY_CONVERT(INT, t.CodigoParceiro), 0) <> 1
          AND TRY_CONVERT(DATE, t.DataMovto) <= @MigradoAte;

        DROP TABLE IF EXISTS #V;
        SELECT DISTINCT a.VINC, d.ID_CENTRO_CUSTO,
               CAST(ISNULL((SELECT TOP (1) v.NomeVinculada FROM MIG.Access_EmpVinculada v WHERE TRY_CONVERT(INT, v.CodigoVinculada) = a.VINC), N'') AS NVARCHAR(150)) AS NOME
        INTO #V
        FROM #A a
        LEFT JOIN MIG.DePara_Centro d ON d.CODIGO_VINCULADA = a.VINC;

        BEGIN TRANSACTION;

            SET @EtapaAtual = 'Linhas migradas';
            DELETE FROM FIN.Nota_Fiscal_Migrada;

            INSERT INTO FIN.Nota_Fiscal_Migrada (ID_CENTRO_CUSTO, DT_MOVIMENTO, DT_VENCIMENTO, DT_PAGAMENTO, NOTA_FISCAL, ID_PESSOA, PARCEIRO,
                                                 VALOR, VALOR_EXATO, NUM_ACCESS, VINCULADA_ACCESS)
            SELECT v.ID_CENTRO_CUSTO, a.DT_MOVIMENTO, a.DT_VENCIMENTO, a.DT_PAGAMENTO, a.NOTA_FISCAL, p.ID_PESSOA,
                   CAST(LEFT(ISNULL(ap.NomeParceiro, N''), 150) AS NVARCHAR(150)),
                   CAST(ROUND(a.VALOR4, 2) AS DECIMAL(18,2)), a.VALOR4, a.NUM, a.VINC
            FROM #A a
            INNER JOIN #V v ON v.VINC = a.VINC
            OUTER APPLY (SELECT TOP (1) x.ID_PESSOA FROM CAD.Pessoa x WHERE x.CODIGO_ACCESS = a.PARCEIRO_ACCESS ORDER BY x.ID_PESSOA) p
            OUTER APPLY (SELECT TOP (1) y.NomeParceiro FROM MIG.Access_Parceiros y WHERE TRY_CONVERT(INT, y.CodigoParceiro) = a.PARCEIRO_ACCESS) ap
            WHERE v.ID_CENTRO_CUSTO IS NOT NULL
              AND a.DT_MOVIMENTO IS NOT NULL;

            SET @EtapaAtual = 'Parâmetro';
            UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), @MigradoAte, 23) WHERE CHAVE = 'FIN_NF_MIGRADO_ATE';

            SET @EtapaAtual = 'Conferência';
            SELECT CONVERT(CHAR(10), @MigradoAte, 23) AS MIGRADO_ATE, v.VINC AS VINCULADA_ACCESS, v.NOME, v.ID_CENTRO_CUSTO,
                   (SELECT COUNT(*) FROM #A a WHERE a.VINC = v.VINC) AS LINHAS_ACCESS,
                   (SELECT COUNT(*) FROM FIN.Nota_Fiscal_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC) AS LINHAS_MIGRADAS,
                   CAST(ISNULL((SELECT SUM(a.VALOR4) FROM #A a WHERE a.VINC = v.VINC), 0) AS DECIMAL(18,2)) AS ACCESS_TOTAL,
                   CAST(ISNULL((SELECT SUM(g.VALOR_EXATO) FROM FIN.Nota_Fiscal_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC), 0) AS DECIMAL(18,2)) AS MIGRADO_TOTAL,
                   CAST(CASE WHEN v.ID_CENTRO_CUSTO IS NULL THEN N'FORA: sem centro de custo no de-para' ELSE N'' END AS NVARCHAR(60)) AS AVISO
            FROM #V v
            ORDER BY v.VINC;

        IF @Simular = 1 ROLLBACK TRANSACTION; ELSE COMMIT TRANSACTION;

        DROP TABLE IF EXISTS #A;
        DROP TABLE IF EXISTS #V;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #A;
            DROP TABLE IF EXISTS #V;
            IF ERROR_NUMBER() <> 50001
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

PRINT N'Pacote p44b_mig concluído sem erro.';
GO

SET NOEXEC OFF;
GO
