/*******************************************************************************
  Objeto      : [FIN].[FIN_Receitas_Recebidas_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Receitas recebidas no mês (R16 da Renata; regime de caixa),
                tela Financeiro › Receitas recebidas (FIN_RECEITAS_RECEBIDAS,
                FIN-0014): a planilha que ela manda todo mês, por empresa, ao
                departamento fiscal do contador.
                Pela data do pagamento (FIN.Baixa.DT_PAGAMENTO) dentro do mês;
                só baixas vivas (sem estorno e não estornadas, mesma regra da
                fn_FIN_Parcela_Baixa_Viva); só contas a receber; permuta entra.
                Integrações que entram: parâmetro FIN_RECEITAS_INTEGRACOES
                (padrão COMPLETA,SO_CONTABIL; "Não integra" fica fora).
                Uma linha por empresa e cliente, com a soma do mês:
                  VALOR_PARCELAS = principal - desconto - abatimento - retenção
                                   (a parcela quitada, já com o desconto);
                  JUROS_MULTA    = juros + multa + correção monetária;
                  TOTAL          = o que entrou na conta (VALOR_LIQUIDO).
                @IdEmpresa vazio = todas as empresas (a tela separa um Excel
                por empresa). Permissão: VER em FIN_RECEITAS_RECEBIDAS.
                Devolve: ID_EMPRESA, EMPRESA, CNPJ, REGIME_TRIBUTARIO,
                ID_PESSOA, CLIENTE, CPF_CNPJ, QTD_PARCELAS, QTD_BAIXAS,
                VALOR_PARCELAS, JUROS_MULTA, TOTAL, ordenado por empresa e
                cliente.
  Changelog:
    v1.0 (19/12/2026) - Criação (R16, M4a).
    v1.1 (24/12/2026) - P40a: a parte da parcela renegociada que é juros e multa
                        antigos sai em JUROS_MULTA (fn_FIN_Baixa_Encargo_Acordo);
                        a baixa sem dinheiro da parcela antiga não aparece.

  Homologação (LOCAL): ver sql/testes/FIN/R16_Homologacao_Receitas_Recebidas.sql.
    -- EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = 1, @Ano = 2026, @Mes = 11;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Receitas_Recebidas_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT      = NULL,
    @Ano        SMALLINT = NULL,
    @Mes        TINYINT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Receitas_Recebidas_Listar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @DtDe         DATE;
    DECLARE @DtAte        DATE;
    DECLARE @Integracoes  NVARCHAR(200);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEITAS_RECEBIDAS', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as receitas recebidas.', 1;

        -- padrão: o mês passado
        IF @Ano IS NULL OR @Mes IS NULL
            SELECT @Ano = YEAR(EOMONTH(SYSDATETIME(), -1)), @Mes = MONTH(EOMONTH(SYSDATETIME(), -1));
        IF @Mes NOT BETWEEN 1 AND 12 OR @Ano NOT BETWEEN 2000 AND 2100
            THROW 50001, N'Mês ou ano inválido.', 1;
        SET @DtDe  = DATEFROMPARTS(@Ano, @Mes, 1);
        SET @DtAte = EOMONTH(@DtDe);
        SET @Integracoes = N',' + REPLACE(UPPER(ISNULL(NULLIF(SIS.fn_SIS_Parametro('FIN_RECEITAS_INTEGRACOES'), N''), N'COMPLETA,SO_CONTABIL')), N' ', N'') + N',';

        SET @EtapaAtual = 'Linhas';
        SELECT e.ID_EMPRESA,
               CAST(e.RAZAO_SOCIAL AS NVARCHAR(150))           AS EMPRESA,
               e.CNPJ,
               e.REGIME_TRIBUTARIO,
               l.ID_PESSOA,
               CAST(ISNULL(p.NOME, N'(sem cliente)') AS NVARCHAR(150)) AS CLIENTE,
               CAST(ISNULL(p.CPF_CNPJ, '') AS VARCHAR(14))     AS CPF_CNPJ,
               CAST(COUNT(DISTINCT b.ID_PARCELA) AS INT)       AS QTD_PARCELAS,
               CAST(COUNT(*) AS INT)                           AS QTD_BAIXAS,
               CAST(SUM(b.VALOR_PRINCIPAL - b.DESCONTO - b.ABATIMENTO - b.RETENCAO - ea.ENCARGO) AS DECIMAL(18,2)) AS VALOR_PARCELAS,
               CAST(SUM(b.JUROS + b.MULTA + b.CORRECAO + ea.ENCARGO) AS DECIMAL(18,2))                           AS JUROS_MULTA,
               CAST(SUM(b.VALOR_LIQUIDO) AS DECIMAL(18,2))                                          AS TOTAL
        FROM FIN.Baixa b WITH (NOLOCK)
        INNER JOIN FIN.Parcela pa WITH (NOLOCK)    ON pa.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)  ON l.ID_LANCAMENTO = pa.ID_LANCAMENTO
        INNER JOIN CAD.Empresa e WITH (NOLOCK)     ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa p WITH (NOLOCK)      ON p.ID_PESSOA = l.ID_PESSOA
        CROSS APPLY FIN.fn_FIN_Baixa_Encargo_Acordo(b.ID_BAIXA) ea
        WHERE b.DT_PAGAMENTO BETWEEN @DtDe AND @DtAte
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
          AND NOT EXISTS (SELECT 1 FROM FIN.Renegociacao_Origem ro WITH (NOLOCK) WHERE ro.ID_BAIXA = b.ID_BAIXA)
          AND l.TIPO = 'R'
          AND l.PREVISAO = 0
          AND CHARINDEX(N',' + l.INTEGRACAO + N',', @Integracoes) > 0
          AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
        GROUP BY e.ID_EMPRESA, e.RAZAO_SOCIAL, e.CNPJ, e.REGIME_TRIBUTARIO, l.ID_PESSOA, p.NOME, p.CPF_CNPJ
        ORDER BY e.RAZAO_SOCIAL, CLIENTE;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
