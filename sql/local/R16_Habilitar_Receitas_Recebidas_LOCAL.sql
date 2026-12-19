/*******************************************************************************
  Script      : R16 - liga a tela Receitas recebidas (FIN_RECEITAS_RECEBIDAS)
                no SISTEMACMJ_LOCAL (só desenvolvimento; na CMJ, pela tela
                Sistema › Módulos e telas ou pelo script da versão).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0)
*******************************************************************************/
IF DB_NAME() NOT IN (N'SISTEMACMJ_LOCAL', N'SISTEMACMJ')
BEGIN
    RAISERROR(N'Banco errado. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
SET NOCOUNT ON;
UPDATE SIS.Item
   SET HABILITADO = 1, SO_TESTE = 0, MOTIVO_HABILITACAO = N'R16: receitas recebidas (desenvolvimento)', DT_HABILITACAO = SYSDATETIME(),
       USUARIO_HABILITACAO = N'instalacao', DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO = 'FIN_RECEITAS_RECEBIDAS' AND (HABILITADO = 0 OR SO_TESTE = 1);
SELECT CODIGO, NOME, CODIGO_CURTO, HABILITADO FROM SIS.Item WHERE CODIGO = 'FIN_RECEITAS_RECEBIDAS';
GO
SET NOEXEC OFF;
GO
