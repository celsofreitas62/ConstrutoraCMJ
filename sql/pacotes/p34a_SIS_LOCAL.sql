/*******************************************************************************
  Pacote      : P34a - codigo curto das telas: SIS.Modulo.PREFIXO_TELA, SIS.Item.CODIGO_CURTO, SIS.Item_Ficha (fichas), SIS_Menu_Listar v1.1, SIS_Ficha_Listar, SIS_Modulo_Listar v1.3 e a carga central Carga_SIS_Tela_Codigo; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 07/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes anteriores ja rodados (P30 em diante).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/P34a_Homologacao_Codigo_Tela.sql e sql/testes/SIS/P30_Homologacao_Modulos.sql.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.Modulo.sql
-- =============================================================================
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

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.Item.sql
-- =============================================================================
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

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.Item_Ficha.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[Item_Ficha]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 07/12/2026
  Descrição   : Fichas do sistema (P34): telas abertas a partir de uma lista
                (ex.: ficha do lançamento, aberta por Contas a pagar ou a
                receber), que não estão no menu mas têm código curto próprio,
                na mesma numeração das telas do módulo (SIS.Item.CODIGO_CURTO).
                CAMINHO     : página da ficha (relativo ao wwwroot, sem "?").
                ITENS_LISTA : códigos de SIS.Item (TELA) que abrem a ficha,
                              separados por vírgula; a ficha vale para quem
                              tem VER em pelo menos uma delas. Vazio = qualquer
                              usuário logado (ex.: Minhas preferências).
                Criada e mantida só por carga (Carga_SIS_Tela_Codigo), nunca
                por tela. Ficha que deixar de existir fica ATIVO = 0 e o código
                continua ocupado (nunca reaproveitado).

  Changelog:
    v1.0 (07/12/2026) - Criação (P34, código curto das telas).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Item_Ficha]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Item_Ficha]
    (
        ID_ITEM_FICHA      INT            IDENTITY(1,1) NOT NULL,
        ID_MODULO          INT            NOT NULL,
        CODIGO_CURTO       VARCHAR(10)    NOT NULL,
        NOME               NVARCHAR(80)   NOT NULL,
        CAMINHO            VARCHAR(200)   NOT NULL,
        ITENS_LISTA        VARCHAR(400)   NOT NULL CONSTRAINT DF_Item_Ficha_ITENS_LISTA     DEFAULT (''),
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Item_Ficha_ATIVO           DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Item_Ficha_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Item_Ficha_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Item_Ficha              PRIMARY KEY CLUSTERED (ID_ITEM_FICHA),
        CONSTRAINT UQ_Item_Ficha_CODIGO_CURTO UNIQUE (CODIGO_CURTO),
        CONSTRAINT UQ_Item_Ficha_CAMINHO      UNIQUE (CAMINHO),
        CONSTRAINT FK_Item_Ficha_Modulo       FOREIGN KEY (ID_MODULO) REFERENCES [SIS].[Modulo] (ID_MODULO),
        CONSTRAINT CK_Item_Ficha_CODIGO_CURTO CHECK (CODIGO_CURTO LIKE '%[A-Z]-[0-9][0-9][0-9][0-9]' AND CODIGO_CURTO NOT LIKE '%[^A-Z0-9-]%'),
        CONSTRAINT CK_Item_Ficha_CAMINHO      CHECK (CAMINHO <> '' AND CAMINHO NOT LIKE '%?%'),
        CONSTRAINT CK_Item_Ficha_ITENS_LISTA  CHECK (ITENS_LISTA NOT LIKE '%[^A-Z0-9_,]%')
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Menu_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Menu_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Menu lateral em drill-down do usuário logado (seção 3 item 8):
                só módulos liberados na licença, só telas em que ele tem VER,
                e os agrupadores (MENU) que levam até elas.
                Uma linha por nó, já na ordem de exibição:
                  TIPO      : MODULO / MENU / TELA
                  CHAVE     : 'M<id>' (módulo) ou 'I<id>' (item)
                  CHAVE_PAI : '' (módulo), 'M<id>' ou 'I<id>'
                  NIVEL     : 0 = módulo, 1 = direto no módulo, 2...
                  ACOES     : ações permitidas na tela ("VER,INCLUIR,...")
                              para a tela esconder os botões não permitidos.
                  CODIGO_CURTO: código da tela para o usuário (P34, ex.:
                              FIN-0008); vazio em módulo e agrupador.
                Sem conferência de permissão: é o próprio menu do usuário.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02b).
    v1.1 (07/12/2026) - P34: coluna CODIGO_CURTO.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Menu_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Menu_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Menu_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissões';

    DROP TABLE IF EXISTS #Perm;
    DROP TABLE IF EXISTS #Arv;
    DROP TABLE IF EXISTS #Vis;

    BEGIN TRY
        SELECT v.ID_ITEM, v.ACAO_CODIGO, a.ORDEM
        INTO #Perm
        FROM SIS.vw_SIS_Permissao_Efetiva v
        INNER JOIN SIS.Acao a ON a.ID_ACAO = v.ID_ACAO
        WHERE v.ID_USUARIO = @IdUsuario;

        SET @EtapaAtual = 'Árvore do menu';
        WITH Arvore AS
        (
            SELECT i.ID_ITEM, 1 AS NIVEL,
                   CAST(RIGHT('00000' + CONVERT(VARCHAR(5), i.ORDEM), 5) + '.' + RIGHT('0000000000' + CONVERT(VARCHAR(10), i.ID_ITEM), 10) AS VARCHAR(400)) AS ORDEM_CAMINHO
            FROM SIS.Item i WITH (NOLOCK)
            WHERE i.ID_ITEM_PAI IS NULL
              AND i.ATIVO = 1
            UNION ALL
            SELECT c.ID_ITEM, a.NIVEL + 1,
                   CAST(a.ORDEM_CAMINHO + '/' + RIGHT('00000' + CONVERT(VARCHAR(5), c.ORDEM), 5) + '.' + RIGHT('0000000000' + CONVERT(VARCHAR(10), c.ID_ITEM), 10) AS VARCHAR(400))
            FROM SIS.Item c WITH (NOLOCK)
            INNER JOIN Arvore a ON a.ID_ITEM = c.ID_ITEM_PAI
            WHERE c.ATIVO = 1
        )
        SELECT ar.ID_ITEM, ar.NIVEL, ar.ORDEM_CAMINHO
        INTO #Arv
        FROM Arvore ar
        OPTION (MAXRECURSION 20);

        SET @EtapaAtual = 'Itens visíveis';
        WITH Visivel AS
        (
            SELECT i.ID_ITEM, i.ID_ITEM_PAI
            FROM SIS.Item i WITH (NOLOCK)
            INNER JOIN #Arv ar ON ar.ID_ITEM = i.ID_ITEM
            WHERE i.TIPO = 'TELA'
              AND EXISTS (SELECT 1 FROM #Perm p WHERE p.ID_ITEM = i.ID_ITEM AND p.ACAO_CODIGO = 'VER')
            UNION ALL
            SELECT pai.ID_ITEM, pai.ID_ITEM_PAI
            FROM SIS.Item pai WITH (NOLOCK)
            INNER JOIN Visivel v ON v.ID_ITEM_PAI = pai.ID_ITEM
            WHERE pai.ATIVO = 1
        )
        SELECT DISTINCT v.ID_ITEM
        INTO #Vis
        FROM Visivel v
        OPTION (MAXRECURSION 20);

        SET @EtapaAtual = 'Montagem';
        SELECT x.TIPO, x.CHAVE, x.CHAVE_PAI, x.CODIGO, x.NOME, x.CAMINHO, x.ICONE, x.NIVEL, x.ACOES, x.CODIGO_CURTO
        FROM (
                SELECT CAST('MODULO' AS VARCHAR(10))                               AS TIPO,
                       CAST('M' + CONVERT(VARCHAR(10), m.ID_MODULO) AS VARCHAR(12)) AS CHAVE,
                       CAST('' AS VARCHAR(12))                                     AS CHAVE_PAI,
                       CAST(m.CODIGO AS VARCHAR(40))                               AS CODIGO,
                       CAST(m.NOME AS NVARCHAR(80))                                AS NOME,
                       CAST('' AS VARCHAR(200))                                    AS CAMINHO,
                       m.ICONE                                                     AS ICONE,
                       0                                                           AS NIVEL,
                       CAST('' AS VARCHAR(400))                                    AS ACOES,
                       CAST('' AS VARCHAR(10))                                     AS CODIGO_CURTO,
                       CAST(RIGHT('00000' + CONVERT(VARCHAR(5), m.ORDEM_MENU), 5) + '.' + RIGHT('0000000000' + CONVERT(VARCHAR(10), m.ID_MODULO), 10) AS VARCHAR(500)) AS ORDEM_GERAL
                FROM SIS.Modulo m WITH (NOLOCK)
                WHERE EXISTS (SELECT 1 FROM #Vis v INNER JOIN SIS.Item i ON i.ID_ITEM = v.ID_ITEM WHERE i.ID_MODULO = m.ID_MODULO)
                UNION ALL
                SELECT CAST(i.TIPO AS VARCHAR(10)),
                       CAST('I' + CONVERT(VARCHAR(10), i.ID_ITEM) AS VARCHAR(12)),
                       CAST(CASE WHEN i.ID_ITEM_PAI IS NULL THEN 'M' + CONVERT(VARCHAR(10), i.ID_MODULO)
                                 ELSE 'I' + CONVERT(VARCHAR(10), i.ID_ITEM_PAI) END AS VARCHAR(12)),
                       CAST(i.CODIGO AS VARCHAR(40)),
                       CAST(i.NOME AS NVARCHAR(80)),
                       CAST(i.CAMINHO AS VARCHAR(200)),
                       i.ICONE,
                       ar.NIVEL,
                       CAST(ISNULL((SELECT STRING_AGG(CAST(p.ACAO_CODIGO AS VARCHAR(400)), ',') WITHIN GROUP (ORDER BY p.ORDEM)
                                    FROM #Perm p WHERE p.ID_ITEM = i.ID_ITEM), '') AS VARCHAR(400)),
                       CAST(i.CODIGO_CURTO AS VARCHAR(10)),
                       CAST(RIGHT('00000' + CONVERT(VARCHAR(5), m.ORDEM_MENU), 5) + '.' + RIGHT('0000000000' + CONVERT(VARCHAR(10), m.ID_MODULO), 10)
                            + '|' + ar.ORDEM_CAMINHO AS VARCHAR(500))
                FROM #Vis v
                INNER JOIN SIS.Item   i WITH (NOLOCK) ON i.ID_ITEM   = v.ID_ITEM
                INNER JOIN #Arv       ar              ON ar.ID_ITEM  = i.ID_ITEM
                INNER JOIN SIS.Modulo m WITH (NOLOCK) ON m.ID_MODULO = i.ID_MODULO
             ) x
        ORDER BY x.ORDEM_GERAL;

        DROP TABLE IF EXISTS #Perm;
        DROP TABLE IF EXISTS #Arv;
        DROP TABLE IF EXISTS #Vis;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Perm;
            DROP TABLE IF EXISTS #Arv;
            DROP TABLE IF EXISTS #Vis;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;

        THROW 50001, N'Não foi possível montar o menu. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Ficha_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Ficha_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 07/12/2026
  Descrição   : Fichas que o usuário logado pode abrir (P34: código curto da
                tela no caminho, na busca do topo e nos avisos). Vale a ficha
                cuja lista (SIS.Item_Ficha.ITENS_LISTA) o usuário vê (VER, pela
                mesma permissão efetiva do menu); lista vazia = todos.
                Uma linha por ficha:
                  CODIGO_CURTO, NOME, CAMINHO (página da ficha),
                  CAMINHO_LISTA (a primeira lista que ele vê, na ordem de
                  ITENS_LISTA; vazio quando a ficha não tem lista),
                  CODIGO_LISTA (código curto dessa lista).
                Sem conferência de permissão: é o próprio menu do usuário.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (07/12/2026) - Criação (P34a).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Ficha_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Ficha_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Ficha_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Listas que o usuário vê';

    DROP TABLE IF EXISTS #Lista;

    BEGIN TRY
        SELECT f.ID_ITEM_FICHA, i.CODIGO_CURTO AS CODIGO_LISTA, i.CAMINHO AS CAMINHO_LISTA,
               ROW_NUMBER() OVER (PARTITION BY f.ID_ITEM_FICHA ORDER BY CHARINDEX(',' + i.CODIGO + ',', ',' + f.ITENS_LISTA + ',')) AS POSICAO
        INTO #Lista
        FROM SIS.Item_Ficha f WITH (NOLOCK)
        CROSS APPLY STRING_SPLIT(f.ITENS_LISTA, ',') s
        INNER JOIN SIS.Item i WITH (NOLOCK) ON i.CODIGO = LTRIM(RTRIM(s.value)) AND i.TIPO = 'TELA' AND i.ATIVO = 1
        WHERE f.ATIVO = 1
          AND f.ITENS_LISTA <> ''
          AND EXISTS (SELECT 1 FROM SIS.vw_SIS_Permissao_Efetiva v
                      WHERE v.ID_USUARIO = @IdUsuario AND v.ID_ITEM = i.ID_ITEM AND v.ACAO_CODIGO = 'VER');

        SET @EtapaAtual = 'Montagem';
        SELECT CAST(f.CODIGO_CURTO AS VARCHAR(10))                   AS CODIGO_CURTO,
               CAST(f.NOME AS NVARCHAR(80))                          AS NOME,
               CAST(f.CAMINHO AS VARCHAR(200))                       AS CAMINHO,
               CAST(ISNULL(l.CAMINHO_LISTA, '') AS VARCHAR(200))     AS CAMINHO_LISTA,
               CAST(ISNULL(l.CODIGO_LISTA, '') AS VARCHAR(10))       AS CODIGO_LISTA
        FROM SIS.Item_Ficha f WITH (NOLOCK)
        LEFT JOIN #Lista l ON l.ID_ITEM_FICHA = f.ID_ITEM_FICHA AND l.POSICAO = 1
        WHERE f.ATIVO = 1
          AND (f.ITENS_LISTA = '' OR l.ID_ITEM_FICHA IS NOT NULL)
        ORDER BY f.CODIGO_CURTO;

        DROP TABLE IF EXISTS #Lista;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Lista;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;

        THROW 50001, N'Não foi possível listar as fichas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Modulo_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Modulo_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Tela "Módulos e telas" (exclusiva do administrador geral):
                a MESMA ÁRVORE do menu lateral (módulo > agrupadores > telas),
                só que completa: mostra também o que está desligado ou fora da
                licença, para o administrador geral ver o menu inteiro e ligar
                ou desligar cada parte.
                Uma linha por nó, já na ordem do menu, com a mesma chave do
                SIS_Menu_Listar (CHAVE / CHAVE_PAI / NIVEL), para a tela usar o
                mesmo componente de árvore:
                  TIPO           : MODULO / MENU / TELA
                  PODE_HABILITAR : 1 em módulo e tela (tem a chave liga/desliga);
                                   0 em agrupador (MENU), que só aparece se
                                   tiver tela em uso dentro
                  NA_LICENCA     : módulo liberado pela licença ativa
                  HABILITADO     : ligado pelo administrador geral
                  EM_USO         : aparece para os usuários (licença + módulo
                                   habilitado + tela habilitada)
                  PROTEGIDO      : não pode ser desligado (módulo SIS e a
                                   própria tela "Módulos e telas")
                  SO_TESTE       : tela ligada só para os usuários de teste
                  MOTIVO_HABILITACAO, DT_HABILITACAO, USUARIO_HABILITACAO:
                                   última decisão (vazio = nunca revisada)
                  PENDENTE       : tela nova esperando liberação (desligada,
                                   nunca revisada, módulo na licença)
                  QTD_USUARIOS   : usuários que veem hoje (tela: com VER nela;
                                   módulo: com VER em alguma tela dele)
                  PRECISA_DE, USADO_POR: módulos de que este precisa e que
                                   precisam dele (SIS.Modulo_Dependencia)
                  ARQUIVO        : página da tela (a API confere se existe)
                  CODIGO_CURTO   : código da tela para o usuário (P34, ex.: FIN-0008)
                Permissão: SIS_MODULO / VER.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c, pedido 5 do Celso).
    v1.1 (16/11/2026) - Mesma estrutura do menu (pedido do Celso): agrupadores
                        (MENU) também aparecem; CHAVE, CHAVE_PAI, NIVEL e
                        PODE_HABILITAR; NOME só do nó e CAMINHO com o caminho.
    v1.2 (05/12/2026) - P30: SO_TESTE, última decisão com motivo, PENDENTE,
                        QTD_USUARIOS, PRECISA_DE, USADO_POR e ARQUIVO.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Modulo_Listar @IdUsuario = 2;
    v1.3 (07/12/2026) - P34b: CODIGO_CURTO (última coluna).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Modulo_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Modulo_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os módulos.', 1;

        SET @EtapaAtual = 'Consulta';
        WITH Arvore AS
        (
            SELECT i.ID_ITEM, 1 AS NIVEL,
                   CAST(i.NOME AS NVARCHAR(400)) AS CAMINHO_NOME,
                   CAST(RIGHT('00000' + CONVERT(VARCHAR(5), i.ORDEM), 5) + '.' + RIGHT('0000000000' + CONVERT(VARCHAR(10), i.ID_ITEM), 10) AS VARCHAR(400)) AS ORDEM_CAMINHO
            FROM SIS.Item i WITH (NOLOCK)
            WHERE i.ID_ITEM_PAI IS NULL
              AND i.ATIVO = 1
            UNION ALL
            SELECT c.ID_ITEM, a.NIVEL + 1,
                   CAST(a.CAMINHO_NOME + N' > ' + c.NOME AS NVARCHAR(400)),
                   CAST(a.ORDEM_CAMINHO + '/' + RIGHT('00000' + CONVERT(VARCHAR(5), c.ORDEM), 5) + '.' + RIGHT('0000000000' + CONVERT(VARCHAR(10), c.ID_ITEM), 10) AS VARCHAR(400))
            FROM SIS.Item c WITH (NOLOCK)
            INNER JOIN Arvore a ON a.ID_ITEM = c.ID_ITEM_PAI
            WHERE c.ATIVO = 1
        )
        SELECT x.TIPO, x.CHAVE, x.CHAVE_PAI, x.NIVEL, x.CODIGO, x.NOME, x.CAMINHO, x.MODULO_CODIGO,
               x.EXCLUSIVO_GERAL, x.PODE_HABILITAR, x.NA_LICENCA, x.HABILITADO, x.EM_USO, x.PROTEGIDO,
               x.SO_TESTE,
               CAST(ISNULL(x.MOTIVO_HABILITACAO, N'') AS NVARCHAR(400)) AS MOTIVO_HABILITACAO,
               x.DT_HABILITACAO,
               CAST(ISNULL(x.USUARIO_HABILITACAO, N'') AS NVARCHAR(100)) AS USUARIO_HABILITACAO,
               CAST(CASE WHEN x.TIPO = 'TELA' AND x.HABILITADO = 0 AND x.DT_HABILITACAO IS NULL AND x.NA_LICENCA = 1 THEN 1 ELSE 0 END AS BIT) AS PENDENTE,
               CAST(ISNULL(CASE WHEN x.TIPO = 'TELA'
                                THEN (SELECT COUNT(DISTINCT v.ID_USUARIO) FROM SIS.vw_SIS_Permissao_Efetiva v
                                      WHERE v.ITEM_CODIGO = x.CODIGO AND v.ACAO_CODIGO = 'VER')
                                WHEN x.TIPO = 'MODULO'
                                THEN (SELECT COUNT(DISTINCT v.ID_USUARIO) FROM SIS.vw_SIS_Permissao_Efetiva v
                                      WHERE v.MODULO_CODIGO = x.CODIGO AND v.ACAO_CODIGO = 'VER') END, 0) AS INT) AS QTD_USUARIOS,
               CAST(CASE WHEN x.TIPO = 'MODULO'
                         THEN ISNULL(STUFF((SELECT N', ' + r.NOME FROM SIS.Modulo_Dependencia d WITH (NOLOCK)
                                            INNER JOIN SIS.Modulo mm WITH (NOLOCK) ON mm.ID_MODULO = d.ID_MODULO
                                            INNER JOIN SIS.Modulo r  WITH (NOLOCK) ON r.ID_MODULO = d.ID_MODULO_REQUERIDO
                                            WHERE mm.CODIGO = x.CODIGO AND d.ATIVO = 1 ORDER BY r.ORDEM_MENU
                                            FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'')
                         ELSE N'' END AS NVARCHAR(400)) AS PRECISA_DE,
               CAST(CASE WHEN x.TIPO = 'MODULO'
                         THEN ISNULL(STUFF((SELECT N', ' + mm.NOME FROM SIS.Modulo_Dependencia d WITH (NOLOCK)
                                            INNER JOIN SIS.Modulo mm WITH (NOLOCK) ON mm.ID_MODULO = d.ID_MODULO
                                            INNER JOIN SIS.Modulo r  WITH (NOLOCK) ON r.ID_MODULO = d.ID_MODULO_REQUERIDO
                                            WHERE r.CODIGO = x.CODIGO AND d.ATIVO = 1 ORDER BY mm.ORDEM_MENU
                                            FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'')
                         ELSE N'' END AS NVARCHAR(400)) AS USADO_POR,
               x.ARQUIVO,
               x.CODIGO_CURTO
        FROM (
                SELECT CAST('MODULO' AS VARCHAR(10))                                   AS TIPO,
                       CAST('M' + CONVERT(VARCHAR(10), m.ID_MODULO) AS VARCHAR(12))    AS CHAVE,
                       CAST('' AS VARCHAR(12))                                         AS CHAVE_PAI,
                       0                                                               AS NIVEL,
                       CAST(m.CODIGO AS VARCHAR(40))                                   AS CODIGO,
                       CAST(m.NOME AS NVARCHAR(80))                                    AS NOME,
                       CAST(m.NOME AS NVARCHAR(400))                                   AS CAMINHO,
                       m.CODIGO                                                        AS MODULO_CODIGO,
                       CAST(0 AS BIT)                                                  AS EXCLUSIVO_GERAL,
                       CAST(1 AS BIT)                                                  AS PODE_HABILITAR,
                       m.LIBERADO_LICENCA                                              AS NA_LICENCA,
                       m.HABILITADO,
                       CAST(CASE WHEN m.LIBERADO_LICENCA = 1 AND m.HABILITADO = 1 THEN 1 ELSE 0 END AS BIT) AS EM_USO,
                       CAST(CASE WHEN m.CODIGO = 'SIS' THEN 1 ELSE 0 END AS BIT)       AS PROTEGIDO,
                       CAST(0 AS BIT)                                                  AS SO_TESTE,
                       m.MOTIVO_HABILITACAO,
                       m.DT_HABILITACAO,
                       m.USUARIO_HABILITACAO,
                       CAST('' AS VARCHAR(200))                                        AS ARQUIVO,
                       CAST('' AS VARCHAR(10))                                         AS CODIGO_CURTO,
                       CAST(RIGHT('00000' + CONVERT(VARCHAR(5), m.ORDEM_MENU), 5) + '.' + RIGHT('0000000000' + CONVERT(VARCHAR(10), m.ID_MODULO), 10) AS VARCHAR(500)) AS ORDEM_GERAL
                FROM SIS.Modulo m WITH (NOLOCK)
                WHERE m.ATIVO = 1
                UNION ALL
                SELECT CAST(i.TIPO AS VARCHAR(10)),
                       CAST('I' + CONVERT(VARCHAR(10), i.ID_ITEM) AS VARCHAR(12)),
                       CAST(CASE WHEN i.ID_ITEM_PAI IS NULL THEN 'M' + CONVERT(VARCHAR(10), i.ID_MODULO)
                                 ELSE 'I' + CONVERT(VARCHAR(10), i.ID_ITEM_PAI) END AS VARCHAR(12)),
                       ar.NIVEL,
                       CAST(i.CODIGO AS VARCHAR(40)),
                       CAST(i.NOME AS NVARCHAR(80)),
                       CAST(m.NOME + N' > ' + ar.CAMINHO_NOME AS NVARCHAR(400)),
                       m.CODIGO,
                       i.EXCLUSIVO_GERAL,
                       CAST(CASE WHEN i.TIPO = 'TELA' THEN 1 ELSE 0 END AS BIT),
                       m.LIBERADO_LICENCA,
                       CAST(CASE WHEN i.TIPO = 'TELA' THEN i.HABILITADO ELSE 1 END AS BIT),
                       CAST(CASE WHEN i.TIPO = 'TELA'
                                 THEN CASE WHEN m.LIBERADO_LICENCA = 1 AND m.HABILITADO = 1 AND i.HABILITADO = 1 THEN 1 ELSE 0 END
                                 ELSE CASE WHEN m.LIBERADO_LICENCA = 1 AND m.HABILITADO = 1 THEN 1 ELSE 0 END
                            END AS BIT),
                       CAST(CASE WHEN i.CODIGO = 'SIS_MODULO' THEN 1 ELSE 0 END AS BIT),
                       CAST(CASE WHEN i.TIPO = 'TELA' THEN i.SO_TESTE ELSE 0 END AS BIT),
                       CAST(CASE WHEN i.TIPO = 'TELA' THEN i.MOTIVO_HABILITACAO ELSE N'' END AS NVARCHAR(400)),
                       CASE WHEN i.TIPO = 'TELA' THEN i.DT_HABILITACAO END,
                       CAST(CASE WHEN i.TIPO = 'TELA' THEN i.USUARIO_HABILITACAO ELSE N'' END AS NVARCHAR(100)),
                       CAST(i.CAMINHO AS VARCHAR(200)),
                       CAST(i.CODIGO_CURTO AS VARCHAR(10)),
                       CAST(RIGHT('00000' + CONVERT(VARCHAR(5), m.ORDEM_MENU), 5) + '.' + RIGHT('0000000000' + CONVERT(VARCHAR(10), m.ID_MODULO), 10)
                            + '|' + ar.ORDEM_CAMINHO AS VARCHAR(500))
                FROM Arvore ar
                INNER JOIN SIS.Item   i WITH (NOLOCK) ON i.ID_ITEM   = ar.ID_ITEM
                INNER JOIN SIS.Modulo m WITH (NOLOCK) ON m.ID_MODULO = i.ID_MODULO
                WHERE m.ATIVO = 1
             ) x
        ORDER BY x.ORDEM_GERAL
        OPTION (MAXRECURSION 20);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os módulos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Codigo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do código curto das telas (P34)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 07/12/2026
  Descrição   : Fonte ÚNICA do código curto de cada tela e ficha (prefixo do
                módulo + 4 dígitos, ex.: FIN-0036), pedido P34 do Celso, para
                os usuários se referirem a uma tela ("ponha um filtro de data
                na FIN-0008") e abrirem a tela pela busca do topo, como a
                transação do SAP.
                Regras:
                  - o código é FIXO: uma vez dado, nunca muda nem é
                    reaproveitado (tela ou ficha que sair fica desativada e
                    continua com ele); por isso a carga só preenche o que está
                    vazio e PARA com erro se o banco tiver outro código;
                  - numeração por módulo, na ordem do menu, com a ficha logo
                    depois da sua lista; tela nova recebe o próximo número
                    livre do módulo (o teste P34a mostra qual é);
                  - TODA tela nova (SIS.Item TIPO = 'TELA') e toda ficha nova
                    entram AQUI, no mesmo pacote que cria a tela: a
                    conferência do fim para a instalação se faltar código.
                Prefixos (SIS.Modulo.PREFIXO_TELA, só preenche vazio): CAD,
                IMB, VEN, FIN, COM, BCO (BANCO, decisão do Celso 07/12/2026),
                COB, OBR, GER, SIS.
                A tela MIG_CASOS só existe onde a migração roda; o código dela
                também é dado pela Carga_MIG_Tela_Casos (v1.1).
                No MASTER, vai depois de todas as cargas de telas (montar_master,
                ESPECIAL 9.8).

  Changelog:
    v1.0 (07/12/2026) - Criação (P34a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Prefixo das telas de cada módulo (só preenche o que está vazio). */
