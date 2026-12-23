/*******************************************************************************
  Script      : R31 - conta de aplicação para o teste das telas da janela do resgate
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. SÓ NO LOCAL (não vai para a CMJ). Idempotente.
                Rodar antes o B5c2_Emissao_Das_Telas_LOCAL.sql (cria a empresa).
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, CONCILIA, MOSTRA_SALDO, SALDO_INICIAL, DT_SALDO_INICIAL)
SELECT e.ID_EMPRESA, N'Aplicação das telas R31', 'APLICACAO', b.ID_BANCO, '9999', '99995', '3', 0, 0, 10000, '20261220'
FROM CAD.Empresa e CROSS JOIN BANCO.Banco b
WHERE e.CNPJ = '99887755000117' AND b.CODIGO = '748' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.DESCRICAO = N'Aplicação das telas R31');
SELECT ID_CONTA, DESCRICAO, TIPO, ATIVO FROM BANCO.Conta WHERE DESCRICAO = N'Aplicação das telas R31';
