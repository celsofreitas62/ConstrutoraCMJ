/*******************************************************************************
  Objeto      : [COBR].[Retorno_Arquivo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Texto do arquivo de retorno, como veio do banco (B4a). No banco de dados, e não em
                pasta, pelo mesmo motivo da remessa (decisão do Celso, 22/12/2026): é pequeno, entra
                no backup e é gravado junto. Separado para não ir para a auditoria.
                Nada é alterado nem apagado.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Retorno_Arquivo]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Retorno_Arquivo]
    (
        ID_RETORNO         BIGINT         NOT NULL,
        CONTEUDO           VARCHAR(MAX)   NOT NULL,
        QTD_LINHAS         INT            NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Retorno_Arquivo_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_Arquivo_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Retorno_Arquivo         PRIMARY KEY CLUSTERED (ID_RETORNO),
        CONSTRAINT FK_Retorno_Arquivo_Retorno FOREIGN KEY (ID_RETORNO) REFERENCES [COBR].[Retorno] (ID_RETORNO)
    );
END;
GO
