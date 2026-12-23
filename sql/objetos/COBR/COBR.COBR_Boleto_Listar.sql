/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Lista da tela Boletos (COB-0001), uma página de cada vez (FIN_LISTA_POR_PAGINA),
                com a quantidade e o valor do filtro inteiro em todas as linhas.
                @Situacao: ATIVOS (os que ainda valem), VENCIDOS, PAGO_PENDENTE (pago no banco e
                ainda não baixado), ENCERRADOS, TODOS ou uma situação de COBR.Boleto.
                TOTAL_VALOR não soma boleto de homologação, que não vale como cobrança.
                @Tudo = 1 (menu Saídas): todas as linhas; @Formato PDF respeita
                SAIDA_PDF_MAX_LINHAS (0 = sem limite); planilha, limite técnico de 20000.
                Permissão: VER em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5c1).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Listar @IdUsuario = 2, @Situacao = 'TODOS';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Listar]
    @IdUsuario  INT,
    @Situacao   VARCHAR(15)   = 'ATIVOS',
    @IdEmpresa  INT           = NULL,
    @CampoData  VARCHAR(12)   = 'VENCIMENTO',
    @De         DATE          = NULL,
    @Ate        DATE          = NULL,
    @Ambiente   VARCHAR(12)   = 'TODOS',
    @Busca      NVARCHAR(100) = NULL,
    @Ordem      VARCHAR(12)   = 'VENCIMENTO',
    @Pagina     INT           = 1,
    @Tudo       BIT           = 0,
    @Formato    VARCHAR(4)    = 'XLSX'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje       DATE = SYSDATETIME();
    DECLARE @PorPagina  INT;
    DECLARE @Linhas     INT = 0;
    DECLARE @Total      DECIMAL(18,2) = 0;
    DECLARE @Maximo     INT;
    DECLARE @Erro       NVARCHAR(400);

    DROP TABLE IF EXISTS #F;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver esta tela.', 1;

        SET @EtapaAtual = 'Validação';
        SET @CampoData = CASE UPPER(ISNULL(@CampoData, '')) WHEN 'EMISSAO' THEN 'EMISSAO' ELSE 'VENCIMENTO' END;
        SET @Ambiente  = CASE UPPER(ISNULL(@Ambiente, '')) WHEN 'PRODUCAO' THEN 'PRODUCAO' WHEN 'HOMOLOGACAO' THEN 'HOMOLOGACAO' ELSE 'TODOS' END;
        IF @De > @Ate
            THROW 50001, N'A data inicial do período é depois da final.', 1;

        SET @Situacao = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        IF @Situacao = '' SET @Situacao = 'ATIVOS';
        IF @Situacao NOT IN ('ATIVOS', 'VENCIDOS', 'PAGO_PENDENTE', 'ENCERRADOS', 'TODOS', 'EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA', 'RECUSADO', 'LIQUIDADO', 'BAIXADO', 'CANCELADO')
            THROW 50001, N'Situação inválida.', 1;
        SET @Ordem     = CASE WHEN UPPER(ISNULL(@Ordem, '')) IN ('RECENTES', 'CLIENTE', 'VALOR') THEN UPPER(@Ordem) ELSE 'VENCIMENTO' END;
        SET @Pagina    = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE @Pagina END;
        SET @PorPagina = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 100);
        IF @PorPagina NOT BETWEEN 10 AND 1000 SET @PorPagina = 100;

        SET @EtapaAtual = 'Filtro';
        SELECT f.ID_BOLETO, f.HOMOLOGACAO, f.VALOR, f.DT_VENCIMENTO, f.PAGADOR_NOME, f.VENCIDO, f.PAGO_PENDENTE
        INTO #F
        FROM COBR.fn_COBR_Boleto_Filtro(@IdEmpresa, @CampoData, @De, @Ate, @Ambiente, @Busca, @Hoje) f
        WHERE @Situacao = 'TODOS'
           OR (@Situacao = 'ATIVOS'        AND f.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
           OR (@Situacao = 'ENCERRADOS'    AND f.SITUACAO IN ('RECUSADO', 'LIQUIDADO', 'BAIXADO', 'CANCELADO'))
           OR (@Situacao = 'VENCIDOS'      AND f.VENCIDO = 1)
           OR (@Situacao = 'PAGO_PENDENTE' AND f.PAGO_PENDENTE <> N'')
           OR f.SITUACAO = @Situacao
        OPTION (RECOMPILE);

        SELECT @Linhas = COUNT(*), @Total = ISNULL(SUM(CASE WHEN f.HOMOLOGACAO = 0 THEN f.VALOR ELSE 0 END), 0) FROM #F f;

        IF ISNULL(@Tudo, 0) = 1
        BEGIN
            SET @Maximo = 20000;
            IF UPPER(ISNULL(@Formato, '')) = 'PDF'
                SET @Maximo = ISNULL(NULLIF(SIS.fn_SIS_Parametro_Inteiro('SAIDA_PDF_MAX_LINHAS'), 0), 20000);
            IF @Linhas > @Maximo
            BEGIN
                SET @Erro = N'São ' + CONVERT(NVARCHAR(12), @Linhas) + N' boletos, mais que o limite de ' + CONVERT(NVARCHAR(12), @Maximo)
                          + CASE WHEN UPPER(ISNULL(@Formato, '')) = 'PDF' THEN N' para PDF e impressão (parâmetro SAIDA_PDF_MAX_LINHAS). Use os filtros para diminuir ou escolha o Excel.'
                                 ELSE N' da planilha. Use os filtros para diminuir.' END;
                THROW 50001, @Erro, 1;
            END;
            SELECT @Pagina = 1, @PorPagina = CASE WHEN @Linhas < 1 THEN 1 ELSE @Linhas END;
        END;

        SET @EtapaAtual = 'Consulta';
        SELECT b.ID_BOLETO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA,
               b.PAGADOR_NOME AS CLIENTE, b.NOSSO_NUMERO_TEXTO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS, b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR,
               b.SITUACAO, b.MOTIVO_SITUACAO, b.HOMOLOGACAO, b.CANAL, x.VENCIDO, x.PAGO_PENDENTE,
               @Linhas AS TOTAL_LINHAS, @Total AS TOTAL_VALOR, @PorPagina AS POR_PAGINA
        FROM (SELECT f.ID_BOLETO, f.VENCIDO, f.PAGO_PENDENTE,
                     ROW_NUMBER() OVER (ORDER BY CASE WHEN @Ordem = 'RECENTES' THEN f.ID_BOLETO END DESC,
                                                 CASE WHEN @Ordem = 'CLIENTE'  THEN f.PAGADOR_NOME END,
                                                 CASE WHEN @Ordem = 'VALOR'    THEN f.VALOR END DESC,
                                                 f.DT_VENCIMENTO, f.ID_BOLETO) AS ORDEM
              FROM #F f) x
        INNER JOIN COBR.Boleto b WITH (NOLOCK) ON b.ID_BOLETO = x.ID_BOLETO
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = b.ID_EMPRESA
        WHERE x.ORDEM > CONVERT(BIGINT, @Pagina - 1) * @PorPagina AND x.ORDEM <= CONVERT(BIGINT, @Pagina) * @PorPagina
        ORDER BY x.ORDEM;

        DROP TABLE IF EXISTS #F;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            DROP TABLE IF EXISTS #F;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar os boletos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
