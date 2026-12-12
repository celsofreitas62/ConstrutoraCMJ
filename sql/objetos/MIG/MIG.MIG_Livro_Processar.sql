/*******************************************************************************
  Objeto      : [MIG].[MIG_Livro_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 12/12/2026
  Descrição   : Livro caixa contábil na migração (P02g M2b2, aprovado pelo Celso
                em 12/12/2026). Para cada empresa de MIG.DePara_Livro:
                1) saldo de abertura (FIN.Livro_Abertura, ORIGEM MIGRACAO, da
                   empresa) no dia seguinte ao corte = SALDO_CORTE (saldo oficial
                   da Renata) ou, se vazio, o calculado do Access;
                2) FIN.Livro_Linha_Migrada = linhas do livro do Access depois
                   do corte até @MigradoAte (integradas e pagas da EmpVinculada;
                   conta pelo CODIGO_ACCESS, contas de sistema e sem de-para =
                   "Caixa contábil" da empresa; parceiro e histórico pelo
                   código do Access; SomenteIntegracao = SO_CONTABIL);
                3) parâmetros FIN_LIVRO_MIGRADO_ATE = @MigradoAte e
                   FIN_LIVRO_AUTO_DESDE = @MigradoAte + 1.
                Devolve a conferência por empresa e mês (Access × livro) e
                por empresa (saldo do Access no corte × saldo usado).
                @MigradoAte vazio = último pagamento do Access até hoje.
                @Simular = 1: só a conferência (desfaz tudo). Refaz do zero a
                cada rodada. Saldo de abertura INFORMADO pela administradora
                não é trocado (aviso na conferência).
  Changelog:
    v1.0 (12/12/2026) - Criação (P02g M2b2).
  Homologação (LOCAL):
    -- EXEC MIG.MIG_Livro_Processar @Simular = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Livro_Processar]
    @MigradoAte  DATE = NULL,
    @Simular     BIT  = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[MIG].[MIG_Livro_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Empresas';
    DECLARE @Caixa      NVARCHAR(60)  = ISNULL(NULLIF(LTRIM(RTRIM(SIS.fn_SIS_Parametro('FIN_LIVRO_CAIXA_CONTABIL'))), N''), N'Caixa contábil');

    BEGIN TRY
        DROP TABLE IF EXISTS #E;
        SELECT d.CODIGO_VINCULADA, d.DT_CORTE, d.SALDO_CORTE, e.ID_EMPRESA,
               (SELECT TOP 1 k.ID_CONTA FROM BANCO.Conta k WHERE k.ID_EMPRESA = e.ID_EMPRESA AND k.DESCRICAO = @Caixa ORDER BY k.ID_CONTA) AS ID_CAIXA
        INTO #E
        FROM MIG.DePara_Livro d
        INNER JOIN CAD.Empresa e ON e.CNPJ = d.CNPJ;

        IF EXISTS (SELECT 1 FROM #E WHERE ID_CAIXA IS NULL)
            THROW 50001, N'Empresa do livro sem a conta "Caixa contábil" (rode a migração do movimento antes).', 1;

        SET @EtapaAtual = 'Linhas do Access';
        DROP TABLE IF EXISTS #A;
        SELECT TRY_CONVERT(INT, t.NumMovimento) AS NUM, TRY_CONVERT(INT, t.EmpVinculada) AS VINC,
               TRY_CONVERT(DATE, t.DataPagto) AS DATA,
               CAST(ROUND(ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorCredito), 0) - ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0), 2) AS DECIMAL(18,2)) AS VALOR,
               ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorCredito), 0) - ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0) AS VALOR4,
               TRY_CONVERT(INT, t.ContaFinanceira) AS CONTA_ACCESS, TRY_CONVERT(INT, t.CodigoParceiro) AS PARCEIRO_ACCESS,
               TRY_CONVERT(INT, t.CodHistorico) AS HIST_ACCESS,
               CAST(LEFT(ISNULL(t.NumDoc, N''), 40) AS NVARCHAR(40)) AS DOCUMENTO,
               CAST(LEFT(ISNULL(t.Complemento, N''), 300) AS NVARCHAR(300)) AS COMPLEMENTO,
               CAST(CASE WHEN t.SomenteIntegracao = 'True' THEN 'SO_CONTABIL' ELSE 'COMPLETA' END AS VARCHAR(12)) AS INTEGRACAO,
               t.F
        INTO #A
        FROM (SELECT NumMovimento, EmpVinculada, DataPagto, ValorCredito, ValorDebito, ContaFinanceira, CodigoParceiro, CodHistorico, NumDoc, Complemento, SomenteIntegracao, Integracao, 1 AS F
              FROM MIG.Access_Movimento
              UNION ALL
              SELECT NumMovimento, EmpVinculada, DataPagto, ValorCredito, ValorDebito, ContaFinanceira, CodigoParceiro, CodHistorico, NumDoc, Complemento, SomenteIntegracao, Integracao, 2
              FROM MIG.Access_ArquivoMorto) t
        WHERE t.Integracao = 'True' AND TRY_CONVERT(DATE, t.DataPagto) IS NOT NULL
          AND TRY_CONVERT(INT, t.EmpVinculada) IN (SELECT CODIGO_VINCULADA FROM #E);

        IF @MigradoAte IS NULL
            SELECT @MigradoAte = MAX(a.DATA) FROM #A a WHERE a.F = 1 AND a.DATA <= CAST(SYSDATETIME() AS DATE);
        IF @MigradoAte IS NULL
            THROW 50001, N'Não há linhas do livro no Access.', 1;

        BEGIN TRANSACTION;

        SET @EtapaAtual = 'Linhas migradas';
        DELETE g FROM FIN.Livro_Linha_Migrada g WHERE g.ID_EMPRESA IN (SELECT ID_EMPRESA FROM #E);

        INSERT INTO FIN.Livro_Linha_Migrada (ID_EMPRESA, ID_CONTA, DATA, VALOR, ID_PESSOA, DOCUMENTO, HISTORICO_PADRAO, COMPLEMENTO, INTEGRACAO, NUM_ACCESS)
        SELECT e.ID_EMPRESA, ISNULL(k.ID_CONTA, e.ID_CAIXA), a.DATA, a.VALOR, p.ID_PESSOA, a.DOCUMENTO,
               CAST(LEFT(ISNULL(h.Descricao, N''), 80) AS NVARCHAR(80)), a.COMPLEMENTO, a.INTEGRACAO, a.NUM
        FROM #A a
        INNER JOIN #E e ON e.CODIGO_VINCULADA = a.VINC
        LEFT  JOIN BANCO.Conta k ON k.CODIGO_ACCESS = a.CONTA_ACCESS
        OUTER APPLY (SELECT TOP 1 x.ID_PESSOA FROM CAD.Pessoa x WHERE x.CODIGO_ACCESS = a.PARCEIRO_ACCESS ORDER BY x.ID_PESSOA) p
        OUTER APPLY (SELECT TOP 1 y.Descricao FROM MIG.Access_Historico y WHERE TRY_CONVERT(INT, y.CodHistorico) = a.HIST_ACCESS) h
        WHERE a.F = 1 AND a.DATA > e.DT_CORTE AND a.DATA <= @MigradoAte AND a.VALOR <> 0;

        SET @EtapaAtual = 'Saldo de abertura';
        DELETE b FROM FIN.Livro_Abertura b
        WHERE b.ORIGEM = 'MIGRACAO' AND b.ID_CONTA IS NULL AND b.ID_EMPRESA IN (SELECT ID_EMPRESA FROM #E);

        INSERT INTO FIN.Livro_Abertura (ID_EMPRESA, ID_CONTA, DT_ABERTURA, VALOR, ORIGEM, OBSERVACAO)
        SELECT e.ID_EMPRESA, NULL, DATEADD(DAY, 1, e.DT_CORTE),
               ISNULL(e.SALDO_CORTE, CAST(ROUND(ISNULL((SELECT SUM(a.VALOR4) FROM #A a WHERE a.VINC = e.CODIGO_VINCULADA AND a.DATA <= e.DT_CORTE), 0), 2) AS DECIMAL(18,2))),
               'MIGRACAO',
               CAST(N'Saldo do livro em ' + CONVERT(NVARCHAR(10), e.DT_CORTE, 103) + N' (migração do Access'
                    + CASE WHEN e.SALDO_CORTE IS NULL THEN N', calculado)' ELSE N', saldo oficial)' END AS NVARCHAR(400))
        FROM #E e
        WHERE NOT EXISTS (SELECT 1 FROM FIN.Livro_Abertura b WHERE b.ID_EMPRESA = e.ID_EMPRESA AND b.ID_CONTA IS NULL);

        SET @EtapaAtual = 'Parâmetros';
        UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), @MigradoAte, 23) WHERE CHAVE = 'FIN_LIVRO_MIGRADO_ATE';
        UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), DATEADD(DAY, 1, @MigradoAte), 23) WHERE CHAVE = 'FIN_LIVRO_AUTO_DESDE';

        SET @EtapaAtual = 'Conferência';
        SELECT CONVERT(CHAR(10), @MigradoAte, 23) AS MIGRADO_ATE,
               e.ID_EMPRESA, e.CODIGO_VINCULADA,
               CAST(ROUND(ISNULL((SELECT SUM(a.VALOR4) FROM #A a WHERE a.VINC = e.CODIGO_VINCULADA AND a.DATA <= e.DT_CORTE), 0), 2) AS DECIMAL(18,2)) AS SALDO_CORTE_ACCESS,
               b.VALOR AS SALDO_ABERTURA_USADO, b.ORIGEM AS ORIGEM_ABERTURA,
               (SELECT COUNT(*) FROM FIN.Livro_Linha_Migrada g WHERE g.ID_EMPRESA = e.ID_EMPRESA) AS LINHAS_MIGRADAS,
               CAST(b.VALOR + ISNULL((SELECT SUM(g.VALOR) FROM FIN.Livro_Linha_Migrada g WHERE g.ID_EMPRESA = e.ID_EMPRESA), 0) AS DECIMAL(18,2)) AS SALDO_LIVRO_FIM,
               CAST(ROUND(ISNULL((SELECT SUM(a.VALOR4) FROM #A a WHERE a.VINC = e.CODIGO_VINCULADA AND a.DATA <= @MigradoAte), 0), 2) AS DECIMAL(18,2)) AS SALDO_ACCESS_FIM
        FROM #E e
        LEFT JOIN FIN.Livro_Abertura b ON b.ID_EMPRESA = e.ID_EMPRESA AND b.ID_CONTA IS NULL
        ORDER BY e.ID_EMPRESA;

        SELECT e.ID_EMPRESA, FORMAT(a.DATA, 'yyyy-MM') AS MES,
               CAST(SUM(a.VALOR) AS DECIMAL(18,2)) AS ACCESS_MES,
               CAST(ISNULL((SELECT SUM(g.VALOR) FROM FIN.Livro_Linha_Migrada g
                            WHERE g.ID_EMPRESA = e.ID_EMPRESA AND FORMAT(g.DATA, 'yyyy-MM') = FORMAT(a.DATA, 'yyyy-MM')), 0) AS DECIMAL(18,2)) AS LIVRO_MES
        FROM #A a INNER JOIN #E e ON e.CODIGO_VINCULADA = a.VINC
        WHERE a.F = 1 AND a.DATA > e.DT_CORTE AND a.DATA <= @MigradoAte
        GROUP BY e.ID_EMPRESA, FORMAT(a.DATA, 'yyyy-MM')
        ORDER BY 1, 2;

        IF @Simular = 1 ROLLBACK TRANSACTION; ELSE COMMIT TRANSACTION;

        DROP TABLE IF EXISTS #A;
        DROP TABLE IF EXISTS #E;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() <> 50001
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
