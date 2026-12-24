/*******************************************************************************
  Objeto      : [FIN].[FIN_Conferencia_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Casos da conferência diária (P25, tela
                FIN_CONFERENCIA, FIN-0017). @Situacao: ABERTO (padrão), RESOLVIDO,
                IGNORADO ou TODOS. Até @MaxLinhas; QTD_TOTAL diz quantos há.
                Permissão: VER em FIN_CONFERENCIA.
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Conferencia_Listar]
    @IdUsuario  INT,
    @Situacao   VARCHAR(10) = 'ABERTO',
    @MaxLinhas  INT         = 2000
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Conferencia_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CONFERENCIA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conferência diária.', 1;
        SET @Situacao  = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, 'ABERTO'))));
        SET @MaxLinhas = CASE WHEN ISNULL(@MaxLinhas, 0) BETWEEN 1 AND 5000 THEN @MaxLinhas ELSE 2000 END;
        IF @Situacao NOT IN ('ABERTO', 'RESOLVIDO', 'IGNORADO', 'TODOS')
            THROW 50001, N'Situação inválida.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT TOP (@MaxLinhas) c.ID_CONFERENCIA_CASO, c.REGRA, r.NOME AS REGRA_NOME, r.GRAVIDADE, r.ORIENTACAO, r.PARAMETRO, c.ID_REGISTRO, c.ID_EMPRESA,
               CAST(ISNULL(ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL), N'') AS NVARCHAR(150)) AS EMPRESA,
               c.DATA, c.VALOR, c.DESCRICAO, c.LINK, c.SITUACAO, c.DT_ACHADO, c.DT_AVISO, c.DT_RESOLVIDO, c.RESOLUCAO, c.DT_IGNORADO, c.USUARIO_IGNORADO, c.MOTIVO_IGNORADO,
               COUNT(*) OVER () AS QTD_TOTAL
        FROM FIN.Conferencia_Caso c WITH (NOLOCK)
        INNER JOIN FIN.fn_FIN_Conferencia_Regras() r ON r.CODIGO = c.REGRA
        LEFT JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE @Situacao = 'TODOS' OR c.SITUACAO = @Situacao
        ORDER BY CASE c.SITUACAO WHEN 'ABERTO' THEN 0 WHEN 'IGNORADO' THEN 1 ELSE 2 END, CASE r.GRAVIDADE WHEN 'ERRO' THEN 0 ELSE 1 END, r.ORDEM, c.DATA, c.ID_CONFERENCIA_CASO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar a conferência. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
