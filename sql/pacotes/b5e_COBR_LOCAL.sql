/*******************************************************************************
  Pacote      : B5e - tela Boletos: janela Retorno (Retorno_Item v1.4, fn_COBR_Retorno_Item_Regras, COBR_Retorno_Listar, COBR_Retorno_Item_Listar, COBR_Retorno_Item_Resolver, COBR_Retorno_De_Fora_Buscar, COBR_Retorno_De_Fora_Listar v1.1, fn_COBR_Retorno_De_Fora_Parcelas v1.1, fn_COBR_Boleto_Pago_Pendente v1.1); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b5d ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B5e_Homologacao_Retorno_Tela.sql, B4a a B4d1, B5c1, B5c2, P50b2a e as telas (com o rodar.cmd reaberto).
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
                DT_RESOLVIDO preenchida = alguém deu por resolvido (COBR_Retorno_Item_Resolver): SITUACAO
                INFORMATIVO, com o motivo. Reabrir limpa os três campos (o antes fica na auditoria).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (23/12/2026) - B4b: SITUACAO.
    v1.2 (23/12/2026) - B4c: ID_BAIXA.
    v1.3 (23/12/2026) - B4d1: ID_PARCELA (boleto de fora) e índice por ID_BAIXA.
    v1.4 (23/12/2026) - B5e: MOTIVO_RESOLVIDO, DT_RESOLVIDO e USUARIO_RESOLVIDO.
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

IF COL_LENGTH(N'COBR.Retorno_Item', N'DT_RESOLVIDO') IS NULL
    ALTER TABLE [COBR].[Retorno_Item] ADD
        MOTIVO_RESOLVIDO   NVARCHAR(400)  NOT NULL CONSTRAINT DF_Retorno_Item_MOTIVO_RESOLVIDO  DEFAULT (N''),
        DT_RESOLVIDO       DATETIME2(0)   NULL,
        USUARIO_RESOLVIDO  NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_Item_USUARIO_RESOLVIDO DEFAULT (N'');
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Boleto_Pago_Pendente.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Pago_Pendente]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Boleto que o banco já informou como pago e que ainda não baixou no contas a
                receber (retorno gravado, pagamento pendente): TEXTO diz por quê (crédito
                futuro ou o motivo da recusa). Sem linha = não há pagamento pendente. Regra
                única da lista, do resumo e da ficha; evita cobrar ou reimprimir boleto pago.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5c1).
    v1.1 (23/12/2026) - B5e: conta também o pagamento que ficou para conferir (CONFERIR), menos o
                        pago em dobro: o boleto já está encerrado, e a pendência fica no retorno.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Pago_Pendente] (@IdBoleto BIGINT)
RETURNS TABLE
AS
RETURN
(
    SELECT TOP (1) CAST(LEFT(N'O banco já informou o pagamento. '
                  + CASE WHEN i.MENSAGEM <> N'' THEN i.MENSAGEM
                         WHEN i.DT_CREDITO IS NOT NULL THEN N'Falta baixar: crédito em ' + CONVERT(NVARCHAR(10), i.DT_CREDITO, 103) + N'.'
                         ELSE N'Falta baixar no contas a receber.' END, 400) AS NVARCHAR(400)) AS TEXTO
    FROM COBR.Retorno_Item i
    WHERE i.ID_BOLETO = @IdBoleto AND i.SITUACAO = 'PENDENTE'
      AND (i.ACAO = 'PAGAR' OR (i.ACAO = 'CONFERIR' AND i.CODIGO <> 'PAGO_DUAS_VEZES' AND i.VALOR_PAGO > 0 AND EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() m WHERE m.CODIGO = i.MOVIMENTO AND m.ACAO = 'PAGAR')))
    ORDER BY i.ID_RETORNO_ITEM DESC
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
    v1.1 (23/12/2026) - B5e: DO_SITE, a parcela marcada com este mesmo nosso número (COBR.Boleto_Site),
                        entra na lista e vem primeiro (200 pontos).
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
           CAST(s.MARCA AS BIT) AS DO_SITE,
           200 * s.MARCA + 100 * k.MESMO + 50 * w.PODE + CASE WHEN k.DIAS = 0 THEN 30 WHEN k.DIAS < 20 THEN 20 - k.DIAS ELSE 0 END AS PONTOS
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
    CROSS APPLY (SELECT CASE WHEN i.NOSSO_NUMERO <> '' AND EXISTS (SELECT 1 FROM COBR.Boleto_Site b WHERE b.ID_EMPRESA = c.ID_EMPRESA AND b.NOSSO_NUMERO = i.NOSSO_NUMERO AND b.ID_PARCELA = p.ID_PARCELA AND b.ATIVO = 1) THEN 1 ELSE 0 END AS MARCA) s
    WHERE i.ID_RETORNO_ITEM = @IdRetornoItem
      AND (p.ID_PARCELA = @IdParcela
           OR (@IdParcela IS NULL
               AND (   s.MARCA = 1
                    OR (p.SALDO > 0 AND k.MESMO = 1 AND (p.SALDO = i.VALOR OR k.DIAS <= @Dias))
                    OR (p.SALDO = i.VALOR AND k.DIAS = 0)
                    OR (p.SALDO <= 0 AND (k.MESMO = 1 OR k.DIAS <= @Dias)
                        AND EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_PARCELA = p.ID_PARCELA AND x.ID_CONTA = c.ID_CONTA AND x.VALOR_LIQUIDO = i.VALOR_PAGO)
                        AND g.CODIGO = 'JA_BAIXADA' AND g.AVISO = N''))))
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Retorno_Item_Regras.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Item_Regras]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : O que falta em cada título do retorno e o que a pessoa pode fazer. Regra única (B5e) da
                lista de pendentes, do histórico e do "dar por resolvido".
                TIPO (vazio = nada pendente):
                  DE_FORA   pagamento de boleto emitido fora do SisCMJ: escolher a parcela
                  ESPERA    pago; o crédito ainda não caiu, e a rotina baixa sozinha
                  BAIXAR    pago e ainda não baixado: pode tentar de novo (EXPLICACAO diz por quê)
                  CONFERIR  não fecha: a pessoa resolve e depois dá por resolvido
                PAGO = 1: o banco informou dinheiro recebido. PODE_ESCOLHER: só DE_FORA.
                MOTIVO_RESOLVER vazio = pode dar por resolvido.
                FIM_DO_BOLETO = 1: dar por resolvido encerra o boleto como pago (o banco recebeu por ele). Não
                vale quando os dados do arquivo não são os do boleto.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Item_Regras] (@IdRetornoItem BIGINT, @Hoje DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT i.ID_RETORNO_ITEM, CAST(t.TIPO AS VARCHAR(10)) AS TIPO, CAST(g.PAGO AS BIT) AS PAGO,
           CAST(CASE WHEN t.TIPO = 'DE_FORA' AND f.CODIGO = '' THEN 1 ELSE 0 END AS BIT) AS PODE_ESCOLHER,
           CAST(LEFT(CASE t.TIPO WHEN 'DE_FORA' THEN CASE WHEN f.TEXTO <> N'' THEN f.TEXTO ELSE N'Escolha a parcela que este boleto pagou.' END
                                 WHEN 'ESPERA'  THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), i.DT_CREDITO, 103) + N': a baixa é feita sozinha a partir desse dia.'
                                 WHEN 'BAIXAR'  THEN CASE WHEN i.CODIGO = '' THEN N'Pago no banco, falta baixar no contas a receber.' ELSE i.MENSAGEM END
                                 ELSE i.MENSAGEM + CASE WHEN i.AVISO <> N'' THEN N' ' + i.AVISO ELSE N'' END END, 400) AS NVARCHAR(400)) AS EXPLICACAO,
           CAST(CASE WHEN t.TIPO = '' THEN N'Este título não está pendente.'
                     WHEN t.TIPO = 'ESPERA' OR (t.TIPO = 'BAIXAR' AND i.CODIGO = '') THEN N'Este pagamento ainda vai ser baixado no contas a receber: não precisa dar por resolvido.'
                     ELSE N'' END AS NVARCHAR(400)) AS MOTIVO_RESOLVER,
           CAST(CASE WHEN g.PAGO = 1 AND i.ID_BOLETO IS NOT NULL AND r.HOMOLOGACAO = 0 AND i.CODIGO <> 'DADOS_NAO_BATEM' THEN 1 ELSE 0 END AS BIT) AS FIM_DO_BOLETO
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO
    CROSS APPLY (SELECT CASE WHEN i.VALOR_PAGO > 0 AND EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() m WHERE m.CODIGO = i.MOVIMENTO AND m.ACAO = 'PAGAR') THEN 1 ELSE 0 END AS PAGO) g
    CROSS APPLY (SELECT CASE WHEN i.SITUACAO <> 'PENDENTE' THEN ''
                             WHEN i.ACAO = 'DE_FORA' THEN 'DE_FORA'
                             WHEN i.ACAO = 'PAGAR' AND i.DT_CREDITO > @Hoje THEN 'ESPERA'
                             WHEN i.ACAO = 'PAGAR' THEN 'BAIXAR' ELSE 'CONFERIR' END AS TIPO) t
    OUTER APPLY (SELECT x.CODIGO, x.TEXTO FROM COBR.fn_COBR_Retorno_De_Fora_Item(i.ID_RETORNO_ITEM, @Hoje) x WHERE t.TIPO = 'DE_FORA') f
    WHERE i.ID_RETORNO_ITEM = @IdRetornoItem
);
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
                cliente, historico, mesmoCliente, doSite, jaRecebida, pode, motivo.
                Permissão: IMPORTAR em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
    v1.1 (23/12/2026) - B5e: doSite nas parcelas (marcada com este nosso número).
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
                                   p.HISTORICO AS historico, p.MESMO_CLIENTE AS mesmoCliente, p.DO_SITE AS doSite, CAST(CASE WHEN p.CODIGO = 'JA_BAIXADA' THEN 1 ELSE 0 END AS BIT) AS jaRecebida, p.PODE AS pode, LTRIM(p.TEXTO) AS motivo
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_De_Fora_Buscar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_De_Fora_Buscar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Procura outra parcela para o pagamento de um boleto emitido fora do SisCMJ (B5e), quando a certa
                não está entre as sugeridas. Só parcelas a receber da empresa do boleto.
                @Busca: parte do cliente, do histórico ou do documento; nº do lançamento; CPF ou CNPJ; ou o
                saldo exato. Até 50, primeiro as que podem ser escolhidas; examina as 300 mais próximas do valor e
                do vencimento do boleto. PODE e MOTIVO: as mesmas regras da baixa (fn_COBR_Retorno_De_Fora_Parcelas).
                Não grava nada. Permissão: IMPORTAR em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_De_Fora_Buscar]
    @IdUsuario      INT,
    @IdRetornoItem  BIGINT,
    @Busca          NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_De_Fora_Buscar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Termo      NVARCHAR(100) = LTRIM(RTRIM(ISNULL(@Busca, N'')));
    DECLARE @Dias       INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Parte      NVARCHAR(320), @Numero NVARCHAR(100);
    DECLARE @ValorBusca DECIMAL(18,2), @Valor DECIMAL(18,2);
    DECLARE @Vencimento DATE, @IdEmpresa INT;

    DROP TABLE IF EXISTS #Bu;
    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            THROW 50001, N'Você não tem permissão para importar o retorno do banco.', 1;
        IF LEN(@Termo) < 2
            THROW 50001, N'Digite pelo menos 2 letras ou números para procurar.', 1;
        SELECT @IdEmpresa = c.ID_EMPRESA, @Valor = i.VALOR, @Vencimento = i.DT_VENCIMENTO
        FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA
        WHERE i.ID_RETORNO_ITEM = @IdRetornoItem AND i.ACAO = 'DE_FORA';
        IF @IdEmpresa IS NULL
            THROW 50001, N'Pagamento não encontrado no retorno do banco.', 1;

        SET @Parte = N'%' + REPLACE(REPLACE(REPLACE(@Termo, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @ValorBusca = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Termo, N'.', N''), N',', N'.'));
        SET @Numero = REPLACE(REPLACE(REPLACE(@Termo, N'.', N''), N'-', N''), N'/', N'');

        SET @EtapaAtual = 'Procurar';
        SELECT TOP (300) p.ID_PARCELA
        INTO #Bu
        FROM FIN.Lancamento l
        INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA'
        LEFT JOIN CAD.Pessoa pe  ON pe.ID_PESSOA = l.ID_PESSOA
        WHERE l.ID_EMPRESA = @IdEmpresa AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0
          AND (   pe.NOME     COLLATE Latin1_General_CI_AI LIKE @Parte
               OR l.HISTORICO COLLATE Latin1_General_CI_AI LIKE @Parte
               OR l.DOCUMENTO COLLATE Latin1_General_CI_AI LIKE @Parte
               OR (p.SALDO > 0 AND p.SALDO = @ValorBusca)
               OR l.ID_LANCAMENTO = TRY_CONVERT(BIGINT, @Termo)
               OR (LEN(@Numero) IN (11, 14) AND pe.CPF_CNPJ = @Numero))
        ORDER BY CASE WHEN p.SALDO = @Valor THEN 0 WHEN p.SALDO > 0 THEN 1 ELSE 2 END, ABS(DATEDIFF(DAY, ISNULL(@Vencimento, p.DT_VENCIMENTO), p.DT_VENCIMENTO)), p.ID_PARCELA
        OPTION (RECOMPILE);

        SET @EtapaAtual = 'Resultado';
        SELECT TOP (50) f.ID_PARCELA, f.ID_LANCAMENTO, f.NUMERO, f.QTD_PARCELAS, f.DT_VENCIMENTO, f.SALDO, f.CLIENTE, f.HISTORICO, f.MESMO_CLIENTE, f.DO_SITE,
               CAST(CASE WHEN f.CODIGO = 'JA_BAIXADA' THEN 1 ELSE 0 END AS BIT) AS JA_RECEBIDA, f.PODE, CAST(LTRIM(f.TEXTO) AS NVARCHAR(400)) AS MOTIVO
        FROM #Bu b CROSS APPLY COBR.fn_COBR_Retorno_De_Fora_Parcelas(@IdRetornoItem, b.ID_PARCELA, @Dias) f
        ORDER BY f.PODE DESC, f.PONTOS DESC, f.DIAS, f.ID_PARCELA;
        DROP TABLE IF EXISTS #Bu;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1 DROP TABLE IF EXISTS #Bu;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível procurar as parcelas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Retornos do banco já gravados (B5e), do mais novo para o mais antigo, com a contagem do que
                cada um trouxe. QTD_PENDENTES = títulos que ainda esperam alguém ou a data do crédito.
                VALOR_PAGO = tudo o que o arquivo trouxe como pago, baixado aqui ou não.
                Página do tamanho do parâmetro FIN_LISTA_POR_PAGINA; QTD_TOTAL em cada linha.
                Permissão: VER em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Listar]
    @IdUsuario    INT,
    @IdConvenio   INT = NULL,
    @Pagina       INT = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_Listar]';
    DECLARE @PorPagina  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 50);

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Pagina = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE ISNULL(@Pagina, 1) END;
        SET @PorPagina = CASE WHEN @PorPagina < 1 THEN 50 ELSE @PorPagina END;

        SELECT r.ID_RETORNO, r.ID_CONVENIO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, r.HOMOLOGACAO, r.NUMERO, r.ARQUIVO, r.DT_GERACAO, r.DT_CRIACAO, r.USUARIO_CRIACAO,
               r.QTD_TITULOS, r.VALOR_PAGO, q.QTD_REGISTRADOS, q.QTD_RECUSADOS, q.QTD_BAIXADOS, q.QTD_PAGOS, q.QTD_PENDENTES, p.QTD_TOTAL
        FROM (SELECT x.ID_RETORNO, COUNT(*) OVER () AS QTD_TOTAL
              FROM COBR.Retorno x
              WHERE @IdConvenio IS NULL OR x.ID_CONVENIO = @IdConvenio
              ORDER BY x.ID_RETORNO DESC
              OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY) p
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = p.ID_RETORNO
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        CROSS APPLY (SELECT ISNULL(SUM(CASE WHEN i.ACAO = 'REGISTRAR' THEN 1 ELSE 0 END), 0) AS QTD_REGISTRADOS,
                            ISNULL(SUM(CASE WHEN i.ACAO IN ('RECUSAR', 'RECUSA_PEDIDO') THEN 1 ELSE 0 END), 0) AS QTD_RECUSADOS,
                            ISNULL(SUM(CASE WHEN i.ACAO = 'BAIXAR' THEN 1 ELSE 0 END), 0) AS QTD_BAIXADOS,
                            ISNULL(SUM(CASE WHEN i.VALOR_PAGO > 0 THEN 1 ELSE 0 END), 0) AS QTD_PAGOS,
                            ISNULL(SUM(CASE WHEN i.SITUACAO = 'PENDENTE' THEN 1 ELSE 0 END), 0) AS QTD_PENDENTES
                     FROM COBR.Retorno_Item i WHERE i.ID_RETORNO = r.ID_RETORNO) q
        ORDER BY r.ID_RETORNO DESC;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os retornos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Item_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Item_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Títulos do retorno do banco (B5e). @IdRetorno vazio = os pendentes de todos os retornos;
                preenchido = tudo o que aquele retorno trouxe, com o que foi feito.
                O que falta e o que a pessoa pode fazer: fn_COBR_Retorno_Item_Regras. Quem espera a data do
                crédito vem por último. SALDO_PARCELA = quanto a parcela do boleto ainda tem em aberto.
                Permissão: VER em COBR_BOLETO. PODE_* só com IMPORTAR (baixar e escolher a parcela pedem também
                BAIXAR em FIN_RECEBER).
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Item_Listar]
    @IdUsuario  INT,
    @IdRetorno  BIGINT = NULL,
    @Hoje       DATE   = NULL   -- só para teste
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Retorno_Item_Listar]';
    DECLARE @Importa  BIT = 0, @Baixa BIT = 0;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Hoje = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
        SET @Importa = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR');
        SET @Baixa = CASE WHEN @Importa = 1 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 1 THEN 1 ELSE 0 END;

        SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, r.NUMERO AS RETORNO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, r.HOMOLOGACAO, i.ACAO, i.CODIGO, i.SITUACAO, g.TIPO, g.PAGO,
               CAST(CASE WHEN g.TIPO <> '' THEN g.EXPLICACAO ELSE LEFT(i.MENSAGEM + CASE WHEN i.AVISO <> N'' THEN N' ' + i.AVISO ELSE N'' END, 400) END AS NVARCHAR(400)) AS MENSAGEM,
               i.ID_BOLETO, CAST(COALESCE(b.NOSSO_NUMERO_TEXTO, CASE WHEN LEN(i.NOSSO_NUMERO) = 9 THEN LEFT(i.NOSSO_NUMERO, 2) + '/' + SUBSTRING(i.NOSSO_NUMERO, 3, 6) + '-' + RIGHT(i.NOSSO_NUMERO, 1) ELSE i.NOSSO_NUMERO END) AS VARCHAR(20)) AS NOSSO_NUMERO,
               CAST(COALESCE(b.PAGADOR_NOME, i.PAGADOR_NOME) AS NVARCHAR(150)) AS CLIENTE, b.PARCELA, b.QTD_PARCELAS, i.DT_VENCIMENTO, i.VALOR, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO,
               p.ID_LANCAMENTO, p.SALDO AS SALDO_PARCELA, i.MOTIVO_RESOLVIDO, i.DT_RESOLVIDO, i.USUARIO_RESOLVIDO,
               CAST(CASE WHEN @Baixa = 1 AND g.PODE_ESCOLHER = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_ESCOLHER,
               CAST(CASE WHEN @Baixa = 1 AND g.TIPO = 'BAIXAR' THEN 1 ELSE 0 END AS BIT) AS PODE_BAIXAR,
               CAST(CASE WHEN @Importa = 1 AND g.MOTIVO_RESOLVER = N'' THEN 1 ELSE 0 END AS BIT) AS PODE_RESOLVER,
               CAST(CASE WHEN @Importa = 1 AND i.DT_RESOLVIDO IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS PODE_REABRIR
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        CROSS APPLY COBR.fn_COBR_Retorno_Item_Regras(i.ID_RETORNO_ITEM, @Hoje) g
        LEFT JOIN COBR.Boleto b    ON b.ID_BOLETO = i.ID_BOLETO
        LEFT JOIN FIN.Parcela p    ON p.ID_PARCELA = COALESCE(i.ID_PARCELA, b.ID_PARCELA)
        WHERE (@IdRetorno IS NOT NULL AND i.ID_RETORNO = @IdRetorno) OR (@IdRetorno IS NULL AND i.SITUACAO = 'PENDENTE')
        ORDER BY CASE g.TIPO WHEN 'CONFERIR' THEN 1 WHEN 'DE_FORA' THEN 2 WHEN 'BAIXAR' THEN 3 WHEN 'ESPERA' THEN 4 ELSE 5 END, i.ID_RETORNO, i.LINHA
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os títulos do retorno. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Retorno_Item_Resolver.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Item_Resolver]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Dar por resolvido um título do retorno que o sistema não resolve sozinho (B5e; desenho do B5
                aprovado pelo Celso em 23/12/2026). Tira da lista de pendentes, com motivo obrigatório, quem e
                quando. NÃO baixa nada no contas a receber: se a parcela continua em aberto, a mensagem diz.
                Se o banco recebeu por esse boleto, ele passa a LIQUIDADO, para não ser cobrado nem reimpresso.
                @Reabrir = 1: devolve para os pendentes (o motivo não é pedido). O boleto continua LIQUIDADO.
                Quem pode: fn_COBR_Retorno_Item_Regras. Permissão: IMPORTAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Item_Resolver]
    @IdUsuario      INT,
    @IdRetornoItem  BIGINT,
    @Motivo         NVARCHAR(400) = N'',
    @Reabrir        BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_Item_Resolver]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @IdBoleto   BIGINT, @IdParcela BIGINT, @IdLancamento BIGINT, @Trava BIGINT;
    DECLARE @Saldo      DECIMAL(18,2) = 0;
    DECLARE @Fim        BIT = 0, @Pago BIT = 0;
    DECLARE @Achou      BIT = 0;
    DECLARE @Resolvido  DATETIME2(0);
    DECLARE @Historia   NVARCHAR(400);

    SET @Motivo  = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
    SET @Reabrir = ISNULL(@Reabrir, 0);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Recusa = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF @Reabrir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Escreva o motivo, com pelo menos 5 letras.';

        BEGIN TRANSACTION;
        IF @Recusa = N''
        BEGIN
            -- mesma ordem do sistema: parcela, boleto, item
            SET @EtapaAtual = 'Travar';
            SELECT @IdBoleto = i.ID_BOLETO, @IdParcela = b.ID_PARCELA FROM COBR.Retorno_Item i LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Saldo = CASE WHEN p.SITUACAO = 'CANCELADA' THEN 0 ELSE p.SALDO END, @IdLancamento = p.ID_LANCAMENTO FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA = @IdParcela;
            SELECT @Trava = b.ID_BOLETO FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO = @IdBoleto;
            SELECT @Achou = 1, @Resolvido = i.DT_RESOLVIDO FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;

            SET @EtapaAtual = 'Regras';
            IF @Achou = 0
                SET @Recusa = N'Título não encontrado no retorno do banco.';
            ELSE IF @Reabrir = 1
                SET @Recusa = CASE WHEN @Resolvido IS NULL THEN N'Este título não foi dado por resolvido: não há o que reabrir.' ELSE N'' END;
            ELSE
                SELECT @Recusa = g.MOTIVO_RESOLVER, @Fim = g.FIM_DO_BOLETO, @Pago = g.PAGO,
                       @Historia = LEFT(N'Retorno nº ' + CONVERT(NVARCHAR(10), r.NUMERO) + N': pago' + ISNULL(N' em ' + CONVERT(NVARCHAR(10), i.DT_OCORRENCIA, 103), N'') + N', R$ ' + FORMAT(i.VALOR_PAGO, 'N2', 'pt-BR') + N'. Dado por resolvido: ' + @Motivo, 400)
                FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO CROSS APPLY COBR.fn_COBR_Retorno_Item_Regras(i.ID_RETORNO_ITEM, @Hoje) g
                WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            UPDATE COBR.Retorno_Item
               SET SITUACAO = CASE @Reabrir WHEN 1 THEN 'PENDENTE' ELSE 'INFORMATIVO' END,
                   MOTIVO_RESOLVIDO = CASE @Reabrir WHEN 1 THEN N'' ELSE @Motivo END,
                   DT_RESOLVIDO = CASE @Reabrir WHEN 1 THEN NULL ELSE @Agora END,
                   USUARIO_RESOLVIDO = CASE @Reabrir WHEN 1 THEN N'' ELSE @Usuario END,
                   DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
             WHERE ID_RETORNO_ITEM = @IdRetornoItem;

            IF @Reabrir = 0 AND @Fim = 1
                UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @Historia, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                         WHEN @Reabrir = 1 THEN N'O título voltou para os pendentes.'
                         ELSE N'Dado por resolvido.' + CASE WHEN @Pago = 1 AND @Saldo > 0 THEN N' Atenção: a parcela continua em aberto (R$ ' + FORMAT(@Saldo, 'N2', 'pt-BR') + N') na conta a receber nº ' + CONVERT(NVARCHAR(20), @IdLancamento) + N'.' ELSE N'' END END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRetornoItem AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar. Nada mudou; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRetornoItem AS ID;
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
    v1.3 (23/12/2026) - B5a: boleto feito no site.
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
IF OBJECT_ID(N'[COBR].[Boleto_Site]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Boleto_Site', @Criar = 1;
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
    v1.4 (22/12/2026) - B2b: COB-0001 (Boletos).
    v1.5 (22/12/2026) - B2c: COB-0001 com COBR_BOLETO_PDF_MAX.
    v1.6 (23/12/2026) - B3c: COB-0001 com COBR_REMESSA_HORA_LIMITE.
    v1.7 (23/12/2026) - B4d2a: BCO-0007 com BANCO_CONCILIA_SOMA_MAX.
    v1.8 (23/12/2026) - R27c: FIN-0004 e FIN-0007 com FIN_REAJUSTE_CONTAS_VENDA.
    v1.9 (23/12/2026) - B5b: COB-0002 (Convênios de cobrança).
    v1.10 (23/12/2026) - B5c1: COB-0001 com os parâmetros do menu Saídas.
    v1.11 (23/12/2026) - B5e: COB-0001 com os parâmetros do retorno.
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
        -- Cobrança
        ('COB-0001', 'BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_PDF_MAX COBR_REMESSA_HORA_LIMITE FIN_BAIXA_MULTA_PERC FIN_LISTA_POR_PAGINA '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Boletos
        ('COB-0002', 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC'),   -- Convênios de cobrança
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
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CONTAS_VENDA FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_CONTAS_VENDA FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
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
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_CONCILIA_SOMA_MAX BANCO_EXTRATO_MAX_DIAS '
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

PRINT N'Pacote b5e concluído sem erro.';
GO

SET NOEXEC OFF;
GO
