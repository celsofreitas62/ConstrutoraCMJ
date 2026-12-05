/*******************************************************************************
  Pacote      : P30 - Sistema > Modulos e telas: motivo e historico, dependencias entre modulos (cascata), licenca ao ligar, tela so para usuarios de teste (SIS.Usuario.TESTADOR), aviso de telas novas esperando liberacao; banco continua 2.9 ate a P30d
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 05/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes 02a a 04i5 já rodados (banco 2.9).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/P30_Homologacao_Modulos.sql, 02c_Homologacao_SIS.sql e 02d.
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

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.Usuario.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[Usuario]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Usuários do sistema (seção 3.6).
                SENHA: o banco NUNCA recebe a senha. A API calcula o hash
                PBKDF2-SHA256 (salt aleatório por usuário, iterações do
                parâmetro SENHA_PBKDF2_ITERACOES) e grava hash + salt +
                iterações + algoritmo por SIS_Usuario_Senha_Gravar. No login a
                API lê esses dados (SIS_Usuario_Login_Obter), confere a senha
                digitada e informa o resultado (SIS_Usuario_Login_Processar).
                SENHA_HASH NULL = senha ainda não definida (não entra).
                TROCAR_SENHA = 1: obriga a trocar no próximo acesso.
                INTERNO = 1: usuário técnico SISTEMA (rotinas automáticas e
                migração); nunca faz login.
                Usuário não é apagado: desativa (ATIVO = 0).

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02b).
    v1.1 (15/11/2026) - Correção do CK_Usuario_LOGIN: login com "_" era
                        recusado; ajuste recria a restrição em banco já criado.
    v1.2 (05/12/2026) - P30: TESTADOR (usuário de teste: vê também as telas
                        ligadas "só para teste"; marcado na tela Sistema ›
                        Módulos e telas).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Usuario]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Usuario]
    (
        ID_USUARIO          INT             IDENTITY(1,1) NOT NULL,
        LOGIN               VARCHAR(40)     NOT NULL,
        NOME                NVARCHAR(100)   NOT NULL,
        EMAIL               NVARCHAR(200)   NOT NULL CONSTRAINT DF_Usuario_EMAIL              DEFAULT (N''),
        ID_PERFIL           INT             NOT NULL,
        SENHA_HASH          VARBINARY(64)   NULL,
        SENHA_SALT          VARBINARY(64)   NULL,
        SENHA_ITERACOES     INT             NOT NULL CONSTRAINT DF_Usuario_SENHA_ITERACOES    DEFAULT (0),
        SENHA_ALGORITMO     VARCHAR(30)     NOT NULL CONSTRAINT DF_Usuario_SENHA_ALGORITMO    DEFAULT (''),
        DT_SENHA            DATETIME2(0)    NULL,
        TROCAR_SENHA        BIT             NOT NULL CONSTRAINT DF_Usuario_TROCAR_SENHA       DEFAULT (1),
        TENTATIVAS_ERRADAS  SMALLINT        NOT NULL CONSTRAINT DF_Usuario_TENTATIVAS_ERRADAS DEFAULT (0),
        BLOQUEADO           BIT             NOT NULL CONSTRAINT DF_Usuario_BLOQUEADO          DEFAULT (0),
        DT_BLOQUEIO         DATETIME2(0)    NULL,
        DT_ULTIMO_LOGIN     DATETIME2(0)    NULL,
        INTERNO             BIT             NOT NULL CONSTRAINT DF_Usuario_INTERNO            DEFAULT (0),
        ATIVO               BIT             NOT NULL CONSTRAINT DF_Usuario_ATIVO              DEFAULT (1),
        DT_CRIACAO          DATETIME2(0)    NOT NULL CONSTRAINT DF_Usuario_DT_CRIACAO         DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO     NVARCHAR(100)   NOT NULL CONSTRAINT DF_Usuario_USUARIO_CRIACAO    DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO        DATETIME2(0)    NULL,
        USUARIO_ALTERACAO   NVARCHAR(100)   NULL,
        CONSTRAINT PK_Usuario        PRIMARY KEY CLUSTERED (ID_USUARIO),
        CONSTRAINT UQ_Usuario_LOGIN  UNIQUE (LOGIN),
        CONSTRAINT FK_Usuario_Perfil FOREIGN KEY (ID_PERFIL) REFERENCES [SIS].[Perfil] (ID_PERFIL),
        CONSTRAINT CK_Usuario_LOGIN  CHECK (LEN(LOGIN) >= 3 AND REPLACE(REPLACE(REPLACE(LOGIN, '.', ''), '_', ''), '-', '') NOT LIKE '%[^a-z0-9]%' COLLATE Latin1_General_BIN2),
        CONSTRAINT CK_Usuario_NOME   CHECK (NOME <> N'')
    );
END;
GO

-- Ajuste de banco criado com a v1.0 (CK_Usuario_LOGIN com o padrão defeituoso)
IF EXISTS (SELECT 1 FROM sys.check_constraints c
           WHERE c.name = N'CK_Usuario_LOGIN' AND c.parent_object_id = OBJECT_ID(N'[SIS].[Usuario]')
             AND c.definition NOT LIKE N'%replace%')
BEGIN
    ALTER TABLE [SIS].[Usuario] DROP CONSTRAINT CK_Usuario_LOGIN;
    ALTER TABLE [SIS].[Usuario] ADD CONSTRAINT CK_Usuario_LOGIN
        CHECK (LEN(LOGIN) >= 3 AND REPLACE(REPLACE(REPLACE(LOGIN, '.', ''), '_', ''), '-', '') NOT LIKE '%[^a-z0-9]%' COLLATE Latin1_General_BIN2);
END;
GO

-- P30 (v1.2): usuário de teste
IF COL_LENGTH(N'SIS.Usuario', N'TESTADOR') IS NULL
    ALTER TABLE [SIS].[Usuario] ADD TESTADOR BIT NOT NULL CONSTRAINT DF_Usuario_TESTADOR DEFAULT (0);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[SIS].[Usuario]') AND i.name = N'IX_Usuario_ID_PERFIL')
    CREATE NONCLUSTERED INDEX IX_Usuario_ID_PERFIL ON [SIS].[Usuario] (ID_PERFIL);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.Modulo_Dependencia.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[Modulo_Dependencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : De quais módulos cada módulo precisa para funcionar (P30, tela
                Sistema › Módulos e telas). Ex.: Bancos precisa do Financeiro,
                que precisa dos Cadastros.
                Regras (SIS.SIS_Habilitacao_Gravar):
                  - ligar um módulo exige os módulos de que ele precisa ligados
                    (ou liga junto, com confirmação);
                  - desligar um módulo de que outro ligado precisa é recusado
                    (ou desliga em cascata, com confirmação).
                Só carga (script Carga_SIS_Habilitacao.sql), nunca por tela.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Modulo_Dependencia]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Modulo_Dependencia]
    (
        ID_MODULO_DEPENDENCIA INT            IDENTITY(1,1) NOT NULL,
        ID_MODULO             INT            NOT NULL,
        ID_MODULO_REQUERIDO   INT            NOT NULL,
        ATIVO                 BIT            NOT NULL CONSTRAINT DF_Modulo_Dependencia_ATIVO           DEFAULT (1),
        DT_CRIACAO            DATETIME2(0)   NOT NULL CONSTRAINT DF_Modulo_Dependencia_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO       NVARCHAR(100)  NOT NULL CONSTRAINT DF_Modulo_Dependencia_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO          DATETIME2(0)   NULL,
        USUARIO_ALTERACAO     NVARCHAR(100)  NULL,
        CONSTRAINT PK_Modulo_Dependencia PRIMARY KEY CLUSTERED (ID_MODULO_DEPENDENCIA),
        CONSTRAINT FK_Modulo_Dependencia_Modulo    FOREIGN KEY (ID_MODULO)           REFERENCES [SIS].[Modulo] (ID_MODULO),
        CONSTRAINT FK_Modulo_Dependencia_Requerido FOREIGN KEY (ID_MODULO_REQUERIDO) REFERENCES [SIS].[Modulo] (ID_MODULO),
        CONSTRAINT UQ_Modulo_Dependencia_Par       UNIQUE (ID_MODULO, ID_MODULO_REQUERIDO),
        CONSTRAINT CK_Modulo_Dependencia_Diferente CHECK (ID_MODULO <> ID_MODULO_REQUERIDO)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.Habilitacao_Historico.sql
-- =============================================================================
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

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.vw_SIS_Permissao_Efetiva.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[vw_SIS_Permissao_Efetiva]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : O que cada usuário pode fazer de fato (uma linha por usuário +
                tela + ação permitida):
                  perfil nível 2 (administrador geral) -> todas as ações;
                  perfil nível 1 (administrador) -> todas, menos as telas
                    EXCLUSIVO_GERAL;
                  perfil comum: (ações do perfil + concessões 'C') -
                    retiradas 'R', nunca em tela EXCLUSIVO_GERAL.
                Só entram: usuário ativo, não bloqueado e não interno; perfil
                ativo; tela, ação e módulo ativos; módulo liberado na licença;
                módulo e tela HABILITADOS pelo administrador geral; tela
                "só para teste" só para usuário de teste e nível 2.
                Fonte única de permissão: fn_SIS_Tem_Permissao e
                SIS_Menu_Listar leem daqui.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02b).
    v1.1 (15/11/2026) - Dois níveis de administrador (NIVEL_ADMIN, EXCLUSIVO_GERAL).
    v1.2 (16/11/2026) - Módulo e tela precisam estar HABILITADOS (pedido 5).
    v1.3 (05/12/2026) - P30: tela ligada "só para teste" (SIS.Item.SO_TESTE)
                        entra só para o usuário de teste (SIS.Usuario.TESTADOR)
                        e para o administrador geral (nível 2).

  Homologação:
    -- SELECT * FROM SIS.vw_SIS_Permissao_Efetiva WHERE ID_USUARIO = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [SIS].[vw_SIS_Permissao_Efetiva]
AS
SELECT u.ID_USUARIO,
       ia.ID_ITEM_ACAO,
       i.ID_ITEM,
       i.CODIGO  AS ITEM_CODIGO,
       a.ID_ACAO,
       a.CODIGO  AS ACAO_CODIGO,
       m.ID_MODULO,
       m.CODIGO  AS MODULO_CODIGO
FROM SIS.Usuario u
INNER JOIN SIS.Perfil    p  ON p.ID_PERFIL  = u.ID_PERFIL
CROSS JOIN SIS.Item_Acao ia
INNER JOIN SIS.Item      i  ON i.ID_ITEM    = ia.ID_ITEM
INNER JOIN SIS.Acao      a  ON a.ID_ACAO    = ia.ID_ACAO
INNER JOIN SIS.Modulo    m  ON m.ID_MODULO  = i.ID_MODULO
WHERE u.ATIVO = 1
  AND u.BLOQUEADO = 0
  AND u.INTERNO = 0
  AND p.ATIVO = 1
  AND ia.ATIVO = 1
  AND i.ATIVO = 1
  AND a.ATIVO = 1
  AND m.ATIVO = 1
  AND m.LIBERADO_LICENCA = 1
  AND m.HABILITADO = 1
  AND i.HABILITADO = 1
  AND (i.SO_TESTE = 0 OR u.TESTADOR = 1 OR p.NIVEL_ADMIN = 2)
  AND (i.EXCLUSIVO_GERAL = 0 OR p.NIVEL_ADMIN = 2)
  AND (    p.NIVEL_ADMIN >= 1
       OR (    (   EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp
                           WHERE pp.ID_PERFIL = u.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO)
                OR EXISTS (SELECT 1 FROM SIS.Usuario_Permissao up
                           WHERE up.ID_USUARIO = u.ID_USUARIO AND up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO AND up.TIPO = 'C'))
           AND NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao up
                           WHERE up.ID_USUARIO = u.ID_USUARIO AND up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO AND up.TIPO = 'R')));
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Habilitacao_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Habilitacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Liga ou desliga um módulo ou uma tela para uso (pedido 5 do
                Celso; tela Sistema › Módulos e telas, P30): @Tipo 'MODULO'
                (código do módulo, ex.: FIN) ou 'TELA' (código do item, ex.:
                BANCO_CONCILIACAO).
                Regras:
                  - não desliga o que é protegido (módulo SIS e a tela
                    "Módulos e telas"), para o administrador geral nunca se
                    trancar fora;
                  - a licença manda: não liga módulo nem tela de módulo fora
                    da licença;
                  - dependências (SIS.Modulo_Dependencia): ligar um módulo
                    exige os módulos de que ele precisa; desligar um módulo de
                    que outro ligado precisa é recusado. Com @Cascata = 1 liga
                    (ou desliga) os outros junto;
                  - @SoTeste = 1 (só tela ligada): aparece só para os usuários
                    de teste (SIS.Usuario.TESTADOR) e para o nível 2;
                  - motivo obrigatório (parâmetro MODULOS_MOTIVO_OBRIGATORIO);
                    fica na linha (MOTIVO_HABILITACAO) e na auditoria;
                  - desligar só esconde: nenhum dado é apagado;
                  - cada mudança vai para SIS.Habilitacao_Historico (aba
                    Histórico), além da auditoria;
                  - tela nova ainda não revisada (DT_HABILITACAO vazia) pode
                    ser "mantida desligada": grava o motivo e sai do aviso de
                    telas novas.
                @Conferir = 1: não grava; devolve o que vai acontecer
                (AFETADOS em JSON, QTD_USUARIOS que perdem acesso) para a tela
                pedir a confirmação.
                Permissão: SIS_MODULO / ALTERAR (só o administrador geral).
                Devolve 1 linha: SUCESSO, MENSAGEM, PRECISA_CONFIRMAR,
                QTD_USUARIOS, AFETADOS (JSON: TIPO, CODIGO, NOME, EFEITO).

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (05/12/2026) - P30: licença conferida ao ligar, dependências entre
                        módulos (com cascata), só para teste, motivo
                        obrigatório, prévia (@Conferir), revisão de tela nova
                        ("manter desligada") e usuários afetados.

  Homologação (LOCAL): ver sql/testes/SIS/P30_Homologacao_Modulos.sql.
    -- EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = 2, @Tipo = 'MODULO', @Codigo = 'BANCO', @Habilitado = 0, @Conferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Habilitacao_Gravar]
    @IdUsuario   INT,
    @Tipo        VARCHAR(10),
    @Codigo      VARCHAR(40),
    @Habilitado  BIT,
    @SoTeste     BIT           = 0,
    @Motivo      NVARCHAR(400) = N'',
    @Cascata     BIT           = 0,
    @Conferir    BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[SIS].[SIS_Habilitacao_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @IdModulo     INT;
    DECLARE @IdItem       INT;
    DECLARE @NomeAlvo     NVARCHAR(80)  = N'';
    DECLARE @ModuloLic    BIT           = 0;
    DECLARE @ModuloHab    BIT           = 0;
    DECLARE @ModuloNome   NVARCHAR(60)  = N'';
    DECLARE @HabAtual     BIT           = 0;
    DECLARE @SoTesteAtual BIT           = 0;
    DECLARE @Revisado     BIT           = 1;
    DECLARE @QtdCascata   INT           = 0;
    DECLARE @ListaCascata NVARCHAR(400) = N'';
    DECLARE @QtdUsuarios  INT           = 0;
    DECLARE @Afetados     NVARCHAR(MAX) = N'[]';
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Linhas       INT           = 0;
    DECLARE @MotivoJunto  NVARCHAR(400);
    DECLARE @Saida TABLE (TIPO VARCHAR(10), CODIGO VARCHAR(40), NOME NVARCHAR(100), HAB_ANTES BIT, HAB_DEPOIS BIT,
                          TESTE_ANTES BIT, TESTE_DEPOIS BIT, MOTIVO NVARCHAR(400));

    BEGIN TRY
        DROP TABLE IF EXISTS #Mudanca;
        CREATE TABLE #Mudanca
        (
            TIPO       VARCHAR(10)   NOT NULL,
            ID         INT           NOT NULL,
            CODIGO     VARCHAR(40)   NOT NULL,
            NOME       NVARCHAR(80)  NOT NULL,
            HABILITADO BIT           NOT NULL,
            SO_TESTE   BIT           NOT NULL,
            PRINCIPAL  BIT           NOT NULL,
            EFEITO     NVARCHAR(200) NOT NULL
        );

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para ligar ou desligar módulos e telas.';

        SET @Usuario    = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @Tipo       = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Codigo     = UPPER(LTRIM(RTRIM(ISNULL(@Codigo, ''))));
        SET @Habilitado = ISNULL(@Habilitado, 0);
        SET @SoTeste    = CASE WHEN @Tipo = 'TELA' AND @Habilitado = 1 THEN ISNULL(@SoTeste, 0) ELSE 0 END;
        SET @Motivo     = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Cascata    = ISNULL(@Cascata, 0);
        SET @Conferir   = ISNULL(@Conferir, 0);

        IF @Recusa = N'' AND @Tipo NOT IN ('MODULO', 'TELA')
            SET @Recusa = N'Informe se é módulo ou tela.';

        IF @Recusa = N'' AND @Tipo = 'MODULO'
            SELECT @IdModulo = m.ID_MODULO, @NomeAlvo = m.NOME, @ModuloLic = m.LIBERADO_LICENCA, @ModuloHab = m.HABILITADO,
                   @ModuloNome = m.NOME, @HabAtual = m.HABILITADO, @Revisado = CASE WHEN m.DT_HABILITACAO IS NULL THEN 0 ELSE 1 END
            FROM SIS.Modulo m
            WHERE m.CODIGO = @Codigo AND m.ATIVO = 1;

        IF @Recusa = N'' AND @Tipo = 'TELA'
            SELECT @IdItem = i.ID_ITEM, @IdModulo = m.ID_MODULO, @NomeAlvo = i.NOME, @ModuloLic = m.LIBERADO_LICENCA,
                   @ModuloHab = m.HABILITADO, @ModuloNome = m.NOME, @HabAtual = i.HABILITADO, @SoTesteAtual = i.SO_TESTE,
                   @Revisado = CASE WHEN i.DT_HABILITACAO IS NULL THEN 0 ELSE 1 END
            FROM SIS.Item i
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
            WHERE i.CODIGO = @Codigo AND i.TIPO = 'TELA' AND i.ATIVO = 1;

        IF @Recusa = N'' AND @IdModulo IS NULL
            SET @Recusa = CASE WHEN @Tipo = 'MODULO' THEN N'Módulo não encontrado.' ELSE N'Tela não encontrada.' END;

        IF @Recusa = N'' AND ((@Tipo = 'MODULO' AND @Codigo = 'SIS') OR (@Tipo = 'TELA' AND @Codigo = 'SIS_MODULO'))
           AND (@Habilitado = 0 OR @SoTeste = 1)
            SET @Recusa = N'Este item é protegido: não pode ser desligado nem ficar só para teste.';

        IF @Recusa = N'' AND @Habilitado = 1 AND @ModuloLic = 0
            SET @Recusa = N'O módulo ' + @ModuloNome + N' não está na licença: não pode ser ligado.';

        IF @Recusa = N'' AND @Conferir = 0 AND @Motivo = N'' AND SIS.fn_SIS_Parametro_SN('MODULOS_MOTIVO_OBRIGATORIO') = 1
            SET @Recusa = N'Informe o motivo (fica no histórico).';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS BIT) AS PRECISA_CONFIRMAR,
                   CAST(0 AS INT) AS QTD_USUARIOS, CAST(N'[]' AS NVARCHAR(MAX)) AS AFETADOS;
            DROP TABLE IF EXISTS #Mudanca;
            RETURN;
        END;

        SET @EtapaAtual = 'Montagem das mudanças';
        INSERT INTO #Mudanca (TIPO, ID, CODIGO, NOME, HABILITADO, SO_TESTE, PRINCIPAL, EFEITO)
        VALUES (@Tipo, ISNULL(@IdItem, @IdModulo), @Codigo, @NomeAlvo, @Habilitado, @SoTeste, 1,
                CASE WHEN @Habilitado = @HabAtual AND @SoTeste = @SoTesteAtual THEN N'Continua como está'
                     WHEN @Habilitado = 0 THEN N'Desligado'
                     WHEN @SoTeste = 1 THEN N'Ligado só para teste'
                     ELSE N'Ligado para todos' END);

        -- Ligar módulo: módulos de que ele precisa (em cadeia) e que estão desligados
        IF @Tipo = 'MODULO' AND @Habilitado = 1
        BEGIN
            WITH Req AS
            (
                SELECT d.ID_MODULO_REQUERIDO AS ID_MODULO, 1 AS NIVEL
                FROM SIS.Modulo_Dependencia d WHERE d.ID_MODULO = @IdModulo AND d.ATIVO = 1
                UNION ALL
                SELECT d.ID_MODULO_REQUERIDO, r.NIVEL + 1
                FROM Req r INNER JOIN SIS.Modulo_Dependencia d ON d.ID_MODULO = r.ID_MODULO AND d.ATIVO = 1
                WHERE r.NIVEL < 10
            )
            INSERT INTO #Mudanca (TIPO, ID, CODIGO, NOME, HABILITADO, SO_TESTE, PRINCIPAL, EFEITO)
            SELECT DISTINCT 'MODULO', m.ID_MODULO, m.CODIGO, m.NOME, CAST(1 AS BIT), CAST(0 AS BIT), CAST(0 AS BIT),
                   CASE WHEN m.LIBERADO_LICENCA = 0 THEN N'Fora da licença' ELSE N'Ligado junto (é necessário)' END
            FROM Req r
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = r.ID_MODULO
            WHERE m.HABILITADO = 0 AND m.ATIVO = 1;

            IF EXISTS (SELECT 1 FROM #Mudanca x WHERE x.EFEITO = N'Fora da licença')
            BEGIN
                SELECT CAST(0 AS BIT) AS SUCESSO,
                       CAST(N'Não dá para ligar: precisa de módulo fora da licença (' +
                            ISNULL(STUFF((SELECT N', ' + x.NOME FROM #Mudanca x WHERE x.EFEITO = N'Fora da licença' FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'') + N').' AS NVARCHAR(400)) AS MENSAGEM,
                       CAST(0 AS BIT) AS PRECISA_CONFIRMAR, CAST(0 AS INT) AS QTD_USUARIOS, CAST(N'[]' AS NVARCHAR(MAX)) AS AFETADOS;
                DROP TABLE IF EXISTS #Mudanca;
                RETURN;
            END;
        END;

        -- Desligar módulo: módulos ligados que precisam dele (em cadeia)
        IF @Tipo = 'MODULO' AND @Habilitado = 0
        BEGIN
            WITH Dep AS
            (
                SELECT d.ID_MODULO, 1 AS NIVEL
                FROM SIS.Modulo_Dependencia d WHERE d.ID_MODULO_REQUERIDO = @IdModulo AND d.ATIVO = 1
                UNION ALL
                SELECT d.ID_MODULO, r.NIVEL + 1
                FROM Dep r INNER JOIN SIS.Modulo_Dependencia d ON d.ID_MODULO_REQUERIDO = r.ID_MODULO AND d.ATIVO = 1
                WHERE r.NIVEL < 10
            )
            INSERT INTO #Mudanca (TIPO, ID, CODIGO, NOME, HABILITADO, SO_TESTE, PRINCIPAL, EFEITO)
            SELECT DISTINCT 'MODULO', m.ID_MODULO, m.CODIGO, m.NOME, CAST(0 AS BIT), CAST(0 AS BIT), CAST(0 AS BIT), N'Desligado junto (precisa deste)'
            FROM Dep r
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = r.ID_MODULO
            WHERE m.HABILITADO = 1 AND m.ATIVO = 1 AND m.CODIGO <> 'SIS';
        END;

        SELECT @QtdCascata = COUNT(*) FROM #Mudanca x WHERE x.PRINCIPAL = 0;
        SET @ListaCascata = ISNULL(STUFF((SELECT N', ' + x.NOME FROM #Mudanca x WHERE x.PRINCIPAL = 0 ORDER BY x.NOME
                                          FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'');

        -- Usuários que perdem o acesso (hoje veem alguma tela que vai sumir para eles)
        SET @EtapaAtual = 'Usuários afetados';
        SELECT @QtdUsuarios = COUNT(DISTINCT v.ID_USUARIO)
        FROM SIS.vw_SIS_Permissao_Efetiva v
        INNER JOIN SIS.Usuario u ON u.ID_USUARIO = v.ID_USUARIO
        INNER JOIN SIS.Perfil  p ON p.ID_PERFIL  = u.ID_PERFIL
        WHERE v.ACAO_CODIGO = 'VER'
          AND (   v.ID_MODULO IN (SELECT x.ID FROM #Mudanca x WHERE x.TIPO = 'MODULO' AND x.HABILITADO = 0)
               OR (@Tipo = 'TELA' AND v.ID_ITEM = @IdItem AND (@Habilitado = 0 OR (@SoTeste = 1 AND u.TESTADOR = 0 AND p.NIVEL_ADMIN < 2))));

        SET @Afetados = ISNULL((SELECT x.TIPO, x.CODIGO, x.NOME, x.EFEITO, x.PRINCIPAL
                                FROM #Mudanca x ORDER BY x.PRINCIPAL DESC, x.NOME
                                FOR JSON PATH), N'[]');

        SET @Mensagem =
            CASE WHEN @Habilitado = @HabAtual AND @SoTeste = @SoTesteAtual AND @QtdCascata = 0
                 THEN CASE WHEN @Revisado = 0 THEN N'Fica como está; a tela sai do aviso de telas novas.' ELSE N'Nenhuma alteração.' END
                 WHEN @Habilitado = 1 AND @QtdCascata > 0 THEN N'Para ligar ' + @NomeAlvo + N' é preciso ligar junto: ' + @ListaCascata + N'.'
                 WHEN @Habilitado = 0 AND @QtdCascata > 0 THEN N'Desligar ' + @NomeAlvo + N' desliga junto: ' + @ListaCascata + N'.'
                 WHEN @Habilitado = 0 THEN @NomeAlvo + N' deixa de aparecer no menu. Nenhum dado é apagado.'
                 WHEN @SoTeste = 1 THEN @NomeAlvo + N' aparece só para os usuários de teste e o administrador geral.'
                 ELSE @NomeAlvo + N' aparece para quem tem permissão no perfil.' END
            + CASE WHEN @Habilitado = 1 AND @Tipo = 'TELA' AND @ModuloHab = 0
                   THEN N' Atenção: o módulo ' + @ModuloNome + N' está desligado; a tela só aparece quando ele for ligado.' ELSE N'' END
            + CASE WHEN @QtdUsuarios > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdUsuarios) + N' usuário(s) perdem o acesso.' ELSE N'' END;

        -- Prévia, ou cascata sem a confirmação
        IF @Conferir = 1 OR (@QtdCascata > 0 AND @Cascata = 0)
        BEGIN
            SELECT CAST(CASE WHEN @Conferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(LEFT(@Mensagem, 400) AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(CASE WHEN @QtdCascata > 0 OR @QtdUsuarios > 0 THEN 1 ELSE 0 END AS BIT) AS PRECISA_CONFIRMAR,
                   CAST(@QtdUsuarios AS INT) AS QTD_USUARIOS,
                   CAST(@Afetados AS NVARCHAR(MAX)) AS AFETADOS;
            DROP TABLE IF EXISTS #Mudanca;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @MotivoJunto = LEFT(N'Junto com ' + @NomeAlvo + N': ' + @Motivo, 400);

        BEGIN TRANSACTION;

            UPDATE m
               SET m.HABILITADO = x.HABILITADO,
                   m.MOTIVO_HABILITACAO = CASE WHEN x.PRINCIPAL = 1 THEN @Motivo ELSE @MotivoJunto END,
                   m.DT_HABILITACAO = @Agora, m.USUARIO_HABILITACAO = @Usuario,
                   m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            OUTPUT 'MODULO', inserted.CODIGO, inserted.NOME, deleted.HABILITADO, inserted.HABILITADO, CAST(0 AS BIT), CAST(0 AS BIT), inserted.MOTIVO_HABILITACAO
              INTO @Saida (TIPO, CODIGO, NOME, HAB_ANTES, HAB_DEPOIS, TESTE_ANTES, TESTE_DEPOIS, MOTIVO)
            FROM SIS.Modulo m
            INNER JOIN #Mudanca x ON x.TIPO = 'MODULO' AND x.ID = m.ID_MODULO
            WHERE m.HABILITADO <> x.HABILITADO OR m.DT_HABILITACAO IS NULL;
            SET @Linhas = @@ROWCOUNT;

            UPDATE i
               SET i.HABILITADO = x.HABILITADO, i.SO_TESTE = x.SO_TESTE,
                   i.MOTIVO_HABILITACAO = @Motivo,
                   i.DT_HABILITACAO = @Agora, i.USUARIO_HABILITACAO = @Usuario,
                   i.DT_ALTERACAO = @Agora, i.USUARIO_ALTERACAO = @Usuario
            OUTPUT 'TELA', inserted.CODIGO, inserted.NOME, deleted.HABILITADO, inserted.HABILITADO, deleted.SO_TESTE, inserted.SO_TESTE, inserted.MOTIVO_HABILITACAO
              INTO @Saida (TIPO, CODIGO, NOME, HAB_ANTES, HAB_DEPOIS, TESTE_ANTES, TESTE_DEPOIS, MOTIVO)
            FROM SIS.Item i
            INNER JOIN #Mudanca x ON x.TIPO = 'TELA' AND x.ID = i.ID_ITEM
            WHERE i.HABILITADO <> x.HABILITADO OR i.SO_TESTE <> x.SO_TESTE OR i.DT_HABILITACAO IS NULL;
            SET @Linhas = @Linhas + @@ROWCOUNT;

            INSERT INTO SIS.Habilitacao_Historico (DT_OPERACAO, USUARIO, TIPO, CODIGO, NOME, ACAO, MOTIVO, JUNTO_COM)
            SELECT @Agora, ISNULL(@Usuario, N''), s.TIPO, s.CODIGO, s.NOME,
                   CASE WHEN s.HAB_ANTES = 1 AND s.HAB_DEPOIS = 0 THEN 'DESLIGOU'
                        WHEN s.HAB_ANTES = 0 AND s.HAB_DEPOIS = 1 THEN CASE WHEN s.TESTE_DEPOIS = 1 THEN 'LIGOU_TESTE' ELSE 'LIGOU' END
                        WHEN s.TESTE_ANTES = 0 AND s.TESTE_DEPOIS = 1 THEN 'SO_TESTE'
                        WHEN s.TESTE_ANTES = 1 AND s.TESTE_DEPOIS = 0 THEN 'LIBEROU_TODOS'
                        ELSE 'REVISOU' END,
                   @Motivo,
                   CASE WHEN s.CODIGO = @Codigo AND s.TIPO = @Tipo THEN N'' ELSE LEFT(@NomeAlvo, 80) END
            FROM @Saida s;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 0 THEN N'Nenhuma alteração.'
                         ELSE LEFT(N'Gravado. ' + @Mensagem, 400) END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS BIT) AS PRECISA_CONFIRMAR,
               CAST(@QtdUsuarios AS INT) AS QTD_USUARIOS,
               CAST(@Afetados AS NVARCHAR(MAX)) AS AFETADOS;

        DROP TABLE IF EXISTS #Mudanca;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        DROP TABLE IF EXISTS #Mudanca;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a habilitação. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS BIT) AS PRECISA_CONFIRMAR, CAST(0 AS INT) AS QTD_USUARIOS, CAST(N'[]' AS NVARCHAR(MAX)) AS AFETADOS;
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
               x.ARQUIVO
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
-- Arquivo: sql/objetos/SIS/SIS.SIS_Habilitacao_Historico_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Habilitacao_Historico_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Aba Histórico da tela Sistema › Módulos e telas (P30): quem
                ligou, desligou, deixou "só para teste" ou revisou cada módulo
                e tela, e quem marcou ou desmarcou usuário de teste, com o
                motivo (SIS.Habilitacao_Historico), mais nova primeiro.
                @Dias: só os últimos N dias (0 = tudo); @Busca: no nome,
                código, usuário ou motivo. No máximo 1000 linhas.
                Permissão: SIS_MODULO / VER.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Habilitacao_Historico_Listar @IdUsuario = 2, @Dias = 30;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Habilitacao_Historico_Listar]
    @IdUsuario INT,
    @Dias      INT           = 0,
    @Busca     NVARCHAR(100) = N''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Habilitacao_Historico_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Desde      DATETIME2(0);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o histórico dos módulos.', 1;

        SET @Dias  = ISNULL(@Dias, 0);
        SET @Busca = LTRIM(RTRIM(ISNULL(@Busca, N'')));
        SET @Desde = CASE WHEN @Dias > 0 THEN DATEADD(DAY, -@Dias, CAST(CAST(SYSDATETIME() AS DATE) AS DATETIME2(0))) ELSE CAST('19000101' AS DATETIME2(0)) END;

        SET @EtapaAtual = 'Consulta';
        SELECT TOP (1000)
               h.DT_OPERACAO,
               h.USUARIO,
               CAST(CASE h.TIPO WHEN 'MODULO' THEN N'Módulo' WHEN 'TELA' THEN N'Tela' ELSE N'Usuário de teste' END AS NVARCHAR(30)) AS TIPO,
               h.CODIGO,
               h.NOME,
               CAST(CASE h.ACAO WHEN 'LIGOU'         THEN N'Ligou'
                                WHEN 'LIGOU_TESTE'   THEN N'Ligou só para teste'
                                WHEN 'DESLIGOU'      THEN N'Desligou'
                                WHEN 'SO_TESTE'      THEN N'Passou a ser só para teste'
                                WHEN 'LIBEROU_TODOS' THEN N'Liberou para todos'
                                WHEN 'REVISOU'       THEN N'Revisou (manteve como estava)'
                                WHEN 'MARCOU'        THEN N'Marcado como usuário de teste'
                                ELSE N'Deixou de ser usuário de teste' END AS NVARCHAR(60)) AS ACAO,
               h.ACAO AS ACAO_CODIGO,
               h.MOTIVO,
               h.JUNTO_COM
        FROM SIS.Habilitacao_Historico h WITH (NOLOCK)
        WHERE h.DT_OPERACAO >= @Desde
          AND (   @Busca = N''
               OR h.NOME    LIKE N'%' + @Busca + N'%'
               OR h.CODIGO  LIKE N'%' + @Busca + N'%'
               OR h.USUARIO LIKE N'%' + @Busca + N'%'
               OR h.MOTIVO  LIKE N'%' + @Busca + N'%')
        ORDER BY h.ID_HABILITACAO_HISTORICO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o histórico dos módulos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Testador_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Testador_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Cartão "Usuários de teste" da tela Sistema › Módulos e telas
                (P30): usuários ativos (não internos) com a marca TESTADOR.
                Usuário de teste vê também as telas ligadas "só para teste".
                O administrador geral (nível 2) vê sempre e não precisa ser
                marcado (PODE_MARCAR = 0).
                Permissão: SIS_MODULO / VER.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Testador_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Testador_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Testador_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os usuários de teste.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT u.ID_USUARIO,
               CAST(u.LOGIN AS VARCHAR(40))   AS LOGIN,
               CAST(u.NOME AS NVARCHAR(100))  AS NOME,
               CAST(p.NOME AS NVARCHAR(60))   AS PERFIL,
               p.NIVEL_ADMIN,
               u.TESTADOR,
               CAST(CASE WHEN p.NIVEL_ADMIN = 2 THEN 0 ELSE 1 END AS BIT) AS PODE_MARCAR,
               u.BLOQUEADO
        FROM SIS.Usuario u WITH (NOLOCK)
        INNER JOIN SIS.Perfil p WITH (NOLOCK) ON p.ID_PERFIL = u.ID_PERFIL
        WHERE u.ATIVO = 1
          AND u.INTERNO = 0
        ORDER BY u.TESTADOR DESC, u.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os usuários de teste. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Testador_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Testador_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Marca ou desmarca um usuário de teste (SIS.Usuario.TESTADOR,
                P30): ele passa a ver as telas ligadas "só para teste". A
                mudança fica na auditoria (aba Histórico da tela Sistema ›
                Módulos e telas) e em SIS.Habilitacao_Historico. Recusa
                usuário inativo, interno ou nível 2
                (este já vê tudo).
                Permissão: SIS_MODULO / ALTERAR.
                Devolve 1 linha: SUCESSO, MENSAGEM.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).

  Homologação (LOCAL): ver sql/testes/SIS/P30_Homologacao_Modulos.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Testador_Gravar]
    @IdUsuario     INT,
    @IdUsuarioAlvo INT,
    @Testador      BIT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Testador_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Nome       NVARCHAR(100) = N'';
    DECLARE @Nivel      TINYINT;
    DECLARE @Linhas     INT           = 0;
    DECLARE @Login      VARCHAR(40)   = '';

    BEGIN TRY
        SET @Testador = ISNULL(@Testador, 0);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para marcar usuários de teste.';

        IF @Recusa = N''
            SELECT @Nome = u.NOME, @Nivel = p.NIVEL_ADMIN, @Login = u.LOGIN
            FROM SIS.Usuario u
            INNER JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
            WHERE u.ID_USUARIO = @IdUsuarioAlvo AND u.ATIVO = 1 AND u.INTERNO = 0;

        IF @Recusa = N'' AND @Nivel IS NULL
            SET @Recusa = N'Usuário não encontrado ou desativado.';

        IF @Recusa = N'' AND @Nivel = 2
            SET @Recusa = N'O administrador geral já vê todas as telas; não precisa ser usuário de teste.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        BEGIN TRANSACTION;
            UPDATE u SET u.TESTADOR = @Testador, u.DT_ALTERACAO = SYSDATETIME(), u.USUARIO_ALTERACAO = @Usuario
            FROM SIS.Usuario u
            WHERE u.ID_USUARIO = @IdUsuarioAlvo AND u.TESTADOR <> @Testador;
            SET @Linhas = @@ROWCOUNT;

            IF @Linhas > 0
                INSERT INTO SIS.Habilitacao_Historico (USUARIO, TIPO, CODIGO, NOME, ACAO)
                VALUES (ISNULL(@Usuario, N''), 'TESTADOR', ISNULL(@Login, ''), ISNULL(@Nome, N''), CASE WHEN @Testador = 1 THEN 'MARCOU' ELSE 'DESMARCOU' END);
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 0 THEN N'Nenhuma alteração.'
                         WHEN @Testador = 1 THEN @Nome + N' agora vê também as telas ligadas só para teste.'
                         ELSE @Nome + N' deixou de ver as telas ligadas só para teste.' END AS NVARCHAR(400)) AS MENSAGEM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o usuário de teste. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Habilitacao_Pendentes_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Habilitacao_Pendentes_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Aviso "telas novas esperando liberação" (P30): telas que
                chegaram numa versão nova, nascem desligadas e ninguém
                revisou ainda (DT_HABILITACAO vazia), de módulo na licença.
                Só para o administrador geral (nível 2) e só com o parâmetro
                MODULOS_AVISO_TELAS_NOVAS = S; para os demais devolve a lista
                vazia (sem erro). A API ainda tira as telas que não existem no
                programa (em construção).
                A tela sai do aviso ao ser ligada ou "mantida desligada" na
                tela Sistema › Módulos e telas.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Habilitacao_Pendentes_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Habilitacao_Pendentes_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Habilitacao_Pendentes_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Consulta';
    DECLARE @Mostrar    BIT           = 0;

    BEGIN TRY
        IF SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) = 2 AND SIS.fn_SIS_Parametro_SN('MODULOS_AVISO_TELAS_NOVAS') = 1
            SET @Mostrar = 1;

        SELECT CAST(i.CODIGO AS VARCHAR(40))   AS CODIGO,
               CAST(i.NOME AS NVARCHAR(80))    AS NOME,
               CAST(m.NOME AS NVARCHAR(60))    AS MODULO_NOME,
               CAST(i.CAMINHO AS VARCHAR(200)) AS CAMINHO,
               i.DT_CRIACAO
        FROM SIS.Item i WITH (NOLOCK)
        INNER JOIN SIS.Modulo m WITH (NOLOCK) ON m.ID_MODULO = i.ID_MODULO
        WHERE @Mostrar = 1
          AND i.TIPO = 'TELA'
          AND i.ATIVO = 1
          AND i.HABILITADO = 0
          AND i.DT_HABILITACAO IS NULL
          AND m.ATIVO = 1
          AND m.LIBERADO_LICENCA = 1
        ORDER BY m.ORDEM_MENU, i.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as telas novas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Parâmetros de fábrica da base SIS. Só insere o que falta
                (PADRAO_SQL regra 39): valor já alterado pelo administrador
                nunca é sobrescrito. VALOR_PADRAO recebe o mesmo valor de
                fábrica. Cada etapa seguinte acrescenta os seus parâmetros
                (multa, juros, régua de cobrança...) neste arquivo.
                EDITAVEL_ADMIN = 0: só o instalador muda, por script.
                Depende de Carga_SIS_Modulo.sql.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (15/11/2026) - Etapa 02b: SENHA_PBKDF2_ITERACOES.
    v1.2 (15/11/2026) - Identidade visual por cliente: pasta, logomarcas e
                        cores (valores de fábrica = CMJ).
    v1.3 (16/11/2026) - Etapa 02d: e-mail (domínio interno, minutos preso),
                        pastas de backup e de atualizações.
    v1.4 (17/11/2026) - Etapa 03c: EMAIL_LOCAL_LIBERADOS (exceção controlada do
                        banco de teste, pedido do Celso) e SISTEMA_NOME
                        (nome do sistema por cliente, pedido do Celso: SisCMJ);
                        EMAIL_LOGO_MODO, EMAIL_LOGO_ENDERECO e
                        EMAIL_LOGO_NOME_ARQUIVO (como a logomarca vai no e-mail).
    v1.5 (20/11/2026) - Etapa 03d: EMAIL_RODAPE_CNPJ (CNPJ no rodapé dos e-mails
                        a clientes e terceiros; fábrica N, pedido do Celso).
    v1.6 (20/11/2026) - Etapa 03d: LOGIN_COMPUTADOR_TENTATIVAS e
                        LOGIN_COMPUTADOR_MINUTOS (limite de tentativas por computador).
    v1.7 (20/11/2026) - Etapa 03d: BACKUP_DIAS_MANTER, BACKUP_NUVEM_MANTER e os
                        avisos de atraso (BACKUP_HORAS_ALERTA_COMPLETO/_LOG,
                        BACKUP_DIAS_ALERTA_TESTE).
    v1.8 (20/11/2026) - Etapa 03d2: BACKUP_RESTAURACAO_MOTIVO_MINIMO (restauração
                        pela tela).
    v1.9 (22/11/2026) - Etapa 04a: SENHA_PROVISORIA_PADRAO e SENHA_PROVISORIA_HORAS
                        (botão Reiniciar senha da tela de Usuários; decisão do
                        Celso de 16/11/2026, PADRAO_TELAS regra 13).
    v2.0 (22/11/2026) - Etapa 04b (P20): LIXEIRA_ATIVA, LIXEIRA_DIAS_GUARDA (90),
                        LIXEIRA_AVISO_DIAS, LIXEIRA_AVISO_GRUPO e
                        LIXEIRA_LIMPEZA_ATIVA.
    v2.1 (23/11/2026) - Etapa 04c (P22): NOVIDADES_AVISO_ATIVO,
                        NOVIDADES_VERSOES_MAX (3), VERSAO_AVISO_EMAIL_ATIVO e
                        VERSAO_AVISO_GRUPO.
    v2.2 (25/11/2026) - Etapa 04d (P12, P10): PARCEIRO_ROTULO, PARCEIRO_ROTULO_PLURAL,
                        CEP_CONSULTA_ATIVA, CEP_URL_PRINCIPAL, CEP_URL_RESERVA,
                        CEP_CACHE_DIAS, CNPJ_CONSULTA_ATIVA, CNPJ_URL,
                        CONSULTA_TEMPO_LIMITE_SEG e COBRANCA_APTO_EXIGE_*.
    v2.3 (25/11/2026) - Etapa 04e: CENTRO_ENCERRADO_BLOQUEIA (lançamento novo em
                        centro de custo encerrado: S = bloqueia, N = só avisa) e
                        SELETOR_LIMITE (máximo de linhas nas escolhas com busca).
    v2.4 (25/11/2026) - Etapa 04f2a: FILTRO_SALVO_MAX (filtros salvos por
                        usuário em cada lista).
    v2.5 (28/11/2026) - Etapa P28b (instalação de teste na CMJ): AMBIENTE
                        (PRODUCAO ou TESTE; só o instalador muda),
                        AMBIENTE_TESTE_EMAILS (para onde vão todos os e-mails
                        no ambiente de teste) e AMBIENTE_TESTE_DICAS (dicas de
                        configuração nos e-mails do teste).
    v2.6 (05/12/2026) - P30 (Sistema › Módulos e telas): MODULOS_MOTIVO_OBRIGATORIO
                        e MODULOS_AVISO_TELAS_NOVAS.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN)
SELECT v.CHAVE, v.VALOR, v.VALOR, v.TIPO, v.DESCRICAO, m.ID_MODULO, v.EDITAVEL_ADMIN
FROM (VALUES
        (CAST('EMAIL_TESTE' AS VARCHAR(60)), CAST(N'celsofreitas62@gmail.com' AS NVARCHAR(4000)), CAST('EMAIL' AS VARCHAR(10)),
         CAST(N'Endereço que recebe TODOS os e-mails quando o sistema roda em modo teste (banco _LOCAL).' AS NVARCHAR(400)), CAST('SIS' AS VARCHAR(10)), CAST(0 AS BIT)),
        ('EMAIL_ADMIN_ALERTA', N'', 'EMAIL',
         N'Endereço que recebe os alertas técnicos (falha no envio de e-mail, rotina com erro). Vazio = sem alerta.', 'SIS', 1),
        ('EMAIL_TENTATIVAS_MAX', N'5', 'INTEIRO',
         N'Quantas vezes o serviço tenta reenviar um e-mail com falha temporária antes de desistir.', 'SIS', 1),
        ('SENHA_TAMANHO_MINIMO', N'8', 'INTEIRO',
         N'Quantidade mínima de caracteres da senha dos usuários.', 'SIS', 1),
        ('SENHA_TENTATIVAS_BLOQUEIO', N'5', 'INTEIRO',
         N'Tentativas de senha errada seguidas até o usuário ser bloqueado.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_TENTATIVAS', N'10', 'INTEIRO',
         N'Tentativas de login erradas seguidas, de um mesmo computador (com qualquer usuário), até ele ficar em espera. Mínimo 5.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_MINUTOS', N'15', 'INTEIRO',
         N'Minutos que o computador fica em espera depois de errar o login demais, e janela de contagem das tentativas.', 'SIS', 1),
        ('SESSAO_MINUTOS_INATIVIDADE', N'30', 'INTEIRO',
         N'Minutos sem uso até a sessão expirar e pedir login de novo.', 'SIS', 1),
        ('ANEXO_PASTA_RAIZ', N'C:\SistemaCMJ_Arquivos\Anexos', 'TEXTO',
         N'Pasta do servidor onde os anexos são gravados (o banco guarda só a referência).', 'SIS', 0),
        ('ANEXO_TAMANHO_MAX_MB', N'20', 'INTEIRO',
         N'Tamanho máximo de cada anexo, em MB.', 'SIS', 1),
        ('LOG_PASSO_DIAS_RETENCAO', N'90', 'INTEIRO',
         N'Dias que o log passo a passo das rotinas é guardado (mínimo 7). O log de erros não é apagado.', 'SIS', 1),
        ('SENHA_PBKDF2_ITERACOES', N'600000', 'INTEIRO',
         N'Iterações do PBKDF2-SHA256 usadas pela API ao gravar senha (mínimo aceito: 100000).', 'SIS', 0),
        ('IDENTIDADE_PASTA', N'C:\SistemaCMJ_Arquivos\Identidade', 'TEXTO',
         N'Pasta do servidor com os arquivos de identidade visual do cliente (logomarcas).', 'SIS', 0),
        ('EMPRESA_LOGO', N'logo.png', 'ARQUIVO',
         N'Logomarca vertical completa (documentos, contratos, telas grandes). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_HORIZONTAL', N'logo_horizontal.png', 'ARQUIVO',
         N'Logomarca horizontal (cabeçalho do sistema e dos relatórios). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_EMAIL', N'logo_email.png', 'ARQUIVO',
         N'Logomarca pequena do cabeçalho dos e-mails. Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_SIMBOLO', N'logo_simbolo.png', 'ARQUIVO',
         N'Só o símbolo da logomarca (menu recolhido, ícone). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_COR_PRINCIPAL', N'#D43414', 'COR',
         N'Cor principal do cliente: cabeçalhos do sistema, dos relatórios e dos e-mails informativos.', 'SIS', 1),
        ('EMPRESA_COR_SECUNDARIA', N'#A8A8A8', 'COR',
         N'Cor secundária do cliente (detalhes, linhas, textos de apoio).', 'SIS', 1),
        ('EMAIL_COR_ALERTA', N'#E65100', 'COR',
         N'Cor dos avisos de alerta (vencido, falha, divergência). Diferente da cor principal.', 'SIS', 1),
        ('EMAIL_COR_SUCESSO', N'#2E7D32', 'COR',
         N'Cor das confirmações (pagamento recebido, envio concluído).', 'SIS', 1),
        ('EMAIL_DOMINIO_INTERNO', N'', 'TEXTO',
         N'Domínio(s) do e-mail da empresa (ex.: cmj.com.br), separados por vírgula. Esses endereços saem pela conta interna; os demais pela externa. Vazio = todos pela interna.', 'SIS', 1),
        ('SISTEMA_NOME', N'SisCMJ', 'TEXTO',
         N'Nome do sistema mostrado nas telas, nos e-mails (rodapé e remetente) e nos relatórios. Só o administrador geral altera.', 'SIS', 0),
        ('EMAIL_LOGO_MODO', N'EMBUTIDA', 'TEXTO',
         N'Logomarca nos e-mails: EMBUTIDA (vai dentro do e-mail), ENDERECO (puxada do endereço público EMAIL_LOGO_ENDERECO, não aparece como anexo) ou SEM_IMAGEM (só a faixa colorida).', 'SIS', 0),
        ('EMAIL_LOGO_ENDERECO', N'', 'TEXTO',
         N'Endereço público (https://...) da logomarca, usado quando EMAIL_LOGO_MODO = ENDERECO.', 'SIS', 0),
        ('EMAIL_LOGO_NOME_ARQUIVO', N'CMJ.png', 'TEXTO',
         N'Nome com que a logomarca embutida aparece para quem recebe o e-mail (ex.: CMJ.png).', 'SIS', 0),
        ('EMAIL_LOCAL_LIBERADOS', N'', 'TEXTO',
         N'Só no banco de teste (_LOCAL): tipos de e-mail que saem para os destinatários reais em vez de irem para o EMAIL_TESTE, separados por vírgula (ex.: COMUNICADO). Vazio = todos desviados. Não tem efeito em produção.', 'SIS', 0),
        ('EMAIL_MINUTOS_PRESO', N'15', 'INTEIRO',
         N'Minutos que um e-mail pode ficar "processando" antes de voltar para a fila (serviço parou no meio). Mínimo 5.', 'SIS', 1),
        ('BACKUP_PASTA', N'C:\SistemaCMJ_Arquivos\Backup', 'TEXTO',
         N'Pasta do servidor onde ficam os backups do banco.', 'SIS', 0),
        ('BACKUP_PASTA_EXTERNA', N'', 'TEXTO',
         N'Pasta fora do servidor (disco externo ou pasta sincronizada com a nuvem) para onde os backups são copiados. Vazio = não copia.', 'SIS', 0),
        ('BACKUP_DIAS_MANTER', N'7', 'INTEIRO',
         N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados.', 'SIS', 0),
        ('BACKUP_NUVEM_MANTER', N'1', 'INTEIRO',
         N'Quantos backups completos ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA). 0 = não copia.', 'SIS', 0),
        ('BACKUP_HORAS_ALERTA_COMPLETO', N'26', 'INTEIRO',
         N'Avisa por e-mail se o último backup completo sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_HORAS_ALERTA_LOG', N'3', 'INTEIRO',
         N'Avisa por e-mail se o último backup do log (de hora em hora) sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_DIAS_ALERTA_TESTE', N'8', 'INTEIRO',
         N'Avisa por e-mail se o último teste de restauração sem erro tiver mais dias que isto.', 'SIS', 0),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', N'10', 'INTEIRO',
         N'Quantidade mínima de letras do motivo obrigatório ao pedir uma restauração de backup pela tela.', 'SIS', 0),
        ('ATUALIZACAO_PASTA', N'C:\SistemaCMJ_Arquivos\Atualizacoes', 'TEXTO',
         N'Pasta do servidor onde ficam os pacotes de atualização e o certificado usados pela tela Instalação e manutenção.', 'SIS', 0),
        ('EMAIL_RODAPE_CNPJ', N'N', 'SN',
         N'Mostrar o CNPJ da empresa no rodapé dos e-mails enviados a clientes e terceiros (S/N).', 'SIS', 1),
        ('CIDADE_PADRAO', N'Poços de Caldas', 'TEXTO',
         N'Cidade sugerida nos cadastros e nos documentos.', 'CAD', 1),
        ('SENHA_PROVISORIA_PADRAO', N'@12345', 'TEXTO',
         N'Senha provisória dada pelo botão Reiniciar senha da tela de Usuários. O usuário é obrigado a trocá-la no primeiro acesso.', 'SIS', 0),
        ('SENHA_PROVISORIA_HORAS', N'24', 'INTEIRO',
         N'Horas que a senha provisória vale. Passado esse tempo sem o usuário trocar, o login recusa e é preciso reiniciar a senha de novo. 0 = não vence. Não vale para o administrador geral.', 'SIS', 1),
        ('LIXEIRA_ATIVA', N'S', 'SN',
         N'S = o botão Excluir das telas manda o registro para a lixeira (recuperável). N = a lixeira fica desligada e só é possível desativar.', 'SIS', 1),
        ('LIXEIRA_DIAS_GUARDA', N'90', 'INTEIRO',
         N'Dias que um registro excluído fica na lixeira antes de ser apagado de vez (mínimo 1). Cada tela pode ter prazo próprio na configuração das tabelas; vazio = vale este.', 'SIS', 1),
        ('LIXEIRA_AVISO_DIAS', N'1', 'INTEIRO',
         N'Com quantos dias de antecedência o e-mail avisa o que será apagado de vez da lixeira. 0 = sem aviso.', 'SIS', 1),
        ('LIXEIRA_AVISO_GRUPO', N'LIXEIRA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do que será apagado da lixeira (tela Grupos de e-mail).', 'SIS', 1),
        ('LIXEIRA_LIMPEZA_ATIVA', N'S', 'SN',
         N'S = a rotina diária apaga de vez o que passou do prazo da lixeira. N = nada é apagado (o aviso continua saindo).', 'SIS', 1),
        ('NOVIDADES_AVISO_ATIVO', N'S', 'SN',
         N'S = depois de cada atualização, cada usuário vê uma vez a janela "O que há de novo" com as notas da versão. N = não mostra (as notas continuam em Sistema › Versões).', 'SIS', 1),
        ('NOVIDADES_VERSOES_MAX', N'3', 'INTEIRO',
         N'Quantas versões, no máximo, a janela "O que há de novo" mostra de uma vez (as mais novas); as outras ficam em Sistema › Versões.', 'SIS', 1),
        ('VERSAO_AVISO_EMAIL_ATIVO', N'S', 'SN',
         N'S = cada atualização concluída manda a nota da versão por e-mail ao grupo do parâmetro VERSAO_AVISO_GRUPO. N = não manda.', 'SIS', 1),
        ('VERSAO_AVISO_GRUPO', N'VERSAO_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe a nota da versão depois de cada atualização (tela Grupos de e-mail).', 'SIS', 1),
        ('PARCEIRO_ROTULO', N'Parceiro', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (singular). Ex.: Parceiro.', 'CAD', 0),
        ('PARCEIRO_ROTULO_PLURAL', N'Parceiros', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (plural). Ex.: Parceiros.', 'CAD', 0),
        ('CEP_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CEP, o servidor consulta o endereço na internet (ViaCEP; reserva BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CEP_URL_PRINCIPAL', N'https://viacep.com.br/ws/{cep}/json/', 'TEXTO',
         N'Endereço da consulta principal de CEP ({cep} = 8 dígitos). Formato de resposta do ViaCEP.', 'CAD', 0),
        ('CEP_URL_RESERVA', N'https://brasilapi.com.br/api/cep/v1/{cep}', 'TEXTO',
         N'Endereço da consulta de CEP usada quando a principal falha ({cep} = 8 dígitos). Formato da BrasilAPI. Vazio = sem reserva.', 'CAD', 0),
        ('CEP_CACHE_DIAS', N'180', 'INTEIRO',
         N'Dias que um endereço consultado fica guardado antes de consultar de novo na internet.', 'CAD', 1),
        ('CNPJ_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CNPJ, o servidor consulta razão social, nome fantasia, endereço e situação na Receita (BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CNPJ_URL', N'https://brasilapi.com.br/api/cnpj/v1/{cnpj}', 'TEXTO',
         N'Endereço da consulta de CNPJ ({cnpj} = 14 caracteres). Formato da BrasilAPI.', 'CAD', 0),
        ('CONSULTA_TEMPO_LIMITE_SEG', N'8', 'INTEIRO',
         N'Segundos de espera de cada consulta na internet (CEP, CNPJ) antes de desistir e deixar digitar à mão.', 'CAD', 0),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CPF ou CNPJ válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_ENDERECO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CEP, logradouro, número, bairro, cidade e UF.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_EMAIL', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige e-mail principal (ou de cobrança) válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_TELEFONE', N'N', 'SN',
         N'Cadastro apto para cobrança (boleto): exige celular ou telefone.', 'CAD', 1),
        ('CENTRO_ENCERRADO_BLOQUEIA', N'S', 'SN',
         N'Lançamento novo com data depois do encerramento do centro de custo (obra entregue): S = bloqueia; N = só avisa.', 'CAD', 1),
        ('SELETOR_LIMITE', N'50', 'INTEIRO',
         N'Máximo de linhas mostradas nas escolhas com busca (conta do plano, centro de custo, conta bancária).', 'CAD', 0),
        ('FILTRO_SALVO_MAX', N'20', 'INTEIRO',
         N'Quantos filtros salvos cada usuário pode ter em cada lista (ex.: "Vencidos da CMJ" em Contas a receber).', 'SIS', 1),
        ('AMBIENTE', N'PRODUCAO', 'TEXTO',
         N'PRODUCAO = sistema oficial. TESTE = instalação de teste (homologação): faixa "AMBIENTE DE TESTE" em todas as telas e todos os e-mails desviados para AMBIENTE_TESTE_EMAILS, com "[TESTE]" no assunto. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_EMAILS', N'', 'TEXTO',
         N'Só no AMBIENTE = TESTE: endereços que recebem TODOS os e-mails do sistema, no lugar dos destinatários reais (separados por ponto e vírgula). Vazio = vale o EMAIL_TESTE. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_DICAS', N'S', 'SN',
         N'Só no AMBIENTE = TESTE: S = cada e-mail traz no topo para quem iria em produção e as dicas do que pode ser configurado nele. N = só o aviso de teste.', 'SIS', 1),
        ('MODULOS_MOTIVO_OBRIGATORIO', N'S', 'SN',
         N'Tela Sistema › Módulos e telas: S = ligar, desligar ou deixar só para teste exige o motivo (fica no histórico). N = motivo opcional.', 'SIS', 0),
        ('MODULOS_AVISO_TELAS_NOVAS', N'S', 'SN',
         N'S = o administrador geral vê o aviso "telas novas esperando liberação" (telas que chegaram desligadas numa versão nova). N = sem aviso.', 'SIS', 0)
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, MODULO, EDITAVEL_ADMIN)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = v.CHAVE);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Habilitacao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de dependências entre módulos e revisão das telas (P30)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : (1) SIS.Modulo_Dependencia: de quais módulos cada módulo
                precisa (só inclui o que falta; nunca apaga o que já existe).
                (2) Telas e módulos que já estão ligados e nunca tiveram a
                decisão registrada (DT_HABILITACAO vazia) contam como
                revisados: não entram no aviso de telas novas. Roda depois de
                todas as cargas de itens (fim do MASTER), então o que nasce
                desligado numa versão nova continua no aviso.
                Pode rodar de novo sem efeito.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Modulo_Dependencia (ID_MODULO, ID_MODULO_REQUERIDO, USUARIO_CRIACAO)
SELECT m.ID_MODULO, r.ID_MODULO, N'instalacao'
FROM (VALUES
        (CAST('IMOB' AS VARCHAR(10)), CAST('CAD' AS VARCHAR(10))),
        ('FIN',   'CAD'),
        ('VENDA', 'IMOB'),
        ('VENDA', 'FIN'),
        ('COMP',  'FIN'),
        ('BANCO', 'FIN'),
        ('COBR',  'FIN'),
        ('COBR',  'BANCO'),
        ('OBRA',  'FIN'),
        ('GER',   'FIN')
     ) v (MODULO, REQUERIDO)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
INNER JOIN SIS.Modulo r ON r.CODIGO = v.REQUERIDO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Modulo_Dependencia d WHERE d.ID_MODULO = m.ID_MODULO AND d.ID_MODULO_REQUERIDO = r.ID_MODULO);
GO

UPDATE m
   SET m.DT_HABILITACAO = ISNULL(m.DT_ALTERACAO, m.DT_CRIACAO), m.USUARIO_HABILITACAO = N'instalacao'
FROM SIS.Modulo m
WHERE m.HABILITADO = 1
  AND m.DT_HABILITACAO IS NULL;
GO

UPDATE i
   SET i.DT_HABILITACAO = ISNULL(i.DT_ALTERACAO, i.DT_CRIACAO), i.USUARIO_HABILITACAO = N'instalacao'
FROM SIS.Item i
WHERE i.TIPO = 'TELA'
  AND i.HABILITADO = 1
  AND i.DT_HABILITACAO IS NULL;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do SIS
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas de configuração e
                segurança do SIS, gerando cada trigger com
                SIS.SIS_Auditoria_Trigger_Gerar (@Criar = 1). Pode rodar de
                novo: recria as triggers com a estrutura atual das tabelas.
                No MASTER fica na parte 8 (triggers). Cada etapa seguinte
                acrescenta aqui (ou na carga do seu bloco) as suas tabelas.
                Não auditadas (são registros, não cadastros): Log_Erro,
                Log_Passo, Login_Log, Sessao, Lote e a própria Auditoria.
                SIS.Usuario: não registra contador de tentativas nem último
                login (mudam a cada acesso); hash e salt da senha saem "***".

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (16/11/2026) - Etapa 02d: grupos de e-mail, rotinas (sem as colunas
                        de execução) e comandos. Filas e logs não são
                        auditados (têm histórico próprio).
    v1.2 (22/11/2026) - Etapa 04b (P20): SIS.Lixeira e SIS.Tabela_Config.
    v1.3 (05/12/2026) - P30: SIS.Modulo_Dependencia; SIS.Modulo, SIS.Item e
                        SIS.Usuario regeradas com as colunas novas
                        (habilitação, só teste, usuário de teste).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Parametro',         @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Modulo',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Item',              @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Acao',              @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Item_Acao',         @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Perfil',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Perfil_Permissao',  @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Usuario',           @Criar = 1,
     @CamposIgnorados = N'TENTATIVAS_ERRADAS,DT_ULTIMO_LOGIN', @CamposSigilosos = N'SENHA_HASH,SENHA_SALT';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Usuario_Permissao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Licenca',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Licenca_Empresa',   @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Anexo_Tipo',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Anexo',             @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Grupo_Email',       @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Grupo_Email_Destinatario', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Rotina',            @Criar = 1,
     @CamposIgnorados = N'PROXIMA_EXECUCAO,SOLICITADA_POR,EM_EXECUCAO,DT_INICIO_EXECUCAO,ULTIMA_EXECUCAO,ULTIMO_RESULTADO,ULTIMA_MENSAGEM';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Comando',           @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Lixeira',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Tabela_Config',     @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Modulo_Dependencia', @Criar = 1;
GO

PRINT N'Pacote p30 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
