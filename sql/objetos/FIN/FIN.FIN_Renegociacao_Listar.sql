/*******************************************************************************
  Objeto      : [FIN].[FIN_Renegociacao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Renegociações (P40), da mais nova para a mais antiga: de um
                lançamento (antigo ou novo), de um cliente, uma só, ou todas as
                ativas (sem filtro). ORIGENS e PARCELAS em JSON, com o que o
                demonstrativo em PDF precisa. PAPEL: ORIGEM (o lançamento
                pedido tinha a parcela antiga) ou NOVA (tem as novas).
                PODE_DESFAZER e MOTIVO_NAO: regra 7.
                Permissão: VER em FIN_RECEBER. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Renegociacao_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Renegociacao_Listar]
    @IdUsuario        INT,
    @IdLancamento     BIGINT = NULL,
    @IdPessoa         INT    = NULL,
    @IdRenegociacao   INT    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Renegociacao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Pode BIT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as contas a receber.', 1;
        SET @Pode = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'RENEGOCIAR');

        SET @EtapaAtual = 'Consulta';
        SELECT n.ID_RENEGOCIACAO, n.ID_LANCAMENTO, n.DT_RENEGOCIACAO, n.DT_CALCULO, n.VALOR_SALDO, n.ENCARGOS_ANTERIORES,
               CAST(n.VALOR_SALDO - n.ENCARGOS_ANTERIORES AS DECIMAL(18,2)) AS PRINCIPAL, n.MULTA, n.JUROS, n.VALOR_TOTAL, n.QTD_PARCELAS, n.MOTIVO,
               n.SITUACAO, n.DT_DESFEITA, ISNULL(n.USUARIO_DESFEITA, N'') AS USUARIO_DESFEITA, n.MOTIVO_DESFEITA, n.DT_CRIACAO, n.USUARIO_CRIACAO,
               l.ID_PESSOA, CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)) AS CLIENTE, CAST(ISNULL(pe.CPF_CNPJ, '') AS VARCHAR(14)) AS CPF_CNPJ,
               l.ID_EMPRESA, CAST(e.RAZAO_SOCIAL AS NVARCHAR(150)) AS EMPRESA, CAST(ISNULL(e.CNPJ, '') AS VARCHAR(14)) AS EMPRESA_CNPJ, CAST(ISNULL(e.CIDADE, N'') AS NVARCHAR(100)) AS CIDADE,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(150)) AS CENTRO, CAST(l.HISTORICO AS NVARCHAR(200)) AS HISTORICO,
               CAST(ISNULL(ix.CODIGO, '') AS VARCHAR(20)) AS INDICE,
               CAST(CASE WHEN @IdLancamento IS NULL THEN '' WHEN n.ID_LANCAMENTO = @IdLancamento THEN 'NOVA' ELSE 'ORIGEM' END AS VARCHAR(10)) AS PAPEL,
               CAST(CASE WHEN n.SITUACAO = 'ATIVA' AND @Pode = 1 AND t.MOTIVO = N'' THEN 1 ELSE 0 END AS BIT) AS PODE_DESFAZER,
               CAST(CASE WHEN n.SITUACAO = 'ATIVA' THEN t.MOTIVO ELSE N'' END AS NVARCHAR(400)) AS MOTIVO_NAO,
               ISNULL((SELECT o.ID_PARCELA AS idParcela, p.ID_LANCAMENTO AS idLancamento, ISNULL(r.NUMERO_PARCELA, p.NUMERO) AS numero, ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS) AS qtd,
                              ISNULL(r.TIPO_PARCELA, N'') AS tipo, p.DT_VENCIMENTO AS vencimento, o.SALDO AS saldo, o.MULTA_CALCULADA AS multa, o.JUROS_CALCULADOS AS juros,
                              o.DIAS_ATRASO AS dias, CAST(lo.HISTORICO AS NVARCHAR(200)) AS historico
                       FROM FIN.Renegociacao_Origem o WITH (NOLOCK)
                       INNER JOIN FIN.Parcela p WITH (NOLOCK)          ON p.ID_PARCELA = o.ID_PARCELA
                       INNER JOIN FIN.Lancamento lo WITH (NOLOCK)      ON lo.ID_LANCAMENTO = p.ID_LANCAMENTO
                       LEFT  JOIN FIN.Parcela_Reajuste r WITH (NOLOCK) ON r.ID_PARCELA = p.ID_PARCELA
                       WHERE o.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO ORDER BY p.DT_VENCIMENTO, o.ID_PARCELA FOR JSON PATH), N'[]') AS ORIGENS,
               ISNULL((SELECT np.ID_PARCELA AS idParcela, p.NUMERO AS numero, p.QTD_PARCELAS AS qtd, p.DT_VENCIMENTO AS vencimento, np.PRINCIPAL AS principal, np.ENCARGOS AS encargos,
                              CAST(np.PRINCIPAL + np.ENCARGOS AS DECIMAL(18,2)) AS valorInicial, p.VALOR AS valor, p.SALDO AS saldo, p.SITUACAO AS situacao, CAST(ISNULL(r.SOFRE_REAJUSTE, 0) AS BIT) AS reajusta
                       FROM FIN.Renegociacao_Parcela np WITH (NOLOCK)
                       INNER JOIN FIN.Parcela p WITH (NOLOCK)          ON p.ID_PARCELA = np.ID_PARCELA
                       LEFT  JOIN FIN.Parcela_Reajuste r WITH (NOLOCK) ON r.ID_PARCELA = p.ID_PARCELA
                       WHERE np.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO ORDER BY p.NUMERO FOR JSON PATH), N'[]') AS PARCELAS
        FROM FIN.Renegociacao n WITH (NOLOCK)
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)    ON l.ID_LANCAMENTO = n.ID_LANCAMENTO
        INNER JOIN CAD.Empresa e WITH (NOLOCK)       ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)       ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        OUTER APPLY (SELECT TOP 1 i.CODIGO FROM FIN.Renegociacao_Parcela x WITH (NOLOCK) INNER JOIN FIN.Parcela_Reajuste rx WITH (NOLOCK) ON rx.ID_PARCELA = x.ID_PARCELA AND rx.SOFRE_REAJUSTE = 1
                     INNER JOIN CAD.Indice i WITH (NOLOCK) ON i.ID_INDICE = rx.ID_INDICE WHERE x.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO ORDER BY x.ID_PARCELA) ix
        CROSS APPLY (SELECT CASE
                WHEN EXISTS (SELECT 1 FROM FIN.Renegociacao_Parcela x WITH (NOLOCK) INNER JOIN FIN.Renegociacao_Origem ox WITH (NOLOCK) ON ox.ID_PARCELA = x.ID_PARCELA
                             INNER JOIN FIN.Renegociacao nx WITH (NOLOCK) ON nx.ID_RENEGOCIACAO = ox.ID_RENEGOCIACAO AND nx.SITUACAO = 'ATIVA' WHERE x.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO)
                     THEN N'Uma das parcelas novas já foi renegociada de novo: desfaça antes a renegociação mais nova.'
                WHEN EXISTS (SELECT 1 FROM FIN.Renegociacao_Parcela x WITH (NOLOCK) WHERE x.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(x.ID_PARCELA)))
                     THEN N'Uma das parcelas novas já tem recebimento: estorne antes.'
                WHEN EXISTS (SELECT 1 FROM COBR.fn_COBR_Lancamento_Boletos(n.ID_LANCAMENTO)) THEN N'Uma das parcelas novas tem boleto valendo: cancele o boleto antes.'
                ELSE N'' END AS MOTIVO) t
        WHERE (@IdRenegociacao IS NULL OR n.ID_RENEGOCIACAO = @IdRenegociacao)
          AND (@IdPessoa IS NULL OR l.ID_PESSOA = @IdPessoa)
          AND (@IdLancamento IS NULL OR n.ID_LANCAMENTO = @IdLancamento
               OR EXISTS (SELECT 1 FROM FIN.Renegociacao_Origem o WITH (NOLOCK) INNER JOIN FIN.Parcela p WITH (NOLOCK) ON p.ID_PARCELA = o.ID_PARCELA
                          WHERE o.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO AND p.ID_LANCAMENTO = @IdLancamento))
          AND (@IdRenegociacao IS NOT NULL OR @IdLancamento IS NOT NULL OR n.SITUACAO = 'ATIVA')
        ORDER BY n.ID_RENEGOCIACAO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar as renegociações. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
