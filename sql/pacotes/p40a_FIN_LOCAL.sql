/*******************************************************************************
  Pacote      : P40a - renegociacao de parcelas a receber, com juros (FIN.Renegociacao): gravar, desfazer, encargos fixos no reajuste e nas receitas recebidas, parametros 231 e 232; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p09c ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P40a_Homologacao_Renegociacao.sql, P09a, P33a2, R27a, R16, P44e, R1, 04g, 03c, 04f, P50, P50b2a e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/FIN/FIN.Renegociacao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Renegociacao], [FIN].[Renegociacao_Origem] e [FIN].[Renegociacao_Parcela]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Renegociação de parcelas a receber, com juros (P40, desenho
                aprovado pelo Celso em 24/12/2026).
                Renegociacao: um acordo. As parcelas novas ficam num lançamento
                próprio (ID_LANCAMENTO, origem ACORDO). DT_CALCULO: até quando
                contam multa e juros. VALOR_SALDO: o que estava em aberto nas
                parcelas antigas, já com os encargos de uma renegociação
                anterior ainda não pagos (ENCARGOS_ANTERIORES).
                Renegociacao_Origem: cada parcela antiga, encerrada por uma
                baixa só de abatimento, sem dinheiro (ID_BAIXA).
                Renegociacao_Parcela: cada parcela nova. PRINCIPAL é o de quando
                nasceu (o reajuste muda o valor da parcela, não este). ENCARGOS
                é fixo: nunca é reajustado, e é o que as Receitas recebidas
                mostram como juros (fn_FIN_Baixa_Encargo_Acordo).
                SITUACAO: ATIVA ou DESFEITA.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Renegociacao]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Renegociacao]
    (
        ID_RENEGOCIACAO      INT            IDENTITY(1,1) NOT NULL,
        ID_LANCAMENTO        BIGINT         NOT NULL,
        DT_RENEGOCIACAO      DATE           NOT NULL,
        DT_CALCULO           DATE           NOT NULL,
        VALOR_SALDO          DECIMAL(18,2)  NOT NULL,
        ENCARGOS_ANTERIORES  DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_ENC_ANT DEFAULT (0),
        MULTA                DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_MULTA DEFAULT (0),
        JUROS                DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_JUROS DEFAULT (0),
        MULTA_CALCULADA      DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_MULTA_CALC DEFAULT (0),
        JUROS_CALCULADOS     DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_JUROS_CALC DEFAULT (0),
        VALOR_TOTAL          DECIMAL(18,2)  NOT NULL,
        QTD_PARCELAS         SMALLINT       NOT NULL,
        MOTIVO               NVARCHAR(400)  NOT NULL CONSTRAINT DF_Renegociacao_MOTIVO DEFAULT (N''),
        SITUACAO             VARCHAR(10)    NOT NULL CONSTRAINT DF_Renegociacao_SITUACAO DEFAULT ('ATIVA'),
        DT_DESFEITA          DATETIME2(0)   NULL,
        USUARIO_DESFEITA     NVARCHAR(100)  NULL,
        MOTIVO_DESFEITA      NVARCHAR(400)  NOT NULL CONSTRAINT DF_Renegociacao_MOTIVO_DESF DEFAULT (N''),
        ID_LOTE              BIGINT         NULL,
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Renegociacao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Renegociacao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO         DATETIME2(0)   NULL,
        USUARIO_ALTERACAO    NVARCHAR(100)  NULL,
        CONSTRAINT PK_Renegociacao            PRIMARY KEY CLUSTERED (ID_RENEGOCIACAO),
        CONSTRAINT UQ_Renegociacao_LANCAMENTO UNIQUE (ID_LANCAMENTO),
        CONSTRAINT FK_Renegociacao_Lancamento FOREIGN KEY (ID_LANCAMENTO) REFERENCES [FIN].[Lancamento] (ID_LANCAMENTO),
        CONSTRAINT FK_Renegociacao_Lote       FOREIGN KEY (ID_LOTE)       REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Renegociacao_VALORES    CHECK (VALOR_SALDO > 0 AND ENCARGOS_ANTERIORES >= 0 AND MULTA >= 0 AND JUROS >= 0 AND VALOR_TOTAL = VALOR_SALDO + MULTA + JUROS),
        CONSTRAINT CK_Renegociacao_QTD        CHECK (QTD_PARCELAS >= 1),
        CONSTRAINT CK_Renegociacao_SITUACAO   CHECK (SITUACAO IN ('ATIVA', 'DESFEITA'))
    );
END;
GO

IF OBJECT_ID(N'[FIN].[Renegociacao_Origem]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Renegociacao_Origem]
    (
        ID_RENEGOCIACAO_ORIGEM INT           IDENTITY(1,1) NOT NULL,
        ID_RENEGOCIACAO        INT           NOT NULL,
        ID_PARCELA             BIGINT        NOT NULL,
        ID_BAIXA               BIGINT        NOT NULL,
        SALDO                  DECIMAL(18,2) NOT NULL,
        MULTA_CALCULADA        DECIMAL(18,2) NOT NULL CONSTRAINT DF_Renegociacao_Origem_MULTA DEFAULT (0),
        JUROS_CALCULADOS       DECIMAL(18,2) NOT NULL CONSTRAINT DF_Renegociacao_Origem_JUROS DEFAULT (0),
        DIAS_ATRASO            INT           NOT NULL CONSTRAINT DF_Renegociacao_Origem_DIAS DEFAULT (0),
        CONSTRAINT PK_Renegociacao_Origem              PRIMARY KEY CLUSTERED (ID_RENEGOCIACAO_ORIGEM),
        CONSTRAINT UQ_Renegociacao_Origem_BAIXA        UNIQUE (ID_BAIXA),
        CONSTRAINT FK_Renegociacao_Origem_Renegociacao FOREIGN KEY (ID_RENEGOCIACAO) REFERENCES [FIN].[Renegociacao] (ID_RENEGOCIACAO),
        CONSTRAINT FK_Renegociacao_Origem_Parcela      FOREIGN KEY (ID_PARCELA)      REFERENCES [FIN].[Parcela] (ID_PARCELA),
        CONSTRAINT FK_Renegociacao_Origem_Baixa        FOREIGN KEY (ID_BAIXA)        REFERENCES [FIN].[Baixa] (ID_BAIXA),
        CONSTRAINT CK_Renegociacao_Origem_SALDO        CHECK (SALDO > 0)
    );
    CREATE INDEX IX_Renegociacao_Origem_RENEGOCIACAO ON [FIN].[Renegociacao_Origem] (ID_RENEGOCIACAO);
    CREATE INDEX IX_Renegociacao_Origem_PARCELA      ON [FIN].[Renegociacao_Origem] (ID_PARCELA);
END;
GO

IF OBJECT_ID(N'[FIN].[Renegociacao_Parcela]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Renegociacao_Parcela]
    (
        ID_PARCELA       BIGINT        NOT NULL,
        ID_RENEGOCIACAO  INT           NOT NULL,
        PRINCIPAL        DECIMAL(18,2) NOT NULL,
        ENCARGOS         DECIMAL(18,2) NOT NULL CONSTRAINT DF_Renegociacao_Parcela_ENCARGOS DEFAULT (0),
        CONSTRAINT PK_Renegociacao_Parcela              PRIMARY KEY CLUSTERED (ID_PARCELA),
        CONSTRAINT FK_Renegociacao_Parcela_Parcela      FOREIGN KEY (ID_PARCELA)      REFERENCES [FIN].[Parcela] (ID_PARCELA),
        CONSTRAINT FK_Renegociacao_Parcela_Renegociacao FOREIGN KEY (ID_RENEGOCIACAO) REFERENCES [FIN].[Renegociacao] (ID_RENEGOCIACAO),
        CONSTRAINT CK_Renegociacao_Parcela_VALORES      CHECK (PRINCIPAL > 0 AND ENCARGOS >= 0)
    );
    CREATE INDEX IX_Renegociacao_Parcela_RENEGOCIACAO ON [FIN].[Renegociacao_Parcela] (ID_RENEGOCIACAO);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Baixa_Encargo_Acordo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Baixa_Encargo_Acordo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Quanto de uma baixa paga os encargos (juros e multa antigos) que
                a renegociação pôs dentro da parcela (P40, regra 5): o dinheiro
                cobre primeiro os encargos, depois o principal. Conta as baixas
                vivas da parcela na ordem da data. Sempre uma linha; 0 quando a
                parcela não é de renegociação.
                O valor nunca passa do que entrou de verdade nesta baixa
                (principal menos desconto, abatimento e retenção).
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).

  Homologação (LOCAL):
    -- SELECT * FROM FIN.fn_FIN_Baixa_Encargo_Acordo(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Baixa_Encargo_Acordo] (@IdBaixa BIGINT)
RETURNS TABLE
AS
RETURN
    SELECT CAST(ISNULL(MAX(CASE WHEN c.PARTE <= 0 THEN 0 WHEN c.PARTE > c.DINHEIRO THEN c.DINHEIRO ELSE c.PARTE END), 0) AS DECIMAL(18,2)) AS ENCARGO
    FROM FIN.Baixa b
    INNER JOIN FIN.Renegociacao_Parcela r ON r.ID_PARCELA = b.ID_PARCELA
    CROSS APPLY (SELECT ISNULL(SUM(a.VALOR_PRINCIPAL), 0) AS ANTES
                 FROM FIN.Baixa a
                 WHERE a.ID_PARCELA = b.ID_PARCELA AND a.ID_BAIXA_ESTORNADA IS NULL
                   AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = a.ID_BAIXA)
                   AND (a.DT_PAGAMENTO < b.DT_PAGAMENTO OR (a.DT_PAGAMENTO = b.DT_PAGAMENTO AND a.ID_BAIXA < b.ID_BAIXA))) s
    CROSS APPLY (SELECT CASE WHEN r.ENCARGOS - s.ANTES < b.VALOR_PRINCIPAL THEN r.ENCARGOS - s.ANTES ELSE b.VALOR_PRINCIPAL END AS PARTE,
                        CASE WHEN b.VALOR_PRINCIPAL - b.DESCONTO - b.ABATIMENTO - b.RETENCAO > 0 THEN b.VALOR_PRINCIPAL - b.DESCONTO - b.ABATIMENTO - b.RETENCAO ELSE 0 END AS DINHEIRO) c
    WHERE b.ID_BAIXA = @IdBaixa AND b.ID_BAIXA_ESTORNADA IS NULL;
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
    v1.9 (23/12/2026) - R27a: FIN.Reajuste_Dados (os itens não mudam depois de gravados).
    v2.0 (24/12/2026) - P09a: FIN.Credito e FIN.Credito_Uso.
    v2.1 (24/12/2026) - P40a: FIN.Renegociacao.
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
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Reajuste_Dados', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Credito', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Credito_Uso', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Renegociacao', @Criar = 1;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Acao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Acao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Ações que as telas podem ter. Só insere o que falta
                (regra 39). Ação nova de um módulo futuro entra aqui.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02b).
    v1.1 (16/11/2026) - Ação EXECUTAR (rotinas e comandos; etapa 02d).
    v1.2 (20/11/2026) - Ação RESTAURAR (restauração de backup pela tela; etapa 03d2).
    v1.3 (22/11/2026) - Etapa 04b (P20): DESATIVAR (o antigo "Excluir", que só
                        desativava), DESFAZER (pelo histórico), RECUPERAR e
                        ESVAZIAR (lixeira); EXCLUIR passa a mandar para a
                        lixeira (nome acertado).
    v1.4 (25/11/2026) - Etapa 04f: LANCAR_RETROATIVO (lançar fora da trava de
                        datas do financeiro, com motivo; decisão de 18/11/2026).
    v1.5 (26/11/2026) - Etapa 04f2c (P27): PENDENCIA (incluir, resolver e
                        reabrir pendências dos lançamentos).
    v1.6 (26/11/2026) - Etapa 04g: LIBERAR_PENDENCIA (baixar parcela com
                        pendência que bloqueia, com justificativa) e
                        DESCONTO_LIMITE (desconto na baixa acima do
                        limite do parâmetro, com motivo).
    v1.7 (27/11/2026) - Etapa 04g2: AJUSTE_CAIXA (gerar o movimento de
                        ajuste da diferença no fechamento de caixa).
    v1.8 (27/11/2026) - Etapa 04h1 (P04): VER_TOTAIS (ver os totais D/C/Saldo
                        e o saldo previsto na tela inicial).
    v1.9 (05/12/2026) - P02b: GERAR (gerar e desfazer os lotes das ocorrências
                        mensais).
    v2.0 (13/12/2026) - P39a (P42, menu "Saídas"): IMPRIMIR (imprimir pelo
                        menu Saídas); EXPORTAR passa a se chamar "Exportar
                        (Excel ou PDF)" (só o nome, nos bancos já instalados
                        também). IMPRIMIR e ENVIAR entram nas telas com
                        EXPORTAR pela Carga_SIS_Saida_Acoes.
    v2.1 (21/12/2026) - P49: SALDO_INICIAL (corrigir o saldo inicial de conta
                        que já tem movimento, com motivo).
    v2.2 (21/12/2026) - AM-c1: RETORNAR (arquivo morto: linha volta ao
                        movimento; só os administradores).
    v2.3 (21/12/2026) - R1: CORRIGIR_PARCEIRO (lançamento com baixa no
                        parceiro errado; só os administradores).
    v2.4 (24/12/2026) - P40a: RENEGOCIAR (parcelas a receber, com juros).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Acao (CODIGO, NOME, ORDEM)
SELECT v.CODIGO, v.NOME, v.ORDEM
FROM (VALUES
        (CAST('VER' AS VARCHAR(20)), CAST(N'Ver / consultar' AS NVARCHAR(60)), CAST(10 AS SMALLINT)),
        ('INCLUIR',          N'Incluir',                     20),
        ('ALTERAR',          N'Alterar',                     30),
        ('EXCLUIR',          N'Excluir / cancelar registro', 40),
        ('EXPORTAR',         N'Exportar (Excel ou PDF)',     50),
        ('IMPORTAR',         N'Importar arquivo',            60),
        ('BAIXAR',           N'Baixar (pagar/receber)',      70),
        ('ESTORNAR',         N'Estornar',                    80),
        ('CANCELAR',         N'Cancelar (contrato, boleto)', 90),
        ('REABRIR',          N'Reabrir (mês, contrato)',    100),
        ('APROVAR',          N'Aprovar',                    110),
        ('ENVIAR',           N'Enviar (e-mail, remessa)',   120),
        ('DESBLOQUEAR',      N'Desbloquear usuário',        130),
        ('REDEFINIR_SENHA',  N'Definir senha provisória',   140),
        ('EXECUTAR',         N'Executar (rotina, comando)', 150),
        ('RESTAURAR',        N'Restaurar backup do banco',  160),
        ('DESATIVAR',        N'Desativar / reativar',        45),
        ('DESFAZER',         N'Desfazer pelo histórico',    170),
        ('RECUPERAR',        N'Recuperar da lixeira',       180),
        ('ESVAZIAR',         N'Esvaziar a lixeira (apagar de vez)', 190),
        ('LANCAR_RETROATIVO', N'Lançar fora da trava de datas (com motivo)', 200),
        ('PENDENCIA',        N'Pendências (incluir, resolver, reabrir)', 210),
        ('LIBERAR_PENDENCIA', N'Baixar com pendência que bloqueia (com justificativa)', 220),
        ('DESCONTO_LIMITE', N'Desconto na baixa acima do limite (com motivo)', 230),
        ('AJUSTE_CAIXA',     N'Ajustar a diferença no fechamento de caixa', 240),
        ('VER_TOTAIS',       N'Ver totais e saldos (tela inicial)', 250),
        ('GERAR',            N'Gerar (ocorrências mensais, lotes)', 260),
        ('IMPRIMIR',         N'Imprimir',                    55),
        ('SALDO_INICIAL',    N'Corrigir o saldo inicial da conta (com motivo)', 270),
        ('RETORNAR',         N'Retornar ao movimento (só administradores)', 280),
        ('CORRIGIR_PARCEIRO', N'Corrigir o parceiro com baixa (só administradores)', 290),
        ('RENEGOCIAR',       N'Renegociar parcelas a receber, com juros', 300)
     ) v (CODIGO, NOME, ORDEM)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Acao a WHERE a.CODIGO = v.CODIGO);
GO

UPDATE a
   SET a.NOME = N'Excluir (vai para a lixeira) / cancelar', a.DT_ALTERACAO = SYSDATETIME(), a.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Acao a
WHERE a.CODIGO = 'EXCLUIR' AND a.NOME = N'Excluir / cancelar registro';
GO

-- v2.0: nome novo do EXPORTAR também nos bancos já instalados (só o nome; regra 39)
UPDATE SIS.Acao SET NOME = N'Exportar (Excel ou PDF)' WHERE CODIGO = 'EXPORTAR' AND NOME = N'Exportar para Excel';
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
    v1.8 (05/12/2026) - P02a: tela FIN_OCORRENCIA (Ocorrências mensais, tabela
                        FIN.Ocorrencia; nasce desligada). P02b: ação GERAR.
    v1.9 (06/12/2026) - P33a2: tela FIN_REAJUSTE (Reajuste das parcelas de
                        venda; nasce desligada): VER, GERAR (aplicar),
                        DESFAZER e EXPORTAR (planilha do mês).
    v2.0 (06/12/2026) - P33b1: tela FIN_LIVRO_CAIXA (Livro caixa contábil;
                        nasce desligada): VER e EXPORTAR (planilha); a entrega
                        à contabilidade entra no P33b2.
    v2.1 (06/12/2026) - P33b2: ações ENVIAR (registrar/enviar a entrega) e
                        CANCELAR (cancelar registro de entrega) em
                        FIN_LIVRO_CAIXA; FIN.Livro_Entrega nas tabelas da tela.
    v2.2 (06/12/2026) - P33b3: ação ALTERAR em FIN_LIVRO_CAIXA (saldos de
                        abertura do livro).
    v2.3 (13/12/2026) - P39b: tela FIN_CUSTO (Custo por empresa/obra; o
                        "Custo empresa fornec." do Access; nasce desligada):
                        VER e EXPORTAR (IMPRIMIR e ENVIAR vêm pela
                        Carga_SIS_Saida_Acoes).
    v2.4 (13/12/2026) - P44b: tela FIN_NOTAS_FISCAIS (Notas fiscais recebidas;
                        o "Notas Fiscais Periodo" do Access; nasce
                        desligada): VER e EXPORTAR.
    v2.5 (19/12/2026) - R16 (Renata): tela FIN_RECEITAS_RECEBIDAS (Receitas
                        recebidas no mês, por empresa e cliente; nasce
                        desligada): VER e EXPORTAR.
    v2.6 (19/12/2026) - R10 (Renata): tela FIN_APLICACOES (Aplicações
                        financeiras: resgate e rendimentos para o IR/CSLL;
                        nasce desligada): VER, INCLUIR e EXPORTAR.
    P31a (24/12/2026)   - tela FIN_FECHAMENTO (Fechamento contábil do mês;
                        nasce desligada): VER, INCLUIR (fechar), REABRIR e
                        EXPORTAR (pacote do mês).
    P25a (24/12/2026)   - tela FIN_CONFERENCIA (Conferência diária; nasce
                        desligada): VER, ALTERAR (ignorar e reabrir), EXECUTAR
                        (conferir agora) e EXPORTAR.
    P09a (24/12/2026)   - tela FIN_CREDITO (Créditos de clientes; nasce
                        desligada): VER e EXPORTAR. Usar o crédito = BAIXAR e
                        desfazer = ESTORNAR em Contas a receber.
    P40a (24/12/2026)   - ação RENEGOCIAR em Contas a receber (nenhum perfil recebe).
    AM-c1 (21/12/2026)  - ação RETORNAR no Arquivo morto (nenhum perfil recebe).
    R27c (23/12/2026)   - FIN.Reajuste_Dados nas tabelas da tela FIN_REAJUSTE.
    R1 (21/12/2026)     - ação CORRIGIR_PARCEIRO em pagar e receber (nenhum perfil recebe).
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
FROM (VALUES (CAST('FIN_ARQUIVO_MORTO' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('FIN_ARQUIVO_MORTO', 'EXPORTAR'), ('FIN_ARQUIVO_MORTO', 'RETORNAR')) v (ITEM, ACAO)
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

-- LIBERAR_PENDENCIA, DESCONTO_LIMITE e CORRIGIR_PARCEIRO (R1): nascem sem ninguém
INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('LIBERAR_PENDENCIA' AS VARCHAR(20))), ('DESCONTO_LIMITE'), ('CORRIGIR_PARCEIRO')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P40a: RENEGOCIAR (só a receber): nasce sem ninguém, só os administradores
INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM SIS.Item i
INNER JOIN SIS.Acao a ON a.CODIGO = 'RENEGOCIAR'
WHERE i.CODIGO = 'FIN_RECEBER'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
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

-- P02a: Ocorrências mensais
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_OCORRENCIA', N'Ocorrências mensais', 'TELA', 'fin/ocorrencias.html', 30, 0, 0, 'FIN.Ocorrencia'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_OCORRENCIA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER'), ('GERAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_OCORRENCIA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P33a2: Reajuste das parcelas de venda
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_REAJUSTE', N'Reajuste das parcelas de venda', 'TELA', 'fin/reajuste.html', 35, 0, 0, 'FIN.Reajuste,FIN.Parcela_Reajuste,FIN.Reajuste_Dados'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_REAJUSTE');

-- R27c: item que já existia (só muda por carga)
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Reajuste,FIN.Parcela_Reajuste,FIN.Reajuste_Dados', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO = 'FIN_REAJUSTE'
  AND i.TABELAS_DA_TELA <> 'FIN.Reajuste,FIN.Parcela_Reajuste,FIN.Reajuste_Dados';

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('GERAR'), ('DESFAZER'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_REAJUSTE'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P33b1: Livro caixa contábil
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_LIVRO_CAIXA', N'Livro caixa contábil', 'TELA', 'fin/livro-caixa.html', 36, 0, 0, 'FIN.Livro_Abertura,FIN.Livro_Entrega'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_LIVRO_CAIXA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR'), ('ENVIAR'), ('CANCELAR'), ('ALTERAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_LIVRO_CAIXA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

UPDATE SIS.Item SET TABELAS_DA_TELA = 'FIN.Livro_Abertura,FIN.Livro_Entrega'
WHERE CODIGO = 'FIN_LIVRO_CAIXA' AND TABELAS_DA_TELA = 'FIN.Livro_Abertura';
GO

-- P39b: Custo por empresa/obra
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_CUSTO', N'Custo por empresa/obra', 'TELA', 'fin/custo.html', 37, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_CUSTO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_CUSTO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P44b: Notas fiscais recebidas
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_NOTAS_FISCAIS', N'Notas fiscais recebidas', 'TELA', 'fin/notas-fiscais.html', 38, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_NOTAS_FISCAIS');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_NOTAS_FISCAIS'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- R16: Receitas recebidas no mês
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_RECEITAS_RECEBIDAS', N'Receitas recebidas', 'TELA', 'fin/receitas-recebidas.html', 39, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_RECEITAS_RECEBIDAS');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_RECEITAS_RECEBIDAS'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- R10: Aplicações financeiras
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_APLICACOES', N'Aplicações financeiras', 'TELA', 'fin/aplicacoes.html', 40, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_APLICACOES');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_APLICACOES'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P31a: Fechamento contábil do mês
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_FECHAMENTO', N'Fechamento contábil', 'TELA', 'fin/fechamento.html', 37, 0, 0, 'FIN.Mes_Fechado'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_FECHAMENTO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('REABRIR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_FECHAMENTO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P25a: Conferência diária dos lançamentos
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_CONFERENCIA', N'Conferência diária', 'TELA', 'fin/conferencia.html', 37, 0, 0, 'FIN.Conferencia_Caso'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_CONFERENCIA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('ALTERAR'), ('EXECUTAR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_CONFERENCIA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P09a: Créditos de clientes (pagamento a maior)
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_CREDITO', N'Créditos de clientes', 'TELA', 'fin/creditos.html', 26, 0, 0, 'FIN.Credito,FIN.Credito_Uso'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_CREDITO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_CREDITO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Perfil_Padrao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial dos perfis comuns de [SIS].[Perfil]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Perfis de fábrica para o administrador da empresa começar
                (pendência 9 da seção 6 do CLAUDE.md; sugestão aprovada pelo
                Celso em 22/11/2026, conversa 04a). Depois de criados, quem
                manda é a tela Perfis e permissões: o administrador ajusta à
                vontade.
                  Financeiro: todas as ações nas telas de Cadastros,
                      Financeiro, Bancos e Cobrança, menos REABRIR (mês
                      fechado); só consulta em Imóveis, Vendas, Custos de obra
                      e Painel.
                  Consulta: só VER em todas as telas fora do módulo Sistema.
                As permissões são dadas SÓ quando o perfil nasce (neste mesmo
                lote). Perfil que já existe não é tocado: rodar o MASTER de novo
                (atualização) nunca devolve uma permissão que o administrador
                tirou. Telas novas de versões futuras entram desmarcadas: o
                administrador marca na tela.
                Telas exclusivas do administrador geral nunca entram.
                Depende das cargas de SIS.Item e SIS.Item_Acao de todos os
                módulos (vai depois delas).

  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04a).
    v1.1 (22/11/2026) - Etapa 04b (P20): Financeiro não recebe DESFAZER
                        (liberável por perfil; decisão do Celso).
    v1.2 (25/11/2026) - Etapa 04f: Financeiro também não recebe
                        LANCAR_RETROATIVO (por padrão só os administradores).
    v1.3 (27/11/2026) - Etapa 04g2: Financeiro também não recebe
                        LIBERAR_PENDENCIA, DESCONTO_LIMITE e AJUSTE_CAIXA
                        (decisão de 26/11/2026: nascem sem ninguém; os
                        administradores dão pela tela Perfis e permissões).
    v1.4 (27/11/2026) - Etapa 04h1 (P04): Financeiro também não recebe
                        VER_TOTAIS (totais da tela inicial: dados pelos
                        administradores).
    v1.5 (21/12/2026) - P49: Financeiro também não recebe SALDO_INICIAL (só os
                        administradores corrigem o saldo inicial da conta).
    v1.6 (21/12/2026) - AM-c1: Financeiro também não recebe RETORNAR.
    v1.7 (21/12/2026) - R1: nem CORRIGIR_PARCEIRO.
    v1.8 (24/12/2026) - P40a: nem RENEGOCIAR.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DECLARE @Novos TABLE (ID_PERFIL INT NOT NULL, NOME NVARCHAR(60) NOT NULL);

INSERT INTO SIS.Perfil (NOME, DESCRICAO, NIVEL_ADMIN, ATIVO)
OUTPUT inserted.ID_PERFIL, inserted.NOME INTO @Novos (ID_PERFIL, NOME)
SELECT v.NOME, v.DESCRICAO, 0, 1
FROM (VALUES
        (CAST(N'Financeiro' AS NVARCHAR(60)),
         CAST(N'Contas a pagar e a receber, baixas, bancos e cobrança, com os cadastros. Não reabre mês fechado. Só consulta imóveis, vendas, obras e painel.' AS NVARCHAR(400))),
        (N'Consulta',
         N'Só consulta: vê as telas dos módulos liberados, sem incluir, alterar, excluir nem exportar.')
     ) v (NOME, DESCRICAO)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil p WHERE p.NOME = v.NOME);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
SELECT n.ID_PERFIL, ia.ID_ITEM_ACAO
FROM @Novos n
CROSS JOIN SIS.Item_Acao ia
INNER JOIN SIS.Item   i ON i.ID_ITEM   = ia.ID_ITEM AND i.TIPO = 'TELA' AND i.EXCLUSIVO_GERAL = 0
INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
INNER JOIN SIS.Acao   a ON a.ID_ACAO   = ia.ID_ACAO
WHERE ia.ATIVO = 1
  AND m.CODIGO <> 'SIS'
  AND (   (n.NOME = N'Consulta'   AND a.CODIGO = 'VER')
       OR (n.NOME = N'Financeiro' AND m.CODIGO IN ('CAD', 'FIN', 'BANCO', 'COBR') AND a.CODIGO NOT IN ('REABRIR', 'DESFAZER', 'LANCAR_RETROATIVO', 'LIBERAR_PENDENCIA', 'DESCONTO_LIMITE', 'AJUSTE_CAIXA', 'VER_TOTAIS', 'SALDO_INICIAL', 'RETORNAR', 'CORRIGIR_PARCEIRO', 'RENEGOCIAR'))
       OR (n.NOME = N'Financeiro' AND m.CODIGO NOT IN ('CAD', 'FIN', 'BANCO', 'COBR') AND a.CODIGO = 'VER'))
  AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = n.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);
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
    P09a (24/12/2026) - FIN_CREDITO_CLIENTE (nº 230).
    P40a (24/12/2026) - FIN_RENEGOCIACAO (nº 231) e FIN_RENEGOCIACAO_MAX_PARCELAS (nº 232).
    P25a (24/12/2026) - Conferência diária: FIN_CONF_* (nº 220 a 229).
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
    v4.6 (22/12/2026) - P29d: FIN_RECIBO_EMAIL_ASSUNTO e FIN_RECIBO_EMAIL_TEXTO.
    v4.7 (23/12/2026) - B4d2a (boleto): BANCO_CONCILIA_SOMA_MAX (15).
    v4.8 (23/12/2026) - R27c: FIN_REAJUSTE_CONTAS_VENDA (20.1.01).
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
        ('FIN_CONF_A_PARTIR_DE', N'2026-12-21', 'DATA',
         N'Conferência diária: confere os pagamentos, recebimentos e transferências com data a partir desta (na CMJ, o dia da virada) e tudo o que ainda está em aberto. O que é mais antigo e já está pago fica fora.', 1, N''),
        ('FIN_CONF_AVISO_GRUPO', N'CONFERENCIA_DIARIA', 'TEXTO',
         N'Conferência diária (rotina CONFERENCIA_DIARIA, 07:10): grupo de e-mail que recebe os casos novos. Só sai quando há caso novo. Vazio = não manda e-mail.', 1, N''),
        ('FIN_CONF_DATA_FUTURA', N'S', 'SN',
         N'Conferência diária: S = confere pagamento ou recebimento com data futura (cheque pré-datado ainda não compensado não entra); N = não confere.', 1, N''),
        ('FIN_CONF_PAGTO_REPETIDO', N'S', 'SN',
         N'Conferência diária: S = confere pagamento ou recebimento repetido (mesmo parceiro, documento, histórico, obra, conta do plano, conta bancária, dia e valor); N = não confere.', 1, N''),
        ('FIN_CONF_TRANSF_DOBRO', N'S', 'SN',
         N'Conferência diária: S = confere transferência com o mesmo valor do que já foi recebido ou pago na mesma conta e no mesmo dia; N = não confere.', 1, N''),
        ('FIN_CONF_CONTA_REPETIDA', N'S', 'SN',
         N'Conferência diária: S = confere conta em aberto repetida (mesmo parceiro, documento, histórico, obra, conta do plano, valor e vencimento); N = não confere.', 1, N''),
        ('FIN_CONF_SEM_MOVIMENTO', N'S', 'SN',
         N'Conferência diária: S = confere baixa que não gerou movimento no banco ou no caixa (a de lançamento "só contábil" não entra); N = não confere.', 1, N''),
        ('FIN_CONF_VENC_EMISSAO', N'S', 'SN',
         N'Conferência diária: S = confere conta em aberto com vencimento antes da emissão; N = não confere.', 1, N''),
        ('FIN_CONF_VENC_ANOS', N'15', 'INTEIRO',
         N'Conferência diária: avisa conta em aberto que vence daqui a mais de tantos anos (ano digitado errado). 0 = não confere.', 1, N''),
        ('FIN_CONF_TOTAIS', N'S', 'SN',
         N'Conferência diária: S = confere se os totais batem: parcelas com o lançamento, saldo com a situação da parcela, movimento com as baixas, transferência com saída e entrada, empresa com a obra; N = não confere.', 1, N''),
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
        ('FIN_CREDITO_CLIENTE', N'S', 'SN',
         N'Pagamento a maior: S = o que o cliente pagar além da parcela, dos juros e da multa pode virar crédito dele, para usar em outra parcela; N = o valor recebido não pode passar disso. Os créditos que já existem continuam valendo.', 1, N''),
        ('FIN_RENEGOCIACAO', N'S', 'SN',
         N'Renegociar parcelas a receber, com juros: S = quem tem a permissão pode dividir uma parcela em outras; N = desligado. As renegociações que já existem continuam valendo.', 1, N''),
        ('FIN_RENEGOCIACAO_MAX_PARCELAS', N'60', 'INTEIRO',
         N'Renegociação: em quantas vezes, no máximo, uma parcela pode ser dividida (de 1 a 360).', 1, N''),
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
        ('FIN_RECIBO_EMAIL_ASSUNTO', N'Recibo do pagamento de {DATA} - {EMPRESA}', 'TEXTO',
         N'Recibo por e-mail: assunto que já vem na janela (dá para mudar em cada envio). Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VALOR} e {DATA}.', 1, N''),
        ('FIN_RECIBO_EMAIL_TEXTO', N'Prezado(a) {CLIENTE},||Confirmamos o recebimento do seu pagamento de {VALOR} em {DATA}. O recibo segue em anexo.||Atenciosamente,|{EMPRESA}', 'TEXTO',
         N'Recibo por e-mail: mensagem ao cliente que já vem na janela (dá para mudar em cada envio). A barra | muda de linha. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VALOR} e {DATA}.', 1, N''),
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
        ('BANCO_CONCILIA_SOMA_MAX', N'15', 'INTEIRO',
         N'Conciliação, linha que soma vários recebimentos (ex.: vários boletos num crédito só): até quantos recebimentos do dia o sistema procura a combinação que dá o valor da linha (no máximo 20). 0 = não sugere. Só sugere quando a combinação é única; quem confirma é a pessoa.', 1, N''),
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
        ('FIN_REAJUSTE_CONTAS_VENDA', N'20.1.01', 'TEXTO',
         N'Reajuste das parcelas de venda: contas do plano que são venda de imóvel, pelo código, separadas por ponto e vírgula. O código de um grupo ou subgrupo vale para todas as contas dele. Parcela em aberto dessas contas sem os dados de reajuste aparece no aviso da ficha e na lista da tela do reajuste. Vazio = não avisa.', 1, N''),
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
    v1.5 (22/12/2026) - P29d (recibo por e-mail): 197 e 198.
    v1.6 (22/12/2026) - B2b (boleto): 199 (COBR_BOLETO_AVISO_GOLPE).
    v1.7 (22/12/2026) - B2c (boleto): 200 (COBR_BOLETO_PDF_MAX).
    v1.8 (23/12/2026) - B3c (boleto): 201 (COBR_REMESSA_HORA_LIMITE).
    v1.9 (23/12/2026) - B4d2a (boleto, conciliação): 202 (BANCO_CONCILIA_SOMA_MAX).
    v2.0 (23/12/2026) - R27c: 203 (FIN_REAJUSTE_CONTAS_VENDA).
    v2.1 (23/12/2026) - B6a (e-mail do boleto): 204 a 208.
    v2.2 (23/12/2026) - B7a (API do Sicredi): 209 a 213.
    v2.3 (24/12/2026) - B7c1 (214) e B7e (215 a 218).
    v2.4 (24/12/2026) - B7g: 214 aposentado; 219 (ROTINA_HISTORICO_DIAS).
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
        ('FIN_RECIBO_ASSINANTE', 196),
        ('FIN_RECIBO_EMAIL_ASSUNTO', 197),
        ('FIN_RECIBO_EMAIL_TEXTO', 198),
        ('COBR_BOLETO_AVISO_GOLPE', 199),
        ('COBR_BOLETO_PDF_MAX', 200),
        ('COBR_REMESSA_HORA_LIMITE', 201),
        ('BANCO_CONCILIA_SOMA_MAX', 202),
        ('FIN_REAJUSTE_CONTAS_VENDA', 203),
        ('COBR_EMAIL_ASSUNTO', 204),
        ('COBR_EMAIL_TEXTO', 205),
        ('COBR_EMAIL_VENCIDO_ASSUNTO', 206),
        ('COBR_EMAIL_VENCIDO_TEXTO', 207),
        ('COBR_BOLETO_INSTRUCAO', 208),
        ('COBR_API_LIGADA', 209),
        ('COBR_API_TENTATIVAS_MAX', 210),
        ('COBR_API_FALHAS_AVISO', 211),
        ('COBR_API_MINUTOS_PRESO', 212),
        ('COBR_API_AVISO_GRUPO', 213),
        ('COBR_API_QRCODE_DIAS', 214),   -- aposentado em 24/12/2026 (B7g2), nunca chegou à CMJ
        ('COBR_API_PAGOS_MINUTOS', 215),
        ('COBR_API_PAGOS_INICIO', 216),
        ('COBR_API_PAGOS_FIM', 217),
        ('COBR_API_PAGOS_DIAS', 218),
        ('ROTINA_HISTORICO_DIAS', 219),
        ('FIN_CONF_A_PARTIR_DE', 220),
        ('FIN_CONF_AVISO_GRUPO', 221),
        ('FIN_CONF_DATA_FUTURA', 222),
        ('FIN_CONF_PAGTO_REPETIDO', 223),
        ('FIN_CONF_TRANSF_DOBRO', 224),
        ('FIN_CONF_CONTA_REPETIDA', 225),
        ('FIN_CONF_SEM_MOVIMENTO', 226),
        ('FIN_CONF_VENC_EMISSAO', 227),
        ('FIN_CONF_VENC_ANOS', 228),
        ('FIN_CONF_TOTAIS', 229),
        ('FIN_CREDITO_CLIENTE', 230),
        ('FIN_RENEGOCIACAO', 231),
        ('FIN_RENEGOCIACAO_MAX_PARCELAS', 232)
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
    v1.4 (22/12/2026) - B2b: COB-0001 (Boletos).
    v1.5 (22/12/2026) - B2c: COB-0001 com COBR_BOLETO_PDF_MAX.
    v1.6 (23/12/2026) - B3c: COB-0001 com COBR_REMESSA_HORA_LIMITE.
    v1.7 (23/12/2026) - B4d2a: BCO-0007 com BANCO_CONCILIA_SOMA_MAX.
    v1.8 (23/12/2026) - R27c: FIN-0004 e FIN-0007 com FIN_REAJUSTE_CONTAS_VENDA.
    v1.9 (23/12/2026) - B5b: COB-0002 (Convênios de cobrança).
    v1.10 (23/12/2026) - B5c1: COB-0001 com os parâmetros do menu Saídas.
    v1.11 (23/12/2026) - B5e: COB-0001 com os parâmetros do retorno.
    v1.12 (23/12/2026) - B6a: COB-0001 com os textos do e-mail e a instrução; COB-0002 com a instrução.
    v1.13 (23/12/2026) - B7a: COB-0001 e COB-0002 com os parâmetros da API do Sicredi.
    v1.14 (24/12/2026) - B7e: COB-0001 com COBR_API_PAGOS_*.
    v1.15 (24/12/2026) - P52a: SIS-0005 (Rotinas automáticas).
    v1.16 (24/12/2026) - B7g: COB-0001 sem COBR_API_QRCODE_DIAS; SIS-0005 com
                         ROTINA_HISTORICO_DIAS e LOG_PASSO_DIAS_RETENCAO.
    v1.17 (24/12/2026) - P53: SIS-0012 (Grupos de e-mail).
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
        ('COB-0001', 'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_LIGADA COBR_API_MINUTOS_PRESO COBR_API_PAGOS_DIAS COBR_API_PAGOS_FIM COBR_API_PAGOS_INICIO COBR_API_PAGOS_MINUTOS COBR_API_TENTATIVAS_MAX BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_INSTRUCAO COBR_BOLETO_PDF_MAX COBR_EMAIL_ASSUNTO COBR_EMAIL_TEXTO '
            + 'COBR_EMAIL_VENCIDO_ASSUNTO COBR_EMAIL_VENCIDO_TEXTO COBR_REMESSA_HORA_LIMITE FIN_BAIXA_MULTA_PERC FIN_LISTA_POR_PAGINA '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Boletos
        ('COB-0002', 'COBR_API_LIGADA COBR_BOLETO_INSTRUCAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC'),   -- Convênios de cobrança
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
        ('FIN-0003', 'FIN_CREDITO_CLIENTE FIN_RENEGOCIACAO COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'FIN_CREDITO_CLIENTE FIN_RENEGOCIACAO FIN_RENEGOCIACAO_MAX_PARCELAS CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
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
        ('FIN-0016', 'ANEXO_PASTA_RAIZ FIN_CAIXA_FECHAMENTO_TIPOS FIN_LIVRO_PLANILHA_COLUNAS FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Fechamento contábil
        ('FIN-0017', 'FIN_CONF_A_PARTIR_DE FIN_CONF_AVISO_GRUPO FIN_CONF_DATA_FUTURA FIN_CONF_PAGTO_REPETIDO FIN_CONF_TRANSF_DOBRO FIN_CONF_CONTA_REPETIDA '
            + 'FIN_CONF_SEM_MOVIMENTO FIN_CONF_VENC_EMISSAO FIN_CONF_VENC_ANOS FIN_CONF_TOTAIS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conferência diária
        ('FIN-0018', 'FIN_CREDITO_CLIENTE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Créditos de clientes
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
        ('SIS-0005', 'CALENDARIO_AVISO_GRUPO EMAIL_ADMIN_ALERTA FIN_CONF_AVISO_GRUPO FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO LOG_PASSO_DIAS_RETENCAO ROTINA_HISTORICO_DIAS SAUDE_DIARIA_GRUPO'),   -- Rotinas automáticas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0012', 'BANCO_SALDO_INICIAL_AVISO_GRUPO CALENDARIO_AVISO_GRUPO COBR_API_AVISO_GRUPO FIN_CONF_AVISO_GRUPO FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_LIVRO_ENTREGA_GRUPO FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO SAUDE_DIARIA_GRUPO VERSAO_AVISO_GRUPO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Grupos de e-mail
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
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.3 (19/12/2026) - R05 parte 1 (M5): com um movimento por parcela no lote,
                        estornar uma baixa leva só o movimento dela; a tarifa
                        do lote sai junto com a última baixa viva do lote.
    v1.4 (22/12/2026) - R24: o inverso herda a marca de cheque em trânsito.
    v1.5 (24/12/2026) - PF1: baixa anterior ao saldo inicial da conta (e fora do
                        trânsito) não está no saldo: o movimento inverso fica
                        na data do original, para o saldo não mudar (aviso
                        ANTERIOR_SALDO). Data do estorno nunca antes da baixa
                        (BLOQUEIO ESTORNO_ANTES; sem data = a maior entre hoje
                        e a da baixa). Aviso DATA_ORIGINAL, com dataSugerida:
                        a data da baixa, para erro de digitação (R36).
    v1.6 (24/12/2026) - P09a: recebimento que gerou crédito leva o crédito
                        junto (o lançamento dele é cancelado); crédito já usado
                        = BLOQUEIO CREDITO_USADO. Estornar a baixa do uso
                        desfaz o uso e devolve o valor ao crédito.
    v1.7 (24/12/2026) - P40a: baixa de parcela renegociada só sai pelo desfazer
                        da renegociação (@DaRenegociacao = 1); aqui é BLOQUEIO
                        RENEGOCIADA.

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
    @SomenteConferir  BIT            = 0,
    @DaRenegociacao   BIT            = 0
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
    DECLARE @DtBaixa      DATE;
    DECLARE @DtSaldoIni   DATE;
    DECLARE @ForaSaldo    BIT = 0;
    DECLARE @QtdCredito   INT = 0;
    DECLARE @Trava        INT;

    CREATE TABLE #B (ID_BAIXA BIGINT NOT NULL PRIMARY KEY, ID_EMPRESA INT NULL, ID_PLANO_CONTA INT NULL, LIQUIDO DECIMAL(18,2) NOT NULL);
    CREATE TABLE #M (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''), DATA_SUGERIDA DATE NULL);

    BEGIN TRY
        SET @Motivo    = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        SELECT @Tipo = l.TIPO, @IdMovimento = b.ID_MOVIMENTO, @IdLoteOrig = b.ID_LOTE, @IdConta = b.ID_CONTA, @Estornada = b.ID_BAIXA_ESTORNADA,
               @DtBaixa = b.DT_PAGAMENTO
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE b.ID_BAIXA = @IdBaixa;
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END;
        SELECT @OrigemLote = x.ORIGEM FROM SIS.Lote x WHERE x.ID_LOTE = @IdLoteOrig;
        SELECT @DtSaldoIni = c.DT_SALDO_INICIAL FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta;
        SET @DtEstorno = ISNULL(@DtEstorno, CASE WHEN @DtBaixa > CONVERT(DATE, SYSDATETIME()) THEN @DtBaixa ELSE CONVERT(DATE, SYSDATETIME()) END);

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

        -- movimentos: o da baixa e a tarifa do mesmo lote de baixa (R05: com um movimento por
        -- parcela, a tarifa do lote só sai junto com a última baixa viva do lote)
        INSERT INTO #M (ID_MOVIMENTO)
        SELECT m.ID_MOVIMENTO
        FROM BANCO.Movimento m
        WHERE m.SITUACAO = 'ATIVO'
          AND (m.ID_MOVIMENTO = @IdMovimento
               OR (@OrigemLote = 'BAIXA' AND m.ID_LOTE = @IdLoteOrig AND m.TIPO = 'TARIFA'
                   AND NOT EXISTS (SELECT 1 FROM FIN.Baixa o
                                   WHERE o.ID_LOTE = @IdLoteOrig AND o.ID_BAIXA_ESTORNADA IS NULL
                                     AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = o.ID_BAIXA)
                                     AND NOT EXISTS (SELECT 1 FROM #B bb WHERE bb.ID_BAIXA = o.ID_BAIXA))));

        SELECT @Qtd = COUNT(*), @Valor = SUM(LIQUIDO) FROM #B;
        SELECT @QtdCredito = COUNT(*) FROM #B b INNER JOIN FIN.Credito c ON c.ID_BAIXA = b.ID_BAIXA;   -- P09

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

        -- PF1: estorno antes da própria baixa deixaria o saldo errado entre as duas datas
        IF @DtEstorno < @DtBaixa
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_ANTES', 'BLOQUEIO', N'A data do estorno não pode ser anterior à da baixa (' + CONVERT(NVARCHAR(10), @DtBaixa, 103) + N').', 'dtEstorno');

        -- PF1: movimento anterior ao saldo inicial (e fora do trânsito) nunca entrou no saldo
        IF EXISTS (SELECT 1 FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO
                   WHERE m.EM_TRANSITO = 0 AND m.DT_MOVIMENTO < @DtSaldoIni)
        BEGIN
            SET @ForaSaldo = 1;
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ANTERIOR_SALDO', 'INFO', N'Esta baixa (' + CONVERT(NVARCHAR(10), @DtBaixa, 103) + N') é anterior ao saldo inicial da conta (' + CONVERT(NVARCHAR(10), @DtSaldoIni, 103)
                    + N'): o estorno reabre a parcela e não muda o saldo de hoje. Se o dinheiro voltou agora para a conta, faça um lançamento novo com essa entrada.', '');
        END;

        IF @ForaSaldo = 0 AND @DtEstorno > @DtBaixa AND EXISTS (SELECT 1 FROM #M)
           AND FIN.fn_FIN_Data_Recusa('BAIXA', @DtBaixa) = N'' AND BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtBaixa) = N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO, DATA_SUGERIDA)
            VALUES ('DATA_ORIGINAL', 'INFO', N'A baixa é de ' + CONVERT(NVARCHAR(10), @DtBaixa, 103) + N'. Se ela foi erro de digitação, use essa mesma data no estorno: com data diferente, o saldo da conta fica alterado nos dias entre as duas.', 'dtEstorno', @DtBaixa);

        -- P09: crédito do cliente gerado neste recebimento, ou usado por esta baixa
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'CREDITO_USADO', 'BLOQUEIO',
               N'O crédito nº ' + CONVERT(NVARCHAR(10), c.ID_CREDITO) + N' deste recebimento já foi usado (' + FORMAT(u.VALOR, 'N2', 'pt-BR') + N', lançamento nº ' + CONVERT(NVARCHAR(20), p.ID_LANCAMENTO)
               + N'): estorne primeiro o uso do crédito, na aba Baixas daquele lançamento.', ''
        FROM #B b
        INNER JOIN FIN.Credito c     ON c.ID_BAIXA = b.ID_BAIXA
        INNER JOIN FIN.Credito_Uso u ON u.ID_CREDITO = c.ID_CREDITO AND u.SITUACAO = 'ATIVO'
        INNER JOIN FIN.Parcela p     ON p.ID_PARCELA = u.ID_PARCELA
        ORDER BY u.ID_CREDITO_USO;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT 'CREDITO_SAI', 'INFO', N'O crédito nº ' + CONVERT(NVARCHAR(10), c.ID_CREDITO) + N' do cliente (' + FORMAT(c.VALOR, 'N2', 'pt-BR') + N'), gerado neste recebimento, sai junto.', ''
        FROM #B b INNER JOIN FIN.Credito c ON c.ID_BAIXA = b.ID_BAIXA
        UNION ALL
        SELECT 'CREDITO_VOLTA', 'INFO', N'Esta baixa é o uso do crédito nº ' + CONVERT(NVARCHAR(10), u.ID_CREDITO) + N': ' + FORMAT(u.VALOR, 'N2', 'pt-BR') + N' voltam para o crédito do cliente e a parcela reabre.', ''
        FROM #B b INNER JOIN FIN.Credito_Uso u ON u.ID_BAIXA = b.ID_BAIXA;

        -- P40: a parcela antiga de uma renegociação só reabre junto com o cancelamento das novas
        IF ISNULL(@DaRenegociacao, 0) = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'RENEGOCIADA', 'BLOQUEIO', N'Esta parcela foi renegociada (renegociação nº ' + CONVERT(NVARCHAR(10), n.ID_RENEGOCIACAO) + N', lançamento nº ' + CONVERT(NVARCHAR(20), n.ID_LANCAMENTO)
                   + N'). Para voltar atrás, use o botão Desfazer renegociação.', ''
            FROM #B b
            INNER JOIN FIN.Renegociacao_Origem o ON o.ID_BAIXA = b.ID_BAIXA
            INNER JOIN FIN.Renegociacao n        ON n.ID_RENEGOCIACAO = o.ID_RENEGOCIACAO AND n.SITUACAO = 'ATIVA'
            ORDER BY n.ID_RENEGOCIACAO;

        IF @Qtd - @QtdCredito > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_LOTE', 'INFO', N'Esta baixa faz parte de um pagamento em lote: as ' + CONVERT(NVARCHAR(10), @Qtd)
                    + N' baixas do mesmo movimento serão estornadas juntas (' + FORMAT(@Valor, 'N2', 'pt-BR') + N').', '');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo,
                                     r.DATA_SUGERIDA AS dataSugerida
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

        -- P09: o crédito usado enquanto a janela estava aberta
        IF @QtdCredito > 0
        BEGIN
            SELECT @Trava = COUNT(*) FROM FIN.Credito c WITH (UPDLOCK, HOLDLOCK) INNER JOIN #B b ON b.ID_BAIXA = c.ID_BAIXA;
            IF EXISTS (SELECT 1 FROM #B b INNER JOIN FIN.Credito c ON c.ID_BAIXA = b.ID_BAIXA INNER JOIN FIN.Credito_Uso u ON u.ID_CREDITO = c.ID_CREDITO AND u.SITUACAO = 'ATIVO')
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'O crédito deste recebimento acabou de ser usado por outra pessoa. Abra a ficha de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                       @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
                DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
                RETURN;
            END;
        END;

        DECLARE @Mov TABLE (ID_ORIGINAL BIGINT NOT NULL, ID_INVERSO BIGINT NOT NULL);

        MERGE BANCO.Movimento AS t
        USING (SELECT m.ID_MOVIMENTO, m.ID_CONTA, m.VALOR, m.TIPO, m.HISTORICO, m.DOCUMENTO, m.EM_TRANSITO,
                      CASE WHEN m.EM_TRANSITO = 0 AND m.DT_MOVIMENTO < c.DT_SALDO_INICIAL THEN m.DT_MOVIMENTO ELSE @DtEstorno END AS DT_INVERSO
               FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO
               INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA) AS s
        ON 1 = 0
        WHEN NOT MATCHED THEN
            INSERT (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, SITUACAO, ID_LOTE, USUARIO_CRIACAO, EM_TRANSITO)
            VALUES (s.ID_CONTA, s.DT_INVERSO, -s.VALOR, s.TIPO, LEFT(N'Estorno: ' + s.HISTORICO, 200), s.DOCUMENTO, 'ESTORNADO', @IdLote, ISNULL(@Usuario, N'sistema'), s.EM_TRANSITO)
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

        -- P09: o crédito sai com o recebimento (o lançamento dele não pode ficar em aberto); o uso desfeito volta para o crédito
        IF @QtdCredito > 0
        BEGIN
            UPDATE c SET c.SITUACAO = 'ESTORNADO', c.DT_ALTERACAO = SYSDATETIME(), c.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Credito c INNER JOIN #B b ON b.ID_BAIXA = c.ID_BAIXA;
            UPDATE p SET p.SITUACAO = 'CANCELADA', p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela p INNER JOIN FIN.Credito c ON c.ID_LANCAMENTO = p.ID_LANCAMENTO INNER JOIN #B b ON b.ID_BAIXA = c.ID_BAIXA;
            UPDATE l SET l.SITUACAO = 'CANCELADO', l.DT_CANCELAMENTO = SYSDATETIME(), l.USUARIO_CANCELAMENTO = @Usuario,
                         l.MOTIVO_CANCELAMENTO = LEFT(N'Recebimento estornado: ' + @Motivo, 400), l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l INNER JOIN FIN.Credito c ON c.ID_LANCAMENTO = l.ID_LANCAMENTO INNER JOIN #B b ON b.ID_BAIXA = c.ID_BAIXA;
        END;
        UPDATE u SET u.SITUACAO = 'DESFEITO', u.DT_ALTERACAO = SYSDATETIME(), u.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Credito_Uso u INNER JOIN #B b ON b.ID_BAIXA = u.ID_BAIXA
        WHERE u.SITUACAO = 'ATIVO';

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

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível estornar a baixa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Reajuste das parcelas de venda pelo índice de um mês (P33a2,
                pedido da Renata de 06/12/2026; contrato, cláusula 7ª):
                  valor novo = VALOR_BASE × fator, fator = número-índice do mês
                  (CAD.Indice_Valor) ÷ número-índice da data-base da parcela
                  (FIN.Parcela_Reajuste), com FIN_REAJUSTE_CASAS_FATOR casas
                  (fábrica 8) e o valor em 2 casas.
                Quais parcelas: as de FIN.Parcela_Reajuste do índice, que
                sofrem reajuste, ABERTAS, de lançamento ativo, que vencem a
                partir de VENCIMENTO_DE = 1º dia do mês do índice +
                FIN_REAJUSTE_MESES_APOS_INDICE meses (fábrica 2: o INCC-M de
                novembro, aplicado em dezembro, reajusta a partir de janeiro);
                com FIN_REAJUSTE_VENCIDAS = S também as vencidas antes disso
                (como o Access faz; pergunta 4 do questionário). @IdEmpresa
                limita a uma empresa.
                Ficam de fora, com o motivo (SITUACAO FORA): parcela com baixa
                parcial em dinheiro (v1.2, P48: a parcela só com crédito
                abatido, baixa de abatimento sem dinheiro, É reajustada: o valor
                da parcela do contrato muda e o crédito continua abatendo;
                fica de fora só se o valor novo não passar do crédito), mês do lançamento fechado (conta contábil), data-base
                depois do mês do índice. IGUAL: o valor não muda.
                Recusa: mês do índice sem número cadastrado; o mesmo índice e
                mês já aplicado (desfaça antes); índice de um mês anterior a
                outro já aplicado; nada a reajustar.
                @SomenteConferir = 1 (padrão): só a prévia. Gravação: as OK de
                uma vez (tudo ou nada), num lote REAJUSTE; grava FIN.Reajuste e
                os itens, muda o valor da parcela e do lançamento e o último mês
                e fator da FIN.Parcela_Reajuste.
                Permissão: GERAR na tela FIN_REAJUSTE.
                Devolve a lista (uma linha por parcela; sem @SemResultado) e
                @Sucesso, @Mensagem, @IdReajuste, @QtdReajustadas em OUTPUT.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (14/12/2026) - P44d / P48 (Orival e Vanessa, regra confirmada pela
                        Renata com a parcela 32: contrato 10.416,69 × 1,0682 =
                        11.126,95, crédito 6.443,73, saldo 4.683,22): parcela
                        PARCIAL só com abatimento entra no reajuste.
    v1.3 (22/12/2026) - B1c (P16): parcela com boleto ativo fica de fora, com o
                        motivo na lista.
    v1.4 (23/12/2026) - B5b (regra 5, decisão do Celso): parcela com boleto feito
                        no site do Sicredi é reajustada, com aviso na MENSAGEM da
                        linha (primeiras da lista) e a quantidade na mensagem geral.
    v1.5 (24/12/2026) - P40a: parcela de renegociação: valor novo = principal
                        reajustado + encargos fixos (FIN.Renegociacao_Parcela);
                        obra, unidade e cliente do Access vêm da venda de origem.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = 2, @MesIndice = '2026-11-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Aplicar]
    @IdUsuario        INT,
    @MesIndice        DATE,
    @IdIndice         INT           = NULL,
    @IdEmpresa        INT           = NULL,
    @SomenteConferir  BIT           = 1,
    @SemResultado     BIT           = 0,
    @Sucesso          BIT           = NULL OUTPUT,
    @Mensagem         NVARCHAR(400) = NULL OUTPUT,
    @IdReajuste       INT           = NULL OUTPUT,
    @QtdReajustadas   INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Aplicar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Numero DECIMAL(18,6), @CodIndice VARCHAR(20), @VencDe DATE, @Vencidas BIT, @Casas INT, @MesesApos INT, @IdLote BIGINT, @Nulo BIGINT, @Trava INT;
    DECLARE @DescLote NVARCHAR(400), @AvisoSite NVARCHAR(200) = N'';

    SELECT @Sucesso = 0, @Mensagem = N'', @IdReajuste = NULL, @QtdReajustadas = 0;
    DROP TABLE IF EXISTS #P;
    CREATE TABLE #P (ID_PARCELA BIGINT PRIMARY KEY, ID_LANCAMENTO BIGINT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), OBRA NVARCHAR(200), UNIDADE NVARCHAR(200),
                     CLIENTE NVARCHAR(200), TIPO_PARCELA NVARCHAR(30), NUMERO SMALLINT, QTD SMALLINT, DT_VENCIMENTO DATE, VALOR_BASE DECIMAL(18,2),
                     MES_BASE DATE, NUMERO_BASE DECIMAL(18,6), FATOR DECIMAL(18,8), VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2),
                     SITUACAO VARCHAR(6) NOT NULL DEFAULT ('OK'), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), SIT_PARCELA VARCHAR(10),
                     ULTIMO_MES DATE, ULTIMO_FATOR DECIMAL(18,8), DT_ULTIMO DATETIME2(0), ENCARGOS DECIMAL(18,2) NOT NULL DEFAULT (0));

    BEGIN TRY
        SET @MesIndice = DATEFROMPARTS(YEAR(@MesIndice), MONTH(@MesIndice), 1);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @IdIndice = ISNULL(@IdIndice, (SELECT i.ID_INDICE FROM CAD.Indice i WHERE i.CODIGO = 'INCC-M'));
        SELECT @CodIndice = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice;
        SELECT @Numero = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesIndice;
        SET @Casas     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        SET @MesesApos = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 2);
        SET @Vencidas  = CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_REAJUSTE_VENCIDAS'), N'N')))) = N'S' THEN 1 ELSE 0 END;
        IF @Casas NOT BETWEEN 4 AND 10 SET @Casas = 8;
        IF @MesesApos NOT BETWEEN 0 AND 6 SET @MesesApos = 2;
        SET @VencDe = DATEADD(MONTH, @MesesApos, @MesIndice);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'GERAR') = 0
            SET @Mensagem = N'Você não tem permissão para reajustar as parcelas.';
        ELSE IF @CodIndice IS NULL
            SET @Mensagem = N'Índice não encontrado.';
        ELSE IF @Numero IS NULL
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' ainda não foi cadastrado (Cadastros › Índices de reajuste).';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE = @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' já foi aplicado. Para refazer, desfaça o reajuste antes.';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE > @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'Já existe reajuste com um mês mais novo do ' + @CodIndice + N'. Não dá para aplicar um índice mais antigo por cima.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Seleção';
            INSERT INTO #P (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, EMPRESA, OBRA, UNIDADE, CLIENTE, TIPO_PARCELA, NUMERO, QTD, DT_VENCIMENTO,
                            VALOR_BASE, MES_BASE, NUMERO_BASE, VALOR_ANTES, SIT_PARCELA, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO, ENCARGOS)
            SELECT p.ID_PARCELA, l.ID_LANCAMENTO, l.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL),
                   ISNULL(NULLIF(va.OBRA, N''), ISNULL(CONVERT(NVARCHAR(20), c.CODIGO) + N' - ' + c.DESCRICAO, N'')),
                   ISNULL(va.IMOVEL, N''), ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N'')),
                   r.TIPO_PARCELA, ISNULL(r.NUMERO_PARCELA, p.NUMERO), ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS), p.DT_VENCIMENTO,
                   r.VALOR_BASE, r.MES_BASE, r.NUMERO_INDICE_BASE, p.VALOR, p.SITUACAO, r.ULTIMO_MES_INDICE, r.ULTIMO_FATOR, r.DT_ULTIMO_REAJUSTE, ISNULL(rn.ENCARGOS, 0)
            FROM FIN.Parcela_Reajuste r
            INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = r.ID_PARCELA
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            INNER JOIN CAD.Empresa e    ON e.ID_EMPRESA = l.ID_EMPRESA
            LEFT JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            LEFT JOIN CAD.Pessoa pe     ON pe.ID_PESSOA = l.ID_PESSOA
            LEFT JOIN FIN.Lancamento_Venda_Access va ON va.ID_LANCAMENTO = CASE WHEN l.ORIGEM = 'ACORDO' THEN l.ID_ORIGEM ELSE l.ID_LANCAMENTO END
            LEFT JOIN FIN.Renegociacao_Parcela rn ON rn.ID_PARCELA = p.ID_PARCELA
            WHERE r.SOFRE_REAJUSTE = 1
              AND r.ID_INDICE = @IdIndice
              AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
              AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND (p.DT_VENCIMENTO >= @VencDe OR @Vencidas = 1)
              AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa);

            UPDATE #P
               SET FATOR = CAST(ROUND(@Numero / NUMERO_BASE, @Casas) AS DECIMAL(18,8));
            UPDATE #P
               SET VALOR_DEPOIS = CAST(ROUND(VALOR_BASE * FATOR, 2) + ENCARGOS AS DECIMAL(18,2));

            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Boleto ' + b.NOSSO_NUMERO_TEXTO + N' ativo: a parcela fica com o valor do boleto.'
            FROM #P x
            INNER JOIN COBR.Boleto b ON b.ID_PARCELA = x.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA');
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Parcela com baixa parcial: o valor não muda.'
            FROM #P x
            WHERE x.SITUACAO = 'OK' AND x.SIT_PARCELA = 'PARCIAL'
              AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(x.ID_PARCELA) v
                          INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                          WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0);
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Com o reajuste, o valor ficaria menor ou igual ao crédito já abatido.'
            FROM #P x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = x.ID_PARCELA
            WHERE x.SITUACAO = 'OK' AND x.SIT_PARCELA = 'PARCIAL' AND x.VALOR_DEPOIS <= p.VALOR_BAIXADO;
            UPDATE #P SET SITUACAO = 'FORA', MENSAGEM = N'Data-base (' + RIGHT(CONVERT(NVARCHAR(10), MES_BASE, 103), 7) + N') depois do mês do índice.'
            WHERE SITUACAO = 'OK' AND MES_BASE > @MesIndice;
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Mês ' + RIGHT(CONVERT(NVARCHAR(10), l.DT_COMPETENCIA, 103), 7) + N' fechado para a empresa (conta contábil).'
            FROM #P x
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = x.ID_LANCAMENTO
            INNER JOIN FIN.Mes_Fechado m ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
            INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
            WHERE x.SITUACAO = 'OK';
            UPDATE #P SET SITUACAO = 'IGUAL', MENSAGEM = N'O valor não muda.' WHERE SITUACAO = 'OK' AND VALOR_DEPOIS = VALOR_ANTES;

            -- B5b: o reajuste vale, mas o boleto feito no site do banco fica com o valor antigo
            UPDATE x SET x.MENSAGEM = N'Tem boleto feito no site do Sicredi, que fica com o valor antigo: acerte no site do banco.'
            FROM #P x
            INNER JOIN FIN.Parcela p      ON p.ID_PARCELA = x.ID_PARCELA
            INNER JOIN COBR.Boleto_Site s ON s.ID_PARCELA = x.ID_PARCELA AND s.ATIVO = 1
            WHERE x.SITUACAO = 'OK' AND x.VALOR_DEPOIS - p.VALOR_BAIXADO <> s.VALOR;
            IF EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'OK' AND MENSAGEM <> N'')
                SET @AvisoSite = N' Atenção: ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK' AND MENSAGEM <> N'') AS NVARCHAR(10))
                               + N' com boleto feito no site do Sicredi, que fica com o valor antigo.';

            IF NOT EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'OK')
                SELECT @Sucesso = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN 1 ELSE 0 END,
                       @Mensagem = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN N'Nenhuma parcela muda de valor com este índice.'
                                        ELSE N'Nenhuma parcela de venda em aberto para reajustar a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N'.' END;
            ELSE IF @SomenteConferir = 1
                SELECT @Sucesso = 1,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK') AS NVARCHAR(10)) + N' parcela(s) prontas para reajustar ('
                                 + FORMAT((SELECT SUM(VALOR_ANTES) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N' passam a '
                                 + FORMAT((SELECT SUM(VALOR_DEPOIS) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficam de fora' ELSE N'' END + N'.' + @AvisoSite;
        END;

        -- Gravação
        IF @Mensagem = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Outro reajuste está em andamento. Tente de novo em alguns segundos.';
            END
            ELSE IF EXISTS (SELECT 1 FROM #P x INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = x.ID_PARCELA
                            WHERE x.SITUACAO = 'OK' AND (p.VALOR <> x.VALOR_ANTES OR p.SITUACAO <> x.SIT_PARCELA))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Alguma parcela mudou enquanto a prévia estava aberta. Abra a prévia de novo.';
            END
            ELSE
            BEGIN
                SET @DescLote = N'Reajuste ' + @CodIndice + N' ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7)
                              + N' (vencimentos a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N')';
                EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE', @Descricao = @DescLote,
                     @TabelaReferencia = N'FIN.Reajuste', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

                INSERT INTO FIN.Reajuste (ID_INDICE, MES_INDICE, NUMERO_INDICE, VENCIMENTO_DE, INCLUI_VENCIDAS, ID_EMPRESA, QTD_PARCELAS, VALOR_ANTES, VALOR_DEPOIS, ID_LOTE, USUARIO_CRIACAO)
                SELECT @IdIndice, @MesIndice, @Numero, @VencDe, @Vencidas, @IdEmpresa, COUNT(*), SUM(VALOR_ANTES), SUM(VALOR_DEPOIS), @IdLote, @Usuario
                FROM #P WHERE SITUACAO = 'OK';
                SET @IdReajuste = SCOPE_IDENTITY();

                INSERT INTO FIN.Reajuste_Item (ID_REAJUSTE, ID_PARCELA, ID_LANCAMENTO, NUMERO_INDICE_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES_ANTES, ULTIMO_FATOR_ANTES, DT_ULTIMO_ANTES)
                SELECT @IdReajuste, ID_PARCELA, ID_LANCAMENTO, NUMERO_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO
                FROM #P WHERE SITUACAO = 'OK';

                UPDATE p SET p.VALOR = x.VALOR_DEPOIS, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela p INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA WHERE x.SITUACAO = 'OK';

                UPDATE l SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento l
                INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO IN (SELECT ID_LANCAMENTO FROM #P WHERE SITUACAO = 'OK') AND p.SITUACAO <> 'CANCELADA'
                            GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
                WHERE l.VALOR_TOTAL <> s.TOTAL;

                UPDATE r SET r.ULTIMO_MES_INDICE = @MesIndice, r.ULTIMO_FATOR = x.FATOR, r.DT_ULTIMO_REAJUSTE = SYSDATETIME(),
                             r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela_Reajuste r INNER JOIN #P x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.SITUACAO = 'OK';

                SET @QtdReajustadas = (SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK');
                EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdReajustadas;
                COMMIT TRANSACTION;

                SELECT @Sucesso = 1,
                       @Mensagem = CAST(@QtdReajustadas AS NVARCHAR(10)) + N' parcela(s) reajustada(s) com o ' + @CodIndice + N' de '
                                 + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' (reajuste nº ' + CAST(@IdReajuste AS NVARCHAR(10)) + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficaram de fora' ELSE N'' END + N'.' + @AvisoSite;
            END;
        END;

        IF ISNULL(@SemResultado, 0) = 0
            SELECT x.ID_PARCELA, x.ID_LANCAMENTO, x.ID_EMPRESA, x.EMPRESA, x.OBRA, x.UNIDADE, x.CLIENTE, x.TIPO_PARCELA, x.NUMERO, x.QTD, x.DT_VENCIMENTO,
                   x.VALOR_BASE, x.MES_BASE, x.NUMERO_BASE, x.FATOR, x.VALOR_ANTES, x.VALOR_DEPOIS, CAST(x.VALOR_DEPOIS - x.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
                   x.SITUACAO, x.MENSAGEM, @Numero AS NUMERO_INDICE, @VencDe AS VENCIMENTO_DE, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @IdReajuste AS ID_REAJUSTE
            FROM #P x
            ORDER BY CASE x.SITUACAO WHEN 'FORA' THEN 0 WHEN 'OK' THEN 1 ELSE 2 END, CASE WHEN x.SITUACAO = 'OK' AND x.MENSAGEM <> N'' THEN 0 ELSE 1 END, x.EMPRESA, x.OBRA, x.CLIENTE, x.DT_VENCIMENTO;
        DROP TABLE IF EXISTS #P;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Mensagem = N'Não foi possível reajustar as parcelas. O erro foi registrado para análise.', @IdReajuste = NULL, @QtdReajustadas = 0;
        IF ISNULL(@SemResultado, 0) = 0
            SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
        END;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Dados_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Dados_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Dados de reajuste das parcelas de uma venda lançada no SisCMJ
                (R27a, desenho aprovado em 23/12/2026): grava ou corrige a
                FIN.Parcela_Reajuste das parcelas de um lançamento a receber.
                @Parcelas: JSON [{"id":ID_PARCELA,"tipo":"Mensal",
                "valorContrato":1000.00,"numero":1,"total":36}]; só o id é
                obrigatório. NULL = todas as parcelas em aberto. O que não vem
                fica como já está gravado; sem dados gravados: tipo = começo do
                histórico, se reconhecer; valor do contrato = valor da parcela;
                nº e total = os da parcela. @TipoParcela vale para todas as que
                não trazem o próprio tipo.
                @SofreReajuste = 0: valor fixo, sem índice nem data-base.
                @AplicarUltimo = 1 (regra 2): atualiza na hora o valor com o
                último índice que o SisCMJ já aplicou (FIN.Reajuste do índice,
                da empresa ou de todas), com a mesma conta do reajuste: valor do
                contrato × fator. A coluna OFERECE_ATUALIZAR diz quando cabe.
                Regra 3 - o valor NÃO muda, mas os dados são gravados: parcela
                paga, com boleto ativo, com baixa parcial em dinheiro, de mês
                fechado (conta contábil), com crédito maior que o valor novo ou
                que vence antes do reajuste usado (o motivo vem em MENSAGEM).
                Regra 4 - corrigir parcela que o SisCMJ já reajustou pede
                @Motivo (PEDE_MOTIVO = 1). Tudo fica em FIN.Reajuste_Dados e
                desfaz pela FIN_Reajuste_Dados_Desfazer.
                Data-base: o número-índice vem de CAD.Indice_Valor; parcela que
                já tem o mesmo índice e mês mantém o número que já usava.
                @TotalPrevia: total de VALOR_DEPOIS que a pessoa viu na prévia;
                diferente = recusa (NULL não compara: a API deve mandar sempre).
                @SomenteConferir = 1 (padrão): só a prévia; a lista vem mesmo
                quando ainda falta um campo. Gravação: tudo ou nada, num lote
                REAJUSTE_DADOS.
                Permissão: GERAR na tela FIN_REAJUSTE (regra 1).
                Devolve uma linha por parcela, com as colunas gerais
                (SUCESSO_GERAL, MENSAGEM_GERAL...), ou uma linha só com
                ID_PARCELA nulo quando não há lista.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27a).
    v1.1 (23/12/2026) - B5b (regra 5): avisa quando muda o valor de parcela com boleto
                        feito no site do Sicredi (MENSAGEM da linha e mensagem geral).
    v1.2 (24/12/2026) - P40a: em parcela de renegociação, os encargos são fixos: o valor do
                        contrato sugerido é sem eles, e eles somam depois do reajuste.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = 2, @IdLancamento = 1, @MesBase = '2026-10-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Dados_Gravar]
    @IdUsuario        INT,
    @IdLancamento     BIGINT,
    @SofreReajuste    BIT            = 1,
    @IdIndice         INT            = NULL,
    @MesBase          DATE           = NULL,
    @TipoParcela      NVARCHAR(30)   = NULL,
    @Parcelas         NVARCHAR(MAX)  = NULL,
    @AplicarUltimo    BIT            = 0,
    @Motivo           NVARCHAR(400)  = N'',
    @TotalPrevia      DECIMAL(18,2)  = NULL,
    @SomenteConferir  BIT            = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Dados_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa NVARCHAR(400) = N'', @Mensagem NVARCHAR(400) = N'', @Sucesso BIT = 0, @SemLista BIT = 0, @AbriuTran BIT = 0, @Trava INT;
    DECLARE @TipoLanc CHAR(1), @SitLanc VARCHAR(10), @Excluido DATETIME2(0), @IdEmpresa INT, @Historico NVARCHAR(200), @TipoSugerido NVARCHAR(30) = N'', @MesFechado NVARCHAR(400) = N'';
    DECLARE @CodIndice VARCHAR(20), @NumeroBase DECIMAL(18,6), @Casas INT, @IdLote BIGINT, @Nulo BIGINT, @DescLote NVARCHAR(400);
    DECLARE @IdRj INT, @MesRj DATE, @NumeroRj DECIMAL(18,6), @VencDeRj DATE, @VencidasRj BIT;
    DECLARE @Oferece BIT = 0, @PedeMotivo BIT = 0, @TotalDepois DECIMAL(18,2), @QtdGravar INT = 0, @QtdValor INT = 0, @QtdTravadas INT = 0, @QtdSite INT = 0, @IdDados INT;

    DROP TABLE IF EXISTS #D;
    DROP TABLE IF EXISTS #J;
    CREATE TABLE #J (ID_PARCELA BIGINT NULL, TIPO NVARCHAR(100) NULL, VALOR_CONTRATO DECIMAL(18,2) NULL, NUMERO INT NULL, TOTAL INT NULL);
    CREATE TABLE #D (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, NUMERO SMALLINT, QTD_PARCELAS SMALLINT, DT_VENCIMENTO DATE, SIT_PARCELA VARCHAR(10), VALOR_BAIXADO DECIMAL(18,2),
                     VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2), VALOR_ULTIMO DECIMAL(18,2), FATOR DECIMAL(18,8),
                     TINHA BIT, aSOFRE BIT, aID_INDICE INT, aMES_BASE DATE, aNUMERO_BASE DECIMAL(18,6), aVALOR_BASE DECIMAL(18,2), aTIPO NVARCHAR(30), aNUMERO SMALLINT, aQTD SMALLINT,
                     aULTIMO_MES DATE, aULTIMO_FATOR DECIMAL(18,8), aDT_ULTIMO DATETIME2(0),
                     NUMERO_BASE DECIMAL(18,6), VALOR_BASE DECIMAL(18,2), TIPO NVARCHAR(30), NUM_CONTRATO INT, QTD_CONTRATO INT, ENCARGOS DECIMAL(18,2) NOT NULL DEFAULT (0),
                     ACAO VARCHAR(8) NOT NULL DEFAULT ('IGUAL'), TRAVADA BIT NOT NULL DEFAULT (0), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''));

    BEGIN TRY
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @SofreReajuste   = ISNULL(@SofreReajuste, 1);
        SET @AplicarUltimo   = CASE WHEN @SofreReajuste = 1 THEN ISNULL(@AplicarUltimo, 0) ELSE 0 END;
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @TipoParcela     = NULLIF(FIN.fn_FIN_Tipo_Parcela_Nome(@TipoParcela, 'ARRUMADO'), N'');
        SET @MesBase         = CASE WHEN @SofreReajuste = 1 AND @MesBase IS NOT NULL THEN DATEFROMPARTS(YEAR(@MesBase), MONTH(@MesBase), 1) END;
        SET @Casas           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        IF @Casas NOT BETWEEN 4 AND 10 SET @Casas = 8;

        IF @SomenteConferir = 0
        BEGIN
            EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
            BEGIN TRANSACTION;
            SET @AbriuTran = 1;
            -- mesma trava do reajuste do mês: um não atravessa o outro
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
        END;

        ---------------------------------------------------------------------
        -- 1) Permissão, lançamento e lista de parcelas (sem isso não há prévia)
        ---------------------------------------------------------------------
        SELECT @TipoLanc = l.TIPO, @SitLanc = l.SITUACAO, @Excluido = l.DT_EXCLUSAO, @IdEmpresa = l.ID_EMPRESA, @Historico = l.HISTORICO
        FROM FIN.Lancamento l
        WHERE l.ID_LANCAMENTO = @IdLancamento;

        IF @Trava < 0
            SET @Recusa = N'Um reajuste está em andamento. Tente de novo em alguns segundos.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'GERAR') = 0
            SET @Recusa = N'Você não tem permissão para informar os dados de reajuste.';
        ELSE IF @TipoLanc IS NULL
            SET @Recusa = N'Lançamento não encontrado.';
        ELSE IF @TipoLanc <> 'R'
            SET @Recusa = N'Dados de reajuste só existem em contas a receber.';
        ELSE IF @SitLanc <> 'ATIVO' OR @Excluido IS NOT NULL
            SET @Recusa = N'O lançamento está cancelado ou na lixeira.';
        ELSE IF @Parcelas IS NOT NULL AND ISJSON(@Parcelas) = 0
            SET @Recusa = N'Lista de parcelas inválida: abra a ficha de novo.';

        IF @Recusa = N'' AND @Parcelas IS NOT NULL
        BEGIN
            INSERT INTO #J (ID_PARCELA, TIPO, VALOR_CONTRATO, NUMERO, TOTAL)
            SELECT j.id, NULLIF(LTRIM(RTRIM(j.tipo)), N''), j.valorContrato, j.numero, j.total
            FROM OPENJSON(@Parcelas) WITH (id BIGINT '$.id', tipo NVARCHAR(100) '$.tipo', valorContrato DECIMAL(18,2) '$.valorContrato', numero INT '$.numero', total INT '$.total') j;

            IF NOT EXISTS (SELECT 1 FROM #J)
                SET @Recusa = N'Marque pelo menos uma parcela.';
            ELSE IF EXISTS (SELECT 1 FROM #J j WHERE NOT EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = j.ID_PARCELA AND p.ID_LANCAMENTO = @IdLancamento))
                SET @Recusa = N'Parcela de outro lançamento na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT j.ID_PARCELA FROM #J j GROUP BY j.ID_PARCELA HAVING COUNT(*) > 1)
                SET @Recusa = N'Parcela repetida na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT 1 FROM #J j INNER JOIN FIN.Parcela p ON p.ID_PARCELA = j.ID_PARCELA WHERE p.SITUACAO = 'CANCELADA')
                SET @Recusa = N'Parcela cancelada não recebe dados de reajuste.';
        END
        ELSE IF @Recusa = N''
        BEGIN
            INSERT INTO #J (ID_PARCELA)
            SELECT p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO IN ('ABERTA', 'PARCIAL');
            IF NOT EXISTS (SELECT 1 FROM #J)
                SET @Recusa = N'O lançamento não tem parcela em aberto. Marque as parcelas que devem receber os dados.';
        END;
        IF @Recusa <> N'' SET @SemLista = 1;

        ---------------------------------------------------------------------
        -- 2) O que cada parcela tem e o que vai ficar
        ---------------------------------------------------------------------
        IF @SemLista = 0
        BEGIN
            SET @EtapaAtual = 'Índice';
            IF @SofreReajuste = 1
            BEGIN
                SET @IdIndice = ISNULL(@IdIndice, (SELECT i.ID_INDICE FROM CAD.Indice i WHERE i.CODIGO = 'INCC-M'));
                SELECT @CodIndice = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice;
                SELECT @NumeroBase = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesBase;
                -- último índice que o SisCMJ aplicou para esta empresa, da data-base em diante (regra 2)
                SELECT TOP 1 @IdRj = r.ID_REAJUSTE, @MesRj = r.MES_INDICE, @NumeroRj = r.NUMERO_INDICE, @VencDeRj = r.VENCIMENTO_DE, @VencidasRj = r.INCLUI_VENCIDAS
                FROM FIN.Reajuste r
                WHERE r.ID_INDICE = @IdIndice AND r.SITUACAO = 'APLICADO' AND (r.ID_EMPRESA IS NULL OR r.ID_EMPRESA = @IdEmpresa) AND r.MES_INDICE >= @MesBase
                ORDER BY r.MES_INDICE DESC, r.ID_REAJUSTE DESC;
            END
            ELSE
                SET @IdIndice = NULL;

            -- "Mensal - Apto. 25 - ..." -> Mensal; o que não é um tipo conhecido fica em branco
            SET @TipoSugerido = FIN.fn_FIN_Tipo_Parcela_Nome(LEFT(LTRIM(LEFT(ISNULL(@Historico, N''), CHARINDEX(N' - ', ISNULL(@Historico, N'') + N' - ') - 1)), 30), 'ARRUMADO');
            IF NOT EXISTS (SELECT 1 FROM (VALUES (N'Reserva'), (N'Entrada'), (N'Sinal'), (N'Aporte'), (N'Mensal'), (N'Bimestral'), (N'Trimestral'), (N'Semestral'), (N'Anual'), (N'Chaves')) t (NOME)
                           WHERE @TipoSugerido = t.NOME OR (@TipoSugerido LIKE t.NOME + N' [0-9]%' AND @TipoSugerido NOT LIKE t.NOME + N' %[^0-9]%'))
                SET @TipoSugerido = N'';

            SELECT TOP 1 @MesFechado = N'Mês ' + RIGHT(CONVERT(NVARCHAR(10), l.DT_COMPETENCIA, 103), 7) + N' fechado para a empresa: o valor não muda.'
            FROM FIN.Lancamento l
            INNER JOIN FIN.Mes_Fechado m   ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
            INNER JOIN CAD.Plano_Conta pc  ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
            WHERE l.ID_LANCAMENTO = @IdLancamento
            ORDER BY m.MES;

            SET @EtapaAtual = 'Parcelas';
            IF @SomenteConferir = 0
                SELECT @Nulo = MAX(p.ID_PARCELA) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento;
            SET @Nulo = NULL;

            INSERT INTO #D (ID_PARCELA, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, SIT_PARCELA, VALOR_BAIXADO, VALOR_ANTES, VALOR_DEPOIS, TINHA,
                            aSOFRE, aID_INDICE, aMES_BASE, aNUMERO_BASE, aVALOR_BASE, aTIPO, aNUMERO, aQTD, aULTIMO_MES, aULTIMO_FATOR, aDT_ULTIMO,
                            NUMERO_BASE, VALOR_BASE, TIPO, NUM_CONTRATO, QTD_CONTRATO, ENCARGOS)
            SELECT p.ID_PARCELA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SITUACAO, p.VALOR_BAIXADO, p.VALOR, p.VALOR, CASE WHEN r.ID_PARCELA IS NULL THEN 0 ELSE 1 END,
                   r.SOFRE_REAJUSTE, r.ID_INDICE, r.MES_BASE, r.NUMERO_INDICE_BASE, r.VALOR_BASE, r.TIPO_PARCELA, r.NUMERO_PARCELA, r.QTD_PARCELAS, r.ULTIMO_MES_INDICE, r.ULTIMO_FATOR, r.DT_ULTIMO_REAJUSTE,
                   CASE WHEN @SofreReajuste = 0 THEN NULL WHEN r.ID_INDICE = @IdIndice AND r.MES_BASE = @MesBase AND r.NUMERO_INDICE_BASE > 0 THEN r.NUMERO_INDICE_BASE ELSE @NumeroBase END,
                   COALESCE(j.VALOR_CONTRATO, r.VALOR_BASE, p.VALOR - ISNULL(rn.ENCARGOS, 0)),
                   COALESCE(NULLIF(FIN.fn_FIN_Tipo_Parcela_Nome(LEFT(j.TIPO, 30), 'ARRUMADO'), N''), @TipoParcela, NULLIF(r.TIPO_PARCELA, N''), @TipoSugerido),
                   COALESCE(j.NUMERO, r.NUMERO_PARCELA, p.NUMERO), COALESCE(j.TOTAL, r.QTD_PARCELAS, p.QTD_PARCELAS), ISNULL(rn.ENCARGOS, 0)
            FROM #J j
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = j.ID_PARCELA
            LEFT JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = p.ID_PARCELA
            LEFT JOIN FIN.Renegociacao_Parcela rn ON rn.ID_PARCELA = p.ID_PARCELA;

            -- campos que faltam ou não fecham (a lista continua na tela)
            IF @SofreReajuste = 1 AND @CodIndice IS NULL
                SET @Recusa = N'Escolha o índice do reajuste.';
            ELSE IF @SofreReajuste = 1 AND @MesBase IS NULL
                SET @Recusa = N'Informe o mês da data-base.';
            ELSE IF EXISTS (SELECT 1 FROM #D WHERE ISNULL(VALOR_BASE, 0) <= 0)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), NUMERO) FROM #D WHERE ISNULL(VALOR_BASE, 0) <= 0 ORDER BY NUMERO) + N': informe o valor do contrato (maior que zero).';
            ELSE IF EXISTS (SELECT 1 FROM #D WHERE NUM_CONTRATO < 1 OR QTD_CONTRATO > 999 OR NUM_CONTRATO > QTD_CONTRATO)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), NUMERO) FROM #D WHERE NUM_CONTRATO < 1 OR QTD_CONTRATO > 999 OR NUM_CONTRATO > QTD_CONTRATO ORDER BY NUMERO)
                            + N': confira o nº e o total de parcelas (o nº vai de 1 até o total).';
            ELSE IF @SofreReajuste = 1 AND EXISTS (SELECT 1 FROM #D WHERE NUMERO_BASE IS NULL)
                SET @Recusa = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N' ainda não foi cadastrado (Cadastros › Índices de reajuste).';

            -- valor com o último índice aplicado e o que protege o valor (regras 2 e 3)
            IF @Recusa = N'' AND @IdRj IS NOT NULL
            BEGIN
                SET @EtapaAtual = 'Cálculo';
                UPDATE #D SET FATOR = CAST(ROUND(@NumeroRj / NULLIF(NUMERO_BASE, 0), @Casas) AS DECIMAL(18,8));
                UPDATE #D SET VALOR_ULTIMO = CAST(ROUND(VALOR_BASE * FATOR, 2) + ENCARGOS AS DECIMAL(18,2));

                UPDATE d
                   SET d.TRAVADA = 1, d.MENSAGEM = t.MOTIVO
                FROM #D d
                CROSS APPLY (SELECT CASE
                        WHEN d.SIT_PARCELA = 'PAGA' THEN N'Parcela já recebida: o valor não muda.'
                        WHEN EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = d.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
                             THEN N'Parcela com boleto ativo: fica com o valor do boleto.'
                        WHEN EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(d.ID_PARCELA) v INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                                     WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0)
                             THEN N'Parcela com baixa parcial: o valor não muda.'
                        WHEN d.VALOR_BAIXADO > 0 AND d.VALOR_ULTIMO <= d.VALOR_BAIXADO THEN N'O valor ficaria menor ou igual ao crédito já abatido.'
                        WHEN @MesFechado <> N'' THEN @MesFechado
                        WHEN d.DT_VENCIMENTO < @VencDeRj AND @VencidasRj = 0 THEN N'Vence antes de ' + CONVERT(NVARCHAR(10), @VencDeRj, 103) + N': o último reajuste não vale para ela.'
                        ELSE N'' END AS MOTIVO) t
                WHERE d.VALOR_ULTIMO <> d.VALOR_ANTES AND t.MOTIVO <> N'';

                IF EXISTS (SELECT 1 FROM #D WHERE TRAVADA = 0 AND VALOR_ULTIMO <> VALOR_ANTES)
                    SET @Oferece = 1;
                IF @AplicarUltimo = 1
                    UPDATE #D SET VALOR_DEPOIS = VALOR_ULTIMO WHERE TRAVADA = 0;
            END;

            UPDATE #D
               SET ACAO = CASE WHEN TINHA = 0 THEN 'INCLUIR'
                               WHEN aSOFRE <> @SofreReajuste OR ISNULL(aID_INDICE, 0) <> ISNULL(@IdIndice, 0) OR ISNULL(aMES_BASE, '19000101') <> ISNULL(@MesBase, '19000101')
                                    OR aVALOR_BASE <> VALOR_BASE OR aTIPO <> TIPO COLLATE Latin1_General_BIN2 OR ISNULL(aNUMERO, 0) <> ISNULL(NUM_CONTRATO, 0) OR ISNULL(aQTD, 0) <> ISNULL(QTD_CONTRATO, 0)
                                    OR VALOR_DEPOIS <> VALOR_ANTES THEN 'ALTERAR'
                               ELSE 'IGUAL' END;

            SELECT @QtdGravar   = ISNULL(SUM(CASE WHEN ACAO <> 'IGUAL' THEN 1 ELSE 0 END), 0),
                   @QtdValor    = ISNULL(SUM(CASE WHEN VALOR_DEPOIS <> VALOR_ANTES THEN 1 ELSE 0 END), 0),
                   @QtdTravadas = ISNULL(SUM(CASE WHEN TRAVADA = 1 AND @AplicarUltimo = 1 THEN 1 ELSE 0 END), 0),
                   @PedeMotivo  = ISNULL(MAX(CASE WHEN ACAO = 'ALTERAR' AND aDT_ULTIMO IS NOT NULL THEN 1 ELSE 0 END), 0),
                   @TotalDepois = SUM(VALOR_DEPOIS)
            FROM #D;

            -- B5b: o boleto feito no site do banco fica com o valor antigo (só avisa)
            UPDATE d SET d.MENSAGEM = N'Tem boleto feito no site do Sicredi, que fica com o valor antigo: acerte no site do banco.'
            FROM #D d
            INNER JOIN COBR.Boleto_Site s ON s.ID_PARCELA = d.ID_PARCELA AND s.ATIVO = 1
            WHERE d.VALOR_DEPOIS <> d.VALOR_ANTES AND d.VALOR_DEPOIS - d.VALOR_BAIXADO <> s.VALOR;
            SET @QtdSite = @@ROWCOUNT;

            IF @Recusa = N'' AND @QtdGravar = 0
                SET @Recusa = N'Nada mudou: as parcelas já têm estes dados.';
            ELSE IF @Recusa = N'' AND @SomenteConferir = 0 AND @TotalPrevia IS NOT NULL AND @TotalPrevia <> @TotalDepois
                SET @Recusa = N'Alguma parcela mudou enquanto a prévia estava aberta. Confira a prévia de novo.';
            ELSE IF @Recusa = N'' AND @SomenteConferir = 0 AND @PedeMotivo = 1 AND LEN(@Motivo) < 5
                SET @Recusa = N'Há parcela que já foi reajustada: informe o motivo da correção.';
        END;

        ---------------------------------------------------------------------
        -- 3) Gravação
        ---------------------------------------------------------------------
        IF @Recusa = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @DescLote = N'Dados de reajuste do lançamento nº ' + CONVERT(NVARCHAR(20), @IdLancamento)
                          + CASE WHEN @SofreReajuste = 1 THEN N' (' + @CodIndice + N', data-base ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N')' ELSE N' (valor fixo)' END;
            EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE_DADOS', @Descricao = @DescLote,
                 @TabelaReferencia = N'FIN.Lancamento', @IdReferencia = @IdLancamento, @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

            INSERT INTO FIN.Reajuste_Dados (ID_LANCAMENTO, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, ID_REAJUSTE_USADO, QTD_PARCELAS, QTD_VALOR_MUDOU, VALOR_ANTES, VALOR_DEPOIS, MOTIVO, ID_LOTE, USUARIO_CRIACAO)
            SELECT @IdLancamento, @SofreReajuste, @IdIndice, @MesBase, CASE WHEN @QtdValor > 0 THEN @IdRj END, @QtdGravar, @QtdValor,
                   SUM(d.VALOR_ANTES), SUM(d.VALOR_DEPOIS), @Motivo, @IdLote, @Usuario
            FROM #D d WHERE d.ACAO <> 'IGUAL';
            SET @IdDados = SCOPE_IDENTITY();

            UPDATE r
               SET r.SOFRE_REAJUSTE = @SofreReajuste, r.ID_INDICE = @IdIndice, r.MES_BASE = @MesBase, r.NUMERO_INDICE_BASE = d.NUMERO_BASE,
                   r.VALOR_BASE = d.VALOR_BASE, r.TIPO_PARCELA = ISNULL(d.TIPO, N''), r.NUMERO_PARCELA = d.NUM_CONTRATO, r.QTD_PARCELAS = d.QTD_CONTRATO,
                   r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela_Reajuste r
            INNER JOIN #D d ON d.ID_PARCELA = r.ID_PARCELA
            WHERE d.ACAO = 'ALTERAR';

            INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS, OBSERVACAO, USUARIO_CRIACAO)
            SELECT d.ID_PARCELA, @SofreReajuste, @IdIndice, @MesBase, d.NUMERO_BASE, d.VALOR_BASE, ISNULL(d.TIPO, N''), d.NUM_CONTRATO, d.QTD_CONTRATO, N'Informado na ficha do lançamento.', @Usuario
            FROM #D d WHERE d.ACAO = 'INCLUIR';

            -- o valor já traz este índice: a parcela atualizada (ou que já estava igual) guarda o mês e o fator
            IF @AplicarUltimo = 1 AND @IdRj IS NOT NULL
                UPDATE r
                   SET r.ULTIMO_MES_INDICE = @MesRj, r.ULTIMO_FATOR = d.FATOR, r.DT_ULTIMO_REAJUSTE = SYSDATETIME()
                FROM FIN.Parcela_Reajuste r
                INNER JOIN #D d ON d.ID_PARCELA = r.ID_PARCELA
                WHERE d.ACAO <> 'IGUAL' AND d.VALOR_DEPOIS = d.VALOR_ULTIMO AND d.SIT_PARCELA IN ('ABERTA', 'PARCIAL');

            IF @QtdValor > 0
            BEGIN
                UPDATE p
                   SET p.VALOR = d.VALOR_DEPOIS, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela p
                INNER JOIN #D d ON d.ID_PARCELA = p.ID_PARCELA
                WHERE d.VALOR_DEPOIS <> d.VALOR_ANTES;

                UPDATE l
                   SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento l
                INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO <> 'CANCELADA' GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
                WHERE l.VALOR_TOTAL <> s.TOTAL;
            END;

            INSERT INTO FIN.Reajuste_Dados_Item (ID_REAJUSTE_DADOS, ID_PARCELA, TINHA_DADOS, SOFRE_ANTES, ID_INDICE_ANTES, MES_BASE_ANTES, NUMERO_INDICE_BASE_ANTES, VALOR_BASE_ANTES,
                                                 TIPO_PARCELA_ANTES, NUMERO_PARCELA_ANTES, QTD_PARCELAS_ANTES, ULTIMO_MES_ANTES, ULTIMO_FATOR_ANTES, DT_ULTIMO_ANTES, VALOR_ANTES,
                                                 SOFRE_DEPOIS, ID_INDICE_DEPOIS, MES_BASE_DEPOIS, VALOR_BASE_DEPOIS, TIPO_PARCELA_DEPOIS, NUMERO_PARCELA_DEPOIS, QTD_PARCELAS_DEPOIS, ULTIMO_MES_DEPOIS, VALOR_DEPOIS)
            SELECT @IdDados, d.ID_PARCELA, d.TINHA, d.aSOFRE, d.aID_INDICE, d.aMES_BASE, d.aNUMERO_BASE, d.aVALOR_BASE,
                   d.aTIPO, d.aNUMERO, d.aQTD, d.aULTIMO_MES, d.aULTIMO_FATOR, d.aDT_ULTIMO, d.VALOR_ANTES,
                   r.SOFRE_REAJUSTE, r.ID_INDICE, r.MES_BASE, r.VALOR_BASE, r.TIPO_PARCELA, r.NUMERO_PARCELA, r.QTD_PARCELAS, r.ULTIMO_MES_INDICE, p.VALOR
            FROM #D d
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = d.ID_PARCELA
            INNER JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = d.ID_PARCELA
            WHERE d.ACAO <> 'IGUAL';

            EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdGravar;
        END;

        -- recusa: nada foi gravado até aqui, então só fecha a transação e solta as travas
        IF @AbriuTran = 1
        BEGIN
            COMMIT TRANSACTION;
            SET @AbriuTran = 0;
        END;

        SET @EtapaAtual = 'Resultado';
        SELECT @Sucesso = CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END,
               @Mensagem = CASE WHEN @Recusa <> N'' THEN @Recusa
                                ELSE CAST(@QtdGravar AS NVARCHAR(10)) + CASE WHEN @SomenteConferir = 1 THEN N' parcela(s) vão receber os dados' ELSE N' parcela(s) com os dados de reajuste gravados' END
                                   + CASE WHEN @QtdValor > 0 THEN N'; ' + CAST(@QtdValor AS NVARCHAR(10)) + CASE WHEN @SomenteConferir = 1 THEN N' mudam' ELSE N' mudaram' END
                                               + N' de valor com o ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesRj, 103), 7) ELSE N'' END
                                   + CASE WHEN @QtdTravadas > 0 THEN N'; ' + CAST(@QtdTravadas AS NVARCHAR(10)) + N' ficam com o valor de hoje' ELSE N'' END + N'.'
                                   + CASE WHEN @QtdSite > 0 THEN N' Atenção: ' + CAST(@QtdSite AS NVARCHAR(10)) + N' com boleto feito no site do Sicredi, que fica com o valor antigo.' ELSE N'' END END;

        IF @SemLista = 1
            INSERT INTO #D (ID_PARCELA) VALUES (0);
        SELECT NULLIF(d.ID_PARCELA, 0) AS ID_PARCELA, d.NUMERO, d.QTD_PARCELAS, d.DT_VENCIMENTO, d.SIT_PARCELA AS SITUACAO_PARCELA,
               d.VALOR_ANTES, d.VALOR_DEPOIS, CAST(d.VALOR_DEPOIS - d.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
               ISNULL(d.TIPO, N'') AS TIPO_PARCELA, d.VALOR_BASE AS VALOR_CONTRATO, d.NUM_CONTRATO AS NUMERO_CONTRATO, d.QTD_CONTRATO AS TOTAL_CONTRATO,
               d.NUMERO_BASE AS NUMERO_INDICE_BASE, d.FATOR, d.TINHA AS TINHA_DADOS, d.aSOFRE AS SOFRE_ATUAL, d.aID_INDICE AS ID_INDICE_ATUAL, d.aMES_BASE AS MES_BASE_ATUAL,
               d.aULTIMO_MES AS ULTIMO_MES_INDICE, d.ACAO, d.TRAVADA, d.MENSAGEM,
               @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @IdDados AS ID_REAJUSTE_DADOS, @Oferece AS OFERECE_ATUALIZAR,
               CASE WHEN @IdRj IS NOT NULL THEN @MesRj END AS MES_ULTIMO_INDICE, @PedeMotivo AS PEDE_MOTIVO, @TotalDepois AS TOTAL_DEPOIS, @QtdValor AS QTD_VALOR_MUDA
        FROM #D d
        ORDER BY d.DT_VENCIMENTO, d.NUMERO;

        DROP TABLE IF EXISTS #D;
        DROP TABLE IF EXISTS #J;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @Nulo = NULL;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, CAST(NULL AS SMALLINT) AS NUMERO, CAST(NULL AS SMALLINT) AS QTD_PARCELAS, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS VARCHAR(10)) AS SITUACAO_PARCELA,
               CAST(NULL AS DECIMAL(18,2)) AS VALOR_ANTES, CAST(NULL AS DECIMAL(18,2)) AS VALOR_DEPOIS, CAST(NULL AS DECIMAL(18,2)) AS DIFERENCA,
               CAST(N'' AS NVARCHAR(30)) AS TIPO_PARCELA, CAST(NULL AS DECIMAL(18,2)) AS VALOR_CONTRATO, CAST(NULL AS INT) AS NUMERO_CONTRATO, CAST(NULL AS INT) AS TOTAL_CONTRATO,
               CAST(NULL AS DECIMAL(18,6)) AS NUMERO_INDICE_BASE, CAST(NULL AS DECIMAL(18,8)) AS FATOR, CAST(NULL AS BIT) AS TINHA_DADOS, CAST(NULL AS BIT) AS SOFRE_ATUAL, CAST(NULL AS INT) AS ID_INDICE_ATUAL, CAST(NULL AS DATE) AS MES_BASE_ATUAL,
               CAST(NULL AS DATE) AS ULTIMO_MES_INDICE, CAST('IGUAL' AS VARCHAR(8)) AS ACAO, CAST(0 AS BIT) AS TRAVADA, CAST(N'' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS BIT) AS SUCESSO_GERAL, CAST(N'Não foi possível gravar os dados de reajuste. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM_GERAL,
               CAST(NULL AS INT) AS ID_REAJUSTE_DADOS, CAST(0 AS BIT) AS OFERECE_ATUALIZAR, CAST(NULL AS DATE) AS MES_ULTIMO_INDICE, CAST(0 AS BIT) AS PEDE_MOTIVO, CAST(NULL AS DECIMAL(18,2)) AS TOTAL_DEPOIS, 0 AS QTD_VALOR_MUDA;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #D;
            DROP TABLE IF EXISTS #J;
        END;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Planilha_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Planilha_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Linhas da planilha das parcelas de venda de um mês (P33a2,
                pedido da Renata: "data de vencimento, tipo de parcela, nº da
                parcela, nome do cliente e valor da parcela a vencer, para o
                mês seguinte ao reajuste"): todas as parcelas de venda
                (FIN.Parcela_Reajuste) ABERTAS ou PARCIAIS que vencem no mês
                @MesVencimento (padrão: o mês seguinte ao atual), as que sofrem
                reajuste e as de valor fixo, com a empresa, a obra e a unidade
                (para a planilha por empresa) e o saldo. Tipo pelo parâmetro
                FIN_REAJUSTE_TIPO_PARCELA (ACCESS ou ARRUMADO). @IdEmpresa
                limita a uma empresa. Permissão: EXPORTAR em FIN_REAJUSTE.
                Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
    v1.1 (24/12/2026) - P40a: a parcela de renegociação mostra a obra, a unidade
                        e o cliente da venda de origem.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Planilha_Listar]
    @IdUsuario      INT,
    @MesVencimento  DATE = NULL,
    @IdEmpresa      INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Planilha_Listar]';
    DECLARE @De DATE, @Ate DATE, @Modo VARCHAR(10);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'EXPORTAR') = 0
            THROW 50001, N'Você não tem permissão para gerar a planilha das parcelas.', 1;

        SET @De  = DATEFROMPARTS(YEAR(ISNULL(@MesVencimento, DATEADD(MONTH, 1, SYSDATETIME()))), MONTH(ISNULL(@MesVencimento, DATEADD(MONTH, 1, SYSDATETIME()))), 1);
        SET @Ate = EOMONTH(@De);
        SET @Modo = CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_REAJUSTE_TIPO_PARCELA'), N'ACCESS')))) = N'ARRUMADO' THEN 'ARRUMADO' ELSE 'ACCESS' END;

        SELECT ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)                                    AS EMPRESA,
               ISNULL(NULLIF(va.OBRA, N''), ISNULL(CONVERT(NVARCHAR(20), c.CODIGO) + N' - ' + c.DESCRICAO, N'')) AS OBRA,
               ISNULL(va.IMOVEL, N'')                                                                 AS UNIDADE,
               p.DT_VENCIMENTO,
               FIN.fn_FIN_Tipo_Parcela_Nome(r.TIPO_PARCELA, @Modo)                                     AS TIPO_PARCELA,
               CONVERT(NVARCHAR(5), ISNULL(r.NUMERO_PARCELA, p.NUMERO)) + N'/' + CONVERT(NVARCHAR(5), ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS)) AS NUMERO_PARCELA,
               ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N''))                                    AS CLIENTE,
               p.VALOR,
               p.SALDO,
               r.SOFRE_REAJUSTE,
               r.ULTIMO_MES_INDICE,
               r.ULTIMO_FATOR,
               p.ID_PARCELA, l.ID_LANCAMENTO, l.ID_EMPRESA, @De AS MES_VENCIMENTO
        FROM FIN.Parcela_Reajuste r WITH (NOLOCK)
        INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = r.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN CAD.Empresa e    WITH (NOLOCK) ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT JOIN CAD.Centro_Custo c WITH (NOLOCK) ON c.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT JOIN FIN.Lancamento_Venda_Access va WITH (NOLOCK) ON va.ID_LANCAMENTO = CASE WHEN l.ORIGEM = 'ACORDO' THEN l.ID_ORIGEM ELSE l.ID_LANCAMENTO END
        WHERE p.DT_VENCIMENTO BETWEEN @De AND @Ate
          AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
          AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
          AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
        ORDER BY ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL), p.DT_VENCIMENTO, ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N'')), p.ID_PARCELA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível montar a planilha das parcelas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Valor_Atualizado_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Valor_Atualizado_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Valor atualizado das parcelas de um lançamento a receber numa
                data (P44e / P41: parcela em processo judicial do Maui, quando
                o advogado pede o valor atualizado). SÓ SIMULAÇÃO: não muda a
                parcela nem o reajuste automático (sugestão aprovada no plano
                P44). Por parcela em aberto (com @SoVencidas = 1, só as
                vencidas até a data):
                  - saldo = valor da parcela - valor já baixado;
                  - correção monetária pelo índice (o da parcela; sem ele,
                    @IdIndice ou o primeiro índice ativo): fator = número-índice
                    do mês de destino ÷ número-índice do mês de partida, com
                    FIN_REAJUSTE_CASAS_FATOR casas;
                      mês de destino = mês da data do cálculo menos
                        FIN_REAJUSTE_MESES_APOS_INDICE (o índice que vale na
                        data, como no reajuste); sem esse mês cadastrado, o
                        último mês que houver antes dele;
                      mês de partida = o último índice já aplicado na parcela
                        (ULTIMO_MES_INDICE); sem reajuste aplicado, a
                        data-base (MES_BASE) se a parcela sofre reajuste; nos
                        demais casos (fora do reajuste ou sem data-base) o
                        índice que valia no vencimento (mês do vencimento
                        menos FIN_REAJUSTE_MESES_APOS_INDICE);
                      @MesPartida informado = esse mês para todas as parcelas
                        (quando o advogado ou o contrato pedem outro início);
                      partida depois do destino ou sem número-índice = sem
                      correção (fator 1, com o motivo em OBS);
                  - multa (@MultaPerc; vazio = FIN_BAIXA_MULTA_PERC) sobre o
                    saldo corrigido, uma vez, se vencida depois da carência
                    (FIN_BAIXA_CARENCIA_DIAS);
                  - juros (@JurosMesPerc; vazio = FIN_BAIXA_JUROS_MES_PERC)
                    ao mês, simples, pro rata dia (mês de 30 dias), sobre o
                    saldo corrigido, do vencimento até a data do cálculo (como
                    a sugestão da baixa, fn_FIN_Baixa_Sugerir);
                  - TOTAL = saldo corrigido + multa + juros.
                Permissão: VER em FIN_RECEBER. Só lançamento a receber.
                Devolve uma linha por parcela (com os dados do lançamento e
                dos percentuais usados em todas as linhas).
  Changelog:
    v1.0 (13/12/2026) - Criação (P44e).
    v1.1 (24/12/2026) - PF1: vencimento em dia sem banco, até o próximo dia
                        útil, não é atraso (mesma regra da baixa e do boleto).
    v1.2 (24/12/2026) - P40a: os encargos de uma renegociação, dentro da
                        parcela e ainda não pagos, não são corrigidos.

  Homologação (ensaio SISTEMACMJ):
    -- EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = 1, @IdLancamento = 32007, @DtCalculo = '20261213';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Valor_Atualizado_Listar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT,
    @DtCalculo     DATE         = NULL,
    @SoVencidas    BIT          = 1,
    @MultaPerc     DECIMAL(9,4) = NULL,
    @JurosMesPerc  DECIMAL(9,4) = NULL,
    @IdIndice      INT          = NULL,
    @MesPartida    DATE         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Valor_Atualizado_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MesesApos  INT;
    DECLARE @Casas      INT;
    DECLARE @Carencia   INT;
    DECLARE @MesDestino DATE;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as contas a receber.', 1;
        IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (NOLOCK) WHERE l.ID_LANCAMENTO = @IdLancamento AND l.TIPO = 'R')
            THROW 50001, N'Lançamento a receber não encontrado.', 1;

        SET @DtCalculo    = ISNULL(@DtCalculo, CAST(SYSDATETIME() AS DATE));
        SET @MultaPerc    = ISNULL(@MultaPerc, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0));
        SET @JurosMesPerc = ISNULL(@JurosMesPerc, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0));
        SET @MesesApos    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 1);
        SET @Casas        = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        SET @Carencia     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_BAIXA_CARENCIA_DIAS'), 0);
        IF @MultaPerc < 0 OR @MultaPerc > 100 OR @JurosMesPerc < 0 OR @JurosMesPerc > 100
            THROW 50001, N'Percentual de multa ou de juros inválido (0 a 100).', 1;
        IF @IdIndice IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Indice WITH (NOLOCK) WHERE ID_INDICE = @IdIndice)
            THROW 50001, N'Índice não encontrado.', 1;
        IF @IdIndice IS NULL
            SELECT TOP (1) @IdIndice = i.ID_INDICE FROM CAD.Indice i WITH (NOLOCK) WHERE i.ATIVO = 1 ORDER BY i.SISTEMA DESC, i.ID_INDICE;

        SET @MesDestino = DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(@DtCalculo), MONTH(@DtCalculo), 1));

        DROP TABLE IF EXISTS #P;
        SET @EtapaAtual = 'Parcelas';
        SELECT pa.ID_PARCELA, pa.NUMERO, pa.QTD_PARCELAS, pa.DT_VENCIMENTO, pa.VALOR, pa.VALOR_BAIXADO,
               CAST(pa.VALOR - pa.VALOR_BAIXADO AS DECIMAL(18,2)) AS SALDO,
               CAST(ISNULL(pr.SOFRE_REAJUSTE, 0) AS BIT) AS SOFRE_REAJUSTE,
               ISNULL(pr.ID_INDICE, @IdIndice) AS ID_INDICE,
               CAST(COALESCE(DATEFROMPARTS(YEAR(@MesPartida), MONTH(@MesPartida), 1),
                             pr.ULTIMO_MES_INDICE,
                             CASE WHEN pr.SOFRE_REAJUSTE = 1 THEN pr.MES_BASE END,
                             DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(pa.DT_VENCIMENTO), MONTH(pa.DT_VENCIMENTO), 1))) AS DATE) AS MES_PARTIDA,
               CAST(CASE WHEN @MesPartida IS NOT NULL THEN N'informado'
                         WHEN pr.ULTIMO_MES_INDICE IS NOT NULL THEN N'último reajuste'
                         WHEN pr.SOFRE_REAJUSTE = 1 AND pr.MES_BASE IS NOT NULL THEN N'data-base'
                         ELSE N'vencimento' END AS NVARCHAR(20)) AS PARTIDA_POR,
               ISNULL(pr.TIPO_PARCELA, N'') AS TIPO_PARCELA,
               CAST(CASE WHEN ISNULL(rn.ENCARGOS, 0) > pa.VALOR_BAIXADO THEN rn.ENCARGOS - pa.VALOR_BAIXADO ELSE 0 END AS DECIMAL(18,2)) AS FIXO
        INTO #P
        FROM FIN.Parcela pa WITH (NOLOCK)
        LEFT JOIN FIN.Parcela_Reajuste pr WITH (NOLOCK) ON pr.ID_PARCELA = pa.ID_PARCELA
        LEFT JOIN FIN.Renegociacao_Parcela rn WITH (NOLOCK) ON rn.ID_PARCELA = pa.ID_PARCELA
        WHERE pa.ID_LANCAMENTO = @IdLancamento
          AND pa.SITUACAO IN ('ABERTA', 'PARCIAL')
          AND (@SoVencidas = 0 OR pa.DT_VENCIMENTO <= @DtCalculo);

        SET @EtapaAtual = 'Cálculo';
        ;WITH I AS (
            SELECT p.*,
                   dest.MES AS MES_DESTINO, dest.NUMERO_INDICE AS IDX_DESTINO,
                   (SELECT v.NUMERO_INDICE FROM CAD.Indice_Valor v WITH (NOLOCK) WHERE v.ID_INDICE = p.ID_INDICE AND v.MES = p.MES_PARTIDA) AS IDX_PARTIDA
            FROM #P p
            OUTER APPLY (SELECT TOP (1) v.MES, v.NUMERO_INDICE FROM CAD.Indice_Valor v WITH (NOLOCK)
                         WHERE v.ID_INDICE = p.ID_INDICE AND v.MES <= @MesDestino ORDER BY v.MES DESC) dest),
        F AS (
            SELECT i.*,
                   CAST(CASE WHEN i.IDX_DESTINO IS NULL OR i.IDX_PARTIDA IS NULL OR i.IDX_PARTIDA = 0 OR i.MES_PARTIDA >= i.MES_DESTINO THEN 1
                             ELSE ROUND(i.IDX_DESTINO / i.IDX_PARTIDA, @Casas) END AS DECIMAL(18,8)) AS FATOR,
                   CAST(CASE WHEN i.IDX_DESTINO IS NULL THEN N'Sem número-índice cadastrado: sem correção.'
                             WHEN i.IDX_PARTIDA IS NULL THEN N'Sem número-índice do mês de partida: sem correção.'
                             WHEN i.MES_PARTIDA >= i.MES_DESTINO THEN N'Já corrigida até o índice da data.'
                             ELSE N'' END AS NVARCHAR(120)) AS OBS,
                   CASE WHEN @DtCalculo > SIS.fn_SIS_Dia_Util_Ajustar(i.DT_VENCIMENTO, 'BANCO', 'PROXIMO') THEN DATEDIFF(DAY, i.DT_VENCIMENTO, @DtCalculo) ELSE 0 END AS DIAS_ATRASO
            FROM I i),
        C AS (
            SELECT f.*, CAST(ROUND((f.SALDO - f.FIXO) * f.FATOR, 2) + f.FIXO AS DECIMAL(18,2)) AS SALDO_CORRIGIDO
            FROM F f),
        E AS (
            SELECT c.*,
                   CAST(CASE WHEN c.DIAS_ATRASO > @Carencia THEN ROUND(c.SALDO_CORRIGIDO * @MultaPerc / 100, 2) ELSE 0 END AS DECIMAL(18,2)) AS MULTA,
                   CAST(CASE WHEN c.DIAS_ATRASO > @Carencia THEN ROUND(c.SALDO_CORRIGIDO * @JurosMesPerc / 100 / 30 * c.DIAS_ATRASO, 2) ELSE 0 END AS DECIMAL(18,2)) AS JUROS
            FROM C c)
        SELECT e.ID_PARCELA, e.NUMERO, e.QTD_PARCELAS, e.TIPO_PARCELA, e.DT_VENCIMENTO, e.VALOR, e.VALOR_BAIXADO, e.SALDO, e.SOFRE_REAJUSTE,
               CAST(ISNULL(ix.CODIGO, '') AS VARCHAR(20))                  AS INDICE,
               e.MES_PARTIDA, e.PARTIDA_POR, e.MES_DESTINO,
               e.FATOR,
               e.SALDO_CORRIGIDO,
               CAST(e.SALDO_CORRIGIDO - e.SALDO AS DECIMAL(18,2))          AS CORRECAO,
               e.DIAS_ATRASO, e.MULTA, e.JUROS,
               CAST(e.SALDO_CORRIGIDO + e.MULTA + e.JUROS AS DECIMAL(18,2)) AS TOTAL,
               e.OBS,
               @DtCalculo                                                   AS DT_CALCULO,
               @MultaPerc                                                   AS MULTA_PERC,
               @JurosMesPerc                                                AS JUROS_MES_PERC,
               CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150))                  AS CLIENTE,
               CAST(l.HISTORICO AS NVARCHAR(200))                           AS HISTORICO,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(100))             AS CENTRO,
               CAST(emp.RAZAO_SOCIAL AS NVARCHAR(150))                      AS EMPRESA
        FROM E e
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)      ON l.ID_LANCAMENTO = @IdLancamento
        INNER JOIN CAD.Empresa emp WITH (NOLOCK)       ON emp.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)         ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK)   ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Indice ix WITH (NOLOCK)         ON ix.ID_INDICE = e.ID_INDICE
        ORDER BY e.DT_VENCIMENTO, e.NUMERO;

        DROP TABLE IF EXISTS #P;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
            IF ERROR_NUMBER() <> 50001
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Receitas_Recebidas_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Receitas_Recebidas_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Receitas recebidas no mês (R16 da Renata; regime de caixa),
                tela Financeiro › Receitas recebidas (FIN_RECEITAS_RECEBIDAS,
                FIN-0014): a planilha que ela manda todo mês, por empresa, ao
                departamento fiscal do contador.
                Pela data do pagamento (FIN.Baixa.DT_PAGAMENTO) dentro do mês;
                só baixas vivas (sem estorno e não estornadas, mesma regra da
                fn_FIN_Parcela_Baixa_Viva); só contas a receber; permuta entra.
                Integrações que entram: parâmetro FIN_RECEITAS_INTEGRACOES
                (padrão COMPLETA,SO_CONTABIL; "Não integra" fica fora).
                Uma linha por empresa e cliente, com a soma do mês:
                  VALOR_PARCELAS = principal - desconto - abatimento - retenção
                                   (a parcela quitada, já com o desconto);
                  JUROS_MULTA    = juros + multa + correção monetária;
                  TOTAL          = o que entrou na conta (VALOR_LIQUIDO).
                @IdEmpresa vazio = todas as empresas (a tela separa um Excel
                por empresa). Permissão: VER em FIN_RECEITAS_RECEBIDAS.
                Devolve: ID_EMPRESA, EMPRESA, CNPJ, REGIME_TRIBUTARIO,
                ID_PESSOA, CLIENTE, CPF_CNPJ, QTD_PARCELAS, QTD_BAIXAS,
                VALOR_PARCELAS, JUROS_MULTA, TOTAL, ordenado por empresa e
                cliente.
  Changelog:
    v1.0 (19/12/2026) - Criação (R16, M4a).
    v1.1 (24/12/2026) - P40a: a parte da parcela renegociada que é juros e multa
                        antigos sai em JUROS_MULTA (fn_FIN_Baixa_Encargo_Acordo);
                        a baixa sem dinheiro da parcela antiga não aparece.

  Homologação (LOCAL): ver sql/testes/FIN/R16_Homologacao_Receitas_Recebidas.sql.
    -- EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = 1, @Ano = 2026, @Mes = 11;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Receitas_Recebidas_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT      = NULL,
    @Ano        SMALLINT = NULL,
    @Mes        TINYINT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Receitas_Recebidas_Listar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @DtDe         DATE;
    DECLARE @DtAte        DATE;
    DECLARE @Integracoes  NVARCHAR(200);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEITAS_RECEBIDAS', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as receitas recebidas.', 1;

        -- padrão: o mês passado
        IF @Ano IS NULL OR @Mes IS NULL
            SELECT @Ano = YEAR(EOMONTH(SYSDATETIME(), -1)), @Mes = MONTH(EOMONTH(SYSDATETIME(), -1));
        IF @Mes NOT BETWEEN 1 AND 12 OR @Ano NOT BETWEEN 2000 AND 2100
            THROW 50001, N'Mês ou ano inválido.', 1;
        SET @DtDe  = DATEFROMPARTS(@Ano, @Mes, 1);
        SET @DtAte = EOMONTH(@DtDe);
        SET @Integracoes = N',' + REPLACE(UPPER(ISNULL(NULLIF(SIS.fn_SIS_Parametro('FIN_RECEITAS_INTEGRACOES'), N''), N'COMPLETA,SO_CONTABIL')), N' ', N'') + N',';

        SET @EtapaAtual = 'Linhas';
        SELECT e.ID_EMPRESA,
               CAST(e.RAZAO_SOCIAL AS NVARCHAR(150))           AS EMPRESA,
               e.CNPJ,
               e.REGIME_TRIBUTARIO,
               l.ID_PESSOA,
               CAST(ISNULL(p.NOME, N'(sem cliente)') AS NVARCHAR(150)) AS CLIENTE,
               CAST(ISNULL(p.CPF_CNPJ, '') AS VARCHAR(14))     AS CPF_CNPJ,
               CAST(COUNT(DISTINCT b.ID_PARCELA) AS INT)       AS QTD_PARCELAS,
               CAST(COUNT(*) AS INT)                           AS QTD_BAIXAS,
               CAST(SUM(b.VALOR_PRINCIPAL - b.DESCONTO - b.ABATIMENTO - b.RETENCAO - ea.ENCARGO) AS DECIMAL(18,2)) AS VALOR_PARCELAS,
               CAST(SUM(b.JUROS + b.MULTA + b.CORRECAO + ea.ENCARGO) AS DECIMAL(18,2))                           AS JUROS_MULTA,
               CAST(SUM(b.VALOR_LIQUIDO) AS DECIMAL(18,2))                                          AS TOTAL
        FROM FIN.Baixa b WITH (NOLOCK)
        INNER JOIN FIN.Parcela pa WITH (NOLOCK)    ON pa.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)  ON l.ID_LANCAMENTO = pa.ID_LANCAMENTO
        INNER JOIN CAD.Empresa e WITH (NOLOCK)     ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa p WITH (NOLOCK)      ON p.ID_PESSOA = l.ID_PESSOA
        CROSS APPLY FIN.fn_FIN_Baixa_Encargo_Acordo(b.ID_BAIXA) ea
        WHERE b.DT_PAGAMENTO BETWEEN @DtDe AND @DtAte
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
          AND NOT EXISTS (SELECT 1 FROM FIN.Renegociacao_Origem ro WITH (NOLOCK) WHERE ro.ID_BAIXA = b.ID_BAIXA)
          AND l.TIPO = 'R'
          AND l.PREVISAO = 0
          AND CHARINDEX(N',' + l.INTEGRACAO + N',', @Integracoes) > 0
          AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
        GROUP BY e.ID_EMPRESA, e.RAZAO_SOCIAL, e.CNPJ, e.REGIME_TRIBUTARIO, l.ID_PESSOA, p.NOME, p.CPF_CNPJ
        ORDER BY e.RAZAO_SOCIAL, CLIENTE;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Ficha do lançamento (Contas a pagar / a receber): dados do
                documento com os nomes do que foi escolhido, as parcelas
                (PARCELAS, JSON, com QTD_BAIXAS e TRAVADA), as baixas (BAIXAS,
                JSON, só consulta até a etapa 04g) e os avisos já confirmados
                (AVISOS_CONFIRMADOS, JSON). Situação para a tela: TEM_BAIXA,
                NA_LIXEIRA, MES_FECHADO, PODE_ALTERAR (permissão + situação +
                origem), PODE_CANCELAR e PODE_EXCLUIR.
                Permissão: VER em FIN_PAGAR / FIN_RECEBER (conforme o tipo).
                Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (26/11/2026) - Etapa 04f2c (P27): PENDENCIAS (JSON, as abertas,
                        automáticas e manuais), QTD_PENDENCIAS, PODE_PENDENCIA,
                        BLOQUEIA_BAIXA e MOTIVO_BLOQUEIO (FIN.fn_FIN_Pendencia_Bloqueia).

    v1.2 (27/11/2026) - Etapa 04g4: TEM_BAIXA e "travada" contam só a baixa
                        viva (fn_FIN_Parcela_Baixa_Viva); TEM_HISTORICO_BAIXA e
                        "fixa" (parcela que não sai) contam qualquer baixa;
                        excluir continua proibido com qualquer baixa.
    v1.3 (28/11/2026) - Etapa P28c: VENDA_ACCESS (texto do contrato de venda do Access de
                        onde veio o lançamento migrado; vazio nos outros).
    v1.4 (21/12/2026) - R1: PODE_CORRIGIR_PARCEIRO (administrador, lançamento
                        com baixa viva; FIN_Lancamento_Parceiro_Corrigir).
    v1.5 (21/12/2026) - Lançamento de ocorrência mensal (RECORRENTE) pode ser
                        alterado e cancelado na ficha, como o Gravar e o
                        Cancelar já aceitam desde a P02b (OK do Celso).
    v1.6 (23/12/2026) - R27c: QTD_SEM_REAJUSTE (parcelas de venda em aberto sem
                        os dados de reajuste; fn_FIN_Reajuste_Sem_Dados).
    v1.7 (23/12/2026) - B5a: boletoSite e boletoSiteNumero em PARCELAS (marca
                        "Boleto feito no site do Sicredi", COBR.Boleto_Site) e
                        PODE_BOLETO_SITE (INCLUIR em COBR_BOLETO).
    v1.8 (23/12/2026) - B5f (P14): boleto em PARCELAS (objeto da
                        COBR.fn_COBR_Parcela_Boleto), para quem pode ver boletos.
    v1.9 (24/12/2026) - P40a: VENDA_ACCESS da renegociação é a da venda de origem.
  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Obter @IdUsuario = 2, @IdLancamento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Obter]
    @IdUsuario     INT,
    @IdLancamento  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Tipo       CHAR(1);
    DECLARE @Item       VARCHAR(40);
    DECLARE @TemBaixa   BIT = 0;
    DECLARE @TemHistBaixa BIT = 0;
    DECLARE @NaLixeira  BIT = 0;
    DECLARE @MesFechado BIT = 0;
    DECLARE @Editavel   BIT = 0;
    DECLARE @VeBoleto   BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER');
    DECLARE @Hoje       DATE = CONVERT(DATE, SYSDATETIME());

    BEGIN TRY
        SELECT @Tipo = l.TIPO FROM FIN.Lancamento l WITH (NOLOCK) WHERE l.ID_LANCAMENTO = @IdLancamento;
        IF @Tipo IS NULL
            THROW 50001, N'Lançamento não encontrado.', 1;

        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver este lançamento.', 1;

        SET @EtapaAtual = 'Situação';
        IF EXISTS (SELECT 1 FROM FIN.Parcela p WITH (NOLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
            SET @TemBaixa = 1;
        IF EXISTS (SELECT 1 FROM FIN.Baixa b WITH (NOLOCK) INNER JOIN FIN.Parcela p WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
                   WHERE p.ID_LANCAMENTO = @IdLancamento)
            SET @TemHistBaixa = 1;
        SET @NaLixeira = SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', @IdLancamento);
        IF EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (NOLOCK)
                   INNER JOIN FIN.Mes_Fechado m  WITH (NOLOCK) ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
                   INNER JOIN CAD.Plano_Conta pc WITH (NOLOCK) ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
                   WHERE l.ID_LANCAMENTO = @IdLancamento)
            SET @MesFechado = 1;
        SELECT @Editavel = CASE WHEN l.SITUACAO = 'ATIVO' AND l.ORIGEM IN ('MANUAL', 'MIGRACAO', 'RECORRENTE') AND @NaLixeira = 0 AND @MesFechado = 0 THEN 1 ELSE 0 END
        FROM FIN.Lancamento l WITH (NOLOCK) WHERE l.ID_LANCAMENTO = @IdLancamento;

        SET @EtapaAtual = 'Consulta';
        SELECT l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA_NOME,
               l.ID_CENTRO_CUSTO, ISNULL(CONVERT(NVARCHAR(20), cc.CODIGO), N'') AS CENTRO_CODIGO, ISNULL(cc.DESCRICAO, N'') AS CENTRO_DESCRICAO,
               l.ID_PESSOA, ISNULL(pe.NOME, N'') AS PESSOA_NOME, ISNULL(pe.CPF_CNPJ, '') AS PESSOA_CPF_CNPJ,
               l.ID_PLANO_CONTA, ISNULL(CONVERT(NVARCHAR(12), v.CODIGO), N'') AS PLANO_CODIGO, ISNULL(v.DESCRICAO, N'') AS PLANO_DESCRICAO,
               ISNULL(CONVERT(VARCHAR(15), v.TIPO), '') AS PLANO_TIPO,
               l.ID_HISTORICO_PADRAO, ISNULL(h.DESCRICAO, N'') AS HISTORICO_PADRAO_DESCRICAO,
               l.DOCUMENTO, l.DT_EMISSAO, l.DT_COMPETENCIA, l.HISTORICO, l.OBSERVACAO, l.VALOR_TOTAL,
               l.ORIGEM, l.ID_ORIGEM, l.ID_LOTE, l.SITUACAO, l.PREVISAO, l.INTEGRACAO,
               l.DT_CANCELAMENTO, ISNULL(l.USUARIO_CANCELAMENTO, N'') AS USUARIO_CANCELAMENTO, l.MOTIVO_CANCELAMENTO,
               l.CODIGO_ACCESS, l.DT_CRIACAO, l.USUARIO_CRIACAO, l.DT_ALTERACAO, ISNULL(l.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO,
               @TemBaixa AS TEM_BAIXA, @NaLixeira AS NA_LIXEIRA, @MesFechado AS MES_FECHADO,
               CAST(CASE WHEN @Editavel = 1 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'ALTERAR') = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_ALTERAR,
               CAST(CASE WHEN @Editavel = 1 AND @TemBaixa = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'CANCELAR') = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_CANCELAR,
               CAST(CASE WHEN @Editavel = 1 AND @TemHistBaixa = 0 AND l.ORIGEM = 'MANUAL' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'EXCLUIR') = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_EXCLUIR,
               ISNULL((SELECT p.ID_PARCELA AS id, p.NUMERO AS numero, p.QTD_PARCELAS AS qtdParcelas, p.DT_VENCIMENTO AS vencimento,
                              p.VALOR AS valor, p.VALOR_BAIXADO AS valorBaixado, p.SALDO AS saldo, p.SITUACAO AS situacao,
                              p.ID_CONTA_PREVISTA AS idContaPrevista, ISNULL(c.DESCRICAO, N'') AS contaPrevista, p.ID_LOTE AS idLote,
                              (SELECT COUNT(*) FROM FIN.Baixa b WITH (NOLOCK) WHERE b.ID_PARCELA = p.ID_PARCELA) AS qtdBaixas,
                              CAST(CASE WHEN EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)) THEN 1 ELSE 0 END AS BIT) AS travada,
                              CAST(CASE WHEN EXISTS (SELECT 1 FROM FIN.Baixa b WITH (NOLOCK) WHERE b.ID_PARCELA = p.ID_PARCELA) THEN 1 ELSE 0 END AS BIT) AS fixa,
                              CAST(CASE WHEN st.ID_BOLETO_SITE IS NULL THEN 0 ELSE 1 END AS BIT) AS boletoSite, ISNULL(st.NOSSO_NUMERO, '') AS boletoSiteNumero,
                              JSON_QUERY(bo.BOLETO) AS boleto
                       FROM FIN.Parcela p WITH (NOLOCK)
                       LEFT JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = p.ID_CONTA_PREVISTA
                       LEFT JOIN COBR.Boleto_Site st WITH (NOLOCK) ON st.ID_PARCELA = p.ID_PARCELA AND st.ATIVO = 1
                       OUTER APPLY (SELECT f.BOLETO FROM COBR.fn_COBR_Parcela_Boleto(p.ID_PARCELA, @Hoje) f WHERE @VeBoleto = 1 AND l.TIPO = 'R') bo
                       WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO
                       ORDER BY p.NUMERO
                       FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]') AS PARCELAS,
               ISNULL((SELECT b.ID_BAIXA AS id, p.NUMERO AS parcela, b.DT_PAGAMENTO AS data, b.ID_CONTA AS idConta, c.DESCRICAO AS conta,
                              b.FORMA AS forma, b.VALOR_PRINCIPAL AS principal, b.JUROS AS juros, b.MULTA AS multa, b.CORRECAO AS correcao,
                              b.DESCONTO AS desconto, b.ABATIMENTO AS abatimento, b.TARIFA AS tarifa, b.RETENCAO AS retencao,
                              b.VALOR_LIQUIDO AS liquido, b.COMPENSADO AS compensado, b.DT_COMPENSACAO AS dataCompensacao,
                              b.ID_BAIXA_ESTORNADA AS idBaixaEstornada,
                              CAST(CASE WHEN EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA) THEN 1 ELSE 0 END AS BIT) AS estornada,
                              b.OBSERVACAO AS observacao, b.USUARIO_CRIACAO AS usuario
                       FROM FIN.Baixa b WITH (NOLOCK)
                       INNER JOIN FIN.Parcela p WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
                       INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = b.ID_CONTA
                       WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO
                       ORDER BY b.DT_PAGAMENTO, b.ID_BAIXA
                       FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]') AS BAIXAS,
               ISNULL((SELECT a.CODIGO_REGRA AS codigo, a.NIVEL AS nivel, a.MENSAGEM AS mensagem, a.MOTIVO AS motivo,
                              a.ID_REFERENCIA AS idReferencia, a.USUARIO_CRIACAO AS usuario, a.DT_CRIACAO AS data
                       FROM SIS.Aviso_Confirmado a WITH (NOLOCK)
                       WHERE a.TABELA = N'FIN.Lancamento' AND a.ID_REGISTRO = l.ID_LANCAMENTO
                       ORDER BY a.DT_CRIACAO DESC, a.ID_AVISO_CONFIRMADO DESC
                       FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]') AS AVISOS_CONFIRMADOS,
               ISNULL((SELECT pd.ID_LANCAMENTO_PENDENCIA AS id, pd.ORIGEM AS origem, pd.CODIGO AS codigo, pd.DESCRICAO AS descricao,
                              pd.ORIENTACAO AS orientacao, pd.BLOQUEIA_BAIXA AS bloqueiaBaixa, pd.ATRASADA AS atrasada,
                              pd.ID_PARCELA AS idParcela, pd.ID_USUARIO_RESPONSAVEL AS idResponsavel, pd.DT_PREVISAO AS previsao
                       FROM FIN.fn_FIN_Lancamento_Pendencias(l.ID_LANCAMENTO) pd
                       ORDER BY CASE pd.ORIGEM WHEN 'MANUAL' THEN 0 ELSE 1 END, pd.DT_PREVISAO, pd.CODIGO
                       FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]') AS PENDENCIAS,
               (SELECT COUNT(*) FROM FIN.fn_FIN_Lancamento_Pendencias(l.ID_LANCAMENTO) pc) AS QTD_PENDENCIAS,
               CAST(CASE WHEN @NaLixeira = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'PENDENCIA') = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_PENDENCIA,
               bq.BLOQUEIA AS BLOQUEIA_BAIXA, bq.MOTIVO AS MOTIVO_BLOQUEIO, @TemHistBaixa AS TEM_HISTORICO_BAIXA,
               ISNULL((SELECT N'venda de ' + CASE WHEN va.IMOVEL <> N'' THEN va.IMOVEL ELSE N'imóvel ' + ISNULL(CONVERT(NVARCHAR(20), va.COD_IMOVEL), N'?') END
                              + CASE WHEN va.OBRA <> N'' THEN N' · ' + va.OBRA ELSE N'' END
                              + CASE WHEN va.CLIENTE <> N'' THEN N' · ' + va.CLIENTE ELSE N'' END
                              + CASE WHEN va.DOCUMENTO <> N'' THEN N' · ' + va.DOCUMENTO ELSE N'' END
                              + N' (contrato ' + va.CONTRATO + N', vínculo ' + CONVERT(NVARCHAR(20), va.LINK_VENDA) + N')'
                       FROM FIN.Lancamento_Venda_Access va WITH (NOLOCK) WHERE va.ID_LANCAMENTO = CASE WHEN l.ORIGEM = 'ACORDO' THEN l.ID_ORIGEM ELSE l.ID_LANCAMENTO END), N'') AS VENDA_ACCESS,
               CAST(CASE WHEN @TemBaixa = 1 AND l.SITUACAO = 'ATIVO' AND l.ORIGEM IN ('MANUAL', 'MIGRACAO', 'RECORRENTE') AND @NaLixeira = 0 AND @MesFechado = 0
                              AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'CORRIGIR_PARCEIRO') = 1 AND SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) >= 1
                         THEN 1 ELSE 0 END AS BIT) AS PODE_CORRIGIR_PARCEIRO,
               (SELECT COUNT(*) FROM FIN.fn_FIN_Reajuste_Sem_Dados(l.ID_LANCAMENTO) sr) AS QTD_SEM_REAJUSTE,
               CAST(CASE WHEN l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND @NaLixeira = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_BOLETO_SITE
        FROM FIN.Lancamento l WITH (NOLOCK)
        INNER JOIN CAD.Empresa e            WITH (NOLOCK) ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.Centro_Custo cc      WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Pessoa pe            WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = l.ID_PLANO_CONTA
        LEFT  JOIN FIN.Historico_Padrao h   WITH (NOLOCK) ON h.ID_HISTORICO_PADRAO = l.ID_HISTORICO_PADRAO
        CROSS APPLY FIN.fn_FIN_Pendencia_Bloqueia(l.ID_LANCAMENTO, NULL) bq
        WHERE l.ID_LANCAMENTO = @IdLancamento;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o lançamento. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Parceiro_Corrigir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Parceiro_Corrigir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Corrige o parceiro de um lançamento que já tem pagamento ou
                recebimento, mantendo a baixa (R1, dúvida da Renata de
                21/12/2026: lançamento baixado no parceiro errado, sem estorno).
                Muda só o parceiro do lançamento e o nome dele no histórico dos
                movimentos da conta e dos lotes dessas baixas. Valor, datas,
                parcelas, baixas, saldo e conciliação não mudam.
                Recusa: sem baixa viva (muda na própria ficha), lixeira,
                cancelado, origem de outra rotina, mês fechado na competência ou
                no pagamento (conta contábil), parceiro inativo ou o mesmo, e as
                regras FIN_REGRA_DUPLIC_DOCUMENTO e FIN_REGRA_TIPO_PARCEIRO
                quando estão em BLOQUEIO. Voltar a um parceiro que o lançamento
                já teve (correção errada) nunca é barrado por essas duas regras:
                viram aviso.
                Permissão: ação CORRIGIR_PARCEIRO na tela do tipo (a pagar ou a
                receber) e perfil de administrador. Motivo obrigatório.
                @SomenteConferir = 1: só a prévia, com os avisos.
                Quem, quando, de/para e motivo ficam em SIS.Aviso_Confirmado (a
                ficha mostra) e na auditoria.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, PENDENTE (sempre 0) e
                AVISOS (JSON: codigo, nivel, mensagem).

  Changelog:
    v1.0 (21/12/2026) - Criação (R1).
    v1.1 (22/12/2026) - B1c (P16): recusa com boleto ativo em outra parcela.
    v1.2 (24/12/2026) - P09a: o crédito gerado no lançamento acompanha o novo
                        cliente; recusa se há crédito já usado (o que ele gerou
                        ou o que ele recebeu).
    v1.3 (24/12/2026) - P40a: recusa em lançamento com parcela renegociada.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = 2, @IdLancamento = 1, @IdPessoa = 1, @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Parceiro_Corrigir]
    @IdUsuario        INT,
    @IdLancamento     BIGINT,
    @IdPessoa         INT            = NULL,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Parceiro_Corrigir]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Tipo        CHAR(1);
    DECLARE @Situacao    VARCHAR(10);
    DECLARE @Origem      VARCHAR(15);
    DECLARE @Integracao  VARCHAR(12);
    DECLARE @Documento   NVARCHAR(40);
    DECLARE @IdEmpresa   INT;
    DECLARE @IdAntigo    INT;
    DECLARE @NomeAntigo  NVARCHAR(150) = N'';
    DECLARE @NomeNovo    NVARCHAR(150) = N'';
    DECLARE @Rotulo      NVARCHAR(20);
    DECLARE @Marca       NVARCHAR(20);
    DECLARE @Nivel       VARCHAR(12);
    DECLARE @MigradoAte  DATE;
    DECLARE @JaFoi       BIT = 0;   -- o lançamento já esteve neste parceiro
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Regra       TABLE (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL);

    BEGIN TRY
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);

        SELECT @Tipo = l.TIPO, @Situacao = l.SITUACAO, @Origem = l.ORIGEM, @Integracao = l.INTEGRACAO, @Documento = l.DOCUMENTO,
               @IdEmpresa = l.ID_EMPRESA, @IdAntigo = l.ID_PESSOA, @NomeAntigo = ISNULL(ISNULL(NULLIF(p.NOME_FANTASIA, N''), p.NOME), N'(sem parceiro)')
        FROM FIN.Lancamento l
        LEFT JOIN CAD.Pessoa p ON p.ID_PESSOA = l.ID_PESSOA
        WHERE l.ID_LANCAMENTO = @IdLancamento;

        SET @Rotulo = CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END;
        SET @Marca  = CASE @Tipo WHEN 'P' THEN N'Pagamento - ' ELSE N'Recebimento - ' END;

        IF @Tipo IS NULL
            SET @Recusa = N'Lançamento não encontrado.';
        IF @Recusa = N'' AND (SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'CORRIGIR_PARCEIRO') = 0
                              OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1)
            SET @Recusa = N'Só os administradores podem corrigir o parceiro de um lançamento com pagamento ou recebimento.';
        IF @Recusa = N'' AND SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', @IdLancamento) = 1
            SET @Recusa = N'O lançamento está na lixeira.';
        IF @Recusa = N'' AND @Situacao = 'CANCELADO'
            SET @Recusa = N'O lançamento está cancelado.';
        IF @Recusa = N'' AND @Origem NOT IN ('MANUAL', 'MIGRACAO', 'RECORRENTE')
            SET @Recusa = N'Este lançamento foi gerado por outra rotina (' + CONVERT(NVARCHAR(15), @Origem) + N'): corrija pela tela de origem.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento
                                           AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
            SET @Recusa = N'O lançamento não tem pagamento ou recebimento: troque o parceiro na própria ficha e grave.';

        IF @Recusa = N''
            SELECT TOP 1 @Recusa = b.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos(@IdLancamento) b ORDER BY b.ID_BOLETO;   -- P16

        -- P09: crédito usado entre lançamentos do mesmo cliente
        IF @Recusa = N''
            SELECT TOP 1 @Recusa = N'O crédito nº ' + CONVERT(NVARCHAR(10), c.ID_CREDITO) + N' do cliente já foi usado e envolve este lançamento: estorne antes o uso do crédito.'
            FROM FIN.Credito_Uso u
            INNER JOIN FIN.Credito c     ON c.ID_CREDITO = u.ID_CREDITO
            INNER JOIN FIN.Lancamento lc ON lc.ID_LANCAMENTO = c.ID_LANCAMENTO
            INNER JOIN FIN.Parcela pu    ON pu.ID_PARCELA = u.ID_PARCELA
            WHERE u.SITUACAO = 'ATIVO' AND (pu.ID_LANCAMENTO = @IdLancamento OR (lc.ORIGEM = 'CREDITO' AND lc.ID_ORIGEM = @IdLancamento))
            ORDER BY c.ID_CREDITO;

        -- P40: as parcelas novas da renegociação são do mesmo cliente
        IF @Recusa = N''
            SELECT TOP 1 @Recusa = N'Este lançamento tem parcela na renegociação nº ' + CONVERT(NVARCHAR(10), n.ID_RENEGOCIACAO) + N': desfaça a renegociação antes de corrigir o parceiro.'
            FROM FIN.Renegociacao n
            INNER JOIN FIN.Renegociacao_Origem o ON o.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO
            INNER JOIN FIN.Parcela po            ON po.ID_PARCELA = o.ID_PARCELA
            WHERE n.SITUACAO = 'ATIVA' AND po.ID_LANCAMENTO = @IdLancamento
            ORDER BY n.ID_RENEGOCIACAO;

        IF @Recusa = N'' AND @IdPessoa IS NULL
            SET @Recusa = N'Escolha o parceiro certo (' + LOWER(@Rotulo) + N').';
        IF @Recusa = N''
        BEGIN
            SELECT @NomeNovo = ISNULL(NULLIF(p.NOME_FANTASIA, N''), p.NOME)
            FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND p.ATIVO = 1 AND p.DT_EXCLUSAO IS NULL;
            IF ISNULL(@NomeNovo, N'') = N''
                SET @Recusa = N'O parceiro escolhido não existe, está desativado ou na lixeira.';
            ELSE IF @IdPessoa = ISNULL(@IdAntigo, 0)
                SET @Recusa = N'O parceiro escolhido já é o do lançamento.';
        END;

        -- mês fechado (conta contábil): competência ou qualquer pagamento
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Lancamento l
                                     INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
                                     INNER JOIN FIN.Mes_Fechado f  ON f.ID_EMPRESA = l.ID_EMPRESA AND f.FECHADO = 1
                                     WHERE l.ID_LANCAMENTO = @IdLancamento
                                       AND (f.MES = l.DT_COMPETENCIA
                                            OR EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                                                       WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND f.MES = DATEFROMPARTS(YEAR(b.DT_PAGAMENTO), MONTH(b.DT_PAGAMENTO), 1))))
            SET @Recusa = N'O mês do lançamento ou do pagamento está fechado (conta contábil): reabra o mês antes de corrigir.';

        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo da correção (pelo menos 5 letras).';

        ---------------------------------------------------------------------
        -- Avisos
        ---------------------------------------------------------------------
        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Avisos';
            IF EXISTS (SELECT 1 FROM SIS.Aviso_Confirmado a WHERE a.TABELA = N'FIN.Lancamento' AND a.ID_REGISTRO = @IdLancamento
                         AND a.CODIGO_REGRA = 'CORRIGIR_PARCEIRO' AND a.ID_REFERENCIA = @IdPessoa)
                SET @JaFoi = 1;

            SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO');
            IF @Nivel <> 'NAO' AND @Documento LIKE N'%[0-9]%'
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                SELECT TOP 1 'DUPLIC_DOCUMENTO', @Nivel,
                       N'O documento ' + l.DOCUMENTO + N' já foi lançado para ' + @NomeNovo + N' (nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO)
                       + N', emissão ' + CONVERT(NVARCHAR(10), l.DT_EMISSAO, 103) + N', ' + SIS.fn_SIS_Formatar_Moeda(l.VALOR_TOTAL) + N').'
                FROM FIN.Lancamento l
                WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
                  AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> @IdLancamento
                ORDER BY l.DT_EMISSAO DESC, l.ID_LANCAMENTO DESC;

            SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_PARCEIRO');
            IF @Nivel <> 'NAO'
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                SELECT 'TIPO_PARCEIRO', @Nivel, @NomeNovo + N' não está marcado como ' + @Rotulo + N' no cadastro de parceiros.'
                FROM CAD.Pessoa p
                WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0));

            -- livro caixa já entregue: a rotina diária acusa a mudança
            IF @Integracao <> 'NENHUMA'
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                SELECT TOP 1 'LIVRO_ENTREGUE', 'AVISO',
                       N'O livro caixa de ' + CONVERT(NVARCHAR(10), g.DT_DE, 103) + N' a ' + CONVERT(NVARCHAR(10), g.DT_ATE, 103)
                       + N' já foi entregue à contabilidade com o parceiro antigo: ele vai aparecer como desatualizado.'
                FROM FIN.Livro_Entrega g
                WHERE g.SITUACAO = 'ENTREGUE'
                  AND EXISTS (SELECT 1 FROM FIN.Baixa b
                              INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                              INNER JOIN BANCO.Conta c ON c.ID_CONTA = b.ID_CONTA
                              WHERE p.ID_LANCAMENTO = @IdLancamento AND b.DT_PAGAMENTO BETWEEN g.DT_DE AND g.DT_ATE
                                AND (g.ID_EMPRESA IS NULL OR g.ID_EMPRESA IN (@IdEmpresa, c.ID_EMPRESA)))
                ORDER BY g.DT_ATE DESC, g.ID_LIVRO_ENTREGA DESC;

            -- até *_MIGRADO_ATE livro, custo e notas saem das linhas copiadas do Access
            SELECT @MigradoAte = MAX(TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(p.VALOR)), N''), 23))
            FROM SIS.Parametro p
            WHERE p.CHAVE IN ('FIN_LIVRO_MIGRADO_ATE', 'FIN_CUSTO_MIGRADO_ATE', 'FIN_NF_MIGRADO_ATE');
            IF EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                       WHERE p.ID_LANCAMENTO = @IdLancamento AND b.DT_PAGAMENTO <= @MigradoAte)
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('PERIODO_ACCESS', 'AVISO', N'Há pagamento até ' + CONVERT(NVARCHAR(10), @MigradoAte, 103)
                        + N': nesse período o livro caixa, o custo e as notas fiscais vêm do Access e continuam com o parceiro antigo.');

            IF @Origem = 'RECORRENTE'
                INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('OCORRENCIA', 'AVISO', N'Este lançamento veio de uma ocorrência mensal: se o parceiro também estiver errado nela, corrija em Ocorrências mensais, senão o próximo mês sai errado de novo.');

            IF @JaFoi = 1
                UPDATE @Regra SET NIVEL = 'AVISO' WHERE NIVEL = 'BLOQUEIO';

            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem
                                  FROM @Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM FOR JSON PATH), N'[]');
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        IF @Recusa = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;

            UPDATE l
               SET l.ID_PESSOA = @IdPessoa, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND ISNULL(l.ID_PESSOA, 0) = ISNULL(@IdAntigo, 0);

            IF @@ROWCOUNT <> 1
                SET @Recusa = N'O lançamento foi alterado por outra pessoa. Abra a ficha de novo.';
            ELSE
            BEGIN
                -- P09: o crédito gerado aqui é do mesmo cliente
                UPDATE lc
                   SET lc.ID_PESSOA = @IdPessoa, lc.DT_ALTERACAO = SYSDATETIME(), lc.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento lc
                WHERE lc.ORIGEM = 'CREDITO' AND lc.ID_ORIGEM = @IdLancamento AND lc.SITUACAO = 'ATIVO';

                -- "Pagamento - NOME - parc. 1/2": troca só o nome (também em "Estorno: " e "Tarifa - ")
                UPDATE m
                   SET m.HISTORICO = LEFT(STUFF(m.HISTORICO, i.INICIO, f.FIM - i.INICIO, @NomeNovo), 200),
                       m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
                FROM BANCO.Movimento m
                CROSS APPLY (SELECT NULLIF(CHARINDEX(@Marca, m.HISTORICO), 0) + DATALENGTH(@Marca) / 2 AS INICIO) i
                CROSS APPLY (SELECT NULLIF(CHARINDEX(N' - parc. ', m.HISTORICO, i.INICIO), 0) AS FIM) f
                WHERE f.FIM >= i.INICIO
                  AND EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                              WHERE p.ID_LANCAMENTO = @IdLancamento
                                AND (b.ID_MOVIMENTO = m.ID_MOVIMENTO OR (m.TIPO = 'TARIFA' AND m.ID_LOTE = b.ID_LOTE)));

                UPDATE t
                   SET t.DESCRICAO = STUFF(t.DESCRICAO, i.INICIO, f.FIM - i.INICIO, @NomeNovo),
                       t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
                FROM SIS.Lote t
                CROSS APPLY (SELECT NULLIF(CHARINDEX(@Marca, t.DESCRICAO), 0) + DATALENGTH(@Marca) / 2 AS INICIO) i
                CROSS APPLY (SELECT NULLIF(CHARINDEX(N' - parc. ', t.DESCRICAO, i.INICIO), 0) AS FIM) f
                WHERE f.FIM >= i.INICIO AND t.ORIGEM = 'BAIXA'
                  AND EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                              WHERE p.ID_LANCAMENTO = @IdLancamento AND b.ID_LOTE = t.ID_LOTE);

                INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
                VALUES (N'FIN.Lancamento', @IdLancamento, 'CORRIGIR_PARCEIRO', 'MOTIVO',
                        LEFT(N'Parceiro corrigido: de ' + @NomeAntigo + N' para ' + @NomeNovo + N'.', 400), @Motivo, @IdAntigo, @IdUsuario, @Usuario);
            END;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Recusa = N'Não foi possível corrigir o parceiro. Nada foi gravado; o erro foi registrado para análise.';
    END CATCH;

    SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
           CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                     WHEN @SomenteConferir = 1 THEN N'Pode corrigir.'
                     ELSE LEFT(N'Parceiro corrigido para ' + @NomeNovo + N'. O pagamento ou recebimento continua como estava.', 400) END AS NVARCHAR(400)) AS MENSAGEM,
           @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Renegociacao_Parcela_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Renegociacao_Parcela_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Parcelas em aberto que podem ser renegociadas junto com uma
                (P40, regra 1): as da mesma compra, isto é, mesmo cliente,
                empresa, centro de custo, conta do plano, integração, índice e
                data-base. MOTIVO vazio = pode. ESCOLHIDA = a própria.
                Permissão: RENEGOCIAR em FIN_RECEBER. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Renegociacao_Parcela_Listar @IdUsuario = 2, @IdParcela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Renegociacao_Parcela_Listar]
    @IdUsuario  INT,
    @IdParcela  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Renegociacao_Parcela_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'RENEGOCIAR') = 0
            THROW 50001, N'Você não tem permissão para renegociar contas a receber.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT p.ID_PARCELA, p.ID_LANCAMENTO, ISNULL(r.NUMERO_PARCELA, p.NUMERO) AS NUMERO, ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS) AS QTD_PARCELAS, p.DT_VENCIMENTO, p.VALOR, p.SALDO,
               ISNULL(r.TIPO_PARCELA, N'') AS TIPO_PARCELA, CAST(l.HISTORICO AS NVARCHAR(200)) AS HISTORICO, CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)) AS CLIENTE,
               CAST(CASE WHEN p.ID_PARCELA = @IdParcela THEN 1 ELSE 0 END AS BIT) AS ESCOLHIDA,
               CAST(CASE WHEN p.DT_VENCIMENTO < CONVERT(DATE, SYSDATETIME()) THEN 1 ELSE 0 END AS BIT) AS VENCIDA,
               CAST(ISNULL((SELECT TOP 1 N'tem o boleto ' + b.NOSSO_NUMERO_TEXTO + N' valendo: cancele antes' FROM COBR.Boleto b WITH (NOLOCK)
                            WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY b.ID_BOLETO DESC), N'') AS NVARCHAR(200)) AS MOTIVO
        FROM FIN.Parcela p0 WITH (NOLOCK)
        INNER JOIN FIN.Lancamento l0 WITH (NOLOCK)      ON l0.ID_LANCAMENTO = p0.ID_LANCAMENTO
        LEFT  JOIN FIN.Parcela_Reajuste r0 WITH (NOLOCK) ON r0.ID_PARCELA = p0.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)       ON l.ID_PESSOA = l0.ID_PESSOA AND l.ID_EMPRESA = l0.ID_EMPRESA AND l.INTEGRACAO = l0.INTEGRACAO
                                                       AND ISNULL(l.ID_CENTRO_CUSTO, 0) = ISNULL(l0.ID_CENTRO_CUSTO, 0) AND ISNULL(l.ID_PLANO_CONTA, 0) = ISNULL(l0.ID_PLANO_CONTA, 0)
        INNER JOIN FIN.Parcela p WITH (NOLOCK)          ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
        LEFT  JOIN FIN.Parcela_Reajuste r WITH (NOLOCK) ON r.ID_PARCELA = p.ID_PARCELA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)          ON pe.ID_PESSOA = l.ID_PESSOA
        WHERE p0.ID_PARCELA = @IdParcela
          AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0 AND l.INTEGRACAO <> 'SO_CONTABIL'
          AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO > 0
          AND ISNULL(CAST(r.SOFRE_REAJUSTE AS INT), -1) = ISNULL(CAST(r0.SOFRE_REAJUSTE AS INT), -1) AND ISNULL(r.ID_INDICE, 0) = ISNULL(r0.ID_INDICE, 0)
          AND ISNULL(r.MES_BASE, '19000101') = ISNULL(r0.MES_BASE, '19000101') AND ISNULL(r.NUMERO_INDICE_BASE, 0) = ISNULL(r0.NUMERO_INDICE_BASE, 0)
        ORDER BY p.DT_VENCIMENTO, p.ID_LANCAMENTO, p.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar as parcelas do cliente. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Renegociacao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Renegociacao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Renegociações (P40), da mais nova para a mais antiga: de um
                lançamento (antigo ou novo), de um cliente, uma só, ou todas as
                ativas (sem filtro). ORIGENS e PARCELAS em JSON, com o que o
                demonstrativo em PDF precisa. PAPEL: ORIGEM (o lançamento
                pedido tinha a parcela antiga) ou NOVA (tem as novas).
                PODE_DESFAZER e MOTIVO_NAO: regra 7.
                Permissão: VER em FIN_RECEBER. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Renegociacao_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Renegociacao_Listar]
    @IdUsuario        INT,
    @IdLancamento     BIGINT = NULL,
    @IdPessoa         INT    = NULL,
    @IdRenegociacao   INT    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Renegociacao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Pode BIT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as contas a receber.', 1;
        SET @Pode = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'RENEGOCIAR');

        SET @EtapaAtual = 'Consulta';
        SELECT n.ID_RENEGOCIACAO, n.ID_LANCAMENTO, n.DT_RENEGOCIACAO, n.DT_CALCULO, n.VALOR_SALDO, n.ENCARGOS_ANTERIORES,
               CAST(n.VALOR_SALDO - n.ENCARGOS_ANTERIORES AS DECIMAL(18,2)) AS PRINCIPAL, n.MULTA, n.JUROS, n.VALOR_TOTAL, n.QTD_PARCELAS, n.MOTIVO,
               n.SITUACAO, n.DT_DESFEITA, ISNULL(n.USUARIO_DESFEITA, N'') AS USUARIO_DESFEITA, n.MOTIVO_DESFEITA, n.DT_CRIACAO, n.USUARIO_CRIACAO,
               l.ID_PESSOA, CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)) AS CLIENTE, CAST(ISNULL(pe.CPF_CNPJ, '') AS VARCHAR(14)) AS CPF_CNPJ,
               l.ID_EMPRESA, CAST(e.RAZAO_SOCIAL AS NVARCHAR(150)) AS EMPRESA, CAST(ISNULL(e.CNPJ, '') AS VARCHAR(14)) AS EMPRESA_CNPJ, CAST(ISNULL(e.CIDADE, N'') AS NVARCHAR(100)) AS CIDADE,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(150)) AS CENTRO, CAST(l.HISTORICO AS NVARCHAR(200)) AS HISTORICO,
               CAST(ISNULL(ix.CODIGO, '') AS VARCHAR(20)) AS INDICE,
               CAST(CASE WHEN @IdLancamento IS NULL THEN '' WHEN n.ID_LANCAMENTO = @IdLancamento THEN 'NOVA' ELSE 'ORIGEM' END AS VARCHAR(10)) AS PAPEL,
               CAST(CASE WHEN n.SITUACAO = 'ATIVA' AND @Pode = 1 AND t.MOTIVO = N'' THEN 1 ELSE 0 END AS BIT) AS PODE_DESFAZER,
               CAST(CASE WHEN n.SITUACAO = 'ATIVA' THEN t.MOTIVO ELSE N'' END AS NVARCHAR(400)) AS MOTIVO_NAO,
               ISNULL((SELECT o.ID_PARCELA AS idParcela, p.ID_LANCAMENTO AS idLancamento, ISNULL(r.NUMERO_PARCELA, p.NUMERO) AS numero, ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS) AS qtd,
                              ISNULL(r.TIPO_PARCELA, N'') AS tipo, p.DT_VENCIMENTO AS vencimento, o.SALDO AS saldo, o.MULTA_CALCULADA AS multa, o.JUROS_CALCULADOS AS juros,
                              o.DIAS_ATRASO AS dias, CAST(lo.HISTORICO AS NVARCHAR(200)) AS historico
                       FROM FIN.Renegociacao_Origem o WITH (NOLOCK)
                       INNER JOIN FIN.Parcela p WITH (NOLOCK)          ON p.ID_PARCELA = o.ID_PARCELA
                       INNER JOIN FIN.Lancamento lo WITH (NOLOCK)      ON lo.ID_LANCAMENTO = p.ID_LANCAMENTO
                       LEFT  JOIN FIN.Parcela_Reajuste r WITH (NOLOCK) ON r.ID_PARCELA = p.ID_PARCELA
                       WHERE o.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO ORDER BY p.DT_VENCIMENTO, o.ID_PARCELA FOR JSON PATH), N'[]') AS ORIGENS,
               ISNULL((SELECT np.ID_PARCELA AS idParcela, p.NUMERO AS numero, p.QTD_PARCELAS AS qtd, p.DT_VENCIMENTO AS vencimento, np.PRINCIPAL AS principal, np.ENCARGOS AS encargos,
                              CAST(np.PRINCIPAL + np.ENCARGOS AS DECIMAL(18,2)) AS valorInicial, p.VALOR AS valor, p.SALDO AS saldo, p.SITUACAO AS situacao, CAST(ISNULL(r.SOFRE_REAJUSTE, 0) AS BIT) AS reajusta
                       FROM FIN.Renegociacao_Parcela np WITH (NOLOCK)
                       INNER JOIN FIN.Parcela p WITH (NOLOCK)          ON p.ID_PARCELA = np.ID_PARCELA
                       LEFT  JOIN FIN.Parcela_Reajuste r WITH (NOLOCK) ON r.ID_PARCELA = p.ID_PARCELA
                       WHERE np.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO ORDER BY p.NUMERO FOR JSON PATH), N'[]') AS PARCELAS
        FROM FIN.Renegociacao n WITH (NOLOCK)
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)    ON l.ID_LANCAMENTO = n.ID_LANCAMENTO
        INNER JOIN CAD.Empresa e WITH (NOLOCK)       ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)       ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        OUTER APPLY (SELECT TOP 1 i.CODIGO FROM FIN.Renegociacao_Parcela x WITH (NOLOCK) INNER JOIN FIN.Parcela_Reajuste rx WITH (NOLOCK) ON rx.ID_PARCELA = x.ID_PARCELA AND rx.SOFRE_REAJUSTE = 1
                     INNER JOIN CAD.Indice i WITH (NOLOCK) ON i.ID_INDICE = rx.ID_INDICE WHERE x.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO ORDER BY x.ID_PARCELA) ix
        CROSS APPLY (SELECT CASE
                WHEN EXISTS (SELECT 1 FROM FIN.Renegociacao_Parcela x WITH (NOLOCK) INNER JOIN FIN.Renegociacao_Origem ox WITH (NOLOCK) ON ox.ID_PARCELA = x.ID_PARCELA
                             INNER JOIN FIN.Renegociacao nx WITH (NOLOCK) ON nx.ID_RENEGOCIACAO = ox.ID_RENEGOCIACAO AND nx.SITUACAO = 'ATIVA' WHERE x.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO)
                     THEN N'Uma das parcelas novas já foi renegociada de novo: desfaça antes a renegociação mais nova.'
                WHEN EXISTS (SELECT 1 FROM FIN.Renegociacao_Parcela x WITH (NOLOCK) WHERE x.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(x.ID_PARCELA)))
                     THEN N'Uma das parcelas novas já tem recebimento: estorne antes.'
                WHEN EXISTS (SELECT 1 FROM COBR.fn_COBR_Lancamento_Boletos(n.ID_LANCAMENTO)) THEN N'Uma das parcelas novas tem boleto valendo: cancele o boleto antes.'
                ELSE N'' END AS MOTIVO) t
        WHERE (@IdRenegociacao IS NULL OR n.ID_RENEGOCIACAO = @IdRenegociacao)
          AND (@IdPessoa IS NULL OR l.ID_PESSOA = @IdPessoa)
          AND (@IdLancamento IS NULL OR n.ID_LANCAMENTO = @IdLancamento
               OR EXISTS (SELECT 1 FROM FIN.Renegociacao_Origem o WITH (NOLOCK) INNER JOIN FIN.Parcela p WITH (NOLOCK) ON p.ID_PARCELA = o.ID_PARCELA
                          WHERE o.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO AND p.ID_LANCAMENTO = @IdLancamento))
          AND (@IdRenegociacao IS NOT NULL OR @IdLancamento IS NOT NULL OR n.SITUACAO = 'ATIVA')
        ORDER BY n.ID_RENEGOCIACAO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar as renegociações. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Renegociacao_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Renegociacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Renegocia parcelas a receber, com juros (P40, oito regras
                aprovadas pelo Celso em 24/12/2026). Tudo ou nada: encerra as
                parcelas antigas com uma baixa só de abatimento, sem dinheiro
                (FIN_Baixa_Gravar), e cria um lançamento ACORDO com as novas.
                @Parcelas: JSON [1,2,3], ids das antigas (mesma compra: mesmo
                cliente, empresa, centro, conta, integração, índice e
                data-base). Vale o saldo.
                @DtCalculo: até quando contam multa e juros (vazio = hoje).
                @Multa, @Juros: vazios = os calculados (fn_FIN_Baixa_Sugerir,
                parcela a parcela); diferentes pedem @Motivo (PEDE_MOTIVO).
                @QtdParcelas e @PrimeiroVencimento: as novas, todo mês no mesmo
                dia; @Vencimentos (JSON ["aaaa-mm-dd",...], um por parcela)
                troca as datas.
                Cada nova = PRINCIPAL (continua no reajuste, com a parte dela do
                valor do contrato e a mesma data-base) + ENCARGOS (fixos). O que
                não divide certo fica na última. Encargos de uma renegociação
                anterior, ainda não pagos, continuam encargos.
                Data da renegociação = hoje.
                Avisos a confirmar: BOLETO_SITE, VENC_PASSADO e os da baixa.
                @TotalPrevia: total que a pessoa viu; diferente = recusa.
                @SomenteConferir = 1 (padrão): só a prévia.
                Chama a baixa por INSERT ... EXEC: outra procedure ou teste usa
                @SemResultado = 1 e as saídas.
                Permissão: RENEGOCIAR em FIN_RECEBER.
                Devolve uma linha por parcela nova com as colunas gerais, ou uma
                só com NUMERO nulo quando não há prévia.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Renegociacao_Gravar]
    @IdUsuario           INT,
    @Parcelas            NVARCHAR(MAX),
    @DtCalculo           DATE            = NULL,
    @QtdParcelas         INT             = 1,
    @PrimeiroVencimento  DATE            = NULL,
    @Vencimentos         NVARCHAR(MAX)   = NULL,
    @Multa               DECIMAL(18,2)   = NULL,
    @Juros               DECIMAL(18,2)   = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @TotalPrevia         DECIMAL(18,2)   = NULL,
    @SomenteConferir     BIT             = 1,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdSaida             INT             = NULL OUTPUT,
    @IdLancamentoSaida   BIGINT          = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @AvisosSaida         NVARCHAR(MAX)   = NULL OUTPUT,
    @PreviaSaida         NVARCHAR(MAX)   = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Renegociacao_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Sucesso BIT = 0, @Mensagem NVARCHAR(400) = N'', @Pendente BIT = 0, @Avisos NVARCHAR(MAX) = N'[]', @PedeMotivo BIT = 0;
    DECLARE @TranEntrada  INT  = @@TRANCOUNT, @Hoje DATE = CONVERT(DATE, SYSDATETIME()), @Max INT, @Trava BIGINT;
    DECLARE @Saldo DECIMAL(18,2), @EncAnt DECIMAL(18,2), @Principal DECIMAL(18,2), @MultaCalc DECIMAL(18,2), @JurosCalc DECIMAL(18,2), @Encargos DECIMAL(18,2), @Total DECIMAL(18,2), @Base DECIMAL(18,2);
    DECLARE @Primeira BIGINT, @IdEmpresa INT, @IdConta INT, @TemDados BIT, @Tipo NVARCHAR(30), @Itens NVARCHAR(MAX), @Obs NVARCHAR(400), @Confirmados NVARCHAR(1200), @Texto NVARCHAR(400);
    DECLARE @IdLote BIGINT, @IdLoteBaixa BIGINT, @Id INT, @IdLancamento BIGINT, @Desc NVARCHAR(400), @Nulo BIGINT;
    -- avisos da baixa que não se aplicam: não passa dinheiro, e os encargos vão para as parcelas novas
    DECLARE @Fora TABLE (CODIGO VARCHAR(40));
    -- a prévia volta com ROLLBACK, que esvazia a #temp: o resultado sai da variável
    DECLARE @Novas TABLE (NUMERO INT NOT NULL PRIMARY KEY, DT_VENCIMENTO DATE, PRINCIPAL DECIMAL(18,2), ENCARGOS DECIMAL(18,2));
    DECLARE @Dias INT;
    INSERT INTO @Fora VALUES ('CONTA_OUTRA_EMPRESA'), ('BAIXA_ANTES_SALDO'), ('ENCARGO_AJUSTADO'), ('BAIXA_REPETIDA'), ('PAGTO_ANTES_EMISSAO');

    DROP TABLE IF EXISTS #O;
    DROP TABLE IF EXISTS #N;
    DROP TABLE IF EXISTS #RnBaixa;
    CREATE TABLE #O (ID_PARCELA BIGINT NOT NULL, ID_LANCAMENTO BIGINT NULL, TIPO CHAR(1) NULL, SITUACAO VARCHAR(10) NULL, VIVO BIT NULL, PREVISAO BIT NULL, INTEGRACAO VARCHAR(12) NULL, ID_PESSOA INT NULL, ID_EMPRESA INT NULL,
                     ID_CENTRO INT NULL, ID_PLANO INT NULL, NUMERO SMALLINT NULL, QTD SMALLINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL, SALDO DECIMAL(18,2) NULL,
                     ENC_TOTAL DECIMAL(18,2) NULL, ENC_ABERTO DECIMAL(18,2) NULL, MULTA DECIMAL(18,2) NULL, JUROS DECIMAL(18,2) NULL, DIAS INT NULL,
                     TEM_DADOS BIT NULL, SOFRE BIT NULL, ID_INDICE INT NULL, MES_BASE DATE NULL, NUMERO_BASE DECIMAL(18,6) NULL, VALOR_BASE DECIMAL(18,2) NULL, TIPO_PARCELA NVARCHAR(30) NULL,
                     ULTIMO_MES DATE NULL, ULTIMO_FATOR DECIMAL(18,8) NULL, DT_ULTIMO DATETIME2(0) NULL, BOLETO NVARCHAR(40) NULL, SITE BIT NULL);
    CREATE TABLE #N (NUMERO INT NOT NULL PRIMARY KEY, DT_VENCIMENTO DATE NULL, PRINCIPAL DECIMAL(18,2) NULL, ENCARGOS DECIMAL(18,2) NULL, VALOR_BASE DECIMAL(18,2) NULL);
    CREATE TABLE #RnBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @DtCalculo       = ISNULL(@DtCalculo, @Hoje);
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Max             = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_RENEGOCIACAO_MAX_PARCELAS'), 60);
        IF @Max NOT BETWEEN 1 AND 360 SET @Max = 60;

        SET @Mensagem = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'RENEGOCIAR') = 0 THEN N'Você não tem permissão para renegociar contas a receber.'
            WHEN SIS.fn_SIS_Parametro_SN('FIN_RENEGOCIACAO') = 0 THEN N'A renegociação está desligada (parâmetro FIN_RENEGOCIACAO).'
            WHEN ISJSON(ISNULL(@Parcelas, N'')) = 0 THEN N'Marque pelo menos uma parcela para renegociar.'
            ELSE N'' END;
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RnGravar;

        ---------------------------------------------------------------------
        -- 1) Parcelas antigas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Parcelas';
        INSERT INTO #O (ID_PARCELA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Parcelas) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) INNER JOIN #O o ON o.ID_PARCELA = p.ID_PARCELA;

        UPDATE o
           SET o.ID_LANCAMENTO = l.ID_LANCAMENTO, o.TIPO = l.TIPO, o.SITUACAO = p.SITUACAO, o.VIVO = CASE WHEN l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL THEN 1 ELSE 0 END,
               o.PREVISAO = l.PREVISAO, o.INTEGRACAO = l.INTEGRACAO, o.ID_PESSOA = l.ID_PESSOA, o.ID_EMPRESA = l.ID_EMPRESA, o.ID_CENTRO = l.ID_CENTRO_CUSTO, o.ID_PLANO = l.ID_PLANO_CONTA,
               o.NUMERO = p.NUMERO, o.QTD = p.QTD_PARCELAS, o.DT_VENCIMENTO = p.DT_VENCIMENTO, o.VALOR = p.VALOR, o.SALDO = p.SALDO,
               o.ENC_TOTAL = ISNULL(np.ENCARGOS, 0), o.ENC_ABERTO = CASE WHEN ISNULL(np.ENCARGOS, 0) > p.VALOR_BAIXADO THEN np.ENCARGOS - p.VALOR_BAIXADO ELSE 0 END,
               o.MULTA = s.MULTA, o.JUROS = s.JUROS, o.DIAS = s.DIAS_ATRASO,
               o.TEM_DADOS = CASE WHEN r.ID_PARCELA IS NULL THEN 0 ELSE 1 END, o.SOFRE = r.SOFRE_REAJUSTE, o.ID_INDICE = r.ID_INDICE, o.MES_BASE = r.MES_BASE, o.NUMERO_BASE = r.NUMERO_INDICE_BASE,
               o.VALOR_BASE = r.VALOR_BASE, o.TIPO_PARCELA = r.TIPO_PARCELA, o.ULTIMO_MES = r.ULTIMO_MES_INDICE, o.ULTIMO_FATOR = r.ULTIMO_FATOR, o.DT_ULTIMO = r.DT_ULTIMO_REAJUSTE,
               o.BOLETO = (SELECT TOP 1 b.NOSSO_NUMERO_TEXTO FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY b.ID_BOLETO DESC),
               o.SITE = CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto_Site bs WHERE bs.ID_PARCELA = p.ID_PARCELA AND bs.ATIVO = 1) THEN 1 ELSE 0 END
        FROM #O o
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = o.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        CROSS APPLY FIN.fn_FIN_Baixa_Sugerir(p.ID_PARCELA, @DtCalculo, NULL) s
        LEFT  JOIN FIN.Parcela_Reajuste r      ON r.ID_PARCELA = p.ID_PARCELA
        LEFT  JOIN FIN.Renegociacao_Parcela np ON np.ID_PARCELA = p.ID_PARCELA;

        SELECT TOP 1 @Primeira = o.ID_PARCELA, @IdEmpresa = o.ID_EMPRESA, @TemDados = o.TEM_DADOS FROM #O o ORDER BY o.DT_VENCIMENTO, o.ID_PARCELA;
        SELECT @Saldo = SUM(o.SALDO), @EncAnt = SUM(o.ENC_ABERTO), @MultaCalc = SUM(o.MULTA), @JurosCalc = SUM(o.JUROS),
               @Tipo = CASE WHEN COUNT(DISTINCT o.TIPO_PARCELA) > 1 THEN N'Renegociada' ELSE ISNULL(MAX(o.TIPO_PARCELA), N'') END
        FROM #O o;

        SET @Mensagem = CASE
            WHEN NOT EXISTS (SELECT 1 FROM #O) THEN N'Marque pelo menos uma parcela para renegociar.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE ID_LANCAMENTO IS NULL) THEN N'Parcela não encontrada. Abra a ficha de novo.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE TIPO <> 'R') THEN N'Só contas a receber podem ser renegociadas.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE VIVO = 0 OR SITUACAO NOT IN ('ABERTA', 'PARCIAL') OR SALDO <= 0) THEN N'Só parcela em aberto pode ser renegociada. Abra a ficha de novo.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE PREVISAO = 1) THEN N'O lançamento é só uma previsão: tire a marca de previsão antes de renegociar.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE INTEGRACAO = 'SO_CONTABIL') THEN N'Lançamento só contábil não pode ser renegociado.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE ID_PESSOA IS NULL) THEN N'O lançamento está sem o cliente. Informe o parceiro antes de renegociar.'
            WHEN EXISTS (SELECT 1 FROM #O o INNER JOIN #O x ON x.ID_PARCELA = @Primeira
                         WHERE o.ID_PESSOA <> x.ID_PESSOA OR o.ID_EMPRESA <> x.ID_EMPRESA OR ISNULL(o.ID_CENTRO, 0) <> ISNULL(x.ID_CENTRO, 0) OR ISNULL(o.ID_PLANO, 0) <> ISNULL(x.ID_PLANO, 0) OR o.INTEGRACAO <> x.INTEGRACAO
                            OR o.TEM_DADOS <> x.TEM_DADOS OR ISNULL(CAST(o.SOFRE AS INT), -1) <> ISNULL(CAST(x.SOFRE AS INT), -1) OR ISNULL(o.ID_INDICE, 0) <> ISNULL(x.ID_INDICE, 0)
                            OR ISNULL(o.MES_BASE, '19000101') <> ISNULL(x.MES_BASE, '19000101') OR ISNULL(o.NUMERO_BASE, 0) <> ISNULL(x.NUMERO_BASE, 0))
                 THEN N'As parcelas marcadas não são da mesma compra (cliente, empresa, centro de custo, conta ou data-base diferentes). Renegocie cada compra separadamente.'
            WHEN EXISTS (SELECT 1 FROM #O WHERE BOLETO IS NOT NULL)
                 THEN (SELECT TOP 1 N'A parcela que vence em ' + CONVERT(NVARCHAR(10), DT_VENCIMENTO, 103) + N' tem o boleto ' + BOLETO + N' valendo. Cancele o boleto (Cobrança › Boletos) antes de renegociar.' FROM #O WHERE BOLETO IS NOT NULL ORDER BY DT_VENCIMENTO)
            WHEN @DtCalculo NOT BETWEEN DATEADD(YEAR, -20, @Hoje) AND DATEADD(YEAR, 1, @Hoje) THEN N'Data do cálculo inválida: confira o ano.'
            WHEN @QtdParcelas IS NULL OR @QtdParcelas < 1 OR @QtdParcelas > @Max THEN N'Informe em quantas vezes, de 1 a ' + CONVERT(NVARCHAR(5), @Max) + N'.'
            WHEN @PrimeiroVencimento IS NULL AND ISNULL(@Vencimentos, N'') = N'' THEN N'Informe o primeiro vencimento.'
            WHEN @Multa < 0 OR @Juros < 0 THEN N'Multa e juros não podem ser negativos.'
            ELSE N'' END;
        IF @Mensagem <> N'' GOTO Desfaz;

        ---------------------------------------------------------------------
        -- 2) Parcelas novas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Cálculo';
        SELECT @Multa = ISNULL(@Multa, @MultaCalc), @Juros = ISNULL(@Juros, @JurosCalc);
        SET @PedeMotivo = CASE WHEN @Multa <> @MultaCalc OR @Juros <> @JurosCalc THEN 1 ELSE 0 END;
        SET @Principal  = @Saldo - @EncAnt;
        SET @Encargos   = @EncAnt + @Multa + @Juros;
        SET @Total      = @Saldo + @Multa + @Juros;
        -- a parte do valor do contrato que cabe ao principal em aberto
        SELECT @Base = SUM(ROUND(o.VALOR_BASE * (o.SALDO - o.ENC_ABERTO) / NULLIF(o.VALOR - o.ENC_TOTAL, 0), 2)) FROM #O o WHERE o.TEM_DADOS = 1;

        ;WITH n AS (SELECT TOP (@QtdParcelas) ROW_NUMBER() OVER (ORDER BY (SELECT 1)) AS N FROM sys.all_objects)
        INSERT INTO #N (NUMERO, DT_VENCIMENTO, PRINCIPAL, ENCARGOS, VALOR_BASE)
        SELECT n.N, DATEADD(MONTH, n.N - 1, @PrimeiroVencimento), ROUND(@Principal / @QtdParcelas, 2), ROUND(@Encargos / @QtdParcelas, 2), ROUND(@Base / @QtdParcelas, 2)
        FROM n;
        UPDATE #N SET PRINCIPAL = @Principal - PRINCIPAL * (@QtdParcelas - 1), ENCARGOS = @Encargos - ENCARGOS * (@QtdParcelas - 1), VALOR_BASE = @Base - VALOR_BASE * (@QtdParcelas - 1)
        WHERE NUMERO = @QtdParcelas;

        IF ISNULL(@Vencimentos, N'') <> N''
        BEGIN
            IF ISJSON(@Vencimentos) = 0 OR (SELECT COUNT(*) FROM OPENJSON(@Vencimentos)) <> @QtdParcelas
                SET @Mensagem = N'Informe o vencimento de cada parcela.';
            ELSE
                UPDATE n SET n.DT_VENCIMENTO = TRY_CONVERT(DATE, j.[value], 23) FROM #N n INNER JOIN OPENJSON(@Vencimentos) j ON CONVERT(INT, j.[key]) + 1 = n.NUMERO;
        END;
        IF @Mensagem = N''
            SET @Mensagem = CASE
                WHEN EXISTS (SELECT 1 FROM #N WHERE PRINCIPAL <= 0 OR ENCARGOS < 0 OR VALOR_BASE < 0) THEN N'O valor é pequeno demais para dividir em ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vezes.'
                WHEN EXISTS (SELECT 1 FROM #N WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO > '2099-12-31') THEN N'Informe um vencimento válido em cada parcela.'
                WHEN EXISTS (SELECT 1 FROM #N WHERE NUMERO = 1 AND DT_VENCIMENTO < @DtCalculo) THEN N'O primeiro vencimento não pode ser antes da data do cálculo (' + CONVERT(NVARCHAR(10), @DtCalculo, 103) + N').'
                WHEN EXISTS (SELECT 1 FROM #N a INNER JOIN #N b ON b.NUMERO = a.NUMERO + 1 WHERE b.DT_VENCIMENTO <= a.DT_VENCIMENTO) THEN N'Os vencimentos precisam estar em ordem, um depois do outro.'
                ELSE N'' END;
        IF @Mensagem <> N'' GOTO Desfaz;
        INSERT INTO @Novas (NUMERO, DT_VENCIMENTO, PRINCIPAL, ENCARGOS) SELECT n.NUMERO, n.DT_VENCIMENTO, n.PRINCIPAL, n.ENCARGOS FROM #N n;
        SELECT @Dias = MAX(o.DIAS) FROM #O o;

        -- conta só de referência da baixa sem dinheiro: a corrente da empresa
        SELECT TOP 1 @IdConta = k.ID_CONTA FROM BANCO.Conta k WHERE k.ATIVO = 1 AND k.DT_EXCLUSAO IS NULL AND k.ID_EMPRESA = @IdEmpresa ORDER BY CASE WHEN k.TIPO = 'CORRENTE' THEN 0 WHEN k.TIPO = 'CAIXA' THEN 2 ELSE 1 END, k.ID_CONTA;
        IF @IdConta IS NULL
        BEGIN
            SET @Mensagem = N'A empresa não tem conta bancária ativa no cadastro. Cadastre uma conta antes de renegociar.';
            GOTO Desfaz;
        END;

        ---------------------------------------------------------------------
        -- 3) Avisos (os da baixa das antigas e os daqui)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Prévia da baixa';
        SET @Confirmados = @AvisosConfirmados + (SELECT STRING_AGG(N',' + f.CODIGO, N'') FROM @Fora f);
        SET @Itens = (SELECT o.ID_PARCELA AS idParcela, o.SALDO AS principal, o.SALDO AS abatimento FROM #O o ORDER BY o.DT_VENCIMENTO, o.ID_PARCELA FOR JSON PATH);
        SET @Obs   = N'Renegociada em ' + CONVERT(NVARCHAR(10), @Hoje, 103) + N', em ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vez(es).';
        INSERT INTO #RnBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Hoje, @IdConta = @IdConta, @Forma = 'OUTRA', @Itens = @Itens, @Observacao = @Obs, @AvisosConfirmados = @Confirmados, @Motivo = @Motivo, @SomenteConferir = 1;
        SELECT TOP 1 @Sucesso = ISNULL(x.SUCESSO, 0), @Pendente = ISNULL(x.PENDENTE, 0), @Mensagem = ISNULL(x.MENSAGEM, N''), @Avisos = ISNULL(x.AVISOS, N'[]') FROM #RnBaixa x;
        SET @Avisos = ISNULL((SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, j.campo
                              FROM OPENJSON(@Avisos) WITH (codigo VARCHAR(40), nivel VARCHAR(12), mensagem NVARCHAR(400), idReferencia BIGINT, campo VARCHAR(40)) j
                              WHERE j.codigo COLLATE DATABASE_DEFAULT NOT IN (SELECT f.CODIGO FROM @Fora f) FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        IF @Sucesso = 0 GOTO Desfaz;
        SET @Mensagem = N'';

        IF EXISTS (SELECT 1 FROM #O WHERE SITE = 1)
        BEGIN
            SET @Texto = N'Há parcela com boleto feito no site do Sicredi, que continua valendo com o valor antigo. Cancele o boleto lá, senão o cliente pode pagar duas vezes.';
            SET @Avisos = JSON_MODIFY(@Avisos, 'append $', JSON_QUERY((SELECT 'BOLETO_SITE' AS codigo, 'AVISO' AS nivel, @Texto AS mensagem, @Primeira AS idReferencia, '' AS campo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)));
        END;
        IF EXISTS (SELECT 1 FROM #N WHERE DT_VENCIMENTO < @Hoje)
        BEGIN
            SET @Texto = N'O primeiro vencimento (' + (SELECT CONVERT(NVARCHAR(10), MIN(DT_VENCIMENTO), 103) FROM #N) + N') já passou: a parcela nova nasce vencida. Confira as datas.';
            SET @Avisos = JSON_MODIFY(@Avisos, 'append $', JSON_QUERY((SELECT 'VENC_PASSADO' AS codigo, 'AVISO' AS nivel, @Texto AS mensagem, @Primeira AS idReferencia, 'primeiroVencimento' AS campo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)));
        END;
        IF EXISTS (SELECT 1 FROM OPENJSON(@Avisos) WITH (codigo VARCHAR(40), nivel VARCHAR(12)) j WHERE j.nivel = 'AVISO'
                     AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = j.codigo COLLATE DATABASE_DEFAULT))
            SET @Pendente = 1;

        IF @SomenteConferir = 1
        BEGIN
            SET @Mensagem = FORMAT(@Saldo, 'N2', 'pt-BR') + N' em aberto, mais ' + FORMAT(@Multa + @Juros, 'N2', 'pt-BR') + N' de multa e juros, em ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vez(es): total ' + FORMAT(@Total, 'N2', 'pt-BR') + N'.';
            GOTO Desfaz;
        END;
        SET @Sucesso = 0;
        SET @Mensagem = CASE
            WHEN @TotalPrevia IS NOT NULL AND @TotalPrevia <> @Total THEN N'Alguma parcela mudou enquanto a janela estava aberta. Confira a prévia de novo.'
            WHEN @PedeMotivo = 1 AND LEN(@Motivo) < 5 THEN N'Multa ou juros diferentes do calculado: informe o motivo (pelo menos 5 letras).'
            WHEN @Pendente = 1 THEN N'Confira os avisos antes de gravar.'
            ELSE N'' END;
        IF @Mensagem <> N''
        BEGIN
            IF @Mensagem <> N'Confira os avisos antes de gravar.' SET @Pendente = 0;
            GOTO Desfaz;
        END;

        ---------------------------------------------------------------------
        -- 4) Gravação
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Baixa das antigas';
        DELETE FROM #RnBaixa;
        INSERT INTO #RnBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Hoje, @IdConta = @IdConta, @Forma = 'OUTRA', @Itens = @Itens, @Observacao = @Obs, @AvisosConfirmados = @Confirmados, @Motivo = @Motivo, @SomenteConferir = 0;
        SELECT TOP 1 @IdLoteBaixa = x.ID_LOTE FROM #RnBaixa x WHERE x.SUCESSO = 1;
        IF @IdLoteBaixa IS NULL
            THROW 50001, N'A baixa das parcelas antigas foi recusada depois da prévia.', 1;

        SET @EtapaAtual = 'Parcelas novas';
        SET @Desc = N'Renegociação de ' + FORMAT(@Saldo, 'N2', 'pt-BR') + N' em ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vez(es)';
        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'RENEGOCIACAO', @Descricao = @Desc, @TabelaReferencia = N'FIN.Renegociacao', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

        -- ID_ORIGEM = o lançamento da venda, mesmo quando se renegocia uma renegociação
        INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, DOCUMENTO, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL,
                                    ORIGEM, ID_ORIGEM, ID_LOTE, INTEGRACAO, USUARIO_CRIACAO)
        SELECT 'R', l.ID_EMPRESA, l.ID_CENTRO_CUSTO, l.ID_PESSOA, l.ID_PLANO_CONTA, l.ID_HISTORICO_PADRAO, l.DOCUMENTO, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1),
               CASE WHEN l.ORIGEM = 'ACORDO' THEN l.HISTORICO ELSE LEFT(N'Renegociação' + CASE WHEN l.HISTORICO <> N'' THEN N' - ' + l.HISTORICO ELSE N'' END, 200) END, @Total,
               'ACORDO', CASE WHEN l.ORIGEM = 'ACORDO' THEN l.ID_ORIGEM ELSE l.ID_LANCAMENTO END, @IdLote, l.INTEGRACAO, @Usuario
        FROM FIN.Lancamento l INNER JOIN #O o ON o.ID_LANCAMENTO = l.ID_LANCAMENTO WHERE o.ID_PARCELA = @Primeira;
        SET @IdLancamento = SCOPE_IDENTITY();

        INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR, ID_LOTE, USUARIO_CRIACAO)
        SELECT @IdLancamento, n.NUMERO, @QtdParcelas, n.DT_VENCIMENTO, n.PRINCIPAL + n.ENCARGOS, @IdLote, @Usuario FROM #N n ORDER BY n.NUMERO;

        INSERT INTO FIN.Renegociacao (ID_LANCAMENTO, DT_RENEGOCIACAO, DT_CALCULO, VALOR_SALDO, ENCARGOS_ANTERIORES, MULTA, JUROS, MULTA_CALCULADA, JUROS_CALCULADOS, VALOR_TOTAL, QTD_PARCELAS, MOTIVO, ID_LOTE, USUARIO_CRIACAO)
        VALUES (@IdLancamento, @Hoje, @DtCalculo, @Saldo, @EncAnt, @Multa, @Juros, @MultaCalc, @JurosCalc, @Total, @QtdParcelas, @Motivo, @IdLote, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        INSERT INTO FIN.Renegociacao_Origem (ID_RENEGOCIACAO, ID_PARCELA, ID_BAIXA, SALDO, MULTA_CALCULADA, JUROS_CALCULADOS, DIAS_ATRASO)
        SELECT @Id, o.ID_PARCELA, b.ID_BAIXA, o.SALDO, o.MULTA, o.JUROS, o.DIAS
        FROM #O o INNER JOIN FIN.Baixa b ON b.ID_PARCELA = o.ID_PARCELA AND b.ID_LOTE = @IdLoteBaixa;
        IF @@ROWCOUNT <> (SELECT COUNT(*) FROM #O)
            THROW 50001, N'Faltou a baixa de uma das parcelas antigas.', 1;

        INSERT INTO FIN.Renegociacao_Parcela (ID_PARCELA, ID_RENEGOCIACAO, PRINCIPAL, ENCARGOS)
        SELECT p.ID_PARCELA, @Id, n.PRINCIPAL, n.ENCARGOS FROM FIN.Parcela p INNER JOIN #N n ON n.NUMERO = p.NUMERO WHERE p.ID_LANCAMENTO = @IdLancamento;

        -- o principal continua no reajuste do contrato (regra 3)
        IF @TemDados = 1
            INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS, ULTIMO_MES_INDICE, ULTIMO_FATOR, DT_ULTIMO_REAJUSTE, OBSERVACAO, USUARIO_CRIACAO)
            SELECT p.ID_PARCELA, u.SOFRE, u.ID_INDICE, u.MES_BASE, u.NUMERO_BASE, n.VALOR_BASE, @Tipo, n.NUMERO, @QtdParcelas, u.ULTIMO_MES, u.ULTIMO_FATOR, u.DT_ULTIMO, N'Renegociação nº ' + CONVERT(NVARCHAR(10), @Id) + N'.', @Usuario
            FROM FIN.Parcela p
            INNER JOIN #N n ON n.NUMERO = p.NUMERO
            CROSS JOIN (SELECT TOP 1 * FROM #O ORDER BY ISNULL(ULTIMO_MES, '19000101'), DT_VENCIMENTO, ID_PARCELA) u
            WHERE p.ID_LANCAMENTO = @IdLancamento;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Lancamento', @IdLancamento, CASE j.codigo WHEN 'VENC_PASSADO' THEN 'VENC_ANTES_EMISSAO' ELSE j.codigo END, j.nivel, j.mensagem, CASE WHEN j.nivel = 'MOTIVO' THEN @Motivo ELSE N'' END, j.idReferencia, @IdUsuario, @Usuario
        FROM OPENJSON(@Avisos) WITH (codigo VARCHAR(40), nivel VARCHAR(12), mensagem NVARCHAR(400), idReferencia BIGINT) j;
        IF @PedeMotivo = 1
            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            VALUES (N'FIN.Lancamento', @IdLancamento, 'RENEGOCIACAO_ENCARGOS', 'MOTIVO', N'Multa e juros da renegociação: ' + FORMAT(@Multa + @Juros, 'N2', 'pt-BR') + N' (calculado: ' + FORMAT(@MultaCalc + @JurosCalc, 'N2', 'pt-BR') + N').', @Motivo, @IdUsuario, @Usuario);

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdParcelas;
        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SELECT @Sucesso = 1, @Pendente = 0,
               @Mensagem = N'Renegociação nº ' + CONVERT(NVARCHAR(10), @Id) + N' gravada: ' + CONVERT(NVARCHAR(5), @QtdParcelas) + N' vez(es), total ' + FORMAT(@Total, 'N2', 'pt-BR') + N'. As parcelas novas estão no lançamento nº ' + CONVERT(NVARCHAR(20), @IdLancamento) + N'.';
        GOTO Fim;

Desfaz:
        IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION RnGravar;   -- recusa ou prévia: só solta as travas
Fim:
        SET @PreviaSaida = (SELECT n.NUMERO AS numero, n.DT_VENCIMENTO AS vencimento, n.PRINCIPAL AS principal, n.ENCARGOS AS encargos, CAST(n.PRINCIPAL + n.ENCARGOS AS DECIMAL(18,2)) AS valor FROM @Novas n ORDER BY n.NUMERO FOR JSON PATH);
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @IdSaida = @Id, @IdLancamentoSaida = @IdLancamento, @PendenteSaida = @Pendente, @AvisosSaida = @Avisos;
        IF @SemResultado = 0
            SELECT n.NUMERO, @QtdParcelas AS QTD_PARCELAS, n.DT_VENCIMENTO, n.PRINCIPAL, n.ENCARGOS, CAST(n.PRINCIPAL + n.ENCARGOS AS DECIMAL(18,2)) AS VALOR,
                   @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @Pendente AS PENDENTE, @Avisos AS AVISOS, @PedeMotivo AS PEDE_MOTIVO,
                   @Saldo AS SALDO, @EncAnt AS ENCARGOS_ANTERIORES, @Multa AS MULTA, @Juros AS JUROS, @MultaCalc AS MULTA_CALCULADA, @JurosCalc AS JUROS_CALCULADOS, @Total AS TOTAL,
                   @Dias AS DIAS_ATRASO, @Id AS ID_RENEGOCIACAO, @IdLancamento AS ID_LANCAMENTO
            FROM (SELECT 1 AS UM) u LEFT JOIN @Novas n ON 1 = 1
            ORDER BY n.NUMERO;
        DROP TABLE IF EXISTS #O;
        DROP TABLE IF EXISTS #N;
        DROP TABLE IF EXISTS #RnBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;

        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            DROP TABLE IF EXISTS #O;
            DROP TABLE IF EXISTS #N;
            DROP TABLE IF EXISTS #RnBaixa;
        END;

        SELECT @SucessoSaida = 0, @MensagemSaida = N'Não foi possível renegociar. Nada foi gravado; o erro foi registrado para análise.', @IdSaida = NULL, @IdLancamentoSaida = NULL, @PendenteSaida = 0, @AvisosSaida = N'[]', @PreviaSaida = NULL;
        IF @SemResultado = 0
            SELECT CAST(NULL AS INT) AS NUMERO, CAST(NULL AS INT) AS QTD_PARCELAS, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS PRINCIPAL, CAST(NULL AS DECIMAL(18,2)) AS ENCARGOS, CAST(NULL AS DECIMAL(18,2)) AS VALOR,
                   CAST(0 AS BIT) AS SUCESSO_GERAL, @MensagemSaida AS MENSAGEM_GERAL, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS, CAST(0 AS BIT) AS PEDE_MOTIVO,
                   CAST(NULL AS DECIMAL(18,2)) AS SALDO, CAST(NULL AS DECIMAL(18,2)) AS ENCARGOS_ANTERIORES, CAST(NULL AS DECIMAL(18,2)) AS MULTA, CAST(NULL AS DECIMAL(18,2)) AS JUROS, CAST(NULL AS DECIMAL(18,2)) AS MULTA_CALCULADA,
                   CAST(NULL AS DECIMAL(18,2)) AS JUROS_CALCULADOS, CAST(NULL AS DECIMAL(18,2)) AS TOTAL, CAST(NULL AS INT) AS DIAS_ATRASO, CAST(NULL AS INT) AS ID_RENEGOCIACAO, CAST(NULL AS BIGINT) AS ID_LANCAMENTO;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Renegociacao_Desfazer.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Renegociacao_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Desfaz uma renegociação (P40, regra 7), com motivo: estorna as
                baixas das parcelas antigas, que voltam como estavam, e cancela o
                lançamento das novas. Só enquanto nenhuma parcela nova tiver
                recebimento, outra renegociação ou boleto valendo. Tudo ou nada;
                a renegociação fica no histórico como DESFEITA.
                Chama o estorno por INSERT ... EXEC: teste usa @SemResultado = 1.
                @SomenteConferir = 1 (padrão): só diz se pode.
                Permissão: RENEGOCIAR em FIN_RECEBER.
                Devolve SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Renegociacao_Desfazer]
    @IdUsuario         INT,
    @IdRenegociacao    INT,
    @Motivo            NVARCHAR(400) = NULL,
    @SomenteConferir   BIT           = 1,
    @SemResultado      BIT           = 0,
    @SucessoSaida      BIT           = NULL OUTPUT,
    @MensagemSaida     NVARCHAR(400) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Renegociacao_Desfazer]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Usuario     NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @TranEntrada INT = @@TRANCOUNT, @Sucesso BIT = 0, @Mensagem NVARCHAR(400) = N'', @Situacao VARCHAR(10), @IdLancamento BIGINT, @Trava BIGINT, @IdBaixa BIGINT, @Qtd INT, @AvisoSite NVARCHAR(400) = N'';

    DROP TABLE IF EXISTS #RnEstorno;
    CREATE TABLE #RnEstorno (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, QTD INT NULL, VALOR DECIMAL(18,2) NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'RENEGOCIAR') = 0
        BEGIN
            SET @Mensagem = N'Você não tem permissão para desfazer renegociações.';
            GOTO Fim;
        END;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RnDesfazer;

        SELECT @Situacao = n.SITUACAO, @IdLancamento = n.ID_LANCAMENTO FROM FIN.Renegociacao n WITH (UPDLOCK, HOLDLOCK) WHERE n.ID_RENEGOCIACAO = @IdRenegociacao;
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento;

        SET @Mensagem = CASE
            WHEN @Situacao IS NULL THEN N'Renegociação não encontrada.'
            WHEN @Situacao <> 'ATIVA' THEN N'Esta renegociação já foi desfeita.'
            WHEN EXISTS (SELECT 1 FROM FIN.Renegociacao_Parcela x INNER JOIN FIN.Renegociacao_Origem o ON o.ID_PARCELA = x.ID_PARCELA INNER JOIN FIN.Renegociacao n ON n.ID_RENEGOCIACAO = o.ID_RENEGOCIACAO AND n.SITUACAO = 'ATIVA'
                         WHERE x.ID_RENEGOCIACAO = @IdRenegociacao) THEN N'Uma das parcelas novas já foi renegociada de novo: desfaça antes a renegociação mais nova.'
            WHEN EXISTS (SELECT 1 FROM FIN.Renegociacao_Parcela x WHERE x.ID_RENEGOCIACAO = @IdRenegociacao AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(x.ID_PARCELA))) THEN N'Uma das parcelas novas já tem recebimento: estorne antes.'
            WHEN EXISTS (SELECT 1 FROM COBR.fn_COBR_Lancamento_Boletos(@IdLancamento)) THEN N'Uma das parcelas novas tem boleto valendo: cancele o boleto antes.'
            WHEN EXISTS (SELECT 1 FROM FIN.Lancamento l INNER JOIN FIN.Mes_Fechado m ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
                         INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1 WHERE l.ID_LANCAMENTO = @IdLancamento) THEN N'O mês da renegociação está fechado (conta contábil).'
            WHEN @SomenteConferir = 0 AND LEN(@Motivo) < 5 THEN N'Informe o motivo (pelo menos 5 letras).'
            ELSE N'' END;
        IF @Mensagem <> N'' GOTO Desfaz;

        SELECT @Qtd = COUNT(*) FROM FIN.Renegociacao_Origem o WHERE o.ID_RENEGOCIACAO = @IdRenegociacao;
        SELECT @AvisoSite = s.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos_Site(@IdLancamento) s;
        IF @SomenteConferir = 1
        BEGIN
            SELECT @Sucesso = 1, @Mensagem = LEFT(CASE WHEN @Qtd = 1 THEN N'A parcela antiga volta a ficar em aberto, como estava,' ELSE N'As ' + CONVERT(NVARCHAR(5), @Qtd) + N' parcelas antigas voltam a ficar em aberto, como estavam,' END
                   + N' e as parcelas novas são canceladas.' + CASE WHEN @AvisoSite <> N'' THEN N' Atenção: ' + @AvisoSite ELSE N'' END, 400);
            GOTO Desfaz;
        END;

        SET @EtapaAtual = 'Estorno das antigas';
        SET @IdBaixa = 0;
        WHILE 1 = 1
        BEGIN
            SET @IdBaixa = (SELECT MIN(o.ID_BAIXA) FROM FIN.Renegociacao_Origem o WHERE o.ID_RENEGOCIACAO = @IdRenegociacao AND o.ID_BAIXA > @IdBaixa);
            IF @IdBaixa IS NULL BREAK;
            DELETE FROM #RnEstorno;
            INSERT INTO #RnEstorno (SUCESSO, MENSAGEM, ID, QTD, VALOR, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @IdUsuario, @IdBaixa = @IdBaixa, @Motivo = @Motivo, @DaRenegociacao = 1;
            IF NOT EXISTS (SELECT 1 FROM #RnEstorno WHERE SUCESSO = 1)
            BEGIN
                SET @Mensagem = ISNULL((SELECT TOP 1 MENSAGEM FROM #RnEstorno), N'O estorno da parcela antiga foi recusado.');
                GOTO Desfaz;
            END;
        END;

        SET @EtapaAtual = 'Cancelar as novas';
        UPDATE p SET p.SITUACAO = 'CANCELADA', p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento;
        UPDATE l SET l.SITUACAO = 'CANCELADO', l.DT_CANCELAMENTO = SYSDATETIME(), l.USUARIO_CANCELAMENTO = @Usuario, l.MOTIVO_CANCELAMENTO = LEFT(N'Renegociação desfeita: ' + @Motivo, 400),
                     l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Lancamento l WHERE l.ID_LANCAMENTO = @IdLancamento;
        UPDATE n SET n.SITUACAO = 'DESFEITA', n.DT_DESFEITA = SYSDATETIME(), n.USUARIO_DESFEITA = @Usuario, n.MOTIVO_DESFEITA = @Motivo, n.DT_ALTERACAO = SYSDATETIME(), n.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Renegociacao n WHERE n.ID_RENEGOCIACAO = @IdRenegociacao;

        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SELECT @Sucesso = 1, @Mensagem = LEFT(N'Renegociação nº ' + CONVERT(NVARCHAR(10), @IdRenegociacao) + N' desfeita. ' + CASE WHEN @Qtd = 1 THEN N'A parcela antiga voltou a ficar em aberto.' ELSE N'As parcelas antigas voltaram a ficar em aberto.' END
               + CASE WHEN @AvisoSite <> N'' THEN N' Atenção: ' + @AvisoSite ELSE N'' END, 400);
        GOTO Fim;

Desfaz:
        IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION RnDesfazer;
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @IdRenegociacao AS ID;
        DROP TABLE IF EXISTS #RnEstorno;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            DROP TABLE IF EXISTS #RnEstorno;
        END;

        SELECT @SucessoSaida = 0, @MensagemSaida = N'Não foi possível desfazer a renegociação. Nada foi gravado; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@MensagemSaida AS NVARCHAR(400)) AS MENSAGEM, @IdRenegociacao AS ID;
    END CATCH;
END;
GO

PRINT N'Pacote p40a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
