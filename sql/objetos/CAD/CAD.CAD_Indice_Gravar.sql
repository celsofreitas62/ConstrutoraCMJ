/*******************************************************************************
  Objeto      : [CAD].[CAD_Indice_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 08/12/2026
  Descrição   : Configuração de um índice de reajuste pela tela (P02f3f, pedido
                do Celso: a administradora escolhe por índice). Hoje grava
                CASAS_CALCULO = casas do número-índice que o sistema calcula
                pela variação (0 a 6). Vale para os próximos meses calculados;
                os meses já gravados não mudam. Histórico pela auditoria de
                CAD.Indice. Permissão: ALTERAR em CAD_INDICE.
                Devolve 1 linha: SUCESSO, MENSAGEM.
  Changelog:
    v1.0 (08/12/2026) - Criação (P02f3f).
  Homologação (LOCAL):
    -- EXEC CAD.CAD_Indice_Gravar @IdUsuario = 2, @IdIndice = 1, @CasasCalculo = 4;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Indice_Gravar]
    @IdUsuario     INT,
    @IdIndice      INT,
    @CasasCalculo  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[CAD].[CAD_Indice_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Atual      TINYINT, @Codigo VARCHAR(20);

    BEGIN TRY
        SELECT @Atual = i.CASAS_CALCULO, @Codigo = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice AND i.ATIVO = 1;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_INDICE', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para alterar a configuração dos índices.';
        ELSE IF @Atual IS NULL
            SET @Recusa = N'Índice não encontrado ou desativado.';
        ELSE IF @CasasCalculo IS NULL OR @CasasCalculo < 0 OR @CasasCalculo > 6
            SET @Recusa = N'Casas no cálculo: escolha de 0 a 6.';
        ELSE IF @CasasCalculo = @Atual
            SET @Recusa = N'O ' + @Codigo + N' já calcula com ' + CAST(@Atual AS NVARCHAR(2)) + N' casa(s): nada mudou.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, @Recusa AS MENSAGEM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
        UPDATE CAD.Indice
           SET CASAS_CALCULO = @CasasCalculo, DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
         WHERE ID_INDICE = @IdIndice;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'O ' + @Codigo + N' passa a calcular o número-índice com ' + CAST(@CasasCalculo AS NVARCHAR(2))
                    + N' casa(s) (era ' + CAST(@Atual AS NVARCHAR(2)) + N'). Vale para os próximos meses calculados; os já gravados não mudam.' AS NVARCHAR(400)) AS MENSAGEM;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, N'Não foi possível gravar a configuração do índice. O erro foi registrado para análise.' AS MENSAGEM;
    END CATCH;
END;
GO
