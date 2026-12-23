/*******************************************************************************
  Pacote      : B5d - tela Boletos: janela Remessa (COBR_Remessa_Convenio_Listar, COBR_Remessa_Listar v1.1); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b5c2 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B5d_Homologacao_Remessa_Tela.sql, B3a, B3b, B3c, B5c2, 04b e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Remessa_Convenio_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Convenio_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Convênios da janela Remessa (tela Boletos, B5d): um por linha, com quantos
                boletos novos e pedidos de baixa podem ir ao banco agora e quantos ficam de
                fora. A regra é a da fn_COBR_Remessa_Boletos, a mesma da prévia e da geração.
                Aparecem os ligados que usam arquivo (CNAB 240) e, com a RECUSA preenchida, os
                que não podem gerar mas têm boleto esperando.
                Permissão: ENVIAR em COBR_BOLETO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5d).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Convenio_Listar]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Remessa_Convenio_Listar]';
    DECLARE @Hoje     DATE          = SYSDATETIME();

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
        THROW 50001, N'Você não tem permissão para enviar boletos ao banco.', 1;

    BEGIN TRY
        SELECT v.ID_CONVENIO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, c.DESCRICAO AS CONTA, h.HOMOLOGACAO,
               q.QTD_ENTRADAS, q.QTD_BAIXAS, q.QTD_FORA, q.VALOR_ENTRADAS, k.RECUSA
        FROM COBR.Convenio v WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        CROSS APPLY (SELECT CAST(CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END AS BIT) AS HOMOLOGACAO) h
        CROSS APPLY (SELECT ISNULL(SUM(CASE WHEN f.CODIGO = '' AND f.MOVIMENTO = '01' THEN 1 ELSE 0 END), 0) AS QTD_ENTRADAS,
                            ISNULL(SUM(CASE WHEN f.CODIGO = '' AND f.MOVIMENTO = '02' THEN 1 ELSE 0 END), 0) AS QTD_BAIXAS,
                            ISNULL(SUM(CASE WHEN f.CODIGO <> '' THEN 1 ELSE 0 END), 0) AS QTD_FORA,
                            CAST(ISNULL(SUM(CASE WHEN f.CODIGO = '' AND f.MOVIMENTO = '01' THEN b.VALOR ELSE 0 END), 0) AS DECIMAL(18,2)) AS VALOR_ENTRADAS
                     FROM COBR.fn_COBR_Remessa_Boletos(v.ID_CONVENIO, h.HOMOLOGACAO, @Hoje) f
                     INNER JOIN COBR.Boleto b WITH (NOLOCK) ON b.ID_BOLETO = f.ID_BOLETO) q
        CROSS APPLY (SELECT COBR.fn_COBR_Remessa_Recusa(@IdUsuario, v.ID_CONVENIO) AS RECUSA) k
        WHERE (v.SITUACAO <> 'DESLIGADO' AND v.CANAL = 'CNAB240')
           OR q.QTD_ENTRADAS + q.QTD_BAIXAS + q.QTD_FORA > 0
        ORDER BY CASE WHEN k.RECUSA = N'' AND q.QTD_ENTRADAS + q.QTD_BAIXAS > 0 THEN 0 ELSE 1 END, EMPRESA, c.DESCRICAO, v.ID_CONVENIO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os convênios da remessa. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Remessa_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Remessas geradas (B3c), da mais nova para a mais antiga, com o que dá para fazer em cada
                uma e o lembrete da que falta enviar (fn_COBR_Remessa_Regras).
                @SoPendentes = 1: só as geradas e não enviadas, a mais antiga primeiro (é o
                lembrete da tela). @IdConvenio NULL = todos.
                Página do tamanho do parâmetro FIN_LISTA_POR_PAGINA; QTD_TOTAL em cada linha.
                Permissão: VER em COBR_BOLETO. PODE_* só com ENVIAR.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
    v1.1 (23/12/2026) - B5d: EMPRESA com o nome fantasia, como no resto da tela Boletos.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Listar]
    @IdUsuario    INT,
    @IdConvenio   INT = NULL,
    @SoPendentes  BIT = 0,
    @Pagina       INT = 1,
    @Agora        DATETIME2(0) = NULL   -- só para teste
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Listar]';
    DECLARE @PorPagina  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 50);
    DECLARE @Envia      BIT = 0;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Agora = ISNULL(@Agora, SYSDATETIME());
        SET @SoPendentes = ISNULL(@SoPendentes, 0);
        SET @Pagina = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE ISNULL(@Pagina, 1) END;
        SET @PorPagina = CASE WHEN @PorPagina < 1 THEN 50 ELSE @PorPagina END;
        SET @Envia = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR');

        SELECT r.ID_REMESSA, r.ID_CONVENIO, e.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, r.HOMOLOGACAO, r.NUMERO, r.ARQUIVO, r.SITUACAO, r.MOTIVO_SITUACAO,
               r.QTD_ENTRADAS, r.QTD_BAIXAS, r.VALOR_ENTRADAS, r.DT_CRIACAO, r.USUARIO_CRIACAO, r.DT_ENVIO, ISNULL(r.USUARIO_ENVIO, N'') AS USUARIO_ENVIO,
               g.QTD_DOWNLOADS, g.DT_ULTIMO_DOWNLOAD, g.LEMBRETE, g.ATRASADA,
               CAST(CASE WHEN @Envia = 1 AND r.SITUACAO <> 'DESFEITA' THEN 1 ELSE 0 END AS BIT) AS PODE_BAIXAR_ARQUIVO,
               CAST(CASE WHEN @Envia = 1 AND g.MOTIVO_MARCAR = N''   THEN 1 ELSE 0 END AS BIT) AS PODE_MARCAR,   g.MOTIVO_MARCAR,
               CAST(CASE WHEN @Envia = 1 AND g.MOTIVO_DESFAZER = N'' THEN 1 ELSE 0 END AS BIT) AS PODE_DESFAZER, g.MOTIVO_DESFAZER,
               p.QTD_TOTAL
        FROM (SELECT x.ID_REMESSA, COUNT(*) OVER () AS QTD_TOTAL
              FROM COBR.Remessa x
              WHERE (@IdConvenio IS NULL OR x.ID_CONVENIO = @IdConvenio) AND (@SoPendentes = 0 OR x.SITUACAO = 'GERADA')
              ORDER BY CASE WHEN @SoPendentes = 1 THEN x.ID_REMESSA END, x.ID_REMESSA DESC
              OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY) p
        INNER JOIN COBR.Remessa r  ON r.ID_REMESSA = p.ID_REMESSA
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        INNER JOIN COBR.fn_COBR_Remessa_Regras(@Agora) g ON g.ID_REMESSA = r.ID_REMESSA
        ORDER BY CASE WHEN @SoPendentes = 1 THEN r.ID_REMESSA END, r.ID_REMESSA DESC;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar as remessas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

PRINT N'Pacote b5d concluído sem erro.';
GO

SET NOEXEC OFF;
GO
