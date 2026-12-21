/*******************************************************************************
  Objeto      : [SIS].[Tela_Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Quais parâmetros cada tela ou ficha usa (P50b-2a), para o
                quadro "Parâmetros que esta tela usa" da ajuda.
                CODIGO_CURTO: código da tela (SIS.Item) ou da ficha
                (SIS.Item_Ficha); por estar em duas tabelas, quem confere é a
                carga, não uma FK.
                Preenchida só pela Carga_SIS_Tela_Parametro (fonte única), nunca
                por tela; sem auditoria nem lixeira (texto de ajuda, como a
                SIS.Email_Tipo_Dica).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Tela_Parametro]', N'U') IS NULL
    CREATE TABLE [SIS].[Tela_Parametro]
    (
        CODIGO_CURTO      VARCHAR(10)    NOT NULL,
        ID_PARAMETRO      INT            NOT NULL,
        DT_CRIACAO        DATETIME2(0)   NOT NULL CONSTRAINT DF_Tela_Parametro_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO   NVARCHAR(100)  NOT NULL CONSTRAINT DF_Tela_Parametro_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Tela_Parametro           PRIMARY KEY CLUSTERED (CODIGO_CURTO, ID_PARAMETRO),
        CONSTRAINT FK_Tela_Parametro_Parametro FOREIGN KEY (ID_PARAMETRO) REFERENCES [SIS].[Parametro] (ID_PARAMETRO)
    );
GO
