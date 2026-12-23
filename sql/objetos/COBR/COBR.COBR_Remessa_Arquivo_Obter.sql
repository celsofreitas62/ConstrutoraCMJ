/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Arquivo_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Entrega o arquivo da remessa para baixar (B3c), quantas vezes for preciso: é sempre o
                mesmo texto guardado na geração, conferido pelo código SHA-256. Registra quem baixou
                (COBR.Remessa_Download) na mesma transação. Remessa desfeita não sai; a já enviada
                sai, com aviso para não mandar de novo.
                Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM (na entrega, o aviso ou vazio), ID, ARQUIVO,
                CONTEUDO, HASH_SHA256.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Arquivo_Obter]
    @IdUsuario  INT,
    @IdRemessa  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Arquivo_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @IdConvenio INT;
    DECLARE @Trava      INT;
    DECLARE @Situacao   VARCHAR(12);
    DECLARE @Arquivo    VARCHAR(12)   = '';
    DECLARE @Conteudo   VARCHAR(MAX);
    DECLARE @Hash       CHAR(64);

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
        BEGIN
            SELECT @Situacao = r.SITUACAO, @Arquivo = r.ARQUIVO, @Conteudo = a.CONTEUDO, @Hash = a.HASH_SHA256
            FROM COBR.Remessa r LEFT JOIN COBR.Remessa_Arquivo a ON a.ID_REMESSA = r.ID_REMESSA WHERE r.ID_REMESSA = @IdRemessa;

            IF @Situacao = 'DESFEITA'
                SET @Recusa = N'Esta remessa foi desfeita: o arquivo não vale mais.';
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Conferir o arquivo guardado';
            IF @Conteudo IS NULL OR @Hash <> CONVERT(CHAR(64), HASHBYTES('SHA2_256', @Conteudo), 2)
                THROW 50001, N'O arquivo guardado da remessa não confere com o que foi gerado.', 1;

            SET @EtapaAtual = 'Gravação';
            INSERT INTO COBR.Remessa_Download (ID_REMESSA, DT_CRIACAO, USUARIO_CRIACAO) VALUES (@IdRemessa, @Agora, @Usuario);
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Situacao = 'ENVIADA' THEN N'Esta remessa já foi enviada: não mande o arquivo de novo.' ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRemessa AS ID, @Arquivo AS ARQUIVO, CASE WHEN @Recusa = N'' THEN @Conteudo ELSE CAST('' AS VARCHAR(MAX)) END AS CONTEUDO,
               CAST(CASE WHEN @Recusa = N'' THEN @Hash ELSE '' END AS VARCHAR(64)) AS HASH_SHA256;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível baixar o arquivo da remessa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRemessa AS ID, CAST('' AS VARCHAR(12)) AS ARQUIVO, CAST('' AS VARCHAR(MAX)) AS CONTEUDO, CAST('' AS VARCHAR(64)) AS HASH_SHA256;
    END CATCH;
END;
GO
