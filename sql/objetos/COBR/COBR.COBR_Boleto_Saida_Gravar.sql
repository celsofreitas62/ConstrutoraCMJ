/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Saida_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Último passo do PDF dos boletos (B2c): liga os boletos à saída que a
                SIS_Saida_Gravar acabou de registrar (@IdSaida, do mesmo usuário e da tela
                Boletos). Confere de novo a regra: se um boleto mudou de situação enquanto o PDF
                era montado (pago, cancelado), recusa e a API não entrega o arquivo.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
    v1.1 (23/12/2026) - B6a: no e-mail, recusa também o já pago no banco (fn_COBR_Boleto_Saida_Regra).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Saida_Gravar]
    @IdUsuario    INT,
    @IdSaida      BIGINT,
    @Boletos      NVARCHAR(MAX),
    @Conferencia  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Saida_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Acao       VARCHAR(20);
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Qtd        INT           = 0;
    DECLARE @Linhas     INT           = 0;
    DECLARE @Pedido TABLE (ID_BOLETO BIGINT NOT NULL PRIMARY KEY);

    BEGIN TRY
        SELECT @Acao = s.ACAO
        FROM SIS.Saida s INNER JOIN SIS.Item i ON i.ID_ITEM = s.ID_ITEM
        WHERE s.ID_SAIDA = @IdSaida AND s.ID_USUARIO = @IdUsuario AND i.CODIGO = 'COBR_BOLETO';

        IF ISJSON(ISNULL(@Boletos, N'')) = 1
            INSERT INTO @Pedido (ID_BOLETO)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Boletos) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
        SELECT @Qtd = COUNT(*) FROM @Pedido;

        IF @Acao IS NULL
            SET @Recusa = N'Saída não encontrada.';
        IF @Recusa = N'' AND @Qtd = 0
            SET @Recusa = N'Escolha pelo menos um boleto.';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;
            INSERT INTO COBR.Boleto_Saida (ID_BOLETO, ID_SAIDA, CONFERENCIA, SITUACAO, USUARIO_CRIACAO)
            SELECT b.ID_BOLETO, @IdSaida, CASE WHEN b.HOMOLOGACAO = 1 OR b.SITUACAO <> 'REGISTRADO' THEN 1 ELSE 0 END, b.SITUACAO, @Usuario
            FROM @Pedido p
            INNER JOIN COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) ON b.ID_BOLETO = p.ID_BOLETO
            CROSS APPLY COBR.fn_COBR_Boleto_Saida_Regra(b.ID_BOLETO, b.SITUACAO, b.HOMOLOGACAO, @Conferencia, @Acao) r
            WHERE r.CODIGO = '';
            SET @Linhas = @@ROWCOUNT;

            IF @Linhas <> @Qtd
            BEGIN
                SET @Recusa = N'A situação de um dos boletos mudou agora mesmo: confira de novo antes de ' + CASE WHEN @Acao = 'ENVIAR' THEN N'enviar.' ELSE N'imprimir.' END;
                DELETE FROM COBR.Boleto_Saida WHERE ID_SAIDA = @IdSaida AND ID_BOLETO IN (SELECT p.ID_BOLETO FROM @Pedido p);
            END;
            COMMIT TRANSACTION;
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Saída registrada.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(CASE WHEN @Recusa = N'' THEN @Linhas ELSE 0 END AS INT) AS QTD;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível registrar a saída dos boletos. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS INT) AS QTD;
    END CATCH;
END;
GO
