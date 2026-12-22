/*******************************************************************************
  Objeto      : [COBR].[Remessa_Arquivo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Texto do arquivo de remessa, como foi gerado (B3a): baixar de novo entrega
                exatamente o mesmo. Fica no banco de dados, e não em pasta (decisão do Celso,
                22/12/2026): é pequeno, entra no backup e é gravado junto com a remessa.
                Separado de COBR.Remessa para o texto não ir para a auditoria.
                Nada é alterado nem apagado.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Remessa_Arquivo]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Remessa_Arquivo]
    (
        ID_REMESSA         BIGINT         NOT NULL,
        CONTEUDO           VARCHAR(MAX)   NOT NULL,
        QTD_LINHAS         INT            NOT NULL,
        HASH_SHA256        CHAR(64)       NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Remessa_Arquivo_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Remessa_Arquivo_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Remessa_Arquivo         PRIMARY KEY CLUSTERED (ID_REMESSA),
        CONSTRAINT FK_Remessa_Arquivo_Remessa FOREIGN KEY (ID_REMESSA) REFERENCES [COBR].[Remessa] (ID_REMESSA)
    );
END;
GO
