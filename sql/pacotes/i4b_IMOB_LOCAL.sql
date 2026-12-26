/*******************************************************************************
  Pacote      : I4b - tela da tabela de precos: ficha IMB-0006, preco em vigor na ficha da unidade, plano de todas as unidades, escolhas e indices para quem usa a tabela; banco continua 3.6
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 26/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote i4a ja rodado (banco 3.6).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/IMOB/I4b_Homologacao_Tela_Preco.sql, I4a, I2, I3a, I3b, 04e, 04f, P34a, P50b2a, P30, PF3, sql/local/Ligar_Todas_As_Telas_LOCAL.sql e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Empreendimento_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Tela Empreendimentos e escolha da obra nas telas de Imóveis: uma linha por obra,
                com a empresa do centro de custo e as unidades por situação (só as ativas).
                DT_LIMITE_ENTREGA = entrega prevista + carência. Não lista a lixeira.
                Permissão: VER em Empreendimentos, Unidades ou Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
    v1.1 (26/12/2026) - I4b: também para a tabela de preços.

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Listar]
    @IdUsuario     INT,
    @Situacao      VARCHAR(12) = NULL,
    @SomenteAtivos BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os empreendimentos.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT e.ID_EMPREENDIMENTO, e.NOME, e.TIPO, e.SITUACAO, e.ID_CENTRO_CUSTO, cc.CODIGO AS CENTRO_CODIGO, cc.DESCRICAO AS CENTRO_DESCRICAO,
               cc.ID_EMPRESA, em.RAZAO_SOCIAL AS EMPRESA_RAZAO_SOCIAL, em.NOME_FANTASIA AS EMPRESA_NOME_FANTASIA, em.CNPJ AS EMPRESA_CNPJ,
               e.CIDADE, e.UF, e.REGISTRO_INCORPORACAO, e.DT_INICIO, e.DT_ENTREGA_PREVISTA, e.CARENCIA_DIAS,
               DATEADD(DAY, ISNULL(e.CARENCIA_DIAS, 0), e.DT_ENTREGA_PREVISTA) AS DT_LIMITE_ENTREGA, e.DT_HABITE_SE, e.DT_ENTREGA, e.QTD_UNIDADES_PREVISTA,
               ISNULL(q.QTD, 0) AS QTD_UNIDADES, ISNULL(q.DISP, 0) AS QTD_DISPONIVEL, ISNULL(q.RES, 0) AS QTD_RESERVADA, ISNULL(q.VEND, 0) AS QTD_VENDIDA,
               ISNULL(q.PERM, 0) AS QTD_PERMUTADA, ISNULL(q.FORA, 0) AS QTD_FORA_VENDA,
               (SELECT COUNT(*) FROM IMOB.Vaga v WITH (NOLOCK) WHERE v.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND v.ATIVO = 1 AND v.DT_EXCLUSAO IS NULL) AS QTD_VAGAS,
               e.ATIVO, e.DT_CRIACAO, e.USUARIO_CRIACAO, e.DT_ALTERACAO, ISNULL(e.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Empreendimento e WITH (NOLOCK)
        INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO
        INNER JOIN CAD.Empresa em WITH (NOLOCK) ON em.ID_EMPRESA = cc.ID_EMPRESA
        LEFT  JOIN CAD.Indice io WITH (NOLOCK) ON io.ID_INDICE = e.ID_INDICE_OBRA
        LEFT  JOIN CAD.Indice ia WITH (NOLOCK) ON ia.ID_INDICE = e.ID_INDICE_APOS
        OUTER APPLY (SELECT COUNT(*) AS QTD,
                            SUM(CASE WHEN u.SITUACAO = 'DISPONIVEL' THEN 1 ELSE 0 END) AS DISP, SUM(CASE WHEN u.SITUACAO = 'RESERVADA' THEN 1 ELSE 0 END) AS RES,
                            SUM(CASE WHEN u.SITUACAO = 'VENDIDA' THEN 1 ELSE 0 END) AS VEND, SUM(CASE WHEN u.SITUACAO = 'PERMUTADA' THEN 1 ELSE 0 END) AS PERM,
                            SUM(CASE WHEN u.SITUACAO = 'FORA_VENDA' THEN 1 ELSE 0 END) AS FORA
                     FROM IMOB.Unidade u WITH (NOLOCK) WHERE u.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL) q
        WHERE e.DT_EXCLUSAO IS NULL
          AND (ISNULL(@Situacao, '') = '' OR e.SITUACAO = @Situacao)
          AND (ISNULL(@SomenteAtivos, 0) = 0 OR e.ATIVO = 1)
        ORDER BY e.ATIVO DESC, e.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os empreendimentos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Ficha de uma unidade: todos os campos, com as vagas dela, e o preço em vigor
                (vazio para quem não vê a tabela de preços e na unidade vendida ou permutada).
                Permissão: VER em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
    v1.1 (26/12/2026) - I4b: preço em vigor (PRECO, PRECO_MES_BASE, ID_TABELA_PRECO).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Obter @IdUsuario = 2, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Obter]
    @IdUsuario  INT,
    @IdUnidade  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as unidades.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WITH (NOLOCK) WHERE u.ID_UNIDADE = @IdUnidade)
            THROW 50001, N'Unidade não encontrada.', 1;

        SELECT u.*, p.PRECO, p.MES_BASE AS PRECO_MES_BASE, p.ID_TABELA_PRECO
        FROM IMOB.vw_IMOB_Unidade u WITH (NOLOCK)
        LEFT JOIN IMOB.vw_IMOB_Preco_Vigente p WITH (NOLOCK) ON p.ID_UNIDADE = u.ID_UNIDADE AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA')
                                                            AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 1
        WHERE u.ID_UNIDADE = @IdUnidade;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a unidade. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Preco_Plano_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Preco_Plano_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condição de pagamento da unidade em reais, pelo preço dela na tabela: a própria, se
                houver; senão, o modelo da obra. Sem condição: nenhuma linha. Sem reajuste.
                @IdUnidade vazio: todas as unidades com preço na tabela (impressão para o cliente).
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
    v1.1 (26/12/2026) - I4b: todas as unidades de uma vez e a coluna ID_UNIDADE.

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Preco_Plano_Listar @IdUsuario = 2, @IdTabela = 1, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Preco_Plano_Listar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @IdUnidade  INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Preco_Plano_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        IF @IdUnidade IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco_Item i WITH (NOLOCK) WHERE i.ID_TABELA_PRECO = @IdTabela AND i.ID_UNIDADE = @IdUnidade)
            THROW 50001, N'A unidade não tem preço nesta tabela.', 1;

        SELECT p.ORDEM, p.TIPO, p.TIPO_NOME, p.QTD_PARCELAS, p.PERCENTUAL, p.PRIMEIRO_MES, p.VALOR_PARCELA, p.VALOR_ULTIMA, p.VALOR_TOTAL, i.PRECO, c.PROPRIA AS CONDICAO_PROPRIA, i.ID_UNIDADE
        FROM IMOB.Tabela_Preco_Item i WITH (NOLOCK)
        CROSS APPLY (SELECT TOP 1 x.ID_CONDICAO, CAST(CASE WHEN x.ID_UNIDADE IS NULL THEN 0 ELSE 1 END AS BIT) AS PROPRIA
                     FROM IMOB.Condicao x WITH (NOLOCK) WHERE x.ID_TABELA_PRECO = @IdTabela AND (x.ID_UNIDADE = i.ID_UNIDADE OR x.ID_UNIDADE IS NULL)
                     ORDER BY CASE WHEN x.ID_UNIDADE IS NULL THEN 1 ELSE 0 END) c
        CROSS APPLY IMOB.fn_IMOB_Preco_Plano(i.PRECO, c.ID_CONDICAO) p
        WHERE i.ID_TABELA_PRECO = @IdTabela AND (@IdUnidade IS NULL OR i.ID_UNIDADE = @IdUnidade)
        ORDER BY i.ID_UNIDADE, p.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível calcular a condição de pagamento. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Reajustar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Reajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Cria o rascunho da próxima tabela a partir da que está em vigor (regra 4 do desenho).
                @SomenteConferir = 1 (padrão): só a prévia, sem gravar.
                @Tipo: INDICE (número do @MesAte ÷ número do @MesDe; vazios = mês-base novo e o da
                tabela em vigor; índice vazio = o da obra), PERCENTUAL (@Percentual, negativo reduz) ou
                DIGITADO (@Precos: [{"idUnidade": 1, "preco": 450000.00}]; quem não vem mantém o preço).
                @Precos NULL = cópia, para digitar no rascunho; pode nascer sem preços, quando tudo o que
                estava na tabela em vigor já foi vendido e a obra tem unidades novas.
                Vendida, permutada e desativada não entram. A reservada mantém o preço, salvo com o
                parâmetro IMOB_REAJUSTE_RESERVADA = S ou preço digitado para ela.
                Leva uma cópia das condições de pagamento. A tabela em vigor não muda: a nova só vale
                depois da IMOB_Tabela_Preco_Vigorar.
                Permissão: INCLUIR em IMOB_TABELA_PRECO.
                Devolve SUCESSO, MENSAGEM, ID, QTD, FATOR, TOTAL_ANTES, TOTAL_DEPOIS e ITENS (JSON).

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
    v1.1 (26/12/2026) - I4b: DIGITADO sem @Precos copia a tabela em vigor.

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Reajustar @IdUsuario = 2, @IdEmpreendimento = 1, @MesBase = '2026-12-01', @Tipo = 'PERCENTUAL', @Percentual = 2.5;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Reajustar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT,
    @MesBase           DATE,
    @Tipo              VARCHAR(10),
    @IdIndice          INT             = NULL,
    @MesDe             DATE            = NULL,
    @MesAte            DATE            = NULL,
    @Percentual        DECIMAL(9,4)    = NULL,
    @Precos            NVARCHAR(MAX)   = NULL,
    @Arredondamento    DECIMAL(9,2)    = NULL,
    @Observacao        NVARCHAR(1000)  = NULL,
    @SomenteConferir   BIT             = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Reajustar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @IdTabela INT, @Vigente INT, @MesVigente DATE, @NumeroDe DECIMAL(18,6), @NumeroAte DECIMAL(18,6), @Fator DECIMAL(18,8), @Casas INT, @IdLote BIGINT, @Descricao NVARCHAR(400);
    DECLARE @Qtd INT = 0, @Antes DECIMAL(18,2) = 0, @Depois DECIMAL(18,2) = 0, @Itens NVARCHAR(MAX) = N'[]', @IndiceCodigo VARCHAR(20);
    DECLARE @ReajustaReservada BIT = SIS.fn_SIS_Parametro_SN('IMOB_REAJUSTE_RESERVADA');
    DECLARE @P TABLE (ID_UNIDADE INT NULL, TEXTO NVARCHAR(50) NULL, PRECO DECIMAL(18,2) NULL);
    DECLARE @I TABLE (ID_UNIDADE INT NOT NULL PRIMARY KEY, NOME NVARCHAR(40) NOT NULL, SITUACAO VARCHAR(12) NOT NULL, ANTES DECIMAL(18,2) NULL, DEPOIS DECIMAL(18,2) NOT NULL, ORIGEM VARCHAR(10) NOT NULL);

    BEGIN TRY
        SET @Tipo = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @MesBase = DATEFROMPARTS(YEAR(@MesBase), MONTH(@MesBase), 1);
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @Arredondamento = COALESCE(@Arredondamento, NULLIF(SIS.fn_SIS_Parametro_Decimal('IMOB_PRECO_ARREDONDAMENTO'), 0), 0.01);
        SET @Casas = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        IF @Casas NOT BETWEEN 4 AND 8 SET @Casas = 8;
        IF @Tipo = 'DIGITADO' AND ISJSON(@Precos) = 1
            INSERT INTO @P (ID_UNIDADE, TEXTO, PRECO)
            SELECT TRY_CONVERT(INT, JSON_VALUE(j.value, '$.idUnidade')), ISNULL(JSON_VALUE(j.value, '$.preco'), N''), TRY_CONVERT(DECIMAL(18,2), JSON_VALUE(j.value, '$.preco'))
            FROM OPENJSON(@Precos) j WHERE j.type = 5;

        BEGIN TRANSACTION;
        SELECT @IdIndice = CASE WHEN @Tipo = 'INDICE' THEN ISNULL(@IdIndice, e.ID_INDICE_OBRA) END FROM IMOB.Empreendimento e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento;
        SELECT @Vigente = t.ID_TABELA_PRECO, @MesVigente = t.MES_BASE FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.SITUACAO = 'VIGENTE';
        IF @Tipo = 'INDICE'
        BEGIN
            SET @MesDe  = ISNULL(DATEFROMPARTS(YEAR(@MesDe), MONTH(@MesDe), 1), @MesVigente);
            SET @MesAte = ISNULL(DATEFROMPARTS(YEAR(@MesAte), MONTH(@MesAte), 1), @MesBase);
            SELECT @IndiceCodigo = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice AND i.ATIVO = 1;
            SET @NumeroDe  = CAD.fn_CAD_Indice_Numero(@IndiceCodigo, @MesDe);
            SET @NumeroAte = CAD.fn_CAD_Indice_Numero(@IndiceCodigo, @MesAte);
            SET @Fator = CAST(ROUND(@NumeroAte / NULLIF(@NumeroDe, 0), @Casas) AS DECIMAL(18,8));
        END
        ELSE
            SELECT @MesDe = NULL, @MesAte = NULL, @Fator = CASE WHEN @Tipo = 'PERCENTUAL' THEN CAST(1 + @Percentual / 100 AS DECIMAL(18,8)) END;
        IF @Tipo <> 'PERCENTUAL' SET @Percentual = NULL;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'INCLUIR') = 0 THEN N'Você não tem permissão para reajustar tabelas de preços.'
            WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
            WHEN @Vigente IS NULL THEN N'A obra não tem tabela em vigor para reajustar: crie a primeira.'
            WHEN EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.SITUACAO = 'RASCUNHO') THEN N'A obra já tem uma tabela em rascunho: termine ou descarte antes.'
            WHEN @MesBase IS NULL THEN N'Informe o mês-base da tabela.'
            WHEN @MesBase < '2000-01-01' OR @MesBase > DATEADD(MONTH, 12, SYSDATETIME()) THEN N'Confira o mês-base: está fora do esperado.'
            WHEN @Tipo NOT IN ('INDICE', 'PERCENTUAL', 'DIGITADO') THEN N'Escolha o reajuste: por índice, por percentual ou preços digitados.'
            WHEN @Arredondamento < 0.01 THEN N'O arredondamento tem de ser de pelo menos um centavo.'
            WHEN @Tipo = 'PERCENTUAL' AND ISNULL(@Percentual, 0) = 0 THEN N'Informe o percentual do reajuste.'
            WHEN @Tipo = 'PERCENTUAL' AND @Percentual <= -100 THEN N'O percentual não pode zerar o preço.'
            WHEN @Tipo = 'INDICE' AND @IndiceCodigo IS NULL THEN N'Escolha o índice do reajuste (a ficha da obra não tem índice, ou ele está desativado).'
            WHEN @Tipo = 'INDICE' AND @MesAte <= @MesDe THEN N'O mês final do índice tem de ser depois do inicial (' + RIGHT(CONVERT(NVARCHAR(10), @MesDe, 103), 7) + N').'
            WHEN @Tipo = 'INDICE' AND (@NumeroDe IS NULL OR @NumeroAte IS NULL) THEN N'O ' + CONVERT(NVARCHAR(20), @IndiceCodigo) + N' de ' + RIGHT(CONVERT(NVARCHAR(10), CASE WHEN @NumeroDe IS NULL THEN @MesDe ELSE @MesAte END, 103), 7) + N' não está cadastrado (Cadastros › Índices).'
            WHEN @Tipo = 'DIGITADO' AND @Precos IS NOT NULL AND NOT EXISTS (SELECT 1 FROM @P) THEN N'Informe o preço de pelo menos uma unidade.'
            WHEN EXISTS (SELECT 1 FROM @P p GROUP BY p.ID_UNIDADE HAVING COUNT(*) > 1) THEN N'Há unidade repetida na lista de preços.'
            WHEN EXISTS (SELECT 1 FROM @P p WHERE (p.TEXTO IS NOT NULL AND ISNULL(p.PRECO, 0) <= 0)) THEN N'O preço tem de ser um valor maior que zero.'
            WHEN EXISTS (SELECT 1 FROM @P p WHERE NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = p.ID_UNIDADE AND u.ID_EMPREENDIMENTO = @IdEmpreendimento AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL))
                 THEN N'Há unidade que não é desta obra ou está desativada.'
            WHEN EXISTS (SELECT 1 FROM @P p INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = p.ID_UNIDADE WHERE u.SITUACAO IN ('VENDIDA', 'PERMUTADA')) THEN N'Unidade vendida ou permutada não entra na tabela de preços.'
            ELSE N'' END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Cálculo';
            INSERT INTO @I (ID_UNIDADE, NOME, SITUACAO, ANTES, DEPOIS, ORIGEM)
            SELECT u.ID_UNIDADE, IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO), u.SITUACAO, a.PRECO,
                   CASE WHEN x.ORIGEM = 'REAJUSTE' THEN IMOB.fn_IMOB_Preco_Arredondar(a.PRECO * @Fator, @Arredondamento) WHEN x.ORIGEM = 'DIGITADO' THEN p.PRECO ELSE a.PRECO END, x.ORIGEM
            FROM IMOB.Unidade u
            LEFT JOIN IMOB.Tabela_Preco_Item a ON a.ID_TABELA_PRECO = @Vigente AND a.ID_UNIDADE = u.ID_UNIDADE
            LEFT JOIN @P p ON p.ID_UNIDADE = u.ID_UNIDADE
            CROSS APPLY (SELECT CASE WHEN p.PRECO <> ISNULL(a.PRECO, 0) THEN 'DIGITADO' WHEN @Tipo = 'DIGITADO' OR (u.SITUACAO = 'RESERVADA' AND @ReajustaReservada = 0) THEN 'MANTIDO' ELSE 'REAJUSTE' END AS ORIGEM) x
            WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA')
              AND (a.PRECO IS NOT NULL OR p.PRECO IS NOT NULL);
            SELECT @Qtd = COUNT(*), @Antes = ISNULL(SUM(i.ANTES), 0), @Depois = ISNULL(SUM(i.DEPOIS), 0) FROM @I i;
            SET @Recusa = CASE WHEN @Qtd = 0 AND NOT (@Tipo = 'DIGITADO' AND @Precos IS NULL) THEN N'Nenhuma unidade da tabela em vigor continua à venda.'
                               WHEN EXISTS (SELECT 1 FROM @I i WHERE i.DEPOIS <= 0) THEN N'O reajuste zera o preço de alguma unidade: confira o percentual e o arredondamento.' ELSE N'' END;
        END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
            RETURN;
        END;
        SET @Itens = ISNULL((SELECT i.ID_UNIDADE AS idUnidade, i.NOME AS nome, i.SITUACAO AS situacao, i.ANTES AS antes, i.DEPOIS AS depois,
                                    CAST((i.DEPOIS - i.ANTES) * 100 / NULLIF(i.ANTES, 0) AS DECIMAL(12,4)) AS variacao, i.ORIGEM AS origem
                             FROM @I i INNER JOIN IMOB.vw_IMOB_Unidade u ON u.ID_UNIDADE = i.ID_UNIDADE
                             ORDER BY u.BLOCO_ORDEM, u.BLOCO, u.PAVIMENTO, u.TIPO, TRY_CONVERT(INT, u.NUMERO), u.NUMERO FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        IF @SomenteConferir = 1
        BEGIN
            COMMIT TRANSACTION;   -- só a prévia
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia de ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidade(s). Nada foi gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Descricao = LEFT(N'Tabela de preços ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N': ' + (SELECT e.NOME FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento), 400);
        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'IMOB_TABELA_PRECO', @Descricao = @Descricao, @TabelaReferencia = N'IMOB.Empreendimento', @IdReferencia = @IdEmpreendimento, @IdLote = @IdLote OUTPUT;
        INSERT INTO IMOB.Tabela_Preco (ID_EMPREENDIMENTO, MES_BASE, ORIGEM, ID_TABELA_ANTERIOR, ID_INDICE, INDICE_MES_DE, INDICE_MES_ATE, INDICE_NUMERO_DE, INDICE_NUMERO_ATE, PERCENTUAL, FATOR, ARREDONDAMENTO, OBSERVACAO, ID_LOTE, USUARIO_CRIACAO)
        VALUES (@IdEmpreendimento, @MesBase, @Tipo, @Vigente, @IdIndice, @MesDe, @MesAte, @NumeroDe, @NumeroAte, @Percentual, @Fator, @Arredondamento, @Observacao, @IdLote, @Usuario);
        SET @IdTabela = SCOPE_IDENTITY();
        INSERT INTO IMOB.Tabela_Preco_Item (ID_TABELA_PRECO, ID_UNIDADE, PRECO, PRECO_ANTERIOR, ORIGEM_PRECO, USUARIO_CRIACAO)
        SELECT @IdTabela, i.ID_UNIDADE, i.DEPOIS, i.ANTES, i.ORIGEM, @Usuario FROM @I i ORDER BY i.ID_UNIDADE;
        INSERT INTO IMOB.Condicao (ID_TABELA_PRECO, ID_UNIDADE, OBSERVACAO, USUARIO_CRIACAO)
        SELECT @IdTabela, c.ID_UNIDADE, c.OBSERVACAO, @Usuario FROM IMOB.Condicao c
        WHERE c.ID_TABELA_PRECO = @Vigente AND (c.ID_UNIDADE IS NULL OR EXISTS (SELECT 1 FROM @I i WHERE i.ID_UNIDADE = c.ID_UNIDADE));
        INSERT INTO IMOB.Condicao_Item (ID_CONDICAO, ORDEM, TIPO, QTD_PARCELAS, PERCENTUAL, PRIMEIRO_MES, USUARIO_CRIACAO)
        SELECT n.ID_CONDICAO, ci.ORDEM, ci.TIPO, ci.QTD_PARCELAS, ci.PERCENTUAL, ci.PRIMEIRO_MES, @Usuario
        FROM IMOB.Condicao n
        INNER JOIN IMOB.Condicao c ON c.ID_TABELA_PRECO = @Vigente AND ISNULL(c.ID_UNIDADE, 0) = ISNULL(n.ID_UNIDADE, 0)
        INNER JOIN IMOB.Condicao_Item ci ON ci.ID_CONDICAO = c.ID_CONDICAO
        WHERE n.ID_TABELA_PRECO = @IdTabela;
        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Tabela de ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N' criada em rascunho, com ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidade(s). Confira e ponha em vigor.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Outra pessoa acabou de criar uma tabela em rascunho para esta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível reajustar a tabela de preços. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.CAD_Seletor_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[CAD_Seletor_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Fonte única das escolhas com busca (componente js/seletor.js) de
                conta do plano (@Tipo = 'PLANO'), centro de custo ('CENTRO') e
                conta bancária ('CONTA'). Só registros ativos e fora da lixeira;
                a busca olha código/número e descrição (sem acento, qualquer parte)
                e, no plano, também o grupo e o subgrupo. @IdEmpresa filtra centros
                e contas; @IdAtual sempre volta (mesmo inativo), para a ficha mostrar
                o valor já gravado. No máximo SELETOR_LIMITE linhas.
                Permissão: VER em qualquer tela que usa essas escolhas (cadastros
                de parceiro, empresa, centro, plano, conta; o FIN entra na 04f).
                Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04e, seletor com busca aprovado pelo Celso).
    v1.1 (25/11/2026) - Etapa 04f: escolhas PESSOA (parceiro; @Filtro =
                        código do tipo, ex.: FORNECEDOR, que aparece primeiro,
                        sem esconder os demais) e HISTORICO (histórico padrão
                        do financeiro); quem vê Contas a pagar ou a receber
                        também usa as escolhas.
    v1.2 (25/12/2026) - I3a: no CENTRO, @Filtro = tipo do centro (ex.: OBRA) e só
                        mostra os desse tipo; quem vê Imóveis também usa as escolhas.
    v1.3 (26/12/2026) - I4b: também quem vê a tabela de preços.

  Homologação (LOCAL):
    -- EXEC CAD.CAD_Seletor_Listar @IdUsuario = 2, @Tipo = 'PLANO', @Busca = N'cimento';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Seletor_Listar]
    @IdUsuario  INT,
    @Tipo       VARCHAR(10),
    @Busca      NVARCHAR(100) = NULL,
    @IdEmpresa  INT           = NULL,
    @IdAtual    INT           = NULL,
    @Filtro     VARCHAR(20)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[CAD].[CAD_Seletor_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Limite     INT;
    DECLARE @Termo      NVARCHAR(102);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_PESSOA', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_EMPRESA', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_CENTRO_CUSTO', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_PLANO_CONTA', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONTA', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver estas escolhas.', 1;
        SET @Tipo = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        IF @Tipo NOT IN ('PLANO', 'CENTRO', 'CONTA', 'PESSOA', 'HISTORICO')
            THROW 50001, N'Escolha inválida.', 1;

        SET @Limite = ISNULL(SIS.fn_SIS_Parametro_Inteiro('SELETOR_LIMITE'), 50);
        IF @Limite NOT BETWEEN 10 AND 500 SET @Limite = 50;
        SET @Busca = LTRIM(RTRIM(ISNULL(@Busca, N'')));
        SET @Termo = N'%' + REPLACE(REPLACE(REPLACE(@Busca, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';

        SET @EtapaAtual = 'Consulta';
        IF @Tipo = 'PLANO'
            SELECT TOP (@Limite) v.ID, v.CODIGO, v.DESCRICAO, v.COMPLEMENTO, v.ATIVO
            FROM (SELECT v.ID_PLANO_CONTA AS ID, v.CODIGO, v.DESCRICAO, v.GRUPO_DESCRICAO + N' › ' + v.SUBGRUPO_DESCRICAO AS COMPLEMENTO,
                         v.ATIVO_EFETIVO AS ATIVO, v.ORDEM_ARVORE
                  FROM CAD.vw_CAD_Plano_Conta v WITH (NOLOCK)
                  INNER JOIN CAD.Plano_Conta pc WITH (NOLOCK) ON pc.ID_PLANO_CONTA = v.ID_PLANO_CONTA
                  WHERE pc.DT_EXCLUSAO IS NULL
                    AND (v.ID_PLANO_CONTA = @IdAtual
                         OR (v.ATIVO_EFETIVO = 1
                             AND (@Busca = N'' OR v.DESCRICAO COLLATE Latin1_General_CI_AI LIKE @Termo
                                  OR v.SUBGRUPO_DESCRICAO COLLATE Latin1_General_CI_AI LIKE @Termo OR v.GRUPO_DESCRICAO COLLATE Latin1_General_CI_AI LIKE @Termo
                                  OR v.CODIGO LIKE @Busca + '%')))
                 ) v
            ORDER BY CASE WHEN v.ID = @IdAtual THEN 0 ELSE 1 END, v.ORDEM_ARVORE;
        ELSE IF @Tipo = 'CENTRO'
            SELECT TOP (@Limite) cc.ID_CENTRO_CUSTO AS ID, cc.CODIGO, cc.DESCRICAO,
                   ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)
                     + CASE WHEN cc.DT_ENCERRAMENTO <= CONVERT(DATE, SYSDATETIME()) THEN N' · encerrado em ' + CONVERT(NVARCHAR(10), cc.DT_ENCERRAMENTO, 103) ELSE N'' END AS COMPLEMENTO,
                   cc.ATIVO
            FROM CAD.Centro_Custo cc WITH (NOLOCK)
            INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = cc.ID_EMPRESA
            WHERE cc.DT_EXCLUSAO IS NULL
              AND (cc.ID_CENTRO_CUSTO = @IdAtual
                   OR (cc.ATIVO = 1 AND (@IdEmpresa IS NULL OR cc.ID_EMPRESA = @IdEmpresa)
                       AND (ISNULL(@Filtro, '') = '' OR cc.TIPO = @Filtro)
                       AND (@Busca = N'' OR cc.DESCRICAO COLLATE Latin1_General_CI_AI LIKE @Termo OR cc.CODIGO LIKE @Busca + '%')))
            ORDER BY CASE WHEN cc.ID_CENTRO_CUSTO = @IdAtual THEN 0 ELSE 1 END, cc.CODIGO;
        ELSE IF @Tipo = 'PESSOA'
            SELECT TOP (@Limite) p.ID_PESSOA AS ID,
                   CAST(CASE WHEN p.CPF_CNPJ = '' THEN '' ELSE SIS.fn_SIS_Mascarar_CPF_CNPJ(p.CPF_CNPJ, 0) END AS VARCHAR(20)) AS CODIGO,
                   p.NOME AS DESCRICAO,
                   ISNULL(STUFF((SELECT N', ' + t.DESCRICAO FROM CAD.Pessoa_Tipo x WITH (NOLOCK)
                                 INNER JOIN CAD.Parceiro_Tipo t WITH (NOLOCK) ON t.ID_PARCEIRO_TIPO = x.ID_PARCEIRO_TIPO
                                 WHERE x.ID_PESSOA = p.ID_PESSOA AND x.ATIVO = 1 ORDER BY t.ORDEM FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'')
                     + CASE WHEN p.NOME_FANTASIA <> N'' AND p.NOME_FANTASIA <> p.NOME THEN N' · ' + p.NOME_FANTASIA ELSE N'' END AS COMPLEMENTO,
                   p.ATIVO
            FROM CAD.Pessoa p WITH (NOLOCK)
            WHERE p.DT_EXCLUSAO IS NULL
              AND (p.ID_PESSOA = @IdAtual
                   OR (p.ATIVO = 1
                       AND (@Busca = N'' OR p.NOME COLLATE Latin1_General_CI_AI LIKE @Termo OR p.NOME_FANTASIA COLLATE Latin1_General_CI_AI LIKE @Termo
                            OR (LEN(CAD.fn_CAD_Somente_Digitos(@Busca)) >= 3 AND p.CPF_CNPJ LIKE CAD.fn_CAD_Somente_Digitos(@Busca) + '%'))))
            ORDER BY CASE WHEN p.ID_PESSOA = @IdAtual THEN 0 ELSE 1 END,
                     CASE WHEN ISNULL(@Filtro, '') <> '' AND EXISTS (SELECT 1 FROM CAD.Pessoa_Tipo x WITH (NOLOCK)
                                                                    INNER JOIN CAD.Parceiro_Tipo t WITH (NOLOCK) ON t.ID_PARCEIRO_TIPO = x.ID_PARCEIRO_TIPO
                                                                    WHERE x.ID_PESSOA = p.ID_PESSOA AND x.ATIVO = 1 AND t.CODIGO = @Filtro) THEN 0 ELSE 1 END,
                     p.NOME;
        ELSE IF @Tipo = 'HISTORICO'
            SELECT TOP (@Limite) h.ID_HISTORICO_PADRAO AS ID, CAST(h.ID_HISTORICO_PADRAO AS VARCHAR(20)) AS CODIGO, h.DESCRICAO,
                   CAST(N'' AS NVARCHAR(200)) AS COMPLEMENTO, h.ATIVO
            FROM FIN.Historico_Padrao h WITH (NOLOCK)
            WHERE h.ID_HISTORICO_PADRAO = @IdAtual
               OR (h.ATIVO = 1 AND (@Busca = N'' OR h.DESCRICAO COLLATE Latin1_General_CI_AI LIKE @Termo))
            ORDER BY CASE WHEN h.ID_HISTORICO_PADRAO = @IdAtual THEN 0 ELSE 1 END, h.DESCRICAO;
        ELSE
            SELECT TOP (@Limite) c.ID_CONTA AS ID, CAST(c.ID_CONTA AS VARCHAR(20)) AS CODIGO, c.DESCRICAO,
                   ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)
                     + CASE WHEN c.NUMERO <> '' THEN N' · ag. ' + c.AGENCIA + N' c/c ' + c.NUMERO + CASE WHEN c.NUMERO_DV <> '' THEN N'-' + c.NUMERO_DV ELSE N'' END ELSE N'' END AS COMPLEMENTO,
                   c.ATIVO
            FROM BANCO.Conta c WITH (NOLOCK)
            INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
            WHERE c.DT_EXCLUSAO IS NULL
              AND (c.ID_CONTA = @IdAtual
                   OR (c.ATIVO = 1 AND (@IdEmpresa IS NULL OR c.ID_EMPRESA = @IdEmpresa)
                       AND (@Busca = N'' OR c.DESCRICAO COLLATE Latin1_General_CI_AI LIKE @Termo OR c.NUMERO LIKE @Busca + '%')))
            ORDER BY CASE WHEN c.ID_CONTA = @IdAtual THEN 0 ELSE 1 END, e.RAZAO_SOCIAL, c.ORDEM, c.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a lista. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.CAD_Indice_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[CAD_Indice_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Índices de reajuste ativos (P33a3, telas Índices e Reajuste):
                código, nome, fonte, casas do cálculo, o último mês cadastrado e
                o número-índice dele, e o próximo mês que falta.
                Permissão: VER em CAD_INDICE, FIN_REAJUSTE, IMOB_EMPREENDIMENTO ou
                IMOB_TABELA_PRECO.
                Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a3).
    v1.1 (25/12/2026) - I3a: também para a ficha do empreendimento.
    v1.2 (26/12/2026) - I4b: também para a tabela de preços.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Indice_Listar]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[CAD].[CAD_Indice_Listar]';
    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_INDICE', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os índices.', 1;

        SELECT i.ID_INDICE, i.CODIGO, i.NOME, i.FONTE, i.CASAS_CALCULO, i.OBSERVACAO,
               u.MES AS ULTIMO_MES, u.NUMERO_INDICE AS ULTIMO_NUMERO, u.ORIGEM AS ULTIMA_ORIGEM,
               CASE WHEN u.MES IS NULL THEN NULL ELSE DATEADD(MONTH, 1, u.MES) END AS PROXIMO_MES,
               (SELECT COUNT(*) FROM FIN.Parcela_Reajuste r WITH (NOLOCK) WHERE r.ID_INDICE = i.ID_INDICE AND r.SOFRE_REAJUSTE = 1) AS QTD_PARCELAS
        FROM CAD.Indice i WITH (NOLOCK)
        OUTER APPLY (SELECT TOP (1) v.MES, v.NUMERO_INDICE, v.ORIGEM FROM CAD.Indice_Valor v WITH (NOLOCK)
                     WHERE v.ID_INDICE = i.ID_INDICE ORDER BY v.MES DESC) u
        WHERE i.ATIVO = 1
        ORDER BY i.ID_INDICE;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os índices. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Codigo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do código curto das telas (P34)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 07/12/2026
  Descrição   : Fonte ÚNICA do código curto de cada tela e ficha (prefixo do
                módulo + 4 dígitos, ex.: FIN-0036), pedido P34 do Celso, para
                os usuários se referirem a uma tela ("ponha um filtro de data
                na FIN-0008") e abrirem a tela pela busca do topo, como a
                transação do SAP.
                Regras:
                  - o código é FIXO: uma vez dado, nunca muda nem é
                    reaproveitado (tela ou ficha que sair fica desativada e
                    continua com ele); por isso a carga só preenche o que está
                    vazio e PARA com erro se o banco tiver outro código;
                  - numeração por módulo, na ordem do menu, com a ficha logo
                    depois da sua lista; tela nova recebe o próximo número
                    livre do módulo (o teste P34a mostra qual é);
                  - TODA tela nova (SIS.Item TIPO = 'TELA') e toda ficha nova
                    entram AQUI, no mesmo pacote que cria a tela: a
                    conferência do fim para a instalação se faltar código.
                Prefixos (SIS.Modulo.PREFIXO_TELA, só preenche vazio): CAD,
                IMB, VEN, FIN, COM, BCO (BANCO, decisão do Celso 07/12/2026),
                COB, OBR, GER, SIS.
                A tela MIG_CASOS só existe onde a migração roda; o código dela
                também é dado pela Carga_MIG_Tela_Casos (v1.1).
                No MASTER, vai depois de todas as cargas de telas (montar_master,
                ESPECIAL 9.8).

  Changelog:
    v1.0 (07/12/2026) - Criação (P34a).
    v1.1 (13/12/2026) - P39b: FIN_CUSTO = FIN-0011.
    v1.2 (13/12/2026) - P44b: FIN_NOTAS_FISCAIS = FIN-0012.
    v1.3 (13/12/2026) - P44e: ficha Valor atualizado das parcelas = FIN-0013.
    v1.4 (19/12/2026) - R16: FIN_RECEITAS_RECEBIDAS = FIN-0014.
    v1.5 (19/12/2026) - R10: FIN_APLICACOES = FIN-0015.
    P31a (24/12/2026) - FIN_FECHAMENTO = FIN-0016.
    P25a (24/12/2026) - FIN_CONFERENCIA = FIN-0017.
    P09a (24/12/2026) - FIN_CREDITO = FIN-0018.
    v1.6 (22/12/2026) - B1a: COBR_BOLETO = COB-0001 e COBR_CONVENIO = COB-0002.
    v1.7 (25/12/2026) - I2: IMOB_EMPREENDIMENTO = IMB-0001 e IMOB_UNIDADE = IMB-0003.
    v1.8 (25/12/2026) - I3a: ficha do empreendimento = IMB-0002.
    v1.9 (26/12/2026) - I3b: ficha da unidade = IMB-0004.
    v2.0 (26/12/2026) - I4a: IMOB_TABELA_PRECO = IMB-0005.
    v2.1 (26/12/2026) - I4b: ficha da tabela de preços = IMB-0006.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Prefixo das telas de cada módulo (só preenche o que está vazio). */
