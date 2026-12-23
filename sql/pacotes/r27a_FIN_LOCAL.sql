/*******************************************************************************
  Pacote      : R27a - dados de reajuste na venda nova: FIN.Reajuste_Dados, FIN_Reajuste_Dados_Gravar, _Desfazer e _Listar, FIN_Lancamento_Gravar v1.6 (os dados acompanham a parcela); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b4d2b ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/R27a_Homologacao_Dados_Reajuste.sql, P33a2, P44d, B1c, 04f e os do lancamento.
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
-- Arquivo: sql/objetos/FIN/FIN.Reajuste_Dados.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Reajuste_Dados] e [FIN].[Reajuste_Dados_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Histórico dos dados de reajuste informados na ficha do
                lançamento a receber (R27a). Um registro = uma gravação da
                janela "Dados de reajuste"; um item por parcela, com o que a
                FIN.Parcela_Reajuste e a parcela tinham antes (para desfazer) e
                o que ficou (para saber se alguém mudou depois).
                TINHA_DADOS = 0: a parcela não tinha dados; desfazer apaga.
                ID_REAJUSTE_USADO: reajuste cujo índice atualizou o valor na
                hora (regra 2 do R27); nulo = nenhum valor mudou.
                SITUACAO: GRAVADO ou DESFEITO (com motivo, quem e quando).
                ID_PARCELA no item não tem chave estrangeira de propósito: a
                parcela pode ser retirada na ficha (regra 5) e o histórico fica.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Reajuste_Dados]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Reajuste_Dados]
    (
        ID_REAJUSTE_DADOS  INT            IDENTITY(1,1) NOT NULL,
        ID_LANCAMENTO      BIGINT         NOT NULL,
        SOFRE_REAJUSTE     BIT            NOT NULL,
        ID_INDICE          INT            NULL,
        MES_BASE           DATE           NULL,
        ID_REAJUSTE_USADO  INT            NULL,
        QTD_PARCELAS       INT            NOT NULL CONSTRAINT DF_Reajuste_Dados_QTD       DEFAULT (0),
        QTD_VALOR_MUDOU    INT            NOT NULL CONSTRAINT DF_Reajuste_Dados_QTD_VALOR DEFAULT (0),
        VALOR_ANTES        DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Reajuste_Dados_ANTES     DEFAULT (0),
        VALOR_DEPOIS       DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Reajuste_Dados_DEPOIS    DEFAULT (0),
        MOTIVO             NVARCHAR(400)  NOT NULL CONSTRAINT DF_Reajuste_Dados_MOTIVO    DEFAULT (N''),
        ID_LOTE            BIGINT         NULL,
        SITUACAO           VARCHAR(10)    NOT NULL CONSTRAINT DF_Reajuste_Dados_SITUACAO  DEFAULT ('GRAVADO'),
        MOTIVO_DESFEITO    NVARCHAR(400)  NOT NULL CONSTRAINT DF_Reajuste_Dados_MOTIVO_DESFEITO DEFAULT (N''),
        DT_DESFEITO        DATETIME2(0)   NULL,
        USUARIO_DESFEITO   NVARCHAR(100)  NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Reajuste_Dados_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Reajuste_Dados_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Reajuste_Dados            PRIMARY KEY CLUSTERED (ID_REAJUSTE_DADOS),
        CONSTRAINT FK_Reajuste_Dados_Lancamento FOREIGN KEY (ID_LANCAMENTO)     REFERENCES [FIN].[Lancamento] (ID_LANCAMENTO),
        CONSTRAINT FK_Reajuste_Dados_Indice     FOREIGN KEY (ID_INDICE)         REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT FK_Reajuste_Dados_Reajuste   FOREIGN KEY (ID_REAJUSTE_USADO) REFERENCES [FIN].[Reajuste] (ID_REAJUSTE),
        CONSTRAINT FK_Reajuste_Dados_Lote       FOREIGN KEY (ID_LOTE)           REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Reajuste_Dados_MES        CHECK (MES_BASE IS NULL OR DAY(MES_BASE) = 1),
        CONSTRAINT CK_Reajuste_Dados_SITUACAO   CHECK (SITUACAO IN ('GRAVADO', 'DESFEITO'))
    );
    CREATE NONCLUSTERED INDEX IX_Reajuste_Dados_LANCAMENTO ON [FIN].[Reajuste_Dados] (ID_LANCAMENTO, ID_REAJUSTE_DADOS);
END;
GO

IF OBJECT_ID(N'[FIN].[Reajuste_Dados_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Reajuste_Dados_Item]
    (
        ID_REAJUSTE_DADOS_ITEM    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_REAJUSTE_DADOS         INT            NOT NULL,
        ID_PARCELA                BIGINT         NOT NULL,
        TINHA_DADOS               BIT            NOT NULL,
        SOFRE_ANTES               BIT            NULL,
        ID_INDICE_ANTES           INT            NULL,
        MES_BASE_ANTES            DATE           NULL,
        NUMERO_INDICE_BASE_ANTES  DECIMAL(18,6)  NULL,
        VALOR_BASE_ANTES          DECIMAL(18,2)  NULL,
        TIPO_PARCELA_ANTES        NVARCHAR(30)   NULL,
        NUMERO_PARCELA_ANTES      SMALLINT       NULL,
        QTD_PARCELAS_ANTES        SMALLINT       NULL,
        ULTIMO_MES_ANTES          DATE           NULL,
        ULTIMO_FATOR_ANTES        DECIMAL(18,8)  NULL,
        DT_ULTIMO_ANTES           DATETIME2(0)   NULL,
        VALOR_ANTES               DECIMAL(18,2)  NOT NULL,
        SOFRE_DEPOIS              BIT            NOT NULL,
        ID_INDICE_DEPOIS          INT            NULL,
        MES_BASE_DEPOIS           DATE           NULL,
        VALOR_BASE_DEPOIS         DECIMAL(18,2)  NOT NULL,
        TIPO_PARCELA_DEPOIS       NVARCHAR(30)   NOT NULL,
        NUMERO_PARCELA_DEPOIS     SMALLINT       NULL,
        QTD_PARCELAS_DEPOIS       SMALLINT       NULL,
        ULTIMO_MES_DEPOIS         DATE           NULL,
        VALOR_DEPOIS              DECIMAL(18,2)  NOT NULL,
        CONSTRAINT PK_Reajuste_Dados_Item       PRIMARY KEY CLUSTERED (ID_REAJUSTE_DADOS_ITEM),
        CONSTRAINT FK_Reajuste_Dados_Item_Dados FOREIGN KEY (ID_REAJUSTE_DADOS) REFERENCES [FIN].[Reajuste_Dados] (ID_REAJUSTE_DADOS),
        CONSTRAINT UQ_Reajuste_Dados_Item       UNIQUE (ID_REAJUSTE_DADOS, ID_PARCELA)
    );
    CREATE NONCLUSTERED INDEX IX_Reajuste_Dados_Item_PARCELA ON [FIN].[Reajuste_Dados_Item] (ID_PARCELA, ID_REAJUSTE_DADOS);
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
    v1.9 (23/12/2026) - R27a: FIN.Reajuste_Dados (os itens não mudam depois de gravados).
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
    DECLARE @Oferece BIT = 0, @PedeMotivo BIT = 0, @TotalDepois DECIMAL(18,2), @QtdGravar INT = 0, @QtdValor INT = 0, @QtdTravadas INT = 0, @IdDados INT;

    DROP TABLE IF EXISTS #D;
    DROP TABLE IF EXISTS #J;
    CREATE TABLE #J (ID_PARCELA BIGINT NULL, TIPO NVARCHAR(100) NULL, VALOR_CONTRATO DECIMAL(18,2) NULL, NUMERO INT NULL, TOTAL INT NULL);
    CREATE TABLE #D (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, NUMERO SMALLINT, QTD_PARCELAS SMALLINT, DT_VENCIMENTO DATE, SIT_PARCELA VARCHAR(10), VALOR_BAIXADO DECIMAL(18,2),
                     VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2), VALOR_ULTIMO DECIMAL(18,2), FATOR DECIMAL(18,8),
                     TINHA BIT, aSOFRE BIT, aID_INDICE INT, aMES_BASE DATE, aNUMERO_BASE DECIMAL(18,6), aVALOR_BASE DECIMAL(18,2), aTIPO NVARCHAR(30), aNUMERO SMALLINT, aQTD SMALLINT,
                     aULTIMO_MES DATE, aULTIMO_FATOR DECIMAL(18,8), aDT_ULTIMO DATETIME2(0),
                     NUMERO_BASE DECIMAL(18,6), VALOR_BASE DECIMAL(18,2), TIPO NVARCHAR(30), NUM_CONTRATO INT, QTD_CONTRATO INT,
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
                            NUMERO_BASE, VALOR_BASE, TIPO, NUM_CONTRATO, QTD_CONTRATO)
            SELECT p.ID_PARCELA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SITUACAO, p.VALOR_BAIXADO, p.VALOR, p.VALOR, CASE WHEN r.ID_PARCELA IS NULL THEN 0 ELSE 1 END,
                   r.SOFRE_REAJUSTE, r.ID_INDICE, r.MES_BASE, r.NUMERO_INDICE_BASE, r.VALOR_BASE, r.TIPO_PARCELA, r.NUMERO_PARCELA, r.QTD_PARCELAS, r.ULTIMO_MES_INDICE, r.ULTIMO_FATOR, r.DT_ULTIMO_REAJUSTE,
                   CASE WHEN @SofreReajuste = 0 THEN NULL WHEN r.ID_INDICE = @IdIndice AND r.MES_BASE = @MesBase AND r.NUMERO_INDICE_BASE > 0 THEN r.NUMERO_INDICE_BASE ELSE @NumeroBase END,
                   COALESCE(j.VALOR_CONTRATO, r.VALOR_BASE, p.VALOR),
                   COALESCE(NULLIF(FIN.fn_FIN_Tipo_Parcela_Nome(LEFT(j.TIPO, 30), 'ARRUMADO'), N''), @TipoParcela, NULLIF(r.TIPO_PARCELA, N''), @TipoSugerido),
                   COALESCE(j.NUMERO, r.NUMERO_PARCELA, p.NUMERO), COALESCE(j.TOTAL, r.QTD_PARCELAS, p.QTD_PARCELAS)
            FROM #J j
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = j.ID_PARCELA
            LEFT JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = p.ID_PARCELA;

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
                UPDATE #D SET VALOR_ULTIMO = CAST(ROUND(VALOR_BASE * FATOR, 2) AS DECIMAL(18,2));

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
                                   + CASE WHEN @QtdTravadas > 0 THEN N'; ' + CAST(@QtdTravadas AS NVARCHAR(10)) + N' ficam com o valor de hoje' ELSE N'' END + N'.' END;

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
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Dados_Desfazer.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Dados_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Desfaz uma gravação dos dados de reajuste (R27a, regra 4): cada
                parcela volta aos dados e ao valor de antes; a que não tinha
                dados fica sem eles de novo. Tudo ou nada: recusa se alguma
                parcela mudou depois (dados, valor, reajuste do mês, retirada da
                ficha) e, quando o valor precisa voltar, se ela tem boleto
                ativo, baixa em dinheiro, crédito maior que o valor de antes ou
                mês fechado. Motivo obrigatório.
                @SomenteConferir = 1: só diz se dá para desfazer.
                Permissão: DESFAZER na tela FIN_REAJUSTE.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_PARCELAS, QTD_MUDARAM.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Dados_Desfazer]
    @IdUsuario        INT,
    @IdReajusteDados  INT,
    @Motivo           NVARCHAR(400) = N'',
    @SomenteConferir  BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Dados_Desfazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa NVARCHAR(400) = N'', @Situacao VARCHAR(10), @IdLancamento BIGINT, @Qtd INT = 0, @Mudaram INT = 0, @Presas INT = 0, @QtdValor INT = 0,
            @Trava INT = 0, @AbriuTran BIT = 0, @IdLote BIGINT, @Nulo BIGINT, @Max BIGINT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);
        SELECT @IdLancamento = g.ID_LANCAMENTO FROM FIN.Reajuste_Dados g WHERE g.ID_REAJUSTE_DADOS = @IdReajusteDados;

        IF @SomenteConferir = 0
        BEGIN
            EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
            BEGIN TRANSACTION;
            SET @AbriuTran = 1;
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            SELECT @Max = MAX(p.ID_PARCELA) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento;
        END;

        SELECT @Situacao = g.SITUACAO FROM FIN.Reajuste_Dados g WHERE g.ID_REAJUSTE_DADOS = @IdReajusteDados;

        SELECT @Qtd = COUNT(*),
               @QtdValor = ISNULL(SUM(CASE WHEN i.VALOR_ANTES <> i.VALOR_DEPOIS THEN 1 ELSE 0 END), 0),
               @Mudaram = ISNULL(SUM(CASE WHEN p.ID_PARCELA IS NULL OR r.ID_PARCELA IS NULL OR p.SITUACAO = 'CANCELADA'
                                            OR r.SOFRE_REAJUSTE <> i.SOFRE_DEPOIS OR ISNULL(r.ID_INDICE, 0) <> ISNULL(i.ID_INDICE_DEPOIS, 0)
                                            OR ISNULL(r.MES_BASE, '19000101') <> ISNULL(i.MES_BASE_DEPOIS, '19000101') OR r.VALOR_BASE <> i.VALOR_BASE_DEPOIS
                                            OR r.TIPO_PARCELA <> i.TIPO_PARCELA_DEPOIS OR ISNULL(r.NUMERO_PARCELA, 0) <> ISNULL(i.NUMERO_PARCELA_DEPOIS, 0)
                                            OR ISNULL(r.QTD_PARCELAS, 0) <> ISNULL(i.QTD_PARCELAS_DEPOIS, 0)
                                            OR ISNULL(r.ULTIMO_MES_INDICE, '19000101') <> ISNULL(i.ULTIMO_MES_DEPOIS, '19000101')
                                            OR (i.VALOR_ANTES <> i.VALOR_DEPOIS AND p.VALOR <> i.VALOR_DEPOIS)
                                       THEN 1 ELSE 0 END), 0),
               @Presas = ISNULL(SUM(CASE WHEN i.VALOR_ANTES <> i.VALOR_DEPOIS AND p.ID_PARCELA IS NOT NULL AND t.PRESA = 1 THEN 1 ELSE 0 END), 0)
        FROM FIN.Reajuste_Dados_Item i
        LEFT JOIN FIN.Parcela p          ON p.ID_PARCELA = i.ID_PARCELA
        LEFT JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = i.ID_PARCELA
        OUTER APPLY (SELECT CASE WHEN p.SITUACAO = 'PAGA' OR (p.VALOR_BAIXADO > 0 AND i.VALOR_ANTES <= p.VALOR_BAIXADO)
                                   OR EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
                                   OR EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) v INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                                              WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0)
                                   OR EXISTS (SELECT 1 FROM FIN.Lancamento l
                                              INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
                                              INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
                                              WHERE l.ID_LANCAMENTO = p.ID_LANCAMENTO)
                                 THEN 1 ELSE 0 END AS PRESA) t
        WHERE i.ID_REAJUSTE_DADOS = @IdReajusteDados;

        IF @Trava < 0
            SET @Recusa = N'Um reajuste está em andamento. Tente de novo em alguns segundos.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'DESFAZER') = 0
            SET @Recusa = N'Você não tem permissão para desfazer os dados de reajuste.';
        ELSE IF @Situacao IS NULL
            SET @Recusa = N'Registro não encontrado.';
        ELSE IF @Situacao <> 'GRAVADO'
            SET @Recusa = N'Estes dados de reajuste já foram desfeitos.';
        ELSE IF @Mudaram > 0
            SET @Recusa = CAST(@Mudaram AS NVARCHAR(10)) + N' parcela(s) mudaram depois desta gravação: não dá para desfazer. Corrija os dados pela janela.';
        ELSE IF @Presas > 0
            SET @Recusa = CAST(@Presas AS NVARCHAR(10)) + N' parcela(s) têm boleto ativo, recebimento ou mês fechado: o valor não pode voltar.';
        ELSE IF @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo para desfazer os dados de reajuste.';

        IF @Recusa <> N'' OR @SomenteConferir = 1
        BEGIN
            IF @AbriuTran = 1 COMMIT TRANSACTION;   -- nada foi gravado: só solta as travas
            SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Recusa <> N'' THEN @Recusa ELSE CAST(@Qtd AS NVARCHAR(10)) + N' parcela(s) voltam ao que eram antes.' END AS NVARCHAR(400)) AS MENSAGEM,
                   @Qtd AS QTD_PARCELAS, @Mudaram AS QTD_MUDARAM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE_DADOS', @Descricao = N'Dados de reajuste desfeitos',
             @TabelaReferencia = N'FIN.Lancamento', @IdReferencia = @IdLancamento, @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

        IF @QtdValor > 0
        BEGIN
            UPDATE p
               SET p.VALOR = i.VALOR_ANTES, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela p
            INNER JOIN FIN.Reajuste_Dados_Item i ON i.ID_PARCELA = p.ID_PARCELA
            WHERE i.ID_REAJUSTE_DADOS = @IdReajusteDados AND i.VALOR_ANTES <> i.VALOR_DEPOIS;

            UPDATE l
               SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l
            INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                        WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO <> 'CANCELADA' GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
            WHERE l.VALOR_TOTAL <> s.TOTAL;
        END;

        UPDATE r
           SET r.SOFRE_REAJUSTE = i.SOFRE_ANTES, r.ID_INDICE = i.ID_INDICE_ANTES, r.MES_BASE = i.MES_BASE_ANTES, r.NUMERO_INDICE_BASE = i.NUMERO_INDICE_BASE_ANTES,
               r.VALOR_BASE = i.VALOR_BASE_ANTES, r.TIPO_PARCELA = i.TIPO_PARCELA_ANTES, r.NUMERO_PARCELA = i.NUMERO_PARCELA_ANTES, r.QTD_PARCELAS = i.QTD_PARCELAS_ANTES,
               r.ULTIMO_MES_INDICE = i.ULTIMO_MES_ANTES, r.ULTIMO_FATOR = i.ULTIMO_FATOR_ANTES, r.DT_ULTIMO_REAJUSTE = i.DT_ULTIMO_ANTES,
               r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela_Reajuste r
        INNER JOIN FIN.Reajuste_Dados_Item i ON i.ID_PARCELA = r.ID_PARCELA
        WHERE i.ID_REAJUSTE_DADOS = @IdReajusteDados AND i.TINHA_DADOS = 1;

        DELETE r
        FROM FIN.Parcela_Reajuste r
        INNER JOIN FIN.Reajuste_Dados_Item i ON i.ID_PARCELA = r.ID_PARCELA
        WHERE i.ID_REAJUSTE_DADOS = @IdReajusteDados AND i.TINHA_DADOS = 0;

        UPDATE FIN.Reajuste_Dados
           SET SITUACAO = 'DESFEITO', MOTIVO_DESFEITO = @Motivo, DT_DESFEITO = SYSDATETIME(), USUARIO_DESFEITO = @Usuario,
               DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
        WHERE ID_REAJUSTE_DADOS = @IdReajusteDados;

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CAST(@Qtd AS NVARCHAR(10)) + N' parcela(s) voltaram ao que eram antes.' AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD_PARCELAS, 0 AS QTD_MUDARAM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível desfazer os dados de reajuste. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               0 AS QTD_PARCELAS, 0 AS QTD_MUDARAM;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Dados_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Dados_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Histórico dos dados de reajuste informados na ficha de um
                lançamento a receber (R27a), do mais novo para o mais antigo,
                para a janela mostrar e desfazer (FIN_Reajuste_Dados_Desfazer;
                se ainda dá, quem responde é ela, com @SomenteConferir = 1).
                Permissão: VER em FIN_REAJUSTE. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Dados_Listar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Dados_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os dados de reajuste.', 1;

        SELECT g.ID_REAJUSTE_DADOS, g.SOFRE_REAJUSTE, ISNULL(i.CODIGO, '') AS INDICE, g.MES_BASE, g.QTD_PARCELAS, g.QTD_VALOR_MUDOU, g.VALOR_ANTES, g.VALOR_DEPOIS,
               r.MES_INDICE AS MES_INDICE_USADO, g.MOTIVO, g.SITUACAO, g.MOTIVO_DESFEITO, g.DT_DESFEITO, ISNULL(g.USUARIO_DESFEITO, N'') AS USUARIO_DESFEITO,
               g.ID_LOTE, g.DT_CRIACAO, g.USUARIO_CRIACAO
        FROM FIN.Reajuste_Dados g WITH (NOLOCK)
        LEFT JOIN CAD.Indice i   WITH (NOLOCK) ON i.ID_INDICE = g.ID_INDICE
        LEFT JOIN FIN.Reajuste r WITH (NOLOCK) ON r.ID_REAJUSTE = g.ID_REAJUSTE_USADO
        WHERE g.ID_LANCAMENTO = @IdLancamento
        ORDER BY g.ID_REAJUSTE_DADOS DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os dados de reajuste. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Inclui (@IdLancamento NULL) ou altera um lançamento a pagar (P)
                ou a receber (R) com as suas parcelas (telas Contas a pagar e
                Contas a receber, etapa 04f). Tudo-ou-nada.
                @Parcelas: JSON [{"id":null|ID_PARCELA,"vencimento":"aaaa-mm-dd",
                "valor":100.00,"idContaPrevista":null}]; a numeração é refeita
                pela ordem de vencimento. Parcela existente fora da lista é
                retirada (só sem nenhuma baixa, nem estornada). Empresa vem do centro de custo.
                Proteções contra erro de digitação (P17), conferidas aqui e na
                prévia (@SomenteConferir = 1, usada por FIN_Lancamento_Conferir):
                  BLOQUEIO  não grava (fixos: parceiro/centro/conta inativos,
                            mês fechado de conta contábil, trava de datas sem a
                            permissão LANCAR_RETROATIVO; e as regras FIN_REGRA_*
                            com BLOQUEIO, CENTRO_ENCERRADO_BLOQUEIA = S);
                  MOTIVO    trava de datas para quem tem LANCAR_RETROATIVO:
                            grava só com @MotivoRetroativo;
                  AVISO     grava só se o código vier em @AvisosConfirmados
                            (lista separada por vírgula).
                Avisos confirmados e motivos ficam em SIS.Aviso_Confirmado.
                Em alteração, cada regra só olha o que mudou. Com baixa, ficam
                travados o parceiro, o valor total e as parcelas com baixa.
                Duplicidade de documento: só documento com número (no Access o
                campo também guardava textos como "Pis, Cofins e CSLL").
                @MarcarTipoParceiro = 1: marca o tipo Fornecedor (P) ou Cliente
                (R) no parceiro (resposta ao aviso TIPO_PARCEIRO).
                Permissão: INCLUIR ou ALTERAR em FIN_PAGAR / FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, PENDENTE (há avisos a
                confirmar ou motivo a informar) e AVISOS (JSON: codigo, nivel,
                mensagem, idReferencia, campo).
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (26/11/2026) - Etapa 04f2b: integração em branco vale COMPLETA (a API
                        manda texto vazio quando a ficha não informa).

    v1.2 (27/11/2026) - Etapa 04g4: só a baixa viva (não estornada) trava
                        parceiro, valor total e parcela (fn_FIN_Parcela_Baixa_Viva);
                        parcela só com baixa estornada muda, mas não sai.
    v1.3 (05/12/2026) - P02b2: lançamento gerado pelas ocorrências mensais
                        (ORIGEM = RECORRENTE) pode ser alterado na ficha; valor ou
                        vencimento mudado à mão marca o mês (ALTERADO_MANUAL em
                        FIN.Ocorrencia_Geracao) para o "Atualiza valor" não mexer.
    v1.4 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.5 (22/12/2026) - B1c (P16): parcela com boleto ativo não muda de valor
                        nem de vencimento e não sai; o lançamento não muda de
                        cliente nem de empresa.
    v1.6 (23/12/2026) - R27a: os dados de reajuste acompanham a parcela. Parcela
                        retirada leva os dados junto (a chave estrangeira
                        recusava); a que já foi reajustada pelo SisCMJ não sai,
                        guarda o histórico. Nº, total e valor mudados na ficha
                        seguem para os dados de quem ainda não foi reajustado.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = 2, @Tipo = 'P', @IdCentroCusto = 1, @IdPessoa = 1, @IdPlanoConta = 1,
    --      @DtEmissao = '2026-11-25', @ValorTotal = 100, @Parcelas = N'[{"vencimento":"2026-12-10","valor":100}]', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Gravar]
    @IdUsuario           INT,
    @IdLancamento        BIGINT          = NULL,
    @Tipo                CHAR(1)         = NULL,
    @IdCentroCusto       INT             = NULL,
    @IdPessoa            INT             = NULL,
    @IdPlanoConta        INT             = NULL,
    @IdHistoricoPadrao   INT             = NULL,
    @Documento           NVARCHAR(40)    = NULL,
    @DtEmissao           DATE            = NULL,
    @DtCompetencia       DATE            = NULL,
    @Historico           NVARCHAR(200)   = NULL,
    @Observacao          NVARCHAR(2000)  = NULL,
    @ValorTotal          DECIMAL(18,2)   = NULL,
    @Previsao            BIT             = 0,
    @Integracao          VARCHAR(12)     = NULL,
    @Parcelas            NVARCHAR(MAX)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @MotivoRetroativo    NVARCHAR(400)   = NULL,
    @MarcarTipoParceiro  BIT             = 0,
    @SomenteConferir     BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Item         VARCHAR(40);
    DECLARE @Hoje         DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Novo         BIT;
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @Nivel        VARCHAR(12);
    DECLARE @N            INT;
    DECLARE @Meses        INT;
    DECLARE @V            DECIMAL(18,6);
    DECLARE @Soma         DECIMAL(18,2);
    DECLARE @IdEmpresa    INT;
    DECLARE @TemBaixa     BIT = 0;
    DECLARE @PodeRetro    BIT = 0;
    DECLARE @IdTipoMarcar INT;
    DECLARE @IdTipoNA     INT;

    -- valores atuais (alteração)
    DECLARE @aTipo CHAR(1), @aCentro INT, @aPessoa INT, @aPlano INT, @aDocumento NVARCHAR(40), @aEmissao DATE,
            @aCompetencia DATE, @aValor DECIMAL(18,2), @aOrigem VARCHAR(15), @aSituacao VARCHAR(10), @aEmpresa INT;
    DECLARE @MudouPessoa BIT = 1, @MudouPlano BIT = 1, @MudouCentro BIT = 1, @MudouEmissao BIT = 1,
            @MudouCompetencia BIT = 1, @MudouValor BIT = 1, @MudouDocumento BIT = 1;

    DROP TABLE IF EXISTS #P;
    DROP TABLE IF EXISTS #Regra;
    CREATE TABLE #P (CHAVE INT NOT NULL, ID_PARCELA BIGINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL,
                     ID_CONTA_PREVISTA INT NULL, NUMERO SMALLINT NULL, MUDOU BIT NOT NULL DEFAULT (1));
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Novo               = CASE WHEN @IdLancamento IS NULL THEN 1 ELSE 0 END;
        SET @Documento          = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Historico          = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Observacao         = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Integracao         = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(LTRIM(RTRIM(@Integracao)), ''), 'COMPLETA'))));
        SET @Previsao           = ISNULL(@Previsao, 0);
        SET @MotivoRetroativo   = LTRIM(RTRIM(ISNULL(@MotivoRetroativo, N'')));
        SET @AvisosConfirmados  = UPPER(ISNULL(@AvisosConfirmados, N''));
        SET @MarcarTipoParceiro = ISNULL(@MarcarTipoParceiro, 0);
        SET @SomenteConferir    = ISNULL(@SomenteConferir, 0);

        ---------------------------------------------------------------------
        -- 1) Situação atual (alteração) e permissão
        ---------------------------------------------------------------------
        IF @Novo = 0
        BEGIN
            SELECT @aTipo = l.TIPO, @aCentro = l.ID_CENTRO_CUSTO, @aPessoa = l.ID_PESSOA, @aPlano = l.ID_PLANO_CONTA,
                   @aDocumento = l.DOCUMENTO, @aEmissao = l.DT_EMISSAO, @aCompetencia = l.DT_COMPETENCIA, @aValor = l.VALOR_TOTAL,
                   @aOrigem = l.ORIGEM, @aSituacao = l.SITUACAO, @aEmpresa = l.ID_EMPRESA
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento;

            IF @aTipo IS NULL
                SET @Recusa = N'Lançamento não encontrado.';
            ELSE
                SET @Tipo = @aTipo;

            -- só baixa viva (não estornada) trava o lançamento (04g4)
            IF EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
                SET @TemBaixa = 1;
        END;

        SET @Tipo = UPPER(ISNULL(@Tipo, ''));
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' WHEN 'R' THEN 'FIN_RECEBER' ELSE '' END;

        IF @Recusa = N'' AND @Item = ''
            SET @Recusa = N'Informe se o lançamento é a pagar ou a receber.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, CASE WHEN @Novo = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para ' + CASE WHEN @Novo = 1 THEN N'incluir' ELSE N'alterar' END
                        + N' contas a ' + CASE @Tipo WHEN 'P' THEN N'pagar.' ELSE N'receber.' END;
        IF @Recusa = N'' AND @Novo = 0 AND SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', @IdLancamento) = 1
            SET @Recusa = N'O lançamento está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).';
        IF @Recusa = N'' AND @Novo = 0 AND @aSituacao = 'CANCELADO'
            SET @Recusa = N'O lançamento está cancelado e não pode ser alterado.';
        IF @Recusa = N'' AND @Novo = 0 AND @aOrigem NOT IN ('MANUAL', 'MIGRACAO', 'RECORRENTE')
            SET @Recusa = N'Este lançamento foi gerado por outra rotina (' + CONVERT(NVARCHAR(15), @aOrigem) + N'): altere pela tela de origem.';

        ---------------------------------------------------------------------
        -- 2) Campos do documento
        ---------------------------------------------------------------------
        IF @Recusa = N'' AND @IdCentroCusto IS NULL AND (@Novo = 1 OR @aCentro IS NOT NULL)
            SET @Recusa = N'Escolha o centro de custo (obra ou setor).';
        IF @Recusa = N'' AND @IdPessoa IS NULL AND (@Novo = 1 OR @aPessoa IS NOT NULL)
            SET @Recusa = N'Escolha o parceiro (' + CASE @Tipo WHEN 'P' THEN N'fornecedor' ELSE N'cliente' END + N').';
        IF @Recusa = N'' AND @IdPlanoConta IS NULL AND (@Novo = 1 OR @aPlano IS NOT NULL)
            SET @Recusa = N'Escolha a conta do plano de contas.';
        IF @Recusa = N'' AND @DtEmissao IS NULL
            SET @Recusa = N'Informe a data de emissão do documento.';
        IF @Recusa = N'' AND @DtEmissao NOT BETWEEN '1990-01-01' AND '2099-12-31'
            SET @Recusa = N'Data de emissão inválida: confira o ano.';
        IF @Recusa = N'' AND ISNULL(@ValorTotal, 0) <= 0
            SET @Recusa = N'Informe o valor total (maior que zero).';
        IF @Recusa = N'' AND @Integracao NOT IN ('COMPLETA', 'SO_CONTABIL', 'NENHUMA')
            SET @Recusa = N'Integração inválida.';
        IF @Recusa = N'' AND @IdHistoricoPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM FIN.Historico_Padrao h WHERE h.ID_HISTORICO_PADRAO = @IdHistoricoPadrao AND h.ATIVO = 1)
            SET @Recusa = N'O histórico padrão escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdCentroCusto IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto)
            SET @Recusa = N'Centro de custo não encontrado.';
        IF @Recusa = N'' AND @IdPessoa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa)
            SET @Recusa = N'Parceiro não encontrado.';
        IF @Recusa = N'' AND @IdPlanoConta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta c WHERE c.ID_PLANO_CONTA = @IdPlanoConta)
            SET @Recusa = N'Conta do plano não encontrada.';

        IF @DtEmissao IS NOT NULL
            SET @DtCompetencia = DATEFROMPARTS(YEAR(ISNULL(@DtCompetencia, @DtEmissao)), MONTH(ISNULL(@DtCompetencia, @DtEmissao)), 1);
        SELECT @IdEmpresa = c.ID_EMPRESA FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto;
        SET @IdEmpresa = ISNULL(@IdEmpresa, @aEmpresa);
        IF @Recusa = N'' AND @IdEmpresa IS NULL
            SET @Recusa = N'Escolha o centro de custo (a empresa vem dele).';

        IF @Novo = 0
        BEGIN
            SET @MudouPessoa      = CASE WHEN ISNULL(@IdPessoa, 0)      = ISNULL(@aPessoa, 0)  THEN 0 ELSE 1 END;
            SET @MudouPlano       = CASE WHEN ISNULL(@IdPlanoConta, 0)  = ISNULL(@aPlano, 0)   THEN 0 ELSE 1 END;
            SET @MudouCentro      = CASE WHEN ISNULL(@IdCentroCusto, 0) = ISNULL(@aCentro, 0)  THEN 0 ELSE 1 END;
            SET @MudouEmissao     = CASE WHEN @DtEmissao = @aEmissao         THEN 0 ELSE 1 END;
            SET @MudouCompetencia = CASE WHEN @DtCompetencia = @aCompetencia THEN 0 ELSE 1 END;
            SET @MudouValor       = CASE WHEN @ValorTotal = @aValor          THEN 0 ELSE 1 END;
            SET @MudouDocumento   = CASE WHEN @Documento = ISNULL(@aDocumento, N'') COLLATE Latin1_General_CI_AI THEN 0 ELSE 1 END;
        END;

        IF @Recusa = N'' AND @TemBaixa = 1 AND @MudouPessoa = 1
            SET @Recusa = N'O lançamento já tem pagamento ou recebimento: o parceiro não pode mudar.';
        IF @Recusa = N'' AND @TemBaixa = 1 AND @MudouValor = 1
            SET @Recusa = N'O lançamento já tem pagamento ou recebimento: o valor total não pode mudar (ajuste só as parcelas em aberto).';

        ---------------------------------------------------------------------
        -- 3) Parcelas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Parcelas';
        IF @Recusa = N'' AND (ISNULL(@Parcelas, N'') = N'' OR ISJSON(@Parcelas) = 0)
            SET @Recusa = N'Informe ao menos uma parcela (use "Gerar parcelas").';

        IF @Recusa = N''
        BEGIN
            INSERT INTO #P (CHAVE, ID_PARCELA, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA)
            SELECT CONVERT(INT, k.[key]), j.id, TRY_CONVERT(DATE, j.vencimento, 23), j.valor, j.idContaPrevista
            FROM OPENJSON(@Parcelas) k
            CROSS APPLY OPENJSON(k.value) WITH (id BIGINT '$.id', vencimento VARCHAR(10) '$.vencimento',
                                                valor DECIMAL(18,2) '$.valor', idContaPrevista INT '$.idContaPrevista') j
            WHERE k.[type] = 5;

            SET @N    = (SELECT COUNT(*) FROM #P);
            SET @Soma = (SELECT ISNULL(SUM(x.VALOR), 0) FROM #P x);

            IF @N = 0
                SET @Recusa = N'Informe ao menos uma parcela (use "Gerar parcelas").';
            ELSE IF @N > 480
                SET @Recusa = N'No máximo 480 parcelas por lançamento.';
            ELSE IF EXISTS (SELECT 1 FROM #P WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO NOT BETWEEN '1990-01-01' AND '2099-12-31')
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), CHAVE + 1) FROM #P
                                              WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO NOT BETWEEN '1990-01-01' AND '2099-12-31' ORDER BY CHAVE)
                            + N': informe um vencimento válido.';
            ELSE IF EXISTS (SELECT 1 FROM #P WHERE ISNULL(VALOR, 0) <= 0)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), CHAVE + 1) FROM #P WHERE ISNULL(VALOR, 0) <= 0 ORDER BY CHAVE)
                            + N': informe um valor maior que zero.';
            ELSE IF @Soma <> @ValorTotal
                SET @Recusa = N'A soma das parcelas (' + SIS.fn_SIS_Formatar_Moeda(@Soma)
                            + N') é diferente do valor total (' + SIS.fn_SIS_Formatar_Moeda(@ValorTotal) + N').';
            ELSE IF EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA IS NOT NULL
                              AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = x.ID_PARCELA AND p.ID_LANCAMENTO = ISNULL(@IdLancamento, 0)))
                SET @Recusa = N'Parcela de outro lançamento na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT x.ID_PARCELA FROM #P x WHERE x.ID_PARCELA IS NOT NULL GROUP BY x.ID_PARCELA HAVING COUNT(*) > 1)
                SET @Recusa = N'Parcela repetida na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT 1 FROM #P x WHERE x.ID_CONTA_PREVISTA IS NOT NULL
                              AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = x.ID_CONTA_PREVISTA AND c.DT_EXCLUSAO IS NULL
                                                AND (c.ATIVO = 1 OR EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = x.ID_PARCELA AND p.ID_CONTA_PREVISTA = c.ID_CONTA))))
                SET @Recusa = N'A conta bancária prevista de uma parcela não existe ou está desativada.';
        END;

        IF @Recusa = N'' AND @Novo = 0
        BEGIN
            UPDATE x
               SET x.MUDOU = CASE WHEN p.DT_VENCIMENTO = x.DT_VENCIMENTO AND p.VALOR = x.VALOR THEN 0 ELSE 1 END
            FROM #P x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = x.ID_PARCELA;

            -- parcelas com baixa viva: não mudam e não saem
            IF EXISTS (SELECT 1 FROM FIN.Parcela p
                       WHERE p.ID_LANCAMENTO = @IdLancamento
                         AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA))
                         AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA AND x.MUDOU = 0))
                SET @Recusa = N'Parcela com pagamento ou recebimento não pode mudar de vencimento ou valor, nem ser retirada.';
            -- parcela só com baixa estornada: pode mudar, mas não sai (guarda o histórico)
            ELSE IF EXISTS (SELECT 1 FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO = @IdLancamento
                              AND EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA)
                              AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA))
                SET @Recusa = N'Parcela com baixa estornada não pode ser retirada (guarda o histórico); mude o vencimento ou o valor dela.';
            -- R27a: parcela que entrou num reajuste do mês também não sai (guarda o histórico)
            ELSE IF EXISTS (SELECT 1 FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO = @IdLancamento
                              AND EXISTS (SELECT 1 FROM FIN.Reajuste_Item i WHERE i.ID_PARCELA = p.ID_PARCELA)
                              AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA))
                SET @Recusa = N'Parcela que já foi reajustada não pode ser retirada (guarda o histórico); mude o vencimento ou o valor dela.';
        END;

        -- P16: boleto ativo trava cliente, empresa, valor, vencimento e retirada da parcela
        IF @Recusa = N'' AND @Novo = 0
            SELECT TOP 1 @Recusa = b.MENSAGEM
            FROM COBR.fn_COBR_Lancamento_Boletos(@IdLancamento) b
            WHERE @MudouPessoa = 1 OR @IdEmpresa <> @aEmpresa OR @Previsao = 1 OR @Integracao = 'SO_CONTABIL'
               OR NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = b.ID_PARCELA AND x.MUDOU = 0)
            ORDER BY b.ID_BOLETO;

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
                   CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        WITH n AS (SELECT x.NUMERO, ROW_NUMBER() OVER (ORDER BY x.DT_VENCIMENTO, x.CHAVE) AS NOVO FROM #P x)
        UPDATE n SET n.NUMERO = n.NOVO;

        ---------------------------------------------------------------------
        -- 4) Regras (P17)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';
        SET @PodeRetro = SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO');

        -- cadastros inativos (bloqueio fixo)
        IF @MudouPessoa = 1 AND @IdPessoa IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND (p.ATIVO = 0 OR p.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('PARCEIRO_INATIVO', 'BLOQUEIO', N'O parceiro escolhido está desativado ou na lixeira.', 'idPessoa');
        IF @MudouCentro = 1 AND @IdCentroCusto IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND (c.ATIVO = 0 OR c.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CENTRO_INATIVO', 'BLOQUEIO', N'O centro de custo escolhido está desativado ou na lixeira.', 'idCentroCusto');
        IF @MudouPlano = 1 AND @IdPlanoConta IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta c ON c.ID_PLANO_CONTA = v.ID_PLANO_CONTA
                       WHERE v.ID_PLANO_CONTA = @IdPlanoConta AND (v.ATIVO_EFETIVO = 0 OR c.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta do plano escolhida está desativada ou na lixeira.', 'idPlanoConta');

        -- centro de custo encerrado
        IF (@MudouCentro = 1 OR @MudouEmissao = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'CENTRO_ENCERRADO', CASE WHEN ISNULL(SIS.fn_SIS_Parametro_SN('CENTRO_ENCERRADO_BLOQUEIA'), 1) = 1 THEN 'BLOQUEIO' ELSE 'AVISO' END,
                   N'O centro de custo ' + CONVERT(NVARCHAR(20), c.CODIGO) + N' foi encerrado em ' + CONVERT(NVARCHAR(10), c.DT_ENCERRAMENTO, 103) + N'.', 'idCentroCusto'
            FROM CAD.Centro_Custo c
            WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND c.DT_ENCERRAMENTO <= @DtEmissao;

        -- mês fechado (só conta contábil; olha o mês novo e, na alteração, o atual)
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES))
               + N' está fechado para a empresa ' + ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) + N' (conta contábil).', 'dtCompetencia'
        FROM (SELECT @IdEmpresa AS EMP, @DtCompetencia AS MES, @IdPlanoConta AS PLANO
              UNION ALL SELECT @aEmpresa, @aCompetencia, @aPlano WHERE @Novo = 0) x
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = x.EMP AND m.MES = x.MES AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = x.PLANO AND pc.CONTABIL = 1
        INNER JOIN CAD.Empresa e      ON e.ID_EMPRESA = x.EMP
        ORDER BY m.MES;

        -- trava de datas (bloqueio, ou motivo para quem tem LANCAR_RETROATIVO)
        IF @MudouEmissao = 1 AND FIN.fn_FIN_Data_Recusa('EMISSAO', @DtEmissao) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_EMISSAO', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END, FIN.fn_FIN_Data_Recusa('EMISSAO', @DtEmissao), 'dtEmissao');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'DATA_VENCIMENTO', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
               N'Parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N': ' + FIN.fn_FIN_Data_Recusa('VENCIMENTO', x.DT_VENCIMENTO), 'parcelas'
        FROM #P x
        WHERE x.MUDOU = 1 AND FIN.fn_FIN_Data_Recusa('VENCIMENTO', x.DT_VENCIMENTO) <> N''
        ORDER BY x.NUMERO;

        -- data a confirmar (dentro do permitido, mas distante de hoje)
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_DATA_AVISO_DIAS'), 3);
        IF @MudouEmissao = 1 AND ABS(DATEDIFF(DAY, @Hoje, @DtEmissao)) > @N AND NOT EXISTS (SELECT 1 FROM #Regra WHERE CODIGO = 'DATA_EMISSAO')
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_CONFIRMAR', 'AVISO', N'Confirma a data de emissão ' + CONVERT(NVARCHAR(10), @DtEmissao, 103) + N'?', 'dtEmissao');
        IF NOT EXISTS (SELECT 1 FROM #Regra WHERE CODIGO IN ('DATA_VENCIMENTO', 'DATA_CONFIRMAR'))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'DATA_CONFIRMAR', 'AVISO',
                   N'Confirma o vencimento ' + CONVERT(NVARCHAR(10), x.DT_VENCIMENTO, 103) + N' (parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N', já passado)?', 'parcelas'
            FROM #P x
            WHERE x.MUDOU = 1 AND x.DT_VENCIMENTO < DATEADD(DAY, -@N, @Hoje)
            ORDER BY x.NUMERO;

        -- vencimento antes da emissão
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_VENC_ANTES_EMISSAO');
        IF @Nivel <> 'NAO'
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'VENC_ANTES_EMISSAO', @Nivel,
                   N'A parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N' vence em ' + CONVERT(NVARCHAR(10), x.DT_VENCIMENTO, 103)
                   + N', antes da emissão (' + CONVERT(NVARCHAR(10), @DtEmissao, 103) + N').', 'parcelas'
            FROM #P x
            WHERE (x.MUDOU = 1 OR @MudouEmissao = 1) AND x.DT_VENCIMENTO < @DtEmissao
            ORDER BY x.NUMERO;

        -- competência distante da emissão
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_COMPETENCIA_DISTANTE');
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_COMPETENCIA_MESES'), 3);
        SET @Meses = ABS(DATEDIFF(MONTH, @DtEmissao, @DtCompetencia));
        IF @Nivel <> 'NAO' AND (@MudouEmissao = 1 OR @MudouCompetencia = 1) AND @Meses > @N
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('COMPETENCIA_DISTANTE', @Nivel,
                    N'A competência ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(@DtCompetencia)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(@DtCompetencia))
                    + N' está a ' + CONVERT(NVARCHAR(5), @Meses) + N' meses da emissão.', 'dtCompetencia');

        -- mesmo parceiro e mesmo documento (só documento com número)
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO');
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL AND @Documento LIKE N'%[0-9]%' AND (@MudouDocumento = 1 OR @MudouPessoa = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT TOP 1 'DUPLIC_DOCUMENTO', @Nivel,
                   N'O documento ' + l.DOCUMENTO + N' deste parceiro já foi lançado (nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO)
                   + N', emissão ' + CONVERT(NVARCHAR(10), l.DT_EMISSAO, 103) + N', ' + SIS.fn_SIS_Formatar_Moeda(l.VALOR_TOTAL) + N').',
                   l.ID_LANCAMENTO, 'documento'
            FROM FIN.Lancamento l WITH (NOLOCK)
            WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
              AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
            ORDER BY l.DT_EMISSAO DESC, l.ID_LANCAMENTO DESC;

        -- possível duplicidade: mesmo parceiro, mesmo valor de parcela, vencimento próximo
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_VALOR');
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_DUPLIC_VALOR_DIAS'), 5);
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT TOP 1 'DUPLIC_VALOR', @Nivel,
                   N'Possível duplicidade: o lançamento nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO) + N' deste parceiro tem parcela de '
                   + SIS.fn_SIS_Formatar_Moeda(p.VALOR) + N' com vencimento em ' + CONVERT(NVARCHAR(10), p.DT_VENCIMENTO, 103) + N'.',
                   l.ID_LANCAMENTO, 'parcelas'
            FROM #P x
            INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.VALOR = x.VALOR AND p.SITUACAO <> 'CANCELADA'
                                                     AND p.DT_VENCIMENTO BETWEEN DATEADD(DAY, -@N, x.DT_VENCIMENTO) AND DATEADD(DAY, @N, x.DT_VENCIMENTO)
            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE (x.MUDOU = 1 OR @MudouPessoa = 1)
              AND l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
              AND NOT EXISTS (SELECT 1 FROM #Regra r WHERE r.CODIGO = 'DUPLIC_DOCUMENTO' AND r.ID_REFERENCIA = l.ID_LANCAMENTO)
            ORDER BY ABS(DATEDIFF(DAY, x.DT_VENCIMENTO, p.DT_VENCIMENTO)), l.ID_LANCAMENTO DESC;

        -- valor fora do padrão (média do mesmo parceiro e conta do plano)
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_VALOR_FORA_PADRAO');
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL AND @IdPlanoConta IS NOT NULL AND (@MudouValor = 1 OR @MudouPessoa = 1 OR @MudouPlano = 1)
        BEGIN
            SET @V     = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_VALOR_FORA_PADRAO_VEZES'), 3);
            SET @N     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_VALOR_FORA_PADRAO_MIN_HIST'), 3);
            SET @Meses = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_VALOR_FORA_PADRAO_MESES'), 12);
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'VALOR_FORA_PADRAO', @Nivel,
                   N'O valor ' + SIS.fn_SIS_Formatar_Moeda(@ValorTotal) + N' é ' + CONVERT(NVARCHAR(20), CAST(ROUND(@ValorTotal / NULLIF(h.MEDIA, 0), 1) AS DECIMAL(18,1)))
                   + N' vezes a média (' + SIS.fn_SIS_Formatar_Moeda(CAST(h.MEDIA AS DECIMAL(18,2))) + N') dos últimos ' + CONVERT(NVARCHAR(10), h.QTD)
                   + N' lançamentos deste parceiro nesta conta.', 'valorTotal'
            FROM (SELECT COUNT(*) AS QTD, AVG(l.VALOR_TOTAL) AS MEDIA
                  FROM FIN.Lancamento l WITH (NOLOCK)
                  WHERE l.ID_PESSOA = @IdPessoa AND l.ID_PLANO_CONTA = @IdPlanoConta AND l.TIPO = @Tipo
                    AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
                    AND l.DT_EMISSAO >= DATEADD(MONTH, -@Meses, @DtEmissao)
                    AND l.DT_EMISSAO <= @DtEmissao) h
            WHERE h.QTD >= @N AND h.MEDIA > 0 AND @ValorTotal > h.MEDIA * @V;
        END;

        -- parceiro sem o tipo Fornecedor / Cliente
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_PARCEIRO');
        IF @Nivel <> 'NAO' AND @MudouPessoa = 1 AND @MarcarTipoParceiro = 0
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0)))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('TIPO_PARCEIRO', @Nivel, N'O parceiro não está marcado como ' + CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END + N'.', 'idPessoa');

        -- conta de receita no a pagar, ou de despesa no a receber
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_CONTA');
        IF @Nivel <> 'NAO' AND @MudouPlano = 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'TIPO_CONTA', @Nivel,
                   N'A conta ' + CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO + N' é de ' + CASE v.TIPO WHEN 'RECEITA' THEN N'receita' ELSE N'despesa' END
                   + N' e o lançamento é a ' + CASE @Tipo WHEN 'P' THEN N'pagar.' ELSE N'receber.' END, 'idPlanoConta'
            FROM CAD.vw_CAD_Plano_Conta v
            WHERE v.ID_PLANO_CONTA = @IdPlanoConta AND ((@Tipo = 'P' AND v.TIPO = 'RECEITA') OR (@Tipo = 'R' AND v.TIPO = 'DESPESA'));

        ---------------------------------------------------------------------
        -- 5) Resultado das regras
        ---------------------------------------------------------------------
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
                   CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF (EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@MotivoRetroativo) < 5)
           OR EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Pendente = 0 THEN N'Nada a confirmar.'
                             WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@MotivoRetroativo) < 5
                                  THEN N'Data fora da trava de datas: informe o motivo para gravar.'
                             ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM,
                   @IdLancamento AS ID, @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- 6) Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @N = (SELECT COUNT(*) FROM #P);
        SELECT @IdTipoMarcar = t.ID_PARCEIRO_TIPO FROM CAD.Parceiro_Tipo t WHERE t.CODIGO = CASE @Tipo WHEN 'P' THEN 'FORNECEDOR' ELSE 'CLIENTE' END;
        SELECT @IdTipoNA = t.ID_PARCEIRO_TIPO FROM CAD.Parceiro_Tipo t WHERE t.CODIGO = 'NA';

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        -- duplicidade de documento conferida de novo com trava (regra 22)
        IF FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO') = 'BLOQUEIO' AND @IdPessoa IS NOT NULL AND @Documento LIKE N'%[0-9]%'
           AND (@MudouDocumento = 1 OR @MudouPessoa = 1)
           AND EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (UPDLOCK, HOLDLOCK)
                       WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
                         AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0))
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este documento deste parceiro acabou de ser lançado por outra pessoa.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @Novo = 1
        BEGIN
            INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, DOCUMENTO,
                                        DT_EMISSAO, DT_COMPETENCIA, HISTORICO, OBSERVACAO, VALOR_TOTAL, ORIGEM, SITUACAO, PREVISAO,
                                        INTEGRACAO, USUARIO_CRIACAO)
            VALUES (@Tipo, @IdEmpresa, @IdCentroCusto, @IdPessoa, @IdPlanoConta, @IdHistoricoPadrao, ISNULL(@Documento, N''),
                    @DtEmissao, @DtCompetencia, ISNULL(@Historico, N''), ISNULL(@Observacao, N''), ISNULL(@ValorTotal, 0), 'MANUAL', 'ATIVO',
                    ISNULL(@Previsao, 0), ISNULL(@Integracao, 'COMPLETA'), ISNULL(@Usuario, N'sistema'));
            SET @IdLancamento = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE l
               SET l.ID_EMPRESA = @IdEmpresa, l.ID_CENTRO_CUSTO = @IdCentroCusto, l.ID_PESSOA = @IdPessoa, l.ID_PLANO_CONTA = @IdPlanoConta,
                   l.ID_HISTORICO_PADRAO = @IdHistoricoPadrao, l.DOCUMENTO = ISNULL(@Documento, N''), l.DT_EMISSAO = @DtEmissao,
                   l.DT_COMPETENCIA = @DtCompetencia, l.HISTORICO = ISNULL(@Historico, N''), l.OBSERVACAO = ISNULL(@Observacao, N''),
                   l.VALOR_TOTAL = ISNULL(@ValorTotal, 0), l.PREVISAO = ISNULL(@Previsao, 0), l.INTEGRACAO = ISNULL(@Integracao, 'COMPLETA'),
                   l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento;

        -- R27a: dados de reajuste. A parcela que sai leva os dela; na que fica, nº, total e valor do
        -- contrato que eram os da parcela acompanham a mudança, enquanto não houve reajuste
        DELETE r
        FROM FIN.Parcela_Reajuste r
        INNER JOIN FIN.Parcela p ON p.ID_PARCELA = r.ID_PARCELA
        WHERE p.ID_LANCAMENTO = @IdLancamento
          AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA)
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA);

        UPDATE r
           SET r.NUMERO_PARCELA = CASE WHEN c.MESMO_NUMERO = 1 THEN x.NUMERO ELSE r.NUMERO_PARCELA END,
               r.QTD_PARCELAS   = CASE WHEN c.MESMO_NUMERO = 1 THEN @N ELSE r.QTD_PARCELAS END,
               r.VALOR_BASE     = CASE WHEN c.MESMO_VALOR = 1 THEN x.VALOR ELSE r.VALOR_BASE END,
               r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela_Reajuste r
        INNER JOIN FIN.Parcela p ON p.ID_PARCELA = r.ID_PARCELA
        INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA
        CROSS APPLY (SELECT CASE WHEN r.NUMERO_PARCELA = p.NUMERO AND r.QTD_PARCELAS = p.QTD_PARCELAS THEN 1 ELSE 0 END AS MESMO_NUMERO,
                            CASE WHEN r.VALOR_BASE = p.VALOR THEN 1 ELSE 0 END AS MESMO_VALOR) c
        WHERE r.ULTIMO_MES_INDICE IS NULL
          AND ((c.MESMO_NUMERO = 1 AND (p.NUMERO <> x.NUMERO OR p.QTD_PARCELAS <> @N)) OR (c.MESMO_VALOR = 1 AND p.VALOR <> x.VALOR));

        -- parcelas: retira as que saíram (sem baixa), acerta as que ficaram, inclui as novas
        DELETE p
        FROM FIN.Parcela p
        WHERE p.ID_LANCAMENTO = @IdLancamento
          AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA)
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA);

        UPDATE p
           SET p.NUMERO = x.NUMERO, p.QTD_PARCELAS = @N, p.DT_VENCIMENTO = x.DT_VENCIMENTO, p.VALOR = x.VALOR,
               p.ID_CONTA_PREVISTA = x.ID_CONTA_PREVISTA,
               p.SITUACAO = CASE WHEN p.SITUACAO = 'CANCELADA' THEN p.SITUACAO
                                 WHEN p.VALOR_BAIXADO = 0 THEN 'ABERTA'
                                 WHEN p.VALOR_BAIXADO >= x.VALOR THEN 'PAGA' ELSE 'PARCIAL' END,
               p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela p
        INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA
        WHERE p.NUMERO <> x.NUMERO OR p.QTD_PARCELAS <> @N OR p.DT_VENCIMENTO <> x.DT_VENCIMENTO OR p.VALOR <> x.VALOR
           OR ISNULL(p.ID_CONTA_PREVISTA, 0) <> ISNULL(x.ID_CONTA_PREVISTA, 0);

        INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR, SITUACAO, ID_CONTA_PREVISTA, USUARIO_CRIACAO)
        SELECT @IdLancamento, ISNULL(x.NUMERO, 1), @N, x.DT_VENCIMENTO, ISNULL(x.VALOR, 0), 'ABERTA', x.ID_CONTA_PREVISTA, ISNULL(@Usuario, N'sistema')
        FROM #P x
        WHERE x.ID_PARCELA IS NULL;

        -- marcar o tipo Fornecedor / Cliente no parceiro (resposta ao aviso)
        IF @MarcarTipoParceiro = 1 AND @IdPessoa IS NOT NULL AND @IdTipoMarcar IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0)))
        BEGIN
            UPDATE pt SET pt.ATIVO = 1, pt.DT_ALTERACAO = SYSDATETIME(), pt.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa_Tipo pt
            WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoMarcar AND pt.ATIVO = 0;

            INSERT INTO CAD.Pessoa_Tipo (ID_PESSOA, ID_PARCEIRO_TIPO, ATIVO, USUARIO_CRIACAO)
            SELECT @IdPessoa, @IdTipoMarcar, 1, ISNULL(@Usuario, N'sistema')
            WHERE NOT EXISTS (SELECT 1 FROM CAD.Pessoa_Tipo pt WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoMarcar);

            UPDATE pt SET pt.ATIVO = 0, pt.DT_ALTERACAO = SYSDATETIME(), pt.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa_Tipo pt
            WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoNA AND pt.ATIVO = 1;

            UPDATE p
               SET p.FORNECEDOR = CASE WHEN @Tipo = 'P' THEN 1 ELSE p.FORNECEDOR END,
                   p.CLIENTE    = CASE WHEN @Tipo = 'R' THEN 1 ELSE p.CLIENTE END,
                   p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa p
            WHERE p.ID_PESSOA = @IdPessoa;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            VALUES (N'FIN.Lancamento', @IdLancamento, 'TIPO_PARCEIRO', 'AVISO',
                    N'Tipo ' + CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END + N' marcado no parceiro.', N'', @IdUsuario, ISNULL(@Usuario, N'sistema'));
        END;

        -- avisos confirmados e motivo da trava de datas
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Lancamento', @IdLancamento, r.CODIGO, r.NIVEL, r.MENSAGEM,
               CASE WHEN r.NIVEL = 'MOTIVO' THEN ISNULL(@MotivoRetroativo, N'') ELSE N'' END, r.ID_REFERENCIA, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r
        WHERE r.NIVEL IN ('AVISO', 'MOTIVO');

        -- P02b2: mês gerado por ocorrência mensal com valor ou vencimento mudado à mão
        -- deixa de ser atualizado pelo "Atualiza valor" (decisão do Celso, 05/12/2026)
        IF @Novo = 0
            UPDATE g
               SET g.ALTERADO_MANUAL = 1, g.DT_ALTERACAO = SYSDATETIME(), g.USUARIO_ALTERACAO = ISNULL(@Usuario, N'sistema')
            FROM FIN.Ocorrencia_Geracao g
            WHERE g.ID_LANCAMENTO = @IdLancamento
              AND g.SITUACAO = 'ATIVA'
              AND g.ALTERADO_MANUAL = 0
              AND (   (SELECT COUNT(*) FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA') <> 1
                   OR EXISTS (SELECT 1 FROM FIN.Parcela p
                              WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA'
                                AND (p.VALOR <> g.VALOR_GERADO OR p.DT_VENCIMENTO <> g.DT_VENCIMENTO_GERADO)));

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Lançamento gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
               CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #P;
        DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o lançamento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

PRINT N'Pacote r27a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
