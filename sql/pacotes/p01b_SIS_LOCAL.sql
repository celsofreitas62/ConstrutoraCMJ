/*******************************************************************************
  Pacote      : P01b - tela Cadastros > Feriados (listar por ano, gravar, situacao e refazer do calendario), rotina mensal CALENDARIO_ESTENDER com aviso por e-mail (grupo SISTEMA_AVISO), parametro CALENDARIO_* refaz o calendario; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 05/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p01a já rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/local/P01b_Habilitar_Feriados_LOCAL.sql e sql/testes/SIS/P01b_Homologacao_Feriados_Tela.sql, P01a e 04f2d.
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
-- Arquivo: sql/objetos/SIS/SIS.SIS_Feriado_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Feriado_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Lista da tela Cadastros › Feriados (CAD_FERIADO, P01b), olhando
                um ano: cada feriado com a REGRA em texto ("Todo ano em 25/12",
                "48 dias antes da Páscoa", "Só em 23/12/2026"), a data que cai
                no ano escolhido e o dia da semana. Data única de outro ano não
                aparece; feriado fora de ANO_INICIO/ANO_FIM aparece com
                VALE_NO_ANO = 0 (sem data). Inativos só com @SomenteAtivos = 0
                (data calculada do mesmo jeito, para conferir antes de
                reativar). Padrão "Listar": THROW 50001 sem permissão.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01b).

  Homologação:
    -- EXEC SIS.SIS_Feriado_Listar @IdUsuario = 1, @Ano = 2026;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Feriado_Listar]
    @IdUsuario      INT,
    @Ano            SMALLINT     = NULL,
    @Busca          NVARCHAR(60) = NULL,
    @SomenteAtivos  BIT          = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Feriado_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_FERIADO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os feriados.', 1;

        SET @Ano           = CASE WHEN @Ano BETWEEN 1900 AND 2200 THEN @Ano ELSE YEAR(SYSDATETIME()) END;
        SET @Busca         = NULLIF(LTRIM(RTRIM(ISNULL(@Busca, N''))), N'');
        SET @SomenteAtivos = ISNULL(@SomenteAtivos, 1);

        SET @EtapaAtual = 'Consulta';
        SELECT f.ID_FERIADO,
               f.CODIGO,
               f.DESCRICAO,
               f.TIPO,
               f.DIA,
               f.MES,
               f.DIAS_PASCOA,
               f.DT_FERIADO,
               CAST(CASE f.TIPO
                        WHEN 'FIXO'   THEN N'Todo ano em ' + RIGHT(N'0' + CAST(f.DIA AS NVARCHAR(2)), 2) + N'/' + RIGHT(N'0' + CAST(f.MES AS NVARCHAR(2)), 2)
                        WHEN 'PASCOA' THEN CASE WHEN f.DIAS_PASCOA = 0 THEN N'No domingo de Páscoa'
                                                ELSE CAST(ABS(f.DIAS_PASCOA) AS NVARCHAR(4)) + CASE WHEN ABS(f.DIAS_PASCOA) = 1 THEN N' dia ' ELSE N' dias ' END
                                                   + CASE WHEN f.DIAS_PASCOA < 0 THEN N'antes' ELSE N'depois' END + N' da Páscoa' END
                        ELSE N'Só em ' + CONVERT(NVARCHAR(10), f.DT_FERIADO, 103)
                    END
                    + CASE WHEN f.ANO_INICIO IS NOT NULL AND f.ANO_FIM IS NOT NULL THEN N' (de ' + CAST(f.ANO_INICIO AS NVARCHAR(4)) + N' a ' + CAST(f.ANO_FIM AS NVARCHAR(4)) + N')'
                           WHEN f.ANO_INICIO IS NOT NULL THEN N' (desde ' + CAST(f.ANO_INICIO AS NVARCHAR(4)) + N')'
                           WHEN f.ANO_FIM IS NOT NULL THEN N' (até ' + CAST(f.ANO_FIM AS NVARCHAR(4)) + N')'
                           ELSE N'' END AS NVARCHAR(120))                                   AS REGRA,
               x.DT_NO_ANO,
               CAST(CASE WHEN x.DT_NO_ANO IS NULL THEN 0 ELSE 1 END AS BIT)                 AS VALE_NO_ANO,
               CAST(CASE WHEN x.DT_NO_ANO IS NULL THEN N''
                         ELSE CASE DATEDIFF(DAY, '19000107', x.DT_NO_ANO) % 7 + 1
                                  WHEN 1 THEN N'domingo' WHEN 2 THEN N'segunda-feira' WHEN 3 THEN N'terça-feira'
                                  WHEN 4 THEN N'quarta-feira' WHEN 5 THEN N'quinta-feira' WHEN 6 THEN N'sexta-feira'
                                  ELSE N'sábado' END END AS NVARCHAR(15))                   AS DIA_SEMANA,
               f.ABRANGENCIA,
               f.UF,
               f.MUNICIPIO,
               f.BANCO_FECHA,
               f.EMPRESA_FECHA,
               f.ANO_INICIO,
               f.ANO_FIM,
               f.OBSERVACAO,
               f.SISTEMA,
               f.ATIVO,
               ISNULL(f.USUARIO_ALTERACAO, f.USUARIO_CRIACAO)                                AS ULTIMO_USUARIO,
               ISNULL(f.DT_ALTERACAO, f.DT_CRIACAO)                                         AS DT_ULTIMA_ALTERACAO
        FROM SIS.Feriado f WITH (NOLOCK)
        CROSS APPLY (SELECT CASE WHEN @Ano NOT BETWEEN ISNULL(f.ANO_INICIO, 1583) AND ISNULL(f.ANO_FIM, 9999) THEN NULL
                                 WHEN f.TIPO = 'FIXO'   THEN DATEFROMPARTS(@Ano, f.MES, f.DIA)
                                 WHEN f.TIPO = 'PASCOA' THEN DATEADD(DAY, f.DIAS_PASCOA, SIS.fn_SIS_Pascoa(@Ano))
                                 WHEN YEAR(f.DT_FERIADO) = @Ano THEN f.DT_FERIADO
                            END AS DT_NO_ANO) x
        WHERE (f.TIPO <> 'DATA' OR YEAR(f.DT_FERIADO) = @Ano)
          AND (@SomenteAtivos = 0 OR f.ATIVO = 1)
          AND (@Busca IS NULL OR f.DESCRICAO LIKE N'%' + @Busca + N'%' OR f.MUNICIPIO LIKE N'%' + @Busca + N'%')
        ORDER BY CASE WHEN x.DT_NO_ANO IS NULL THEN 1 ELSE 0 END, x.DT_NO_ANO, f.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os feriados. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Feriado_Gravar.sql
-- =============================================================================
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

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Calendario_Situacao_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Calendario_Situacao_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Quadro "Calendário de dias úteis" da tela de Feriados (P01b):
                faixa guardada pronta (DT_INICIO..DT_FIM), quantos anos à
                frente do atual, aviso quando estiver abaixo de
                CALENDARIO_AVISO_ANOS (a rotina mensal deveria ter estendido),
                última geração e a rotina CALENDARIO_ESTENDER (ativa e próxima
                execução). PODE_REFAZER: administradores (nível 1 ou 2).
                Padrão "Listar": THROW 50001 sem permissão.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01b; aviso aprovado pelo Celso).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Calendario_Situacao_Obter]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Inicio   DATE, @Fim DATE, @Geracao DATETIME2(0);
    DECLARE @AnoAtual INT = YEAR(SYSDATETIME());
    DECLARE @Minimo   INT = SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_AVISO_ANOS');

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_FERIADO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os feriados.', 1;

    SELECT @Inicio = MIN(c.DT), @Fim = MAX(c.DT), @Geracao = MAX(c.DT_GERACAO)
    FROM SIS.Calendario c WITH (NOLOCK);

    SELECT @Inicio                                                                         AS DT_INICIO,
           @Fim                                                                            AS DT_FIM,
           CAST(ISNULL(YEAR(@Fim) - @AnoAtual, 0) AS INT)                                  AS ANOS_FRENTE,
           @Minimo                                                                         AS ANOS_MINIMO,
           CAST(CASE WHEN @Fim IS NULL OR (@Minimo > 0 AND YEAR(@Fim) - @AnoAtual < @Minimo) THEN 1 ELSE 0 END AS BIT) AS AVISO,
           CAST(CASE WHEN @Fim IS NULL THEN N'O calendário de dias úteis está vazio. As datas são calculadas na hora (mais devagar): clique em "Refazer calendário".'
                     WHEN @Minimo > 0 AND YEAR(@Fim) - @AnoAtual < @Minimo
                          THEN N'O calendário pronto vai só até ' + CONVERT(NVARCHAR(10), @Fim, 103) + N' (menos de ' + CAST(@Minimo AS NVARCHAR(5))
                             + N' anos à frente). Confira a rotina "Calendário: estender" e clique em "Refazer calendário". As datas depois disso continuam certas, só calculadas na hora.'
                     ELSE N'' END AS NVARCHAR(400))                                        AS MENSAGEM_AVISO,
           @Geracao                                                                        AS DT_GERACAO,
           CAST(CASE WHEN SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) >= 1 THEN 1 ELSE 0 END AS BIT) AS PODE_REFAZER,
           CAST(ISNULL(r.ATIVA, 0) AS BIT)                                                 AS ROTINA_ATIVA,
           r.PROXIMA_EXECUCAO                                                              AS ROTINA_PROXIMA,
           r.ULTIMA_EXECUCAO                                                               AS ROTINA_ULTIMA,
           CAST(ISNULL(r.ULTIMO_RESULTADO, '') AS VARCHAR(10))                             AS ROTINA_RESULTADO
    FROM (SELECT 1 AS UM) u
    LEFT JOIN SIS.Rotina r WITH (NOLOCK) ON r.CODIGO = 'CALENDARIO_ESTENDER';
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Calendario_Refazer.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Calendario_Refazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Botão "Refazer calendário" da tela de Feriados (P01b, aprovado
                pelo Celso): só administradores (nível 1 ou 2). Chama
                SIS.SIS_Calendario_Gerar (só grava o que mudou).
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_ALTERADOS.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Calendario_Refazer]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Calendario_Refazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Qtd        INT           = 0;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_FERIADO', 'VER') = 0 OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Só os administradores do sistema refazem o calendário.' AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS INT) AS QTD_ALTERADOS;
            RETURN;
        END;

        SET @EtapaAtual = 'Geração';
        EXEC SIS.SIS_Calendario_Gerar @QtdAlterados = @Qtd OUTPUT;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Qtd = 0 THEN N'Calendário conferido: já estava em dia, nada precisou mudar.'
                         ELSE N'Calendário refeito: ' + CAST(@Qtd AS NVARCHAR(10)) + N' dia(s) atualizado(s).' END AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD_ALTERADOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível refazer o calendário. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS INT) AS QTD_ALTERADOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Calendario_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Calendario_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Rotina agendada CALENDARIO_ESTENDER (todo dia 1º do mês; P01b,
                aprovado pelo Celso em 05/12/2026): (1) refaz o SIS.Calendario,
                que assim anda sozinho um ano a cada virada de ano (faixa = ano
                atual + CALENDARIO_ANOS_FRENTE); (2) se a geração falhar ou a
                faixa ficar com menos de CALENDARIO_AVISO_ANOS anos à frente,
                manda um e-mail de ALERTA para o grupo do parâmetro
                CALENDARIO_AVISO_GRUPO (fábrica: SISTEMA_AVISO = administração
                da CMJ e o Celso), no máximo um por mês. Blocos independentes
                (regra 13): o aviso sai mesmo se a geração falhar; no fim
                relança erro agregado para o agendador marcar a rotina com erro.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01b).

  Homologação:
    -- EXEC SIS.SIS_Calendario_Processar @bRunLocal = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Calendario_Processar]
    @bRunLocal  BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    -- Sem XACT_ABORT: blocos independentes (regras 2 e 13).
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Calendario_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Geração';
    DECLARE @Falhou     BIT           = 0;
    DECLARE @Qtd        INT           = 0;
    DECLARE @Fim        DATE;
    DECLARE @Minimo     INT, @Frente INT;
    DECLARE @Grupo      VARCHAR(30), @Para NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;
    DECLARE @Texto      NVARCHAR(MAX);
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');

    -- 1) Geração (estende a faixa)
    BEGIN TRY
        EXEC SIS.SIS_Calendario_Gerar @QtdAlterados = @Qtd OUTPUT;
    END TRY
    BEGIN CATCH
        SET @Falhou = 1;   -- o erro já foi registrado em SIS.Log_Erro pela geração
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    END CATCH;

    -- 2) Aviso
    BEGIN TRY
        SET @EtapaAtual = 'Aviso';
        SET @Minimo = SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_AVISO_ANOS');
        SELECT @Fim = MAX(c.DT) FROM SIS.Calendario c;
        SET @Frente = ISNULL(YEAR(@Fim) - YEAR(SYSDATETIME()), 0);

        IF @Falhou = 1 OR @Fim IS NULL OR (@Minimo > 0 AND @Frente < @Minimo)
        BEGIN
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('CALENDARIO_AVISO_GRUPO'), N''))));
            SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;

            IF @Para = N''
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso do calendário não enviado: o grupo de e-mail do parâmetro CALENDARIO_AVISO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());

            IF @Para <> N''
            BEGIN
                SET @Texto = CASE WHEN @Falhou = 1
                                  THEN N'<p>A rotina mensal <b>Calendário: estender</b> <b>falhou</b> ao refazer o calendário de dias úteis. O erro está em <b>Sistema › Log de erros</b>.</p>'
                                  ELSE N'' END
                           + N'<p>O calendário de dias úteis pronto vai '
                           + CASE WHEN @Fim IS NULL THEN N'<b>vazio</b>' ELSE N'só até <b>' + CONVERT(NVARCHAR(10), @Fim, 103) + N'</b> (' + CAST(@Frente AS NVARCHAR(5)) + N' ano(s) à frente)' END
                           + N'. O mínimo combinado é de ' + CAST(@Minimo AS NVARCHAR(5)) + N' anos (parâmetro CALENDARIO_AVISO_ANOS).</p>'
                           + N'<p><b>Nada parou:</b> as datas fora do calendário pronto continuam certas, só são calculadas na hora (um pouco mais devagar).</p>'
                           + N'<p>O que fazer: abra <b>Cadastros › Feriados</b> e clique em <b>Refazer calendário</b>. Se o aviso voltar, confira a rotina '
                           + N'<b>Calendário: estender</b> (agenda das rotinas) e o log de erros.</p>';
                SET @Corpo = SIS.fn_SIS_Email_HTML(N'Calendário de dias úteis precisa de atenção', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
                SET @Assunto = LEFT(@Sistema + N' - Calendário de dias úteis precisa de atenção', 400);
                SET @Chave = N'CALENDARIO_AVISO_' + CONVERT(NVARCHAR(6), SYSDATETIME(), 112)
                           + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;

                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'CALENDARIO_AVISO',
                     @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
            END;
        END;
    END TRY
    BEGIN CATCH
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Falhou = 1;
    END CATCH;

    IF @Falhou = 1
        THROW 50002, N'Rotina do calendário terminou com falha (ver o log de erros).', 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Parametro_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Parametro_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Altera o valor de um parâmetro pela tela do administrador.
                Não cria nem apaga parâmetro (isso é feito só pela carga do
                MASTER). Confere se o parâmetro é editável e se o valor combina
                com o TIPO, e grava no formato canônico:
                  INTEIRO  número inteiro              ("15")
                  DECIMAL  com ponto                   ("2.5"; aceita "2,5")
                  DATA     aaaa-mm-dd                  (aceita dd/mm/aaaa)
                  SN       "S" ou "N"
                  EMAIL    um endereço só, minúsculo   (vazio = não configurado)
                  ARQUIVO  só o nome, sem pasta, sem espaço e sem acento,
                           extensão png/jpg/jpeg/svg/gif (vazio = sem
                           arquivo). A API grava o arquivo na pasta antes.
                  COR      "#RRGGBB" (gravado em maiúsculas)
                  TEXTO    livre (espaços das pontas removidos)
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_PARAMETRO.
                Antes/depois vai para SIS.Auditoria pela trigger (etapa 02c).
                Permissão: SIS_PARAMETRO / ALTERAR.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (15/11/2026) - Etapa 02b: recebe @IdUsuario (no lugar do nome) e
                        confere a permissão SIS_PARAMETRO / ALTERAR.
    v1.2 (15/11/2026) - Tipos ARQUIVO e COR (identidade visual).
    v1.3 (15/11/2026) - Correção: nome de arquivo com "_" era recusado (o
                        padrão "[^...._-]" do LIKE não funciona como
                        esperado); ". _ -" agora são retirados antes de
                        conferir se o resto é só letra e número.
    v1.4 (25/11/2026) - Etapa 04f: administrador (nível 1 ou 2) com ALTERAR em
                        SIS_PARAMETRO_USO altera os de NIVEL_MINIMO 1; com
                        OPCOES preenchido, o valor tem de ser uma das opções.
    v1.5 (26/11/2026) - Etapa 04f2d: @Motivo (gravado em MOTIVO_ALTERACAO e
                        na auditoria); obrigatório quando a troca afrouxa uma
                        proteção (SIS.fn_SIS_Parametro_Afrouxa: regra de
                        bloqueio que desce de nível, trava de datas desligada).
    v1.6 (05/12/2026) - P01b: parâmetro CALENDARIO_* gravado refaz o calendário
                        de dias úteis na hora (falha só registra no log: a
                        rotina mensal refaz de novo).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Parametro_Gravar @IdUsuario = 2, @Chave = 'SENHA_TAMANHO_MINIMO', @Valor = N'10';
    -- EXEC SIS.SIS_Parametro_Gravar @IdUsuario = 2, @Chave = 'SENHA_TAMANHO_MINIMO', @Valor = N'8';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Parametro_Gravar]
    @IdUsuario  INT,
    @Chave      VARCHAR(60),
    @Valor      NVARCHAR(4000),
    @Motivo     NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128)  = N'[SIS].[SIS_Parametro_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)   = 'Validação';
    DECLARE @Recusa       NVARCHAR(400)  = N'';
    DECLARE @IdParametro  INT;
    DECLARE @Tipo         VARCHAR(10)    = '';
    DECLARE @Editavel     BIT            = 0;
    DECLARE @ValorAtual   NVARCHAR(4000) = N'';
    DECLARE @ValorNovo    NVARCHAR(4000) = N'';
    DECLARE @Data         DATE;
    DECLARE @Linhas       INT            = 0;
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @NivelMinimo  TINYINT        = 2;
    DECLARE @Opcoes       NVARCHAR(200)  = N'';
    DECLARE @VeTodos      BIT            = 0;

    BEGIN TRY
        SET @VeTodos = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_PARAMETRO', 'ALTERAR');
        IF @VeTodos = 0
           AND (SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_PARAMETRO_USO', 'ALTERAR') = 0 OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Você não tem permissão para alterar parâmetros.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS INT) AS ID_PARAMETRO;
            RETURN;
        END;

        SET @Usuario   = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @Chave     = UPPER(LTRIM(RTRIM(ISNULL(@Chave, ''))));
        SET @ValorNovo = LTRIM(RTRIM(ISNULL(@Valor, N'')));

        IF @Chave = ''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Informe o parâmetro.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS INT) AS ID_PARAMETRO;
            RETURN;
        END;

        SELECT @IdParametro = p.ID_PARAMETRO,
               @Tipo        = p.TIPO,
               @Editavel    = p.EDITAVEL_ADMIN,
               @ValorAtual  = p.VALOR,
               @NivelMinimo = p.NIVEL_MINIMO,
               @Opcoes      = p.OPCOES
        FROM SIS.Parametro p
        WHERE p.CHAVE = @Chave;

        IF @IdParametro IS NULL
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Parâmetro não encontrado.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS INT) AS ID_PARAMETRO;
            RETURN;
        END;

        IF @VeTodos = 0 AND @NivelMinimo <> 1
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este parâmetro só pode ser alterado pelo administrador geral.' AS NVARCHAR(400)) AS MENSAGEM, @IdParametro AS ID_PARAMETRO;
            RETURN;
        END;

        IF @Editavel = 0
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este parâmetro só pode ser alterado na instalação do sistema.' AS NVARCHAR(400)) AS MENSAGEM, @IdParametro AS ID_PARAMETRO;
            RETURN;
        END;

        -- Validação e formato canônico por tipo (só o primeiro problema encontrado é mostrado)
        IF @Tipo = 'INTEIRO'
        BEGIN
            IF TRY_CONVERT(INT, @ValorNovo) IS NULL
                SET @Recusa = N'Informe um número inteiro (sem casas decimais).';
            ELSE
                SET @ValorNovo = CONVERT(NVARCHAR(20), TRY_CONVERT(INT, @ValorNovo));
        END;

        IF @Tipo = 'DECIMAL'
        BEGIN
            SET @ValorNovo = REPLACE(@ValorNovo, N',', N'.');
            IF TRY_CONVERT(DECIMAL(18,6), @ValorNovo) IS NULL
                SET @Recusa = N'Informe um número (use vírgula para as casas decimais, sem ponto de milhar).';
        END;

        IF @Tipo = 'DATA'
        BEGIN
            SET @Data = ISNULL(TRY_CONVERT(DATE, @ValorNovo, 103), TRY_CONVERT(DATE, @ValorNovo, 23));
            IF @Data IS NULL
                SET @Recusa = N'Informe uma data válida (dd/mm/aaaa).';
            ELSE
                SET @ValorNovo = CONVERT(NVARCHAR(10), @Data, 23);
        END;

        IF @Tipo = 'SN'
        BEGIN
            SET @ValorNovo = UPPER(@ValorNovo);
            IF @ValorNovo NOT IN (N'S', N'N')
                SET @Recusa = N'Informe S (sim) ou N (não).';
        END;

        IF @Tipo = 'EMAIL'
        BEGIN
            SET @ValorNovo = LOWER(@ValorNovo);
            IF @ValorNovo <> N''
               AND (   @ValorNovo NOT LIKE N'%_@_%._%'
                    OR @ValorNovo LIKE N'% %'
                    OR @ValorNovo LIKE N'%;%'
                    OR @ValorNovo LIKE N'%,%'
                    OR @ValorNovo LIKE N'%@%@%')
                SET @Recusa = N'Informe um único e-mail válido (para vários destinatários, use um grupo de e-mail).';
        END;

        IF @Tipo = 'ARQUIVO' AND @ValorNovo <> N''
        BEGIN
            IF LEN(@ValorNovo) > 200
               OR REPLACE(REPLACE(REPLACE(@ValorNovo, N'.', N''), N'_', N''), N'-', N'') LIKE N'%[^A-Za-z0-9]%' COLLATE Latin1_General_BIN2
               OR LOWER(@ValorNovo) NOT LIKE N'%_.png'
                  AND LOWER(@ValorNovo) NOT LIKE N'%_.jpg'
                  AND LOWER(@ValorNovo) NOT LIKE N'%_.jpeg'
                  AND LOWER(@ValorNovo) NOT LIKE N'%_.svg'
                  AND LOWER(@ValorNovo) NOT LIKE N'%_.gif'
                SET @Recusa = N'Informe só o nome do arquivo (sem pasta, sem espaço e sem acento), com extensão png, jpg, svg ou gif.';
        END;

        IF @Tipo = 'COR'
        BEGIN
            SET @ValorNovo = UPPER(@ValorNovo);
            IF LEN(@ValorNovo) <> 7 OR @ValorNovo NOT LIKE N'#[0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F]' COLLATE Latin1_General_BIN2
                SET @Recusa = N'Informe a cor no formato #RRGGBB (ex.: #D43414).';
        END;

        IF @Recusa = N'' AND ISNULL(@Opcoes, N'') <> N''
        BEGIN
            SET @ValorNovo = UPPER(@ValorNovo);
            IF NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@Opcoes, N';') s WHERE LTRIM(RTRIM(s.value)) = @ValorNovo)
                SET @Recusa = N'Valor inválido: use ' + REPLACE(@Opcoes, N';', N', ') + N'.';
        END;

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdParametro AS ID_PARAMETRO;
            RETURN;
        END;

        IF @ValorNovo COLLATE Latin1_General_CS_AS = ISNULL(@ValorAtual, N'')
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Nenhuma alteração: o valor já era este.' AS NVARCHAR(400)) AS MENSAGEM, @IdParametro AS ID_PARAMETRO;
            RETURN;
        END;

        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        IF @Motivo = N'' AND SIS.fn_SIS_Parametro_Afrouxa(@Chave, @ValorAtual, @ValorNovo) = 1
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Esta alteração afrouxa uma proteção do sistema: informe o motivo.' AS NVARCHAR(400)) AS MENSAGEM, @IdParametro AS ID_PARAMETRO;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        UPDATE p
           SET p.VALOR             = @ValorNovo,
               p.MOTIVO_ALTERACAO  = @Motivo,
               p.DT_ALTERACAO      = SYSDATETIME(),
               p.USUARIO_ALTERACAO = @Usuario
        FROM SIS.Parametro p
        WHERE p.ID_PARAMETRO = @IdParametro
          AND p.EDITAVEL_ADMIN = 1;
        SET @Linhas = @@ROWCOUNT;

        IF @Linhas = 0
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'O parâmetro foi alterado ou bloqueado por outra pessoa. Abra a tela de novo.' AS NVARCHAR(400)) AS MENSAGEM, @IdParametro AS ID_PARAMETRO;
            RETURN;
        END;

        IF @Chave LIKE 'CALENDARIO[_]%'
        BEGIN
            BEGIN TRY
                SET @EtapaAtual = 'Calendário';
                EXEC SIS.SIS_Calendario_Gerar;
            END TRY
            BEGIN CATCH
                IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;   -- a geração já registrou o erro; o parâmetro continua gravado
            END CATCH;
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Parâmetro gravado. O calendário de dias úteis foi refeito.' AS NVARCHAR(400)) AS MENSAGEM, @IdParametro AS ID_PARAMETRO;
            RETURN;
        END;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Parâmetro gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdParametro AS ID_PARAMETRO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(N'Não foi possível gravar o parâmetro. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS INT) AS ID_PARAMETRO;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Parâmetros de fábrica da base SIS. Só insere o que falta
                (PADRAO_SQL regra 39): valor já alterado pelo administrador
                nunca é sobrescrito. VALOR_PADRAO recebe o mesmo valor de
                fábrica. Cada etapa seguinte acrescenta os seus parâmetros
                (multa, juros, régua de cobrança...) neste arquivo.
                EDITAVEL_ADMIN = 0: só o instalador muda, por script.
                Depende de Carga_SIS_Modulo.sql.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (15/11/2026) - Etapa 02b: SENHA_PBKDF2_ITERACOES.
    v1.2 (15/11/2026) - Identidade visual por cliente: pasta, logomarcas e
                        cores (valores de fábrica = CMJ).
    v1.3 (16/11/2026) - Etapa 02d: e-mail (domínio interno, minutos preso),
                        pastas de backup e de atualizações.
    v1.4 (17/11/2026) - Etapa 03c: EMAIL_LOCAL_LIBERADOS (exceção controlada do
                        banco de teste, pedido do Celso) e SISTEMA_NOME
                        (nome do sistema por cliente, pedido do Celso: SisCMJ);
                        EMAIL_LOGO_MODO, EMAIL_LOGO_ENDERECO e
                        EMAIL_LOGO_NOME_ARQUIVO (como a logomarca vai no e-mail).
    v1.5 (20/11/2026) - Etapa 03d: EMAIL_RODAPE_CNPJ (CNPJ no rodapé dos e-mails
                        a clientes e terceiros; fábrica N, pedido do Celso).
    v1.6 (20/11/2026) - Etapa 03d: LOGIN_COMPUTADOR_TENTATIVAS e
                        LOGIN_COMPUTADOR_MINUTOS (limite de tentativas por computador).
    v1.7 (20/11/2026) - Etapa 03d: BACKUP_DIAS_MANTER, BACKUP_NUVEM_MANTER e os
                        avisos de atraso (BACKUP_HORAS_ALERTA_COMPLETO/_LOG,
                        BACKUP_DIAS_ALERTA_TESTE).
    v1.8 (20/11/2026) - Etapa 03d2: BACKUP_RESTAURACAO_MOTIVO_MINIMO (restauração
                        pela tela).
    v1.9 (22/11/2026) - Etapa 04a: SENHA_PROVISORIA_PADRAO e SENHA_PROVISORIA_HORAS
                        (botão Reiniciar senha da tela de Usuários; decisão do
                        Celso de 16/11/2026, PADRAO_TELAS regra 13).
    v2.0 (22/11/2026) - Etapa 04b (P20): LIXEIRA_ATIVA, LIXEIRA_DIAS_GUARDA (90),
                        LIXEIRA_AVISO_DIAS, LIXEIRA_AVISO_GRUPO e
                        LIXEIRA_LIMPEZA_ATIVA.
    v2.1 (23/11/2026) - Etapa 04c (P22): NOVIDADES_AVISO_ATIVO,
                        NOVIDADES_VERSOES_MAX (3), VERSAO_AVISO_EMAIL_ATIVO e
                        VERSAO_AVISO_GRUPO.
    v2.2 (25/11/2026) - Etapa 04d (P12, P10): PARCEIRO_ROTULO, PARCEIRO_ROTULO_PLURAL,
                        CEP_CONSULTA_ATIVA, CEP_URL_PRINCIPAL, CEP_URL_RESERVA,
                        CEP_CACHE_DIAS, CNPJ_CONSULTA_ATIVA, CNPJ_URL,
                        CONSULTA_TEMPO_LIMITE_SEG e COBRANCA_APTO_EXIGE_*.
    v2.3 (25/11/2026) - Etapa 04e: CENTRO_ENCERRADO_BLOQUEIA (lançamento novo em
                        centro de custo encerrado: S = bloqueia, N = só avisa) e
                        SELETOR_LIMITE (máximo de linhas nas escolhas com busca).
    v2.4 (25/11/2026) - Etapa 04f2a: FILTRO_SALVO_MAX (filtros salvos por
                        usuário em cada lista).
    v2.5 (28/11/2026) - Etapa P28b (instalação de teste na CMJ): AMBIENTE
                        (PRODUCAO ou TESTE; só o instalador muda),
                        AMBIENTE_TESTE_EMAILS (para onde vão todos os e-mails
                        no ambiente de teste) e AMBIENTE_TESTE_DICAS (dicas de
                        configuração nos e-mails do teste).
    v2.6 (05/12/2026) - P30 (Sistema › Módulos e telas): MODULOS_MOTIVO_OBRIGATORIO
                        e MODULOS_AVISO_TELAS_NOVAS.
    v2.7 (05/12/2026) - P01 (feriados e dias úteis): CALENDARIO_ANO_INICIAL,
                        CALENDARIO_ANOS_FRENTE e CALENDARIO_SABADO_EMPRESA;
                        P01b: CALENDARIO_AVISO_ANOS e CALENDARIO_AVISO_GRUPO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN)
SELECT v.CHAVE, v.VALOR, v.VALOR, v.TIPO, v.DESCRICAO, m.ID_MODULO, v.EDITAVEL_ADMIN
FROM (VALUES
        (CAST('EMAIL_TESTE' AS VARCHAR(60)), CAST(N'celsofreitas62@gmail.com' AS NVARCHAR(4000)), CAST('EMAIL' AS VARCHAR(10)),
         CAST(N'Endereço que recebe TODOS os e-mails quando o sistema roda em modo teste (banco _LOCAL).' AS NVARCHAR(400)), CAST('SIS' AS VARCHAR(10)), CAST(0 AS BIT)),
        ('EMAIL_ADMIN_ALERTA', N'', 'EMAIL',
         N'Endereço que recebe os alertas técnicos (falha no envio de e-mail, rotina com erro). Vazio = sem alerta.', 'SIS', 1),
        ('EMAIL_TENTATIVAS_MAX', N'5', 'INTEIRO',
         N'Quantas vezes o serviço tenta reenviar um e-mail com falha temporária antes de desistir.', 'SIS', 1),
        ('SENHA_TAMANHO_MINIMO', N'8', 'INTEIRO',
         N'Quantidade mínima de caracteres da senha dos usuários.', 'SIS', 1),
        ('SENHA_TENTATIVAS_BLOQUEIO', N'5', 'INTEIRO',
         N'Tentativas de senha errada seguidas até o usuário ser bloqueado.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_TENTATIVAS', N'10', 'INTEIRO',
         N'Tentativas de login erradas seguidas, de um mesmo computador (com qualquer usuário), até ele ficar em espera. Mínimo 5.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_MINUTOS', N'15', 'INTEIRO',
         N'Minutos que o computador fica em espera depois de errar o login demais, e janela de contagem das tentativas.', 'SIS', 1),
        ('SESSAO_MINUTOS_INATIVIDADE', N'30', 'INTEIRO',
         N'Minutos sem uso até a sessão expirar e pedir login de novo.', 'SIS', 1),
        ('ANEXO_PASTA_RAIZ', N'C:\SistemaCMJ_Arquivos\Anexos', 'TEXTO',
         N'Pasta do servidor onde os anexos são gravados (o banco guarda só a referência).', 'SIS', 0),
        ('ANEXO_TAMANHO_MAX_MB', N'20', 'INTEIRO',
         N'Tamanho máximo de cada anexo, em MB.', 'SIS', 1),
        ('LOG_PASSO_DIAS_RETENCAO', N'90', 'INTEIRO',
         N'Dias que o log passo a passo das rotinas é guardado (mínimo 7). O log de erros não é apagado.', 'SIS', 1),
        ('SENHA_PBKDF2_ITERACOES', N'600000', 'INTEIRO',
         N'Iterações do PBKDF2-SHA256 usadas pela API ao gravar senha (mínimo aceito: 100000).', 'SIS', 0),
        ('IDENTIDADE_PASTA', N'C:\SistemaCMJ_Arquivos\Identidade', 'TEXTO',
         N'Pasta do servidor com os arquivos de identidade visual do cliente (logomarcas).', 'SIS', 0),
        ('EMPRESA_LOGO', N'logo.png', 'ARQUIVO',
         N'Logomarca vertical completa (documentos, contratos, telas grandes). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_HORIZONTAL', N'logo_horizontal.png', 'ARQUIVO',
         N'Logomarca horizontal (cabeçalho do sistema e dos relatórios). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_EMAIL', N'logo_email.png', 'ARQUIVO',
         N'Logomarca pequena do cabeçalho dos e-mails. Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_SIMBOLO', N'logo_simbolo.png', 'ARQUIVO',
         N'Só o símbolo da logomarca (menu recolhido, ícone). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_COR_PRINCIPAL', N'#D43414', 'COR',
         N'Cor principal do cliente: cabeçalhos do sistema, dos relatórios e dos e-mails informativos.', 'SIS', 1),
        ('EMPRESA_COR_SECUNDARIA', N'#A8A8A8', 'COR',
         N'Cor secundária do cliente (detalhes, linhas, textos de apoio).', 'SIS', 1),
        ('EMAIL_COR_ALERTA', N'#E65100', 'COR',
         N'Cor dos avisos de alerta (vencido, falha, divergência). Diferente da cor principal.', 'SIS', 1),
        ('EMAIL_COR_SUCESSO', N'#2E7D32', 'COR',
         N'Cor das confirmações (pagamento recebido, envio concluído).', 'SIS', 1),
        ('EMAIL_DOMINIO_INTERNO', N'', 'TEXTO',
         N'Domínio(s) do e-mail da empresa (ex.: cmj.com.br), separados por vírgula. Esses endereços saem pela conta interna; os demais pela externa. Vazio = todos pela interna.', 'SIS', 1),
        ('SISTEMA_NOME', N'SisCMJ', 'TEXTO',
         N'Nome do sistema mostrado nas telas, nos e-mails (rodapé e remetente) e nos relatórios. Só o administrador geral altera.', 'SIS', 0),
        ('EMAIL_LOGO_MODO', N'EMBUTIDA', 'TEXTO',
         N'Logomarca nos e-mails: EMBUTIDA (vai dentro do e-mail), ENDERECO (puxada do endereço público EMAIL_LOGO_ENDERECO, não aparece como anexo) ou SEM_IMAGEM (só a faixa colorida).', 'SIS', 0),
        ('EMAIL_LOGO_ENDERECO', N'', 'TEXTO',
         N'Endereço público (https://...) da logomarca, usado quando EMAIL_LOGO_MODO = ENDERECO.', 'SIS', 0),
        ('EMAIL_LOGO_NOME_ARQUIVO', N'CMJ.png', 'TEXTO',
         N'Nome com que a logomarca embutida aparece para quem recebe o e-mail (ex.: CMJ.png).', 'SIS', 0),
        ('EMAIL_LOCAL_LIBERADOS', N'', 'TEXTO',
         N'Só no banco de teste (_LOCAL): tipos de e-mail que saem para os destinatários reais em vez de irem para o EMAIL_TESTE, separados por vírgula (ex.: COMUNICADO). Vazio = todos desviados. Não tem efeito em produção.', 'SIS', 0),
        ('EMAIL_MINUTOS_PRESO', N'15', 'INTEIRO',
         N'Minutos que um e-mail pode ficar "processando" antes de voltar para a fila (serviço parou no meio). Mínimo 5.', 'SIS', 1),
        ('BACKUP_PASTA', N'C:\SistemaCMJ_Arquivos\Backup', 'TEXTO',
         N'Pasta do servidor onde ficam os backups do banco.', 'SIS', 0),
        ('BACKUP_PASTA_EXTERNA', N'', 'TEXTO',
         N'Pasta fora do servidor (disco externo ou pasta sincronizada com a nuvem) para onde os backups são copiados. Vazio = não copia.', 'SIS', 0),
        ('BACKUP_DIAS_MANTER', N'7', 'INTEIRO',
         N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados.', 'SIS', 0),
        ('BACKUP_NUVEM_MANTER', N'1', 'INTEIRO',
         N'Quantos backups completos ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA). 0 = não copia.', 'SIS', 0),
        ('BACKUP_HORAS_ALERTA_COMPLETO', N'26', 'INTEIRO',
         N'Avisa por e-mail se o último backup completo sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_HORAS_ALERTA_LOG', N'3', 'INTEIRO',
         N'Avisa por e-mail se o último backup do log (de hora em hora) sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_DIAS_ALERTA_TESTE', N'8', 'INTEIRO',
         N'Avisa por e-mail se o último teste de restauração sem erro tiver mais dias que isto.', 'SIS', 0),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', N'10', 'INTEIRO',
         N'Quantidade mínima de letras do motivo obrigatório ao pedir uma restauração de backup pela tela.', 'SIS', 0),
        ('ATUALIZACAO_PASTA', N'C:\SistemaCMJ_Arquivos\Atualizacoes', 'TEXTO',
         N'Pasta do servidor onde ficam os pacotes de atualização e o certificado usados pela tela Instalação e manutenção.', 'SIS', 0),
        ('EMAIL_RODAPE_CNPJ', N'N', 'SN',
         N'Mostrar o CNPJ da empresa no rodapé dos e-mails enviados a clientes e terceiros (S/N).', 'SIS', 1),
        ('CIDADE_PADRAO', N'Poços de Caldas', 'TEXTO',
         N'Cidade sugerida nos cadastros e nos documentos.', 'CAD', 1),
        ('SENHA_PROVISORIA_PADRAO', N'@12345', 'TEXTO',
         N'Senha provisória dada pelo botão Reiniciar senha da tela de Usuários. O usuário é obrigado a trocá-la no primeiro acesso.', 'SIS', 0),
        ('SENHA_PROVISORIA_HORAS', N'24', 'INTEIRO',
         N'Horas que a senha provisória vale. Passado esse tempo sem o usuário trocar, o login recusa e é preciso reiniciar a senha de novo. 0 = não vence. Não vale para o administrador geral.', 'SIS', 1),
        ('LIXEIRA_ATIVA', N'S', 'SN',
         N'S = o botão Excluir das telas manda o registro para a lixeira (recuperável). N = a lixeira fica desligada e só é possível desativar.', 'SIS', 1),
        ('LIXEIRA_DIAS_GUARDA', N'90', 'INTEIRO',
         N'Dias que um registro excluído fica na lixeira antes de ser apagado de vez (mínimo 1). Cada tela pode ter prazo próprio na configuração das tabelas; vazio = vale este.', 'SIS', 1),
        ('LIXEIRA_AVISO_DIAS', N'1', 'INTEIRO',
         N'Com quantos dias de antecedência o e-mail avisa o que será apagado de vez da lixeira. 0 = sem aviso.', 'SIS', 1),
        ('LIXEIRA_AVISO_GRUPO', N'LIXEIRA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do que será apagado da lixeira (tela Grupos de e-mail).', 'SIS', 1),
        ('LIXEIRA_LIMPEZA_ATIVA', N'S', 'SN',
         N'S = a rotina diária apaga de vez o que passou do prazo da lixeira. N = nada é apagado (o aviso continua saindo).', 'SIS', 1),
        ('NOVIDADES_AVISO_ATIVO', N'S', 'SN',
         N'S = depois de cada atualização, cada usuário vê uma vez a janela "O que há de novo" com as notas da versão. N = não mostra (as notas continuam em Sistema › Versões).', 'SIS', 1),
        ('NOVIDADES_VERSOES_MAX', N'3', 'INTEIRO',
         N'Quantas versões, no máximo, a janela "O que há de novo" mostra de uma vez (as mais novas); as outras ficam em Sistema › Versões.', 'SIS', 1),
        ('VERSAO_AVISO_EMAIL_ATIVO', N'S', 'SN',
         N'S = cada atualização concluída manda a nota da versão por e-mail ao grupo do parâmetro VERSAO_AVISO_GRUPO. N = não manda.', 'SIS', 1),
        ('VERSAO_AVISO_GRUPO', N'VERSAO_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe a nota da versão depois de cada atualização (tela Grupos de e-mail).', 'SIS', 1),
        ('PARCEIRO_ROTULO', N'Parceiro', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (singular). Ex.: Parceiro.', 'CAD', 0),
        ('PARCEIRO_ROTULO_PLURAL', N'Parceiros', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (plural). Ex.: Parceiros.', 'CAD', 0),
        ('CEP_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CEP, o servidor consulta o endereço na internet (ViaCEP; reserva BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CEP_URL_PRINCIPAL', N'https://viacep.com.br/ws/{cep}/json/', 'TEXTO',
         N'Endereço da consulta principal de CEP ({cep} = 8 dígitos). Formato de resposta do ViaCEP.', 'CAD', 0),
        ('CEP_URL_RESERVA', N'https://brasilapi.com.br/api/cep/v1/{cep}', 'TEXTO',
         N'Endereço da consulta de CEP usada quando a principal falha ({cep} = 8 dígitos). Formato da BrasilAPI. Vazio = sem reserva.', 'CAD', 0),
        ('CEP_CACHE_DIAS', N'180', 'INTEIRO',
         N'Dias que um endereço consultado fica guardado antes de consultar de novo na internet.', 'CAD', 1),
        ('CNPJ_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CNPJ, o servidor consulta razão social, nome fantasia, endereço e situação na Receita (BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CNPJ_URL', N'https://brasilapi.com.br/api/cnpj/v1/{cnpj}', 'TEXTO',
         N'Endereço da consulta de CNPJ ({cnpj} = 14 caracteres). Formato da BrasilAPI.', 'CAD', 0),
        ('CONSULTA_TEMPO_LIMITE_SEG', N'8', 'INTEIRO',
         N'Segundos de espera de cada consulta na internet (CEP, CNPJ) antes de desistir e deixar digitar à mão.', 'CAD', 0),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CPF ou CNPJ válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_ENDERECO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CEP, logradouro, número, bairro, cidade e UF.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_EMAIL', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige e-mail principal (ou de cobrança) válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_TELEFONE', N'N', 'SN',
         N'Cadastro apto para cobrança (boleto): exige celular ou telefone.', 'CAD', 1),
        ('CENTRO_ENCERRADO_BLOQUEIA', N'S', 'SN',
         N'Lançamento novo com data depois do encerramento do centro de custo (obra entregue): S = bloqueia; N = só avisa.', 'CAD', 1),
        ('SELETOR_LIMITE', N'50', 'INTEIRO',
         N'Máximo de linhas mostradas nas escolhas com busca (conta do plano, centro de custo, conta bancária).', 'CAD', 0),
        ('FILTRO_SALVO_MAX', N'20', 'INTEIRO',
         N'Quantos filtros salvos cada usuário pode ter em cada lista (ex.: "Vencidos da CMJ" em Contas a receber).', 'SIS', 1),
        ('AMBIENTE', N'PRODUCAO', 'TEXTO',
         N'PRODUCAO = sistema oficial. TESTE = instalação de teste (homologação): faixa "AMBIENTE DE TESTE" em todas as telas e todos os e-mails desviados para AMBIENTE_TESTE_EMAILS, com "[TESTE]" no assunto. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_EMAILS', N'', 'TEXTO',
         N'Só no AMBIENTE = TESTE: endereços que recebem TODOS os e-mails do sistema, no lugar dos destinatários reais (separados por ponto e vírgula). Vazio = vale o EMAIL_TESTE. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_DICAS', N'S', 'SN',
         N'Só no AMBIENTE = TESTE: S = cada e-mail traz no topo para quem iria em produção e as dicas do que pode ser configurado nele. N = só o aviso de teste.', 'SIS', 1),
        ('MODULOS_MOTIVO_OBRIGATORIO', N'S', 'SN',
         N'Tela Sistema › Módulos e telas: S = ligar, desligar ou deixar só para teste exige o motivo (fica no histórico). N = motivo opcional.', 'SIS', 0),
        ('MODULOS_AVISO_TELAS_NOVAS', N'S', 'SN',
         N'S = o administrador geral vê o aviso "telas novas esperando liberação" (telas que chegaram desligadas numa versão nova). N = sem aviso.', 'SIS', 0),
        ('CALENDARIO_ANO_INICIAL', N'2000', 'INTEIRO',
         N'Calendário de dias úteis: primeiro ano guardado pronto (datas antes dele são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_ANOS_FRENTE', N'15', 'INTEIRO',
         N'Calendário de dias úteis: quantos anos depois do atual ficam guardados prontos (datas depois são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_SABADO_EMPRESA', N'N', 'SN',
         N'S = a empresa tem expediente no sábado (calendário EMPRESA). N = sábado não é dia útil. O calendário BANCO nunca considera o sábado útil.', 'SIS', 1),
        ('CALENDARIO_AVISO_ANOS', N'5', 'INTEIRO',
         N'Calendário de dias úteis: avisa por e-mail (rotina mensal) e na tela de Feriados quando o calendário pronto tiver menos que estes anos à frente. 0 = não avisa.', 'SIS', 1),
        ('CALENDARIO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do calendário de dias úteis (falha da rotina ou calendário curto).', 'SIS', 1)
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, MODULO, EDITAVEL_ADMIN)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = v.CHAVE);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Feriado.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Feriado] e do [SIS].[Calendario]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Feriados de fábrica (P01, aprovado pelo Celso em 05/12/2026).
                Só insere o que falta, pelo CODIGO (PADRAO_SQL regra 39): o
                que o administrador mudou ou desativou nunca é sobrescrito.
                  - Nacionais fixos (SISTEMA = 1), 20/11 só a partir de 2024
                    (Lei 14.759/2023).
                  - Móveis pela Páscoa (SISTEMA = 1): Carnaval segunda e
                    terça, Sexta-feira da Paixão e Corpus Christi.
                    Quarta-feira de Cinzas é dia útil (decisão do Celso).
                  - 31/12: sem expediente bancário ao público (regra da
                    Febraban); a empresa trabalha (EMPRESA_FECHA = 0).
                  - Municipais da instalação da CMJ, Poços de Caldas/MG
                    (SISTEMA = 0, alteráveis): 13/05 e 06/11. Outra
                    instalação desativa ou troca pela tela de Feriados.
                No fim, garante o SIS.Calendario (a trigger já gera na
                inclusão; a chamada cobre o banco em que nada foi incluído).
                Depende de Carga_SIS_Parametro (CALENDARIO_*).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).
    v1.1 (05/12/2026) - P01b: grupo de e-mail SISTEMA_AVISO (avisos de
                        configuração do sistema; fábrica: administração da
                        CMJ e o Celso, pedido do Celso em 05/12/2026; os
                        próximos avisos usam o mesmo grupo).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Feriado (CODIGO, DESCRICAO, TIPO, DIA, MES, DIAS_PASCOA, ABRANGENCIA, UF, MUNICIPIO,
                         BANCO_FECHA, EMPRESA_FECHA, ANO_INICIO, OBSERVACAO, SISTEMA)
SELECT v.CODIGO, v.DESCRICAO, v.TIPO, v.DIA, v.MES, v.DIAS_PASCOA, v.ABRANGENCIA, v.UF, v.MUNICIPIO,
       v.BANCO_FECHA, v.EMPRESA_FECHA, v.ANO_INICIO, v.OBSERVACAO, v.SISTEMA
FROM (VALUES
        (CAST('CONFRATERNIZACAO' AS VARCHAR(30)), CAST(N'Confraternização Universal' AS NVARCHAR(80)), CAST('FIXO' AS VARCHAR(6)),
         CAST(1 AS TINYINT), CAST(1 AS TINYINT), CAST(NULL AS SMALLINT), CAST('NACIONAL' AS VARCHAR(10)), CAST('' AS CHAR(2)), CAST(N'' AS NVARCHAR(60)),
         CAST(1 AS BIT), CAST(1 AS BIT), CAST(NULL AS SMALLINT), CAST(N'' AS NVARCHAR(400)), CAST(1 AS BIT)),
        ('TIRADENTES',       N'Tiradentes',                                  'FIXO',   21,   4,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('TRABALHO',         N'Dia do Trabalho',                             'FIXO',    1,   5,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('INDEPENDENCIA',    N'Independência do Brasil',                     'FIXO',    7,   9,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('APARECIDA',        N'Nossa Senhora Aparecida',                     'FIXO',   12,  10,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('FINADOS',          N'Finados',                                     'FIXO',    2,  11,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('REPUBLICA',        N'Proclamação da República',                    'FIXO',   15,  11,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('CONSCIENCIA_NEGRA',N'Dia Nacional de Zumbi e da Consciência Negra','FIXO',   20,  11,    NULL, 'NACIONAL',  '',   N'',                1, 1, 2024, N'Feriado nacional a partir de 2024 (Lei 14.759/2023).', 1),
        ('NATAL',            N'Natal',                                       'FIXO',   25,  12,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('FIM_ANO_BANCOS',   N'Último dia do ano (sem expediente bancário)', 'FIXO',   31,  12,    NULL, 'NACIONAL',  '',   N'',                1, 0, NULL, N'Bancos sem atendimento ao público (Febraban); a empresa trabalha.', 1),
        ('CARNAVAL_SEGUNDA', N'Carnaval (segunda-feira)',                    'PASCOA', NULL, NULL, -48,  'NACIONAL',  '',   N'',                1, 1, NULL, N'Ponto facultativo; bancos sem expediente.', 1),
        ('CARNAVAL_TERCA',   N'Carnaval (terça-feira)',                      'PASCOA', NULL, NULL, -47,  'NACIONAL',  '',   N'',                1, 1, NULL, N'Ponto facultativo; bancos sem expediente.', 1),
        ('PAIXAO',           N'Sexta-feira da Paixão',                       'PASCOA', NULL, NULL, -2,   'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('CORPUS_CHRISTI',   N'Corpus Christi',                              'PASCOA', NULL, NULL, 60,   'NACIONAL',  '',   N'',                1, 1, NULL, N'Ponto facultativo; bancos sem expediente.', 1),
        ('POCOS_PADROEIRO',  N'Padroeiro da cidade',                         'FIXO',   13,   5,    NULL, 'MUNICIPAL', 'MG', N'Poços de Caldas', 1, 1, NULL, N'', 0),
        ('POCOS_ANIVERSARIO',N'Aniversário da cidade',                       'FIXO',    6,  11,    NULL, 'MUNICIPAL', 'MG', N'Poços de Caldas', 1, 1, NULL, N'', 0)
     ) v (CODIGO, DESCRICAO, TIPO, DIA, MES, DIAS_PASCOA, ABRANGENCIA, UF, MUNICIPIO, BANCO_FECHA, EMPRESA_FECHA, ANO_INICIO, OBSERVACAO, SISTEMA)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Feriado f WHERE f.CODIGO = v.CODIGO);
GO

EXEC SIS.SIS_Calendario_Gerar;
GO

INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'SISTEMA_AVISO', N'Avisos do sistema',
       N'Recebem os avisos de configuração e funcionamento do sistema (ex.: calendário de dias úteis curto ou rotina com falha): administradora do sistema e administrador geral.', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'SISTEMA_AVISO');

INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
SELECT g.ID_GRUPO_EMAIL, v.EMAIL, v.NOME, N'instalacao'
FROM SIS.Grupo_Email g
CROSS JOIN (VALUES (CAST(N'construtora.m.judice@gmail.com' AS NVARCHAR(200)), CAST(N'Administração do sistema' AS NVARCHAR(100))),
                   (N'celsofreitas62@gmail.com', N'Celso de Freitas (administrador geral)')) v (EMAIL, NOME)
WHERE g.CODIGO = 'SISTEMA_AVISO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email_Destinatario d WHERE d.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL);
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
         N'SIS.SIS_Calendario_Processar', 'SIS', 'MENSAL', 0, '05:20', '', 1, 10)
     ) v (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, MODULO, FREQUENCIA, INTERVALO, HORARIO, DIAS, DIA_MES, LIMITE)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Rotina r WHERE r.CODIGO = v.CODIGO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Email_Tipo_Dica]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026
  Descrição   : Dicas de configuração dos tipos de e-mail que o sistema manda
                (aparecem nos e-mails do ambiente de teste). Só insere o que
                falta (PADRAO_SQL regra 39). Tipo de e-mail novo: acrescentar
                aqui a linha dele.

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28b2): todos (*), ALERTA, ALERTA_EMAIL,
                        NOTA_VERSAO, LIXEIRA_AVISO, COMUNICADO e COMUNICADO_PREVIA.
    v1.1 (05/12/2026) - P01b: CALENDARIO_AVISO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Email_Tipo_Dica (TIPO, NOME, DICAS)
SELECT v.TIPO, v.NOME, v.DICAS
FROM (VALUES
        ('*', N'Todos os e-mails',
         N'Nome do sistema no remetente e nos textos: parâmetro SISTEMA_NOME (Sistema › Configuração › Parâmetros).|Logomarca e cores do e-mail: parâmetros EMPRESA_LOGO_EMAIL, EMPRESA_COR_PRINCIPAL e EMAIL_COR_ALERTA.|CNPJ no rodapé dos e-mails a clientes e terceiros: parâmetro EMAIL_RODAPE_CNPJ.|Ver tudo o que o sistema mandou, reenviar ou cancelar: Sistema › E-mails › E-mails enviados.'),
        ('ALERTA', N'Alerta técnico (backup, atualização, restauração)',
         N'Quem recebe: o endereço do parâmetro EMAIL_ADMIN_ALERTA.|Quando o atraso do backup vira alerta: parâmetros BACKUP_HORAS_ALERTA_COMPLETO, BACKUP_HORAS_ALERTA_LOG e BACKUP_DIAS_ALERTA_TESTE.|Situação dos backups e restauração: Sistema › Backups.'),
        ('ALERTA_EMAIL', N'Aviso de e-mail que não saiu',
         N'Quem recebe: o endereço do parâmetro EMAIL_ADMIN_ALERTA.|Reenviar ou cancelar o e-mail com problema: Sistema › E-mails › E-mails enviados.'),
        ('NOTA_VERSAO', N'Nota de versão nova instalada',
         N'Quem recebe: o grupo de e-mail do parâmetro VERSAO_AVISO_GRUPO (Sistema › E-mails › Grupos de e-mail).|Ligar ou desligar este e-mail: parâmetro VERSAO_AVISO_EMAIL_ATIVO.|Janela "O que há de novo" nas telas: parâmetros NOVIDADES_AVISO_ATIVO e NOVIDADES_VERSOES_MAX. Todas as notas: Sistema › Versões.'),
        ('LIXEIRA_AVISO', N'Aviso do que vai ser apagado da lixeira',
         N'Quem recebe: o grupo de e-mail do parâmetro LIXEIRA_AVISO_GRUPO (Sistema › E-mails › Grupos de e-mail).|Com quantos dias de antecedência avisa: parâmetro LIXEIRA_AVISO_DIAS.|Quanto tempo fica guardado: parâmetro LIXEIRA_DIAS_GUARDA ou o prazo de cada tela (Sistema › Lixeira › aba Prazos).'),
        ('COMUNICADO', N'Comunicado (boletim)',
         N'Quem recebe: os grupos de e-mail do comunicado (Sistema › E-mails › Grupos de e-mail).|Conta de envio: a Externa, quando existir o e-mail do domínio da empresa; até lá sai pela conta interna.'),
        ('COMUNICADO_PREVIA', N'Prévia de comunicado para aprovar',
         N'Quem recebe a prévia: o grupo de aprovação do comunicado (Sistema › E-mails › Grupos de e-mail).|O comunicado só sai para os destinatários depois de aprovado.'),
        ('CALENDARIO_AVISO', N'Aviso do calendário de dias úteis',
         N'Quem recebe: o grupo de e-mail do parâmetro CALENDARIO_AVISO_GRUPO (fábrica: SISTEMA_AVISO; Sistema › E-mails › Grupos de e-mail).|Quando avisa: falha da rotina "Calendário: estender" ou calendário pronto com menos anos à frente que o parâmetro CALENDARIO_AVISO_ANOS.|Situação e botão Refazer calendário: Cadastros › Feriados.')
     ) v (TIPO, NOME, DICAS)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Email_Tipo_Dica d WHERE d.TIPO = v.TIPO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/Carga_CAD_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Item] e [SIS].[Item_Acao] dos módulos CAD e BANCO
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Telas da etapa 03a no menu: Cadastros (Empresas, Pessoas, Centros de
                custo, Plano de contas) e Bancos (Contas bancárias, Bancos), com as
                ações de cada tela. Só insere o que falta (regra 39). Telas de módulo
                novo nascem DESABILITADAS (HABILITADO = 0): o administrador geral liga
                na tela "Módulos e telas" quando quiser liberar. Acertado também em
                item já existente: TABELAS_DA_TELA (itens só mudam por carga).

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 03a).
    v1.1 (22/11/2026) - Etapa 04b (P20): ações DESATIVAR (o antigo Excluir) e
                        DESFAZER nas telas de cadastro; DESATIVAR nasce com
                        quem já tinha EXCLUIR (perfil e exceção do usuário),
                        porque até aqui o Excluir só desativava.
    v1.2 (25/11/2026) - Etapa 04d (P12): tela CAD_PARCEIRO_TIPO (Tipos de
                        parceiro) e CAD.Pessoa_Tipo nas tabelas da tela CAD_PESSOA.
    v1.3 (05/12/2026) - P01b: tela CAD_FERIADO (Feriados, tabela SIS.Feriado;
                        nasce desligada, liberada em Sistema › Módulos e telas).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaItem;

SELECT v.MODULO, v.CODIGO, v.NOME, v.CAMINHO, v.ORDEM, v.TABELAS
INTO #CargaItem
FROM (VALUES
        (CAST('CAD' AS VARCHAR(10)), CAST('CAD_EMPRESA' AS VARCHAR(40)), CAST(N'Empresas' AS NVARCHAR(80)), CAST('cad/empresas.html' AS VARCHAR(200)),
         CAST(10 AS SMALLINT), CAST('CAD.Empresa' AS VARCHAR(500))),
        ('CAD',   'CAD_PESSOA',       N'Pessoas',          'cad/pessoas.html',        20, 'CAD.Pessoa,CAD.Pessoa_Contato,CAD.Pessoa_Vinculo,CAD.Pessoa_Dado_Bancario,CAD.Pessoa_Tipo'),
        ('CAD',   'CAD_PARCEIRO_TIPO', N'Tipos de parceiro', 'cad/parceiro-tipos.html', 25, 'CAD.Parceiro_Tipo'),
        ('CAD',   'CAD_FERIADO',      N'Feriados',         'cad/feriados.html',       50, 'SIS.Feriado'),
        ('CAD',   'CAD_CENTRO_CUSTO', N'Centros de custo', 'cad/centros-custo.html',  30, 'CAD.Centro_Custo'),
        ('CAD',   'CAD_PLANO_CONTA',  N'Plano de contas',  'cad/plano-contas.html',   40, 'CAD.Plano_Grupo,CAD.Plano_Subgrupo,CAD.Plano_Conta'),
        ('BANCO', 'BANCO_CONTA',      N'Contas bancárias', 'banco/contas.html',       10, 'BANCO.Conta'),
        ('BANCO', 'BANCO_BANCO',      N'Bancos',           'banco/bancos.html',       20, 'BANCO.Banco')
     ) v (MODULO, CODIGO, NOME, CAMINHO, ORDEM, TABELAS);

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, c.CODIGO, c.NOME, 'TELA', c.CAMINHO, c.ORDEM, 0, 0, c.TABELAS
FROM #CargaItem c
INNER JOIN SIS.Modulo m ON m.CODIGO = c.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = c.CODIGO);

UPDATE i
   SET i.TABELAS_DA_TELA = c.TABELAS, i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
INNER JOIN #CargaItem c ON c.CODIGO = i.CODIGO
WHERE i.TABELAS_DA_TELA <> c.TABELAS;

DROP TABLE IF EXISTS #CargaItem;
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES
        (CAST('CAD_EMPRESA' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))),
        ('CAD_EMPRESA', 'INCLUIR'), ('CAD_EMPRESA', 'ALTERAR'), ('CAD_EMPRESA', 'EXCLUIR'), ('CAD_EMPRESA', 'EXPORTAR'),
        ('CAD_PESSOA', 'VER'), ('CAD_PESSOA', 'INCLUIR'), ('CAD_PESSOA', 'ALTERAR'), ('CAD_PESSOA', 'EXCLUIR'), ('CAD_PESSOA', 'EXPORTAR'),
        ('CAD_CENTRO_CUSTO', 'VER'), ('CAD_CENTRO_CUSTO', 'INCLUIR'), ('CAD_CENTRO_CUSTO', 'ALTERAR'), ('CAD_CENTRO_CUSTO', 'EXCLUIR'), ('CAD_CENTRO_CUSTO', 'EXPORTAR'),
        ('CAD_PLANO_CONTA', 'VER'), ('CAD_PLANO_CONTA', 'INCLUIR'), ('CAD_PLANO_CONTA', 'ALTERAR'), ('CAD_PLANO_CONTA', 'EXCLUIR'), ('CAD_PLANO_CONTA', 'EXPORTAR'),
        ('BANCO_CONTA', 'VER'), ('BANCO_CONTA', 'INCLUIR'), ('BANCO_CONTA', 'ALTERAR'), ('BANCO_CONTA', 'EXCLUIR'), ('BANCO_CONTA', 'EXPORTAR'),
        ('BANCO_BANCO', 'VER'), ('BANCO_BANCO', 'INCLUIR'), ('BANCO_BANCO', 'ALTERAR'), ('BANCO_BANCO', 'EXPORTAR'),
        ('CAD_PARCEIRO_TIPO', 'VER'), ('CAD_PARCEIRO_TIPO', 'INCLUIR'), ('CAD_PARCEIRO_TIPO', 'ALTERAR'), ('CAD_PARCEIRO_TIPO', 'EXCLUIR'),
        ('CAD_PARCEIRO_TIPO', 'DESATIVAR'), ('CAD_PARCEIRO_TIPO', 'EXPORTAR'), ('CAD_PARCEIRO_TIPO', 'DESFAZER'),
        ('CAD_FERIADO', 'VER'), ('CAD_FERIADO', 'INCLUIR'), ('CAD_FERIADO', 'ALTERAR'), ('CAD_FERIADO', 'DESATIVAR'),
        ('CAD_FERIADO', 'EXPORTAR'), ('CAD_FERIADO', 'DESFAZER')
     ) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

DECLARE @NovosDesativar TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL);
DECLARE @IdExcluir INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'EXCLUIR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM INTO @NovosDesativar (ID_ITEM_ACAO, ID_ITEM)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('CAD_EMPRESA' AS VARCHAR(40))), ('CAD_PESSOA'), ('CAD_CENTRO_CUSTO'), ('CAD_PLANO_CONTA'), ('BANCO_CONTA')) v (ITEM)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = 'DESATIVAR'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

-- quem tinha EXCLUIR (que desativava) recebe DESATIVAR, só quando a ação nasce
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosDesativar n
INNER JOIN SIS.Item_Acao ie ON ie.ID_ITEM = n.ID_ITEM AND ie.ID_ACAO = @IdExcluir
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ie.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosDesativar n
INNER JOIN SIS.Item_Acao ie ON ie.ID_ITEM = n.ID_ITEM AND ie.ID_ACAO = @IdExcluir
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ie.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('CAD_EMPRESA' AS VARCHAR(40))), ('CAD_PESSOA'), ('CAD_CENTRO_CUSTO'), ('CAD_PLANO_CONTA'), ('BANCO_CONTA'), ('BANCO_BANCO')) v (ITEM)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = 'DESFAZER'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tabela_Config.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Tabela_Config] e do grupo de e-mail da lixeira
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Configuração do desfazer e da lixeira por tabela (P20,
                docs/requisitos/Lixeira_Desfazer.md). Inclui o que falta e
                acerta a parte técnica (filhas, campos, descrição) das que já
                existem; o prazo próprio (DIAS_GUARDA) é da CMJ e nunca é
                mudado por aqui.
                Grupo de e-mail LIXEIRA_AVISO (aviso do que será apagado):
                nasce com o e-mail interno do sistema; a CMJ ajusta na tela
                Grupos de e-mail.
                Idempotente.
  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04b).
    v1.1 (25/11/2026) - Etapa 04d: CAD.Pessoa_Tipo (filha da Pessoa) e CAD.Parceiro_Tipo.
    v1.2 (25/11/2026) - Etapa 04f: FIN.Lancamento (lixeira, parcelas vão junto,
                        trava própria FIN_Lancamento_Trava_Conferir: só manual,
                        sem baixa, mês fechado de conta contábil) e FIN.Parcela
                        (desfazer; inclusão de parcela não é desfeita).
                        PROC_VALIDAR entra também pela carga.
    v1.3 (26/11/2026) - Etapa 04f2c (P27): FIN.Lancamento_Pendencia (filha
                        do lançamento) e FIN.Pendencia_Tipo (lixeira).
    v1.4 (05/12/2026) - P01b: SIS.Feriado (histórico e desfazer; sem lixeira:
                        feriado se desativa).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaConfig;

SELECT v.TABELA, v.DESFAZER, v.LIXEIRA, v.BLOQUEADOS, v.UNICOS, v.FILHAS, v.INCLUSAO, v.EXCLUSAO, v.DESCRICAO
INTO #CargaConfig
FROM (VALUES
        (CAST(N'CAD.Pessoa' AS NVARCHAR(256)), CAST(1 AS BIT), CAST(1 AS BIT), CAST(N'' AS NVARCHAR(1000)), CAST(N'CPF_CNPJ' AS NVARCHAR(400)),
         CAST(N'CAD.Pessoa_Contato.ID_PESSOA,CAD.Pessoa_Vinculo.ID_PESSOA,CAD.Pessoa_Dado_Bancario.ID_PESSOA,CAD.Pessoa_Tipo.ID_PESSOA' AS NVARCHAR(1000)),
         CAST('LIXEIRA' AS VARCHAR(10)), CAST('RECUSAR' AS VARCHAR(10)),
         CAST(N't.NOME + CASE WHEN t.CPF_CNPJ <> '''' THEN N'' ('' + CONVERT(NVARCHAR(20), t.CPF_CNPJ) + N'')'' ELSE N'''' END' AS NVARCHAR(1000))),
        (N'CAD.Pessoa_Contato',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(20), t.TIPO) + N'': '' + t.VALOR'),
        (N'CAD.Pessoa_Tipo',          1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Tipo '' + CAST(t.ID_PARCEIRO_TIPO AS NVARCHAR(10))'),
        (N'CAD.Parceiro_Tipo',        1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Pessoa_Vinculo',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Vínculo '' + CONVERT(NVARCHAR(30), t.TIPO)'),
        (N'CAD.Pessoa_Dado_Bancario', 1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Conta '' + CONVERT(NVARCHAR(20), t.AGENCIA) + N'' / '' + CONVERT(NVARCHAR(30), t.CONTA)'),
        (N'CAD.Empresa',              1, 1, N'', N'CNPJ', N'', 'LIXEIRA', 'RECUSAR', N't.RAZAO_SOCIAL'),
        (N'CAD.Centro_Custo',         1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N'CONVERT(NVARCHAR(30), t.CODIGO) + N'' - '' + t.DESCRICAO'),
        (N'CAD.Plano_Grupo',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Subgrupo',       1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Conta',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Conta',              1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Banco',              1, 0, N'', N'', N'', 'RECUSAR', 'RECUSAR', N'CONVERT(NVARCHAR(10), t.CODIGO) + N'' - '' + t.NOME'),
        (N'SIS.Usuario',              1, 0, N'SENHA_HASH,SENHA_SALT,SENHA_ITERACOES,SENHA_ALGORITMO,DT_SENHA,TROCAR_SENHA,TENTATIVAS_ERRADAS,DT_ULTIMO_LOGIN,BLOQUEADO,DT_BLOQUEIO,INTERNO',
         N'', N'SIS.Usuario_Permissao.ID_USUARIO', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(100), t.LOGIN) + N'' - '' + t.NOME'),
        (N'SIS.Usuario_Permissao',    1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'SIS.Perfil',               1, 0, N'NIVEL_ADMIN', N'', N'SIS.Perfil_Permissao.ID_PERFIL', 'DESATIVAR', 'RECUSAR', N't.NOME'),
        (N'SIS.Perfil_Permissao',     1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'FIN.Lancamento',           1, 1, N'TIPO,ORIGEM,ID_ORIGEM,ID_LOTE,CODIGO_ACCESS,ORIGEM_ACCESS,ID_PEDIDO_COMPRA', N'', N'FIN.Parcela.ID_LANCAMENTO,FIN.Lancamento_Pendencia.ID_LANCAMENTO', 'LIXEIRA', 'RECUSAR',
         N'CASE t.TIPO WHEN ''P'' THEN N''A pagar '' ELSE N''A receber '' END + CASE WHEN t.DOCUMENTO <> N'''' THEN N''doc. '' + t.DOCUMENTO + N'' - '' ELSE N'''' END + t.HISTORICO + N'' ('' + CONVERT(NVARCHAR(30), t.VALOR_TOTAL) + N'')'''),
        (N'FIN.Parcela',              1, 0, N'VALOR_BAIXADO,SITUACAO,ID_LANCAMENTO,CODIGO_ACCESS,ID_LOTE', N'', N'', 'RECUSAR', 'RECUSAR',
         N'N''Parcela '' + CONVERT(NVARCHAR(5), t.NUMERO) + N''/'' + CONVERT(NVARCHAR(5), t.QTD_PARCELAS) + N'' venc. '' + CONVERT(NVARCHAR(10), t.DT_VENCIMENTO, 103)')
        ,(N'FIN.Lancamento_Pendencia', 1, 0, N'ID_LANCAMENTO,ORIGEM', N'', N'', 'DESATIVAR', 'RECUSAR',
         N'N''Pendência '' + CASE t.SITUACAO WHEN ''RESOLVIDA'' THEN N''resolvida'' ELSE N''aberta'' END + N'' (tipo '' + CAST(t.ID_PENDENCIA_TIPO AS NVARCHAR(10)) + N'')'''),
        (N'FIN.Pendencia_Tipo',       1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'SIS.Feriado',              1, 0, N'SISTEMA,CODIGO', N'', N'', 'DESATIVAR', 'RECUSAR', N't.DESCRICAO')
     ) v (TABELA, DESFAZER, LIXEIRA, BLOQUEADOS, UNICOS, FILHAS, INCLUSAO, EXCLUSAO, DESCRICAO);

INSERT INTO SIS.Tabela_Config (TABELA, PERMITE_DESFAZER, PERMITE_LIXEIRA, CAMPOS_BLOQUEADOS, CAMPOS_UNICOS, TABELAS_FILHAS, DESFAZER_INCLUSAO, DESFAZER_EXCLUSAO, DESCRICAO_SQL, USUARIO_CRIACAO)
SELECT c.TABELA, c.DESFAZER, c.LIXEIRA, c.BLOQUEADOS, c.UNICOS, c.FILHAS, c.INCLUSAO, c.EXCLUSAO, c.DESCRICAO, N'instalacao'
FROM #CargaConfig c
WHERE OBJECT_ID(c.TABELA, N'U') IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM SIS.Tabela_Config t WHERE t.TABELA = c.TABELA);

UPDATE t
   SET t.PERMITE_DESFAZER = c.DESFAZER, t.PERMITE_LIXEIRA = c.LIXEIRA, t.CAMPOS_BLOQUEADOS = c.BLOQUEADOS, t.CAMPOS_UNICOS = c.UNICOS,
       t.TABELAS_FILHAS = c.FILHAS, t.DESFAZER_INCLUSAO = c.INCLUSAO, t.DESFAZER_EXCLUSAO = c.EXCLUSAO, t.DESCRICAO_SQL = c.DESCRICAO,
       t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN #CargaConfig c ON c.TABELA = t.TABELA
WHERE t.PERMITE_DESFAZER <> c.DESFAZER OR t.PERMITE_LIXEIRA <> c.LIXEIRA OR t.CAMPOS_BLOQUEADOS <> c.BLOQUEADOS OR t.CAMPOS_UNICOS <> c.UNICOS
   OR t.TABELAS_FILHAS <> c.FILHAS OR t.DESFAZER_INCLUSAO <> c.INCLUSAO OR t.DESFAZER_EXCLUSAO <> c.EXCLUSAO OR t.DESCRICAO_SQL <> c.DESCRICAO;

UPDATE t
   SET t.PROC_VALIDAR = v.PROC_VALIDAR, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN (VALUES (CAST(N'FIN.Lancamento' AS NVARCHAR(256)), CAST(N'FIN.FIN_Lancamento_Trava_Conferir' AS NVARCHAR(256))),
                   (N'FIN.Parcela', N'FIN.FIN_Lancamento_Trava_Conferir')) v (TABELA, PROC_VALIDAR) ON v.TABELA = t.TABELA
WHERE t.PROC_VALIDAR <> v.PROC_VALIDAR;

DROP TABLE IF EXISTS #CargaConfig;
GO

INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'LIXEIRA_AVISO', N'Aviso da lixeira', N'Recebem o aviso diário do que será apagado de vez da lixeira (Sistema › Lixeira).', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'LIXEIRA_AVISO');

INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
SELECT g.ID_GRUPO_EMAIL, N'construtora.m.judice@gmail.com', N'Administração do sistema', N'instalacao'
FROM SIS.Grupo_Email g
WHERE g.CODIGO = 'LIXEIRA_AVISO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email_Destinatario d WHERE d.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL);
GO

PRINT N'Pacote p01b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
