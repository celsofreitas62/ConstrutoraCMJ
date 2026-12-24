/*******************************************************************************
  Objeto      : [FIN].[FIN_Credito_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Créditos de clientes (P09): tela FIN-0018, ficha do lançamento e
                movimentação do parceiro.
                @Situacao: COM_SALDO (padrão), USADO (sem saldo), ESTORNADO ou
                TODOS. @Busca: parte do nome, CPF/CNPJ, nº do crédito ou do
                lançamento de origem.
                @IdLancamento: os que interessam à ficha dele, em RELACAO:
                PROPRIO (é o lançamento do crédito), GERADO (nasceu num
                recebimento dele), USADO (já usado numa parcela dele) e
                DISPONIVEL (com saldo, do mesmo cliente e empresa, se ele tem
                parcela em aberto); nesse modo @Situacao não vale.
                PODE_USAR = 1: tem saldo e o usuário pode BAIXAR em Contas a
                receber. QTD_TOTAL: quantos há sem o limite de linhas.
                Permissão: VER em FIN_CREDITO ou em FIN_RECEBER.
  Changelog:
    v1.0 (24/12/2026) - Criação (P09a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Credito_Listar]
    @IdUsuario     INT,
    @Situacao      VARCHAR(10)   = 'COM_SALDO',
    @IdEmpresa     INT           = NULL,
    @IdPessoa      INT           = NULL,
    @Busca         NVARCHAR(100) = N'',
    @IdLancamento  BIGINT        = NULL,
    @MaxLinhas     INT           = 2000
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Credito_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CREDITO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os créditos de clientes.', 1;

        DECLARE @Pode    BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR');
        DECLARE @Numero  BIGINT;
        DECLARE @Digitos VARCHAR(20);
        DECLARE @Pes     INT, @Emp INT, @Aberta BIT = 0;
        SET @Situacao  = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, 'COM_SALDO'))));
        SET @Busca     = LTRIM(RTRIM(ISNULL(@Busca, N'')));
        SET @MaxLinhas = CASE WHEN ISNULL(@MaxLinhas, 0) BETWEEN 1 AND 5000 THEN @MaxLinhas ELSE 2000 END;
        SET @Numero    = TRY_CONVERT(BIGINT, @Busca);
        SET @Digitos   = LEFT(REPLACE(REPLACE(REPLACE(REPLACE(@Busca, N'.', N''), N'-', N''), N'/', N''), N' ', N''), 20);
        IF @Digitos LIKE '%[^0-9]%' OR LEN(@Digitos) < 3 SET @Digitos = '';
        IF @Situacao NOT IN ('COM_SALDO', 'USADO', 'ESTORNADO', 'TODOS')
            THROW 50001, N'Situação inválida.', 1;

        IF @IdLancamento IS NOT NULL
            SELECT @Pes = l.ID_PESSOA, @Emp = l.ID_EMPRESA,
                   @Aberta = CASE WHEN l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0
                                       AND EXISTS (SELECT 1 FROM FIN.Parcela p WITH (NOLOCK) WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO > 0) THEN 1 ELSE 0 END
            FROM FIN.Lancamento l WITH (NOLOCK) WHERE l.ID_LANCAMENTO = @IdLancamento;

        SET @EtapaAtual = 'Consulta';
        SELECT TOP (@MaxLinhas) c.ID_CREDITO, c.DT_CREDITO, c.VALOR, c.USADO, c.SALDO, c.QTD_USOS, c.SITUACAO, r.RELACAO,
               c.ID_EMPRESA, CAST(ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS NVARCHAR(150)) AS EMPRESA,
               c.ID_PESSOA, CAST(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS NVARCHAR(150)) AS CLIENTE, pe.CPF_CNPJ,
               c.ID_LANCAMENTO, c.ID_LANCAMENTO_ORIGEM, c.PARCELA_ORIGEM, c.QTD_PARCELAS_ORIGEM, CAST(lo.HISTORICO AS NVARCHAR(200)) AS HISTORICO_ORIGEM,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(150)) AS CENTRO, CAST(k.DESCRICAO AS NVARCHAR(150)) AS CONTA, c.FORMA, c.USUARIO_CRIACAO, c.DT_CRIACAO,
               CAST(CASE WHEN c.SALDO > 0 AND @Pode = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_USAR,
               COUNT(*) OVER () AS QTD_TOTAL
        FROM FIN.vw_FIN_Credito c
        INNER JOIN CAD.Empresa e WITH (NOLOCK)      ON e.ID_EMPRESA = c.ID_EMPRESA
        INNER JOIN CAD.Pessoa pe WITH (NOLOCK)      ON pe.ID_PESSOA = c.ID_PESSOA
        INNER JOIN FIN.Lancamento lo WITH (NOLOCK)  ON lo.ID_LANCAMENTO = c.ID_LANCAMENTO_ORIGEM
        INNER JOIN BANCO.Conta k WITH (NOLOCK)      ON k.ID_CONTA = c.ID_CONTA
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = c.ID_CENTRO_CUSTO
        CROSS APPLY (SELECT CAST(CASE WHEN @IdLancamento IS NULL THEN ''
                                      WHEN c.ID_LANCAMENTO = @IdLancamento THEN 'PROPRIO'
                                      WHEN c.ID_LANCAMENTO_ORIGEM = @IdLancamento AND c.SITUACAO = 'ATIVO' THEN 'GERADO'
                                      WHEN EXISTS (SELECT 1 FROM FIN.Credito_Uso u WITH (NOLOCK) INNER JOIN FIN.Parcela pu WITH (NOLOCK) ON pu.ID_PARCELA = u.ID_PARCELA
                                                   WHERE u.ID_CREDITO = c.ID_CREDITO AND u.SITUACAO = 'ATIVO' AND pu.ID_LANCAMENTO = @IdLancamento) THEN 'USADO'
                                      WHEN @Aberta = 1 AND c.SALDO > 0 AND c.ID_PESSOA = @Pes AND c.ID_EMPRESA = @Emp THEN 'DISPONIVEL'
                                      ELSE 'NENHUMA' END AS VARCHAR(10)) AS RELACAO) r
        WHERE r.RELACAO <> 'NENHUMA'
          AND (@IdLancamento IS NOT NULL OR @Situacao = 'TODOS' OR (@Situacao = 'COM_SALDO' AND c.SALDO > 0) OR (@Situacao = 'USADO' AND c.SITUACAO = 'ATIVO' AND c.SALDO = 0) OR (@Situacao = 'ESTORNADO' AND c.SITUACAO = 'ESTORNADO'))
          AND (@IdEmpresa IS NULL OR c.ID_EMPRESA = @IdEmpresa)
          AND (@IdPessoa IS NULL OR c.ID_PESSOA = @IdPessoa)
          AND (@Busca = N'' OR c.ID_CREDITO = @Numero OR c.ID_LANCAMENTO_ORIGEM = @Numero OR CHARINDEX(@Busca, pe.NOME) > 0 OR CHARINDEX(@Busca, ISNULL(pe.NOME_FANTASIA, N'')) > 0
               OR (@Digitos <> '' AND CHARINDEX(@Digitos, pe.CPF_CNPJ) > 0))
        ORDER BY CASE WHEN c.SALDO > 0 THEN 0 ELSE 1 END, CLIENTE, c.DT_CREDITO, c.ID_CREDITO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar os créditos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
