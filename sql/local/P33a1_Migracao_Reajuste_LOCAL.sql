/*******************************************************************************
  Script      : P33a1 - migração dos dados de reajuste das parcelas de venda no LOCAL
  Banco       : SISTEMACMJ_LOCAL
  Criação     : 06/12/2026 (Claude)
  Como usar   : 1º rodar como está (prévia, nada gravado); conferida a prévia,
                trocar @Executar para 1 e rodar de novo (pode repetir).
*******************************************************************************/
SET NOCOUNT ON;
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este script só roda no SISTEMACMJ_LOCAL.', 16, 1);
    SET NOEXEC ON;
END;
GO
DECLARE @Executar BIT = 0;
EXEC MIG.MIG_Reajuste_Processar @Executar = @Executar;
GO
SET NOEXEC OFF;
GO
