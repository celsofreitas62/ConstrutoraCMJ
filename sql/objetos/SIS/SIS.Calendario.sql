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
