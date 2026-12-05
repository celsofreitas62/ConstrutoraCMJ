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
