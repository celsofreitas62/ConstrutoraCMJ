/*******************************************************************************
  Objeto      : [FIN].[FIN_Valor_Atualizado_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Valor atualizado das parcelas de um lançamento a receber numa
                data (P44e / P41: parcela em processo judicial do Maui, quando
                o advogado pede o valor atualizado). SÓ SIMULAÇÃO: não muda a
                parcela nem o reajuste automático (sugestão aprovada no plano
                P44). Por parcela em aberto (com @SoVencidas = 1, só as
                vencidas até a data):
                  - saldo = valor da parcela - valor já baixado;
                  - correção monetária pelo índice (o da parcela; sem ele,
                    @IdIndice ou o primeiro índice ativo): fator = número-índice
                    do mês de destino ÷ número-índice do mês de partida, com
                    FIN_REAJUSTE_CASAS_FATOR casas;
                      mês de destino = mês da data do cálculo menos
                        FIN_REAJUSTE_MESES_APOS_INDICE (o índice que vale na
                        data, como no reajuste); sem esse mês cadastrado, o
                        último mês que houver antes dele;
                      mês de partida = o último índice já aplicado na parcela
                        (ULTIMO_MES_INDICE); sem reajuste aplicado, a
                        data-base (MES_BASE) se a parcela sofre reajuste; nos
                        demais casos (fora do reajuste ou sem data-base) o
                        índice que valia no vencimento (mês do vencimento
                        menos FIN_REAJUSTE_MESES_APOS_INDICE);
                      @MesPartida informado = esse mês para todas as parcelas
                        (quando o advogado ou o contrato pedem outro início);
                      partida depois do destino ou sem número-índice = sem
                      correção (fator 1, com o motivo em OBS);
                  - multa (@MultaPerc; vazio = FIN_BAIXA_MULTA_PERC) sobre o
                    saldo corrigido, uma vez, se vencida depois da carência
                    (FIN_BAIXA_CARENCIA_DIAS);
                  - juros (@JurosMesPerc; vazio = FIN_BAIXA_JUROS_MES_PERC)
                    ao mês, simples, pro rata dia (mês de 30 dias), sobre o
                    saldo corrigido, do vencimento até a data do cálculo (como
                    a sugestão da baixa, fn_FIN_Baixa_Sugerir);
                  - TOTAL = saldo corrigido + multa + juros.
                Permissão: VER em FIN_RECEBER. Só lançamento a receber.
                Devolve uma linha por parcela (com os dados do lançamento e
                dos percentuais usados em todas as linhas).
  Changelog:
    v1.0 (13/12/2026) - Criação (P44e).
    v1.1 (24/12/2026) - PF1: vencimento em dia sem banco, até o próximo dia
                        útil, não é atraso (mesma regra da baixa e do boleto).
    v1.2 (24/12/2026) - P40a: os encargos de uma renegociação, dentro da
                        parcela e ainda não pagos, não são corrigidos.

  Homologação (ensaio SISTEMACMJ):
    -- EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = 1, @IdLancamento = 32007, @DtCalculo = '20261213';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Valor_Atualizado_Listar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT,
    @DtCalculo     DATE         = NULL,
    @SoVencidas    BIT          = 1,
    @MultaPerc     DECIMAL(9,4) = NULL,
    @JurosMesPerc  DECIMAL(9,4) = NULL,
    @IdIndice      INT          = NULL,
    @MesPartida    DATE         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Valor_Atualizado_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MesesApos  INT;
    DECLARE @Casas      INT;
    DECLARE @Carencia   INT;
    DECLARE @MesDestino DATE;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as contas a receber.', 1;
        IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (NOLOCK) WHERE l.ID_LANCAMENTO = @IdLancamento AND l.TIPO = 'R')
            THROW 50001, N'Lançamento a receber não encontrado.', 1;

        SET @DtCalculo    = ISNULL(@DtCalculo, CAST(SYSDATETIME() AS DATE));
        SET @MultaPerc    = ISNULL(@MultaPerc, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0));
        SET @JurosMesPerc = ISNULL(@JurosMesPerc, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0));
        SET @MesesApos    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 1);
        SET @Casas        = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        SET @Carencia     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_BAIXA_CARENCIA_DIAS'), 0);
        IF @MultaPerc < 0 OR @MultaPerc > 100 OR @JurosMesPerc < 0 OR @JurosMesPerc > 100
            THROW 50001, N'Percentual de multa ou de juros inválido (0 a 100).', 1;
        IF @IdIndice IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Indice WITH (NOLOCK) WHERE ID_INDICE = @IdIndice)
            THROW 50001, N'Índice não encontrado.', 1;
        IF @IdIndice IS NULL
            SELECT TOP (1) @IdIndice = i.ID_INDICE FROM CAD.Indice i WITH (NOLOCK) WHERE i.ATIVO = 1 ORDER BY i.SISTEMA DESC, i.ID_INDICE;

        SET @MesDestino = DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(@DtCalculo), MONTH(@DtCalculo), 1));

        DROP TABLE IF EXISTS #P;
        SET @EtapaAtual = 'Parcelas';
        SELECT pa.ID_PARCELA, pa.NUMERO, pa.QTD_PARCELAS, pa.DT_VENCIMENTO, pa.VALOR, pa.VALOR_BAIXADO,
               CAST(pa.VALOR - pa.VALOR_BAIXADO AS DECIMAL(18,2)) AS SALDO,
               CAST(ISNULL(pr.SOFRE_REAJUSTE, 0) AS BIT) AS SOFRE_REAJUSTE,
               ISNULL(pr.ID_INDICE, @IdIndice) AS ID_INDICE,
               CAST(COALESCE(DATEFROMPARTS(YEAR(@MesPartida), MONTH(@MesPartida), 1),
                             pr.ULTIMO_MES_INDICE,
                             CASE WHEN pr.SOFRE_REAJUSTE = 1 THEN pr.MES_BASE END,
                             DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(pa.DT_VENCIMENTO), MONTH(pa.DT_VENCIMENTO), 1))) AS DATE) AS MES_PARTIDA,
               CAST(CASE WHEN @MesPartida IS NOT NULL THEN N'informado'
                         WHEN pr.ULTIMO_MES_INDICE IS NOT NULL THEN N'último reajuste'
                         WHEN pr.SOFRE_REAJUSTE = 1 AND pr.MES_BASE IS NOT NULL THEN N'data-base'
                         ELSE N'vencimento' END AS NVARCHAR(20)) AS PARTIDA_POR,
               ISNULL(pr.TIPO_PARCELA, N'') AS TIPO_PARCELA,
               CAST(CASE WHEN ISNULL(rn.ENCARGOS, 0) > pa.VALOR_BAIXADO THEN rn.ENCARGOS - pa.VALOR_BAIXADO ELSE 0 END AS DECIMAL(18,2)) AS FIXO
        INTO #P
        FROM FIN.Parcela pa WITH (NOLOCK)
        LEFT JOIN FIN.Parcela_Reajuste pr WITH (NOLOCK) ON pr.ID_PARCELA = pa.ID_PARCELA
        LEFT JOIN FIN.Renegociacao_Parcela rn WITH (NOLOCK) ON rn.ID_PARCELA = pa.ID_PARCELA
        WHERE pa.ID_LANCAMENTO = @IdLancamento
          AND pa.SITUACAO IN ('ABERTA', 'PARCIAL')
          AND (@SoVencidas = 0 OR pa.DT_VENCIMENTO <= @DtCalculo);

        SET @EtapaAtual = 'Cálculo';
        ;WITH I AS (
            SELECT p.*,
                   dest.MES AS MES_DESTINO, dest.NUMERO_INDICE AS IDX_DESTINO,
                   (SELECT v.NUMERO_INDICE FROM CAD.Indice_Valor v WITH (NOLOCK) WHERE v.ID_INDICE = p.ID_INDICE AND v.MES = p.MES_PARTIDA) AS IDX_PARTIDA
            FROM #P p
            OUTER APPLY (SELECT TOP (1) v.MES, v.NUMERO_INDICE FROM CAD.Indice_Valor v WITH (NOLOCK)
                         WHERE v.ID_INDICE = p.ID_INDICE AND v.MES <= @MesDestino ORDER BY v.MES DESC) dest),
        F AS (
            SELECT i.*,
                   CAST(CASE WHEN i.IDX_DESTINO IS NULL OR i.IDX_PARTIDA IS NULL OR i.IDX_PARTIDA = 0 OR i.MES_PARTIDA >= i.MES_DESTINO THEN 1
                             ELSE ROUND(i.IDX_DESTINO / i.IDX_PARTIDA, @Casas) END AS DECIMAL(18,8)) AS FATOR,
                   CAST(CASE WHEN i.IDX_DESTINO IS NULL THEN N'Sem número-índice cadastrado: sem correção.'
                             WHEN i.IDX_PARTIDA IS NULL THEN N'Sem número-índice do mês de partida: sem correção.'
                             WHEN i.MES_PARTIDA >= i.MES_DESTINO THEN N'Já corrigida até o índice da data.'
                             ELSE N'' END AS NVARCHAR(120)) AS OBS,
                   CASE WHEN @DtCalculo > SIS.fn_SIS_Dia_Util_Ajustar(i.DT_VENCIMENTO, 'BANCO', 'PROXIMO') THEN DATEDIFF(DAY, i.DT_VENCIMENTO, @DtCalculo) ELSE 0 END AS DIAS_ATRASO
            FROM I i),
        C AS (
            SELECT f.*, CAST(ROUND((f.SALDO - f.FIXO) * f.FATOR, 2) + f.FIXO AS DECIMAL(18,2)) AS SALDO_CORRIGIDO
            FROM F f),
        E AS (
            SELECT c.*,
                   CAST(CASE WHEN c.DIAS_ATRASO > @Carencia THEN ROUND(c.SALDO_CORRIGIDO * @MultaPerc / 100, 2) ELSE 0 END AS DECIMAL(18,2)) AS MULTA,
                   CAST(CASE WHEN c.DIAS_ATRASO > @Carencia THEN ROUND(c.SALDO_CORRIGIDO * @JurosMesPerc / 100 / 30 * c.DIAS_ATRASO, 2) ELSE 0 END AS DECIMAL(18,2)) AS JUROS
            FROM C c)
        SELECT e.ID_PARCELA, e.NUMERO, e.QTD_PARCELAS, e.TIPO_PARCELA, e.DT_VENCIMENTO, e.VALOR, e.VALOR_BAIXADO, e.SALDO, e.SOFRE_REAJUSTE,
               CAST(ISNULL(ix.CODIGO, '') AS VARCHAR(20))                  AS INDICE,
               e.MES_PARTIDA, e.PARTIDA_POR, e.MES_DESTINO,
               e.FATOR,
               e.SALDO_CORRIGIDO,
               CAST(e.SALDO_CORRIGIDO - e.SALDO AS DECIMAL(18,2))          AS CORRECAO,
               e.DIAS_ATRASO, e.MULTA, e.JUROS,
               CAST(e.SALDO_CORRIGIDO + e.MULTA + e.JUROS AS DECIMAL(18,2)) AS TOTAL,
               e.OBS,
               @DtCalculo                                                   AS DT_CALCULO,
               @MultaPerc                                                   AS MULTA_PERC,
               @JurosMesPerc                                                AS JUROS_MES_PERC,
               CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150))                  AS CLIENTE,
               CAST(l.HISTORICO AS NVARCHAR(200))                           AS HISTORICO,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(100))             AS CENTRO,
               CAST(emp.RAZAO_SOCIAL AS NVARCHAR(150))                      AS EMPRESA
        FROM E e
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)      ON l.ID_LANCAMENTO = @IdLancamento
        INNER JOIN CAD.Empresa emp WITH (NOLOCK)       ON emp.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)         ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK)   ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Indice ix WITH (NOLOCK)         ON ix.ID_INDICE = e.ID_INDICE
        ORDER BY e.DT_VENCIMENTO, e.NUMERO;

        DROP TABLE IF EXISTS #P;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
            IF ERROR_NUMBER() <> 50001
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO
