/*******************************************************************************
  Pacote      : B4c - boleto Sicredi, retorno CNAB 240: baixa dos pagos no contas a receber, na data do credito (COBR_Retorno_Baixar, fn_COBR_Retorno_Parcela, rotina BOLETO_CREDITO_BAIXAR); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b4b ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B4c_Homologacao_Retorno_Baixar.sql, B4b, B4a, B3a a B3c, B1b, B1c, 04g, V35 e 02d.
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
                Pagamento (ACAO PAGAR) que ainda não baixou: CODIGO e MENSAGEM dizem por quê (vazio =
                falta só baixar ou esperar a data do crédito). ID_BAIXA = a baixa que ele gerou; sem FK
                de propósito, como em FIN.Recibo_Item.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (23/12/2026) - B4b: SITUACAO.
    v1.2 (23/12/2026) - B4c: ID_BAIXA.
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

IF COL_LENGTH(N'COBR.Retorno_Item', N'ID_BAIXA') IS NULL
    ALTER TABLE [COBR].[Retorno_Item] ADD ID_BAIXA BIGINT NULL;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Parcela.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Parcela]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : A parcela aceita a baixa deste pagamento do banco? Regra única (B4c), usada quando o
                arquivo chega (fn_COBR_Retorno_Titulos) e de novo na hora de baixar
                (COBR_Retorno_Baixar), porque o crédito pode cair dias depois.
                Devolve sempre 1 linha. CODIGO vazio = pode baixar. Senão:
                  PARCELA_INVALIDA  não existe mais ou está cancelada
                  JA_BAIXADA        já recebida, e é o mesmo dinheiro (forma Boleto, ou mesma conta e
                                    valor com data até @Dias do crédito): nada a fazer
                  PAGO_DUAS_VEZES   já recebida de outra forma
                  SALDO_DIFERENTE   o saldo não é mais o valor do boleto
  Changelog:
    v1.0 (23/12/2026) - Criação (B4c), com as regras que estavam na fn_COBR_Retorno_Titulos.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Parcela]
(
    @IdParcela    BIGINT,
    @IdConta      INT,
    @ValorBoleto  DECIMAL(18,2),
    @ValorPago    DECIMAL(18,2),
    @DtCredito    DATE,
    @Dias         INT
)
RETURNS TABLE
AS
RETURN
(
    SELECT TOP (1) CAST(q.ACAO AS VARCHAR(15)) AS ACAO, CAST(q.CODIGO AS VARCHAR(40)) AS CODIGO, CAST(q.TEXTO AS NVARCHAR(400)) AS TEXTO, CAST(q.AVISO AS NVARCHAR(400)) AS AVISO
    FROM (SELECT 1 AS UMA) u
    LEFT JOIN FIN.Parcela p    ON p.ID_PARCELA = @IdParcela
    LEFT JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
    OUTER APPLY
    (
        -- o recebimento que já existe na parcela: primeiro o que parece ser este mesmo dinheiro
        SELECT TOP (1) x.DT_PAGAMENTO, x.VALOR_LIQUIDO, x.FORMA, i.IGUAL
        FROM FIN.fn_FIN_Parcela_Baixa_Viva(@IdParcela) v
        INNER JOIN FIN.Baixa x ON x.ID_BAIXA = v.ID_BAIXA
        CROSS APPLY (SELECT CASE WHEN x.ID_CONTA = @IdConta AND x.VALOR_LIQUIDO = @ValorPago AND ABS(DATEDIFF(DAY, x.DT_PAGAMENTO, @DtCredito)) <= @Dias THEN 1 ELSE 0 END AS IGUAL) i
        ORDER BY i.IGUAL DESC, CASE x.FORMA WHEN 'BOLETO' THEN 0 ELSE 1 END, x.ID_BAIXA DESC
    ) f
    CROSS APPLY
    (VALUES
        (1, CASE WHEN p.ID_PARCELA IS NULL OR p.SITUACAO = 'CANCELADA' OR l.SITUACAO <> 'ATIVO' OR l.ATIVO = 0 OR l.DT_EXCLUSAO IS NOT NULL THEN 1 ELSE 0 END, 'CONFERIR', 'PARCELA_INVALIDA',
            N' A parcela deste boleto não existe mais ou está cancelada.', N''),
        (2, CASE WHEN p.SALDO <= 0 AND f.DT_PAGAMENTO IS NOT NULL AND (f.IGUAL = 1 OR f.FORMA = 'BOLETO') THEN 1 ELSE 0 END, 'INFORMAR', 'JA_BAIXADA',
            N' A parcela já está baixada em ' + CONVERT(NVARCHAR(10), f.DT_PAGAMENTO, 103) + N': não baixa de novo.',
            CASE WHEN f.IGUAL = 0 THEN N'A baixa que existe tem conta, data ou valor diferente (R$ ' + FORMAT(f.VALOR_LIQUIDO, 'N2', 'pt-BR') + N'): confira.' ELSE N'' END),
        (3, CASE WHEN p.SALDO <= 0 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' A parcela já tinha sido recebida de outra forma: o cliente pode ter pago duas vezes.', N''),
        (4, CASE WHEN p.SALDO <> @ValorBoleto THEN 1 ELSE 0 END, 'CONFERIR', 'SALDO_DIFERENTE', N' O saldo da parcela (R$ ' + FORMAT(ISNULL(p.SALDO, 0), 'N2', 'pt-BR') + N') é diferente do valor do boleto.', N''),
        (5, 1, '', '', N'', N'')
    ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
    WHERE q.VALE = 1
    ORDER BY q.ORDEM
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
    v1.2 (23/12/2026) - B4c: as regras da parcela saíram para a fn_COBR_Retorno_Parcela (mesmo resultado).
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
    CROSS APPLY COBR.fn_COBR_Retorno_Parcela(b.ID_PARCELA, @IdConta, b.VALOR, t.VALOR_PAGO, t.DT_CREDITO, @Dias) g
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
            (6, CASE WHEN g.CODIGO <> '' THEN 1 ELSE 0 END, g.ACAO, g.CODIGO, g.TEXTO, g.AVISO),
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
-- Arquivo: sql/objetos/FIN/FIN.tg_FIN_Baixa_Boleto.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[tg_FIN_Baixa_Boleto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Recebimento de parcela com boleto ATIVO (P16, B1c; regra aprovada pelo
                Celso em 22/12/2026), por qualquer caminho de baixa:
                  - o boleto não foi ao banco (ou é de homologação): CANCELADO;
                  - já foi e a baixa é de outra forma (PIX, dinheiro...): BAIXA_PEDIDA,
                    para o cliente não pagar duas vezes;
                  - já foi e a baixa é com a forma BOLETO: LIQUIDADO (foi pago por ele).
                O retorno do banco (B4c) marca LIQUIDADO o boleto pago antes de gravar a
                baixa. Se a parcela tem OUTRO boleto valendo, é ele que muda aqui: não foi
                pago, então é cancelado ou vai para BAIXA_PEDIDA, mesmo com a forma BOLETO.
                Estornar a baixa não reativa o boleto.
                Automação de integridade: erro registra e relança (regra 18).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1c).
    v1.1 (23/12/2026) - B4c: outro boleto da parcela paga pelo retorno do banco.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [FIN].[tg_FIN_Baixa_Boleto]
ON [FIN].[Baixa]
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NULL AND i.VALOR_PRINCIPAL > 0) RETURN;

    BEGIN TRY
        UPDATE b
           SET b.SITUACAO = n.NOVA,
               b.MOTIVO_SITUACAO = CASE WHEN r.OUTRO = 1 THEN N'Parcela paga por outro boleto.' ELSE CASE n.NOVA WHEN 'LIQUIDADO' THEN N'Recebimento baixado com a forma Boleto.'
                                               WHEN 'CANCELADO' THEN N'Parcela recebida antes de o boleto ir ao banco.'
                                               ELSE N'Parcela recebida por fora do boleto (' + CONVERT(NVARCHAR(12), x.FORMA) + N').' END END,
               b.DT_ALTERACAO = SYSDATETIME(),
               b.USUARIO_ALTERACAO = x.USUARIO_CRIACAO
        FROM COBR.Boleto b
        INNER JOIN (SELECT i.ID_PARCELA, MAX(i.FORMA) AS FORMA, MAX(CASE WHEN i.FORMA = 'BOLETO' THEN 1 ELSE 0 END) AS PELO_BOLETO, MAX(i.USUARIO_CRIACAO) AS USUARIO_CRIACAO
                    FROM inserted i
                    WHERE i.ID_BAIXA_ESTORNADA IS NULL AND i.VALOR_PRINCIPAL > 0
                    GROUP BY i.ID_PARCELA) x ON x.ID_PARCELA = b.ID_PARCELA
        -- pagamento do banco sendo baixado agora (COBR_Retorno_Baixar) por outro boleto da mesma parcela
        CROSS APPLY (SELECT CASE WHEN x.PELO_BOLETO = 1
                                      AND EXISTS (SELECT 1 FROM COBR.Boleto o INNER JOIN COBR.Retorno_Item i ON i.ID_BOLETO = o.ID_BOLETO
                                                  WHERE o.ID_PARCELA = b.ID_PARCELA AND o.ID_BOLETO <> b.ID_BOLETO AND o.SITUACAO = 'LIQUIDADO'
                                                    AND i.ACAO = 'PAGAR' AND i.SITUACAO = 'PENDENTE' AND i.CODIGO = '') THEN 1 ELSE 0 END AS OUTRO) r
        CROSS APPLY (SELECT CASE WHEN b.SITUACAO = 'EMITIDO' OR b.HOMOLOGACAO = 1 THEN 'CANCELADO'
                                 WHEN x.PELO_BOLETO = 1 AND r.OUTRO = 0 THEN 'LIQUIDADO' ELSE 'BAIXA_PEDIDA' END AS NOVA) n
        WHERE b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') AND b.SITUACAO <> n.NOVA;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[FIN].[tg_FIN_Baixa_Boleto]', N'Boleto da parcela recebida', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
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
                COBR.Retorno_Item, sem mexer no financeiro: quem baixa é a COBR_Retorno_Baixar, chamada
                logo depois. Boleto pago cuja parcela já tinha sido recebida vira LIQUIDADO aqui.
                @QtdPagos e @ValorPagos = totais de pagamentos da prévia que a pessoa viu: mudou =
                recusa (alguém recebeu a parcela no meio). Vazio não compara; a API sempre manda.
                Arquivo sem nenhum título também é gravado, para não faltar na sequência.
                @Hash = HASH_SHA256 da prévia: garante que é o mesmo arquivo. @Arquivo = nome do
                arquivo, só informa.
                Permissão: IMPORTAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, AVISO, ID, NUMERO, QTD_TITULOS, QTD_REGISTRADOS,
                QTD_RECUSADOS, QTD_BAIXADOS, QTD_PIX, QTD_PAGOS, VALOR_PAGOS, QTD_CONFERIR, QTD_DE_FORA.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4b).
    v1.1 (23/12/2026) - B4c: totais da prévia; boleto pago de parcela já recebida vira LIQUIDADO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Processar]
    @IdUsuario  INT,
    @Conteudo   VARCHAR(MAX),
    @Hash       CHAR(64),
    @Arquivo    NVARCHAR(260) = N'',
    @QtdPagos   INT           = NULL,
    @ValorPagos DECIMAL(18,2) = NULL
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
    DECLARE @TotalPagos  DECIMAL(18,2) = 0;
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
                   @TotalPagos = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN t.VALOR_PAGO ELSE 0 END), 0),
                   @Conferir   = ISNULL(SUM(CASE WHEN t.ACAO = 'CONFERIR' THEN 1 ELSE 0 END), 0),
                   @DeFora     = ISNULL(SUM(CASE WHEN t.ACAO = 'DE_FORA' THEN 1 ELSE 0 END), 0)
            FROM #T t;
            IF @Pagos <> ISNULL(@QtdPagos, @Pagos) OR @TotalPagos <> ISNULL(@ValorPagos, @TotalPagos)
                SELECT @Recusa = N'Os pagamentos a baixar mudaram depois da prévia: confira de novo antes de gravar.',
                       @Titulos = 0, @Registros = 0, @Recusados = 0, @Baixados = 0, @Pagos = 0, @TotalPagos = 0, @Conferir = 0, @DeFora = 0;
        END;

        IF @Recusa = N''
        BEGIN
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

            -- pago no banco, com a parcela já recebida: o boleto acabou, e não precisa mais de pedido de baixa
            SET @EtapaAtual = 'Pagos de parcela já recebida';
            UPDATE b SET b.SITUACAO = 'LIQUIDADO', b.MOTIVO_SITUACAO = LEFT(@Prefixo + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b
            CROSS APPLY (SELECT TOP (1) t.MENSAGEM FROM #T t WHERE t.ID_BOLETO = b.ID_BOLETO AND t.CODIGO IN ('JA_BAIXADA', 'PAGO_DUAS_VEZES') ORDER BY t.LINHA) x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO <> 'LIQUIDADO' AND p.SALDO <= 0;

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
                            + CASE WHEN @Pagos > 0 THEN N' Pagamentos a baixar: ' + CONVERT(NVARCHAR(10), @Pagos) + N' (R$ ' + FORMAT(@TotalPagos, 'N2', 'pt-BR') + N').' ELSE N'' END
                            + CASE WHEN @DeFora > 0 THEN N' De fora do SisCMJ: ' + CONVERT(NVARCHAR(10), @DeFora) + N'.' ELSE N'' END
                            + CASE WHEN @Conferir > 0 THEN N' Para conferir: ' + CONVERT(NVARCHAR(10), @Conferir) + N'.' ELSE N'' END END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(CASE WHEN @Recusa = N'' THEN @Aviso ELSE N'' END AS NVARCHAR(400)) AS AVISO, @IdRetorno AS ID, CASE WHEN @Recusa = N'' THEN @Numero END AS NUMERO, @Titulos AS QTD_TITULOS, @Registros AS QTD_REGISTRADOS,
               @Recusados AS QTD_RECUSADOS, @Baixados AS QTD_BAIXADOS, @Pix AS QTD_PIX, @Pagos AS QTD_PAGOS, @TotalPagos AS VALOR_PAGOS, @Conferir AS QTD_CONFERIR, @DeFora AS QTD_DE_FORA;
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Baixar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Baixa no contas a receber os boletos que o banco informou como pagos (B4c; regras aprovadas
                pelo Celso em 23/12/2026). Pega os itens PAGAR ainda PENDENTE de COBR.Retorno_Item com a
                data do crédito já chegada: os do retorno que acabou de entrar e os que esperavam.
                Cada um: boleto LIQUIDADO, FIN.FIN_Baixa_Gravar na DATA DO CRÉDITO, conta do convênio,
                forma BOLETO, valor do boleto + multa e juros do banco, documento = nosso número (um
                movimento por boleto, para conciliar), e o item passa a APLICADO com o ID_BAIXA.
                Tarifa não entra: vem pelo extrato.
                Antes de baixar, confere a parcela de novo (fn_COBR_Retorno_Parcela):
                  JA_BAIXADA        mesmo dinheiro (ex.: entrou pelo extrato): INFORMATIVO, boleto LIQUIDADO
                  PAGO_DUAS_VEZES, SALDO_DIFERENTE, PARCELA_INVALIDA: continua PENDENTE, com o motivo
                Regra do financeiro que recusa (mês fechado, trava de datas, pendência...): o item
                continua PENDENTE com CODIGO BAIXA_RECUSADA e o motivo, e os outros baixam. O que pede
                justificativa sai com @Motivo, para quem tem a permissão.
                Erro técnico: desfaz tudo (regra 16).
                @IdRetorno: só os desse retorno; vazio = todos os pendentes.
                @SomenteConferir = 1: mostra o que aconteceria, sem gravar.
                Usa INSERT ... EXEC por dentro: outra procedure ou teste chama com @SemResultado = 1 e as
                saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_BAIXADOS, VALOR_BAIXADOS, QTD_JA_BAIXADOS, QTD_FORA,
                QTD_ESPERA (crédito futuro), ITENS (JSON: idRetornoItem, retorno, idBoleto, nossoNumero,
                cliente, idLancamento, idParcela, valorPago, multa, juros, credito, resultado = BAIXADO,
                JA_BAIXADO, FORA ou ESPERA, codigo, mensagem, idBaixa).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Baixar]
    @IdUsuario        INT,
    @IdRetorno        BIGINT         = NULL,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @QtdSaida         INT            = NULL OUTPUT,
    @ValorSaida       DECIMAL(18,2)  = NULL OUTPUT,
    @ItensSaida       NVARCHAR(MAX)  = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    -- o banco é a fonte: estes avisos da baixa são confirmados e ficam registrados em SIS.Aviso_Confirmado
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO';
    DECLARE @Trava        INT;
    DECLARE @Ordem        INT = 0, @IdItem BIGINT, @IdBoleto BIGINT, @IdParcela BIGINT, @IdConta INT, @Credito DATE, @Pago DECIMAL(18,2), @Valor DECIMAL(18,2);
    DECLARE @Codigo       VARCHAR(40), @Texto NVARCHAR(400), @Aviso NVARCHAR(400), @Resultado VARCHAR(10), @IdBaixa BIGINT;
    DECLARE @Itens        NVARCHAR(MAX), @Documento NVARCHAR(40), @Obs NVARCHAR(400), @MotivoBoleto NVARCHAR(400);
    DECLARE @Baixados     INT = 0, @Ja INT = 0, @Fora INT = 0, @Espera INT = 0;
    DECLARE @Total        DECIMAL(18,2) = 0;
    DECLARE @Json         NVARCHAR(MAX) = N'[]';

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
    CREATE TABLE #RbItem (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_RETORNO_ITEM BIGINT NOT NULL, NUMERO INT NOT NULL, ID_BOLETO BIGINT NOT NULL, ID_PARCELA BIGINT NOT NULL, ID_LANCAMENTO BIGINT NOT NULL, ID_CONTA INT NOT NULL,
                          NOSSO_NUMERO VARCHAR(11) NOT NULL, CLIENTE NVARCHAR(150) NOT NULL, VALOR DECIMAL(18,2) NOT NULL, MULTA DECIMAL(18,2) NOT NULL, JUROS DECIMAL(18,2) NOT NULL, VALOR_PAGO DECIMAL(18,2) NOT NULL,
                          DT_OCORRENCIA DATE NOT NULL, DT_CREDITO DATE NOT NULL, RESULTADO VARCHAR(10) NOT NULL DEFAULT ('ESPERA'), CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), ID_BAIXA BIGINT NULL);
    CREATE TABLE #RbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber. Os pagamentos ficam pendentes no retorno.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RbBaixar;

        SET @EtapaAtual = 'Pagamentos pendentes';
        INSERT INTO #RbItem (ID_RETORNO_ITEM, NUMERO, ID_BOLETO, ID_PARCELA, ID_LANCAMENTO, ID_CONTA, NOSSO_NUMERO, CLIENTE, VALOR, MULTA, JUROS, VALOR_PAGO, DT_OCORRENCIA, DT_CREDITO)
        SELECT i.ID_RETORNO_ITEM, r.NUMERO, b.ID_BOLETO, b.ID_PARCELA, b.ID_LANCAMENTO, v.ID_CONTA, b.NOSSO_NUMERO_TEXTO, b.PAGADOR_NOME, i.VALOR, i.MULTA, i.JUROS, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO AND r.HOMOLOGACAO = 0
        INNER JOIN COBR.Boleto b   ON b.ID_BOLETO = i.ID_BOLETO AND b.HOMOLOGACAO = 0
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
        WHERE i.ACAO = 'PAGAR' AND i.SITUACAO = 'PENDENTE' AND (@IdRetorno IS NULL OR i.ID_RETORNO = @IdRetorno)
        ORDER BY i.DT_CREDITO, i.ID_RETORNO_ITEM;

        -- mesma ordem do sistema: parcela, boleto; por último o item, que outra pessoa pode ter baixado enquanto esperava
        SET @EtapaAtual = 'Travar';
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA IN (SELECT x.ID_PARCELA FROM #RbItem x);
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO IN (SELECT x.ID_BOLETO FROM #RbItem x);
        DELETE x FROM #RbItem x
        WHERE NOT EXISTS (SELECT 1 FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = x.ID_RETORNO_ITEM AND i.SITUACAO = 'PENDENTE');

        WHILE 1 = 1
        BEGIN
            SELECT TOP (1) @Ordem = x.ORDEM, @IdItem = x.ID_RETORNO_ITEM, @IdBoleto = x.ID_BOLETO, @IdParcela = x.ID_PARCELA, @IdConta = x.ID_CONTA, @Credito = x.DT_CREDITO, @Pago = x.VALOR_PAGO, @Valor = x.VALOR,
                           @Documento = x.NOSSO_NUMERO,
                           @Itens = (SELECT x.ID_PARCELA AS idParcela, x.VALOR AS principal, x.MULTA AS multa, x.JUROS AS juros FOR JSON PATH),
                           @Obs = N'Boleto ' + x.NOSSO_NUMERO + N', retorno nº ' + CONVERT(NVARCHAR(10), x.NUMERO) + N', pago em ' + CONVERT(NVARCHAR(10), x.DT_OCORRENCIA, 103) + N'.',
                           @MotivoBoleto = N'Retorno nº ' + CONVERT(NVARCHAR(10), x.NUMERO) + N': Pago em ' + CONVERT(NVARCHAR(10), x.DT_OCORRENCIA, 103) + N', crédito em ' + CONVERT(NVARCHAR(10), x.DT_CREDITO, 103)
                                         + N', R$ ' + FORMAT(x.VALOR_PAGO, 'N2', 'pt-BR') + N'.'
            FROM #RbItem x WHERE x.ORDEM > @Ordem AND x.DT_CREDITO <= @Hoje ORDER BY x.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;

            SET @EtapaAtual = LEFT('Conferir o boleto ' + @Documento, 100);
            SELECT @IdBaixa = NULL, @Resultado = 'BAIXADO';
            SELECT @Codigo = f.CODIGO, @Texto = f.TEXTO, @Aviso = f.AVISO FROM COBR.fn_COBR_Retorno_Parcela(@IdParcela, @IdConta, @Valor, @Pago, @Credito, @Dias) f;
            IF @Codigo <> ''
                SELECT @Resultado = CASE @Codigo WHEN 'JA_BAIXADA' THEN 'JA_BAIXADO' ELSE 'FORA' END,
                       @Texto = LEFT(N'Pago no banco.' + @Texto + CASE WHEN @Aviso <> N'' THEN N' ' + @Aviso ELSE N'' END, 400);
            ELSE
            BEGIN
                DELETE FROM #RbBaixa;
                INSERT INTO #RbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
                EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                     @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
                IF NOT EXISTS (SELECT 1 FROM #RbBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                    SELECT @Resultado = 'FORA', @Codigo = 'BAIXA_RECUSADA',
                           @Texto = LEFT(N'Pago no banco, falta baixar: ' + ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                                                             WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #RbBaixa x), N'a baixa foi recusada.'), 400);
            END;

            IF @Resultado = 'BAIXADO' AND @SomenteConferir = 0
            BEGIN
                SET @EtapaAtual = LEFT('Baixar o boleto ' + @Documento, 100);
                -- o item tem de estar PENDENTE e sem CODIGO, e o boleto LIQUIDADO, antes da baixa: é assim que a
                -- tg_FIN_Baixa_Boleto sabe qual boleto foi pago quando a parcela tem outro valendo
                UPDATE COBR.Retorno_Item SET CODIGO = '' WHERE ID_RETORNO_ITEM = @IdItem AND CODIGO <> '';
                UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @MotivoBoleto, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';

                DELETE FROM #RbBaixa;
                INSERT INTO #RbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
                EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                     @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
                SELECT TOP (1) @IdBaixa = x.ID FROM #RbBaixa x WHERE x.SUCESSO = 1;
                IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND b.VALOR_LIQUIDO = @Pago AND b.DT_PAGAMENTO = @Credito)
                    THROW 50001, N'A baixa do boleto pago não ficou gravada como o banco informou.', 1;
                SET @Texto = N'Pago no banco. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N', a data do crédito.';
            END;

            IF @SomenteConferir = 0
            BEGIN
                IF @Codigo IN ('JA_BAIXADA', 'PAGO_DUAS_VEZES')
                    UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @MotivoBoleto, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';
                UPDATE COBR.Retorno_Item
                   SET SITUACAO = CASE @Resultado WHEN 'BAIXADO' THEN 'APLICADO' WHEN 'JA_BAIXADO' THEN 'INFORMATIVO' ELSE 'PENDENTE' END,
                       CODIGO = @Codigo, MENSAGEM = @Texto, ID_BAIXA = @IdBaixa, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
                 WHERE ID_RETORNO_ITEM = @IdItem AND (@Resultado <> 'FORA' OR CODIGO <> @Codigo OR MENSAGEM <> @Texto);
            END;
            UPDATE #RbItem SET RESULTADO = @Resultado, CODIGO = @Codigo, MENSAGEM = @Texto, ID_BAIXA = @IdBaixa WHERE ORDEM = @Ordem;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SELECT @Baixados = ISNULL(SUM(CASE x.RESULTADO WHEN 'BAIXADO' THEN 1 ELSE 0 END), 0), @Total = ISNULL(SUM(CASE x.RESULTADO WHEN 'BAIXADO' THEN x.VALOR_PAGO ELSE 0 END), 0),
               @Ja = ISNULL(SUM(CASE x.RESULTADO WHEN 'JA_BAIXADO' THEN 1 ELSE 0 END), 0), @Fora = ISNULL(SUM(CASE x.RESULTADO WHEN 'FORA' THEN 1 ELSE 0 END), 0),
               @Espera = ISNULL(SUM(CASE x.RESULTADO WHEN 'ESPERA' THEN 1 ELSE 0 END), 0)
        FROM #RbItem x;
        SET @Json = ISNULL((SELECT x.ID_RETORNO_ITEM AS idRetornoItem, x.NUMERO AS retorno, x.ID_BOLETO AS idBoleto, x.NOSSO_NUMERO AS nossoNumero, x.CLIENTE AS cliente, x.ID_LANCAMENTO AS idLancamento, x.ID_PARCELA AS idParcela,
                                   x.VALOR_PAGO AS valorPago, x.MULTA AS multa, x.JUROS AS juros, x.DT_CREDITO AS credito, x.RESULTADO AS resultado, x.CODIGO AS codigo,
                                   CASE x.RESULTADO WHEN 'ESPERA' THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), x.DT_CREDITO, 103) + N'.' ELSE x.MENSAGEM END AS mensagem, x.ID_BAIXA AS idBaixa
                            FROM #RbItem x ORDER BY CASE x.RESULTADO WHEN 'FORA' THEN 1 WHEN 'JA_BAIXADO' THEN 2 WHEN 'BAIXADO' THEN 3 ELSE 4 END, x.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SET @Sucesso = 1;
        SET @Mensagem = CASE WHEN @Baixados + @Ja + @Fora + @Espera = 0 THEN N'Nenhum pagamento de boleto para baixar.'
                             ELSE CASE WHEN @Baixados = 0 THEN CASE @SomenteConferir WHEN 1 THEN N'Nenhum pagamento para baixar agora.' ELSE N'Nenhum pagamento baixado.' END
                                       ELSE CONVERT(NVARCHAR(10), @Baixados) + CASE @Baixados WHEN 1 THEN N' pagamento ' ELSE N' pagamentos ' END
                                          + CASE @SomenteConferir WHEN 1 THEN N'para baixar' ELSE CASE @Baixados WHEN 1 THEN N'baixado' ELSE N'baixados' END END + N' (R$ ' + FORMAT(@Total, 'N2', 'pt-BR') + N').' END
                                  + CASE WHEN @Ja > 0 THEN N' Já estavam baixados: ' + CONVERT(NVARCHAR(10), @Ja) + N'.' ELSE N'' END
                                  + CASE WHEN @Fora > 0 THEN N' Precisam de atenção: ' + CONVERT(NVARCHAR(10), @Fora) + N'.' ELSE N'' END
                                  + CASE WHEN @Espera > 0 THEN N' Esperando a data do crédito: ' + CONVERT(NVARCHAR(10), @Espera) + N'.' ELSE N'' END END;
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @QtdSaida = @Baixados, @ValorSaida = @Total, @ItensSaida = @Json;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @Baixados AS QTD_BAIXADOS, @Total AS VALOR_BAIXADOS, @Ja AS QTD_JA_BAIXADOS, @Fora AS QTD_FORA, @Espera AS QTD_ESPERA, @Json AS ITENS;
        DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION RbBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
        SELECT @SucessoSaida = 0, @QtdSaida = 0, @ValorSaida = 0, @ItensSaida = N'[]',
               @MensagemSaida = N'Não foi possível baixar os boletos pagos. Nenhum foi baixado; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(0 AS INT) AS QTD_BAIXADOS, CAST(0 AS DECIMAL(18,2)) AS VALOR_BAIXADOS, CAST(0 AS INT) AS QTD_JA_BAIXADOS, CAST(0 AS INT) AS QTD_FORA,
                   CAST(0 AS INT) AS QTD_ESPERA, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Credito_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Credito_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Rotina agendada BOLETO_CREDITO_BAIXAR (todo dia às 05:50; B4c): baixa os boletos pagos que
                já vieram no retorno do banco e esperavam a data do crédito (COBR_Retorno_Baixar, com o
                usuário interno "sistema"). A pessoa já confirmou esses pagamentos na importação.
                Sem nada na data, sai sem fazer nada. O que não puder baixar continua pendente, com o
                motivo. Erro técnico: nada é baixado e a rotina fica com erro.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Credito_Processar]
    @Hoje  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @IdSistema INT = (SELECT u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema');
    DECLARE @Ok        BIT;
    SET @Hoje = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));

    IF NOT EXISTS (SELECT 1 FROM COBR.Retorno_Item i WHERE i.ACAO = 'PAGAR' AND i.SITUACAO = 'PENDENTE' AND i.DT_CREDITO <= @Hoje) RETURN;

    EXEC COBR.COBR_Retorno_Baixar @IdUsuario = @IdSistema, @Hoje = @Hoje, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT;
    IF ISNULL(@Ok, 0) = 0
        THROW 50001, N'Os boletos pagos com crédito na data não foram baixados. O motivo está no log de erros, na etapa da COBR_Retorno_Baixar.', 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Rotina.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Rotina]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Rotinas automáticas da base SIS. Só insere o que falta
                (regra 39): agenda já mudada pela tela não é desfeita.
                Cada etapa seguinte acrescenta aqui as rotinas do seu módulo
                (ex.: avisos de vencimento, retorno do banco), com a
                procedure sem parâmetros que a rotina chama.
                A próxima execução é calculada na inclusão.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d): limpeza do log passo a passo e
                        liberação de e-mails presos.
    v1.1 (22/11/2026) - Etapa 04b (P20): LIXEIRA_LIMPEZA (limpeza e aviso da
                        lixeira, todo dia às 06:40).
    v1.2 (05/12/2026) - P01b: CALENDARIO_ESTENDER (todo dia 1º às 05:20: estende
                        o calendário de dias úteis e avisa se ficar curto).
    v1.3 (06/12/2026) - P02e1: OCORRENCIA_GERAR (todo dia às 05:40: geração
                        automática das ocorrências mensais; só age com
                        FIN_OCORRENCIA_AUTO_ATIVA = S).
    v1.4 (06/12/2026) - P33b2: LIVRO_ENTREGA_CONFERIR (todo dia às 06:15:
                        avisa se alguma entrega do livro caixa contábil ficou
                        desatualizada).
    v1.5 (19/12/2026) - Versão 3.5: SAUDE_DIARIA (todo dia às 07:30: resumo
                        diário por e-mail de erros, rotinas, e-mails e
                        conciliação pendente).
    v1.6 (22/12/2026) - P37 e P38: DOCUMENTO_AVISO (todo dia às 07:20).
    v1.7 (23/12/2026) - B4c: BOLETO_CREDITO_BAIXAR (todo dia às 05:50).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Rotina (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, ID_MODULO, FREQUENCIA, INTERVALO_MINUTOS, HORARIO, DIAS_SEMANA, DIA_MES,
                        TEMPO_LIMITE_MINUTOS, ATIVA, PROXIMA_EXECUCAO, USUARIO_CRIACAO)
SELECT v.CODIGO, v.NOME, v.DESCRICAO, v.PROCEDIMENTO, m.ID_MODULO, v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES,
       v.LIMITE, 1, SIS.fn_SIS_Rotina_Proxima(v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES, SYSDATETIME()), N'instalacao'
FROM (VALUES
        (CAST('LOG_LIMPEZA' AS VARCHAR(40)), CAST(N'Limpeza do log passo a passo' AS NVARCHAR(80)),
         CAST(N'Apaga o log passo a passo das rotinas mais antigo que o parâmetro LOG_PASSO_DIAS_RETENCAO. O log de erros não é apagado.' AS NVARCHAR(400)),
         CAST(N'SIS.SIS_Log_Limpar_Processar' AS NVARCHAR(256)), CAST('SIS' AS VARCHAR(10)), CAST('DIARIA' AS VARCHAR(10)),
         CAST(0 AS INT), CAST('03:10' AS TIME(0)), CAST('' AS VARCHAR(20)), CAST(0 AS TINYINT), CAST(60 AS INT)),
        ('EMAIL_PRESOS', N'Liberar e-mails presos',
         N'Devolve para a fila os e-mails que ficaram "processando" (o serviço parou no meio do envio), conforme o parâmetro EMAIL_MINUTOS_PRESO.',
         N'SIS.SIS_Email_Presos_Liberar', 'SIS', 'MINUTOS', 10, '00:00', '', 0, 10),
        ('LIXEIRA_LIMPEZA', N'Lixeira: limpeza e aviso',
         N'Apaga de vez o que passou do prazo da lixeira (LIXEIRA_DIAS_GUARDA ou o prazo da tela) e avisa por e-mail o que será apagado nos próximos LIXEIRA_AVISO_DIAS dia(s).',
         N'SIS.SIS_Lixeira_Processar', 'SIS', 'DIARIA', 0, '06:40', '', 0, 30),
        ('CALENDARIO_ESTENDER', N'Calendário: estender',
         N'Refaz o calendário de dias úteis (anda sozinho um ano a cada virada de ano) e avisa por e-mail (CALENDARIO_AVISO_GRUPO) se falhar ou se ficar com menos de CALENDARIO_AVISO_ANOS anos à frente.',
         N'SIS.SIS_Calendario_Processar', 'SIS', 'MENSAL', 0, '05:20', '', 1, 10),
        ('OCORRENCIA_GERAR', N'Ocorrências mensais: gerar',
         N'Lança sozinha as ocorrências mensais marcadas "geração automática" (FIN_OCORRENCIA_AUTO_DIAS_ANTES dias antes da virada, FIN_OCORRENCIA_AUTO_MESES_FRENTE mês à frente) e avisa por e-mail (FIN_OCORRENCIA_AUTO_GRUPO). Só age com FIN_OCORRENCIA_AUTO_ATIVA = S.',
         N'FIN.FIN_Ocorrencia_Automatica_Processar', 'FIN', 'DIARIA', 0, '05:40', '', 0, 30),
        ('LIVRO_ENTREGA_CONFERIR', N'Livro caixa: conferir entregas',
         N'Confere se alguma entrega do livro caixa contábil dos últimos FIN_LIVRO_CONFERIR_MESES meses ficou desatualizada (lançamento alterado depois de entregue) e avisa por e-mail (FIN_LIVRO_AVISO_GRUPO), uma vez por entrega.',
         N'FIN.FIN_Livro_Entrega_Conferir_Processar', 'FIN', 'DIARIA', 0, '06:15', '', 0, 30),
        ('SAUDE_DIARIA', N'Resumo diário do sistema',
         N'Manda por e-mail (SAUDE_DIARIA_GRUPO) o resumo das últimas 24 horas: erros registrados, rotinas com erro, e-mails que não saíram, baixas automáticas e linhas do extrato pendentes de conciliar.',
         N'SIS.SIS_Saude_Diaria_Processar', 'SIS', 'DIARIA', 0, '07:30', '', 0, 10),
        ('DOCUMENTO_AVISO', N'Documentos: notas que faltam e anexos a vencer',
         N'Avisa por e-mail (FIN_DOCS_AVISO_GRUPO) as contas a pagar perto de vencer sem nota fiscal (FIN_PEND_SEM_NF_DIAS) e os documentos anexados com a validade vencida ou perto de vencer (FIN_DOCS_VALIDADE_DIAS). Só manda quando há algo.',
         N'FIN.FIN_Documento_Aviso_Processar', 'FIN', 'DIARIA', 0, '07:20', '', 0, 10),
        ('BOLETO_CREDITO_BAIXAR', N'Boletos: baixar os pagos na data do crédito',
         N'Baixa no contas a receber os boletos pagos que já vieram no retorno do banco e esperavam a data do crédito. O que não puder ser baixado continua pendente no retorno, com o motivo.',
         N'COBR.COBR_Retorno_Credito_Processar', 'COBR', 'DIARIA', 0, '05:50', '', 0, 10)
     ) v (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, MODULO, FREQUENCIA, INTERVALO, HORARIO, DIAS, DIA_MES, LIMITE)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Rotina r WHERE r.CODIGO = v.CODIGO);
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

PRINT N'Pacote b4c concluído sem erro.';
GO

SET NOEXEC OFF;
GO
