/*******************************************************************************
  Objeto      : [COBR].[Boleto_Saida]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Quais boletos saíram em cada arquivo registrado em SIS.Saida (B2c): um PDF pode
                levar vários. Mostra na ficha do boleto cada impressão, download e e-mail.
                CONFERENCIA = 1: saiu a via com tarja, que não se paga. SITUACAO = a do momento.
                Só a COBR_Boleto_Saida_Gravar (impressão e PDF) e a COBR_Boleto_Email_Enviar
                (e-mail, B6b) escrevem aqui; nada é alterado nem apagado.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Boleto_Saida]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Boleto_Saida]
    (
        ID_BOLETO_SAIDA    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_BOLETO          BIGINT         NOT NULL,
        ID_SAIDA           BIGINT         NOT NULL,
        CONFERENCIA        BIT            NOT NULL CONSTRAINT DF_Boleto_Saida_CONFERENCIA     DEFAULT (0),
        SITUACAO           VARCHAR(12)    NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Boleto_Saida_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Boleto_Saida_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Boleto_Saida        PRIMARY KEY CLUSTERED (ID_BOLETO_SAIDA),
        CONSTRAINT UQ_Boleto_Saida_BOLETO UNIQUE (ID_BOLETO, ID_SAIDA),
        CONSTRAINT FK_Boleto_Saida_Boleto FOREIGN KEY (ID_BOLETO) REFERENCES [COBR].[Boleto] (ID_BOLETO),
        CONSTRAINT FK_Boleto_Saida_Saida  FOREIGN KEY (ID_SAIDA)  REFERENCES [SIS].[Saida] (ID_SAIDA)
    );
    CREATE INDEX IX_Boleto_Saida_SAIDA ON [COBR].[Boleto_Saida] (ID_SAIDA);
END;
GO
