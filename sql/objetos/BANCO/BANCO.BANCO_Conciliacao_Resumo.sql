/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Cabeçalho da tela Bancos › Conciliação (etapa 04i2c): contadores
                das linhas do extrato no período (pendentes, com sugestão, sem
                par, conciliadas, ignoradas), sugestões de alta confiança
                aceitáveis, devoluções em par, movimentos do sistema sem
                conciliar no período, último arquivo importado (saldo do
                banco × saldo do sistema na mesma data), primeiro item sem
                conciliar e se a conta está atrasada (parâmetro
                BANCO_CONCILIA_ATRASO_DIAS; 0 = não avisa), parâmetros e
                permissões da tela.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).
    v1.1 (22/12/2026) - R24: cheque em trânsito entra nos movimentos sem conciliar,
                        mas não deixa a conta atrasada (esperar é normal).
    v1.2 (23/12/2026) - B4d2a (boleto): a linha que é a soma de vários recebimentos
                        (fn_BANCO_Conciliacao_Conjuntos) conta em QTD_SUGESTAO, não em
                        QTD_SEM_PAR; QTD_CONJUNTO diz quantas são.

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Resumo @IdUsuario = 2, @IdConta = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Resumo]
    @IdUsuario  INT,
    @IdConta    INT,
    @De         DATE = NULL,
    @Ate        DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Resumo]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias     INT;
    DECLARE @Tolerancia  INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            THROW 50001, N'Conta não encontrada ou sem banco (caixa e permuta não têm extrato).', 1;

        SET @MaxDias    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        SET @Tolerancia = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @Ate = ISNULL(@Ate, @Hoje);
        SET @De  = ISNULL(@De, DATEADD(DAY, -30, @Ate));
        IF @De > @Ate
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @De, @Ate) > @MaxDias
            THROW 50001, N'Período grande demais para a conciliação. Escolha um período menor.', 1;
        DECLARE @Atraso INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_ATRASO_DIAS'), 7);

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #RC (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, CONFIANCA VARCHAR(5) NOT NULL,
                          PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
        INSERT INTO #RC (ID_EXTRATO_LINHA, ID_MOVIMENTO, CONFIANCA)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.CONFIANCA FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;

        CREATE TABLE #RJ (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);
        INSERT INTO #RJ (ID_EXTRATO_LINHA)
        SELECT DISTINCT j.ID_EXTRATO_LINHA FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@IdConta, @De, @Ate, @Tolerancia) j;

        SELECT c.ID_CONTA, c.DESCRICAO, c.CONCILIA, ISNULL(b.NOME, N'') AS BANCO, c.AGENCIA, c.NUMERO, c.NUMERO_DV,
               ISNULL(CONVERT(VARCHAR(10), c.DT_SALDO_INICIAL, 23), '') AS DT_SALDO_INICIAL,
               CONVERT(VARCHAR(10), @De, 23) AS DE, CONVERT(VARCHAR(10), @Ate, 23) AS ATE,
               ISNULL(q.QTD_PENDENTES, 0) AS QTD_PENDENTES, ISNULL(q.QTD_SUGESTAO, 0) AS QTD_SUGESTAO, ISNULL(q.QTD_SEM_PAR, 0) AS QTD_SEM_PAR,
               ISNULL(q.QTD_CONCILIADAS, 0) AS QTD_CONCILIADAS, ISNULL(q.QTD_IGNORADAS, 0) AS QTD_IGNORADAS,
               ISNULL(q.TOTAL_PENDENTE, 0) AS TOTAL_PENDENTE,
               ISNULL(al.QTD, 0) AS QTD_ALTAS,
               (SELECT COUNT(*) FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia)) AS QTD_DEVOLUCOES,
               ISNULL(mv.QTD, 0) AS QTD_MOV_SEM_CONCILIAR, ISNULL(mv.TOTAL, 0) AS TOTAL_MOV_SEM_CONCILIAR,
               ISNULL(ua.ID_EXTRATO_ARQUIVO, 0) AS ID_ULTIMO_ARQUIVO, ISNULL(ua.NOME_ARQUIVO, N'') AS ULTIMO_ARQUIVO,
               ISNULL(CONVERT(VARCHAR(19), ua.DT_CRIACAO, 120), '') AS DT_ULTIMA_IMPORTACAO, ISNULL(ua.USUARIO_CRIACAO, N'') AS USUARIO_ULTIMA_IMPORTACAO,
               ISNULL(CONVERT(VARCHAR(10), ua.DT_FIM, 23), '') AS ULTIMO_ARQUIVO_ATE,
               ua.SALDO_FINAL AS SALDO_BANCO, ISNULL(CONVERT(VARCHAR(10), ua.DT_SALDO_FINAL, 23), '') AS DT_SALDO_BANCO,
               sb.SALDO_SISTEMA, CAST(ua.SALDO_FINAL - sb.SALDO_SISTEMA AS DECIMAL(18,2)) AS DIFERENCA_SALDO,
               ISNULL(CONVERT(VARCHAR(10), ps.DT, 23), '') AS DT_PRIMEIRO_SEM_CONCILIAR,
               CAST(CASE WHEN c.CONCILIA = 1 AND @Atraso > 0 AND ps.DT IS NOT NULL AND DATEDIFF(DAY, ps.DT, @Hoje) >= @Atraso THEN 1 ELSE 0 END AS BIT) AS ATRASADA,
               @Atraso AS ATRASO_DIAS, @Tolerancia AS TOLERANCIA_DIAS,
               CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_AUTOMATICA'), N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS AUTOMATICA,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'IMPORTAR') AS PODE_IMPORTAR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR')  AS PODE_ALTERAR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'INCLUIR')  AS PODE_INCLUIR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'EXPORTAR') AS PODE_EXPORTAR,
               (SELECT COUNT(*) FROM #RJ) AS QTD_CONJUNTO
        FROM BANCO.Conta c WITH (NOLOCK)
        LEFT JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO
        OUTER APPLY (SELECT SUM(CASE WHEN l.SITUACAO = 'PENDENTE' THEN 1 ELSE 0 END) AS QTD_PENDENTES,
                            SUM(CASE WHEN l.SITUACAO = 'PENDENTE' AND r.ID_EXTRATO_LINHA IS NOT NULL THEN 1 ELSE 0 END) AS QTD_SUGESTAO,
                            SUM(CASE WHEN l.SITUACAO = 'PENDENTE' AND r.ID_EXTRATO_LINHA IS NULL THEN 1 ELSE 0 END) AS QTD_SEM_PAR,
                            SUM(CASE WHEN l.SITUACAO = 'CONCILIADA' THEN 1 ELSE 0 END) AS QTD_CONCILIADAS,
                            SUM(CASE WHEN l.SITUACAO = 'IGNORADA' THEN 1 ELSE 0 END) AS QTD_IGNORADAS,
                            CAST(SUM(CASE WHEN l.SITUACAO = 'PENDENTE' THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS TOTAL_PENDENTE
                     FROM BANCO.Extrato_Linha l WITH (NOLOCK)
                     LEFT JOIN (SELECT x.ID_EXTRATO_LINHA FROM #RC x UNION SELECT y.ID_EXTRATO_LINHA FROM #RJ y) r ON r.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
                     WHERE l.ID_CONTA = c.ID_CONTA AND l.DT_LANCAMENTO BETWEEN @De AND @Ate) q
        OUTER APPLY (SELECT COUNT(*) AS QTD
                     FROM (SELECT a.ID_EXTRATO_LINHA, a.ID_MOVIMENTO FROM #RC a WHERE a.CONFIANCA = 'ALTA') a
                     WHERE NOT EXISTS (SELECT 1 FROM #RC x WHERE x.CONFIANCA = 'ALTA' AND x.ID_EXTRATO_LINHA = a.ID_EXTRATO_LINHA AND x.ID_MOVIMENTO <> a.ID_MOVIMENTO)
                       AND NOT EXISTS (SELECT 1 FROM #RC y WHERE y.CONFIANCA = 'ALTA' AND y.ID_MOVIMENTO = a.ID_MOVIMENTO AND y.ID_EXTRATO_LINHA <> a.ID_EXTRATO_LINHA)) al
        OUTER APPLY (SELECT COUNT(*) AS QTD, CAST(SUM(m.VALOR) AS DECIMAL(18,2)) AS TOTAL
                     FROM BANCO.Movimento m WITH (NOLOCK)
                     WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.TIPO <> 'SALDO_INICIAL'
                       AND (   (m.DT_MOVIMENTO BETWEEN @De AND @Ate AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL))
                            OR (m.EM_TRANSITO = 1 AND m.DT_MOVIMENTO <= @Ate))) mv
        OUTER APPLY (SELECT TOP 1 a.ID_EXTRATO_ARQUIVO, a.NOME_ARQUIVO, a.DT_CRIACAO, a.USUARIO_CRIACAO, a.DT_FIM, a.SALDO_FINAL, a.DT_SALDO_FINAL
                     FROM BANCO.Extrato_Arquivo a WITH (NOLOCK) WHERE a.ID_CONTA = c.ID_CONTA
                     ORDER BY ISNULL(a.DT_FIM, '19000101') DESC, a.ID_EXTRATO_ARQUIVO DESC) ua
        OUTER APPLY (SELECT CASE WHEN s.TEM_SALDO = 1 THEN s.SALDO END AS SALDO_SISTEMA
                     FROM BANCO.fn_BANCO_Conta_Saldo(c.ID_CONTA, ua.DT_SALDO_FINAL) s WHERE ua.DT_SALDO_FINAL IS NOT NULL) sb
        OUTER APPLY (SELECT MIN(x.DT) AS DT
                     FROM (SELECT MIN(l.DT_LANCAMENTO) AS DT FROM BANCO.Extrato_Linha l WITH (NOLOCK) WHERE l.ID_CONTA = c.ID_CONTA AND l.SITUACAO = 'PENDENTE'
                           UNION ALL
                           SELECT MIN(m.DT_MOVIMENTO) FROM BANCO.Movimento m WITH (NOLOCK)
                           WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.TIPO <> 'SALDO_INICIAL' AND m.DT_MOVIMENTO <= @Hoje
                             AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)) x) ps
        WHERE c.ID_CONTA = @IdConta;

        DROP TABLE IF EXISTS #RC; DROP TABLE IF EXISTS #RJ;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar a conciliação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
