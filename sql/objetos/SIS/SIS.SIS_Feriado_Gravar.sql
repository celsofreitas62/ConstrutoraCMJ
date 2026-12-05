/*******************************************************************************
  Objeto      : [SIS].[SIS_Feriado_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Inclui ou altera um feriado (tela Cadastros › Feriados,
                CAD_FERIADO, P01b). A trigger tg_SIS_Feriado_Calendario refaz o
                calendário na mesma transação. Regras:
                  - feriado de fábrica (SISTEMA = 1): a data e os anos não
                    mudam; pode trocar descrição, observação, "banco fecha",
                    "empresa fecha" e desativar (decisão do Celso, 05/12/2026);
                  - ativar/desativar exige DESATIVAR;
                  - campos conforme o tipo (o que não é do tipo fica vazio);
                    29/02 não existe todo ano: usar Data única;
                  - pelo menos uma marca (banco fecha ou empresa fecha);
                  - ESTADUAL pede UF; MUNICIPAL pede UF e município;
                  - não deixa dois feriados ativos com a mesma regra de data.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Feriado_Gravar]
    @IdUsuario     INT,
    @IdFeriado     INT           = NULL,
    @Descricao     NVARCHAR(80),
    @Tipo          VARCHAR(6),
    @Dia           TINYINT       = NULL,
    @Mes           TINYINT       = NULL,
    @DiasPascoa    SMALLINT      = NULL,
    @DtFeriado     DATE          = NULL,
    @Abrangencia   VARCHAR(10)   = 'NACIONAL',
    @Uf            CHAR(2)       = '',
    @Municipio     NVARCHAR(60)  = N'',
    @BancoFecha    BIT           = 1,
    @EmpresaFecha  BIT           = 1,
    @AnoInicio     SMALLINT      = NULL,
    @AnoFim        SMALLINT      = NULL,
    @Observacao    NVARCHAR(400) = N'',
    @Ativo         BIT           = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Feriado_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = SIS.fn_SIS_Usuario_Login(@IdUsuario);
    DECLARE @Existe     BIT           = 0;
    DECLARE @Sistema    BIT           = 0;
    DECLARE @AtivoAtual BIT;
    DECLARE @Repetido   NVARCHAR(80);
    DECLARE @Atual TABLE (TIPO VARCHAR(6), DIA TINYINT, MES TINYINT, DIAS_PASCOA SMALLINT, DT_FERIADO DATE,
                          ABRANGENCIA VARCHAR(10), UF CHAR(2), MUNICIPIO NVARCHAR(60), ANO_INICIO SMALLINT, ANO_FIM SMALLINT);

    BEGIN TRY
        SET @Descricao    = LTRIM(RTRIM(ISNULL(@Descricao, N'')));
        SET @Tipo         = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Abrangencia  = UPPER(LTRIM(RTRIM(ISNULL(@Abrangencia, 'NACIONAL'))));
        SET @Uf           = UPPER(LTRIM(RTRIM(ISNULL(@Uf, ''))));
        SET @Municipio    = LTRIM(RTRIM(ISNULL(@Municipio, N'')));
        SET @Observacao   = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @BancoFecha   = ISNULL(@BancoFecha, 0);
        SET @EmpresaFecha = ISNULL(@EmpresaFecha, 0);
        SET @Ativo        = ISNULL(@Ativo, 1);

        -- O que não é do tipo fica vazio
        IF @Tipo <> 'FIXO'   SELECT @Dia = NULL, @Mes = NULL;
        IF @Tipo <> 'PASCOA' SET @DiasPascoa = NULL;
        IF @Tipo <> 'DATA'   SET @DtFeriado = NULL;
        IF @Abrangencia IN ('NACIONAL', 'EMPRESA') SELECT @Uf = '', @Municipio = N'';
        IF @Abrangencia = 'ESTADUAL' SET @Municipio = N'';

        IF @IdFeriado IS NOT NULL
        BEGIN
            SELECT @Existe = 1, @Sistema = f.SISTEMA, @AtivoAtual = f.ATIVO
            FROM SIS.Feriado f WHERE f.ID_FERIADO = @IdFeriado;
            INSERT INTO @Atual
            SELECT f.TIPO, f.DIA, f.MES, f.DIAS_PASCOA, f.DT_FERIADO, f.ABRANGENCIA, f.UF, f.MUNICIPIO, f.ANO_INICIO, f.ANO_FIM
            FROM SIS.Feriado f WHERE f.ID_FERIADO = @IdFeriado;
        END;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_FERIADO', CASE WHEN @IdFeriado IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar feriados.';
        IF @Recusa = N'' AND @IdFeriado IS NOT NULL AND @Existe = 0
            SET @Recusa = N'Feriado não encontrado.';
        IF @Recusa = N'' AND @IdFeriado IS NOT NULL AND @Ativo <> @AtivoAtual
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_FERIADO', 'DESATIVAR') = 0
            SET @Recusa = N'Você não tem permissão para desativar ou reativar feriados.';
        IF @Recusa = N'' AND @Sistema = 1
           AND EXISTS (SELECT 1 FROM @Atual a
                       WHERE a.TIPO <> @Tipo OR ISNULL(a.DIA, 0) <> ISNULL(@Dia, 0) OR ISNULL(a.MES, 0) <> ISNULL(@Mes, 0)
                          OR ISNULL(a.DIAS_PASCOA, -999) <> ISNULL(@DiasPascoa, -999) OR ISNULL(a.DT_FERIADO, '19000101') <> ISNULL(@DtFeriado, '19000101')
                          OR a.ABRANGENCIA <> @Abrangencia OR a.UF <> @Uf OR a.MUNICIPIO <> @Municipio
                          OR ISNULL(a.ANO_INICIO, 0) <> ISNULL(@AnoInicio, 0) OR ISNULL(a.ANO_FIM, 0) <> ISNULL(@AnoFim, 0))
            SET @Recusa = N'Feriado do sistema: a data, a abrangência e os anos não mudam. Pode trocar a descrição, a observação, se o banco ou a empresa fecham, ou desativar.';
        IF @Recusa = N'' AND @Descricao = N''
            SET @Recusa = N'Informe a descrição do feriado.';
        IF @Recusa = N'' AND @Tipo NOT IN ('FIXO', 'PASCOA', 'DATA')
            SET @Recusa = N'Escolha como a data se repete: todo ano no mesmo dia, pela Páscoa ou data única.';
        IF @Recusa = N'' AND @Tipo = 'FIXO' AND (@Mes NOT BETWEEN 1 AND 12 OR @Mes IS NULL OR @Dia IS NULL OR @Dia < 1
                                                 OR @Dia > CASE WHEN @Mes = 2 THEN 29 WHEN @Mes IN (4, 6, 9, 11) THEN 30 ELSE 31 END)
            SET @Recusa = N'Informe um dia e mês válidos (ex.: 25/12).';
        IF @Recusa = N'' AND @Tipo = 'FIXO' AND @Mes = 2 AND @Dia = 29
            SET @Recusa = N'29/02 não existe todo ano: use "Data única" para cada ano.';
        IF @Recusa = N'' AND @Tipo = 'PASCOA' AND (@DiasPascoa IS NULL OR @DiasPascoa NOT BETWEEN -100 AND 100)
            SET @Recusa = N'Informe quantos dias antes (negativo) ou depois da Páscoa, entre -100 e 100 (ex.: Corpus Christi = 60).';
        IF @Recusa = N'' AND @Tipo = 'DATA' AND (@DtFeriado IS NULL OR YEAR(@DtFeriado) NOT BETWEEN 1900 AND 2200)
            SET @Recusa = N'Informe a data do feriado.';
        IF @Recusa = N'' AND @Abrangencia NOT IN ('NACIONAL', 'ESTADUAL', 'MUNICIPAL', 'EMPRESA')
            SET @Recusa = N'Escolha a abrangência: nacional, estadual, municipal ou só da empresa.';
        IF @Recusa = N'' AND @Abrangencia IN ('ESTADUAL', 'MUNICIPAL') AND (@Uf = '' OR @Uf LIKE '%[^A-Z]%' COLLATE Latin1_General_BIN2 OR LEN(@Uf) <> 2)
            SET @Recusa = N'Informe a UF (duas letras, ex.: MG).';
        IF @Recusa = N'' AND @Abrangencia = 'MUNICIPAL' AND @Municipio = N''
            SET @Recusa = N'Informe o município.';
        IF @Recusa = N'' AND @BancoFecha = 0 AND @EmpresaFecha = 0
            SET @Recusa = N'Marque se o banco fecha, se a empresa fecha, ou os dois (senão a data não muda nada).';
        IF @Recusa = N'' AND ((@AnoInicio IS NOT NULL AND @AnoInicio NOT BETWEEN 1900 AND 2200) OR (@AnoFim IS NOT NULL AND @AnoFim NOT BETWEEN 1900 AND 2200))
            SET @Recusa = N'Os anos de início e de fim devem ficar entre 1900 e 2200.';
        IF @Recusa = N'' AND @AnoInicio IS NOT NULL AND @AnoFim IS NOT NULL AND @AnoFim < @AnoInicio
            SET @Recusa = N'O ano final não pode ser antes do ano inicial.';

        IF @Recusa = N'' AND @Ativo = 1
            SELECT TOP 1 @Repetido = f.DESCRICAO
            FROM SIS.Feriado f
            WHERE f.ATIVO = 1
              AND f.ID_FERIADO <> ISNULL(@IdFeriado, 0)
              AND f.TIPO = @Tipo
              AND ((@Tipo = 'FIXO' AND f.DIA = @Dia AND f.MES = @Mes)
                OR (@Tipo = 'PASCOA' AND f.DIAS_PASCOA = @DiasPascoa)
                OR (@Tipo = 'DATA' AND f.DT_FERIADO = @DtFeriado))
              AND ISNULL(f.ANO_INICIO, 1583) <= ISNULL(@AnoFim, 9999)
              AND ISNULL(f.ANO_FIM, 9999) >= ISNULL(@AnoInicio, 1583)
            ORDER BY f.ID_FERIADO;
        IF @Recusa = N'' AND @Repetido IS NOT NULL
            SET @Recusa = N'Já existe um feriado ativo nesta data: "' + @Repetido + N'". Altere esse em vez de criar outro.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdFeriado AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        IF @IdFeriado IS NULL
        BEGIN
            INSERT INTO SIS.Feriado (DESCRICAO, TIPO, DIA, MES, DIAS_PASCOA, DT_FERIADO, ABRANGENCIA, UF, MUNICIPIO,
                                     BANCO_FECHA, EMPRESA_FECHA, ANO_INICIO, ANO_FIM, OBSERVACAO, SISTEMA, ATIVO, USUARIO_CRIACAO)
            VALUES (@Descricao, @Tipo, @Dia, @Mes, @DiasPascoa, @DtFeriado, @Abrangencia, ISNULL(@Uf, ''), ISNULL(@Municipio, N''),
                    @BancoFecha, @EmpresaFecha, @AnoInicio, @AnoFim, ISNULL(@Observacao, N''), 0, @Ativo, ISNULL(@Usuario, N''));
            SET @IdFeriado = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE SIS.Feriado
               SET DESCRICAO = @Descricao, TIPO = @Tipo, DIA = @Dia, MES = @Mes, DIAS_PASCOA = @DiasPascoa, DT_FERIADO = @DtFeriado,
                   ABRANGENCIA = @Abrangencia, UF = ISNULL(@Uf, ''), MUNICIPIO = ISNULL(@Municipio, N''),
                   BANCO_FECHA = @BancoFecha, EMPRESA_FECHA = @EmpresaFecha, ANO_INICIO = @AnoInicio, ANO_FIM = @AnoFim,
                   OBSERVACAO = ISNULL(@Observacao, N''), ATIVO = @Ativo,
                   DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
             WHERE ID_FERIADO = @IdFeriado;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Feriado gravado. O calendário de dias úteis já foi atualizado.' AS NVARCHAR(400)) AS MENSAGEM, @IdFeriado AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o feriado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdFeriado AS ID;
    END CATCH;
END;
GO
