/*******************************************************************************
  Objeto      : [COBR].[Remessa_Download]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Cada vez que o arquivo de uma remessa foi baixado: quem e quando (B3c). É por aqui que
                o "Já enviei" sabe que o arquivo saiu do sistema, e o desfazer avisa que há cópia
                por aí. Não usa SIS.Saida: ela é das impressões, planilhas e e-mails (PDF e XLSX).
                Nada é alterado nem apagado.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Remessa_Download]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Remessa_Download]
    (
        ID_REMESSA_DOWNLOAD  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_REMESSA           BIGINT         NOT NULL,
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Remessa_Download_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Remessa_Download_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Remessa_Download         PRIMARY KEY CLUSTERED (ID_REMESSA_DOWNLOAD),
        CONSTRAINT FK_Remessa_Download_Remessa FOREIGN KEY (ID_REMESSA) REFERENCES [COBR].[Remessa] (ID_REMESSA)
    );
    CREATE INDEX IX_Remessa_Download_REMESSA ON [COBR].[Remessa_Download] (ID_REMESSA);
END;
GO
