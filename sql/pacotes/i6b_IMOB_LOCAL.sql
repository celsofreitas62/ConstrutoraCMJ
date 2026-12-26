/*******************************************************************************
  Pacote      : I6b - planilha de unidades pela tela Unidades: baixar a obra como esta no sistema (IMOB_Unidade_Planilha_Listar); banco continua 3.6
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 26/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote i6a ja rodado (banco 3.6).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/IMOB/I6b_Homologacao_Planilha.sql, I2, I6a e as telas (com o rodar.cmd reaberto).
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Planilha_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Planilha_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Unidades de uma obra com todos os campos da planilha (tela Unidades, botão Baixar
                planilha), na ordem do prédio. Só as em uso: a carga recusa desativada e lixeira.
                Obra ainda sem unidade devolve uma linha com o nome dela e ID_UNIDADE NULL
                (planilha em branco). As vagas vêm da IMOB_Vaga_Listar.
                Permissão: VER e EXPORTAR em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I6b).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Planilha_Listar @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Planilha_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Planilha_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0 OR SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'EXPORTAR') = 0
            THROW 50001, N'Você não tem permissão para baixar a planilha de unidades.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1)
            THROW 50001, N'Escolha um empreendimento ativo.', 1;

        SELECT e.NOME AS EMPREENDIMENTO, u.ID_UNIDADE, u.ID_BLOCO, u.BLOCO, u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, u.PAVIMENTO, u.SITUACAO_NOME,
               u.DORMITORIOS, u.SUITES, u.BANHEIROS, u.FRACAO_IDEAL, u.AREA_PRIVATIVA, u.AREA_PRIVATIVA_PADRAO, u.AREA_PRIVATIVA_DIFERENTE,
               u.AREA_VARANDA, u.AREA_GARAGEM, u.AREA_COMUM, u.AREA_TOTAL, u.AREA_DESCOBERTA, u.FRACAO_TERRENO,
               u.MATRICULA, u.COMODOS, u.CONFRONTACOES, u.OBSERVACAO, u.CODIGO_ACCESS
        FROM IMOB.Empreendimento e WITH (NOLOCK)
        LEFT JOIN IMOB.vw_IMOB_Unidade u WITH (NOLOCK) ON u.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND u.ATIVO = 1 AND u.NA_LIXEIRA = 0
        WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento
        ORDER BY u.BLOCO_ORDEM, u.BLOCO, u.PAVIMENTO, u.TIPO, TRY_CONVERT(INT, u.NUMERO), u.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível montar a planilha de unidades. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.rl_sistemacmj_api.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : papel [rl_sistemacmj_api]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Papel do banco usado pelo login da API e do serviço do
                sistema (CLAUDE.md seção 2): só EXECUTA procedures e
                functions dos schemas do sistema; não lê nem grava tabela
                direto (as procedures fazem isso por encadeamento de dono).
                Proteções a mais:
                  - DENY de INSERT/UPDATE/DELETE em SIS.Auditoria (além da
                    trigger de proteção);
                  - DENY de EXECUTE no gerador de triggers (só instalação);
                  - DENY de EXECUTE no registro de atualização (só o atualizar.cmd);
                  - DENY de EXECUTE nas procedures internas da lixeira e do
                    desfazer (só chamadas por dentro, pelas procedures das
                    telas, com EXECUTE AS OWNER).
                O login e o usuário do banco (ex.: sistemacmj_api) são
                criados na instalação do servidor (instalador / MASTER), que
                também coloca o usuário neste papel: a senha nunca fica em
                arquivo do projeto.
                Idempotente: pode rodar de novo.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (22/11/2026) - DENY em SIS_Atualizacao_Registrar (etapa 03h).
    v1.2 (22/11/2026) - Etapa 04b (P20): DENY nas procedures internas da
                        lixeira e do desfazer.
    v1.3 (25/11/2026) - Etapa 04f: DENY na trava própria do lançamento
                        (FIN_Lancamento_Trava_Conferir).
    v1.4 (30/11/2026) - Etapa 04i2a: DENY no motor da conciliação automática
                        (BANCO_Conciliacao_Auto_Aplicar).
    v1.5 (25/12/2026) - I2: DENY na trava própria das unidades e vagas.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF DATABASE_PRINCIPAL_ID(N'rl_sistemacmj_api') IS NULL
    CREATE ROLE [rl_sistemacmj_api] AUTHORIZATION [dbo];
GO

DECLARE @Sql NVARCHAR(MAX) = N'';

SELECT @Sql = @Sql + N'GRANT EXECUTE ON SCHEMA::' + QUOTENAME(s.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.schemas s
WHERE s.name IN (N'SIS', N'CAD', N'BANCO', N'IMOB', N'VENDA', N'FIN', N'COBR', N'OBRA', N'GER', N'COMP');

EXEC sys.sp_executesql @Sql;
GO

DENY INSERT, UPDATE, DELETE ON [SIS].[Auditoria] TO [rl_sistemacmj_api];
DENY EXECUTE ON [SIS].[SIS_Auditoria_Trigger_Gerar] TO [rl_sistemacmj_api];
IF OBJECT_ID(N'[SIS].[SIS_Atualizacao_Registrar]', N'P') IS NOT NULL
    DENY EXECUTE ON [SIS].[SIS_Atualizacao_Registrar] TO [rl_sistemacmj_api];
GO

DECLARE @Internas NVARCHAR(MAX) = N'';
SELECT @Internas = @Internas + N'DENY EXECUTE ON ' + QUOTENAME(OBJECT_SCHEMA_NAME(o.object_id)) + N'.' + QUOTENAME(o.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.objects o
WHERE o.type = 'P'
  AND o.object_id IN (OBJECT_ID(N'[SIS].[SIS_Lixeira_Marcar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Apagar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Referencias]'),
                      OBJECT_ID(N'[SIS].[SIS_Tabela_Trava_Conferir]'), OBJECT_ID(N'[SIS].[SIS_Historico_Desfazer_Montar]'),
                      OBJECT_ID(N'[FIN].[FIN_Lancamento_Trava_Conferir]'), OBJECT_ID(N'[BANCO].[BANCO_Conciliacao_Auto_Aplicar]'),
                      OBJECT_ID(N'[IMOB].[IMOB_Unidade_Trava_Conferir]'));
EXEC sys.sp_executesql @Internas;
GO

PRINT N'Pacote i6b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
