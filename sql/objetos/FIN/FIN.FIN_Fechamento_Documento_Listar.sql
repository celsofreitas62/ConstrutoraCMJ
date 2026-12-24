/*******************************************************************************
  Objeto      : [FIN].[FIN_Fechamento_Documento_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Documentos do mês para o pacote da contabilidade (P31): cada
                pagamento e recebimento integrado (COMPLETA ou SO_CONTABIL) do
                mês, com os arquivos anexados ao lançamento (uma linha por
                arquivo; sem arquivo = uma linha com ID_ANEXO vazio, para a
                relação do que falta). CAMINHO_COMPLETO fica só na API.
                Permissão: EXPORTAR em FIN_FECHAMENTO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Fechamento_Documento_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT,
    @Mes        DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Fechamento_Documento_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @De DATE = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1), @Ate DATE = EOMONTH(@Mes);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'EXPORTAR') = 0
            THROW 50001, N'Você não tem permissão para baixar o pacote da contabilidade.', 1;
        IF @Mes IS NULL OR NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa AND e.LIVRO_CONTABIL = 1)
            THROW 50001, N'Escolha o mês e uma empresa que vai para a contabilidade.', 1;

        SET @EtapaAtual = 'Consulta';
        DECLARE @Raiz NVARCHAR(4000) = SIS.fn_SIS_Parametro('ANEXO_PASTA_RAIZ');
        IF RIGHT(@Raiz, 1) <> N'\' SET @Raiz = @Raiz + N'\';

        SELECT b.ID_BAIXA, b.DT_PAGAMENTO, CAST(l.TIPO AS CHAR(1)) AS TIPO, l.ID_LANCAMENTO, l.INTEGRACAO,
               CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)) AS PARCEIRO, CAST(l.DOCUMENTO AS NVARCHAR(60)) AS DOCUMENTO,
               CAST(CONVERT(NVARCHAR(5), p.NUMERO) + N'/' + CONVERT(NVARCHAR(5), p.QTD_PARCELAS) AS NVARCHAR(12)) AS PARCELA,
               CAST(ISNULL(CONVERT(NVARCHAR(12), pc.CODIGO) + N' ' + pc.DESCRICAO, N'') AS NVARCHAR(200)) AS PLANO,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(200)) AS CENTRO, CAST(ISNULL(k.DESCRICAO, N'') AS NVARCHAR(100)) AS CONTA,
               b.VALOR_LIQUIDO AS VALOR, CAST(ISNULL(np.DISPENSA_NF, 0) AS BIT) AS DISPENSA_NF,
               a.ID_ANEXO, CAST(ISNULL(t.NOME, N'') AS NVARCHAR(100)) AS TIPO_ANEXO, CAST(ISNULL(a.NOME_ORIGINAL, N'') AS NVARCHAR(260)) AS NOME_ORIGINAL,
               ISNULL(a.EXTENSAO, '') AS EXTENSAO, ISNULL(a.TAMANHO_BYTES, 0) AS TAMANHO_BYTES, a.HASH_SHA256,
               CAST(CASE WHEN a.ID_ANEXO IS NOT NULL THEN @Raiz + CASE WHEN a.PASTA_RELATIVA = '' THEN N'' ELSE CONVERT(NVARCHAR(50), a.PASTA_RELATIVA) + N'\' END + CONVERT(NVARCHAR(100), a.NOME_ARQUIVO) END AS NVARCHAR(4000)) AS CAMINHO_COMPLETO
        FROM FIN.Baixa b WITH (NOLOCK)
        INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN CAD.Pessoa pe    WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta pc WITH (NOLOCK) ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
        LEFT  JOIN CAD.Plano_Conta np WITH (NOLOCK) ON np.ID_PLANO_CONTA = l.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN BANCO.Conta k    WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN SIS.Anexo a      WITH (NOLOCK) ON a.TABELA_REFERENCIA = N'FIN.Lancamento' AND a.ID_REFERENCIA = l.ID_LANCAMENTO AND a.SITUACAO = 'ATIVO'
        LEFT  JOIN SIS.Anexo_Tipo t WITH (NOLOCK) ON t.ID_ANEXO_TIPO = a.ID_ANEXO_TIPO
        WHERE b.DT_PAGAMENTO BETWEEN @De AND @Ate
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
          AND l.ID_EMPRESA = @IdEmpresa AND l.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL') AND ISNULL(cc.CONTABIL, 1) = 1
        ORDER BY l.TIPO, b.DT_PAGAMENTO, PARCEIRO, b.ID_BAIXA, a.ID_ANEXO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar os documentos do mês. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
