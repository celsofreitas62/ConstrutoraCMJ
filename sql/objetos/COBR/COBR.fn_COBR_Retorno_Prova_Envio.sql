/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Prova_Envio]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Regra única: este título do retorno prova que a remessa do boleto foi enviada ao banco? (B4b)
                Usada pela prévia (aviso) e pela gravação (marca a remessa GERADA como enviada).
                @MovimentoRemessa = 01 (entrada): qualquer resposta sobre o boleto prova, porque o
                banco só o conhece por ela. 02 (baixa): pedido recusado, ou baixado com o motivo 10
                (pedido da empresa, por arquivo); a baixa que o banco faz sozinho não prova nada.
                Título que não bate com o boleto (DADOS_NAO_BATEM) não prova.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Prova_Envio]
(
    @MovimentoRemessa  CHAR(2),
    @MovimentoRetorno  CHAR(2),
    @Motivos           VARCHAR(10),
    @Acao              VARCHAR(15),
    @Codigo            VARCHAR(40)
)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(CASE WHEN @Codigo = 'DADOS_NAO_BATEM' THEN 0
                     WHEN @MovimentoRemessa = '01' THEN 1
                     WHEN @Acao = 'RECUSA_PEDIDO' THEN 1
                     WHEN @MovimentoRetorno = '09' AND '10' IN (SUBSTRING(@Motivos, 1, 2), SUBSTRING(@Motivos, 3, 2), SUBSTRING(@Motivos, 5, 2), SUBSTRING(@Motivos, 7, 2), SUBSTRING(@Motivos, 9, 2)) THEN 1
                     ELSE 0 END AS BIT) AS PROVA
);
GO
