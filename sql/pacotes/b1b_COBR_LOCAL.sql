/*******************************************************************************
  Pacote      : B1b - boleto Sicredi: emissao com previa, cancelamento ou pedido de baixa, ficha e linha do tempo (COBR.Boleto); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 22/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b1a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B1b_Homologacao_Boleto.sql e B1a.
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
-- Arquivo: sql/objetos/COBR/COBR.Boleto.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Boleto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Boleto Sicredi de uma parcela a receber (3.6, B1b). Guarda a cópia
                dos dados do dia da emissão (beneficiário, pagador, encargos): a 2ª via
                sai igual mesmo que o cadastro mude.
                SITUACAO: EMITIDO (ainda não foi ao banco), ENVIADO (na remessa ou na
                API, sem resposta), REGISTRADO (o banco aceitou), BAIXA_PEDIDA (na fila
                do pedido de baixa ou esperando o banco confirmar): esses quatro são o
                boleto ATIVO, e cada parcela só tem um. Encerrados: RECUSADO,
                LIQUIDADO, BAIXADO, CANCELADO. Nada é apagado; o número não volta.
                MOTIVO_SITUACAO: por que mudou; vai para COBR.Boleto_Historico pela
                trigger tg_COBR_Boleto_Historico.
                ID_PARCELA sem FK de propósito: parcela com boleto encerrado pode ser
                retirada do lançamento (com boleto ativo, a trava do B1c não deixa).
                SEU_NUMERO = ID_BOLETO (o Sicredi confere só 10 posições).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Boleto]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Boleto]
    (
        ID_BOLETO            BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONVENIO          INT            NOT NULL,
        ID_PARCELA           BIGINT         NOT NULL,
        ID_LANCAMENTO        BIGINT         NOT NULL,
        ID_EMPRESA           INT            NOT NULL,
        ID_PESSOA            INT            NOT NULL,
        CANAL                VARCHAR(10)    NOT NULL,
        HOMOLOGACAO          BIT            NOT NULL CONSTRAINT DF_Boleto_HOMOLOGACAO       DEFAULT (0),
        SITUACAO             VARCHAR(12)    NOT NULL CONSTRAINT DF_Boleto_SITUACAO          DEFAULT ('EMITIDO'),
        MOTIVO_SITUACAO      NVARCHAR(400)  NOT NULL CONSTRAINT DF_Boleto_MOTIVO_SITUACAO   DEFAULT (N''),
        NOSSO_NUMERO         CHAR(9)        NOT NULL,
        NOSSO_NUMERO_TEXTO   AS (CAST(LEFT(NOSSO_NUMERO, 2) + '/' + SUBSTRING(NOSSO_NUMERO, 3, 6) + '-' + RIGHT(NOSSO_NUMERO, 1) AS VARCHAR(11))) PERSISTED,
        SEU_NUMERO           AS (CONVERT(VARCHAR(10), ID_BOLETO)),
        DOCUMENTO            NVARCHAR(40)   NOT NULL CONSTRAINT DF_Boleto_DOCUMENTO         DEFAULT (N''),
        PARCELA              SMALLINT       NOT NULL,
        QTD_PARCELAS         SMALLINT       NOT NULL,
        REFERENTE            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Boleto_REFERENTE         DEFAULT (N''),
        DT_EMISSAO           DATE           NOT NULL,
        DT_VENCIMENTO        DATE           NOT NULL,
        VALOR                DECIMAL(18,2)  NOT NULL,
        MULTA_PERC           DECIMAL(9,4)   NOT NULL CONSTRAINT DF_Boleto_MULTA_PERC        DEFAULT (0),
        JUROS_MES_PERC       DECIMAL(9,4)   NOT NULL CONSTRAINT DF_Boleto_JUROS_MES_PERC    DEFAULT (0),
        ESPECIE              VARCHAR(3)     NOT NULL,
        ACEITE               BIT            NOT NULL CONSTRAINT DF_Boleto_ACEITE            DEFAULT (0),
        HIBRIDO              BIT            NOT NULL CONSTRAINT DF_Boleto_HIBRIDO           DEFAULT (1),
        INSTRUCAO            NVARCHAR(400)  NOT NULL CONSTRAINT DF_Boleto_INSTRUCAO         DEFAULT (N''),
        COOPERATIVA          CHAR(4)        NOT NULL,
        POSTO                CHAR(2)        NOT NULL,
        BENEFICIARIO         CHAR(5)        NOT NULL,
        BENEFICIARIO_NOME    NVARCHAR(150)  NOT NULL,
        BENEFICIARIO_CNPJ    VARCHAR(14)    NOT NULL,
        BENEFICIARIO_ENDERECO NVARCHAR(400) NOT NULL,
        PAGADOR_NOME         NVARCHAR(150)  NOT NULL,
        PAGADOR_CPF_CNPJ     VARCHAR(14)    NOT NULL,
        PAGADOR_ENDERECO     NVARCHAR(250)  NOT NULL,
        PAGADOR_BAIRRO       NVARCHAR(60)   NOT NULL CONSTRAINT DF_Boleto_PAGADOR_BAIRRO    DEFAULT (N''),
        PAGADOR_CEP          CHAR(8)        NOT NULL,
        PAGADOR_CIDADE       NVARCHAR(60)   NOT NULL,
        PAGADOR_UF           CHAR(2)        NOT NULL,
        CODIGO_BARRAS        CHAR(44)       NOT NULL,
        LINHA_DIGITAVEL      CHAR(47)       NOT NULL,
        PIX_COPIA_COLA       NVARCHAR(500)  NOT NULL CONSTRAINT DF_Boleto_PIX_COPIA_COLA    DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Boleto_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Boleto_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Boleto              PRIMARY KEY CLUSTERED (ID_BOLETO),
        CONSTRAINT UQ_Boleto_NOSSO_NUMERO UNIQUE (ID_CONVENIO, NOSSO_NUMERO),
        CONSTRAINT FK_Boleto_Convenio     FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT FK_Boleto_Empresa      FOREIGN KEY (ID_EMPRESA)  REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Boleto_Pessoa       FOREIGN KEY (ID_PESSOA)   REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT CK_Boleto_CANAL        CHECK (CANAL IN ('CNAB240', 'API')),
        CONSTRAINT CK_Boleto_SITUACAO     CHECK (SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA', 'RECUSADO', 'LIQUIDADO', 'BAIXADO', 'CANCELADO')),
        CONSTRAINT CK_Boleto_VALOR        CHECK (VALOR > 0 AND VALOR <= 99999999.99),
        CONSTRAINT CK_Boleto_CODIGOS      CHECK (CODIGO_BARRAS NOT LIKE '%[^0-9]%' AND LINHA_DIGITAVEL NOT LIKE '%[^0-9]%' AND NOSSO_NUMERO NOT LIKE '%[^0-9]%')
    );
    CREATE UNIQUE INDEX UX_Boleto_PARCELA_ATIVO ON [COBR].[Boleto] (ID_PARCELA) WHERE SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA');
    CREATE INDEX IX_Boleto_PARCELA    ON [COBR].[Boleto] (ID_PARCELA) INCLUDE (SITUACAO);
    CREATE INDEX IX_Boleto_LANCAMENTO ON [COBR].[Boleto] (ID_LANCAMENTO) INCLUDE (ID_PARCELA, SITUACAO);
    CREATE INDEX IX_Boleto_SITUACAO   ON [COBR].[Boleto] (SITUACAO, DT_VENCIMENTO) INCLUDE (ID_CONVENIO, ID_EMPRESA, VALOR);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Boleto_Historico.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Boleto_Historico]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Linha do tempo do boleto (B1b): uma linha na emissão e uma a cada
                mudança de situação, com o motivo. Preenchida só pela trigger
                tg_COBR_Boleto_Historico, qualquer que seja o caminho da mudança.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Boleto_Historico]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Boleto_Historico]
    (
        ID_BOLETO_HISTORICO  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_BOLETO            BIGINT         NOT NULL,
        SITUACAO_ANTES       VARCHAR(12)    NOT NULL CONSTRAINT DF_Boleto_Historico_ANTES    DEFAULT (''),
        SITUACAO_DEPOIS      VARCHAR(12)    NOT NULL,
        MOTIVO               NVARCHAR(400)  NOT NULL CONSTRAINT DF_Boleto_Historico_MOTIVO   DEFAULT (N''),
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Boleto_Historico_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Boleto_Historico_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Boleto_Historico        PRIMARY KEY CLUSTERED (ID_BOLETO_HISTORICO),
        CONSTRAINT FK_Boleto_Historico_Boleto FOREIGN KEY (ID_BOLETO) REFERENCES [COBR].[Boleto] (ID_BOLETO)
    );
    CREATE INDEX IX_Boleto_Historico_BOLETO ON [COBR].[Boleto_Historico] (ID_BOLETO, ID_BOLETO_HISTORICO);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.tg_COBR_Boleto_Historico.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[tg_COBR_Boleto_Historico]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Grava a linha do tempo do boleto (B1b): emissão e cada mudança de
                SITUACAO. Automação de integridade: erro registra e relança (regra 18).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [COBR].[tg_COBR_Boleto_Historico]
ON [COBR].[Boleto]
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(SITUACAO) RETURN;

    BEGIN TRY
        INSERT INTO COBR.Boleto_Historico (ID_BOLETO, SITUACAO_ANTES, SITUACAO_DEPOIS, MOTIVO, USUARIO_CRIACAO)
        SELECT i.ID_BOLETO, ISNULL(d.SITUACAO, ''), i.SITUACAO, CASE WHEN d.ID_BOLETO IS NULL THEN N'Boleto emitido.' ELSE i.MOTIVO_SITUACAO END,
               ISNULL(ISNULL(CASE WHEN d.ID_BOLETO IS NULL THEN i.USUARIO_CRIACAO ELSE i.USUARIO_ALTERACAO END, CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO'))), SUSER_SNAME())
        FROM inserted i
        LEFT JOIN deleted d ON d.ID_BOLETO = i.ID_BOLETO
        WHERE d.ID_BOLETO IS NULL OR d.SITUACAO <> i.SITUACAO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[COBR].[tg_COBR_Boleto_Historico]', N'Histórico do boleto', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Lancamento_Boletos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Lancamento_Boletos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Boletos ATIVOS de um lançamento (B1b), com a frase pronta para a recusa
                das travas do P16 (B1c): fonte única para as telas e rotinas.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Lancamento_Boletos(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Lancamento_Boletos] (@IdLancamento BIGINT)
RETURNS TABLE
AS
RETURN
(
    SELECT b.ID_BOLETO, b.ID_PARCELA, b.SITUACAO, b.NOSSO_NUMERO_TEXTO,
           CAST(N'A parcela ' + CONVERT(NVARCHAR(5), b.PARCELA) + N'/' + CONVERT(NVARCHAR(5), b.QTD_PARCELAS) + N' tem o boleto ' + b.NOSSO_NUMERO_TEXTO
                + CASE WHEN b.SITUACAO = 'EMITIDO' OR b.HOMOLOGACAO = 1 THEN N', que ainda não foi ao banco: cancele o boleto antes de alterar.'
                       WHEN b.SITUACAO = 'BAIXA_PEDIDA' THEN N', com a baixa pedida: espere o banco confirmar antes de alterar.'
                       ELSE N', que já foi ao banco: peça a baixa do boleto e espere a confirmação antes de alterar.' END AS NVARCHAR(400)) AS MENSAGEM
    FROM COBR.Boleto b
    WHERE b.ID_LANCAMENTO = @IdLancamento
      AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Emitir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Emitir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Emite boletos Sicredi de uma ou várias parcelas a receber (B1b, desenho
                aprovado pelo Celso em 22/12/2026). @Parcelas: JSON com os números das
                parcelas, ex.: [101,102].
                @SomenteConferir = 1 (padrão): só a prévia, nada é gravado.
                Na gravação saem todas as que estão em ordem, de uma vez (tudo ou
                nada); as outras ficam de fora com o motivo.
                Valor = saldo em aberto da parcela. O convênio é o da empresa do
                lançamento (o da conta prevista da parcela tem preferência).
                RECUSA: conta a pagar, cancelada, na lixeira, previsão, só contábil, sem
                saldo, vencida, sem cliente, boleto ativo na parcela, empresa sem
                convênio ligado ou sem CNPJ e endereço, cadastro do cliente irregular
                (P10; CPF/CNPJ, CEP, endereço, cidade e UF são sempre exigidos, porque o
                Sicredi recusa sem eles).
                AVISO (sai só com o código em @AvisosConfirmados): REAJUSTE_PENDENTE =
                falta aplicar o índice que vale para o mês do vencimento (com boleto
                ativo a parcela fica fora do reajuste).
                Permissão: INCLUIR em COBR_BOLETO.
                Devolve uma linha por parcela, com SUCESSO_GERAL e MENSAGEM_GERAL.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Emitir @IdUsuario = 2, @Parcelas = N'[1]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Emitir]
    @IdUsuario         INT,
    @Parcelas          NVARCHAR(MAX),
    @AvisosConfirmados NVARCHAR(1000) = NULL,
    @SomenteConferir   BIT            = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Emitir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Sucesso    BIT           = 0;
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Ano        SMALLINT      = YEAR(SYSDATETIME());
    DECLARE @MesesApos  INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 1);
    DECLARE @Multa      DECIMAL(9,4)  = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0);
    DECLARE @Juros      DECIMAL(9,4)  = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0);
    DECLARE @Qtd        INT;

    CREATE TABLE #B (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, ID_LANCAMENTO BIGINT NULL, ID_EMPRESA INT NULL, ID_PESSOA INT NULL, ID_CONVENIO INT NULL,
                     PARCELA SMALLINT NULL, QTD_PARCELAS SMALLINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL, DOCUMENTO NVARCHAR(40) NULL,
                     REFERENTE NVARCHAR(200) NULL, CLIENTE NVARCHAR(150) NULL, SITUACAO VARCHAR(8) NOT NULL DEFAULT ('OK'), CODIGO VARCHAR(40) NOT NULL DEFAULT (''),
                     MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), NOSSO_NUMERO CHAR(9) NULL, ID_BOLETO BIGINT NULL);
    CREATE TABLE #N (ID_CONVENIO INT NOT NULL PRIMARY KEY, BYTE_GERACAO TINYINT NOT NULL, QTD INT NOT NULL, ANTERIOR INT NOT NULL DEFAULT (0));

    BEGIN TRY
        SET @SomenteConferir   = ISNULL(@SomenteConferir, 1);
        SET @AvisosConfirmados = UPPER(ISNULL(@AvisosConfirmados, N''));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 0
            SET @Msg = N'Você não tem permissão para emitir boletos.';
        IF @Msg = N'' AND ISJSON(ISNULL(@Parcelas, N'')) = 0
            SET @Msg = N'Escolha pelo menos uma parcela.';

        IF @Msg = N''
        BEGIN
            INSERT INTO #B (ID_PARCELA)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Parcelas) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
            IF @@ROWCOUNT = 0
                SET @Msg = N'Escolha pelo menos uma parcela.';
        END;

        IF @Msg = N''
        BEGIN
            BEGIN TRANSACTION;   -- trava as parcelas: dois cliques não geram dois boletos

            SET @EtapaAtual = 'Montar os boletos';
            UPDATE b
               SET b.ID_LANCAMENTO = l.ID_LANCAMENTO, b.ID_EMPRESA = l.ID_EMPRESA, b.ID_PESSOA = l.ID_PESSOA, b.PARCELA = p.NUMERO, b.QTD_PARCELAS = p.QTD_PARCELAS,
                   b.DT_VENCIMENTO = p.DT_VENCIMENTO, b.VALOR = p.SALDO, b.DOCUMENTO = l.DOCUMENTO, b.CLIENTE = pe.NOME, b.ID_CONVENIO = v.ID_CONVENIO,
                   b.REFERENTE = LEFT(COALESCE(NULLIF(l.HISTORICO, N''), pc.DESCRICAO, N'') + CASE WHEN ISNULL(cc.DESCRICAO, N'') <> N'' THEN N' - ' + cc.DESCRICAO ELSE N'' END, 200),
                   b.SITUACAO = CASE WHEN r.CODIGO <> '' THEN 'RECUSA' ELSE 'OK' END, b.CODIGO = r.CODIGO, b.MENSAGEM = r.MENSAGEM
            FROM #B b
            INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = b.ID_PARCELA
            INNER JOIN FIN.Lancamento l     ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            INNER JOIN CAD.Empresa e        ON e.ID_EMPRESA = l.ID_EMPRESA
            LEFT  JOIN CAD.Pessoa pe        ON pe.ID_PESSOA = l.ID_PESSOA
            LEFT  JOIN CAD.Plano_Conta pc   ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
            LEFT  JOIN CAD.Centro_Custo cc  ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            OUTER APPLY (SELECT TOP (1) x.ID_CONVENIO
                         FROM COBR.Convenio x INNER JOIN BANCO.Conta c ON c.ID_CONTA = x.ID_CONTA
                         WHERE c.ID_EMPRESA = l.ID_EMPRESA AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND x.SITUACAO <> 'DESLIGADO'
                         ORDER BY CASE WHEN x.ID_CONTA = p.ID_CONTA_PREVISTA THEN 0 ELSE 1 END, x.ID_CONVENIO) v
            OUTER APPLY (SELECT TOP (1) a.NOSSO_NUMERO_TEXTO FROM COBR.Boleto a WHERE a.ID_PARCELA = p.ID_PARCELA AND a.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY a.ID_BOLETO DESC) ja
            OUTER APPLY CAD.fn_CAD_Pessoa_Pendencia_Cobranca(l.ID_PESSOA) ap
            OUTER APPLY CAD.fn_CAD_Documento_Checar(pe.CPF_CNPJ) dp
            OUTER APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) de
            CROSS APPLY (SELECT CAST(CASE WHEN l.TIPO <> 'R' THEN 'A_PAGAR'
                                          WHEN l.SITUACAO = 'CANCELADO' OR p.SITUACAO = 'CANCELADA' OR l.DT_EXCLUSAO IS NOT NULL THEN 'CANCELADA'
                                          WHEN l.PREVISAO = 1 THEN 'PREVISAO'
                                          WHEN l.INTEGRACAO = 'SO_CONTABIL' THEN 'SO_CONTABIL'
                                          WHEN ja.NOSSO_NUMERO_TEXTO IS NOT NULL THEN 'JA_TEM_BOLETO'
                                          WHEN p.SALDO <= 0 THEN 'SEM_SALDO'
                                          WHEN p.SALDO > 99999999.99 THEN 'VALOR_ALTO'
                                          WHEN p.DT_VENCIMENTO < @Hoje THEN 'VENCIDA'
                                          WHEN v.ID_CONVENIO IS NULL THEN 'SEM_CONVENIO'
                                          WHEN de.VALIDO = 0 OR LEN(e.CNPJ) <> 14 OR e.LOGRADOURO = N'' OR e.CIDADE = N'' OR LEN(e.UF) <> 2 THEN 'EMPRESA_INCOMPLETA'
                                          WHEN l.ID_PESSOA IS NULL THEN 'SEM_CLIENTE'
                                          WHEN ap.APTO = 0 THEN 'CADASTRO_IRREGULAR'
                                          WHEN dp.VALIDO = 0 OR LEN(pe.CEP) <> 8 OR pe.LOGRADOURO = N'' OR pe.CIDADE = N'' OR LEN(pe.UF) <> 2 THEN 'CADASTRO_MINIMO'
                                          ELSE '' END AS VARCHAR(40)) AS CODIGO) k
            CROSS APPLY (SELECT k.CODIGO, CAST(CASE k.CODIGO
                                    WHEN 'A_PAGAR'            THEN N'Boleto é só para contas a receber.'
                                    WHEN 'CANCELADA'          THEN N'A parcela ou o lançamento está cancelado ou na lixeira.'
                                    WHEN 'PREVISAO'           THEN N'O lançamento é uma previsão: tire a marca de previsão antes.'
                                    WHEN 'SO_CONTABIL'        THEN N'Lançamento só contábil não gera boleto.'
                                    WHEN 'JA_TEM_BOLETO'      THEN N'A parcela já tem o boleto ' + ja.NOSSO_NUMERO_TEXTO + N'.'
                                    WHEN 'SEM_SALDO'          THEN N'A parcela não tem saldo em aberto.'
                                    WHEN 'VALOR_ALTO'         THEN N'O valor passa do limite do boleto (R$ 99.999.999,99).'
                                    WHEN 'VENCIDA'            THEN N'A parcela já venceu: o banco não registra boleto com vencimento passado.'
                                    WHEN 'SEM_CONVENIO'       THEN N'A empresa não tem convênio de cobrança ligado (Cobrança › Convênios de cobrança).'
                                    WHEN 'EMPRESA_INCOMPLETA' THEN N'Preencha CNPJ, endereço, cidade e UF da empresa (Cadastros › Empresas).'
                                    WHEN 'SEM_CLIENTE'        THEN N'O lançamento está sem o cliente.'
                                    WHEN 'CADASTRO_IRREGULAR' THEN N'Cadastro do cliente irregular para boleto: ' + ISNULL(ap.PENDENCIA, N'') + N'.'
                                    WHEN 'CADASTRO_MINIMO'    THEN N'O Sicredi exige CPF/CNPJ válido, CEP, endereço, cidade e UF do cliente.'
                                    ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM) r;

            UPDATE #B SET SITUACAO = 'RECUSA', CODIGO = 'NAO_ENCONTRADA', MENSAGEM = N'Parcela não encontrada.' WHERE ID_LANCAMENTO IS NULL;

            -- reajuste que vale para o mês do vencimento ainda não aplicado (com boleto ativo a parcela fica fora do reajuste)
            UPDATE b
               SET b.SITUACAO = CASE WHEN EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = N'REAJUSTE_PENDENTE') THEN 'OK' ELSE 'AVISO' END,
                   b.CODIGO = 'REAJUSTE_PENDENTE',
                   b.MENSAGEM = N'Falta aplicar o ' + ix.CODIGO + N' de ' + RIGHT(CONVERT(NVARCHAR(10), m.MES, 103), 7)
                              + N', que vale para este vencimento. Com o boleto emitido, a parcela fica fora do reajuste.'
            FROM #B b
            INNER JOIN FIN.Parcela_Reajuste pr ON pr.ID_PARCELA = b.ID_PARCELA AND pr.SOFRE_REAJUSTE = 1
            INNER JOIN CAD.Indice ix           ON ix.ID_INDICE = pr.ID_INDICE
            CROSS APPLY (SELECT DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(b.DT_VENCIMENTO), MONTH(b.DT_VENCIMENTO), 1)) AS MES) m
            WHERE b.SITUACAO = 'OK'
              AND ISNULL(pr.ULTIMO_MES_INDICE, '19000101') < m.MES
              AND ISNULL(pr.MES_BASE, '19000101') < m.MES
              AND NOT EXISTS (SELECT 1 FROM FIN.Reajuste rj WHERE rj.ID_INDICE = pr.ID_INDICE AND rj.SITUACAO = 'APLICADO' AND rj.MES_INDICE >= m.MES
                                AND (rj.ID_EMPRESA IS NULL OR rj.ID_EMPRESA = b.ID_EMPRESA));

            SET @Qtd = (SELECT COUNT(*) FROM #B WHERE SITUACAO = 'OK');

            IF @SomenteConferir = 0 AND @Qtd > 0
            BEGIN
                SET @EtapaAtual = 'Nosso número';
                INSERT INTO #N (ID_CONVENIO, BYTE_GERACAO, QTD)
                SELECT v.ID_CONVENIO, CASE v.CANAL WHEN 'API' THEN v.BYTE_API ELSE v.BYTE_CNAB END, COUNT(*)
                FROM #B b INNER JOIN COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) ON v.ID_CONVENIO = b.ID_CONVENIO
                WHERE b.SITUACAO = 'OK'
                GROUP BY v.ID_CONVENIO, v.CANAL, v.BYTE_API, v.BYTE_CNAB;

                -- o convênio está travado: ninguém mais numera nele até o fim desta gravação
                INSERT INTO COBR.Nosso_Numero (ID_CONVENIO, ANO, BYTE_GERACAO, ULTIMO_NUMERO, USUARIO_CRIACAO)
                SELECT n.ID_CONVENIO, @Ano, n.BYTE_GERACAO, 0, @Usuario
                FROM #N n
                WHERE NOT EXISTS (SELECT 1 FROM COBR.Nosso_Numero x WITH (UPDLOCK, HOLDLOCK) WHERE x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO);

                UPDATE n SET n.ANTERIOR = x.ULTIMO_NUMERO
                FROM #N n INNER JOIN COBR.Nosso_Numero x WITH (UPDLOCK, HOLDLOCK) ON x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO;

                IF EXISTS (SELECT 1 FROM #N WHERE ANTERIOR + QTD > 99999)
                    SET @Msg = N'O nosso número deste ano acabou neste byte: troque o byte de geração no convênio.';
                ELSE
                BEGIN
                    UPDATE x SET x.ULTIMO_NUMERO = n.ANTERIOR + n.QTD, x.DT_ALTERACAO = SYSDATETIME(), x.USUARIO_ALTERACAO = @Usuario
                    FROM COBR.Nosso_Numero x INNER JOIN #N n ON x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO;

                    UPDATE b SET b.NOSSO_NUMERO = COBR.fn_COBR_Nosso_Numero(v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, @Ano, n.BYTE_GERACAO, n.ANTERIOR + o.SEQ)
                    FROM #B b
                    INNER JOIN (SELECT y.ID_PARCELA, ROW_NUMBER() OVER (PARTITION BY y.ID_CONVENIO ORDER BY y.DT_VENCIMENTO, y.ID_PARCELA) AS SEQ FROM #B y WHERE y.SITUACAO = 'OK') o ON o.ID_PARCELA = b.ID_PARCELA
                    INNER JOIN #N n            ON n.ID_CONVENIO = b.ID_CONVENIO
                    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO;

                    SET @EtapaAtual = 'Gravação';
                    INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, NOSSO_NUMERO, DOCUMENTO, PARCELA, QTD_PARCELAS, REFERENTE,
                                             DT_EMISSAO, DT_VENCIMENTO, VALOR, MULTA_PERC, JUROS_MES_PERC, ESPECIE, ACEITE, HIBRIDO, INSTRUCAO, COOPERATIVA, POSTO, BENEFICIARIO,
                                             BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_BAIRRO,
                                             PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL, USUARIO_CRIACAO)
                    SELECT b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, v.CANAL, CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END, b.NOSSO_NUMERO,
                           ISNULL(b.DOCUMENTO, N''), b.PARCELA, b.QTD_PARCELAS, ISNULL(b.REFERENTE, N''), @Hoje, b.DT_VENCIMENTO, b.VALOR,
                           ISNULL(v.MULTA_PERC, @Multa), ISNULL(v.JUROS_MES_PERC, @Juros), v.ESPECIE, v.ACEITE, v.HIBRIDO, v.INSTRUCAO, v.COOPERATIVA, v.POSTO, v.BENEFICIARIO,
                           e.RAZAO_SOCIAL, e.CNPJ,
                           LEFT(e.LOGRADOURO + CASE WHEN e.NUMERO <> N'' THEN N', ' + e.NUMERO ELSE N'' END + CASE WHEN e.COMPLEMENTO <> N'' THEN N', ' + e.COMPLEMENTO ELSE N'' END
                                + CASE WHEN e.BAIRRO <> N'' THEN N' - ' + e.BAIRRO ELSE N'' END + N' - ' + e.CIDADE + N'/' + e.UF, 400),
                           pe.NOME, pe.CPF_CNPJ,
                           LEFT(pe.LOGRADOURO + CASE WHEN pe.NUMERO <> N'' THEN N', ' + pe.NUMERO ELSE N'' END + CASE WHEN pe.COMPLEMENTO <> N'' THEN N', ' + pe.COMPLEMENTO ELSE N'' END, 250),
                           pe.BAIRRO, pe.CEP, pe.CIDADE, pe.UF, c.CODIGO_BARRAS, c.LINHA_DIGITAVEL, @Usuario
                    FROM #B b
                    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
                    INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = b.ID_EMPRESA
                    INNER JOIN CAD.Pessoa pe   ON pe.ID_PESSOA = b.ID_PESSOA
                    CROSS APPLY COBR.fn_COBR_Boleto_Codigo(b.NOSSO_NUMERO, v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, b.VALOR, b.DT_VENCIMENTO) c
                    WHERE b.SITUACAO = 'OK'
                    ORDER BY b.ID_CONVENIO, b.NOSSO_NUMERO;

                    IF @@ROWCOUNT <> @Qtd
                        THROW 50001, N'Quantidade de boletos gravados diferente da conferida.', 1;

                    UPDATE b SET b.ID_BOLETO = x.ID_BOLETO, b.SITUACAO = 'EMITIDO'
                    FROM #B b INNER JOIN COBR.Boleto x ON x.ID_CONVENIO = b.ID_CONVENIO AND x.NOSSO_NUMERO = b.NOSSO_NUMERO;

                    INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
                    SELECT N'COBR.Boleto', b.ID_BOLETO, b.CODIGO, 'AVISO', b.MENSAGEM, N'', b.ID_PARCELA, @IdUsuario, @Usuario
                    FROM #B b WHERE b.SITUACAO = 'EMITIDO' AND b.CODIGO <> '';
                END;
            END;
            COMMIT TRANSACTION;

            IF @Msg = N''
                SELECT @Sucesso = CASE WHEN @Qtd > 0 THEN 1 ELSE 0 END,
                       @Msg = CASE WHEN @Qtd = 0 THEN N'Nenhum boleto pode ser emitido: veja o motivo de cada parcela.'
                                   WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @Qtd) + N' boleto(s) prontos para emitir.'
                                   ELSE CONVERT(NVARCHAR(10), @Qtd) + N' boleto(s) emitido(s).' END
                            + CASE WHEN @Qtd > 0 AND EXISTS (SELECT 1 FROM #B WHERE SITUACAO IN ('RECUSA', 'AVISO'))
                                   THEN N' ' + CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM #B WHERE SITUACAO IN ('RECUSA', 'AVISO'))) + N' de fora: veja o motivo.' ELSE N'' END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Msg = N'Não foi possível emitir os boletos. Nada foi gravado; o erro foi registrado para análise.';
        SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, CAST(NULL AS BIGINT) AS ID_BOLETO, CAST('ERRO' AS VARCHAR(8)) AS SITUACAO, CAST('' AS VARCHAR(40)) AS CODIGO, CAST(N'' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(N'' AS NVARCHAR(150)) AS CLIENTE, CAST(NULL AS SMALLINT) AS PARCELA, CAST(NULL AS SMALLINT) AS QTD_PARCELAS, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS VALOR,
               CAST('' AS VARCHAR(11)) AS NOSSO_NUMERO, CAST('' AS VARCHAR(47)) AS LINHA_DIGITAVEL, @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL;
        RETURN;
    END CATCH;

    IF NOT EXISTS (SELECT 1 FROM #B) INSERT INTO #B (ID_PARCELA, SITUACAO) VALUES (0, 'RECUSA');
    SELECT NULLIF(b.ID_PARCELA, 0) AS ID_PARCELA, b.ID_BOLETO, b.SITUACAO, b.CODIGO, b.MENSAGEM, ISNULL(b.CLIENTE, N'') AS CLIENTE, b.PARCELA, b.QTD_PARCELAS, b.DT_VENCIMENTO, b.VALOR,
           ISNULL(x.NOSSO_NUMERO_TEXTO, '') AS NOSSO_NUMERO, CAST(ISNULL(x.LINHA_DIGITAVEL, '') AS VARCHAR(47)) AS LINHA_DIGITAVEL, @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL
    FROM #B b LEFT JOIN COBR.Boleto x ON x.ID_BOLETO = b.ID_BOLETO
    ORDER BY CASE b.SITUACAO WHEN 'RECUSA' THEN 0 WHEN 'AVISO' THEN 1 ELSE 2 END, b.CLIENTE, b.DT_VENCIMENTO, b.ID_PARCELA;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Cancelar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Cancelar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Cancela o boleto que ainda não foi ao banco (ou de homologação) ou pede
                a baixa do que já foi (B1b). O pedido de baixa entra na próxima remessa
                (B3) ou vai pela API (B7); a parcela só destrava quando o banco confirma.
                Motivo obrigatório. Permissão: CANCELAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, SITUACAO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Cancelar]
    @IdUsuario  INT,
    @IdBoleto   BIGINT,
    @Motivo     NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Cancelar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Situacao   VARCHAR(12);
    DECLARE @Nova       VARCHAR(12)   = '';
    DECLARE @Homologa   BIT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        BEGIN TRANSACTION;

        SELECT @Situacao = b.SITUACAO, @Homologa = b.HOMOLOGACAO FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO = @IdBoleto;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'CANCELAR') = 0
            SET @Recusa = N'Você não tem permissão para cancelar boletos.';
        IF @Recusa = N'' AND @Situacao IS NULL
            SET @Recusa = N'Boleto não encontrado.';
        IF @Recusa = N'' AND @Situacao = 'BAIXA_PEDIDA'
            SET @Recusa = N'A baixa deste boleto já foi pedida: falta o banco confirmar.';
        IF @Recusa = N'' AND @Situacao NOT IN ('EMITIDO', 'ENVIADO', 'REGISTRADO')
            SET @Recusa = N'Este boleto já está encerrado.';
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            SET @Nova = CASE WHEN @Situacao = 'EMITIDO' OR @Homologa = 1 THEN 'CANCELADO' ELSE 'BAIXA_PEDIDA' END;
            UPDATE b SET b.SITUACAO = @Nova, b.MOTIVO_SITUACAO = @Motivo, b.DT_ALTERACAO = SYSDATETIME(), b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b WHERE b.ID_BOLETO = @IdBoleto;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Nova = 'CANCELADO' THEN N'Boleto cancelado.'
                         ELSE N'Pedido de baixa registrado: vai ao banco na próxima remessa.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdBoleto AS ID, CAST(ISNULL(NULLIF(@Nova, ''), ISNULL(@Situacao, '')) AS VARCHAR(12)) AS SITUACAO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível cancelar o boleto. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdBoleto AS ID, CAST(ISNULL(@Situacao, '') AS VARCHAR(12)) AS SITUACAO;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Um boleto com tudo o que a ficha e o PDF precisam (B1b) e a linha do
                tempo em JSON (HISTORICO). Permissão: VER em COBR_BOLETO (sem ela ou
                sem o boleto, não devolve linha).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Obter @IdUsuario = 2, @IdBoleto = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Obter]
    @IdUsuario  INT,
    @IdBoleto   BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SELECT b.ID_BOLETO, b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, b.CANAL, b.HOMOLOGACAO, b.SITUACAO, b.MOTIVO_SITUACAO,
           b.NOSSO_NUMERO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS, b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR,
           b.MULTA_PERC, b.JUROS_MES_PERC, CAST(ROUND(b.VALOR * b.MULTA_PERC / 100, 2) AS DECIMAL(18,2)) AS MULTA_VALOR,
           CAST(ROUND(b.VALOR * b.JUROS_MES_PERC / 100 / 30, 2) AS DECIMAL(18,2)) AS JUROS_DIA_VALOR,
           b.ESPECIE, b.ACEITE, b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME,
           CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(b.BENEFICIARIO_CNPJ, 0) AS VARCHAR(20)) AS BENEFICIARIO_CNPJ, b.BENEFICIARIO_ENDERECO,
           b.PAGADOR_NOME, CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(b.PAGADOR_CPF_CNPJ, 0) AS VARCHAR(20)) AS PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO,
           b.PAGADOR_CEP, b.PAGADOR_CIDADE, b.PAGADOR_UF, b.CODIGO_BARRAS, b.LINHA_DIGITAVEL,
           CAST(STUFF(STUFF(STUFF(STUFF(STUFF(STUFF(STUFF(b.LINHA_DIGITAVEL, 34, 0, ' '), 33, 0, ' '), 27, 0, '.'), 22, 0, ' '), 16, 0, '.'), 11, 0, ' '), 6, 0, '.') AS VARCHAR(54)) AS LINHA_DIGITAVEL_TEXTO,
           b.PIX_COPIA_COLA,
           CAST(ISNULL((SELECT h.DT_CRIACAO AS data, h.SITUACAO_ANTES AS antes, h.SITUACAO_DEPOIS AS depois, h.MOTIVO AS motivo, h.USUARIO_CRIACAO AS usuario
                        FROM COBR.Boleto_Historico h WHERE h.ID_BOLETO = b.ID_BOLETO ORDER BY h.ID_BOLETO_HISTORICO FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS HISTORICO
    FROM COBR.Boleto b
    WHERE b.ID_BOLETO = @IdBoleto
      AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/Carga_COBR_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do COBR
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas da cobrança.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Convenio',     @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Nosso_Numero', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Boleto]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Boleto', @Criar = 1;
GO

PRINT N'Pacote b1b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
