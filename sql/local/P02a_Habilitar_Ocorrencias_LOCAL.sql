/*******************************************************************************
  Script      : P02a - liga a tela Financeiro › Ocorrências mensais (FIN_OCORRENCIA) no LOCAL
  Banco       : SISTEMACMJ_LOCAL (na CMJ liga-se pela tela Sistema › Módulos e telas)
  Criação     : 05/12/2026 (Claude)
*******************************************************************************/
SET NOCOUNT ON;
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este script só roda no SISTEMACMJ_LOCAL.', 16, 1);
    SET NOEXEC ON;
END;
GO
UPDATE SIS.Item
   SET HABILITADO = 1, MOTIVO_HABILITACAO = N'P02a: ligada no LOCAL para desenvolvimento',
       DT_HABILITACAO = SYSDATETIME(), USUARIO_HABILITACAO = N'instalacao',
       DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO = 'FIN_OCORRENCIA' AND HABILITADO = 0;

SELECT CODIGO, HABILITADO FROM SIS.Item WHERE CODIGO = 'FIN_OCORRENCIA';
GO
SET NOEXEC OFF;
GO