UPDATE m
   SET m.PREFIXO_TELA      = v.PREFIXO,
       m.DT_ALTERACAO      = SYSDATETIME(),
       m.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Modulo m
INNER JOIN (VALUES (CAST('CAD' AS VARCHAR(10)), CAST('CAD' AS VARCHAR(5))),
                   ('IMOB', 'IMB'), ('VENDA', 'VEN'), ('FIN', 'FIN'), ('COMP', 'COM'),
                   ('BANCO', 'BCO'), ('COBR', 'COB'), ('OBRA', 'OBR'), ('GER', 'GER'), ('SIS', 'SIS')
           ) v (MODULO, PREFIXO) ON v.MODULO = m.CODIGO
WHERE m.PREFIXO_TELA = '';
GO

/* 2. Telas do menu. */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Tela;
SELECT v.CODIGO, v.CODIGO_CURTO
INTO #Tela
FROM (VALUES
        -- Cadastros
        (CAST('CAD_EMPRESA' AS VARCHAR(40)), CAST('CAD-0001' AS VARCHAR(10))),
        ('CAD_PESSOA',          'CAD-0003'),
        ('CAD_PARCEIRO_TIPO',   'CAD-0005'),
        ('CAD_CENTRO_CUSTO',    'CAD-0006'),
        ('CAD_PLANO_CONTA',     'CAD-0008'),
        ('CAD_FERIADO',         'CAD-0009'),
        ('CAD_INDICE',          'CAD-0010'),
        -- Imóveis (IMB-0002 e IMB-0004: fichas da obra e da unidade, nas I3a e I3b)
        ('IMOB_EMPREENDIMENTO', 'IMB-0001'),
        ('IMOB_UNIDADE',        'IMB-0003'),
        ('IMOB_TABELA_PRECO',   'IMB-0005'),
        -- Financeiro
        ('FIN_AGENDA',          'FIN-0001'),
        ('FIN_PAGAR',           'FIN-0002'),
        ('FIN_RECEBER',         'FIN-0003'),
        ('FIN_OCORRENCIA',      'FIN-0005'),
        ('FIN_REAJUSTE',        'FIN-0007'),
        ('FIN_LIVRO_CAIXA',     'FIN-0008'),
        ('FIN_PENDENCIA_TIPO',  'FIN-0009'),
        ('FIN_ARQUIVO_MORTO',   'FIN-0010'),
        ('FIN_CUSTO',           'FIN-0011'),
        ('FIN_NOTAS_FISCAIS',   'FIN-0012'),
        ('FIN_RECEITAS_RECEBIDAS', 'FIN-0014'),
        ('FIN_APLICACOES',      'FIN-0015'),
        ('FIN_FECHAMENTO',      'FIN-0016'),
        ('FIN_CONFERENCIA',     'FIN-0017'),
        ('FIN_CREDITO',         'FIN-0018'),
        -- Bancos
        ('BANCO_CONTA',         'BCO-0001'),
        ('BANCO_BANCO',         'BCO-0003'),
        ('BANCO_TRANSFERENCIA', 'BCO-0004'),
        ('BANCO_EXTRATO',       'BCO-0005'),
        ('BANCO_CAIXA',         'BCO-0006'),
        ('BANCO_CONCILIACAO',   'BCO-0007'),
        -- Cobrança
        ('COBR_BOLETO',         'COB-0001'),
        ('COBR_CONVENIO',       'COB-0002'),
        -- Sistema
        ('SIS_LICENCA',         'SIS-0001'),
        ('SIS_PARAMETRO',       'SIS-0002'),
        ('SIS_PARAMETRO_USO',   'SIS-0003'),
        ('SIS_MODULO',          'SIS-0004'),
        ('SIS_ROTINA',          'SIS-0005'),
        ('SIS_INSTALACAO',      'SIS-0006'),
        ('SIS_AJUDA_GERAL',     'SIS-0007'),
        ('SIS_USUARIO',         'SIS-0008'),
        ('SIS_PERFIL',          'SIS-0010'),
        ('SIS_GRUPO_EMAIL',     'SIS-0012'),
        ('SIS_EMAIL_FILA',      'SIS-0013'),
        ('SIS_COMUNICADO',      'SIS-0014'),
        ('SIS_LOG_ERRO',        'SIS-0015'),
        ('SIS_AUDITORIA',       'SIS-0016'),
        ('SIS_LOTE',            'SIS-0017'),
        ('SIS_LIXEIRA',         'SIS-0018'),
        ('SIS_VERSOES',         'SIS-0019'),
        ('SIS_BACKUP',          'SIS-0020'),
        ('MIG_CASOS',           'SIS-0021')
     ) v (CODIGO, CODIGO_CURTO);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), i.CODIGO + ' (' + i.CODIGO_CURTO + ' no banco, ' + t.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Tela t
