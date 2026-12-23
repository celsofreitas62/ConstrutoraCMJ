/*******************************************************************************
  Pacote      : B4d2a - conciliacao: linha do extrato que soma varios recebimentos, conjunto sugerido (fn_BANCO_Conciliacao_Conjuntos, BANCO_Conciliacao_Listar v1.5, BANCO_Conciliacao_Resumo v1.2, parametro 202); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b4d1 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/B4d2a_Homologacao_Conjuntos.sql, 04i2, 04i1, 04i4, R05b, R06, R09, R24, BA, P50, P50b2a e as telas.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Conciliacao_Conjuntos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Conciliacao_Conjuntos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Linha de crédito do extrato que é a SOMA de vários recebimentos
                (B4d2a; ex.: "LIQ.COBRANCA SIMPLES-COB000003" = 3 boletos numa
                linha só). Para cada linha PENDENTE do período, o conjunto de
                movimentos que o sistema sugere. Só sugere: quem concilia é a
                pessoa, pela BANCO_Conciliacao_Confirmar (vários IDs).
                De onde sai (a primeira que servir):
                  RETORNO  recebimentos ligados a um retorno da cobrança
                           (COBR.Retorno_Item.ID_BAIXA) com a data do crédito
                           igual à da linha;
                  DIA      recebimentos do dia da linha, com ou sem retorno.
                           Só para linha sem par de valor igual, e sem contar o
                           recebimento que tem linha própria (mesmo valor e
                           mesmo dia).
                Em cada uma: todos os recebimentos somam a linha (TUDO = 1) ou
                existe UMA ÚNICA combinação que soma. Duas combinações = não
                sugere nada.
                Recebimento: movimento ATIVO, não conciliado, positivo, do tipo
                BAIXA, com baixa de conta a receber, não anterior ao saldo
                inicial da conta. O conjunto tem sempre 2 ou mais.
                O mesmo recebimento nunca é sugerido para duas linhas: RETORNO
                vale mais que DIA; empate = nenhuma das duas.
                Parâmetro BANCO_CONCILIA_SOMA_MAX: até quantos recebimentos o
                sistema procura combinações (0 = não sugere; limite técnico 20,
                porque com muitos valores a soma bate por acaso). Quando TODOS
                somam a linha, a quantidade não limita.
                Como procura: as combinações são montadas em duas metades de até
                10 recebimentos (1.024 cada) e casadas pela soma.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d2a).

  Homologação (LOCAL): ver sql/testes/BANCO/B4d2a_Homologacao_Conjuntos.sql.
    -- SELECT * FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(35, '2026-08-01', '2026-10-31', 3);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Conciliacao_Conjuntos] (@IdConta INT, @De DATE, @Ate DATE, @Tolerancia INT)
RETURNS @Conjunto TABLE
(
    ID_EXTRATO_LINHA  BIGINT      NOT NULL,
    ID_MOVIMENTO      BIGINT      NOT NULL,
    ORIGEM            VARCHAR(10) NOT NULL,
    TUDO              BIT         NOT NULL,
    PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO)
)
AS
BEGIN
    DECLARE @Max INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_SOMA_MAX'), 15);
    IF @Max <= 0 RETURN;
    IF @Max > 20 SET @Max = 20;

    DECLARE @Cand TABLE (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
    DECLARE @Lin  TABLE (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY, DT DATE NOT NULL, VALOR DECIMAL(18,2) NOT NULL, TEM_PAR BIT NOT NULL);
    -- NIVEL: 1 = RETORNO, 2 = DIA
    DECLARE @Rec  TABLE (NIVEL TINYINT NOT NULL, DT DATE NOT NULL, RN INT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, VALOR DECIMAL(18,2) NOT NULL, PRIMARY KEY (NIVEL, DT, RN));
    DECLARE @Dia  TABLE (NIVEL TINYINT NOT NULL, DT DATE NOT NULL, QTD INT NOT NULL, SOMA DECIMAL(18,2) NOT NULL, PRIMARY KEY (NIVEL, DT));
    DECLARE @Num  TABLE (M INT NOT NULL PRIMARY KEY);
    DECLARE @Sub  TABLE (NIVEL TINYINT NOT NULL, DT DATE NOT NULL, PARTE TINYINT NOT NULL, SOMA DECIMAL(18,2) NOT NULL, M INT NOT NULL, QTD INT NOT NULL,
                         PRIMARY KEY (NIVEL, DT, PARTE, SOMA, M));
    DECLARE @Esc  TABLE (ID_EXTRATO_LINHA BIGINT NOT NULL, NIVEL TINYINT NOT NULL, TUDO BIT NOT NULL, MA INT NOT NULL, MB INT NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, NIVEL));
    DECLARE @Item TABLE (ID_EXTRATO_LINHA BIGINT NOT NULL, NIVEL TINYINT NOT NULL, TUDO BIT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));

    INSERT INTO @Lin (ID_EXTRATO_LINHA, DT, VALOR, TEM_PAR)
    SELECT l.ID_EXTRATO_LINHA, l.DT_LANCAMENTO, l.VALOR, 0
    FROM BANCO.Extrato_Linha l WITH (NOLOCK)
    WHERE l.ID_CONTA = @IdConta AND l.SITUACAO = 'PENDENTE' AND l.VALOR > 0
      AND l.DT_LANCAMENTO BETWEEN @De AND @Ate;
    IF NOT EXISTS (SELECT 1 FROM @Lin) RETURN;

    INSERT INTO @Cand (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS)
    SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;
    UPDATE l SET l.TEM_PAR = 1 FROM @Lin l WHERE EXISTS (SELECT 1 FROM @Cand c WHERE c.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA);

    ---------------------------------------------------------------------
    -- Recebimentos que podem formar o conjunto, por dia
    ---------------------------------------------------------------------
    WITH Mov AS
    (
        SELECT m.ID_MOVIMENTO, m.DT_MOVIMENTO, m.VALOR
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = m.ID_CONTA
        WHERE m.ID_CONTA = @IdConta
          AND m.SITUACAO = 'ATIVO' AND m.CONCILIADO = 0 AND m.TIPO = 'BAIXA' AND m.VALOR > 0
          AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)
          AND EXISTS (SELECT 1 FROM FIN.Baixa b WITH (NOLOCK)
                      INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
                      INNER JOIN FIN.Lancamento n WITH (NOLOCK) ON n.ID_LANCAMENTO = p.ID_LANCAMENTO
                      WHERE b.ID_MOVIMENTO = m.ID_MOVIMENTO AND n.TIPO = 'R')
    ),
    Rec AS
    (
        SELECT DISTINCT CAST(1 AS TINYINT) AS NIVEL, i.DT_CREDITO AS DT, m.ID_MOVIMENTO, m.VALOR
        FROM Mov m
        INNER JOIN FIN.Baixa b         WITH (NOLOCK) ON b.ID_MOVIMENTO = m.ID_MOVIMENTO
        INNER JOIN COBR.Retorno_Item i WITH (NOLOCK) ON i.ID_BAIXA = b.ID_BAIXA
        WHERE i.DT_CREDITO IS NOT NULL
        UNION ALL
        SELECT CAST(2 AS TINYINT), m.DT_MOVIMENTO, m.ID_MOVIMENTO, m.VALOR
        FROM Mov m
        WHERE NOT EXISTS (SELECT 1 FROM @Cand c WHERE c.ID_MOVIMENTO = m.ID_MOVIMENTO AND c.DIAS = 0)
    )
    INSERT INTO @Rec (NIVEL, DT, RN, ID_MOVIMENTO, VALOR)
    SELECT r.NIVEL, r.DT, ROW_NUMBER() OVER (PARTITION BY r.NIVEL, r.DT ORDER BY r.ID_MOVIMENTO), r.ID_MOVIMENTO, r.VALOR
    FROM Rec r
    WHERE EXISTS (SELECT 1 FROM @Lin l WHERE l.DT = r.DT AND (r.NIVEL = 1 OR l.TEM_PAR = 0));

    INSERT INTO @Dia (NIVEL, DT, QTD, SOMA)
    SELECT r.NIVEL, r.DT, COUNT(*), SUM(r.VALOR) FROM @Rec r GROUP BY r.NIVEL, r.DT HAVING COUNT(*) >= 2;
    IF NOT EXISTS (SELECT 1 FROM @Dia) RETURN;

    ---------------------------------------------------------------------
    -- 1. Todos os recebimentos somam a linha
    ---------------------------------------------------------------------
    INSERT INTO @Esc (ID_EXTRATO_LINHA, NIVEL, TUDO, MA, MB)
    SELECT l.ID_EXTRATO_LINHA, d.NIVEL, 1, 0, 0
    FROM @Lin l INNER JOIN @Dia d ON d.DT = l.DT AND d.SOMA = l.VALOR
    WHERE d.NIVEL = 1 OR l.TEM_PAR = 0;

    ---------------------------------------------------------------------
    -- 2. Uma única combinação soma a linha
    ---------------------------------------------------------------------
    DELETE d FROM @Dia d
    WHERE d.QTD > @Max
       OR NOT EXISTS (SELECT 1 FROM @Lin l
                      WHERE l.DT = d.DT AND l.VALOR < d.SOMA AND (d.NIVEL = 1 OR l.TEM_PAR = 0));

    IF EXISTS (SELECT 1 FROM @Dia)
    BEGIN
        WITH D AS (SELECT N FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7)) v (N))
        INSERT INTO @Num (M)
        SELECT a.N + 8 * b.N + 64 * c.N + 512 * e.N FROM D a CROSS JOIN D b CROSS JOIN D c CROSS JOIN (VALUES (0), (1)) e (N);

        -- metade 1: recebimentos 1 a 10; metade 2: 11 a 20 (M = 0 é "nenhum desta metade")
        INSERT INTO @Sub (NIVEL, DT, PARTE, SOMA, M, QTD)
        SELECT d.NIVEL, d.DT, h.PARTE, ISNULL(SUM(r.VALOR), 0), n.M, COUNT(r.ID_MOVIMENTO)
        FROM @Dia d
        CROSS JOIN (VALUES (1), (2)) h (PARTE)
        INNER JOIN @Num n ON n.M < POWER(2, CASE WHEN h.PARTE = 1 THEN CASE WHEN d.QTD > 10 THEN 10 ELSE d.QTD END
                                                 ELSE CASE WHEN d.QTD > 10 THEN d.QTD - 10 ELSE 0 END END)
        LEFT JOIN @Rec r ON r.NIVEL = d.NIVEL AND r.DT = d.DT
                        AND r.RN BETWEEN 10 * (h.PARTE - 1) + 1 AND 10 * h.PARTE
                        AND (n.M & POWER(2, r.RN - 1 - 10 * (h.PARTE - 1))) <> 0
        GROUP BY d.NIVEL, d.DT, h.PARTE, n.M;

        INSERT INTO @Esc (ID_EXTRATO_LINHA, NIVEL, TUDO, MA, MB)
        SELECT l.ID_EXTRATO_LINHA, d.NIVEL, 0, MIN(a.M), MIN(b.M)
        FROM @Lin l
        INNER JOIN @Dia d ON d.DT = l.DT AND l.VALOR < d.SOMA
        INNER JOIN @Sub a ON a.NIVEL = d.NIVEL AND a.DT = d.DT AND a.PARTE = 1
        INNER JOIN @Sub b ON b.NIVEL = d.NIVEL AND b.DT = d.DT AND b.PARTE = 2 AND b.SOMA = CAST(l.VALOR - a.SOMA AS DECIMAL(18,2))
        WHERE d.NIVEL = 1 OR l.TEM_PAR = 0
        GROUP BY l.ID_EXTRATO_LINHA, d.NIVEL
        HAVING COUNT(*) = 1 AND MIN(a.QTD + b.QTD) >= 2;
    END;

    -- a linha fica com um conjunto só: RETORNO antes de DIA
    DELETE e FROM @Esc e WHERE EXISTS (SELECT 1 FROM @Esc x WHERE x.ID_EXTRATO_LINHA = e.ID_EXTRATO_LINHA AND x.NIVEL < e.NIVEL);

    INSERT INTO @Item (ID_EXTRATO_LINHA, NIVEL, TUDO, ID_MOVIMENTO)
    SELECT e.ID_EXTRATO_LINHA, e.NIVEL, e.TUDO, r.ID_MOVIMENTO
    FROM @Esc e
    INNER JOIN @Lin l ON l.ID_EXTRATO_LINHA = e.ID_EXTRATO_LINHA
    INNER JOIN @Rec r ON r.NIVEL = e.NIVEL AND r.DT = l.DT
    WHERE e.TUDO = 1
       OR (r.RN <= 10 AND (e.MA & POWER(2, r.RN - 1)) <> 0)
       OR (r.RN BETWEEN 11 AND 20 AND (e.MB & POWER(2, r.RN - 11)) <> 0);

    -- o mesmo recebimento não serve a duas linhas
    INSERT INTO @Conjunto (ID_EXTRATO_LINHA, ID_MOVIMENTO, ORIGEM, TUDO)
    SELECT i.ID_EXTRATO_LINHA, i.ID_MOVIMENTO, CASE i.NIVEL WHEN 1 THEN 'RETORNO' ELSE 'DIA' END, i.TUDO
    FROM @Item i
    WHERE NOT EXISTS (SELECT 1 FROM @Item a INNER JOIN @Item b ON b.ID_MOVIMENTO = a.ID_MOVIMENTO AND b.ID_EXTRATO_LINHA <> a.ID_EXTRATO_LINHA
                      WHERE a.ID_EXTRATO_LINHA = i.ID_EXTRATO_LINHA AND b.NIVEL <= a.NIVEL);

    RETURN;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Resumo.sql
-- =============================================================================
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

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Linhas do extrato do banco no período, lado esquerdo da tela
                Bancos › Conciliação (etapa 04i2c), com as sugestões de cada
                linha pendente (até 5, pelos PONTOS da
                BANCO.fn_BANCO_Conciliacao_Candidatos), os movimentos já
                ligados (conciliadas) e o par da devolução do banco.
                @Situacao: TODAS (padrão), PENDENTE, SUGESTAO (pendente com
                candidato ou conjunto), SEM_PAR (pendente sem nenhum), CONCILIADA,
                IGNORADA, BAIXA_AUTO (conciliadas pela baixa automática).
                @Procurar: histórico, documento ou valor.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
                Colunas: ID_EXTRATO_LINHA, DT_LANCAMENTO, VALOR, TIPO_OFX,
                DOCUMENTO, HISTORICO, FITID, SITUACAO, MOTIVO, DT_SITUACAO,
                USUARIO_SITUACAO, ID_EXTRATO_ARQUIVO, ARQUIVO, QTD_SUGESTOES,
                SUGESTOES (JSON: idMovimento, data, valor, tipo, historico,
                documento, pessoa, idLancamento, dias, docIgual, pontos,
                confianca), MOVIMENTOS (JSON: idMovimento, data, valor, tipo,
                historico, documento, pessoa, idLancamento),
                ID_DEVOLUCAO_PAR, ANTES_SALDO_INICIAL, ..., BAIXA_AUTO,
                QTD_CONJUNTO, CONJUNTO_ORIGEM ('' = nenhum, RETORNO, DIA),
                CONJUNTO_TUDO e CONJUNTO (JSON como o dos MOVIMENTOS).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).
    v1.1 (02/12/2026) - Etapa 04i4b: nas pendentes, LIQUIDACAO (parece
                        liquidação de cobrança) e a regra de classificação que
                        vale para a linha (ID_REGRA, REGRA_AUTOMATICA e
                        REGRA_RESUMO: parceiro · conta do plano · centro).
    v1.2 (19/12/2026) - R05 parte 2 (M6): linha conciliada junto com outra
                        (ID_LINHA_PRINCIPAL) mostra os movimentos da principal.
    v1.3 (19/12/2026) - R09 (M8b): REGRA_RESUMO da regra do tipo
                        transferência ("Transferência · conta").
    v1.4 (19/12/2026) - BA-c (baixa automática): coluna BAIXA_AUTO e
                        @Situacao = 'BAIXA_AUTO' (lista das baixas
                        automáticas, para conferir e estornar).
    v1.5 (23/12/2026) - B4d2a (boleto): linha que é a soma de vários
                        recebimentos (fn_BANCO_Conciliacao_Conjuntos): QTD_CONJUNTO,
                        CONJUNTO_ORIGEM, CONJUNTO_TUDO e CONJUNTO; conta como
                        SUGESTAO, não como SEM_PAR.

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = 2, @IdConta = 1, @Situacao = 'PENDENTE';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Listar]
    @IdUsuario  INT,
    @IdConta    INT,
    @De         DATE          = NULL,
    @Ate        DATE          = NULL,
    @Situacao   VARCHAR(10)   = 'TODAS',
    @Procurar   NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Listar]';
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
        DECLARE @ProcValor DECIMAL(18,2);

        SET @Situacao = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Situacao)), ''), 'TODAS'));
        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');
        SET @ProcValor = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Procurar, N'.', N''), N',', N'.'));

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #LC (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL,
                          PONTOS INT NOT NULL, CONFIANCA VARCHAR(5) NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
        INSERT INTO #LC (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL, PONTOS, CONFIANCA)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL, c.PONTOS, c.CONFIANCA
        FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;

        CREATE TABLE #LD (ID_A BIGINT NOT NULL, ID_B BIGINT NOT NULL);
        INSERT INTO #LD (ID_A, ID_B)
        SELECT d.ID_EXTRATO_LINHA_SAIDA, d.ID_EXTRATO_LINHA_VOLTA FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia) d
        UNION ALL
        SELECT d.ID_EXTRATO_LINHA_VOLTA, d.ID_EXTRATO_LINHA_SAIDA FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia) d;

        CREATE TABLE #LJ (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, ORIGEM VARCHAR(10) NOT NULL, TUDO BIT NOT NULL,
                          PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
        INSERT INTO #LJ (ID_EXTRATO_LINHA, ID_MOVIMENTO, ORIGEM, TUDO)
        SELECT j.ID_EXTRATO_LINHA, j.ID_MOVIMENTO, j.ORIGEM, j.TUDO FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@IdConta, @De, @Ate, @Tolerancia) j;

        SELECT l.ID_EXTRATO_LINHA, CONVERT(VARCHAR(10), l.DT_LANCAMENTO, 23) AS DT_LANCAMENTO, l.VALOR, l.TIPO_OFX, l.DOCUMENTO, l.HISTORICO, l.FITID,
               l.SITUACAO, l.MOTIVO, ISNULL(CONVERT(VARCHAR(19), l.DT_SITUACAO, 120), '') AS DT_SITUACAO, ISNULL(l.USUARIO_SITUACAO, N'') AS USUARIO_SITUACAO,
               l.ID_EXTRATO_ARQUIVO, a.NOME_ARQUIVO AS ARQUIVO,
               (SELECT COUNT(*) FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA) AS QTD_SUGESTOES,
               ISNULL((SELECT TOP 5 m.ID_MOVIMENTO AS idMovimento, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS data, m.VALOR AS valor, m.TIPO AS tipo,
                              m.HISTORICO AS historico, m.DOCUMENTO AS documento, ISNULL(o.PESSOA, N'') AS pessoa, ISNULL(o.ID_LANCAMENTO, 0) AS idLancamento,
                              x.DIAS AS dias, x.DOC_IGUAL AS docIgual, x.PONTOS AS pontos, x.CONFIANCA AS confianca
                       FROM #LC x
                       INNER JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = x.ID_MOVIMENTO
                       OUTER APPLY (SELECT TOP 1 lc.ID_LANCAMENTO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA
                                    FROM FIN.Baixa bx WITH (NOLOCK)
                                    INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                                    INNER JOIN FIN.Lancamento lc WITH (NOLOCK) ON lc.ID_LANCAMENTO = p.ID_LANCAMENTO
                                    LEFT  JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = lc.ID_PESSOA
                                    WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO ORDER BY bx.ID_BAIXA) o
                       WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
                       ORDER BY x.PONTOS DESC, m.DT_MOVIMENTO, m.ID_MOVIMENTO
                       FOR JSON PATH), N'[]') AS SUGESTOES,
               ISNULL((SELECT m.ID_MOVIMENTO AS idMovimento, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS data, m.VALOR AS valor, m.TIPO AS tipo,
                              m.HISTORICO AS historico, m.DOCUMENTO AS documento, ISNULL(o.PESSOA, N'') AS pessoa, ISNULL(o.ID_LANCAMENTO, 0) AS idLancamento
                       FROM BANCO.Movimento m WITH (NOLOCK)
                       OUTER APPLY (SELECT TOP 1 lc.ID_LANCAMENTO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA
                                    FROM FIN.Baixa bx WITH (NOLOCK)
                                    INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                                    INNER JOIN FIN.Lancamento lc WITH (NOLOCK) ON lc.ID_LANCAMENTO = p.ID_LANCAMENTO
                                    LEFT  JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = lc.ID_PESSOA
                                    WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO ORDER BY bx.ID_BAIXA) o
                       WHERE m.ID_EXTRATO_LINHA = ISNULL(l.ID_LINHA_PRINCIPAL, l.ID_EXTRATO_LINHA) AND l.SITUACAO = 'CONCILIADA'
                       ORDER BY m.DT_MOVIMENTO, m.ID_MOVIMENTO
                       FOR JSON PATH), N'[]') AS MOVIMENTOS,
               (SELECT TOP 1 d.ID_B FROM #LD d WHERE d.ID_A = l.ID_EXTRATO_LINHA) AS ID_DEVOLUCAO_PAR,
               CAST(CASE WHEN l.DT_LANCAMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS ANTES_SALDO_INICIAL,
               CAST(CASE WHEN l.SITUACAO = 'PENDENTE' THEN s.LIQUIDACAO ELSE 0 END AS BIT) AS LIQUIDACAO,
               g.ID_REGRA, CAST(ISNULL(g.LANCAR_AUTOMATICO, 0) AS BIT) AS REGRA_AUTOMATICA,
               CASE WHEN g.ID_REGRA IS NULL THEN N''
                    WHEN g.ID_CONTA_TRANSFERENCIA IS NOT NULL THEN N'Transferência · ' + ISNULL(rct.DESCRICAO, N'')
                    ELSE ISNULL(ISNULL(NULLIF(rp.NOME_FANTASIA, N''), rp.NOME) + N' · ', N'') + rpc.DESCRICAO + N' · ' + rcc.DESCRICAO END AS REGRA_RESUMO,
               l.BAIXA_AUTO,
               ISNULL(cj.QTD, 0) AS QTD_CONJUNTO, ISNULL(cj.ORIGEM, '') AS CONJUNTO_ORIGEM, CAST(ISNULL(cj.TUDO, 0) AS BIT) AS CONJUNTO_TUDO,
               ISNULL((SELECT m.ID_MOVIMENTO AS idMovimento, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS data, m.VALOR AS valor, m.TIPO AS tipo,
                              m.HISTORICO AS historico, m.DOCUMENTO AS documento, ISNULL(o.PESSOA, N'') AS pessoa, ISNULL(o.ID_LANCAMENTO, 0) AS idLancamento
                       FROM #LJ x
                       INNER JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = x.ID_MOVIMENTO
                       OUTER APPLY (SELECT TOP 1 lc.ID_LANCAMENTO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA
                                    FROM FIN.Baixa bx WITH (NOLOCK)
                                    INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                                    INNER JOIN FIN.Lancamento lc WITH (NOLOCK) ON lc.ID_LANCAMENTO = p.ID_LANCAMENTO
                                    LEFT  JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = lc.ID_PESSOA
                                    WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO ORDER BY bx.ID_BAIXA) o
                       WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
                       ORDER BY m.VALOR DESC, m.ID_MOVIMENTO
                       FOR JSON PATH), N'[]') AS CONJUNTO
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
        INNER JOIN BANCO.Extrato_Arquivo a WITH (NOLOCK) ON a.ID_EXTRATO_ARQUIVO = l.ID_EXTRATO_ARQUIVO
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        OUTER APPLY (SELECT x.ID_REGRA, x.LANCAR_AUTOMATICO, x.ID_PESSOA, x.ID_PLANO_CONTA, x.ID_CENTRO_CUSTO, x.ID_CONTA_TRANSFERENCIA
                     FROM BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) x WHERE l.SITUACAO = 'PENDENTE') g
        OUTER APPLY (SELECT COUNT(*) AS QTD, MAX(x.ORIGEM) AS ORIGEM, MAX(CAST(x.TUDO AS INT)) AS TUDO FROM #LJ x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA) cj
        LEFT  JOIN BANCO.Conta rct      WITH (NOLOCK) ON rct.ID_CONTA = g.ID_CONTA_TRANSFERENCIA
        LEFT  JOIN CAD.Pessoa rp        WITH (NOLOCK) ON rp.ID_PESSOA = g.ID_PESSOA
        LEFT  JOIN CAD.Plano_Conta rpc  WITH (NOLOCK) ON rpc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo rcc WITH (NOLOCK) ON rcc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
        WHERE l.ID_CONTA = @IdConta
          AND l.DT_LANCAMENTO BETWEEN @De AND @Ate
          AND (@Situacao = 'TODAS'
               OR (@Situacao IN ('PENDENTE', 'CONCILIADA', 'IGNORADA') AND l.SITUACAO = @Situacao)
               OR (@Situacao = 'BAIXA_AUTO' AND l.SITUACAO = 'CONCILIADA' AND l.BAIXA_AUTO = 1)
               OR (@Situacao = 'SUGESTAO' AND l.SITUACAO = 'PENDENTE' AND (cj.QTD > 0 OR EXISTS (SELECT 1 FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
               OR (@Situacao = 'SEM_PAR' AND l.SITUACAO = 'PENDENTE' AND cj.QTD = 0 AND NOT EXISTS (SELECT 1 FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
          AND (@Procurar IS NULL OR l.HISTORICO LIKE N'%' + @Procurar + N'%' OR l.DOCUMENTO LIKE N'%' + @Procurar + N'%'
               OR (@ProcValor IS NOT NULL AND ABS(l.VALOR) = ABS(@ProcValor)))
        ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA;

        DROP TABLE IF EXISTS #LC; DROP TABLE IF EXISTS #LD; DROP TABLE IF EXISTS #LJ;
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

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros do financeiro em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Trava de datas (aprovada em 18/11/2026) e proteções contra
                erro de digitação nos lançamentos (P17, aprovado em 25/11/2026).
                Regras FIN_REGRA_*: AVISO (pede confirmação, que fica
                registrada), BLOQUEIO (não deixa gravar) ou NAO (desligada).
                Só insere o que falta (regra 39): nunca sobrescreve o valor
                que a CMJ já alterou. NIVEL_MINIMO e OPCOES são da instalação
                e são acertados sempre. Os parâmetros de uso têm NIVEL_MINIMO
                1 (os dois administradores alteram em "Parâmetros de uso").
                Parâmetro NOVO: pôr também o número dele no fim da
                Carga_SIS_Parametro_Numero.sql (P50), no mesmo pacote.
  Changelog:
    v4.2 (21/12/2026) - AM-a: FIN_ARQ_MORTO_MAX_EXPORTAR (20000).
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (25/11/2026) - Etapa 04f2a: parâmetros da lista (dias "a vencer",
                        situação e visão ao abrir, canceladas em "todas").
    v1.2 (26/11/2026) - Etapa 04f2c (P27): regras das pendências automáticas
                        FIN_PEND_* (todas só para lançamentos em aberto;
                        data de corte e valor do anexo alteráveis pela
                        administradora, pedido do Celso em 26/11/2026).
    v1.3 (26/11/2026) - Etapa 04g: baixa (juros, multa, carência, cálculo
                        no a pagar, limite de desconto) e fechamento de caixa
                        (tipos de conta, aviso na transferência entre
                        empresas). Aprovado pelo Celso em 26/11/2026.
    v1.4 (27/11/2026) - Etapa 04g2: BANCO_EXTRATO_MAX_DIAS (período máximo do
                        extrato) e FIN_CAIXA_FECHAMENTO_ATRASO_DIAS (dias sem
                        fechar o caixa até a conta aparecer como atrasada).
    v1.5 (27/11/2026) - Etapa 04g3: FIN_BAIXA_FORMA_PADRAO (forma de pagamento
                        que a janela de baixa já traz escolhida). Aprovado
                        pelo Celso em 27/11/2026.
    v1.6 (30/11/2026) - Etapa 04i1 (conciliação pelo OFX, aprovada pelo
                        Celso em 30/11/2026): BANCO_OFX_TAMANHO_MAX_KB,
                        BANCO_CONCILIA_DIAS_TOLERANCIA,
                        BANCO_CONCILIA_AUTOMATICA e
                        BANCO_CONCILIA_ATRASO_DIAS (aviso de conta sem
                        conciliar, sugestão 3 aprovada).
    v1.7 (02/12/2026) - Etapa 04i4 (lançar pela linha e regras, aprovado pelo
                        Celso em 02/12/2026): BANCO_LIQUIDACAO_TEXTOS (aviso
                        de liquidação de cobrança ao lançar pela linha) e
                        BANCO_REGRA_LANCAR_AUTOMATICO (regras marcadas lançam
                        sozinhas; nasce N).
    v1.8 (05/12/2026) - P01 (feriados e dias úteis, aprovado pelo Celso em
                        05/12/2026): FIN_VENC_NAO_UTIL_PAGAR e
                        FIN_VENC_NAO_UTIL_RECEBER (vencimento em dia sem
                        expediente bancário vai para o próximo dia útil).
    v1.9 (06/12/2026) - P02e1 (geração automática das ocorrências mensais,
                        decisões do Celso de 06/12/2026):
                        FIN_OCORRENCIA_AUTO_ATIVA (nasce N), _DIAS_ANTES (5),
                        _MESES_FRENTE (1) e _GRUPO (SISTEMA_AVISO).
    v2.0 (06/12/2026) - P33a2 (reajuste das parcelas de venda; padrões até a
                        Renata responder o questionário P33a):
                        FIN_REAJUSTE_MESES_APOS_INDICE (2),
                        FIN_REAJUSTE_VENCIDAS (N), FIN_REAJUSTE_CASAS_FATOR (8)
                        e FIN_REAJUSTE_TIPO_PARCELA (ACCESS).
    v2.1 (06/12/2026) - P33b1 (livro caixa contábil; padrões como o Access até
                        a Renata responder o questionário P33b): FIN_LIVRO_MODO
                        (INTEGRADOS; REAL = movimento real das contas, escolha
                        do Celso 06/12/2026), FIN_LIVRO_CAIXA_CONTABIL (Caixa
                        contábil), FIN_LIVRO_SO_CENTRO_CONTABIL (S),
                        FIN_LIVRO_INCLUI_SO_CONTABIL (S) e FIN_LIVRO_MAX_DIAS
                        (400).
    v2.2 (06/12/2026) - P33b2 (entregas do livro caixa): FIN_LIVRO_ENTREGA_GRUPO
                        (CONTABILIDADE), FIN_LIVRO_AVISO_GRUPO (SISTEMA_AVISO)
                        e FIN_LIVRO_CONFERIR_MESES (12).
    v2.3 (06/12/2026) - P33b3: FIN_LIVRO_PLANILHA_ARQUIVO (UNICO = um arquivo com
                        o resumo e uma aba por empresa; POR_EMPRESA = um arquivo
                        por empresa).
    v3.0 (13/12/2026) - P39b (custo por empresa/obra): FIN_CUSTO_MIGRADO_ATE
                        (período trazido do Access, preenchido pela migração)
                        e FIN_CUSTO_MAX_DIAS (3700, cerca de 10 anos).
    v3.1 (13/12/2026) - P44a1 (custo por plano com receitas e saldo):
                        FIN_CUSTO_PERMUTA_CONTAS (contas de permuta, para o
                        "total sem permuta"; preenchido pela migração).
    v3.2 (13/12/2026) - P44b (relação das notas fiscais recebidas):
                        FIN_NF_MIGRADO_ATE (preenchido pela migração) e
                        FIN_NF_MAX_DIAS (400).
    v3.3 (14/12/2026) - P44 (achado 01 da Renata): FIN_LISTA_OCULTA_SO_CONTABIL
                        (S: os "só contábil" ficam fora das listas de contas
                        a pagar/receber e da movimentação do parceiro).
    v3.4 (19/12/2026) - R18 (Renata): FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO (S).
    v3.5 (19/12/2026) - R11 (Renata): BANCO_OFX_PREFERE_CORRENTE (S).
    v3.6 (19/12/2026) - R16 (Renata): FIN_RECEITAS_INTEGRACOES.
    v3.7 (19/12/2026) - R05 (Renata): FIN_BAIXA_MOVIMENTO_POR_PARCELA (S) e
                        FIN_BAIXA_MOVIMENTO_UNICO_FORMAS (CHEQUE).
    v3.8 (19/12/2026) - R06 (Renata): BANCO_CONCILIA_BAIXA_DIAS (10) e
                        BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL (N).
    v3.9 (19/12/2026) - R10 (Renata): FIN_APLIC_PLANO_RENDIMENTO (20.4.01),
                        FIN_APLIC_PLANO_IRRF (14.1.11) e FIN_APLIC_INTEGRACAO
                        (NENHUMA).
    v4.0 (19/12/2026) - BA-a (baixa automática na conciliação):
                        BANCO_CONCILIA_BAIXA_AUTO (S), BANCO_CONCILIA_BAIXA_AUTO_DIAS
                        (5) e BANCO_CONCILIA_BAIXA_AUTO_TIPOS (R).
    v4.1 (21/12/2026) - P49: BANCO_SALDO_INICIAL_AVISO_GRUPO (SISTEMA_AVISO).
    v2.9 (12/12/2026) - P02g M2b1: FIN_LIVRO_INCLUI_SO_CONTABIL = S (como o
                        Access; troca o N antigo) e FIN_LIVRO_MIGRADO_ATE
                        (período do livro trazido do Access).
    v2.8 (12/12/2026) - P02g: FIN_REAJUSTE_MESES_APOS_INDICE = 1 (índice de
                        novembro vale a partir das parcelas de dezembro; decisão
                        do Celso, teste da Renata); troca o valor antigo 2.
    v2.7 (08/12/2026) - P02f5: FIN_LIVRO_ENTREGA_DIA_LIMITE (7).
    v2.6 (08/12/2026) - P02f3c (respostas da Renata, P33b e P35): FIN_LIVRO_AUTO_DESDE,
                        FIN_LIVRO_CONTRAPARTIDA(_TEXTO), FIN_LIVRO_SUPRIMENTO(_FORMAS,
                        _TEXTO): contrapartida e suprimento de caixa automáticos.
    v2.5 (07/12/2026) - P02f3b (respostas da Renata, questionário P33b):
                        FIN_LIVRO_INCLUI_SO_CONTABIL = N, FIN_LIVRO_PLANILHA_ARQUIVO
                        = POR_EMPRESA e FIN_LIVRO_PLANILHA_COLUNAS (as do Access).
    v2.4 (07/12/2026) - P02f3a (respostas da Renata, questionário P33a):
                        FIN_REAJUSTE_VENCIDAS = S (vencidas não pagas também
                        reajustam) e FIN_REAJUSTE_TIPO_PARCELA = ARRUMADO.
    v4.3 (21/12/2026) - AM-c1: FIN_ARQ_MORTO_MAX_RETORNAR (50).
    v4.4 (22/12/2026) - P37 e P38: FIN_PEND_SEM_NF_DIAS (5), FIN_DOCS_VALIDADE_DIAS
                        (30) e FIN_DOCS_AVISO_GRUPO (SISTEMA_AVISO).
    v4.5 (22/12/2026) - P29a (recibo): FIN_RECIBO_RESSALVA, FIN_RECIBO_CHEQUE_TEXTO
                        e FIN_RECIBO_ASSINANTE (vazio).
    v4.6 (22/12/2026) - P29d: FIN_RECIBO_EMAIL_ASSUNTO e FIN_RECIBO_EMAIL_TEXTO.
    v4.7 (23/12/2026) - B4d2a (boleto): BANCO_CONCILIA_SOMA_MAX (15).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;

SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('FIN_TRAVA_DATAS_ATIVA' AS VARCHAR(60)), CAST(N'S' AS NVARCHAR(4000)), CAST('SN' AS VARCHAR(10)),
         CAST(N'Liga a trava de datas dos lançamentos (datas muito antigas ou futuras são recusadas; quem tem a permissão "Lançar fora da trava de datas" grava informando o motivo).' AS NVARCHAR(400)),
         CAST(1 AS TINYINT), CAST(N'' AS NVARCHAR(200))),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', N'5', 'INTEIRO',
         N'Data anterior ao 1º dia do mês atual é recusada, menos até este dia do mês, quando o mês anterior ainda é aceito.', 1, N''),
        ('FIN_EMISSAO_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de emissão do documento pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_BAIXA_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de pagamento, recebimento, transferência ou movimento bancário pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_VENCIMENTO_ANOS_FUTURO', N'35', 'INTEIRO',
         N'Até quantos anos à frente um vencimento pode ser lançado.', 1, N''),
        ('FIN_DATA_AVISO_DIAS', N'3', 'INTEIRO',
         N'Data de emissão (ou vencimento no passado) a mais destes dias de hoje, mesmo dentro do permitido: a tela pede para confirmar a data.', 1, N''),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', N'BLOQUEIO', 'TEXTO',
         N'Mesmo parceiro e mesmo número de documento já lançado (no mesmo tipo, a pagar ou a receber). Vale para documento com número.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_DUPLIC_VALOR', N'AVISO', 'TEXTO',
         N'Possível duplicidade: mesmo parceiro, mesmo valor de parcela e vencimento próximo (dias em FIN_DUPLIC_VALOR_DIAS).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_DUPLIC_VALOR_DIAS', N'5', 'INTEIRO',
         N'Diferença de dias no vencimento para considerar possível duplicidade.', 1, N''),
        ('FIN_REGRA_VALOR_FORA_PADRAO', N'AVISO', 'TEXTO',
         N'Valor fora do padrão: maior que FIN_VALOR_FORA_PADRAO_VEZES vezes a média dos lançamentos do mesmo parceiro e conta do plano.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_VALOR_FORA_PADRAO_VEZES', N'3', 'DECIMAL',
         N'Quantas vezes acima da média o valor precisa estar para o aviso de valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', N'3', 'INTEIRO',
         N'Quantos lançamentos anteriores (mesmo parceiro e conta) são necessários para calcular a média do valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MESES', N'12', 'INTEIRO',
         N'Quantos meses para trás entram na média do valor fora do padrão.', 1, N''),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', N'AVISO', 'TEXTO',
         N'Vencimento de alguma parcela antes da data de emissão do documento.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', N'AVISO', 'TEXTO',
         N'Mês de competência distante do mês de emissão (mais que FIN_COMPETENCIA_MESES meses).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_COMPETENCIA_MESES', N'3', 'INTEIRO',
         N'Diferença máxima, em meses, entre a competência e a emissão antes do aviso.', 1, N''),
        ('FIN_REGRA_TIPO_PARCEIRO', N'AVISO', 'TEXTO',
         N'Parceiro sem o tipo Fornecedor (contas a pagar) ou Cliente (contas a receber); o aviso oferece marcar o tipo.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_TIPO_CONTA', N'AVISO', 'TEXTO',
         N'Conta do plano de receita usada em contas a pagar, ou de despesa em contas a receber.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_LISTA_POR_PAGINA', N'100', 'INTEIRO',
         N'Quantas linhas por página nas listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_DIAS_A_VENCER', N'7', 'INTEIRO',
         N'Quantos dias à frente contam como "a vencer" no contador e no filtro das listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_SITUACAO_INICIAL', N'EM_ABERTO', 'TEXTO',
         N'Situação já escolhida ao abrir as listas de contas a pagar e a receber (TODAS = sem filtro).', 1, N'EM_ABERTO;VENCIDA;HOJE;A_VENCER;TODAS'),
        ('FIN_LISTA_VISAO_INICIAL', N'PARCELA', 'TEXTO',
         N'Visão ao abrir as listas: PARCELA (uma linha por vencimento) ou LANCAMENTO (uma linha por lançamento).', 1, N'PARCELA;LANCAMENTO'),
        ('FIN_LISTA_OCULTA_CANCELADAS', N'S', 'SN',
         N'S = a situação "Todas" não mostra as parcelas canceladas (aparecem só escolhendo "Cancelada").', 1, N''),
        ('FIN_PEND_SEM_CENTRO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem centro de custo.', 1, N''),
        ('FIN_PEND_SEM_PLANO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem conta do plano de contas.', 1, N''),
        ('FIN_PEND_SEM_DOCUMENTO', N'P', 'TEXTO',
         N'Pendência automática: lançamento em aberto sem número de documento. P = só contas a pagar, R = só a receber, A = ambos, N = desligada.', 1, N'P;R;A;N'),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', N'1000.00', 'DECIMAL',
         N'Pendência automática: conta a pagar em aberto com valor total acima deste, sem nenhum anexo (nota, boleto, contrato). 0 = desligada.', 1, N''),
        ('FIN_PEND_RECEBER_NAO_APTO', N'S', 'SN',
         N'Pendência automática: conta a receber em aberto de parceiro com o cadastro não apto para cobrança (falta CPF/CNPJ, endereço completo ou e-mail de cobrança).', 1, N''),
        ('FIN_PEND_VENCIDA_DIAS', N'30', 'INTEIRO',
         N'Pendência automática: parcela em aberto vencida há mais destes dias. 0 = desligada.', 1, N''),
        ('FIN_PEND_SEM_NF_DIAS', N'5', 'INTEIRO',
         N'Pendência automática e aviso: conta a pagar que vai para a contabilidade, vencendo em até estes dias (ou já vencida), sem número de documento e sem a nota fiscal anexada. Contas do plano marcadas "Dispensa nota fiscal" ficam de fora. 0 = desligada.', 1, N''),
        ('FIN_DOCS_VALIDADE_DIAS', N'30', 'INTEIRO',
         N'Documentos anexados com validade (certidões, alvarás, seguros, contratos): com quantos dias de antecedência aparecem no quadro Documentos da tela inicial e no e-mail de aviso. Vencidos continuam até serem trocados ou excluídos. 0 = só os já vencidos.', 1, N''),
        ('FIN_DOCS_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Aviso de documentos (rotina DOCUMENTO_AVISO, 07:20): grupo de e-mail que recebe as contas a pagar sem nota fiscal e os documentos a vencer. Só sai quando há algo a avisar. Vazio = não manda e-mail.', 1, N''),
        ('FIN_PEND_A_PARTIR_DE', N'2022-01-01', 'DATA',
         N'As pendências automáticas só olham os lançamentos em aberto com emissão a partir desta data. 01/01/2022 (início dos dados migrados) = todos.', 1, N''),
        ('FIN_BAIXA_MULTA_PERC', N'2.00', 'DECIMAL',
         N'Baixa com atraso: multa sugerida, em % do saldo da parcela (uma vez). 0 = sem multa.', 1, N''),
        ('FIN_BAIXA_JUROS_MES_PERC', N'1.00', 'DECIMAL',
         N'Baixa com atraso: juros sugeridos, em % ao mês, proporcionais aos dias de atraso (pro rata). 0 = sem juros.', 1, N''),
        ('FIN_BAIXA_CARENCIA_DIAS', N'0', 'INTEIRO',
         N'Baixa: dias depois do vencimento sem multa nem juros. Passou da carência, conta desde o vencimento.', 1, N''),
        ('FIN_BAIXA_CALCULA_PAGAR', N'N', 'SN',
         N'Calcular juros e multa também nas contas a pagar (N = o valor informado pelo fornecedor é digitado).', 1, N''),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', N'5.00', 'DECIMAL',
         N'Desconto máximo na baixa a receber, em % do saldo da parcela. Acima disso, só com a ação "Desconto acima do limite" e motivo. 0 = sem limite.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', N'CAIXA', 'TEXTO',
         N'Tipos de conta que usam o fechamento de caixa, separados por vírgula (CAIXA, CORRENTE, POUPANCA, APLICACAO, PERMUTA). Vazio = nenhum.', 1, N''),
        ('FIN_TRANSF_ENTRE_EMPRESAS', N'AVISO', 'TEXTO',
         N'Transferência entre contas de empresas diferentes do grupo: AVISO (pede confirmação), BLOQUEIO (não deixa) ou NAO (sem aviso).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('BANCO_SALDO_INICIAL_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Contas bancárias: grupo de e-mail avisado quando alguém corrige o saldo inicial de uma conta (valor ou data). Vazio = não avisa.', 1, N''),
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', N'S', 'SN',
         N'Baixa de várias parcelas de uma vez: S = uma saída (ou entrada) no banco para cada parcela, como o banco mostra no extrato, para conciliar cada uma; N = um movimento só pelo total.', 1, N''),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', N'CHEQUE', 'TEXTO',
         N'Baixa de várias parcelas: formas que continuam com um movimento só pelo total (ex.: um cheque que paga várias parcelas), separadas por vírgula.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
        ('FIN_RECIBO_RESSALVA', N'Este recibo quita somente as parcelas e os valores listados acima.', 'TEXTO',
         N'Recibo de recebimento: ressalva impressa no fim do recibo. Pela lei, o recibo da última parcela faz presumir pagas as anteriores; a ressalva evita essa dúvida. Vazio = sem ressalva. Vale para os recibos novos; a 2ª via repete o texto do dia da emissão.', 1, N''),
        ('FIN_RECIBO_CHEQUE_TEXTO', N'Pagamento em cheque: este recibo só vale depois da compensação do cheque.', 'TEXTO',
         N'Recibo de recebimento: aviso impresso enquanto o cheque recebido não foi compensado. Vazio = sem aviso.', 1, N''),
        ('FIN_RECIBO_ASSINANTE', N'', 'TEXTO',
         N'Recibo de recebimento: nome de quem assina, impresso abaixo da linha de assinatura junto com a empresa. Vazio = só o nome da empresa.', 1, N''),
        ('FIN_RECIBO_EMAIL_ASSUNTO', N'Recibo do pagamento de {DATA} - {EMPRESA}', 'TEXTO',
         N'Recibo por e-mail: assunto que já vem na janela (dá para mudar em cada envio). Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VALOR} e {DATA}.', 1, N''),
        ('FIN_RECIBO_EMAIL_TEXTO', N'Prezado(a) {CLIENTE},||Confirmamos o recebimento do seu pagamento de {VALOR} em {DATA}. O recibo segue em anexo.||Atenciosamente,|{EMPRESA}', 'TEXTO',
         N'Recibo por e-mail: mensagem ao cliente que já vem na janela (dá para mudar em cada envio). A barra | muda de linha. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VALOR} e {DATA}.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_DIAS', N'10', 'INTEIRO',
         N'Conciliação, baixar pela linha do extrato: contas em aberto com vencimento até estes dias antes ou depois da data da linha.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', N'N', 'SN',
         N'Conciliação, baixar pela linha do extrato: S = mostrar só as contas com o saldo igual ao valor da linha; N = também as outras (para juntar várias).', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO', N'S', 'SN',
         N'Conciliação, baixa automática: S = ao importar o OFX, o sistema separa as linhas que têm uma única conta em aberto com o mesmo valor, da mesma empresa e com vencimento próximo, para baixar com um clique (sempre com prévia); N = não separa.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', N'5', 'INTEIRO',
         N'Conciliação, baixa automática: diferença máxima de dias entre a data da linha do extrato e o vencimento da conta em aberto.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', N'R', 'TEXTO',
         N'Conciliação, baixa automática: tipos de conta que entram, separados por vírgula (R = a receber; P = a pagar).', 1, N''),
        ('BANCO_CONCILIA_SOMA_MAX', N'15', 'INTEIRO',
         N'Conciliação, linha que soma vários recebimentos (ex.: vários boletos num crédito só): até quantos recebimentos do dia o sistema procura a combinação que dá o valor da linha (no máximo 20). 0 = não sugere. Só sugere quando a combinação é única; quem confirma é a pessoa.', 1, N''),
        ('BANCO_OFX_PREFERE_CORRENTE', N'S', 'SN',
         N'Importação do OFX: S = quando mais de uma conta tem o número do arquivo (aplicação com o mesmo número da corrente), usar a que tem "Concilia pelo extrato" e, entre elas, a conta corrente; N = pedir para escolher a conta.', 1, N''),
        ('BANCO_OFX_TAMANHO_MAX_KB', N'5120', 'INTEIRO',
         N'Conciliação: tamanho máximo de cada arquivo OFX importado, em KB.', 1, N''),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', N'3', 'INTEIRO',
         N'Conciliação: diferença máxima de dias entre a data do extrato e a do movimento do sistema para formar um par (mesmo valor).', 1, N''),
        ('BANCO_CONCILIA_AUTOMATICA', N'S', 'SN',
         N'Conciliação: conciliar sozinho na importação quando houver um único par possível (N = tudo vira sugestão para o usuário confirmar).', 1, N''),
        ('BANCO_CONCILIA_ATRASO_DIAS', N'7', 'INTEIRO',
         N'Conciliação: dias com movimento sem conciliar até a conta aparecer como "conciliação atrasada" na tela de saldos. 0 = não avisa.', 1, N''),
        ('BANCO_LIQUIDACAO_TEXTOS', N'LIQ.COBRANCA,RECEB. COB', 'TEXTO',
         N'Conciliação: trechos do histórico do extrato (separados por vírgula) que indicam liquidação de cobrança (crédito agrupado das parcelas). Ao lançar uma linha assim, o sistema avisa para usar "Procurar outros movimentos" e não duplicar a receita.', 1, N''),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', N'N', 'SN',
         N'Conciliação: S = as regras de classificação marcadas "lançar sozinho" criam o lançamento já baixado e conciliado na importação (só quando não há aviso). N = as regras só sugerem.', 1, N''),
        ('FIN_VENC_NAO_UTIL_PAGAR', N'PROXIMO', 'TEXTO',
         N'Contas a pagar: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_VENC_NAO_UTIL_RECEBER', N'PROXIMO', 'TEXTO',
         N'Contas a receber: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_OCORRENCIA_AUTO_ATIVA', N'N', 'SN',
         N'Ocorrências mensais: S = a rotina diária "Ocorrências mensais: gerar" lança sozinha as ocorrências marcadas "geração automática". Nasce N: ligue na virada do Access, para não lançar em dobro.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', N'5', 'INTEIRO',
         N'Ocorrências mensais: quantos dias antes da virada do mês a geração automática já lança o(s) mês(es) seguinte(s).', 1, N''),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', N'1', 'INTEIRO',
         N'Ocorrências mensais: quantos meses à frente a geração automática lança (1 = só o mês seguinte; máximo 12). Os meses mais distantes aparecem na agenda como previsão.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Ocorrências mensais: grupo de e-mail que recebe o resumo da geração automática e o alerta das ocorrências recusadas (Sistema › E-mails › Grupos de e-mail).', 1, N''),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', N'1', 'INTEIRO',
         N'Reajuste das parcelas de venda: o índice de um mês reajusta as parcelas que vencem a partir de quantos meses depois (1 = o INCC-M de novembro vale para os vencimentos a partir de dezembro; 2 = a partir de janeiro).', 1, N''),
        ('FIN_REAJUSTE_VENCIDAS', N'S', 'SN',
         N'Reajuste das parcelas de venda: S = reajusta também as parcelas vencidas e não pagas (como o Access fazia); N = vencida fica com o valor do mês do vencimento (contrato, cláusula 7ª).', 1, N''),
        ('FIN_REAJUSTE_CASAS_FATOR', N'8', 'INTEIRO',
         N'Reajuste das parcelas de venda: casas decimais do fator (número-índice do mês ÷ número-índice da data-base). O valor da parcela fica sempre com 2 casas.', 1, N''),
        ('FIN_REAJUSTE_TIPO_PARCELA', N'ARRUMADO', 'TEXTO',
         N'Planilha das parcelas: ACCESS = tipo de parcela como veio do Access; ARRUMADO = nome padrão (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva) com o número.', 1, N'ACCESS;ARRUMADO'),
        ('FIN_LIVRO_MODO', N'INTEGRADOS', 'TEXTO',
         N'Livro caixa contábil: INTEGRADOS = como o "Extrato Movimento Contábil" do Access (só lançamentos com integração, empresa do lançamento, transferências só do lado do Caixa contábil); REAL = tudo o que passou nas contas da empresa (bate com o extrato do banco).', 1, N'INTEGRADOS;REAL'),
        ('FIN_LIVRO_CAIXA_CONTABIL', N'Caixa contábil', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): nome das contas que fazem o papel do caixa contábil (os antigos créditos e débitos soltos do Access); as transferências entram só do lado dessas contas.', 1, N''),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = só lançamentos de centros de custo marcados como contábeis (como as obras "Contábil" do Access); N = todos os centros.', 1, N''),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = os lançamentos "só contábil" pagos também entram (como no Access); N = só os de integração completa.', 1, N''),
        ('FIN_LIVRO_MIGRADO_ATE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): até esta data (AAAA-MM-DD) o livro mostra as linhas trazidas do Access na migração, iguais ao Access; depois dela, as do SisCMJ. Preenchido pela migração. Vazio = não há período migrado.', 2, N''),
        ('FIN_LIVRO_MAX_DIAS', N'400', 'INTEIRO',
         N'Livro caixa contábil: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_LIVRO_ENTREGA_GRUPO', N'CONTABILIDADE', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail da contabilidade (Sistema › E-mails › Grupos de e-mail); quem já vem como destinatário no envio do livro pelo sistema.', 1, N''),
        ('FIN_LIVRO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail que recebe o aviso de livro alterado depois de entregue à contabilidade.', 1, N''),
        ('FIN_LIVRO_CONFERIR_MESES', N'12', 'INTEIRO',
         N'Livro caixa contábil: quantos meses para trás a rotina diária confere se alguma entrega ficou desatualizada.', 1, N''),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', N'POR_EMPRESA', 'TEXTO',
         N'Livro caixa contábil, planilha de todas as empresas: UNICO = um arquivo .xlsx com a aba Resumo e uma aba por empresa; POR_EMPRESA = um arquivo .xlsx por empresa (no download vêm juntos num .zip; no e-mail, um anexo por empresa).', 1, N'UNICO;POR_EMPRESA'),
        ('FIN_LIVRO_PLANILHA_COLUNAS', N'DATA,HISTORICO_PADRAO,DOCUMENTO,COMPLEMENTO,PARCEIRO,DEBITO,CREDITO', 'TEXTO',
         N'Livro caixa contábil: colunas da planilha de cada empresa, na ordem, separadas por vírgula. Podem ser: DATA (data do pagamento), CONTA, HISTORICO_PADRAO (histórico), DOCUMENTO, COMPLEMENTO (texto do lançamento), PARCELA, PARCEIRO, PLANO, CODIGO_CONTABIL, CENTRO, DEBITO (saída), CREDITO (entrada), SALDO. Padrão = as do Access.', 1, N''),
        ('FIN_LIVRO_AUTO_DESDE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): a partir desta data (AAAA-MM-DD; na CMJ, o dia da virada) o sistema gera sozinho a contrapartida dos pagamentos feitos pelo banco e o suprimento de caixa dos pagamentos sem nota fiscal. Antes dela valem os lançamentos manuais da migração. Vazio = não gera.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA', N'S', 'SN',
         N'Livro caixa contábil: S = cada pagamento que entra no livro, feito por conta de banco, ganha uma entrada do mesmo valor (contrapartida: o dinheiro saiu do banco, não do caixa). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', N'Pagamento pelo banco', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de contrapartida (o sistema acrescenta a conta do banco).', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', N'S', 'SN',
         N'Livro caixa contábil: S = a contrapartida só entra quando o pagamento foi feito pela conta bancária padrão da empresa do lançamento (por outra conta, a despesa fica no livro paga pelo caixa); N = por qualquer conta de banco.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO', N'S', 'SN',
         N'Livro caixa contábil: S = pagamento sem integração contábil (sem nota fiscal) feito por conta de banco nas formas de FIN_LIVRO_SUPRIMENTO_FORMAS entra no livro como suprimento de caixa (uma linha por pagamento, com o nº do cheque). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', N'CHEQUE,CARTAO', 'TEXTO',
         N'Livro caixa contábil: formas de pagamento que viram suprimento de caixa, separadas por vírgula (CHEQUE, CARTAO = saque com cartão, DINHEIRO, PIX, TED, DOC, DEBITO, BOLETO, OUTRA).', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', N'Suprimento de caixa', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de suprimento de caixa (o sistema acrescenta a conta do banco e o nº do cheque).', 1, N''),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', N'7', 'INTEIRO',
         N'Livro caixa contábil: neste dia do mês, se o livro do mês anterior de alguma empresa que vai para a contabilidade ainda não foi registrado como entregue, sai um e-mail de aviso (grupo FIN_LIVRO_AVISO_GRUPO). 0 = não avisa.', 1, N''),
        ('FIN_CUSTO_MIGRADO_ATE', N'', 'TEXTO',
         N'Custo por empresa/obra: até esta data (AAAA-MM-DD) o relatório usa as despesas pagas trazidas do Access na migração (iguais ao "Custo empresa fornec." do Access); depois dela, as baixas do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_CUSTO_MAX_DIAS', N'3700', 'INTEIRO',
         N'Custo por empresa/obra: maior período (em dias) aceito no relatório.', 1, N''),
        ('FIN_CUSTO_PERMUTA_CONTAS', N'', 'TEXTO',
         N'Custo por empresa/obra: contas do plano que são permuta (para o "total sem permuta"), pelo código, separadas por ponto e vírgula. O código de um grupo ou subgrupo vale para todas as contas dele (ex.: 00 = grupo Permutas). Conta de grupo de receita = receita de permuta; as demais = despesa de permuta. Preenchido pela migração quando vazio.', 1, N''),
        ('FIN_NF_MIGRADO_ATE', N'', 'TEXTO',
         N'Notas fiscais recebidas: até esta data (AAAA-MM-DD, pela data do movimento) a relação usa as notas trazidas do Access na migração (iguais ao relatório "Notas Fiscais Periodo" do Access); depois dela, os lançamentos a pagar do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_APLIC_PLANO_RENDIMENTO', N'20.4.01', 'TEXTO',
         N'Aplicações financeiras: código da conta do plano do rendimento (receita) lançado em cada resgate.', 1, N''),
        ('FIN_APLIC_PLANO_IRRF', N'14.1.11', 'TEXTO',
         N'Aplicações financeiras: código da conta do plano do IR retido pelo banco no resgate ("IRRF sobre aplicações financeiras").', 1, N''),
        ('FIN_APLIC_INTEGRACAO', N'NENHUMA', 'TEXTO',
         N'Aplicações financeiras: integração contábil do rendimento e do IR lançados no resgate (NENHUMA = controle só para o imposto, fora do livro caixa).', 1, N'COMPLETA;SO_CONTABIL;NENHUMA'),
        ('FIN_RECEITAS_INTEGRACOES', N'COMPLETA,SO_CONTABIL', 'TEXTO',
         N'Receitas recebidas (relatório do mês para o contador): integrações dos lançamentos a receber que entram, separadas por vírgula (COMPLETA, SO_CONTABIL, NENHUMA).', 1, N''),
        ('FIN_ARQ_MORTO_MAX_EXPORTAR', N'20000', 'INTEIRO',
         N'Arquivo morto: maior quantidade de linhas que sai numa planilha (até 100000). Acima disso a tela pede para usar os filtros.', 1, N''),
        ('FIN_ARQ_MORTO_MAX_RETORNAR', N'50', 'INTEIRO',
         N'Arquivo morto: quantas linhas podem voltar ao movimento de uma vez pelo botão "Retornar ao movimento" (de 1 a 1000).', 1, N''),
        ('FIN_NF_MAX_DIAS', N'400', 'INTEIRO',
         N'Notas fiscais recebidas: maior período (em dias) aceito na relação.', 1, N''),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', N'S', 'SN',
         N'Contas a pagar e a receber e movimentação do parceiro: S = os lançamentos "só contábil" (registro só para a contabilidade, que não é conta do cliente nem do fornecedor) ficam fora da lista e dos totais; aparecem pelo filtro "Só contábil". Continuam no livro caixa contábil.', 1, N'')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

-- v2.8 (P02g, decisão do Celso 12/12/2026): o índice de novembro reajusta a partir de dezembro.
-- Troca só o valor antigo de fábrica (2); se a CMJ já escolheu outro, fica.
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_REAJUSTE_MESES_APOS_INDICE' AND VALOR = N'2';
-- v2.9 (P02g M2b, aprovado pelo Celso 12/12/2026): o livro do Access inclui os "só contábil" pagos.
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_LIVRO_INCLUI_SO_CONTABIL' AND VALOR = N'N';

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do número único dos parâmetros (P50)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do número de cada parâmetro (1, 2, 3...), pedido
                P50 do Celso, para facilitar a comunicação ("mude o parâmetro
                nº 37"). Mesma ideia do código curto das telas (P34).
                Regras:
                  - o número é FIXO, igual em todas as instalações: nunca muda
                    nem é reaproveitado. Parâmetro que sair do sistema: a linha
                    dele continua aqui, com o comentário "aposentado";
                  - numeração única, independente do módulo; os 188 primeiros
                    foram dados na ordem do módulo e do nome;
                  - parâmetro NOVO recebe o próximo número livre, no FIM da
                    lista, no mesmo pacote que cria o parâmetro (o teste P50
                    mostra qual é o próximo);
                  - a carga só preenche o que está vazio e PARA com erro se o
                    banco tiver outro número, se houver número repetido ou se
                    algum parâmetro ficar sem número.
                Não mexe em DT_ALTERACAO nem em USUARIO_ALTERACAO: a tela
                mostra ali quem mudou o VALOR.
                No MASTER, vai depois de todas as cargas de parâmetros
                (montar_master, ESPECIAL 9.85).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50): números 1 a 188.
    v1.1 (21/12/2026) - AM-a: 189 (FIN_ARQ_MORTO_MAX_EXPORTAR).
    v1.2 (21/12/2026) - AM-c1: 190 (FIN_ARQ_MORTO_MAX_RETORNAR).
    v1.3 (22/12/2026) - P37 e P38: 191 a 193.
    v1.4 (22/12/2026) - P29a (recibo): 194 a 196.
    v1.5 (22/12/2026) - P29d (recibo por e-mail): 197 e 198.
    v1.6 (22/12/2026) - B2b (boleto): 199 (COBR_BOLETO_AVISO_GOLPE).
    v1.7 (22/12/2026) - B2c (boleto): 200 (COBR_BOLETO_PDF_MAX).
    v1.8 (23/12/2026) - B3c (boleto): 201 (COBR_REMESSA_HORA_LIMITE).
    v1.9 (23/12/2026) - B4d2a (boleto, conciliação): 202 (BANCO_CONCILIA_SOMA_MAX).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Numero;
SELECT v.CHAVE, v.NUMERO
INTO #Numero
FROM (VALUES
        -- Cadastros
        (CAST('CENTRO_ENCERRADO_BLOQUEIA' AS VARCHAR(60)), CAST(1 AS INT)),
        ('CEP_CACHE_DIAS', 2),
        ('CEP_CONSULTA_ATIVA', 3),
        ('CEP_URL_PRINCIPAL', 4),
        ('CEP_URL_RESERVA', 5),
        ('CIDADE_PADRAO', 6),
        ('CNPJ_CONSULTA_ATIVA', 7),
        ('CNPJ_URL', 8),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', 9),
        ('COBRANCA_APTO_EXIGE_EMAIL', 10),
        ('COBRANCA_APTO_EXIGE_ENDERECO', 11),
        ('COBRANCA_APTO_EXIGE_TELEFONE', 12),
        ('CONSULTA_TEMPO_LIMITE_SEG', 13),
        ('PARCEIRO_ROTULO', 14),
        ('PARCEIRO_ROTULO_PLURAL', 15),
        ('SELETOR_LIMITE', 16),
        -- Financeiro e bancos
        ('AGENDA_ATUALIZAR_MIN', 17),
        ('AGENDA_PERIODO_MAX_DIAS', 18),
        ('BANCO_CONCILIA_ATRASO_DIAS', 19),
        ('BANCO_CONCILIA_AUTOMATICA', 20),
        ('BANCO_CONCILIA_BAIXA_AUTO', 21),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', 22),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', 23),
        ('BANCO_CONCILIA_BAIXA_DIAS', 24),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', 25),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', 26),
        ('BANCO_EXTRATO_MAX_DIAS', 27),
        ('BANCO_LIQUIDACAO_TEXTOS', 28),
        ('BANCO_OFX_PREFERE_CORRENTE', 29),
        ('BANCO_OFX_TAMANHO_MAX_KB', 30),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', 31),
        ('BANCO_SALDO_INICIAL_AVISO_GRUPO', 32),
        ('FIN_APLIC_INTEGRACAO', 33),
        ('FIN_APLIC_PLANO_IRRF', 34),
        ('FIN_APLIC_PLANO_RENDIMENTO', 35),
        ('FIN_BAIXA_CALCULA_PAGAR', 36),
        ('FIN_BAIXA_CARENCIA_DIAS', 37),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', 38),
        ('FIN_BAIXA_DIAS_FUTURO', 39),
        ('FIN_BAIXA_FORMA_PADRAO', 40),
        ('FIN_BAIXA_JUROS_MES_PERC', 41),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', 42),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', 43),
        ('FIN_BAIXA_MULTA_PERC', 44),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', 45),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', 46),
        ('FIN_COMPETENCIA_MESES', 47),
        ('FIN_CUSTO_MAX_DIAS', 48),
        ('FIN_CUSTO_MIGRADO_ATE', 49),
        ('FIN_CUSTO_PERMUTA_CONTAS', 50),
        ('FIN_DATA_AVISO_DIAS', 51),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', 52),
        ('FIN_DUPLIC_VALOR_DIAS', 53),
        ('FIN_EMISSAO_DIAS_FUTURO', 54),
        ('FIN_LISTA_DIAS_A_VENCER', 55),
        ('FIN_LISTA_OCULTA_CANCELADAS', 56),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', 57),
        ('FIN_LISTA_POR_PAGINA', 58),
        ('FIN_LISTA_SITUACAO_INICIAL', 59),
        ('FIN_LISTA_VISAO_INICIAL', 60),
        ('FIN_LIVRO_AUTO_DESDE', 61),
        ('FIN_LIVRO_AVISO_GRUPO', 62),
        ('FIN_LIVRO_CAIXA_CONTABIL', 63),
        ('FIN_LIVRO_CONFERIR_MESES', 64),
        ('FIN_LIVRO_CONTRAPARTIDA', 65),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', 66),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', 67),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', 68),
        ('FIN_LIVRO_ENTREGA_GRUPO', 69),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', 70),
        ('FIN_LIVRO_MAX_DIAS', 71),
        ('FIN_LIVRO_MIGRADO_ATE', 72),
        ('FIN_LIVRO_MODO', 73),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', 74),
        ('FIN_LIVRO_PLANILHA_COLUNAS', 75),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', 76),
        ('FIN_LIVRO_SUPRIMENTO', 77),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', 78),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', 79),
        ('FIN_NF_MAX_DIAS', 80),
        ('FIN_NF_MIGRADO_ATE', 81),
        ('FIN_OCORRENCIA_AUTO_ATIVA', 82),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', 83),
        ('FIN_OCORRENCIA_AUTO_GRUPO', 84),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', 85),
        ('FIN_PEND_A_PARTIR_DE', 86),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', 87),
        ('FIN_PEND_RECEBER_NAO_APTO', 88),
        ('FIN_PEND_SEM_CENTRO', 89),
        ('FIN_PEND_SEM_DOCUMENTO', 90),
        ('FIN_PEND_SEM_PLANO', 91),
        ('FIN_PEND_VENCIDA_DIAS', 92),
        ('FIN_REAJUSTE_CASAS_FATOR', 93),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', 94),
        ('FIN_REAJUSTE_TIPO_PARCELA', 95),
        ('FIN_REAJUSTE_VENCIDAS', 96),
        ('FIN_RECEITAS_INTEGRACOES', 97),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', 98),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', 99),
        ('FIN_REGRA_DUPLIC_VALOR', 100),
        ('FIN_REGRA_TIPO_CONTA', 101),
        ('FIN_REGRA_TIPO_PARCEIRO', 102),
        ('FIN_REGRA_VALOR_FORA_PADRAO', 103),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', 104),
        ('FIN_TRANSF_ENTRE_EMPRESAS', 105),
        ('FIN_TRAVA_DATAS_ATIVA', 106),
        ('FIN_VALOR_FORA_PADRAO_MESES', 107),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', 108),
        ('FIN_VALOR_FORA_PADRAO_VEZES', 109),
        ('FIN_VENC_NAO_UTIL_PAGAR', 110),
        ('FIN_VENC_NAO_UTIL_RECEBER', 111),
        ('FIN_VENCIMENTO_ANOS_FUTURO', 112),
        ('INICIO_ANOS_PADRAO', 113),
        ('INICIO_INCLUI_PROJECAO_PADRAO', 114),
        ('INICIO_INCLUI_REALIZADO_PADRAO', 115),
        ('INICIO_PERIODO_PADRAO', 116),
        ('INICIO_SALDO_ACUMULADO_PADRAO', 117),
        ('INICIO_VISAO_PADRAO', 118),
        -- Sistema
        ('AMBIENTE', 119),
        ('AMBIENTE_TESTE_DICAS', 120),
        ('AMBIENTE_TESTE_EMAILS', 121),
        ('ANEXO_PASTA_RAIZ', 122),
        ('ANEXO_TAMANHO_MAX_MB', 123),
        ('ATUALIZACAO_PASTA', 124),
        ('BACKUP_DIAS_ALERTA_TESTE', 125),
        ('BACKUP_DIAS_MANTER', 126),
        ('BACKUP_HORAS_ALERTA_COMPLETO', 127),
        ('BACKUP_HORAS_ALERTA_LOG', 128),
        ('BACKUP_NUVEM_LOGS', 129),
        ('BACKUP_NUVEM_MANTER', 130),
        ('BACKUP_NUVEM_SUBPASTA', 131),
        ('BACKUP_PASTA', 132),
        ('BACKUP_PASTA_EXTERNA', 133),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', 134),
        ('CALENDARIO_ANO_INICIAL', 135),
        ('CALENDARIO_ANOS_FRENTE', 136),
        ('CALENDARIO_AVISO_ANOS', 137),
        ('CALENDARIO_AVISO_GRUPO', 138),
        ('CALENDARIO_SABADO_EMPRESA', 139),
        ('EMAIL_ADMIN_ALERTA', 140),
        ('EMAIL_COR_ALERTA', 141),
        ('EMAIL_COR_SUCESSO', 142),
        ('EMAIL_DOMINIO_INTERNO', 143),
        ('EMAIL_LOCAL_LIBERADOS', 144),
        ('EMAIL_LOGO_ENDERECO', 145),
        ('EMAIL_LOGO_MODO', 146),
        ('EMAIL_LOGO_NOME_ARQUIVO', 147),
        ('EMAIL_MINUTOS_PRESO', 148),
        ('EMAIL_RODAPE_CNPJ', 149),
        ('EMAIL_TENTATIVAS_MAX', 150),
        ('EMAIL_TESTE', 151),
        ('EMPRESA_COR_PRINCIPAL', 152),
        ('EMPRESA_COR_SECUNDARIA', 153),
        ('EMPRESA_LOGO', 154),
        ('EMPRESA_LOGO_EMAIL', 155),
        ('EMPRESA_LOGO_HORIZONTAL', 156),
        ('EMPRESA_LOGO_SIMBOLO', 157),
        ('ENTER_PROXIMO_CAMPO_PADRAO', 158),
        ('FILTRO_SALVO_MAX', 159),
        ('FONTE_TAMANHO_PADRAO', 160),
        ('IDENTIDADE_PASTA', 161),
        ('LIXEIRA_ATIVA', 162),
        ('LIXEIRA_AVISO_DIAS', 163),
        ('LIXEIRA_AVISO_GRUPO', 164),
        ('LIXEIRA_DIAS_GUARDA', 165),
        ('LIXEIRA_LIMPEZA_ATIVA', 166),
        ('LOG_PASSO_DIAS_RETENCAO', 167),
        ('LOGIN_COMPUTADOR_MINUTOS', 168),
        ('LOGIN_COMPUTADOR_TENTATIVAS', 169),
        ('MODULOS_AVISO_TELAS_NOVAS', 170),
        ('MODULOS_MOTIVO_OBRIGATORIO', 171),
        ('NOVIDADES_AVISO_ATIVO', 172),
        ('NOVIDADES_VERSOES_MAX', 173),
        ('SAIDA_EMAIL_CONTA', 174),
        ('SAIDA_EMAIL_MAX_DESTINATARIOS', 175),
        ('SAIDA_PDF_MAX_LINHAS', 176),
        ('SAUDE_DIARIA_GRUPO', 177),
        ('SAUDE_DIARIA_SEM_NOVIDADE', 178),
        ('SENHA_PBKDF2_ITERACOES', 179),
        ('SENHA_PROVISORIA_HORAS', 180),
        ('SENHA_PROVISORIA_PADRAO', 181),
        ('SENHA_TAMANHO_MINIMO', 182),
        ('SENHA_TENTATIVAS_BLOQUEIO', 183),
        ('SESSAO_MINUTOS_INATIVIDADE', 184),
        ('SISTEMA_NOME', 185),
        ('TEMA_PADRAO', 186),
        ('VERSAO_AVISO_EMAIL_ATIVO', 187),
        ('VERSAO_AVISO_GRUPO', 188),
        -- Incluídos depois da P50 (na ordem em que nasceram)
        ('FIN_ARQ_MORTO_MAX_EXPORTAR', 189),
        ('FIN_ARQ_MORTO_MAX_RETORNAR', 190),
        ('FIN_PEND_SEM_NF_DIAS', 191),
        ('FIN_DOCS_VALIDADE_DIAS', 192),
        ('FIN_DOCS_AVISO_GRUPO', 193),
        ('FIN_RECIBO_RESSALVA', 194),
        ('FIN_RECIBO_CHEQUE_TEXTO', 195),
        ('FIN_RECIBO_ASSINANTE', 196),
        ('FIN_RECIBO_EMAIL_ASSUNTO', 197),
        ('FIN_RECIBO_EMAIL_TEXTO', 198),
        ('COBR_BOLETO_AVISO_GOLPE', 199),
        ('COBR_BOLETO_PDF_MAX', 200),
        ('COBR_REMESSA_HORA_LIMITE', 201),
        ('BANCO_CONCILIA_SOMA_MAX', 202)
     ) v (CHAVE, NUMERO);

DECLARE @Erro NVARCHAR(2000) = N'';

-- 1. A própria lista: nem chave nem número repetido.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), n.CHAVE + ' = ' + CONVERT(VARCHAR(10), n.NUMERO)), N', '), N'')
FROM #Numero n
WHERE n.NUMERO <= 0
   OR EXISTS (SELECT 1 FROM #Numero d WHERE d.NUMERO = n.NUMERO AND d.CHAVE <> n.CHAVE)
   OR (SELECT COUNT(*) FROM #Numero d WHERE d.CHAVE = n.CHAVE) > 1;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número ou parâmetro repetido na carga: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 2. Número já dado é fixo.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), p.CHAVE + ' (' + CONVERT(VARCHAR(10), p.NUMERO) + ' no banco, ' + CONVERT(VARCHAR(10), n.NUMERO) + ' na carga)'), N', '), N'')
FROM #Numero n
INNER JOIN SIS.Parametro p ON p.CHAVE = n.CHAVE
WHERE p.NUMERO <> 0 AND p.NUMERO <> n.NUMERO;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número já dado é fixo e não pode mudar: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 3. Preenche só o que está vazio.
UPDATE p
   SET p.NUMERO = n.NUMERO
FROM SIS.Parametro p
INNER JOIN #Numero n ON n.CHAVE = p.CHAVE
WHERE p.NUMERO = 0;

DROP TABLE IF EXISTS #Numero;

-- 4. Ninguém sem número.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), p.CHAVE), N', '), N'')
FROM SIS.Parametro p
WHERE p.NUMERO = 0;
IF @Erro <> N''
BEGIN
    SET @Erro = N'Carga_SIS_Parametro_Numero: parâmetro sem número (incluir no fim da carga): ' + @Erro;
    THROW 50001, @Erro, 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros que cada tela usa (P50b-2a)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do quadro "Parâmetros que esta tela usa" da ajuda
                (SIS.Tela_Parametro). Uma linha por tela ou ficha: o código
                curto e as chaves dos parâmetros, separadas por espaço.
                Regras:
                  - tela, ficha ou parâmetro novo: acrescentar AQUI, no mesmo
                    pacote. O teste das telas acusa a chave que está num campo
                    (data-parametro) e falta no quadro da tela;
                  - entram também os parâmetros sem campo próprio e os das
                    rotinas ligadas à tela (ex.: aviso do livro caixa);
                  - o número não é escrito aqui: vem de SIS.Parametro.NUMERO;
                  - a carga deixa a tabela igual à lista (inclui o que falta e
                    tira o que saiu) e PARA com erro se houver código de tela
                    ou parâmetro que não existe.
                No MASTER, vai depois das cargas do código das telas e do
                número dos parâmetros (montar_master, ESPECIAL 9.87).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).
    v1.1 (21/12/2026) - AM-a: FIN-0010 (Arquivo morto).
    v1.2 (21/12/2026) - AM-b: FIN-0010 com os parâmetros do menu Saídas.
    v1.3 (21/12/2026) - AM-c1: FIN-0010 com FIN_ARQ_MORTO_MAX_RETORNAR.
    v1.4 (22/12/2026) - B2b: COB-0001 (Boletos).
    v1.5 (22/12/2026) - B2c: COB-0001 com COBR_BOLETO_PDF_MAX.
    v1.6 (23/12/2026) - B3c: COB-0001 com COBR_REMESSA_HORA_LIMITE.
    v1.7 (23/12/2026) - B4d2a: BCO-0007 com BANCO_CONCILIA_SOMA_MAX.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Uso;
SELECT DISTINCT v.CODIGO_CURTO, CAST(LTRIM(RTRIM(s.value)) AS VARCHAR(60)) AS CHAVE
INTO #Uso
FROM (VALUES
        -- Cadastros
        (CAST('CAD-0001' AS VARCHAR(10)), CAST('SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS' AS VARCHAR(MAX))),   -- Empresas
        ('CAD-0002', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da empresa
        ('CAD-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE PARCEIRO_ROTULO_PLURAL SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Parceiros
        ('CAD-0004', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE CONSULTA_TEMPO_LIMITE_SEG PARCEIRO_ROTULO SELETOR_LIMITE '
            + 'FIN_LISTA_OCULTA_SO_CONTABIL ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ficha do parceiro
        ('CAD-0006', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Centros de custo
        ('CAD-0007', 'CENTRO_ENCERRADO_BLOQUEIA SELETOR_LIMITE ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do centro de custo
        ('CAD-0008', 'FIN_PEND_SEM_NF_DIAS LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Plano de contas
        ('CAD-0009', 'CALENDARIO_ANO_INICIAL CALENDARIO_ANOS_FRENTE CALENDARIO_AVISO_ANOS CALENDARIO_AVISO_GRUPO '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Feriados
        ('CAD-0010', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Índices
        -- Cobrança
        ('COB-0001', 'COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_PDF_MAX COBR_REMESSA_HORA_LIMITE FIN_LISTA_POR_PAGINA'),   -- Boletos
        -- Financeiro
        ('FIN-0001', 'AGENDA_ATUALIZAR_MIN AGENDA_PERIODO_MAX_DIAS FIN_DOCS_AVISO_GRUPO FIN_DOCS_VALIDADE_DIAS FIN_PEND_SEM_NF_DIAS FIN_LISTA_POR_PAGINA INICIO_ANOS_PADRAO '
            + 'INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Agenda (tela inicial)
        ('FIN-0002', 'SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DIAS_FUTURO '
            + 'FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a pagar
        ('FIN-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
        ('FIN-0008', 'FIN_LIVRO_AUTO_DESDE FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CAIXA_CONTABIL FIN_LIVRO_CONFERIR_MESES '
            + 'FIN_LIVRO_CONTRAPARTIDA FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO FIN_LIVRO_CONTRAPARTIDA_TEXTO '
            + 'FIN_LIVRO_ENTREGA_DIA_LIMITE FIN_LIVRO_ENTREGA_GRUPO FIN_LIVRO_INCLUI_SO_CONTABIL FIN_LIVRO_MAX_DIAS '
            + 'FIN_LIVRO_MIGRADO_ATE FIN_LIVRO_MODO FIN_LIVRO_PLANILHA_ARQUIVO FIN_LIVRO_PLANILHA_COLUNAS '
            + 'FIN_LIVRO_SO_CENTRO_CONTABIL FIN_LIVRO_SUPRIMENTO FIN_LIVRO_SUPRIMENTO_FORMAS FIN_LIVRO_SUPRIMENTO_TEXTO'),   -- Livro caixa contábil
        ('FIN-0009', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tipos de pendência
        ('FIN-0010', 'FIN_ARQ_MORTO_MAX_EXPORTAR FIN_ARQ_MORTO_MAX_RETORNAR FIN_LISTA_POR_PAGINA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Arquivo morto
        ('FIN-0011', 'FIN_CUSTO_MAX_DIAS FIN_CUSTO_MIGRADO_ATE FIN_CUSTO_PERMUTA_CONTAS SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Custo por empresa/obra
        ('FIN-0012', 'FIN_NF_MAX_DIAS FIN_NF_MIGRADO_ATE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Notas fiscais recebidas
        ('FIN-0013', 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CASAS_FATOR '
            + 'FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Valor atualizado
        ('FIN-0014', 'FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Receitas recebidas
        ('FIN-0015', 'SELETOR_LIMITE FIN_APLIC_INTEGRACAO FIN_APLIC_PLANO_IRRF FIN_APLIC_PLANO_RENDIMENTO SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Aplicações financeiras
        -- Bancos
        ('BCO-0001', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas bancárias
        ('BCO-0002', 'SELETOR_LIMITE BANCO_SALDO_INICIAL_AVISO_GRUPO ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da conta
        ('BCO-0003', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Bancos
        ('BCO-0004', 'SELETOR_LIMITE FIN_BAIXA_DIAS_FUTURO FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_LISTA_POR_PAGINA '
            + 'FIN_TRANSF_ENTRE_EMPRESAS FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Transferências
        ('BCO-0005', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_EXTRATO_MAX_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS '
            + 'FIN_CAIXA_FECHAMENTO_TIPOS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Extrato e saldos
        ('BCO-0006', 'BANCO_CONCILIA_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_TIPOS '
            + 'FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Fechamento de caixa
        ('BCO-0007', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_CONCILIA_AUTOMATICA BANCO_CONCILIA_BAIXA_AUTO '
            + 'BANCO_CONCILIA_BAIXA_AUTO_DIAS BANCO_CONCILIA_BAIXA_AUTO_TIPOS BANCO_CONCILIA_BAIXA_DIAS '
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_CONCILIA_SOMA_MAX BANCO_EXTRATO_MAX_DIAS '
            + 'BANCO_LIQUIDACAO_TEXTOS BANCO_OFX_PREFERE_CORRENTE BANCO_OFX_TAMANHO_MAX_KB BANCO_REGRA_LANCAR_AUTOMATICO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conciliação
        -- Sistema
        ('SIS-0004', 'MODULOS_AVISO_TELAS_NOVAS MODULOS_MOTIVO_OBRIGATORIO'),   -- Módulos e telas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0014', 'EMAIL_RODAPE_CNPJ EMPRESA_COR_PRINCIPAL EMPRESA_LOGO_EMAIL SISTEMA_NOME'),   -- Comunicados
        ('SIS-0018', 'LIXEIRA_ATIVA LIXEIRA_AVISO_DIAS LIXEIRA_AVISO_GRUPO LIXEIRA_DIAS_GUARDA LIXEIRA_LIMPEZA_ATIVA'),   -- Lixeira
        ('SIS-0019', 'NOVIDADES_AVISO_ATIVO NOVIDADES_VERSOES_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS VERSAO_AVISO_EMAIL_ATIVO VERSAO_AVISO_GRUPO'),   -- Versões
        ('SIS-0020', 'BACKUP_DIAS_ALERTA_TESTE BACKUP_DIAS_MANTER BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG '
            + 'BACKUP_NUVEM_LOGS BACKUP_NUVEM_MANTER BACKUP_NUVEM_SUBPASTA BACKUP_PASTA BACKUP_PASTA_EXTERNA '
            + 'BACKUP_RESTAURACAO_MOTIVO_MINIMO EMAIL_ADMIN_ALERTA'),   -- Backups
        ('SIS-0022', 'INICIO_ANOS_PADRAO INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO ENTER_PROXIMO_CAMPO_PADRAO FONTE_TAMANHO_PADRAO '
            + 'TEMA_PADRAO')    -- Minhas preferências
     ) v (CODIGO_CURTO, CHAVES)
CROSS APPLY STRING_SPLIT(v.CHAVES, ' ') s
WHERE LTRIM(RTRIM(s.value)) <> '';

DECLARE @Erro NVARCHAR(2000) = N'';

SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), x.NOME), N', '), N'')
FROM (SELECT DISTINCT u.CODIGO_CURTO AS NOME FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO_CURTO = u.CODIGO_CURTO)
        AND NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CODIGO_CURTO = u.CODIGO_CURTO)
      UNION
      SELECT DISTINCT u.CHAVE FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = u.CHAVE)) x;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Uso;
    SET @Erro = N'Carga_SIS_Tela_Parametro: tela ou parâmetro que não existe: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

BEGIN TRANSACTION;

DELETE t
FROM SIS.Tela_Parametro t
INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO
WHERE NOT EXISTS (SELECT 1 FROM #Uso u WHERE u.CODIGO_CURTO = t.CODIGO_CURTO AND u.CHAVE = p.CHAVE);

INSERT INTO SIS.Tela_Parametro (CODIGO_CURTO, ID_PARAMETRO, USUARIO_CRIACAO)
SELECT u.CODIGO_CURTO, p.ID_PARAMETRO, N'carga P50b'
FROM #Uso u
INNER JOIN SIS.Parametro p ON p.CHAVE = u.CHAVE
WHERE NOT EXISTS (SELECT 1 FROM SIS.Tela_Parametro t WHERE t.CODIGO_CURTO = u.CODIGO_CURTO AND t.ID_PARAMETRO = p.ID_PARAMETRO);

COMMIT TRANSACTION;

DROP TABLE IF EXISTS #Uso;
GO

PRINT N'Pacote b4d2a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
