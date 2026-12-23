/*******************************************************************************
  Objeto      : [COBR].[Api_Pedido_Log]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Cada tentativa de um pedido à API do Sicredi (B7a): o que foi feito, o resultado e a
                mensagem do banco. Sem credencial, token nem cabeçalho.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Api_Pedido_Log]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Api_Pedido_Log]
    (
        ID_API_PEDIDO_LOG  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_API_PEDIDO      BIGINT         NOT NULL,
        TENTATIVA          INT            NOT NULL,
        ACAO               VARCHAR(10)    NOT NULL,
        RESULTADO          VARCHAR(12)    NOT NULL,
        HTTP_STATUS        INT            NOT NULL CONSTRAINT DF_Api_Pedido_Log_HTTP_STATUS DEFAULT (0),
        MENSAGEM           NVARCHAR(400)  NOT NULL CONSTRAINT DF_Api_Pedido_Log_MENSAGEM    DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Api_Pedido_Log_DT_CRIACAO  DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Api_Pedido_Log        PRIMARY KEY CLUSTERED (ID_API_PEDIDO_LOG),
        CONSTRAINT FK_Api_Pedido_Log_Pedido FOREIGN KEY (ID_API_PEDIDO) REFERENCES [COBR].[Api_Pedido] (ID_API_PEDIDO)
    );
    CREATE INDEX IX_Api_Pedido_Log_PEDIDO ON [COBR].[Api_Pedido_Log] (ID_API_PEDIDO, ID_API_PEDIDO_LOG);
END;
GO
