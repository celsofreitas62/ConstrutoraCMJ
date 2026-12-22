/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Numero_Ajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Informa o número da última remessa já enviada ao Sicredi (resposta da
                cooperativa), para o SisCMJ continuar a sequência. Enquanto não há remessa
                gerada aqui, aceita qualquer número; depois, só anda para a frente.
                Permissão: ALTERAR em COBR_CONVENIO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (convênio).
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Numero_Ajustar]
    @IdUsuario     INT,
    @IdConvenio    INT,
    @UltimoNumero  INT,
    @Homologacao   BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Numero_Ajustar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Atual      INT;

    BEGIN TRY
        SET @Homologacao = ISNULL(@Homologacao, 0);
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para alterar convênios de cobrança.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio)
            SET @Recusa = N'Convênio não encontrado.';
        IF @Recusa = N'' AND ISNULL(@UltimoNumero, -1) NOT BETWEEN 0 AND 999998
            SET @Recusa = N'Informe o número da última remessa enviada ao banco (0 = nenhuma).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;

            SELECT @Atual = n.ULTIMO_NUMERO FROM COBR.Remessa_Numero n WITH (UPDLOCK, HOLDLOCK)
            WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologacao;

            IF @Atual IS NULL
                INSERT INTO COBR.Remessa_Numero (ID_CONVENIO, HOMOLOGACAO, ULTIMO_NUMERO, USUARIO_CRIACAO) VALUES (@IdConvenio, @Homologacao, @UltimoNumero, @Usuario);
            ELSE IF @UltimoNumero < @Atual AND EXISTS (SELECT 1 FROM COBR.Remessa r WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = @Homologacao AND r.SITUACAO <> 'DESFEITA')
                SET @Recusa = N'O SisCMJ já gerou a remessa nº ' + CONVERT(NVARCHAR(10), @Atual) + N': não dá para voltar, porque repetiria número.';
            ELSE
                UPDATE n SET n.ULTIMO_NUMERO = @UltimoNumero, n.DT_ALTERACAO = SYSDATETIME(), n.USUARIO_ALTERACAO = @Usuario
                FROM COBR.Remessa_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologacao;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Gravado: a próxima remessa será a nº ' + CONVERT(NVARCHAR(10), @UltimoNumero + 1) + N'.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a numeração. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END CATCH;
END;
GO
