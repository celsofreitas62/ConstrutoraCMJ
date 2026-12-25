/*******************************************************************************
  Objeto      : [IMOB].[Unidade_Situacao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Histórico da situação de cada unidade: uma linha por mudança (a primeira é a do
                cadastro, com SITUACAO_ANTES vazia). Só recebe inclusão.
                ORIGEM: CADASTRO, MANUAL (administradora, com motivo), CARGA ou VENDA (módulo de
                Vendas).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Unidade_Situacao]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Unidade_Situacao]
    (
        ID_UNIDADE_SITUACAO     INT             IDENTITY(1,1) NOT NULL,
        ID_UNIDADE              INT             NOT NULL,
        SITUACAO_ANTES          VARCHAR(12)     NOT NULL CONSTRAINT DF_Unidade_Situacao_ANTES  DEFAULT (''),
        SITUACAO                VARCHAR(12)     NOT NULL,
        MOTIVO                  NVARCHAR(400)   NOT NULL CONSTRAINT DF_Unidade_Situacao_MOTIVO DEFAULT (N''),
        ORIGEM                  VARCHAR(10)     NOT NULL,
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Unidade_Situacao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Unidade_Situacao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Unidade_Situacao          PRIMARY KEY CLUSTERED (ID_UNIDADE_SITUACAO),
        CONSTRAINT FK_Unidade_Situacao_Unidade  FOREIGN KEY (ID_UNIDADE) REFERENCES [IMOB].[Unidade] (ID_UNIDADE),
        CONSTRAINT CK_Unidade_Situacao_SITUACAO CHECK (SITUACAO IN ('DISPONIVEL', 'RESERVADA', 'VENDIDA', 'PERMUTADA', 'FORA_VENDA') AND SITUACAO <> SITUACAO_ANTES),
        CONSTRAINT CK_Unidade_Situacao_ORIGEM   CHECK (ORIGEM IN ('CADASTRO', 'MANUAL', 'CARGA', 'VENDA'))
    );
    CREATE NONCLUSTERED INDEX IX_Unidade_Situacao_UNIDADE ON [IMOB].[Unidade_Situacao] (ID_UNIDADE, ID_UNIDADE_SITUACAO);
END;
GO
