/*******************************************************************************
  Objeto      : [SIS].[Habilitacao_Historico]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Histórico das decisões da tela Sistema › Módulos e telas
                (P30): uma linha por módulo, tela ou usuário de teste que
                mudou (ou foi revisado), com o motivo. Gravado pelas próprias
                procedures (SIS_Habilitacao_Gravar e SIS_Testador_Gravar) na
                mesma transação; a auditoria campo a campo continua nas
                tabelas SIS.Modulo, SIS.Item e SIS.Usuario.
                TIPO : MODULO / TELA / TESTADOR
                ACAO : LIGOU, LIGOU_TESTE, DESLIGOU, SO_TESTE, LIBEROU_TODOS,
                       REVISOU (tela nova mantida desligada), MARCOU, DESMARCOU
                JUNTO_COM: nome do item principal quando a mudança veio em
                cascata (dependência entre módulos).
                É registro (log), não cadastro: sem auditoria.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Habilitacao_Historico]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Habilitacao_Historico]
    (
        ID_HABILITACAO_HISTORICO BIGINT         IDENTITY(1,1) NOT NULL,
        DT_OPERACAO              DATETIME2(0)   NOT NULL CONSTRAINT DF_Habilitacao_Historico_DT_OPERACAO DEFAULT (SYSDATETIME()),
        USUARIO                  NVARCHAR(100)  NOT NULL,
        TIPO                     VARCHAR(10)    NOT NULL,
        CODIGO                   VARCHAR(40)    NOT NULL,
        NOME                     NVARCHAR(100)  NOT NULL,
        ACAO                     VARCHAR(20)    NOT NULL,
        MOTIVO                   NVARCHAR(400)  NOT NULL CONSTRAINT DF_Habilitacao_Historico_MOTIVO    DEFAULT (N''),
        JUNTO_COM                NVARCHAR(80)   NOT NULL CONSTRAINT DF_Habilitacao_Historico_JUNTO_COM DEFAULT (N''),
        CONSTRAINT PK_Habilitacao_Historico PRIMARY KEY CLUSTERED (ID_HABILITACAO_HISTORICO),
        CONSTRAINT CK_Habilitacao_Historico_TIPO CHECK (TIPO IN ('MODULO', 'TELA', 'TESTADOR')),
        CONSTRAINT CK_Habilitacao_Historico_ACAO CHECK (ACAO IN ('LIGOU', 'LIGOU_TESTE', 'DESLIGOU', 'SO_TESTE', 'LIBEROU_TODOS', 'REVISOU', 'MARCOU', 'DESMARCOU'))
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[SIS].[Habilitacao_Historico]') AND i.name = N'IX_Habilitacao_Historico_DT_OPERACAO')
    CREATE NONCLUSTERED INDEX IX_Habilitacao_Historico_DT_OPERACAO ON [SIS].[Habilitacao_Historico] (DT_OPERACAO);
GO
