/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Lancar_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Dados para a ficha "Lançar pela linha" da conciliação (etapa
                04i4a): a linha do extrato, o tipo (P débito, R crédito), a
                forma sugerida, o aviso de liquidação de cobrança e o parceiro
                que já vem escolhido (parceiro padrão da conta,
                BANCO.Conta.ID_PESSOA_PADRAO). Conta do plano e centro de custo
                a tela busca pelo padrão do parceiro (FIN_Lancamento_Padroes_Obter).
                PODE_LANCAR = permissões ALTERAR na conciliação, INCLUIR e
                BAIXAR em Contas a pagar (débito) ou a receber (crédito).
                Permissão: VER em BANCO_CONCILIACAO.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4a).
    v1.2 (19/12/2026) - R09 (M8b): ID_CONTA_TRANSFERENCIA no fim (a regra
                        da linha é do tipo transferência: a tela abre a
                        transferência em vez do lançamento).
    v1.1 (02/12/2026) - Etapa 04i4b: classificação pela regra que vale para a
                        linha (ID_REGRA, REGRA_TEXTO, REGRA_CONDICAO,
                        REGRA_AUTOMATICA, ID_CENTRO_CUSTO, ID_PLANO_CONTA,
                        HISTORICO_REGRA, FORMA da regra quando houver) e
                        TEXTO_CHAVE (o que a regra aprendida vai guardar).
  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Conciliacao_Lancar_Obter @IdUsuario = 2, @IdExtratoLinha = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Lancar_Obter]
    @IdUsuario       INT,
    @IdExtratoLinha  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Lancar_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (NOLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha)
            THROW 50001, N'Linha do extrato não encontrada.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT l.ID_EXTRATO_LINHA, l.ID_CONTA, c.DESCRICAO AS CONTA_DESCRICAO, c.ID_EMPRESA,
               l.DT_LANCAMENTO, l.VALOR, CAST(ABS(l.VALOR) AS DECIMAL(18,2)) AS VALOR_LANCAMENTO,
               l.TIPO_OFX, l.DOCUMENTO, l.HISTORICO, l.SITUACAO,
               s.TIPO, CAST(ISNULL(NULLIF(g.FORMA, ''), s.FORMA) AS VARCHAR(12)) AS FORMA, s.LIQUIDACAO,
               ISNULL(g.ID_PESSOA, c.ID_PESSOA_PADRAO) AS ID_PESSOA, g.ID_CENTRO_CUSTO, g.ID_PLANO_CONTA,
               ISNULL(g.HISTORICO, N'') AS HISTORICO_REGRA, g.ID_REGRA, ISNULL(g.TEXTO, N'') AS REGRA_TEXTO,
               ISNULL(g.CONDICAO, '') AS REGRA_CONDICAO, ISNULL(g.LANCAR_AUTOMATICO, 0) AS REGRA_AUTOMATICA,
               BANCO.fn_BANCO_Texto_Chave(l.HISTORICO) AS TEXTO_CHAVE,
               CAST(CASE WHEN c.DT_SALDO_INICIAL IS NOT NULL AND l.DT_LANCAMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS ANTES_SALDO_INICIAL,
               CAST(CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 1
                          AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE s.TIPO WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'INCLUIR') = 1
                          AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE s.TIPO WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'BAIXAR') = 1
                         THEN 1 ELSE 0 END AS BIT) AS PODE_LANCAR,
               g.ID_CONTA_TRANSFERENCIA
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        OUTER APPLY BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) g
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a linha do extrato. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
