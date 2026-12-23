/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_De_Fora_Buscar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Procura outra parcela para o pagamento de um boleto emitido fora do SisCMJ (B5e), quando a certa
                não está entre as sugeridas. Só parcelas a receber da empresa do boleto.
                @Busca: parte do cliente, do histórico ou do documento; nº do lançamento; CPF ou CNPJ; ou o
                saldo exato. Até 50, primeiro as que podem ser escolhidas; examina as 300 mais próximas do valor e
                do vencimento do boleto. PODE e MOTIVO: as mesmas regras da baixa (fn_COBR_Retorno_De_Fora_Parcelas).
                Não grava nada. Permissão: IMPORTAR em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_De_Fora_Buscar]
    @IdUsuario      INT,
    @IdRetornoItem  BIGINT,
    @Busca          NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_De_Fora_Buscar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Termo      NVARCHAR(100) = LTRIM(RTRIM(ISNULL(@Busca, N'')));
    DECLARE @Dias       INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Parte      NVARCHAR(320), @Numero NVARCHAR(100);
    DECLARE @ValorBusca DECIMAL(18,2), @Valor DECIMAL(18,2);
    DECLARE @Vencimento DATE, @IdEmpresa INT;

    DROP TABLE IF EXISTS #Bu;
    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            THROW 50001, N'Você não tem permissão para importar o retorno do banco.', 1;
        IF LEN(@Termo) < 2
            THROW 50001, N'Digite pelo menos 2 letras ou números para procurar.', 1;
        SELECT @IdEmpresa = c.ID_EMPRESA, @Valor = i.VALOR, @Vencimento = i.DT_VENCIMENTO
        FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA
        WHERE i.ID_RETORNO_ITEM = @IdRetornoItem AND i.ACAO = 'DE_FORA';
        IF @IdEmpresa IS NULL
            THROW 50001, N'Pagamento não encontrado no retorno do banco.', 1;

        SET @Parte = N'%' + REPLACE(REPLACE(REPLACE(@Termo, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @ValorBusca = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Termo, N'.', N''), N',', N'.'));
        SET @Numero = REPLACE(REPLACE(REPLACE(@Termo, N'.', N''), N'-', N''), N'/', N'');

        SET @EtapaAtual = 'Procurar';
        SELECT TOP (300) p.ID_PARCELA
        INTO #Bu
        FROM FIN.Lancamento l
        INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA'
        LEFT JOIN CAD.Pessoa pe  ON pe.ID_PESSOA = l.ID_PESSOA
        WHERE l.ID_EMPRESA = @IdEmpresa AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0
          AND (   pe.NOME     COLLATE Latin1_General_CI_AI LIKE @Parte
               OR l.HISTORICO COLLATE Latin1_General_CI_AI LIKE @Parte
               OR l.DOCUMENTO COLLATE Latin1_General_CI_AI LIKE @Parte
               OR (p.SALDO > 0 AND p.SALDO = @ValorBusca)
               OR l.ID_LANCAMENTO = TRY_CONVERT(BIGINT, @Termo)
               OR (LEN(@Numero) IN (11, 14) AND pe.CPF_CNPJ = @Numero))
        ORDER BY CASE WHEN p.SALDO = @Valor THEN 0 WHEN p.SALDO > 0 THEN 1 ELSE 2 END, ABS(DATEDIFF(DAY, ISNULL(@Vencimento, p.DT_VENCIMENTO), p.DT_VENCIMENTO)), p.ID_PARCELA
        OPTION (RECOMPILE);

        SET @EtapaAtual = 'Resultado';
        SELECT TOP (50) f.ID_PARCELA, f.ID_LANCAMENTO, f.NUMERO, f.QTD_PARCELAS, f.DT_VENCIMENTO, f.SALDO, f.CLIENTE, f.HISTORICO, f.MESMO_CLIENTE, f.DO_SITE,
               CAST(CASE WHEN f.CODIGO = 'JA_BAIXADA' THEN 1 ELSE 0 END AS BIT) AS JA_RECEBIDA, f.PODE, CAST(LTRIM(f.TEXTO) AS NVARCHAR(400)) AS MOTIVO
        FROM #Bu b CROSS APPLY COBR.fn_COBR_Retorno_De_Fora_Parcelas(@IdRetornoItem, b.ID_PARCELA, @Dias) f
        ORDER BY f.PODE DESC, f.PONTOS DESC, f.DIAS, f.ID_PARCELA;
        DROP TABLE IF EXISTS #Bu;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1 DROP TABLE IF EXISTS #Bu;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível procurar as parcelas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
