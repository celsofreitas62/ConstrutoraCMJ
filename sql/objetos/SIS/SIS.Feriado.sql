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
