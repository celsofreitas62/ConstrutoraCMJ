/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Boleto_Site_Marcar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Marca "Boleto feito no site do Sicredi" em várias parcelas da empresa do
                convênio de uma vez, de um ou de vários lançamentos (B5b): as vendas vindas do
                Access têm um lançamento por parcela. @Parcelas: JSON com os números, [1,2].
                Só marca. O nosso número e a retirada da marca ficam na ficha do lançamento
                (COBR_Boleto_Site_Gravar). Mesma regra de quem pode: fn_COBR_Boleto_Site_Recusa.
                Tudo ou nada, com as parcelas travadas, como na emissão do boleto.
                Permissão: VER em COBR_CONVENIO e INCLUIR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_MARCADAS.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5b).

  Homologação (LOCAL):
    -- sql/testes/COBR/B5b_Homologacao_Convenio_Tela.sql
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Boleto_Site_Marcar]
    @IdUsuario   INT,
    @IdConvenio  INT,
    @Parcelas    NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Convenio_Boleto_Site_Marcar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @IdEmpresa  INT, @Qtd INT = 0;

    DROP TABLE IF EXISTS #M;
    CREATE TABLE #M (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, ID_LANCAMENTO BIGINT NULL, NUMERO SMALLINT NULL);

    BEGIN TRY
        SELECT @IdEmpresa = c.ID_EMPRESA FROM COBR.Convenio v INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA WHERE v.ID_CONVENIO = @IdConvenio;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 0 OR SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para marcar boletos do site: é preciso poder emitir boletos.';
        ELSE IF @IdEmpresa IS NULL
            SET @Recusa = N'Convênio não encontrado.';
        ELSE IF ISJSON(ISNULL(@Parcelas, N'')) = 0
            SET @Recusa = N'Marque pelo menos uma parcela.';

        IF @Recusa = N''
        BEGIN
            INSERT INTO #M (ID_PARCELA)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Parcelas) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
            IF @@ROWCOUNT = 0
                SET @Recusa = N'Marque pelo menos uma parcela.';
        END;

        IF @Recusa = N''
        BEGIN
            BEGIN TRANSACTION;

            SET @EtapaAtual = 'Conferir as parcelas';
            UPDATE m SET m.ID_LANCAMENTO = l.ID_LANCAMENTO, m.NUMERO = p.NUMERO
            FROM #M m
            INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = m.ID_PARCELA
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO AND l.ID_EMPRESA = @IdEmpresa;

            IF EXISTS (SELECT 1 FROM #M WHERE ID_LANCAMENTO IS NULL)
                SET @Recusa = N'Uma das parcelas não é mais desta empresa. Abra a lista de novo.';
            ELSE IF EXISTS (SELECT 1 FROM #M m INNER JOIN COBR.Boleto_Site s WITH (UPDLOCK, HOLDLOCK) ON s.ID_PARCELA = m.ID_PARCELA AND s.ATIVO = 1)
                SET @Recusa = N'Uma das parcelas já foi marcada por outra pessoa. Abra a lista de novo.';
            ELSE
                SELECT TOP (1) @Recusa = N'Conta a receber nº ' + CONVERT(NVARCHAR(20), m.ID_LANCAMENTO) + N', parcela ' + CONVERT(NVARCHAR(10), m.NUMERO) + N': ' + r.MOTIVO
                FROM #M m CROSS APPLY COBR.fn_COBR_Boleto_Site_Recusa(m.ID_PARCELA) r
                WHERE r.MOTIVO <> N''
                ORDER BY m.ID_PARCELA;

            IF @Recusa = N''
            BEGIN
                SET @EtapaAtual = 'Gravação';
                INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR, USUARIO_CRIACAO)
                SELECT p.ID_PARCELA, p.ID_LANCAMENTO, @IdEmpresa, p.NUMERO, p.DT_VENCIMENTO, p.SALDO, @Usuario
                FROM #M m INNER JOIN FIN.Parcela p ON p.ID_PARCELA = m.ID_PARCELA;
                SET @Qtd = @@ROWCOUNT;
            END;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN CONVERT(NVARCHAR(10), @Qtd) + N' parcela(s) marcada(s) com boleto do site.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD_MARCADAS;
        DROP TABLE IF EXISTS #M;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível marcar. Nada foi mudado; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_MARCADAS;
        DROP TABLE IF EXISTS #M;
    END CATCH;
END;
GO
