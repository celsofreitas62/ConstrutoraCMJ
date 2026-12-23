/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Pix_Copia_Cola]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Monta o código PIX (copia e cola e QR Code) a partir do endereço que vem no retorno
                CNAB 240, segmento Y04 (B4b). Capítulo 12 do manual do Sicredi v2.9: campos fixos,
                recebedor "PIX" e cidade "Cidade" (quem vale é o que o aplicativo do cliente lê no
                endereço) e CRC-16 (CCITT, início FFFF) no fim.
                Endereço vazio ou fora do padrão devolve '': o boleto sai sem o QR Code, nunca com
                um código errado. O PDF confere o CRC de novo (BoletoPdf.PixInteiro).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Pix_Copia_Cola]
(
    @Url  VARCHAR(200)
)
RETURNS VARCHAR(500)
AS
BEGIN
    DECLARE @U VARCHAR(200) = LOWER(LTRIM(RTRIM(ISNULL(@Url, ''))));   -- o manual pede sempre minúsculas
    DECLARE @T VARCHAR(500), @Crc INT = 65535, @I INT = 1, @J INT;

    IF LEFT(@U, 8) = 'https://' SET @U = SUBSTRING(@U, 9, 200);
    IF LEN(@U) > 77 OR @U NOT LIKE '_%._%/_%' OR @U COLLATE Latin1_General_BIN2 LIKE '%[^a-z0-9./_-]%' RETURN '';

    SET @T = '000201' + '010212'
           + '26' + RIGHT('0' + CONVERT(VARCHAR(3), LEN(@U) + 22), 2) + '0014br.gov.bcb.pix' + '25' + RIGHT('0' + CONVERT(VARCHAR(3), LEN(@U)), 2) + @U
           + '52040000' + '5303986' + '5802BR' + '5903PIX' + '6006Cidade' + '62070503***' + '6304';

    WHILE @I <= LEN(@T)
    BEGIN
        SET @Crc = @Crc ^ (ASCII(SUBSTRING(@T, @I, 1)) * 256);
        SET @J = 0;
        WHILE @J < 8
        BEGIN
            SET @Crc = CASE WHEN @Crc & 32768 <> 0 THEN ((@Crc * 2) ^ 4129) & 65535 ELSE (@Crc * 2) & 65535 END;
            SET @J += 1;
        END;
        SET @I += 1;
    END;
    RETURN @T + CONVERT(CHAR(4), CONVERT(BINARY(2), @Crc), 2);
END;
GO
