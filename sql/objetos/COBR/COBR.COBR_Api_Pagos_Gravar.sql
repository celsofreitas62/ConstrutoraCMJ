/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Grava os pagamentos que a API do Sicredi informou (B7e; regra 3 aprovada pelo Celso em
                23/12/2026), pelo mesmo caminho do arquivo de retorno: COBR.Retorno (ORIGEM = API, um por
                convênio e dia) e COBR.Retorno_Item. Usada só pelo serviço. Tudo ou nada.
                Não mexe no financeiro: quem baixa é a COBR_Retorno_Baixar, pela
                COBR_Retorno_Credito_Processar, que o serviço chama no fim da consulta.
                O que fazer com cada um: fn_COBR_Retorno_Pagamento (a mesma do arquivo). Multa e juros são
                os do banco, já separados. Boleto que não é do SisCMJ fica como DE_FORA.
                Pago sem data de crédito: espera a próxima consulta por 2 dias; depois entra para
                alguém conferir (SEM_DATA).
                valorDetalhe (a consulta do boleto) diferente do valor pago da lista: VALOR_NAO_FECHA.
                @Itens: ver fn_COBR_Api_Pagos_Ler. @Hoje só para teste.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_NOVOS, QTD_PAGOS, VALOR_PAGOS, QTD_CONFERIR, QTD_DE_FORA, QTD_ESPERA.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Gravar]
    @IdConvenio    INT,
    @IdRequisicao  UNIQUEIDENTIFIER,
    @Itens         NVARCHAR(MAX),
    @Hoje          DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Travar';
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @Dias       INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Movimento  CHAR(2)       = '06';   -- liquidação, na tabela do banco (fn_COBR_Retorno_Movimentos)
    DECLARE @IdConta    INT, @IdRetorno BIGINT, @Linha INT, @Trava INT, @Numero INT, @Espera INT = 0;
    DECLARE @Novos      INT = 0, @Pagos INT = 0, @Conferir INT = 0, @DeFora INT = 0, @TotalPagos DECIMAL(18,2) = 0;

    BEGIN TRY
        SET @Hoje = ISNULL(@Hoje, CONVERT(DATE, @Agora));
        DROP TABLE IF EXISTS #ApItem; DROP TABLE IF EXISTS #ApRegra;
        -- criada antes: com SELECT INTO, o SQL Server supõe coluna sem nulo na leitura do JSON e para com o erro 681
        CREATE TABLE #ApItem (ORDEM INT NULL, NOSSO_NUMERO VARCHAR(20) NULL, SEU_NUMERO VARCHAR(15) NULL, TIPO NVARCHAR(60) NULL, DT_PAGO DATE NULL, VALOR DECIMAL(18,2) NULL, VALOR_PAGO DECIMAL(18,2) NULL, JUROS DECIMAL(18,2) NULL,
                              MULTA DECIMAL(18,2) NULL, DESCONTO DECIMAL(18,2) NULL, ABATIMENTO DECIMAL(18,2) NULL, DT_CREDITO DATE NULL, VALOR_DETALHE DECIMAL(18,2) NULL, DT_VENCIMENTO DATE NULL, DOCUMENTO VARCHAR(14) NULL, NOME NVARCHAR(40) NULL,
                              ID_BOLETO BIGINT NULL, VEZ_BOLETO INT NULL, OUTROS_DADOS BIT NULL);

        BEGIN TRANSACTION;
        IF NOT EXISTS (SELECT 1 FROM COBR.Api_Pagos a WITH (UPDLOCK, HOLDLOCK) WHERE a.ID_CONVENIO = @IdConvenio AND a.ID_REQUISICAO = @IdRequisicao)
        BEGIN
            COMMIT TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Esta consulta não está mais valendo.' AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS INT) AS QTD_NOVOS, CAST(0 AS INT) AS QTD_PAGOS, CAST(0 AS DECIMAL(18,2)) AS VALOR_PAGOS,
                   CAST(0 AS INT) AS QTD_CONFERIR, CAST(0 AS INT) AS QTD_DE_FORA, CAST(0 AS INT) AS QTD_ESPERA;
            RETURN;
        END;
        -- consulta demorada: continua sendo desta captura
        UPDATE COBR.Api_Pagos SET DT_PROXIMA = DATEADD(MINUTE, 30, @Agora) WHERE ID_CONVENIO = @IdConvenio;

        -- mesma ordem do sistema: parcela, convênio, boleto
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK)
        WHERE p.ID_PARCELA IN (SELECT b.ID_PARCELA FROM COBR.Boleto b INNER JOIN COBR.fn_COBR_Api_Pagos_Ler(@IdConvenio, @Itens) v ON v.NOSSO_NUMERO = b.NOSSO_NUMERO WHERE b.ID_CONVENIO = @IdConvenio);
        SELECT @IdConta = v.ID_CONTA FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK)
        WHERE b.ID_CONVENIO = @IdConvenio AND b.NOSSO_NUMERO IN (SELECT v.NOSSO_NUMERO FROM COBR.fn_COBR_Api_Pagos_Ler(@IdConvenio, @Itens) v);

        SET @EtapaAtual = 'Ler os pagos';
        INSERT INTO #ApItem (ORDEM, NOSSO_NUMERO, SEU_NUMERO, TIPO, DT_PAGO, VALOR, VALOR_PAGO, JUROS, MULTA, DESCONTO, ABATIMENTO, DT_CREDITO, VALOR_DETALHE, DT_VENCIMENTO, DOCUMENTO, NOME, ID_BOLETO, VEZ_BOLETO, OUTROS_DADOS)
        SELECT v.ORDEM, v.NOSSO_NUMERO, v.SEU_NUMERO, v.TIPO, v.DT_PAGO, v.VALOR, v.VALOR_PAGO, v.JUROS, v.MULTA, v.DESCONTO, v.ABATIMENTO, v.DT_CREDITO, v.VALOR_DETALHE, v.DT_VENCIMENTO, v.DOCUMENTO, v.NOME, b.ID_BOLETO, CASE WHEN b.ID_BOLETO IS NULL THEN 1 ELSE ROW_NUMBER() OVER (PARTITION BY v.NOSSO_NUMERO ORDER BY v.ORDEM) END AS VEZ_BOLETO,
               CAST(CASE WHEN v.VALOR <> b.VALOR OR v.DT_VENCIMENTO <> b.DT_VENCIMENTO OR TRY_CONVERT(BIGINT, NULLIF(v.SEU_NUMERO, '')) <> b.ID_BOLETO THEN 1 ELSE 0 END AS BIT) AS OUTROS_DADOS
        FROM COBR.fn_COBR_Api_Pagos_Ler(@IdConvenio, @Itens) v
        LEFT JOIN COBR.Boleto b ON b.ID_CONVENIO = @IdConvenio AND b.NOSSO_NUMERO = v.NOSSO_NUMERO
        WHERE v.NOVO = 1 AND v.NOSSO_NUMERO <> '' AND v.VALOR_PAGO > 0;

        DELETE FROM #ApItem WHERE DT_CREDITO IS NULL AND DT_PAGO >= DATEADD(DAY, -2, @Hoje);
        SET @Espera = @@ROWCOUNT;

        SET @EtapaAtual = 'Aplicar as regras';
        SELECT i.ORDEM, CAST(LEFT(x.BASE + r.TEXTO, 400) AS NVARCHAR(400)) AS MENSAGEM, r.ACAO, r.CODIGO, r.AVISO
        INTO #ApRegra
        FROM #ApItem i
        CROSS APPLY (SELECT CASE WHEN i.ID_BOLETO IS NULL THEN N'Boleto emitido fora do SisCMJ. ' ELSE N'' END + N'Pago' + CASE WHEN i.TIPO LIKE N'%PIX%' THEN N' por PIX' ELSE N'' END + N'.' AS BASE) x
        OUTER APPLY (SELECT f.ACAO, f.CODIGO, f.TEXTO, f.AVISO
                     FROM COBR.fn_COBR_Retorno_Pagamento(i.ID_BOLETO, @IdConta, 'API', 0, i.VALOR, i.MULTA + i.JUROS, ABS(i.DESCONTO) + ABS(i.ABATIMENTO), i.VALOR_PAGO, ISNULL(i.VALOR_DETALHE, i.VALOR_PAGO), i.DT_PAGO, i.DT_CREDITO,
                                                         i.VEZ_BOLETO, @Hoje, @Dias) f WHERE i.ID_BOLETO IS NOT NULL) f
        CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Outro_Caminho(@IdConvenio, i.NOSSO_NUMERO, 'API', i.VALOR_PAGO, i.DT_PAGO, @Dias) o) THEN 1 ELSE 0 END AS OUTRO_CAMINHO) h
        CROSS APPLY (SELECT CAST(CASE WHEN i.ID_BOLETO IS NULL AND h.OUTRO_CAMINHO = 1 THEN 'INFORMAR' WHEN i.ID_BOLETO IS NULL THEN 'DE_FORA'
                                      WHEN i.OUTROS_DADOS = 1 AND f.CODIGO NOT IN ('HOMOLOGACAO', 'JA_FEITO') THEN 'CONFERIR' ELSE f.ACAO END AS VARCHAR(15)) AS ACAO,
                            CAST(CASE WHEN i.ID_BOLETO IS NULL AND h.OUTRO_CAMINHO = 1 THEN 'JA_FEITO' WHEN i.ID_BOLETO IS NULL THEN ''
                                      WHEN i.OUTROS_DADOS = 1 AND f.CODIGO NOT IN ('HOMOLOGACAO', 'JA_FEITO') THEN 'DADOS_NAO_BATEM' ELSE f.CODIGO END AS VARCHAR(40)) AS CODIGO,
                            CASE WHEN i.ID_BOLETO IS NULL AND h.OUTRO_CAMINHO = 1 THEN N' O SisCMJ já sabia deste pagamento, pelo arquivo de retorno.' WHEN i.ID_BOLETO IS NULL THEN N''
                                 WHEN i.OUTROS_DADOS = 1 AND f.CODIGO NOT IN ('HOMOLOGACAO', 'JA_FEITO') THEN N' O número do boleto, o vencimento ou o valor que o banco informou é diferente do que está no SisCMJ.' ELSE f.TEXTO END AS TEXTO,
                            CAST(CASE WHEN i.ID_BOLETO IS NULL OR i.OUTROS_DADOS = 1 THEN N'' ELSE f.AVISO END AS NVARCHAR(400)) AS AVISO) r;

        SELECT @Novos = COUNT(*), @Pagos = ISNULL(SUM(CASE r.ACAO WHEN 'PAGAR' THEN 1 ELSE 0 END), 0), @TotalPagos = ISNULL(SUM(CASE r.ACAO WHEN 'PAGAR' THEN i.VALOR_PAGO ELSE 0 END), 0),
               @Conferir = ISNULL(SUM(CASE r.ACAO WHEN 'CONFERIR' THEN 1 ELSE 0 END), 0), @DeFora = ISNULL(SUM(CASE r.ACAO WHEN 'DE_FORA' THEN 1 ELSE 0 END), 0)
        FROM #ApItem i INNER JOIN #ApRegra r ON r.ORDEM = i.ORDEM;

        IF @Novos > 0
        BEGIN
            SET @EtapaAtual = 'Guardar os pagos';
            SET @Numero = CONVERT(INT, CONVERT(CHAR(6), @Hoje, 12));   -- aammdd
            SELECT @IdRetorno = r.ID_RETORNO FROM COBR.Retorno r WITH (UPDLOCK, HOLDLOCK) WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = 0 AND r.ORIGEM = 'API' AND r.NUMERO = @Numero;
            IF @IdRetorno IS NULL
            BEGIN
                INSERT INTO COBR.Retorno (ID_CONVENIO, HOMOLOGACAO, ORIGEM, NUMERO, ARQUIVO, DT_GERACAO, HASH_SHA256, DT_CRIACAO, USUARIO_CRIACAO)
                VALUES (@IdConvenio, 0, 'API', @Numero, N'', @Hoje, CONVERT(CHAR(64), HASHBYTES('SHA2_256', CONCAT('API|', @IdConvenio, '|', @Numero)), 2), @Agora, N'sistema');
                SET @IdRetorno = CONVERT(BIGINT, SCOPE_IDENTITY());
            END;
            SELECT @Linha = ISNULL(MAX(i.LINHA), 0) FROM COBR.Retorno_Item i WHERE i.ID_RETORNO = @IdRetorno;

            INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO,
                                           VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID, ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, SITUACAO, DT_CRIACAO, USUARIO_CRIACAO)
            SELECT @IdRetorno, @Linha + ROW_NUMBER() OVER (ORDER BY i.ORDEM), @Movimento, '', i.NOSSO_NUMERO, i.SEU_NUMERO, '', ISNULL(i.DT_VENCIMENTO, b.DT_VENCIMENTO), i.VALOR, COALESCE(NULLIF(i.DOCUMENTO, ''), b.PAGADOR_CPF_CNPJ, ''),
                   COALESCE(NULLIF(i.NOME, N''), LEFT(b.PAGADOR_NOME, 40), N''), 0, i.MULTA + i.JUROS, i.DESCONTO, i.ABATIMENTO, 0, i.VALOR_PAGO,
                   ISNULL(i.VALOR_DETALHE, i.VALOR_PAGO), 0, 0, i.DT_PAGO, i.DT_CREDITO, '', '', i.ID_BOLETO, r.ACAO, r.CODIGO, r.MENSAGEM, r.AVISO,
                   CASE WHEN r.ACAO IN ('PAGAR', 'DE_FORA') THEN i.MULTA ELSE 0 END, CASE WHEN r.ACAO IN ('PAGAR', 'DE_FORA') THEN i.JUROS ELSE 0 END,
                   CASE WHEN r.ACAO IN ('PAGAR', 'CONFERIR', 'DE_FORA') THEN 'PENDENTE' ELSE 'INFORMATIVO' END, @Agora, N'sistema'
            FROM #ApItem i INNER JOIN #ApRegra r ON r.ORDEM = i.ORDEM LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO;

            UPDATE r SET r.QTD_TITULOS = r.QTD_TITULOS + x.QTD, r.VALOR_PAGO = r.VALOR_PAGO + x.VALOR, r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = N'sistema'
            FROM COBR.Retorno r CROSS JOIN (SELECT COUNT(*) AS QTD, SUM(i.VALOR_PAGO) AS VALOR FROM #ApItem i) x WHERE r.ID_RETORNO = @IdRetorno;

            -- pago no banco, com a parcela já recebida: o boleto acabou (igual ao arquivo)
            SET @EtapaAtual = 'Pagos de parcela já recebida';
            UPDATE b SET b.SITUACAO = 'LIQUIDADO', b.MOTIVO_SITUACAO = LEFT(N'API do Sicredi: ' + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = N'sistema'
            FROM COBR.Boleto b
            CROSS APPLY (SELECT TOP (1) r.MENSAGEM FROM #ApItem i INNER JOIN #ApRegra r ON r.ORDEM = i.ORDEM WHERE i.ID_BOLETO = b.ID_BOLETO AND r.CODIGO IN ('JA_BAIXADA', 'PAGO_DUAS_VEZES') ORDER BY i.ORDEM) x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO <> 'LIQUIDADO' AND p.SALDO <= 0;
        END;
        COMMIT TRANSACTION;
        DROP TABLE IF EXISTS #ApItem; DROP TABLE IF EXISTS #ApRegra;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Novos = 0 THEN N'Nenhum pagamento novo.' ELSE CONVERT(NVARCHAR(10), @Novos) + CASE @Novos WHEN 1 THEN N' pagamento novo.' ELSE N' pagamentos novos.' END END AS NVARCHAR(400)) AS MENSAGEM,
               @Novos AS QTD_NOVOS, @Pagos AS QTD_PAGOS, @TotalPagos AS VALOR_PAGOS, @Conferir AS QTD_CONFERIR, @DeFora AS QTD_DE_FORA, @Espera AS QTD_ESPERA;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #ApItem; DROP TABLE IF EXISTS #ApRegra;
        THROW;
    END CATCH;
END;
GO
