/*******************************************************************************
  Pacote      : P02a - ocorrencias mensais: modelo FIN.Ocorrencia, regra de repeticao (fn_FIN_Ocorrencia_Serie e _Datas), listar, obter, previa e gravar, tela FIN_OCORRENCIA; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 05/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p01a e p01b já rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/local/P02a_Habilitar_Ocorrencias_LOCAL.sql e sql/testes/FIN/P02a_Homologacao_Ocorrencias.sql.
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
-- Arquivo: sql/objetos/FIN/FIN.Ocorrencia.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Ocorrencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Ocorrências mensais (P02; desenho aprovado pelo Celso em
                05/12/2026): o "modelo" de um lançamento que se repete (energia,
                internet, aluguel, honorários; a pagar ou a receber), com os
                campos do lançamento e a regra de repetição. A geração (P02b)
                cria os lançamentos reais (ORIGEM = RECORRENTE) num lote do mês.
                  FREQUENCIA: MENSAL, BIMESTRAL, TRIMESTRAL, SEMESTRAL, ANUAL,
                    contada a partir de COMPETENCIA_INICIO (1º dia do mês).
                  DIA_VENCIMENTO: 1 a 31 (mês mais curto = último dia do mês);
                    MESES_VENCIMENTO: o vencimento cai N meses depois da
                    competência (0 = no mesmo mês).
                  AJUSTE_DIA_UTIL: PARAMETRO (segue FIN_VENC_NAO_UTIL_*),
                    PROXIMO, ANTERIOR ou MANTER (P01).
                  Fim: COMPETENCIA_FIM e/ou QTD_VEZES (vazios = sem fim).
                  VALOR_ESTIMADO: 1 = o valor muda todo mês (energia), 0 = fixo.
                  ATUALIZA_VALOR (nasce 1, pedido do Celso): a baixa do
                    lançamento mais recente gerado atualiza o valor da
                    ocorrência e dos meses seguintes ainda em aberto que
                    ninguém alterou à mão (P02b).
                  GERACAO_AUTOMATICA: entra na geração automática (P02e).
                  SITUACAO: ATIVA, PAUSADA (até PAUSADA_ATE; vazio = até
                    reativar) ou ENCERRADA (não volta a gerar).
                  ULTIMA_COMPETENCIA e QTD_GERADAS: controle da geração (só a
                    geração grava).
                Não é apagada: encerra-se (histórico pela auditoria).

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Ocorrencia]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Ocorrencia]
    (
        ID_OCORRENCIA        INT            IDENTITY(1,1) NOT NULL,
        DESCRICAO            NVARCHAR(80)   NOT NULL,
        TIPO                 CHAR(1)        NOT NULL,
        ID_EMPRESA           INT            NOT NULL,
        ID_CENTRO_CUSTO      INT            NOT NULL,
        ID_PESSOA            INT            NOT NULL,
        ID_PLANO_CONTA       INT            NOT NULL,
        ID_HISTORICO_PADRAO  INT            NULL,
        ID_CONTA_PREVISTA    INT            NULL,
        DOCUMENTO            NVARCHAR(40)   NOT NULL CONSTRAINT DF_Ocorrencia_DOCUMENTO          DEFAULT (N''),
        HISTORICO            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Ocorrencia_HISTORICO          DEFAULT (N''),
        OBSERVACAO           NVARCHAR(2000) NOT NULL CONSTRAINT DF_Ocorrencia_OBSERVACAO         DEFAULT (N''),
        INTEGRACAO           VARCHAR(12)    NOT NULL CONSTRAINT DF_Ocorrencia_INTEGRACAO         DEFAULT ('COMPLETA'),
        VALOR                DECIMAL(18,2)  NOT NULL,
        VALOR_ESTIMADO       BIT            NOT NULL CONSTRAINT DF_Ocorrencia_VALOR_ESTIMADO     DEFAULT (0),
        FREQUENCIA           VARCHAR(10)    NOT NULL CONSTRAINT DF_Ocorrencia_FREQUENCIA         DEFAULT ('MENSAL'),
        DIA_VENCIMENTO       TINYINT        NOT NULL,
        MESES_VENCIMENTO     TINYINT        NOT NULL CONSTRAINT DF_Ocorrencia_MESES_VENCIMENTO   DEFAULT (0),
        AJUSTE_DIA_UTIL      VARCHAR(9)     NOT NULL CONSTRAINT DF_Ocorrencia_AJUSTE_DIA_UTIL    DEFAULT ('PARAMETRO'),
        COMPETENCIA_INICIO   DATE           NOT NULL,
        COMPETENCIA_FIM      DATE           NULL,
        QTD_VEZES            SMALLINT       NULL,
        ATUALIZA_VALOR       BIT            NOT NULL CONSTRAINT DF_Ocorrencia_ATUALIZA_VALOR     DEFAULT (1),
        GERACAO_AUTOMATICA   BIT            NOT NULL CONSTRAINT DF_Ocorrencia_GERACAO_AUTOMATICA DEFAULT (1),
        SITUACAO             VARCHAR(10)    NOT NULL CONSTRAINT DF_Ocorrencia_SITUACAO           DEFAULT ('ATIVA'),
        PAUSADA_ATE          DATE           NULL,
        MOTIVO_SITUACAO      NVARCHAR(400)  NOT NULL CONSTRAINT DF_Ocorrencia_MOTIVO_SITUACAO    DEFAULT (N''),
        ULTIMA_COMPETENCIA   DATE           NULL,
        QTD_GERADAS          SMALLINT       NOT NULL CONSTRAINT DF_Ocorrencia_QTD_GERADAS        DEFAULT (0),
        CODIGO_ACCESS        INT            NULL,
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Ocorrencia_DT_CRIACAO         DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Ocorrencia_USUARIO_CRIACAO    DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO         DATETIME2(0)   NULL,
        USUARIO_ALTERACAO    NVARCHAR(100)  NULL,
        CONSTRAINT PK_Ocorrencia                 PRIMARY KEY CLUSTERED (ID_OCORRENCIA),
        CONSTRAINT FK_Ocorrencia_Empresa         FOREIGN KEY (ID_EMPRESA)          REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Ocorrencia_Centro_Custo    FOREIGN KEY (ID_CENTRO_CUSTO)     REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Ocorrencia_Pessoa          FOREIGN KEY (ID_PESSOA)           REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT FK_Ocorrencia_Plano_Conta     FOREIGN KEY (ID_PLANO_CONTA)      REFERENCES [CAD].[Plano_Conta] (ID_PLANO_CONTA),
        CONSTRAINT FK_Ocorrencia_Historico       FOREIGN KEY (ID_HISTORICO_PADRAO) REFERENCES [FIN].[Historico_Padrao] (ID_HISTORICO_PADRAO),
        CONSTRAINT FK_Ocorrencia_Conta_Prevista  FOREIGN KEY (ID_CONTA_PREVISTA)   REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Ocorrencia_DESCRICAO       CHECK (LTRIM(RTRIM(DESCRICAO)) <> N''),
        CONSTRAINT CK_Ocorrencia_TIPO            CHECK (TIPO IN ('P', 'R')),
        CONSTRAINT CK_Ocorrencia_INTEGRACAO      CHECK (INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL', 'NENHUMA')),
        CONSTRAINT CK_Ocorrencia_VALOR           CHECK (VALOR > 0),
        CONSTRAINT CK_Ocorrencia_FREQUENCIA      CHECK (FREQUENCIA IN ('MENSAL', 'BIMESTRAL', 'TRIMESTRAL', 'SEMESTRAL', 'ANUAL')),
        CONSTRAINT CK_Ocorrencia_DIA_VENCIMENTO  CHECK (DIA_VENCIMENTO BETWEEN 1 AND 31),
        CONSTRAINT CK_Ocorrencia_MESES_VENC      CHECK (MESES_VENCIMENTO BETWEEN 0 AND 12),
        CONSTRAINT CK_Ocorrencia_AJUSTE          CHECK (AJUSTE_DIA_UTIL IN ('PARAMETRO', 'PROXIMO', 'ANTERIOR', 'MANTER')),
        CONSTRAINT CK_Ocorrencia_INICIO          CHECK (DAY(COMPETENCIA_INICIO) = 1),
        CONSTRAINT CK_Ocorrencia_FIM             CHECK (COMPETENCIA_FIM IS NULL OR (DAY(COMPETENCIA_FIM) = 1 AND COMPETENCIA_FIM >= COMPETENCIA_INICIO)),
        CONSTRAINT CK_Ocorrencia_QTD_VEZES       CHECK (QTD_VEZES IS NULL OR QTD_VEZES BETWEEN 1 AND 1200),
        CONSTRAINT CK_Ocorrencia_SITUACAO        CHECK (SITUACAO IN ('ATIVA', 'PAUSADA', 'ENCERRADA')),
        CONSTRAINT CK_Ocorrencia_PAUSADA_ATE     CHECK (PAUSADA_ATE IS NULL OR (DAY(PAUSADA_ATE) = 1 AND SITUACAO = 'PAUSADA')),
        CONSTRAINT CK_Ocorrencia_ULTIMA          CHECK (ULTIMA_COMPETENCIA IS NULL OR DAY(ULTIMA_COMPETENCIA) = 1)
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia]') AND i.name = N'IX_Ocorrencia_SITUACAO')
    CREATE NONCLUSTERED INDEX IX_Ocorrencia_SITUACAO ON [FIN].[Ocorrencia] (SITUACAO, TIPO) INCLUDE (ID_EMPRESA, VALOR);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia]') AND i.name = N'UQ_Ocorrencia_CODIGO_ACCESS')
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Ocorrencia_CODIGO_ACCESS ON [FIN].[Ocorrencia] (CODIGO_ACCESS) WHERE CODIGO_ACCESS IS NOT NULL;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Ocorrencia_Serie.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Ocorrencia_Serie]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : FONTE ÚNICA da regra de repetição das ocorrências mensais (P02):
                recebe a regra (sem ler tabela) e devolve as competências entre
                @De e @Ate (normalizadas para o dia 1º), pela frequência contada
                de @CompetenciaInicio, respeitando @CompetenciaFim e @QtdVezes:
                  NUMERO             = vez da série (1, 2, 3...);
                  DT_VENCIMENTO_BASE = @DiaVencimento no mês da competência +
                                       @MesesVencimento (mês curto = último dia);
                  DT_VENCIMENTO      = ajustada ao dia útil (@AjusteDiaUtil;
                                       PARAMETRO = FIN.fn_FIN_Vencimento_Ajustar).
                Usada por FIN.fn_FIN_Ocorrencia_Datas (ocorrências gravadas) e
                pela prévia da ficha ainda não gravada. Até 9.999 meses.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).

  Homologação:
    -- SELECT * FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 31, 0, 'PARAMETRO', '2026-01-01', NULL, 12, '2026-01-01', '2026-12-01');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Ocorrencia_Serie]
(
    @Tipo               CHAR(1),
    @Frequencia         VARCHAR(10),
    @DiaVencimento      TINYINT,
    @MesesVencimento    TINYINT,
    @AjusteDiaUtil      VARCHAR(9),
    @CompetenciaInicio  DATE,
    @CompetenciaFim     DATE,
    @QtdVezes           SMALLINT,
    @De                 DATE,
    @Ate                DATE
)
RETURNS TABLE
AS
RETURN
(
    WITH Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
    Num AS (SELECT a.n * 1000 + b.n * 100 + c.n * 10 + d.n AS n FROM Digito a CROSS JOIN Digito b CROSS JOIN Digito c CROSS JOIN Digito d),
    Regra AS (
        SELECT CASE @Frequencia WHEN 'BIMESTRAL' THEN 2 WHEN 'TRIMESTRAL' THEN 3 WHEN 'SEMESTRAL' THEN 6 WHEN 'ANUAL' THEN 12 ELSE 1 END AS PASSO,
               DATEADD(DAY, 1 - DAY(@CompetenciaInicio), @CompetenciaInicio)                                              AS INICIO,
               DATEADD(DAY, 1 - DAY(ISNULL(@De, @CompetenciaInicio)), ISNULL(@De, @CompetenciaInicio))                   AS DE,
               DATEADD(DAY, 1 - DAY(ISNULL(@Ate, @CompetenciaInicio)), ISNULL(@Ate, @CompetenciaInicio))                 AS ATE,
               CASE WHEN @DiaVencimento BETWEEN 1 AND 31 THEN @DiaVencimento ELSE 1 END                                   AS DIA,
               CASE WHEN @MesesVencimento BETWEEN 0 AND 12 THEN @MesesVencimento ELSE 0 END                               AS MESES,
               CASE WHEN @AjusteDiaUtil IN ('PROXIMO', 'ANTERIOR', 'MANTER') THEN @AjusteDiaUtil ELSE 'PARAMETRO' END     AS AJUSTE
    ),
    Faixa AS (
        SELECT r.*,
               CASE WHEN DATEDIFF(MONTH, r.INICIO, r.DE) > 0 THEN DATEDIFF(MONTH, r.INICIO, r.DE) ELSE 0 END AS K_INI,
               DATEDIFF(MONTH, r.INICIO, r.ATE) AS K_FIM
        FROM Regra r
        WHERE r.INICIO IS NOT NULL
    ),
    Serie AS (
        SELECT f.*, DATEADD(MONTH, f.K_INI + Num.n, f.INICIO) AS COMPETENCIA, CAST((f.K_INI + Num.n) / f.PASSO + 1 AS INT) AS NUMERO
        FROM Faixa f
        INNER JOIN Num ON Num.n <= f.K_FIM - f.K_INI
        WHERE (f.K_INI + Num.n) % f.PASSO = 0
    )
    SELECT s.COMPETENCIA,
           s.NUMERO,
           v.DT_VENCIMENTO_BASE,
           CASE s.AJUSTE WHEN 'PARAMETRO' THEN FIN.fn_FIN_Vencimento_Ajustar(v.DT_VENCIMENTO_BASE, @Tipo)
                         ELSE SIS.fn_SIS_Dia_Util_Ajustar(v.DT_VENCIMENTO_BASE, 'BANCO', s.AJUSTE) END AS DT_VENCIMENTO
    FROM Serie s
    CROSS APPLY (SELECT DATEADD(MONTH, s.MESES, s.COMPETENCIA) AS MES_VENC) m
    CROSS APPLY (SELECT DATEFROMPARTS(YEAR(m.MES_VENC), MONTH(m.MES_VENC),
                        CASE WHEN s.DIA > DAY(EOMONTH(m.MES_VENC)) THEN DAY(EOMONTH(m.MES_VENC)) ELSE s.DIA END) AS DT_VENCIMENTO_BASE) v
    WHERE s.COMPETENCIA >= s.DE
      AND (@CompetenciaFim IS NULL OR s.COMPETENCIA <= @CompetenciaFim)
      AND (@QtdVezes IS NULL OR s.NUMERO <= @QtdVezes)
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Ocorrencia_Datas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Ocorrencia_Datas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Datas das ocorrências mensais GRAVADAS (P02): para cada
                ocorrência (qualquer situação), as competências entre @De e
                @Ate pela regra dela (fonte única FIN.fn_FIN_Ocorrencia_Serie),
                com VALOR, TIPO, SITUACAO e:
                  PAUSADA = 1 se a ocorrência está pausada nessa competência;
                  GERADA  = 1 se a competência já foi gerada (até
                            ULTIMA_COMPETENCIA).
                Usada pela lista e prévia (P02a), pela geração (P02b) e pela
                projeção na agenda (P02e).

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).

  Homologação:
    -- SELECT * FROM FIN.fn_FIN_Ocorrencia_Datas('2026-12-01', '2027-12-01') ORDER BY ID_OCORRENCIA, COMPETENCIA;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Ocorrencia_Datas] (@De DATE, @Ate DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT o.ID_OCORRENCIA,
           s.COMPETENCIA,
           s.NUMERO,
           s.DT_VENCIMENTO_BASE,
           s.DT_VENCIMENTO,
           o.TIPO,
           o.VALOR,
           o.SITUACAO,
           CAST(CASE WHEN o.SITUACAO = 'PAUSADA' AND (o.PAUSADA_ATE IS NULL OR s.COMPETENCIA < o.PAUSADA_ATE) THEN 1 ELSE 0 END AS BIT) AS PAUSADA,
           CAST(CASE WHEN o.ULTIMA_COMPETENCIA IS NOT NULL AND s.COMPETENCIA <= o.ULTIMA_COMPETENCIA THEN 1 ELSE 0 END AS BIT)     AS GERADA
    FROM FIN.Ocorrencia o
    CROSS APPLY FIN.fn_FIN_Ocorrencia_Serie(o.TIPO, o.FREQUENCIA, o.DIA_VENCIMENTO, o.MESES_VENCIMENTO, o.AJUSTE_DIA_UTIL,
                                            o.COMPETENCIA_INICIO, o.COMPETENCIA_FIM, o.QTD_VEZES, @De, @Ate) s
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Lista da tela Financeiro › Ocorrências mensais (FIN_OCORRENCIA,
                P02): só os tipos que o usuário vê (VER em Contas a pagar /
                Contas a receber, como a agenda), com os nomes, a próxima
                competência ainda não gerada e o vencimento dela (fonte única
                FIN.fn_FIN_Ocorrencia_Datas). @Situacao vazia = ativas e
                pausadas; 'TODAS' inclui encerradas. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).

  Homologação:
    -- EXEC FIN.FIN_Ocorrencia_Listar @IdUsuario = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Listar]
    @IdUsuario   INT,
    @Tipo        CHAR(1)      = NULL,
    @Situacao    VARCHAR(10)  = NULL,
    @IdEmpresa   INT          = NULL,
    @Busca       NVARCHAR(60) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @VeP BIT, @VeR BIT;
    DECLARE @MesAtual DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as ocorrências mensais.', 1;

        SET @VeP      = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @VeR      = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        SET @Tipo     = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Tipo, '')))), '');
        SET @Situacao = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Busca    = NULLIF(LTRIM(RTRIM(ISNULL(@Busca, N''))), N'');

        SET @EtapaAtual = 'Consulta';
        SELECT o.ID_OCORRENCIA,
               o.DESCRICAO,
               o.TIPO,
               o.ID_EMPRESA,
               ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)               AS EMPRESA,
               o.ID_CENTRO_CUSTO,
               ISNULL(CONVERT(NVARCHAR(30), c.CODIGO) + N' - ' + c.DESCRICAO, N'') AS CENTRO_CUSTO,
               o.ID_PESSOA,
               ISNULL(p.NOME, N'')                                                 AS PARCEIRO,
               o.ID_PLANO_CONTA,
               ISNULL(CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO, N'') AS PLANO_CONTA,
               o.VALOR,
               o.VALOR_ESTIMADO,
               o.FREQUENCIA,
               o.DIA_VENCIMENTO,
               o.SITUACAO,
               o.PAUSADA_ATE,
               o.GERACAO_AUTOMATICA,
               o.ATUALIZA_VALOR,
               o.ULTIMA_COMPETENCIA,
               o.QTD_GERADAS,
               x.COMPETENCIA                                                       AS PROXIMA_COMPETENCIA,
               x.DT_VENCIMENTO                                                     AS PROXIMO_VENCIMENTO
        FROM FIN.Ocorrencia o WITH (NOLOCK)
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = o.ID_EMPRESA
        LEFT  JOIN CAD.Centro_Custo c WITH (NOLOCK) ON c.ID_CENTRO_CUSTO = o.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Pessoa p WITH (NOLOCK) ON p.ID_PESSOA = o.ID_PESSOA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = o.ID_PLANO_CONTA
        OUTER APPLY (SELECT TOP 1 d.COMPETENCIA, d.DT_VENCIMENTO
                     FROM FIN.fn_FIN_Ocorrencia_Datas(CASE WHEN o.ULTIMA_COMPETENCIA >= @MesAtual THEN DATEADD(MONTH, 1, o.ULTIMA_COMPETENCIA) ELSE @MesAtual END,
                                                      DATEADD(MONTH, 13, @MesAtual)) d
                     WHERE d.ID_OCORRENCIA = o.ID_OCORRENCIA AND d.GERADA = 0 AND d.PAUSADA = 0
                     ORDER BY d.COMPETENCIA) x
        WHERE ((o.TIPO = 'P' AND @VeP = 1) OR (o.TIPO = 'R' AND @VeR = 1))
          AND (@Tipo IS NULL OR o.TIPO = @Tipo)
          AND (   (@Situacao = '' AND o.SITUACAO IN ('ATIVA', 'PAUSADA'))
               OR @Situacao = 'TODAS'
               OR o.SITUACAO = @Situacao)
          AND (@IdEmpresa IS NULL OR o.ID_EMPRESA = @IdEmpresa)
          AND (@Busca IS NULL OR o.DESCRICAO LIKE N'%' + @Busca + N'%' OR p.NOME LIKE N'%' + @Busca + N'%' OR o.HISTORICO LIKE N'%' + @Busca + N'%')
        ORDER BY o.TIPO, o.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar as ocorrências mensais. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Ficha de uma ocorrência mensal (P02): todos os campos e os
                nomes para mostrar. Sem permissão no tipo (pagar/receber) ou
                inexistente: THROW 50001.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Obter]
    @IdUsuario      INT,
    @IdOcorrencia   INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Tipo CHAR(1) = (SELECT o.TIPO FROM FIN.Ocorrencia o WHERE o.ID_OCORRENCIA = @IdOcorrencia);

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver as ocorrências mensais.', 1;
    IF @Tipo IS NULL
        THROW 50001, N'Ocorrência mensal não encontrada.', 1;
    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver esta ocorrência mensal.', 1;

    SELECT o.ID_OCORRENCIA, o.DESCRICAO, o.TIPO, o.ID_EMPRESA,
           ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)               AS EMPRESA,
           o.ID_CENTRO_CUSTO, ISNULL(CONVERT(NVARCHAR(30), c.CODIGO) + N' - ' + c.DESCRICAO, N'') AS CENTRO_CUSTO,
           o.ID_PESSOA, ISNULL(p.NOME, N'')                                    AS PARCEIRO,
           o.ID_PLANO_CONTA, ISNULL(CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO, N'') AS PLANO_CONTA,
           o.ID_HISTORICO_PADRAO, ISNULL(h.DESCRICAO, N'')                     AS HISTORICO_PADRAO,
           o.ID_CONTA_PREVISTA, ISNULL(b.DESCRICAO, N'')                       AS CONTA_PREVISTA,
           o.DOCUMENTO, o.HISTORICO, o.OBSERVACAO, o.INTEGRACAO,
           o.VALOR, o.VALOR_ESTIMADO, o.FREQUENCIA, o.DIA_VENCIMENTO, o.MESES_VENCIMENTO, o.AJUSTE_DIA_UTIL,
           o.COMPETENCIA_INICIO, o.COMPETENCIA_FIM, o.QTD_VEZES, o.ATUALIZA_VALOR, o.GERACAO_AUTOMATICA,
           o.SITUACAO, o.PAUSADA_ATE, o.MOTIVO_SITUACAO, o.ULTIMA_COMPETENCIA, o.QTD_GERADAS, o.CODIGO_ACCESS,
           o.DT_CRIACAO, o.USUARIO_CRIACAO, o.DT_ALTERACAO, o.USUARIO_ALTERACAO
    FROM FIN.Ocorrencia o WITH (NOLOCK)
    INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = o.ID_EMPRESA
    LEFT  JOIN CAD.Centro_Custo c WITH (NOLOCK) ON c.ID_CENTRO_CUSTO = o.ID_CENTRO_CUSTO
    LEFT  JOIN CAD.Pessoa p WITH (NOLOCK) ON p.ID_PESSOA = o.ID_PESSOA
    LEFT  JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = o.ID_PLANO_CONTA
    LEFT  JOIN FIN.Historico_Padrao h WITH (NOLOCK) ON h.ID_HISTORICO_PADRAO = o.ID_HISTORICO_PADRAO
    LEFT  JOIN BANCO.Conta b WITH (NOLOCK) ON b.ID_CONTA = o.ID_CONTA_PREVISTA
    WHERE o.ID_OCORRENCIA = @IdOcorrencia;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Previa_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Previa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : "Próximos vencimentos" da ficha (P02): as próximas @Qtd
                competências da ocorrência a partir do mês atual (ou de
                COMPETENCIA_INICIO, se for depois), com o vencimento já
                ajustado ao dia útil, marcando as já geradas e as pausadas.
                Fonte única FIN.fn_FIN_Ocorrencia_Datas. Também serve para a
                ficha ainda não gravada: com @IdOcorrencia nulo, calcula pela
                regra informada (FIN.fn_FIN_Ocorrencia_Serie), sem gravar nada.
                Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Previa_Listar]
    @IdUsuario          INT,
    @IdOcorrencia       INT          = NULL,
    @Qtd                INT          = 12,
    -- Simulação (ficha ainda não gravada ou regra sendo mudada)
    @Tipo               CHAR(1)      = NULL,
    @Frequencia         VARCHAR(10)  = NULL,
    @DiaVencimento      TINYINT      = NULL,
    @MesesVencimento    TINYINT      = NULL,
    @AjusteDiaUtil      VARCHAR(9)   = NULL,
    @CompetenciaInicio  DATE         = NULL,
    @CompetenciaFim     DATE         = NULL,
    @QtdVezes           SMALLINT     = NULL,
    @Valor              DECIMAL(18,2)= NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @MesAtual DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
    DECLARE @De DATE;
    DECLARE @r TABLE (COMPETENCIA DATE, NUMERO INT, DT_VENCIMENTO_BASE DATE, DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), PAUSADA BIT, GERADA BIT);

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver as ocorrências mensais.', 1;

    SET @Qtd = CASE WHEN @Qtd BETWEEN 1 AND 120 THEN @Qtd ELSE 12 END;

    IF @IdOcorrencia IS NOT NULL
    BEGIN
        SELECT @De = CASE WHEN o.COMPETENCIA_INICIO > @MesAtual THEN o.COMPETENCIA_INICIO ELSE @MesAtual END
        FROM FIN.Ocorrencia o WHERE o.ID_OCORRENCIA = @IdOcorrencia;
        IF @De IS NULL THROW 50001, N'Ocorrência mensal não encontrada.', 1;

        SELECT TOP (@Qtd) d.COMPETENCIA, d.NUMERO, d.DT_VENCIMENTO_BASE, d.DT_VENCIMENTO, d.VALOR, d.PAUSADA, d.GERADA
        FROM FIN.fn_FIN_Ocorrencia_Datas(@De, DATEADD(MONTH, @Qtd * 12, @De)) d
        WHERE d.ID_OCORRENCIA = @IdOcorrencia
        ORDER BY d.COMPETENCIA;
        RETURN;
    END;

    -- Simulação (ficha ainda não gravada): calcula pela regra informada, sem gravar nada
    IF @Tipo NOT IN ('P', 'R') OR @CompetenciaInicio IS NULL OR @DiaVencimento NOT BETWEEN 1 AND 31
    BEGIN
        SELECT * FROM @r;
        RETURN;
    END;
    SET @CompetenciaInicio = DATEADD(DAY, 1 - DAY(@CompetenciaInicio), @CompetenciaInicio);
    SET @CompetenciaFim    = CASE WHEN @CompetenciaFim IS NULL THEN NULL ELSE DATEADD(DAY, 1 - DAY(@CompetenciaFim), @CompetenciaFim) END;
    SET @De = CASE WHEN @CompetenciaInicio > @MesAtual THEN @CompetenciaInicio ELSE @MesAtual END;

    SELECT TOP (@Qtd) s.COMPETENCIA, s.NUMERO, s.DT_VENCIMENTO_BASE, s.DT_VENCIMENTO,
           CAST(ISNULL(@Valor, 0) AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PAUSADA, CAST(0 AS BIT) AS GERADA
    FROM FIN.fn_FIN_Ocorrencia_Serie(@Tipo, @Frequencia, @DiaVencimento, @MesesVencimento, @AjusteDiaUtil,
                                     @CompetenciaInicio, @CompetenciaFim, @QtdVezes, @De, DATEADD(MONTH, @Qtd * 12, @De)) s
    ORDER BY s.COMPETENCIA;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Inclui ou altera uma ocorrência mensal (tela Financeiro ›
                Ocorrências mensais, FIN_OCORRENCIA, P02). Regras:
                  - INCLUIR/ALTERAR na tela e VER em Contas a pagar ou a
                    receber (conforme o tipo); mudar a situação pede DESATIVAR;
                  - centro de custo, parceiro e conta do plano obrigatórios e
                    ativos (a empresa vem do centro de custo, como no
                    lançamento); histórico padrão e conta prevista ativos;
                  - competências sempre no dia 1º; fim não antes do início;
                  - depois de gerada (QTD_GERADAS > 0): tipo, frequência e
                    início não mudam (encerre e crie outra), o fim não pode
                    ficar antes da última competência gerada nem a quantidade
                    de vezes abaixo das já geradas;
                  - pausar ou encerrar pede o motivo; "pausada até" só na
                    pausa;
                  - mudar o valor não mexe nos lançamentos já gerados (a
                    atualização dos meses em aberto é da geração, P02b).
                ULTIMA_COMPETENCIA e QTD_GERADAS só a geração grava.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Gravar]
    @IdUsuario           INT,
    @IdOcorrencia        INT            = NULL,
    @Descricao           NVARCHAR(80),
    @Tipo                CHAR(1),
    @IdCentroCusto       INT            = NULL,
    @IdPessoa            INT            = NULL,
    @IdPlanoConta        INT            = NULL,
    @IdHistoricoPadrao   INT            = NULL,
    @IdContaPrevista     INT            = NULL,
    @Documento           NVARCHAR(40)   = N'',
    @Historico           NVARCHAR(200)  = N'',
    @Observacao          NVARCHAR(2000) = N'',
    @Integracao          VARCHAR(12)    = 'COMPLETA',
    @Valor               DECIMAL(18,2)  = NULL,
    @ValorEstimado       BIT            = 0,
    @Frequencia          VARCHAR(10)    = 'MENSAL',
    @DiaVencimento       TINYINT        = NULL,
    @MesesVencimento     TINYINT        = 0,
    @AjusteDiaUtil       VARCHAR(9)     = 'PARAMETRO',
    @CompetenciaInicio   DATE           = NULL,
    @CompetenciaFim      DATE           = NULL,
    @QtdVezes            SMALLINT       = NULL,
    @AtualizaValor       BIT            = 1,
    @GeracaoAutomatica   BIT            = 1,
    @Situacao            VARCHAR(10)    = 'ATIVA',
    @PausadaAte          DATE           = NULL,
    @MotivoSituacao      NVARCHAR(400)  = N''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = SIS.fn_SIS_Usuario_Login(@IdUsuario);
    DECLARE @Novo       BIT           = CASE WHEN @IdOcorrencia IS NULL THEN 1 ELSE 0 END;
    DECLARE @IdEmpresa  INT;
    DECLARE @aTipo CHAR(1), @aFrequencia VARCHAR(10), @aInicio DATE, @aSituacao VARCHAR(10), @aValor DECIMAL(18,2),
            @aUltima DATE, @aGeradas SMALLINT;

    BEGIN TRY
        SET @Descricao        = LTRIM(RTRIM(ISNULL(@Descricao, N'')));
        SET @Tipo             = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Documento        = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Historico        = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Observacao       = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Integracao       = UPPER(LTRIM(RTRIM(ISNULL(@Integracao, 'COMPLETA'))));
        SET @Frequencia       = UPPER(LTRIM(RTRIM(ISNULL(@Frequencia, 'MENSAL'))));
        SET @AjusteDiaUtil    = UPPER(LTRIM(RTRIM(ISNULL(@AjusteDiaUtil, 'PARAMETRO'))));
        SET @Situacao         = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, 'ATIVA'))));
        SET @MotivoSituacao   = LTRIM(RTRIM(ISNULL(@MotivoSituacao, N'')));
        SET @MesesVencimento  = ISNULL(@MesesVencimento, 0);
        SET @ValorEstimado    = ISNULL(@ValorEstimado, 0);
        SET @AtualizaValor    = ISNULL(@AtualizaValor, 1);
        SET @GeracaoAutomatica = ISNULL(@GeracaoAutomatica, 1);
        SET @CompetenciaInicio = CASE WHEN @CompetenciaInicio IS NULL THEN NULL ELSE DATEADD(DAY, 1 - DAY(@CompetenciaInicio), @CompetenciaInicio) END;
        SET @CompetenciaFim    = CASE WHEN @CompetenciaFim IS NULL THEN NULL ELSE DATEADD(DAY, 1 - DAY(@CompetenciaFim), @CompetenciaFim) END;
        SET @PausadaAte        = CASE WHEN @Situacao <> 'PAUSADA' OR @PausadaAte IS NULL THEN NULL ELSE DATEADD(DAY, 1 - DAY(@PausadaAte), @PausadaAte) END;
        IF @QtdVezes <= 0 SET @QtdVezes = NULL;

        IF @Novo = 0
            SELECT @aTipo = o.TIPO, @aFrequencia = o.FREQUENCIA, @aInicio = o.COMPETENCIA_INICIO, @aSituacao = o.SITUACAO,
                   @aValor = o.VALOR, @aUltima = o.ULTIMA_COMPETENCIA, @aGeradas = o.QTD_GERADAS
            FROM FIN.Ocorrencia o WHERE o.ID_OCORRENCIA = @IdOcorrencia;

        -- 1) Permissão e registro
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', CASE WHEN @Novo = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para ' + CASE WHEN @Novo = 1 THEN N'incluir' ELSE N'alterar' END + N' ocorrências mensais.';
        IF @Recusa = N'' AND @Novo = 0 AND @aTipo IS NULL
            SET @Recusa = N'Ocorrência mensal não encontrada.';
        IF @Recusa = N'' AND @Tipo NOT IN ('P', 'R')
            SET @Recusa = N'Informe se a ocorrência é a pagar ou a receber.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'VER') = 0
            SET @Recusa = N'Você não tem permissão em Contas a ' + CASE @Tipo WHEN 'P' THEN N'pagar' ELSE N'receber' END + N'.';
        IF @Recusa = N'' AND @Novo = 0 AND @Situacao <> @aSituacao AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'DESATIVAR') = 0
            SET @Recusa = N'Você não tem permissão para pausar, encerrar ou reativar ocorrências mensais.';

        -- 2) Campos do lançamento
        IF @Recusa = N'' AND @Descricao = N''
            SET @Recusa = N'Informe a descrição da ocorrência (ex.: Energia do escritório).';
        IF @Recusa = N'' AND @IdCentroCusto IS NULL
            SET @Recusa = N'Escolha o centro de custo (obra ou setor).';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND c.ATIVO = 1)
            SET @Recusa = N'O centro de custo escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdPessoa IS NULL
            SET @Recusa = N'Escolha o parceiro (' + CASE @Tipo WHEN 'P' THEN N'fornecedor' ELSE N'cliente' END + N').';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND p.ATIVO = 1)
            SET @Recusa = N'O parceiro escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdPlanoConta IS NULL
            SET @Recusa = N'Escolha a conta do plano de contas.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta c WHERE c.ID_PLANO_CONTA = @IdPlanoConta AND c.ATIVO = 1)
            SET @Recusa = N'A conta do plano escolhida não existe ou está desativada.';
        IF @Recusa = N'' AND @IdHistoricoPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM FIN.Historico_Padrao h WHERE h.ID_HISTORICO_PADRAO = @IdHistoricoPadrao AND h.ATIVO = 1)
            SET @Recusa = N'O histórico padrão escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdContaPrevista IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Conta b WHERE b.ID_CONTA = @IdContaPrevista AND b.ATIVO = 1)
            SET @Recusa = N'A conta bancária prevista não existe ou está desativada.';
        IF @Recusa = N'' AND ISNULL(@Valor, 0) <= 0
            SET @Recusa = N'Informe o valor (maior que zero). Se ele muda todo mês, marque "Valor estimado".';
        IF @Recusa = N'' AND @Integracao NOT IN ('COMPLETA', 'SO_CONTABIL', 'NENHUMA')
            SET @Recusa = N'Integração inválida.';

        -- 3) Regra de repetição
        IF @Recusa = N'' AND @Frequencia NOT IN ('MENSAL', 'BIMESTRAL', 'TRIMESTRAL', 'SEMESTRAL', 'ANUAL')
            SET @Recusa = N'Escolha a frequência: mensal, bimestral, trimestral, semestral ou anual.';
        IF @Recusa = N'' AND (@DiaVencimento IS NULL OR @DiaVencimento NOT BETWEEN 1 AND 31)
            SET @Recusa = N'Informe o dia do vencimento (1 a 31; em mês mais curto vale o último dia).';
        IF @Recusa = N'' AND @MesesVencimento NOT BETWEEN 0 AND 12
            SET @Recusa = N'O vencimento pode cair de 0 a 12 meses depois da competência.';
        IF @Recusa = N'' AND @AjusteDiaUtil NOT IN ('PARAMETRO', 'PROXIMO', 'ANTERIOR', 'MANTER')
            SET @Recusa = N'Escolha o que fazer quando o vencimento cair em dia não útil.';
        IF @Recusa = N'' AND (@CompetenciaInicio IS NULL OR YEAR(@CompetenciaInicio) NOT BETWEEN 1990 AND 2099)
            SET @Recusa = N'Informe o mês da primeira competência.';
        IF @Recusa = N'' AND @CompetenciaFim IS NOT NULL AND @CompetenciaFim < @CompetenciaInicio
            SET @Recusa = N'O mês final não pode ser antes do mês inicial.';
        IF @Recusa = N'' AND @QtdVezes IS NOT NULL AND @QtdVezes > 1200
            SET @Recusa = N'No máximo 1.200 vezes.';

        -- 4) Série já gerada
        IF @Recusa = N'' AND @Novo = 0 AND @aGeradas > 0 AND (@Tipo <> @aTipo OR @Frequencia <> @aFrequencia OR @CompetenciaInicio <> @aInicio)
            SET @Recusa = N'Esta ocorrência já gerou lançamentos: o tipo, a frequência e o mês inicial não mudam. Encerre esta e crie outra.';
        IF @Recusa = N'' AND @Novo = 0 AND @aUltima IS NOT NULL AND @CompetenciaFim IS NOT NULL AND @CompetenciaFim < @aUltima
            SET @Recusa = N'O mês final não pode ficar antes do último mês já gerado (' + RIGHT(CONVERT(NVARCHAR(10), @aUltima, 103), 7) + N').';
        IF @Recusa = N'' AND @Novo = 0 AND @QtdVezes IS NOT NULL AND @QtdVezes < @aGeradas
            SET @Recusa = N'Já foram geradas ' + CAST(@aGeradas AS NVARCHAR(5)) + N' vezes: a quantidade não pode ser menor.';

        -- 5) Situação
        IF @Recusa = N'' AND @Situacao NOT IN ('ATIVA', 'PAUSADA', 'ENCERRADA')
            SET @Recusa = N'Situação inválida.';
        IF @Recusa = N'' AND @Novo = 1 AND @Situacao <> 'ATIVA'
            SET @Recusa = N'Uma ocorrência nova começa ativa.';
        IF @Recusa = N'' AND @Situacao IN ('PAUSADA', 'ENCERRADA') AND @Situacao <> ISNULL(@aSituacao, '') AND LEN(@MotivoSituacao) < 5
            SET @Recusa = N'Informe o motivo de ' + CASE @Situacao WHEN 'PAUSADA' THEN N'pausar' ELSE N'encerrar' END + N' a ocorrência (pelo menos 5 letras).';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdOcorrencia AS ID;
            RETURN;
        END;

        SELECT @IdEmpresa = c.ID_EMPRESA FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto;
        IF @Situacao = 'ATIVA' SET @MotivoSituacao = N'';

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        IF @Novo = 1
        BEGIN
            INSERT INTO FIN.Ocorrencia (DESCRICAO, TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, ID_CONTA_PREVISTA,
                                        DOCUMENTO, HISTORICO, OBSERVACAO, INTEGRACAO, VALOR, VALOR_ESTIMADO, FREQUENCIA, DIA_VENCIMENTO,
                                        MESES_VENCIMENTO, AJUSTE_DIA_UTIL, COMPETENCIA_INICIO, COMPETENCIA_FIM, QTD_VEZES, ATUALIZA_VALOR,
                                        GERACAO_AUTOMATICA, SITUACAO, PAUSADA_ATE, MOTIVO_SITUACAO, USUARIO_CRIACAO)
            VALUES (@Descricao, @Tipo, @IdEmpresa, @IdCentroCusto, @IdPessoa, @IdPlanoConta, @IdHistoricoPadrao, @IdContaPrevista,
                    ISNULL(@Documento, N''), ISNULL(@Historico, N''), ISNULL(@Observacao, N''), @Integracao, @Valor, @ValorEstimado, @Frequencia,
                    @DiaVencimento, @MesesVencimento, @AjusteDiaUtil, @CompetenciaInicio, @CompetenciaFim, @QtdVezes, @AtualizaValor,
                    @GeracaoAutomatica, @Situacao, @PausadaAte, ISNULL(@MotivoSituacao, N''), ISNULL(@Usuario, N''));
            SET @IdOcorrencia = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE FIN.Ocorrencia
               SET DESCRICAO = @Descricao, TIPO = @Tipo, ID_EMPRESA = @IdEmpresa, ID_CENTRO_CUSTO = @IdCentroCusto, ID_PESSOA = @IdPessoa,
                   ID_PLANO_CONTA = @IdPlanoConta, ID_HISTORICO_PADRAO = @IdHistoricoPadrao, ID_CONTA_PREVISTA = @IdContaPrevista,
                   DOCUMENTO = ISNULL(@Documento, N''), HISTORICO = ISNULL(@Historico, N''), OBSERVACAO = ISNULL(@Observacao, N''),
                   INTEGRACAO = @Integracao, VALOR = @Valor, VALOR_ESTIMADO = @ValorEstimado, FREQUENCIA = @Frequencia,
                   DIA_VENCIMENTO = @DiaVencimento, MESES_VENCIMENTO = @MesesVencimento, AJUSTE_DIA_UTIL = @AjusteDiaUtil,
                   COMPETENCIA_INICIO = @CompetenciaInicio, COMPETENCIA_FIM = @CompetenciaFim, QTD_VEZES = @QtdVezes,
                   ATUALIZA_VALOR = @AtualizaValor, GERACAO_AUTOMATICA = @GeracaoAutomatica, SITUACAO = @Situacao,
                   PAUSADA_ATE = @PausadaAte, MOTIVO_SITUACAO = ISNULL(@MotivoSituacao, N''),
                   DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
             WHERE ID_OCORRENCIA = @IdOcorrencia;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Ocorrência mensal gravada.'
                    + CASE WHEN @Novo = 0 AND @aGeradas > 0 AND @Valor <> @aValor
                           THEN N' O valor novo vale para os próximos meses gerados; os lançamentos já gerados não mudaram.' ELSE N'' END
                    AS NVARCHAR(400)) AS MENSAGEM,
               @IdOcorrencia AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a ocorrência mensal. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdOcorrencia AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Item] e [SIS].[Item_Acao] do módulo FIN
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Tela "Arquivo morto" (só consulta: VER e EXPORTAR, sem incluir,
                alterar ou excluir). Nasce DESABILITADA, como toda tela de módulo
                novo. As telas de lançamento, baixa e conciliação entram na fase 4.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (25/11/2026) - Etapa 04f: telas "Contas a pagar" (FIN_PAGAR) e
                        "Contas a receber" (FIN_RECEBER), mesma tela com o tipo
                        no endereço, permissões separadas; nascem desabilitadas.
    v1.2 (26/11/2026) - Etapa 04f2c (P27): tela "Tipos de pendência"
                        (FIN_PENDENCIA_TIPO, nasce desabilitada); ação PENDENCIA
                        nas telas de pagar e receber, dada (só quando nasce) a
                        quem já tinha ALTERAR; FIN.Lancamento_Pendencia nas
                        tabelas das duas telas.
    v1.3 (26/11/2026) - Etapa 04g: ações BAIXAR e ESTORNAR nas telas de
                        pagar e receber, dadas (só quando nascem) a quem já
                        tinha ALTERAR; LIBERAR_PENDENCIA e
                        DESCONTO_LIMITE nascem sem ninguém (os
                        administradores dão pela tela Perfis e permissões);
                        FIN.Baixa nas tabelas das duas telas.
    v1.4 (27/11/2026) - Etapa 04g2: telas do módulo Bancos "Transferências"
                        (BANCO_TRANSFERENCIA), "Extrato e saldos"
                        (BANCO_EXTRATO) e "Fechamento de caixa"
                        (BANCO_CAIXA), nascem desabilitadas. Ações do dia a
                        dia (ver, incluir, estornar, exportar, fechar o
                        caixa) dadas, só quando nascem, a quem já tinha
                        ALTERAR em Contas a pagar; LANCAR_RETROATIVO,
                        REABRIR e AJUSTE_CAIXA nascem sem ninguém.
    v1.5 (27/11/2026) - Etapa 04h1 (P03, P04): tela "Agenda financeira"
                        (FIN_AGENDA = a tela inicial, index.html), nasce
                        desabilitada, com VER, EXPORTAR e VER_TOTAIS. Só
                        quando nascem: VER para quem já via Contas a pagar
                        ou a receber e EXPORTAR para quem já exportava
                        numa delas (perfil e permissão individual);
                        VER_TOTAIS nasce sem ninguém (P04: dada pelos
                        administradores).
    v1.6 (30/11/2026) - Etapa 04i1: tela do módulo Bancos "Conciliação"
                        (BANCO_CONCILIACAO, banco/conciliacao.html), nasce
                        desabilitada, com VER, IMPORTAR (importar o OFX),
                        ALTERAR (conciliar, desfazer, ignorar), INCLUIR
                        (lançamento a partir da linha do extrato), EXCLUIR
                        (desfazer a importação) e EXPORTAR. Só quando
                        nascem: todas para quem já tinha ALTERAR em Contas
                        a pagar (perfil e permissão individual), como as
                        outras telas do Bancos.
    v1.7 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao entra nas
                        tabelas da tela BANCO_CONCILIACAO (histórico).
    v1.8 (05/12/2026) - P02a: tela FIN_OCORRENCIA (Ocorrências mensais, tabela
                        FIN.Ocorrencia; nasce desligada).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_ARQUIVO_MORTO', N'Arquivo morto', 'TELA', 'fin/arquivo-morto.html', 90, 0, 0, 'FIN.Arquivo_Morto'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_ARQUIVO_MORTO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_ARQUIVO_MORTO' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('FIN_ARQUIVO_MORTO', 'EXPORTAR')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, 'FIN.Lancamento,FIN.Parcela'
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40)), CAST(N'Contas a pagar' AS NVARCHAR(80)), CAST('fin/lancamentos.html?tipo=P' AS VARCHAR(200)), CAST(10 AS SMALLINT)),
             ('FIN_RECEBER', N'Contas a receber', 'fin/lancamentos.html?tipo=R', 20)) v (CODIGO, NOME, CAMINHO, ORDEM)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('CANCELAR'), ('EXCLUIR'), ('EXPORTAR'), ('DESFAZER'), ('LANCAR_RETROATIVO')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Etapa 04f2c (P27): tabelas das telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia';
GO

-- Tela Financeiro › Tipos de pendência
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_PENDENCIA_TIPO', N'Tipos de pendência', 'TELA', 'fin/pendencia-tipos.html', 80, 0, 0, 'FIN.Pendencia_Tipo'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_PENDENCIA_TIPO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('EXCLUIR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_PENDENCIA_TIPO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Ação PENDENCIA nas telas de pagar e receber: quem tinha ALTERAR recebe, só quando a ação nasce
DECLARE @NovosPendencia TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM INTO @NovosPendencia (ID_ITEM_ACAO, ID_ITEM)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) v (ITEM)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = 'PENDENCIA'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- Etapa 04g: baixa e estorno nas telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa';
GO

-- BAIXAR e ESTORNAR: quem tinha ALTERAR recebe, só quando a ação nasce na tela
DECLARE @NovosBaixa TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL, ACAO VARCHAR(20) NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM, '' INTO @NovosBaixa (ID_ITEM_ACAO, ID_ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('BAIXAR' AS VARCHAR(20))), ('ESTORNAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT DISTINCT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- LIBERAR_PENDENCIA e DESCONTO_LIMITE: nascem sem ninguém
INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('LIBERAR_PENDENCIA' AS VARCHAR(20))), ('DESCONTO_LIMITE')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- 04g2: telas do módulo Bancos
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, v.TABELAS
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST(N'Transferências' AS NVARCHAR(80)), CAST('banco/transferencias.html' AS VARCHAR(200)), CAST(30 AS SMALLINT), CAST('FIN.Transferencia,BANCO.Movimento' AS VARCHAR(400))),
             ('BANCO_EXTRATO', N'Extrato e saldos',    'banco/extrato.html', 40, 'BANCO.Movimento'),
             ('BANCO_CAIXA',   N'Fechamento de caixa', 'banco/caixa.html',   50, 'BANCO.Caixa_Fechamento')) v (CODIGO, NOME, CAMINHO, ORDEM, TABELAS)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'BANCO'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

DECLARE @NovosBanco TABLE (ID_ITEM_ACAO INT NOT NULL, ITEM VARCHAR(40) NULL, ACAO VARCHAR(20) NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL, NULL INTO @NovosBanco (ID_ITEM_ACAO, ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('BANCO_TRANSFERENCIA', 'INCLUIR'),
             ('BANCO_TRANSFERENCIA', 'ESTORNAR'), ('BANCO_TRANSFERENCIA', 'EXPORTAR'), ('BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO'),
             ('BANCO_EXTRATO', 'VER'), ('BANCO_EXTRATO', 'EXPORTAR'),
             ('BANCO_CAIXA', 'VER'), ('BANCO_CAIXA', 'INCLUIR'), ('BANCO_CAIXA', 'EXPORTAR'), ('BANCO_CAIXA', 'REABRIR'),
             ('BANCO_CAIXA', 'AJUSTE_CAIXA')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ITEM = i.CODIGO, n.ACAO = a.CODIGO
FROM @NovosBanco n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

DELETE FROM @NovosBanco WHERE ACAO IN ('LANCAR_RETROATIVO', 'REABRIR', 'AJUSTE_CAIXA');

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04h1: tela inicial = Agenda financeira (P03, P04)
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_AGENDA', N'Agenda financeira', 'TELA', 'index.html', 5, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_AGENDA');
GO

DECLARE @NovosAgenda TABLE (ID_ITEM_ACAO INT NOT NULL, ACAO VARCHAR(20) NULL);

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL INTO @NovosAgenda (ID_ITEM_ACAO, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR'), ('VER_TOTAIS')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_AGENDA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ACAO = a.CODIGO
FROM @NovosAgenda n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

-- VER e EXPORTAR: para quem já tinha a mesma ação em Contas a pagar ou a receber (só quando nascem)
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, 'C', N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO AND up.TIPO = 'C'
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO)
GROUP BY up.ID_USUARIO, n.ID_ITEM_ACAO;
GO

-- 04i1: conciliação pelo OFX
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'BANCO_CONCILIACAO', N'Conciliação', 'TELA', 'banco/conciliacao.html', 60, 0, 0,
       'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento'
FROM SIS.Modulo m
WHERE m.CODIGO = 'BANCO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'BANCO_CONCILIACAO');
GO

DECLARE @NovosConc TABLE (ID_ITEM_ACAO INT NOT NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO INTO @NovosConc (ID_ITEM_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('IMPORTAR'), ('ALTERAR'), ('INCLUIR'), ('EXCLUIR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'BANCO_CONCILIACAO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04i4b: regras de classificação na tela da conciliação
UPDATE SIS.Item
   SET TABELAS_DA_TELA = 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao'
WHERE CODIGO = 'BANCO_CONCILIACAO'
  AND TABELAS_DA_TELA <> 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao';
GO

-- P02a: Ocorrências mensais
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_OCORRENCIA', N'Ocorrências mensais', 'TELA', 'fin/ocorrencias.html', 30, 0, 0, 'FIN.Ocorrencia'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_OCORRENCIA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_OCORRENCIA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tabela_Config.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Tabela_Config] e do grupo de e-mail da lixeira
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Configuração do desfazer e da lixeira por tabela (P20,
                docs/requisitos/Lixeira_Desfazer.md). Inclui o que falta e
                acerta a parte técnica (filhas, campos, descrição) das que já
                existem; o prazo próprio (DIAS_GUARDA) é da CMJ e nunca é
                mudado por aqui.
                Grupo de e-mail LIXEIRA_AVISO (aviso do que será apagado):
                nasce com o e-mail interno do sistema; a CMJ ajusta na tela
                Grupos de e-mail.
                Idempotente.
  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04b).
    v1.1 (25/11/2026) - Etapa 04d: CAD.Pessoa_Tipo (filha da Pessoa) e CAD.Parceiro_Tipo.
    v1.2 (25/11/2026) - Etapa 04f: FIN.Lancamento (lixeira, parcelas vão junto,
                        trava própria FIN_Lancamento_Trava_Conferir: só manual,
                        sem baixa, mês fechado de conta contábil) e FIN.Parcela
                        (desfazer; inclusão de parcela não é desfeita).
                        PROC_VALIDAR entra também pela carga.
    v1.3 (26/11/2026) - Etapa 04f2c (P27): FIN.Lancamento_Pendencia (filha
                        do lançamento) e FIN.Pendencia_Tipo (lixeira).
    v1.4 (05/12/2026) - P01b: SIS.Feriado (histórico e desfazer; sem lixeira:
                        feriado se desativa).
    v1.5 (05/12/2026) - P02a: FIN.Ocorrencia (histórico e desfazer; sem
                        lixeira: a ocorrência se encerra).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaConfig;

SELECT v.TABELA, v.DESFAZER, v.LIXEIRA, v.BLOQUEADOS, v.UNICOS, v.FILHAS, v.INCLUSAO, v.EXCLUSAO, v.DESCRICAO
INTO #CargaConfig
FROM (VALUES
        (CAST(N'CAD.Pessoa' AS NVARCHAR(256)), CAST(1 AS BIT), CAST(1 AS BIT), CAST(N'' AS NVARCHAR(1000)), CAST(N'CPF_CNPJ' AS NVARCHAR(400)),
         CAST(N'CAD.Pessoa_Contato.ID_PESSOA,CAD.Pessoa_Vinculo.ID_PESSOA,CAD.Pessoa_Dado_Bancario.ID_PESSOA,CAD.Pessoa_Tipo.ID_PESSOA' AS NVARCHAR(1000)),
         CAST('LIXEIRA' AS VARCHAR(10)), CAST('RECUSAR' AS VARCHAR(10)),
         CAST(N't.NOME + CASE WHEN t.CPF_CNPJ <> '''' THEN N'' ('' + CONVERT(NVARCHAR(20), t.CPF_CNPJ) + N'')'' ELSE N'''' END' AS NVARCHAR(1000))),
        (N'CAD.Pessoa_Contato',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(20), t.TIPO) + N'': '' + t.VALOR'),
        (N'CAD.Pessoa_Tipo',          1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Tipo '' + CAST(t.ID_PARCEIRO_TIPO AS NVARCHAR(10))'),
        (N'CAD.Parceiro_Tipo',        1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Pessoa_Vinculo',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Vínculo '' + CONVERT(NVARCHAR(30), t.TIPO)'),
        (N'CAD.Pessoa_Dado_Bancario', 1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Conta '' + CONVERT(NVARCHAR(20), t.AGENCIA) + N'' / '' + CONVERT(NVARCHAR(30), t.CONTA)'),
        (N'CAD.Empresa',              1, 1, N'', N'CNPJ', N'', 'LIXEIRA', 'RECUSAR', N't.RAZAO_SOCIAL'),
        (N'CAD.Centro_Custo',         1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N'CONVERT(NVARCHAR(30), t.CODIGO) + N'' - '' + t.DESCRICAO'),
        (N'CAD.Plano_Grupo',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Subgrupo',       1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Conta',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Conta',              1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Banco',              1, 0, N'', N'', N'', 'RECUSAR', 'RECUSAR', N'CONVERT(NVARCHAR(10), t.CODIGO) + N'' - '' + t.NOME'),
        (N'SIS.Usuario',              1, 0, N'SENHA_HASH,SENHA_SALT,SENHA_ITERACOES,SENHA_ALGORITMO,DT_SENHA,TROCAR_SENHA,TENTATIVAS_ERRADAS,DT_ULTIMO_LOGIN,BLOQUEADO,DT_BLOQUEIO,INTERNO',
         N'', N'SIS.Usuario_Permissao.ID_USUARIO', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(100), t.LOGIN) + N'' - '' + t.NOME'),
        (N'SIS.Usuario_Permissao',    1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'SIS.Perfil',               1, 0, N'NIVEL_ADMIN', N'', N'SIS.Perfil_Permissao.ID_PERFIL', 'DESATIVAR', 'RECUSAR', N't.NOME'),
        (N'SIS.Perfil_Permissao',     1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'FIN.Lancamento',           1, 1, N'TIPO,ORIGEM,ID_ORIGEM,ID_LOTE,CODIGO_ACCESS,ORIGEM_ACCESS,ID_PEDIDO_COMPRA', N'', N'FIN.Parcela.ID_LANCAMENTO,FIN.Lancamento_Pendencia.ID_LANCAMENTO', 'LIXEIRA', 'RECUSAR',
         N'CASE t.TIPO WHEN ''P'' THEN N''A pagar '' ELSE N''A receber '' END + CASE WHEN t.DOCUMENTO <> N'''' THEN N''doc. '' + t.DOCUMENTO + N'' - '' ELSE N'''' END + t.HISTORICO + N'' ('' + CONVERT(NVARCHAR(30), t.VALOR_TOTAL) + N'')'''),
        (N'FIN.Parcela',              1, 0, N'VALOR_BAIXADO,SITUACAO,ID_LANCAMENTO,CODIGO_ACCESS,ID_LOTE', N'', N'', 'RECUSAR', 'RECUSAR',
         N'N''Parcela '' + CONVERT(NVARCHAR(5), t.NUMERO) + N''/'' + CONVERT(NVARCHAR(5), t.QTD_PARCELAS) + N'' venc. '' + CONVERT(NVARCHAR(10), t.DT_VENCIMENTO, 103)')
        ,(N'FIN.Lancamento_Pendencia', 1, 0, N'ID_LANCAMENTO,ORIGEM', N'', N'', 'DESATIVAR', 'RECUSAR',
         N'N''Pendência '' + CASE t.SITUACAO WHEN ''RESOLVIDA'' THEN N''resolvida'' ELSE N''aberta'' END + N'' (tipo '' + CAST(t.ID_PENDENCIA_TIPO AS NVARCHAR(10)) + N'')'''),
        (N'FIN.Pendencia_Tipo',       1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'SIS.Feriado',              1, 0, N'SISTEMA,CODIGO', N'', N'', 'DESATIVAR', 'RECUSAR', N't.DESCRICAO'),
        (N'FIN.Ocorrencia',           1, 0, N'TIPO,FREQUENCIA,COMPETENCIA_INICIO,ULTIMA_COMPETENCIA,QTD_GERADAS,CODIGO_ACCESS', N'', N'', 'RECUSAR', 'RECUSAR',
         N'CASE t.TIPO WHEN ''P'' THEN N''A pagar: '' ELSE N''A receber: '' END + t.DESCRICAO')
     ) v (TABELA, DESFAZER, LIXEIRA, BLOQUEADOS, UNICOS, FILHAS, INCLUSAO, EXCLUSAO, DESCRICAO);

INSERT INTO SIS.Tabela_Config (TABELA, PERMITE_DESFAZER, PERMITE_LIXEIRA, CAMPOS_BLOQUEADOS, CAMPOS_UNICOS, TABELAS_FILHAS, DESFAZER_INCLUSAO, DESFAZER_EXCLUSAO, DESCRICAO_SQL, USUARIO_CRIACAO)
SELECT c.TABELA, c.DESFAZER, c.LIXEIRA, c.BLOQUEADOS, c.UNICOS, c.FILHAS, c.INCLUSAO, c.EXCLUSAO, c.DESCRICAO, N'instalacao'
FROM #CargaConfig c
WHERE OBJECT_ID(c.TABELA, N'U') IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM SIS.Tabela_Config t WHERE t.TABELA = c.TABELA);

UPDATE t
   SET t.PERMITE_DESFAZER = c.DESFAZER, t.PERMITE_LIXEIRA = c.LIXEIRA, t.CAMPOS_BLOQUEADOS = c.BLOQUEADOS, t.CAMPOS_UNICOS = c.UNICOS,
       t.TABELAS_FILHAS = c.FILHAS, t.DESFAZER_INCLUSAO = c.INCLUSAO, t.DESFAZER_EXCLUSAO = c.EXCLUSAO, t.DESCRICAO_SQL = c.DESCRICAO,
       t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN #CargaConfig c ON c.TABELA = t.TABELA
WHERE t.PERMITE_DESFAZER <> c.DESFAZER OR t.PERMITE_LIXEIRA <> c.LIXEIRA OR t.CAMPOS_BLOQUEADOS <> c.BLOQUEADOS OR t.CAMPOS_UNICOS <> c.UNICOS
   OR t.TABELAS_FILHAS <> c.FILHAS OR t.DESFAZER_INCLUSAO <> c.INCLUSAO OR t.DESFAZER_EXCLUSAO <> c.EXCLUSAO OR t.DESCRICAO_SQL <> c.DESCRICAO;

UPDATE t
   SET t.PROC_VALIDAR = v.PROC_VALIDAR, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN (VALUES (CAST(N'FIN.Lancamento' AS NVARCHAR(256)), CAST(N'FIN.FIN_Lancamento_Trava_Conferir' AS NVARCHAR(256))),
                   (N'FIN.Parcela', N'FIN.FIN_Lancamento_Trava_Conferir')) v (TABELA, PROC_VALIDAR) ON v.TABELA = t.TABELA
WHERE t.PROC_VALIDAR <> v.PROC_VALIDAR;

DROP TABLE IF EXISTS #CargaConfig;
GO

INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'LIXEIRA_AVISO', N'Aviso da lixeira', N'Recebem o aviso diário do que será apagado de vez da lixeira (Sistema › Lixeira).', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'LIXEIRA_AVISO');

INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
SELECT g.ID_GRUPO_EMAIL, N'construtora.m.judice@gmail.com', N'Administração do sistema', N'instalacao'
FROM SIS.Grupo_Email g
WHERE g.CODIGO = 'LIXEIRA_AVISO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email_Destinatario d WHERE d.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do FIN e do BANCO (03c)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas de negócio da 03c. Não
                entram: Arquivo_Morto (só consulta, carga da migração) e as linhas
                do extrato (vêm do arquivo do banco). CAD.Empresa é regerada por
                causa da coluna nova PASTA_OFX.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (26/11/2026) - Etapa 04f2c (P27): FIN.Pendencia_Tipo e
                        FIN.Lancamento_Pendencia.
    v1.2 (26/11/2026) - Etapa 04g: BANCO.Caixa_Fechamento.
    v1.3 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao.
    v1.4 (05/12/2026) - P02a: FIN.Ocorrencia (o controle da geração,
                        ULTIMA_COMPETENCIA e QTD_GERADAS, fica no registro da
                        própria geração).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Empresa',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Historico_Padrao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Mes_Fechado',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Transferencia',    @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Movimento',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento',       @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Parcela',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Baixa',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Pendencia_Tipo',   @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento_Pendencia', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Caixa_Fechamento', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Regra_Classificacao', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Ocorrencia', @Criar = 1, @CamposIgnorados = N'ULTIMA_COMPETENCIA,QTD_GERADAS';
GO

PRINT N'Pacote p02a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
