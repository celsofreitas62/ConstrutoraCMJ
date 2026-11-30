/*******************************************************************************
  Script      : 04i - habilitar no LOCAL a tela nova do módulo Bancos
                (Conciliação). Na instalação da CMJ ela nasce desligada
                (habilitar pela tela Sistema › Módulos e telas, P30, quando
                existir).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 30/11/2026
*******************************************************************************/
SET NOCOUNT ON;
UPDATE SIS.Item SET HABILITADO = 1, DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO = 'BANCO_CONCILIACAO' AND HABILITADO = 0;
SELECT CODIGO, HABILITADO FROM SIS.Item WHERE CODIGO = 'BANCO_CONCILIACAO';
