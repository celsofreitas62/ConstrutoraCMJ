/*******************************************************************************
  Script      : B2c - liga (ou desliga) a Cobrança no LOCAL para o teste completo
                das telas, seção 41
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. SÓ NO LOCAL. B5b (23/12/2026): liga também a tela
                Convênios. A página da tela Boletos só nasce no B5c:
                depois do teste, rodar de novo com @Ligar = 0.
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
DECLARE @Ligar BIT = 1;
UPDATE SIS.Modulo SET HABILITADO = @Ligar WHERE CODIGO = 'COBR';
UPDATE SIS.Item   SET HABILITADO = @Ligar WHERE CODIGO IN ('COBR_BOLETO', 'COBR_CONVENIO');
SELECT m.HABILITADO AS MODULO, i.HABILITADO AS TELA FROM SIS.Modulo m INNER JOIN SIS.Item i ON i.ID_MODULO = m.ID_MODULO WHERE i.CODIGO = 'COBR_BOLETO';
