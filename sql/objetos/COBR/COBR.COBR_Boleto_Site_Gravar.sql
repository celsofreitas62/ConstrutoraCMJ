/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Site_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Marca, desmarca ou acerta o nosso número do boleto feito no site do Sicredi,
                numa ou em várias parcelas do lançamento (B5a, regras 1 a 3 do desenho).
                @Itens: JSON com as parcelas mexidas, [{"id":1,"marcado":true,"nossoNumero":""}].
                Nosso número é opcional: 9 números, com ou sem barra e hífen, e não se repete
                noutra parcela marcada da mesma empresa.
                Tudo ou nada: uma parcela que não pode recusa todas, com o motivo.
                Não muda valor, saldo, situação nem baixa. A parcela fica travada durante a
                gravação, na mesma ordem da COBR_Boleto_Emitir: nunca sai boleto do SisCMJ e
                marca do site ao mesmo tempo.
                Permissão: INCLUIR em COBR_BOLETO (quem emite boleto).
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_MARCADAS, QTD_RETIRADAS, QTD_ALTERADAS.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5a).

  Homologação (LOCAL):
    -- sql/testes/COBR/B5a_Homologacao_Boleto_Site.sql
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Site_Gravar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT,
    @Itens         NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Site_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @Marcadas   INT = 0, @Retiradas INT = 0, @Alteradas INT = 0;

    DROP TABLE IF EXISTS #I;
    CREATE TABLE #I (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, MARCADO BIT NOT NULL, NOSSO_NUMERO VARCHAR(50) NOT NULL, NUMERO SMALLINT NULL, ID_ATUAL BIGINT NULL, NUMERO_ATUAL VARCHAR(9) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para marcar boletos do site: é preciso poder emitir boletos.';
        IF @Recusa = N'' AND ISJSON(ISNULL(@Itens, N'')) = 0
            SET @Recusa = N'Escolha pelo menos uma parcela.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM OPENJSON(@Itens) WITH (id BIGINT '$.id') j GROUP BY j.id HAVING COUNT(*) > 1 OR j.id IS NULL)
            SET @Recusa = N'A lista de parcelas veio com erro. Abra a janela de novo.';

        IF @Recusa = N''
        BEGIN
            INSERT INTO #I (ID_PARCELA, MARCADO, NOSSO_NUMERO)
            SELECT j.id, ISNULL(j.marcado, 0),
                   REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(j.nossoNumero, ''), ' ', ''), '/', ''), '-', ''), '.', '')
            FROM OPENJSON(@Itens) WITH (id BIGINT '$.id', marcado BIT '$.marcado', nossoNumero VARCHAR(50) '$.nossoNumero') j;
            IF @@ROWCOUNT = 0
                SET @Recusa = N'Nada foi mudado.';
        END;

        IF @Recusa = N''
        BEGIN
            BEGIN TRANSACTION;

            SET @EtapaAtual = 'Conferir as parcelas';
            UPDATE i SET i.NUMERO = p.NUMERO
            FROM #I i INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = i.ID_PARCELA
            WHERE p.ID_LANCAMENTO = @IdLancamento;

            UPDATE i SET i.ID_ATUAL = s.ID_BOLETO_SITE, i.NUMERO_ATUAL = s.NOSSO_NUMERO
            FROM #I i INNER JOIN COBR.Boleto_Site s WITH (UPDLOCK, HOLDLOCK) ON s.ID_PARCELA = i.ID_PARCELA AND s.ATIVO = 1;

            IF EXISTS (SELECT 1 FROM #I WHERE NUMERO IS NULL)
                SET @Recusa = N'Uma das parcelas não existe mais neste lançamento. Abra a ficha de novo.';

            -- marca nova: a parcela tem de aceitar
            IF @Recusa = N''
                SELECT TOP (1) @Recusa = N'Parcela ' + CONVERT(NVARCHAR(10), i.NUMERO) + N': ' + r.MOTIVO
                FROM #I i CROSS APPLY COBR.fn_COBR_Boleto_Site_Recusa(i.ID_PARCELA) r
                WHERE i.MARCADO = 1 AND i.ID_ATUAL IS NULL AND r.MOTIVO <> N''
                ORDER BY i.NUMERO;

            IF @Recusa = N''
                SELECT TOP (1) @Recusa = N'Parcela ' + CONVERT(NVARCHAR(10), i.NUMERO) + N': o nosso número tem 9 números, como 26/100001-2. Confira no boleto ou deixe em branco.'
                FROM #I i
                WHERE i.MARCADO = 1 AND i.NOSSO_NUMERO <> '' AND (LEN(i.NOSSO_NUMERO) <> 9 OR i.NOSSO_NUMERO LIKE '%[^0-9]%')
                ORDER BY i.NUMERO;

            IF @Recusa = N''
                SELECT TOP (1) @Recusa = N'Parcela ' + CONVERT(NVARCHAR(10), i.NUMERO) + N': o nosso número ' + i.NOSSO_NUMERO + N' já está na parcela '
                                       + CONVERT(NVARCHAR(10), o.NUMERO) + N' da conta a receber nº ' + CONVERT(NVARCHAR(20), o.ID_LANCAMENTO) + N'.'
                FROM #I i
                INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = @IdLancamento
                CROSS APPLY (SELECT x.NUMERO, @IdLancamento AS ID_LANCAMENTO FROM #I x WHERE x.MARCADO = 1 AND x.NOSSO_NUMERO = i.NOSSO_NUMERO AND x.ID_PARCELA < i.ID_PARCELA
                             UNION ALL
                             SELECT p.NUMERO, p.ID_LANCAMENTO FROM COBR.Boleto_Site s INNER JOIN FIN.Parcela p ON p.ID_PARCELA = s.ID_PARCELA
                             WHERE s.ID_EMPRESA = l.ID_EMPRESA AND s.NOSSO_NUMERO = i.NOSSO_NUMERO AND s.ATIVO = 1 AND NOT EXISTS (SELECT 1 FROM #I y WHERE y.ID_PARCELA = s.ID_PARCELA)) o
                WHERE i.MARCADO = 1 AND i.NOSSO_NUMERO <> ''
                ORDER BY i.NUMERO;

            IF @Recusa = N''
            BEGIN
                SET @EtapaAtual = 'Gravação';
                UPDATE s SET s.ATIVO = 0, s.DT_RETIRADA = @Agora, s.USUARIO_RETIRADA = @Usuario, s.DT_ALTERACAO = @Agora, s.USUARIO_ALTERACAO = @Usuario
                FROM COBR.Boleto_Site s INNER JOIN #I i ON i.ID_ATUAL = s.ID_BOLETO_SITE
                WHERE i.MARCADO = 0;
                SET @Retiradas = @@ROWCOUNT;

                UPDATE s SET s.NOSSO_NUMERO = i.NOSSO_NUMERO, s.DT_ALTERACAO = @Agora, s.USUARIO_ALTERACAO = @Usuario
                FROM COBR.Boleto_Site s INNER JOIN #I i ON i.ID_ATUAL = s.ID_BOLETO_SITE
                WHERE i.MARCADO = 1 AND i.NOSSO_NUMERO <> i.NUMERO_ATUAL;
                SET @Alteradas = @@ROWCOUNT;

                INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR, NOSSO_NUMERO, USUARIO_CRIACAO)
                SELECT p.ID_PARCELA, p.ID_LANCAMENTO, l.ID_EMPRESA, p.NUMERO, p.DT_VENCIMENTO, p.SALDO, i.NOSSO_NUMERO, @Usuario
                FROM #I i
                INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = i.ID_PARCELA
                INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                WHERE i.MARCADO = 1 AND i.ID_ATUAL IS NULL;
                SET @Marcadas = @@ROWCOUNT;

            END;

            IF @Recusa = N'' AND @Marcadas + @Retiradas + @Alteradas = 0
                SET @Recusa = N'Nada foi mudado.';

            COMMIT TRANSACTION;
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                         ELSE STUFF(CASE WHEN @Marcadas > 0  THEN N' ' + CONVERT(NVARCHAR(10), @Marcadas)  + N' parcela(s) marcada(s) com boleto do site.' ELSE N'' END
                                  + CASE WHEN @Retiradas > 0 THEN N' ' + CONVERT(NVARCHAR(10), @Retiradas) + N' marca(s) retirada(s).' ELSE N'' END
                                  + CASE WHEN @Alteradas > 0 THEN N' ' + CONVERT(NVARCHAR(10), @Alteradas) + N' nosso(s) número(s) acertado(s).' ELSE N'' END, 1, 1, N'') END AS NVARCHAR(400)) AS MENSAGEM,
               @Marcadas AS QTD_MARCADAS, @Retiradas AS QTD_RETIRADAS, @Alteradas AS QTD_ALTERADAS;
        DROP TABLE IF EXISTS #I;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar. Nada foi mudado; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_MARCADAS, 0 AS QTD_RETIRADAS, 0 AS QTD_ALTERADAS;
        DROP TABLE IF EXISTS #I;
    END CATCH;
END;
GO
