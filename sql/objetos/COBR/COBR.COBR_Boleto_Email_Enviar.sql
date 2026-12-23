/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Email_Enviar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Envio do e-mail dos boletos ao cliente (B6b): um e-mail, de um cliente e de uma
                empresa, com os boletos num PDF. Numa transação só: trava os boletos, confere de
                novo quais podem ir (fn_COBR_Boleto_Saida_Regra), põe o e-mail na fila
                (SIS_Saida_Gravar, @AoCliente = 1) e registra cada boleto em COBR.Boleto_Saida,
                que aparece na linha do tempo. Boleto pago ou cancelado enquanto o PDF era
                montado: nada é gravado e nenhum e-mail sai.
                @Boletos: JSON com os números, ex.: [1,2]. @Caminho = PDF já gravado na pasta dos
                anexos; @Arquivo = nome que o cliente vê.
                @SomenteConferir = 1: confere permissão, boletos e destinatários, sem gravar
                (antes de montar o PDF).
                Permissão: VER e ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_SAIDA, ID_EMAIL, QTD.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6b).

  Homologação (LOCAL): ver sql/testes/COBR/B6b_Homologacao_Boleto_Email_Enviar.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Email_Enviar]
    @IdUsuario        INT,
    @Boletos          NVARCHAR(MAX),
    @Para             NVARCHAR(2000),
    @Cc               NVARCHAR(2000) = N'',
    @CopiaParaMim     BIT            = 0,
    @Assunto          NVARCHAR(400)  = N'',
    @Mensagem         NVARCHAR(MAX)  = N'',
    @Titulo           NVARCHAR(200)  = N'',
    @Filtros          NVARCHAR(1000) = N'',
    @Arquivo          NVARCHAR(200)  = N'',
    @Caminho          NVARCHAR(400)  = N'',
    @Tamanho          BIGINT         = 0,
    @Hash             VARCHAR(64)    = '',
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Boleto_Email_Enviar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Qtd          INT           = 0;
    DECLARE @Max          INT;
    DECLARE @IdEmpresa    INT;
    DECLARE @Ok           BIT           = 0;
    DECLARE @Resposta     NVARCHAR(400) = N'';
    DECLARE @IdSaida      BIGINT;
    DECLARE @IdEmail      BIGINT;
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Pedido TABLE (ID_BOLETO BIGINT NOT NULL PRIMARY KEY);
    DECLARE @Lido   TABLE (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, ID_EMPRESA INT NOT NULL, ID_PESSOA INT NOT NULL, SITUACAO VARCHAR(12) NOT NULL, HOMOLOGACAO BIT NOT NULL, NUMERO VARCHAR(11) NOT NULL);

    BEGIN TRY
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            SET @Recusa = N'Você não tem permissão para ver os boletos.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para enviar boletos por e-mail.';
        IF @Recusa = N'' AND ISJSON(ISNULL(@Boletos, N'')) = 1
            INSERT INTO @Pedido (ID_BOLETO)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Boletos) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
        SELECT @Qtd = COUNT(*) FROM @Pedido;
        SET @Max = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_BOLETO_PDF_MAX'), 100);
        IF @Recusa = N'' AND @Qtd = 0
            SET @Recusa = N'Escolha pelo menos um boleto.';
        IF @Recusa = N'' AND @Max > 0 AND @Qtd > @Max
            SET @Recusa = N'No máximo ' + CONVERT(NVARCHAR(10), @Max) + N' boletos por e-mail (você escolheu ' + CONVERT(NVARCHAR(10), @Qtd) + N').';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Boletos';
            IF @TranEntrada = 0 BEGIN TRANSACTION;

            INSERT INTO @Lido (ID_BOLETO, ID_EMPRESA, ID_PESSOA, SITUACAO, HOMOLOGACAO, NUMERO)
            SELECT b.ID_BOLETO, b.ID_EMPRESA, b.ID_PESSOA, b.SITUACAO, b.HOMOLOGACAO, b.NOSSO_NUMERO_TEXTO
            FROM @Pedido p
            INNER JOIN COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) ON b.ID_BOLETO = p.ID_BOLETO;

            IF (SELECT COUNT(*) FROM @Lido) <> @Qtd
                SET @Recusa = N'Boleto não encontrado.';
            IF @Recusa = N'' AND EXISTS (SELECT 1 FROM @Lido a INNER JOIN @Lido b ON b.ID_EMPRESA <> a.ID_EMPRESA OR b.ID_PESSOA <> a.ID_PESSOA)
                SET @Recusa = N'Cada e-mail leva os boletos de um cliente e de uma empresa só.';
            IF @Recusa = N''
                SELECT TOP (1) @Recusa = LEFT(N'Nada foi enviado. Boleto ' + l.NUMERO + N': ' + r.MENSAGEM, 400)
                FROM @Lido l
                CROSS APPLY COBR.fn_COBR_Boleto_Saida_Regra(l.ID_BOLETO, l.SITUACAO, l.HOMOLOGACAO, 0, 'ENVIAR') r
                WHERE r.CODIGO <> ''
                ORDER BY l.ID_BOLETO;
            SELECT TOP (1) @IdEmpresa = l.ID_EMPRESA FROM @Lido l ORDER BY l.ID_BOLETO;

            IF @Recusa = N''
            BEGIN
                SET @EtapaAtual = 'E-mail';
                EXEC SIS.SIS_Saida_Gravar @IdUsuario = @IdUsuario, @Tela = 'cob/boletos.html', @Acao = 'ENVIAR', @Formato = 'PDF', @Titulo = @Titulo, @Filtros = @Filtros,
                     @QtdLinhas = @Qtd, @Arquivo = @Arquivo, @Tamanho = @Tamanho, @Hash = @Hash, @Para = @Para, @Cc = @Cc, @CopiaParaMim = @CopiaParaMim, @Assunto = @Assunto,
                     @Mensagem = @Mensagem, @Caminho = @Caminho, @IdEmpresa = @IdEmpresa, @AoCliente = 1, @SomenteConferir = @SomenteConferir, @SemResultado = 1,
                     @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Resposta OUTPUT, @IdSaidaSaida = @IdSaida OUTPUT, @IdEmailSaida = @IdEmail OUTPUT;
                IF ISNULL(@Ok, 0) = 0
                    SET @Recusa = ISNULL(NULLIF(@Resposta, N''), N'Não foi possível enviar o e-mail.');
            END;

            IF @Recusa = N'' AND @SomenteConferir = 0
            BEGIN
                SET @EtapaAtual = 'Registro dos boletos';
                SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
                INSERT INTO COBR.Boleto_Saida (ID_BOLETO, ID_SAIDA, CONFERENCIA, SITUACAO, USUARIO_CRIACAO)
                SELECT l.ID_BOLETO, @IdSaida, 0, l.SITUACAO, @Usuario FROM @Lido l;
            END;

            -- recusa ou conferência: nada foi gravado até aqui, só solta as travas
            IF @TranEntrada = 0 COMMIT TRANSACTION;
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN @Resposta ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
               @IdSaida AS ID_SAIDA, @IdEmail AS ID_EMAIL, CAST(CASE WHEN @Recusa = N'' THEN @Qtd ELSE 0 END AS INT) AS QTD;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível enviar os boletos por e-mail. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL, CAST(0 AS INT) AS QTD;
    END CATCH;
END;
GO
