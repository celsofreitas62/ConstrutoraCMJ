/*******************************************************************************
  Script      : P01b - liga a tela Cadastros › Feriados (CAD_FERIADO) no LOCAL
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
   SET HABILITADO = 1, MOTIVO_HABILITACAO = N'P01b: ligada no LOCAL para desenvolvimento',
       DT_HABILITACAO = SYSDATETIME(), USUARIO_HABILITACAO = N'instalacao',
       DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO = 'CAD_FERIADO' AND HABILITADO = 0;

SELECT CODIGO, HABILITADO FROM SIS.Item WHERE CODIGO = 'CAD_FERIADO';
GO
SET NOEXEC OFF;
GO
