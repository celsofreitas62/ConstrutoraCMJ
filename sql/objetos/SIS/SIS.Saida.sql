/*******************************************************************************
  Objeto      : [SIS].[Saida]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Registro de toda saída de dados das telas (P42, conversa P39):
                cada impressão, planilha Excel, PDF e envio por e-mail feito
                pelo menu "Saídas" (js/saidas.js). Serve de auditoria (quem
                tirou o quê, de qual tela, quando, quantas linhas, com quais
                filtros e para quem foi) e atende à LGPD, porque os relatórios
                levam dados de clientes e fornecedores.
                ACAO   : IMPRIMIR, EXPORTAR (Excel ou PDF baixado) ou ENVIAR
                         (e-mail com o arquivo anexado);
                FORMATO: PDF ou XLSX;
                ID_EMAIL: o e-mail da fila (SIS.Email_Fila) quando ACAO = ENVIAR.
                Só a procedure SIS_Saida_Gravar escreve aqui; nada é alterado
                nem apagado pela tela.
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Saida]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Saida]
    (
        ID_SAIDA           BIGINT         IDENTITY(1,1) NOT NULL,
        ID_USUARIO         INT            NOT NULL,
        ID_ITEM            INT            NOT NULL,
        TELA               VARCHAR(200)   NOT NULL,
        ACAO               VARCHAR(20)    NOT NULL,
        FORMATO            VARCHAR(10)    NOT NULL,
        TITULO             NVARCHAR(200)  NOT NULL CONSTRAINT DF_Saida_TITULO        DEFAULT (N''),
        FILTROS            NVARCHAR(1000) NOT NULL CONSTRAINT DF_Saida_FILTROS       DEFAULT (N''),
        QTD_LINHAS         INT            NOT NULL CONSTRAINT DF_Saida_QTD_LINHAS    DEFAULT (0),
        ARQUIVO            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Saida_ARQUIVO       DEFAULT (N''),
        TAMANHO            BIGINT         NOT NULL CONSTRAINT DF_Saida_TAMANHO       DEFAULT (0),
        HASH               VARCHAR(64)    NOT NULL CONSTRAINT DF_Saida_HASH          DEFAULT (''),
        DESTINATARIOS      NVARCHAR(2000) NOT NULL CONSTRAINT DF_Saida_DESTINATARIOS DEFAULT (N''),
        ASSUNTO            NVARCHAR(400)  NOT NULL CONSTRAINT DF_Saida_ASSUNTO       DEFAULT (N''),
        ID_EMAIL           BIGINT         NULL,
        DT_HORA            DATETIME2(0)   NOT NULL CONSTRAINT DF_Saida_DT_HORA       DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Saida_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Saida          PRIMARY KEY CLUSTERED (ID_SAIDA),
        CONSTRAINT FK_Saida_Usuario  FOREIGN KEY (ID_USUARIO) REFERENCES [SIS].[Usuario] (ID_USUARIO),
        CONSTRAINT FK_Saida_Item     FOREIGN KEY (ID_ITEM)    REFERENCES [SIS].[Item] (ID_ITEM),
        CONSTRAINT CK_Saida_ACAO     CHECK (ACAO IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR')),
        CONSTRAINT CK_Saida_FORMATO  CHECK (FORMATO IN ('PDF', 'XLSX'))
    );
    CREATE INDEX IX_Saida_ID_USUARIO ON [SIS].[Saida] (ID_USUARIO, DT_HORA);
    CREATE INDEX IX_Saida_ID_ITEM    ON [SIS].[Saida] (ID_ITEM, DT_HORA);
END;
GO
