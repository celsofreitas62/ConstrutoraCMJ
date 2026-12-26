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
