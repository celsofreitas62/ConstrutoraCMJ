/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_De_Fora_Parcelas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas a receber que podem ser as de um boleto emitido fora do SisCMJ (B4d1, regra 7:
                sugere por CPF/CNPJ, valor e vencimento, e a pessoa confirma). Só da empresa do convênio.
                @IdParcela vazio = as possíveis: do mesmo cliente com o mesmo valor ou vencimento
                próximo; de outro cliente (ou sem CPF/CNPJ no cadastro) só com valor e vencimento iguais
                aos do boleto; e as já recebidas que parecem este mesmo dinheiro (entrou pelo extrato).
                @IdParcela preenchido = só ela, sem filtro, para conferir a escolha da pessoa.
                CODIGO, TEXTO, AVISO e ID_BAIXA: fn_COBR_Retorno_Parcela. PODE = 1: pode escolher.
                PONTOS: mesmo cliente 100, valor aceito 50, vencimento até 30. @Dias = tolerância
                (parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
    v1.1 (23/12/2026) - B5e: DO_SITE, a parcela marcada com este mesmo nosso número (COBR.Boleto_Site),
                        entra na lista e vem primeiro (200 pontos).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_De_Fora_Parcelas] (@IdRetornoItem BIGINT, @IdParcela BIGINT, @Dias INT)
RETURNS TABLE
AS
RETURN
(
    SELECT p.ID_PARCELA, p.ID_LANCAMENTO, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.VALOR, p.SALDO, l.ID_PESSOA, CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)) AS CLIENTE, l.HISTORICO,
           CAST(k.MESMO AS BIT) AS MESMO_CLIENTE, k.DIAS, g.CODIGO, g.TEXTO, g.AVISO, g.ID_BAIXA, CAST(w.PODE AS BIT) AS PODE,
           CAST(s.MARCA AS BIT) AS DO_SITE,
           200 * s.MARCA + 100 * k.MESMO + 50 * w.PODE + CASE WHEN k.DIAS = 0 THEN 30 WHEN k.DIAS < 20 THEN 20 - k.DIAS ELSE 0 END AS PONTOS
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r   ON r.ID_RETORNO = i.ID_RETORNO
    INNER JOIN COBR.Convenio v  ON v.ID_CONVENIO = r.ID_CONVENIO
    INNER JOIN BANCO.Conta c    ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN FIN.Lancamento l ON l.ID_EMPRESA = c.ID_EMPRESA AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0
    INNER JOIN FIN.Parcela p    ON p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA'
    LEFT  JOIN CAD.Pessoa pe    ON pe.ID_PESSOA = l.ID_PESSOA
    CROSS APPLY (SELECT CASE WHEN i.PAGADOR_CPF_CNPJ <> '' AND pe.CPF_CNPJ = i.PAGADOR_CPF_CNPJ THEN 1 ELSE 0 END AS MESMO, ISNULL(ABS(DATEDIFF(DAY, i.DT_VENCIMENTO, p.DT_VENCIMENTO)), 9999) AS DIAS) k
    CROSS APPLY COBR.fn_COBR_Retorno_Parcela(p.ID_PARCELA, c.ID_CONTA, i.VALOR, i.VALOR_PAGO, i.DT_CREDITO, @Dias) g
    CROSS APPLY (SELECT CASE WHEN g.CODIGO IN ('', 'JA_BAIXADA') THEN 1 ELSE 0 END AS PODE) w
    CROSS APPLY (SELECT CASE WHEN i.NOSSO_NUMERO <> '' AND EXISTS (SELECT 1 FROM COBR.Boleto_Site b WHERE b.ID_EMPRESA = c.ID_EMPRESA AND b.NOSSO_NUMERO = i.NOSSO_NUMERO AND b.ID_PARCELA = p.ID_PARCELA AND b.ATIVO = 1) THEN 1 ELSE 0 END AS MARCA) s
    WHERE i.ID_RETORNO_ITEM = @IdRetornoItem
      AND (p.ID_PARCELA = @IdParcela
           OR (@IdParcela IS NULL
               AND (   s.MARCA = 1
                    OR (p.SALDO > 0 AND k.MESMO = 1 AND (p.SALDO = i.VALOR OR k.DIAS <= @Dias))
                    OR (p.SALDO = i.VALOR AND k.DIAS = 0)
                    OR (p.SALDO <= 0 AND (k.MESMO = 1 OR k.DIAS <= @Dias)
                        AND EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_PARCELA = p.ID_PARCELA AND x.ID_CONTA = c.ID_CONTA AND x.VALOR_LIQUIDO = i.VALOR_PAGO)
                        AND g.CODIGO = 'JA_BAIXADA' AND g.AVISO = N''))))
);
GO
