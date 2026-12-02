/*******************************************************************************
  Pacote      : 04i - conciliacao pelo OFX: importacao do extrato (conta identificada pelo arquivo, arquivo e linhas repetidos recusados), conciliacao automatica (par unico dos dois lados), confirmar/desfazer/ignorar, aceitar as de alta confianca, devolucao em par, estorno de baixa conciliada travado, lancar pela linha (04i4), tela BANCO_CONCILIACAO e parametros; banco continua 2.8 ate a publicacao
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 02/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes 02a a p28d já rodados (banco 2.8).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/local/04i_Habilitar_Conciliacao_LOCAL.sql, sql/testes/BANCO/04i1_Homologacao_Importar_OFX.sql, 04i2_Homologacao_Conciliacao.sql e 04i4_Homologacao_Lancar_Regras.sql.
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
-- Arquivo: sql/objetos/BANCO/BANCO.Extrato_Arquivo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[Extrato_Arquivo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Cada arquivo de extrato (OFX) importado. O HASH impede importar o
                mesmo arquivo duas vezes. Mês sem movimento não tem arquivo (não é
                erro). Pedido do Celso, 17/11/2026; leitura e tela na fase 4.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (30/11/2026) - Etapa 04i1: BANCO_OFX, AGENCIA_OFX e CONTA_OFX (como
                        vieram no arquivo, para conferência), DT_SALDO_FINAL
                        (data do saldo informado pelo banco), SALDO_SISTEMA
                        (saldo do sistema nessa data, na hora da importação)
                        e ORIGEM (ENVIO = escolhido na tela, PASTA = lido da
                        pasta do OFX da empresa).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Extrato_Arquivo]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Extrato_Arquivo]
    (
        ID_EXTRATO_ARQUIVO  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONTA            INT            NOT NULL,
        NOME_ARQUIVO        NVARCHAR(260)  NOT NULL,
        HASH_SHA256         VARCHAR(64)    NOT NULL,
        DT_INICIO           DATE           NULL,
        DT_FIM              DATE           NULL,
        SALDO_FINAL         DECIMAL(18,2)  NULL,
        QTD_LINHAS          INT            NOT NULL CONSTRAINT DF_Extrato_Arquivo_QTD_LINHAS DEFAULT (0),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Extrato_Arquivo_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Extrato_Arquivo_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Extrato_Arquivo       PRIMARY KEY CLUSTERED (ID_EXTRATO_ARQUIVO),
        CONSTRAINT UQ_Extrato_Arquivo_HASH  UNIQUE (HASH_SHA256),
        CONSTRAINT FK_Extrato_Arquivo_Conta FOREIGN KEY (ID_CONTA) REFERENCES [BANCO].[Conta] (ID_CONTA)
    );
END;
GO

-- v1.1 (04i1): dados de conferência da importação
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'BANCO_OFX') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD BANCO_OFX VARCHAR(10) NOT NULL CONSTRAINT DF_Extrato_Arquivo_BANCO_OFX DEFAULT ('');
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'AGENCIA_OFX') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD AGENCIA_OFX VARCHAR(20) NOT NULL CONSTRAINT DF_Extrato_Arquivo_AGENCIA_OFX DEFAULT ('');
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'CONTA_OFX') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD CONTA_OFX VARCHAR(30) NOT NULL CONSTRAINT DF_Extrato_Arquivo_CONTA_OFX DEFAULT ('');
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'DT_SALDO_FINAL') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD DT_SALDO_FINAL DATE NULL;
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'SALDO_SISTEMA') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD SALDO_SISTEMA DECIMAL(18,2) NULL;
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'ORIGEM') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD ORIGEM VARCHAR(10) NOT NULL CONSTRAINT DF_Extrato_Arquivo_ORIGEM DEFAULT ('ENVIO');
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.Extrato_Linha.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[Extrato_Linha]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Linhas do extrato OFX. FITID (identificador do banco) é único
                por conta. VALOR: positivo entrou, negativo saiu. SITUACAO: PENDENTE
                (sem par no sistema), CONCILIADA (ligada a um BANCO.Movimento) ou
                IGNORADA (decisão do usuário).

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (30/11/2026) - Etapa 04i1: MOTIVO, DT_SITUACAO e USUARIO_SITUACAO
                        (quem e por que conciliou, desfez ou ignorou; a
                        tabela não tem trigger de auditoria porque as
                        linhas vêm do arquivo do banco). Linha anterior ao
                        saldo inicial da conta já entra IGNORADA, com o
                        motivo.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Extrato_Linha]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Extrato_Linha]
    (
        ID_EXTRATO_LINHA    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_EXTRATO_ARQUIVO  BIGINT         NOT NULL,
        ID_CONTA            INT            NOT NULL,
        FITID               VARCHAR(100)   NOT NULL,
        DT_LANCAMENTO       DATE           NOT NULL,
        VALOR               DECIMAL(18,2)  NOT NULL,
        TIPO_OFX            VARCHAR(20)    NOT NULL CONSTRAINT DF_Extrato_Linha_TIPO_OFX  DEFAULT (''),
        DOCUMENTO           NVARCHAR(40)   NOT NULL CONSTRAINT DF_Extrato_Linha_DOCUMENTO DEFAULT (N''),
        HISTORICO           NVARCHAR(255)  NOT NULL CONSTRAINT DF_Extrato_Linha_HISTORICO DEFAULT (N''),
        SITUACAO            VARCHAR(10)    NOT NULL CONSTRAINT DF_Extrato_Linha_SITUACAO  DEFAULT ('PENDENTE'),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Extrato_Linha_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Extrato_Linha_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Extrato_Linha          PRIMARY KEY CLUSTERED (ID_EXTRATO_LINHA),
        CONSTRAINT UQ_Extrato_Linha_FITID    UNIQUE (ID_CONTA, FITID),
        CONSTRAINT FK_Extrato_Linha_Arquivo  FOREIGN KEY (ID_EXTRATO_ARQUIVO) REFERENCES [BANCO].[Extrato_Arquivo] (ID_EXTRATO_ARQUIVO),
        CONSTRAINT FK_Extrato_Linha_Conta    FOREIGN KEY (ID_CONTA) REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Extrato_Linha_SITUACAO CHECK (SITUACAO IN ('PENDENTE', 'CONCILIADA', 'IGNORADA'))
    );
    CREATE INDEX IX_Extrato_Linha_CONTA_DATA ON [BANCO].[Extrato_Linha] (ID_CONTA, DT_LANCAMENTO, SITUACAO);
END;
GO

-- v1.1 (04i1): decisão sobre a linha
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'MOTIVO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD MOTIVO NVARCHAR(400) NOT NULL CONSTRAINT DF_Extrato_Linha_MOTIVO DEFAULT (N'');
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'DT_SITUACAO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD DT_SITUACAO DATETIME2(0) NULL;
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'USUARIO_SITUACAO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD USUARIO_SITUACAO NVARCHAR(100) NULL;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.Conta.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[Conta]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Contas da empresa: corrente, poupança, aplicação, CAIXA (dinheiro) e
                PERMUTA (quitação sem dinheiro). Conta de banco exige o banco; caixa e
                permuta não. SALDO_INICIAL + DT_SALDO_INICIAL: saldo de abertura.
                CONCILIA: entra na conciliação; MOSTRA_SALDO: aparece no resumo de
                saldos e no fluxo de caixa. Dados de cobrança do Sicredi ficam no COBR.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 03a).
    v1.1 (22/11/2026) - Etapa 04b (P20): DT_EXCLUSAO e USUARIO_EXCLUSAO
                        (lixeira: preenchidas = registro na lixeira).
    v1.2 (02/12/2026) - Etapa 04i4: ID_PESSOA_PADRAO (parceiro que já vem
                        escolhido ao lançar uma linha do extrato sem regra,
                        normalmente o próprio banco, para tarifas e IOF).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Conta]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Conta]
    (
        ID_CONTA            INT            IDENTITY(1,1) NOT NULL,
        ID_EMPRESA          INT            NOT NULL,
        DESCRICAO           NVARCHAR(60)   NOT NULL,
        TIPO                VARCHAR(10)    NOT NULL,
        ID_BANCO            INT            NULL,
        AGENCIA             VARCHAR(10)    NOT NULL CONSTRAINT DF_Conta_AGENCIA            DEFAULT (''),
        AGENCIA_DV          VARCHAR(2)     NOT NULL CONSTRAINT DF_Conta_AGENCIA_DV         DEFAULT (''),
        NUMERO              VARCHAR(20)    NOT NULL CONSTRAINT DF_Conta_NUMERO             DEFAULT (''),
        NUMERO_DV           VARCHAR(2)     NOT NULL CONSTRAINT DF_Conta_NUMERO_DV          DEFAULT (''),
        LIMITE_CREDITO      DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Conta_LIMITE_CREDITO     DEFAULT (0),
        SALDO_INICIAL       DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Conta_SALDO_INICIAL      DEFAULT (0),
        DT_SALDO_INICIAL    DATE           NULL,
        CONCILIA            BIT            NOT NULL CONSTRAINT DF_Conta_CONCILIA           DEFAULT (0),
        MOSTRA_SALDO        BIT            NOT NULL CONSTRAINT DF_Conta_MOSTRA_SALDO       DEFAULT (1),
        CONTA_CONTABIL_REF  VARCHAR(30)    NOT NULL CONSTRAINT DF_Conta_CONTA_CONTABIL_REF DEFAULT (''),
        ORDEM               SMALLINT       NOT NULL CONSTRAINT DF_Conta_ORDEM              DEFAULT (0),
        ATIVO               BIT            NOT NULL CONSTRAINT DF_Conta_ATIVO              DEFAULT (1),
        CODIGO_ACCESS       INT            NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Conta_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Conta_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Conta               PRIMARY KEY CLUSTERED (ID_CONTA),
        CONSTRAINT UQ_Conta_DESCRICAO     UNIQUE (ID_EMPRESA, DESCRICAO),
        CONSTRAINT FK_Conta_Empresa       FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Conta_Banco         FOREIGN KEY (ID_BANCO)   REFERENCES [BANCO].[Banco] (ID_BANCO),
        CONSTRAINT CK_Conta_TIPO          CHECK (TIPO IN ('CORRENTE', 'POUPANCA', 'APLICACAO', 'CAIXA', 'PERMUTA')),
        CONSTRAINT CK_Conta_BANCO         CHECK (TIPO IN ('CAIXA', 'PERMUTA') OR ID_BANCO IS NOT NULL),
        CONSTRAINT CK_Conta_SALDO_INICIAL CHECK (SALDO_INICIAL = 0 OR DT_SALDO_INICIAL IS NOT NULL)
    );
END;
GO

IF COL_LENGTH(N'BANCO.Conta', N'DT_EXCLUSAO') IS NULL
    ALTER TABLE [BANCO].[Conta] ADD DT_EXCLUSAO DATETIME2(0) NULL;
GO
IF COL_LENGTH(N'BANCO.Conta', N'USUARIO_EXCLUSAO') IS NULL
    ALTER TABLE [BANCO].[Conta] ADD USUARIO_EXCLUSAO NVARCHAR(100) NULL;
GO
IF COL_LENGTH(N'BANCO.Conta', N'ID_PESSOA_PADRAO') IS NULL
    ALTER TABLE [BANCO].[Conta] ADD ID_PESSOA_PADRAO INT NULL
        CONSTRAINT FK_Conta_Pessoa_Padrao FOREIGN KEY REFERENCES [CAD].[Pessoa] (ID_PESSOA);
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/Carga_CAD_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do CAD e do BANCO
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas 11 tabelas da etapa 03a, gerando cada
                trigger com SIS.SIS_Auditoria_Trigger_Gerar (@Criar = 1). Pode rodar de
                novo: recria as triggers com a estrutura atual das tabelas. No MASTER
                fica na parte 8 (triggers).

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 03a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Banco',               @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Empresa',               @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Conta',               @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Centro_Custo',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa',                @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa_Contato',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa_Vinculo',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa_Dado_Bancario',  @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa_Tipo',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Parceiro_Tipo',         @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Plano_Grupo',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Plano_Subgrupo',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Plano_Conta',           @Criar = 1;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros do financeiro em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Trava de datas (aprovada em 18/11/2026) e proteções contra
                erro de digitação nos lançamentos (P17, aprovado em 25/11/2026).
                Regras FIN_REGRA_*: AVISO (pede confirmação, que fica
                registrada), BLOQUEIO (não deixa gravar) ou NAO (desligada).
                Só insere o que falta (regra 39): nunca sobrescreve o valor
                que a CMJ já alterou. NIVEL_MINIMO e OPCOES são da instalação
                e são acertados sempre. Os parâmetros de uso têm NIVEL_MINIMO
                1 (os dois administradores alteram em "Parâmetros de uso").
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (25/11/2026) - Etapa 04f2a: parâmetros da lista (dias "a vencer",
                        situação e visão ao abrir, canceladas em "todas").
    v1.2 (26/11/2026) - Etapa 04f2c (P27): regras das pendências automáticas
                        FIN_PEND_* (todas só para lançamentos em aberto;
                        data de corte e valor do anexo alteráveis pela
                        administradora, pedido do Celso em 26/11/2026).
    v1.3 (26/11/2026) - Etapa 04g: baixa (juros, multa, carência, cálculo
                        no a pagar, limite de desconto) e fechamento de caixa
                        (tipos de conta, aviso na transferência entre
                        empresas). Aprovado pelo Celso em 26/11/2026.
    v1.4 (27/11/2026) - Etapa 04g2: BANCO_EXTRATO_MAX_DIAS (período máximo do
                        extrato) e FIN_CAIXA_FECHAMENTO_ATRASO_DIAS (dias sem
                        fechar o caixa até a conta aparecer como atrasada).
    v1.5 (27/11/2026) - Etapa 04g3: FIN_BAIXA_FORMA_PADRAO (forma de pagamento
                        que a janela de baixa já traz escolhida). Aprovado
                        pelo Celso em 27/11/2026.
    v1.6 (30/11/2026) - Etapa 04i1 (conciliação pelo OFX, aprovada pelo
                        Celso em 30/11/2026): BANCO_OFX_TAMANHO_MAX_KB,
                        BANCO_CONCILIA_DIAS_TOLERANCIA,
                        BANCO_CONCILIA_AUTOMATICA e
                        BANCO_CONCILIA_ATRASO_DIAS (aviso de conta sem
                        conciliar, sugestão 3 aprovada).
    v1.7 (02/12/2026) - Etapa 04i4 (lançar pela linha e regras, aprovado pelo
                        Celso em 02/12/2026): BANCO_LIQUIDACAO_TEXTOS (aviso
                        de liquidação de cobrança ao lançar pela linha) e
                        BANCO_REGRA_LANCAR_AUTOMATICO (regras marcadas lançam
                        sozinhas; nasce N).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;

SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('FIN_TRAVA_DATAS_ATIVA' AS VARCHAR(60)), CAST(N'S' AS NVARCHAR(4000)), CAST('SN' AS VARCHAR(10)),
         CAST(N'Liga a trava de datas dos lançamentos (datas muito antigas ou futuras são recusadas; quem tem a permissão "Lançar fora da trava de datas" grava informando o motivo).' AS NVARCHAR(400)),
         CAST(1 AS TINYINT), CAST(N'' AS NVARCHAR(200))),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', N'5', 'INTEIRO',
         N'Data anterior ao 1º dia do mês atual é recusada, menos até este dia do mês, quando o mês anterior ainda é aceito.', 1, N''),
        ('FIN_EMISSAO_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de emissão do documento pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_BAIXA_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de pagamento, recebimento, transferência ou movimento bancário pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_VENCIMENTO_ANOS_FUTURO', N'35', 'INTEIRO',
         N'Até quantos anos à frente um vencimento pode ser lançado.', 1, N''),
        ('FIN_DATA_AVISO_DIAS', N'3', 'INTEIRO',
         N'Data de emissão (ou vencimento no passado) a mais destes dias de hoje, mesmo dentro do permitido: a tela pede para confirmar a data.', 1, N''),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', N'BLOQUEIO', 'TEXTO',
         N'Mesmo parceiro e mesmo número de documento já lançado (no mesmo tipo, a pagar ou a receber). Vale para documento com número.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_DUPLIC_VALOR', N'AVISO', 'TEXTO',
         N'Possível duplicidade: mesmo parceiro, mesmo valor de parcela e vencimento próximo (dias em FIN_DUPLIC_VALOR_DIAS).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_DUPLIC_VALOR_DIAS', N'5', 'INTEIRO',
         N'Diferença de dias no vencimento para considerar possível duplicidade.', 1, N''),
        ('FIN_REGRA_VALOR_FORA_PADRAO', N'AVISO', 'TEXTO',
         N'Valor fora do padrão: maior que FIN_VALOR_FORA_PADRAO_VEZES vezes a média dos lançamentos do mesmo parceiro e conta do plano.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_VALOR_FORA_PADRAO_VEZES', N'3', 'DECIMAL',
         N'Quantas vezes acima da média o valor precisa estar para o aviso de valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', N'3', 'INTEIRO',
         N'Quantos lançamentos anteriores (mesmo parceiro e conta) são necessários para calcular a média do valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MESES', N'12', 'INTEIRO',
         N'Quantos meses para trás entram na média do valor fora do padrão.', 1, N''),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', N'AVISO', 'TEXTO',
         N'Vencimento de alguma parcela antes da data de emissão do documento.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', N'AVISO', 'TEXTO',
         N'Mês de competência distante do mês de emissão (mais que FIN_COMPETENCIA_MESES meses).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_COMPETENCIA_MESES', N'3', 'INTEIRO',
         N'Diferença máxima, em meses, entre a competência e a emissão antes do aviso.', 1, N''),
        ('FIN_REGRA_TIPO_PARCEIRO', N'AVISO', 'TEXTO',
         N'Parceiro sem o tipo Fornecedor (contas a pagar) ou Cliente (contas a receber); o aviso oferece marcar o tipo.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_TIPO_CONTA', N'AVISO', 'TEXTO',
         N'Conta do plano de receita usada em contas a pagar, ou de despesa em contas a receber.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_LISTA_POR_PAGINA', N'100', 'INTEIRO',
         N'Quantas linhas por página nas listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_DIAS_A_VENCER', N'7', 'INTEIRO',
         N'Quantos dias à frente contam como "a vencer" no contador e no filtro das listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_SITUACAO_INICIAL', N'EM_ABERTO', 'TEXTO',
         N'Situação já escolhida ao abrir as listas de contas a pagar e a receber (TODAS = sem filtro).', 1, N'EM_ABERTO;VENCIDA;HOJE;A_VENCER;TODAS'),
        ('FIN_LISTA_VISAO_INICIAL', N'PARCELA', 'TEXTO',
         N'Visão ao abrir as listas: PARCELA (uma linha por vencimento) ou LANCAMENTO (uma linha por lançamento).', 1, N'PARCELA;LANCAMENTO'),
        ('FIN_LISTA_OCULTA_CANCELADAS', N'S', 'SN',
         N'S = a situação "Todas" não mostra as parcelas canceladas (aparecem só escolhendo "Cancelada").', 1, N''),
        ('FIN_PEND_SEM_CENTRO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem centro de custo.', 1, N''),
        ('FIN_PEND_SEM_PLANO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem conta do plano de contas.', 1, N''),
        ('FIN_PEND_SEM_DOCUMENTO', N'P', 'TEXTO',
         N'Pendência automática: lançamento em aberto sem número de documento. P = só contas a pagar, R = só a receber, A = ambos, N = desligada.', 1, N'P;R;A;N'),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', N'1000.00', 'DECIMAL',
         N'Pendência automática: conta a pagar em aberto com valor total acima deste, sem nenhum anexo (nota, boleto, contrato). 0 = desligada.', 1, N''),
        ('FIN_PEND_RECEBER_NAO_APTO', N'S', 'SN',
         N'Pendência automática: conta a receber em aberto de parceiro com o cadastro não apto para cobrança (falta CPF/CNPJ, endereço completo ou e-mail de cobrança).', 1, N''),
        ('FIN_PEND_VENCIDA_DIAS', N'30', 'INTEIRO',
         N'Pendência automática: parcela em aberto vencida há mais destes dias. 0 = desligada.', 1, N''),
        ('FIN_PEND_A_PARTIR_DE', N'2022-01-01', 'DATA',
         N'As pendências automáticas só olham os lançamentos em aberto com emissão a partir desta data. 01/01/2022 (início dos dados migrados) = todos.', 1, N''),
        ('FIN_BAIXA_MULTA_PERC', N'2.00', 'DECIMAL',
         N'Baixa com atraso: multa sugerida, em % do saldo da parcela (uma vez). 0 = sem multa.', 1, N''),
        ('FIN_BAIXA_JUROS_MES_PERC', N'1.00', 'DECIMAL',
         N'Baixa com atraso: juros sugeridos, em % ao mês, proporcionais aos dias de atraso (pro rata). 0 = sem juros.', 1, N''),
        ('FIN_BAIXA_CARENCIA_DIAS', N'0', 'INTEIRO',
         N'Baixa: dias depois do vencimento sem multa nem juros. Passou da carência, conta desde o vencimento.', 1, N''),
        ('FIN_BAIXA_CALCULA_PAGAR', N'N', 'SN',
         N'Calcular juros e multa também nas contas a pagar (N = o valor informado pelo fornecedor é digitado).', 1, N''),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', N'5.00', 'DECIMAL',
         N'Desconto máximo na baixa a receber, em % do saldo da parcela. Acima disso, só com a ação "Desconto acima do limite" e motivo. 0 = sem limite.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', N'CAIXA', 'TEXTO',
         N'Tipos de conta que usam o fechamento de caixa, separados por vírgula (CAIXA, CORRENTE, POUPANCA, APLICACAO, PERMUTA). Vazio = nenhum.', 1, N''),
        ('FIN_TRANSF_ENTRE_EMPRESAS', N'AVISO', 'TEXTO',
         N'Transferência entre contas de empresas diferentes do grupo: AVISO (pede confirmação), BLOQUEIO (não deixa) ou NAO (sem aviso).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
        ('BANCO_OFX_TAMANHO_MAX_KB', N'5120', 'INTEIRO',
         N'Conciliação: tamanho máximo de cada arquivo OFX importado, em KB.', 1, N''),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', N'3', 'INTEIRO',
         N'Conciliação: diferença máxima de dias entre a data do extrato e a do movimento do sistema para formar um par (mesmo valor).', 1, N''),
        ('BANCO_CONCILIA_AUTOMATICA', N'S', 'SN',
         N'Conciliação: conciliar sozinho na importação quando houver um único par possível (N = tudo vira sugestão para o usuário confirmar).', 1, N''),
        ('BANCO_CONCILIA_ATRASO_DIAS', N'7', 'INTEIRO',
         N'Conciliação: dias com movimento sem conciliar até a conta aparecer como "conciliação atrasada" na tela de saldos. 0 = não avisa.', 1, N''),
        ('BANCO_LIQUIDACAO_TEXTOS', N'LIQ.COBRANCA,RECEB. COB', 'TEXTO',
         N'Conciliação: trechos do histórico do extrato (separados por vírgula) que indicam liquidação de cobrança (crédito agrupado das parcelas). Ao lançar uma linha assim, o sistema avisa para usar "Procurar outros movimentos" e não duplicar a receita.', 1, N''),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', N'N', 'SN',
         N'Conciliação: S = as regras de classificação marcadas "lançar sozinho" criam o lançamento já baixado e conciliado na importação (só quando não há aviso). N = as regras só sugerem.', 1, N'')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Item] e [SIS].[Item_Acao] do módulo FIN
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Tela "Arquivo morto" (só consulta: VER e EXPORTAR, sem incluir,
                alterar ou excluir). Nasce DESABILITADA, como toda tela de módulo
                novo. As telas de lançamento, baixa e conciliação entram na fase 4.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (25/11/2026) - Etapa 04f: telas "Contas a pagar" (FIN_PAGAR) e
                        "Contas a receber" (FIN_RECEBER), mesma tela com o tipo
                        no endereço, permissões separadas; nascem desabilitadas.
    v1.2 (26/11/2026) - Etapa 04f2c (P27): tela "Tipos de pendência"
                        (FIN_PENDENCIA_TIPO, nasce desabilitada); ação PENDENCIA
                        nas telas de pagar e receber, dada (só quando nasce) a
                        quem já tinha ALTERAR; FIN.Lancamento_Pendencia nas
                        tabelas das duas telas.
    v1.3 (26/11/2026) - Etapa 04g: ações BAIXAR e ESTORNAR nas telas de
                        pagar e receber, dadas (só quando nascem) a quem já
                        tinha ALTERAR; LIBERAR_PENDENCIA e
                        DESCONTO_LIMITE nascem sem ninguém (os
                        administradores dão pela tela Perfis e permissões);
                        FIN.Baixa nas tabelas das duas telas.
    v1.4 (27/11/2026) - Etapa 04g2: telas do módulo Bancos "Transferências"
                        (BANCO_TRANSFERENCIA), "Extrato e saldos"
                        (BANCO_EXTRATO) e "Fechamento de caixa"
                        (BANCO_CAIXA), nascem desabilitadas. Ações do dia a
                        dia (ver, incluir, estornar, exportar, fechar o
                        caixa) dadas, só quando nascem, a quem já tinha
                        ALTERAR em Contas a pagar; LANCAR_RETROATIVO,
                        REABRIR e AJUSTE_CAIXA nascem sem ninguém.
    v1.5 (27/11/2026) - Etapa 04h1 (P03, P04): tela "Agenda financeira"
                        (FIN_AGENDA = a tela inicial, index.html), nasce
                        desabilitada, com VER, EXPORTAR e VER_TOTAIS. Só
                        quando nascem: VER para quem já via Contas a pagar
                        ou a receber e EXPORTAR para quem já exportava
                        numa delas (perfil e permissão individual);
                        VER_TOTAIS nasce sem ninguém (P04: dada pelos
                        administradores).
    v1.6 (30/11/2026) - Etapa 04i1: tela do módulo Bancos "Conciliação"
                        (BANCO_CONCILIACAO, banco/conciliacao.html), nasce
                        desabilitada, com VER, IMPORTAR (importar o OFX),
                        ALTERAR (conciliar, desfazer, ignorar), INCLUIR
                        (lançamento a partir da linha do extrato), EXCLUIR
                        (desfazer a importação) e EXPORTAR. Só quando
                        nascem: todas para quem já tinha ALTERAR em Contas
                        a pagar (perfil e permissão individual), como as
                        outras telas do Bancos.
    v1.7 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao entra nas
                        tabelas da tela BANCO_CONCILIACAO (histórico).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_ARQUIVO_MORTO', N'Arquivo morto', 'TELA', 'fin/arquivo-morto.html', 90, 0, 0, 'FIN.Arquivo_Morto'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_ARQUIVO_MORTO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_ARQUIVO_MORTO' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('FIN_ARQUIVO_MORTO', 'EXPORTAR')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, 'FIN.Lancamento,FIN.Parcela'
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40)), CAST(N'Contas a pagar' AS NVARCHAR(80)), CAST('fin/lancamentos.html?tipo=P' AS VARCHAR(200)), CAST(10 AS SMALLINT)),
             ('FIN_RECEBER', N'Contas a receber', 'fin/lancamentos.html?tipo=R', 20)) v (CODIGO, NOME, CAMINHO, ORDEM)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('CANCELAR'), ('EXCLUIR'), ('EXPORTAR'), ('DESFAZER'), ('LANCAR_RETROATIVO')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Etapa 04f2c (P27): tabelas das telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia';
GO

-- Tela Financeiro › Tipos de pendência
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_PENDENCIA_TIPO', N'Tipos de pendência', 'TELA', 'fin/pendencia-tipos.html', 80, 0, 0, 'FIN.Pendencia_Tipo'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_PENDENCIA_TIPO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('EXCLUIR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_PENDENCIA_TIPO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Ação PENDENCIA nas telas de pagar e receber: quem tinha ALTERAR recebe, só quando a ação nasce
DECLARE @NovosPendencia TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM INTO @NovosPendencia (ID_ITEM_ACAO, ID_ITEM)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) v (ITEM)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = 'PENDENCIA'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- Etapa 04g: baixa e estorno nas telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa';
GO

-- BAIXAR e ESTORNAR: quem tinha ALTERAR recebe, só quando a ação nasce na tela
DECLARE @NovosBaixa TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL, ACAO VARCHAR(20) NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM, '' INTO @NovosBaixa (ID_ITEM_ACAO, ID_ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('BAIXAR' AS VARCHAR(20))), ('ESTORNAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT DISTINCT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- LIBERAR_PENDENCIA e DESCONTO_LIMITE: nascem sem ninguém
INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('LIBERAR_PENDENCIA' AS VARCHAR(20))), ('DESCONTO_LIMITE')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- 04g2: telas do módulo Bancos
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, v.TABELAS
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST(N'Transferências' AS NVARCHAR(80)), CAST('banco/transferencias.html' AS VARCHAR(200)), CAST(30 AS SMALLINT), CAST('FIN.Transferencia,BANCO.Movimento' AS VARCHAR(400))),
             ('BANCO_EXTRATO', N'Extrato e saldos',    'banco/extrato.html', 40, 'BANCO.Movimento'),
             ('BANCO_CAIXA',   N'Fechamento de caixa', 'banco/caixa.html',   50, 'BANCO.Caixa_Fechamento')) v (CODIGO, NOME, CAMINHO, ORDEM, TABELAS)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'BANCO'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

DECLARE @NovosBanco TABLE (ID_ITEM_ACAO INT NOT NULL, ITEM VARCHAR(40) NULL, ACAO VARCHAR(20) NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL, NULL INTO @NovosBanco (ID_ITEM_ACAO, ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('BANCO_TRANSFERENCIA', 'INCLUIR'),
             ('BANCO_TRANSFERENCIA', 'ESTORNAR'), ('BANCO_TRANSFERENCIA', 'EXPORTAR'), ('BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO'),
             ('BANCO_EXTRATO', 'VER'), ('BANCO_EXTRATO', 'EXPORTAR'),
             ('BANCO_CAIXA', 'VER'), ('BANCO_CAIXA', 'INCLUIR'), ('BANCO_CAIXA', 'EXPORTAR'), ('BANCO_CAIXA', 'REABRIR'),
             ('BANCO_CAIXA', 'AJUSTE_CAIXA')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ITEM = i.CODIGO, n.ACAO = a.CODIGO
FROM @NovosBanco n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

DELETE FROM @NovosBanco WHERE ACAO IN ('LANCAR_RETROATIVO', 'REABRIR', 'AJUSTE_CAIXA');

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04h1: tela inicial = Agenda financeira (P03, P04)
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_AGENDA', N'Agenda financeira', 'TELA', 'index.html', 5, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_AGENDA');
GO

DECLARE @NovosAgenda TABLE (ID_ITEM_ACAO INT NOT NULL, ACAO VARCHAR(20) NULL);

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL INTO @NovosAgenda (ID_ITEM_ACAO, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR'), ('VER_TOTAIS')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_AGENDA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ACAO = a.CODIGO
FROM @NovosAgenda n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

-- VER e EXPORTAR: para quem já tinha a mesma ação em Contas a pagar ou a receber (só quando nascem)
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, 'C', N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO AND up.TIPO = 'C'
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO)
GROUP BY up.ID_USUARIO, n.ID_ITEM_ACAO;
GO

-- 04i1: conciliação pelo OFX
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'BANCO_CONCILIACAO', N'Conciliação', 'TELA', 'banco/conciliacao.html', 60, 0, 0,
       'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento'
FROM SIS.Modulo m
WHERE m.CODIGO = 'BANCO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'BANCO_CONCILIACAO');
GO

DECLARE @NovosConc TABLE (ID_ITEM_ACAO INT NOT NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO INTO @NovosConc (ID_ITEM_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('IMPORTAR'), ('ALTERAR'), ('INCLUIR'), ('EXCLUIR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'BANCO_CONCILIACAO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04i4b: regras de classificação na tela da conciliação
UPDATE SIS.Item
   SET TABELAS_DA_TELA = 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao'
WHERE CODIGO = 'BANCO_CONCILIACAO'
  AND TABELAS_DA_TELA <> 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao';
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Conta_Identificar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Conta_Identificar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Acha a conta bancária do sistema pelos dados que vêm dentro do
                arquivo OFX (etapa 04i1; decisão de 17/11/2026: a conta é
                identificada pelo banco/agência/conta do arquivo, nunca pelo
                nome do arquivo). Fonte única: a importação e a tela usam
                esta função.
                Compara só os dígitos, sem zeros à esquerda:
                  banco    código do banco (BANKID "0748" = 748); vazio = não
                           compara;
                  agência  com ou sem o dígito; vazio = não compara;
                  conta    número com dígito, número sem dígito, ou agência +
                           número (+ dígito) juntos (há bancos que mandam
                           assim no ACCTID), com ou sem zeros entre a
                           agência e o número (Sicredi).
                PRIORIDADE 1 = número com dígito e agência conferidos;
                2 = demais acertos. Só contas ativas, fora da lixeira e com
                banco (caixa e permuta não têm extrato).
                Function em linha (entra no plano de quem chama).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i1).
    v1.1 (30/11/2026) - Etapa 04i2 (achado nos OFX reais do Sicredi): o
                        Sicredi manda o ACCTID como agência + zeros + número
                        com dígito, sem BRANCHID (ex.: 2170000000736235 =
                        agência 0217, conta 73623-5). Aceita agência no
                        começo e o resto, sem zeros à esquerda, igual ao
                        número com ou sem dígito; com o dígito é
                        PRIORIDADE 1 (agência conferida dentro da conta).

  Homologação (LOCAL):
    -- SELECT * FROM BANCO.fn_BANCO_Conta_Identificar('0748', '0217', '73623-5');
    -- SELECT * FROM BANCO.fn_BANCO_Conta_Identificar('748', '', '2170000000736235');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Conta_Identificar] (@BancoOfx VARCHAR(10), @AgenciaOfx VARCHAR(20), @ContaOfx VARCHAR(30))
RETURNS TABLE
AS
RETURN
    WITH Arq AS
    (
        SELECT B = SUBSTRING(d.B, PATINDEX('%[^0]%', d.B + 'x'), 10),
               A = SUBSTRING(d.A, PATINDEX('%[^0]%', d.A + 'x'), 20),
               C = SUBSTRING(d.C, PATINDEX('%[^0]%', d.C + 'x'), 30)
        FROM (SELECT B = REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(@BancoOfx, ''),   '-', ''), '.', ''), ' ', ''), '/', ''),
                     A = REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(@AgenciaOfx, ''), '-', ''), '.', ''), ' ', ''), '/', ''),
                     C = REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(@ContaOfx, ''),   '-', ''), '.', ''), ' ', ''), '/', '')) d
    ),
    Cta AS
    (
        SELECT c.ID_CONTA, c.ID_EMPRESA, c.DESCRICAO, c.TIPO, c.CONCILIA, c.DT_SALDO_INICIAL,
               BCO  = SUBSTRING(b.CODIGO, PATINDEX('%[^0]%', b.CODIGO + 'x'), 10),
               AG   = SUBSTRING(n.AG, PATINDEX('%[^0]%', n.AG + 'x'), 20),
               AGDV = SUBSTRING(n.AG + n.AGDV, PATINDEX('%[^0]%', n.AG + n.AGDV + 'x'), 22),
               NUM  = SUBSTRING(n.NUM, PATINDEX('%[^0]%', n.NUM + 'x'), 30),
               NUMDV = SUBSTRING(n.NUM + n.NUMDV, PATINDEX('%[^0]%', n.NUM + n.NUMDV + 'x'), 32),
               AGNUM = SUBSTRING(n.AG + n.NUM, PATINDEX('%[^0]%', n.AG + n.NUM + 'x'), 50),
               AGNUMDV = SUBSTRING(n.AG + n.NUM + n.NUMDV, PATINDEX('%[^0]%', n.AG + n.NUM + n.NUMDV + 'x'), 52)
        FROM BANCO.Conta c WITH (NOLOCK)
        INNER JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO
        CROSS APPLY (SELECT AG    = REPLACE(REPLACE(REPLACE(c.AGENCIA,    '-', ''), '.', ''), ' ', ''),
                            AGDV  = REPLACE(REPLACE(REPLACE(c.AGENCIA_DV, '-', ''), '.', ''), ' ', ''),
                            NUM   = REPLACE(REPLACE(REPLACE(c.NUMERO,     '-', ''), '.', ''), ' ', ''),
                            NUMDV = REPLACE(REPLACE(REPLACE(c.NUMERO_DV,  '-', ''), '.', ''), ' ', '')) n
        WHERE c.ATIVO = 1
          AND c.DT_EXCLUSAO IS NULL
    )
    SELECT x.ID_CONTA, x.ID_EMPRESA, x.DESCRICAO, x.TIPO, x.CONCILIA, x.DT_SALDO_INICIAL,
           CAST(CASE WHEN a.C = x.NUMDV AND a.A <> '' THEN 1
                     WHEN r.RESTO = x.NUMDV THEN 1
                     ELSE 2 END AS TINYINT) AS PRIORIDADE
    FROM Cta x
    CROSS JOIN Arq a
    -- agência no começo do ACCTID e o resto sem os zeros do meio (Sicredi)
    CROSS APPLY (SELECT RESTO = CASE WHEN x.AG <> '' AND LEN(a.C) > LEN(x.AG) AND LEFT(a.C, LEN(x.AG)) = x.AG
                                     THEN SUBSTRING(SUBSTRING(a.C, LEN(x.AG) + 1, 50), PATINDEX('%[^0]%', SUBSTRING(a.C, LEN(x.AG) + 1, 50) + 'x'), 50)
                                     ELSE '' END) r
    WHERE a.C <> ''
      AND x.NUM <> ''
      AND (a.B = '' OR a.B = x.BCO)
      AND (a.A = '' OR a.A IN (x.AG, x.AGDV))
      AND (a.C IN (x.NUMDV, x.NUM, x.AGNUM, x.AGNUMDV)
           OR (r.RESTO <> '' AND r.RESTO IN (x.NUMDV, x.NUM)));
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Conciliacao_Candidatos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Conciliacao_Candidatos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Pares possíveis entre as linhas PENDENTES do extrato de uma
                conta e os movimentos do sistema ainda não conciliados (etapa
                04i2a, desenho aprovado em 30/11/2026). Fonte única: a
                conciliação automática, as sugestões da tela e o "aceitar
                todas as de alta confiança" usam esta função.
                Regras do par:
                  - mesma conta, VALOR exato e com o mesmo sinal;
                  - data do movimento dentro de ± @Tolerancia dias da data
                    do extrato (parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA);
                  - movimento ATIVO (estornado não entra), não conciliado,
                    que não seja SALDO_INICIAL e não anterior ao saldo
                    inicial da conta (movimento anterior é só histórico,
                    decisão de 19/11/2026).
                DOC_IGUAL: documento do extrato = documento do movimento,
                comparando só os números, sem zeros à esquerda (sem número
                nunca é igual).
                PONTOS = 100 - 10 por dia de diferença + 30 se o documento
                bate (ordena as sugestões).
                CONFIANCA: ALTA = mesma data ou mesmo documento; MEDIA = o
                resto. A conciliação sozinha não olha a confiança: só o par
                único dos dois lados (BANCO_Conciliacao_Auto_Aplicar).
                Function em linha (entra no plano de quem chama).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2a).
    v1.1 (30/11/2026) - Achado nos OFX reais do Sicredi: o número do cheque
                        vem com letras (CHECKNUM "ANI000469"); o documento é
                        comparado só pelos números, sem zeros à esquerda
                        ("ANI000469" = "469" = "Cheque 469").

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- SELECT * FROM BANCO.fn_BANCO_Conciliacao_Candidatos(1, 3);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Conciliacao_Candidatos] (@IdConta INT, @Tolerancia INT)
RETURNS TABLE
AS
RETURN
    WITH Lin AS
    (
        SELECT l.ID_EXTRATO_LINHA, l.DT_LANCAMENTO, l.VALOR,
               DOC = SUBSTRING(d.D, PATINDEX('%[^0]%', d.D + 'x'), 40)
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        CROSS APPLY (SELECT D = REPLACE(TRANSLATE(UPPER(l.DOCUMENTO), N'ABCDEFGHIJKLMNOPQRSTUVWXYZÇÃÕÁÉÍÓÚÂÊÔ-./#_:,;()', N'                                               '), N' ', N'')) d
        WHERE l.ID_CONTA = @IdConta
          AND l.SITUACAO = 'PENDENTE'
    ),
    Mov AS
    (
        SELECT m.ID_MOVIMENTO, m.DT_MOVIMENTO, m.VALOR,
               DOC = SUBSTRING(d.D, PATINDEX('%[^0]%', d.D + 'x'), 40)
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = m.ID_CONTA
        CROSS APPLY (SELECT D = REPLACE(TRANSLATE(UPPER(m.DOCUMENTO), N'ABCDEFGHIJKLMNOPQRSTUVWXYZÇÃÕÁÉÍÓÚÂÊÔ-./#_:,;()', N'                                               '), N' ', N'')) d
        WHERE m.ID_CONTA = @IdConta
          AND m.SITUACAO = 'ATIVO'
          AND m.CONCILIADO = 0
          AND m.TIPO <> 'SALDO_INICIAL'
          AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)
    )
    SELECT x.ID_EXTRATO_LINHA, x.ID_MOVIMENTO, x.DIAS, x.DOC_IGUAL,
           CAST(100 - 10 * x.DIAS + 30 * x.DOC_IGUAL AS INT) AS PONTOS,
           CAST(CASE WHEN x.DIAS = 0 OR x.DOC_IGUAL = 1 THEN 'ALTA' ELSE 'MEDIA' END AS VARCHAR(5)) AS CONFIANCA
    FROM
    (
        SELECT l.ID_EXTRATO_LINHA, m.ID_MOVIMENTO,
               DIAS = ABS(DATEDIFF(DAY, l.DT_LANCAMENTO, m.DT_MOVIMENTO)),
               DOC_IGUAL = CAST(CASE WHEN l.DOC <> N'' AND l.DOC = m.DOC THEN 1 ELSE 0 END AS BIT)
        FROM Lin l
        INNER JOIN Mov m
                ON m.VALOR = l.VALOR
               AND m.DT_MOVIMENTO BETWEEN DATEADD(DAY, -ISNULL(@Tolerancia, 0), l.DT_LANCAMENTO)
                                      AND DATEADD(DAY,  ISNULL(@Tolerancia, 0), l.DT_LANCAMENTO)
    ) x;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Auto_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Auto_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Motor da conciliação automática (etapa 04i2a). INTERNA:
                chamada por BANCO_Conciliacao_Automatica e por
                BANCO_Extrato_Importar, sempre DENTRO da transação de quem
                chama (não abre nem desfaz transação; erro sobe para quem
                chama). DENY para a API (SIS.rl_sistemacmj_api).
                Concilia sozinho só o PAR ÚNICO DOS DOIS LADOS: a linha do
                extrato tem um só candidato e esse movimento só serve para
                essa linha (BANCO.fn_BANCO_Conciliacao_Candidatos, tolerância
                do parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA). O resto fica
                como sugestão para a pessoa decidir.
                @IdExtratoArquivo: só as linhas desse arquivo (o movimento
                continua sendo comparado com todas as linhas pendentes da
                conta, para não tirar o par de outra linha).
                @Gravar = 0: só conta (prévia).
                Conciliar = movimento CONCILIADO 1 + ID_EXTRATO_LINHA; linha
                CONCILIADA com MOTIVO, DT_SITUACAO e USUARIO_SITUACAO.
                Não confere permissão nem o parâmetro BANCO_CONCILIA_AUTOMATICA
                (quem chama confere).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2a).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Auto_Aplicar]
    @IdConta            INT,
    @IdExtratoArquivo   BIGINT          = NULL,
    @Usuario            NVARCHAR(100)   = NULL,
    @Gravar             BIT             = 1,
    @QtdConciliadas     INT             = 0 OUTPUT,
    @QtdSugestoes       INT             = 0 OUTPUT,
    @QtdSemPar          INT             = 0 OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Tolerancia INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Agora      DATETIME2(0) = SYSDATETIME();

    IF @Tolerancia < 0 SET @Tolerancia = 0;
    SET @Usuario = ISNULL(NULLIF(@Usuario, N''), N'sistema');

    CREATE TABLE #CA_Lin  (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #CA_Cand (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL,
                        PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
    CREATE TABLE #CA_Par  (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY, ID_MOVIMENTO BIGINT NOT NULL UNIQUE, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL);
    CREATE TABLE #CA_Feito (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL UNIQUE);

    -- linhas que esta chamada trata
    INSERT INTO #CA_Lin (ID_EXTRATO_LINHA)
    SELECT l.ID_EXTRATO_LINHA
    FROM BANCO.Extrato_Linha l
    WHERE l.ID_CONTA = @IdConta
      AND l.SITUACAO = 'PENDENTE'
      AND (@IdExtratoArquivo IS NULL OR l.ID_EXTRATO_ARQUIVO = @IdExtratoArquivo);

    -- todos os pares possíveis da conta
    INSERT INTO #CA_Cand (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
    SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
    FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;

    -- par único dos dois lados, só nas linhas tratadas
    INSERT INTO #CA_Par (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
    SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
    FROM #CA_Cand c
    INNER JOIN #CA_Lin l ON l.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA
    WHERE NOT EXISTS (SELECT 1 FROM #CA_Cand x WHERE x.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA AND x.ID_MOVIMENTO <> c.ID_MOVIMENTO)
      AND NOT EXISTS (SELECT 1 FROM #CA_Cand y WHERE y.ID_MOVIMENTO = c.ID_MOVIMENTO AND y.ID_EXTRATO_LINHA <> c.ID_EXTRATO_LINHA);

    IF @Gravar = 1 AND EXISTS (SELECT 1 FROM #CA_Par)
    BEGIN
        -- movimento: só se continua livre (outra pessoa pode ter conciliado agora)
        UPDATE m
        SET m.CONCILIADO = 1,
            m.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA,
            m.DT_ALTERACAO = @Agora,
            m.USUARIO_ALTERACAO = @Usuario
        OUTPUT inserted.ID_MOVIMENTO, inserted.ID_EXTRATO_LINHA INTO #CA_Feito (ID_MOVIMENTO, ID_EXTRATO_LINHA)
        FROM BANCO.Movimento m WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN #CA_Par p ON p.ID_MOVIMENTO = m.ID_MOVIMENTO
        INNER JOIN BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) ON l.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA
        WHERE m.CONCILIADO = 0
          AND m.SITUACAO = 'ATIVO'
          AND l.SITUACAO = 'PENDENTE';

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Conciliada automaticamente (valor igual'
                       + CASE WHEN p.DIAS = 0 THEN N', mesma data' ELSE N', ' + CONVERT(NVARCHAR(5), p.DIAS) + N' dia(s) de diferença' END
                       + CASE WHEN p.DOC_IGUAL = 1 THEN N', mesmo documento' ELSE N'' END + N').',
            l.DT_SITUACAO = @Agora,
            l.USUARIO_SITUACAO = @Usuario,
            l.DT_ALTERACAO = @Agora,
            l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        INNER JOIN #CA_Feito f ON f.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        INNER JOIN #CA_Par p ON p.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA;

        SET @QtdConciliadas = (SELECT COUNT(*) FROM #CA_Feito);
    END
    ELSE
        SET @QtdConciliadas = (SELECT COUNT(*) FROM #CA_Par);

    -- o que sobrou nas linhas tratadas
    SET @QtdSugestoes = (SELECT COUNT(*) FROM #CA_Lin l
                         WHERE EXISTS (SELECT 1 FROM #CA_Cand c WHERE c.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)
                           AND NOT EXISTS (SELECT 1 FROM #CA_Par p WHERE p.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA));
    SET @QtdSemPar    = (SELECT COUNT(*) FROM #CA_Lin l
                         WHERE NOT EXISTS (SELECT 1 FROM #CA_Cand c WHERE c.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA));

    DROP TABLE IF EXISTS #CA_Lin; DROP TABLE IF EXISTS #CA_Cand; DROP TABLE IF EXISTS #CA_Par; DROP TABLE IF EXISTS #CA_Feito;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Automatica.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Automatica]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Botão "Conciliar automaticamente" da tela Bancos ›
                Conciliação (etapa 04i2a, desenho aprovado em 30/11/2026).
                Roda o motor BANCO_Conciliacao_Auto_Aplicar em todas as
                linhas pendentes da conta: concilia sozinho só o par único
                dos dois lados (valor exato, data dentro da tolerância);
                o resto fica como sugestão. Tudo-ou-nada.
                Regras: permissão ALTERAR em BANCO_CONCILIACAO; conta ativa,
                fora da lixeira e com banco; parâmetro
                BANCO_CONCILIA_AUTOMATICA = S (desligado: só a prévia
                funciona). @SomenteConferir = 1 só conta, sem gravar.
                Uma conciliação por conta de cada vez (sp_getapplock).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_CONTA,
                QTD_CONCILIADAS, QTD_SUGESTOES, QTD_SEM_PAR.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2a).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Automatica]
    @IdUsuario          INT,
    @IdConta            INT,
    @SomenteConferir    BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc       NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Automatica]';
    DECLARE @EtapaAtual     VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso        BIT           = 0;
    DECLARE @Mensagem       NVARCHAR(400) = N'';
    DECLARE @Usuario        NVARCHAR(100);
    DECLARE @Ligada         BIT;
    DECLARE @QtdConciliadas INT = 0;
    DECLARE @QtdSugestoes   INT = 0;
    DECLARE @QtdSemPar      INT = 0;
    DECLARE @Trava          INT;
    DECLARE @NomeTrava      NVARCHAR(255);

    BEGIN TRY
        SET @Ligada = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_AUTOMATICA'), N'S')) = N'S' THEN 1 ELSE 0 END;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c
                                            WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            SET @Mensagem = N'Conta não encontrada, desativada ou sem banco (caixa e permuta não têm extrato).';
        IF @Mensagem = N'' AND @Ligada = 0 AND ISNULL(@SomenteConferir, 0) = 0
            SET @Mensagem = N'A conciliação automática está desligada (parâmetro BANCO_CONCILIA_AUTOMATICA). Concilie as linhas uma a uma.';
        IF @Mensagem <> N''
            GOTO Fim;

        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        IF ISNULL(@SomenteConferir, 0) = 1
        BEGIN
            SET @EtapaAtual = 'Prévia';
            EXEC BANCO.BANCO_Conciliacao_Auto_Aplicar @IdConta = @IdConta, @Gravar = 0,
                 @QtdConciliadas = @QtdConciliadas OUTPUT, @QtdSugestoes = @QtdSugestoes OUTPUT, @QtdSemPar = @QtdSemPar OUTPUT;
            SET @Sucesso  = 1;
            SET @Mensagem = CONVERT(NVARCHAR(10), @QtdConciliadas) + N' linhas podem ser conciliadas sozinhas, '
                            + CONVERT(NVARCHAR(10), @QtdSugestoes) + N' ficam como sugestão e '
                            + CONVERT(NVARCHAR(10), @QtdSemPar) + N' não têm par no sistema.';
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        EXEC BANCO.BANCO_Conciliacao_Auto_Aplicar @IdConta = @IdConta, @Usuario = @Usuario, @Gravar = 1,
             @QtdConciliadas = @QtdConciliadas OUTPUT, @QtdSugestoes = @QtdSugestoes OUTPUT, @QtdSemPar = @QtdSemPar OUTPUT;

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @QtdConciliadas = 0 THEN N'Nenhuma linha pôde ser conciliada sozinha.'
                             ELSE CONVERT(NVARCHAR(10), @QtdConciliadas) + N' linhas conciliadas automaticamente.' END
                        + CASE WHEN @QtdSugestoes > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdSugestoes) + N' têm sugestão para você conferir.' ELSE N'' END
                        + CASE WHEN @QtdSemPar > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdSemPar) + N' não têm par no sistema.' ELSE N'' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdConta AS INT) AS ID_CONTA,
               CAST(@QtdConciliadas AS INT) AS QTD_CONCILIADAS, CAST(@QtdSugestoes AS INT) AS QTD_SUGESTOES, CAST(@QtdSemPar AS INT) AS QTD_SEM_PAR;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível conciliar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdConta AS INT) AS ID_CONTA, CAST(0 AS INT) AS QTD_CONCILIADAS, CAST(0 AS INT) AS QTD_SUGESTOES, CAST(0 AS INT) AS QTD_SEM_PAR;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Extrato_Importar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Extrato_Importar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Importa um extrato OFX já lido pelo programa (etapa 04i1,
                desenho aprovado em 30/11/2026). O programa lê o arquivo,
                calcula o hash SHA-256 e manda o cabeçalho e as linhas em
                JSON: [{fitid, data, valor, tipo, documento, historico}].
                Grava BANCO.Extrato_Arquivo e as linhas novas em
                BANCO.Extrato_Linha (situação PENDENTE). Tudo-ou-nada.
                Conta: pela BANCO.fn_BANCO_Conta_Identificar (banco/agência/
                conta de dentro do arquivo); @IdConta = conta escolhida pelo
                usuário quando o sistema não achou ou achou mais de uma.
                FITID: vazio vira "SEM_ID-aaaammdd-valor"; repetido dentro
                do mesmo arquivo ganha "#2", "#3"... (cada linha do arquivo
                é um lançamento do banco); já importado por outro arquivo da
                mesma conta (períodos que se cruzam) é pulado.
                Regras (mesmo contrato da baixa: BLOQUEIO, AVISO;
                @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  arquivo já importado (hash); conta não achada ou
                            achada mais de uma (CONTAS traz as candidatas);
                            conta inativa, na lixeira ou sem banco; todas as
                            linhas já importadas;
                  AVISO     linhas já importadas puladas (LINHAS_REPETIDAS);
                            linhas antes do saldo inicial da conta, que
                            entram IGNORADAS (ANTES_SALDO_INICIAL); conta
                            marcada para não conciliar (CONTA_NAO_CONCILIA);
                            conta escolhida diferente da do arquivo
                            (CONTA_DIFERENTE).
                Saldo: devolve o saldo do banco (LEDGERBAL) e o do sistema na
                mesma data (BANCO.fn_BANCO_Conta_Saldo), só para conferência
                (diferença antes de conciliar é normal).
                Avisos confirmados em SIS.Aviso_Confirmado (TABELA
                BANCO.Extrato_Arquivo).
                Permissão: IMPORTAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, ID_CONTA,
                CONTA_DESCRICAO, QTD_LINHAS, QTD_NOVAS, QTD_REPETIDAS,
                QTD_ANTES_SALDO, SALDO_BANCO, DT_SALDO, SALDO_SISTEMA,
                PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo), CONTAS (JSON: idConta, descricao),
                QTD_CONCILIADAS, QTD_SUGESTOES, QTD_SEM_PAR.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i1).
    v1.1 (30/11/2026) - Etapa 04i2a: com BANCO_CONCILIA_AUTOMATICA = S, as
                        linhas novas passam pela conciliação automática na
                        mesma transação (BANCO_Conciliacao_Auto_Aplicar:
                        só o par único dos dois lados); trava por conta
                        (sp_getapplock); devolve também QTD_CONCILIADAS,
                        QTD_SUGESTOES e QTD_SEM_PAR.

  Homologação (LOCAL): ver sql/testes/BANCO/04i1_Homologacao_Importar_OFX.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Extrato_Importar]
    @IdUsuario          INT,
    @NomeArquivo        NVARCHAR(260)   = NULL,
    @Hash               VARCHAR(64)     = NULL,
    @Origem             VARCHAR(10)     = 'ENVIO',
    @BancoOfx           VARCHAR(10)     = NULL,
    @AgenciaOfx         VARCHAR(20)     = NULL,
    @ContaOfx           VARCHAR(30)     = NULL,
    @DtInicio           DATE            = NULL,
    @DtFim              DATE            = NULL,
    @SaldoFinal         DECIMAL(18,2)   = NULL,
    @DtSaldoFinal       DATE            = NULL,
    @Linhas             NVARCHAR(MAX)   = NULL,
    @IdConta            INT             = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc      NVARCHAR(128) = N'[BANCO].[BANCO_Extrato_Importar]';
    DECLARE @EtapaAtual    VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso       BIT           = 0;
    DECLARE @Mensagem      NVARCHAR(400) = N'';
    DECLARE @Usuario       NVARCHAR(100);
    DECLARE @Avisos        NVARCHAR(MAX) = N'[]';
    DECLARE @Contas        NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente      BIT = 0;
    DECLARE @Id            BIGINT;
    DECLARE @IdContaUsada  INT;
    DECLARE @Descricao     NVARCHAR(60)  = N'';
    DECLARE @Concilia      BIT;
    DECLARE @DtSaldoIni    DATE;
    DECLARE @TemBanco      BIT;
    DECLARE @Ativa         BIT;
    DECLARE @QtdLinhas     INT = 0;
    DECLARE @QtdNovas      INT = 0;
    DECLARE @QtdRepetidas  INT = 0;
    DECLARE @QtdAntes      INT = 0;
    DECLARE @SaldoSistema  DECIMAL(18,2);
    DECLARE @TemSaldo      BIT;
    DECLARE @Prioridade    TINYINT;
    DECLARE @QtdCand       INT;
    DECLARE @DadosArquivo  NVARCHAR(200);
    DECLARE @Quando        NVARCHAR(200);
    DECLARE @QtdConciliadas INT = 0;
    DECLARE @QtdSugestoes  INT = 0;
    DECLARE @QtdSemPar     INT = 0;
    DECLARE @Trava         INT;
    DECLARE @NomeTrava     NVARCHAR(255);

    CREATE TABLE #L (SEQ INT IDENTITY(1,1) PRIMARY KEY, FITID VARCHAR(100) NOT NULL, DT DATE NULL, VALOR DECIMAL(18,2) NULL,
                     TIPO_OFX VARCHAR(20) NOT NULL, DOCUMENTO NVARCHAR(40) NOT NULL, HISTORICO NVARCHAR(255) NOT NULL,
                     REPETIDA BIT NOT NULL DEFAULT (0), ANTES BIT NOT NULL DEFAULT (0));
    CREATE TABLE #Cand (ID_CONTA INT NOT NULL PRIMARY KEY, DESCRICAO NVARCHAR(60) NOT NULL, PRIORIDADE TINYINT NOT NULL);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @NomeArquivo       = LTRIM(RTRIM(ISNULL(@NomeArquivo, N'')));
        SET @Hash              = LOWER(LTRIM(RTRIM(ISNULL(@Hash, ''))));
        SET @Origem            = CASE WHEN UPPER(ISNULL(@Origem, '')) = 'PASTA' THEN 'PASTA' ELSE 'ENVIO' END;
        SET @BancoOfx          = LTRIM(RTRIM(ISNULL(@BancoOfx, '')));
        SET @AgenciaOfx        = LTRIM(RTRIM(ISNULL(@AgenciaOfx, '')));
        SET @ContaOfx          = LTRIM(RTRIM(ISNULL(@ContaOfx, '')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @DadosArquivo      = N'banco ' + CASE WHEN @BancoOfx = '' THEN N'(vazio)' ELSE CONVERT(NVARCHAR(10), @BancoOfx) END
                                 + N', agência ' + CASE WHEN @AgenciaOfx = '' THEN N'(vazia)' ELSE CONVERT(NVARCHAR(20), @AgenciaOfx) END
                                 + N', conta ' + CASE WHEN @ContaOfx = '' THEN N'(vazia)' ELSE CONVERT(NVARCHAR(30), @ContaOfx) END;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar extratos.';
        IF @Mensagem = N'' AND (@NomeArquivo = N'' OR LEN(@Hash) <> 64)
            SET @Mensagem = N'Arquivo inválido (sem nome ou sem a identificação do conteúdo).';
        IF @Mensagem = N'' AND ISJSON(ISNULL(@Linhas, N'')) = 0
            SET @Mensagem = N'Não foi possível ler os lançamentos do arquivo.';
        IF @Mensagem <> N'' GOTO Fim;

        ---------------------------------------------------------------------
        -- Linhas do arquivo
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Leitura das linhas';
        INSERT INTO #L (FITID, DT, VALOR, TIPO_OFX, DOCUMENTO, HISTORICO)
        SELECT LEFT(LTRIM(RTRIM(ISNULL(j.fitid, ''))), 90), TRY_CONVERT(DATE, j.data, 23), TRY_CONVERT(DECIMAL(18,2), j.valor),
               LEFT(UPPER(LTRIM(RTRIM(ISNULL(j.tipo, '')))), 20), LEFT(LTRIM(RTRIM(ISNULL(j.documento, N''))), 40),
               LEFT(LTRIM(RTRIM(ISNULL(j.historico, N''))), 255)
        FROM OPENJSON(@Linhas) WITH (fitid VARCHAR(200) '$.fitid', data VARCHAR(30) '$.data', valor VARCHAR(40) '$.valor',
                                     tipo VARCHAR(40) '$.tipo', documento NVARCHAR(100) '$.documento', historico NVARCHAR(400) '$.historico') j;
        SET @QtdLinhas = @@ROWCOUNT;

        IF @QtdLinhas = 0
            SET @Mensagem = N'O arquivo não tem lançamentos (mês sem movimento não gera extrato; nada a importar).';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #L WHERE DT IS NULL OR VALOR IS NULL)
            SET @Mensagem = N'O arquivo tem lançamento sem data ou sem valor válido. Confira se é um extrato OFX do banco.';
        IF @Mensagem <> N'' GOTO Fim;

        -- FITID vazio: identificação montada pela data e valor; repetido no mesmo arquivo ganha #2, #3...
        UPDATE #L SET FITID = 'SEM_ID-' + CONVERT(VARCHAR(8), DT, 112) + '-' + CONVERT(VARCHAR(30), VALOR) WHERE FITID = '';
        WITH r AS (SELECT FITID, ROW_NUMBER() OVER (PARTITION BY FITID ORDER BY SEQ) AS RN FROM #L)
        UPDATE r SET FITID = FITID + '#' + CONVERT(VARCHAR(10), RN) WHERE RN > 1;

        IF @DtInicio IS NULL SELECT @DtInicio = MIN(DT) FROM #L;
        IF @DtFim    IS NULL SELECT @DtFim    = MAX(DT) FROM #L;

        ---------------------------------------------------------------------
        -- Arquivo repetido e conta
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Conta';
        SELECT TOP 1 @Quando = N'Este arquivo já foi importado em ' + CONVERT(NVARCHAR(10), a.DT_CRIACAO, 103) + N' por '
                               + a.USUARIO_CRIACAO + N' (conta ' + c.DESCRICAO + N').'
        FROM BANCO.Extrato_Arquivo a WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = a.ID_CONTA
        WHERE a.HASH_SHA256 = @Hash
        ORDER BY a.ID_EXTRATO_ARQUIVO;
        IF @Quando IS NOT NULL
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM) VALUES ('ARQUIVO_REPETIDO', 'BLOQUEIO', @Quando);

        INSERT INTO #Cand (ID_CONTA, DESCRICAO, PRIORIDADE)
        SELECT f.ID_CONTA, f.DESCRICAO, MIN(f.PRIORIDADE)
        FROM BANCO.fn_BANCO_Conta_Identificar(@BancoOfx, @AgenciaOfx, @ContaOfx) f
        GROUP BY f.ID_CONTA, f.DESCRICAO;

        SELECT @Prioridade = MIN(PRIORIDADE) FROM #Cand;
        SELECT @QtdCand = COUNT(*) FROM #Cand WHERE PRIORIDADE = @Prioridade;
        SET @Contas = ISNULL((SELECT c.ID_CONTA AS idConta, c.DESCRICAO AS descricao FROM #Cand c ORDER BY c.PRIORIDADE, c.DESCRICAO FOR JSON PATH), N'[]');

        IF @IdConta IS NULL AND ISNULL(@QtdCand, 0) = 1
            SELECT @IdContaUsada = ID_CONTA FROM #Cand WHERE PRIORIDADE = @Prioridade;
        IF @IdConta IS NOT NULL
            SET @IdContaUsada = @IdConta;

        IF @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONTA_NAO_ENCONTRADA', 'BLOQUEIO',
                    N'Nenhuma conta do sistema confere com o arquivo (' + @DadosArquivo + N'). Confira o cadastro da conta ou escolha a conta.', 'idConta');
        IF @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONTA_AMBIGUA', 'BLOQUEIO',
                    N'Mais de uma conta do sistema confere com o arquivo (' + @DadosArquivo + N'). Escolha a conta.', 'idConta');

        IF @IdContaUsada IS NOT NULL
        BEGIN
            SELECT @Descricao = c.DESCRICAO, @Concilia = c.CONCILIA, @DtSaldoIni = c.DT_SALDO_INICIAL,
                   @TemBanco = CAST(CASE WHEN c.ID_BANCO IS NULL THEN 0 ELSE 1 END AS BIT),
                   @Ativa = CAST(CASE WHEN c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL THEN 1 ELSE 0 END AS BIT)
            FROM BANCO.Conta c
            WHERE c.ID_CONTA = @IdContaUsada;

            IF @Ativa IS NULL
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INVALIDA', 'BLOQUEIO', N'Conta não encontrada.', 'idConta');
            IF @Ativa = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta ' + @Descricao + N' está desativada ou na lixeira.', @IdContaUsada, 'idConta');
            IF @TemBanco = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_SEM_BANCO', 'BLOQUEIO', N'A conta ' + @Descricao + N' não é de banco (caixa ou permuta não têm extrato).', @IdContaUsada, 'idConta');
            IF @IdConta IS NOT NULL AND EXISTS (SELECT 1 FROM #Cand) AND NOT EXISTS (SELECT 1 FROM #Cand WHERE ID_CONTA = @IdConta)
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_DIFERENTE', 'AVISO',
                        N'O arquivo é de outra conta (' + @DadosArquivo + N'), diferente de ' + @Descricao + N'. Confirme que é a conta certa.', @IdContaUsada, 'idConta');
            IF @Concilia = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
                VALUES ('CONTA_NAO_CONCILIA', 'AVISO',
                        N'A conta ' + @Descricao + N' está marcada para não conciliar. O extrato será importado mesmo assim.', @IdContaUsada);

            -- Linhas já importadas (outro arquivo da mesma conta) e anteriores ao saldo inicial
            UPDATE l SET REPETIDA = 1
            FROM #L l
            WHERE EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (NOLOCK) WHERE e.ID_CONTA = @IdContaUsada AND e.FITID = l.FITID);
            SET @QtdRepetidas = @@ROWCOUNT;

            IF @DtSaldoIni IS NOT NULL
                UPDATE #L SET ANTES = 1 WHERE REPETIDA = 0 AND DT < @DtSaldoIni;
            SELECT @QtdAntes = COUNT(*) FROM #L WHERE ANTES = 1;
            SET @QtdNovas = @QtdLinhas - @QtdRepetidas;

            IF @QtdNovas = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('NADA_NOVO', 'BLOQUEIO', N'Todas as ' + CONVERT(NVARCHAR(10), @QtdLinhas) + N' linhas deste arquivo já foram importadas antes (conta ' + @Descricao + N').');
            IF @QtdNovas > 0 AND @QtdRepetidas > 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('LINHAS_REPETIDAS', 'AVISO',
                        CONVERT(NVARCHAR(10), @QtdRepetidas) + N' das ' + CONVERT(NVARCHAR(10), @QtdLinhas)
                        + N' linhas já foram importadas por outro arquivo da mesma conta e serão puladas.');
            IF @QtdAntes > 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('ANTES_SALDO_INICIAL', 'AVISO',
                        CONVERT(NVARCHAR(10), @QtdAntes) + N' linhas são anteriores ao saldo inicial da conta ('
                        + CONVERT(NVARCHAR(10), @DtSaldoIni, 103) + N') e entram como ignoradas.');

            IF @DtSaldoFinal IS NOT NULL
                SELECT @SaldoSistema = CASE WHEN s.TEM_SALDO = 1 THEN s.SALDO END
                FROM BANCO.fn_BANCO_Conta_Saldo(@IdContaUsada, @DtSaldoFinal) s;
        END;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                     AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de importar.' ELSE N'Pronto para importar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdContaUsada);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está importando ou conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM BANCO.Extrato_Arquivo a WITH (UPDLOCK, HOLDLOCK) WHERE a.HASH_SHA256 = @Hash)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Este arquivo acabou de ser importado por outra pessoa.';
            GOTO Fim;
        END;

        INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256, DT_INICIO, DT_FIM, SALDO_FINAL, QTD_LINHAS,
                                           BANCO_OFX, AGENCIA_OFX, CONTA_OFX, DT_SALDO_FINAL, SALDO_SISTEMA, ORIGEM, USUARIO_CRIACAO)
        VALUES (@IdContaUsada, LEFT(@NomeArquivo, 260), @Hash, @DtInicio, @DtFim, @SaldoFinal, 0,
                ISNULL(@BancoOfx, ''), ISNULL(@AgenciaOfx, ''), ISNULL(@ContaOfx, ''), @DtSaldoFinal, @SaldoSistema, @Origem, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, TIPO_OFX, DOCUMENTO, HISTORICO,
                                         SITUACAO, MOTIVO, DT_SITUACAO, USUARIO_SITUACAO, USUARIO_CRIACAO)
        SELECT @Id, @IdContaUsada, l.FITID, l.DT, l.VALOR, ISNULL(l.TIPO_OFX, ''), ISNULL(l.DOCUMENTO, N''), ISNULL(l.HISTORICO, N''),
               CASE WHEN l.ANTES = 1 THEN 'IGNORADA' ELSE 'PENDENTE' END,
               CASE WHEN l.ANTES = 1 THEN N'Anterior ao saldo inicial da conta (' + CONVERT(NVARCHAR(10), @DtSaldoIni, 103) + N').' ELSE N'' END,
               CASE WHEN l.ANTES = 1 THEN SYSDATETIME() END,
               CASE WHEN l.ANTES = 1 THEN @Usuario END,
               @Usuario
        FROM #L l
        WHERE l.REPETIDA = 0
          AND NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_CONTA = @IdContaUsada AND e.FITID = l.FITID)
        ORDER BY l.SEQ;
        SET @QtdNovas = @@ROWCOUNT;

        UPDATE BANCO.Extrato_Arquivo SET QTD_LINHAS = @QtdNovas WHERE ID_EXTRATO_ARQUIVO = @Id;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Arquivo', @Id, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r
        WHERE r.NIVEL = 'AVISO';

        -- conciliação automática das linhas novas (04i2a)
        IF UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_AUTOMATICA'), N'S')) = N'S' AND @QtdNovas > 0
            EXEC BANCO.BANCO_Conciliacao_Auto_Aplicar @IdConta = @IdContaUsada, @IdExtratoArquivo = @Id, @Usuario = @Usuario, @Gravar = 1,
                 @QtdConciliadas = @QtdConciliadas OUTPUT, @QtdSugestoes = @QtdSugestoes OUTPUT, @QtdSemPar = @QtdSemPar OUTPUT;

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Extrato importado: ' + CONVERT(NVARCHAR(10), @QtdNovas) + N' linhas na conta ' + @Descricao + N'.'
                        + CASE WHEN @QtdConciliadas > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdConciliadas) + N' conciliadas automaticamente.' ELSE N'' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@Id AS BIGINT) AS ID,
               CAST(@IdContaUsada AS INT) AS ID_CONTA, CAST(ISNULL(@Descricao, N'') AS NVARCHAR(60)) AS CONTA_DESCRICAO,
               CAST(@QtdLinhas AS INT) AS QTD_LINHAS, CAST(@QtdNovas AS INT) AS QTD_NOVAS, CAST(@QtdRepetidas AS INT) AS QTD_REPETIDAS,
               CAST(@QtdAntes AS INT) AS QTD_ANTES_SALDO, CAST(@SaldoFinal AS DECIMAL(18,2)) AS SALDO_BANCO, CAST(@DtSaldoFinal AS DATE) AS DT_SALDO,
               CAST(@SaldoSistema AS DECIMAL(18,2)) AS SALDO_SISTEMA, @Pendente AS PENDENTE,
               CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS, CAST(@Contas AS NVARCHAR(MAX)) AS CONTAS,
               CAST(@QtdConciliadas AS INT) AS QTD_CONCILIADAS, CAST(@QtdSugestoes AS INT) AS QTD_SUGESTOES, CAST(@QtdSemPar AS INT) AS QTD_SEM_PAR;

        DROP TABLE IF EXISTS #L; DROP TABLE IF EXISTS #Cand; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        DROP TABLE IF EXISTS #L; DROP TABLE IF EXISTS #Cand; DROP TABLE IF EXISTS #Regra;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível importar o extrato. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS INT) AS ID_CONTA, CAST(N'' AS NVARCHAR(60)) AS CONTA_DESCRICAO,
               CAST(0 AS INT) AS QTD_LINHAS, CAST(0 AS INT) AS QTD_NOVAS, CAST(0 AS INT) AS QTD_REPETIDAS, CAST(0 AS INT) AS QTD_ANTES_SALDO,
               CAST(NULL AS DECIMAL(18,2)) AS SALDO_BANCO, CAST(NULL AS DATE) AS DT_SALDO, CAST(NULL AS DECIMAL(18,2)) AS SALDO_SISTEMA,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS, CAST(N'[]' AS NVARCHAR(MAX)) AS CONTAS,
               CAST(0 AS INT) AS QTD_CONCILIADAS, CAST(0 AS INT) AS QTD_SUGESTOES, CAST(0 AS INT) AS QTD_SEM_PAR;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Conciliacao_Devolucoes.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Conciliacao_Devolucoes]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Devolução do banco em par (etapa 04i2b, sugestão aprovada em
                30/11/2026): duas linhas PENDENTES da mesma conta com o mesmo
                valor e sinais trocados (uma saída e a volta dela, ex.: débito
                devolvido, PIX estornado pelo banco), a volta no mesmo dia ou
                até @Tolerancia dias depois. A tela sugere ignorar as duas
                juntas, com um motivo só (BANCO_Conciliacao_Situacao_Gravar,
                ação IGNORAR com as duas linhas).
                Só entra o par único dos dois lados e só linhas que não têm
                movimento candidato no sistema (se têm, a pessoa decide
                conciliando).
                Function em linha (entra no plano de quem chama).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Conciliacao_Devolucoes] (@IdConta INT, @Tolerancia INT)
RETURNS TABLE
AS
RETURN
    WITH Livre AS
    (
        SELECT l.ID_EXTRATO_LINHA, l.DT_LANCAMENTO, l.VALOR
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        WHERE l.ID_CONTA = @IdConta
          AND l.SITUACAO = 'PENDENTE'
          AND NOT EXISTS (SELECT 1 FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c WHERE c.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)
    ),
    Par AS
    (
        SELECT s.ID_EXTRATO_LINHA AS ID_SAIDA, v.ID_EXTRATO_LINHA AS ID_VOLTA, v.VALOR,
               DIAS = DATEDIFF(DAY, s.DT_LANCAMENTO, v.DT_LANCAMENTO)
        FROM Livre s
        INNER JOIN Livre v
                ON v.VALOR = -s.VALOR
               AND v.VALOR > 0
               AND v.DT_LANCAMENTO BETWEEN s.DT_LANCAMENTO AND DATEADD(DAY, ISNULL(@Tolerancia, 0), s.DT_LANCAMENTO)
    )
    SELECT p.ID_SAIDA AS ID_EXTRATO_LINHA_SAIDA, p.ID_VOLTA AS ID_EXTRATO_LINHA_VOLTA, p.VALOR, p.DIAS
    FROM Par p
    WHERE NOT EXISTS (SELECT 1 FROM Par x WHERE x.ID_SAIDA = p.ID_SAIDA AND x.ID_VOLTA <> p.ID_VOLTA)
      AND NOT EXISTS (SELECT 1 FROM Par y WHERE y.ID_VOLTA = p.ID_VOLTA AND y.ID_SAIDA <> p.ID_SAIDA);
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Confirmar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Confirmar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Conciliação manual de uma linha do extrato com um ou mais
                movimentos do sistema (etapa 04i2b, aprovado em 30/11/2026):
                ex.: um depósito do banco = vários cheques recebidos.
                @Movimentos: IDs separados por vírgula. Tudo-ou-nada.
                Regras (mesmo contrato da baixa: BLOQUEIO, AVISO;
                @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO); movimento
                            de outra conta (OUTRA_CONTA), estornado
                            (ESTORNADO), já conciliado (JA_CONCILIADO),
                            saldo inicial ou anterior ao saldo inicial da
                            conta (ANTES_SALDO_INICIAL); soma dos movimentos
                            diferente do valor da linha (SOMA_DIFERENTE);
                  AVISO     movimento com data além da tolerância
                            (DATA_DISTANTE, parâmetro
                            BANCO_CONCILIA_DIAS_TOLERANCIA).
                Avisos confirmados em SIS.Aviso_Confirmado (TABELA
                BANCO.Extrato_Linha). Uma conciliação por conta de cada vez
                (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), QTD_MOVIMENTOS,
                SOMA, VALOR_LINHA, PENDENTE, AVISOS (JSON: codigo, nivel,
                mensagem, idReferencia, campo).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Confirmar]
    @IdUsuario          INT,
    @IdExtratoLinha     BIGINT,
    @Movimentos         NVARCHAR(MAX)   = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Confirmar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente    BIT = 0;
    DECLARE @IdConta     INT;
    DECLARE @Situacao    VARCHAR(10);
    DECLARE @DtLinha     DATE;
    DECLARE @ValorLinha  DECIMAL(18,2);
    DECLARE @Soma        DECIMAL(18,2) = 0;
    DECLARE @Qtd         INT = 0;
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();

    CREATE TABLE #CM (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR
        FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';

        IF @Mensagem = N''
            INSERT INTO #CM (ID_MOVIMENTO)
            SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
            FROM STRING_SPLIT(ISNULL(@Movimentos, N''), N',') s
            WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) IS NOT NULL;
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM #CM)
            SET @Mensagem = N'Escolha pelo menos um movimento do sistema.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #CM c WHERE NOT EXISTS (SELECT 1 FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = c.ID_MOVIMENTO))
            SET @Mensagem = N'Movimento do sistema não encontrado.';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT @Qtd = COUNT(*), @Soma = ISNULL(SUM(m.VALOR), 0)
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO;

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'OUTRA_CONTA', 'BLOQUEIO', N'Há movimento de outra conta na escolha.', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.ID_CONTA <> @IdConta;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'ESTORNADO', 'BLOQUEIO', N'Há movimento estornado na escolha (' + m.HISTORICO + N').', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.SITUACAO <> 'ATIVO';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'JA_CONCILIADO', 'BLOQUEIO', N'Há movimento que já foi conciliado com outra linha do extrato (' + m.HISTORICO + N').', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.CONCILIADO = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'ANTES_SALDO_INICIAL', 'BLOQUEIO', N'Há movimento de saldo inicial ou anterior ao saldo inicial da conta (só histórico).', m.ID_MOVIMENTO
        FROM #CM c
        INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO
        INNER JOIN BANCO.Conta k ON k.ID_CONTA = m.ID_CONTA
        WHERE m.TIPO = 'SALDO_INICIAL' OR m.DT_MOVIMENTO < k.DT_SALDO_INICIAL;

        IF @Soma <> @ValorLinha
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('SOMA_DIFERENTE', 'BLOQUEIO', N'A soma dos movimentos escolhidos (' + FORMAT(@Soma, 'N2', 'pt-BR') + N') é diferente do valor da linha do extrato ('
                    + FORMAT(@ValorLinha, 'N2', 'pt-BR') + N'). Diferença: ' + FORMAT(@ValorLinha - @Soma, 'N2', 'pt-BR') + N'.');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
        SELECT TOP 1 'DATA_DISTANTE', 'AVISO',
               N'Há movimento com ' + CONVERT(NVARCHAR(10), MAX(ABS(DATEDIFF(DAY, @DtLinha, m.DT_MOVIMENTO))) OVER ()) + N' dias de diferença da data do extrato (tolerância: '
               + CONVERT(NVARCHAR(10), @Tolerancia) + N' dias). Confira se é o mesmo lançamento.'
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO
        WHERE ABS(DATEDIFF(DAY, @DtLinha, m.DT_MOVIMENTO)) > @Tolerancia;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                     AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de conciliar.' ELSE N'Pronto para conciliar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Conciliada manualmente com ' + CONVERT(NVARCHAR(10), @Qtd) + CASE WHEN @Qtd = 1 THEN N' movimento.' ELSE N' movimentos.' END,
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        IF @@ROWCOUNT = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        INNER JOIN #CM c ON c.ID_MOVIMENTO = m.ID_MOVIMENTO
        WHERE m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.ID_CONTA = @IdConta;

        IF @@ROWCOUNT <> @Qtd
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Algum movimento acabou de ser alterado por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Linha', @IdExtratoLinha, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r WHERE r.NIVEL = 'AVISO';

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Linha conciliada.';

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@Qtd AS INT) AS QTD_MOVIMENTOS, CAST(@Soma AS DECIMAL(18,2)) AS SOMA, CAST(@ValorLinha AS DECIMAL(18,2)) AS VALOR_LINHA,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #CM; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        DROP TABLE IF EXISTS #CM; DROP TABLE IF EXISTS #Regra;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível conciliar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(0 AS INT) AS QTD_MOVIMENTOS, CAST(NULL AS DECIMAL(18,2)) AS SOMA,
               CAST(NULL AS DECIMAL(18,2)) AS VALOR_LINHA, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Situacao_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Situacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Muda a situação de uma ou mais linhas do extrato da mesma conta
                (etapa 04i2b, aprovado em 30/11/2026). Tudo-ou-nada: se uma
                linha não puder, nenhuma muda.
                @Acao:
                  DESFAZER  CONCILIADA › PENDENTE; os movimentos ligados ficam
                            livres (CONCILIADO 0, sem linha); motivo
                            obrigatório. Depois disso o movimento pode ser
                            estornado ou alterado.
                  IGNORAR   PENDENTE › IGNORADA; motivo obrigatório (também
                            a devolução do banco em par: as duas linhas
                            juntas, fn_BANCO_Conciliacao_Devolucoes).
                  REABRIR   IGNORADA › PENDENTE ("voltar a pendente"); motivo
                            opcional; linha anterior ao saldo inicial da conta
                            não volta (é só histórico).
                @Linhas: IDs separados por vírgula. O motivo fica em MOTIVO,
                com quem e quando (DT_SITUACAO, USUARIO_SITUACAO); a mudança
                dos movimentos fica na auditoria do BANCO.Movimento.
                Uma conciliação por conta de cada vez (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_LINHAS,
                QTD_MOVIMENTOS (liberados no DESFAZER).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Situacao_Gravar]
    @IdUsuario  INT,
    @Acao       VARCHAR(10),
    @Linhas     NVARCHAR(MAX)  = NULL,
    @Motivo     NVARCHAR(300)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Situacao_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @De          VARCHAR(10);
    DECLARE @Para        VARCHAR(10);
    DECLARE @Qtd         INT = 0;
    DECLARE @QtdMov      INT = 0;
    DECLARE @IdConta     INT;
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();
    DECLARE @Texto       NVARCHAR(400);

    CREATE TABLE #SL (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);

    BEGIN TRY
        SET @Acao   = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SELECT @De = CASE @Acao WHEN 'DESFAZER' THEN 'CONCILIADA' WHEN 'IGNORAR' THEN 'PENDENTE' WHEN 'REABRIR' THEN 'IGNORADA' END,
               @Para = CASE @Acao WHEN 'DESFAZER' THEN 'PENDENTE' WHEN 'IGNORAR' THEN 'IGNORADA' WHEN 'REABRIR' THEN 'PENDENTE' END;

        INSERT INTO #SL (ID_EXTRATO_LINHA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
        FROM STRING_SPLIT(ISNULL(@Linhas, N''), N',') s
        WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) IS NOT NULL;
        SET @Qtd = (SELECT COUNT(*) FROM #SL);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND @De IS NULL
            SET @Mensagem = N'Ação inválida.';
        IF @Mensagem = N'' AND @Qtd = 0
            SET @Mensagem = N'Escolha pelo menos uma linha do extrato.';
        IF @Mensagem = N'' AND @Acao IN ('DESFAZER', 'IGNORAR') AND LEN(@Motivo) < 3
            SET @Mensagem = N'Informe o motivo.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #SL s WHERE NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA))
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem = N'' AND (SELECT COUNT(DISTINCT l.ID_CONTA) FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA) > 1
            SET @Mensagem = N'Escolha linhas de uma conta só.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA WHERE l.SITUACAO <> @De)
            SET @Mensagem = CASE @Acao WHEN 'DESFAZER' THEN N'Só linhas conciliadas podem ter a conciliação desfeita.'
                                       WHEN 'IGNORAR'  THEN N'Só linhas pendentes podem ser ignoradas.'
                                       ELSE N'Só linhas ignoradas podem voltar a pendente.' END;
        IF @Mensagem = N'' AND @Acao = 'REABRIR'
           AND EXISTS (SELECT 1 FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA
                       INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA WHERE l.DT_LANCAMENTO < c.DT_SALDO_INICIAL)
            SET @Mensagem = N'Linha anterior ao saldo inicial da conta não volta a pendente (é só histórico).';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT TOP 1 @IdConta = l.ID_CONTA FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA;
        SET @Texto = CASE @Acao WHEN 'DESFAZER' THEN N'Conciliação desfeita: ' + @Motivo
                                WHEN 'IGNORAR'  THEN @Motivo
                                ELSE N'Voltou a pendente' + CASE WHEN @Motivo <> N'' THEN N': ' + @Motivo ELSE N'.' END END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF @Acao = 'DESFAZER'
        BEGIN
            UPDATE m
            SET m.CONCILIADO = 0, m.ID_EXTRATO_LINHA = NULL, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Movimento m
            INNER JOIN #SL s ON s.ID_EXTRATO_LINHA = m.ID_EXTRATO_LINHA;
            SET @QtdMov = @@ROWCOUNT;
        END;

        UPDATE l
        SET l.SITUACAO = @Para, l.MOTIVO = LEFT(@Texto, 400),
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        INNER JOIN #SL s ON s.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        WHERE l.SITUACAO = @De;

        IF @@ROWCOUNT <> @Qtd
        BEGIN
            ROLLBACK TRANSACTION;
            SET @QtdMov   = 0;
            SET @Mensagem = N'Alguma linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE @Acao WHEN 'DESFAZER' THEN N'Conciliação desfeita.' WHEN 'IGNORAR' THEN N'Linha(s) ignorada(s).' ELSE N'Linha(s) de volta a pendente.' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@Qtd AS INT) AS QTD_LINHAS, CAST(@QtdMov AS INT) AS QTD_MOVIMENTOS;
        DROP TABLE IF EXISTS #SL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        DROP TABLE IF EXISTS #SL;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS INT) AS QTD_LINHAS, CAST(0 AS INT) AS QTD_MOVIMENTOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Aceitar_Altas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Aceitar_Altas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : "Aceitar todas as sugestões de alta confiança" da tela Bancos ›
                Conciliação (etapa 04i2b, sugestão aprovada em 30/11/2026).
                Par aceito: candidato de CONFIANCA ALTA (mesma data ou mesmo
                documento, BANCO.fn_BANCO_Conciliacao_Candidatos) e único
                entre os de alta confiança dos dois lados (a linha só tem
                esse movimento ALTA e o movimento só é ALTA dessa linha).
                @SomenteConferir = 1: devolve os pares em PARES (JSON), para a
                pessoa conferir. Ao gravar, @Pares ("linha:movimento" separados
                por vírgula) limita aos pares que a pessoa deixou marcados;
                vazio = todos. Cada par é conferido de novo na hora de
                gravar; o que deixou de valer fica de fora. Tudo-ou-nada.
                Uma conciliação por conta de cada vez (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_CONTA, QTD, PARES (JSON:
                idExtratoLinha, idMovimento, data, valor, historico,
                documento, dtMovimento, historicoMovimento, dias, docIgual).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Aceitar_Altas]
    @IdUsuario          INT,
    @IdConta            INT,
    @Pares              NVARCHAR(MAX)   = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Aceitar_Altas]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Qtd         INT = 0;
    DECLARE @Json        NVARCHAR(MAX) = N'[]';
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();

    CREATE TABLE #AA_Cand (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL,
                           PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
    CREATE TABLE #AA_Par  (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY, ID_MOVIMENTO BIGINT NOT NULL UNIQUE, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL);
    CREATE TABLE #AA_Esc  (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
    CREATE TABLE #AA_Feito (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL UNIQUE);

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c
                                            WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            SET @Mensagem = N'Conta não encontrada, desativada ou sem banco (caixa e permuta não têm extrato).';
        IF @Mensagem <> N''
            GOTO Fim;

        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        -- pares escolhidos pela pessoa ("linha:movimento")
        INSERT INTO #AA_Esc (ID_EXTRATO_LINHA, ID_MOVIMENTO)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LEFT(v.P, CHARINDEX(':', v.P) - 1)), TRY_CONVERT(BIGINT, SUBSTRING(v.P, CHARINDEX(':', v.P) + 1, 30))
        FROM (SELECT P = LTRIM(RTRIM(s.value)) FROM STRING_SPLIT(ISNULL(@Pares, N''), N',') s) v
        WHERE CHARINDEX(':', v.P) > 1
          AND TRY_CONVERT(BIGINT, LEFT(v.P, CHARINDEX(':', v.P) - 1)) IS NOT NULL
          AND TRY_CONVERT(BIGINT, SUBSTRING(v.P, CHARINDEX(':', v.P) + 1, 30)) IS NOT NULL;

        IF ISNULL(@SomenteConferir, 0) = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
                GOTO Fim;
            END;
        END;

        INSERT INTO #AA_Cand (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
        FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c
        WHERE c.CONFIANCA = 'ALTA';

        INSERT INTO #AA_Par (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
        FROM #AA_Cand c
        WHERE NOT EXISTS (SELECT 1 FROM #AA_Cand x WHERE x.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA AND x.ID_MOVIMENTO <> c.ID_MOVIMENTO)
          AND NOT EXISTS (SELECT 1 FROM #AA_Cand y WHERE y.ID_MOVIMENTO = c.ID_MOVIMENTO AND y.ID_EXTRATO_LINHA <> c.ID_EXTRATO_LINHA)
          AND (NOT EXISTS (SELECT 1 FROM #AA_Esc)
               OR EXISTS (SELECT 1 FROM #AA_Esc e WHERE e.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA AND e.ID_MOVIMENTO = c.ID_MOVIMENTO));

        IF ISNULL(@SomenteConferir, 0) = 1
        BEGIN
            SET @Qtd  = (SELECT COUNT(*) FROM #AA_Par);
            SET @Json = ISNULL((SELECT p.ID_EXTRATO_LINHA AS idExtratoLinha, p.ID_MOVIMENTO AS idMovimento, l.DT_LANCAMENTO AS data, l.VALOR AS valor,
                                       l.HISTORICO AS historico, l.DOCUMENTO AS documento, m.DT_MOVIMENTO AS dtMovimento, m.HISTORICO AS historicoMovimento,
                                       p.DIAS AS dias, p.DOC_IGUAL AS docIgual
                                FROM #AA_Par p
                                INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA
                                INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = p.ID_MOVIMENTO
                                ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA
                                FOR JSON PATH), N'[]');
            SET @Sucesso  = 1;
            SET @Mensagem = CASE WHEN @Qtd = 0 THEN N'Nenhuma sugestão de alta confiança para aceitar.'
                                 ELSE CONVERT(NVARCHAR(10), @Qtd) + N' sugestões de alta confiança para conferir.' END;
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM #AA_Par)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Nenhuma sugestão de alta confiança para aceitar (pode ter sido conciliada por outra pessoa). Atualize a tela.';
            GOTO Fim;
        END;

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        OUTPUT inserted.ID_MOVIMENTO, inserted.ID_EXTRATO_LINHA INTO #AA_Feito (ID_MOVIMENTO, ID_EXTRATO_LINHA)
        FROM BANCO.Movimento m
        INNER JOIN #AA_Par p ON p.ID_MOVIMENTO = m.ID_MOVIMENTO
        WHERE m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO';

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Sugestão de alta confiança aceita (valor igual'
                       + CASE WHEN p.DIAS = 0 THEN N', mesma data' ELSE N', ' + CONVERT(NVARCHAR(5), p.DIAS) + N' dia(s) de diferença' END
                       + CASE WHEN p.DOC_IGUAL = 1 THEN N', mesmo documento' ELSE N'' END + N').',
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        INNER JOIN #AA_Feito f ON f.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        INNER JOIN #AA_Par p ON p.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        WHERE l.SITUACAO = 'PENDENTE';

        IF @@ROWCOUNT <> (SELECT COUNT(*) FROM #AA_Feito)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Alguma linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @Qtd = (SELECT COUNT(*) FROM #AA_Feito);
        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CONVERT(NVARCHAR(10), @Qtd) + N' linhas conciliadas pelas sugestões de alta confiança.';

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdConta AS INT) AS ID_CONTA,
               CAST(@Qtd AS INT) AS QTD, CAST(@Json AS NVARCHAR(MAX)) AS PARES;
        DROP TABLE IF EXISTS #AA_Cand; DROP TABLE IF EXISTS #AA_Par; DROP TABLE IF EXISTS #AA_Esc; DROP TABLE IF EXISTS #AA_Feito;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        DROP TABLE IF EXISTS #AA_Cand; DROP TABLE IF EXISTS #AA_Par; DROP TABLE IF EXISTS #AA_Esc; DROP TABLE IF EXISTS #AA_Feito;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível conciliar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdConta AS INT) AS ID_CONTA, CAST(0 AS INT) AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS PARES;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Baixa_Estornar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Baixa_Estornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/11/2026
  Descrição   : Estorna uma baixa (etapa 04g, aprovado em 26/11/2026). Nada é
                apagado: cada baixa estornada ganha uma baixa com os valores
                negativos (ID_BAIXA_ESTORNADA) e o movimento bancário ganha um
                movimento inverso; original e inverso ficam com SITUACAO
                ESTORNADO (o saldo soma os dois e zera). Pagamento em lote (um
                movimento para várias baixas) estorna inteiro, com a tarifa do
                mesmo lote. A parcela volta ao saldo anterior (gatilho do saldo).
                @DtEstorno (padrão hoje): data do estorno no banco/caixa;
                confere trava de datas (motivo com LANCAR_RETROATIVO), mês
                fechado (conta contábil) e caixa fechado nessa data.
                Motivo obrigatório (vai em OBSERVACAO das baixas de estorno e
                em SIS.Aviso_Confirmado, código ESTORNO).
                @SomenteConferir = 1: devolve, sem gravar, quantas baixas e o
                valor que serão estornados (prévia da tela).
                Permissão: ESTORNAR em FIN_PAGAR / FIN_RECEBER.
                Devolve SUCESSO, MENSAGEM, ID (baixa informada), QTD_BAIXAS,
                VALOR (líquido estornado), PENDENTE, AVISOS.
  Changelog:
    v1.0 (26/11/2026) - Criação (etapa 04g).
    v1.1 (30/11/2026) - Etapa 04i2b: BLOQUEIO CONCILIADO quando o movimento
                        da baixa (ou a tarifa do mesmo lote) já foi
                        conciliado com o extrato do banco: desfazer a
                        conciliação antes (sugestão aprovada na 04i).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Baixa_Estornar @IdUsuario = 2, @IdBaixa = 1, @Motivo = N'Baixa em dobro', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Baixa_Estornar]
    @IdUsuario        INT,
    @IdBaixa          BIGINT,
    @Motivo           NVARCHAR(400)  = NULL,
    @DtEstorno        DATE           = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Baixa_Estornar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Tipo         CHAR(1);
    DECLARE @Item         VARCHAR(40);
    DECLARE @IdMovimento  BIGINT;
    DECLARE @IdLoteOrig   BIGINT;
    DECLARE @OrigemLote   VARCHAR(30);
    DECLARE @IdConta      INT;
    DECLARE @Estornada    BIGINT;
    DECLARE @IdLote       BIGINT;
    DECLARE @Qtd          INT;
    DECLARE @Valor        DECIMAL(18,2);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @PodeRetro    BIT;

    CREATE TABLE #B (ID_BAIXA BIGINT NOT NULL PRIMARY KEY, ID_EMPRESA INT NULL, ID_PLANO_CONTA INT NULL, LIQUIDO DECIMAL(18,2) NOT NULL);
    CREATE TABLE #M (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Motivo    = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @DtEstorno = ISNULL(@DtEstorno, CONVERT(DATE, SYSDATETIME()));

        SELECT @Tipo = l.TIPO, @IdMovimento = b.ID_MOVIMENTO, @IdLoteOrig = b.ID_LOTE, @IdConta = b.ID_CONTA, @Estornada = b.ID_BAIXA_ESTORNADA
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE b.ID_BAIXA = @IdBaixa;
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END;
        SELECT @OrigemLote = x.ORIGEM FROM SIS.Lote x WHERE x.ID_LOTE = @IdLoteOrig;

        IF @Tipo IS NULL
            SET @Recusa = N'Baixa não encontrada.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'ESTORNAR') = 0
            SET @Recusa = N'Você não tem permissão para estornar baixas.';
        IF @Recusa = N'' AND @Estornada IS NOT NULL
            SET @Recusa = N'Este registro já é um estorno.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = @IdBaixa)
            SET @Recusa = N'Esta baixa já foi estornada.';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do estorno.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, 0 AS QTD_BAIXAS,
                   CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        -- o que vai junto: as baixas do mesmo movimento (pagamento em lote) ainda não estornadas
        INSERT INTO #B (ID_BAIXA, ID_EMPRESA, ID_PLANO_CONTA, LIQUIDO)
        SELECT b.ID_BAIXA, l.ID_EMPRESA, l.ID_PLANO_CONTA, b.VALOR_LIQUIDO
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE (b.ID_BAIXA = @IdBaixa OR (@IdMovimento IS NOT NULL AND b.ID_MOVIMENTO = @IdMovimento))
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA);

        -- movimentos: o da baixa e a tarifa do mesmo lote de baixa
        INSERT INTO #M (ID_MOVIMENTO)
        SELECT m.ID_MOVIMENTO
        FROM BANCO.Movimento m
        WHERE m.SITUACAO = 'ATIVO'
          AND (m.ID_MOVIMENTO = @IdMovimento
               OR (@OrigemLote = 'BAIXA' AND m.ID_LOTE = @IdLoteOrig AND m.TIPO = 'TARIFA'));

        SELECT @Qtd = COUNT(*), @Valor = SUM(LIQUIDO) FROM #B;

        -- regras na data do estorno
        SET @PodeRetro = SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO');
        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_BAIXA', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END, FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno), 'dtEstorno');

        IF BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtEstorno), 'dtEstorno');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES)) + N' está fechado (conta contábil).', 'dtEstorno'
        FROM #B b
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = b.ID_EMPRESA AND m.MES = DATEFROMPARTS(YEAR(@DtEstorno), MONTH(@DtEstorno), 1) AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = b.ID_PLANO_CONTA AND pc.CONTABIL = 1;

        IF EXISTS (SELECT 1 FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO WHERE m.CONCILIADO = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONCILIADO', 'BLOQUEIO', N'O movimento desta baixa já foi conciliado com o extrato do banco: desfaça a conciliação (Bancos › Conciliação) antes de estornar.', '');

        IF @Qtd > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_LOTE', 'INFO', N'Esta baixa faz parte de um pagamento em lote: as ' + CONVERT(NVARCHAR(10), @Qtd)
                    + N' baixas do mesmo movimento serão estornadas juntas (' + FORMAT(@Valor, 'N2', 'pt-BR') + N').', '');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, @Qtd AS QTD_BAIXAS,
                   @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia do estorno.' AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, @Qtd AS QTD_BAIXAS,
                   @Valor AS VALOR, CAST(CASE WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') THEN 1 ELSE 0 END AS BIT) AS PENDENTE,
                   CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'ESTORNO_BAIXA', @Descricao = @Motivo,
             @TabelaReferencia = N'FIN.Baixa', @IdReferencia = @IdBaixa, @IdLote = @IdLote OUTPUT;

        -- concorrência: alguém estornou no meio
        IF EXISTS (SELECT 1 FROM #B b INNER JOIN FIN.Baixa x WITH (UPDLOCK, HOLDLOCK) ON x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'A baixa foi estornada por outra pessoa. Abra a ficha de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        DECLARE @Mov TABLE (ID_ORIGINAL BIGINT NOT NULL, ID_INVERSO BIGINT NOT NULL);

        MERGE BANCO.Movimento AS t
        USING (SELECT m.ID_MOVIMENTO, m.ID_CONTA, m.VALOR, m.TIPO, m.HISTORICO, m.DOCUMENTO
               FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO) AS s
        ON 1 = 0
        WHEN NOT MATCHED THEN
            INSERT (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, SITUACAO, ID_LOTE, USUARIO_CRIACAO)
            VALUES (s.ID_CONTA, @DtEstorno, -s.VALOR, s.TIPO, LEFT(N'Estorno: ' + s.HISTORICO, 200), s.DOCUMENTO, 'ESTORNADO', @IdLote, ISNULL(@Usuario, N'sistema'))
        OUTPUT s.ID_MOVIMENTO, inserted.ID_MOVIMENTO INTO @Mov (ID_ORIGINAL, ID_INVERSO);

        UPDATE m
           SET m.SITUACAO = 'ESTORNADO', m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, JUROS, MULTA, CORRECAO, DESCONTO, ABATIMENTO,
                               TARIFA, RETENCAO, ID_MOVIMENTO, COMPENSADO, DT_COMPENSACAO, ID_BAIXA_ESTORNADA, OBSERVACAO, ID_LOTE, USUARIO_CRIACAO)
        SELECT b.ID_PARCELA, @DtEstorno, b.ID_CONTA, b.FORMA, -b.VALOR_PRINCIPAL, -b.JUROS, -b.MULTA, -b.CORRECAO, -b.DESCONTO, -b.ABATIMENTO,
               -b.TARIFA, -b.RETENCAO, mv.ID_INVERSO, b.COMPENSADO, b.DT_COMPENSACAO, b.ID_BAIXA, LEFT(N'Estorno: ' + @Motivo, 400), @IdLote, ISNULL(@Usuario, N'sistema')
        FROM FIN.Baixa b
        INNER JOIN #B x ON x.ID_BAIXA = b.ID_BAIXA
        LEFT  JOIN @Mov mv ON mv.ID_ORIGINAL = b.ID_MOVIMENTO;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Baixa', b.ID_BAIXA, 'ESTORNO', 'MOTIVO', N'Baixa estornada em ' + CONVERT(NVARCHAR(10), @DtEstorno, 103) + N'.', @Motivo, NULL, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #B b
        UNION ALL
        SELECT N'FIN.Baixa', @IdBaixa, r.CODIGO, r.NIVEL, r.MENSAGEM, @Motivo, NULL, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r WHERE r.NIVEL = 'MOTIVO';

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Qtd = 1 THEN N'Baixa estornada.' ELSE CONVERT(NVARCHAR(10), @Qtd) + N' baixas estornadas.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdBaixa AS ID, @Qtd AS QTD_BAIXAS, @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível estornar a baixa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Resumo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Cabeçalho da tela Bancos › Conciliação (etapa 04i2c): contadores
                das linhas do extrato no período (pendentes, com sugestão, sem
                par, conciliadas, ignoradas), sugestões de alta confiança
                aceitáveis, devoluções em par, movimentos do sistema sem
                conciliar no período, último arquivo importado (saldo do
                banco × saldo do sistema na mesma data), primeiro item sem
                conciliar e se a conta está atrasada (parâmetro
                BANCO_CONCILIA_ATRASO_DIAS; 0 = não avisa), parâmetros e
                permissões da tela.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Resumo @IdUsuario = 2, @IdConta = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Resumo]
    @IdUsuario  INT,
    @IdConta    INT,
    @De         DATE = NULL,
    @Ate        DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Resumo]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias     INT;
    DECLARE @Tolerancia  INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            THROW 50001, N'Conta não encontrada ou sem banco (caixa e permuta não têm extrato).', 1;

        SET @MaxDias    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        SET @Tolerancia = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @Ate = ISNULL(@Ate, @Hoje);
        SET @De  = ISNULL(@De, DATEADD(DAY, -30, @Ate));
        IF @De > @Ate
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @De, @Ate) > @MaxDias
            THROW 50001, N'Período grande demais para a conciliação. Escolha um período menor.', 1;
        DECLARE @Atraso INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_ATRASO_DIAS'), 7);

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #RC (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, CONFIANCA VARCHAR(5) NOT NULL,
                          PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
        INSERT INTO #RC (ID_EXTRATO_LINHA, ID_MOVIMENTO, CONFIANCA)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.CONFIANCA FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;

        SELECT c.ID_CONTA, c.DESCRICAO, c.CONCILIA, ISNULL(b.NOME, N'') AS BANCO, c.AGENCIA, c.NUMERO, c.NUMERO_DV,
               ISNULL(CONVERT(VARCHAR(10), c.DT_SALDO_INICIAL, 23), '') AS DT_SALDO_INICIAL,
               CONVERT(VARCHAR(10), @De, 23) AS DE, CONVERT(VARCHAR(10), @Ate, 23) AS ATE,
               ISNULL(q.QTD_PENDENTES, 0) AS QTD_PENDENTES, ISNULL(q.QTD_SUGESTAO, 0) AS QTD_SUGESTAO, ISNULL(q.QTD_SEM_PAR, 0) AS QTD_SEM_PAR,
               ISNULL(q.QTD_CONCILIADAS, 0) AS QTD_CONCILIADAS, ISNULL(q.QTD_IGNORADAS, 0) AS QTD_IGNORADAS,
               ISNULL(q.TOTAL_PENDENTE, 0) AS TOTAL_PENDENTE,
               ISNULL(al.QTD, 0) AS QTD_ALTAS,
               (SELECT COUNT(*) FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia)) AS QTD_DEVOLUCOES,
               ISNULL(mv.QTD, 0) AS QTD_MOV_SEM_CONCILIAR, ISNULL(mv.TOTAL, 0) AS TOTAL_MOV_SEM_CONCILIAR,
               ISNULL(ua.ID_EXTRATO_ARQUIVO, 0) AS ID_ULTIMO_ARQUIVO, ISNULL(ua.NOME_ARQUIVO, N'') AS ULTIMO_ARQUIVO,
               ISNULL(CONVERT(VARCHAR(19), ua.DT_CRIACAO, 120), '') AS DT_ULTIMA_IMPORTACAO, ISNULL(ua.USUARIO_CRIACAO, N'') AS USUARIO_ULTIMA_IMPORTACAO,
               ISNULL(CONVERT(VARCHAR(10), ua.DT_FIM, 23), '') AS ULTIMO_ARQUIVO_ATE,
               ua.SALDO_FINAL AS SALDO_BANCO, ISNULL(CONVERT(VARCHAR(10), ua.DT_SALDO_FINAL, 23), '') AS DT_SALDO_BANCO,
               sb.SALDO_SISTEMA, CAST(ua.SALDO_FINAL - sb.SALDO_SISTEMA AS DECIMAL(18,2)) AS DIFERENCA_SALDO,
               ISNULL(CONVERT(VARCHAR(10), ps.DT, 23), '') AS DT_PRIMEIRO_SEM_CONCILIAR,
               CAST(CASE WHEN c.CONCILIA = 1 AND @Atraso > 0 AND ps.DT IS NOT NULL AND DATEDIFF(DAY, ps.DT, @Hoje) >= @Atraso THEN 1 ELSE 0 END AS BIT) AS ATRASADA,
               @Atraso AS ATRASO_DIAS, @Tolerancia AS TOLERANCIA_DIAS,
               CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_AUTOMATICA'), N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS AUTOMATICA,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'IMPORTAR') AS PODE_IMPORTAR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR')  AS PODE_ALTERAR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'INCLUIR')  AS PODE_INCLUIR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'EXPORTAR') AS PODE_EXPORTAR
        FROM BANCO.Conta c WITH (NOLOCK)
        LEFT JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO
        OUTER APPLY (SELECT SUM(CASE WHEN l.SITUACAO = 'PENDENTE' THEN 1 ELSE 0 END) AS QTD_PENDENTES,
                            SUM(CASE WHEN l.SITUACAO = 'PENDENTE' AND r.ID_EXTRATO_LINHA IS NOT NULL THEN 1 ELSE 0 END) AS QTD_SUGESTAO,
                            SUM(CASE WHEN l.SITUACAO = 'PENDENTE' AND r.ID_EXTRATO_LINHA IS NULL THEN 1 ELSE 0 END) AS QTD_SEM_PAR,
                            SUM(CASE WHEN l.SITUACAO = 'CONCILIADA' THEN 1 ELSE 0 END) AS QTD_CONCILIADAS,
                            SUM(CASE WHEN l.SITUACAO = 'IGNORADA' THEN 1 ELSE 0 END) AS QTD_IGNORADAS,
                            CAST(SUM(CASE WHEN l.SITUACAO = 'PENDENTE' THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS TOTAL_PENDENTE
                     FROM BANCO.Extrato_Linha l WITH (NOLOCK)
                     LEFT JOIN (SELECT DISTINCT x.ID_EXTRATO_LINHA FROM #RC x) r ON r.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
                     WHERE l.ID_CONTA = c.ID_CONTA AND l.DT_LANCAMENTO BETWEEN @De AND @Ate) q
        OUTER APPLY (SELECT COUNT(*) AS QTD
                     FROM (SELECT a.ID_EXTRATO_LINHA, a.ID_MOVIMENTO FROM #RC a WHERE a.CONFIANCA = 'ALTA') a
                     WHERE NOT EXISTS (SELECT 1 FROM #RC x WHERE x.CONFIANCA = 'ALTA' AND x.ID_EXTRATO_LINHA = a.ID_EXTRATO_LINHA AND x.ID_MOVIMENTO <> a.ID_MOVIMENTO)
                       AND NOT EXISTS (SELECT 1 FROM #RC y WHERE y.CONFIANCA = 'ALTA' AND y.ID_MOVIMENTO = a.ID_MOVIMENTO AND y.ID_EXTRATO_LINHA <> a.ID_EXTRATO_LINHA)) al
        OUTER APPLY (SELECT COUNT(*) AS QTD, CAST(SUM(m.VALOR) AS DECIMAL(18,2)) AS TOTAL
                     FROM BANCO.Movimento m WITH (NOLOCK)
                     WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.TIPO <> 'SALDO_INICIAL'
                       AND m.DT_MOVIMENTO BETWEEN @De AND @Ate
                       AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)) mv
        OUTER APPLY (SELECT TOP 1 a.ID_EXTRATO_ARQUIVO, a.NOME_ARQUIVO, a.DT_CRIACAO, a.USUARIO_CRIACAO, a.DT_FIM, a.SALDO_FINAL, a.DT_SALDO_FINAL
                     FROM BANCO.Extrato_Arquivo a WITH (NOLOCK) WHERE a.ID_CONTA = c.ID_CONTA
                     ORDER BY ISNULL(a.DT_FIM, '19000101') DESC, a.ID_EXTRATO_ARQUIVO DESC) ua
        OUTER APPLY (SELECT CASE WHEN s.TEM_SALDO = 1 THEN s.SALDO END AS SALDO_SISTEMA
                     FROM BANCO.fn_BANCO_Conta_Saldo(c.ID_CONTA, ua.DT_SALDO_FINAL) s WHERE ua.DT_SALDO_FINAL IS NOT NULL) sb
        OUTER APPLY (SELECT MIN(x.DT) AS DT
                     FROM (SELECT MIN(l.DT_LANCAMENTO) AS DT FROM BANCO.Extrato_Linha l WITH (NOLOCK) WHERE l.ID_CONTA = c.ID_CONTA AND l.SITUACAO = 'PENDENTE'
                           UNION ALL
                           SELECT MIN(m.DT_MOVIMENTO) FROM BANCO.Movimento m WITH (NOLOCK)
                           WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.TIPO <> 'SALDO_INICIAL' AND m.DT_MOVIMENTO <= @Hoje
                             AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)) x) ps
        WHERE c.ID_CONTA = @IdConta;

        DROP TABLE IF EXISTS #RC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar a conciliação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Movimentos_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Movimentos_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Movimentos do sistema da conta no período, lado direito da tela
                Bancos › Conciliação (etapa 04i2c): por padrão só os ainda não
                conciliados (@SoNaoConciliados = 1), ativos, sem o saldo
                inicial e não anteriores a ele. Origem como no extrato
                (lançamento e parceiro da baixa, quantidade de baixas do lote,
                outra conta da transferência) e quantas linhas do extrato
                servem para cada um (QTD_LINHAS_CANDIDATAS).
                @Procurar: histórico, documento, parceiro ou valor.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Movimentos_Listar @IdUsuario = 2, @IdConta = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Movimentos_Listar]
    @IdUsuario         INT,
    @IdConta           INT,
    @De                DATE          = NULL,
    @Ate               DATE          = NULL,
    @SoNaoConciliados  BIT           = 1,
    @Procurar          NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Movimentos_Listar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias     INT;
    DECLARE @Tolerancia  INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            THROW 50001, N'Conta não encontrada ou sem banco (caixa e permuta não têm extrato).', 1;

        SET @MaxDias    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        SET @Tolerancia = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @Ate = ISNULL(@Ate, @Hoje);
        SET @De  = ISNULL(@De, DATEADD(DAY, -30, @Ate));
        IF @De > @Ate
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @De, @Ate) > @MaxDias
            THROW 50001, N'Período grande demais para a conciliação. Escolha um período menor.', 1;
        DECLARE @ProcValor DECIMAL(18,2);

        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');
        SET @ProcValor = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Procurar, N'.', N''), N',', N'.'));

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #MC (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, QTD INT NOT NULL);
        INSERT INTO #MC (ID_MOVIMENTO, QTD)
        SELECT c.ID_MOVIMENTO, COUNT(*) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c GROUP BY c.ID_MOVIMENTO;

        SELECT m.ID_MOVIMENTO, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS DT_MOVIMENTO, m.VALOR, m.TIPO, m.HISTORICO, m.DOCUMENTO,
               m.SITUACAO, m.CONCILIADO, m.ID_EXTRATO_LINHA, m.ID_TRANSFERENCIA, m.ID_LOTE,
               ISNULL(o.ID_LANCAMENTO, 0) AS ID_LANCAMENTO, ISNULL(o.LANC_TIPO, '') AS LANCAMENTO_TIPO, ISNULL(o.PESSOA, N'') AS PESSOA,
               ISNULL(o.QTD, 0) AS QTD_BAIXAS, ISNULL(oc.DESCRICAO, N'') AS OUTRA_CONTA,
               ISNULL(mc.QTD, 0) AS QTD_LINHAS_CANDIDATAS
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = m.ID_CONTA
        LEFT  JOIN #MC mc ON mc.ID_MOVIMENTO = m.ID_MOVIMENTO
        OUTER APPLY (SELECT TOP 1 l.ID_LANCAMENTO, l.TIPO AS LANC_TIPO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA,
                            COUNT(*) OVER () AS QTD
                     FROM FIN.Baixa bx WITH (NOLOCK)
                     INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                     INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                     LEFT  JOIN CAD.Pessoa pe    WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
                     WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO
                     ORDER BY bx.ID_BAIXA) o
        OUTER APPLY (SELECT TOP 1 k.DESCRICAO
                     FROM FIN.Transferencia t WITH (NOLOCK)
                     INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = CASE WHEN t.ID_CONTA_ORIGEM = @IdConta THEN t.ID_CONTA_DESTINO ELSE t.ID_CONTA_ORIGEM END
                     WHERE m.ID_TRANSFERENCIA IS NOT NULL AND t.ID_TRANSFERENCIA = m.ID_TRANSFERENCIA) oc
        WHERE m.ID_CONTA = @IdConta
          AND m.DT_MOVIMENTO BETWEEN @De AND @Ate
          AND m.TIPO <> 'SALDO_INICIAL'
          AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)
          AND (ISNULL(@SoNaoConciliados, 1) = 0 OR (m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO'))
          AND (@Procurar IS NULL OR m.HISTORICO LIKE N'%' + @Procurar + N'%' OR m.DOCUMENTO LIKE N'%' + @Procurar + N'%'
               OR o.PESSOA LIKE N'%' + @Procurar + N'%' OR (@ProcValor IS NOT NULL AND ABS(m.VALOR) = ABS(@ProcValor)))
        ORDER BY m.DT_MOVIMENTO, m.ID_MOVIMENTO;

        DROP TABLE IF EXISTS #MC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar a conciliação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Saldo_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Saldo_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Saldos por conta numa data (tela Bancos › Extrato e saldos,
                etapa 04g2). Por padrão só as contas ativas marcadas "mostra
                saldo"; @Todas = 1 traz também as outras ativas e
                @IncluirInativas = 1 as desativadas. Saldo pela
                BANCO.fn_BANCO_Conta_Saldo (fonte única), disponível = saldo +
                limite, último movimento, movimentos não conciliados (contas
                que conciliam) e, para os tipos de FIN_CAIXA_FECHAMENTO_TIPOS,
                o último fechamento e se está atrasado (movimento em dia
                ainda não fechado há mais de FIN_CAIXA_FECHAMENTO_ATRASO_DIAS
                dias; 0 = não avisa).
                Permissão: VER em BANCO_EXTRATO ou BANCO_CAIXA (recusa por
                THROW 50001).
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (30/11/2026) - Etapa 04i2c: aviso de conta sem conciliar (sugestão
                        aprovada na 04i): DT_PRIMEIRO_SEM_CONCILIAR (linha do
                        extrato pendente ou movimento não conciliado mais
                        antigos, até hoje) e CONCILIACAO_ATRASADA (conta que
                        concilia, há BANCO_CONCILIA_ATRASO_DIAS dias ou mais;
                        0 = não avisa); QTD_EXTRATO_PENDENTES.

  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Saldo_Listar @IdUsuario = 2, @Data = '2026-11-27';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Saldo_Listar]
    @IdUsuario        INT,
    @Data             DATE  = NULL,
    @IdEmpresa        INT   = NULL,
    @Todas            BIT   = 0,
    @IncluirInativas  BIT   = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Saldo_Listar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Tipos       NVARCHAR(400);
    DECLARE @Atraso      INT;
    DECLARE @AtrasoConc  INT;
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_EXTRATO', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os saldos das contas.', 1;

        SET @Data   = ISNULL(@Data, @Hoje);
        SET @Tipos  = N',' + REPLACE(UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_CAIXA_FECHAMENTO_TIPOS'), N'')), N' ', N'') + N',';
        SET @Atraso = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS'), 1);
        SET @AtrasoConc = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_ATRASO_DIAS'), 7);

        SET @EtapaAtual = 'Consulta';
        SELECT c.ID_CONTA, c.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA,
               c.DESCRICAO, c.TIPO, ISNULL(b.NOME, N'') AS BANCO, c.AGENCIA, c.NUMERO, c.ORDEM, c.ATIVO, c.MOSTRA_SALDO, c.CONCILIA,
               s.SALDO, s.LIMITE_CREDITO, CAST(s.SALDO + s.LIMITE_CREDITO AS DECIMAL(18,2)) AS DISPONIVEL, s.TEM_SALDO,
               ISNULL(CONVERT(VARCHAR(10), s.DT_SALDO_INICIAL, 23), '') AS DT_SALDO_INICIAL,
               ISNULL(CONVERT(VARCHAR(10), um.DT, 23), '') AS DT_ULTIMO_MOVIMENTO,
               CAST(CASE WHEN c.CONCILIA = 1 THEN ISNULL(nc.QTD, 0) ELSE 0 END AS INT) AS QTD_NAO_CONCILIADOS,
               CAST(CASE WHEN CHARINDEX(N',' + c.TIPO + N',', @Tipos) > 0 THEN 1 ELSE 0 END AS BIT) AS USA_FECHAMENTO,
               ISNULL(CONVERT(VARCHAR(10), f.DT_FECHAMENTO, 23), '') AS DT_ULTIMO_FECHAMENTO,
               CAST(CASE WHEN CHARINDEX(N',' + c.TIPO + N',', @Tipos) > 0 AND @Atraso > 0 AND pf.DT IS NOT NULL
                              AND DATEDIFF(DAY, pf.DT, @Hoje) >= @Atraso THEN 1 ELSE 0 END AS BIT) AS FECHAMENTO_ATRASADO,
               ISNULL(CONVERT(VARCHAR(10), pf.DT, 23), '') AS DT_PRIMEIRO_SEM_FECHAR,
               CAST(CASE WHEN c.CONCILIA = 1 THEN ISNULL(ep.QTD, 0) ELSE 0 END AS INT) AS QTD_EXTRATO_PENDENTES,
               CASE WHEN c.CONCILIA = 1 THEN ISNULL(CONVERT(VARCHAR(10), psc.DT, 23), '') ELSE '' END AS DT_PRIMEIRO_SEM_CONCILIAR,
               CAST(CASE WHEN c.CONCILIA = 1 AND @AtrasoConc > 0 AND psc.DT IS NOT NULL AND DATEDIFF(DAY, psc.DT, @Hoje) >= @AtrasoConc THEN 1 ELSE 0 END AS BIT) AS CONCILIACAO_ATRASADA
        FROM BANCO.Conta c WITH (NOLOCK)
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        LEFT  JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO
        CROSS APPLY BANCO.fn_BANCO_Conta_Saldo(c.ID_CONTA, @Data) s
        OUTER APPLY (SELECT MAX(m.DT_MOVIMENTO) AS DT FROM BANCO.Movimento m WITH (NOLOCK) WHERE m.ID_CONTA = c.ID_CONTA AND m.DT_MOVIMENTO <= @Data) um
        OUTER APPLY (SELECT COUNT(*) AS QTD FROM BANCO.Movimento m WITH (NOLOCK)
                     WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.DT_MOVIMENTO <= @Data
                       AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)) nc
        OUTER APPLY (SELECT MAX(x.DT_FECHAMENTO) AS DT_FECHAMENTO FROM BANCO.Caixa_Fechamento x WITH (NOLOCK)
                     WHERE x.ID_CONTA = c.ID_CONTA AND x.SITUACAO = 'FECHADO') f
        OUTER APPLY (SELECT MIN(m.DT_MOVIMENTO) AS DT FROM BANCO.Movimento m WITH (NOLOCK)
                     WHERE m.ID_CONTA = c.ID_CONTA AND m.DT_MOVIMENTO < @Hoje
                       AND (f.DT_FECHAMENTO IS NULL OR m.DT_MOVIMENTO > f.DT_FECHAMENTO)
                       AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)) pf
        OUTER APPLY (SELECT COUNT(*) AS QTD, MIN(l.DT_LANCAMENTO) AS DT FROM BANCO.Extrato_Linha l WITH (NOLOCK)
                     WHERE l.ID_CONTA = c.ID_CONTA AND l.SITUACAO = 'PENDENTE') ep
        OUTER APPLY (SELECT MIN(x.DT) AS DT
                     FROM (SELECT ep.DT AS DT
                           UNION ALL
                           SELECT MIN(m.DT_MOVIMENTO) FROM BANCO.Movimento m WITH (NOLOCK)
                           WHERE m.ID_CONTA = c.ID_CONTA AND m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.TIPO <> 'SALDO_INICIAL'
                             AND m.DT_MOVIMENTO <= @Hoje
                             AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL)) x) psc
        WHERE c.DT_EXCLUSAO IS NULL
          AND (@IdEmpresa IS NULL OR c.ID_EMPRESA = @IdEmpresa)
          AND (c.ATIVO = 1 OR ISNULL(@IncluirInativas, 0) = 1)
          AND (c.MOSTRA_SALDO = 1 OR ISNULL(@Todas, 0) = 1 OR ISNULL(@IncluirInativas, 0) = 1)
        ORDER BY ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL), c.ORDEM, c.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar os saldos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conta_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conta_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Inclui (@IdConta NULL) ou altera uma conta da empresa. Conta de banco
                (corrente, poupança, aplicação) exige banco, agência e número; caixa e
                permuta não usam banco. Descrição única dentro da empresa. Saldo
                inicial diferente de zero exige a data.
                Permissão: INCLUIR ou ALTERAR em BANCO_CONTA. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 03a).
    v1.1 (22/11/2026) - Etapa 04b (P20): recusa alterar registro que está na lixeira.
    v1.2 (25/11/2026) - Etapa 04e: conta com movimento ou baixa não muda de
                        empresa nem de tipo, e o saldo inicial (valor e data)
                        fica travado; saldo inicial também não muda quando a data
                        (atual ou nova) cai em mês fechado da empresa.
    v1.3 (02/12/2026) - Etapa 04i4: @IdPessoaPadrao (parceiro padrão ao lançar
                        uma linha do extrato; vazio = nenhum).

  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Conta_Gravar @IdUsuario = 2, @IdEmpresa = 1, @Descricao = N'Caixa Construtora', @Tipo = 'CAIXA';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conta_Gravar]
    @IdUsuario         INT,
    @IdConta           INT           = NULL,
    @IdEmpresa         INT,
    @Descricao         NVARCHAR(60),
    @Tipo              VARCHAR(10),
    @IdBanco           INT           = NULL,
    @Agencia           VARCHAR(10)   = NULL,
    @AgenciaDv         VARCHAR(2)    = NULL,
    @Numero            VARCHAR(20)   = NULL,
    @NumeroDv          VARCHAR(2)    = NULL,
    @LimiteCredito     DECIMAL(18,2) = 0,
    @SaldoInicial      DECIMAL(18,2) = 0,
    @DtSaldoInicial    DATE          = NULL,
    @Concilia          BIT           = 0,
    @MostraSaldo       BIT           = 1,
    @ContaContabilRef  VARCHAR(30)   = NULL,
    @Ordem             SMALLINT      = 0,
    @IdPessoaPadrao    INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Conta_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);

    BEGIN TRY
        SET @Descricao        = LTRIM(RTRIM(ISNULL(@Descricao, N'')));
        SET @Tipo             = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Agencia          = CAD.fn_CAD_Somente_Digitos(@Agencia);
        SET @AgenciaDv        = UPPER(LTRIM(RTRIM(ISNULL(@AgenciaDv, ''))));
        SET @Numero           = CAD.fn_CAD_Somente_Digitos(@Numero);
        SET @NumeroDv         = UPPER(LTRIM(RTRIM(ISNULL(@NumeroDv, ''))));
        SET @LimiteCredito    = ISNULL(@LimiteCredito, 0);
        SET @SaldoInicial     = ISNULL(@SaldoInicial, 0);
        SET @Concilia         = ISNULL(@Concilia, 0);
        SET @MostraSaldo      = ISNULL(@MostraSaldo, 1);
        SET @ContaContabilRef = LTRIM(RTRIM(ISNULL(@ContaContabilRef, '')));
        SET @Ordem            = ISNULL(@Ordem, 0);
        IF @Tipo IN ('CAIXA', 'PERMUTA')
            SELECT @IdBanco = NULL, @Agencia = '', @AgenciaDv = '', @Numero = '', @NumeroDv = '';

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONTA', CASE WHEN @IdConta IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar contas bancárias.';
        IF @Recusa = N'' AND @IdConta IS NOT NULL AND SIS.fn_SIS_Na_Lixeira(N'BANCO.Conta', @IdConta) = 1
            SET @Recusa = N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).';
        IF @Recusa = N'' AND @IdConta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta)
            SET @Recusa = N'Conta não encontrada.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa AND e.ATIVO = 1)
            SET @Recusa = N'Escolha uma empresa ativa como titular da conta.';
        IF @Recusa = N'' AND @Descricao = N''
            SET @Recusa = N'Informe a descrição da conta (ex.: Sicredi Orion).';
        IF @Recusa = N'' AND @Tipo NOT IN ('CORRENTE', 'POUPANCA', 'APLICACAO', 'CAIXA', 'PERMUTA')
            SET @Recusa = N'Tipo de conta inválido.';
        IF @Recusa = N'' AND @Tipo NOT IN ('CAIXA', 'PERMUTA')
           AND NOT EXISTS (SELECT 1 FROM BANCO.Banco b WHERE b.ID_BANCO = @IdBanco AND b.ATIVO = 1)
            SET @Recusa = N'Escolha o banco da conta.';
        IF @Recusa = N'' AND @Tipo NOT IN ('CAIXA', 'PERMUTA') AND (@Agencia = '' OR @Numero = '')
            SET @Recusa = N'Informe a agência e o número da conta.';
        IF @Recusa = N'' AND @IdPessoaPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoaPadrao)
            SET @Recusa = N'Parceiro padrão não encontrado.';
        IF @Recusa = N'' AND @SaldoInicial <> 0 AND @DtSaldoInicial IS NULL
            SET @Recusa = N'Informe a data do saldo inicial.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_EMPRESA = @IdEmpresa AND c.DESCRICAO = @Descricao AND c.ID_CONTA <> ISNULL(@IdConta, 0))
            SET @Recusa = N'Esta empresa já tem uma conta com esta descrição.';
        IF @Recusa = N'' AND @IdConta IS NOT NULL
        BEGIN
            DECLARE @EmpresaAtual INT, @TipoAtual VARCHAR(10), @SaldoAtual DECIMAL(18,2), @DtSaldoAtual DATE, @TemMovimento BIT = 0;
            SELECT @EmpresaAtual = c.ID_EMPRESA, @TipoAtual = c.TIPO, @SaldoAtual = c.SALDO_INICIAL, @DtSaldoAtual = c.DT_SALDO_INICIAL
            FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta;
            IF EXISTS (SELECT 1 FROM BANCO.Movimento m WHERE m.ID_CONTA = @IdConta)
               OR EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_CONTA = @IdConta)
                SET @TemMovimento = 1;
            IF @TemMovimento = 1 AND @EmpresaAtual <> @IdEmpresa
                SET @Recusa = N'A conta já tem movimento: não pode mudar de empresa. Desative-a e crie uma conta nova na outra empresa.';
            ELSE IF @TemMovimento = 1 AND @TipoAtual <> @Tipo
                SET @Recusa = N'A conta já tem movimento: o tipo não pode mudar.';
            ELSE IF @TemMovimento = 1 AND (@SaldoAtual <> @SaldoInicial OR ISNULL(@DtSaldoAtual, '19000101') <> ISNULL(@DtSaldoInicial, '19000101'))
                SET @Recusa = N'A conta já tem movimento: o saldo inicial não pode mudar. Para acertar o saldo, faça um lançamento de ajuste.';
            ELSE IF (@SaldoAtual <> @SaldoInicial OR ISNULL(@DtSaldoAtual, '19000101') <> ISNULL(@DtSaldoInicial, '19000101'))
                 AND EXISTS (SELECT 1 FROM FIN.Mes_Fechado f
                             WHERE f.ID_EMPRESA = @EmpresaAtual AND f.FECHADO = 1
                               AND f.MES IN (DATEFROMPARTS(YEAR(@DtSaldoAtual), MONTH(@DtSaldoAtual), 1),
                                             DATEFROMPARTS(YEAR(@DtSaldoInicial), MONTH(@DtSaldoInicial), 1)))
                SET @Recusa = N'O saldo inicial cai num mês fechado: não pode mudar.';
        END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdConta AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        SET @EtapaAtual = 'Gravação';
        IF @IdConta IS NULL
        BEGIN
            INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, AGENCIA_DV, NUMERO, NUMERO_DV, LIMITE_CREDITO,
                                     SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA, MOSTRA_SALDO, CONTA_CONTABIL_REF, ORDEM, ID_PESSOA_PADRAO, USUARIO_CRIACAO)
            VALUES (@IdEmpresa, @Descricao, @Tipo, @IdBanco, @Agencia, @AgenciaDv, @Numero, @NumeroDv, @LimiteCredito,
                    @SaldoInicial, @DtSaldoInicial, @Concilia, @MostraSaldo, @ContaContabilRef, @Ordem, @IdPessoaPadrao, @Usuario);
            SET @IdConta = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE c
               SET c.ID_EMPRESA = @IdEmpresa, c.DESCRICAO = @Descricao, c.TIPO = @Tipo, c.ID_BANCO = @IdBanco,
                   c.AGENCIA = @Agencia, c.AGENCIA_DV = @AgenciaDv, c.NUMERO = @Numero, c.NUMERO_DV = @NumeroDv,
                   c.LIMITE_CREDITO = @LimiteCredito, c.SALDO_INICIAL = @SaldoInicial, c.DT_SALDO_INICIAL = @DtSaldoInicial,
                   c.CONCILIA = @Concilia, c.MOSTRA_SALDO = @MostraSaldo, c.CONTA_CONTABIL_REF = @ContaContabilRef, c.ORDEM = @Ordem,
                   c.ID_PESSOA_PADRAO = @IdPessoaPadrao, c.DT_ALTERACAO = SYSDATETIME(), c.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Conta c
            WHERE c.ID_CONTA = @IdConta;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Conta gravada.' AS NVARCHAR(400)) AS MENSAGEM, @IdConta AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a conta. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConta AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conta_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conta_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Ficha de uma conta bancária, caixa ou conta de permuta (tela
                BANCO_CONTA): todos os campos, empresa e banco, se é a conta
                padrão da empresa, TEM_MOVIMENTO (já há movimento ou baixa: a
                tela trava empresa, tipo e saldo inicial) e NA_LIXEIRA.
                Permissão: VER em BANCO_CONTA. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04e).
    v1.1 (02/12/2026) - Etapa 04i4: ID_PESSOA_PADRAO (parceiro padrão ao
                        lançar uma linha do extrato).

  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Conta_Obter @IdUsuario = 2, @IdConta = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conta_Obter]
    @IdUsuario  INT,
    @IdConta    INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Conta_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONTA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as contas bancárias.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WITH (NOLOCK) WHERE c.ID_CONTA = @IdConta)
            THROW 50001, N'Conta não encontrada.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT c.ID_CONTA, c.ID_EMPRESA, e.RAZAO_SOCIAL AS EMPRESA_RAZAO_SOCIAL, e.NOME_FANTASIA AS EMPRESA_NOME_FANTASIA,
               c.DESCRICAO, c.TIPO, c.ID_BANCO, ISNULL(b.CODIGO, '') AS BANCO_CODIGO, ISNULL(b.NOME, N'') AS BANCO_NOME,
               c.AGENCIA, c.AGENCIA_DV, c.NUMERO, c.NUMERO_DV, c.LIMITE_CREDITO, c.SALDO_INICIAL, c.DT_SALDO_INICIAL,
               c.CONCILIA, c.MOSTRA_SALDO, c.CONTA_CONTABIL_REF, c.ORDEM, c.ID_PESSOA_PADRAO,
               CAST(CASE WHEN e.ID_CONTA_BANCARIA_PADRAO = c.ID_CONTA THEN 1 ELSE 0 END AS BIT) AS PADRAO_DA_EMPRESA,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM BANCO.Movimento m WITH (NOLOCK) WHERE m.ID_CONTA = c.ID_CONTA)
                           OR EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_CONTA = c.ID_CONTA)
                         THEN 1 ELSE 0 END AS BIT) AS TEM_MOVIMENTO,
               c.ATIVO, CAST(CASE WHEN c.DT_EXCLUSAO IS NULL THEN 0 ELSE 1 END AS BIT) AS NA_LIXEIRA,
               c.CODIGO_ACCESS, c.DT_CRIACAO, c.USUARIO_CRIACAO, c.DT_ALTERACAO, ISNULL(c.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM BANCO.Conta c WITH (NOLOCK)
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        LEFT  JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO
        WHERE c.ID_CONTA = @IdConta;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a conta. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Linha_Sugestao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Linha_Sugestao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : O que o sistema deduz de uma linha do extrato para lançá-la
                (etapa 04i4, aprovado em 02/12/2026): TIPO do lançamento (P
                para débito, R para crédito), FORMA de pagamento sugerida pelo
                tipo da transação e pelo histórico do OFX, e LIQUIDACAO = 1
                quando o crédito parece liquidação de cobrança (trechos do
                parâmetro BANCO_LIQUIDACAO_TEXTOS): essas linhas se resolvem
                por "Procurar outros movimentos", não por lançamento novo.
                Function em linha (fonte única para a ficha, a lista e a
                gravação).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4a).
  Homologação (LOCAL):
    -- SELECT TOP 20 l.HISTORICO, s.* FROM BANCO.Extrato_Linha l CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Linha_Sugestao] (@IdExtratoLinha BIGINT)
RETURNS TABLE
AS
RETURN
    SELECT l.ID_EXTRATO_LINHA,
           CAST(CASE WHEN l.VALOR < 0 THEN 'P' ELSE 'R' END AS CHAR(1)) AS TIPO,
           CAST(CASE WHEN l.TIPO_OFX = 'CHECK' OR h.H LIKE N'%CHEQUE%' THEN 'CHEQUE'
                     WHEN h.H LIKE N'%PIX%' THEN 'PIX'
                     WHEN h.H LIKE N'%TED%' THEN 'TED'
                     WHEN h.H LIKE N'%BOLETO%' OR h.H LIKE N'%COBRANCA%' OR h.H LIKE N'%COB %' THEN 'BOLETO'
                     WHEN h.H LIKE N'%DINHEIRO%' OR h.H LIKE N'%SAQUE%' THEN 'DINHEIRO'
                     WHEN l.VALOR < 0 THEN 'DEBITO'
                     ELSE 'OUTRA' END AS VARCHAR(12)) AS FORMA,
           CAST(CASE WHEN l.VALOR > 0
                      AND EXISTS (SELECT 1 FROM STRING_SPLIT(ISNULL(SIS.fn_SIS_Parametro('BANCO_LIQUIDACAO_TEXTOS'), N''), N',') s
                                  WHERE LTRIM(RTRIM(s.value)) <> N''
                                    AND h.H LIKE N'%' + UPPER(LTRIM(RTRIM(s.value))) + N'%')
                     THEN 1 ELSE 0 END AS BIT) AS LIQUIDACAO
    FROM BANCO.Extrato_Linha l WITH (NOLOCK)
    CROSS APPLY (SELECT UPPER(l.HISTORICO) AS H) h
    WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Texto_Chave.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Texto_Chave]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Texto-chave do histórico do extrato para as regras de
                classificação (etapa 04i4b, aprovado em 02/12/2026): maiúsculas,
                sem acento, hífen e barra viram espaço e saem as palavras com
                algum número (datas, CPF/CNPJ, número do cheque, terminal),
                para "TARIFA PACOTE 11/2026" e "TARIFA PACOTE 12/2026" caírem
                na mesma regra. Ex.: "PAGAMENTO PIX-PIX_DEB 04843666610 José
                Messias" = "PAGAMENTO PIX PIX_DEB JOSE MESSIAS". Até 200
                caracteres; nunca NULL (texto vazio quando não sobra nada).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
  Homologação (LOCAL):
    -- SELECT BANCO.fn_BANCO_Texto_Chave(N'TARIFA PACOTE 11/2026');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Texto_Chave] (@Texto NVARCHAR(400))
RETURNS NVARCHAR(200)
AS
BEGIN
    DECLARE @T NVARCHAR(400) = UPPER(TRANSLATE(ISNULL(@Texto, N''), N'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ-/', N'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN  '));
    RETURN ISNULL(LEFT((SELECT STRING_AGG(s.value, N' ') WITHIN GROUP (ORDER BY s.ordinal)
                        FROM STRING_SPLIT(@T, N' ', 1) s
                        WHERE s.value <> N'' AND s.value NOT LIKE N'%[0-9]%'), 200), N'');
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.Regra_Classificacao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[Regra_Classificacao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Regras de classificação das linhas do extrato (etapa 04i4b,
                sugestão aprovada pelo Celso em 30/11/2026 e detalhe em
                02/12/2026): histórico do extrato -> parceiro, centro de custo,
                conta do plano (e histórico e forma, opcionais).
                SINAL: D débito, C crédito. CONDICAO: IGUAL (texto-chave
                inteiro, BANCO.fn_BANCO_Texto_Chave) ou CONTEM (trecho do
                texto-chave). ID_CONTA NULL = vale para todas as contas.
                ORIGEM: APRENDIDA (gravada ao lançar pela linha) ou MANUAL
                (criada ou alterada na aba Regras). HISTORICO vazio = usa o
                do extrato. LANCAR_AUTOMATICO = lança sozinho na importação
                (só com o parâmetro BANCO_REGRA_LANCAR_AUTOMATICO = S e sem
                aviso). DT_EXCLUSAO preenchida = excluída (não volta).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Regra_Classificacao]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Regra_Classificacao]
    (
        ID_REGRA            INT            IDENTITY(1,1) NOT NULL,
        ID_CONTA            INT            NULL,
        SINAL               CHAR(1)        NOT NULL,
        CONDICAO            VARCHAR(10)    NOT NULL CONSTRAINT DF_Regra_Classificacao_CONDICAO   DEFAULT ('IGUAL'),
        TEXTO               NVARCHAR(200)  NOT NULL,
        ID_PESSOA           INT            NULL,
        ID_CENTRO_CUSTO     INT            NOT NULL,
        ID_PLANO_CONTA      INT            NOT NULL,
        HISTORICO           NVARCHAR(200)  NOT NULL CONSTRAINT DF_Regra_Classificacao_HISTORICO  DEFAULT (N''),
        FORMA               VARCHAR(12)    NOT NULL CONSTRAINT DF_Regra_Classificacao_FORMA      DEFAULT (''),
        LANCAR_AUTOMATICO   BIT            NOT NULL CONSTRAINT DF_Regra_Classificacao_AUTOMATICO DEFAULT (0),
        ORIGEM              VARCHAR(10)    NOT NULL CONSTRAINT DF_Regra_Classificacao_ORIGEM     DEFAULT ('APRENDIDA'),
        QTD_USOS            INT            NOT NULL CONSTRAINT DF_Regra_Classificacao_QTD_USOS   DEFAULT (0),
        DT_ULTIMO_USO       DATETIME2(0)   NULL,
        ATIVO               BIT            NOT NULL CONSTRAINT DF_Regra_Classificacao_ATIVO      DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Regra_Classificacao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Regra_Classificacao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        DT_EXCLUSAO        DATETIME2(0)   NULL,
        USUARIO_EXCLUSAO   NVARCHAR(100)  NULL,
        CONSTRAINT PK_Regra_Classificacao          PRIMARY KEY CLUSTERED (ID_REGRA),
        CONSTRAINT FK_Regra_Classificacao_Conta    FOREIGN KEY (ID_CONTA)        REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT FK_Regra_Classificacao_Pessoa   FOREIGN KEY (ID_PESSOA)       REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT FK_Regra_Classificacao_Centro   FOREIGN KEY (ID_CENTRO_CUSTO) REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Regra_Classificacao_Plano    FOREIGN KEY (ID_PLANO_CONTA)  REFERENCES [CAD].[Plano_Conta] (ID_PLANO_CONTA),
        CONSTRAINT CK_Regra_Classificacao_SINAL    CHECK (SINAL IN ('D', 'C')),
        CONSTRAINT CK_Regra_Classificacao_CONDICAO CHECK (CONDICAO IN ('IGUAL', 'CONTEM')),
        CONSTRAINT CK_Regra_Classificacao_ORIGEM   CHECK (ORIGEM IN ('APRENDIDA', 'MANUAL')),
        CONSTRAINT CK_Regra_Classificacao_TEXTO    CHECK (LEN(TEXTO) > 0)
    );
    CREATE INDEX IX_Regra_Classificacao_TEXTO ON [BANCO].[Regra_Classificacao] (SINAL, TEXTO) WHERE DT_EXCLUSAO IS NULL;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do FIN e do BANCO (03c)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas de negócio da 03c. Não
                entram: Arquivo_Morto (só consulta, carga da migração) e as linhas
                do extrato (vêm do arquivo do banco). CAD.Empresa é regerada por
                causa da coluna nova PASTA_OFX.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (26/11/2026) - Etapa 04f2c (P27): FIN.Pendencia_Tipo e
                        FIN.Lancamento_Pendencia.
    v1.2 (26/11/2026) - Etapa 04g: BANCO.Caixa_Fechamento.
    v1.3 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Empresa',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Historico_Padrao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Mes_Fechado',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Transferencia',    @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Movimento',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento',       @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Parcela',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Baixa',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Pendencia_Tipo',   @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento_Pendencia', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Caixa_Fechamento', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Regra_Classificacao', @Criar = 1;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.fn_BANCO_Regra_Escolher.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Regra_Escolher]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : A regra de classificação que vale para uma linha do extrato
                (etapa 04i4b): ativa e não excluída, mesmo sinal (D débito, C
                crédito), da conta da linha ou de todas as contas, com o
                texto-chave IGUAL ou CONTEM o trecho. Desempate: IGUAL antes
                de CONTEM, regra da conta antes da geral, trecho mais longo,
                mais usada, mais nova. Devolve 0 ou 1 linha.
                Fonte única para a ficha, a lista, o lançamento em lote e o
                lançamento automático. Function em linha.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
  Homologação (LOCAL):
    -- SELECT * FROM BANCO.fn_BANCO_Regra_Escolher(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Regra_Escolher] (@IdExtratoLinha BIGINT)
RETURNS TABLE
AS
RETURN
    SELECT TOP 1 r.ID_REGRA, r.ID_CONTA, r.SINAL, r.CONDICAO, r.TEXTO, r.ID_PESSOA, r.ID_CENTRO_CUSTO, r.ID_PLANO_CONTA,
           r.HISTORICO, r.FORMA, r.LANCAR_AUTOMATICO, r.ORIGEM, r.QTD_USOS, k.CHAVE AS TEXTO_CHAVE
    FROM BANCO.Extrato_Linha l WITH (NOLOCK)
    CROSS APPLY (SELECT BANCO.fn_BANCO_Texto_Chave(l.HISTORICO) AS CHAVE) k
    INNER JOIN BANCO.Regra_Classificacao r WITH (NOLOCK)
            ON r.SINAL = CASE WHEN l.VALOR < 0 THEN 'D' ELSE 'C' END
           AND r.ATIVO = 1 AND r.DT_EXCLUSAO IS NULL
           AND (r.ID_CONTA IS NULL OR r.ID_CONTA = l.ID_CONTA)
           AND ((r.CONDICAO = 'IGUAL' AND r.TEXTO = k.CHAVE) OR (r.CONDICAO = 'CONTEM' AND CHARINDEX(r.TEXTO, k.CHAVE) > 0))
    WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha
      AND k.CHAVE <> N''
    ORDER BY CASE r.CONDICAO WHEN 'IGUAL' THEN 0 ELSE 1 END, CASE WHEN r.ID_CONTA IS NULL THEN 1 ELSE 0 END,
             LEN(r.TEXTO) DESC, r.QTD_USOS DESC, r.ID_REGRA DESC;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Lancar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Lança uma linha do extrato que não tem par no sistema (etapa
                04i4a, aprovado pelo Celso em 02/12/2026): tarifa, IOF, PIX
                avulso, rendimento. Numa só transação (tudo-ou-nada):
                  1) cria o lançamento a pagar (débito) ou a receber
                     (crédito), parcela única, emissão e vencimento na data
                     da linha, valor da linha (FIN.FIN_Lancamento_Gravar);
                  2) baixa a parcela na conta e na data da linha
                     (FIN.FIN_Baixa_Gravar), que gera o BANCO.Movimento;
                  3) concilia a linha com esse movimento.
                As regras do lançamento e da baixa são as das próprias
                procedures (nada repetido aqui): os avisos e o motivo valem
                para as duas (mesmos @AvisosConfirmados e @Motivo).
                Regras desta procedure:
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO), anterior ao
                            saldo inicial (ANTES_SALDO_INICIAL);
                  AVISO     crédito com cara de liquidação de cobrança
                            (LIQUIDACAO_COBRANCA, parâmetro
                            BANCO_LIQUIDACAO_TEXTOS: o normal é "Procurar
                            outros movimentos", para não duplicar a receita);
                            centro de custo de outra empresa
                            (CONTA_OUTRA_EMPRESA, o mesmo código da baixa).
                @SomenteConferir = 1: prévia (regras daqui + prévia do
                lançamento); as regras da baixa aparecem na gravação: se ela
                pedir confirmação, nada fica gravado e a resposta volta
                PENDENTE com os avisos dela.
                Chama as procedures do FIN por INSERT ... EXEC (o resultado
                delas não vai para a API); tabelas temporárias com nomes
                próprios (#Lc*) para não cruzar com as delas. Por isso quem
                chama de dentro de outra rotina (ou de um teste) não pode
                usar INSERT ... EXEC nesta: usa @SemResultado = 1 e as
                saídas @SucessoSaida, @PendenteSaida, @MensagemSaida e
                @IdLancamentoSaida. Dentro de transação aberta por quem
                chama, desfaz só o que fez (SAVE TRANSACTION, regra 17).
                Permissão: ALTERAR em BANCO_CONCILIACAO (e as do FIN: INCLUIR
                e BAIXAR em Contas a pagar ou a receber).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), ID_LANCAMENTO,
                ID_MOVIMENTO, PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4a).
    v1.1 (02/12/2026) - Etapa 04i4b: regras de classificação. Campos não
                        informados (parceiro, centro, conta do plano,
                        histórico, forma) vêm da regra que vale para a linha
                        (BANCO.fn_BANCO_Regra_Escolher; parceiro também do
                        padrão da conta). Ao gravar, @LembrarRegra = 1 aprende:
                        a regra usada sem mudança só soma um uso; com outra
                        classificação (ou sem regra), grava/atualiza a regra
                        IGUAL da conta para o texto-chave do histórico
                        (ORIGEM APRENDIDA). @LancarAutomatico (NULL = não
                        muda) marca a regra para lançar sozinha. O aviso
                        DUPLIC_VALOR do lançamento (mesmo parceiro e valor em
                        poucos dias) vale como confirmado: a linha do extrato
                        prova que houve as duas saídas (ex.: tarifas de saque).
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Lancar]
    @IdUsuario           INT,
    @IdExtratoLinha      BIGINT,
    @IdPessoa            INT             = NULL,
    @IdCentroCusto       INT             = NULL,
    @IdPlanoConta        INT             = NULL,
    @IdHistoricoPadrao   INT             = NULL,
    @Historico           NVARCHAR(200)   = NULL,
    @Documento           NVARCHAR(40)    = NULL,
    @Forma               VARCHAR(12)     = NULL,
    @Observacao          NVARCHAR(400)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @MarcarTipoParceiro  BIT             = 0,
    @LembrarRegra        BIT             = 1,
    @LancarAutomatico    BIT             = NULL,
    @SomenteConferir     BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdLancamentoSaida   BIGINT          = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Lancar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @IdConta      INT;
    DECLARE @IdEmpresaConta INT;
    DECLARE @Situacao     VARCHAR(10);
    DECLARE @DtLinha      DATE;
    DECLARE @ValorLinha   DECIMAL(18,2);
    DECLARE @Valor        DECIMAL(18,2);
    DECLARE @DtSaldoIni   DATE;
    DECLARE @Tipo         CHAR(1);
    DECLARE @FormaSug     VARCHAR(12);
    DECLARE @Liquidacao   BIT = 0;
    DECLARE @HistLinha    NVARCHAR(255);
    DECLARE @DocLinha     NVARCHAR(40);
    DECLARE @Parcelas     NVARCHAR(400);
    DECLARE @Itens        NVARCHAR(400);
    DECLARE @IdLancamento BIGINT;
    DECLARE @IdParcela    BIGINT;
    DECLARE @IdMovimento  BIGINT;
    DECLARE @Trava        INT;
    DECLARE @NomeTrava    NVARCHAR(255);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;
    DECLARE @PessoaConta  INT;
    DECLARE @RgId INT, @RgPessoa INT, @RgCentro INT, @RgPlano INT, @RgHist NVARCHAR(200), @RgForma VARCHAR(12), @RgCondicao VARCHAR(10);
    DECLARE @Chave        NVARCHAR(200);
    DECLARE @Sinal        CHAR(1);

    DROP TABLE IF EXISTS #LcRegra; DROP TABLE IF EXISTS #LcLanc; DROP TABLE IF EXISTS #LcBaixa;
    CREATE TABLE #LcRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #LcLanc  (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);
    CREATE TABLE #LcBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL,
                           PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'') + N',DUPLIC_VALOR';
        SET @Motivo            = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Observacao        = LTRIM(RTRIM(ISNULL(@Observacao, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR,
               @HistLinha = l.HISTORICO, @DocLinha = LEFT(l.DOCUMENTO, 40),
               @IdEmpresaConta = c.ID_EMPRESA, @DtSaldoIni = c.DT_SALDO_INICIAL, @PessoaConta = c.ID_PESSOA_PADRAO,
               @Tipo = s.TIPO, @FormaSug = s.FORMA, @Liquidacao = s.LIQUIDACAO
        FROM BANCO.Extrato_Linha l
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem = N'' AND ISNULL(@ValorLinha, 0) = 0
            SET @Mensagem = N'Linha do extrato com valor zero: ignore-a em vez de lançar.';
        IF @Mensagem <> N''
            GOTO Fim;

        -- campos não informados vêm da regra (04i4b) e do padrão da conta
        SELECT @RgId = g.ID_REGRA, @RgPessoa = g.ID_PESSOA, @RgCentro = g.ID_CENTRO_CUSTO, @RgPlano = g.ID_PLANO_CONTA,
               @RgHist = NULLIF(g.HISTORICO, N''), @RgForma = NULLIF(g.FORMA, ''), @RgCondicao = g.CONDICAO
        FROM BANCO.fn_BANCO_Regra_Escolher(@IdExtratoLinha) g;
        SET @IdPessoa      = ISNULL(@IdPessoa, ISNULL(@RgPessoa, @PessoaConta));
        SET @IdCentroCusto = ISNULL(@IdCentroCusto, @RgCentro);
        SET @IdPlanoConta  = ISNULL(@IdPlanoConta, @RgPlano);
        SET @Historico     = ISNULL(@Historico, @RgHist);
        SET @Forma         = ISNULL(NULLIF(LTRIM(RTRIM(@Forma)), ''), @RgForma);
        SET @Chave         = BANCO.fn_BANCO_Texto_Chave(@HistLinha);
        SET @Sinal         = CASE @Tipo WHEN 'P' THEN 'D' ELSE 'C' END;

        SET @Valor     = ABS(@ValorLinha);
        SET @Historico = LEFT(ISNULL(NULLIF(LTRIM(RTRIM(@Historico)), N''), @HistLinha), 200);
        SET @Documento = LTRIM(RTRIM(ISNULL(@Documento, @DocLinha)));
        SET @Forma     = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Forma)), ''), @FormaSug));
        SET @Parcelas  = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), @DtLinha, 23) + N'","valor":' + CONVERT(NVARCHAR(30), @Valor) + N'}]';

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');
        IF @DtSaldoIni IS NOT NULL AND @DtLinha < @DtSaldoIni
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('ANTES_SALDO_INICIAL', 'BLOQUEIO', N'A linha é anterior ao saldo inicial da conta (só histórico): não pode ser lançada.');
        IF @Liquidacao = 1
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LIQUIDACAO_COBRANCA', 'AVISO', N'Esta linha parece liquidação de cobrança (o banco credita junto as parcelas recebidas no dia). '
                    + N'O normal é usar "Procurar outros movimentos" e marcar as baixas das parcelas; lançar aqui pode duplicar a receita.');
        INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT 'CONTA_OUTRA_EMPRESA', 'AVISO', N'O centro de custo é de outra empresa (' + ISNULL(e.NOME_FANTASIA, N'') + N') e a conta é de '
               + ISNULL(ec.NOME_FANTASIA, N'') + N'. Confira se é isso mesmo.', 'idCentroCusto'
        FROM CAD.Centro_Custo cc
        INNER JOIN CAD.Empresa e  ON e.ID_EMPRESA = cc.ID_EMPRESA
        INNER JOIN CAD.Empresa ec ON ec.ID_EMPRESA = @IdEmpresaConta
        WHERE cc.ID_CENTRO_CUSTO = @IdCentroCusto AND cc.ID_EMPRESA <> @IdEmpresaConta;

        IF NOT EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            -- prévia do lançamento (as regras dele)
            SET @EtapaAtual = 'Prévia do lançamento';
            INSERT INTO #LcLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
            EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @Tipo, @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                 @IdPlanoConta = @IdPlanoConta, @IdHistoricoPadrao = @IdHistoricoPadrao, @Documento = @Documento,
                 @DtEmissao = @DtLinha, @DtCompetencia = @DtLinha, @Historico = @Historico, @Observacao = @Observacao,
                 @ValorTotal = @Valor, @Parcelas = @Parcelas, @AvisosConfirmados = @AvisosConfirmados,
                 @MotivoRetroativo = @Motivo, @MarcarTipoParceiro = @MarcarTipoParceiro, @SomenteConferir = 1;

            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, ISNULL(j.campo, '')
            FROM #LcLanc x
            CROSS APPLY OPENJSON(ISNULL(x.AVISOS, N'[]')) WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem',
                                                              idReferencia BIGINT '$.idReferencia', campo VARCHAR(40) '$.campo') j
            WHERE NOT EXISTS (SELECT 1 FROM #LcRegra r WHERE r.CODIGO = j.codigo);

            -- recusa sem aviso (campo obrigatório etc.)
            IF EXISTS (SELECT 1 FROM #LcLanc x WHERE x.SUCESSO = 0 AND x.PENDENTE = 0)
               AND NOT EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'BLOQUEIO')
                INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
                SELECT TOP 1 'LANCAMENTO', 'BLOQUEIO', ISNULL(x.MENSAGEM, N'O lançamento foi recusado.') FROM #LcLanc x;
        END;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #LcRegra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #LcRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF (EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM #LcRegra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 0 THEN N'Pronto para lançar.'
                                 WHEN EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5
                                      THEN N'Data fora da trava de datas: informe o motivo para gravar.'
                                 ELSE N'Confira os avisos antes de lançar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);
        DELETE FROM #LcLanc;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION LcLancar;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE')
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Gravação do lançamento';
        INSERT INTO #LcLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
        EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @Tipo, @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
             @IdPlanoConta = @IdPlanoConta, @IdHistoricoPadrao = @IdHistoricoPadrao, @Documento = @Documento,
             @DtEmissao = @DtLinha, @DtCompetencia = @DtLinha, @Historico = @Historico, @Observacao = @Observacao,
             @ValorTotal = @Valor, @Parcelas = @Parcelas, @AvisosConfirmados = @AvisosConfirmados,
             @MotivoRetroativo = @Motivo, @MarcarTipoParceiro = @MarcarTipoParceiro, @SomenteConferir = 0;

        SELECT TOP 1 @IdLancamento = x.ID FROM #LcLanc x WHERE x.SUCESSO = 1;
        IF @IdLancamento IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'O lançamento foi recusado.'), @Pendente = ISNULL(x.PENDENTE, 0),
                         @Avisos = ISNULL(NULLIF(x.AVISOS, N'[]'), @Avisos)
            FROM #LcLanc x;
            GOTO Fim;
        END;

        SELECT @IdParcela = p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento;
        SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @IdParcela) + N',"principal":' + CONVERT(NVARCHAR(30), @Valor) + N'}]';

        SET @EtapaAtual = 'Gravação da baixa';
        INSERT INTO #LcBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtLinha, @IdConta = @IdConta, @Forma = @Forma,
             @Itens = @Itens, @Documento = @Documento, @Observacao = N'Lançado pela conciliação do extrato.',
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;

        SELECT TOP 1 @IdMovimento = x.ID_MOVIMENTO FROM #LcBaixa x WHERE x.SUCESSO = 1;
        IF @IdMovimento IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'A baixa foi recusada.'), @Pendente = ISNULL(x.PENDENTE, 0)
            FROM #LcBaixa x;
            -- junta os avisos da baixa aos daqui, para a tela pedir a confirmação de todos
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, ISNULL(j.campo, '')
            FROM #LcBaixa x
            CROSS APPLY OPENJSON(ISNULL(x.AVISOS, N'[]')) WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem',
                                                              idReferencia BIGINT '$.idReferencia', campo VARCHAR(40) '$.campo') j
            WHERE NOT EXISTS (SELECT 1 FROM #LcRegra r WHERE r.CODIGO = j.codigo);
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                                  FROM #LcRegra r
                                  ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                                  FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
            SET @IdLancamento = NULL;
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Conciliação';
        UPDATE l
        SET l.SITUACAO = 'CONCILIADA', l.MOTIVO = N'Lançada pela conciliação (lançamento ' + CONVERT(NVARCHAR(20), @IdLancamento) + N').',
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;

        IF @@ROWCOUNT <> 1 OR (SELECT m.VALOR FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento) <> @ValorLinha
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SET @Mensagem = N'O movimento gerado não bate com a linha do extrato. Nada foi gravado.';
            SET @IdLancamento = NULL;
            GOTO Fim;
        END;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Linha', @IdExtratoLinha, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #LcRegra r WHERE r.CODIGO IN ('LIQUIDACAO_COBRANCA');

        -- regra de classificação (04i4b)
        SET @EtapaAtual = 'Regra';
        IF @RgId IS NOT NULL AND ISNULL(@RgPessoa, -1) = ISNULL(@IdPessoa, -1) AND @RgCentro = @IdCentroCusto AND @RgPlano = @IdPlanoConta
            UPDATE r
               SET r.QTD_USOS = r.QTD_USOS + 1, r.DT_ULTIMO_USO = @Agora,
                   r.LANCAR_AUTOMATICO = CASE WHEN @LembrarRegra = 1 THEN ISNULL(@LancarAutomatico, r.LANCAR_AUTOMATICO) ELSE r.LANCAR_AUTOMATICO END
            FROM BANCO.Regra_Classificacao r WHERE r.ID_REGRA = @RgId;
        ELSE IF @LembrarRegra = 1 AND @Chave <> N''
        BEGIN
            UPDATE r
               SET r.ID_PESSOA = @IdPessoa, r.ID_CENTRO_CUSTO = @IdCentroCusto, r.ID_PLANO_CONTA = @IdPlanoConta,
                   r.HISTORICO = CASE WHEN @Historico = LEFT(@HistLinha, 200) THEN N'' ELSE @Historico END,
                   r.FORMA = CASE WHEN @Forma = @FormaSug THEN '' ELSE @Forma END,
                   r.LANCAR_AUTOMATICO = ISNULL(@LancarAutomatico, r.LANCAR_AUTOMATICO), r.ORIGEM = 'APRENDIDA', r.ATIVO = 1,
                   r.QTD_USOS = r.QTD_USOS + 1, r.DT_ULTIMO_USO = @Agora, r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Regra_Classificacao r
            WHERE r.DT_EXCLUSAO IS NULL AND r.ID_CONTA = @IdConta AND r.SINAL = @Sinal AND r.CONDICAO = 'IGUAL' AND r.TEXTO = @Chave;

            IF @@ROWCOUNT = 0
                INSERT INTO BANCO.Regra_Classificacao (ID_CONTA, SINAL, CONDICAO, TEXTO, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, HISTORICO, FORMA,
                                                       LANCAR_AUTOMATICO, ORIGEM, QTD_USOS, DT_ULTIMO_USO, USUARIO_CRIACAO)
                VALUES (@IdConta, @Sinal, 'IGUAL', @Chave, @IdPessoa, @IdCentroCusto, @IdPlanoConta,
                        CASE WHEN @Historico = LEFT(@HistLinha, 200) THEN N'' ELSE @Historico END,
                        CASE WHEN @Forma = @FormaSug THEN '' ELSE @Forma END,
                        ISNULL(@LancarAutomatico, 0), 'APRENDIDA', 1, @Agora, @Usuario);
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Linha lançada e conciliada.';

Fim:
        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdLancamentoSaida = @IdLancamento;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@IdLancamento AS BIGINT) AS ID_LANCAMENTO, CAST(@IdMovimento AS BIGINT) AS ID_MOVIMENTO,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #LcRegra; DROP TABLE IF EXISTS #LcLanc; DROP TABLE IF EXISTS #LcBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível lançar a linha. O erro foi registrado para análise.', @IdLancamentoSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        DROP TABLE IF EXISTS #LcRegra; DROP TABLE IF EXISTS #LcLanc; DROP TABLE IF EXISTS #LcBaixa;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar a linha. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_LANCAMENTO, CAST(NULL AS BIGINT) AS ID_MOVIMENTO,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Lancar_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Dados para a ficha "Lançar pela linha" da conciliação (etapa
                04i4a): a linha do extrato, o tipo (P débito, R crédito), a
                forma sugerida, o aviso de liquidação de cobrança e o parceiro
                que já vem escolhido (parceiro padrão da conta,
                BANCO.Conta.ID_PESSOA_PADRAO). Conta do plano e centro de custo
                a tela busca pelo padrão do parceiro (FIN_Lancamento_Padroes_Obter).
                PODE_LANCAR = permissões ALTERAR na conciliação, INCLUIR e
                BAIXAR em Contas a pagar (débito) ou a receber (crédito).
                Permissão: VER em BANCO_CONCILIACAO.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4a).
    v1.1 (02/12/2026) - Etapa 04i4b: classificação pela regra que vale para a
                        linha (ID_REGRA, REGRA_TEXTO, REGRA_CONDICAO,
                        REGRA_AUTOMATICA, ID_CENTRO_CUSTO, ID_PLANO_CONTA,
                        HISTORICO_REGRA, FORMA da regra quando houver) e
                        TEXTO_CHAVE (o que a regra aprendida vai guardar).
  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Conciliacao_Lancar_Obter @IdUsuario = 2, @IdExtratoLinha = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Lancar_Obter]
    @IdUsuario       INT,
    @IdExtratoLinha  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Lancar_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (NOLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha)
            THROW 50001, N'Linha do extrato não encontrada.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT l.ID_EXTRATO_LINHA, l.ID_CONTA, c.DESCRICAO AS CONTA_DESCRICAO, c.ID_EMPRESA,
               l.DT_LANCAMENTO, l.VALOR, CAST(ABS(l.VALOR) AS DECIMAL(18,2)) AS VALOR_LANCAMENTO,
               l.TIPO_OFX, l.DOCUMENTO, l.HISTORICO, l.SITUACAO,
               s.TIPO, CAST(ISNULL(NULLIF(g.FORMA, ''), s.FORMA) AS VARCHAR(12)) AS FORMA, s.LIQUIDACAO,
               ISNULL(g.ID_PESSOA, c.ID_PESSOA_PADRAO) AS ID_PESSOA, g.ID_CENTRO_CUSTO, g.ID_PLANO_CONTA,
               ISNULL(g.HISTORICO, N'') AS HISTORICO_REGRA, g.ID_REGRA, ISNULL(g.TEXTO, N'') AS REGRA_TEXTO,
               ISNULL(g.CONDICAO, '') AS REGRA_CONDICAO, ISNULL(g.LANCAR_AUTOMATICO, 0) AS REGRA_AUTOMATICA,
               BANCO.fn_BANCO_Texto_Chave(l.HISTORICO) AS TEXTO_CHAVE,
               CAST(CASE WHEN c.DT_SALDO_INICIAL IS NOT NULL AND l.DT_LANCAMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS ANTES_SALDO_INICIAL,
               CAST(CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 1
                          AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE s.TIPO WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'INCLUIR') = 1
                          AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE s.TIPO WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'BAIXAR') = 1
                         THEN 1 ELSE 0 END AS BIT) AS PODE_LANCAR
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        OUTER APPLY BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) g
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a linha do extrato. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Linhas do extrato do banco no período, lado esquerdo da tela
                Bancos › Conciliação (etapa 04i2c), com as sugestões de cada
                linha pendente (até 5, pelos PONTOS da
                BANCO.fn_BANCO_Conciliacao_Candidatos), os movimentos já
                ligados (conciliadas) e o par da devolução do banco.
                @Situacao: TODAS (padrão), PENDENTE, SUGESTAO (pendente com
                candidato), SEM_PAR (pendente sem candidato), CONCILIADA,
                IGNORADA. @Procurar: histórico, documento ou valor.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
                Colunas: ID_EXTRATO_LINHA, DT_LANCAMENTO, VALOR, TIPO_OFX,
                DOCUMENTO, HISTORICO, FITID, SITUACAO, MOTIVO, DT_SITUACAO,
                USUARIO_SITUACAO, ID_EXTRATO_ARQUIVO, ARQUIVO, QTD_SUGESTOES,
                SUGESTOES (JSON: idMovimento, data, valor, tipo, historico,
                documento, pessoa, idLancamento, dias, docIgual, pontos,
                confianca), MOVIMENTOS (JSON: idMovimento, data, valor, tipo,
                historico, documento, pessoa, idLancamento),
                ID_DEVOLUCAO_PAR, ANTES_SALDO_INICIAL.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).
    v1.1 (02/12/2026) - Etapa 04i4b: nas pendentes, LIQUIDACAO (parece
                        liquidação de cobrança) e a regra de classificação que
                        vale para a linha (ID_REGRA, REGRA_AUTOMATICA e
                        REGRA_RESUMO: parceiro · conta do plano · centro).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = 2, @IdConta = 1, @Situacao = 'PENDENTE';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Listar]
    @IdUsuario  INT,
    @IdConta    INT,
    @De         DATE          = NULL,
    @Ate        DATE          = NULL,
    @Situacao   VARCHAR(10)   = 'TODAS',
    @Procurar   NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Listar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias     INT;
    DECLARE @Tolerancia  INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            THROW 50001, N'Conta não encontrada ou sem banco (caixa e permuta não têm extrato).', 1;

        SET @MaxDias    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        SET @Tolerancia = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @Ate = ISNULL(@Ate, @Hoje);
        SET @De  = ISNULL(@De, DATEADD(DAY, -30, @Ate));
        IF @De > @Ate
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @De, @Ate) > @MaxDias
            THROW 50001, N'Período grande demais para a conciliação. Escolha um período menor.', 1;
        DECLARE @ProcValor DECIMAL(18,2);

        SET @Situacao = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Situacao)), ''), 'TODAS'));
        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');
        SET @ProcValor = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Procurar, N'.', N''), N',', N'.'));

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #LC (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL,
                          PONTOS INT NOT NULL, CONFIANCA VARCHAR(5) NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
        INSERT INTO #LC (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL, PONTOS, CONFIANCA)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL, c.PONTOS, c.CONFIANCA
        FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;

        CREATE TABLE #LD (ID_A BIGINT NOT NULL, ID_B BIGINT NOT NULL);
        INSERT INTO #LD (ID_A, ID_B)
        SELECT d.ID_EXTRATO_LINHA_SAIDA, d.ID_EXTRATO_LINHA_VOLTA FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia) d
        UNION ALL
        SELECT d.ID_EXTRATO_LINHA_VOLTA, d.ID_EXTRATO_LINHA_SAIDA FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia) d;

        SELECT l.ID_EXTRATO_LINHA, CONVERT(VARCHAR(10), l.DT_LANCAMENTO, 23) AS DT_LANCAMENTO, l.VALOR, l.TIPO_OFX, l.DOCUMENTO, l.HISTORICO, l.FITID,
               l.SITUACAO, l.MOTIVO, ISNULL(CONVERT(VARCHAR(19), l.DT_SITUACAO, 120), '') AS DT_SITUACAO, ISNULL(l.USUARIO_SITUACAO, N'') AS USUARIO_SITUACAO,
               l.ID_EXTRATO_ARQUIVO, a.NOME_ARQUIVO AS ARQUIVO,
               (SELECT COUNT(*) FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA) AS QTD_SUGESTOES,
               ISNULL((SELECT TOP 5 m.ID_MOVIMENTO AS idMovimento, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS data, m.VALOR AS valor, m.TIPO AS tipo,
                              m.HISTORICO AS historico, m.DOCUMENTO AS documento, ISNULL(o.PESSOA, N'') AS pessoa, ISNULL(o.ID_LANCAMENTO, 0) AS idLancamento,
                              x.DIAS AS dias, x.DOC_IGUAL AS docIgual, x.PONTOS AS pontos, x.CONFIANCA AS confianca
                       FROM #LC x
                       INNER JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = x.ID_MOVIMENTO
                       OUTER APPLY (SELECT TOP 1 lc.ID_LANCAMENTO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA
                                    FROM FIN.Baixa bx WITH (NOLOCK)
                                    INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                                    INNER JOIN FIN.Lancamento lc WITH (NOLOCK) ON lc.ID_LANCAMENTO = p.ID_LANCAMENTO
                                    LEFT  JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = lc.ID_PESSOA
                                    WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO ORDER BY bx.ID_BAIXA) o
                       WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
                       ORDER BY x.PONTOS DESC, m.DT_MOVIMENTO, m.ID_MOVIMENTO
                       FOR JSON PATH), N'[]') AS SUGESTOES,
               ISNULL((SELECT m.ID_MOVIMENTO AS idMovimento, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS data, m.VALOR AS valor, m.TIPO AS tipo,
                              m.HISTORICO AS historico, m.DOCUMENTO AS documento, ISNULL(o.PESSOA, N'') AS pessoa, ISNULL(o.ID_LANCAMENTO, 0) AS idLancamento
                       FROM BANCO.Movimento m WITH (NOLOCK)
                       OUTER APPLY (SELECT TOP 1 lc.ID_LANCAMENTO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA
                                    FROM FIN.Baixa bx WITH (NOLOCK)
                                    INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                                    INNER JOIN FIN.Lancamento lc WITH (NOLOCK) ON lc.ID_LANCAMENTO = p.ID_LANCAMENTO
                                    LEFT  JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = lc.ID_PESSOA
                                    WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO ORDER BY bx.ID_BAIXA) o
                       WHERE m.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA AND l.SITUACAO = 'CONCILIADA'
                       ORDER BY m.DT_MOVIMENTO, m.ID_MOVIMENTO
                       FOR JSON PATH), N'[]') AS MOVIMENTOS,
               (SELECT TOP 1 d.ID_B FROM #LD d WHERE d.ID_A = l.ID_EXTRATO_LINHA) AS ID_DEVOLUCAO_PAR,
               CAST(CASE WHEN l.DT_LANCAMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS ANTES_SALDO_INICIAL,
               CAST(CASE WHEN l.SITUACAO = 'PENDENTE' THEN s.LIQUIDACAO ELSE 0 END AS BIT) AS LIQUIDACAO,
               g.ID_REGRA, CAST(ISNULL(g.LANCAR_AUTOMATICO, 0) AS BIT) AS REGRA_AUTOMATICA,
               CASE WHEN g.ID_REGRA IS NULL THEN N''
                    ELSE ISNULL(ISNULL(NULLIF(rp.NOME_FANTASIA, N''), rp.NOME) + N' · ', N'') + rpc.DESCRICAO + N' · ' + rcc.DESCRICAO END AS REGRA_RESUMO
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
        INNER JOIN BANCO.Extrato_Arquivo a WITH (NOLOCK) ON a.ID_EXTRATO_ARQUIVO = l.ID_EXTRATO_ARQUIVO
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        OUTER APPLY (SELECT x.ID_REGRA, x.LANCAR_AUTOMATICO, x.ID_PESSOA, x.ID_PLANO_CONTA, x.ID_CENTRO_CUSTO
                     FROM BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) x WHERE l.SITUACAO = 'PENDENTE') g
        LEFT  JOIN CAD.Pessoa rp        WITH (NOLOCK) ON rp.ID_PESSOA = g.ID_PESSOA
        LEFT  JOIN CAD.Plano_Conta rpc  WITH (NOLOCK) ON rpc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo rcc WITH (NOLOCK) ON rcc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
        WHERE l.ID_CONTA = @IdConta
          AND l.DT_LANCAMENTO BETWEEN @De AND @Ate
          AND (@Situacao = 'TODAS'
               OR (@Situacao IN ('PENDENTE', 'CONCILIADA', 'IGNORADA') AND l.SITUACAO = @Situacao)
               OR (@Situacao = 'SUGESTAO' AND l.SITUACAO = 'PENDENTE' AND EXISTS (SELECT 1 FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA))
               OR (@Situacao = 'SEM_PAR' AND l.SITUACAO = 'PENDENTE' AND NOT EXISTS (SELECT 1 FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
          AND (@Procurar IS NULL OR l.HISTORICO LIKE N'%' + @Procurar + N'%' OR l.DOCUMENTO LIKE N'%' + @Procurar + N'%'
               OR (@ProcValor IS NOT NULL AND ABS(l.VALOR) = ABS(@ProcValor)))
        ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA;

        DROP TABLE IF EXISTS #LC; DROP TABLE IF EXISTS #LD;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar a conciliação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Regras_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Lança de uma vez as linhas pendentes do extrato que têm regra
                de classificação (etapa 04i4b, aprovado em 02/12/2026), cada
                uma pela BANCO_Conciliacao_Lancar (mesmas regras do lançamento
                e da baixa; cada linha é tudo-ou-nada: as outras seguem).
                Dois usos:
                  - "Lançar as selecionadas" (@Linhas = IDs separados por
                    vírgula; NULL = todas as pendentes da conta com regra);
                  - lançamento automático depois da importação
                    (@SoAutomaticas = 1): só com o parâmetro
                    BANCO_REGRA_LANCAR_AUTOMATICO = S e só regras marcadas
                    "lançar sozinho"; ficam de fora as linhas com par possível
                    no sistema e as que parecem liquidação de cobrança.
                Linha com aviso ou motivo a confirmar não é lançada em lote
                (fica PENDENTE para lançar uma a uma, com a confirmação).
                @SomenteConferir = 1: prévia de cada linha, nada gravado.
                Laço por linha (exceção à regra 6: cada linha passa por todas
                as regras do FIN; volume pequeno, dezenas por mês).
                Quem chama de dentro de outra rotina ou de um teste usa
                @SemResultado = 1 e as saídas (a Lancar usa INSERT ... EXEC).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD (linhas com regra),
                QTD_OK (lançadas, ou prontas na prévia), QTD_PENDENTES,
                QTD_RECUSADAS, LINHAS (JSON: idLinha, data, valor, historico,
                idRegra, regra, resultado OK/PENDENTE/RECUSADA, mensagem,
                idLancamento).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
    @IdUsuario         INT,
    @IdConta           INT,
    @Linhas            NVARCHAR(MAX)  = NULL,
    @SoAutomaticas     BIT            = 0,
    @SomenteConferir   BIT            = 1,
    @SemResultado      BIT            = 0,
    @QtdSaida          INT            = NULL OUTPUT,
    @QtdOkSaida        INT            = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Regras_Aplicar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Ordem       INT = 0;
    DECLARE @IdLinha     BIGINT;
    DECLARE @Suc BIT, @Pen BIT, @Msg NVARCHAR(400), @IdLanc BIGINT;
    DECLARE @Qtd INT = 0, @QtdOk INT = 0, @QtdPen INT = 0, @QtdRec INT = 0;

    DROP TABLE IF EXISTS #RaLinha;
    CREATE TABLE #RaLinha (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL, ID_REGRA INT NOT NULL,
                           RESULTADO VARCHAR(10) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), ID_LANCAMENTO BIGINT NULL);

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta)
            SET @Mensagem = N'Conta não encontrada.';
        IF @Mensagem = N'' AND @SoAutomaticas = 1 AND ISNULL(SIS.fn_SIS_Parametro('BANCO_REGRA_LANCAR_AUTOMATICO'), N'N') <> N'S'
        BEGIN
            SET @Sucesso = 1;
            SET @Mensagem = N'Lançamento automático pelas regras desligado (parâmetro BANCO_REGRA_LANCAR_AUTOMATICO).';
        END;
        IF @Mensagem <> N''
            GOTO Fim;

        INSERT INTO #RaLinha (ID_EXTRATO_LINHA, ID_REGRA)
        SELECT l.ID_EXTRATO_LINHA, g.ID_REGRA
        FROM BANCO.Extrato_Linha l
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) g
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        WHERE l.ID_CONTA = @IdConta AND l.SITUACAO = 'PENDENTE'
          AND (c.DT_SALDO_INICIAL IS NULL OR l.DT_LANCAMENTO >= c.DT_SALDO_INICIAL)
          AND (@Linhas IS NULL OR l.ID_EXTRATO_LINHA IN (SELECT TRY_CONVERT(BIGINT, LTRIM(RTRIM(x.value))) FROM STRING_SPLIT(@Linhas, N',') x))
          AND (@SoAutomaticas = 0
               OR (g.LANCAR_AUTOMATICO = 1 AND s.LIQUIDACAO = 0
                   AND NOT EXISTS (SELECT 1 FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) k WHERE k.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
        ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA;
        SET @Qtd = @@ROWCOUNT;

        SET @EtapaAtual = CASE WHEN @SomenteConferir = 1 THEN 'Prévia' ELSE 'Lançamento' END;
        WHILE 1 = 1
        BEGIN
            SELECT TOP 1 @Ordem = r.ORDEM, @IdLinha = r.ID_EXTRATO_LINHA FROM #RaLinha r WHERE r.ORDEM > @Ordem ORDER BY r.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;
            SELECT @Suc = NULL, @Pen = NULL, @Msg = NULL, @IdLanc = NULL;
            EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @LembrarRegra = 1,
                 @SomenteConferir = @SomenteConferir, @SemResultado = 1,
                 @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdLancamentoSaida = @IdLanc OUTPUT;
            UPDATE #RaLinha
               SET RESULTADO = CASE WHEN ISNULL(@Pen, 0) = 1 THEN 'PENDENTE' WHEN ISNULL(@Suc, 0) = 1 THEN 'OK' ELSE 'RECUSADA' END,
                   MENSAGEM = ISNULL(@Msg, N''), ID_LANCAMENTO = @IdLanc
            WHERE ORDEM = @Ordem;
        END;

        SELECT @QtdOk = SUM(CASE WHEN RESULTADO = 'OK' THEN 1 ELSE 0 END), @QtdPen = SUM(CASE WHEN RESULTADO = 'PENDENTE' THEN 1 ELSE 0 END),
               @QtdRec = SUM(CASE WHEN RESULTADO = 'RECUSADA' THEN 1 ELSE 0 END)
        FROM #RaLinha;
        SELECT @QtdOk = ISNULL(@QtdOk, 0), @QtdPen = ISNULL(@QtdPen, 0), @QtdRec = ISNULL(@QtdRec, 0);

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @Qtd = 0 THEN N'Nenhuma linha pendente com regra para lançar.'
                             WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) prontas para lançar.'
                             ELSE CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) lançadas e conciliadas.' END
                        + CASE WHEN @QtdPen > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdPen) + N' pedem confirmação: lance uma a uma.' ELSE N'' END
                        + CASE WHEN @QtdRec > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdRec) + N' recusadas (veja o motivo).' ELSE N'' END;

Fim:
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, @QtdOk AS QTD_OK, @QtdPen AS QTD_PENDENTES,
               @QtdRec AS QTD_RECUSADAS,
               CAST(ISNULL((SELECT r.ID_EXTRATO_LINHA AS idLinha, CONVERT(VARCHAR(10), l.DT_LANCAMENTO, 23) AS data, l.VALOR AS valor,
                                   l.HISTORICO AS historico, r.ID_REGRA AS idRegra,
                                   ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) + N' · ', N'') + pc.DESCRICAO + N' · ' + cc.DESCRICAO AS regra,
                                   r.RESULTADO AS resultado, r.MENSAGEM AS mensagem, r.ID_LANCAMENTO AS idLancamento
                            FROM #RaLinha r
                            INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = r.ID_EXTRATO_LINHA
                            INNER JOIN BANCO.Regra_Classificacao g ON g.ID_REGRA = r.ID_REGRA
                            LEFT  JOIN CAD.Pessoa pe ON pe.ID_PESSOA = g.ID_PESSOA
                            INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
                            INNER JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
                            ORDER BY r.ORDEM
                            FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS LINHAS;

        DROP TABLE IF EXISTS #RaLinha;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        DROP TABLE IF EXISTS #RaLinha;
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar pelas regras. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD, @QtdOk AS QTD_OK, 0 AS QTD_PENDENTES, 0 AS QTD_RECUSADAS, CAST(N'[]' AS NVARCHAR(MAX)) AS LINHAS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Regra_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Regra_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Regras de classificação do extrato (aba Regras da tela Bancos ›
                Conciliação, etapa 04i4b), sem as excluídas. @IdConta: só as
                da conta e as gerais (NULL = todas). @Procurar: texto da regra,
                parceiro, centro ou conta do plano. @SoAtivas = 1 esconde as
                desativadas.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Regra_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Regra_Listar]
    @IdUsuario  INT,
    @IdConta    INT            = NULL,
    @Procurar   NVARCHAR(100)  = NULL,
    @SoAtivas   BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Regra_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');

        SET @EtapaAtual = 'Consulta';
        SELECT r.ID_REGRA, r.ID_CONTA, ISNULL(c.DESCRICAO, N'Todas as contas') AS CONTA_DESCRICAO,
               r.SINAL, CASE r.SINAL WHEN 'D' THEN N'Débito (saída)' ELSE N'Crédito (entrada)' END AS SINAL_DESCRICAO,
               r.CONDICAO, r.TEXTO, r.ID_PESSOA, ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'') AS PESSOA,
               r.ID_CENTRO_CUSTO, cc.CODIGO + N' - ' + cc.DESCRICAO AS CENTRO,
               r.ID_PLANO_CONTA, ISNULL(v.CODIGO + N' - ', N'') + pc.DESCRICAO AS PLANO,
               r.HISTORICO, r.FORMA, r.LANCAR_AUTOMATICO, r.ORIGEM, r.QTD_USOS, r.DT_ULTIMO_USO, r.ATIVO,
               r.DT_CRIACAO, r.USUARIO_CRIACAO, r.DT_ALTERACAO, ISNULL(r.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM BANCO.Regra_Classificacao r WITH (NOLOCK)
        LEFT  JOIN BANCO.Conta c          WITH (NOLOCK) ON c.ID_CONTA = r.ID_CONTA
        LEFT  JOIN CAD.Pessoa pe          WITH (NOLOCK) ON pe.ID_PESSOA = r.ID_PESSOA
        INNER JOIN CAD.Centro_Custo cc    WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = r.ID_CENTRO_CUSTO
        INNER JOIN CAD.Plano_Conta pc     WITH (NOLOCK) ON pc.ID_PLANO_CONTA = r.ID_PLANO_CONTA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v WITH (NOLOCK) ON v.ID_PLANO_CONTA = r.ID_PLANO_CONTA
        WHERE r.DT_EXCLUSAO IS NULL
          AND (@IdConta IS NULL OR r.ID_CONTA IS NULL OR r.ID_CONTA = @IdConta)
          AND (@SoAtivas = 0 OR r.ATIVO = 1)
          AND (@Procurar IS NULL OR r.TEXTO LIKE N'%' + @Procurar + N'%' OR pe.NOME LIKE N'%' + @Procurar + N'%'
               OR pe.NOME_FANTASIA LIKE N'%' + @Procurar + N'%' OR cc.DESCRICAO LIKE N'%' + @Procurar + N'%'
               OR pc.DESCRICAO LIKE N'%' + @Procurar + N'%' OR r.HISTORICO LIKE N'%' + @Procurar + N'%')
        ORDER BY r.SINAL, r.TEXTO, r.ID_REGRA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar as regras. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Regra_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Regra_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Inclui (@IdRegra NULL) ou altera uma regra de classificação
                do extrato pela aba Regras (etapa 04i4b). A regra gravada aqui
                fica com ORIGEM = MANUAL. O texto é guardado como texto-chave
                (BANCO.fn_BANCO_Texto_Chave), o mesmo usado na comparação.
                Recusa: texto vazio (só números), sinal/condição/forma
                inválidos, centro, conta do plano, parceiro ou conta bancária
                inexistentes ou inativos, regra igual já existente (mesma
                conta, sinal, condição e texto).
                Permissão: INCLUIR (nova) ou ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Regra_Gravar]
    @IdUsuario         INT,
    @IdRegra           INT            = NULL,
    @IdConta           INT            = NULL,
    @Sinal             CHAR(1)        = NULL,
    @Condicao          VARCHAR(10)    = NULL,
    @Texto             NVARCHAR(400)  = NULL,
    @IdPessoa          INT            = NULL,
    @IdCentroCusto     INT            = NULL,
    @IdPlanoConta      INT            = NULL,
    @Historico         NVARCHAR(200)  = NULL,
    @Forma             VARCHAR(12)    = NULL,
    @LancarAutomatico  BIT            = 0,
    @Ativo             BIT            = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Regra_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Chave      NVARCHAR(200);

    BEGIN TRY
        SET @Sinal            = UPPER(LTRIM(RTRIM(ISNULL(@Sinal, ''))));
        SET @Condicao         = UPPER(LTRIM(RTRIM(ISNULL(@Condicao, 'IGUAL'))));
        SET @Chave            = BANCO.fn_BANCO_Texto_Chave(@Texto);
        SET @Historico        = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Forma            = UPPER(LTRIM(RTRIM(ISNULL(@Forma, ''))));
        SET @LancarAutomatico = ISNULL(@LancarAutomatico, 0);
        SET @Ativo            = ISNULL(@Ativo, 1);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', CASE WHEN @IdRegra IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar regras da conciliação.';
        IF @Recusa = N'' AND @IdRegra IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Regra_Classificacao r WHERE r.ID_REGRA = @IdRegra AND r.DT_EXCLUSAO IS NULL)
            SET @Recusa = N'Regra não encontrada.';
        IF @Recusa = N'' AND @Sinal NOT IN ('D', 'C')
            SET @Recusa = N'Escolha se a regra vale para débitos (saídas) ou créditos (entradas).';
        IF @Recusa = N'' AND @Condicao NOT IN ('IGUAL', 'CONTEM')
            SET @Recusa = N'Condição inválida.';
        IF @Recusa = N'' AND @Chave = N''
            SET @Recusa = N'Informe o texto do histórico (palavras sem números, ex.: TARIFA PACOTE).';
        IF @Recusa = N'' AND @IdConta IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL)
            SET @Recusa = N'Conta bancária não encontrada ou desativada.';
        IF @Recusa = N'' AND @IdPessoa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa)
            SET @Recusa = N'Parceiro não encontrado.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND c.ATIVO = 1)
            SET @Recusa = N'Escolha um centro de custo ativo.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta c WHERE c.ID_PLANO_CONTA = @IdPlanoConta AND c.ATIVO = 1)
            SET @Recusa = N'Escolha uma conta do plano ativa.';
        IF @Recusa = N'' AND @Forma NOT IN ('', 'PIX', 'BOLETO', 'TED', 'DOC', 'DEBITO', 'DINHEIRO', 'CHEQUE', 'PERMUTA', 'CARTAO', 'OUTRA')
            SET @Recusa = N'Forma de pagamento inválida.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM BANCO.Regra_Classificacao r
                                     WHERE r.DT_EXCLUSAO IS NULL AND r.SINAL = @Sinal AND r.CONDICAO = @Condicao AND r.TEXTO = @Chave
                                       AND ISNULL(r.ID_CONTA, 0) = ISNULL(@IdConta, 0) AND r.ID_REGRA <> ISNULL(@IdRegra, 0))
            SET @Recusa = N'Já existe uma regra com este texto para esta conta: altere a que existe.';
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        IF @IdRegra IS NULL
        BEGIN
            INSERT INTO BANCO.Regra_Classificacao (ID_CONTA, SINAL, CONDICAO, TEXTO, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, HISTORICO, FORMA,
                                                   LANCAR_AUTOMATICO, ORIGEM, ATIVO, USUARIO_CRIACAO)
            VALUES (@IdConta, @Sinal, @Condicao, @Chave, @IdPessoa, @IdCentroCusto, @IdPlanoConta, @Historico, @Forma,
                    @LancarAutomatico, 'MANUAL', @Ativo, ISNULL(@Usuario, N'sistema'));
            SET @IdRegra = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE r
               SET r.ID_CONTA = @IdConta, r.SINAL = @Sinal, r.CONDICAO = @Condicao, r.TEXTO = @Chave, r.ID_PESSOA = @IdPessoa,
                   r.ID_CENTRO_CUSTO = @IdCentroCusto, r.ID_PLANO_CONTA = @IdPlanoConta, r.HISTORICO = @Historico, r.FORMA = @Forma,
                   r.LANCAR_AUTOMATICO = @LancarAutomatico, r.ORIGEM = 'MANUAL', r.ATIVO = @Ativo,
                   r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Regra_Classificacao r
            WHERE r.ID_REGRA = @IdRegra;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Regra gravada.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a regra. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Regra_Excluir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Regra_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Exclui uma regra de classificação do extrato (etapa 04i4b):
                marca DT_EXCLUSAO (a regra some da lista e deixa de valer; a
                auditoria guarda o que ela era). Para só parar de usar por um
                tempo, desative pela ficha da regra.
                Permissão: EXCLUIR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Regra_Excluir]
    @IdUsuario  INT,
    @IdRegra    INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Regra_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'EXCLUIR') = 0
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Você não tem permissão para excluir regras da conciliação.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        UPDATE r
           SET r.ATIVO = 0, r.DT_EXCLUSAO = SYSDATETIME(), r.USUARIO_EXCLUSAO = ISNULL(@Usuario, N'sistema'),
               r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Regra_Classificacao r
        WHERE r.ID_REGRA = @IdRegra AND r.DT_EXCLUSAO IS NULL;

        IF @@ROWCOUNT = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Regra não encontrada.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
        ELSE
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Regra excluída.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível excluir a regra. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.rl_sistemacmj_api.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : papel [rl_sistemacmj_api]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Papel do banco usado pelo login da API e do serviço do
                sistema (CLAUDE.md seção 2): só EXECUTA procedures e
                functions dos schemas do sistema; não lê nem grava tabela
                direto (as procedures fazem isso por encadeamento de dono).
                Proteções a mais:
                  - DENY de INSERT/UPDATE/DELETE em SIS.Auditoria (além da
                    trigger de proteção);
                  - DENY de EXECUTE no gerador de triggers (só instalação);
                  - DENY de EXECUTE no registro de atualização (só o atualizar.cmd);
                  - DENY de EXECUTE nas procedures internas da lixeira e do
                    desfazer (só chamadas por dentro, pelas procedures das
                    telas, com EXECUTE AS OWNER).
                O login e o usuário do banco (ex.: sistemacmj_api) são
                criados na instalação do servidor (instalador / MASTER), que
                também coloca o usuário neste papel: a senha nunca fica em
                arquivo do projeto.
                Idempotente: pode rodar de novo.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (22/11/2026) - DENY em SIS_Atualizacao_Registrar (etapa 03h).
    v1.2 (22/11/2026) - Etapa 04b (P20): DENY nas procedures internas da
                        lixeira e do desfazer.
    v1.3 (25/11/2026) - Etapa 04f: DENY na trava própria do lançamento
                        (FIN_Lancamento_Trava_Conferir).
    v1.4 (30/11/2026) - Etapa 04i2a: DENY no motor da conciliação automática
                        (BANCO_Conciliacao_Auto_Aplicar).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF DATABASE_PRINCIPAL_ID(N'rl_sistemacmj_api') IS NULL
    CREATE ROLE [rl_sistemacmj_api] AUTHORIZATION [dbo];
GO

DECLARE @Sql NVARCHAR(MAX) = N'';

SELECT @Sql = @Sql + N'GRANT EXECUTE ON SCHEMA::' + QUOTENAME(s.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.schemas s
WHERE s.name IN (N'SIS', N'CAD', N'BANCO', N'IMOB', N'VENDA', N'FIN', N'COBR', N'OBRA', N'GER', N'COMP');

EXEC sys.sp_executesql @Sql;
GO

DENY INSERT, UPDATE, DELETE ON [SIS].[Auditoria] TO [rl_sistemacmj_api];
DENY EXECUTE ON [SIS].[SIS_Auditoria_Trigger_Gerar] TO [rl_sistemacmj_api];
IF OBJECT_ID(N'[SIS].[SIS_Atualizacao_Registrar]', N'P') IS NOT NULL
    DENY EXECUTE ON [SIS].[SIS_Atualizacao_Registrar] TO [rl_sistemacmj_api];
GO

DECLARE @Internas NVARCHAR(MAX) = N'';
SELECT @Internas = @Internas + N'DENY EXECUTE ON ' + QUOTENAME(OBJECT_SCHEMA_NAME(o.object_id)) + N'.' + QUOTENAME(o.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.objects o
WHERE o.type = 'P'
  AND o.object_id IN (OBJECT_ID(N'[SIS].[SIS_Lixeira_Marcar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Apagar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Referencias]'),
                      OBJECT_ID(N'[SIS].[SIS_Tabela_Trava_Conferir]'), OBJECT_ID(N'[SIS].[SIS_Historico_Desfazer_Montar]'),
                      OBJECT_ID(N'[FIN].[FIN_Lancamento_Trava_Conferir]'), OBJECT_ID(N'[BANCO].[BANCO_Conciliacao_Auto_Aplicar]'));
EXEC sys.sp_executesql @Internas;
GO

PRINT N'Pacote 04i concluído sem erro.';
GO

SET NOEXEC OFF;
GO
