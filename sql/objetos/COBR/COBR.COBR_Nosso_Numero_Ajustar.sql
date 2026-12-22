/*******************************************************************************
  Objeto      : [COBR].[COBR_Nosso_Numero_Ajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Informa o último nosso número já usado num ano e byte (resposta da
                cooperativa), para o SisCMJ continuar dali. Só anda para a frente:
                voltar repetiria número. Permissão: ALTERAR em COBR_CONVENIO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (convênio).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Nosso_Numero_Ajustar]
    @IdUsuario     INT,
    @IdConvenio    INT,
    @Ano           SMALLINT,
    @Byte          TINYINT,
    @UltimoNumero  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Nosso_Numero_Ajustar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Atual      INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para alterar convênios de cobrança.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio)
            SET @Recusa = N'Convênio não encontrado.';
        IF @Recusa = N'' AND ISNULL(@Ano, 0) NOT BETWEEN YEAR(SYSDATETIME()) AND YEAR(SYSDATETIME()) + 1
            SET @Recusa = N'Informe o ano atual ou o próximo.';
        IF @Recusa = N'' AND ISNULL(@Byte, 0) NOT BETWEEN 2 AND 9
            SET @Recusa = N'Byte do nosso número: use de 2 a 9.';
        IF @Recusa = N'' AND ISNULL(@UltimoNumero, -1) NOT BETWEEN 0 AND 99999
            SET @Recusa = N'Informe só o sequencial (5 números, sem o ano, o byte e o dígito).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;

            SELECT @Atual = n.ULTIMO_NUMERO FROM COBR.Nosso_Numero n WITH (UPDLOCK, HOLDLOCK)
            WHERE n.ID_CONVENIO = @IdConvenio AND n.ANO = @Ano AND n.BYTE_GERACAO = @Byte;

            IF @Atual IS NULL
                INSERT INTO COBR.Nosso_Numero (ID_CONVENIO, ANO, BYTE_GERACAO, ULTIMO_NUMERO, USUARIO_CRIACAO) VALUES (@IdConvenio, @Ano, @Byte, @UltimoNumero, @Usuario);
            ELSE IF @UltimoNumero < @Atual
                SET @Recusa = N'O último número já é ' + CONVERT(NVARCHAR(10), @Atual) + N': não dá para voltar, porque repetiria nosso número.';
            ELSE
                UPDATE n SET n.ULTIMO_NUMERO = @UltimoNumero, n.DT_ALTERACAO = SYSDATETIME(), n.USUARIO_ALTERACAO = @Usuario
                FROM COBR.Nosso_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.ANO = @Ano AND n.BYTE_GERACAO = @Byte;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Numeração gravada.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a numeração. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END CATCH;
END;
GO