INNER JOIN SIS.Item i ON i.CODIGO = t.CODIGO
WHERE i.CODIGO_CURTO <> '' AND i.CODIGO_CURTO <> t.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Tela;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

UPDATE i
   SET i.CODIGO_CURTO      = t.CODIGO_CURTO,
       i.DT_ALTERACAO      = SYSDATETIME(),
       i.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item i
INNER JOIN #Tela t ON t.CODIGO = i.CODIGO
WHERE i.CODIGO_CURTO = ''
  AND i.TIPO = 'TELA';

DROP TABLE IF EXISTS #Tela;
GO

/* 3. Fichas (abertas pela lista; não estão no menu). */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Ficha;
SELECT v.MODULO, v.CODIGO_CURTO, v.NOME, v.CAMINHO, v.ITENS_LISTA
INTO #Ficha
FROM (VALUES
        (CAST('CAD' AS VARCHAR(10)), CAST('CAD-0002' AS VARCHAR(10)), CAST(N'Ficha da empresa' AS NVARCHAR(80)), CAST('cad/empresa.html' AS VARCHAR(200)), CAST('CAD_EMPRESA' AS VARCHAR(400))),
        ('CAD',   'CAD-0004', N'Ficha do parceiro',          'cad/pessoa.html',       'CAD_PESSOA'),
        ('CAD',   'CAD-0007', N'Ficha do centro de custo',   'cad/centro-custo.html', 'CAD_CENTRO_CUSTO'),
        ('IMOB',  'IMB-0002', N'Ficha do empreendimento',    'imob/empreendimento.html', 'IMOB_EMPREENDIMENTO'),
        ('IMOB',  'IMB-0004', N'Ficha da unidade',           'imob/unidade.html',     'IMOB_UNIDADE'),
        ('IMOB',  'IMB-0006', N'Ficha da tabela de preços',  'imob/tabela-preco.html', 'IMOB_TABELA_PRECO'),
        ('FIN',   'FIN-0004', N'Ficha do lançamento',        'fin/lancamento.html',   'FIN_PAGAR,FIN_RECEBER'),
        ('FIN',   'FIN-0013', N'Valor atualizado das parcelas', 'fin/valor-atualizado.html', 'FIN_RECEBER'),
        ('FIN',   'FIN-0006', N'Ficha da ocorrência mensal', 'fin/ocorrencia.html',   'FIN_OCORRENCIA'),
        ('BANCO', 'BCO-0002', N'Ficha da conta bancária',    'banco/conta.html',      'BANCO_CONTA'),
        ('SIS',   'SIS-0009', N'Ficha do usuário',           'sis/usuario.html',      'SIS_USUARIO'),
        ('SIS',   'SIS-0011', N'Ficha do perfil',            'sis/perfil.html',       'SIS_PERFIL'),
        ('SIS',   'SIS-0022', N'Minhas preferências',        'sis/preferencias.html', '')
     ) v (MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), f.CAMINHO + ' (' + f.CODIGO_CURTO + ' no banco, ' + x.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Ficha x
