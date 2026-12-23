/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Enviada_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Botão "Já enviei" (B3c): a pessoa confirma que mandou o arquivo pelo Sicredi Internet.
                Não envia nada ao banco. Depois disso a remessa não se desfaz mais, e a baixa dos
                boletos dela passa a poder ir na próxima. Regra: fn_COBR_Remessa_Regras.
                Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Enviada_Gravar]
    @IdUsuario  INT,
    @IdRemessa  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Enviada_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @IdConvenio INT;
    DECLARE @Trava      INT;
    DECLARE @Numero     INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para enviar boletos ao banco.';

        BEGIN TRANSACTION;
        -- o convênio travado põe em fila gerar, baixar o arquivo, marcar e desfazer
        SELECT @IdConvenio = r.ID_CONVENIO FROM COBR.Remessa r WHERE r.ID_REMESSA = @IdRemessa;
        SELECT @Trava = v.ID_CONVENIO FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;

        IF @Recusa = N'' AND @IdConvenio IS NULL
            SET @Recusa = N'Remessa não encontrada.';

        IF @Recusa = N''
            SELECT @Recusa = g.MOTIVO_MARCAR, @Numero = r.NUMERO
            FROM COBR.Remessa r INNER JOIN COBR.fn_COBR_Remessa_Regras(@Agora) g ON g.ID_REMESSA = r.ID_REMESSA WHERE r.ID_REMESSA = @IdRemessa;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            UPDATE r SET r.SITUACAO = 'ENVIADA', r.DT_ENVIO = @Agora, r.USUARIO_ENVIO = @Usuario, r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa r WHERE r.ID_REMESSA = @IdRemessa AND r.SITUACAO = 'GERADA';
            IF @@ROWCOUNT <> 1
                THROW 50001, N'A remessa mudou de situação no meio da gravação.', 1;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' marcada como enviada. Falta o retorno do banco.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRemessa AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível marcar a remessa como enviada. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRemessa AS ID;
    END CATCH;
END;
GO
