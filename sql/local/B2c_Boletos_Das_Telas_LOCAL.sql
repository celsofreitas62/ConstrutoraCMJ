/*******************************************************************************
  Script      : B2c - boletos inventados para o teste do PDF pela API
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. SÓ NO LOCAL (não vai para a CMJ). Idempotente.
  Descrição   : Um boleto em cada situação, na "Conta das telas R24", com cooperativa,
                posto e beneficiário do exemplo do manual do Sicredi (0165.02.00623) e o
                código PIX de exemplo do manual: não se pagam. O convênio fica DESLIGADO
                (não emite) e nenhum lançamento é criado (parcela negativa).
                Rodar antes o R24_Conta_Das_Telas_LOCAL.sql.
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
SET XACT_ABORT ON;
DECLARE @K INT, @E INT, @V INT, @C INT, @Hoje DATE = SYSDATETIME();
SELECT @K = ID_CONTA, @E = ID_EMPRESA FROM BANCO.Conta WHERE DESCRICAO = N'Conta das telas R24';
IF @K IS NULL THROW 50001, N'Rodar antes o sql/local/R24_Conta_Das_Telas_LOCAL.sql.', 1;

BEGIN TRANSACTION;
IF NOT EXISTS (SELECT 1 FROM COBR.Convenio WHERE ID_CONTA = @K)
    INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO) VALUES (@K, '0165', '02', '00623', 'DESLIGADO');
SELECT @V = ID_CONVENIO FROM COBR.Convenio WHERE ID_CONTA = @K AND COOPERATIVA = '0165';
SELECT TOP (1) @C = ID_PESSOA FROM CAD.Pessoa WHERE CLIENTE = 1 AND ATIVO = 1 ORDER BY ID_PESSOA;

INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, DOCUMENTO, PARCELA, QTD_PARCELAS, REFERENTE, DT_EMISSAO, DT_VENCIMENTO, VALOR,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_BAIRRO,
       PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL, PIX_COPIA_COLA)
SELECT @V, -s.SEQ, -1, @E, @C, 'CNAB240', s.HOMOLOGACAO, s.SITUACAO, n.NN, N'CT B2c', s.SEQ, 9, N'Apartamento 101 - Teste das telas', DATEADD(DAY, -20, @Hoje), v.D, 100 + s.SEQ,
       2, 1, 'DMI', '0165', '02', '00623', N'Empresa das telas B2c Ltda', '11222333000181', N'Rua Um, 10 - Centro - Poços de Caldas/MG', N'Cliente das telas B2c', '52998224725', N'Rua Dois, 20', N'Centro',
       '37701004', N'Poços de Caldas', 'MG', CASE WHEN s.SEQ = 9 THEN STUFF(c.CODIGO_BARRAS, 19, 1, '7') ELSE c.CODIGO_BARRAS END, c.LINHA_DIGITAVEL,
       CASE WHEN s.SEQ = 1 THEN N'00020126910014br.gov.bcb.pix2569pix-qrcode.sicredi.com.br/qr/v2/cobv/c1f7e23631cd49c8be2ec56551f129775204000053039865802BR5903PIX6006Cidade62070503***63048A39' ELSE N'' END
FROM (VALUES (1, 'REGISTRADO', 0, 3650), (2, 'REGISTRADO', 0, -5), (3, 'EMITIDO', 0, 3650), (4, 'ENVIADO', 1, 3650), (5, 'LIQUIDADO', 0, 10), (6, 'BAIXA_PEDIDA', 0, 10), (7, 'CANCELADO', 0, 10), (8, 'RECUSADO', 0, 10),
             (9, 'REGISTRADO', 0, 3650)) s (SEQ, SITUACAO, HOMOLOGACAO, VENC)   -- 9: código de barras estragado de propósito
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0165', '02', '00623', YEAR(@Hoje), 2, s.SEQ) AS NN) n
CROSS APPLY (SELECT DATEADD(DAY, s.VENC, @Hoje) AS D) v
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0165', '02', '00623', 100 + s.SEQ, v.D) c
WHERE NOT EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_CONVENIO = @V AND b.ID_PARCELA = -s.SEQ);
COMMIT TRANSACTION;
SELECT ID_BOLETO, ID_PARCELA, SITUACAO, HOMOLOGACAO, NOSSO_NUMERO_TEXTO, DT_VENCIMENTO, VALOR FROM COBR.Boleto WHERE ID_CONVENIO = @V ORDER BY ID_BOLETO;
