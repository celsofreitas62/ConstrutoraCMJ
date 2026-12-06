/*******************************************************************************
  Script      : P33b - liga a tela Financeiro › Livro caixa contábil (FIN_LIVRO_CAIXA)
                no LOCAL
  Banco       : SISTEMACMJ_LOCAL (na CMJ liga-se pela tela Sistema › Módulos e telas)
  Criação     : 06/12/2026 (Claude)
*******************************************************************************/
SET NOCOUNT ON;
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este script só roda no SISTEMACMJ_LOCAL.', 16, 1);
    SET NOEXEC ON;
END;
GO
UPDATE SIS.Item
   SET HABILITADO = 1, MOTIVO_HABILITACAO = N'P33b: ligada no LOCAL para desenvolvimento',
       DT_HABILITACAO = SYSDATETIME(), USUARIO_HABILITACAO = N'instalacao',
       DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO IN ('FIN_LIVRO_CAIXA') AND HABILITADO = 0;

SELECT CODIGO, HABILITADO FROM SIS.Item WHERE CODIGO IN ('FIN_LIVRO_CAIXA');
GO
SET NOEXEC OFF;
GO