UPDATE m
   SET m.PREFIXO_TELA      = v.PREFIXO,
       m.DT_ALTERACAO      = SYSDATETIME(),
       m.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Modulo m
INNER JOIN (VALUES (CAST('CAD' AS VARCHAR(10)), CAST('CAD' AS VARCHAR(5))),
                   ('IMOB', 'IMB'), ('VENDA', 'VEN'), ('FIN', 'FIN'), ('COMP', 'COM'),
                   ('BANCO', 'BCO'), ('COBR', 'COB'), ('OBRA', 'OBR'), ('GER', 'GER'), ('SIS', 'SIS')
           ) v (MODULO, PREFIXO) ON v.MODULO = m.CODIGO
WHERE m.PREFIXO_TELA = '';
GO

/* 2. Telas do menu. */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Tela;
SELECT v.CODIGO, v.CODIGO_CURTO
INTO #Tela
FROM (VALUES
        -- Cadastros
        (CAST('CAD_EMPRESA' AS VARCHAR(40)), CAST('CAD-0001' AS VARCHAR(10))),
        ('CAD_PESSOA',          'CAD-0003'),
        ('CAD_PARCEIRO_TIPO',   'CAD-0005'),
        ('CAD_CENTRO_CUSTO',    'CAD-0006'),
        ('CAD_PLANO_CONTA',     'CAD-0008'),
        ('CAD_FERIADO',         'CAD-0009'),
        ('CAD_INDICE',          'CAD-0010'),
        -- Financeiro
        ('FIN_AGENDA',          'FIN-0001'),
        ('FIN_PAGAR',           'FIN-0002'),
        ('FIN_RECEBER',         'FIN-0003'),
        ('FIN_OCORRENCIA',      'FIN-0005'),
        ('FIN_REAJUSTE',        'FIN-0007'),
        ('FIN_LIVRO_CAIXA',     'FIN-0008'),
        ('FIN_PENDENCIA_TIPO',  'FIN-0009'),
        ('FIN_ARQUIVO_MORTO',   'FIN-0010'),
        -- Bancos
        ('BANCO_CONTA',         'BCO-0001'),
        ('BANCO_BANCO',         'BCO-0003'),
        ('BANCO_TRANSFERENCIA', 'BCO-0004'),
        ('BANCO_EXTRATO',       'BCO-0005'),
        ('BANCO_CAIXA',         'BCO-0006'),
        ('BANCO_CONCILIACAO',   'BCO-0007'),
        -- Sistema
        ('SIS_LICENCA',         'SIS-0001'),
        ('SIS_PARAMETRO',       'SIS-0002'),
        ('SIS_PARAMETRO_USO',   'SIS-0003'),
        ('SIS_MODULO',          'SIS-0004'),
        ('SIS_ROTINA',          'SIS-0005'),
        ('SIS_INSTALACAO',      'SIS-0006'),
        ('SIS_AJUDA_GERAL',     'SIS-0007'),
        ('SIS_USUARIO',         'SIS-0008'),
        ('SIS_PERFIL',          'SIS-0010'),
        ('SIS_GRUPO_EMAIL',     'SIS-0012'),
        ('SIS_EMAIL_FILA',      'SIS-0013'),
        ('SIS_COMUNICADO',      'SIS-0014'),
        ('SIS_LOG_ERRO',        'SIS-0015'),
        ('SIS_AUDITORIA',       'SIS-0016'),
        ('SIS_LOTE',            'SIS-0017'),
        ('SIS_LIXEIRA',         'SIS-0018'),
        ('SIS_VERSOES',         'SIS-0019'),
        ('SIS_BACKUP',          'SIS-0020'),
        ('MIG_CASOS',           'SIS-0021')
     ) v (CODIGO, CODIGO_CURTO);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), i.CODIGO + ' (' + i.CODIGO_CURTO + ' no banco, ' + t.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Tela t
