/*******************************************************************************
  Objeto      : [FIN].[FIN_Conferencia_Executar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Roda a conferência diária (P25) e acerta os casos
                guardados: novo entra ABERTO; o que não aparece mais vira
                RESOLVIDO; resolvido que voltou reabre; ignorado só reabre se a
                data ou o valor mudou. Não muda nenhum lançamento.
                Uma por vez (sp_getapplock). Erro sobe para quem chamou.
                Interna: chamada pela rotina e pela tela.
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Conferencia_Executar]
    @Origem      VARCHAR(10)   = 'AGENDA',
    @Usuario     NVARCHAR(100) = N'sistema',
    @Hoje        DATE          = NULL,
    @QtdNovos    INT           = NULL OUTPUT,
    @QtdAbertos  INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Agora DATETIME2(0) = SYSDATETIME();
    DECLARE @Resolvidos INT = 0, @Trava INT, @TranCountEntrada INT = @@TRANCOUNT;
    SET @Hoje = ISNULL(@Hoje, CAST(@Agora AS DATE));

    BEGIN TRY
        DROP TABLE IF EXISTS #Achado;
        CREATE TABLE #Achado (REGRA VARCHAR(20) NOT NULL, ID_REGISTRO BIGINT NOT NULL, ID_EMPRESA INT NULL, DATA DATE NULL, VALOR DECIMAL(18,2) NULL,
                              DESCRICAO NVARCHAR(400) NOT NULL, LINK VARCHAR(200) NOT NULL, PRIMARY KEY (REGRA, ID_REGISTRO));

        IF @TranCountEntrada = 0 BEGIN TRANSACTION;
        EXEC @Trava = sp_getapplock @Resource = N'FIN_Conferencia_Executar', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 60000;
        IF @Trava < 0
            THROW 50001, N'A conferência já está rodando. Espere um minuto e tente de novo.', 1;

        INSERT INTO #Achado (REGRA, ID_REGISTRO, ID_EMPRESA, DATA, VALOR, DESCRICAO, LINK)
        SELECT f.REGRA, f.ID_REGISTRO, f.ID_EMPRESA, f.DATA, f.VALOR, ISNULL(f.DESCRICAO, N''), ISNULL(f.LINK, '')
        FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) f
        OPTION (RECOMPILE);

        -- sumiu dos achados: corrigido, ou a regra/o mês deixou de ser conferido
        UPDATE c
           SET c.SITUACAO = 'RESOLVIDO', c.DT_RESOLVIDO = @Agora, c.DT_ALTERACAO = @Agora, c.USUARIO_ALTERACAO = @Usuario,
               c.RESOLUCAO = CASE WHEN r.LIGADA = 0 OR r.LIGADA IS NULL THEN N'A regra foi desligada.'
                                  WHEN EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = c.ID_EMPRESA AND m.FECHADO = 1 AND m.MES = DATEFROMPARTS(YEAR(c.DATA), MONTH(c.DATA), 1)) THEN N'O mês foi fechado.'
                                  ELSE N'Não aparece mais na conferência.' END
        FROM FIN.Conferencia_Caso c
        LEFT JOIN FIN.fn_FIN_Conferencia_Regras() r ON r.CODIGO = c.REGRA
        WHERE c.SITUACAO = 'ABERTO'
          AND NOT EXISTS (SELECT 1 FROM #Achado a WHERE a.REGRA = c.REGRA AND a.ID_REGISTRO = c.ID_REGISTRO);
        SET @Resolvidos = @@ROWCOUNT;

        -- voltou (resolvido) ou mudou depois de ignorado: reabre como novo
        UPDATE c
           SET c.SITUACAO = 'ABERTO', c.DT_ACHADO = @Agora, c.DT_AVISO = NULL, c.DT_RESOLVIDO = NULL, c.RESOLUCAO = N'', c.DT_IGNORADO = NULL, c.USUARIO_IGNORADO = N'', c.MOTIVO_IGNORADO = N'',
               c.ID_EMPRESA = a.ID_EMPRESA, c.DATA = a.DATA, c.VALOR = a.VALOR, c.DESCRICAO = a.DESCRICAO, c.LINK = a.LINK, c.DT_ALTERACAO = @Agora, c.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Conferencia_Caso c
        INNER JOIN #Achado a ON a.REGRA = c.REGRA AND a.ID_REGISTRO = c.ID_REGISTRO
        WHERE c.SITUACAO = 'RESOLVIDO'
           OR (c.SITUACAO = 'IGNORADO' AND EXISTS (SELECT c.DATA, c.VALOR EXCEPT SELECT a.DATA, a.VALOR));
        SET @QtdNovos = @@ROWCOUNT;

        UPDATE c
           SET c.ID_EMPRESA = a.ID_EMPRESA, c.DATA = a.DATA, c.VALOR = a.VALOR, c.DESCRICAO = a.DESCRICAO, c.LINK = a.LINK, c.DT_ALTERACAO = @Agora, c.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Conferencia_Caso c
        INNER JOIN #Achado a ON a.REGRA = c.REGRA AND a.ID_REGISTRO = c.ID_REGISTRO
        WHERE c.SITUACAO = 'ABERTO'
          AND EXISTS (SELECT c.ID_EMPRESA, c.DATA, c.VALOR, c.DESCRICAO, c.LINK EXCEPT SELECT a.ID_EMPRESA, a.DATA, a.VALOR, a.DESCRICAO, a.LINK);

        INSERT INTO FIN.Conferencia_Caso (REGRA, ID_REGISTRO, ID_EMPRESA, DATA, VALOR, DESCRICAO, LINK, DT_ACHADO, USUARIO_CRIACAO)
        SELECT a.REGRA, a.ID_REGISTRO, a.ID_EMPRESA, a.DATA, a.VALOR, a.DESCRICAO, a.LINK, @Agora, @Usuario
        FROM #Achado a
        WHERE NOT EXISTS (SELECT 1 FROM FIN.Conferencia_Caso c WHERE c.REGRA = a.REGRA AND c.ID_REGISTRO = a.ID_REGISTRO);
        SET @QtdNovos = @QtdNovos + @@ROWCOUNT;

        SET @QtdAbertos = (SELECT COUNT(*) FROM FIN.Conferencia_Caso c WHERE c.SITUACAO = 'ABERTO');
        INSERT INTO FIN.Conferencia_Rodada (DT_RODADA, ORIGEM, USUARIO, QTD_NOVOS, QTD_RESOLVIDOS, QTD_ABERTOS)
        VALUES (@Agora, @Origem, @Usuario, @QtdNovos, @Resolvidos, @QtdAbertos);

        IF @TranCountEntrada = 0 COMMIT TRANSACTION;
        DROP TABLE IF EXISTS #Achado;
    END TRY
    BEGIN CATCH
        IF @TranCountEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1 DROP TABLE IF EXISTS #Achado;
        THROW;
    END CATCH;
END;
GO
