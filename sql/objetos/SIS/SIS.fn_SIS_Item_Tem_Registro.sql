/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Item_Tem_Registro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : 1 se a tela (@Item) mantém este registro; 0 caso contrário.
                Nunca NULL. É a fn_SIS_Item_Tem_Tabela mais a conferência do
                registro quando duas telas dividem a mesma tabela: um
                lançamento a pagar só vale pela tela Contas a pagar e um a
                receber só pela Contas a receber (quem só tem permissão numa
                delas não vê nem exclui o anexo ou o histórico da outra).
                Registro inexistente: vale a conferência da tabela (quem chama
                já trata "não encontrado").

  Changelog:
    v1.0 (24/12/2026) - Criação (PF3, pente fino da 3.6).

  Homologação:
    -- SELECT SIS.fn_SIS_Item_Tem_Registro('FIN_PAGAR', 'FIN.Lancamento', 1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Item_Tem_Registro] (@Item VARCHAR(40), @Tabela NVARCHAR(256), @IdRegistro BIGINT)
RETURNS BIT
AS
BEGIN
    IF SIS.fn_SIS_Item_Tem_Tabela(@Item, @Tabela) = 0 RETURN 0;

    IF LTRIM(RTRIM(@Tabela)) = N'FIN.Lancamento' AND @Item IN ('FIN_PAGAR', 'FIN_RECEBER')
       AND EXISTS (SELECT 1 FROM FIN.Lancamento l
                   WHERE l.ID_LANCAMENTO = @IdRegistro AND l.TIPO <> CASE @Item WHEN 'FIN_PAGAR' THEN 'P' ELSE 'R' END)
        RETURN 0;

    RETURN 1;
END;
GO