INNER JOIN SIS.Item_Ficha f ON f.CAMINHO = x.CAMINHO
WHERE f.CODIGO_CURTO <> x.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Ficha;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

INSERT INTO SIS.Item_Ficha (ID_MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA, USUARIO_CRIACAO)
SELECT m.ID_MODULO, x.CODIGO_CURTO, x.NOME, x.CAMINHO, x.ITENS_LISTA, N'carga P34'
FROM #Ficha x
INNER JOIN SIS.Modulo m ON m.CODIGO = x.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CAMINHO = x.CAMINHO);

UPDATE f
   SET f.NOME              = x.NOME,
       f.ITENS_LISTA       = x.ITENS_LISTA,
       f.ATIVO             = 1,
       f.DT_ALTERACAO      = SYSDATETIME(),
       f.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item_Ficha f
INNER JOIN #Ficha x ON x.CAMINHO = f.CAMINHO
WHERE f.NOME <> x.NOME OR f.ITENS_LISTA <> x.ITENS_LISTA OR f.ATIVO = 0;

DROP TABLE IF EXISTS #Ficha;
GO

/* 4. Conferência: toda tela com código, prefixo certo, nenhum código repetido. */
DECLARE @Falta NVARCHAR(2000) = N'';

SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), i.CODIGO), N', '), N'')
FROM SIS.Item i
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CODIGO_CURTO = '';
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: tela sem código curto (incluir na carga): ' + @Falta;
    THROW 50001, @Falta, 1;
