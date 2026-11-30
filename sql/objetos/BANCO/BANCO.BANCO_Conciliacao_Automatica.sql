/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Automatica]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Botão "Conciliar automaticamente" da tela Bancos ›
                Conciliação (etapa 04i2a, desenho aprovado em 30/11/2026).
                Roda o motor BANCO_Conciliacao_Auto_Aplicar em todas as
                linhas pendentes da conta: concilia sozinho só o par único
                dos dois lados (valor exato, data dentro da tolerância);
                o resto fica como sugestão. Tudo-ou-nada.
                Regras: permissão ALTERAR em BANCO_CONCILIACAO; conta ativa,
                fora da lixeira e com banco; parâmetro
                BANCO_CONCILIA_AUTOMATICA = S (desligado: só a prévia
                funciona). @SomenteConferir = 1 só conta, sem gravar.
                Uma conciliação por conta de cada vez (sp_getapplock).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_CONTA,
                QTD_CONCILIADAS, QTD_SUGESTOES, QTD_SEM_PAR.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2a).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Automatica]
    @IdUsuario          INT,
    @IdConta            INT,
    @SomenteConferir    BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc       NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Automatica]';
    DECLARE @EtapaAtual     VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso        BIT           = 0;
    DECLARE @Mensagem       NVARCHAR(400) = N'';
    DECLARE @Usuario        NVARCHAR(100);
    DECLARE @Ligada         BIT;
    DECLARE @QtdConciliadas INT = 0;
    DECLARE @QtdSugestoes   INT = 0;
    DECLARE @QtdSemPar      INT = 0;
    DECLARE @Trava          INT;
    DECLARE @NomeTrava      NVARCHAR(255);

    BEGIN TRY
        SET @Ligada = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_AUTOMATICA'), N'S')) = N'S' THEN 1 ELSE 0 END;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c
                                            WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            SET @Mensagem = N'Conta não encontrada, desativada ou sem banco (caixa e permuta não têm extrato).';
        IF @Mensagem = N'' AND @Ligada = 0 AND ISNULL(@SomenteConferir, 0) = 0
            SET @Mensagem = N'A conciliação automática está desligada (parâmetro BANCO_CONCILIA_AUTOMATICA). Concilie as linhas uma a uma.';
        IF @Mensagem <> N''
            GOTO Fim;

        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        IF ISNULL(@SomenteConferir, 0) = 1
        BEGIN
            SET @EtapaAtual = 'Prévia';
            EXEC BANCO.BANCO_Conciliacao_Auto_Aplicar @IdConta = @IdConta, @Gravar = 0,
                 @QtdConciliadas = @QtdConciliadas OUTPUT, @QtdSugestoes = @QtdSugestoes OUTPUT, @QtdSemPar = @QtdSemPar OUTPUT;
            SET @Sucesso  = 1;
            SET @Mensagem = CONVERT(NVARCHAR(10), @QtdConciliadas) + N' linhas podem ser conciliadas sozinhas, '
                            + CONVERT(NVARCHAR(10), @QtdSugestoes) + N' ficam como sugestão e '
                            + CONVERT(NVARCHAR(10), @QtdSemPar) + N' não têm par no sistema.';
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        EXEC BANCO.BANCO_Conciliacao_Auto_Aplicar @IdConta = @IdConta, @Usuario = @Usuario, @Gravar = 1,
             @QtdConciliadas = @QtdConciliadas OUTPUT, @QtdSugestoes = @QtdSugestoes OUTPUT, @QtdSemPar = @QtdSemPar OUTPUT;

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @QtdConciliadas = 0 THEN N'Nenhuma linha pôde ser conciliada sozinha.'
                             ELSE CONVERT(NVARCHAR(10), @QtdConciliadas) + N' linhas conciliadas automaticamente.' END
                        + CASE WHEN @QtdSugestoes > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdSugestoes) + N' têm sugestão para você conferir.' ELSE N'' END
                        + CASE WHEN @QtdSemPar > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdSemPar) + N' não têm par no sistema.' ELSE N'' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdConta AS INT) AS ID_CONTA,
               CAST(@QtdConciliadas AS INT) AS QTD_CONCILIADAS, CAST(@QtdSugestoes AS INT) AS QTD_SUGESTOES, CAST(@QtdSemPar AS INT) AS QTD_SEM_PAR;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível conciliar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdConta AS INT) AS ID_CONTA, CAST(0 AS INT) AS QTD_CONCILIADAS, CAST(0 AS INT) AS QTD_SUGESTOES, CAST(0 AS INT) AS QTD_SEM_PAR;
    END CATCH;
END;
GO
