/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Planilha_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Linhas da planilha das parcelas de venda de um mês (P33a2,
                pedido da Renata: "data de vencimento, tipo de parcela, nº da
                parcela, nome do cliente e valor da parcela a vencer, para o
                mês seguinte ao reajuste"): todas as parcelas de venda
                (FIN.Parcela_Reajuste) ABERTAS ou PARCIAIS que vencem no mês
                @MesVencimento (padrão: o mês seguinte ao atual), as que sofrem
                reajuste e as de valor fixo, com a empresa, a obra e a unidade
                (para a planilha por empresa) e o saldo. Tipo pelo parâmetro
                FIN_REAJUSTE_TIPO_PARCELA (ACCESS ou ARRUMADO). @IdEmpresa
                limita a uma empresa. Permissão: EXPORTAR em FIN_REAJUSTE.
                Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
    v1.1 (24/12/2026) - P40a: a parcela de renegociação mostra a obra, a unidade
                        e o cliente da venda de origem.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Planilha_Listar]
    @IdUsuario      INT,
    @MesVencimento  DATE = NULL,
    @IdEmpresa      INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Planilha_Listar]';
    DECLARE @De DATE, @Ate DATE, @Modo VARCHAR(10);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'EXPORTAR') = 0
            THROW 50001, N'Você não tem permissão para gerar a planilha das parcelas.', 1;

        SET @De  = DATEFROMPARTS(YEAR(ISNULL(@MesVencimento, DATEADD(MONTH, 1, SYSDATETIME()))), MONTH(ISNULL(@MesVencimento, DATEADD(MONTH, 1, SYSDATETIME()))), 1);
        SET @Ate = EOMONTH(@De);
        SET @Modo = CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_REAJUSTE_TIPO_PARCELA'), N'ACCESS')))) = N'ARRUMADO' THEN 'ARRUMADO' ELSE 'ACCESS' END;

        SELECT ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)                                    AS EMPRESA,
               ISNULL(NULLIF(va.OBRA, N''), ISNULL(CONVERT(NVARCHAR(20), c.CODIGO) + N' - ' + c.DESCRICAO, N'')) AS OBRA,
               ISNULL(va.IMOVEL, N'')                                                                 AS UNIDADE,
               p.DT_VENCIMENTO,
               FIN.fn_FIN_Tipo_Parcela_Nome(r.TIPO_PARCELA, @Modo)                                     AS TIPO_PARCELA,
               CONVERT(NVARCHAR(5), ISNULL(r.NUMERO_PARCELA, p.NUMERO)) + N'/' + CONVERT(NVARCHAR(5), ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS)) AS NUMERO_PARCELA,
               ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N''))                                    AS CLIENTE,
               p.VALOR,
               p.SALDO,
               r.SOFRE_REAJUSTE,
               r.ULTIMO_MES_INDICE,
               r.ULTIMO_FATOR,
               p.ID_PARCELA, l.ID_LANCAMENTO, l.ID_EMPRESA, @De AS MES_VENCIMENTO
        FROM FIN.Parcela_Reajuste r WITH (NOLOCK)
        INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = r.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN CAD.Empresa e    WITH (NOLOCK) ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT JOIN CAD.Centro_Custo c WITH (NOLOCK) ON c.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT JOIN FIN.Lancamento_Venda_Access va WITH (NOLOCK) ON va.ID_LANCAMENTO = CASE WHEN l.ORIGEM = 'ACORDO' THEN l.ID_ORIGEM ELSE l.ID_LANCAMENTO END
        WHERE p.DT_VENCIMENTO BETWEEN @De AND @Ate
          AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
          AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
          AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
        ORDER BY ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL), p.DT_VENCIMENTO, ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N'')), p.ID_PARCELA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível montar a planilha das parcelas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
