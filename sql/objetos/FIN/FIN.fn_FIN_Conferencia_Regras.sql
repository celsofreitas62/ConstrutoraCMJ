/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Conferencia_Regras]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Regras da conferência diária (P25): código, nome,
                gravidade (ERRO ou ATENCAO), o que fazer e se está ligada. Fonte
                única da tela, do e-mail e dos achados. As de totais usam o mesmo
                parâmetro (FIN_CONF_TOTAIS).
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
    v1.1 (24/12/2026) - P09c: CREDITO_CLIENTE.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Conferencia_Regras] ()
RETURNS TABLE
AS
RETURN
    SELECT v.CODIGO, v.NOME, v.GRAVIDADE, v.ORIENTACAO, v.PARAMETRO, v.ORDEM,
           CAST(CASE WHEN v.PARAMETRO = 'FIN_CONF_VENC_ANOS' THEN CASE WHEN TRY_CONVERT(INT, p.VALOR) > 0 THEN 1 ELSE 0 END
                     WHEN UPPER(LTRIM(RTRIM(p.VALOR))) = N'S' THEN 1 ELSE 0 END AS BIT) AS LIGADA
    FROM (VALUES
            (CAST('DATA_FUTURA' AS VARCHAR(20)), CAST(N'Pagamento ou recebimento com data futura' AS NVARCHAR(100)), CAST('ERRO' AS VARCHAR(10)),
             CAST(N'Se a data está errada, estorne a baixa e lance de novo com a data certa. Cheque pré-datado ainda não compensado não entra aqui.' AS NVARCHAR(300)), CAST('FIN_CONF_DATA_FUTURA' AS VARCHAR(60)), CAST(10 AS INT)),
            ('PAGTO_REPETIDO', N'Pagamento ou recebimento repetido', 'ATENCAO', N'Mesmo parceiro, documento, conta, dia e valor. Se foi lançado duas vezes, estorne um deles.', 'FIN_CONF_PAGTO_REPETIDO', 20),
            ('TRANSF_DOBRO', N'Transferência que repete outro lançamento do dia', 'ATENCAO', N'A transferência tem o mesmo valor do que já foi recebido ou pago na mesma conta e no mesmo dia. Se é o mesmo dinheiro, estorne a transferência.', 'FIN_CONF_TRANSF_DOBRO', 30),
            ('CONTA_REPETIDA', N'Conta em aberto repetida', 'ATENCAO', N'Mesmo parceiro, documento, histórico, obra, conta do plano, valor e vencimento. Se foi lançada duas vezes, cancele uma.', 'FIN_CONF_CONTA_REPETIDA', 40),
            ('SEM_MOVIMENTO', N'Baixa que não entrou no saldo da conta', 'ERRO', N'A conta está paga, mas o banco ou o caixa não tem o movimento. Estorne a baixa e lance de novo.', 'FIN_CONF_SEM_MOVIMENTO', 50),
            ('VENC_EMISSAO', N'Vencimento antes da emissão', 'ATENCAO', N'Confira as duas datas no lançamento e corrija a que estiver errada.', 'FIN_CONF_VENC_EMISSAO', 60),
            ('VENC_LONGE', N'Vencimento longe demais', 'ATENCAO', N'Confira o ano do vencimento.', 'FIN_CONF_VENC_ANOS', 70),
            ('SOMA_PARCELAS', N'Soma das parcelas diferente do total', 'ERRO', N'Abra o lançamento, confira as parcelas e grave de novo.', 'FIN_CONF_TOTAIS', 80),
            ('SALDO_PARCELA', N'Saldo da parcela não bate com a situação', 'ERRO', N'Não corrija por conta própria: avise o administrador do sistema.', 'FIN_CONF_TOTAIS', 90),
            ('MOV_DIFERENTE', N'Movimento da conta diferente das baixas', 'ERRO', N'Não corrija por conta própria: avise o administrador do sistema.', 'FIN_CONF_TOTAIS', 100),
            ('TRANSF_INCOMPLETA', N'Transferência sem a saída ou sem a entrada', 'ERRO', N'Estorne a transferência e lance de novo.', 'FIN_CONF_TOTAIS', 110),
            ('EMPRESA_CENTRO', N'Empresa diferente da empresa da obra', 'ERRO', N'Abra o lançamento, escolha de novo a obra ou centro de custo e grave.', 'FIN_CONF_TOTAIS', 120),
            ('CREDITO_CLIENTE', N'Crédito de cliente que não bate', 'ERRO', N'Não corrija por conta própria: avise o administrador do sistema.', 'FIN_CONF_TOTAIS', 130)
         ) v (CODIGO, NOME, GRAVIDADE, ORIENTACAO, PARAMETRO, ORDEM)
    LEFT JOIN SIS.Parametro p WITH (NOLOCK) ON p.CHAVE = v.PARAMETRO;
GO
