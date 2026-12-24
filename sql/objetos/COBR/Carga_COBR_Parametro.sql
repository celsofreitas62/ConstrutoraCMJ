/*******************************************************************************
  Objeto      : carga dos parâmetros da cobrança em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Parâmetros do boleto. Só insere o que falta (regra 39): nunca
                sobrescreve o valor que a CMJ já alterou. Os parâmetros de uso têm
                NIVEL_MINIMO 1 (os dois administradores alteram).
                Parâmetro NOVO: pôr também o número dele no fim da
                Carga_SIS_Parametro_Numero.sql (P50), no mesmo pacote.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2b): COBR_BOLETO_AVISO_GOLPE.
    v1.1 (22/12/2026) - B2c: COBR_BOLETO_PDF_MAX.
    v1.2 (23/12/2026) - B3c: COBR_REMESSA_HORA_LIMITE.
    v1.3 (23/12/2026) - B6a: textos do e-mail (COBR_EMAIL_*) e COBR_BOLETO_INSTRUCAO,
                        aprovados pelo Celso.
    v1.4 (23/12/2026) - B7a: API do Sicredi (COBR_API_*).
    v1.5 (23/12/2026) - B7c1: COBR_API_QRCODE_DIAS.
    v1.6 (24/12/2026) - B7e: COBR_API_PAGOS_*.
    v1.7 (24/12/2026) - B7g2: sai COBR_API_QRCODE_DIAS (nº 214, aposentado: o PIX só vale até o
                        vencimento); COBR_BOLETO_INSTRUCAO fala do código de barras depois do
                        vencimento (quem não mudou o texto recebe o novo).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;
SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('COBR_BOLETO_AVISO_GOLPE' AS VARCHAR(60)),
         CAST(N'Na tela do seu banco, antes de confirmar, veja se o beneficiário é {BENEFICIARIO}, CNPJ {CNPJ}, e se o banco é Sicredi (748).|Apareceu outro nome? Não pague e fale com a empresa pelos contatos que você já conhece.|Desconfie de boleto trocado por telefone, e-mail ou mensagem.' AS NVARCHAR(4000)),
         CAST('TEXTO' AS VARCHAR(10)),
         CAST(N'Boleto: aviso contra golpe impresso no recibo do pagador. A barra | muda de linha. Trocados sozinhos: {BENEFICIARIO} e {CNPJ}. Vazio = sem aviso.' AS NVARCHAR(400)), 1, CAST(N'' AS NVARCHAR(400))),
        ('COBR_BOLETO_PDF_MAX', N'100', 'INTEIRO',
         N'Boleto: máximo de boletos num PDF só (imprimir, baixar ou enviar). 0 = sem limite.', 1, N''),
        ('COBR_REMESSA_HORA_LIMITE', N'19:30', 'TEXTO',
         N'Remessa de boletos: até que horas o arquivo enviado pelo Sicredi Internet é processado no mesmo dia. Usado no lembrete da remessa gerada e ainda não enviada.', 1,
         N'16:00;16:30;17:00;17:30;18:00;18:30;19:00;19:30;20:00;20:30;21:00'),
        ('COBR_EMAIL_ASSUNTO', N'Boleto {EMPRESA} - vencimento {VENCIMENTO}', 'TEXTO',
         N'E-mail do boleto ao cliente: assunto. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO} e {VALOR}.', 1, N''),
        ('COBR_EMAIL_TEXTO', N'Olá, {CLIENTE}.||Segue o seu boleto, também em PDF no anexo:||{BOLETOS}||Antes de pagar, confira se o beneficiário é {EMPRESA}.|Se já pagou, desconsidere este e-mail.', 'TEXTO',
         N'E-mail do boleto ao cliente: mensagem. A barra | muda de linha. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO}, {VALOR} e {BOLETOS} (de cada boleto: referente, valor, vencimento, linha digitável e, até o vencimento, o PIX).', 1, N''),
        ('COBR_EMAIL_VENCIDO_ASSUNTO', N'Boleto vencido em {VENCIMENTO} - {EMPRESA}', 'TEXTO',
         N'E-mail do boleto vencido: assunto, quando todos os boletos do e-mail estão vencidos. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO} e {VALOR}. Vazio = o assunto do boleto a vencer.', 1, N''),
        ('COBR_EMAIL_VENCIDO_TEXTO', N'Olá, {CLIENTE}.||Ainda não identificamos este pagamento:||{BOLETOS}||O boleto em anexo continua valendo. O banco soma a multa e os juros na hora do pagamento.|Se já pagou, desconsidere este e-mail.', 'TEXTO',
         N'E-mail do boleto vencido: mensagem, quando todos os boletos do e-mail estão vencidos. A barra | muda de linha. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO}, {VALOR} e {BOLETOS}. Vazio = a mensagem do boleto a vencer.', 1, N''),
        ('COBR_BOLETO_INSTRUCAO', N'Pague em qualquer banco ou aplicativo.|Depois do vencimento, use este mesmo boleto, só pelo código de barras: o banco calcula a multa e os juros.', 'TEXTO',
         N'Boleto: instrução impressa quando o convênio da empresa não tem a sua (até 400 letras). A barra | muda de linha. A multa e os juros já saem sozinhos. Vale para os boletos emitidos daqui em diante. Vazio = sem instrução.', 1, N''),
        ('COBR_API_LIGADA', N'N', 'SN',
         N'API do Sicredi: S = o sistema envia e consulta boletos pela internet. N = nada é enviado e os boletos do canal API esperam. Ligar só depois de pôr as credenciais no servidor.', 2, N''),
        ('COBR_API_TENTATIVAS_MAX', N'10', 'INTEIRO',
         N'API do Sicredi: quantas vezes o sistema tenta o mesmo pedido antes de parar e avisar. A espera entre as tentativas cresce de 2 até 60 minutos.', 1, N''),
        ('COBR_API_FALHAS_AVISO', N'3', 'INTEIRO',
         N'API do Sicredi: depois de quantas falhas seguidas do mesmo pedido sai o e-mail de aviso (no máximo um por empresa e dia). 0 = avisa só quando o pedido para de vez.', 1, N''),
        ('COBR_API_MINUTOS_PRESO', N'5', 'INTEIRO',
         N'API do Sicredi: depois de quantos minutos um pedido sem resposta do próprio sistema volta para a fila. Antes de repetir, o banco é consultado. Mínimo 2.', 2, N''),
        ('COBR_API_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'API do Sicredi: grupo de e-mail que recebe os avisos de falha (Sistema › E-mails › Grupos de e-mail). Vazio = não avisa.', 1, N''),
        ('COBR_API_PAGOS_MINUTOS', N'60', 'INTEIRO',
         N'API do Sicredi: de quantos em quantos minutos o sistema pergunta ao banco o que foi pago e baixa no contas a receber. Mínimo 15. 0 = não pergunta.', 1, N''),
        ('COBR_API_PAGOS_INICIO', N'07:00', 'TEXTO',
         N'API do Sicredi: a partir de que horas o sistema pergunta ao banco o que foi pago.', 1, N'06:00;06:30;07:00;07:30;08:00;08:30;09:00'),
        ('COBR_API_PAGOS_FIM', N'20:00', 'TEXTO',
         N'API do Sicredi: até que horas o sistema pergunta ao banco o que foi pago.', 1, N'17:00;18:00;19:00;20:00;21:00;22:00;23:00'),
        ('COBR_API_PAGOS_DIAS', N'5', 'INTEIRO',
         N'API do Sicredi: quantos dias para trás cada consulta de pagos repete, para pegar o que o banco informou depois. De 1 a 30.', 1, N'')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'COBR'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

-- B7g2: texto novo da instrução, só para quem ainda usa o de fábrica (antes de trocar o VALOR_PADRAO).
UPDATE p
   SET p.VALOR = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.CHAVE = 'COBR_BOLETO_INSTRUCAO' AND p.VALOR = p.VALOR_PADRAO AND p.VALOR <> c.VALOR;

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

-- B7g2: parâmetro aposentado (o número 214 continua reservado na Carga_SIS_Parametro_Numero).
IF EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = 'COBR_API_QRCODE_DIAS')
BEGIN
    DELETE t FROM SIS.Tela_Parametro t INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO WHERE p.CHAVE = 'COBR_API_QRCODE_DIAS';
    DELETE FROM SIS.Parametro WHERE CHAVE = 'COBR_API_QRCODE_DIAS';
END;

DROP TABLE IF EXISTS #CargaParametro;
GO
