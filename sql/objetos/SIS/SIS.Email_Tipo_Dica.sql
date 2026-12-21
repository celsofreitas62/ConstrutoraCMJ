/*******************************************************************************
  Objeto      : [SIS].[Email_Tipo_Dica]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026
  Descrição   : Dicas de configuração de cada tipo de e-mail (TIPO da fila),
                mostradas no topo dos e-mails do ambiente de teste
                (AMBIENTE = TESTE e AMBIENTE_TESTE_DICAS = S), para a equipe
                aprender o que pode mudar em cada um. TIPO '*' = dicas que
                valem para todos. DICAS: uma por linha, separadas por "|".
                Preenchida só por carga (Carga_SIS_Email_Tipo_Dica.sql); sem
                auditoria nem lixeira (texto de ajuda, como as preferências).

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28b2).
    v1.1 (21/12/2026) - P50b-2b: PARAMETROS (chaves separadas por espaço) = o que
                        dá para configurar no e-mail, citado pelo número no
                        rodapé. Vazio = sem a linha (todo e-mail a clientes e
                        terceiros fica vazio).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Email_Tipo_Dica]', N'U') IS NULL
    CREATE TABLE [SIS].[Email_Tipo_Dica]
    (
        TIPO              VARCHAR(30)    NOT NULL,
        NOME              NVARCHAR(100)  NOT NULL,
        DICAS             NVARCHAR(4000) NOT NULL,
        ATIVO             BIT            NOT NULL CONSTRAINT DF_Email_Tipo_Dica_ATIVO           DEFAULT (1),
        DT_CRIACAO        DATETIME2(0)   NOT NULL CONSTRAINT DF_Email_Tipo_Dica_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO   NVARCHAR(100)  NOT NULL CONSTRAINT DF_Email_Tipo_Dica_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO      DATETIME2(0)   NULL,
        USUARIO_ALTERACAO NVARCHAR(100)  NULL,
        CONSTRAINT PK_Email_Tipo_Dica PRIMARY KEY CLUSTERED (TIPO)
    );
GO

IF COL_LENGTH(N'SIS.Email_Tipo_Dica', N'PARAMETROS') IS NULL
    ALTER TABLE [SIS].[Email_Tipo_Dica] ADD PARAMETROS VARCHAR(400) NOT NULL CONSTRAINT DF_Email_Tipo_Dica_PARAMETROS DEFAULT ('');
GO
