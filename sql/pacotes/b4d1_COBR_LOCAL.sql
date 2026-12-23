/*******************************************************************************
  Pacote      : B4d1 - boleto Sicredi, retorno CNAB 240: pagamento de boleto emitido fora do SisCMJ, com sugestao da parcela (COBR_Retorno_De_Fora_Listar, COBR_Retorno_De_Fora_Baixar); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b4c ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B4d1_Homologacao_Retorno_De_Fora.sql, B4c, B4b, B4a, B1c e 04g4.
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
                Pagamento de boleto de fora (ACAO DE_FORA): ID_PARCELA = a parcela que a pessoa escolheu;
                ID_BAIXA = a baixa gerada ou, se o dinheiro já tinha entrado pelo extrato, a que já
                existia (SITUACAO INFORMATIVO). Estornar a baixa devolve o item para PENDENTE.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (23/12/2026) - B4b: SITUACAO.
    v1.2 (23/12/2026) - B4c: ID_BAIXA.
    v1.3 (23/12/2026) - B4d1: ID_PARCELA (boleto de fora) e índice por ID_BAIXA.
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

IF COL_LENGTH(N'COBR.Retorno_Item', N'ID_PARCELA') IS NULL
    ALTER TABLE [COBR].[Retorno_Item] ADD ID_PARCELA BIGINT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[COBR].[Retorno_Item]') AND i.name = N'IX_Retorno_Item_BAIXA')
    CREATE INDEX IX_Retorno_Item_BAIXA ON [COBR].[Retorno_Item] (ID_BAIXA) WHERE ID_BAIXA IS NOT NULL;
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
                  PAGO_DUAS_VEZES   já recebida de outra forma, ou por outro pagamento do retorno (a baixa
                                    que já pertence a um item do retorno nunca é este dinheiro)
                  SALDO_DIFERENTE   o saldo não é mais o valor do boleto
                ID_BAIXA = a baixa que já existe, só em JA_BAIXADA.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4c), com as regras que estavam na fn_COBR_Retorno_Titulos.
    v1.1 (23/12/2026) - B4d1: baixa que veio de outro pagamento do retorno = PAGO_DUAS_VEZES; ID_BAIXA.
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
    SELECT TOP (1) CAST(q.ACAO AS VARCHAR(15)) AS ACAO, CAST(q.CODIGO AS VARCHAR(40)) AS CODIGO, CAST(q.TEXTO AS NVARCHAR(400)) AS TEXTO, CAST(q.AVISO AS NVARCHAR(400)) AS AVISO,
           CASE WHEN q.CODIGO = 'JA_BAIXADA' THEN f.ID_BAIXA END AS ID_BAIXA
    FROM (SELECT 1 AS UMA) u
    LEFT JOIN FIN.Parcela p    ON p.ID_PARCELA = @IdParcela
    LEFT JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
    OUTER APPLY
    (
        -- o recebimento que já existe na parcela: primeiro o que parece ser este mesmo dinheiro
        SELECT TOP (1) x.ID_BAIXA, x.DT_PAGAMENTO, x.VALOR_LIQUIDO, x.FORMA, i.IGUAL, d.DE_RETORNO
        FROM FIN.fn_FIN_Parcela_Baixa_Viva(@IdParcela) v
        INNER JOIN FIN.Baixa x ON x.ID_BAIXA = v.ID_BAIXA
        CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item r WHERE r.ID_BAIXA = x.ID_BAIXA) THEN 1 ELSE 0 END AS DE_RETORNO) d
        CROSS APPLY (SELECT CASE WHEN d.DE_RETORNO = 0 AND x.ID_CONTA = @IdConta AND x.VALOR_LIQUIDO = @ValorPago AND ABS(DATEDIFF(DAY, x.DT_PAGAMENTO, @DtCredito)) <= @Dias THEN 1 ELSE 0 END AS IGUAL) i
        ORDER BY i.IGUAL DESC, d.DE_RETORNO, CASE x.FORMA WHEN 'BOLETO' THEN 0 ELSE 1 END, x.ID_BAIXA DESC
    ) f
    CROSS APPLY
    (VALUES
        (1, CASE WHEN p.ID_PARCELA IS NULL OR p.SITUACAO = 'CANCELADA' OR l.SITUACAO <> 'ATIVO' OR l.ATIVO = 0 OR l.DT_EXCLUSAO IS NOT NULL THEN 1 ELSE 0 END, 'CONFERIR', 'PARCELA_INVALIDA',
            N' A parcela deste boleto não existe mais ou está cancelada.', N''),
        (2, CASE WHEN p.SALDO <= 0 AND f.DT_PAGAMENTO IS NOT NULL AND (f.IGUAL = 1 OR (f.FORMA = 'BOLETO' AND f.DE_RETORNO = 0)) THEN 1 ELSE 0 END, 'INFORMAR', 'JA_BAIXADA',
            N' A parcela já está baixada em ' + CONVERT(NVARCHAR(10), f.DT_PAGAMENTO, 103) + N': não baixa de novo.',
            CASE WHEN f.IGUAL = 0 THEN N'A baixa que existe tem conta, data ou valor diferente (R$ ' + FORMAT(f.VALOR_LIQUIDO, 'N2', 'pt-BR') + N'): confira.' ELSE N'' END),
        (3, CASE WHEN p.SALDO <= 0 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' A parcela já tinha sido recebida ' + CASE WHEN f.DE_RETORNO = 1 THEN N'por outro boleto' ELSE N'de outra forma' END + N': o cliente pode ter pago duas vezes.', N''),
        (4, CASE WHEN p.SALDO <> @ValorBoleto THEN 1 ELSE 0 END, 'CONFERIR', 'SALDO_DIFERENTE', N' O saldo da parcela (R$ ' + FORMAT(ISNULL(p.SALDO, 0), 'N2', 'pt-BR') + N') é diferente do valor do boleto.', N''),
        (5, 1, '', '', N'', N'')
    ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
    WHERE q.VALE = 1
    ORDER BY q.ORDEM
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_De_Fora_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_De_Fora_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : O pagamento de boleto emitido fora do SisCMJ pode ser baixado? Regra única (B4d1), para
                a lista e para a baixa. Mesmas regras de valor e data da fn_COBR_Retorno_Titulos.
                Devolve 1 linha se o item existe. CODIGO vazio = pode escolher a parcela. Senão:
                NAO_PENDENTE, HOMOLOGACAO, VALOR_NAO_FECHA, SEM_DATA, ACRESCIMO_SEM_ATRASO,
                PAGO_DUAS_VEZES (o mesmo número já foi resolvido em outro retorno), CREDITO_FUTURO.
                MULTA e JUROS: o banco manda um valor só; multa até o percentual do convênio (vazio =
                parâmetro FIN_BAIXA_MULTA_PERC) e o resto é juros.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_De_Fora_Item] (@IdRetornoItem BIGINT, @Hoje DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, r.NUMERO, r.ID_CONVENIO, c.ID_CONTA, c.ID_EMPRESA, i.NOSSO_NUMERO,
           CAST(CASE WHEN LEN(i.NOSSO_NUMERO) = 9 THEN LEFT(i.NOSSO_NUMERO, 2) + '/' + SUBSTRING(i.NOSSO_NUMERO, 3, 6) + '-' + RIGHT(i.NOSSO_NUMERO, 1) ELSE i.NOSSO_NUMERO END AS VARCHAR(20)) AS NOSSO_NUMERO_TEXTO,
           i.PAGADOR_NOME, i.PAGADOR_CPF_CNPJ, i.DT_VENCIMENTO, i.VALOR, i.ACRESCIMO, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO,
           m.MULTA, CAST(i.ACRESCIMO - m.MULTA AS DECIMAL(18,2)) AS JUROS,
           CAST(q.CODIGO AS VARCHAR(40)) AS CODIGO, CAST(q.TEXTO AS NVARCHAR(400)) AS TEXTO
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO
    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
    INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
    CROSS APPLY (SELECT CAST(ROUND(i.VALOR * ISNULL(v.MULTA_PERC, SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC')) / 100.0, 2) AS DECIMAL(18,2)) AS CHEIA) h
    CROSS APPLY (SELECT CASE WHEN i.ACRESCIMO < h.CHEIA THEN i.ACRESCIMO ELSE h.CHEIA END AS MULTA) m
    CROSS APPLY
    (
        SELECT TOP (1) x.CODIGO, x.TEXTO
        FROM (VALUES
            (1, CASE WHEN i.ACAO <> 'DE_FORA' OR i.SITUACAO <> 'PENDENTE' OR i.VALOR_PAGO <= 0 OR NOT EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() t WHERE t.CODIGO = i.MOVIMENTO AND t.ACAO = 'PAGAR') THEN 1 ELSE 0 END,
                'NAO_PENDENTE', N'Este pagamento não está esperando a escolha da parcela.'),
            (2, CAST(r.HOMOLOGACAO AS INT), 'HOMOLOGACAO', N'É boleto de homologação: não gera baixa.'),
            (3, CASE WHEN i.DESCONTO <> 0 OR i.ABATIMENTO <> 0 OR i.IOF <> 0 OR i.OUTRAS_DESPESAS <> 0 OR i.OUTROS_CREDITOS <> 0
                          OR i.VALOR_PAGO <> i.VALOR + i.ACRESCIMO OR i.VALOR_LIQUIDO <> i.VALOR_PAGO THEN 1 ELSE 0 END,
                'VALOR_NAO_FECHA', N'O valor pago não fecha com o valor do boleto mais juros e multa.'),
            (4, CASE WHEN i.DT_CREDITO IS NULL OR i.DT_OCORRENCIA IS NULL THEN 1 ELSE 0 END, 'SEM_DATA', N'O banco não informou a data do pagamento ou do crédito.'),
            (5, CASE WHEN i.ACRESCIMO > 0 AND i.DT_OCORRENCIA <= i.DT_VENCIMENTO THEN 1 ELSE 0 END, 'ACRESCIMO_SEM_ATRASO', N'O banco cobrou juros ou multa de boleto pago em dia.'),
            (6, CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item o INNER JOIN COBR.Retorno s ON s.ID_RETORNO = o.ID_RETORNO
                                  WHERE s.ID_CONVENIO = r.ID_CONVENIO AND s.HOMOLOGACAO = 0 AND o.NOSSO_NUMERO = i.NOSSO_NUMERO AND o.ID_RETORNO_ITEM <> i.ID_RETORNO_ITEM
                                    AND o.ACAO = 'DE_FORA' AND o.ID_PARCELA IS NOT NULL) THEN 1 ELSE 0 END,
                'PAGO_DUAS_VEZES', N'O banco já tinha informado um pagamento deste boleto: o cliente pode ter pago duas vezes.'),
            (7, CASE WHEN i.DT_CREDITO > @Hoje THEN 1 ELSE 0 END, 'CREDITO_FUTURO', N'O crédito só cai em ' + CONVERT(NVARCHAR(10), i.DT_CREDITO, 103) + N': escolha a parcela a partir dessa data.'),
            (9, 1, '', N'')
        ) x (ORDEM, VALE, CODIGO, TEXTO)
        WHERE x.VALE = 1 ORDER BY x.ORDEM
    ) q
    WHERE i.ID_RETORNO_ITEM = @IdRetornoItem
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_De_Fora_Parcelas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_De_Fora_Parcelas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas a receber que podem ser as de um boleto emitido fora do SisCMJ (B4d1, regra 7:
                sugere por CPF/CNPJ, valor e vencimento, e a pessoa confirma). Só da empresa do convênio.
                @IdParcela vazio = as possíveis: do mesmo cliente com o mesmo valor ou vencimento
                próximo; de outro cliente (ou sem CPF/CNPJ no cadastro) só com valor e vencimento iguais
                aos do boleto; e as já recebidas que parecem este mesmo dinheiro (entrou pelo extrato).
                @IdParcela preenchido = só ela, sem filtro, para conferir a escolha da pessoa.
                CODIGO, TEXTO, AVISO e ID_BAIXA: fn_COBR_Retorno_Parcela. PODE = 1: pode escolher.
                PONTOS: mesmo cliente 100, valor aceito 50, vencimento até 30. @Dias = tolerância
                (parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_De_Fora_Parcelas] (@IdRetornoItem BIGINT, @IdParcela BIGINT, @Dias INT)
RETURNS TABLE
AS
RETURN
(
    SELECT p.ID_PARCELA, p.ID_LANCAMENTO, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.VALOR, p.SALDO, l.ID_PESSOA, CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)) AS CLIENTE, l.HISTORICO,
           CAST(k.MESMO AS BIT) AS MESMO_CLIENTE, k.DIAS, g.CODIGO, g.TEXTO, g.AVISO, g.ID_BAIXA, CAST(w.PODE AS BIT) AS PODE,
           100 * k.MESMO + 50 * w.PODE + CASE WHEN k.DIAS = 0 THEN 30 WHEN k.DIAS < 20 THEN 20 - k.DIAS ELSE 0 END AS PONTOS
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r   ON r.ID_RETORNO = i.ID_RETORNO
    INNER JOIN COBR.Convenio v  ON v.ID_CONVENIO = r.ID_CONVENIO
    INNER JOIN BANCO.Conta c    ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN FIN.Lancamento l ON l.ID_EMPRESA = c.ID_EMPRESA AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0
    INNER JOIN FIN.Parcela p    ON p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA'
    LEFT  JOIN CAD.Pessoa pe    ON pe.ID_PESSOA = l.ID_PESSOA
    CROSS APPLY (SELECT CASE WHEN i.PAGADOR_CPF_CNPJ <> '' AND pe.CPF_CNPJ = i.PAGADOR_CPF_CNPJ THEN 1 ELSE 0 END AS MESMO, ISNULL(ABS(DATEDIFF(DAY, i.DT_VENCIMENTO, p.DT_VENCIMENTO)), 9999) AS DIAS) k
    CROSS APPLY COBR.fn_COBR_Retorno_Parcela(p.ID_PARCELA, c.ID_CONTA, i.VALOR, i.VALOR_PAGO, i.DT_CREDITO, @Dias) g
    CROSS APPLY (SELECT CASE WHEN g.CODIGO IN ('', 'JA_BAIXADA') THEN 1 ELSE 0 END AS PODE) w
    WHERE i.ID_RETORNO_ITEM = @IdRetornoItem
      AND (p.ID_PARCELA = @IdParcela
           OR (@IdParcela IS NULL
               AND (   (p.SALDO > 0 AND k.MESMO = 1 AND (p.SALDO = i.VALOR OR k.DIAS <= @Dias))
                    OR (p.SALDO = i.VALOR AND k.DIAS = 0)
                    OR (p.SALDO <= 0 AND (k.MESMO = 1 OR k.DIAS <= @Dias)
                        AND EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_PARCELA = p.ID_PARCELA AND x.ID_CONTA = c.ID_CONTA AND x.VALOR_LIQUIDO = i.VALOR_PAGO)
                        AND g.CODIGO = 'JA_BAIXADA' AND g.AVISO = N''))))
);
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
                O mesmo vale para o boleto de fora do SisCMJ (COBR_Retorno_De_Fora_Baixar).
                Estornar a baixa não reativa o boleto, mas devolve para PENDENTE o pagamento de
                boleto de fora ligado a ela: a pessoa pode escolher a parcela certa.
                Automação de integridade: erro registra e relança (regra 18).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1c).
    v1.1 (23/12/2026) - B4c: outro boleto da parcela paga pelo retorno do banco.
    v1.2 (23/12/2026) - B4d1: boleto de fora (baixa e estorno).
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

    IF NOT EXISTS (SELECT 1 FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NOT NULL OR i.VALOR_PRINCIPAL > 0) RETURN;

    BEGIN TRY
        UPDATE r
           SET r.SITUACAO = 'PENDENTE', r.CODIGO = '', r.ID_PARCELA = NULL, r.ID_BAIXA = NULL,
               r.MENSAGEM = N'Boleto emitido fora do SisCMJ. A baixa foi estornada: escolha a parcela de novo.',
               r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = i.USUARIO_CRIACAO
        FROM COBR.Retorno_Item r INNER JOIN inserted i ON i.ID_BAIXA_ESTORNADA = r.ID_BAIXA
        WHERE r.ACAO = 'DE_FORA';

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
                                                    AND i.ACAO = 'PAGAR' AND i.SITUACAO = 'PENDENTE' AND i.CODIGO = '')
                                      -- boleto de fora: a parcela só fica no item PENDENTE durante a baixa dele
                                      OR x.PELO_BOLETO = 1 AND EXISTS (SELECT 1 FROM COBR.Retorno_Item f WHERE f.ID_PARCELA = b.ID_PARCELA AND f.ACAO = 'DE_FORA' AND f.SITUACAO = 'PENDENTE') THEN 1 ELSE 0 END AS OUTRO) r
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_De_Fora_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_De_Fora_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Pagamentos de boletos emitidos fora do SisCMJ que esperam a escolha da parcela (B4d1).
                @IdRetorno vazio = todos. CODIGO e MENSAGEM vazios = pode escolher.
                ID_PARCELA_SUGERIDA: a mais provável; vazia se nenhuma serve ou se há empate (a pessoa
                olha a lista). A sugestão nunca baixa sozinha.
                PARCELAS (JSON, até 20): idParcela, idLancamento, parcela, qtdParcelas, vencimento, saldo,
                cliente, historico, mesmoCliente, jaRecebida, pode, motivo.
                Permissão: IMPORTAR em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_De_Fora_Listar]
    @IdUsuario  INT,
    @IdRetorno  BIGINT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Retorno_De_Fora_Listar]';
    DECLARE @Hoje     DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Dias     INT  = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Pode     BIT  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR');

    BEGIN TRY
        DROP TABLE IF EXISTS #DfItem; DROP TABLE IF EXISTS #DfParcela;
        SELECT f.* INTO #DfItem
        FROM COBR.Retorno_Item i CROSS APPLY COBR.fn_COBR_Retorno_De_Fora_Item(i.ID_RETORNO_ITEM, @Hoje) f
        WHERE @Pode = 1 AND i.ACAO = 'DE_FORA' AND i.SITUACAO = 'PENDENTE' AND (@IdRetorno IS NULL OR i.ID_RETORNO = @IdRetorno);

        SELECT i.ID_RETORNO_ITEM AS ID_ITEM, p.*, ROW_NUMBER() OVER (PARTITION BY i.ID_RETORNO_ITEM ORDER BY p.PONTOS DESC, p.DT_VENCIMENTO, p.ID_PARCELA) AS ORDEM,
               COUNT(*) OVER (PARTITION BY i.ID_RETORNO_ITEM, p.PONTOS) AS EMPATE
        INTO #DfParcela
        FROM #DfItem i CROSS APPLY COBR.fn_COBR_Retorno_De_Fora_Parcelas(i.ID_RETORNO_ITEM, NULL, @Dias) p;

        SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, i.NUMERO AS RETORNO, e.RAZAO_SOCIAL AS EMPRESA, i.NOSSO_NUMERO_TEXTO AS NOSSO_NUMERO, i.PAGADOR_NOME AS CLIENTE, i.PAGADOR_CPF_CNPJ AS CPF_CNPJ, i.DT_VENCIMENTO,
               i.VALOR, i.MULTA, i.JUROS, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO, i.CODIGO, i.TEXTO AS MENSAGEM,
               (SELECT p.ID_PARCELA FROM #DfParcela p WHERE p.ID_ITEM = i.ID_RETORNO_ITEM AND p.ORDEM = 1 AND p.EMPATE = 1 AND p.PODE = 1) AS ID_PARCELA_SUGERIDA,
               CAST(ISNULL((SELECT p.ID_PARCELA AS idParcela, p.ID_LANCAMENTO AS idLancamento, p.NUMERO AS parcela, p.QTD_PARCELAS AS qtdParcelas, p.DT_VENCIMENTO AS vencimento, p.SALDO AS saldo, p.CLIENTE AS cliente,
                                   p.HISTORICO AS historico, p.MESMO_CLIENTE AS mesmoCliente, CAST(CASE WHEN p.CODIGO = 'JA_BAIXADA' THEN 1 ELSE 0 END AS BIT) AS jaRecebida, p.PODE AS pode, LTRIM(p.TEXTO) AS motivo
                            FROM #DfParcela p WHERE p.ID_ITEM = i.ID_RETORNO_ITEM AND p.ORDEM <= 20 ORDER BY p.ORDEM FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS PARCELAS
        FROM #DfItem i INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = i.ID_EMPRESA
        ORDER BY i.DT_CREDITO, i.ID_RETORNO_ITEM;
        DROP TABLE IF EXISTS #DfItem; DROP TABLE IF EXISTS #DfParcela;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Listar', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            DROP TABLE IF EXISTS #DfItem; DROP TABLE IF EXISTS #DfParcela;
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_De_Fora_Baixar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_De_Fora_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Baixa o pagamento de UM boleto emitido fora do SisCMJ na parcela que a pessoa escolheu
                (B4d1, regra 7 aprovada pelo Celso em 23/12/2026). Mesma baixa do boleto do SisCMJ:
                FIN.FIN_Baixa_Gravar na data do crédito, conta do convênio, forma BOLETO, multa e juros
                do banco, documento = nosso número. O item vira APLICADO com ID_PARCELA e ID_BAIXA.
                Parcela já recebida com este mesmo dinheiro (entrou pelo extrato): não baixa de novo, só
                liga o item à baixa que existe (INFORMATIVO).
                Não aceita: parcela de outra empresa, saldo diferente do valor do boleto, paga duas vezes.
                AVISO preenchido (outro cliente, outro vencimento, boleto do SisCMJ valendo...): grava só
                com @Confirmado = 1; sem isso devolve PENDENTE = 1. O que o financeiro só aceita com
                justificativa sai com @Motivo.
                Errou a parcela: estornar a baixa devolve o pagamento para a lista (tg_FIN_Baixa_Boleto).
                @SomenteConferir = 1: prévia. Usa INSERT ... EXEC por dentro: outra procedure ou teste
                chama com @SemResultado = 1 e as saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, AVISO, PENDENTE, ID_BAIXA, ID_LANCAMENTO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_De_Fora_Baixar]
    @IdUsuario        INT,
    @IdRetornoItem    BIGINT,
    @IdParcela        BIGINT,
    @Confirmado       BIT            = 0,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @AvisoSaida       NVARCHAR(400)  = NULL OUTPUT,
    @PendenteSaida    BIT            = NULL OUTPUT,
    @IdBaixaSaida     BIGINT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_De_Fora_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0, @Pendente BIT = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Aviso        NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO';
    DECLARE @Trava        BIGINT;
    DECLARE @IdConta      INT, @IdBaixa BIGINT, @IdLancamento BIGINT, @Credito DATE, @Pago DECIMAL(18,2);
    DECLARE @Codigo       VARCHAR(40), @Itens NVARCHAR(MAX), @Documento NVARCHAR(40), @Obs NVARCHAR(400), @Parcela NVARCHAR(300);

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #DbBaixa;
    CREATE TABLE #DbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION DbBaixar;

        -- mesma ordem do sistema: parcela, boleto, item
        SET @EtapaAtual = 'Travar';
        SELECT @Trava = p.ID_PARCELA FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA = @IdParcela;
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_PARCELA = @IdParcela;
        SELECT @Trava = i.ID_RETORNO_ITEM FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;

        SET @EtapaAtual = 'Conferir o pagamento';
        SELECT @Mensagem = f.TEXTO, @IdConta = f.ID_CONTA, @Credito = f.DT_CREDITO, @Pago = f.VALOR_PAGO, @Documento = f.NOSSO_NUMERO_TEXTO,
               @Itens = (SELECT @IdParcela AS idParcela, f.VALOR AS principal, f.MULTA AS multa, f.JUROS AS juros FOR JSON PATH),
               @Obs = N'Boleto ' + f.NOSSO_NUMERO_TEXTO + N' (de fora do SisCMJ), retorno nº ' + CONVERT(NVARCHAR(10), f.NUMERO) + ISNULL(N', pago em ' + CONVERT(NVARCHAR(10), f.DT_OCORRENCIA, 103), N'') + N'.'
        FROM COBR.fn_COBR_Retorno_De_Fora_Item(@IdRetornoItem, @Hoje) f;
        IF @IdConta IS NULL SET @Mensagem = N'Pagamento não encontrado no retorno do banco.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Conferir a parcela';
            SELECT @Codigo = p.CODIGO, @IdLancamento = p.ID_LANCAMENTO, @IdBaixa = p.ID_BAIXA,
                   @Parcela = p.CLIENTE + N', parcela ' + CONVERT(NVARCHAR(5), p.NUMERO) + N'/' + CONVERT(NVARCHAR(5), p.QTD_PARCELAS),
                   @Mensagem = CASE WHEN p.PODE = 0 THEN LTRIM(p.TEXTO) ELSE N'' END,
                   @Aviso = LEFT(LTRIM(CASE WHEN p.MESMO_CLIENTE = 0 THEN CASE WHEN ISNULL(c.CPF_CNPJ, '') = '' THEN N'O cliente da parcela está sem CPF/CNPJ no cadastro: confira se é ' + i.PAGADOR_NOME + N'.'
                                                                             ELSE N'O boleto foi pago em nome de ' + i.PAGADOR_NOME + N', e a parcela é de ' + p.CLIENTE + N'.' END ELSE N'' END
                                 + CASE WHEN p.DIAS > @Dias THEN N' O vencimento do boleto (' + ISNULL(CONVERT(NVARCHAR(10), i.DT_VENCIMENTO, 103), N'sem data') + N') é diferente do da parcela (' + CONVERT(NVARCHAR(10), p.DT_VENCIMENTO, 103) + N').' ELSE N'' END
                                 + CASE WHEN p.CODIGO = '' AND EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
                                        THEN N' A parcela tem um boleto do SisCMJ valendo: ele será cancelado ou irá para o pedido de baixa.' ELSE N'' END
                                 + CASE WHEN p.AVISO <> N'' THEN N' ' + p.AVISO ELSE N'' END), 400)
            FROM COBR.fn_COBR_Retorno_De_Fora_Parcelas(@IdRetornoItem, @IdParcela, @Dias) p
            INNER JOIN COBR.Retorno_Item i ON i.ID_RETORNO_ITEM = @IdRetornoItem
            LEFT JOIN CAD.Pessoa c ON c.ID_PESSOA = p.ID_PESSOA;
            IF @IdLancamento IS NULL SET @Mensagem = N'Escolha uma parcela a receber, em ordem, da mesma empresa do boleto.';
        END;

        IF @Mensagem = N'' AND @Codigo = ''
        BEGIN
            SET @EtapaAtual = 'Conferir a baixa';
            INSERT INTO #DbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
            IF NOT EXISTS (SELECT 1 FROM #DbBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                SET @Mensagem = ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #DbBaixa x), N'A baixa foi recusada.');
        END;

        IF @Mensagem <> N'' SET @IdBaixa = NULL;
        ELSE IF @SomenteConferir = 1 OR (@Aviso <> N'' AND @Confirmado = 0)
        BEGIN
            SELECT @Sucesso = @SomenteConferir, @Pendente = CASE WHEN @Aviso <> N'' AND @Confirmado = 0 THEN 1 ELSE 0 END;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira o aviso antes de confirmar.'
                                 WHEN @Codigo = 'JA_BAIXADA' THEN N'Este dinheiro já está baixado na parcela: o pagamento só será ligado a ela.' ELSE N'Pronto para baixar.' END;
            SET @IdBaixa = NULL;
        END
        ELSE IF @Codigo = 'JA_BAIXADA'
        BEGIN
            SET @EtapaAtual = 'Ligar à baixa que existe';
            UPDATE COBR.Retorno_Item SET SITUACAO = 'INFORMATIVO', CODIGO = 'JA_BAIXADA', MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. Já estava baixado: ' + @Parcela + N'.', 400), ID_PARCELA = @IdParcela, ID_BAIXA = @IdBaixa,
                                         DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Sucesso = 1, @Mensagem = LEFT(N'Já estava baixado. O pagamento foi ligado a ' + @Parcela + N'.', 400);
        END
        ELSE
        BEGIN
            SET @EtapaAtual = 'Baixar';
            -- a parcela no item ainda PENDENTE diz à tg_FIN_Baixa_Boleto que quem pagou foi o boleto de fora
            UPDATE COBR.Retorno_Item SET ID_PARCELA = @IdParcela WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            DELETE FROM #DbBaixa;
            INSERT INTO #DbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
            SELECT TOP (1) @IdBaixa = x.ID FROM #DbBaixa x WHERE x.SUCESSO = 1;
            IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND b.VALOR_LIQUIDO = @Pago AND b.DT_PAGAMENTO = @Credito)
                THROW 50001, N'A baixa do boleto de fora não ficou gravada como o banco informou.', 1;
            UPDATE COBR.Retorno_Item SET SITUACAO = 'APLICADO', CODIGO = '', MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N': ' + @Parcela + N'.', 400), ID_BAIXA = @IdBaixa,
                                         DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Sucesso = 1, @Mensagem = LEFT(N'Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N': ' + @Parcela + N', R$ ' + FORMAT(@Pago, 'N2', 'pt-BR') + N'.', 400);
        END;
        IF @TranEntrada = 0 COMMIT TRANSACTION;   -- na recusa e na prévia, nada foi gravado
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @AvisoSaida = @Aviso, @PendenteSaida = @Pendente, @IdBaixaSaida = @IdBaixa;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @Aviso AS AVISO, @Pendente AS PENDENTE, @IdBaixa AS ID_BAIXA, @IdLancamento AS ID_LANCAMENTO;
        DROP TABLE IF EXISTS #DbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION DbBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #DbBaixa;
        SELECT @SucessoSaida = 0, @AvisoSaida = N'', @PendenteSaida = 0, @IdBaixaSaida = NULL,
               @MensagemSaida = N'Não foi possível baixar o boleto. Nada mudou; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(N'' AS NVARCHAR(400)) AS AVISO, CAST(0 AS BIT) AS PENDENTE, CAST(NULL AS BIGINT) AS ID_BAIXA, CAST(NULL AS BIGINT) AS ID_LANCAMENTO;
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

PRINT N'Pacote b4d1 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
