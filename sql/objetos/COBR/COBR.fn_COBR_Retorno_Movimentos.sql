/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Movimentos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Movimentos do retorno CNAB 240 (manual do Sicredi v2.9, item 7.1), com o nome que aparece
                na tela e a ACAO de partida (B4a). Quem decide a ação final é a
                fn_COBR_Retorno_Titulos. GRUPO = tabela de motivos do item 7.2.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Movimentos] ()
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(v.CODIGO AS CHAR(2)) AS CODIGO, CAST(v.NOME AS NVARCHAR(80)) AS NOME, CAST(v.ACAO AS VARCHAR(15)) AS ACAO, CAST(v.GRUPO AS CHAR(1)) AS GRUPO
    FROM (VALUES
        ('02', N'Registrado no banco',                       'REGISTRAR',     'A'),
        ('03', N'Registro recusado',                         'RECUSAR',       'A'),
        ('06', N'Pago',                                      'PAGAR',         'C'),
        ('07', N'Desconto aceito',                           'INFORMAR',      ''),
        ('08', N'Cancelamento do desconto aceito',           'INFORMAR',      ''),
        ('09', N'Baixado sem pagamento',                     'BAIXAR',        'C'),
        ('12', N'Abatimento aceito',                         'INFORMAR',      ''),
        ('13', N'Cancelamento do abatimento aceito',         'INFORMAR',      ''),
        ('14', N'Mudança de vencimento aceita',              'INFORMAR',      ''),
        ('17', N'Pago depois de baixado ou sem registro',    'PAGAR',         'C'),
        ('19', N'Pedido de protesto aceito',                 'INFORMAR',      ''),
        ('20', N'Cancelamento do protesto aceito',           'INFORMAR',      ''),
        ('23', N'Enviado ao cartório',                       'INFORMAR',      ''),
        ('24', N'Retirado do cartório',                      'INFORMAR',      ''),
        ('26', N'Pedido recusado',                           'RECUSA_PEDIDO', 'A'),
        ('27', N'Alteração de dados aceita',                 'INFORMAR',      'D'),
        ('28', N'Tarifa cobrada',                            'INFORMAR',      'B'),
        ('30', N'Alteração de dados recusada',               'RECUSA_PEDIDO', 'A'),
        ('36', N'Pedido de baixa recusado',                  'RECUSA_PEDIDO', 'A'),
        ('51', N'Reconhecido pelo cliente no DDA',           'INFORMAR',      ''),
        ('52', N'Não reconhecido pelo cliente no DDA',       'INFORMAR',      ''),
        ('61', N'Pago pelo PIX',                             'PAGAR',         ''),
        ('78', N'Pedido de negativação recebido',            'INFORMAR',      ''),
        ('79', N'Pedido para tirar a negativação recebido',  'INFORMAR',      ''),
        ('80', N'Negativação feita',                         'INFORMAR',      ''),
        ('81', N'Negativação recusada',                      'INFORMAR',      'F'),
        ('82', N'Negativação retirada',                      'INFORMAR',      ''),
        ('83', N'Retirada da negativação recusada',          'INFORMAR',      'F'),
        ('84', N'Negativação retirada por outro motivo',     'INFORMAR',      'E'),
        ('85', N'Informação do banco',                       'INFORMAR',      'E'),
        ('91', N'Cliente avisou que vai pagar',              'INFORMAR',      ''),
        ('P1', N'QR Code PIX criado',                        'QRCODE',        ''),
        ('P2', N'Registrado sem o QR Code PIX',              'INFORMAR',      ''),
        ('P3', N'Chave PIX recusada pelo banco',             'INFORMAR',      ''),
        ('P6', N'Código PIX repetido ou inválido',           'INFORMAR',      '')
    ) v (CODIGO, NOME, ACAO, GRUPO)
);
GO
