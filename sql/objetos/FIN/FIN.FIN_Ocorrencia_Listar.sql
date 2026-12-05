/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Lista da tela Financeiro › Ocorrências mensais (FIN_OCORRENCIA,
                P02): só os tipos que o usuário vê (VER em Contas a pagar /
                Contas a receber, como a agenda), com os nomes, a próxima
                competência ainda não gerada e o vencimento dela (fonte única
                FIN.fn_FIN_Ocorrencia_Datas). @Situacao vazia = ativas e
                pausadas; 'TODAS' inclui encerradas. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
    v1.1 (05/12/2026) - P02d: próximo vencimento mais rápido (acha o mês sem
                        ajustar dia útil e ajusta só ele; a lista levava ~10 s
                        com as 135 ocorrências).

  Homologação:
    -- EXEC FIN.FIN_Ocorrencia_Listar @IdUsuario = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Listar]
    @IdUsuario   INT,
    @Tipo        CHAR(1)      = NULL,
    @Situacao    VARCHAR(10)  = NULL,
    @IdEmpresa   INT          = NULL,
    @Busca       NVARCHAR(60) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @VeP BIT, @VeR BIT;
    DECLARE @MesAtual DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as ocorrências mensais.', 1;

        SET @VeP      = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @VeR      = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        SET @Tipo     = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Tipo, '')))), '');
        SET @Situacao = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Busca    = NULLIF(LTRIM(RTRIM(ISNULL(@Busca, N''))), N'');

        SET @EtapaAtual = 'Consulta';
        SELECT o.ID_OCORRENCIA,
               o.DESCRICAO,
               o.TIPO,
               o.ID_EMPRESA,
               ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)               AS EMPRESA,
               o.ID_CENTRO_CUSTO,
               ISNULL(CONVERT(NVARCHAR(30), c.CODIGO) + N' - ' + c.DESCRICAO, N'') AS CENTRO_CUSTO,
               o.ID_PESSOA,
               ISNULL(p.NOME, N'')                                                 AS PARCEIRO,
               o.ID_PLANO_CONTA,
               ISNULL(CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO, N'') AS PLANO_CONTA,
               o.VALOR,
               o.VALOR_ESTIMADO,
               o.FREQUENCIA,
               o.DIA_VENCIMENTO,
               o.SITUACAO,
               o.PAUSADA_ATE,
               o.GERACAO_AUTOMATICA,
               o.ATUALIZA_VALOR,
               o.ULTIMA_COMPETENCIA,
               o.QTD_GERADAS,
               x.COMPETENCIA                                                       AS PROXIMA_COMPETENCIA,
               x.DT_VENCIMENTO                                                     AS PROXIMO_VENCIMENTO
        FROM FIN.Ocorrencia o WITH (NOLOCK)
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = o.ID_EMPRESA
        LEFT  JOIN CAD.Centro_Custo c WITH (NOLOCK) ON c.ID_CENTRO_CUSTO = o.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Pessoa p WITH (NOLOCK) ON p.ID_PESSOA = o.ID_PESSOA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = o.ID_PLANO_CONTA
        -- próximo mês ainda não gerado: primeiro acha o mês (sem ajustar dia útil), depois ajusta só ele
        OUTER APPLY (SELECT TOP 1 s.COMPETENCIA
                     FROM FIN.fn_FIN_Ocorrencia_Serie(o.TIPO, o.FREQUENCIA, o.DIA_VENCIMENTO, o.MESES_VENCIMENTO, 'MANTER',
                                                      o.COMPETENCIA_INICIO, o.COMPETENCIA_FIM, o.QTD_VEZES, @MesAtual, DATEADD(MONTH, 13, @MesAtual)) s
                     WHERE NOT (o.COMPETENCIA_ACCESS_ATE IS NOT NULL AND s.COMPETENCIA <= o.COMPETENCIA_ACCESS_ATE)
                       AND NOT (o.SITUACAO = 'PAUSADA' AND (o.PAUSADA_ATE IS NULL OR s.COMPETENCIA < o.PAUSADA_ATE))
                       AND NOT EXISTS (SELECT 1 FROM FIN.Ocorrencia_Geracao g WITH (NOLOCK)
                                       WHERE g.ID_OCORRENCIA = o.ID_OCORRENCIA AND g.COMPETENCIA = s.COMPETENCIA AND g.SITUACAO = 'ATIVA')
                     ORDER BY s.COMPETENCIA) xc
        OUTER APPLY (SELECT TOP 1 xc.COMPETENCIA, s.DT_VENCIMENTO
                     FROM FIN.fn_FIN_Ocorrencia_Serie(o.TIPO, o.FREQUENCIA, o.DIA_VENCIMENTO, o.MESES_VENCIMENTO, o.AJUSTE_DIA_UTIL,
                                                      o.COMPETENCIA_INICIO, o.COMPETENCIA_FIM, o.QTD_VEZES, xc.COMPETENCIA, xc.COMPETENCIA) s
                     WHERE xc.COMPETENCIA IS NOT NULL) x
        WHERE ((o.TIPO = 'P' AND @VeP = 1) OR (o.TIPO = 'R' AND @VeR = 1))
          AND (@Tipo IS NULL OR o.TIPO = @Tipo)
          AND (   (@Situacao = '' AND o.SITUACAO IN ('ATIVA', 'PAUSADA'))
               OR @Situacao = 'TODAS'
               OR o.SITUACAO = @Situacao)
          AND (@IdEmpresa IS NULL OR o.ID_EMPRESA = @IdEmpresa)
          AND (@Busca IS NULL OR o.DESCRICAO LIKE N'%' + @Busca + N'%' OR p.NOME LIKE N'%' + @Busca + N'%' OR o.HISTORICO LIKE N'%' + @Busca + N'%')
        ORDER BY o.TIPO, o.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar as ocorrências mensais. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