INNER JOIN SIS.Item i ON i.CODIGO = t.CODIGO
WHERE i.CODIGO_CURTO <> '' AND i.CODIGO_CURTO <> t.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Tela;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

UPDATE i
   SET i.CODIGO_CURTO      = t.CODIGO_CURTO,
       i.DT_ALTERACAO      = SYSDATETIME(),
       i.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item i
INNER JOIN #Tela t ON t.CODIGO = i.CODIGO
WHERE i.CODIGO_CURTO = ''
  AND i.TIPO = 'TELA';

DROP TABLE IF EXISTS #Tela;
GO

/* 3. Fichas (abertas pela lista; não estão no menu). */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Ficha;
SELECT v.MODULO, v.CODIGO_CURTO, v.NOME, v.CAMINHO, v.ITENS_LISTA
INTO #Ficha
FROM (VALUES
        (CAST('CAD' AS VARCHAR(10)), CAST('CAD-0002' AS VARCHAR(10)), CAST(N'Ficha da empresa' AS NVARCHAR(80)), CAST('cad/empresa.html' AS VARCHAR(200)), CAST('CAD_EMPRESA' AS VARCHAR(400))),
        ('CAD',   'CAD-0004', N'Ficha do parceiro',          'cad/pessoa.html',       'CAD_PESSOA'),
        ('CAD',   'CAD-0007', N'Ficha do centro de custo',   'cad/centro-custo.html', 'CAD_CENTRO_CUSTO'),
        ('FIN',   'FIN-0004', N'Ficha do lançamento',        'fin/lancamento.html',   'FIN_PAGAR,FIN_RECEBER'),
        ('FIN',   'FIN-0006', N'Ficha da ocorrência mensal', 'fin/ocorrencia.html',   'FIN_OCORRENCIA'),
        ('BANCO', 'BCO-0002', N'Ficha da conta bancária',    'banco/conta.html',      'BANCO_CONTA'),
        ('SIS',   'SIS-0009', N'Ficha do usuário',           'sis/usuario.html',      'SIS_USUARIO'),
        ('SIS',   'SIS-0011', N'Ficha do perfil',            'sis/perfil.html',       'SIS_PERFIL'),
        ('SIS',   'SIS-0022', N'Minhas preferências',        'sis/preferencias.html', '')
     ) v (MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), f.CAMINHO + ' (' + f.CODIGO_CURTO + ' no banco, ' + x.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Ficha x
