/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Item_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Títulos do retorno do banco (B5e). @IdRetorno vazio = os pendentes de todos os retornos;
                preenchido = tudo o que aquele retorno trouxe, com o que foi feito.
                O que falta e o que a pessoa pode fazer: fn_COBR_Retorno_Item_Regras. Quem espera a data do
                crédito vem por último. SALDO_PARCELA = quanto a parcela do boleto ainda tem em aberto.
                Permissão: VER em COBR_BOLETO. PODE_* só com IMPORTAR (baixar e escolher a parcela pedem também
                BAIXAR em FIN_RECEBER).
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
    v1.1 (24/12/2026) - B7e: RETORNO_NOME.
    v1.2 (24/12/2026) - P09c: PODE_A_MAIOR.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Item_Listar]
    @IdUsuario  INT,
    @IdRetorno  BIGINT = NULL,
    @Hoje       DATE   = NULL   -- só para teste
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Retorno_Item_Listar]';
    DECLARE @Importa  BIT = 0, @Baixa BIT = 0;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Hoje = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
        SET @Importa = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR');
        SET @Baixa = CASE WHEN @Importa = 1 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 1 THEN 1 ELSE 0 END;

        SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, r.NUMERO AS RETORNO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, r.HOMOLOGACAO, i.ACAO, i.CODIGO, i.SITUACAO, g.TIPO, g.PAGO,
               CAST(CASE WHEN g.TIPO <> '' THEN g.EXPLICACAO ELSE LEFT(i.MENSAGEM + CASE WHEN i.AVISO <> N'' THEN N' ' + i.AVISO ELSE N'' END, 400) END AS NVARCHAR(400)) AS MENSAGEM,
               i.ID_BOLETO, CAST(COALESCE(b.NOSSO_NUMERO_TEXTO, CASE WHEN LEN(i.NOSSO_NUMERO) = 9 THEN LEFT(i.NOSSO_NUMERO, 2) + '/' + SUBSTRING(i.NOSSO_NUMERO, 3, 6) + '-' + RIGHT(i.NOSSO_NUMERO, 1) ELSE i.NOSSO_NUMERO END) AS VARCHAR(20)) AS NOSSO_NUMERO,
               CAST(COALESCE(b.PAGADOR_NOME, i.PAGADOR_NOME) AS NVARCHAR(150)) AS CLIENTE, b.PARCELA, b.QTD_PARCELAS, i.DT_VENCIMENTO, i.VALOR, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO,
               p.ID_LANCAMENTO, p.SALDO AS SALDO_PARCELA, i.MOTIVO_RESOLVIDO, i.DT_RESOLVIDO, i.USUARIO_RESOLVIDO,
               CAST(CASE WHEN @Baixa = 1 AND g.PODE_ESCOLHER = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_ESCOLHER,
               CAST(CASE WHEN @Baixa = 1 AND g.TIPO = 'BAIXAR' THEN 1 ELSE 0 END AS BIT) AS PODE_BAIXAR,
               CAST(CASE WHEN @Importa = 1 AND g.MOTIVO_RESOLVER = N'' THEN 1 ELSE 0 END AS BIT) AS PODE_RESOLVER,
               CAST(CASE WHEN @Importa = 1 AND i.DT_RESOLVIDO IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS PODE_REABRIR, r.NOME AS RETORNO_NOME,
               CAST(CASE WHEN @Baixa = 1 AND g.PODE_A_MAIOR = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_A_MAIOR
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        CROSS APPLY COBR.fn_COBR_Retorno_Item_Regras(i.ID_RETORNO_ITEM, @Hoje) g
        LEFT JOIN COBR.Boleto b    ON b.ID_BOLETO = i.ID_BOLETO
        LEFT JOIN FIN.Parcela p    ON p.ID_PARCELA = COALESCE(i.ID_PARCELA, b.ID_PARCELA)
        WHERE (@IdRetorno IS NOT NULL AND i.ID_RETORNO = @IdRetorno) OR (@IdRetorno IS NULL AND i.SITUACAO = 'PENDENTE')
        ORDER BY CASE g.TIPO WHEN 'CONFERIR' THEN 1 WHEN 'DE_FORA' THEN 2 WHEN 'BAIXAR' THEN 3 WHEN 'ESPERA' THEN 4 ELSE 5 END, i.ID_RETORNO, i.LINHA
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os títulos do retorno. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