END;

WITH Codigos AS
(
    SELECT i.ID_MODULO, i.CODIGO_CURTO, CAST(i.CODIGO AS VARCHAR(200)) AS ORIGEM FROM SIS.Item i WHERE i.CODIGO_CURTO <> ''
    UNION ALL
    SELECT f.ID_MODULO, f.CODIGO_CURTO, f.CAMINHO FROM SIS.Item_Ficha f
)
SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), c.ORIGEM + ' = ' + c.CODIGO_CURTO), N', '), N'')
FROM Codigos c
INNER JOIN SIS.Modulo m ON m.ID_MODULO = c.ID_MODULO
WHERE m.PREFIXO_TELA = ''
   OR c.CODIGO_CURTO NOT LIKE m.PREFIXO_TELA + '-[0-9][0-9][0-9][0-9]'
   OR (SELECT COUNT(*) FROM Codigos d WHERE d.CODIGO_CURTO = c.CODIGO_CURTO) > 1;
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: código curto repetido ou fora do prefixo do módulo: ' + @Falta;
    THROW 50001, @Falta, 1;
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
    v1.18 (25/12/2026) - I2: IMB-0001 (Empreendimentos) e IMB-0003 (Unidades).
    v1.19 (26/12/2026) - I4b: IMB-0006 (ficha da tabela de preços).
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
        -- Imóveis
        ('IMB-0001', 'LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Empreendimentos
        ('IMB-0002', 'IMOB_AREA_TOLERANCIA IMOB_FRACAO_TOLERANCIA IMOB_SEM_REGISTRO SELETOR_LIMITE CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL '
            + 'CEP_URL_RESERVA CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do empreendimento
        ('IMB-0003', 'IMOB_LOTE_MAX LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Unidades
        ('IMB-0004', 'IMOB_AREA_TOLERANCIA IMOB_FRACAO_TOLERANCIA ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da unidade
        ('IMB-0005', 'IMOB_PRECO_ARREDONDAMENTO IMOB_PRECO_VARIACAO_MAX IMOB_REAJUSTE_RESERVADA IMOB_TABELA_SEM_PRECO FIN_REAJUSTE_CASAS_FATOR '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tabela de preços
        ('IMB-0006', 'IMOB_PRECO_ARREDONDAMENTO IMOB_PRECO_VARIACAO_MAX IMOB_REAJUSTE_RESERVADA IMOB_TABELA_SEM_PRECO FIN_REAJUSTE_CASAS_FATOR '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ficha da tabela de preços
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

PRINT N'Pacote i4b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
