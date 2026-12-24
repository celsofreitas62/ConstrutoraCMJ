/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Impressao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Primeiro passo do PDF dos boletos (B2c): diz quais podem sair e devolve os dados
                do desenho. Nada é gravado. @Boletos: JSON com os números, ex.: [1,2]; a ordem da
                lista é a das páginas; repetido conta uma vez.
                @Acao: IMPRIMIR, EXPORTAR (baixar o PDF) ou ENVIAR (e-mail ao cliente).
                @Conferencia = 1: aceita também o que o banco ainda não confirmou e o de
                homologação, que saem com tarja. Regra: fn_COBR_Boleto_Saida_Regra.
                Permissão: VER e a ação em COBR_BOLETO. Limite por PDF: COBR_BOLETO_PDF_MAX.
                Devolve uma linha por boleto, com SUCESSO_GERAL e MENSAGEM_GERAL; CODIGO vazio =
                sai; AVISO = sai, mas convém olhar (vencido, híbrido sem o código PIX);
                VIA_CONFERENCIA = a página leva tarja. Pedido recusado: uma linha só.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
    v1.1 (23/12/2026) - B5c2: AVISO também no boleto que o banco já informou como pago e
                        que ainda não foi baixado.
    v1.2 (23/12/2026) - B6a: com ENVIAR, o já pago no banco não sai (fn_COBR_Boleto_Saida_Regra).
    v1.3 (23/12/2026) - B6c: @DataPagamento (NULL = hoje) e a segunda via do vencido, no fim das
                        colunas (SEGUNDA_VIA_*; NULL = não há) e no AVISO.
    v1.4 (24/12/2026) - B7g2: o vencido sai sem o PIX (vw_COBR_Boleto_Documento), e o AVISO diz por quê.

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = 2, @Boletos = N'[1]', @Conferencia = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Impressao_Listar]
    @IdUsuario      INT,
    @Boletos        NVARCHAR(MAX),
    @Acao           VARCHAR(20) = 'IMPRIMIR',
    @Conferencia    BIT         = 0,
    @DataPagamento  DATE        = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Impressao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Max        INT;
    DECLARE @Qtd        INT           = 0;
    DECLARE @Pode       INT           = 0;

    DROP TABLE IF EXISTS #I;
    CREATE TABLE #I (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, ORDEM INT NOT NULL, CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''));

    BEGIN TRY
        SET @Acao        = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Conferencia = ISNULL(@Conferencia, 0);
        SET @Max         = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_BOLETO_PDF_MAX'), 100);

        IF @Acao NOT IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR')
            SET @Msg = N'Saída inválida.';
        IF @Msg = N''
            SET @Msg = COBR.fn_COBR_Segunda_Via_Data_Recusa(@DataPagamento);
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver os boletos.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', @Acao) = 0
            SET @Msg = CASE @Acao WHEN 'IMPRIMIR' THEN N'Você não tem permissão para imprimir boletos.'
                                  WHEN 'EXPORTAR' THEN N'Você não tem permissão para baixar boletos em PDF.'
                                  ELSE N'Você não tem permissão para enviar boletos por e-mail.' END;

        IF @Msg = N'' AND ISJSON(ISNULL(@Boletos, N'')) = 1
        BEGIN
            INSERT INTO #I (ID_BOLETO, ORDEM)
            SELECT TRY_CONVERT(BIGINT, j.[value]), MIN(TRY_CONVERT(INT, j.[key]))
            FROM OPENJSON(@Boletos) j
            WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL AND TRY_CONVERT(INT, j.[key]) IS NOT NULL
            GROUP BY TRY_CONVERT(BIGINT, j.[value]);
            SET @Qtd = @@ROWCOUNT;
        END;
        IF @Msg = N'' AND @Qtd = 0
            SET @Msg = N'Escolha pelo menos um boleto.';
        IF @Msg = N'' AND @Max > 0 AND @Qtd > @Max
            SET @Msg = N'No máximo ' + CONVERT(NVARCHAR(10), @Max) + N' boletos por PDF (você escolheu ' + CONVERT(NVARCHAR(10), @Qtd) + N').';

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Regras';
            UPDATE i SET i.CODIGO = r.CODIGO, i.MENSAGEM = r.MENSAGEM
            FROM #I i
            LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO
            CROSS APPLY COBR.fn_COBR_Boleto_Saida_Regra(b.ID_BOLETO, b.SITUACAO, b.HOMOLOGACAO, @Conferencia, @Acao) r;
            SELECT @Pode = COUNT(*) FROM #I WHERE CODIGO = '';
        END;

        SET @EtapaAtual = 'Resultado';
        SELECT CAST(CASE WHEN @Msg = N'' AND @Pode > 0 THEN 1 ELSE 0 END AS BIT) AS SUCESSO_GERAL,
               CAST(CASE WHEN @Msg <> N'' THEN @Msg
                         WHEN @Pode = 0 AND @Qtd = 1 THEN i.MENSAGEM
                         WHEN @Pode = 0 THEN N'Nenhum dos boletos escolhidos pode sair: veja o motivo de cada um.'
                         ELSE CONVERT(NVARCHAR(10), @Pode) + CASE WHEN @Pode = 1 THEN N' boleto pronto.' ELSE N' boletos prontos.' END
                              + CASE WHEN @Qtd > @Pode THEN N' ' + CONVERT(NVARCHAR(10), @Qtd - @Pode) + N' de fora: veja o motivo.' ELSE N'' END
                    END AS NVARCHAR(400)) AS MENSAGEM_GERAL,
               i.ID_BOLETO, i.CODIGO, i.MENSAGEM,
               CAST(CASE WHEN i.CODIGO <> '' THEN N''
                         WHEN pg.TEXTO IS NOT NULL THEN LEFT(N'Já foi pago: não mande ao cliente. ' + pg.TEXTO, 400)
                         ELSE CASE WHEN b.DT_VENCIMENTO < @Hoje THEN N'Vencido em ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + N'. ' ELSE N'' END
                              + CASE WHEN b.REGISTRADO = 1 AND b.HOMOLOGACAO = 0 AND b.HIBRIDO = 1 AND b.PIX_COPIA_COLA = N''
                                     THEN CASE WHEN b.DT_VENCIMENTO < @Hoje THEN N'Sai sem o QR Code PIX, que só vale até o vencimento: o cliente paga pelo código de barras. '
                                               ELSE N'Sai sem o QR Code PIX: o banco não devolveu o código. ' END
                                     ELSE N'' END
                              + CASE WHEN sv.TOTAL IS NOT NULL THEN N'O PDF mostra o valor para pagar em ' + CONVERT(NVARCHAR(10), sv.DT_PAGAMENTO, 103) + N': ' + SIS.fn_SIS_Formatar_Moeda(sv.TOTAL) + N'.' ELSE N'' END
                    END AS NVARCHAR(400)) AS AVISO,
               CAST(CASE WHEN b.HOMOLOGACAO = 1 OR b.REGISTRADO = 0 THEN 1 ELSE 0 END AS BIT) AS VIA_CONFERENCIA,
               b.ID_EMPRESA, b.ID_PESSOA, b.HOMOLOGACAO, b.SITUACAO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS,
               b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR, b.MULTA_PERC, b.JUROS_MES_PERC, b.MULTA_VALOR, b.JUROS_DIA_VALOR, b.ESPECIE,
               b.ACEITE, b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME, b.BENEFICIARIO_CNPJ,
               b.BENEFICIARIO_ENDERECO, b.PAGADOR_NOME, b.PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO, b.PAGADOR_CEP, b.PAGADOR_CIDADE,
               b.PAGADOR_UF, b.CODIGO_BARRAS, b.LINHA_DIGITAVEL, b.PIX_COPIA_COLA, b.REGISTRADO, b.AVISO_GOLPE,
               sv.DT_PAGAMENTO AS SEGUNDA_VIA_DATA, sv.MULTA AS SEGUNDA_VIA_MULTA, sv.JUROS AS SEGUNDA_VIA_JUROS, sv.TOTAL AS SEGUNDA_VIA_TOTAL
        FROM (SELECT 1 AS X) u
        LEFT JOIN #I i ON @Msg = N''
        LEFT JOIN COBR.vw_COBR_Boleto_Documento b ON b.ID_BOLETO = i.ID_BOLETO
        OUTER APPLY COBR.fn_COBR_Boleto_Pago_Pendente(i.ID_BOLETO) pg
        OUTER APPLY COBR.fn_COBR_Boleto_Segunda_Via(i.ID_BOLETO, @DataPagamento) sv
        ORDER BY i.ORDEM, i.ID_BOLETO;
        DROP TABLE IF EXISTS #I;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #I;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO
