/*******************************************************************************
  Script      : P02c - migração das ocorrências mensais do Access no LOCAL
  Banco       : SISTEMACMJ_LOCAL
  Criação     : 05/12/2026 (Claude)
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
EXEC MIG.MIG_Carga_Processar @Pasta = N'C:\SistemaCMJ\legado\dados_brutos', @Somente = N'Access_Ocorrencias,Access_Ocorrencias_AnoMes';
SELECT TABELA, LINHAS, RESULTADO, MENSAGEM FROM MIG.Carga_Log WHERE DT_CARGA >= DATEADD(MINUTE, -5, SYSDATETIME()) ORDER BY ID_CARGA_LOG;
EXEC MIG.MIG_Ocorrencias_Processar @Executar = @Executar;
GO
SET NOEXEC OFF;
GO
