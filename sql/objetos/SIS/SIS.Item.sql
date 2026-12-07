/*******************************************************************************
  Objeto      : [SIS].[Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Itens do menu de cada módulo (seção 3.6 e menu lateral em
                drill-down, seção 3 item 8):
                  TIPO = 'MENU' : agrupador (abre subníveis), sem tela;
                  TIPO = 'TELA' : abre a página CAMINHO (relativo ao wwwroot).
                ID_ITEM_PAI: item agrupador acima (NULL = direto no módulo).
                CODIGO: único no banco, prefixado pelo módulo (ex.: SIS_USUARIO);
                é por ele que as procedures conferem a permissão.
                EXCLUSIVO_GERAL = 1: tela só do administrador geral (nível 2):
                não aparece para mais ninguém e não pode ser dada a perfil nem
                a usuário (ex.: Licença, Parâmetros).
                HABILITADO (só para TELA): liberada para uso pelo administrador
                geral (tela "Módulos e telas"); tela nova nasce desabilitada.
                Agrupadores (MENU) não usam a chave: aparecem se tiverem tela
                visível dentro.
                TABELAS_DA_TELA: tabelas cujos registros a tela mantém
                ("SIS.Usuario,SIS.Usuario_Permissao"); define de quais tabelas
                a tela mostra o Histórico (auditoria) e os anexos.
                Itens e ações são criados só por carga (script), nunca por tela.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02b).
    v1.1 (15/11/2026) - EXCLUSIVO_GERAL (dois níveis de administrador).
    v1.2 (16/11/2026) - HABILITADO (pedido 5) e TABELAS_DA_TELA (etapa 02c).
    v1.3 (05/12/2026) - P30 (tela Módulos e telas): SO_TESTE (tela ligada só
                        para os usuários de teste, SIS.Usuario.TESTADOR, e para
                        o administrador geral), MOTIVO_HABILITACAO,
                        DT_HABILITACAO e USUARIO_HABILITACAO (última decisão;
                        DT_HABILITACAO vazia = tela nova que ninguém revisou
                        ainda: entra no aviso "telas novas esperando liberação").
    v1.4 (07/12/2026) - P34: CODIGO_CURTO, código da tela que o usuário enxerga
                        e usa para se referir a ela (prefixo do módulo + 4
                        dígitos, ex.: FIN-0036), fixo e nunca reaproveitado,
                        igual em todas as instalações; só TELA (MENU fica
                        vazio). Dado só pela carga Carga_SIS_Tela_Codigo
                        (fichas: SIS.Item_Ficha, mesma numeração).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Item]
    (
        ID_ITEM            INT            IDENTITY(1,1) NOT NULL,
        ID_MODULO          INT            NOT NULL,
        ID_ITEM_PAI        INT            NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        NOME               NVARCHAR(80)   NOT NULL,
        TIPO               VARCHAR(10)    NOT NULL CONSTRAINT DF_Item_TIPO            DEFAULT ('TELA'),
        CAMINHO            VARCHAR(200)   NOT NULL CONSTRAINT DF_Item_CAMINHO         DEFAULT (''),
        ICONE              VARCHAR(40)    NOT NULL CONSTRAINT DF_Item_ICONE           DEFAULT (''),
        ORDEM              SMALLINT       NOT NULL CONSTRAINT DF_Item_ORDEM           DEFAULT (0),
        EXCLUSIVO_GERAL    BIT            NOT NULL CONSTRAINT DF_Item_EXCLUSIVO_GERAL DEFAULT (0),
        HABILITADO         BIT            NOT NULL CONSTRAINT DF_Item_HABILITADO      DEFAULT (0),
        TABELAS_DA_TELA    VARCHAR(500)   NOT NULL CONSTRAINT DF_Item_TABELAS_DA_TELA DEFAULT (''),
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Item_ATIVO           DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Item         PRIMARY KEY CLUSTERED (ID_ITEM),
        CONSTRAINT UQ_Item_CODIGO  UNIQUE (CODIGO),
        CONSTRAINT FK_Item_Modulo  FOREIGN KEY (ID_MODULO)   REFERENCES [SIS].[Modulo] (ID_MODULO),
        CONSTRAINT FK_Item_Item    FOREIGN KEY (ID_ITEM_PAI) REFERENCES [SIS].[Item] (ID_ITEM),
        CONSTRAINT CK_Item_TIPO    CHECK (TIPO IN ('MENU', 'TELA')),
        CONSTRAINT CK_Item_CODIGO  CHECK (CODIGO <> '' AND CODIGO NOT LIKE '%[^A-Z0-9_]%'),
        CONSTRAINT CK_Item_PAI     CHECK (ID_ITEM_PAI IS NULL OR ID_ITEM_PAI <> ID_ITEM)
    );
END;
GO

IF COL_LENGTH(N'SIS.Item', N'EXCLUSIVO_GERAL') IS NULL
    ALTER TABLE [SIS].[Item] ADD EXCLUSIVO_GERAL BIT NOT NULL CONSTRAINT DF_Item_EXCLUSIVO_GERAL DEFAULT (0);
GO

-- Ajuste de banco criado antes da v1.2: as telas que já existiam continuam habilitadas
IF COL_LENGTH(N'SIS.Item', N'HABILITADO') IS NULL
BEGIN
    ALTER TABLE [SIS].[Item] ADD HABILITADO BIT NOT NULL CONSTRAINT DF_Item_HABILITADO DEFAULT (0);
    EXEC (N'UPDATE i SET i.HABILITADO = 1 FROM SIS.Item i;');
END;
GO

IF COL_LENGTH(N'SIS.Item', N'TABELAS_DA_TELA') IS NULL
    ALTER TABLE [SIS].[Item] ADD TABELAS_DA_TELA VARCHAR(500) NOT NULL CONSTRAINT DF_Item_TABELAS_DA_TELA DEFAULT ('');
GO

-- P30 (v1.3): só para usuários de teste e última decisão de ligar/desligar.
-- Telas que já existiam e estão ligadas contam como revisadas (não entram no aviso).
IF COL_LENGTH(N'SIS.Item', N'SO_TESTE') IS NULL
    ALTER TABLE [SIS].[Item] ADD SO_TESTE BIT NOT NULL CONSTRAINT DF_Item_SO_TESTE DEFAULT (0);
GO

IF COL_LENGTH(N'SIS.Item', N'MOTIVO_HABILITACAO') IS NULL
    ALTER TABLE [SIS].[Item] ADD MOTIVO_HABILITACAO NVARCHAR(400) NOT NULL CONSTRAINT DF_Item_MOTIVO_HABILITACAO DEFAULT (N'');
GO

IF COL_LENGTH(N'SIS.Item', N'USUARIO_HABILITACAO') IS NULL
    ALTER TABLE [SIS].[Item] ADD USUARIO_HABILITACAO NVARCHAR(100) NULL;
GO

IF COL_LENGTH(N'SIS.Item', N'DT_HABILITACAO') IS NULL
BEGIN
    ALTER TABLE [SIS].[Item] ADD DT_HABILITACAO DATETIME2(0) NULL;
    EXEC (N'UPDATE i SET i.DT_HABILITACAO = ISNULL(i.DT_ALTERACAO, i.DT_CRIACAO), i.USUARIO_HABILITACAO = N''instalacao''
            FROM SIS.Item i WHERE i.TIPO = ''TELA'' AND i.HABILITADO = 1;');
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[SIS].[Item]') AND i.name = N'IX_Item_ID_MODULO')
    CREATE NONCLUSTERED INDEX IX_Item_ID_MODULO ON [SIS].[Item] (ID_MODULO, ID_ITEM_PAI);
GO

-- P34 (v1.4): código curto da tela (ex.: FIN-0036)
IF COL_LENGTH(N'SIS.Item', N'CODIGO_CURTO') IS NULL
    ALTER TABLE [SIS].[Item] ADD CODIGO_CURTO VARCHAR(10) NOT NULL CONSTRAINT DF_Item_CODIGO_CURTO DEFAULT ('');
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints c WHERE c.name = N'CK_Item_CODIGO_CURTO')
    ALTER TABLE [SIS].[Item] ADD CONSTRAINT CK_Item_CODIGO_CURTO
        CHECK (CODIGO_CURTO = '' OR (CODIGO_CURTO LIKE '%[A-Z]-[0-9][0-9][0-9][0-9]' AND CODIGO_CURTO NOT LIKE '%[^A-Z0-9-]%' AND TIPO = 'TELA'));
GO

SET QUOTED_IDENTIFIER ON;
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[SIS].[Item]') AND i.name = N'UX_Item_CODIGO_CURTO')
    CREATE UNIQUE NONCLUSTERED INDEX UX_Item_CODIGO_CURTO ON [SIS].[Item] (CODIGO_CURTO) WHERE CODIGO_CURTO <> '';
GO
