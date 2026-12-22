/*******************************************************************************
  Objeto      : [COBR].[Boleto_Historico]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Linha do tempo do boleto (B1b): uma linha na emissão e uma a cada
                mudança de situação, com o motivo. Preenchida só pela trigger
                tg_COBR_Boleto_Historico, qualquer que seja o caminho da mudança.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Boleto_Historico]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Boleto_Historico]
    (
        ID_BOLETO_HISTORICO  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_BOLETO            BIGINT         NOT NULL,
        SITUACAO_ANTES       VARCHAR(12)    NOT NULL CONSTRAINT DF_Boleto_Historico_ANTES    DEFAULT (''),
        SITUACAO_DEPOIS      VARCHAR(12)    NOT NULL,
        MOTIVO               NVARCHAR(400)  NOT NULL CONSTRAINT DF_Boleto_Historico_MOTIVO   DEFAULT (N''),
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Boleto_Historico_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Boleto_Historico_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Boleto_Historico        PRIMARY KEY CLUSTERED (ID_BOLETO_HISTORICO),
        CONSTRAINT FK_Boleto_Historico_Boleto FOREIGN KEY (ID_BOLETO) REFERENCES [COBR].[Boleto] (ID_BOLETO)
    );
    CREATE INDEX IX_Boleto_Historico_BOLETO ON [COBR].[Boleto_Historico] (ID_BOLETO, ID_BOLETO_HISTORICO);
END;
GO
