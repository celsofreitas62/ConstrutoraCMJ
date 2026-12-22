/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Gerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Gera o arquivo de remessa CNAB 240 de um convênio (B3b, desenho aprovado pelo Celso
                em 22/12/2026). Entra o que a prévia mostrou (fn_COBR_Remessa_Boletos); o ambiente
                vem do convênio, e homologação nunca vai junto com produção.
                Tudo ou nada: número da remessa, boletos (EMITIDO vira ENVIADO), itens e o texto do
                arquivo são gravados juntos. Antes de confirmar, a fn_COBR_Remessa_Conferir lê o
                arquivo pronto; com qualquer problema, nada fica gravado e o número não é gasto.
                @QtdEntradas, @QtdBaixas e @ValorEntradas: os totais da prévia que a pessoa viu. Se
                a lista mudou, recusa. NULL = não compara.
                Nome do arquivo: beneficiário + mês (1 a 9, O, N, D) + dia + extensão 001 a 999, que
                não se repete no dia nem depois de desfazer.
                Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, NUMERO, ARQUIVO, QTD_ENTRADAS, QTD_BAIXAS,
                VALOR_ENTRADAS, HOMOLOGACAO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3b).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Remessa_Gerar @IdUsuario = 2, @IdConvenio = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Gerar]
    @IdUsuario      INT,
    @IdConvenio     INT,
    @QtdEntradas    INT           = NULL,
    @QtdBaixas      INT           = NULL,
    @ValorEntradas  DECIMAL(18,2) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Remessa_Gerar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @Hoje         DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Homologa     BIT           = 0;
    DECLARE @Beneficiario CHAR(5);
    DECLARE @Entradas     INT           = 0;
    DECLARE @Baixas       INT           = 0;
    DECLARE @Valor        DECIMAL(18,2) = 0;
    DECLARE @Numero       INT;
    DECLARE @Sequencia    INT;
    DECLARE @Arquivo      VARCHAR(12)   = '';
    DECLARE @IdRemessa    BIGINT;
    DECLARE @Conteudo     VARCHAR(MAX);
    DECLARE @Linhas       INT;
    DECLARE @Problema     NVARCHAR(400);
    DECLARE @B TABLE (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, MOVIMENTO CHAR(2) NOT NULL, VALOR DECIMAL(18,2) NOT NULL, NOME VARCHAR(40) NOT NULL, DT_VENCIMENTO DATE NOT NULL);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- convênio travado: ninguém emite, numera nem gera outra remessa dele até o fim
        SELECT @Homologa = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END, @Beneficiario = v.BENEFICIARIO
        FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;

        SET @Recusa = COBR.fn_COBR_Remessa_Recusa(@IdUsuario, @IdConvenio);

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Escolher os boletos';
            -- trava os candidatos antes de aplicar a regra: ninguém cancela no meio
            INSERT INTO @B (ID_BOLETO, MOVIMENTO, VALOR, NOME, DT_VENCIMENTO)
            SELECT b.ID_BOLETO, '', b.VALOR, '', b.DT_VENCIMENTO
            FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO IN ('EMITIDO', 'BAIXA_PEDIDA');

            UPDATE x SET x.MOVIMENTO = f.MOVIMENTO, x.NOME = f.NOME
            FROM @B x INNER JOIN COBR.fn_COBR_Remessa_Boletos(@IdConvenio, @Homologa, @Hoje) f ON f.ID_BOLETO = x.ID_BOLETO AND f.CODIGO = '';
            DELETE FROM @B WHERE MOVIMENTO = '';

            SELECT @Entradas = ISNULL(SUM(CASE x.MOVIMENTO WHEN '01' THEN 1 ELSE 0 END), 0), @Baixas = ISNULL(SUM(CASE x.MOVIMENTO WHEN '02' THEN 1 ELSE 0 END), 0),
                   @Valor = ISNULL(SUM(CASE x.MOVIMENTO WHEN '01' THEN x.VALOR ELSE 0 END), 0)
            FROM @B x;

            IF @Entradas + @Baixas = 0
                SET @Recusa = N'Não há nada para enviar ao banco: veja a prévia.';
            IF @Recusa = N'' AND (ISNULL(@QtdEntradas, @Entradas) <> @Entradas OR ISNULL(@QtdBaixas, @Baixas) <> @Baixas OR ISNULL(@ValorEntradas, @Valor) <> @Valor)
                SET @Recusa = N'A lista mudou desde a prévia: confira de novo antes de gerar.';
            IF @Recusa = N'' AND @Entradas * 4 + @Baixas * 2 > 99999
                SET @Recusa = N'São boletos demais para um arquivo só.';   -- a sequência dos registros tem 5 posições
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Numeração';
            SELECT @Sequencia = ISNULL(MAX(r.SEQUENCIA_DIA), 0) + 1 FROM COBR.Remessa r WITH (UPDLOCK, HOLDLOCK) WHERE r.BENEFICIARIO = @Beneficiario AND r.DT_ARQUIVO = @Hoje;

            INSERT INTO COBR.Remessa_Numero (ID_CONVENIO, HOMOLOGACAO, ULTIMO_NUMERO, USUARIO_CRIACAO)
            SELECT @IdConvenio, @Homologa, 0, @Usuario
            WHERE NOT EXISTS (SELECT 1 FROM COBR.Remessa_Numero n WITH (UPDLOCK, HOLDLOCK) WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa);

            SELECT @Numero = n.ULTIMO_NUMERO + 1 FROM COBR.Remessa_Numero n WITH (UPDLOCK, HOLDLOCK) WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa;

            IF @Sequencia > 999 OR @Numero > 999999
                SET @Recusa = N'A numeração das remessas chegou ao limite. Fale com o suporte.';
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            UPDATE n SET n.ULTIMO_NUMERO = @Numero, n.DT_ALTERACAO = @Agora, n.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa;

            SET @Arquivo = @Beneficiario + SUBSTRING('123456789OND', MONTH(@Hoje), 1) + RIGHT('0' + CONVERT(VARCHAR(2), DAY(@Hoje)), 2) + '.' + RIGHT('00' + CONVERT(VARCHAR(3), @Sequencia), 3);

            INSERT INTO COBR.Remessa (ID_CONVENIO, HOMOLOGACAO, NUMERO, BENEFICIARIO, DT_ARQUIVO, SEQUENCIA_DIA, ARQUIVO, QTD_ENTRADAS, QTD_BAIXAS, VALOR_ENTRADAS, DT_CRIACAO, USUARIO_CRIACAO)
            VALUES (@IdConvenio, @Homologa, @Numero, @Beneficiario, @Hoje, @Sequencia, @Arquivo, @Entradas, @Baixas, @Valor, @Agora, @Usuario);
            SET @IdRemessa = CONVERT(BIGINT, SCOPE_IDENTITY());

            INSERT INTO COBR.Remessa_Item (ID_REMESSA, ID_BOLETO, MOVIMENTO, USUARIO_CRIACAO)
            SELECT @IdRemessa, x.ID_BOLETO, x.MOVIMENTO, @Usuario FROM @B x ORDER BY x.MOVIMENTO, x.NOME, x.DT_VENCIMENTO, x.ID_BOLETO;

            SET @EtapaAtual = 'Montar o arquivo';
            SELECT @Conteudo = STRING_AGG(CAST(l.TEXTO + CHAR(13) + CHAR(10) AS VARCHAR(MAX)), '') WITHIN GROUP (ORDER BY l.LINHA), @Linhas = COUNT(*)
            FROM COBR.fn_COBR_Remessa_Linhas(@IdRemessa) l;

            SET @EtapaAtual = 'Conferir o arquivo';
            SELECT TOP (1) @Problema = N'Remessa reprovada na conferência, linha ' + CONVERT(NVARCHAR(10), f.LINHA) + N': ' + f.PROBLEMA
            FROM COBR.fn_COBR_Remessa_Conferir(@Conteudo, @IdRemessa) f ORDER BY f.LINHA;
            IF @Problema IS NOT NULL
                THROW 50001, @Problema, 1;

            SET @EtapaAtual = 'Guardar o arquivo';
            INSERT INTO COBR.Remessa_Arquivo (ID_REMESSA, CONTEUDO, QTD_LINHAS, HASH_SHA256, USUARIO_CRIACAO)
            VALUES (@IdRemessa, @Conteudo, @Linhas, CONVERT(CHAR(64), HASHBYTES('SHA2_256', @Conteudo), 2), @Usuario);

            UPDATE b SET b.SITUACAO = 'ENVIADO', b.MOTIVO_SITUACAO = N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' (' + @Arquivo + N').', b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b INNER JOIN @B x ON x.ID_BOLETO = b.ID_BOLETO
            WHERE x.MOVIMENTO = '01' AND b.SITUACAO = 'EMITIDO';
            IF @@ROWCOUNT <> @Entradas
                THROW 50001, N'Quantidade de boletos marcados diferente da conferida.', 1;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' gerada (' + @Arquivo + N'): ' + CONVERT(NVARCHAR(10), @Entradas)
                              + CASE @Entradas WHEN 1 THEN N' boleto novo e ' ELSE N' boletos novos e ' END + CONVERT(NVARCHAR(10), @Baixas)
                              + CASE @Baixas WHEN 1 THEN N' pedido de baixa.' ELSE N' pedidos de baixa.' END + N' Falta enviar pelo Sicredi Internet.'
                         ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRemessa AS ID, CASE WHEN @Recusa = N'' THEN @Numero END AS NUMERO, @Arquivo AS ARQUIVO, @Entradas AS QTD_ENTRADAS, @Baixas AS QTD_BAIXAS, @Valor AS VALOR_ENTRADAS, @Homologa AS HOMOLOGACAO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Problema IS NOT NULL THEN N'O arquivo não passou na conferência e não foi gerado. Nada mudou; o erro foi registrado para análise.'
                         ELSE N'Não foi possível gerar a remessa. Nada foi gravado; o erro foi registrado para análise.' END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS INT) AS NUMERO, CAST('' AS VARCHAR(12)) AS ARQUIVO, CAST(0 AS INT) AS QTD_ENTRADAS, CAST(0 AS INT) AS QTD_BAIXAS,
               CAST(0 AS DECIMAL(18,2)) AS VALOR_ENTRADAS, @Homologa AS HOMOLOGACAO;
    END CATCH;
END;
GO
