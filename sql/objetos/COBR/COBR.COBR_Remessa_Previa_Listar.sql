/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Previa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Prévia da próxima remessa de um convênio (B3a): boletos novos, pedidos de baixa e
                o que fica de fora, com o motivo. Não grava nada. A regra é a da
                fn_COBR_Remessa_Boletos, a mesma da geração (B3b).
                O ambiente vem do convênio: em HOMOLOGACAO, só os boletos de homologação.
                Recusa: sem permissão, convênio desligado, canal API, conta sem número ou dígito.
                Permissão: ENVIAR em COBR_BOLETO (a mesma da geração).
                Uma linha por boleto (os de fora primeiro), com os totais e a mensagem geral
                repetidos; sem boleto, uma linha com ID_BOLETO vazio.
                AVISO_GERAL: há remessa gerada e ainda não marcada como enviada.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = 2, @IdConvenio = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Previa_Listar]
    @IdUsuario   INT,
    @IdConvenio  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Previa_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @AvisoGeral NVARCHAR(400) = N'';
    DECLARE @Sucesso    BIT           = 0;
    DECLARE @Homologa   BIT           = 0;
    DECLARE @Proximo    INT           = 0;
    DECLARE @Entradas   INT           = 0;
    DECLARE @Baixas     INT           = 0;
    DECLARE @Fora       INT           = 0;
    DECLARE @Valor      DECIMAL(18,2) = 0;
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());

    DROP TABLE IF EXISTS #P;
    CREATE TABLE #P (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, MOVIMENTO CHAR(2) NOT NULL, CODIGO VARCHAR(40) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, AVISO NVARCHAR(400) NOT NULL);

    BEGIN TRY
        SET @Msg = COBR.fn_COBR_Remessa_Recusa(@IdUsuario, @IdConvenio);

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Montar a prévia';
            SELECT @Homologa = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio;
            SELECT @Proximo = ISNULL(MAX(n.ULTIMO_NUMERO), 0) + 1 FROM COBR.Remessa_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa;

            INSERT INTO #P (ID_BOLETO, MOVIMENTO, CODIGO, MENSAGEM, AVISO)
            SELECT f.ID_BOLETO, f.MOVIMENTO, f.CODIGO, f.MENSAGEM, f.AVISO FROM COBR.fn_COBR_Remessa_Boletos(@IdConvenio, @Homologa, @Hoje) f;

            SELECT @Entradas = ISNULL(SUM(CASE WHEN p.CODIGO = '' AND p.MOVIMENTO = '01' THEN 1 ELSE 0 END), 0),
                   @Baixas   = ISNULL(SUM(CASE WHEN p.CODIGO = '' AND p.MOVIMENTO = '02' THEN 1 ELSE 0 END), 0),
                   @Fora     = ISNULL(SUM(CASE WHEN p.CODIGO <> '' THEN 1 ELSE 0 END), 0),
                   @Valor    = ISNULL(SUM(CASE WHEN p.CODIGO = '' AND p.MOVIMENTO = '01' THEN b.VALOR ELSE 0 END), 0)
            FROM #P p INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO;

            SELECT @AvisoGeral = N'Falta marcar como enviada: ' + STRING_AGG(N'remessa nº ' + CONVERT(NVARCHAR(10), r.NUMERO) + N' (' + r.ARQUIVO + N')', N', ') WITHIN GROUP (ORDER BY r.NUMERO) + N'.'
            FROM (SELECT TOP (5) x.NUMERO, x.ARQUIVO FROM COBR.Remessa x
                  WHERE x.ID_CONVENIO = @IdConvenio AND x.HOMOLOGACAO = @Homologa AND x.SITUACAO = 'GERADA' ORDER BY x.NUMERO) r;
            SET @AvisoGeral = ISNULL(@AvisoGeral, N'');

            SET @Sucesso = CASE WHEN @Entradas + @Baixas > 0 THEN 1 ELSE 0 END;
            SET @Msg = CASE WHEN @Entradas + @Baixas + @Fora = 0 THEN N'Não há nada para enviar ao banco neste convênio.'
                            WHEN @Sucesso = 0 THEN N'Nada pode ir nesta remessa: veja o motivo de cada boleto.'
                            ELSE CONVERT(NVARCHAR(10), @Entradas) + CASE @Entradas WHEN 1 THEN N' boleto novo e ' ELSE N' boletos novos e ' END
                               + CONVERT(NVARCHAR(10), @Baixas) + CASE @Baixas WHEN 1 THEN N' pedido de baixa.' ELSE N' pedidos de baixa.' END
                               + CASE WHEN @Fora > 0 THEN N' ' + CONVERT(NVARCHAR(10), @Fora) + N' de fora: veja o motivo.' ELSE N'' END END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND XACT_STATE() = -1 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Entradas = 0, @Baixas = 0, @Fora = 0, @Valor = 0, @AvisoGeral = N'',
               @Msg = N'Não foi possível montar a prévia da remessa. O erro foi registrado para análise.';
        SELECT @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL, @AvisoGeral AS AVISO_GERAL, @Homologa AS HOMOLOGACAO, @Proximo AS PROXIMO_NUMERO,
               @Entradas AS QTD_ENTRADAS, @Baixas AS QTD_BAIXAS, @Fora AS QTD_FORA, @Valor AS VALOR_ENTRADAS,
               CAST(NULL AS BIGINT) AS ID_BOLETO, CAST('' AS CHAR(2)) AS MOVIMENTO, CAST('' AS VARCHAR(40)) AS CODIGO, CAST(N'' AS NVARCHAR(400)) AS MENSAGEM, CAST(N'' AS NVARCHAR(400)) AS AVISO,
               CAST('' AS VARCHAR(11)) AS NOSSO_NUMERO, CAST(N'' AS NVARCHAR(150)) AS CLIENTE, CAST(NULL AS SMALLINT) AS PARCELA, CAST(NULL AS SMALLINT) AS QTD_PARCELAS,
               CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS VALOR;
        RETURN;
    END CATCH;

    SELECT @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL, @AvisoGeral AS AVISO_GERAL, @Homologa AS HOMOLOGACAO, @Proximo AS PROXIMO_NUMERO,
           @Entradas AS QTD_ENTRADAS, @Baixas AS QTD_BAIXAS, @Fora AS QTD_FORA, @Valor AS VALOR_ENTRADAS,
           p.ID_BOLETO, CAST(ISNULL(p.MOVIMENTO, '') AS CHAR(2)) AS MOVIMENTO, CAST(ISNULL(p.CODIGO, '') AS VARCHAR(40)) AS CODIGO,
           CAST(ISNULL(p.MENSAGEM, N'') AS NVARCHAR(400)) AS MENSAGEM, CAST(ISNULL(p.AVISO, N'') AS NVARCHAR(400)) AS AVISO,
           CAST(ISNULL(b.NOSSO_NUMERO_TEXTO, '') AS VARCHAR(11)) AS NOSSO_NUMERO, CAST(ISNULL(b.PAGADOR_NOME, N'') AS NVARCHAR(150)) AS CLIENTE, b.PARCELA, b.QTD_PARCELAS,
           b.DT_VENCIMENTO, b.VALOR
    FROM (SELECT 1 AS UMA) u
    LEFT JOIN #P p          ON 1 = 1
    LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO
    ORDER BY CASE WHEN p.CODIGO <> '' THEN 0 WHEN p.AVISO <> N'' THEN 1 ELSE 2 END, p.MOVIMENTO, b.PAGADOR_NOME, b.DT_VENCIMENTO, p.ID_BOLETO;
    DROP TABLE IF EXISTS #P;
END;
GO
