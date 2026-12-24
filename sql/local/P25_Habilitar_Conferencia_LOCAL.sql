/*******************************************************************************
  Script      : P25 - liga a tela Conferência diária (FIN_CONFERENCIA, FIN-0017)
                no SISTEMACMJ_LOCAL (só desenvolvimento; na CMJ, pela tela
                Sistema › Módulos e telas ou pelo script da versão).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0)
*******************************************************************************/
IF DB_NAME() NOT IN (N'SISTEMACMJ_LOCAL', N'SISTEMACMJ')
BEGIN
    RAISERROR(N'Banco errado. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
SET NOCOUNT ON;
UPDATE SIS.Item
   SET HABILITADO = 1, SO_TESTE = 0, MOTIVO_HABILITACAO = N'P25: conferência diária (desenvolvimento)', DT_HABILITACAO = SYSDATETIME(),
       USUARIO_HABILITACAO = N'instalacao', DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO = 'FIN_CONFERENCIA' AND (HABILITADO = 0 OR SO_TESTE = 1);
-- no notebook a rotina fica desligada, para não mandar e-mail (como SAUDE_DIARIA)
IF DB_NAME() = N'SISTEMACMJ_LOCAL'
    UPDATE SIS.Rotina SET ATIVA = 0, PROXIMA_EXECUCAO = NULL WHERE CODIGO = 'CONFERENCIA_DIARIA' AND ATIVA = 1;
SELECT CODIGO, NOME, CODIGO_CURTO, HABILITADO FROM SIS.Item WHERE CODIGO = 'FIN_CONFERENCIA';
GO
SET NOEXEC OFF;
GO