INNER JOIN SIS.Item_Ficha f ON f.CAMINHO = x.CAMINHO
WHERE f.CODIGO_CURTO <> x.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Ficha;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

INSERT INTO SIS.Item_Ficha (ID_MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA, USUARIO_CRIACAO)
SELECT m.ID_MODULO, x.CODIGO_CURTO, x.NOME, x.CAMINHO, x.ITENS_LISTA, N'carga P34'
FROM #Ficha x
INNER JOIN SIS.Modulo m ON m.CODIGO = x.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CAMINHO = x.CAMINHO);

UPDATE f
   SET f.NOME              = x.NOME,
       f.ITENS_LISTA       = x.ITENS_LISTA,
       f.ATIVO             = 1,
       f.DT_ALTERACAO      = SYSDATETIME(),
       f.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item_Ficha f
INNER JOIN #Ficha x ON x.CAMINHO = f.CAMINHO
WHERE f.NOME <> x.NOME OR f.ITENS_LISTA <> x.ITENS_LISTA OR f.ATIVO = 0;

DROP TABLE IF EXISTS #Ficha;
GO

/* 4. Conferência: toda tela com código, prefixo certo, nenhum código repetido. */
DECLARE @Falta NVARCHAR(2000) = N'';

SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), i.CODIGO), N', '), N'')
FROM SIS.Item i
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CODIGO_CURTO = '';
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: tela sem código curto (incluir na carga): ' + @Falta;
    THROW 50001, @Falta, 1;
END;

WITH Codigos AS
(
    SELECT i.ID_MODULO, i.CODIGO_CURTO, CAST(i.CODIGO AS VARCHAR(200)) AS ORIGEM FROM SIS.Item i WHERE i.CODIGO_CURTO <> ''
    UNION ALL
    SELECT f.ID_MODULO, f.CODIGO_CURTO, f.CAMINHO FROM SIS.Item_Ficha f
)
SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), c.ORIGEM + ' = ' + c.CODIGO_CURTO), N', '), N'')
FROM Codigos c
INNER JOIN SIS.Modulo m ON m.ID_MODULO = c.ID_MODULO
WHERE m.PREFIXO_TELA = ''
   OR c.CODIGO_CURTO NOT LIKE m.PREFIXO_TELA + '-[0-9][0-9][0-9][0-9]'
   OR (SELECT COUNT(*) FROM Codigos d WHERE d.CODIGO_CURTO = c.CODIGO_CURTO) > 1;
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: código curto repetido ou fora do prefixo do módulo: ' + @Falta;
    THROW 50001, @Falta, 1;
END;
GO

PRINT N'Pacote p34a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
