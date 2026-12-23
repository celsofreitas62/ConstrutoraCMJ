/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Motivo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Motivos do retorno em português (manual do Sicredi v2.9, item 7.2). O arquivo traz até
                cinco códigos de duas posições; o significado depende do GRUPO do movimento
                (fn_COBR_Retorno_Movimentos). Código que não está no manual sai com o número. "00"
                só quer dizer algo no pagamento, e na primeira posição (B4a).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Motivo]
(
    @Grupo    CHAR(1),
    @Motivos  VARCHAR(10)
)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(ISNULL(STRING_AGG(ISNULL(m.NOME, N'motivo ' + c.CODIGO + N' do banco'), N'; ') WITHIN GROUP (ORDER BY p.P), N'') AS NVARCHAR(300)) AS TEXTO
    FROM (VALUES (1), (3), (5), (7), (9)) p (P)
    CROSS APPLY (SELECT SUBSTRING(CAST(ISNULL(@Motivos, '') AS CHAR(10)), p.P, 2) AS CODIGO) c
    LEFT JOIN
    (
        VALUES
            ('A', '01', N'Código do banco inválido'),
            ('A', '02', N'Código do registro inválido'),
            ('A', '03', N'Segmento inválido'),
            ('A', '04', N'Movimento não permitido para a carteira'),
            ('A', '05', N'Movimento inválido'),
            ('A', '06', N'CPF ou CNPJ da empresa inválido'),
            ('A', '07', N'Cooperativa ou conta inválida'),
            ('A', '08', N'Nosso número inválido'),
            ('A', '09', N'Nosso número repetido'),
            ('A', '10', N'Carteira inválida'),
            ('A', '11', N'Forma de cadastro inválida'),
            ('A', '12', N'Tipo de documento inválido'),
            ('A', '13', N'Tipo de emissão inválido'),
            ('A', '14', N'Tipo de entrega inválido'),
            ('A', '15', N'Características da cobrança incompatíveis'),
            ('A', '16', N'Vencimento inválido'),
            ('A', '17', N'Vencimento anterior à emissão'),
            ('A', '18', N'Vencimento fora do prazo aceito'),
            ('A', '20', N'Valor inválido'),
            ('A', '21', N'Espécie do documento inválida'),
            ('A', '22', N'Espécie não aceita na carteira'),
            ('A', '23', N'Aceite inválido'),
            ('A', '24', N'Data de emissão inválida'),
            ('A', '25', N'Emissão posterior à entrada no banco'),
            ('A', '26', N'Tipo de juros inválido'),
            ('A', '27', N'Taxa de juros inválida'),
            ('A', '28', N'Tipo de desconto inválido'),
            ('A', '29', N'Desconto maior ou igual ao valor'),
            ('A', '30', N'Desconto não confere'),
            ('A', '31', N'Já existe desconto'),
            ('A', '33', N'Abatimento inválido'),
            ('A', '34', N'Abatimento maior ou igual ao valor'),
            ('A', '35', N'Valor a conceder não confere'),
            ('A', '36', N'Já existe abatimento'),
            ('A', '37', N'Código de protesto inválido'),
            ('A', '38', N'Prazo de protesto inválido'),
            ('A', '39', N'Protesto não permitido'),
            ('A', '40', N'Boleto já com ordem de protesto'),
            ('A', '41', N'Boleto sem pedido de protesto'),
            ('A', '44', N'Moeda inválida'),
            ('A', '45', N'Falta o nome do cliente'),
            ('A', '46', N'CPF ou CNPJ do cliente inválido'),
            ('A', '47', N'Falta o endereço do cliente'),
            ('A', '48', N'CEP inválido'),
            ('A', '53', N'CPF ou CNPJ do beneficiário final inválido'),
            ('A', '54', N'Falta o beneficiário final'),
            ('A', '55', N'Falta o nosso número no banco correspondente'),
            ('A', '56', N'Falta o banco correspondente'),
            ('A', '57', N'Tipo de multa inválido'),
            ('A', '58', N'Data da multa inválida'),
            ('A', '59', N'Multa inválida'),
            ('A', '60', N'Boleto não cadastrado no banco'),
            ('A', '61', N'Pago pelo PIX'),
            ('A', '62', N'Tipo de impressão inválido'),
            ('A', '63', N'Boleto já cadastrado no banco'),
            ('A', '64', N'Número da linha inválido'),
            ('A', '79', N'Data dos juros inválida'),
            ('A', '80', N'Data do desconto inválida'),
            ('A', '84', N'Autorização inexistente'),
            ('A', '85', N'Boleto com pagamento vinculado'),
            ('A', '86', N'Seu número inválido'),
            ('A', '87', N'Código de protesto inválido'),
            ('A', 'A4', N'Cliente usa DDA'),
            ('A', 'CZ', N'Instrução inválida'),
            ('A', 'L6', N'Instrução inválida para pessoa física'),
            ('B', '01', N'Extrato de posição'),
            ('B', '02', N'Manutenção de boleto vencido'),
            ('B', '03', N'Sustação de protesto'),
            ('B', '04', N'Protesto'),
            ('B', '05', N'Outras instruções'),
            ('B', '06', N'Outras ocorrências'),
            ('B', '08', N'Custas de protesto'),
            ('B', '09', N'Custas de sustação'),
            ('B', '10', N'Custas do distribuidor'),
            ('B', '11', N'Custas de edital'),
            ('B', '12', N'Devolução de boleto vencido'),
            ('B', '13', N'Registro, cobrado na baixa ou no pagamento'),
            ('B', '17', N'Mudança de vencimento'),
            ('B', '18', N'Abatimento ou desconto'),
            ('B', '19', N'Arquivo mensal'),
            ('B', '20', N'Boleto emitido pelo banco'),
            ('B', 'S4', N'Negativação'),
            ('B', 'S5', N'Retirada da negativação'),
            ('C', '00', N'Na rede do banco'),
            ('C', '01', N'Por saldo'),
            ('C', '02', N'Por conta'),
            ('C', '03', N'No banco, em dinheiro'),
            ('C', '04', N'Compensação eletrônica'),
            ('C', '05', N'Compensação convencional'),
            ('C', '06', N'Por meio eletrônico'),
            ('C', '07', N'Depois de feriado local'),
            ('C', '08', N'Em cartório'),
            ('C', '09', N'Pedido pelo banco'),
            ('C', '10', N'Pedido da empresa, por arquivo'),
            ('C', '11', N'Pedido da empresa, pelo site'),
            ('C', '12', N'Fim do prazo definido pela empresa'),
            ('C', '13', N'Fim do prazo do banco'),
            ('C', '14', N'Protestado'),
            ('C', '15', N'Boleto excluído'),
            ('C', '30', N'No banco, em cheque'),
            ('C', '31', N'Em correspondente'),
            ('C', '61', N'PIX'),
            ('D', '01', N'Mudança de carteira'),
            ('E', 'N1', N'Fim do prazo'),
            ('E', 'N2', N'Ordem judicial'),
            ('E', 'N3', N'Pedido da empresa'),
            ('E', 'N4', N'Carta devolvida pelo correio'),
            ('E', 'N5', N'Diversos'),
            ('F', 'S1', N'Recusado pela empresa de negativação')
    ) m (GRUPO, CODIGO, NOME) ON m.GRUPO = @Grupo AND m.CODIGO = c.CODIGO
    WHERE @Grupo <> '' AND c.CODIGO <> '' AND (c.CODIGO <> '00' OR (@Grupo = 'C' AND p.P = 1))
);
GO
