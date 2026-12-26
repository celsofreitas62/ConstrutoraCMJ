-- EXECUTOR: BANCO=SISTEMACMJ_LOCAL
/*******************************************************************************
  Script      : unidades vendidas que o Access conhece, para as planilhas da I6 (SÓ LEITURA)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 26/12/2026 (I6a)
  Descrição   : Uma linha por imóvel do Access (Maui 72, Orion 75, Opera 77, Music 78), com o
                comprador da venda. O resultado (executor_sql/saida, fora do Git: tem nome de
                cliente) é lido por docs/documentos/montar_planilhas_unidades.py.
*******************************************************************************/
SET NOCOUNT ON;
SELECT i.EmpVinculada AS OBRA, i.CodImovel AS COD, REPLACE(ISNULL(i.NomeImovel, N''), N'|', N'/') AS NOME, REPLACE(ISNULL(i.Divisao, N''), N'|', N'/') AS DIVISAO, REPLACE(ISNULL(i.Estilo, N''), N'|', N'/') AS ESTILO,
       ISNULL((SELECT TOP 1 REPLACE(p.NOME, N'|', N'/') FROM FIN.Lancamento_Venda_Access v JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = v.ID_LANCAMENTO JOIN CAD.Pessoa p ON p.ID_PESSOA = l.ID_PESSOA
               WHERE v.COD_IMOVEL = TRY_CAST(i.CodImovel AS INT) ORDER BY v.ID_LANCAMENTO), N'') AS COMPRADOR
FROM MIG.Access_Imoveis i
WHERE i.EmpVinculada IN ('72', '75', '77', '78') AND i.Vendido = 'True'
ORDER BY i.EmpVinculada, TRY_CAST(i.CodImovel AS INT);
