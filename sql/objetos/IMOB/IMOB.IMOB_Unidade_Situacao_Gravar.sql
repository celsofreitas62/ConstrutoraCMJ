/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Situacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Muda a situação da unidade, com motivo, e guarda no histórico. Até o módulo de
                Vendas ficar pronto, é por aqui que a administradora marca reservada, vendida ou
                permutada; depois, só "Fora de venda" continua manual (regra 3 do desenho).
                Permissão: SITUACAO em IMOB_UNIDADE. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Situacao_Gravar @IdUsuario = 2, @IdUnidade = 1, @Situacao = 'FORA_VENDA', @Motivo = N'Unidade dos sócios';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Situacao_Gravar]
    @IdUsuario  INT,
    @IdUnidade  INT,
    @Situacao   VARCHAR(12),
    @Motivo     NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Situacao_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Antes      VARCHAR(12), @Ativo BIT, @Nome NVARCHAR(40);

    BEGIN TRY
        SET @Situacao = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Motivo   = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Usuario  = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        BEGIN TRANSACTION;
        SELECT @Antes = u.SITUACAO, @Ativo = u.ATIVO, @Nome = IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) FROM IMOB.Unidade u WITH (UPDLOCK, HOLDLOCK) WHERE u.ID_UNIDADE = @IdUnidade;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'SITUACAO') = 0 THEN N'Você não tem permissão para mudar a situação da unidade.'
            WHEN @Antes IS NULL THEN N'Unidade não encontrada.'
            WHEN @Ativo = 0 THEN N'A unidade está desativada ou na lixeira: reative antes.'
            WHEN @Situacao NOT IN ('DISPONIVEL', 'RESERVADA', 'VENDIDA', 'PERMUTADA', 'FORA_VENDA') THEN N'Escolha a situação da unidade.'
            WHEN @Situacao = @Antes THEN N'A unidade já está nesta situação.'
            WHEN LEN(@Motivo) < 5 THEN N'Informe o motivo (pelo menos 5 letras).'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        UPDATE u SET u.SITUACAO = @Situacao, u.DT_ALTERACAO = SYSDATETIME(), u.USUARIO_ALTERACAO = @Usuario FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade;
        INSERT INTO IMOB.Unidade_Situacao (ID_UNIDADE, SITUACAO_ANTES, SITUACAO, MOTIVO, ORIGEM, USUARIO_CRIACAO)
        VALUES (@IdUnidade, @Antes, @Situacao, @Motivo, 'MANUAL', ISNULL(@Usuario, N'sistema'));
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(@Nome + N': ' + IMOB.fn_IMOB_Situacao_Nome(@Situacao) + N'.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível mudar a situação da unidade. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID;
    END CATCH;
END;
GO
