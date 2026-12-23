/*******************************************************************************
  Script      : B3c - convênio e boletos inventados para o teste da remessa pela
                API (teste das telas, seção 42)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. SÓ NO LOCAL. Rodar antes de cada teste completo, com o
                B2c_Ligar_Cobranca_LOCAL.sql: apaga as remessas inventadas do teste
                anterior e deixa os dois boletos prontos para ir ao banco.
                Convênio de HOMOLOGACAO, com cooperativa e beneficiário inventados,
                numa conta só dele: nada se mistura com os convênios da CMJ.
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
SET XACT_ABORT ON;
DECLARE @K INT, @E INT, @V INT, @C INT, @Hoje DATE = SYSDATETIME();
SELECT @E = ID_EMPRESA FROM BANCO.Conta WHERE DESCRICAO = N'Conta das telas R24';
IF @E IS NULL THROW 50001, N'Rodar antes o sql/local/R24_Conta_Das_Telas_LOCAL.sql.', 1;

BEGIN TRANSACTION;
SELECT @K = ID_CONTA FROM BANCO.Conta WHERE DESCRICAO = N'Conta das telas B3c';
IF @K IS NULL
BEGIN
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) SELECT @E, N'Conta das telas B3c', 'CORRENTE', b.ID_BANCO, '99999', '9' FROM BANCO.Banco b WHERE b.CODIGO = '748';
    SET @K = SCOPE_IDENTITY();
END;
SELECT @V = ID_CONVENIO FROM COBR.Convenio WHERE ID_CONTA = @K;
IF @V IS NULL
BEGIN
    INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, CHAVE_PIX) VALUES (@K, '0998', '12', '99998', 'HOMOLOGACAO', 'DMI', '123e4567-e89b-12d3-a456-426614174000');
    SET @V = SCOPE_IDENTITY();
END;
SELECT TOP (1) @C = ID_PESSOA FROM CAD.Pessoa WHERE CLIENTE = 1 AND ATIVO = 1 ORDER BY ID_PESSOA;

-- volta ao começo: só as remessas deste convênio inventado
DELETE d FROM COBR.Remessa_Download d INNER JOIN COBR.Remessa r ON r.ID_REMESSA = d.ID_REMESSA WHERE r.ID_CONVENIO = @V;
DELETE a FROM COBR.Remessa_Arquivo a INNER JOIN COBR.Remessa r ON r.ID_REMESSA = a.ID_REMESSA WHERE r.ID_CONVENIO = @V;
DELETE i FROM COBR.Remessa_Item i INNER JOIN COBR.Remessa r ON r.ID_REMESSA = i.ID_REMESSA WHERE r.ID_CONVENIO = @V;
DELETE FROM COBR.Remessa WHERE ID_CONVENIO = @V;
DELETE FROM COBR.Remessa_Numero WHERE ID_CONVENIO = @V;

INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, DOCUMENTO, PARCELA, QTD_PARCELAS, REFERENTE, DT_EMISSAO, DT_VENCIMENTO, VALOR,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_BAIRRO,
       PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -500 - s.SEQ, -1, @E, @C, 'CNAB240', 1, 'EMITIDO', n.NN, N'CT B3c', s.SEQ, 2, N'Teste da remessa pela API', @Hoje, v.D, 200 + s.SEQ,
       2, 1, 'DMI', '0998', '12', '99998', N'Empresa das telas B3c Ltda', '11222333000181', N'Rua Um, 10 - Centro - Poços de Caldas/MG', N'Cliente das telas B3c', '52998224725', N'Rua Dois, 20', N'Centro',
       '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM (VALUES (1), (2)) s (SEQ)
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0998', '12', '99998', YEAR(@Hoje), 2, s.SEQ) AS NN, DATEADD(DAY, 3650, @Hoje) AS D) v0
CROSS APPLY (SELECT v0.NN) n CROSS APPLY (SELECT v0.D) v
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0998', '12', '99998', 200 + s.SEQ, v.D) c
WHERE NOT EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_CONVENIO = @V AND b.ID_PARCELA = -500 - s.SEQ);
UPDATE COBR.Boleto SET SITUACAO = 'EMITIDO', MOTIVO_SITUACAO = N'Teste das telas: volta ao começo.' WHERE ID_CONVENIO = @V AND SITUACAO <> 'EMITIDO';
COMMIT TRANSACTION;
SELECT @V AS ID_CONVENIO, b.ID_BOLETO, b.SITUACAO, b.NOSSO_NUMERO_TEXTO, b.VALOR FROM COBR.Boleto b WHERE b.ID_CONVENIO = @V ORDER BY b.ID_BOLETO;
