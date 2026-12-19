/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Regra_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Regras de classificação do extrato (aba Regras da tela Bancos ›
                Conciliação, etapa 04i4b), sem as excluídas. @IdConta: só as
                da conta e as gerais (NULL = todas). @Procurar: texto da regra,
                parceiro, centro ou conta do plano. @SoAtivas = 1 esconde as
                desativadas.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (19/12/2026) - R09 (M8b): regra do tipo transferência (centro e
                        conta do plano vazios); colunas novas no fim:
                        ID_CONTA_TRANSFERENCIA, CONTA_TRANSFERENCIA.
  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Regra_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Regra_Listar]
    @IdUsuario  INT,
    @IdConta    INT            = NULL,
    @Procurar   NVARCHAR(100)  = NULL,
    @SoAtivas   BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Regra_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');

        SET @EtapaAtual = 'Consulta';
        SELECT r.ID_REGRA, r.ID_CONTA, ISNULL(c.DESCRICAO, N'Todas as contas') AS CONTA_DESCRICAO,
               r.SINAL, CASE r.SINAL WHEN 'D' THEN N'Débito (saída)' ELSE N'Crédito (entrada)' END AS SINAL_DESCRICAO,
               r.CONDICAO, r.TEXTO, r.ID_PESSOA, ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'') AS PESSOA,
               r.ID_CENTRO_CUSTO, ISNULL(cc.CODIGO + N' - ' + cc.DESCRICAO, N'') AS CENTRO,
               r.ID_PLANO_CONTA, ISNULL(ISNULL(v.CODIGO + N' - ', N'') + pc.DESCRICAO, N'') AS PLANO,
               r.HISTORICO, r.FORMA, r.LANCAR_AUTOMATICO, r.ORIGEM, r.QTD_USOS, r.DT_ULTIMO_USO, r.ATIVO,
               r.DT_CRIACAO, r.USUARIO_CRIACAO, r.DT_ALTERACAO, ISNULL(r.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO,
               r.ID_CONTA_TRANSFERENCIA, ISNULL(ct.DESCRICAO, N'') AS CONTA_TRANSFERENCIA
        FROM BANCO.Regra_Classificacao r WITH (NOLOCK)
        LEFT  JOIN BANCO.Conta ct         WITH (NOLOCK) ON ct.ID_CONTA = r.ID_CONTA_TRANSFERENCIA
        LEFT  JOIN BANCO.Conta c          WITH (NOLOCK) ON c.ID_CONTA = r.ID_CONTA
        LEFT  JOIN CAD.Pessoa pe          WITH (NOLOCK) ON pe.ID_PESSOA = r.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc    WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = r.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Plano_Conta pc     WITH (NOLOCK) ON pc.ID_PLANO_CONTA = r.ID_PLANO_CONTA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v WITH (NOLOCK) ON v.ID_PLANO_CONTA = r.ID_PLANO_CONTA
        WHERE r.DT_EXCLUSAO IS NULL
          AND (@IdConta IS NULL OR r.ID_CONTA IS NULL OR r.ID_CONTA = @IdConta)
          AND (@SoAtivas = 0 OR r.ATIVO = 1)
          AND (@Procurar IS NULL OR r.TEXTO LIKE N'%' + @Procurar + N'%' OR pe.NOME LIKE N'%' + @Procurar + N'%'
               OR pe.NOME_FANTASIA LIKE N'%' + @Procurar + N'%' OR cc.DESCRICAO LIKE N'%' + @Procurar + N'%'
               OR pc.DESCRICAO LIKE N'%' + @Procurar + N'%' OR r.HISTORICO LIKE N'%' + @Procurar + N'%'
               OR ct.DESCRICAO LIKE N'%' + @Procurar + N'%')
        ORDER BY r.SINAL, r.TEXTO, r.ID_REGRA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar as regras. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
