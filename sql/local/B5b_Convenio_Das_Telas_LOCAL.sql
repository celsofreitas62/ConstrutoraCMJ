/*******************************************************************************
  Script      : B5b - empresa, convênio e parcelas inventados para o teste da tela
                Convênios de cobrança (teste das telas, seção 49)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. SÓ NO LOCAL. Rodar antes de cada teste completo, com o
                B2c_Ligar_Cobranca_LOCAL.sql: deixa o convênio desligado e sem espécie e
                tira as marcas do teste anterior. Empresa própria, com endereço, porque
                ligar exige e as da CMJ no LOCAL ainda não têm.
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
SET XACT_ABORT ON;
DECLARE @E INT, @K INT, @C INT, @L BIGINT, @Hoje DATE = SYSDATETIME();
BEGIN TRANSACTION;
SELECT @E = ID_EMPRESA FROM CAD.Empresa WHERE CNPJ = '99887766000105';
IF @E IS NULL
BEGIN
    INSERT INTO CAD.Empresa (RAZAO_SOCIAL, NOME_FANTASIA, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP, LIVRO_CONTABIL) VALUES (N'Empresa das telas B5b Ltda', N'Empresa das telas B5b', '99887766000105', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000', 0);
    SET @E = SCOPE_IDENTITY();
END;
UPDATE CAD.Empresa SET LIVRO_CONTABIL = 0 WHERE ID_EMPRESA = @E AND LIVRO_CONTABIL = 1;
SELECT @K = ID_CONTA FROM BANCO.Conta WHERE DESCRICAO = N'Conta das telas B5b';
IF @K IS NULL
BEGIN
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV, MOSTRA_SALDO) SELECT @E, N'Conta das telas B5b', 'CORRENTE', b.ID_BANCO, '99996', '1', 0 FROM BANCO.Banco b WHERE b.CODIGO = '748';
    SET @K = SCOPE_IDENTITY();
END;
IF NOT EXISTS (SELECT 1 FROM COBR.Convenio WHERE ID_CONTA = @K)
    INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO) VALUES (@K, '0996', '14', '99996');
UPDATE COBR.Convenio SET SITUACAO = 'DESLIGADO', ESPECIE = '' WHERE ID_CONTA = @K AND (SITUACAO <> 'DESLIGADO' OR ESPECIE <> '');
UPDATE COBR.Boleto_Site SET ATIVO = 0, DT_RETIRADA = SYSDATETIME(), USUARIO_RETIRADA = N'teste das telas' WHERE ID_EMPRESA = @E AND ATIVO = 1;
IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento WHERE ID_EMPRESA = @E)
BEGIN
    SELECT @C = ID_PESSOA FROM CAD.Pessoa WHERE NOME = N'José das telas B4e';
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1), 3, N'Teste das telas B5b');
    SET @L = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 3, '2035-01-10', 1), (@L, 2, 3, '2035-02-10', 1), (@L, 3, 3, '2035-03-10', 1);
END;
COMMIT TRANSACTION;
SELECT v.ID_CONVENIO, v.SITUACAO, (SELECT COUNT(*) FROM COBR.fn_COBR_Parcelas_Sem_Boleto(@E)) AS SEM_BOLETO FROM COBR.Convenio v WHERE v.ID_CONTA = @K;
