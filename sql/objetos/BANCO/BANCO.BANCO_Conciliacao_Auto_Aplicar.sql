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
