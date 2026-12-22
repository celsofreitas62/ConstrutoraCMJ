/*******************************************************************************
  Script      : R24 - conta e movimento para o teste das telas do cheque em trânsito
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. SÓ NO LOCAL (não vai para a CMJ). Idempotente.
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;

IF NOT EXISTS (SELECT 1 FROM BANCO.Conta WHERE DESCRICAO = N'Conta das telas R24')
BEGIN
    DECLARE @C INT;
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, CONCILIA, MOSTRA_SALDO, SALDO_INICIAL, DT_SALDO_INICIAL)
    SELECT TOP 1 e.ID_EMPRESA, N'Conta das telas R24', 'CORRENTE', b.ID_BANCO, '9999', '240024', 0, 0, 1000, '20261220'
    FROM CAD.Empresa e CROSS JOIN BANCO.Banco b WHERE e.ATIVO = 1 AND b.CODIGO = '748' ORDER BY e.ID_EMPRESA;
    SET @C = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@C, '20261218', -300, 'BAIXA', N'Cheque das telas R24', N'Cheque 469');
END;
-- volta ao começo se um teste parou no meio
SELECT m.EM_TRANSITO AS ANTES FROM BANCO.Movimento m INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA WHERE c.DESCRICAO = N'Conta das telas R24';
UPDATE m SET m.EM_TRANSITO = 0 FROM BANCO.Movimento m INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA WHERE c.DESCRICAO = N'Conta das telas R24' AND m.EM_TRANSITO = 1;
SELECT c.ID_CONTA, m.ID_MOVIMENTO, m.EM_TRANSITO FROM BANCO.Conta c INNER JOIN BANCO.Movimento m ON m.ID_CONTA = c.ID_CONTA WHERE c.DESCRICAO = N'Conta das telas R24';
