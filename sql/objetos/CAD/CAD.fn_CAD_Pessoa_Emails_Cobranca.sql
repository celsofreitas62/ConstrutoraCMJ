/*******************************************************************************
  Objeto      : [CAD].[fn_CAD_Pessoa_Emails_Cobranca]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Fonte ÚNICA de para quem vai o e-mail de cobrança do parceiro (recibo e boleto):
                os contatos ativos marcados "Recebe cobrança"; sem eles, o principal; sem ele, o
                primeiro. EMAILS com "; " entre os endereços; '' = nenhum e-mail válido.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6a).

  Homologação (LOCAL):
    -- SELECT * FROM CAD.fn_CAD_Pessoa_Emails_Cobranca(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [CAD].[fn_CAD_Pessoa_Emails_Cobranca] (@IdPessoa INT)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(LEFT(ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), c.EMAIL), N'; ') WITHIN GROUP (ORDER BY c.ID_PESSOA_CONTATO), N''), 2000) AS NVARCHAR(2000)) AS EMAILS
    FROM (SELECT pc.ID_PESSOA_CONTATO, LTRIM(RTRIM(pc.VALOR)) AS EMAIL,
                 DENSE_RANK() OVER (ORDER BY CASE WHEN pc.RECEBE_COBRANCA = 1 THEN 0 WHEN pc.PRINCIPAL = 1 THEN 1 ELSE 2 + pc.ID_PESSOA_CONTATO END) AS GRUPO
          FROM CAD.Pessoa_Contato pc
          WHERE pc.ID_PESSOA = @IdPessoa AND pc.ATIVO = 1 AND pc.TIPO = 'EMAIL' AND SIS.fn_SIS_Email_Valido(pc.VALOR) = 1) c
    WHERE c.GRUPO = 1
);
GO
