/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Previa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Prévia do retorno do banco (B4a): lê o texto do arquivo e mostra o que vai acontecer com
                cada boleto. Não grava nada. Regras: fn_COBR_Retorno_Abrir (arquivo) e
                fn_COBR_Retorno_Titulos (boletos), as mesmas da gravação.
                Permissão: IMPORTAR em COBR_BOLETO.
                Devolve os dados gerais repetidos em cada linha (sempre ao menos 1 linha) e um
                título por linha: primeiro o que a pessoa precisa conferir. HASH_SHA256 volta na
                gravação, para confirmar que é o mesmo arquivo da prévia.
                VALOR_TARIFAS só informa: a tarifa entra pelo extrato.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (23/12/2026) - B4b: a remessa respondida sai da fn_COBR_Retorno_Prova_Envio.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Previa_Listar]
    @IdUsuario  INT,
    @Conteudo   VARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_Previa_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Conferir o arquivo';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Aviso      NVARCHAR(400) = N'';
    DECLARE @Remessas   NVARCHAR(400);
    DECLARE @Empresa    NVARCHAR(150) = N'';
    DECLARE @Hash       CHAR(64)      = '';
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Geracao    DATETIME2(0);
    DECLARE @IdConvenio INT;
    DECLARE @Sucesso    BIT = 0, @Homologa BIT = 0;
    DECLARE @Numero     INT = 0, @Qtd INT = 0, @Pagos INT = 0, @Registros INT = 0, @Recusas INT = 0, @Baixados INT = 0, @Conferir INT = 0, @DeFora INT = 0;
    DECLARE @Valor      DECIMAL(18,2) = 0, @Tarifas DECIMAL(18,2) = 0;

    DROP TABLE IF EXISTS #T;
    CREATE TABLE #T
    (
        LINHA              INT            NOT NULL,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL,
        ID_BOLETO          BIGINT         NULL,
        ACAO               VARCHAR(15)    NOT NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        MENSAGEM           NVARCHAR(400)  NOT NULL,
        AVISO              NVARCHAR(400)  NOT NULL,
        MULTA              DECIMAL(18,2)  NOT NULL,
        JUROS              DECIMAL(18,2)  NOT NULL
    );

    BEGIN TRY
        SELECT @Msg = a.MENSAGEM, @Aviso = a.AVISO, @IdConvenio = a.ID_CONVENIO, @Homologa = a.HOMOLOGACAO, @Numero = a.NUMERO, @Geracao = a.DT_GERACAO, @Hash = a.HASH_SHA256
        FROM COBR.fn_COBR_Retorno_Abrir(@IdUsuario, @Conteudo) a;
        SELECT @Empresa = e.RAZAO_SOCIAL
        FROM COBR.Convenio v INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE v.ID_CONVENIO = @IdConvenio;

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Montar a prévia';
            INSERT INTO #T SELECT t.* FROM COBR.fn_COBR_Retorno_Titulos(@Conteudo, @IdConvenio, @Homologa, @Hoje) t;

            SELECT @Qtd       = COUNT(*),
                   @Pagos     = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN 1 ELSE 0 END), 0),
                   @Valor     = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN t.VALOR_PAGO ELSE 0 END), 0),
                   @Registros = ISNULL(SUM(CASE WHEN t.ACAO = 'REGISTRAR' THEN 1 ELSE 0 END), 0),
                   @Recusas   = ISNULL(SUM(CASE WHEN t.ACAO IN ('RECUSAR', 'RECUSA_PEDIDO') THEN 1 ELSE 0 END), 0),
                   @Baixados  = ISNULL(SUM(CASE WHEN t.ACAO = 'BAIXAR' THEN 1 ELSE 0 END), 0),
                   @Conferir  = ISNULL(SUM(CASE WHEN t.ACAO = 'CONFERIR' THEN 1 ELSE 0 END), 0),
                   @DeFora    = ISNULL(SUM(CASE WHEN t.ACAO = 'DE_FORA' THEN 1 ELSE 0 END), 0),
                   @Tarifas   = ISNULL(SUM(CASE WHEN t.MOVIMENTO = '28' THEN t.TARIFA ELSE 0 END), 0)
            FROM #T t;

            -- resposta de boleto de remessa ainda não marcada: ela foi enviada, e a gravação marca sozinha
            SELECT @Remessas = STRING_AGG(N'nº ' + CONVERT(NVARCHAR(10), r.NUMERO), N', ') WITHIN GROUP (ORDER BY r.NUMERO)
            FROM COBR.Remessa r
            WHERE r.ID_CONVENIO = @IdConvenio AND r.SITUACAO = 'GERADA'
              AND EXISTS (SELECT 1 FROM COBR.Remessa_Item i INNER JOIN #T t ON t.ID_BOLETO = i.ID_BOLETO
                                 CROSS APPLY COBR.fn_COBR_Retorno_Prova_Envio(i.MOVIMENTO, t.MOVIMENTO, t.MOTIVOS, t.ACAO, t.CODIGO) e WHERE i.ID_REMESSA = r.ID_REMESSA AND i.ATIVO = 1 AND e.PROVA = 1);
            IF @Remessas IS NOT NULL
                SET @Aviso = LEFT(@Aviso + CASE WHEN @Aviso <> N'' THEN N' ' ELSE N'' END + N'O banco já respondeu a remessa ' + @Remessas + N': ela será marcada como enviada.', 400);

            SET @Sucesso = 1;
            SET @Msg = CASE WHEN @Qtd = 0 THEN N'O banco não informou nenhum boleto neste arquivo.'
                            ELSE N'Retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N': '
                               + CONVERT(NVARCHAR(10), @Pagos) + CASE @Pagos WHEN 1 THEN N' pagamento' ELSE N' pagamentos' END + N' (R$ ' + FORMAT(@Valor, 'N2', 'pt-BR') + N'), '
                               + CONVERT(NVARCHAR(10), @Registros) + CASE @Registros WHEN 1 THEN N' registrado' ELSE N' registrados' END
                               + CASE WHEN @Recusas > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Recusas) + CASE @Recusas WHEN 1 THEN N' recusado' ELSE N' recusados' END ELSE N'' END
                               + CASE WHEN @Baixados > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Baixados) + CASE @Baixados WHEN 1 THEN N' baixado' ELSE N' baixados' END ELSE N'' END
                               + CASE WHEN @DeFora > 0 THEN N', ' + CONVERT(NVARCHAR(10), @DeFora) + N' de fora do SisCMJ' ELSE N'' END
                               + CASE WHEN @Conferir > 0 THEN N'. Para conferir: ' + CONVERT(NVARCHAR(10), @Conferir) ELSE N'' END + N'.' END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND XACT_STATE() = -1 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Aviso = N'', @Qtd = 0, @Pagos = 0, @Valor = 0, @Registros = 0, @Recusas = 0, @Baixados = 0, @Conferir = 0, @DeFora = 0, @Tarifas = 0,
               @Msg = N'Não foi possível ler o retorno do banco. O erro foi registrado para análise.';
        IF OBJECT_ID(N'tempdb..#T') IS NOT NULL DELETE FROM #T;
    END CATCH;

    SELECT CAST(@Sucesso AS BIT) AS SUCESSO_GERAL, CAST(@Msg AS NVARCHAR(400)) AS MENSAGEM_GERAL, CAST(@Aviso AS NVARCHAR(400)) AS AVISO_GERAL, @IdConvenio AS ID_CONVENIO, CAST(@Empresa AS NVARCHAR(150)) AS EMPRESA, @Homologa AS HOMOLOGACAO,
           @Numero AS NUMERO, @Geracao AS DT_GERACAO, @Qtd AS QTD_TITULOS, @Pagos AS QTD_PAGOS, @Valor AS VALOR_PAGOS, @Registros AS QTD_REGISTRADOS, @Recusas AS QTD_RECUSADOS,
           @Baixados AS QTD_BAIXADOS, @Conferir AS QTD_CONFERIR, @DeFora AS QTD_DE_FORA, @Tarifas AS VALOR_TARIFAS, @Hash AS HASH_SHA256,
           t.LINHA, CAST(ISNULL(t.ACAO, '') AS VARCHAR(15)) AS ACAO, CAST(ISNULL(t.CODIGO, '') AS VARCHAR(40)) AS CODIGO, CAST(ISNULL(t.MENSAGEM, N'') AS NVARCHAR(400)) AS MENSAGEM,
           CAST(ISNULL(t.AVISO, N'') AS NVARCHAR(400)) AS AVISO, CAST(ISNULL(t.MOVIMENTO, '') AS CHAR(2)) AS MOVIMENTO, t.ID_BOLETO, b.ID_LANCAMENTO, b.ID_PARCELA,
           CAST(COALESCE(b.NOSSO_NUMERO_TEXTO, t.NOSSO_NUMERO, '') AS VARCHAR(20)) AS NOSSO_NUMERO, CAST(COALESCE(b.PAGADOR_NOME, t.PAGADOR_NOME, N'') AS NVARCHAR(150)) AS CLIENTE,
           CAST(ISNULL(t.PAGADOR_CPF_CNPJ, '') AS VARCHAR(14)) AS CPF_CNPJ, b.PARCELA, b.QTD_PARCELAS, t.DT_VENCIMENTO, t.VALOR, t.MULTA, t.JUROS, t.VALOR_PAGO, t.DT_OCORRENCIA, t.DT_CREDITO, t.TARIFA
    FROM (SELECT 1 AS UMA) u
    LEFT JOIN #T t          ON 1 = 1
    LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    ORDER BY CASE t.ACAO WHEN 'CONFERIR' THEN 1 WHEN 'DE_FORA' THEN 2 WHEN 'RECUSAR' THEN 3 WHEN 'RECUSA_PEDIDO' THEN 4 WHEN 'PAGAR' THEN 5 WHEN 'BAIXAR' THEN 6 WHEN 'REGISTRAR' THEN 7 WHEN 'QRCODE' THEN 8 ELSE 9 END, t.LINHA;
    DROP TABLE IF EXISTS #T;
END;
GO
