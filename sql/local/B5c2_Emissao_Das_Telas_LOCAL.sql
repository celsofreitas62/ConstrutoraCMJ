/*******************************************************************************
  Script      : B5c2 - empresa, convênio e parcelas inventados para o teste de emitir,
                imprimir e cancelar na tela Boletos (teste das telas, seção 51)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. SÓ NO LOCAL. Rodar antes de cada teste completo, com o
                B2c_Ligar_Cobranca_LOCAL.sql: cancela os boletos inventados do teste
                anterior. Convênio de HOMOLOGACAO: nada daqui vale como cobrança.
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
SET XACT_ABORT ON;
DECLARE @E INT, @K INT, @C INT, @C2 INT, @L BIGINT, @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
BEGIN TRANSACTION;
SELECT @E = ID_EMPRESA FROM CAD.Empresa WHERE CNPJ = '99887755000117';
IF @E IS NULL
BEGIN
    INSERT INTO CAD.Empresa (RAZAO_SOCIAL, NOME_FANTASIA, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP, LIVRO_CONTABIL) VALUES (N'Empresa das telas B5c2 Ltda', N'Empresa das telas B5c2', '99887755000117', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000', 0);
    SET @E = SCOPE_IDENTITY();
END;
UPDATE CAD.Empresa SET LIVRO_CONTABIL = 0 WHERE ID_EMPRESA = @E AND LIVRO_CONTABIL = 1;
SELECT @K = ID_CONTA FROM BANCO.Conta WHERE DESCRICAO = N'Conta das telas B5c2';
IF @K IS NULL
BEGIN
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV, MOSTRA_SALDO) SELECT @E, N'Conta das telas B5c2', 'CORRENTE', b.ID_BANCO, '99995', '3', 0 FROM BANCO.Banco b WHERE b.CODIGO = '748';
    SET @K = SCOPE_IDENTITY();
END;
IF NOT EXISTS (SELECT 1 FROM COBR.Convenio WHERE ID_CONTA = @K)
    INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE) VALUES (@K, '0995', '15', '99995', 'HOMOLOGACAO', 'DMI');
UPDATE COBR.Convenio SET SITUACAO = 'HOMOLOGACAO' WHERE ID_CONTA = @K AND SITUACAO <> 'HOMOLOGACAO';
SELECT @C = ID_PESSOA FROM CAD.Pessoa WHERE NOME = N'Maria das telas B5c2';
IF @C IS NULL
BEGIN
    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Maria das telas B5c2', '11144477735', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG');
    SET @C = SCOPE_IDENTITY();
    INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C, 'EMAIL', N'maria.b5c2@exemplo.com.br', 1, 1);
END;
SELECT @C2 = ID_PESSOA FROM CAD.Pessoa WHERE NOME = N'Cliente sem cadastro B5c2';
IF @C2 IS NULL
BEGIN
    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CLIENTE, ATIVO) VALUES ('F', N'Cliente sem cadastro B5c2', 1, 1);
    SET @C2 = SCOPE_IDENTITY();
END;
-- B5d: chave PIX (sem ela o boleto não entra na remessa) e nenhuma remessa do teste anterior
UPDATE COBR.Convenio SET CHAVE_PIX = '123e4567-e89b-12d3-a456-426614174000' WHERE ID_CONTA = @K AND CHAVE_PIX = '';
DELETE d FROM COBR.Remessa_Download d INNER JOIN COBR.Remessa r ON r.ID_REMESSA = d.ID_REMESSA INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO WHERE v.ID_CONTA = @K;
DELETE a FROM COBR.Remessa_Arquivo a INNER JOIN COBR.Remessa r ON r.ID_REMESSA = a.ID_REMESSA INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO WHERE v.ID_CONTA = @K;
DELETE i FROM COBR.Remessa_Item i INNER JOIN COBR.Remessa r ON r.ID_REMESSA = i.ID_REMESSA INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO WHERE v.ID_CONTA = @K;
DELETE r FROM COBR.Remessa r INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO WHERE v.ID_CONTA = @K;
DELETE n FROM COBR.Remessa_Numero n INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = n.ID_CONVENIO WHERE v.ID_CONTA = @K;
UPDATE COBR.Boleto SET SITUACAO = 'CANCELADO', MOTIVO_SITUACAO = N'Teste das telas: volta ao começo.' WHERE ID_EMPRESA = @E AND SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA');
IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento WHERE ID_EMPRESA = @E)
BEGIN
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @Hoje, @Mes, 3, N'Teste das telas B5c2');
    SET @L = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 2, '2035-01-10', 1), (@L, 2, 2, '2035-02-10', 2);
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C2, @Hoje, @Mes, 4, N'Teste das telas B5c2');
    SET @L = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 1, '2035-03-10', 4);
END;
COMMIT TRANSACTION;
SELECT v.ID_CONVENIO, v.SITUACAO, (SELECT COUNT(*) FROM COBR.fn_COBR_Parcelas_Sem_Boleto(@E)) AS SEM_BOLETO FROM COBR.Convenio v WHERE v.ID_CONTA = @K;
