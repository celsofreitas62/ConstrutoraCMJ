/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Trava_Conferir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Trava própria de IMOB.Unidade e IMOB.Vaga para a lixeira e o desfazer
                (SIS.Tabela_Config.PROC_VALIDAR). @Mensagem vazia = pode.
                Unidade: LIXEIRA só disponível ou fora de venda; DESFAZER recusa na vendida ou
                permutada (acerta-se pela ficha, com motivo). Vaga: LIXEIRA só a livre.
                Uso interno (DENY para a API).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Trava_Conferir]
    @Tabela      NVARCHAR(256),
    @IdRegistro  BIGINT,
    @Operacao    VARCHAR(20),
    @Mensagem    NVARCHAR(400) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Situacao VARCHAR(12);
    SET @Mensagem = N'';

    IF @Tabela = N'IMOB.Vaga'
    BEGIN
        IF @Operacao = 'LIXEIRA' AND EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_VAGA = @IdRegistro AND v.ID_UNIDADE IS NOT NULL)
            SET @Mensagem = N'A vaga é de uma unidade: deixe-a livre antes.';
        RETURN;
    END;

    SELECT @Situacao = u.SITUACAO FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdRegistro;
    IF @Operacao = 'LIXEIRA' AND @Situacao NOT IN ('DISPONIVEL', 'FORA_VENDA')
        SET @Mensagem = N'Só dá para excluir unidade disponível ou fora de venda.';
    IF @Operacao = 'DESFAZER' AND @Situacao IN ('VENDIDA', 'PERMUTADA')
        SET @Mensagem = N'A unidade está vendida ou permutada: acerte pela ficha, com o motivo.';
END;
GO
