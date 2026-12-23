/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_De_Fora_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Pagamentos de boletos emitidos fora do SisCMJ que esperam a escolha da parcela (B4d1).
                @IdRetorno vazio = todos. CODIGO e MENSAGEM vazios = pode escolher.
                ID_PARCELA_SUGERIDA: a mais provável; vazia se nenhuma serve ou se há empate (a pessoa
                olha a lista). A sugestão nunca baixa sozinha.
                PARCELAS (JSON, até 20): idParcela, idLancamento, parcela, qtdParcelas, vencimento, saldo,
                cliente, historico, mesmoCliente, doSite, jaRecebida, pode, motivo.
                Permissão: IMPORTAR em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
    v1.1 (23/12/2026) - B5e: doSite nas parcelas (marcada com este nosso número).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_De_Fora_Listar]
    @IdUsuario  INT,
    @IdRetorno  BIGINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Retorno_De_Fora_Listar]';
    DECLARE @Hoje     DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Dias     INT  = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Pode     BIT  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR');

    BEGIN TRY
        DROP TABLE IF EXISTS #DfItem; DROP TABLE IF EXISTS #DfParcela;
        SELECT f.* INTO #DfItem
        FROM COBR.Retorno_Item i CROSS APPLY COBR.fn_COBR_Retorno_De_Fora_Item(i.ID_RETORNO_ITEM, @Hoje) f
        WHERE @Pode = 1 AND i.ACAO = 'DE_FORA' AND i.SITUACAO = 'PENDENTE' AND (@IdRetorno IS NULL OR i.ID_RETORNO = @IdRetorno);

        SELECT i.ID_RETORNO_ITEM AS ID_ITEM, p.*, ROW_NUMBER() OVER (PARTITION BY i.ID_RETORNO_ITEM ORDER BY p.PONTOS DESC, p.DT_VENCIMENTO, p.ID_PARCELA) AS ORDEM,
               COUNT(*) OVER (PARTITION BY i.ID_RETORNO_ITEM, p.PONTOS) AS EMPATE
        INTO #DfParcela
        FROM #DfItem i CROSS APPLY COBR.fn_COBR_Retorno_De_Fora_Parcelas(i.ID_RETORNO_ITEM, NULL, @Dias) p;

        SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, i.NUMERO AS RETORNO, e.RAZAO_SOCIAL AS EMPRESA, i.NOSSO_NUMERO_TEXTO AS NOSSO_NUMERO, i.PAGADOR_NOME AS CLIENTE, i.PAGADOR_CPF_CNPJ AS CPF_CNPJ, i.DT_VENCIMENTO,
               i.VALOR, i.MULTA, i.JUROS, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO, i.CODIGO, i.TEXTO AS MENSAGEM,
               (SELECT p.ID_PARCELA FROM #DfParcela p WHERE p.ID_ITEM = i.ID_RETORNO_ITEM AND p.ORDEM = 1 AND p.EMPATE = 1 AND p.PODE = 1) AS ID_PARCELA_SUGERIDA,
               CAST(ISNULL((SELECT p.ID_PARCELA AS idParcela, p.ID_LANCAMENTO AS idLancamento, p.NUMERO AS parcela, p.QTD_PARCELAS AS qtdParcelas, p.DT_VENCIMENTO AS vencimento, p.SALDO AS saldo, p.CLIENTE AS cliente,
                                   p.HISTORICO AS historico, p.MESMO_CLIENTE AS mesmoCliente, p.DO_SITE AS doSite, CAST(CASE WHEN p.CODIGO = 'JA_BAIXADA' THEN 1 ELSE 0 END AS BIT) AS jaRecebida, p.PODE AS pode, LTRIM(p.TEXTO) AS motivo
                            FROM #DfParcela p WHERE p.ID_ITEM = i.ID_RETORNO_ITEM AND p.ORDEM <= 20 ORDER BY p.ORDEM FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS PARCELAS
        FROM #DfItem i INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = i.ID_EMPRESA
        ORDER BY i.DT_CREDITO, i.ID_RETORNO_ITEM;
        DROP TABLE IF EXISTS #DfItem; DROP TABLE IF EXISTS #DfParcela;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Listar', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            DROP TABLE IF EXISTS #DfItem; DROP TABLE IF EXISTS #DfParcela;
        END;
        THROW;
    END CATCH;
END;
GO
