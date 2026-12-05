/*******************************************************************************
  Pacote      : P01a - feriados e dias uteis: SIS.Feriado (fixos, moveis pela Pascoa, data unica; banco fecha e empresa fecha), SIS.Calendario, funcoes de dia util (ajustar, somar), vencimento em dia nao util (FIN_VENC_NAO_UTIL_*); banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 05/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes 02a a p30d já rodados (banco 3.0).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/P01a_Homologacao_Feriados.sql e 02a_Homologacao_SIS.sql.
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
-- Arquivo: sql/objetos/SIS/SIS.Feriado.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[Feriado]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Feriados e dias sem expediente (pedido P01). Cada linha diz
                COMO a data se repete:
                  FIXO   = mesmo dia e mês todo ano (DIA, MES);
                  PASCOA = dias antes/depois do domingo de Páscoa
                           (DIAS_PASCOA: Carnaval -48/-47, Sexta-feira da
                           Paixão -2, Corpus Christi +60);
                  DATA   = uma data só (DT_FERIADO), ex.: ponto facultativo.
                ABRANGENCIA: NACIONAL, ESTADUAL, MUNICIPAL ou EMPRESA (data
                que só a empresa quer, ex.: recesso). Duas marcas:
                BANCO_FECHA (conta para vencimento, calendário BANCO) e
                EMPRESA_FECHA (expediente da empresa, calendário EMPRESA).
                ANO_INICIO/ANO_FIM: anos em que vale (ex.: 20/11 nacional
                desde 2024). SISTEMA = 1: de fábrica (CODIGO fixo, não é
                excluído; pode ser desativado). Toda mudança refaz o
                SIS.Calendario (trigger tg_SIS_Feriado_Calendario).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a, desenho aprovado pelo Celso em
                        05/12/2026).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Feriado]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Feriado]
    (
        ID_FERIADO         INT            IDENTITY(1,1) NOT NULL,
        CODIGO             VARCHAR(30)    NOT NULL CONSTRAINT DF_Feriado_CODIGO          DEFAULT (''),
        DESCRICAO          NVARCHAR(80)   NOT NULL,
        TIPO               VARCHAR(6)     NOT NULL,
        DIA                TINYINT        NULL,
        MES                TINYINT        NULL,
        DIAS_PASCOA        SMALLINT       NULL,
        DT_FERIADO         DATE           NULL,
        ABRANGENCIA        VARCHAR(10)    NOT NULL CONSTRAINT DF_Feriado_ABRANGENCIA     DEFAULT ('NACIONAL'),
        UF                 CHAR(2)        NOT NULL CONSTRAINT DF_Feriado_UF              DEFAULT (''),
        MUNICIPIO          NVARCHAR(60)   NOT NULL CONSTRAINT DF_Feriado_MUNICIPIO       DEFAULT (N''),
        BANCO_FECHA        BIT            NOT NULL CONSTRAINT DF_Feriado_BANCO_FECHA     DEFAULT (1),
        EMPRESA_FECHA      BIT            NOT NULL CONSTRAINT DF_Feriado_EMPRESA_FECHA   DEFAULT (1),
        ANO_INICIO         SMALLINT       NULL,
        ANO_FIM            SMALLINT       NULL,
        OBSERVACAO         NVARCHAR(400)  NOT NULL CONSTRAINT DF_Feriado_OBSERVACAO      DEFAULT (N''),
        SISTEMA            BIT            NOT NULL CONSTRAINT DF_Feriado_SISTEMA         DEFAULT (0),
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Feriado_ATIVO           DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Feriado_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Feriado_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Feriado             PRIMARY KEY CLUSTERED (ID_FERIADO),
        CONSTRAINT CK_Feriado_DESCRICAO   CHECK (LTRIM(RTRIM(DESCRICAO)) <> N''),
        CONSTRAINT CK_Feriado_TIPO        CHECK (TIPO IN ('FIXO', 'PASCOA', 'DATA')),
        CONSTRAINT CK_Feriado_ABRANGENCIA CHECK (ABRANGENCIA IN ('NACIONAL', 'ESTADUAL', 'MUNICIPAL', 'EMPRESA')),
        CONSTRAINT CK_Feriado_ANOS        CHECK (ANO_INICIO IS NULL OR ANO_FIM IS NULL OR ANO_FIM >= ANO_INICIO),
        CONSTRAINT CK_Feriado_CAMPOS      CHECK (
               (TIPO = 'FIXO'   AND MES BETWEEN 1 AND 12 AND DIA >= 1
                                AND DIA <= CASE WHEN MES = 2 THEN 28 WHEN MES IN (4, 6, 9, 11) THEN 30 ELSE 31 END
                                AND DIAS_PASCOA IS NULL AND DT_FERIADO IS NULL)
            OR (TIPO = 'PASCOA' AND DIAS_PASCOA BETWEEN -100 AND 100 AND DIA IS NULL AND MES IS NULL AND DT_FERIADO IS NULL)
            OR (TIPO = 'DATA'   AND DT_FERIADO IS NOT NULL AND DIA IS NULL AND MES IS NULL AND DIAS_PASCOA IS NULL))
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[SIS].[Feriado]') AND i.name = N'UQ_Feriado_CODIGO')
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Feriado_CODIGO ON [SIS].[Feriado] (CODIGO) WHERE CODIGO <> '';
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.Calendario.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[Calendario]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Um dia por linha, já marcado como útil ou não (P01; tabela de
                calendário aprovada pelo Celso em 05/12/2026). Dois
                calendários:
                  BANCO   = sábado, domingo e feriados com BANCO_FECHA
                            (vencimentos, boletos);
                  EMPRESA = domingo, sábado (a menos que
                            CALENDARIO_SABADO_EMPRESA = S) e feriados com
                            EMPRESA_FECHA (expediente da empresa).
                Faixa: 1º/jan de CALENDARIO_ANO_INICIAL até 31/dez do ano
                atual + CALENDARIO_ANOS_FRENTE. Só é gravada por
                SIS.SIS_Calendario_Gerar (chamada pela trigger do
                SIS.Feriado e pela carga). Fora da faixa as funções de dia
                útil calculam na hora (mesmo resultado, mais devagar).
                DIA_SEMANA: 1 = domingo ... 7 = sábado (não depende do
                idioma nem do DATEFIRST do servidor).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Calendario]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Calendario]
    (
        DT                 DATE           NOT NULL,
        ANO                SMALLINT       NOT NULL,
        MES                TINYINT        NOT NULL,
        DIA_SEMANA         TINYINT        NOT NULL,
        FERIADO            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Calendario_FERIADO       DEFAULT (N''),
        FECHA_BANCO        BIT            NOT NULL CONSTRAINT DF_Calendario_FECHA_BANCO   DEFAULT (0),
        FECHA_EMPRESA      BIT            NOT NULL CONSTRAINT DF_Calendario_FECHA_EMPRESA DEFAULT (0),
        UTIL_BANCO         BIT            NOT NULL,
        UTIL_EMPRESA       BIT            NOT NULL,
        DT_GERACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Calendario_DT_GERACAO    DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Calendario            PRIMARY KEY CLUSTERED (DT),
        CONSTRAINT CK_Calendario_DIA_SEMANA CHECK (DIA_SEMANA BETWEEN 1 AND 7)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Pascoa.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Pascoa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Domingo de Páscoa do ano (calendário gregoriano, algoritmo de
                Meeus/Jones/Butcher). Base dos feriados móveis (P01):
                Carnaval, Sexta-feira da Paixão e Corpus Christi.
                Ano fora de 1583..9999 devolve 1º de janeiro do ano 2000
                (nunca NULL; ano assim não acontece no sistema).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT SIS.fn_SIS_Pascoa(2026);   -- 2026-04-05
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Pascoa] (@Ano SMALLINT)
RETURNS DATE
WITH SCHEMABINDING
AS
BEGIN
    IF @Ano IS NULL OR @Ano < 1583 OR @Ano > 9999
        RETURN CAST('20000101' AS DATE);

    DECLARE @a INT = @Ano % 19,
            @b INT = @Ano / 100,
            @c INT = @Ano % 100;
    DECLARE @d INT = @b / 4,
            @e INT = @b % 4,
            @f INT = (@b + 8) / 25;
    DECLARE @g INT = (@b - @f + 1) / 3;
    DECLARE @h INT = (19 * @a + @b - @d - @g + 15) % 30;
    DECLARE @i INT = @c / 4,
            @k INT = @c % 4;
    DECLARE @l INT = (32 + 2 * @e + 2 * @i - @h - @k) % 7;
    DECLARE @m INT = (@a + 11 * @h + 22 * @l) / 451;

    RETURN DATEFROMPARTS(@Ano, (@h + @l - 7 * @m + 114) / 31, ((@h + @l - 7 * @m + 114) % 31) + 1);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Feriado_Datas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Feriado_Datas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : FONTE ÚNICA das datas dos feriados (P01): para cada ano da
                faixa, a data de cada feriado ativo de SIS.Feriado (fixo,
                móvel pela Páscoa ou data única), respeitando ANO_INICIO e
                ANO_FIM. Usada pela geração do SIS.Calendario e pelas
                funções de dia útil quando a data está fora do calendário.
                Uma linha por feriado (dois feriados na mesma data = duas
                linhas). Faixa limitada a 1.000 anos.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT * FROM SIS.fn_SIS_Feriado_Datas(2026, 2026) ORDER BY DT;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Feriado_Datas] (@AnoInicio SMALLINT, @AnoFim SMALLINT)
RETURNS TABLE
AS
RETURN
(
    WITH Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
    Ano AS (
        SELECT CAST(ISNULL(@AnoInicio, 2000) + a.n * 100 + b.n * 10 + c.n AS SMALLINT) AS ANO
        FROM Digito a CROSS JOIN Digito b CROSS JOIN Digito c
        WHERE ISNULL(@AnoInicio, 2000) + a.n * 100 + b.n * 10 + c.n <= ISNULL(@AnoFim, ISNULL(@AnoInicio, 2000))
    )
    SELECT x.DT,
           y.ANO,
           f.ID_FERIADO,
           f.CODIGO,
           f.DESCRICAO,
           f.TIPO,
           f.ABRANGENCIA,
           f.BANCO_FECHA,
           f.EMPRESA_FECHA
    FROM Ano y
    INNER JOIN SIS.Feriado f
            ON f.ATIVO = 1
           AND y.ANO BETWEEN ISNULL(f.ANO_INICIO, 1583) AND ISNULL(f.ANO_FIM, 9999)
           AND (f.TIPO <> 'DATA' OR YEAR(f.DT_FERIADO) = y.ANO)
    CROSS APPLY (SELECT CASE f.TIPO
                            WHEN 'FIXO'   THEN DATEFROMPARTS(y.ANO, f.MES, f.DIA)
                            WHEN 'PASCOA' THEN DATEADD(DAY, f.DIAS_PASCOA, SIS.fn_SIS_Pascoa(y.ANO))
                            ELSE f.DT_FERIADO
                        END AS DT) x
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Dia_Util.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Dia_Util]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : 1 se a data é dia útil, 0 se não é (P01).
                @Calendario: 'BANCO' (padrão; sábado, domingo e feriados em
                que o banco fecha) ou 'EMPRESA' (expediente da empresa: domingo,
                sábado conforme CALENDARIO_SABADO_EMPRESA e feriados em que a
                empresa fecha). Lê o SIS.Calendario; data fora da faixa do
                calendário é calculada na hora pela mesma fonte
                (SIS.fn_SIS_Feriado_Datas). Data nula devolve 0.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT SIS.fn_SIS_Dia_Util('2026-12-25', 'BANCO');   -- 0 (Natal)
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Dia_Util] (@Data DATE, @Calendario VARCHAR(7))
RETURNS BIT
AS
BEGIN
    DECLARE @Util       BIT;
    DECLARE @Empresa    BIT = CASE WHEN UPPER(ISNULL(@Calendario, 'BANCO')) = 'EMPRESA' THEN 1 ELSE 0 END;
    DECLARE @DiaSemana  INT;

    IF @Data IS NULL RETURN CAST(0 AS BIT);

    SELECT @Util = CASE WHEN @Empresa = 1 THEN c.UTIL_EMPRESA ELSE c.UTIL_BANCO END
    FROM SIS.Calendario c
    WHERE c.DT = @Data;

    IF @Util IS NOT NULL RETURN @Util;

    -- Fora da faixa do calendário: calcula pela mesma regra
    SET @DiaSemana = DATEDIFF(DAY, '19000107', @Data) % 7 + 1;   -- 1 = domingo
    IF @DiaSemana = 1 RETURN CAST(0 AS BIT);
    IF @DiaSemana = 7 AND (@Empresa = 0 OR SIS.fn_SIS_Parametro_SN('CALENDARIO_SABADO_EMPRESA') = 0) RETURN CAST(0 AS BIT);

    IF EXISTS (SELECT 1
               FROM SIS.fn_SIS_Feriado_Datas(YEAR(@Data), YEAR(@Data)) f
               WHERE f.DT = @Data
                 AND ((@Empresa = 1 AND f.EMPRESA_FECHA = 1) OR (@Empresa = 0 AND f.BANCO_FECHA = 1)))
        RETURN CAST(0 AS BIT);

    RETURN CAST(1 AS BIT);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Dia_Util_Ajustar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Dia_Util_Ajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Data que cai em dia não útil vai para outro dia útil (P01).
                @Regra: 'PROXIMO' (padrão; próximo dia útil), 'ANTERIOR' (dia
                útil anterior) ou 'MANTER' (devolve a própria data). Data que
                já é útil volta igual. @Calendario: 'BANCO' ou 'EMPRESA'
                (ver SIS.fn_SIS_Dia_Util). Procura até 100 dias; data nula
                volta nula (não há data segura para pôr no lugar).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT SIS.fn_SIS_Dia_Util_Ajustar('2026-12-25', 'BANCO', 'PROXIMO');   -- 2026-12-28
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Dia_Util_Ajustar] (@Data DATE, @Calendario VARCHAR(7), @Regra VARCHAR(8))
RETURNS DATE
AS
BEGIN
    DECLARE @Resultado DATE;
    DECLARE @Empresa   BIT = CASE WHEN UPPER(ISNULL(@Calendario, 'BANCO')) = 'EMPRESA' THEN 1 ELSE 0 END;
    DECLARE @Sentido   INT = CASE WHEN UPPER(ISNULL(@Regra, 'PROXIMO')) = 'ANTERIOR' THEN -1 ELSE 1 END;

    IF @Data IS NULL OR UPPER(ISNULL(@Regra, 'PROXIMO')) = 'MANTER' RETURN @Data;
    IF SIS.fn_SIS_Dia_Util(@Data, @Calendario) = 1 RETURN @Data;

    WITH Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
    Num AS (SELECT a.n * 10 + b.n + 1 AS n FROM Digito a CROSS JOIN Digito b)
    SELECT TOP 1 @Resultado = x.DT
    FROM Num
    CROSS APPLY (SELECT DATEADD(DAY, Num.n * @Sentido, @Data) AS DT) x
    LEFT JOIN SIS.Calendario c ON c.DT = x.DT
    WHERE CASE WHEN c.DT IS NULL THEN SIS.fn_SIS_Dia_Util(x.DT, @Calendario)
               WHEN @Empresa = 1 THEN c.UTIL_EMPRESA
               ELSE c.UTIL_BANCO END = 1
    ORDER BY Num.n;

    RETURN ISNULL(@Resultado, @Data);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Dia_Util_Somar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Dia_Util_Somar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Soma (ou subtrai, com @Dias negativo) dias ÚTEIS a uma data
                (P01): @Dias = 1 devolve o próximo dia útil depois da data;
                -1, o dia útil anterior; 0, a própria data. Ex.: "boleto
                pago, crédito em 2 dias úteis". @Calendario: 'BANCO' ou
                'EMPRESA'. Limite de 3.000 dias úteis; data nula volta nula.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT SIS.fn_SIS_Dia_Util_Somar('2026-12-24', 1, 'BANCO');   -- 2026-12-28
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Dia_Util_Somar] (@Data DATE, @Dias INT, @Calendario VARCHAR(7))
RETURNS DATE
AS
BEGIN
    DECLARE @Resultado DATE;
    DECLARE @Empresa   BIT = CASE WHEN UPPER(ISNULL(@Calendario, 'BANCO')) = 'EMPRESA' THEN 1 ELSE 0 END;
    DECLARE @Qtd       INT = ABS(ISNULL(@Dias, 0));
    DECLARE @Sentido   INT = CASE WHEN ISNULL(@Dias, 0) < 0 THEN -1 ELSE 1 END;

    IF @Data IS NULL OR @Qtd = 0 RETURN @Data;
    IF @Qtd > 3000 SET @Qtd = 3000;

    WITH Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
    Num AS (
        SELECT a.n * 1000 + b.n * 100 + c.n * 10 + d.n + 1 AS n
        FROM Digito a CROSS JOIN Digito b CROSS JOIN Digito c CROSS JOIN Digito d
        WHERE a.n * 1000 + b.n * 100 + c.n * 10 + d.n + 1 <= @Qtd * 2 + 60
    ),
    Util AS (
        SELECT x.DT, ROW_NUMBER() OVER (ORDER BY Num.n) AS ORDEM
        FROM Num
        CROSS APPLY (SELECT DATEADD(DAY, Num.n * @Sentido, @Data) AS DT) x
        LEFT JOIN SIS.Calendario c ON c.DT = x.DT
        WHERE CASE WHEN c.DT IS NULL THEN SIS.fn_SIS_Dia_Util(x.DT, @Calendario)
                   WHEN @Empresa = 1 THEN c.UTIL_EMPRESA
                   ELSE c.UTIL_BANCO END = 1
    )
    SELECT @Resultado = u.DT
    FROM Util u
    WHERE u.ORDEM = @Qtd;

    RETURN ISNULL(@Resultado, @Data);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Vencimento_Ajustar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Vencimento_Ajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Vencimento que cai em dia sem expediente bancário (P01):
                aplica a regra do parâmetro FIN_VENC_NAO_UTIL_PAGAR (@Tipo
                'P') ou FIN_VENC_NAO_UTIL_RECEBER (@Tipo 'R'): PROXIMO
                (padrão aprovado pelo Celso em 05/12/2026), ANTERIOR ou
                MANTER, sempre pelo calendário BANCO. Usada pelas
                ocorrências mensais (P02), parcelas de venda e boletos.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT FIN.fn_FIN_Vencimento_Ajustar('2026-11-15', 'P');   -- 2026-11-16
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Vencimento_Ajustar] (@Data DATE, @Tipo CHAR(1))
RETURNS DATE
AS
BEGIN
    DECLARE @Regra VARCHAR(8) = UPPER(LTRIM(RTRIM(CAST(ISNULL(SIS.fn_SIS_Parametro(
                                    CASE WHEN @Tipo = 'P' THEN 'FIN_VENC_NAO_UTIL_PAGAR' ELSE 'FIN_VENC_NAO_UTIL_RECEBER' END), N'') AS VARCHAR(8)))));

    IF @Regra NOT IN ('PROXIMO', 'ANTERIOR', 'MANTER') SET @Regra = 'PROXIMO';

    RETURN SIS.fn_SIS_Dia_Util_Ajustar(@Data, 'BANCO', @Regra);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Calendario_Gerar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Calendario_Gerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Refaz o SIS.Calendario (P01): um dia por linha, de 1º/jan de
                CALENDARIO_ANO_INICIAL até 31/dez do ano atual +
                CALENDARIO_ANOS_FRENTE, com os feriados de
                SIS.fn_SIS_Feriado_Datas (fonte única). Só grava o que mudou
                (linhas já certas ficam como estão) e tira os dias fora da
                faixa. Chamada pela trigger tg_SIS_Feriado_Calendario (toda
                mudança de feriado), pela carga dos feriados e, a partir da
                P01b, pela tela e ao mudar um parâmetro CALENDARIO_*.
                Automação: em erro registra em SIS.Log_Erro e relança
                (PADRAO_SQL regra 18). Pode ser chamada dentro de outra
                transação (regra 17). Sem resultado em tela (é chamada por
                trigger); devolve @QtdAlterados.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- DECLARE @q INT; EXEC SIS.SIS_Calendario_Gerar @QtdAlterados = @q OUTPUT; SELECT @q;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Calendario_Gerar]
    @QtdAlterados INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc         NVARCHAR(128) = N'[SIS].[SIS_Calendario_Gerar]';
    DECLARE @EtapaAtual       VARCHAR(100)  = 'Faixa';
    DECLARE @TranCountEntrada INT           = @@TRANCOUNT;
    DECLARE @AnoIni           INT           = SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_ANO_INICIAL');
    DECLARE @AnosFrente       INT           = SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_ANOS_FRENTE');
    DECLARE @SabadoEmpresa    BIT           = SIS.fn_SIS_Parametro_SN('CALENDARIO_SABADO_EMPRESA');
    DECLARE @AnoFim           INT;
    DECLARE @DtIni            DATE;
    DECLARE @DtFim            DATE;
    DECLARE @Agora            DATETIME2(0)  = SYSDATETIME();

    SET @QtdAlterados = 0;
    DROP TABLE IF EXISTS #Cal;

    BEGIN TRY
        IF @AnoIni < 1900 OR @AnoIni > YEAR(@Agora) SET @AnoIni = 2000;
        IF @AnosFrente < 1 OR @AnosFrente > 100     SET @AnosFrente = 15;
        SET @AnoFim = YEAR(@Agora) + @AnosFrente;
        SET @DtIni  = DATEFROMPARTS(@AnoIni, 1, 1);
        SET @DtFim  = DATEFROMPARTS(@AnoFim, 12, 31);

        SET @EtapaAtual = 'Cálculo dos dias';
        WITH Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
        Num AS (
            SELECT a.n * 10000 + b.n * 1000 + c.n * 100 + d.n * 10 + e.n AS n
            FROM Digito a CROSS JOIN Digito b CROSS JOIN Digito c CROSS JOIN Digito d CROSS JOIN Digito e
            WHERE a.n * 10000 + b.n * 1000 + c.n * 100 + d.n * 10 + e.n <= DATEDIFF(DAY, @DtIni, @DtFim)
        ),
        Fer AS (
            SELECT f.DT,
                   STRING_AGG(CAST(f.DESCRICAO AS NVARCHAR(MAX)), N' / ') WITHIN GROUP (ORDER BY f.DESCRICAO) AS FERIADO,
                   MAX(CAST(f.BANCO_FECHA AS INT))   AS FB,
                   MAX(CAST(f.EMPRESA_FECHA AS INT)) AS FE
            FROM SIS.fn_SIS_Feriado_Datas(@AnoIni, @AnoFim) f
            GROUP BY f.DT
        )
        SELECT d.DT,
               CAST(YEAR(d.DT) AS SMALLINT)                                 AS ANO,
               CAST(MONTH(d.DT) AS TINYINT)                                 AS MES,
               w.DIA_SEMANA,
               CAST(LEFT(ISNULL(fe.FERIADO, N''), 200) AS NVARCHAR(200))    AS FERIADO,
               CAST(ISNULL(fe.FB, 0) AS BIT)                                AS FECHA_BANCO,
               CAST(ISNULL(fe.FE, 0) AS BIT)                                AS FECHA_EMPRESA,
               CAST(CASE WHEN w.DIA_SEMANA IN (1, 7) OR ISNULL(fe.FB, 0) = 1 THEN 0 ELSE 1 END AS BIT) AS UTIL_BANCO,
               CAST(CASE WHEN w.DIA_SEMANA = 1
                           OR (w.DIA_SEMANA = 7 AND @SabadoEmpresa = 0)
                           OR ISNULL(fe.FE, 0) = 1 THEN 0 ELSE 1 END AS BIT)       AS UTIL_EMPRESA
        INTO #Cal
        FROM Num
        CROSS APPLY (SELECT DATEADD(DAY, Num.n, @DtIni) AS DT) d
        CROSS APPLY (SELECT CAST(DATEDIFF(DAY, '19000107', d.DT) % 7 + 1 AS TINYINT) AS DIA_SEMANA) w
        LEFT JOIN Fer fe ON fe.DT = d.DT;

        SET @EtapaAtual = 'Gravação';
        IF @TranCountEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION CalendarioGerar;

            DELETE c
            FROM SIS.Calendario c
            WHERE c.DT < @DtIni OR c.DT > @DtFim;
            SET @QtdAlterados += @@ROWCOUNT;

            UPDATE c
               SET c.ANO           = n.ANO,
                   c.MES           = n.MES,
                   c.DIA_SEMANA    = n.DIA_SEMANA,
                   c.FERIADO       = n.FERIADO,
                   c.FECHA_BANCO   = n.FECHA_BANCO,
                   c.FECHA_EMPRESA = n.FECHA_EMPRESA,
                   c.UTIL_BANCO    = n.UTIL_BANCO,
                   c.UTIL_EMPRESA  = n.UTIL_EMPRESA,
                   c.DT_GERACAO    = @Agora
            FROM SIS.Calendario c
            INNER JOIN #Cal n ON n.DT = c.DT
            WHERE c.FERIADO COLLATE Latin1_General_BIN2 <> n.FERIADO COLLATE Latin1_General_BIN2
               OR c.FECHA_BANCO <> n.FECHA_BANCO OR c.FECHA_EMPRESA <> n.FECHA_EMPRESA
               OR c.UTIL_BANCO <> n.UTIL_BANCO OR c.UTIL_EMPRESA <> n.UTIL_EMPRESA
               OR c.DIA_SEMANA <> n.DIA_SEMANA;
            SET @QtdAlterados += @@ROWCOUNT;

            INSERT INTO SIS.Calendario (DT, ANO, MES, DIA_SEMANA, FERIADO, FECHA_BANCO, FECHA_EMPRESA, UTIL_BANCO, UTIL_EMPRESA, DT_GERACAO)
            SELECT n.DT, n.ANO, n.MES, n.DIA_SEMANA, n.FERIADO, n.FECHA_BANCO, n.FECHA_EMPRESA, n.UTIL_BANCO, n.UTIL_EMPRESA, @Agora
            FROM #Cal n
            WHERE NOT EXISTS (SELECT 1 FROM SIS.Calendario c WHERE c.DT = n.DT);
            SET @QtdAlterados += @@ROWCOUNT;

        IF @TranCountEntrada = 0 COMMIT TRANSACTION;

        DROP TABLE IF EXISTS #Cal;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (@TranCountEntrada = 0 AND @@TRANCOUNT > 0)
            ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1 AND @TranCountEntrada > 0
            ROLLBACK TRANSACTION CalendarioGerar;

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Cal;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.tg_SIS_Feriado_Calendario.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[tg_SIS_Feriado_Calendario]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Toda inclusão, alteração ou exclusão em SIS.Feriado refaz o
                SIS.Calendario na mesma transação (P01): o calendário nunca
                fica diferente dos feriados. Integridade: se a geração falhar,
                a mudança do feriado é desfeita (PADRAO_SQL regra 18).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [SIS].[tg_SIS_Feriado_Calendario]
ON [SIS].[Feriado]
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    EXEC SIS.SIS_Calendario_Gerar;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Parâmetros de fábrica da base SIS. Só insere o que falta
                (PADRAO_SQL regra 39): valor já alterado pelo administrador
                nunca é sobrescrito. VALOR_PADRAO recebe o mesmo valor de
                fábrica. Cada etapa seguinte acrescenta os seus parâmetros
                (multa, juros, régua de cobrança...) neste arquivo.
                EDITAVEL_ADMIN = 0: só o instalador muda, por script.
                Depende de Carga_SIS_Modulo.sql.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (15/11/2026) - Etapa 02b: SENHA_PBKDF2_ITERACOES.
    v1.2 (15/11/2026) - Identidade visual por cliente: pasta, logomarcas e
                        cores (valores de fábrica = CMJ).
    v1.3 (16/11/2026) - Etapa 02d: e-mail (domínio interno, minutos preso),
                        pastas de backup e de atualizações.
    v1.4 (17/11/2026) - Etapa 03c: EMAIL_LOCAL_LIBERADOS (exceção controlada do
                        banco de teste, pedido do Celso) e SISTEMA_NOME
                        (nome do sistema por cliente, pedido do Celso: SisCMJ);
                        EMAIL_LOGO_MODO, EMAIL_LOGO_ENDERECO e
                        EMAIL_LOGO_NOME_ARQUIVO (como a logomarca vai no e-mail).
    v1.5 (20/11/2026) - Etapa 03d: EMAIL_RODAPE_CNPJ (CNPJ no rodapé dos e-mails
                        a clientes e terceiros; fábrica N, pedido do Celso).
    v1.6 (20/11/2026) - Etapa 03d: LOGIN_COMPUTADOR_TENTATIVAS e
                        LOGIN_COMPUTADOR_MINUTOS (limite de tentativas por computador).
    v1.7 (20/11/2026) - Etapa 03d: BACKUP_DIAS_MANTER, BACKUP_NUVEM_MANTER e os
                        avisos de atraso (BACKUP_HORAS_ALERTA_COMPLETO/_LOG,
                        BACKUP_DIAS_ALERTA_TESTE).
    v1.8 (20/11/2026) - Etapa 03d2: BACKUP_RESTAURACAO_MOTIVO_MINIMO (restauração
                        pela tela).
    v1.9 (22/11/2026) - Etapa 04a: SENHA_PROVISORIA_PADRAO e SENHA_PROVISORIA_HORAS
                        (botão Reiniciar senha da tela de Usuários; decisão do
                        Celso de 16/11/2026, PADRAO_TELAS regra 13).
    v2.0 (22/11/2026) - Etapa 04b (P20): LIXEIRA_ATIVA, LIXEIRA_DIAS_GUARDA (90),
                        LIXEIRA_AVISO_DIAS, LIXEIRA_AVISO_GRUPO e
                        LIXEIRA_LIMPEZA_ATIVA.
    v2.1 (23/11/2026) - Etapa 04c (P22): NOVIDADES_AVISO_ATIVO,
                        NOVIDADES_VERSOES_MAX (3), VERSAO_AVISO_EMAIL_ATIVO e
                        VERSAO_AVISO_GRUPO.
    v2.2 (25/11/2026) - Etapa 04d (P12, P10): PARCEIRO_ROTULO, PARCEIRO_ROTULO_PLURAL,
                        CEP_CONSULTA_ATIVA, CEP_URL_PRINCIPAL, CEP_URL_RESERVA,
                        CEP_CACHE_DIAS, CNPJ_CONSULTA_ATIVA, CNPJ_URL,
                        CONSULTA_TEMPO_LIMITE_SEG e COBRANCA_APTO_EXIGE_*.
    v2.3 (25/11/2026) - Etapa 04e: CENTRO_ENCERRADO_BLOQUEIA (lançamento novo em
                        centro de custo encerrado: S = bloqueia, N = só avisa) e
                        SELETOR_LIMITE (máximo de linhas nas escolhas com busca).
    v2.4 (25/11/2026) - Etapa 04f2a: FILTRO_SALVO_MAX (filtros salvos por
                        usuário em cada lista).
    v2.5 (28/11/2026) - Etapa P28b (instalação de teste na CMJ): AMBIENTE
                        (PRODUCAO ou TESTE; só o instalador muda),
                        AMBIENTE_TESTE_EMAILS (para onde vão todos os e-mails
                        no ambiente de teste) e AMBIENTE_TESTE_DICAS (dicas de
                        configuração nos e-mails do teste).
    v2.6 (05/12/2026) - P30 (Sistema › Módulos e telas): MODULOS_MOTIVO_OBRIGATORIO
                        e MODULOS_AVISO_TELAS_NOVAS.
    v2.7 (05/12/2026) - P01 (feriados e dias úteis): CALENDARIO_ANO_INICIAL,
                        CALENDARIO_ANOS_FRENTE e CALENDARIO_SABADO_EMPRESA.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN)
SELECT v.CHAVE, v.VALOR, v.VALOR, v.TIPO, v.DESCRICAO, m.ID_MODULO, v.EDITAVEL_ADMIN
FROM (VALUES
        (CAST('EMAIL_TESTE' AS VARCHAR(60)), CAST(N'celsofreitas62@gmail.com' AS NVARCHAR(4000)), CAST('EMAIL' AS VARCHAR(10)),
         CAST(N'Endereço que recebe TODOS os e-mails quando o sistema roda em modo teste (banco _LOCAL).' AS NVARCHAR(400)), CAST('SIS' AS VARCHAR(10)), CAST(0 AS BIT)),
        ('EMAIL_ADMIN_ALERTA', N'', 'EMAIL',
         N'Endereço que recebe os alertas técnicos (falha no envio de e-mail, rotina com erro). Vazio = sem alerta.', 'SIS', 1),
        ('EMAIL_TENTATIVAS_MAX', N'5', 'INTEIRO',
         N'Quantas vezes o serviço tenta reenviar um e-mail com falha temporária antes de desistir.', 'SIS', 1),
        ('SENHA_TAMANHO_MINIMO', N'8', 'INTEIRO',
         N'Quantidade mínima de caracteres da senha dos usuários.', 'SIS', 1),
        ('SENHA_TENTATIVAS_BLOQUEIO', N'5', 'INTEIRO',
         N'Tentativas de senha errada seguidas até o usuário ser bloqueado.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_TENTATIVAS', N'10', 'INTEIRO',
         N'Tentativas de login erradas seguidas, de um mesmo computador (com qualquer usuário), até ele ficar em espera. Mínimo 5.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_MINUTOS', N'15', 'INTEIRO',
         N'Minutos que o computador fica em espera depois de errar o login demais, e janela de contagem das tentativas.', 'SIS', 1),
        ('SESSAO_MINUTOS_INATIVIDADE', N'30', 'INTEIRO',
         N'Minutos sem uso até a sessão expirar e pedir login de novo.', 'SIS', 1),
        ('ANEXO_PASTA_RAIZ', N'C:\SistemaCMJ_Arquivos\Anexos', 'TEXTO',
         N'Pasta do servidor onde os anexos são gravados (o banco guarda só a referência).', 'SIS', 0),
        ('ANEXO_TAMANHO_MAX_MB', N'20', 'INTEIRO',
         N'Tamanho máximo de cada anexo, em MB.', 'SIS', 1),
        ('LOG_PASSO_DIAS_RETENCAO', N'90', 'INTEIRO',
         N'Dias que o log passo a passo das rotinas é guardado (mínimo 7). O log de erros não é apagado.', 'SIS', 1),
        ('SENHA_PBKDF2_ITERACOES', N'600000', 'INTEIRO',
         N'Iterações do PBKDF2-SHA256 usadas pela API ao gravar senha (mínimo aceito: 100000).', 'SIS', 0),
        ('IDENTIDADE_PASTA', N'C:\SistemaCMJ_Arquivos\Identidade', 'TEXTO',
         N'Pasta do servidor com os arquivos de identidade visual do cliente (logomarcas).', 'SIS', 0),
        ('EMPRESA_LOGO', N'logo.png', 'ARQUIVO',
         N'Logomarca vertical completa (documentos, contratos, telas grandes). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_HORIZONTAL', N'logo_horizontal.png', 'ARQUIVO',
         N'Logomarca horizontal (cabeçalho do sistema e dos relatórios). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_EMAIL', N'logo_email.png', 'ARQUIVO',
         N'Logomarca pequena do cabeçalho dos e-mails. Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_SIMBOLO', N'logo_simbolo.png', 'ARQUIVO',
         N'Só o símbolo da logomarca (menu recolhido, ícone). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_COR_PRINCIPAL', N'#D43414', 'COR',
         N'Cor principal do cliente: cabeçalhos do sistema, dos relatórios e dos e-mails informativos.', 'SIS', 1),
        ('EMPRESA_COR_SECUNDARIA', N'#A8A8A8', 'COR',
         N'Cor secundária do cliente (detalhes, linhas, textos de apoio).', 'SIS', 1),
        ('EMAIL_COR_ALERTA', N'#E65100', 'COR',
         N'Cor dos avisos de alerta (vencido, falha, divergência). Diferente da cor principal.', 'SIS', 1),
        ('EMAIL_COR_SUCESSO', N'#2E7D32', 'COR',
         N'Cor das confirmações (pagamento recebido, envio concluído).', 'SIS', 1),
        ('EMAIL_DOMINIO_INTERNO', N'', 'TEXTO',
         N'Domínio(s) do e-mail da empresa (ex.: cmj.com.br), separados por vírgula. Esses endereços saem pela conta interna; os demais pela externa. Vazio = todos pela interna.', 'SIS', 1),
        ('SISTEMA_NOME', N'SisCMJ', 'TEXTO',
         N'Nome do sistema mostrado nas telas, nos e-mails (rodapé e remetente) e nos relatórios. Só o administrador geral altera.', 'SIS', 0),
        ('EMAIL_LOGO_MODO', N'EMBUTIDA', 'TEXTO',
         N'Logomarca nos e-mails: EMBUTIDA (vai dentro do e-mail), ENDERECO (puxada do endereço público EMAIL_LOGO_ENDERECO, não aparece como anexo) ou SEM_IMAGEM (só a faixa colorida).', 'SIS', 0),
        ('EMAIL_LOGO_ENDERECO', N'', 'TEXTO',
         N'Endereço público (https://...) da logomarca, usado quando EMAIL_LOGO_MODO = ENDERECO.', 'SIS', 0),
        ('EMAIL_LOGO_NOME_ARQUIVO', N'CMJ.png', 'TEXTO',
         N'Nome com que a logomarca embutida aparece para quem recebe o e-mail (ex.: CMJ.png).', 'SIS', 0),
        ('EMAIL_LOCAL_LIBERADOS', N'', 'TEXTO',
         N'Só no banco de teste (_LOCAL): tipos de e-mail que saem para os destinatários reais em vez de irem para o EMAIL_TESTE, separados por vírgula (ex.: COMUNICADO). Vazio = todos desviados. Não tem efeito em produção.', 'SIS', 0),
        ('EMAIL_MINUTOS_PRESO', N'15', 'INTEIRO',
         N'Minutos que um e-mail pode ficar "processando" antes de voltar para a fila (serviço parou no meio). Mínimo 5.', 'SIS', 1),
        ('BACKUP_PASTA', N'C:\SistemaCMJ_Arquivos\Backup', 'TEXTO',
         N'Pasta do servidor onde ficam os backups do banco.', 'SIS', 0),
        ('BACKUP_PASTA_EXTERNA', N'', 'TEXTO',
         N'Pasta fora do servidor (disco externo ou pasta sincronizada com a nuvem) para onde os backups são copiados. Vazio = não copia.', 'SIS', 0),
        ('BACKUP_DIAS_MANTER', N'7', 'INTEIRO',
         N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados.', 'SIS', 0),
        ('BACKUP_NUVEM_MANTER', N'1', 'INTEIRO',
         N'Quantos backups completos ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA). 0 = não copia.', 'SIS', 0),
        ('BACKUP_HORAS_ALERTA_COMPLETO', N'26', 'INTEIRO',
         N'Avisa por e-mail se o último backup completo sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_HORAS_ALERTA_LOG', N'3', 'INTEIRO',
         N'Avisa por e-mail se o último backup do log (de hora em hora) sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_DIAS_ALERTA_TESTE', N'8', 'INTEIRO',
         N'Avisa por e-mail se o último teste de restauração sem erro tiver mais dias que isto.', 'SIS', 0),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', N'10', 'INTEIRO',
         N'Quantidade mínima de letras do motivo obrigatório ao pedir uma restauração de backup pela tela.', 'SIS', 0),
        ('ATUALIZACAO_PASTA', N'C:\SistemaCMJ_Arquivos\Atualizacoes', 'TEXTO',
         N'Pasta do servidor onde ficam os pacotes de atualização e o certificado usados pela tela Instalação e manutenção.', 'SIS', 0),
        ('EMAIL_RODAPE_CNPJ', N'N', 'SN',
         N'Mostrar o CNPJ da empresa no rodapé dos e-mails enviados a clientes e terceiros (S/N).', 'SIS', 1),
        ('CIDADE_PADRAO', N'Poços de Caldas', 'TEXTO',
         N'Cidade sugerida nos cadastros e nos documentos.', 'CAD', 1),
        ('SENHA_PROVISORIA_PADRAO', N'@12345', 'TEXTO',
         N'Senha provisória dada pelo botão Reiniciar senha da tela de Usuários. O usuário é obrigado a trocá-la no primeiro acesso.', 'SIS', 0),
        ('SENHA_PROVISORIA_HORAS', N'24', 'INTEIRO',
         N'Horas que a senha provisória vale. Passado esse tempo sem o usuário trocar, o login recusa e é preciso reiniciar a senha de novo. 0 = não vence. Não vale para o administrador geral.', 'SIS', 1),
        ('LIXEIRA_ATIVA', N'S', 'SN',
         N'S = o botão Excluir das telas manda o registro para a lixeira (recuperável). N = a lixeira fica desligada e só é possível desativar.', 'SIS', 1),
        ('LIXEIRA_DIAS_GUARDA', N'90', 'INTEIRO',
         N'Dias que um registro excluído fica na lixeira antes de ser apagado de vez (mínimo 1). Cada tela pode ter prazo próprio na configuração das tabelas; vazio = vale este.', 'SIS', 1),
        ('LIXEIRA_AVISO_DIAS', N'1', 'INTEIRO',
         N'Com quantos dias de antecedência o e-mail avisa o que será apagado de vez da lixeira. 0 = sem aviso.', 'SIS', 1),
        ('LIXEIRA_AVISO_GRUPO', N'LIXEIRA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do que será apagado da lixeira (tela Grupos de e-mail).', 'SIS', 1),
        ('LIXEIRA_LIMPEZA_ATIVA', N'S', 'SN',
         N'S = a rotina diária apaga de vez o que passou do prazo da lixeira. N = nada é apagado (o aviso continua saindo).', 'SIS', 1),
        ('NOVIDADES_AVISO_ATIVO', N'S', 'SN',
         N'S = depois de cada atualização, cada usuário vê uma vez a janela "O que há de novo" com as notas da versão. N = não mostra (as notas continuam em Sistema › Versões).', 'SIS', 1),
        ('NOVIDADES_VERSOES_MAX', N'3', 'INTEIRO',
         N'Quantas versões, no máximo, a janela "O que há de novo" mostra de uma vez (as mais novas); as outras ficam em Sistema › Versões.', 'SIS', 1),
        ('VERSAO_AVISO_EMAIL_ATIVO', N'S', 'SN',
         N'S = cada atualização concluída manda a nota da versão por e-mail ao grupo do parâmetro VERSAO_AVISO_GRUPO. N = não manda.', 'SIS', 1),
        ('VERSAO_AVISO_GRUPO', N'VERSAO_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe a nota da versão depois de cada atualização (tela Grupos de e-mail).', 'SIS', 1),
        ('PARCEIRO_ROTULO', N'Parceiro', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (singular). Ex.: Parceiro.', 'CAD', 0),
        ('PARCEIRO_ROTULO_PLURAL', N'Parceiros', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (plural). Ex.: Parceiros.', 'CAD', 0),
        ('CEP_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CEP, o servidor consulta o endereço na internet (ViaCEP; reserva BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CEP_URL_PRINCIPAL', N'https://viacep.com.br/ws/{cep}/json/', 'TEXTO',
         N'Endereço da consulta principal de CEP ({cep} = 8 dígitos). Formato de resposta do ViaCEP.', 'CAD', 0),
        ('CEP_URL_RESERVA', N'https://brasilapi.com.br/api/cep/v1/{cep}', 'TEXTO',
         N'Endereço da consulta de CEP usada quando a principal falha ({cep} = 8 dígitos). Formato da BrasilAPI. Vazio = sem reserva.', 'CAD', 0),
        ('CEP_CACHE_DIAS', N'180', 'INTEIRO',
         N'Dias que um endereço consultado fica guardado antes de consultar de novo na internet.', 'CAD', 1),
        ('CNPJ_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CNPJ, o servidor consulta razão social, nome fantasia, endereço e situação na Receita (BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CNPJ_URL', N'https://brasilapi.com.br/api/cnpj/v1/{cnpj}', 'TEXTO',
         N'Endereço da consulta de CNPJ ({cnpj} = 14 caracteres). Formato da BrasilAPI.', 'CAD', 0),
        ('CONSULTA_TEMPO_LIMITE_SEG', N'8', 'INTEIRO',
         N'Segundos de espera de cada consulta na internet (CEP, CNPJ) antes de desistir e deixar digitar à mão.', 'CAD', 0),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CPF ou CNPJ válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_ENDERECO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CEP, logradouro, número, bairro, cidade e UF.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_EMAIL', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige e-mail principal (ou de cobrança) válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_TELEFONE', N'N', 'SN',
         N'Cadastro apto para cobrança (boleto): exige celular ou telefone.', 'CAD', 1),
        ('CENTRO_ENCERRADO_BLOQUEIA', N'S', 'SN',
         N'Lançamento novo com data depois do encerramento do centro de custo (obra entregue): S = bloqueia; N = só avisa.', 'CAD', 1),
        ('SELETOR_LIMITE', N'50', 'INTEIRO',
         N'Máximo de linhas mostradas nas escolhas com busca (conta do plano, centro de custo, conta bancária).', 'CAD', 0),
        ('FILTRO_SALVO_MAX', N'20', 'INTEIRO',
         N'Quantos filtros salvos cada usuário pode ter em cada lista (ex.: "Vencidos da CMJ" em Contas a receber).', 'SIS', 1),
        ('AMBIENTE', N'PRODUCAO', 'TEXTO',
         N'PRODUCAO = sistema oficial. TESTE = instalação de teste (homologação): faixa "AMBIENTE DE TESTE" em todas as telas e todos os e-mails desviados para AMBIENTE_TESTE_EMAILS, com "[TESTE]" no assunto. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_EMAILS', N'', 'TEXTO',
         N'Só no AMBIENTE = TESTE: endereços que recebem TODOS os e-mails do sistema, no lugar dos destinatários reais (separados por ponto e vírgula). Vazio = vale o EMAIL_TESTE. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_DICAS', N'S', 'SN',
         N'Só no AMBIENTE = TESTE: S = cada e-mail traz no topo para quem iria em produção e as dicas do que pode ser configurado nele. N = só o aviso de teste.', 'SIS', 1),
        ('MODULOS_MOTIVO_OBRIGATORIO', N'S', 'SN',
         N'Tela Sistema › Módulos e telas: S = ligar, desligar ou deixar só para teste exige o motivo (fica no histórico). N = motivo opcional.', 'SIS', 0),
        ('MODULOS_AVISO_TELAS_NOVAS', N'S', 'SN',
         N'S = o administrador geral vê o aviso "telas novas esperando liberação" (telas que chegaram desligadas numa versão nova). N = sem aviso.', 'SIS', 0),
        ('CALENDARIO_ANO_INICIAL', N'2000', 'INTEIRO',
         N'Calendário de dias úteis: primeiro ano guardado pronto (datas antes dele são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_ANOS_FRENTE', N'15', 'INTEIRO',
         N'Calendário de dias úteis: quantos anos depois do atual ficam guardados prontos (datas depois são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_SABADO_EMPRESA', N'N', 'SN',
         N'S = a empresa tem expediente no sábado (calendário EMPRESA). N = sábado não é dia útil. O calendário BANCO nunca considera o sábado útil.', 'SIS', 1)
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, MODULO, EDITAVEL_ADMIN)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = v.CHAVE);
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
  Changelog:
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
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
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
         N'Contas a receber: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER')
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

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Feriado.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Feriado] e do [SIS].[Calendario]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Feriados de fábrica (P01, aprovado pelo Celso em 05/12/2026).
                Só insere o que falta, pelo CODIGO (PADRAO_SQL regra 39): o
                que o administrador mudou ou desativou nunca é sobrescrito.
                  - Nacionais fixos (SISTEMA = 1), 20/11 só a partir de 2024
                    (Lei 14.759/2023).
                  - Móveis pela Páscoa (SISTEMA = 1): Carnaval segunda e
                    terça, Sexta-feira da Paixão e Corpus Christi.
                    Quarta-feira de Cinzas é dia útil (decisão do Celso).
                  - 31/12: sem expediente bancário ao público (regra da
                    Febraban); a empresa trabalha (EMPRESA_FECHA = 0).
                  - Municipais da instalação da CMJ, Poços de Caldas/MG
                    (SISTEMA = 0, alteráveis): 13/05 e 06/11. Outra
                    instalação desativa ou troca pela tela de Feriados.
                No fim, garante o SIS.Calendario (a trigger já gera na
                inclusão; a chamada cobre o banco em que nada foi incluído).
                Depende de Carga_SIS_Parametro (CALENDARIO_*).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Feriado (CODIGO, DESCRICAO, TIPO, DIA, MES, DIAS_PASCOA, ABRANGENCIA, UF, MUNICIPIO,
                         BANCO_FECHA, EMPRESA_FECHA, ANO_INICIO, OBSERVACAO, SISTEMA)
SELECT v.CODIGO, v.DESCRICAO, v.TIPO, v.DIA, v.MES, v.DIAS_PASCOA, v.ABRANGENCIA, v.UF, v.MUNICIPIO,
       v.BANCO_FECHA, v.EMPRESA_FECHA, v.ANO_INICIO, v.OBSERVACAO, v.SISTEMA
FROM (VALUES
        (CAST('CONFRATERNIZACAO' AS VARCHAR(30)), CAST(N'Confraternização Universal' AS NVARCHAR(80)), CAST('FIXO' AS VARCHAR(6)),
         CAST(1 AS TINYINT), CAST(1 AS TINYINT), CAST(NULL AS SMALLINT), CAST('NACIONAL' AS VARCHAR(10)), CAST('' AS CHAR(2)), CAST(N'' AS NVARCHAR(60)),
         CAST(1 AS BIT), CAST(1 AS BIT), CAST(NULL AS SMALLINT), CAST(N'' AS NVARCHAR(400)), CAST(1 AS BIT)),
        ('TIRADENTES',       N'Tiradentes',                                  'FIXO',   21,   4,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('TRABALHO',         N'Dia do Trabalho',                             'FIXO',    1,   5,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('INDEPENDENCIA',    N'Independência do Brasil',                     'FIXO',    7,   9,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('APARECIDA',        N'Nossa Senhora Aparecida',                     'FIXO',   12,  10,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('FINADOS',          N'Finados',                                     'FIXO',    2,  11,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('REPUBLICA',        N'Proclamação da República',                    'FIXO',   15,  11,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('CONSCIENCIA_NEGRA',N'Dia Nacional de Zumbi e da Consciência Negra','FIXO',   20,  11,    NULL, 'NACIONAL',  '',   N'',                1, 1, 2024, N'Feriado nacional a partir de 2024 (Lei 14.759/2023).', 1),
        ('NATAL',            N'Natal',                                       'FIXO',   25,  12,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('FIM_ANO_BANCOS',   N'Último dia do ano (sem expediente bancário)', 'FIXO',   31,  12,    NULL, 'NACIONAL',  '',   N'',                1, 0, NULL, N'Bancos sem atendimento ao público (Febraban); a empresa trabalha.', 1),
        ('CARNAVAL_SEGUNDA', N'Carnaval (segunda-feira)',                    'PASCOA', NULL, NULL, -48,  'NACIONAL',  '',   N'',                1, 1, NULL, N'Ponto facultativo; bancos sem expediente.', 1),
        ('CARNAVAL_TERCA',   N'Carnaval (terça-feira)',                      'PASCOA', NULL, NULL, -47,  'NACIONAL',  '',   N'',                1, 1, NULL, N'Ponto facultativo; bancos sem expediente.', 1),
        ('PAIXAO',           N'Sexta-feira da Paixão',                       'PASCOA', NULL, NULL, -2,   'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('CORPUS_CHRISTI',   N'Corpus Christi',                              'PASCOA', NULL, NULL, 60,   'NACIONAL',  '',   N'',                1, 1, NULL, N'Ponto facultativo; bancos sem expediente.', 1),
        ('POCOS_PADROEIRO',  N'Padroeiro da cidade',                         'FIXO',   13,   5,    NULL, 'MUNICIPAL', 'MG', N'Poços de Caldas', 1, 1, NULL, N'', 0),
        ('POCOS_ANIVERSARIO',N'Aniversário da cidade',                       'FIXO',    6,  11,    NULL, 'MUNICIPAL', 'MG', N'Poços de Caldas', 1, 1, NULL, N'', 0)
     ) v (CODIGO, DESCRICAO, TIPO, DIA, MES, DIAS_PASCOA, ABRANGENCIA, UF, MUNICIPIO, BANCO_FECHA, EMPRESA_FECHA, ANO_INICIO, OBSERVACAO, SISTEMA)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Feriado f WHERE f.CODIGO = v.CODIGO);
GO

EXEC SIS.SIS_Calendario_Gerar;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do SIS
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas de configuração e
                segurança do SIS, gerando cada trigger com
                SIS.SIS_Auditoria_Trigger_Gerar (@Criar = 1). Pode rodar de
                novo: recria as triggers com a estrutura atual das tabelas.
                No MASTER fica na parte 8 (triggers). Cada etapa seguinte
                acrescenta aqui (ou na carga do seu bloco) as suas tabelas.
                Não auditadas (são registros, não cadastros): Log_Erro,
                Log_Passo, Login_Log, Sessao, Lote e a própria Auditoria.
                SIS.Usuario: não registra contador de tentativas nem último
                login (mudam a cada acesso); hash e salt da senha saem "***".

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (16/11/2026) - Etapa 02d: grupos de e-mail, rotinas (sem as colunas
                        de execução) e comandos. Filas e logs não são
                        auditados (têm histórico próprio).
    v1.2 (22/11/2026) - Etapa 04b (P20): SIS.Lixeira e SIS.Tabela_Config.
    v1.3 (05/12/2026) - P30: SIS.Modulo_Dependencia; SIS.Modulo, SIS.Item e
                        SIS.Usuario regeradas com as colunas novas
                        (habilitação, só teste, usuário de teste).
    v1.4 (05/12/2026) - P01: SIS.Feriado (o SIS.Calendario não é auditado:
                        é refeito a partir dos feriados).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Parametro',         @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Modulo',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Item',              @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Acao',              @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Item_Acao',         @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Perfil',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Perfil_Permissao',  @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Usuario',           @Criar = 1,
     @CamposIgnorados = N'TENTATIVAS_ERRADAS,DT_ULTIMO_LOGIN', @CamposSigilosos = N'SENHA_HASH,SENHA_SALT';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Usuario_Permissao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Licenca',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Licenca_Empresa',   @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Anexo_Tipo',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Anexo',             @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Grupo_Email',       @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Grupo_Email_Destinatario', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Rotina',            @Criar = 1,
     @CamposIgnorados = N'PROXIMA_EXECUCAO,SOLICITADA_POR,EM_EXECUCAO,DT_INICIO_EXECUCAO,ULTIMA_EXECUCAO,ULTIMO_RESULTADO,ULTIMA_MENSAGEM';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Comando',           @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Lixeira',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Tabela_Config',     @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Modulo_Dependencia', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Feriado',          @Criar = 1;
GO

PRINT N'Pacote p01a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
