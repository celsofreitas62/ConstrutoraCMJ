/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui (@IdEmpreendimento vazio) ou altera uma obra à venda. O centro de custo tem
                de ser do tipo OBRA e ativo, e só serve a uma obra; depois de ter unidades, a
                obra não troca de centro. A ficha manda todos os campos: vazio apaga.
                Regra 8: pôr à venda (SITUACAO A_VENDA) sem o registro da incorporação avisa,
                bloqueia ou não confere (parâmetro IMOB_SEM_REGISTRO).
                Permissão: INCLUIR ou ALTERAR em IMOB_EMPREENDIMENTO.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON: codigo, nivel, mensagem,
                campo), como no Financeiro.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Gravar @IdUsuario = 2, @IdCentroCusto = 1, @Nome = N'Teste';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Gravar]
    @IdUsuario               INT,
    @IdEmpreendimento        INT             = NULL,
    @IdCentroCusto           INT,
    @Nome                    NVARCHAR(100),
    @Tipo                    VARCHAR(12)     = 'RESIDENCIAL',
    @Situacao                VARCHAR(12)     = 'PREPARACAO',
    @Cep                     VARCHAR(20)     = NULL,
    @Logradouro              NVARCHAR(150)   = NULL,
    @Numero                  NVARCHAR(20)    = NULL,
    @Complemento             NVARCHAR(60)    = NULL,
    @Bairro                  NVARCHAR(60)    = NULL,
    @Cidade                  NVARCHAR(60)    = NULL,
    @Uf                      VARCHAR(2)      = NULL,
    @Matricula               NVARCHAR(40)    = NULL,
    @Cartorio                NVARCHAR(100)   = NULL,
    @RegistroIncorporacao    NVARCHAR(40)    = NULL,
    @DtRegistro              DATE            = NULL,
    @Cno                     VARCHAR(20)     = NULL,
    @DtInicio                DATE            = NULL,
    @DtEntregaPrevista       DATE            = NULL,
    @CarenciaDias            SMALLINT        = NULL,
    @DtHabiteSe              DATE            = NULL,
    @DtEntrega               DATE            = NULL,
    @IdIndiceObra            INT             = NULL,
    @IdIndiceApos            INT             = NULL,
    @ComissaoPerc            DECIMAL(5,2)    = NULL,
    @RegimeTributacao        VARCHAR(20)     = NULL,
    @DtRegimeInicio          DATE            = NULL,
    @QtdUnidadesPrevista     SMALLINT        = NULL,
    @AreaTerreno             DECIMAL(12,4)   = NULL,
    @AreaConstruida          DECIMAL(12,4)   = NULL,
    @DescricaoContrato       NVARCHAR(4000)  = NULL,
    @Observacao              NVARCHAR(1000)  = NULL,
    @AvisosConfirmados       NVARCHAR(1000)  = NULL,
    @Motivo                  NVARCHAR(400)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Avisos     NVARCHAR(MAX) = N'[]';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Regra      TABLE (CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, CAMPO VARCHAR(40) NOT NULL);
    DECLARE @SituacaoAntes VARCHAR(12), @RegistroAntes NVARCHAR(40), @CentroAntes INT, @Nivel VARCHAR(12), @Existente INT;

    BEGIN TRY
        SET @Nome = LTRIM(RTRIM(ISNULL(@Nome, N'')));
        SET @Tipo = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Situacao = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Cep = CAD.fn_CAD_Somente_Digitos(ISNULL(@Cep, ''));
        SET @Logradouro = LTRIM(RTRIM(ISNULL(@Logradouro, N'')));
        SET @Numero = LTRIM(RTRIM(ISNULL(@Numero, N'')));
        SET @Complemento = LTRIM(RTRIM(ISNULL(@Complemento, N'')));
        SET @Bairro = LTRIM(RTRIM(ISNULL(@Bairro, N'')));
        SET @Cidade = LTRIM(RTRIM(ISNULL(@Cidade, N'')));
        SET @Uf = UPPER(LTRIM(RTRIM(ISNULL(@Uf, ''))));
        SET @Matricula = LTRIM(RTRIM(ISNULL(@Matricula, N'')));
        SET @Cartorio = LTRIM(RTRIM(ISNULL(@Cartorio, N'')));
        SET @RegistroIncorporacao = LTRIM(RTRIM(ISNULL(@RegistroIncorporacao, N'')));
        SET @Cno = CAD.fn_CAD_Somente_Digitos(ISNULL(@Cno, ''));
        SET @RegimeTributacao = UPPER(LTRIM(RTRIM(ISNULL(@RegimeTributacao, ''))));
        SET @DescricaoContrato = LTRIM(RTRIM(ISNULL(@DescricaoContrato, N'')));
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', CASE WHEN @IdEmpreendimento IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar empreendimentos.';
        IF @Recusa = N'' AND @IdEmpreendimento IS NOT NULL
        BEGIN
            SELECT @SituacaoAntes = e.SITUACAO, @RegistroAntes = e.REGISTRO_INCORPORACAO, @CentroAntes = e.ID_CENTRO_CUSTO FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento;
            SET @Recusa = CASE WHEN @SituacaoAntes IS NULL THEN N'Empreendimento não encontrado.'
                               WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Empreendimento', @IdEmpreendimento) = 1 THEN N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).' ELSE N'' END;
        END;
        IF @Recusa = N''
            SET @Recusa = CASE
                WHEN @Nome = N'' THEN N'Informe o nome do empreendimento.'
                WHEN @Tipo NOT IN ('RESIDENCIAL', 'COMERCIAL', 'MISTO', 'LOTEAMENTO') THEN N'Tipo inválido: residencial, comercial, misto ou loteamento.'
                WHEN @Situacao NOT IN ('PREPARACAO', 'A_VENDA', 'ENCERRADO') THEN N'Situação inválida: em preparação, à venda ou encerrado.'
                WHEN ISNULL(@IdCentroCusto, 0) <> ISNULL(@CentroAntes, 0)
                     AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo cc WHERE cc.ID_CENTRO_CUSTO = @IdCentroCusto AND cc.TIPO = 'OBRA' AND cc.ATIVO = 1) THEN N'Escolha um centro de custo ativo do tipo obra.'
                WHEN @CentroAntes <> @IdCentroCusto AND EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento) THEN N'A obra já tem unidades: não pode trocar de centro de custo.'
                WHEN @Cep <> '' AND LEN(@Cep) <> 8 THEN N'CEP inválido: são 8 números.'
                WHEN @Uf <> '' AND @Uf NOT LIKE '[A-Z][A-Z]' THEN N'UF inválida: são 2 letras.'
                WHEN @Cno <> '' AND LEN(@Cno) <> 12 THEN N'CNO inválido: são 12 números.'
                WHEN @CarenciaDias < 0 THEN N'A carência não pode ser negativa.'
                WHEN @ComissaoPerc NOT BETWEEN 0 AND 100 THEN N'A comissão é um percentual de 0 a 100.'
                WHEN @QtdUnidadesPrevista < 1 THEN N'O total de unidades da obra tem de ser maior que zero.'
                WHEN @AreaTerreno <= 0 OR @AreaConstruida <= 0 THEN N'A área tem de ser maior que zero.'
                WHEN @RegimeTributacao NOT IN ('', 'RET', 'LUCRO_PRESUMIDO') THEN N'Regime de tributação inválido: RET ou Lucro Presumido.'
                WHEN @RegimeTributacao = '' AND @DtRegimeInicio IS NOT NULL THEN N'Escolha o regime de tributação da data informada.'
                WHEN @DtEntregaPrevista < @DtInicio THEN N'A entrega prevista não pode ser antes do início da obra.'
                WHEN @DtHabiteSe < @DtInicio THEN N'A certidão de construção (habite-se) não pode ser antes do início da obra.'
                WHEN @DtEntrega < @DtInicio THEN N'A entrega das chaves não pode ser antes do início da obra.'
                WHEN EXISTS (SELECT 1 FROM (VALUES (@IdIndiceObra), (@IdIndiceApos)) v (ID) WHERE v.ID IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Indice i WHERE i.ID_INDICE = v.ID AND i.ATIVO = 1)) THEN N'O índice escolhido não existe ou está desativado.'
                ELSE N'' END;
        IF @Recusa = N''
        BEGIN
            SELECT @Existente = e.ID_EMPREENDIMENTO FROM IMOB.Empreendimento e WHERE e.ID_CENTRO_CUSTO = @IdCentroCusto AND e.ID_EMPREENDIMENTO <> ISNULL(@IdEmpreendimento, 0);
            IF @Existente IS NOT NULL
                SET @Recusa = CASE WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Empreendimento', @Existente) = 1 THEN N'O empreendimento deste centro de custo está na lixeira: recupere-o (Sistema › Lixeira).' ELSE N'Já existe um empreendimento com este centro de custo.' END;
        END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Nivel = UPPER(SIS.fn_SIS_Parametro('IMOB_SEM_REGISTRO'));
        IF @Situacao = 'A_VENDA' AND @RegistroIncorporacao = N'' AND @Nivel IN ('AVISO', 'BLOQUEIO') AND NOT (ISNULL(@SituacaoAntes, '') = 'A_VENDA' AND ISNULL(@RegistroAntes, N'x') = N'')
            INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('SEM_REGISTRO', @Nivel, N'A obra está sem o número do registro da incorporação no cartório. A lei exige o registro antes de vender na planta.', 'registroIncorporacao');

        -- Resultado das regras (mesmo formato do Financeiro)
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.CAMPO AS campo FROM @Regra r FOR JSON PATH), N'[]');
        IF EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.CODIGO;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;
        IF (EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM @Regra r WHERE r.NIVEL = 'AVISO' AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(CASE WHEN EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') THEN N'Informe o motivo para gravar.' ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(1 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;
        IF @IdEmpreendimento IS NULL
        BEGIN
            INSERT INTO IMOB.Empreendimento (ID_CENTRO_CUSTO, NOME, TIPO, SITUACAO, CEP, LOGRADOURO,
                                    NUMERO, COMPLEMENTO, BAIRRO, CIDADE, UF, MATRICULA,
                                    CARTORIO, REGISTRO_INCORPORACAO, DT_REGISTRO, CNO, DT_INICIO, DT_ENTREGA_PREVISTA,
                                    CARENCIA_DIAS, DT_HABITE_SE, DT_ENTREGA, ID_INDICE_OBRA, ID_INDICE_APOS, COMISSAO_PERC,
                                    REGIME_TRIBUTACAO, DT_REGIME_INICIO, QTD_UNIDADES_PREVISTA, AREA_TERRENO, AREA_CONSTRUIDA, DESCRICAO_CONTRATO,
                                    OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdCentroCusto, @Nome, @Tipo, @Situacao, @Cep, @Logradouro,
                                    @Numero, @Complemento, @Bairro, @Cidade, @Uf, @Matricula,
                                    @Cartorio, @RegistroIncorporacao, @DtRegistro, @Cno, @DtInicio, @DtEntregaPrevista,
                                    @CarenciaDias, @DtHabiteSe, @DtEntrega, @IdIndiceObra, @IdIndiceApos, @ComissaoPerc,
                                    @RegimeTributacao, @DtRegimeInicio, @QtdUnidadesPrevista, @AreaTerreno, @AreaConstruida, @DescricaoContrato,
                                    @Observacao, ISNULL(@Usuario, N'sistema'));
            SET @IdEmpreendimento = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE t
               SET t.ID_CENTRO_CUSTO = @IdCentroCusto, t.NOME = @Nome, t.TIPO = @Tipo, t.SITUACAO = @Situacao,
                   t.CEP = @Cep, t.LOGRADOURO = @Logradouro, t.NUMERO = @Numero, t.COMPLEMENTO = @Complemento,
                   t.BAIRRO = @Bairro, t.CIDADE = @Cidade, t.UF = @Uf, t.MATRICULA = @Matricula,
                   t.CARTORIO = @Cartorio, t.REGISTRO_INCORPORACAO = @RegistroIncorporacao, t.DT_REGISTRO = @DtRegistro, t.CNO = @Cno,
                   t.DT_INICIO = @DtInicio, t.DT_ENTREGA_PREVISTA = @DtEntregaPrevista, t.CARENCIA_DIAS = @CarenciaDias, t.DT_HABITE_SE = @DtHabiteSe,
                   t.DT_ENTREGA = @DtEntrega, t.ID_INDICE_OBRA = @IdIndiceObra, t.ID_INDICE_APOS = @IdIndiceApos, t.COMISSAO_PERC = @ComissaoPerc,
                   t.REGIME_TRIBUTACAO = @RegimeTributacao, t.DT_REGIME_INICIO = @DtRegimeInicio, t.QTD_UNIDADES_PREVISTA = @QtdUnidadesPrevista, t.AREA_TERRENO = @AreaTerreno,
                   t.AREA_CONSTRUIDA = @AreaConstruida, t.DESCRICAO_CONTRATO = @DescricaoContrato, t.OBSERVACAO = @Observacao,
                   t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
            FROM IMOB.Empreendimento t
            WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            SELECT N'IMOB.Empreendimento', @IdEmpreendimento, r.CODIGO, r.NIVEL, r.MENSAGEM, CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END, @IdUsuario, ISNULL(@Usuario, N'sistema')
            FROM @Regra r;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Empreendimento gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Já existe um empreendimento com este centro de custo.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o empreendimento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
