/*******************************************************************************
  Objeto      : [SIS].[Modulo_Dependencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : De quais módulos cada módulo precisa para funcionar (P30, tela
                Sistema › Módulos e telas). Ex.: Bancos precisa do Financeiro,
                que precisa dos Cadastros.
                Regras (SIS.SIS_Habilitacao_Gravar):
                  - ligar um módulo exige os módulos de que ele precisa ligados
                    (ou liga junto, com confirmação);
                  - desligar um módulo de que outro ligado precisa é recusado
                    (ou desliga em cascata, com confirmação).
                Só carga (script Carga_SIS_Habilitacao.sql), nunca por tela.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Modulo_Dependencia]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Modulo_Dependencia]
    (
        ID_MODULO_DEPENDENCIA INT            IDENTITY(1,1) NOT NULL,
        ID_MODULO             INT            NOT NULL,
        ID_MODULO_REQUERIDO   INT            NOT NULL,
        ATIVO                 BIT            NOT NULL CONSTRAINT DF_Modulo_Dependencia_ATIVO           DEFAULT (1),
        DT_CRIACAO            DATETIME2(0)   NOT NULL CONSTRAINT DF_Modulo_Dependencia_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO       NVARCHAR(100)  NOT NULL CONSTRAINT DF_Modulo_Dependencia_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO          DATETIME2(0)   NULL,
        USUARIO_ALTERACAO     NVARCHAR(100)  NULL,
        CONSTRAINT PK_Modulo_Dependencia PRIMARY KEY CLUSTERED (ID_MODULO_DEPENDENCIA),
        CONSTRAINT FK_Modulo_Dependencia_Modulo    FOREIGN KEY (ID_MODULO)           REFERENCES [SIS].[Modulo] (ID_MODULO),
        CONSTRAINT FK_Modulo_Dependencia_Requerido FOREIGN KEY (ID_MODULO_REQUERIDO) REFERENCES [SIS].[Modulo] (ID_MODULO),
        CONSTRAINT UQ_Modulo_Dependencia_Par       UNIQUE (ID_MODULO, ID_MODULO_REQUERIDO),
        CONSTRAINT CK_Modulo_Dependencia_Diferente CHECK (ID_MODULO <> ID_MODULO_REQUERIDO)
    );
END;
GO
