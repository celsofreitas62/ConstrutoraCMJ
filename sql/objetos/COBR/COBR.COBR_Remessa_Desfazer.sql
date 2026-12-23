/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Desfaz a última remessa que ainda não foi enviada (B3c). Tudo ou nada:
                - boleto novo volta a EMITIDO; se nesse meio-tempo virou BAIXA_PEDIDA, vira
                  CANCELADO, porque nunca foi ao banco; o já encerrado fica como está;
                - pedido de baixa continua BAIXA_PEDIDA e vai na próxima;
                - o número volta para a sequência; a extensão do arquivo não se repete.
                O texto do arquivo fica guardado, mas não se baixa mais. Motivo obrigatório.
                Regra: fn_COBR_Remessa_Regras. Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Desfazer]
    @IdUsuario  INT,
    @IdRemessa  BIGINT,
    @Motivo     NVARCHAR(300)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Desfazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @IdConvenio INT;
    DECLARE @Trava      INT;
    DECLARE @Numero     INT;
    DECLARE @Arquivo    VARCHAR(12)   = '';
    DECLARE @Homologa   BIT           = 0;
    DECLARE @Downloads  INT           = 0;
    DECLARE @Voltaram   INT           = 0;
    DECLARE @Cancelados INT           = 0;
    DECLARE @Baixas     INT           = 0;
    DECLARE @Texto      NVARCHAR(400);

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para enviar boletos ao banco.';

        BEGIN TRANSACTION;
        -- o convênio travado põe em fila gerar, baixar o arquivo, marcar e desfazer
        SELECT @IdConvenio = r.ID_CONVENIO FROM COBR.Remessa r WHERE r.ID_REMESSA = @IdRemessa;
        SELECT @Trava = v.ID_CONVENIO FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;

        IF @Recusa = N'' AND @IdConvenio IS NULL
            SET @Recusa = N'Remessa não encontrada.';

        IF @Recusa = N''
            SELECT @Recusa = g.MOTIVO_DESFAZER, @Numero = r.NUMERO, @Arquivo = r.ARQUIVO, @Homologa = r.HOMOLOGACAO, @Downloads = g.QTD_DOWNLOADS
            FROM COBR.Remessa r INNER JOIN COBR.fn_COBR_Remessa_Regras(@Agora) g ON g.ID_REMESSA = r.ID_REMESSA WHERE r.ID_REMESSA = @IdRemessa;
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Boletos';
            SET @Texto = LEFT(N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' (' + @Arquivo + N') desfeita: ' + @Motivo, 400);

            SELECT @Voltaram   = ISNULL(SUM(CASE WHEN i.MOVIMENTO = '01' AND b.SITUACAO = 'ENVIADO' THEN 1 ELSE 0 END), 0),
                   @Cancelados = ISNULL(SUM(CASE WHEN i.MOVIMENTO = '01' AND b.SITUACAO = 'BAIXA_PEDIDA' THEN 1 ELSE 0 END), 0),
                   @Baixas     = ISNULL(SUM(CASE WHEN i.MOVIMENTO = '02' AND b.SITUACAO = 'BAIXA_PEDIDA' THEN 1 ELSE 0 END), 0)
            FROM COBR.Remessa_Item i INNER JOIN COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) ON b.ID_BOLETO = i.ID_BOLETO
            WHERE i.ID_REMESSA = @IdRemessa AND i.ATIVO = 1;

            UPDATE b SET b.SITUACAO = CASE b.SITUACAO WHEN 'ENVIADO' THEN 'EMITIDO' ELSE 'CANCELADO' END, b.MOTIVO_SITUACAO = @Texto, b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b INNER JOIN COBR.Remessa_Item i ON i.ID_BOLETO = b.ID_BOLETO
            WHERE i.ID_REMESSA = @IdRemessa AND i.ATIVO = 1 AND i.MOVIMENTO = '01' AND b.SITUACAO IN ('ENVIADO', 'BAIXA_PEDIDA');
            IF @@ROWCOUNT <> @Voltaram + @Cancelados
                THROW 50001, N'Quantidade de boletos devolvidos diferente da conferida.', 1;

            UPDATE i SET i.ATIVO = 0, i.DT_ALTERACAO = @Agora, i.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Item i WHERE i.ID_REMESSA = @IdRemessa AND i.ATIVO = 1;

            SET @EtapaAtual = 'Remessa e numeração';
            UPDATE r SET r.SITUACAO = 'DESFEITA', r.MOTIVO_SITUACAO = @Motivo, r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa r WHERE r.ID_REMESSA = @IdRemessa AND r.SITUACAO = 'GERADA';
            IF @@ROWCOUNT <> 1
                THROW 50001, N'A remessa mudou de situação no meio da gravação.', 1;

            UPDATE n SET n.ULTIMO_NUMERO = @Numero - 1, n.DT_ALTERACAO = @Agora, n.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa AND n.ULTIMO_NUMERO = @Numero;
            IF @@ROWCOUNT <> 1
                THROW 50001, N'A numeração das remessas mudou no meio da gravação.', 1;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                         ELSE N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' desfeita. Prontos para a próxima: ' + CONVERT(NVARCHAR(10), @Voltaram) + CASE @Voltaram WHEN 1 THEN N' boleto novo e ' ELSE N' boletos novos e ' END
                            + CONVERT(NVARCHAR(10), @Baixas) + CASE @Baixas WHEN 1 THEN N' pedido de baixa.' ELSE N' pedidos de baixa.' END
                            + CASE WHEN @Cancelados > 0 THEN N' Cancelados, porque a baixa já estava pedida: ' + CONVERT(NVARCHAR(10), @Cancelados) + N'.' ELSE N'' END
                            + CASE WHEN @Downloads > 0 THEN N' Apague o arquivo ' + @Arquivo + N' que foi baixado: ele não vale mais.' ELSE N'' END END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRemessa AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível desfazer a remessa. Nada mudou; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRemessa AS ID;
    END CATCH;
END;
GO
