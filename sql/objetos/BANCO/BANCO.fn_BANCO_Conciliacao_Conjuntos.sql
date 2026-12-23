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
