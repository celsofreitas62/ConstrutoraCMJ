/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Parcela_Boleto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : O boleto que representa a parcela na movimentação (P14): regra única das
                listas de contas a receber, da movimentação do parceiro e da ficha.
                Ordem: o boleto que ainda vale; a marca "Boleto feito no site do Sicredi";
                o último já encerrado (pago, baixado ou recusado). Se o último foi
                CANCELADO, a parcela está sem boleto: nenhuma linha.
                BOLETO (JSON): id (0 = do site), situacao (SITE = do site), nossoNumero,
                vencimento, vencido, homologacao e pago (texto, quando o banco já informou
                o pagamento e falta baixar). Quem chama confere a permissão (VER em
                COBR_BOLETO).
  Changelog:
    v1.0 (23/12/2026) - Criação (B5f).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Parcela_Boleto] (@IdParcela BIGINT, @Hoje DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT x.ID_BOLETO, x.SITUACAO,
           CAST((SELECT x.ID_BOLETO AS id, x.SITUACAO AS situacao, x.NOSSO_NUMERO AS nossoNumero, CONVERT(VARCHAR(10), x.DT_VENCIMENTO, 23) AS vencimento,
                        CAST(CASE WHEN x.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO') AND x.DT_VENCIMENTO < @Hoje AND pg.TEXTO IS NULL THEN 1 ELSE 0 END AS BIT) AS vencido,
                        x.HOMOLOGACAO AS homologacao, ISNULL(pg.TEXTO, N'') AS pago
                 FOR JSON PATH, WITHOUT_ARRAY_WRAPPER) AS NVARCHAR(1000)) AS BOLETO
    FROM (SELECT TOP (1) u.ID_BOLETO, u.SITUACAO, u.NOSSO_NUMERO, u.DT_VENCIMENTO, u.HOMOLOGACAO
          FROM (SELECT b.ID_BOLETO, b.SITUACAO, b.NOSSO_NUMERO_TEXTO AS NOSSO_NUMERO, b.DT_VENCIMENTO, b.HOMOLOGACAO,
                       CASE WHEN b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') THEN 1 ELSE 3 END AS PRIORIDADE
                FROM COBR.Boleto b WITH (NOLOCK)
                WHERE b.ID_PARCELA = @IdParcela
                UNION ALL
                SELECT CAST(0 AS BIGINT), 'SITE', s.NOSSO_NUMERO, s.DT_VENCIMENTO, CAST(0 AS BIT), 2
                FROM COBR.Boleto_Site s WITH (NOLOCK)
                WHERE s.ID_PARCELA = @IdParcela AND s.ATIVO = 1) u
          ORDER BY u.PRIORIDADE, u.ID_BOLETO DESC) x
    OUTER APPLY COBR.fn_COBR_Boleto_Pago_Pendente(x.ID_BOLETO) pg
    WHERE x.SITUACAO <> 'CANCELADO'
);
GO
