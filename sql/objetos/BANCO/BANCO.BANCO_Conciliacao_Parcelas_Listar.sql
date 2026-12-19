/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Parcelas_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Contas em aberto para baixar pela linha do extrato (R06 da
                Renata, M7; tela Bancos › Conciliação): as de
                fn_BANCO_Linha_Parcelas, com o vencimento até
                BANCO_CONCILIA_BAIXA_DIAS dias da data da linha. Só valor
                igual ao da linha quando BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL
                = S; senão, também as de valor diferente (para juntar várias
                ou baixar com juros/desconto pela ficha).
                Permissão: VER em BANCO_CONCILIACAO; só os tipos (pagar ou
                receber) que o usuário pode ver.
                Devolve: ID_PARCELA, ID_LANCAMENTO, TIPO, EMPRESA, PARCEIRO,
                PARCELA (n/q), DT_VENCIMENTO, SALDO, DOCUMENTO, HISTORICO,
                DIAS, VALOR_IGUAL, MESMA_EMPRESA, na ordem sugerida (no
                máximo 100).
  Changelog:
    v1.0 (19/12/2026) - Criação (R06, M7).
  Homologação (LOCAL): ver sql/testes/BANCO/R06_Homologacao_Baixar_Pela_Linha.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Parcelas_Listar]
    @IdUsuario       INT,
    @IdExtratoLinha  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Parcelas_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Dias       INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_BAIXA_DIAS'), 10);
    DECLARE @SoIgual    BIT = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL'), N'N')) = N'S' THEN 1 ELSE 0 END;
    DECLARE @VerP BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
    DECLARE @VerR BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @IdExtratoLinha)
            THROW 50001, N'Linha do extrato não encontrada.', 1;
        IF @Dias < 0 SET @Dias = 0;

        SET @EtapaAtual = 'Lista';
        SELECT TOP 100 f.ID_PARCELA, f.ID_LANCAMENTO, f.TIPO,
               CAST(e.RAZAO_SOCIAL AS NVARCHAR(150)) AS EMPRESA,
               CAST(ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'') AS NVARCHAR(150)) AS PARCEIRO,
               CAST(CONVERT(NVARCHAR(5), f.NUMERO) + N'/' + CONVERT(NVARCHAR(5), f.QTD_PARCELAS) AS NVARCHAR(12)) AS PARCELA,
               CONVERT(VARCHAR(10), f.DT_VENCIMENTO, 23) AS DT_VENCIMENTO, f.SALDO, f.DOCUMENTO, f.HISTORICO,
               f.DIAS, f.VALOR_IGUAL, f.MESMA_EMPRESA
        FROM BANCO.fn_BANCO_Linha_Parcelas(@IdExtratoLinha, @Dias) f
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = f.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = f.ID_PESSOA
        WHERE (@SoIgual = 0 OR f.VALOR_IGUAL = 1)
          AND ((f.TIPO = 'P' AND @VerP = 1) OR (f.TIPO = 'R' AND @VerR = 1))
        ORDER BY f.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
