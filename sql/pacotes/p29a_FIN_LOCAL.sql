/*******************************************************************************
  Pacote      : P29a - recibo de recebimento, banco (FIN.Recibo, FIN.Recibo_Item, FIN.Recibo_Numeracao, FIN_Recibo_Emitir, tg_FIN_Baixa_Recibo, fn_SIS_Valor_Extenso, parametros 194 a 196); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 22/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p37 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P29a_Homologacao_Recibo.sql, 04g, P50, P50b2a, 02d e AMc.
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
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Valor_Extenso.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Valor_Extenso]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Valor em reais por extenso, para recibos, contratos, termos de
                quitação e declarações. Ex.: 1234.56 = "mil duzentos e trinta e
                quatro reais e cinquenta e seis centavos".
                Vai até 999 trilhões. NULL, negativo ou acima disso devolve
                texto vazio (nunca NULL): quem chama confere.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).

  Homologação (LOCAL):
    -- SELECT SIS.fn_SIS_Valor_Extenso(1234.56);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Valor_Extenso] (@Valor DECIMAL(18,2))
RETURNS NVARCHAR(600)
AS
BEGIN
    IF @Valor IS NULL OR @Valor < 0 OR @Valor >= 1000000000000000 RETURN N'';
    IF @Valor = 0 RETURN N'zero reais';

    DECLARE @I     BIGINT = CONVERT(BIGINT, FLOOR(@Valor));
    DECLARE @Cent  INT    = CONVERT(INT, (@Valor - FLOOR(@Valor)) * 100);
    DECLARE @Res   NVARCHAR(600) = N'';
    DECLARE @T     NVARCHAR(100);
    DECLARE @K     INT = 4;           -- 4 trilhão, 3 bilhão, 2 milhão, 1 mil, 0 unidade, -1 centavos
    DECLARE @Ant   INT = NULL;        -- último grupo escrito
    DECLARE @Pot   BIGINT;
    DECLARE @G     INT;
    DECLARE @D     INT;

    WHILE @K >= -1
    BEGIN
        IF @K >= 0
        BEGIN
            SET @Pot = POWER(CAST(1000 AS BIGINT), @K);
            SET @G   = CONVERT(INT, (@I / @Pot) % 1000);
        END
        ELSE
            SET @G = @Cent;

        IF @G > 0
        BEGIN
            -- o grupo de até três algarismos
            SET @D = @G % 100;
            SET @T = CASE WHEN @G = 100 THEN N'cem'
                          WHEN @G > 100 THEN CHOOSE(@G / 100, N'cento', N'duzentos', N'trezentos', N'quatrocentos', N'quinhentos',
                                                    N'seiscentos', N'setecentos', N'oitocentos', N'novecentos')
                          ELSE N'' END;
            IF @D > 0
                SET @T = @T + CASE WHEN @T <> N'' THEN N' e ' ELSE N'' END
                       + CASE WHEN @D < 20
                              THEN CHOOSE(@D, N'um', N'dois', N'três', N'quatro', N'cinco', N'seis', N'sete', N'oito', N'nove', N'dez', N'onze',
                                          N'doze', N'treze', N'quatorze', N'quinze', N'dezesseis', N'dezessete', N'dezoito', N'dezenove')
                              ELSE CHOOSE(@D / 10 - 1, N'vinte', N'trinta', N'quarenta', N'cinquenta', N'sessenta', N'setenta', N'oitenta', N'noventa')
                                   + CASE WHEN @D % 10 > 0
                                          THEN N' e ' + CHOOSE(@D % 10, N'um', N'dois', N'três', N'quatro', N'cinco', N'seis', N'sete', N'oito', N'nove')
                                          ELSE N'' END END;

            IF @K = -1
                SET @Res = @Res + CASE WHEN @Res <> N'' THEN N' e ' ELSE N'' END + @T + CASE WHEN @G = 1 THEN N' centavo' ELSE N' centavos' END;
            ELSE
            BEGIN
                SET @T = CASE WHEN @K = 1 AND @G = 1 THEN N'mil'
                              ELSE @T + CASE @K WHEN 4 THEN CASE WHEN @G = 1 THEN N' trilhão' ELSE N' trilhões' END
                                                WHEN 3 THEN CASE WHEN @G = 1 THEN N' bilhão'  ELSE N' bilhões'  END
                                                WHEN 2 THEN CASE WHEN @G = 1 THEN N' milhão'  ELSE N' milhões'  END
                                                WHEN 1 THEN N' mil' ELSE N'' END END;
                SET @Res = @Res
                         + CASE WHEN @Res = N'' THEN N''
                                WHEN @I % @Pot = 0 AND (@G <= 100 OR @G % 100 = 0) THEN N' e '
                                WHEN @Ant = 1 THEN N' '
                                ELSE N', ' END
                         + @T;
                SET @Ant = @K;
            END;
        END;

        IF @K = 0 AND @I > 0
            SET @Res = @Res + CASE WHEN @I = 1 THEN N' real' WHEN @I % 1000000 = 0 THEN N' de reais' ELSE N' reais' END;
        SET @K = @K - 1;
    END;

    RETURN @Res;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.Recibo_Numeracao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Recibo_Numeracao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Último número de recibo usado por empresa e ano (P29, decisão do
                Celso em 22/12/2026: uma sequência por empresa, que recomeça a
                cada ano). Só a FIN_Recibo_Emitir grava aqui, com leitura e soma
                num comando só (regra 23). Número cancelado não é reaproveitado.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Recibo_Numeracao]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Recibo_Numeracao]
    (
        ID_RECIBO_NUMERACAO  INT       IDENTITY(1,1) NOT NULL,
        ID_EMPRESA           INT       NOT NULL,
        ANO                  SMALLINT  NOT NULL,
        ULTIMO_NUMERO        INT       NOT NULL CONSTRAINT DF_Recibo_Numeracao_ULTIMO_NUMERO DEFAULT (0),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Recibo_Numeracao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Recibo_Numeracao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Recibo_Numeracao          PRIMARY KEY CLUSTERED (ID_RECIBO_NUMERACAO),
        CONSTRAINT UQ_Recibo_Numeracao_EMPRESA  UNIQUE (ID_EMPRESA, ANO),
        CONSTRAINT FK_Recibo_Numeracao_Empresa  FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT CK_Recibo_Numeracao_NUMERO   CHECK (ULTIMO_NUMERO >= 0)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.Recibo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Recibo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Recibo de recebimento entregue ao cliente (P29). Guarda uma cópia
                dos dados do dia da emissão (empresa, cliente, valores, textos):
                a 2ª via sai igual à 1ª mesmo que o cadastro mude depois.
                VALOR = o que entrou de verdade nas baixas (soma dos itens).
                QTD_EMISSOES: 1 = original; de 2 em diante sai "2ª via".
                Estorno de uma das baixas cancela o recibo inteiro (gatilho
                tg_FIN_Baixa_Recibo). Nada é apagado e o número não volta.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Recibo]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Recibo]
    (
        ID_RECIBO            BIGINT         IDENTITY(1,1) NOT NULL,
        ID_EMPRESA           INT            NOT NULL,
        ANO                  SMALLINT       NOT NULL,
        NUMERO               INT            NOT NULL,
        ID_PESSOA            INT            NOT NULL,
        DT_EMISSAO           DATE           NOT NULL,
        DT_PAGAMENTO         DATE           NOT NULL,
        FORMA                VARCHAR(12)    NOT NULL,
        VALOR                DECIMAL(18,2)  NOT NULL,
        VALOR_EXTENSO        NVARCHAR(600)  NOT NULL,
        EMPRESA_NOME         NVARCHAR(150)  NOT NULL,
        EMPRESA_CNPJ         VARCHAR(14)    NOT NULL CONSTRAINT DF_Recibo_EMPRESA_CNPJ       DEFAULT (''),
        EMPRESA_ENDERECO     NVARCHAR(400)  NOT NULL CONSTRAINT DF_Recibo_EMPRESA_ENDERECO   DEFAULT (N''),
        CIDADE               NVARCHAR(70)   NOT NULL CONSTRAINT DF_Recibo_CIDADE             DEFAULT (N''),
        PESSOA_NOME          NVARCHAR(150)  NOT NULL,
        PESSOA_CPF_CNPJ      VARCHAR(14)    NOT NULL CONSTRAINT DF_Recibo_PESSOA_CPF_CNPJ    DEFAULT (''),
        RESSALVA             NVARCHAR(1000) NOT NULL CONSTRAINT DF_Recibo_RESSALVA           DEFAULT (N''),
        ASSINANTE            NVARCHAR(150)  NOT NULL CONSTRAINT DF_Recibo_ASSINANTE          DEFAULT (N''),
        SITUACAO             VARCHAR(10)    NOT NULL CONSTRAINT DF_Recibo_SITUACAO           DEFAULT ('EMITIDO'),
        QTD_EMISSOES         INT            NOT NULL CONSTRAINT DF_Recibo_QTD_EMISSOES       DEFAULT (1),
        DT_ULTIMA_EMISSAO    DATETIME2(0)   NOT NULL CONSTRAINT DF_Recibo_DT_ULTIMA_EMISSAO  DEFAULT (SYSDATETIME()),
        DT_CANCELAMENTO      DATETIME2(0)   NULL,
        USUARIO_CANCELAMENTO NVARCHAR(100)  NULL,
        MOTIVO_CANCELAMENTO  NVARCHAR(400)  NOT NULL CONSTRAINT DF_Recibo_MOTIVO_CANCELAMENTO DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Recibo_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Recibo_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Recibo          PRIMARY KEY CLUSTERED (ID_RECIBO),
        CONSTRAINT UQ_Recibo_NUMERO   UNIQUE (ID_EMPRESA, ANO, NUMERO),
        CONSTRAINT FK_Recibo_Empresa  FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Recibo_Pessoa   FOREIGN KEY (ID_PESSOA)  REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT CK_Recibo_SITUACAO CHECK (SITUACAO IN ('EMITIDO', 'CANCELADO')),
        CONSTRAINT CK_Recibo_VALOR    CHECK (VALOR > 0),
        CONSTRAINT CK_Recibo_NUMERO   CHECK (NUMERO > 0)
    );
    CREATE INDEX IX_Recibo_PESSOA ON [FIN].[Recibo] (ID_PESSOA, DT_EMISSAO);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.Recibo_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Recibo_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Parcelas de cada recibo (P29), uma linha por baixa, com a cópia do
                que foi impresso. ID_BAIXA sem FK de propósito: a baixa de um
                título devolvido do arquivo morto pode ser desfeita (apagada) e o
                recibo, já cancelado pelo gatilho, continua como histórico.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Recibo_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Recibo_Item]
    (
        ID_RECIBO_ITEM  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_RECIBO       BIGINT         NOT NULL,
        ORDEM           INT            NOT NULL,
        ID_BAIXA        BIGINT         NOT NULL,
        PARCELA         SMALLINT       NOT NULL,
        QTD_PARCELAS    SMALLINT       NOT NULL,
        DT_VENCIMENTO   DATE           NOT NULL,
        DOCUMENTO       NVARCHAR(40)   NOT NULL CONSTRAINT DF_Recibo_Item_DOCUMENTO  DEFAULT (N''),
        REFERENTE       NVARCHAR(200)  NOT NULL CONSTRAINT DF_Recibo_Item_REFERENTE  DEFAULT (N''),
        PRINCIPAL       DECIMAL(18,2)  NOT NULL,
        ACRESCIMO       DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Recibo_Item_ACRESCIMO  DEFAULT (0),
        DESCONTO        DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Recibo_Item_DESCONTO   DEFAULT (0),
        RETENCAO        DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Recibo_Item_RETENCAO   DEFAULT (0),
        RECEBIDO        DECIMAL(18,2)  NOT NULL,
        PARCIAL         BIT            NOT NULL CONSTRAINT DF_Recibo_Item_PARCIAL    DEFAULT (0),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Recibo_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Recibo_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Recibo_Item         PRIMARY KEY CLUSTERED (ID_RECIBO_ITEM),
        CONSTRAINT UQ_Recibo_Item_BAIXA   UNIQUE (ID_RECIBO, ID_BAIXA),
        CONSTRAINT FK_Recibo_Item_Recibo  FOREIGN KEY (ID_RECIBO) REFERENCES [FIN].[Recibo] (ID_RECIBO)
    );
    CREATE INDEX IX_Recibo_Item_BAIXA ON [FIN].[Recibo_Item] (ID_BAIXA);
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
    v1.4 (05/12/2026) - P02a: FIN.Ocorrencia (o controle da geração,
                        ULTIMA_COMPETENCIA e QTD_GERADAS, fica no registro da
                        própria geração).
    v1.5 (06/12/2026) - P33a1: FIN.Parcela_Reajuste.
    v1.6 (06/12/2026) - P33a2: FIN.Reajuste (os itens não mudam depois de gravados).
    v1.7 (06/12/2026) - P33b1: FIN.Livro_Abertura. P33b2: FIN.Livro_Entrega.
    v1.8 (22/12/2026) - P29a: FIN.Recibo (os itens não mudam depois de gravados).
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
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Ocorrencia', @Criar = 1, @CamposIgnorados = N'ULTIMA_COMPETENCIA,QTD_GERADAS';
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Parcela_Reajuste', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Reajuste', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Livro_Abertura', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Livro_Entrega', @Criar = 1, @CamposIgnorados = N'DT_AVISO_DESATUALIZADA';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Recibo', @Criar = 1;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.tg_FIN_Baixa_Recibo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[tg_FIN_Baixa_Recibo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Cancela o recibo quando uma das baixas dele é estornada (ou
                apagada, no "Desfazer retorno" do arquivo morto) (P29). Vale para
                qualquer caminho de estorno. O número não é reaproveitado; as
                baixas que sobrarem podem ganhar um recibo novo.
                Automação de integridade: erro registra e relança (regra 18).
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [FIN].[tg_FIN_Baixa_Recibo]
ON [FIN].[Baixa]
AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NOT NULL)
       AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    BEGIN TRY
        UPDATE r
           SET r.SITUACAO = 'CANCELADO',
               r.DT_CANCELAMENTO = SYSDATETIME(),
               r.USUARIO_CANCELAMENTO = ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME()),
               r.MOTIVO_CANCELAMENTO = CASE WHEN EXISTS (SELECT 1 FROM deleted) THEN N'Baixa desfeita.' ELSE N'Baixa estornada.' END,
               r.DT_ALTERACAO = SYSDATETIME(),
               r.USUARIO_ALTERACAO = ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())
        FROM FIN.Recibo r
        WHERE r.SITUACAO = 'EMITIDO'
          AND EXISTS (SELECT 1
                      FROM FIN.Recibo_Item ri
                      INNER JOIN (SELECT i.ID_BAIXA_ESTORNADA AS ID_BAIXA FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NOT NULL
                                  UNION ALL
                                  SELECT d.ID_BAIXA FROM deleted d) x ON x.ID_BAIXA = ri.ID_BAIXA
                      WHERE ri.ID_RECIBO = r.ID_RECIBO);
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[FIN].[tg_FIN_Baixa_Recibo]', N'Cancelar recibo', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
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
                Parâmetro NOVO: pôr também o número dele no fim da
                Carga_SIS_Parametro_Numero.sql (P50), no mesmo pacote.
  Changelog:
    v4.2 (21/12/2026) - AM-a: FIN_ARQ_MORTO_MAX_EXPORTAR (20000).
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
    v1.8 (05/12/2026) - P01 (feriados e dias úteis, aprovado pelo Celso em
                        05/12/2026): FIN_VENC_NAO_UTIL_PAGAR e
                        FIN_VENC_NAO_UTIL_RECEBER (vencimento em dia sem
                        expediente bancário vai para o próximo dia útil).
    v1.9 (06/12/2026) - P02e1 (geração automática das ocorrências mensais,
                        decisões do Celso de 06/12/2026):
                        FIN_OCORRENCIA_AUTO_ATIVA (nasce N), _DIAS_ANTES (5),
                        _MESES_FRENTE (1) e _GRUPO (SISTEMA_AVISO).
    v2.0 (06/12/2026) - P33a2 (reajuste das parcelas de venda; padrões até a
                        Renata responder o questionário P33a):
                        FIN_REAJUSTE_MESES_APOS_INDICE (2),
                        FIN_REAJUSTE_VENCIDAS (N), FIN_REAJUSTE_CASAS_FATOR (8)
                        e FIN_REAJUSTE_TIPO_PARCELA (ACCESS).
    v2.1 (06/12/2026) - P33b1 (livro caixa contábil; padrões como o Access até
                        a Renata responder o questionário P33b): FIN_LIVRO_MODO
                        (INTEGRADOS; REAL = movimento real das contas, escolha
                        do Celso 06/12/2026), FIN_LIVRO_CAIXA_CONTABIL (Caixa
                        contábil), FIN_LIVRO_SO_CENTRO_CONTABIL (S),
                        FIN_LIVRO_INCLUI_SO_CONTABIL (S) e FIN_LIVRO_MAX_DIAS
                        (400).
    v2.2 (06/12/2026) - P33b2 (entregas do livro caixa): FIN_LIVRO_ENTREGA_GRUPO
                        (CONTABILIDADE), FIN_LIVRO_AVISO_GRUPO (SISTEMA_AVISO)
                        e FIN_LIVRO_CONFERIR_MESES (12).
    v2.3 (06/12/2026) - P33b3: FIN_LIVRO_PLANILHA_ARQUIVO (UNICO = um arquivo com
                        o resumo e uma aba por empresa; POR_EMPRESA = um arquivo
                        por empresa).
    v3.0 (13/12/2026) - P39b (custo por empresa/obra): FIN_CUSTO_MIGRADO_ATE
                        (período trazido do Access, preenchido pela migração)
                        e FIN_CUSTO_MAX_DIAS (3700, cerca de 10 anos).
    v3.1 (13/12/2026) - P44a1 (custo por plano com receitas e saldo):
                        FIN_CUSTO_PERMUTA_CONTAS (contas de permuta, para o
                        "total sem permuta"; preenchido pela migração).
    v3.2 (13/12/2026) - P44b (relação das notas fiscais recebidas):
                        FIN_NF_MIGRADO_ATE (preenchido pela migração) e
                        FIN_NF_MAX_DIAS (400).
    v3.3 (14/12/2026) - P44 (achado 01 da Renata): FIN_LISTA_OCULTA_SO_CONTABIL
                        (S: os "só contábil" ficam fora das listas de contas
                        a pagar/receber e da movimentação do parceiro).
    v3.4 (19/12/2026) - R18 (Renata): FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO (S).
    v3.5 (19/12/2026) - R11 (Renata): BANCO_OFX_PREFERE_CORRENTE (S).
    v3.6 (19/12/2026) - R16 (Renata): FIN_RECEITAS_INTEGRACOES.
    v3.7 (19/12/2026) - R05 (Renata): FIN_BAIXA_MOVIMENTO_POR_PARCELA (S) e
                        FIN_BAIXA_MOVIMENTO_UNICO_FORMAS (CHEQUE).
    v3.8 (19/12/2026) - R06 (Renata): BANCO_CONCILIA_BAIXA_DIAS (10) e
                        BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL (N).
    v3.9 (19/12/2026) - R10 (Renata): FIN_APLIC_PLANO_RENDIMENTO (20.4.01),
                        FIN_APLIC_PLANO_IRRF (14.1.11) e FIN_APLIC_INTEGRACAO
                        (NENHUMA).
    v4.0 (19/12/2026) - BA-a (baixa automática na conciliação):
                        BANCO_CONCILIA_BAIXA_AUTO (S), BANCO_CONCILIA_BAIXA_AUTO_DIAS
                        (5) e BANCO_CONCILIA_BAIXA_AUTO_TIPOS (R).
    v4.1 (21/12/2026) - P49: BANCO_SALDO_INICIAL_AVISO_GRUPO (SISTEMA_AVISO).
    v2.9 (12/12/2026) - P02g M2b1: FIN_LIVRO_INCLUI_SO_CONTABIL = S (como o
                        Access; troca o N antigo) e FIN_LIVRO_MIGRADO_ATE
                        (período do livro trazido do Access).
    v2.8 (12/12/2026) - P02g: FIN_REAJUSTE_MESES_APOS_INDICE = 1 (índice de
                        novembro vale a partir das parcelas de dezembro; decisão
                        do Celso, teste da Renata); troca o valor antigo 2.
    v2.7 (08/12/2026) - P02f5: FIN_LIVRO_ENTREGA_DIA_LIMITE (7).
    v2.6 (08/12/2026) - P02f3c (respostas da Renata, P33b e P35): FIN_LIVRO_AUTO_DESDE,
                        FIN_LIVRO_CONTRAPARTIDA(_TEXTO), FIN_LIVRO_SUPRIMENTO(_FORMAS,
                        _TEXTO): contrapartida e suprimento de caixa automáticos.
    v2.5 (07/12/2026) - P02f3b (respostas da Renata, questionário P33b):
                        FIN_LIVRO_INCLUI_SO_CONTABIL = N, FIN_LIVRO_PLANILHA_ARQUIVO
                        = POR_EMPRESA e FIN_LIVRO_PLANILHA_COLUNAS (as do Access).
    v2.4 (07/12/2026) - P02f3a (respostas da Renata, questionário P33a):
                        FIN_REAJUSTE_VENCIDAS = S (vencidas não pagas também
                        reajustam) e FIN_REAJUSTE_TIPO_PARCELA = ARRUMADO.
    v4.3 (21/12/2026) - AM-c1: FIN_ARQ_MORTO_MAX_RETORNAR (50).
    v4.4 (22/12/2026) - P37 e P38: FIN_PEND_SEM_NF_DIAS (5), FIN_DOCS_VALIDADE_DIAS
                        (30) e FIN_DOCS_AVISO_GRUPO (SISTEMA_AVISO).
    v4.5 (22/12/2026) - P29a (recibo): FIN_RECIBO_RESSALVA, FIN_RECIBO_CHEQUE_TEXTO
                        e FIN_RECIBO_ASSINANTE (vazio).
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
        ('FIN_PEND_SEM_NF_DIAS', N'5', 'INTEIRO',
         N'Pendência automática e aviso: conta a pagar que vai para a contabilidade, vencendo em até estes dias (ou já vencida), sem número de documento e sem a nota fiscal anexada. Contas do plano marcadas "Dispensa nota fiscal" ficam de fora. 0 = desligada.', 1, N''),
        ('FIN_DOCS_VALIDADE_DIAS', N'30', 'INTEIRO',
         N'Documentos anexados com validade (certidões, alvarás, seguros, contratos): com quantos dias de antecedência aparecem no quadro Documentos da tela inicial e no e-mail de aviso. Vencidos continuam até serem trocados ou excluídos. 0 = só os já vencidos.', 1, N''),
        ('FIN_DOCS_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Aviso de documentos (rotina DOCUMENTO_AVISO, 07:20): grupo de e-mail que recebe as contas a pagar sem nota fiscal e os documentos a vencer. Só sai quando há algo a avisar. Vazio = não manda e-mail.', 1, N''),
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
        ('BANCO_SALDO_INICIAL_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Contas bancárias: grupo de e-mail avisado quando alguém corrige o saldo inicial de uma conta (valor ou data). Vazio = não avisa.', 1, N''),
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', N'S', 'SN',
         N'Baixa de várias parcelas de uma vez: S = uma saída (ou entrada) no banco para cada parcela, como o banco mostra no extrato, para conciliar cada uma; N = um movimento só pelo total.', 1, N''),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', N'CHEQUE', 'TEXTO',
         N'Baixa de várias parcelas: formas que continuam com um movimento só pelo total (ex.: um cheque que paga várias parcelas), separadas por vírgula.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
        ('FIN_RECIBO_RESSALVA', N'Este recibo quita somente as parcelas e os valores listados acima.', 'TEXTO',
         N'Recibo de recebimento: ressalva impressa no fim do recibo. Pela lei, o recibo da última parcela faz presumir pagas as anteriores; a ressalva evita essa dúvida. Vazio = sem ressalva. Vale para os recibos novos; a 2ª via repete o texto do dia da emissão.', 1, N''),
        ('FIN_RECIBO_CHEQUE_TEXTO', N'Pagamento em cheque: este recibo só vale depois da compensação do cheque.', 'TEXTO',
         N'Recibo de recebimento: aviso impresso enquanto o cheque recebido não foi compensado. Vazio = sem aviso.', 1, N''),
        ('FIN_RECIBO_ASSINANTE', N'', 'TEXTO',
         N'Recibo de recebimento: nome de quem assina, impresso abaixo da linha de assinatura junto com a empresa. Vazio = só o nome da empresa.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_DIAS', N'10', 'INTEIRO',
         N'Conciliação, baixar pela linha do extrato: contas em aberto com vencimento até estes dias antes ou depois da data da linha.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', N'N', 'SN',
         N'Conciliação, baixar pela linha do extrato: S = mostrar só as contas com o saldo igual ao valor da linha; N = também as outras (para juntar várias).', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO', N'S', 'SN',
         N'Conciliação, baixa automática: S = ao importar o OFX, o sistema separa as linhas que têm uma única conta em aberto com o mesmo valor, da mesma empresa e com vencimento próximo, para baixar com um clique (sempre com prévia); N = não separa.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', N'5', 'INTEIRO',
         N'Conciliação, baixa automática: diferença máxima de dias entre a data da linha do extrato e o vencimento da conta em aberto.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', N'R', 'TEXTO',
         N'Conciliação, baixa automática: tipos de conta que entram, separados por vírgula (R = a receber; P = a pagar).', 1, N''),
        ('BANCO_OFX_PREFERE_CORRENTE', N'S', 'SN',
         N'Importação do OFX: S = quando mais de uma conta tem o número do arquivo (aplicação com o mesmo número da corrente), usar a que tem "Concilia pelo extrato" e, entre elas, a conta corrente; N = pedir para escolher a conta.', 1, N''),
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
         N'Conciliação: S = as regras de classificação marcadas "lançar sozinho" criam o lançamento já baixado e conciliado na importação (só quando não há aviso). N = as regras só sugerem.', 1, N''),
        ('FIN_VENC_NAO_UTIL_PAGAR', N'PROXIMO', 'TEXTO',
         N'Contas a pagar: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_VENC_NAO_UTIL_RECEBER', N'PROXIMO', 'TEXTO',
         N'Contas a receber: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_OCORRENCIA_AUTO_ATIVA', N'N', 'SN',
         N'Ocorrências mensais: S = a rotina diária "Ocorrências mensais: gerar" lança sozinha as ocorrências marcadas "geração automática". Nasce N: ligue na virada do Access, para não lançar em dobro.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', N'5', 'INTEIRO',
         N'Ocorrências mensais: quantos dias antes da virada do mês a geração automática já lança o(s) mês(es) seguinte(s).', 1, N''),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', N'1', 'INTEIRO',
         N'Ocorrências mensais: quantos meses à frente a geração automática lança (1 = só o mês seguinte; máximo 12). Os meses mais distantes aparecem na agenda como previsão.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Ocorrências mensais: grupo de e-mail que recebe o resumo da geração automática e o alerta das ocorrências recusadas (Sistema › E-mails › Grupos de e-mail).', 1, N''),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', N'1', 'INTEIRO',
         N'Reajuste das parcelas de venda: o índice de um mês reajusta as parcelas que vencem a partir de quantos meses depois (1 = o INCC-M de novembro vale para os vencimentos a partir de dezembro; 2 = a partir de janeiro).', 1, N''),
        ('FIN_REAJUSTE_VENCIDAS', N'S', 'SN',
         N'Reajuste das parcelas de venda: S = reajusta também as parcelas vencidas e não pagas (como o Access fazia); N = vencida fica com o valor do mês do vencimento (contrato, cláusula 7ª).', 1, N''),
        ('FIN_REAJUSTE_CASAS_FATOR', N'8', 'INTEIRO',
         N'Reajuste das parcelas de venda: casas decimais do fator (número-índice do mês ÷ número-índice da data-base). O valor da parcela fica sempre com 2 casas.', 1, N''),
        ('FIN_REAJUSTE_TIPO_PARCELA', N'ARRUMADO', 'TEXTO',
         N'Planilha das parcelas: ACCESS = tipo de parcela como veio do Access; ARRUMADO = nome padrão (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva) com o número.', 1, N'ACCESS;ARRUMADO'),
        ('FIN_LIVRO_MODO', N'INTEGRADOS', 'TEXTO',
         N'Livro caixa contábil: INTEGRADOS = como o "Extrato Movimento Contábil" do Access (só lançamentos com integração, empresa do lançamento, transferências só do lado do Caixa contábil); REAL = tudo o que passou nas contas da empresa (bate com o extrato do banco).', 1, N'INTEGRADOS;REAL'),
        ('FIN_LIVRO_CAIXA_CONTABIL', N'Caixa contábil', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): nome das contas que fazem o papel do caixa contábil (os antigos créditos e débitos soltos do Access); as transferências entram só do lado dessas contas.', 1, N''),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = só lançamentos de centros de custo marcados como contábeis (como as obras "Contábil" do Access); N = todos os centros.', 1, N''),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = os lançamentos "só contábil" pagos também entram (como no Access); N = só os de integração completa.', 1, N''),
        ('FIN_LIVRO_MIGRADO_ATE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): até esta data (AAAA-MM-DD) o livro mostra as linhas trazidas do Access na migração, iguais ao Access; depois dela, as do SisCMJ. Preenchido pela migração. Vazio = não há período migrado.', 2, N''),
        ('FIN_LIVRO_MAX_DIAS', N'400', 'INTEIRO',
         N'Livro caixa contábil: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_LIVRO_ENTREGA_GRUPO', N'CONTABILIDADE', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail da contabilidade (Sistema › E-mails › Grupos de e-mail); quem já vem como destinatário no envio do livro pelo sistema.', 1, N''),
        ('FIN_LIVRO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail que recebe o aviso de livro alterado depois de entregue à contabilidade.', 1, N''),
        ('FIN_LIVRO_CONFERIR_MESES', N'12', 'INTEIRO',
         N'Livro caixa contábil: quantos meses para trás a rotina diária confere se alguma entrega ficou desatualizada.', 1, N''),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', N'POR_EMPRESA', 'TEXTO',
         N'Livro caixa contábil, planilha de todas as empresas: UNICO = um arquivo .xlsx com a aba Resumo e uma aba por empresa; POR_EMPRESA = um arquivo .xlsx por empresa (no download vêm juntos num .zip; no e-mail, um anexo por empresa).', 1, N'UNICO;POR_EMPRESA'),
        ('FIN_LIVRO_PLANILHA_COLUNAS', N'DATA,HISTORICO_PADRAO,DOCUMENTO,COMPLEMENTO,PARCEIRO,DEBITO,CREDITO', 'TEXTO',
         N'Livro caixa contábil: colunas da planilha de cada empresa, na ordem, separadas por vírgula. Podem ser: DATA (data do pagamento), CONTA, HISTORICO_PADRAO (histórico), DOCUMENTO, COMPLEMENTO (texto do lançamento), PARCELA, PARCEIRO, PLANO, CODIGO_CONTABIL, CENTRO, DEBITO (saída), CREDITO (entrada), SALDO. Padrão = as do Access.', 1, N''),
        ('FIN_LIVRO_AUTO_DESDE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): a partir desta data (AAAA-MM-DD; na CMJ, o dia da virada) o sistema gera sozinho a contrapartida dos pagamentos feitos pelo banco e o suprimento de caixa dos pagamentos sem nota fiscal. Antes dela valem os lançamentos manuais da migração. Vazio = não gera.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA', N'S', 'SN',
         N'Livro caixa contábil: S = cada pagamento que entra no livro, feito por conta de banco, ganha uma entrada do mesmo valor (contrapartida: o dinheiro saiu do banco, não do caixa). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', N'Pagamento pelo banco', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de contrapartida (o sistema acrescenta a conta do banco).', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', N'S', 'SN',
         N'Livro caixa contábil: S = a contrapartida só entra quando o pagamento foi feito pela conta bancária padrão da empresa do lançamento (por outra conta, a despesa fica no livro paga pelo caixa); N = por qualquer conta de banco.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO', N'S', 'SN',
         N'Livro caixa contábil: S = pagamento sem integração contábil (sem nota fiscal) feito por conta de banco nas formas de FIN_LIVRO_SUPRIMENTO_FORMAS entra no livro como suprimento de caixa (uma linha por pagamento, com o nº do cheque). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', N'CHEQUE,CARTAO', 'TEXTO',
         N'Livro caixa contábil: formas de pagamento que viram suprimento de caixa, separadas por vírgula (CHEQUE, CARTAO = saque com cartão, DINHEIRO, PIX, TED, DOC, DEBITO, BOLETO, OUTRA).', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', N'Suprimento de caixa', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de suprimento de caixa (o sistema acrescenta a conta do banco e o nº do cheque).', 1, N''),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', N'7', 'INTEIRO',
         N'Livro caixa contábil: neste dia do mês, se o livro do mês anterior de alguma empresa que vai para a contabilidade ainda não foi registrado como entregue, sai um e-mail de aviso (grupo FIN_LIVRO_AVISO_GRUPO). 0 = não avisa.', 1, N''),
        ('FIN_CUSTO_MIGRADO_ATE', N'', 'TEXTO',
         N'Custo por empresa/obra: até esta data (AAAA-MM-DD) o relatório usa as despesas pagas trazidas do Access na migração (iguais ao "Custo empresa fornec." do Access); depois dela, as baixas do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_CUSTO_MAX_DIAS', N'3700', 'INTEIRO',
         N'Custo por empresa/obra: maior período (em dias) aceito no relatório.', 1, N''),
        ('FIN_CUSTO_PERMUTA_CONTAS', N'', 'TEXTO',
         N'Custo por empresa/obra: contas do plano que são permuta (para o "total sem permuta"), pelo código, separadas por ponto e vírgula. O código de um grupo ou subgrupo vale para todas as contas dele (ex.: 00 = grupo Permutas). Conta de grupo de receita = receita de permuta; as demais = despesa de permuta. Preenchido pela migração quando vazio.', 1, N''),
        ('FIN_NF_MIGRADO_ATE', N'', 'TEXTO',
         N'Notas fiscais recebidas: até esta data (AAAA-MM-DD, pela data do movimento) a relação usa as notas trazidas do Access na migração (iguais ao relatório "Notas Fiscais Periodo" do Access); depois dela, os lançamentos a pagar do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_APLIC_PLANO_RENDIMENTO', N'20.4.01', 'TEXTO',
         N'Aplicações financeiras: código da conta do plano do rendimento (receita) lançado em cada resgate.', 1, N''),
        ('FIN_APLIC_PLANO_IRRF', N'14.1.11', 'TEXTO',
         N'Aplicações financeiras: código da conta do plano do IR retido pelo banco no resgate ("IRRF sobre aplicações financeiras").', 1, N''),
        ('FIN_APLIC_INTEGRACAO', N'NENHUMA', 'TEXTO',
         N'Aplicações financeiras: integração contábil do rendimento e do IR lançados no resgate (NENHUMA = controle só para o imposto, fora do livro caixa).', 1, N'COMPLETA;SO_CONTABIL;NENHUMA'),
        ('FIN_RECEITAS_INTEGRACOES', N'COMPLETA,SO_CONTABIL', 'TEXTO',
         N'Receitas recebidas (relatório do mês para o contador): integrações dos lançamentos a receber que entram, separadas por vírgula (COMPLETA, SO_CONTABIL, NENHUMA).', 1, N''),
        ('FIN_ARQ_MORTO_MAX_EXPORTAR', N'20000', 'INTEIRO',
         N'Arquivo morto: maior quantidade de linhas que sai numa planilha (até 100000). Acima disso a tela pede para usar os filtros.', 1, N''),
        ('FIN_ARQ_MORTO_MAX_RETORNAR', N'50', 'INTEIRO',
         N'Arquivo morto: quantas linhas podem voltar ao movimento de uma vez pelo botão "Retornar ao movimento" (de 1 a 1000).', 1, N''),
        ('FIN_NF_MAX_DIAS', N'400', 'INTEIRO',
         N'Notas fiscais recebidas: maior período (em dias) aceito na relação.', 1, N''),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', N'S', 'SN',
         N'Contas a pagar e a receber e movimentação do parceiro: S = os lançamentos "só contábil" (registro só para a contabilidade, que não é conta do cliente nem do fornecedor) ficam fora da lista e dos totais; aparecem pelo filtro "Só contábil". Continuam no livro caixa contábil.', 1, N'')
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

-- v2.8 (P02g, decisão do Celso 12/12/2026): o índice de novembro reajusta a partir de dezembro.
-- Troca só o valor antigo de fábrica (2); se a CMJ já escolheu outro, fica.
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_REAJUSTE_MESES_APOS_INDICE' AND VALOR = N'2';
-- v2.9 (P02g M2b, aprovado pelo Celso 12/12/2026): o livro do Access inclui os "só contábil" pagos.
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_LIVRO_INCLUI_SO_CONTABIL' AND VALOR = N'N';

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do número único dos parâmetros (P50)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do número de cada parâmetro (1, 2, 3...), pedido
                P50 do Celso, para facilitar a comunicação ("mude o parâmetro
                nº 37"). Mesma ideia do código curto das telas (P34).
                Regras:
                  - o número é FIXO, igual em todas as instalações: nunca muda
                    nem é reaproveitado. Parâmetro que sair do sistema: a linha
                    dele continua aqui, com o comentário "aposentado";
                  - numeração única, independente do módulo; os 188 primeiros
                    foram dados na ordem do módulo e do nome;
                  - parâmetro NOVO recebe o próximo número livre, no FIM da
                    lista, no mesmo pacote que cria o parâmetro (o teste P50
                    mostra qual é o próximo);
                  - a carga só preenche o que está vazio e PARA com erro se o
                    banco tiver outro número, se houver número repetido ou se
                    algum parâmetro ficar sem número.
                Não mexe em DT_ALTERACAO nem em USUARIO_ALTERACAO: a tela
                mostra ali quem mudou o VALOR.
                No MASTER, vai depois de todas as cargas de parâmetros
                (montar_master, ESPECIAL 9.85).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50): números 1 a 188.
    v1.1 (21/12/2026) - AM-a: 189 (FIN_ARQ_MORTO_MAX_EXPORTAR).
    v1.2 (21/12/2026) - AM-c1: 190 (FIN_ARQ_MORTO_MAX_RETORNAR).
    v1.3 (22/12/2026) - P37 e P38: 191 a 193.
    v1.4 (22/12/2026) - P29a (recibo): 194 a 196.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Numero;
SELECT v.CHAVE, v.NUMERO
INTO #Numero
FROM (VALUES
        -- Cadastros
        (CAST('CENTRO_ENCERRADO_BLOQUEIA' AS VARCHAR(60)), CAST(1 AS INT)),
        ('CEP_CACHE_DIAS', 2),
        ('CEP_CONSULTA_ATIVA', 3),
        ('CEP_URL_PRINCIPAL', 4),
        ('CEP_URL_RESERVA', 5),
        ('CIDADE_PADRAO', 6),
        ('CNPJ_CONSULTA_ATIVA', 7),
        ('CNPJ_URL', 8),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', 9),
        ('COBRANCA_APTO_EXIGE_EMAIL', 10),
        ('COBRANCA_APTO_EXIGE_ENDERECO', 11),
        ('COBRANCA_APTO_EXIGE_TELEFONE', 12),
        ('CONSULTA_TEMPO_LIMITE_SEG', 13),
        ('PARCEIRO_ROTULO', 14),
        ('PARCEIRO_ROTULO_PLURAL', 15),
        ('SELETOR_LIMITE', 16),
        -- Financeiro e bancos
        ('AGENDA_ATUALIZAR_MIN', 17),
        ('AGENDA_PERIODO_MAX_DIAS', 18),
        ('BANCO_CONCILIA_ATRASO_DIAS', 19),
        ('BANCO_CONCILIA_AUTOMATICA', 20),
        ('BANCO_CONCILIA_BAIXA_AUTO', 21),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', 22),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', 23),
        ('BANCO_CONCILIA_BAIXA_DIAS', 24),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', 25),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', 26),
        ('BANCO_EXTRATO_MAX_DIAS', 27),
        ('BANCO_LIQUIDACAO_TEXTOS', 28),
        ('BANCO_OFX_PREFERE_CORRENTE', 29),
        ('BANCO_OFX_TAMANHO_MAX_KB', 30),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', 31),
        ('BANCO_SALDO_INICIAL_AVISO_GRUPO', 32),
        ('FIN_APLIC_INTEGRACAO', 33),
        ('FIN_APLIC_PLANO_IRRF', 34),
        ('FIN_APLIC_PLANO_RENDIMENTO', 35),
        ('FIN_BAIXA_CALCULA_PAGAR', 36),
        ('FIN_BAIXA_CARENCIA_DIAS', 37),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', 38),
        ('FIN_BAIXA_DIAS_FUTURO', 39),
        ('FIN_BAIXA_FORMA_PADRAO', 40),
        ('FIN_BAIXA_JUROS_MES_PERC', 41),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', 42),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', 43),
        ('FIN_BAIXA_MULTA_PERC', 44),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', 45),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', 46),
        ('FIN_COMPETENCIA_MESES', 47),
        ('FIN_CUSTO_MAX_DIAS', 48),
        ('FIN_CUSTO_MIGRADO_ATE', 49),
        ('FIN_CUSTO_PERMUTA_CONTAS', 50),
        ('FIN_DATA_AVISO_DIAS', 51),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', 52),
        ('FIN_DUPLIC_VALOR_DIAS', 53),
        ('FIN_EMISSAO_DIAS_FUTURO', 54),
        ('FIN_LISTA_DIAS_A_VENCER', 55),
        ('FIN_LISTA_OCULTA_CANCELADAS', 56),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', 57),
        ('FIN_LISTA_POR_PAGINA', 58),
        ('FIN_LISTA_SITUACAO_INICIAL', 59),
        ('FIN_LISTA_VISAO_INICIAL', 60),
        ('FIN_LIVRO_AUTO_DESDE', 61),
        ('FIN_LIVRO_AVISO_GRUPO', 62),
        ('FIN_LIVRO_CAIXA_CONTABIL', 63),
        ('FIN_LIVRO_CONFERIR_MESES', 64),
        ('FIN_LIVRO_CONTRAPARTIDA', 65),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', 66),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', 67),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', 68),
        ('FIN_LIVRO_ENTREGA_GRUPO', 69),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', 70),
        ('FIN_LIVRO_MAX_DIAS', 71),
        ('FIN_LIVRO_MIGRADO_ATE', 72),
        ('FIN_LIVRO_MODO', 73),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', 74),
        ('FIN_LIVRO_PLANILHA_COLUNAS', 75),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', 76),
        ('FIN_LIVRO_SUPRIMENTO', 77),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', 78),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', 79),
        ('FIN_NF_MAX_DIAS', 80),
        ('FIN_NF_MIGRADO_ATE', 81),
        ('FIN_OCORRENCIA_AUTO_ATIVA', 82),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', 83),
        ('FIN_OCORRENCIA_AUTO_GRUPO', 84),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', 85),
        ('FIN_PEND_A_PARTIR_DE', 86),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', 87),
        ('FIN_PEND_RECEBER_NAO_APTO', 88),
        ('FIN_PEND_SEM_CENTRO', 89),
        ('FIN_PEND_SEM_DOCUMENTO', 90),
        ('FIN_PEND_SEM_PLANO', 91),
        ('FIN_PEND_VENCIDA_DIAS', 92),
        ('FIN_REAJUSTE_CASAS_FATOR', 93),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', 94),
        ('FIN_REAJUSTE_TIPO_PARCELA', 95),
        ('FIN_REAJUSTE_VENCIDAS', 96),
        ('FIN_RECEITAS_INTEGRACOES', 97),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', 98),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', 99),
        ('FIN_REGRA_DUPLIC_VALOR', 100),
        ('FIN_REGRA_TIPO_CONTA', 101),
        ('FIN_REGRA_TIPO_PARCEIRO', 102),
        ('FIN_REGRA_VALOR_FORA_PADRAO', 103),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', 104),
        ('FIN_TRANSF_ENTRE_EMPRESAS', 105),
        ('FIN_TRAVA_DATAS_ATIVA', 106),
        ('FIN_VALOR_FORA_PADRAO_MESES', 107),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', 108),
        ('FIN_VALOR_FORA_PADRAO_VEZES', 109),
        ('FIN_VENC_NAO_UTIL_PAGAR', 110),
        ('FIN_VENC_NAO_UTIL_RECEBER', 111),
        ('FIN_VENCIMENTO_ANOS_FUTURO', 112),
        ('INICIO_ANOS_PADRAO', 113),
        ('INICIO_INCLUI_PROJECAO_PADRAO', 114),
        ('INICIO_INCLUI_REALIZADO_PADRAO', 115),
        ('INICIO_PERIODO_PADRAO', 116),
        ('INICIO_SALDO_ACUMULADO_PADRAO', 117),
        ('INICIO_VISAO_PADRAO', 118),
        -- Sistema
        ('AMBIENTE', 119),
        ('AMBIENTE_TESTE_DICAS', 120),
        ('AMBIENTE_TESTE_EMAILS', 121),
        ('ANEXO_PASTA_RAIZ', 122),
        ('ANEXO_TAMANHO_MAX_MB', 123),
        ('ATUALIZACAO_PASTA', 124),
        ('BACKUP_DIAS_ALERTA_TESTE', 125),
        ('BACKUP_DIAS_MANTER', 126),
        ('BACKUP_HORAS_ALERTA_COMPLETO', 127),
        ('BACKUP_HORAS_ALERTA_LOG', 128),
        ('BACKUP_NUVEM_LOGS', 129),
        ('BACKUP_NUVEM_MANTER', 130),
        ('BACKUP_NUVEM_SUBPASTA', 131),
        ('BACKUP_PASTA', 132),
        ('BACKUP_PASTA_EXTERNA', 133),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', 134),
        ('CALENDARIO_ANO_INICIAL', 135),
        ('CALENDARIO_ANOS_FRENTE', 136),
        ('CALENDARIO_AVISO_ANOS', 137),
        ('CALENDARIO_AVISO_GRUPO', 138),
        ('CALENDARIO_SABADO_EMPRESA', 139),
        ('EMAIL_ADMIN_ALERTA', 140),
        ('EMAIL_COR_ALERTA', 141),
        ('EMAIL_COR_SUCESSO', 142),
        ('EMAIL_DOMINIO_INTERNO', 143),
        ('EMAIL_LOCAL_LIBERADOS', 144),
        ('EMAIL_LOGO_ENDERECO', 145),
        ('EMAIL_LOGO_MODO', 146),
        ('EMAIL_LOGO_NOME_ARQUIVO', 147),
        ('EMAIL_MINUTOS_PRESO', 148),
        ('EMAIL_RODAPE_CNPJ', 149),
        ('EMAIL_TENTATIVAS_MAX', 150),
        ('EMAIL_TESTE', 151),
        ('EMPRESA_COR_PRINCIPAL', 152),
        ('EMPRESA_COR_SECUNDARIA', 153),
        ('EMPRESA_LOGO', 154),
        ('EMPRESA_LOGO_EMAIL', 155),
        ('EMPRESA_LOGO_HORIZONTAL', 156),
        ('EMPRESA_LOGO_SIMBOLO', 157),
        ('ENTER_PROXIMO_CAMPO_PADRAO', 158),
        ('FILTRO_SALVO_MAX', 159),
        ('FONTE_TAMANHO_PADRAO', 160),
        ('IDENTIDADE_PASTA', 161),
        ('LIXEIRA_ATIVA', 162),
        ('LIXEIRA_AVISO_DIAS', 163),
        ('LIXEIRA_AVISO_GRUPO', 164),
        ('LIXEIRA_DIAS_GUARDA', 165),
        ('LIXEIRA_LIMPEZA_ATIVA', 166),
        ('LOG_PASSO_DIAS_RETENCAO', 167),
        ('LOGIN_COMPUTADOR_MINUTOS', 168),
        ('LOGIN_COMPUTADOR_TENTATIVAS', 169),
        ('MODULOS_AVISO_TELAS_NOVAS', 170),
        ('MODULOS_MOTIVO_OBRIGATORIO', 171),
        ('NOVIDADES_AVISO_ATIVO', 172),
        ('NOVIDADES_VERSOES_MAX', 173),
        ('SAIDA_EMAIL_CONTA', 174),
        ('SAIDA_EMAIL_MAX_DESTINATARIOS', 175),
        ('SAIDA_PDF_MAX_LINHAS', 176),
        ('SAUDE_DIARIA_GRUPO', 177),
        ('SAUDE_DIARIA_SEM_NOVIDADE', 178),
        ('SENHA_PBKDF2_ITERACOES', 179),
        ('SENHA_PROVISORIA_HORAS', 180),
        ('SENHA_PROVISORIA_PADRAO', 181),
        ('SENHA_TAMANHO_MINIMO', 182),
        ('SENHA_TENTATIVAS_BLOQUEIO', 183),
        ('SESSAO_MINUTOS_INATIVIDADE', 184),
        ('SISTEMA_NOME', 185),
        ('TEMA_PADRAO', 186),
        ('VERSAO_AVISO_EMAIL_ATIVO', 187),
        ('VERSAO_AVISO_GRUPO', 188),
        -- Incluídos depois da P50 (na ordem em que nasceram)
        ('FIN_ARQ_MORTO_MAX_EXPORTAR', 189),
        ('FIN_ARQ_MORTO_MAX_RETORNAR', 190),
        ('FIN_PEND_SEM_NF_DIAS', 191),
        ('FIN_DOCS_VALIDADE_DIAS', 192),
        ('FIN_DOCS_AVISO_GRUPO', 193),
        ('FIN_RECIBO_RESSALVA', 194),
        ('FIN_RECIBO_CHEQUE_TEXTO', 195),
        ('FIN_RECIBO_ASSINANTE', 196)
     ) v (CHAVE, NUMERO);

DECLARE @Erro NVARCHAR(2000) = N'';

-- 1. A própria lista: nem chave nem número repetido.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), n.CHAVE + ' = ' + CONVERT(VARCHAR(10), n.NUMERO)), N', '), N'')
FROM #Numero n
WHERE n.NUMERO <= 0
   OR EXISTS (SELECT 1 FROM #Numero d WHERE d.NUMERO = n.NUMERO AND d.CHAVE <> n.CHAVE)
   OR (SELECT COUNT(*) FROM #Numero d WHERE d.CHAVE = n.CHAVE) > 1;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número ou parâmetro repetido na carga: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 2. Número já dado é fixo.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), p.CHAVE + ' (' + CONVERT(VARCHAR(10), p.NUMERO) + ' no banco, ' + CONVERT(VARCHAR(10), n.NUMERO) + ' na carga)'), N', '), N'')
FROM #Numero n
INNER JOIN SIS.Parametro p ON p.CHAVE = n.CHAVE
WHERE p.NUMERO <> 0 AND p.NUMERO <> n.NUMERO;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número já dado é fixo e não pode mudar: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 3. Preenche só o que está vazio.
UPDATE p
   SET p.NUMERO = n.NUMERO
FROM SIS.Parametro p
INNER JOIN #Numero n ON n.CHAVE = p.CHAVE
WHERE p.NUMERO = 0;

DROP TABLE IF EXISTS #Numero;

-- 4. Ninguém sem número.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), p.CHAVE), N', '), N'')
FROM SIS.Parametro p
WHERE p.NUMERO = 0;
IF @Erro <> N''
BEGIN
    SET @Erro = N'Carga_SIS_Parametro_Numero: parâmetro sem número (incluir no fim da carga): ' + @Erro;
    THROW 50001, @Erro, 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros que cada tela usa (P50b-2a)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do quadro "Parâmetros que esta tela usa" da ajuda
                (SIS.Tela_Parametro). Uma linha por tela ou ficha: o código
                curto e as chaves dos parâmetros, separadas por espaço.
                Regras:
                  - tela, ficha ou parâmetro novo: acrescentar AQUI, no mesmo
                    pacote. O teste das telas acusa a chave que está num campo
                    (data-parametro) e falta no quadro da tela;
                  - entram também os parâmetros sem campo próprio e os das
                    rotinas ligadas à tela (ex.: aviso do livro caixa);
                  - o número não é escrito aqui: vem de SIS.Parametro.NUMERO;
                  - a carga deixa a tabela igual à lista (inclui o que falta e
                    tira o que saiu) e PARA com erro se houver código de tela
                    ou parâmetro que não existe.
                No MASTER, vai depois das cargas do código das telas e do
                número dos parâmetros (montar_master, ESPECIAL 9.87).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).
    v1.1 (21/12/2026) - AM-a: FIN-0010 (Arquivo morto).
    v1.2 (21/12/2026) - AM-b: FIN-0010 com os parâmetros do menu Saídas.
    v1.3 (21/12/2026) - AM-c1: FIN-0010 com FIN_ARQ_MORTO_MAX_RETORNAR.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Uso;
SELECT DISTINCT v.CODIGO_CURTO, CAST(LTRIM(RTRIM(s.value)) AS VARCHAR(60)) AS CHAVE
INTO #Uso
FROM (VALUES
        -- Cadastros
        (CAST('CAD-0001' AS VARCHAR(10)), CAST('SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS' AS VARCHAR(MAX))),   -- Empresas
        ('CAD-0002', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da empresa
        ('CAD-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE PARCEIRO_ROTULO_PLURAL SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Parceiros
        ('CAD-0004', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE CONSULTA_TEMPO_LIMITE_SEG PARCEIRO_ROTULO SELETOR_LIMITE '
            + 'FIN_LISTA_OCULTA_SO_CONTABIL ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ficha do parceiro
        ('CAD-0006', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Centros de custo
        ('CAD-0007', 'CENTRO_ENCERRADO_BLOQUEIA SELETOR_LIMITE ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do centro de custo
        ('CAD-0008', 'FIN_PEND_SEM_NF_DIAS LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Plano de contas
        ('CAD-0009', 'CALENDARIO_ANO_INICIAL CALENDARIO_ANOS_FRENTE CALENDARIO_AVISO_ANOS CALENDARIO_AVISO_GRUPO '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Feriados
        ('CAD-0010', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Índices
        -- Financeiro
        ('FIN-0001', 'AGENDA_ATUALIZAR_MIN AGENDA_PERIODO_MAX_DIAS FIN_DOCS_AVISO_GRUPO FIN_DOCS_VALIDADE_DIAS FIN_PEND_SEM_NF_DIAS FIN_LISTA_POR_PAGINA INICIO_ANOS_PADRAO '
            + 'INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Agenda (tela inicial)
        ('FIN-0002', 'SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DIAS_FUTURO '
            + 'FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a pagar
        ('FIN-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_RESSALVA '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
        ('FIN-0008', 'FIN_LIVRO_AUTO_DESDE FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CAIXA_CONTABIL FIN_LIVRO_CONFERIR_MESES '
            + 'FIN_LIVRO_CONTRAPARTIDA FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO FIN_LIVRO_CONTRAPARTIDA_TEXTO '
            + 'FIN_LIVRO_ENTREGA_DIA_LIMITE FIN_LIVRO_ENTREGA_GRUPO FIN_LIVRO_INCLUI_SO_CONTABIL FIN_LIVRO_MAX_DIAS '
            + 'FIN_LIVRO_MIGRADO_ATE FIN_LIVRO_MODO FIN_LIVRO_PLANILHA_ARQUIVO FIN_LIVRO_PLANILHA_COLUNAS '
            + 'FIN_LIVRO_SO_CENTRO_CONTABIL FIN_LIVRO_SUPRIMENTO FIN_LIVRO_SUPRIMENTO_FORMAS FIN_LIVRO_SUPRIMENTO_TEXTO'),   -- Livro caixa contábil
        ('FIN-0009', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tipos de pendência
        ('FIN-0010', 'FIN_ARQ_MORTO_MAX_EXPORTAR FIN_ARQ_MORTO_MAX_RETORNAR FIN_LISTA_POR_PAGINA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Arquivo morto
        ('FIN-0011', 'FIN_CUSTO_MAX_DIAS FIN_CUSTO_MIGRADO_ATE FIN_CUSTO_PERMUTA_CONTAS SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Custo por empresa/obra
        ('FIN-0012', 'FIN_NF_MAX_DIAS FIN_NF_MIGRADO_ATE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Notas fiscais recebidas
        ('FIN-0013', 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CASAS_FATOR '
            + 'FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Valor atualizado
        ('FIN-0014', 'FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Receitas recebidas
        ('FIN-0015', 'SELETOR_LIMITE FIN_APLIC_INTEGRACAO FIN_APLIC_PLANO_IRRF FIN_APLIC_PLANO_RENDIMENTO SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Aplicações financeiras
        -- Bancos
        ('BCO-0001', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas bancárias
        ('BCO-0002', 'SELETOR_LIMITE BANCO_SALDO_INICIAL_AVISO_GRUPO ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da conta
        ('BCO-0003', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Bancos
        ('BCO-0004', 'SELETOR_LIMITE FIN_BAIXA_DIAS_FUTURO FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_LISTA_POR_PAGINA '
            + 'FIN_TRANSF_ENTRE_EMPRESAS FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Transferências
        ('BCO-0005', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_EXTRATO_MAX_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS '
            + 'FIN_CAIXA_FECHAMENTO_TIPOS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Extrato e saldos
        ('BCO-0006', 'BANCO_CONCILIA_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_TIPOS '
            + 'FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Fechamento de caixa
        ('BCO-0007', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_CONCILIA_AUTOMATICA BANCO_CONCILIA_BAIXA_AUTO '
            + 'BANCO_CONCILIA_BAIXA_AUTO_DIAS BANCO_CONCILIA_BAIXA_AUTO_TIPOS BANCO_CONCILIA_BAIXA_DIAS '
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_EXTRATO_MAX_DIAS '
            + 'BANCO_LIQUIDACAO_TEXTOS BANCO_OFX_PREFERE_CORRENTE BANCO_OFX_TAMANHO_MAX_KB BANCO_REGRA_LANCAR_AUTOMATICO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conciliação
        -- Sistema
        ('SIS-0004', 'MODULOS_AVISO_TELAS_NOVAS MODULOS_MOTIVO_OBRIGATORIO'),   -- Módulos e telas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0014', 'EMAIL_RODAPE_CNPJ EMPRESA_COR_PRINCIPAL EMPRESA_LOGO_EMAIL SISTEMA_NOME'),   -- Comunicados
        ('SIS-0018', 'LIXEIRA_ATIVA LIXEIRA_AVISO_DIAS LIXEIRA_AVISO_GRUPO LIXEIRA_DIAS_GUARDA LIXEIRA_LIMPEZA_ATIVA'),   -- Lixeira
        ('SIS-0019', 'NOVIDADES_AVISO_ATIVO NOVIDADES_VERSOES_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS VERSAO_AVISO_EMAIL_ATIVO VERSAO_AVISO_GRUPO'),   -- Versões
        ('SIS-0020', 'BACKUP_DIAS_ALERTA_TESTE BACKUP_DIAS_MANTER BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG '
            + 'BACKUP_NUVEM_LOGS BACKUP_NUVEM_MANTER BACKUP_NUVEM_SUBPASTA BACKUP_PASTA BACKUP_PASTA_EXTERNA '
            + 'BACKUP_RESTAURACAO_MOTIVO_MINIMO EMAIL_ADMIN_ALERTA'),   -- Backups
        ('SIS-0022', 'INICIO_ANOS_PADRAO INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO ENTER_PROXIMO_CAMPO_PADRAO FONTE_TAMANHO_PADRAO '
            + 'TEMA_PADRAO')    -- Minhas preferências
     ) v (CODIGO_CURTO, CHAVES)
CROSS APPLY STRING_SPLIT(v.CHAVES, ' ') s
WHERE LTRIM(RTRIM(s.value)) <> '';

DECLARE @Erro NVARCHAR(2000) = N'';

SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), x.NOME), N', '), N'')
FROM (SELECT DISTINCT u.CODIGO_CURTO AS NOME FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO_CURTO = u.CODIGO_CURTO)
        AND NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CODIGO_CURTO = u.CODIGO_CURTO)
      UNION
      SELECT DISTINCT u.CHAVE FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = u.CHAVE)) x;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Uso;
    SET @Erro = N'Carga_SIS_Tela_Parametro: tela ou parâmetro que não existe: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

BEGIN TRANSACTION;

DELETE t
FROM SIS.Tela_Parametro t
INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO
WHERE NOT EXISTS (SELECT 1 FROM #Uso u WHERE u.CODIGO_CURTO = t.CODIGO_CURTO AND u.CHAVE = p.CHAVE);

INSERT INTO SIS.Tela_Parametro (CODIGO_CURTO, ID_PARAMETRO, USUARIO_CRIACAO)
SELECT u.CODIGO_CURTO, p.ID_PARAMETRO, N'carga P50b'
FROM #Uso u
INNER JOIN SIS.Parametro p ON p.CHAVE = u.CHAVE
WHERE NOT EXISTS (SELECT 1 FROM SIS.Tela_Parametro t WHERE t.CODIGO_CURTO = u.CODIGO_CURTO AND t.ID_PARAMETRO = p.ID_PARAMETRO);

COMMIT TRANSACTION;

DROP TABLE IF EXISTS #Uso;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Recibo_Emitir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Recibo_Emitir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Emite (ou reemite) o recibo de um recebimento (P29, desenho
                aprovado pelo Celso em 22/12/2026). Recebe UMA baixa e devolve
                tudo o que a API precisa para montar o PDF.
                - Várias parcelas do mesmo cliente e da mesma empresa recebidas
                  na mesma gravação (lote BAIXA) saem num recibo só.
                - Já existe recibo dessa baixa: o mesmo número, com os dados do
                  dia da emissão, como 2ª via (3ª, ...).
                - O parceiro do lançamento foi corrigido depois do recibo: o
                  recibo antigo é cancelado e sai um novo, com outro número.
                - Valor: sempre o recebido na baixa (VALOR_LIQUIDO); ninguém
                  digita. Numeração por empresa e ano (FIN.Recibo_Numeracao).
                - Cheque ainda não compensado: aviso FIN_RECIBO_CHEQUE_TEXTO
                  (conferido a cada emissão, não fica guardado).
                Recusa: conta a pagar, estorno, baixa estornada, lançamento só
                contábil, sem parceiro, sem dinheiro recebido.
                @Acao: IMPRIMIR, EXPORTAR (baixar o PDF) ou ENVIAR (e-mail);
                exige VER e a ação em FIN_RECEBER.
                @SomenteConferir = 1: devolve o recibo como sairia, sem gravar
                nada (NUMERO vazio quando ainda não existe).
                Devolve 1 linha: SUCESSO, MENSAGEM, AVISO (ex.: falta a cidade na
                ficha da empresa) e os dados do recibo; ITENS em JSON.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Recibo_Emitir @IdUsuario = 2, @IdBaixa = 1, @Acao = 'IMPRIMIR', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Recibo_Emitir]
    @IdUsuario        INT,
    @IdBaixa          BIGINT,
    @Acao             VARCHAR(20)  = 'IMPRIMIR',
    @SomenteConferir  BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Recibo_Emitir]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Msg         NVARCHAR(400) = N'';
    DECLARE @Aviso       NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Tipo        CHAR(1);
    DECLARE @Integracao  VARCHAR(12);
    DECLARE @Estorno     BIGINT;
    DECLARE @IdLote      BIGINT;
    DECLARE @IdRecibo    BIGINT;
    DECLARE @Antigo      BIGINT;
    DECLARE @IdEmpresa   INT;
    DECLARE @IdPessoa    INT;
    DECLARE @Ano         SMALLINT;
    DECLARE @Numero      INT;
    DECLARE @Via         INT = 1;
    DECLARE @DtEmissao   DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @DtPagamento DATE;
    DECLARE @Forma       VARCHAR(12)   = '';
    DECLARE @Valor       DECIMAL(18,2) = 0;
    DECLARE @Extenso     NVARCHAR(600) = N'';
    DECLARE @EmpNome     NVARCHAR(150) = N'';
    DECLARE @EmpCnpj     VARCHAR(14)   = '';
    DECLARE @EmpEndereco NVARCHAR(400) = N'';
    DECLARE @Cidade      NVARCHAR(70)  = N'';
    DECLARE @PesNome     NVARCHAR(150) = N'';
    DECLARE @PesDoc      VARCHAR(14)   = '';
    DECLARE @Ressalva    NVARCHAR(1000) = N'';
    DECLARE @Assinante   NVARCHAR(150) = N'';
    DECLARE @Cheque      NVARCHAR(400) = N'';
    DECLARE @Itens       NVARCHAR(MAX) = N'[]';
    DECLARE @I TABLE (ORDEM INT NOT NULL, ID_BAIXA BIGINT NOT NULL PRIMARY KEY, PARCELA SMALLINT NOT NULL, QTD_PARCELAS SMALLINT NOT NULL,
                      DT_VENCIMENTO DATE NOT NULL, DOCUMENTO NVARCHAR(40) NOT NULL, REFERENTE NVARCHAR(200) NOT NULL,
                      PRINCIPAL DECIMAL(18,2) NOT NULL, ACRESCIMO DECIMAL(18,2) NOT NULL, DESCONTO DECIMAL(18,2) NOT NULL,
                      RETENCAO DECIMAL(18,2) NOT NULL, RECEBIDO DECIMAL(18,2) NOT NULL, PARCIAL BIT NOT NULL);

    BEGIN TRY
        SET @Acao            = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);

        BEGIN TRANSACTION;

        -- trava a baixa: dois cliques ao mesmo tempo não geram dois recibos
        SELECT @Tipo = l.TIPO, @Integracao = l.INTEGRACAO, @Estorno = b.ID_BAIXA_ESTORNADA, @IdEmpresa = l.ID_EMPRESA, @IdPessoa = l.ID_PESSOA,
               @DtPagamento = b.DT_PAGAMENTO, @Forma = b.FORMA,
               @IdLote = CASE WHEN lo.ORIGEM = 'BAIXA' THEN b.ID_LOTE END
        FROM FIN.Baixa b WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN SIS.Lote lo      ON lo.ID_LOTE = b.ID_LOTE
        WHERE b.ID_BAIXA = @IdBaixa;

        IF @Acao NOT IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR')
            SET @Msg = N'Saída inválida.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver as contas a receber.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', @Acao) = 0
            SET @Msg = CASE @Acao WHEN 'IMPRIMIR' THEN N'Você não tem permissão para imprimir em Contas a receber.'
                                  WHEN 'EXPORTAR' THEN N'Você não tem permissão para baixar arquivos em Contas a receber.'
                                  ELSE N'Você não tem permissão para enviar por e-mail em Contas a receber.' END;
        IF @Msg = N'' AND @Tipo IS NULL
            SET @Msg = N'Recebimento não encontrado.';
        IF @Msg = N'' AND @Tipo <> 'R'
            SET @Msg = N'O recibo é só para contas a receber.';
        IF @Msg = N'' AND @Estorno IS NOT NULL
            SET @Msg = N'Este registro é um estorno: não tem recibo.';
        IF @Msg = N'' AND EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = @IdBaixa)
            SET @Msg = N'Este recebimento foi estornado: não tem recibo.';
        IF @Msg = N'' AND @Integracao = 'SO_CONTABIL'
            SET @Msg = N'Lançamento só contábil não gera recibo: não houve entrada de dinheiro.';
        IF @Msg = N'' AND @IdPessoa IS NULL
            SET @Msg = N'O lançamento está sem o cliente. Informe o parceiro antes de emitir o recibo.';

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Recibo existente';
            SELECT TOP (1) @IdRecibo = r.ID_RECIBO
            FROM FIN.Recibo_Item ri
            INNER JOIN FIN.Recibo r ON r.ID_RECIBO = ri.ID_RECIBO
            WHERE ri.ID_BAIXA = @IdBaixa AND r.SITUACAO = 'EMITIDO'
            ORDER BY r.ID_RECIBO DESC;

            -- parceiro (ou empresa) mudou depois da emissão: o antigo não vale mais
            IF @IdRecibo IS NOT NULL
               AND EXISTS (SELECT 1
                           FROM FIN.Recibo r
                           INNER JOIN FIN.Recibo_Item ri ON ri.ID_RECIBO = r.ID_RECIBO
                           INNER JOIN FIN.Baixa b        ON b.ID_BAIXA = ri.ID_BAIXA
                           INNER JOIN FIN.Parcela p      ON p.ID_PARCELA = b.ID_PARCELA
                           INNER JOIN FIN.Lancamento l   ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                           WHERE r.ID_RECIBO = @IdRecibo AND (l.ID_EMPRESA <> r.ID_EMPRESA OR ISNULL(l.ID_PESSOA, 0) <> r.ID_PESSOA))
            BEGIN
                SET @Antigo   = @IdRecibo;
                SET @IdRecibo = NULL;
                SET @Aviso    = N'O cliente do lançamento mudou depois do recibo: o recibo antigo é cancelado e sai um novo, com outro número.';
            END;
        END;

        IF @Msg = N'' AND @IdRecibo IS NOT NULL
            SELECT @Ano = r.ANO, @Numero = r.NUMERO, @Via = r.QTD_EMISSOES + 1, @DtEmissao = r.DT_EMISSAO, @DtPagamento = r.DT_PAGAMENTO, @Forma = r.FORMA,
                   @Valor = r.VALOR, @Extenso = r.VALOR_EXTENSO, @EmpNome = r.EMPRESA_NOME, @EmpCnpj = r.EMPRESA_CNPJ, @EmpEndereco = r.EMPRESA_ENDERECO,
                   @Cidade = r.CIDADE, @PesNome = r.PESSOA_NOME, @PesDoc = r.PESSOA_CPF_CNPJ, @Ressalva = r.RESSALVA, @Assinante = r.ASSINANTE
            FROM FIN.Recibo r
            WHERE r.ID_RECIBO = @IdRecibo;

        IF @Msg = N'' AND @IdRecibo IS NULL
        BEGIN
            SET @EtapaAtual = 'Montar o recibo';
            INSERT INTO @I (ORDEM, ID_BAIXA, PARCELA, QTD_PARCELAS, DT_VENCIMENTO, DOCUMENTO, REFERENTE, PRINCIPAL, ACRESCIMO, DESCONTO, RETENCAO, RECEBIDO, PARCIAL)
            SELECT ROW_NUMBER() OVER (ORDER BY p.DT_VENCIMENTO, b.ID_BAIXA), b.ID_BAIXA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, l.DOCUMENTO,
                   LEFT(COALESCE(NULLIF(l.HISTORICO, N''), pc.DESCRICAO, N'') + CASE WHEN ISNULL(cc.DESCRICAO, N'') <> N'' THEN N' - ' + cc.DESCRICAO ELSE N'' END, 200),
                   b.VALOR_PRINCIPAL, b.JUROS + b.MULTA + b.CORRECAO, b.DESCONTO + b.ABATIMENTO, b.RETENCAO, b.VALOR_LIQUIDO,
                   CASE WHEN p.SALDO > 0 THEN 1 ELSE 0 END
            FROM FIN.Baixa b
            INNER JOIN FIN.Parcela p      ON p.ID_PARCELA = b.ID_PARCELA
            INNER JOIN FIN.Lancamento l   ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            LEFT  JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
            LEFT  JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            WHERE (b.ID_BAIXA = @IdBaixa OR (@IdLote IS NOT NULL AND b.ID_LOTE = @IdLote))
              AND l.TIPO = 'R' AND l.INTEGRACAO <> 'SO_CONTABIL' AND l.ID_EMPRESA = @IdEmpresa AND l.ID_PESSOA = @IdPessoa
              AND b.ID_BAIXA_ESTORNADA IS NULL AND b.VALOR_LIQUIDO > 0
              AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
              AND NOT EXISTS (SELECT 1 FROM FIN.Recibo_Item ri INNER JOIN FIN.Recibo r ON r.ID_RECIBO = ri.ID_RECIBO
                              WHERE ri.ID_BAIXA = b.ID_BAIXA AND r.SITUACAO = 'EMITIDO' AND r.ID_RECIBO <> ISNULL(@Antigo, 0));

            IF NOT EXISTS (SELECT 1 FROM @I WHERE ID_BAIXA = @IdBaixa)
                SET @Msg = N'Não houve entrada de dinheiro neste recebimento: não há recibo a emitir.';

            SELECT @Valor = ISNULL(SUM(i.RECEBIDO), 0) FROM @I i;
            SET @Extenso   = SIS.fn_SIS_Valor_Extenso(@Valor);
            SET @Ano       = YEAR(@DtEmissao);
            SET @Ressalva  = LEFT(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_RECIBO_RESSALVA'), N''))), 1000);
            SET @Assinante = LEFT(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_RECIBO_ASSINANTE'), N''))), 150);

            SELECT @EmpNome = e.RAZAO_SOCIAL, @EmpCnpj = e.CNPJ,
                   @EmpEndereco = LEFT(e.LOGRADOURO + CASE WHEN e.NUMERO <> N'' THEN N', ' + e.NUMERO ELSE N'' END
                                  + CASE WHEN e.COMPLEMENTO <> N'' THEN N', ' + e.COMPLEMENTO ELSE N'' END
                                  + CASE WHEN e.BAIRRO <> N'' THEN N' - ' + e.BAIRRO ELSE N'' END, 400),
                   @Cidade = e.CIDADE + CASE WHEN e.CIDADE <> N'' AND e.UF <> '' THEN N'/' + e.UF ELSE N'' END
            FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa;

            SELECT @PesNome = pe.NOME, @PesDoc = pe.CPF_CNPJ FROM CAD.Pessoa pe WHERE pe.ID_PESSOA = @IdPessoa;
        END;

        IF @Msg <> N''
            COMMIT TRANSACTION;   -- recusa: nada foi gravado, só solta a trava
        ELSE
        BEGIN
            IF @Cidade = N'' AND @Aviso = N''
                SET @Aviso = N'Falta a cidade na ficha da empresa (Cadastros › Empresas): o recibo sai sem o lugar do recebimento.';

            IF @SomenteConferir = 0
            BEGIN
                SET @EtapaAtual = 'Gravação';
                SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

                IF @Antigo IS NOT NULL
                    UPDATE r
                       SET r.SITUACAO = 'CANCELADO', r.DT_CANCELAMENTO = SYSDATETIME(), r.USUARIO_CANCELAMENTO = @Usuario,
                           r.MOTIVO_CANCELAMENTO = N'Cliente do lançamento corrigido depois da emissão.', r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
                    FROM FIN.Recibo r WHERE r.ID_RECIBO = @Antigo;

                IF @IdRecibo IS NOT NULL
                    UPDATE r
                       SET r.QTD_EMISSOES = @Via, r.DT_ULTIMA_EMISSAO = SYSDATETIME(), r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
                    FROM FIN.Recibo r WHERE r.ID_RECIBO = @IdRecibo;
                ELSE
                BEGIN
                    UPDATE n
                       SET @Numero = n.ULTIMO_NUMERO = n.ULTIMO_NUMERO + 1, n.DT_ALTERACAO = SYSDATETIME(), n.USUARIO_ALTERACAO = @Usuario
                    FROM FIN.Recibo_Numeracao n WITH (UPDLOCK, HOLDLOCK)
                    WHERE n.ID_EMPRESA = @IdEmpresa AND n.ANO = @Ano;

                    IF @@ROWCOUNT = 0
                    BEGIN
                        SET @Numero = 1;
                        INSERT INTO FIN.Recibo_Numeracao (ID_EMPRESA, ANO, ULTIMO_NUMERO, USUARIO_CRIACAO) VALUES (@IdEmpresa, @Ano, @Numero, @Usuario);
                    END;

                    INSERT INTO FIN.Recibo (ID_EMPRESA, ANO, NUMERO, ID_PESSOA, DT_EMISSAO, DT_PAGAMENTO, FORMA, VALOR, VALOR_EXTENSO, EMPRESA_NOME, EMPRESA_CNPJ,
                                            EMPRESA_ENDERECO, CIDADE, PESSOA_NOME, PESSOA_CPF_CNPJ, RESSALVA, ASSINANTE, USUARIO_CRIACAO)
                    VALUES (@IdEmpresa, @Ano, @Numero, @IdPessoa, @DtEmissao, @DtPagamento, @Forma, @Valor, @Extenso, @EmpNome, @EmpCnpj,
                            @EmpEndereco, @Cidade, @PesNome, @PesDoc, @Ressalva, @Assinante, @Usuario);
                    SET @IdRecibo = SCOPE_IDENTITY();

                    INSERT INTO FIN.Recibo_Item (ID_RECIBO, ORDEM, ID_BAIXA, PARCELA, QTD_PARCELAS, DT_VENCIMENTO, DOCUMENTO, REFERENTE, PRINCIPAL, ACRESCIMO,
                                                 DESCONTO, RETENCAO, RECEBIDO, PARCIAL, USUARIO_CRIACAO)
                    SELECT @IdRecibo, i.ORDEM, i.ID_BAIXA, i.PARCELA, i.QTD_PARCELAS, i.DT_VENCIMENTO, i.DOCUMENTO, i.REFERENTE, i.PRINCIPAL, i.ACRESCIMO,
                           i.DESCONTO, i.RETENCAO, i.RECEBIDO, i.PARCIAL, @Usuario
                    FROM @I i;
                END;
            END;

            -- itens: os da emissão (gravados) ou os montados agora (conferência)
            IF NOT EXISTS (SELECT 1 FROM @I)
                INSERT INTO @I (ORDEM, ID_BAIXA, PARCELA, QTD_PARCELAS, DT_VENCIMENTO, DOCUMENTO, REFERENTE, PRINCIPAL, ACRESCIMO, DESCONTO, RETENCAO, RECEBIDO, PARCIAL)
                SELECT ri.ORDEM, ri.ID_BAIXA, ri.PARCELA, ri.QTD_PARCELAS, ri.DT_VENCIMENTO, ri.DOCUMENTO, ri.REFERENTE, ri.PRINCIPAL, ri.ACRESCIMO,
                       ri.DESCONTO, ri.RETENCAO, ri.RECEBIDO, ri.PARCIAL
                FROM FIN.Recibo_Item ri WHERE ri.ID_RECIBO = @IdRecibo;

            IF EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN @I i ON i.ID_BAIXA = b.ID_BAIXA WHERE b.FORMA = 'CHEQUE' AND b.COMPENSADO = 0)
                SET @Cheque = LEFT(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_RECIBO_CHEQUE_TEXTO'), N''))), 400);

            SET @Itens = ISNULL((SELECT i.ID_BAIXA AS idBaixa, i.PARCELA AS parcela, i.QTD_PARCELAS AS qtdParcelas, i.DT_VENCIMENTO AS vencimento,
                                        i.DOCUMENTO AS documento, i.REFERENTE AS referente, i.PRINCIPAL AS principal, i.ACRESCIMO AS acrescimo,
                                        i.DESCONTO AS desconto, i.RETENCAO AS retencao, i.RECEBIDO AS recebido, i.PARCIAL AS parcial
                                 FROM @I i ORDER BY i.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
            COMMIT TRANSACTION;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Msg = N'Não foi possível emitir o recibo. O erro foi registrado para análise.';
    END CATCH;

    SELECT CAST(CASE WHEN @Msg = N'' THEN 1 ELSE 0 END AS BIT)                              AS SUCESSO,
           CAST(CASE WHEN @Msg <> N'' THEN @Msg WHEN @SomenteConferir = 1 THEN N'Conferência do recibo.' ELSE N'Recibo emitido.' END AS NVARCHAR(400)) AS MENSAGEM,
           CAST(CASE WHEN @Msg = N'' THEN @Aviso ELSE N'' END AS NVARCHAR(400))             AS AVISO,
           CAST(CASE WHEN @Msg = N'' THEN @IdRecibo END AS BIGINT)                          AS ID_RECIBO,
           CAST(CASE WHEN @Msg = N'' AND @Numero IS NOT NULL THEN RIGHT('000000' + CONVERT(VARCHAR(10), @Numero), CASE WHEN @Numero > 999999 THEN 10 ELSE 6 END)
                     + '/' + CONVERT(VARCHAR(4), @Ano) ELSE '' END AS VARCHAR(20))          AS NUMERO,
           CAST(@Via AS INT)                                                               AS VIA,
           @DtEmissao                                                                      AS DT_EMISSAO,
           @DtPagamento                                                                    AS DT_PAGAMENTO,
           CAST(ISNULL(@Forma, '') AS VARCHAR(12))                                         AS FORMA,
           @Valor                                                                          AS VALOR,
           @Extenso                                                                        AS VALOR_EXTENSO,
           @IdEmpresa                                                                      AS ID_EMPRESA,
           @EmpNome                                                                        AS EMPRESA_NOME,
           CAST(CASE WHEN @EmpCnpj = '' THEN '' ELSE SIS.fn_SIS_Mascarar_CPF_CNPJ(@EmpCnpj, 0) END AS VARCHAR(20)) AS EMPRESA_CNPJ,
           @EmpEndereco                                                                    AS EMPRESA_ENDERECO,
           @Cidade                                                                         AS CIDADE,
           @IdPessoa                                                                       AS ID_PESSOA,
           @PesNome                                                                        AS PESSOA_NOME,
           CAST(CASE WHEN @PesDoc = '' THEN '' ELSE SIS.fn_SIS_Mascarar_CPF_CNPJ(@PesDoc, 0) END AS VARCHAR(20))   AS PESSOA_CPF_CNPJ,
           @Ressalva                                                                       AS RESSALVA,
           @Assinante                                                                      AS ASSINANTE,
           @Cheque                                                                         AS CHEQUE_TEXTO,
           @Itens                                                                          AS ITENS;
END;
GO

PRINT N'Pacote p29a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
