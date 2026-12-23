/*******************************************************************************
  Script      : B4e - convênio, parcelas e boletos inventados para o teste do
                retorno pela API (teste das telas, seção 47)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. SÓ NO LOCAL. Rodar antes de cada teste completo, com o
                B2c_Ligar_Cobranca_LOCAL.sql: apaga os retornos inventados do teste
                anterior e volta os boletos ao começo.
                Convênio em PRODUCAO, porque homologação nunca gera baixa, com
                cooperativa e beneficiário inventados, numa conta só dele. O teste
                baixa duas parcelas de verdade e estorna no fim. Se ele parar no
                meio, a próxima rodada cria outra conta a receber.
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
SET XACT_ABORT ON;
DECLARE @K INT, @E INT, @V INT, @C INT, @CC INT, @PL INT, @L BIGINT, @Hoje DATE = SYSDATETIME();
SELECT @E = ID_EMPRESA FROM BANCO.Conta WHERE DESCRICAO = N'Conta das telas R24';
IF @E IS NULL THROW 50001, N'Rodar antes o sql/local/R24_Conta_Das_Telas_LOCAL.sql.', 1;

BEGIN TRANSACTION;
SELECT @K = ID_CONTA FROM BANCO.Conta WHERE DESCRICAO = N'Conta das telas B4e';
IF @K IS NULL
BEGIN
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) SELECT @E, N'Conta das telas B4e', 'CORRENTE', b.ID_BANCO, '99997', '5' FROM BANCO.Banco b WHERE b.CODIGO = '748';
    SET @K = SCOPE_IDENTITY();
END;
SELECT @V = ID_CONVENIO FROM COBR.Convenio WHERE ID_CONTA = @K;
IF @V IS NULL
BEGIN
    INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, MULTA_PERC) VALUES (@K, '0997', '13', '99997', 'PRODUCAO', 'DMI', @Hoje, 2);
    SET @V = SCOPE_IDENTITY();
END;
SELECT @C = ID_PESSOA FROM CAD.Pessoa WHERE NOME = N'José das telas B4e';
IF @C IS NULL
BEGIN
    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'José das telas B4e', '39053344705', 1, 1);
    SET @C = SCOPE_IDENTITY();
END;

-- volta ao começo: só os retornos deste convênio inventado
DELETE a FROM COBR.Retorno_Arquivo a INNER JOIN COBR.Retorno r ON r.ID_RETORNO = a.ID_RETORNO WHERE r.ID_CONVENIO = @V;
DELETE i FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO WHERE r.ID_CONVENIO = @V;
DELETE FROM COBR.Retorno WHERE ID_CONVENIO = @V;

-- parcelas em aberto, com vencimento contado de hoje; 1 e 3 com o mesmo valor, para o aviso do boleto de fora
SELECT TOP (1) @L = l.ID_LANCAMENTO FROM FIN.Lancamento l
WHERE l.ID_PESSOA = @C AND l.HISTORICO = N'Teste das telas B4e' AND l.ATIVO = 1 AND (SELECT COUNT(*) FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SALDO = p.VALOR) = 3
ORDER BY l.ID_LANCAMENTO DESC;
IF @L IS NULL
BEGIN
    SELECT TOP (1) @CC = ID_CENTRO_CUSTO FROM CAD.Centro_Custo WHERE ID_EMPRESA = @E AND ATIVO = 1 ORDER BY ID_CENTRO_CUSTO;
    -- fora das vendas (20.1.01), para não aparecer no quadro do R27c
    SELECT TOP (1) @PL = v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 AND v.CODIGO NOT LIKE '20.1.01%' ORDER BY v.ID_PLANO_CONTA;
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @CC, @PL, DATEADD(DAY, -10, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -10, @Hoje)), MONTH(DATEADD(DAY, -10, @Hoje)), 1), 1508, N'Teste das telas B4e');
    SET @L = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 3, @Hoje, 503), (@L, 2, 3, @Hoje, 502), (@L, 3, 3, @Hoje, 503);
END;
UPDATE FIN.Parcela SET DT_VENCIMENTO = DATEADD(DAY, CASE NUMERO WHEN 1 THEN 30 WHEN 2 THEN -10 ELSE 0 END, @Hoje) WHERE ID_LANCAMENTO = @L;

INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, SITUACAO, NOSSO_NUMERO, DOCUMENTO, PARCELA, QTD_PARCELAS, REFERENTE, DT_EMISSAO, DT_VENCIMENTO, VALOR,
       MULTA_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_BAIRRO,
       PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, p.ID_PARCELA, @L, @E, @C, 'CNAB240', 'ENVIADO', n.NN, N'CT B4e', p.NUMERO, 3, N'Teste do retorno pela API', DATEADD(DAY, -10, @Hoje), p.DT_VENCIMENTO, p.VALOR,
       2, 'DMI', '0997', '13', '99997', N'Empresa das telas B4e Ltda', '11222333000181', N'Rua Um, 10 - Centro - Poços de Caldas/MG', N'José das telas B4e', '39053344705', N'Rua Dois, 20', N'Centro',
       '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM FIN.Parcela p
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0997', '13', '99997', 2026, 2, p.NUMERO) AS NN) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0997', '13', '99997', p.VALOR, p.DT_VENCIMENTO) c
WHERE p.ID_LANCAMENTO = @L AND p.NUMERO IN (1, 2) AND NOT EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_CONVENIO = @V AND b.NOSSO_NUMERO = n.NN);
UPDATE b SET b.SITUACAO = CASE b.PARCELA WHEN 1 THEN 'ENVIADO' ELSE 'REGISTRADO' END, b.MOTIVO_SITUACAO = N'Teste das telas: volta ao começo.', b.PIX_COPIA_COLA = '',
             b.ID_PARCELA = p.ID_PARCELA, b.ID_LANCAMENTO = @L, b.DT_VENCIMENTO = p.DT_VENCIMENTO, b.CODIGO_BARRAS = c.CODIGO_BARRAS, b.LINHA_DIGITAVEL = c.LINHA_DIGITAVEL
FROM COBR.Boleto b INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = @L AND p.NUMERO = b.PARCELA
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(b.NOSSO_NUMERO, '0997', '13', '99997', p.VALOR, p.DT_VENCIMENTO) c
WHERE b.ID_CONVENIO = @V;
COMMIT TRANSACTION;
SELECT @V AS ID_CONVENIO, @L AS ID_LANCAMENTO, b.ID_BOLETO, b.PARCELA, b.SITUACAO, b.NOSSO_NUMERO, b.DT_VENCIMENTO, b.VALOR FROM COBR.Boleto b WHERE b.ID_CONVENIO = @V ORDER BY b.PARCELA;
