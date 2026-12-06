/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Entrega_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Registra a entrega do livro caixa contábil à contabilidade
                (P33b2, pedido da Renata): empresa (vazio = todas), período,
                forma (EMAIL = enviado pelo sistema, com @IdEmail da fila;
                MANUAL = entregue por fora: pendrive, e-mail próprio, papel),
                destinatário e/ou e-mail(s) separados por ";", data e hora
                (MANUAL pode informar quando entregou; nunca no futuro),
                observação e o arquivo entregue (@IdAnexo, SIS.Anexo ativo).
                Grava as regras do momento (modo, Caixa contábil, centro e
                "só contábil") e a assinatura/totais da FIN.fn_FIN_Livro_Assinatura,
                para saber depois se a entrega ficou desatualizada.
                Entregar de novo o mesmo período é permitido (fica o
                histórico; a lista mostra todas).
                Permissão: ENVIAR em FIN_LIVRO_CAIXA. Devolve 1 linha:
                SUCESSO, MENSAGEM, ID, QTD_LINHAS, SALDO_FINAL.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Entrega_Gravar @IdUsuario = 2, @IdEmpresa = 29, @DtDe = '2026-10-01', @DtAte = '2026-10-31',
    --      @Forma = 'MANUAL', @Destinatario = N'Escritório do contador';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Entrega_Gravar]
    @IdUsuario      INT,
    @IdEmpresa      INT            = NULL,
    @DtDe           DATE           = NULL,
    @DtAte          DATE           = NULL,
    @Forma          VARCHAR(10)    = 'MANUAL',
    @Destinatario   NVARCHAR(200)  = N'',
    @EmailDestino   NVARCHAR(400)  = N'',
    @Observacao     NVARCHAR(400)  = N'',
    @IdAnexo        BIGINT         = NULL,
    @IdEmail        BIGINT         = NULL,
    @DtHoraEntrega  DATETIME2(0)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Livro_Entrega_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @MaxDias INT, @Modo VARCHAR(10), @Caixa NVARCHAR(60), @SoCentro BIT, @InclSo BIT;
    DECLARE @Assinatura VARBINARY(32), @Qtd INT, @Ent DECIMAL(18,2), @Sai DECIMAL(18,2), @Saldo DECIMAL(18,2), @Id INT;

    BEGIN TRY
        SET @Forma        = UPPER(LTRIM(RTRIM(ISNULL(@Forma, ''))));
        SET @Destinatario = LTRIM(RTRIM(ISNULL(@Destinatario, N'')));
        SET @EmailDestino = REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@EmailDestino, N''))), N',', N';'), N' ', N'');
        SET @Observacao   = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @DtAte        = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe         = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @DtHoraEntrega = CASE WHEN @Forma = 'EMAIL' OR @DtHoraEntrega IS NULL THEN CAST(SYSDATETIME() AS DATETIME2(0)) ELSE @DtHoraEntrega END;
        SET @MaxDias      = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_MAX_DIAS'), 400);
        SELECT @Modo = r.MODO, @Caixa = r.CAIXA_CONTABIL, @SoCentro = r.SO_CENTRO_CONTABIL, @InclSo = r.INCLUI_SO_CONTABIL FROM FIN.fn_FIN_Livro_Regras(NULL) r;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para registrar a entrega do livro caixa.';
        ELSE IF @DtDe > @DtAte
            SET @Recusa = N'A data inicial é depois da final.';
        ELSE IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            SET @Recusa = N'Período grande demais para o livro caixa: escolha no máximo o número de dias do parâmetro FIN_LIVRO_MAX_DIAS.';
        ELSE IF @IdEmpresa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            SET @Recusa = N'Empresa não encontrada.';
        ELSE IF @Modo NOT IN ('INTEGRADOS', 'REAL')
            SET @Recusa = N'O parâmetro FIN_LIVRO_MODO está com um valor inválido (use INTEGRADOS ou REAL).';
        ELSE IF @Forma NOT IN ('EMAIL', 'MANUAL')
            SET @Recusa = N'Forma de entrega inválida (EMAIL ou MANUAL).';
        ELSE IF @Forma = 'EMAIL' AND @EmailDestino = N''
            SET @Recusa = N'Informe o e-mail de quem recebeu.';
        ELSE IF @Forma = 'MANUAL' AND @Destinatario = N'' AND @EmailDestino = N''
            SET @Recusa = N'Informe quem recebeu (nome ou e-mail).';
        ELSE IF EXISTS (SELECT 1 FROM STRING_SPLIT(@EmailDestino, N';') s WHERE s.value <> N'' AND SIS.fn_SIS_Email_Valido(s.value) = 0)
            SET @Recusa = N'E-mail inválido: ' + LEFT((SELECT TOP 1 s.value FROM STRING_SPLIT(@EmailDestino, N';') s
                                                      WHERE s.value <> N'' AND SIS.fn_SIS_Email_Valido(s.value) = 0), 200) + N'.';
        ELSE IF @DtHoraEntrega > DATEADD(MINUTE, 5, SYSDATETIME())
            SET @Recusa = N'A data e hora da entrega não pode ser no futuro.';
        ELSE IF @IdAnexo IS NOT NULL AND NOT EXISTS (SELECT 1 FROM SIS.Anexo a WHERE a.ID_ANEXO = @IdAnexo AND a.SITUACAO = 'ATIVO')
            SET @Recusa = N'Arquivo da entrega não encontrado.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS INT) AS ID, 0 AS QTD_LINHAS, CAST(0 AS DECIMAL(18,2)) AS SALDO_FINAL;
            RETURN;
        END;

        SET @EtapaAtual = 'Assinatura';
        SELECT @Assinatura = a.ASSINATURA, @Qtd = a.QTD_LINHAS, @Ent = a.ENTRADAS, @Sai = a.SAIDAS, @Saldo = a.SALDO_FINAL
        FROM FIN.fn_FIN_Livro_Assinatura(@IdEmpresa, @DtDe, @DtAte, @Modo, @Caixa, @SoCentro, @InclSo) a;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
        INSERT INTO FIN.Livro_Entrega (ID_EMPRESA, DT_DE, DT_ATE, MODO, CAIXA_CONTABIL, SO_CENTRO_CONTABIL, INCLUI_SO_CONTABIL, ASSINATURA, QTD_LINHAS,
                                       ENTRADAS, SAIDAS, SALDO_FINAL, FORMA, DESTINATARIO, EMAIL_DESTINO, DT_HORA_ENTREGA, ENVIADO_POR, ID_ANEXO, ID_EMAIL,
                                       OBSERVACAO, USUARIO_CRIACAO)
        VALUES (@IdEmpresa, @DtDe, @DtAte, @Modo, ISNULL(@Caixa, N''), ISNULL(@SoCentro, 1), ISNULL(@InclSo, 1), @Assinatura, ISNULL(@Qtd, 0),
                ISNULL(@Ent, 0), ISNULL(@Sai, 0), ISNULL(@Saldo, 0), @Forma, @Destinatario, @EmailDestino, @DtHoraEntrega, @Usuario, @IdAnexo, @IdEmail,
                @Observacao, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Entrega registrada: ' + CAST(ISNULL(@Qtd, 0) AS NVARCHAR(10)) + N' linha(s), saldo final ' + FORMAT(ISNULL(@Saldo, 0), 'N2', 'pt-BR') + N'.' AS NVARCHAR(400)) AS MENSAGEM,
               @Id AS ID, ISNULL(@Qtd, 0) AS QTD_LINHAS, ISNULL(@Saldo, 0) AS SALDO_FINAL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND XACT_STATE() = -1 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível registrar a entrega. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS INT) AS ID, 0 AS QTD_LINHAS, CAST(0 AS DECIMAL(18,2)) AS SALDO_FINAL;
    END CATCH;
END;
GO
