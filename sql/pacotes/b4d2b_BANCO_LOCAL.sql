/*******************************************************************************
  Pacote      : B4d2b - conciliacao: linha que soma varios recebimentos conta como sugestao na importacao e na automatica, e fica fora do lancamento automatico pelas regras (BANCO_Conciliacao_Auto_Aplicar v1.1, BANCO_Conciliacao_Regras_Aplicar v1.3); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b4d2a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/B4d2b_Homologacao_Contagem_Regras.sql, B4d2a, 04i1, 04i2, 04i4, R05b, R06, R09, R24, BA e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Auto_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Auto_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Motor da conciliação automática (etapa 04i2a). INTERNA:
                chamada por BANCO_Conciliacao_Automatica e por
                BANCO_Extrato_Importar, sempre DENTRO da transação de quem
                chama (não abre nem desfaz transação; erro sobe para quem
                chama). DENY para a API (SIS.rl_sistemacmj_api).
                Concilia sozinho só o PAR ÚNICO DOS DOIS LADOS: a linha do
                extrato tem um só candidato e esse movimento só serve para
                essa linha (BANCO.fn_BANCO_Conciliacao_Candidatos, tolerância
                do parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA). O resto fica
                como sugestão para a pessoa decidir.
                @IdExtratoArquivo: só as linhas desse arquivo (o movimento
                continua sendo comparado com todas as linhas pendentes da
                conta, para não tirar o par de outra linha).
                @Gravar = 0: só conta (prévia).
                Conciliar = movimento CONCILIADO 1 + ID_EXTRATO_LINHA; linha
                CONCILIADA com MOTIVO, DT_SITUACAO e USUARIO_SITUACAO.
                Não confere permissão nem o parâmetro BANCO_CONCILIA_AUTOMATICA
                (quem chama confere).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2a).
    v1.1 (23/12/2026) - B4d2b (boleto): a linha que é a soma de vários recebimentos
                        (fn_BANCO_Conciliacao_Conjuntos) conta em @QtdSugestoes, não
                        em @QtdSemPar, como na tela. O que concilia sozinho não mudou.

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Auto_Aplicar]
    @IdConta            INT,
    @IdExtratoArquivo   BIGINT          = NULL,
    @Usuario            NVARCHAR(100)   = NULL,
    @Gravar             BIT             = 1,
    @QtdConciliadas     INT             = 0 OUTPUT,
    @QtdSugestoes       INT             = 0 OUTPUT,
    @QtdSemPar          INT             = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Tolerancia INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Agora      DATETIME2(0) = SYSDATETIME();

    IF @Tolerancia < 0 SET @Tolerancia = 0;
    SET @Usuario = ISNULL(NULLIF(@Usuario, N''), N'sistema');

    CREATE TABLE #CA_Lin  (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #CA_Cand (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL,
                        PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
    CREATE TABLE #CA_Par  (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY, ID_MOVIMENTO BIGINT NOT NULL UNIQUE, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL);
    CREATE TABLE #CA_Feito (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL UNIQUE);

    -- linhas que esta chamada trata
    INSERT INTO #CA_Lin (ID_EXTRATO_LINHA)
    SELECT l.ID_EXTRATO_LINHA
    FROM BANCO.Extrato_Linha l
    WHERE l.ID_CONTA = @IdConta
      AND l.SITUACAO = 'PENDENTE'
      AND (@IdExtratoArquivo IS NULL OR l.ID_EXTRATO_ARQUIVO = @IdExtratoArquivo);

    -- todos os pares possíveis da conta
    INSERT INTO #CA_Cand (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
    SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
    FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;

    -- par único dos dois lados, só nas linhas tratadas
    INSERT INTO #CA_Par (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
    SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
    FROM #CA_Cand c
    INNER JOIN #CA_Lin l ON l.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA
    WHERE NOT EXISTS (SELECT 1 FROM #CA_Cand x WHERE x.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA AND x.ID_MOVIMENTO <> c.ID_MOVIMENTO)
      AND NOT EXISTS (SELECT 1 FROM #CA_Cand y WHERE y.ID_MOVIMENTO = c.ID_MOVIMENTO AND y.ID_EXTRATO_LINHA <> c.ID_EXTRATO_LINHA);

    IF @Gravar = 1 AND EXISTS (SELECT 1 FROM #CA_Par)
    BEGIN
        -- movimento: só se continua livre (outra pessoa pode ter conciliado agora)
        UPDATE m
        SET m.CONCILIADO = 1,
            m.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA,
            m.DT_ALTERACAO = @Agora,
            m.USUARIO_ALTERACAO = @Usuario
        OUTPUT inserted.ID_MOVIMENTO, inserted.ID_EXTRATO_LINHA INTO #CA_Feito (ID_MOVIMENTO, ID_EXTRATO_LINHA)
        FROM BANCO.Movimento m WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN #CA_Par p ON p.ID_MOVIMENTO = m.ID_MOVIMENTO
        INNER JOIN BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) ON l.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA
        WHERE m.CONCILIADO = 0
          AND m.SITUACAO = 'ATIVO'
          AND l.SITUACAO = 'PENDENTE';

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Conciliada automaticamente (valor igual'
                       + CASE WHEN p.DIAS = 0 THEN N', mesma data' ELSE N', ' + CONVERT(NVARCHAR(5), p.DIAS) + N' dia(s) de diferença' END
                       + CASE WHEN p.DOC_IGUAL = 1 THEN N', mesmo documento' ELSE N'' END + N').',
            l.DT_SITUACAO = @Agora,
            l.USUARIO_SITUACAO = @Usuario,
            l.DT_ALTERACAO = @Agora,
            l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        INNER JOIN #CA_Feito f ON f.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        INNER JOIN #CA_Par p ON p.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA;

        SET @QtdConciliadas = (SELECT COUNT(*) FROM #CA_Feito);
    END
    ELSE
        SET @QtdConciliadas = (SELECT COUNT(*) FROM #CA_Par);

    -- linha que é a soma de vários recebimentos também tem sugestão (B4d2b)
    DECLARE @De DATE, @Ate DATE;
    SELECT @De = MIN(l.DT_LANCAMENTO), @Ate = MAX(l.DT_LANCAMENTO)
    FROM BANCO.Extrato_Linha l INNER JOIN #CA_Lin x ON x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA;
    CREATE TABLE #CA_Conj (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);
    IF @De IS NOT NULL
        INSERT INTO #CA_Conj (ID_EXTRATO_LINHA)
        SELECT DISTINCT j.ID_EXTRATO_LINHA FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@IdConta, @De, @Ate, @Tolerancia) j;

    -- o que sobrou nas linhas tratadas
    SET @QtdSugestoes = (SELECT COUNT(*) FROM #CA_Lin l
                         WHERE (EXISTS (SELECT 1 FROM #CA_Cand c WHERE c.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)
                                OR EXISTS (SELECT 1 FROM #CA_Conj j WHERE j.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA))
                           AND NOT EXISTS (SELECT 1 FROM #CA_Par p WHERE p.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA));
    SET @QtdSemPar    = (SELECT COUNT(*) FROM #CA_Lin l
                         WHERE NOT EXISTS (SELECT 1 FROM #CA_Cand c WHERE c.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)
                           AND NOT EXISTS (SELECT 1 FROM #CA_Conj j WHERE j.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA));

    DROP TABLE IF EXISTS #CA_Lin; DROP TABLE IF EXISTS #CA_Cand; DROP TABLE IF EXISTS #CA_Par; DROP TABLE IF EXISTS #CA_Feito; DROP TABLE IF EXISTS #CA_Conj;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Regras_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Lança de uma vez as linhas pendentes do extrato que têm regra
                de classificação (etapa 04i4b, aprovado em 02/12/2026), cada
                uma pela BANCO_Conciliacao_Lancar (mesmas regras do lançamento
                e da baixa; cada linha é tudo-ou-nada: as outras seguem).
                Dois usos:
                  - "Lançar as selecionadas" (@Linhas = IDs separados por
                    vírgula; NULL = todas as pendentes da conta com regra);
                  - lançamento automático depois da importação
                    (@SoAutomaticas = 1): só com o parâmetro
                    BANCO_REGRA_LANCAR_AUTOMATICO = S e só regras marcadas
                    "lançar sozinho"; ficam de fora as linhas com par possível
                    no sistema (também vários recebimentos que somam a linha)
                    e as que parecem liquidação de cobrança.
                Linha com aviso ou motivo a confirmar não é lançada em lote
                (fica PENDENTE para lançar uma a uma, com a confirmação).
                @SomenteConferir = 1: prévia de cada linha, nada gravado.
                Laço por linha (exceção à regra 6: cada linha passa por todas
                as regras do FIN; volume pequeno, dezenas por mês).
                Quem chama de dentro de outra rotina ou de um teste usa
                @SemResultado = 1 e as saídas (a Lancar usa INSERT ... EXEC).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD (linhas com regra),
                QTD_OK (lançadas, ou prontas na prévia), QTD_PENDENTES,
                QTD_RECUSADAS, LINHAS (JSON: idLinha, data, valor, historico,
                idRegra, regra, resultado OK/PENDENTE/RECUSADA, mensagem,
                idLancamento).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (19/12/2026) - R09 (M8b): linha com regra do tipo transferência vai
                        pela BANCO_Conciliacao_Transferir (a outra conta é a
                        da regra; soma um uso na regra ao gravar).
    v1.3 (23/12/2026) - B4d2b (boleto): o lançamento automático deixa de fora a
                        linha que é a soma de vários recebimentos
                        (fn_BANCO_Conciliacao_Conjuntos), para não duplicar a receita.
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
    @IdUsuario         INT,
    @IdConta           INT,
    @Linhas            NVARCHAR(MAX)  = NULL,
    @SoAutomaticas     BIT            = 0,
    @SomenteConferir   BIT            = 1,
    @SemResultado      BIT            = 0,
    @QtdSaida          INT            = NULL OUTPUT,
    @QtdOkSaida        INT            = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Regras_Aplicar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Ordem       INT = 0;
    DECLARE @IdLinha     BIGINT;
    DECLARE @Suc BIT, @Pen BIT, @Msg NVARCHAR(400), @IdLanc BIGINT, @IdRg INT, @ContaTransf INT, @IdTr BIGINT;
    DECLARE @Qtd INT = 0, @QtdOk INT = 0, @QtdPen INT = 0, @QtdRec INT = 0;

    DECLARE @De DATE, @Ate DATE;
    DECLARE @Conj TABLE (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);

    DROP TABLE IF EXISTS #RaLinha;
    CREATE TABLE #RaLinha (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL, ID_REGRA INT NOT NULL,
                           RESULTADO VARCHAR(10) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), ID_LANCAMENTO BIGINT NULL);

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta)
            SET @Mensagem = N'Conta não encontrada.';
        IF @Mensagem = N'' AND @SoAutomaticas = 1 AND ISNULL(SIS.fn_SIS_Parametro('BANCO_REGRA_LANCAR_AUTOMATICO'), N'N') <> N'S'
        BEGIN
            SET @Sucesso = 1;
            SET @Mensagem = N'Lançamento automático pelas regras desligado (parâmetro BANCO_REGRA_LANCAR_AUTOMATICO).';
        END;
        IF @Mensagem <> N''
            GOTO Fim;

        IF @SoAutomaticas = 1
        BEGIN
            SELECT @De = MIN(l.DT_LANCAMENTO), @Ate = MAX(l.DT_LANCAMENTO) FROM BANCO.Extrato_Linha l WHERE l.ID_CONTA = @IdConta AND l.SITUACAO = 'PENDENTE';
            IF @De IS NOT NULL
                INSERT INTO @Conj (ID_EXTRATO_LINHA)
                SELECT DISTINCT j.ID_EXTRATO_LINHA FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@IdConta, @De, @Ate, @Tolerancia) j;
        END;

        INSERT INTO #RaLinha (ID_EXTRATO_LINHA, ID_REGRA)
        SELECT l.ID_EXTRATO_LINHA, g.ID_REGRA
        FROM BANCO.Extrato_Linha l
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) g
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        WHERE l.ID_CONTA = @IdConta AND l.SITUACAO = 'PENDENTE'
          AND (c.DT_SALDO_INICIAL IS NULL OR l.DT_LANCAMENTO >= c.DT_SALDO_INICIAL)
          AND (@Linhas IS NULL OR l.ID_EXTRATO_LINHA IN (SELECT TRY_CONVERT(BIGINT, LTRIM(RTRIM(x.value))) FROM STRING_SPLIT(@Linhas, N',') x))
          AND (@SoAutomaticas = 0
               OR (g.LANCAR_AUTOMATICO = 1 AND s.LIQUIDACAO = 0
                   AND NOT EXISTS (SELECT 1 FROM @Conj j WHERE j.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)
                   AND NOT EXISTS (SELECT 1 FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) k WHERE k.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
        ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA;
        SET @Qtd = @@ROWCOUNT;

        SET @EtapaAtual = CASE WHEN @SomenteConferir = 1 THEN 'Prévia' ELSE 'Lançamento' END;
        WHILE 1 = 1
        BEGIN
            SELECT TOP 1 @Ordem = r.ORDEM, @IdLinha = r.ID_EXTRATO_LINHA, @IdRg = r.ID_REGRA FROM #RaLinha r WHERE r.ORDEM > @Ordem ORDER BY r.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;
            SELECT @Suc = NULL, @Pen = NULL, @Msg = NULL, @IdLanc = NULL, @IdTr = NULL;
            SET @ContaTransf = (SELECT g.ID_CONTA_TRANSFERENCIA FROM BANCO.Regra_Classificacao g WHERE g.ID_REGRA = @IdRg);
            IF @ContaTransf IS NOT NULL
            BEGIN
                EXEC BANCO.BANCO_Conciliacao_Transferir @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @IdOutraConta = @ContaTransf,
                     @SomenteConferir = @SomenteConferir, @SemResultado = 1,
                     @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdTransferenciaSaida = @IdTr OUTPUT;
                IF @SomenteConferir = 0 AND ISNULL(@Suc, 0) = 1 AND ISNULL(@Pen, 0) = 0
                    UPDATE BANCO.Regra_Classificacao SET QTD_USOS = QTD_USOS + 1, DT_ULTIMO_USO = SYSDATETIME() WHERE ID_REGRA = @IdRg;
            END
            ELSE
            EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @LembrarRegra = 1,
                 @SomenteConferir = @SomenteConferir, @SemResultado = 1,
                 @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdLancamentoSaida = @IdLanc OUTPUT;
            UPDATE #RaLinha
               SET RESULTADO = CASE WHEN ISNULL(@Pen, 0) = 1 THEN 'PENDENTE' WHEN ISNULL(@Suc, 0) = 1 THEN 'OK' ELSE 'RECUSADA' END,
                   MENSAGEM = ISNULL(@Msg, N''), ID_LANCAMENTO = @IdLanc
            WHERE ORDEM = @Ordem;
        END;

        SELECT @QtdOk = SUM(CASE WHEN RESULTADO = 'OK' THEN 1 ELSE 0 END), @QtdPen = SUM(CASE WHEN RESULTADO = 'PENDENTE' THEN 1 ELSE 0 END),
               @QtdRec = SUM(CASE WHEN RESULTADO = 'RECUSADA' THEN 1 ELSE 0 END)
        FROM #RaLinha;
        SELECT @QtdOk = ISNULL(@QtdOk, 0), @QtdPen = ISNULL(@QtdPen, 0), @QtdRec = ISNULL(@QtdRec, 0);

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @Qtd = 0 THEN N'Nenhuma linha pendente com regra para lançar.'
                             WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) prontas para lançar.'
                             ELSE CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) lançadas e conciliadas.' END
                        + CASE WHEN @QtdPen > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdPen) + N' pedem confirmação: lance uma a uma.' ELSE N'' END
                        + CASE WHEN @QtdRec > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdRec) + N' recusadas (veja o motivo).' ELSE N'' END;

Fim:
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, @QtdOk AS QTD_OK, @QtdPen AS QTD_PENDENTES,
               @QtdRec AS QTD_RECUSADAS,
               CAST(ISNULL((SELECT r.ID_EXTRATO_LINHA AS idLinha, CONVERT(VARCHAR(10), l.DT_LANCAMENTO, 23) AS data, l.VALOR AS valor,
                                   l.HISTORICO AS historico, r.ID_REGRA AS idRegra,
                                   CASE WHEN g.ID_CONTA_TRANSFERENCIA IS NOT NULL THEN N'Transferência · ' + ISNULL(ct.DESCRICAO, N'')
                                        ELSE ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) + N' · ', N'') + pc.DESCRICAO + N' · ' + cc.DESCRICAO END AS regra,
                                   r.RESULTADO AS resultado, r.MENSAGEM AS mensagem, r.ID_LANCAMENTO AS idLancamento
                            FROM #RaLinha r
                            INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = r.ID_EXTRATO_LINHA
                            INNER JOIN BANCO.Regra_Classificacao g ON g.ID_REGRA = r.ID_REGRA
                            LEFT  JOIN CAD.Pessoa pe ON pe.ID_PESSOA = g.ID_PESSOA
                            LEFT  JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
                            LEFT  JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
                            LEFT  JOIN BANCO.Conta ct ON ct.ID_CONTA = g.ID_CONTA_TRANSFERENCIA
                            ORDER BY r.ORDEM
                            FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS LINHAS;

        DROP TABLE IF EXISTS #RaLinha;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #RaLinha;
        END;
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar pelas regras. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD, @QtdOk AS QTD_OK, 0 AS QTD_PENDENTES, 0 AS QTD_RECUSADAS, CAST(N'[]' AS NVARCHAR(MAX)) AS LINHAS;
    END CATCH;
END;
GO

PRINT N'Pacote b4d2b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
