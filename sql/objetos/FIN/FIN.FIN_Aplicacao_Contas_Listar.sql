/*******************************************************************************
  Objeto      : [FIN].[FIN_Aplicacao_Contas_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Contas de aplicação (BANCO.Conta TIPO APLICACAO, ativas) para a
                tela Financeiro › Aplicações financeiras (R10 da Renata, M9),
                com o que a janela de resgate já sugere: a conta corrente do
                mesmo banco, agência e número (senão a padrão da empresa), o
                centro de custo das aplicações (o que tem esta conta como
                padrão; senão um administrativo da empresa com "APLIC" na
                descrição) e o parceiro padrão da conta (senão o da corrente).
                Permissão: VER em FIN_APLICACOES.
                Devolve: ID_CONTA, DESCRICAO, ID_EMPRESA, EMPRESA,
                ID_CONTA_CORRENTE, CONTA_CORRENTE, ID_CENTRO_CUSTO, CENTRO,
                ID_PESSOA, PESSOA, SALDO (do sistema, hoje: o principal).
  Changelog:
    v1.0 (19/12/2026) - Criação (R10, M9a).
  Homologação (LOCAL): ver sql/testes/FIN/R10_Homologacao_Aplicacoes.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Aplicacao_Contas_Listar]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Aplicacao_Contas_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Hoje       DATE = CONVERT(DATE, SYSDATETIME());

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_APLICACOES', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as aplicações financeiras.', 1;

        SET @EtapaAtual = 'Lista';
        SELECT a.ID_CONTA, a.DESCRICAO, a.ID_EMPRESA, CAST(e.RAZAO_SOCIAL AS NVARCHAR(150)) AS EMPRESA,
               cc.ID_CONTA AS ID_CONTA_CORRENTE, ISNULL(cc.DESCRICAO, N'') AS CONTA_CORRENTE,
               ce.ID_CENTRO_CUSTO, ISNULL(ce.DESCRICAO, N'') AS CENTRO,
               pe.ID_PESSOA, CAST(ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'') AS NVARCHAR(150)) AS PESSOA,
               s.SALDO
        FROM BANCO.Conta a WITH (NOLOCK)
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = a.ID_EMPRESA
        OUTER APPLY (SELECT TOP 1 c.ID_CONTA, c.DESCRICAO, c.ID_PESSOA_PADRAO
                     FROM BANCO.Conta c WITH (NOLOCK)
                     WHERE c.TIPO = 'CORRENTE' AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND c.ID_EMPRESA = a.ID_EMPRESA
                     ORDER BY CASE WHEN c.ID_BANCO = a.ID_BANCO AND c.AGENCIA = a.AGENCIA AND c.NUMERO = a.NUMERO THEN 0
                                   WHEN c.ID_CONTA = e.ID_CONTA_BANCARIA_PADRAO THEN 1 ELSE 2 END, c.ID_CONTA) cc
        OUTER APPLY (SELECT TOP 1 x.ID_CENTRO_CUSTO, x.DESCRICAO
                     FROM CAD.Centro_Custo x WITH (NOLOCK)
                     WHERE x.ATIVO = 1 AND x.ID_EMPRESA = a.ID_EMPRESA
                       AND (x.ID_CONTA_BANCARIA_PADRAO = a.ID_CONTA OR (x.TIPO = 'ADMINISTRATIVO' AND x.DESCRICAO LIKE N'%APLIC%'))
                     ORDER BY CASE WHEN x.ID_CONTA_BANCARIA_PADRAO = a.ID_CONTA THEN 0 ELSE 1 END, x.ID_CENTRO_CUSTO) ce
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = ISNULL(a.ID_PESSOA_PADRAO, cc.ID_PESSOA_PADRAO)
        OUTER APPLY (SELECT TOP 1 f.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(a.ID_CONTA, @Hoje) f) s
        WHERE a.TIPO = 'APLICACAO' AND a.ATIVO = 1 AND a.DT_EXCLUSAO IS NULL
        ORDER BY e.RAZAO_SOCIAL, a.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
