/*******************************************************************************
  Objeto      : [SIS].[Modulo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Módulos do sistema (CAD, FIN, VENDA...). Base do menu lateral,
                das permissões e da licença: LIBERADO_LICENCA é atualizado só
                pela procedure da licença (etapa 02b), nunca por tela.
                HABILITADO: liberado para uso pelo administrador geral (tela
                "Módulos e telas"); módulo novo nasce desabilitado, para poder
                ser instalado em desenvolvimento sem aparecer. O módulo só é
                usado se estiver na licença E habilitado. SIS sempre habilitado.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (16/11/2026) - HABILITADO (pedido 5 do Celso, etapa 02c).
    v1.2 (05/12/2026) - P30 (tela Módulos e telas): MOTIVO_HABILITACAO,
                        DT_HABILITACAO e USUARIO_HABILITACAO (última decisão de
                        ligar ou desligar, com o motivo; o histórico completo
                        fica na auditoria).
    v1.3 (07/12/2026) - P34 (código curto das telas): PREFIXO_TELA, prefixo do
                        código curto das telas do módulo (ex.: FIN-0036, BCO-0001),
                        preenchido pela carga Carga_SIS_Tela_Codigo.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Modulo]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Modulo]
    (
        ID_MODULO          INT            IDENTITY(1,1) NOT NULL,
        CODIGO             VARCHAR(10)    NOT NULL,
        NOME               NVARCHAR(60)   NOT NULL,
        ORDEM_MENU         SMALLINT       NOT NULL CONSTRAINT DF_Modulo_ORDEM_MENU       DEFAULT (0),
        ICONE              VARCHAR(40)    NOT NULL CONSTRAINT DF_Modulo_ICONE            DEFAULT (''),
        LIBERADO_LICENCA   BIT            NOT NULL CONSTRAINT DF_Modulo_LIBERADO_LICENCA DEFAULT (0),
        HABILITADO         BIT            NOT NULL CONSTRAINT DF_Modulo_HABILITADO       DEFAULT (0),
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Modulo_ATIVO            DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Modulo_DT_CRIACAO       DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Modulo_USUARIO_CRIACAO  DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Modulo        PRIMARY KEY CLUSTERED (ID_MODULO),
        CONSTRAINT UQ_Modulo_CODIGO UNIQUE (CODIGO),
        CONSTRAINT CK_Modulo_CODIGO CHECK (CODIGO <> '' AND CODIGO NOT LIKE '%[^A-Z]%')
    );
END;
GO

-- Ajuste de banco criado com a v1.0: coluna nova; SIS já nasce habilitado
IF COL_LENGTH(N'SIS.Modulo', N'HABILITADO') IS NULL
BEGIN
    ALTER TABLE [SIS].[Modulo] ADD HABILITADO BIT NOT NULL CONSTRAINT DF_Modulo_HABILITADO DEFAULT (0);
    EXEC (N'UPDATE m SET m.HABILITADO = 1 FROM SIS.Modulo m WHERE m.CODIGO = ''SIS'';');
END;
GO

-- P30 (v1.2): última decisão de ligar/desligar (o histórico fica na auditoria)
IF COL_LENGTH(N'SIS.Modulo', N'MOTIVO_HABILITACAO') IS NULL
    ALTER TABLE [SIS].[Modulo] ADD MOTIVO_HABILITACAO NVARCHAR(400) NOT NULL CONSTRAINT DF_Modulo_MOTIVO_HABILITACAO DEFAULT (N'');
GO

IF COL_LENGTH(N'SIS.Modulo', N'DT_HABILITACAO') IS NULL
    ALTER TABLE [SIS].[Modulo] ADD DT_HABILITACAO DATETIME2(0) NULL;
GO

IF COL_LENGTH(N'SIS.Modulo', N'USUARIO_HABILITACAO') IS NULL
    ALTER TABLE [SIS].[Modulo] ADD USUARIO_HABILITACAO NVARCHAR(100) NULL;
GO

-- P34 (v1.3): prefixo do código curto das telas do módulo (2 a 5 letras)
IF COL_LENGTH(N'SIS.Modulo', N'PREFIXO_TELA') IS NULL
    ALTER TABLE [SIS].[Modulo] ADD PREFIXO_TELA VARCHAR(5) NOT NULL CONSTRAINT DF_Modulo_PREFIXO_TELA DEFAULT ('');
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints c WHERE c.name = N'CK_Modulo_PREFIXO_TELA')
    ALTER TABLE [SIS].[Modulo] ADD CONSTRAINT CK_Modulo_PREFIXO_TELA CHECK (PREFIXO_TELA = '' OR (LEN(PREFIXO_TELA) >= 2 AND PREFIXO_TELA NOT LIKE '%[^A-Z]%'));
GO
