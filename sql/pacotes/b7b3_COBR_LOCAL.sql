/*******************************************************************************
  Pacote      : B7b3 - boleto pela API do Sicredi: botao Testar conexao em Convenios (COBR_Convenio_Conexao_Obter, COBR_Convenio_Listar v1.3); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b7a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B7b3_Homologacao_Testar_Conexao.sql, B1a, B3a, B5b e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Convênios de cobrança com a empresa, a conta e o último nosso número
                do ano (por byte do canal em uso). Um por linha; @IdConvenio limita a um.
                Permissão: VER em COBR_CONVENIO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
    v1.1 (22/12/2026) - B3a: CHAVE_PIX e ULTIMA_REMESSA (do ambiente em uso).
    v1.2 (23/12/2026) - B5b: dados da conta, QTD_SEM_BOLETO (regra 4), JA_NUMEROU (códigos
                        travados), PODE_MARCAR_SITE, EMPRESA_COMPLETA (exigida para
                        ligar) e quem criou e alterou.
    v1.3 (23/12/2026) - B7b3: API_AMBIENTES, os ambientes do Sicredi que este sistema pode
                        usar, para o botão Testar conexão.

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Listar]
    @IdUsuario   INT,
    @IdConvenio  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SELECT v.ID_CONVENIO, v.ID_CONTA, c.DESCRICAO AS CONTA, c.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, e.CNPJ,
           v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, v.CANAL, v.SITUACAO, v.BYTE_CNAB, v.BYTE_API, v.HIBRIDO, v.ESPECIE, v.ACEITE,
           v.MULTA_PERC, v.JUROS_MES_PERC,
           ISNULL(v.MULTA_PERC, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0))         AS MULTA_EFETIVA,
           ISNULL(v.JUROS_MES_PERC, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0)) AS JUROS_EFETIVO,
           v.INSTRUCAO, v.DT_HOMOLOGACAO, ISNULL(n.ULTIMO_NUMERO, 0) AS ULTIMO_NUMERO,
           v.CHAVE_PIX, ISNULL(rn.ULTIMO_NUMERO, 0) AS ULTIMA_REMESSA,
           c.AGENCIA, c.NUMERO AS CONTA_NUMERO, c.NUMERO_DV AS CONTA_DV,
           (SELECT COUNT(*) FROM COBR.fn_COBR_Parcelas_Sem_Boleto(c.ID_EMPRESA)) AS QTD_SEM_BOLETO,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM COBR.Nosso_Numero x WITH (NOLOCK) WHERE x.ID_CONVENIO = v.ID_CONVENIO AND x.ULTIMO_NUMERO > 0) THEN 1 ELSE 0 END AS BIT) AS JA_NUMEROU,
           CAST(SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') AS BIT) AS PODE_MARCAR_SITE,
           CAST(CASE WHEN dc.VALIDO = 1 AND LEN(e.CNPJ) = 14 AND e.LOGRADOURO <> N'' AND e.CIDADE <> N'' AND LEN(e.UF) = 2 THEN 1 ELSE 0 END AS BIT) AS EMPRESA_COMPLETA,
           v.DT_CRIACAO, v.USUARIO_CRIACAO, v.DT_ALTERACAO, ISNULL(v.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO,
           CONCAT(a.HOMOLOGACAO, CASE WHEN a.PRODUCAO <> a.HOMOLOGACAO THEN ',' + a.PRODUCAO END) AS API_AMBIENTES
    FROM COBR.Convenio v WITH (NOLOCK)
    INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
    CROSS APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) dc
    CROSS JOIN (SELECT COBR.fn_COBR_Api_Ambiente(1) AS HOMOLOGACAO, COBR.fn_COBR_Api_Ambiente(0) AS PRODUCAO) a
    LEFT  JOIN COBR.Nosso_Numero n WITH (NOLOCK) ON n.ID_CONVENIO = v.ID_CONVENIO AND n.ANO = YEAR(SYSDATETIME())
                                                AND n.BYTE_GERACAO = CASE v.CANAL WHEN 'API' THEN v.BYTE_API ELSE v.BYTE_CNAB END
    LEFT  JOIN COBR.Remessa_Numero rn WITH (NOLOCK) ON rn.ID_CONVENIO = v.ID_CONVENIO AND rn.HOMOLOGACAO = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END
    WHERE SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 1
      AND (@IdConvenio IS NULL OR v.ID_CONVENIO = @IdConvenio)
    ORDER BY EMPRESA, c.DESCRICAO;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Conexao_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Conexao_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Conta e ambiente para o botão "Testar conexão" da tela Convênios (B7b3).
                Não grava nada nem fala com o banco: quem faz o login é o programa
                (Infra/SicrediLogin.cs). @Ambiente tem de ser um dos que este sistema
                pode usar (fn_COBR_Api_Ambiente, regra 6). Permissão: ALTERAR em
                COBR_CONVENIO. Devolve 1 linha.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7b3).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Conexao_Obter @IdUsuario = 2, @IdConvenio = 1, @Ambiente = 'SIMULADOR';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Conexao_Obter]
    @IdUsuario   INT,
    @IdConvenio  INT,
    @Ambiente    VARCHAR(10)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Convenio_Conexao_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Cooperativa CHAR(4), @Posto CHAR(2), @Beneficiario CHAR(5);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para testar a conexão com o Sicredi.';

        IF @Recusa = N''
        BEGIN
            SELECT @Cooperativa = v.COOPERATIVA, @Posto = v.POSTO, @Beneficiario = v.BENEFICIARIO
            FROM COBR.Convenio v WITH (NOLOCK) WHERE v.ID_CONVENIO = @IdConvenio;
            IF @Beneficiario IS NULL SET @Recusa = N'Convênio não encontrado.';
        END;

        IF @Recusa = N'' AND ISNULL(@Ambiente, '') NOT IN (COBR.fn_COBR_Api_Ambiente(0), COBR.fn_COBR_Api_Ambiente(1))
            SET @Recusa = N'Este sistema não pode usar esse ambiente do Sicredi.';

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO, @Recusa AS MENSAGEM, @IdConvenio AS ID,
               @Ambiente AS AMBIENTE, @Cooperativa AS COOPERATIVA, @Posto AS POSTO, @Beneficiario AS BENEFICIARIO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível testar a conexão. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID,
               @Ambiente AS AMBIENTE, @Cooperativa AS COOPERATIVA, @Posto AS POSTO, @Beneficiario AS BENEFICIARIO;
    END CATCH;
END;
GO

PRINT N'Pacote b7b3 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
