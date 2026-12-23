/*******************************************************************************
  Pacote      : B4b - boleto Sicredi, retorno CNAB 240: gravar registro, recusa, baixa pelo banco e codigo PIX (COBR_Retorno_Processar, fn_COBR_Pix_Copia_Cola); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b4a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B4b_Homologacao_Retorno_Gravar.sql, B4a, B3a a B3c, B2c, B1b e B1c.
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
-- Arquivo: sql/objetos/COBR/COBR.Retorno.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Retorno]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Arquivo de retorno do CNAB 240 já confirmado (B4a; gravado a partir do B4b). Um por
                convênio, ambiente e NUMERO (a sequência que o Sicredi dá aos arquivos dele): é o que
                impede processar o mesmo arquivo duas vezes e mostra se falta algum no meio.
                VALOR_PAGO = soma do que o arquivo traz como pago, baixado aqui ou não.
                ARQUIVO = nome como a pessoa escolheu (só informa). O texto fica em
                COBR.Retorno_Arquivo e os títulos em COBR.Retorno_Item.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Retorno]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Retorno]
    (
        ID_RETORNO         BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONVENIO        INT            NOT NULL,
        HOMOLOGACAO        BIT            NOT NULL CONSTRAINT DF_Retorno_HOMOLOGACAO DEFAULT (0),
        NUMERO             INT            NOT NULL,
        ARQUIVO            NVARCHAR(260)  NOT NULL CONSTRAINT DF_Retorno_ARQUIVO     DEFAULT (N''),
        DT_GERACAO         DATETIME2(0)   NOT NULL,
        QTD_TITULOS        INT            NOT NULL CONSTRAINT DF_Retorno_QTD_TITULOS DEFAULT (0),
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Retorno_VALOR_PAGO  DEFAULT (0),
        HASH_SHA256        CHAR(64)       NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Retorno_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Retorno          PRIMARY KEY CLUSTERED (ID_RETORNO),
        CONSTRAINT UQ_Retorno_NUMERO   UNIQUE (ID_CONVENIO, HOMOLOGACAO, NUMERO),
        CONSTRAINT UQ_Retorno_HASH     UNIQUE (HASH_SHA256),
        CONSTRAINT FK_Retorno_Convenio FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT CK_Retorno_NUMERO   CHECK (NUMERO BETWEEN 1 AND 999999)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Retorno_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Retorno_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Cada título de um retorno confirmado (B4a; gravado a partir do B4b): os campos como vieram
                do banco (segmentos T, U e Y04) e o que o sistema decidiu (ACAO, CODIGO, MENSAGEM, AVISO;
                regra única em COBR.fn_COBR_Retorno_Titulos). ID_BOLETO vazio = boleto emitido fora
                do SisCMJ. LINHA = linha do segmento T no arquivo.
                SITUACAO: APLICADO (já valeu no SisCMJ), PENDENTE (falta baixar ou alguém resolver),
                INFORMATIVO (nada a fazer).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (23/12/2026) - B4b: SITUACAO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Retorno_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Retorno_Item]
    (
        ID_RETORNO_ITEM    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_RETORNO         BIGINT         NOT NULL,
        LINHA              INT            NOT NULL,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL,
        ID_BOLETO          BIGINT         NULL,
        ACAO               VARCHAR(15)    NOT NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        MENSAGEM           NVARCHAR(400)  NOT NULL,
        AVISO              NVARCHAR(400)  NOT NULL,
        MULTA              DECIMAL(18,2)  NOT NULL,
        JUROS              DECIMAL(18,2)  NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Retorno_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Retorno_Item         PRIMARY KEY CLUSTERED (ID_RETORNO_ITEM),
        CONSTRAINT UQ_Retorno_Item_LINHA   UNIQUE (ID_RETORNO, LINHA),
        CONSTRAINT FK_Retorno_Item_Retorno FOREIGN KEY (ID_RETORNO) REFERENCES [COBR].[Retorno] (ID_RETORNO),
        CONSTRAINT FK_Retorno_Item_Boleto  FOREIGN KEY (ID_BOLETO)  REFERENCES [COBR].[Boleto] (ID_BOLETO)
    );
    CREATE INDEX IX_Retorno_Item_BOLETO ON [COBR].[Retorno_Item] (ID_BOLETO, ACAO) WHERE ID_BOLETO IS NOT NULL;
END;
GO

IF COL_LENGTH(N'COBR.Retorno_Item', N'SITUACAO') IS NULL
    ALTER TABLE [COBR].[Retorno_Item] ADD SITUACAO VARCHAR(12) NOT NULL CONSTRAINT DF_Retorno_Item_SITUACAO DEFAULT ('PENDENTE')
        CONSTRAINT CK_Retorno_Item_SITUACAO CHECK (SITUACAO IN ('APLICADO', 'PENDENTE', 'INFORMATIVO'));
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[COBR].[Retorno_Item]') AND i.name = N'IX_Retorno_Item_PENDENTE')
    CREATE INDEX IX_Retorno_Item_PENDENTE ON [COBR].[Retorno_Item] (ACAO, ID_RETORNO) WHERE SITUACAO = 'PENDENTE';
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Pix_Copia_Cola.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Pix_Copia_Cola]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Monta o código PIX (copia e cola e QR Code) a partir do endereço que vem no retorno
                CNAB 240, segmento Y04 (B4b). Capítulo 12 do manual do Sicredi v2.9: campos fixos,
                recebedor "PIX" e cidade "Cidade" (quem vale é o que o aplicativo do cliente lê no
                endereço) e CRC-16 (CCITT, início FFFF) no fim.
                Endereço vazio ou fora do padrão devolve '': o boleto sai sem o QR Code, nunca com
                um código errado. O PDF confere o CRC de novo (BoletoPdf.PixInteiro).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Pix_Copia_Cola]
(
    @Url  VARCHAR(200)
)
RETURNS VARCHAR(500)
AS
BEGIN
    DECLARE @U VARCHAR(200) = LOWER(LTRIM(RTRIM(ISNULL(@Url, ''))));   -- o manual pede sempre minúsculas
    DECLARE @T VARCHAR(500), @Crc INT = 65535, @I INT = 1, @J INT;

    IF LEFT(@U, 8) = 'https://' SET @U = SUBSTRING(@U, 9, 200);
    IF LEN(@U) > 77 OR @U NOT LIKE '_%._%/_%' OR @U COLLATE Latin1_General_BIN2 LIKE '%[^a-z0-9./_-]%' RETURN '';

    SET @T = '000201' + '010212'
           + '26' + RIGHT('0' + CONVERT(VARCHAR(3), LEN(@U) + 22), 2) + '0014br.gov.bcb.pix' + '25' + RIGHT('0' + CONVERT(VARCHAR(3), LEN(@U)), 2) + @U
           + '52040000' + '5303986' + '5802BR' + '5903PIX' + '6006Cidade' + '62070503***' + '6304';

    WHILE @I <= LEN(@T)
    BEGIN
        SET @Crc = @Crc ^ (ASCII(SUBSTRING(@T, @I, 1)) * 256);
        SET @J = 0;
        WHILE @J < 8
        BEGIN
            SET @Crc = CASE WHEN @Crc & 32768 <> 0 THEN ((@Crc * 2) ^ 4129) & 65535 ELSE (@Crc * 2) & 65535 END;
            SET @J += 1;
        END;
        SET @I += 1;
    END;
    RETURN @T + CONVERT(CHAR(4), CONVERT(BINARY(2), @Crc), 2);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Prova_Envio.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Prova_Envio]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Regra única: este título do retorno prova que a remessa do boleto foi enviada ao banco? (B4b)
                Usada pela prévia (aviso) e pela gravação (marca a remessa GERADA como enviada).
                @MovimentoRemessa = 01 (entrada): qualquer resposta sobre o boleto prova, porque o
                banco só o conhece por ela. 02 (baixa): pedido recusado, ou baixado com o motivo 10
                (pedido da empresa, por arquivo); a baixa que o banco faz sozinho não prova nada.
                Título que não bate com o boleto (DADOS_NAO_BATEM) não prova.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Prova_Envio]
(
    @MovimentoRemessa  CHAR(2),
    @MovimentoRetorno  CHAR(2),
    @Motivos           VARCHAR(10),
    @Acao              VARCHAR(15),
    @Codigo            VARCHAR(40)
)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(CASE WHEN @Codigo = 'DADOS_NAO_BATEM' THEN 0
                     WHEN @MovimentoRemessa = '01' THEN 1
                     WHEN @Acao = 'RECUSA_PEDIDO' THEN 1
                     WHEN @MovimentoRetorno = '09' AND '10' IN (SUBSTRING(@Motivos, 1, 2), SUBSTRING(@Motivos, 3, 2), SUBSTRING(@Motivos, 5, 2), SUBSTRING(@Motivos, 7, 2), SUBSTRING(@Motivos, 9, 2)) THEN 1
                     ELSE 0 END AS BIT) AS PROVA
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Titulos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Regra única do que fazer com cada título do retorno (B4a), usada pela prévia e pela
                gravação. Não grava nada. Regras aprovadas pelo Celso em 23/12/2026.
                ACAO:
                  REGISTRAR      o banco aceitou o boleto
                  RECUSAR        o banco recusou o registro; a parcela fica livre
                  PAGAR          baixar a parcela, com MULTA e JUROS separados
                  BAIXAR         o banco baixou sem pagamento; a parcela continua em aberto
                  RECUSA_PEDIDO  o pedido de baixa não foi aceito e pode ir de novo
                  QRCODE         só o código PIX chegou
                  INFORMAR       nada a fazer
                  CONFERIR       não fecha: a pessoa resolve (CODIGO diz o quê)
                  DE_FORA        boleto que não saiu do SisCMJ
                Pago: data do crédito; valor pago = valor do boleto + acréscimo. Multa até o
                percentual do boleto; o resto é juros. Homologação nunca vira PAGAR.
                Parcela já recebida: JA_BAIXADA quando é o mesmo dinheiro (forma Boleto, ou mesma
                conta e valor com data próxima do crédito, parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA:
                o extrato pode ter chegado antes); senão PAGO_DUAS_VEZES.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (23/12/2026) - B4b: o ID do boleto é conferido em todas as ações que gravam; recusa junto com
                        registro ou baixa no mesmo arquivo vai para conferir; código PIX fora do
                        padrão avisa; registro de boleto com a baixa já pedida diz isso.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Titulos]
(
    @Conteudo     VARCHAR(MAX),
    @IdConvenio   INT,
    @Homologacao  BIT,
    @Hoje         DATE
)
RETURNS @T TABLE
(
        LINHA              INT            NOT NULL PRIMARY KEY,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL,
        ID_BOLETO          BIGINT         NULL,
        ACAO               VARCHAR(15)    NOT NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        MENSAGEM           NVARCHAR(400)  NOT NULL,
        AVISO              NVARCHAR(400)  NOT NULL,
        MULTA              DECIMAL(18,2)  NOT NULL,
        JUROS              DECIMAL(18,2)  NOT NULL
)
AS
BEGIN
    DECLARE @IdConta INT = (SELECT v.ID_CONTA FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio);
    DECLARE @Dias    INT = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);

    INSERT INTO @T (LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID,
                    ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS)
    SELECT t.LINHA, t.MOVIMENTO, t.MOTIVOS, t.NOSSO_NUMERO, t.SEU_NUMERO, t.USO_EMPRESA, t.DT_VENCIMENTO, t.VALOR, t.PAGADOR_CPF_CNPJ, t.PAGADOR_NOME, t.TARIFA, t.ACRESCIMO, t.DESCONTO, t.ABATIMENTO, t.IOF, t.VALOR_PAGO, t.VALOR_LIQUIDO, t.OUTRAS_DESPESAS, t.OUTROS_CREDITOS, t.DT_OCORRENCIA, t.DT_CREDITO, t.PIX_URL, t.PIX_TXID,
           b.ID_BOLETO,
           CASE WHEN m.CODIGO IS NULL THEN 'CONFERIR' WHEN b.ID_BOLETO IS NULL AND t.NOSSO_NUMERO NOT IN ('', REPLICATE('0', 20)) THEN 'DE_FORA' ELSE m.ACAO END,
           CASE WHEN m.CODIGO IS NULL THEN 'MOVIMENTO_NOVO' ELSE '' END,
           CASE WHEN m.CODIGO IS NULL THEN N'Movimento ' + t.MOVIMENTO + N' não está no manual do banco. Avise o suporte.'
                ELSE m.NOME + CASE WHEN x.TEXTO <> N'' THEN N': ' + x.TEXTO ELSE N'' END + N'.' END,
           N'', 0, 0
    FROM COBR.fn_COBR_Retorno_Ler(@Conteudo) t
    LEFT JOIN COBR.fn_COBR_Retorno_Movimentos() m ON m.CODIGO = t.MOVIMENTO
    OUTER APPLY COBR.fn_COBR_Retorno_Motivo(m.GRUPO, t.MOTIVOS) x
    LEFT JOIN COBR.Boleto b ON b.ID_CONVENIO = @IdConvenio AND b.NOSSO_NUMERO = t.NOSSO_NUMERO;

    -- o banco e o SisCMJ têm de falar do mesmo boleto
    UPDATE t SET t.ACAO = 'CONFERIR', t.CODIGO = 'DADOS_NAO_BATEM',
                 t.MENSAGEM = LEFT(t.MENSAGEM + N' O número do boleto, o vencimento ou o valor do arquivo é diferente do que está no SisCMJ.', 400)
    FROM @T t INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    WHERE (t.ACAO IN ('REGISTRAR', 'PAGAR') AND (t.VALOR <> b.VALOR OR ISNULL(t.DT_VENCIMENTO, '19000101') <> b.DT_VENCIMENTO))
       OR (t.ACAO IN ('REGISTRAR', 'PAGAR', 'RECUSAR', 'BAIXAR', 'RECUSA_PEDIDO', 'QRCODE')
           AND t.USO_EMPRESA <> '' AND ISNULL(TRY_CONVERT(BIGINT, t.USO_EMPRESA), -1) <> b.ID_BOLETO);

    ---------------------------------------------------------------------
    -- Registro, recusa, baixa pelo banco e pedido recusado
    ---------------------------------------------------------------------
    UPDATE t SET t.ACAO = r.ACAO, t.CODIGO = r.CODIGO, t.MENSAGEM = LEFT(t.MENSAGEM + r.TEXTO, 400), t.AVISO = r.AVISO
    FROM @T t
    INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto_Historico h WHERE h.ID_BOLETO = b.ID_BOLETO AND h.SITUACAO_DEPOIS = 'REGISTRADO')
                                  OR EXISTS (SELECT 1 FROM @T o WHERE o.ID_BOLETO = b.ID_BOLETO AND o.MOVIMENTO IN ('02', '09')) THEN 1 ELSE 0 END AS JA_FOI,
                        CASE WHEN t.PIX_URL = '' THEN '' ELSE COBR.fn_COBR_Pix_Copia_Cola(t.PIX_URL) END AS PIX,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.Remessa_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.MOVIMENTO = '02' AND i.ATIVO = 1) THEN 1 ELSE 0 END AS TEM_PEDIDO,
                        CASE WHEN '63' IN (SUBSTRING(t.MOTIVOS, 1, 2), SUBSTRING(t.MOTIVOS, 3, 2), SUBSTRING(t.MOTIVOS, 5, 2), SUBSTRING(t.MOTIVOS, 7, 2), SUBSTRING(t.MOTIVOS, 9, 2)) THEN 1 ELSE 0 END AS REPETIDO) h
    CROSS APPLY
    (
        SELECT TOP (1) q.ACAO, q.CODIGO, q.TEXTO, q.AVISO
        FROM (VALUES
            (1, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO IN ('EMITIDO', 'ENVIADO') THEN 1 ELSE 0 END, 'REGISTRAR', '', N'',
                CASE WHEN b.SITUACAO = 'EMITIDO' THEN N'No SisCMJ ele ainda não constava como enviado. ' ELSE N'' END
                + CASE WHEN b.HIBRIDO = 1 AND t.PIX_URL = '' THEN N'Veio sem o QR Code PIX.'
                       WHEN t.PIX_URL <> '' AND h.PIX = '' THEN N'O código PIX veio fora do padrão: o boleto sai sem o QR Code.' ELSE N'' END),
            (2, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO IN ('CANCELADO', 'RECUSADO') THEN 1 ELSE 0 END, 'CONFERIR', 'ATIVO_NO_BANCO',
                N' No SisCMJ ele está encerrado: peça a baixa pelo Sicredi Internet, para o cliente não pagar.', N''),
            (2.5, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO = 'BAIXA_PEDIDA' THEN 1 ELSE 0 END, 'INFORMAR', 'BAIXA_PEDIDA', N' A baixa já foi pedida: falta o banco confirmar.', N''),
            (3, CASE WHEN t.ACAO = 'REGISTRAR' THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO', N' O SisCMJ já sabia.', N''),
            (4, CASE WHEN t.ACAO = 'RECUSAR' AND b.SITUACAO = 'RECUSADO' THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO', N' O SisCMJ já sabia.', N''),
            (5, CASE WHEN t.ACAO = 'RECUSAR' AND (h.JA_FOI = 1 OR h.REPETIDO = 1 OR b.SITUACAO NOT IN ('EMITIDO', 'ENVIADO', 'BAIXA_PEDIDA')) THEN 1 ELSE 0 END, 'CONFERIR', 'RECUSA_DUVIDOSA',
                N' O boleto pode estar valendo no banco: confira no Sicredi Internet antes de emitir outro.', N''),
            (6, CASE WHEN t.ACAO = 'RECUSAR' THEN 1 ELSE 0 END, 'RECUSAR', '', N' A parcela fica livre para outro boleto.', N''),
            (7, CASE WHEN t.ACAO = 'BAIXAR' AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') THEN 1 ELSE 0 END, 'BAIXAR', '', N'',
                CASE WHEN b.SITUACAO <> 'BAIXA_PEDIDA' THEN N'A baixa não foi pedida pelo SisCMJ. A parcela continua em aberto.' ELSE N'' END),
            (8, CASE WHEN t.ACAO = 'BAIXAR' THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO', N' O SisCMJ já sabia.', N''),
            (9, CASE WHEN t.ACAO = 'RECUSA_PEDIDO' AND b.SITUACAO = 'BAIXA_PEDIDA' AND h.TEM_PEDIDO = 1 THEN 1 ELSE 0 END, 'RECUSA_PEDIDO', '', N' O pedido pode ir de novo na próxima remessa.', N''),
            (10, CASE WHEN t.ACAO = 'RECUSA_PEDIDO' THEN 1 ELSE 0 END, 'CONFERIR', 'PEDIDO_DESCONHECIDO', N' Não há pedido do SisCMJ para este boleto.', N''),
            (11, CASE WHEN t.ACAO = 'QRCODE' AND h.PIX = '' THEN 1 ELSE 0 END, 'INFORMAR', 'SEM_CODIGO_PIX', CASE WHEN t.PIX_URL = '' THEN N' O código não veio no arquivo.' ELSE N' O código veio fora do padrão.' END, N''),
            (12, CASE WHEN t.ACAO = 'QRCODE' THEN 1 ELSE 0 END, 'QRCODE', '', N'', N'')
        ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
        WHERE q.VALE = 1 ORDER BY q.ORDEM
    ) r;

    ---------------------------------------------------------------------
    -- Pagamento
    ---------------------------------------------------------------------
    UPDATE t SET t.MULTA = m.MULTA, t.JUROS = t.ACRESCIMO - m.MULTA
    FROM @T t
    INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    CROSS APPLY (SELECT CAST(ROUND(b.VALOR * b.MULTA_PERC / 100.0, 2) AS DECIMAL(18,2)) AS CHEIA) c
    CROSS APPLY (SELECT CASE WHEN t.ACRESCIMO < c.CHEIA THEN t.ACRESCIMO ELSE c.CHEIA END AS MULTA) m
    WHERE t.ACAO = 'PAGAR';

    WITH P AS
    (
        SELECT t.*, ROW_NUMBER() OVER (PARTITION BY t.ID_BOLETO ORDER BY t.LINHA) AS VEZ
        FROM @T t WHERE t.ACAO = 'PAGAR' AND t.ID_BOLETO IS NOT NULL
    )
    UPDATE t SET t.ACAO = r.ACAO, t.CODIGO = r.CODIGO, t.MENSAGEM = LEFT(t.MENSAGEM + r.TEXTO, 400), t.AVISO = LEFT(r.AVISO, 400)
    FROM P t
    INNER JOIN COBR.Boleto b     ON b.ID_BOLETO = t.ID_BOLETO
    LEFT JOIN FIN.Parcela p      ON p.ID_PARCELA = b.ID_PARCELA
    LEFT JOIN FIN.Lancamento l   ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
    OUTER APPLY
    (
        -- o recebimento que já existe na parcela: primeiro o que parece ser este mesmo dinheiro
        SELECT TOP (1) x.DT_PAGAMENTO, x.VALOR_LIQUIDO, x.FORMA, i.IGUAL
        FROM FIN.fn_FIN_Parcela_Baixa_Viva(b.ID_PARCELA) v
        INNER JOIN FIN.Baixa x ON x.ID_BAIXA = v.ID_BAIXA
        CROSS APPLY (SELECT CASE WHEN x.ID_CONTA = @IdConta AND x.VALOR_LIQUIDO = t.VALOR_PAGO AND ABS(DATEDIFF(DAY, x.DT_PAGAMENTO, t.DT_CREDITO)) <= @Dias THEN 1 ELSE 0 END AS IGUAL) i
        ORDER BY i.IGUAL DESC, CASE x.FORMA WHEN 'BOLETO' THEN 0 ELSE 1 END, x.ID_BAIXA DESC
    ) f
    CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.ACAO = 'PAGAR') THEN 1 ELSE 0 END AS JA_VEIO,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto o WHERE o.ID_PARCELA = b.ID_PARCELA AND o.ID_BOLETO <> b.ID_BOLETO
                                                                       AND o.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')) THEN 1 ELSE 0 END AS OUTRO_ATIVO) h
    CROSS APPLY
    (
        SELECT TOP (1) q.ACAO, q.CODIGO, q.TEXTO, q.AVISO
        FROM (VALUES
            (1, CASE WHEN @Homologacao = 1 OR b.HOMOLOGACAO = 1 THEN 1 ELSE 0 END, 'INFORMAR', 'HOMOLOGACAO', N' É boleto de homologação: não gera baixa.', N''),
            (2, CASE WHEN t.DESCONTO <> 0 OR t.ABATIMENTO <> 0 OR t.IOF <> 0 OR t.OUTRAS_DESPESAS <> 0 OR t.OUTROS_CREDITOS <> 0
                          OR t.VALOR_PAGO <> t.VALOR + t.ACRESCIMO OR t.VALOR_LIQUIDO <> t.VALOR_PAGO THEN 1 ELSE 0 END, 'CONFERIR', 'VALOR_NAO_FECHA',
                N' O valor pago não fecha com o valor do boleto mais juros e multa.', N''),
            (3, CASE WHEN t.DT_CREDITO IS NULL OR t.DT_OCORRENCIA IS NULL THEN 1 ELSE 0 END, 'CONFERIR', 'SEM_DATA', N' O banco não informou a data do pagamento ou do crédito.', N''),
            (4, CASE WHEN t.ACRESCIMO > 0 AND t.DT_OCORRENCIA <= b.DT_VENCIMENTO THEN 1 ELSE 0 END, 'CONFERIR', 'ACRESCIMO_SEM_ATRASO', N' O banco cobrou juros ou multa de boleto pago em dia.', N''),
            (5, CASE WHEN t.VEZ > 1 OR h.JA_VEIO = 1 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' O banco já tinha informado um pagamento deste boleto: o cliente pode ter pago duas vezes.', N''),
            (6, CASE WHEN p.ID_PARCELA IS NULL OR p.SITUACAO = 'CANCELADA' OR l.SITUACAO <> 'ATIVO' OR l.ATIVO = 0 OR l.DT_EXCLUSAO IS NOT NULL THEN 1 ELSE 0 END, 'CONFERIR', 'PARCELA_INVALIDA',
                N' A parcela deste boleto não existe mais ou está cancelada.', N''),
            (7, CASE WHEN p.SALDO <= 0 AND f.DT_PAGAMENTO IS NOT NULL AND (f.IGUAL = 1 OR f.FORMA = 'BOLETO') THEN 1 ELSE 0 END, 'INFORMAR', 'JA_BAIXADA',
                N' A parcela já está baixada em ' + CONVERT(NVARCHAR(10), f.DT_PAGAMENTO, 103) + N': não baixa de novo.',
                CASE WHEN f.IGUAL = 0 THEN N'A baixa que existe tem conta, data ou valor diferente (R$ ' + FORMAT(f.VALOR_LIQUIDO, 'N2', 'pt-BR') + N'): confira.' ELSE N'' END),
            (8, CASE WHEN p.SALDO <= 0 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' A parcela já tinha sido recebida de outra forma: o cliente pode ter pago duas vezes.', N''),
            (9, CASE WHEN p.SALDO <> b.VALOR THEN 1 ELSE 0 END, 'CONFERIR', 'SALDO_DIFERENTE', N' O saldo da parcela (R$ ' + FORMAT(ISNULL(p.SALDO, 0), 'N2', 'pt-BR') + N') é diferente do valor do boleto.', N''),
            (10, 1, 'PAGAR', '', N'',
                CASE WHEN t.DT_CREDITO > @Hoje THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), t.DT_CREDITO, 103) + N'. ' ELSE N'' END
                + CASE WHEN t.ACRESCIMO = 0 AND DATEDIFF(DAY, b.DT_VENCIMENTO, t.DT_OCORRENCIA) > 5 AND b.MULTA_PERC + b.JUROS_MES_PERC > 0 THEN N'Pago com atraso e o banco não cobrou juros nem multa. ' ELSE N'' END
                + CASE WHEN b.SITUACAO IN ('RECUSADO', 'BAIXADO', 'CANCELADO') THEN N'No SisCMJ este boleto já estava encerrado. ' ELSE N'' END
                + CASE WHEN h.OUTRO_ATIVO = 1 THEN N'A parcela tem outro boleto valendo: ele precisa ser baixado no banco.' ELSE N'' END)
        ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
        WHERE q.VALE = 1 ORDER BY q.ORDEM
    ) r;

    -- só separa juros e multa do que vai ser baixado
    UPDATE t SET t.MULTA = 0, t.JUROS = 0 FROM @T t WHERE t.ACAO <> 'PAGAR' AND (t.MULTA <> 0 OR t.JUROS <> 0);
    UPDATE t SET t.MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. ' + t.MENSAGEM, 400) FROM @T t WHERE t.ACAO = 'DE_FORA';

    RETURN;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Previa_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Previa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Prévia do retorno do banco (B4a): lê o texto do arquivo e mostra o que vai acontecer com
                cada boleto. Não grava nada. Regras: fn_COBR_Retorno_Abrir (arquivo) e
                fn_COBR_Retorno_Titulos (boletos), as mesmas da gravação.
                Permissão: IMPORTAR em COBR_BOLETO.
                Devolve os dados gerais repetidos em cada linha (sempre ao menos 1 linha) e um
                título por linha: primeiro o que a pessoa precisa conferir. HASH_SHA256 volta na
                gravação, para confirmar que é o mesmo arquivo da prévia.
                VALOR_TARIFAS só informa: a tarifa entra pelo extrato.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (23/12/2026) - B4b: a remessa respondida sai da fn_COBR_Retorno_Prova_Envio.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Previa_Listar]
    @IdUsuario  INT,
    @Conteudo   VARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_Previa_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Conferir o arquivo';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Aviso      NVARCHAR(400) = N'';
    DECLARE @Remessas   NVARCHAR(400);
    DECLARE @Empresa    NVARCHAR(150) = N'';
    DECLARE @Hash       CHAR(64)      = '';
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Geracao    DATETIME2(0);
    DECLARE @IdConvenio INT;
    DECLARE @Sucesso    BIT = 0, @Homologa BIT = 0;
    DECLARE @Numero     INT = 0, @Qtd INT = 0, @Pagos INT = 0, @Registros INT = 0, @Recusas INT = 0, @Baixados INT = 0, @Conferir INT = 0, @DeFora INT = 0;
    DECLARE @Valor      DECIMAL(18,2) = 0, @Tarifas DECIMAL(18,2) = 0;

    DROP TABLE IF EXISTS #T;
    CREATE TABLE #T
    (
        LINHA              INT            NOT NULL,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL,
        ID_BOLETO          BIGINT         NULL,
        ACAO               VARCHAR(15)    NOT NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        MENSAGEM           NVARCHAR(400)  NOT NULL,
        AVISO              NVARCHAR(400)  NOT NULL,
        MULTA              DECIMAL(18,2)  NOT NULL,
        JUROS              DECIMAL(18,2)  NOT NULL
    );

    BEGIN TRY
        SELECT @Msg = a.MENSAGEM, @Aviso = a.AVISO, @IdConvenio = a.ID_CONVENIO, @Homologa = a.HOMOLOGACAO, @Numero = a.NUMERO, @Geracao = a.DT_GERACAO, @Hash = a.HASH_SHA256
        FROM COBR.fn_COBR_Retorno_Abrir(@IdUsuario, @Conteudo) a;
        SELECT @Empresa = e.RAZAO_SOCIAL
        FROM COBR.Convenio v INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE v.ID_CONVENIO = @IdConvenio;

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Montar a prévia';
            INSERT INTO #T SELECT t.* FROM COBR.fn_COBR_Retorno_Titulos(@Conteudo, @IdConvenio, @Homologa, @Hoje) t;

            SELECT @Qtd       = COUNT(*),
                   @Pagos     = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN 1 ELSE 0 END), 0),
                   @Valor     = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN t.VALOR_PAGO ELSE 0 END), 0),
                   @Registros = ISNULL(SUM(CASE WHEN t.ACAO = 'REGISTRAR' THEN 1 ELSE 0 END), 0),
                   @Recusas   = ISNULL(SUM(CASE WHEN t.ACAO IN ('RECUSAR', 'RECUSA_PEDIDO') THEN 1 ELSE 0 END), 0),
                   @Baixados  = ISNULL(SUM(CASE WHEN t.ACAO = 'BAIXAR' THEN 1 ELSE 0 END), 0),
                   @Conferir  = ISNULL(SUM(CASE WHEN t.ACAO = 'CONFERIR' THEN 1 ELSE 0 END), 0),
                   @DeFora    = ISNULL(SUM(CASE WHEN t.ACAO = 'DE_FORA' THEN 1 ELSE 0 END), 0),
                   @Tarifas   = ISNULL(SUM(CASE WHEN t.MOVIMENTO = '28' THEN t.TARIFA ELSE 0 END), 0)
            FROM #T t;

            -- resposta de boleto de remessa ainda não marcada: ela foi enviada, e a gravação marca sozinha
            SELECT @Remessas = STRING_AGG(N'nº ' + CONVERT(NVARCHAR(10), r.NUMERO), N', ') WITHIN GROUP (ORDER BY r.NUMERO)
            FROM COBR.Remessa r
            WHERE r.ID_CONVENIO = @IdConvenio AND r.SITUACAO = 'GERADA'
              AND EXISTS (SELECT 1 FROM COBR.Remessa_Item i INNER JOIN #T t ON t.ID_BOLETO = i.ID_BOLETO
                                 CROSS APPLY COBR.fn_COBR_Retorno_Prova_Envio(i.MOVIMENTO, t.MOVIMENTO, t.MOTIVOS, t.ACAO, t.CODIGO) e WHERE i.ID_REMESSA = r.ID_REMESSA AND i.ATIVO = 1 AND e.PROVA = 1);
            IF @Remessas IS NOT NULL
                SET @Aviso = LEFT(@Aviso + CASE WHEN @Aviso <> N'' THEN N' ' ELSE N'' END + N'O banco já respondeu a remessa ' + @Remessas + N': ela será marcada como enviada.', 400);

            SET @Sucesso = 1;
            SET @Msg = CASE WHEN @Qtd = 0 THEN N'O banco não informou nenhum boleto neste arquivo.'
                            ELSE N'Retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N': '
                               + CONVERT(NVARCHAR(10), @Pagos) + CASE @Pagos WHEN 1 THEN N' pagamento' ELSE N' pagamentos' END + N' (R$ ' + FORMAT(@Valor, 'N2', 'pt-BR') + N'), '
                               + CONVERT(NVARCHAR(10), @Registros) + CASE @Registros WHEN 1 THEN N' registrado' ELSE N' registrados' END
                               + CASE WHEN @Recusas > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Recusas) + CASE @Recusas WHEN 1 THEN N' recusado' ELSE N' recusados' END ELSE N'' END
                               + CASE WHEN @Baixados > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Baixados) + CASE @Baixados WHEN 1 THEN N' baixado' ELSE N' baixados' END ELSE N'' END
                               + CASE WHEN @DeFora > 0 THEN N', ' + CONVERT(NVARCHAR(10), @DeFora) + N' de fora do SisCMJ' ELSE N'' END
                               + CASE WHEN @Conferir > 0 THEN N'. Para conferir: ' + CONVERT(NVARCHAR(10), @Conferir) ELSE N'' END + N'.' END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND XACT_STATE() = -1 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Aviso = N'', @Qtd = 0, @Pagos = 0, @Valor = 0, @Registros = 0, @Recusas = 0, @Baixados = 0, @Conferir = 0, @DeFora = 0, @Tarifas = 0,
               @Msg = N'Não foi possível ler o retorno do banco. O erro foi registrado para análise.';
        IF OBJECT_ID(N'tempdb..#T') IS NOT NULL DELETE FROM #T;
    END CATCH;

    SELECT CAST(@Sucesso AS BIT) AS SUCESSO_GERAL, CAST(@Msg AS NVARCHAR(400)) AS MENSAGEM_GERAL, CAST(@Aviso AS NVARCHAR(400)) AS AVISO_GERAL, @IdConvenio AS ID_CONVENIO, CAST(@Empresa AS NVARCHAR(150)) AS EMPRESA, @Homologa AS HOMOLOGACAO,
           @Numero AS NUMERO, @Geracao AS DT_GERACAO, @Qtd AS QTD_TITULOS, @Pagos AS QTD_PAGOS, @Valor AS VALOR_PAGOS, @Registros AS QTD_REGISTRADOS, @Recusas AS QTD_RECUSADOS,
           @Baixados AS QTD_BAIXADOS, @Conferir AS QTD_CONFERIR, @DeFora AS QTD_DE_FORA, @Tarifas AS VALOR_TARIFAS, @Hash AS HASH_SHA256,
           t.LINHA, CAST(ISNULL(t.ACAO, '') AS VARCHAR(15)) AS ACAO, CAST(ISNULL(t.CODIGO, '') AS VARCHAR(40)) AS CODIGO, CAST(ISNULL(t.MENSAGEM, N'') AS NVARCHAR(400)) AS MENSAGEM,
           CAST(ISNULL(t.AVISO, N'') AS NVARCHAR(400)) AS AVISO, CAST(ISNULL(t.MOVIMENTO, '') AS CHAR(2)) AS MOVIMENTO, t.ID_BOLETO, b.ID_LANCAMENTO, b.ID_PARCELA,
           CAST(COALESCE(b.NOSSO_NUMERO_TEXTO, t.NOSSO_NUMERO, '') AS VARCHAR(20)) AS NOSSO_NUMERO, CAST(COALESCE(b.PAGADOR_NOME, t.PAGADOR_NOME, N'') AS NVARCHAR(150)) AS CLIENTE,
           CAST(ISNULL(t.PAGADOR_CPF_CNPJ, '') AS VARCHAR(14)) AS CPF_CNPJ, b.PARCELA, b.QTD_PARCELAS, t.DT_VENCIMENTO, t.VALOR, t.MULTA, t.JUROS, t.VALOR_PAGO, t.DT_OCORRENCIA, t.DT_CREDITO, t.TARIFA
    FROM (SELECT 1 AS UMA) u
    LEFT JOIN #T t          ON 1 = 1
    LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    ORDER BY CASE t.ACAO WHEN 'CONFERIR' THEN 1 WHEN 'DE_FORA' THEN 2 WHEN 'RECUSAR' THEN 3 WHEN 'RECUSA_PEDIDO' THEN 4 WHEN 'PAGAR' THEN 5 WHEN 'BAIXAR' THEN 6 WHEN 'REGISTRAR' THEN 7 WHEN 'QRCODE' THEN 8 ELSE 9 END, t.LINHA;
    DROP TABLE IF EXISTS #T;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Grava o retorno do banco que a pessoa viu na prévia (B4b; regras aprovadas pelo Celso em
                23/12/2026). Tudo ou nada. Usa as mesmas regras da prévia, conferidas de novo com o
                convênio, as parcelas e os boletos travados:
                - REGISTRAR      boleto vira REGISTRADO e guarda o código PIX;
                - RECUSAR        boleto vira RECUSADO e a parcela fica livre;
                - BAIXAR         boleto vira BAIXADO e a parcela continua em aberto;
                - RECUSA_PEDIDO  o pedido de baixa volta para a próxima remessa;
                - QRCODE         guarda o código PIX;
                - remessa GERADA que o banco já respondeu é marcada como enviada.
                PAGAR, CONFERIR e pagamento de boleto de fora ficam gravados como PENDENTE em
                COBR.Retorno_Item, sem mexer no financeiro (a baixa é do B4c).
                Arquivo sem nenhum título também é gravado, para não faltar na sequência.
                @Hash = HASH_SHA256 da prévia: garante que é o mesmo arquivo. @Arquivo = nome do
                arquivo, só informa.
                Permissão: IMPORTAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, AVISO, ID, NUMERO, QTD_TITULOS, QTD_REGISTRADOS,
                QTD_RECUSADOS, QTD_BAIXADOS, QTD_PIX, QTD_PAGOS, VALOR_PAGOS, QTD_CONFERIR, QTD_DE_FORA.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Processar]
    @IdUsuario  INT,
    @Conteudo   VARCHAR(MAX),
    @Hash       CHAR(64),
    @Arquivo    NVARCHAR(260) = N''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[COBR].[COBR_Retorno_Processar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Conferir o arquivo';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Aviso       NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora       DATETIME2(0)  = SYSDATETIME();
    DECLARE @Hoje        DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Geracao     DATETIME2(0);
    DECLARE @HashArquivo CHAR(64);
    DECLARE @Prefixo     NVARCHAR(40);
    DECLARE @Remessas    NVARCHAR(400);
    DECLARE @IdConvenio  INT;
    DECLARE @Trava       INT;
    DECLARE @Homologa    BIT = 0;
    DECLARE @IdRetorno   BIGINT;
    DECLARE @Numero      INT = 0, @Linhas INT = 0, @Esperado INT;
    DECLARE @Titulos     INT = 0, @Registros INT = 0, @Recusados INT = 0, @Baixados INT = 0, @Pix INT = 0, @Pagos INT = 0, @Conferir INT = 0, @DeFora INT = 0;
    DECLARE @ValorPagos  DECIMAL(18,2) = 0;
    DECLARE @R TABLE (ID_REMESSA BIGINT NOT NULL PRIMARY KEY, NUMERO INT NOT NULL);
    DECLARE @Q TABLE (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, PIX VARCHAR(500) NOT NULL);

    BEGIN TRY
        DROP TABLE IF EXISTS #T;
        SELECT @Recusa = a.MENSAGEM, @IdConvenio = a.ID_CONVENIO, @HashArquivo = a.HASH_SHA256 FROM COBR.fn_COBR_Retorno_Abrir(@IdUsuario, @Conteudo) a;
        IF @Recusa = N'' AND ISNULL(@Hash, '') <> @HashArquivo
            SET @Recusa = N'O arquivo não é o mesmo da prévia: confira de novo antes de gravar.';

        BEGIN TRANSACTION;
        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Travar';
            -- mesma ordem da emissão e da baixa: parcela, convênio, boleto
            SELECT @Trava = COUNT(*)
            FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK)
            WHERE p.ID_PARCELA IN (SELECT b.ID_PARCELA FROM COBR.Boleto b INNER JOIN COBR.fn_COBR_Retorno_Ler(@Conteudo) t ON t.NOSSO_NUMERO = b.NOSSO_NUMERO WHERE b.ID_CONVENIO = @IdConvenio);
            SELECT @Trava = v.ID_CONVENIO FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;
            SELECT @Trava = COUNT(*)
            FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK)
            WHERE b.ID_CONVENIO = @IdConvenio AND b.NOSSO_NUMERO IN (SELECT t.NOSSO_NUMERO FROM COBR.fn_COBR_Retorno_Ler(@Conteudo) t);

            -- de novo, agora sem ninguém no meio: outra pessoa pode ter gravado o mesmo arquivo
            SET @EtapaAtual = 'Aplicar as regras';
            SELECT @Recusa = a.MENSAGEM, @Aviso = a.AVISO, @IdConvenio = a.ID_CONVENIO, @Homologa = a.HOMOLOGACAO, @Numero = a.NUMERO, @Geracao = a.DT_GERACAO, @Linhas = a.QTD_LINHAS
            FROM COBR.fn_COBR_Retorno_Abrir(@IdUsuario, @Conteudo) a;
        END;

        IF @Recusa = N''
        BEGIN
            SELECT t.* INTO #T FROM COBR.fn_COBR_Retorno_Titulos(@Conteudo, @IdConvenio, @Homologa, @Hoje) t;
            SET @Prefixo = N'Retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N': ';

            SELECT @Titulos    = COUNT(*),
                   @Registros  = COUNT(DISTINCT CASE WHEN t.ACAO = 'REGISTRAR' THEN t.ID_BOLETO END),
                   @Recusados  = COUNT(DISTINCT CASE WHEN t.ACAO = 'RECUSAR' THEN t.ID_BOLETO END),
                   @Baixados   = COUNT(DISTINCT CASE WHEN t.ACAO = 'BAIXAR' THEN t.ID_BOLETO END),
                   @Pagos      = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN 1 ELSE 0 END), 0),
                   @ValorPagos = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN t.VALOR_PAGO ELSE 0 END), 0),
                   @Conferir   = ISNULL(SUM(CASE WHEN t.ACAO = 'CONFERIR' THEN 1 ELSE 0 END), 0),
                   @DeFora     = ISNULL(SUM(CASE WHEN t.ACAO = 'DE_FORA' THEN 1 ELSE 0 END), 0)
            FROM #T t;

            SET @EtapaAtual = 'Guardar o arquivo';
            INSERT INTO COBR.Retorno (ID_CONVENIO, HOMOLOGACAO, NUMERO, ARQUIVO, DT_GERACAO, QTD_TITULOS, VALOR_PAGO, HASH_SHA256, DT_CRIACAO, USUARIO_CRIACAO)
            SELECT @IdConvenio, @Homologa, @Numero, LEFT(LTRIM(RTRIM(ISNULL(@Arquivo, N''))), 260), @Geracao, @Titulos, ISNULL((SELECT SUM(t.VALOR_PAGO) FROM #T t), 0), @HashArquivo, @Agora, @Usuario;
            SET @IdRetorno = CONVERT(BIGINT, SCOPE_IDENTITY());

            INSERT INTO COBR.Retorno_Arquivo (ID_RETORNO, CONTEUDO, QTD_LINHAS, DT_CRIACAO, USUARIO_CRIACAO) VALUES (@IdRetorno, @Conteudo, @Linhas, @Agora, @Usuario);

            INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO,
                                           VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID, ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, SITUACAO, DT_CRIACAO, USUARIO_CRIACAO)
            SELECT @IdRetorno, t.LINHA, t.MOVIMENTO, t.MOTIVOS, t.NOSSO_NUMERO, t.SEU_NUMERO, t.USO_EMPRESA, t.DT_VENCIMENTO, t.VALOR, t.PAGADOR_CPF_CNPJ, t.PAGADOR_NOME, t.TARIFA, t.ACRESCIMO, t.DESCONTO, t.ABATIMENTO, t.IOF, t.VALOR_PAGO,
                   t.VALOR_LIQUIDO, t.OUTRAS_DESPESAS, t.OUTROS_CREDITOS, t.DT_OCORRENCIA, t.DT_CREDITO, t.PIX_URL, t.PIX_TXID, t.ID_BOLETO, t.ACAO, t.CODIGO, t.MENSAGEM, t.AVISO, t.MULTA, t.JUROS,
                   CASE WHEN t.ACAO IN ('REGISTRAR', 'RECUSAR', 'BAIXAR', 'RECUSA_PEDIDO', 'QRCODE') THEN 'APLICADO'
                        WHEN t.ACAO IN ('PAGAR', 'CONFERIR') OR (t.ACAO = 'DE_FORA' AND t.VALOR_PAGO > 0) THEN 'PENDENTE' ELSE 'INFORMATIVO' END, @Agora, @Usuario
            FROM #T t ORDER BY t.LINHA;

            -- a remessa vem antes: recusar tira o item dela
            SET @EtapaAtual = 'Remessas respondidas';
            INSERT INTO @R (ID_REMESSA, NUMERO)
            SELECT r.ID_REMESSA, r.NUMERO FROM COBR.Remessa r
            WHERE r.ID_CONVENIO = @IdConvenio AND r.SITUACAO = 'GERADA'
              AND EXISTS (SELECT 1 FROM COBR.Remessa_Item i INNER JOIN #T t ON t.ID_BOLETO = i.ID_BOLETO
                                 CROSS APPLY COBR.fn_COBR_Retorno_Prova_Envio(i.MOVIMENTO, t.MOVIMENTO, t.MOTIVOS, t.ACAO, t.CODIGO) e WHERE i.ID_REMESSA = r.ID_REMESSA AND i.ATIVO = 1 AND e.PROVA = 1);
            UPDATE r SET r.SITUACAO = 'ENVIADA', r.MOTIVO_SITUACAO = N'O banco respondeu no retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N'.', r.DT_ENVIO = @Agora, r.USUARIO_ENVIO = @Usuario,
                         r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa r INNER JOIN @R x ON x.ID_REMESSA = r.ID_REMESSA;
            SELECT @Remessas = STRING_AGG(N'nº ' + CONVERT(NVARCHAR(10), x.NUMERO), N', ') WITHIN GROUP (ORDER BY x.NUMERO) FROM @R x;
            IF @Remessas IS NOT NULL
                SET @Aviso = LEFT(@Aviso + CASE WHEN @Aviso <> N'' THEN N' ' ELSE N'' END + N'O banco já respondeu a remessa ' + @Remessas + N': ela foi marcada como enviada.', 400);

            SET @EtapaAtual = 'Registrados';
            UPDATE b SET b.SITUACAO = 'REGISTRADO', b.MOTIVO_SITUACAO = LEFT(@Prefixo + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b CROSS APPLY (SELECT TOP (1) t.MENSAGEM FROM #T t WHERE t.ID_BOLETO = b.ID_BOLETO AND t.ACAO = 'REGISTRAR' ORDER BY t.LINHA) x
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO IN ('EMITIDO', 'ENVIADO');
            IF @@ROWCOUNT <> @Registros THROW 50001, N'Quantidade de boletos registrados diferente da conferida.', 1;

            SET @EtapaAtual = 'Código PIX';
            INSERT INTO @Q (ID_BOLETO, PIX)
            SELECT q.ID_BOLETO, q.PIX
            FROM (SELECT t.ID_BOLETO, p.PIX, ROW_NUMBER() OVER (PARTITION BY t.ID_BOLETO ORDER BY t.LINHA DESC) AS VEZ
                  FROM #T t CROSS APPLY (SELECT COBR.fn_COBR_Pix_Copia_Cola(t.PIX_URL) AS PIX) p
                  WHERE t.ID_BOLETO IS NOT NULL AND t.ACAO IN ('REGISTRAR', 'QRCODE') AND p.PIX <> '') q
            WHERE q.VEZ = 1;
            SET @Pix = @@ROWCOUNT;
            UPDATE b SET b.PIX_COPIA_COLA = q.PIX, b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b INNER JOIN @Q q ON q.ID_BOLETO = b.ID_BOLETO WHERE b.PIX_COPIA_COLA <> q.PIX;

            SET @EtapaAtual = 'Recusados';
            UPDATE b SET b.SITUACAO = 'RECUSADO', b.MOTIVO_SITUACAO = LEFT(@Prefixo + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b CROSS APPLY (SELECT TOP (1) t.MENSAGEM FROM #T t WHERE t.ID_BOLETO = b.ID_BOLETO AND t.ACAO = 'RECUSAR' ORDER BY t.LINHA) x
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'BAIXA_PEDIDA');
            IF @@ROWCOUNT <> @Recusados THROW 50001, N'Quantidade de boletos recusados diferente da conferida.', 1;

            SET @EtapaAtual = 'Baixados pelo banco';
            UPDATE b SET b.SITUACAO = 'BAIXADO', b.MOTIVO_SITUACAO = LEFT(@Prefixo + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b CROSS APPLY (SELECT TOP (1) t.MENSAGEM FROM #T t WHERE t.ID_BOLETO = b.ID_BOLETO AND t.ACAO = 'BAIXAR' ORDER BY t.LINHA) x
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA');
            IF @@ROWCOUNT <> @Baixados THROW 50001, N'Quantidade de boletos baixados diferente da conferida.', 1;

            -- o que o banco recusou deixa de valer na remessa: pedido de baixa pode ir de novo
            SET @EtapaAtual = 'Pedidos recusados';
            SELECT @Esperado = COUNT(DISTINCT t.ID_BOLETO) FROM #T t WHERE t.ACAO = 'RECUSA_PEDIDO';
            UPDATE i SET i.ATIVO = 0, i.DT_ALTERACAO = @Agora, i.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Item i WHERE i.ATIVO = 1 AND i.MOVIMENTO = '02' AND EXISTS (SELECT 1 FROM #T t WHERE t.ID_BOLETO = i.ID_BOLETO AND t.ACAO = 'RECUSA_PEDIDO');
            IF @@ROWCOUNT <> @Esperado THROW 50001, N'Quantidade de pedidos recusados diferente da conferida.', 1;
            UPDATE i SET i.ATIVO = 0, i.DT_ALTERACAO = @Agora, i.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Item i WHERE i.ATIVO = 1 AND EXISTS (SELECT 1 FROM #T t WHERE t.ID_BOLETO = i.ID_BOLETO AND t.ACAO = 'RECUSAR');
            SET @Recusados += @Esperado;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        DROP TABLE IF EXISTS #T;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                         WHEN @Titulos = 0 THEN N'Retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N' gravado: o banco não informou nenhum boleto.'
                         ELSE N'Retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N' gravado: ' + CONVERT(NVARCHAR(10), @Registros) + CASE @Registros WHEN 1 THEN N' registrado' ELSE N' registrados' END
                            + CASE WHEN @Recusados > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Recusados) + CASE @Recusados WHEN 1 THEN N' recusado' ELSE N' recusados' END ELSE N'' END
                            + CASE WHEN @Baixados > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Baixados) + CASE @Baixados WHEN 1 THEN N' baixado' ELSE N' baixados' END ELSE N'' END + N'.'
                            + CASE WHEN @Pagos > 0 THEN N' Pagamentos a baixar: ' + CONVERT(NVARCHAR(10), @Pagos) + N' (R$ ' + FORMAT(@ValorPagos, 'N2', 'pt-BR') + N').' ELSE N'' END
                            + CASE WHEN @DeFora > 0 THEN N' De fora do SisCMJ: ' + CONVERT(NVARCHAR(10), @DeFora) + N'.' ELSE N'' END
                            + CASE WHEN @Conferir > 0 THEN N' Para conferir: ' + CONVERT(NVARCHAR(10), @Conferir) + N'.' ELSE N'' END END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(CASE WHEN @Recusa = N'' THEN @Aviso ELSE N'' END AS NVARCHAR(400)) AS AVISO, @IdRetorno AS ID, CASE WHEN @Recusa = N'' THEN @Numero END AS NUMERO, @Titulos AS QTD_TITULOS, @Registros AS QTD_REGISTRADOS,
               @Recusados AS QTD_RECUSADOS, @Baixados AS QTD_BAIXADOS, @Pix AS QTD_PIX, @Pagos AS QTD_PAGOS, @ValorPagos AS VALOR_PAGOS, @Conferir AS QTD_CONFERIR, @DeFora AS QTD_DE_FORA;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #T;
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o retorno do banco. Nada mudou; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, CAST(N'' AS NVARCHAR(400)) AS AVISO,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS INT) AS NUMERO, CAST(0 AS INT) AS QTD_TITULOS, CAST(0 AS INT) AS QTD_REGISTRADOS, CAST(0 AS INT) AS QTD_RECUSADOS, CAST(0 AS INT) AS QTD_BAIXADOS, CAST(0 AS INT) AS QTD_PIX,
               CAST(0 AS INT) AS QTD_PAGOS, CAST(0 AS DECIMAL(18,2)) AS VALOR_PAGOS, CAST(0 AS INT) AS QTD_CONFERIR, CAST(0 AS INT) AS QTD_DE_FORA;
    END CATCH;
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
    v1.1 (22/12/2026) - B3a: remessa.
    v1.2 (23/12/2026) - B4a: retorno.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Convenio',     @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Nosso_Numero', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Boleto]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Boleto', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Remessa]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Remessa', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Remessa_Numero]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Remessa_Numero', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Retorno]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Retorno', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Retorno_Item]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Retorno_Item', @Criar = 1;
GO

PRINT N'Pacote b4b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
