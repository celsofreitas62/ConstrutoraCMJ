/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Inclui ou altera uma ocorrência mensal (tela Financeiro ›
                Ocorrências mensais, FIN_OCORRENCIA, P02). Regras:
                  - INCLUIR/ALTERAR na tela e VER em Contas a pagar ou a
                    receber (conforme o tipo); mudar a situação pede DESATIVAR;
                  - centro de custo, parceiro e conta do plano obrigatórios e
                    ativos (a empresa vem do centro de custo, como no
                    lançamento); histórico padrão e conta prevista ativos;
                  - competências sempre no dia 1º; fim não antes do início;
                  - depois de gerada (QTD_GERADAS > 0): tipo, frequência e
                    início não mudam (encerre e crie outra), o fim não pode
                    ficar antes da última competência gerada nem a quantidade
                    de vezes abaixo das já geradas;
                  - pausar ou encerrar pede o motivo; "pausada até" só na
                    pausa;
                  - mudar o valor não mexe nos lançamentos já gerados (a
                    atualização dos meses em aberto é da geração, P02b).
                ULTIMA_COMPETENCIA e QTD_GERADAS só a geração grava.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Gravar]
    @IdUsuario           INT,
    @IdOcorrencia        INT            = NULL,
    @Descricao           NVARCHAR(80),
    @Tipo                CHAR(1),
    @IdCentroCusto       INT            = NULL,
    @IdPessoa            INT            = NULL,
    @IdPlanoConta        INT            = NULL,
    @IdHistoricoPadrao   INT            = NULL,
    @IdContaPrevista     INT            = NULL,
    @Documento           NVARCHAR(40)   = N'',
    @Historico           NVARCHAR(200)  = N'',
    @Observacao          NVARCHAR(2000) = N'',
    @Integracao          VARCHAR(12)    = 'COMPLETA',
    @Valor               DECIMAL(18,2)  = NULL,
    @ValorEstimado       BIT            = 0,
    @Frequencia          VARCHAR(10)    = 'MENSAL',
    @DiaVencimento       TINYINT        = NULL,
    @MesesVencimento     TINYINT        = 0,
    @AjusteDiaUtil       VARCHAR(9)     = 'PARAMETRO',
    @CompetenciaInicio   DATE           = NULL,
    @CompetenciaFim      DATE           = NULL,
    @QtdVezes            SMALLINT       = NULL,
    @AtualizaValor       BIT            = 1,
    @GeracaoAutomatica   BIT            = 1,
    @Situacao            VARCHAR(10)    = 'ATIVA',
    @PausadaAte          DATE           = NULL,
    @MotivoSituacao      NVARCHAR(400)  = N''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = SIS.fn_SIS_Usuario_Login(@IdUsuario);
    DECLARE @Novo       BIT           = CASE WHEN @IdOcorrencia IS NULL THEN 1 ELSE 0 END;
    DECLARE @IdEmpresa  INT;
    DECLARE @aTipo CHAR(1), @aFrequencia VARCHAR(10), @aInicio DATE, @aSituacao VARCHAR(10), @aValor DECIMAL(18,2),
            @aUltima DATE, @aGeradas SMALLINT;

    BEGIN TRY
        SET @Descricao        = LTRIM(RTRIM(ISNULL(@Descricao, N'')));
        SET @Tipo             = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Documento        = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Historico        = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Observacao       = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Integracao       = UPPER(LTRIM(RTRIM(ISNULL(@Integracao, 'COMPLETA'))));
        SET @Frequencia       = UPPER(LTRIM(RTRIM(ISNULL(@Frequencia, 'MENSAL'))));
        SET @AjusteDiaUtil    = UPPER(LTRIM(RTRIM(ISNULL(@AjusteDiaUtil, 'PARAMETRO'))));
        SET @Situacao         = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, 'ATIVA'))));
        SET @MotivoSituacao   = LTRIM(RTRIM(ISNULL(@MotivoSituacao, N'')));
        SET @MesesVencimento  = ISNULL(@MesesVencimento, 0);
        SET @ValorEstimado    = ISNULL(@ValorEstimado, 0);
        SET @AtualizaValor    = ISNULL(@AtualizaValor, 1);
        SET @GeracaoAutomatica = ISNULL(@GeracaoAutomatica, 1);
        SET @CompetenciaInicio = CASE WHEN @CompetenciaInicio IS NULL THEN NULL ELSE DATEADD(DAY, 1 - DAY(@CompetenciaInicio), @CompetenciaInicio) END;
        SET @CompetenciaFim    = CASE WHEN @CompetenciaFim IS NULL THEN NULL ELSE DATEADD(DAY, 1 - DAY(@CompetenciaFim), @CompetenciaFim) END;
        SET @PausadaAte        = CASE WHEN @Situacao <> 'PAUSADA' OR @PausadaAte IS NULL THEN NULL ELSE DATEADD(DAY, 1 - DAY(@PausadaAte), @PausadaAte) END;
        IF @QtdVezes <= 0 SET @QtdVezes = NULL;

        IF @Novo = 0
            SELECT @aTipo = o.TIPO, @aFrequencia = o.FREQUENCIA, @aInicio = o.COMPETENCIA_INICIO, @aSituacao = o.SITUACAO,
                   @aValor = o.VALOR, @aUltima = o.ULTIMA_COMPETENCIA, @aGeradas = o.QTD_GERADAS
            FROM FIN.Ocorrencia o WHERE o.ID_OCORRENCIA = @IdOcorrencia;

        -- 1) Permissão e registro
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', CASE WHEN @Novo = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para ' + CASE WHEN @Novo = 1 THEN N'incluir' ELSE N'alterar' END + N' ocorrências mensais.';
        IF @Recusa = N'' AND @Novo = 0 AND @aTipo IS NULL
            SET @Recusa = N'Ocorrência mensal não encontrada.';
        IF @Recusa = N'' AND @Tipo NOT IN ('P', 'R')
            SET @Recusa = N'Informe se a ocorrência é a pagar ou a receber.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'VER') = 0
            SET @Recusa = N'Você não tem permissão em Contas a ' + CASE @Tipo WHEN 'P' THEN N'pagar' ELSE N'receber' END + N'.';
        IF @Recusa = N'' AND @Novo = 0 AND @Situacao <> @aSituacao AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'DESATIVAR') = 0
            SET @Recusa = N'Você não tem permissão para pausar, encerrar ou reativar ocorrências mensais.';

        -- 2) Campos do lançamento
        IF @Recusa = N'' AND @Descricao = N''
            SET @Recusa = N'Informe a descrição da ocorrência (ex.: Energia do escritório).';
        IF @Recusa = N'' AND @IdCentroCusto IS NULL
            SET @Recusa = N'Escolha o centro de custo (obra ou setor).';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND c.ATIVO = 1)
            SET @Recusa = N'O centro de custo escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdPessoa IS NULL
            SET @Recusa = N'Escolha o parceiro (' + CASE @Tipo WHEN 'P' THEN N'fornecedor' ELSE N'cliente' END + N').';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND p.ATIVO = 1)
            SET @Recusa = N'O parceiro escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdPlanoConta IS NULL
            SET @Recusa = N'Escolha a conta do plano de contas.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta c WHERE c.ID_PLANO_CONTA = @IdPlanoConta AND c.ATIVO = 1)
            SET @Recusa = N'A conta do plano escolhida não existe ou está desativada.';
        IF @Recusa = N'' AND @IdHistoricoPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM FIN.Historico_Padrao h WHERE h.ID_HISTORICO_PADRAO = @IdHistoricoPadrao AND h.ATIVO = 1)
            SET @Recusa = N'O histórico padrão escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdContaPrevista IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Conta b WHERE b.ID_CONTA = @IdContaPrevista AND b.ATIVO = 1)
            SET @Recusa = N'A conta bancária prevista não existe ou está desativada.';
        IF @Recusa = N'' AND ISNULL(@Valor, 0) <= 0
            SET @Recusa = N'Informe o valor (maior que zero). Se ele muda todo mês, marque "Valor estimado".';
        IF @Recusa = N'' AND @Integracao NOT IN ('COMPLETA', 'SO_CONTABIL', 'NENHUMA')
            SET @Recusa = N'Integração inválida.';

        -- 3) Regra de repetição
        IF @Recusa = N'' AND @Frequencia NOT IN ('MENSAL', 'BIMESTRAL', 'TRIMESTRAL', 'SEMESTRAL', 'ANUAL')
            SET @Recusa = N'Escolha a frequência: mensal, bimestral, trimestral, semestral ou anual.';
        IF @Recusa = N'' AND (@DiaVencimento IS NULL OR @DiaVencimento NOT BETWEEN 1 AND 31)
            SET @Recusa = N'Informe o dia do vencimento (1 a 31; em mês mais curto vale o último dia).';
        IF @Recusa = N'' AND @MesesVencimento NOT BETWEEN 0 AND 12
            SET @Recusa = N'O vencimento pode cair de 0 a 12 meses depois da competência.';
        IF @Recusa = N'' AND @AjusteDiaUtil NOT IN ('PARAMETRO', 'PROXIMO', 'ANTERIOR', 'MANTER')
            SET @Recusa = N'Escolha o que fazer quando o vencimento cair em dia não útil.';
        IF @Recusa = N'' AND (@CompetenciaInicio IS NULL OR YEAR(@CompetenciaInicio) NOT BETWEEN 1990 AND 2099)
            SET @Recusa = N'Informe o mês da primeira competência.';
        IF @Recusa = N'' AND @CompetenciaFim IS NOT NULL AND @CompetenciaFim < @CompetenciaInicio
            SET @Recusa = N'O mês final não pode ser antes do mês inicial.';
        IF @Recusa = N'' AND @QtdVezes IS NOT NULL AND @QtdVezes > 1200
            SET @Recusa = N'No máximo 1.200 vezes.';

        -- 4) Série já gerada
        IF @Recusa = N'' AND @Novo = 0 AND @aGeradas > 0 AND (@Tipo <> @aTipo OR @Frequencia <> @aFrequencia OR @CompetenciaInicio <> @aInicio)
            SET @Recusa = N'Esta ocorrência já gerou lançamentos: o tipo, a frequência e o mês inicial não mudam. Encerre esta e crie outra.';
        IF @Recusa = N'' AND @Novo = 0 AND @aUltima IS NOT NULL AND @CompetenciaFim IS NOT NULL AND @CompetenciaFim < @aUltima
            SET @Recusa = N'O mês final não pode ficar antes do último mês já gerado (' + RIGHT(CONVERT(NVARCHAR(10), @aUltima, 103), 7) + N').';
        IF @Recusa = N'' AND @Novo = 0 AND @QtdVezes IS NOT NULL AND @QtdVezes < @aGeradas
            SET @Recusa = N'Já foram geradas ' + CAST(@aGeradas AS NVARCHAR(5)) + N' vezes: a quantidade não pode ser menor.';

        -- 5) Situação
        IF @Recusa = N'' AND @Situacao NOT IN ('ATIVA', 'PAUSADA', 'ENCERRADA')
            SET @Recusa = N'Situação inválida.';
        IF @Recusa = N'' AND @Novo = 1 AND @Situacao <> 'ATIVA'
            SET @Recusa = N'Uma ocorrência nova começa ativa.';
        IF @Recusa = N'' AND @Situacao IN ('PAUSADA', 'ENCERRADA') AND @Situacao <> ISNULL(@aSituacao, '') AND LEN(@MotivoSituacao) < 5
            SET @Recusa = N'Informe o motivo de ' + CASE @Situacao WHEN 'PAUSADA' THEN N'pausar' ELSE N'encerrar' END + N' a ocorrência (pelo menos 5 letras).';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdOcorrencia AS ID;
            RETURN;
        END;

        SELECT @IdEmpresa = c.ID_EMPRESA FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto;
        IF @Situacao = 'ATIVA' SET @MotivoSituacao = N'';

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        IF @Novo = 1
        BEGIN
            INSERT INTO FIN.Ocorrencia (DESCRICAO, TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, ID_CONTA_PREVISTA,
                                        DOCUMENTO, HISTORICO, OBSERVACAO, INTEGRACAO, VALOR, VALOR_ESTIMADO, FREQUENCIA, DIA_VENCIMENTO,
                                        MESES_VENCIMENTO, AJUSTE_DIA_UTIL, COMPETENCIA_INICIO, COMPETENCIA_FIM, QTD_VEZES, ATUALIZA_VALOR,
                                        GERACAO_AUTOMATICA, SITUACAO, PAUSADA_ATE, MOTIVO_SITUACAO, USUARIO_CRIACAO)
            VALUES (@Descricao, @Tipo, @IdEmpresa, @IdCentroCusto, @IdPessoa, @IdPlanoConta, @IdHistoricoPadrao, @IdContaPrevista,
                    ISNULL(@Documento, N''), ISNULL(@Historico, N''), ISNULL(@Observacao, N''), @Integracao, @Valor, @ValorEstimado, @Frequencia,
                    @DiaVencimento, @MesesVencimento, @AjusteDiaUtil, @CompetenciaInicio, @CompetenciaFim, @QtdVezes, @AtualizaValor,
                    @GeracaoAutomatica, @Situacao, @PausadaAte, ISNULL(@MotivoSituacao, N''), ISNULL(@Usuario, N''));
            SET @IdOcorrencia = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE FIN.Ocorrencia
               SET DESCRICAO = @Descricao, TIPO = @Tipo, ID_EMPRESA = @IdEmpresa, ID_CENTRO_CUSTO = @IdCentroCusto, ID_PESSOA = @IdPessoa,
                   ID_PLANO_CONTA = @IdPlanoConta, ID_HISTORICO_PADRAO = @IdHistoricoPadrao, ID_CONTA_PREVISTA = @IdContaPrevista,
                   DOCUMENTO = ISNULL(@Documento, N''), HISTORICO = ISNULL(@Historico, N''), OBSERVACAO = ISNULL(@Observacao, N''),
                   INTEGRACAO = @Integracao, VALOR = @Valor, VALOR_ESTIMADO = @ValorEstimado, FREQUENCIA = @Frequencia,
                   DIA_VENCIMENTO = @DiaVencimento, MESES_VENCIMENTO = @MesesVencimento, AJUSTE_DIA_UTIL = @AjusteDiaUtil,
                   COMPETENCIA_INICIO = @CompetenciaInicio, COMPETENCIA_FIM = @CompetenciaFim, QTD_VEZES = @QtdVezes,
                   ATUALIZA_VALOR = @AtualizaValor, GERACAO_AUTOMATICA = @GeracaoAutomatica, SITUACAO = @Situacao,
                   PAUSADA_ATE = @PausadaAte, MOTIVO_SITUACAO = ISNULL(@MotivoSituacao, N''),
                   DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
             WHERE ID_OCORRENCIA = @IdOcorrencia;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Ocorrência mensal gravada.'
                    + CASE WHEN @Novo = 0 AND @aGeradas > 0 AND @Valor <> @aValor
                           THEN N' O valor novo vale para os próximos meses gerados; os lançamentos já gerados não mudaram.' ELSE N'' END
                    AS NVARCHAR(400)) AS MENSAGEM,
               @IdOcorrencia AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a ocorrência mensal. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdOcorrencia AS ID;
    END CATCH;
END;
GO
