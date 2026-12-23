/*******************************************************************************
  Pacote      : B3c - boleto Sicredi, remessa CNAB 240: Ja enviei, desfazer, baixar de novo e lembrete (parametro 201); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b3b ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B3c_Homologacao_Remessa_Envio.sql, B3b, B3a, B1b, B1c, B2c, P50, P50b2a e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/COBR/COBR.Remessa_Download.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Remessa_Download]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Cada vez que o arquivo de uma remessa foi baixado: quem e quando (B3c). É por aqui que
                o "Já enviei" sabe que o arquivo saiu do sistema, e o desfazer avisa que há cópia
                por aí. Não usa SIS.Saida: ela é das impressões, planilhas e e-mails (PDF e XLSX).
                Nada é alterado nem apagado.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Remessa_Download]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Remessa_Download]
    (
        ID_REMESSA_DOWNLOAD  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_REMESSA           BIGINT         NOT NULL,
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Remessa_Download_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Remessa_Download_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Remessa_Download         PRIMARY KEY CLUSTERED (ID_REMESSA_DOWNLOAD),
        CONSTRAINT FK_Remessa_Download_Remessa FOREIGN KEY (ID_REMESSA) REFERENCES [COBR].[Remessa] (ID_REMESSA)
    );
    CREATE INDEX IX_Remessa_Download_REMESSA ON [COBR].[Remessa_Download] (ID_REMESSA);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Remessa_Regras.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Remessa_Regras]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Regra única do que se pode fazer com uma remessa já gerada (B3c), usada pela lista, pelo
                "Já enviei" e pelo desfazer. Uma linha por remessa:
                MOTIVO_MARCAR   vazio = pode marcar como enviada; senão, por que não. Exige que o
                                arquivo tenha sido baixado e que as anteriores já tenham ido (o
                                Sicredi quer a sequência em ordem).
                MOTIVO_DESFAZER vazio = pode desfazer: só a última, antes do "Já enviei" e sem
                                resposta do banco.
                LEMBRETE        gerada e ainda não enviada, com o limite do dia (parâmetro
                                COBR_REMESSA_HORA_LIMITE; valor estranho vale 19:30) e o próximo
                                dia em que o banco processa (calendário BANCO).
                ATRASADA        1 = passou do limite do dia em que devia ter ido (gerada depois do limite: o dia
                                útil seguinte).
                @Agora: data e hora da conferência.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Remessa_Regras]
(
    @Agora  DATETIME2(0)
)
RETURNS TABLE
AS
RETURN
(
    SELECT r.ID_REMESSA,
           CAST(CASE WHEN r.SITUACAO = 'DESFEITA' THEN N'Esta remessa foi desfeita: o arquivo não vale mais.'
                     WHEN r.SITUACAO = 'ENVIADA'  THEN e.TEXTO
                     WHEN a.NUMERO IS NOT NULL    THEN N'Marque antes a remessa nº ' + CONVERT(NVARCHAR(10), a.NUMERO) + N': o Sicredi exige os arquivos em ordem.'
                     WHEN d.QTD = 0               THEN N'O arquivo ainda não foi baixado: baixe, envie pelo Sicredi Internet e depois marque.'
                     ELSE N'' END AS NVARCHAR(400)) AS MOTIVO_MARCAR,
           CAST(CASE WHEN r.SITUACAO = 'DESFEITA' THEN N'Esta remessa já foi desfeita.'
                     WHEN r.SITUACAO = 'ENVIADA'  THEN e.TEXTO + N' Não dá mais para desfazer: cancele os boletos, e a baixa vai na próxima remessa.'
                     WHEN p.NUMERO IS NOT NULL    THEN N'Só a última remessa pode ser desfeita: desfaça antes a nº ' + CONVERT(NVARCHAR(10), p.NUMERO) + N'.'
                     WHEN ISNULL(n.ULTIMO_NUMERO, 0) <> r.NUMERO THEN N'A numeração das remessas foi ajustada depois desta: não dá para desfazer.'
                     WHEN b.RESPONDIDOS > 0       THEN N'O banco já respondeu boletos desta remessa: ela foi enviada. Marque como enviada.'
                     ELSE N'' END AS NVARCHAR(400)) AS MOTIVO_DESFAZER,
           CAST(CASE WHEN r.SITUACAO <> 'GERADA' THEN N''
                     ELSE CASE WHEN r.DT_ARQUIVO < h.HOJE THEN N'Gerada em ' + CONVERT(NVARCHAR(10), r.DT_ARQUIVO, 103) + N' e ainda não marcada como enviada. ' ELSE N'Ainda não marcada como enviada. ' END
                        + CASE WHEN r.HOMOLOGACAO = 1 THEN N'É arquivo de homologação: não vale como cobrança.'
                               WHEN u.PROCESSA = h.HOJE THEN N'Envie pelo Sicredi Internet até as ' + l.TEXTO + N' para o banco processar hoje.'
                               ELSE N'Enviada agora, o banco só processa em ' + CONVERT(NVARCHAR(10), u.PROCESSA, 103) + N'.' END
                        + CASE WHEN r.HOMOLOGACAO = 0 AND b.VENCIDOS > 0 THEN N' Boletos novos que já venceram: ' + CONVERT(NVARCHAR(10), b.VENCIDOS) + N'. Se o arquivo não foi ao banco, desfaça a remessa.' ELSE N'' END
                     END AS NVARCHAR(400)) AS LEMBRETE,
           CAST(CASE WHEN r.SITUACAO = 'GERADA' AND r.HOMOLOGACAO = 0
                      AND @Agora > DATEADD(MINUTE, DATEDIFF(MINUTE, CAST('00:00' AS TIME(0)), l.HORA), CAST(SIS.fn_SIS_Dia_Util_Ajustar(CASE WHEN CAST(r.DT_CRIACAO AS TIME(0)) > l.HORA THEN DATEADD(DAY, 1, r.DT_ARQUIVO) ELSE r.DT_ARQUIVO END, 'BANCO', 'PROXIMO') AS DATETIME2(0))) THEN 1 ELSE 0 END AS BIT) AS ATRASADA,
           d.QTD AS QTD_DOWNLOADS, d.ULTIMO AS DT_ULTIMO_DOWNLOAD
    FROM COBR.Remessa r
    CROSS APPLY (SELECT CAST(@Agora AS DATE) AS HOJE) h
    CROSS APPLY (SELECT ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_REMESSA_HORA_LIMITE')), CAST('19:30' AS TIME(0))) AS HORA) l0
    CROSS APPLY (SELECT l0.HORA, REPLACE(CONVERT(NVARCHAR(5), l0.HORA, 108), N':', N'h') AS TEXTO) l
    CROSS APPLY (SELECT SIS.fn_SIS_Dia_Util_Ajustar(CASE WHEN CAST(@Agora AS TIME(0)) > l.HORA THEN DATEADD(DAY, 1, h.HOJE) ELSE h.HOJE END, 'BANCO', 'PROXIMO') AS PROCESSA) u
    CROSS APPLY (SELECT N'A remessa nº ' + CONVERT(NVARCHAR(10), r.NUMERO) + N' já foi marcada como enviada em ' + ISNULL(CONVERT(NVARCHAR(10), r.DT_ENVIO, 103) + N' às ' + CONVERT(NVARCHAR(5), r.DT_ENVIO, 108), N'')
                      + N' por ' + ISNULL(r.USUARIO_ENVIO, N'') + N'.' AS TEXTO) e
    LEFT JOIN COBR.Remessa_Numero n ON n.ID_CONVENIO = r.ID_CONVENIO AND n.HOMOLOGACAO = r.HOMOLOGACAO
    OUTER APPLY (SELECT MIN(x.NUMERO) AS NUMERO FROM COBR.Remessa x
                 WHERE x.ID_CONVENIO = r.ID_CONVENIO AND x.HOMOLOGACAO = r.HOMOLOGACAO AND x.SITUACAO = 'GERADA' AND x.NUMERO < r.NUMERO) a
    OUTER APPLY (SELECT MAX(x.NUMERO) AS NUMERO FROM COBR.Remessa x
                 WHERE x.ID_CONVENIO = r.ID_CONVENIO AND x.HOMOLOGACAO = r.HOMOLOGACAO AND x.SITUACAO <> 'DESFEITA' AND x.NUMERO > r.NUMERO) p
    CROSS APPLY (SELECT COUNT(*) AS QTD, MAX(w.DT_CRIACAO) AS ULTIMO FROM COBR.Remessa_Download w WHERE w.ID_REMESSA = r.ID_REMESSA) d
    CROSS APPLY (SELECT ISNULL(SUM(q.VENCIDO), 0) AS VENCIDOS,
                        ISNULL(SUM(CASE WHEN i.MOVIMENTO = '02' AND t.SITUACAO = 'BAIXADO' THEN 1
                                        WHEN i.MOVIMENTO = '01' AND t.SITUACAO IN ('REGISTRADO', 'RECUSADO', 'BAIXADO') THEN 1
                                        WHEN i.MOVIMENTO = '01' AND g.QTD > 0 THEN 1 ELSE 0 END), 0) AS RESPONDIDOS
                 FROM COBR.Remessa_Item i INNER JOIN COBR.Boleto t ON t.ID_BOLETO = i.ID_BOLETO
                 CROSS APPLY (SELECT COUNT(*) AS QTD FROM COBR.Boleto_Historico y WHERE y.ID_BOLETO = i.ID_BOLETO AND y.SITUACAO_DEPOIS = 'REGISTRADO') g
                 CROSS APPLY (SELECT CASE WHEN i.MOVIMENTO = '01' AND t.DT_VENCIMENTO < h.HOJE THEN 1 ELSE 0 END AS VENCIDO) q
                 WHERE i.ID_REMESSA = r.ID_REMESSA AND i.ATIVO = 1) b
);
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

        SELECT r.ID_REMESSA, r.ID_CONVENIO, e.ID_EMPRESA, e.RAZAO_SOCIAL AS EMPRESA, r.HOMOLOGACAO, r.NUMERO, r.ARQUIVO, r.SITUACAO, r.MOTIVO_SITUACAO,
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

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Remessa_Arquivo_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Arquivo_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Entrega o arquivo da remessa para baixar (B3c), quantas vezes for preciso: é sempre o
                mesmo texto guardado na geração, conferido pelo código SHA-256. Registra quem baixou
                (COBR.Remessa_Download) na mesma transação. Remessa desfeita não sai; a já enviada
                sai, com aviso para não mandar de novo.
                Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM (na entrega, o aviso ou vazio), ID, ARQUIVO,
                CONTEUDO, HASH_SHA256.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Arquivo_Obter]
    @IdUsuario  INT,
    @IdRemessa  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Arquivo_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @IdConvenio INT;
    DECLARE @Trava      INT;
    DECLARE @Situacao   VARCHAR(12);
    DECLARE @Arquivo    VARCHAR(12)   = '';
    DECLARE @Conteudo   VARCHAR(MAX);
    DECLARE @Hash       CHAR(64);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para enviar boletos ao banco.';

        BEGIN TRANSACTION;
        -- o convênio travado põe em fila gerar, baixar o arquivo, marcar e desfazer
        SELECT @IdConvenio = r.ID_CONVENIO FROM COBR.Remessa r WHERE r.ID_REMESSA = @IdRemessa;
        SELECT @Trava = v.ID_CONVENIO FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;

        IF @Recusa = N'' AND @IdConvenio IS NULL
            SET @Recusa = N'Remessa não encontrada.';

        IF @Recusa = N''
        BEGIN
            SELECT @Situacao = r.SITUACAO, @Arquivo = r.ARQUIVO, @Conteudo = a.CONTEUDO, @Hash = a.HASH_SHA256
            FROM COBR.Remessa r LEFT JOIN COBR.Remessa_Arquivo a ON a.ID_REMESSA = r.ID_REMESSA WHERE r.ID_REMESSA = @IdRemessa;

            IF @Situacao = 'DESFEITA'
                SET @Recusa = N'Esta remessa foi desfeita: o arquivo não vale mais.';
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Conferir o arquivo guardado';
            IF @Conteudo IS NULL OR @Hash <> CONVERT(CHAR(64), HASHBYTES('SHA2_256', @Conteudo), 2)
                THROW 50001, N'O arquivo guardado da remessa não confere com o que foi gerado.', 1;

            SET @EtapaAtual = 'Gravação';
            INSERT INTO COBR.Remessa_Download (ID_REMESSA, DT_CRIACAO, USUARIO_CRIACAO) VALUES (@IdRemessa, @Agora, @Usuario);
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Situacao = 'ENVIADA' THEN N'Esta remessa já foi enviada: não mande o arquivo de novo.' ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRemessa AS ID, @Arquivo AS ARQUIVO, CASE WHEN @Recusa = N'' THEN @Conteudo ELSE CAST('' AS VARCHAR(MAX)) END AS CONTEUDO,
               CAST(CASE WHEN @Recusa = N'' THEN @Hash ELSE '' END AS VARCHAR(64)) AS HASH_SHA256;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível baixar o arquivo da remessa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRemessa AS ID, CAST('' AS VARCHAR(12)) AS ARQUIVO, CAST('' AS VARCHAR(MAX)) AS CONTEUDO, CAST('' AS VARCHAR(64)) AS HASH_SHA256;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Remessa_Enviada_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Enviada_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Botão "Já enviei" (B3c): a pessoa confirma que mandou o arquivo pelo Sicredi Internet.
                Não envia nada ao banco. Depois disso a remessa não se desfaz mais, e a baixa dos
                boletos dela passa a poder ir na próxima. Regra: fn_COBR_Remessa_Regras.
                Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Enviada_Gravar]
    @IdUsuario  INT,
    @IdRemessa  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Enviada_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @IdConvenio INT;
    DECLARE @Trava      INT;
    DECLARE @Numero     INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para enviar boletos ao banco.';

        BEGIN TRANSACTION;
        -- o convênio travado põe em fila gerar, baixar o arquivo, marcar e desfazer
        SELECT @IdConvenio = r.ID_CONVENIO FROM COBR.Remessa r WHERE r.ID_REMESSA = @IdRemessa;
        SELECT @Trava = v.ID_CONVENIO FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;

        IF @Recusa = N'' AND @IdConvenio IS NULL
            SET @Recusa = N'Remessa não encontrada.';

        IF @Recusa = N''
            SELECT @Recusa = g.MOTIVO_MARCAR, @Numero = r.NUMERO
            FROM COBR.Remessa r INNER JOIN COBR.fn_COBR_Remessa_Regras(@Agora) g ON g.ID_REMESSA = r.ID_REMESSA WHERE r.ID_REMESSA = @IdRemessa;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            UPDATE r SET r.SITUACAO = 'ENVIADA', r.DT_ENVIO = @Agora, r.USUARIO_ENVIO = @Usuario, r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa r WHERE r.ID_REMESSA = @IdRemessa AND r.SITUACAO = 'GERADA';
            IF @@ROWCOUNT <> 1
                THROW 50001, N'A remessa mudou de situação no meio da gravação.', 1;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' marcada como enviada. Falta o retorno do banco.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRemessa AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível marcar a remessa como enviada. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRemessa AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Remessa_Desfazer.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Desfaz a última remessa que ainda não foi enviada (B3c). Tudo ou nada:
                - boleto novo volta a EMITIDO; se nesse meio-tempo virou BAIXA_PEDIDA, vira
                  CANCELADO, porque nunca foi ao banco; o já encerrado fica como está;
                - pedido de baixa continua BAIXA_PEDIDA e vai na próxima;
                - o número volta para a sequência; a extensão do arquivo não se repete.
                O texto do arquivo fica guardado, mas não se baixa mais. Motivo obrigatório.
                Regra: fn_COBR_Remessa_Regras. Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Desfazer]
    @IdUsuario  INT,
    @IdRemessa  BIGINT,
    @Motivo     NVARCHAR(300)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Desfazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @IdConvenio INT;
    DECLARE @Trava      INT;
    DECLARE @Numero     INT;
    DECLARE @Arquivo    VARCHAR(12)   = '';
    DECLARE @Homologa   BIT           = 0;
    DECLARE @Downloads  INT           = 0;
    DECLARE @Voltaram   INT           = 0;
    DECLARE @Cancelados INT           = 0;
    DECLARE @Baixas     INT           = 0;
    DECLARE @Texto      NVARCHAR(400);

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para enviar boletos ao banco.';

        BEGIN TRANSACTION;
        -- o convênio travado põe em fila gerar, baixar o arquivo, marcar e desfazer
        SELECT @IdConvenio = r.ID_CONVENIO FROM COBR.Remessa r WHERE r.ID_REMESSA = @IdRemessa;
        SELECT @Trava = v.ID_CONVENIO FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;

        IF @Recusa = N'' AND @IdConvenio IS NULL
            SET @Recusa = N'Remessa não encontrada.';

        IF @Recusa = N''
            SELECT @Recusa = g.MOTIVO_DESFAZER, @Numero = r.NUMERO, @Arquivo = r.ARQUIVO, @Homologa = r.HOMOLOGACAO, @Downloads = g.QTD_DOWNLOADS
            FROM COBR.Remessa r INNER JOIN COBR.fn_COBR_Remessa_Regras(@Agora) g ON g.ID_REMESSA = r.ID_REMESSA WHERE r.ID_REMESSA = @IdRemessa;
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Boletos';
            SET @Texto = LEFT(N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' (' + @Arquivo + N') desfeita: ' + @Motivo, 400);

            SELECT @Voltaram   = ISNULL(SUM(CASE WHEN i.MOVIMENTO = '01' AND b.SITUACAO = 'ENVIADO' THEN 1 ELSE 0 END), 0),
                   @Cancelados = ISNULL(SUM(CASE WHEN i.MOVIMENTO = '01' AND b.SITUACAO = 'BAIXA_PEDIDA' THEN 1 ELSE 0 END), 0),
                   @Baixas     = ISNULL(SUM(CASE WHEN i.MOVIMENTO = '02' AND b.SITUACAO = 'BAIXA_PEDIDA' THEN 1 ELSE 0 END), 0)
            FROM COBR.Remessa_Item i INNER JOIN COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) ON b.ID_BOLETO = i.ID_BOLETO
            WHERE i.ID_REMESSA = @IdRemessa AND i.ATIVO = 1;

            UPDATE b SET b.SITUACAO = CASE b.SITUACAO WHEN 'ENVIADO' THEN 'EMITIDO' ELSE 'CANCELADO' END, b.MOTIVO_SITUACAO = @Texto, b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b INNER JOIN COBR.Remessa_Item i ON i.ID_BOLETO = b.ID_BOLETO
            WHERE i.ID_REMESSA = @IdRemessa AND i.ATIVO = 1 AND i.MOVIMENTO = '01' AND b.SITUACAO IN ('ENVIADO', 'BAIXA_PEDIDA');
            IF @@ROWCOUNT <> @Voltaram + @Cancelados
                THROW 50001, N'Quantidade de boletos devolvidos diferente da conferida.', 1;

            UPDATE i SET i.ATIVO = 0, i.DT_ALTERACAO = @Agora, i.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Item i WHERE i.ID_REMESSA = @IdRemessa AND i.ATIVO = 1;

            SET @EtapaAtual = 'Remessa e numeração';
            UPDATE r SET r.SITUACAO = 'DESFEITA', r.MOTIVO_SITUACAO = @Motivo, r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa r WHERE r.ID_REMESSA = @IdRemessa AND r.SITUACAO = 'GERADA';
            IF @@ROWCOUNT <> 1
                THROW 50001, N'A remessa mudou de situação no meio da gravação.', 1;

            UPDATE n SET n.ULTIMO_NUMERO = @Numero - 1, n.DT_ALTERACAO = @Agora, n.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa AND n.ULTIMO_NUMERO = @Numero;
            IF @@ROWCOUNT <> 1
                THROW 50001, N'A numeração das remessas mudou no meio da gravação.', 1;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                         ELSE N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' desfeita. Prontos para a próxima: ' + CONVERT(NVARCHAR(10), @Voltaram) + CASE @Voltaram WHEN 1 THEN N' boleto novo e ' ELSE N' boletos novos e ' END
                            + CONVERT(NVARCHAR(10), @Baixas) + CASE @Baixas WHEN 1 THEN N' pedido de baixa.' ELSE N' pedidos de baixa.' END
                            + CASE WHEN @Cancelados > 0 THEN N' Cancelados, porque a baixa já estava pedida: ' + CONVERT(NVARCHAR(10), @Cancelados) + N'.' ELSE N'' END
                            + CASE WHEN @Downloads > 0 THEN N' Apague o arquivo ' + @Arquivo + N' que foi baixado: ele não vale mais.' ELSE N'' END END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRemessa AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível desfazer a remessa. Nada mudou; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRemessa AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/Carga_COBR_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros da cobrança em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Parâmetros do boleto. Só insere o que falta (regra 39): nunca
                sobrescreve o valor que a CMJ já alterou. Os parâmetros de uso têm
                NIVEL_MINIMO 1 (os dois administradores alteram).
                Parâmetro NOVO: pôr também o número dele no fim da
                Carga_SIS_Parametro_Numero.sql (P50), no mesmo pacote.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2b): COBR_BOLETO_AVISO_GOLPE.
    v1.1 (22/12/2026) - B2c: COBR_BOLETO_PDF_MAX.
    v1.2 (23/12/2026) - B3c: COBR_REMESSA_HORA_LIMITE.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;
SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('COBR_BOLETO_AVISO_GOLPE' AS VARCHAR(60)),
         CAST(N'Na tela do seu banco, antes de confirmar, veja se o beneficiário é {BENEFICIARIO}, CNPJ {CNPJ}, e se o banco é Sicredi (748).|Apareceu outro nome? Não pague e fale com a empresa pelos contatos que você já conhece.|Desconfie de boleto trocado por telefone, e-mail ou mensagem.' AS NVARCHAR(4000)),
         CAST('TEXTO' AS VARCHAR(10)),
         CAST(N'Boleto: aviso contra golpe impresso no recibo do pagador. A barra | muda de linha. Trocados sozinhos: {BENEFICIARIO} e {CNPJ}. Vazio = sem aviso.' AS NVARCHAR(400)), 1, CAST(N'' AS NVARCHAR(400))),
        ('COBR_BOLETO_PDF_MAX', N'100', 'INTEIRO',
         N'Boleto: máximo de boletos num PDF só (imprimir, baixar ou enviar). 0 = sem limite.', 1, N''),
        ('COBR_REMESSA_HORA_LIMITE', N'19:30', 'TEXTO',
         N'Remessa de boletos: até que horas o arquivo enviado pelo Sicredi Internet é processado no mesmo dia. Usado no lembrete da remessa gerada e ainda não enviada.', 1,
         N'16:00;16:30;17:00;17:30;18:00;18:30;19:00;19:30;20:00;20:30;21:00')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'COBR'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do número único dos parâmetros (P50)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do número de cada parâmetro (1, 2, 3...), pedido
                P50 do Celso, para facilitar a comunicação ("mude o parâmetro
                nº 37"). Mesma ideia do código curto das telas (P34).
                Regras:
                  - o número é FIXO, igual em todas as instalações: nunca muda
                    nem é reaproveitado. Parâmetro que sair do sistema: a linha
                    dele continua aqui, com o comentário "aposentado";
                  - numeração única, independente do módulo; os 188 primeiros
                    foram dados na ordem do módulo e do nome;
                  - parâmetro NOVO recebe o próximo número livre, no FIM da
                    lista, no mesmo pacote que cria o parâmetro (o teste P50
                    mostra qual é o próximo);
                  - a carga só preenche o que está vazio e PARA com erro se o
                    banco tiver outro número, se houver número repetido ou se
                    algum parâmetro ficar sem número.
                Não mexe em DT_ALTERACAO nem em USUARIO_ALTERACAO: a tela
                mostra ali quem mudou o VALOR.
                No MASTER, vai depois de todas as cargas de parâmetros
                (montar_master, ESPECIAL 9.85).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50): números 1 a 188.
    v1.1 (21/12/2026) - AM-a: 189 (FIN_ARQ_MORTO_MAX_EXPORTAR).
    v1.2 (21/12/2026) - AM-c1: 190 (FIN_ARQ_MORTO_MAX_RETORNAR).
    v1.3 (22/12/2026) - P37 e P38: 191 a 193.
    v1.4 (22/12/2026) - P29a (recibo): 194 a 196.
    v1.5 (22/12/2026) - P29d (recibo por e-mail): 197 e 198.
    v1.6 (22/12/2026) - B2b (boleto): 199 (COBR_BOLETO_AVISO_GOLPE).
    v1.7 (22/12/2026) - B2c (boleto): 200 (COBR_BOLETO_PDF_MAX).
    v1.8 (23/12/2026) - B3c (boleto): 201 (COBR_REMESSA_HORA_LIMITE).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Numero;
SELECT v.CHAVE, v.NUMERO
INTO #Numero
FROM (VALUES
        -- Cadastros
        (CAST('CENTRO_ENCERRADO_BLOQUEIA' AS VARCHAR(60)), CAST(1 AS INT)),
        ('CEP_CACHE_DIAS', 2),
        ('CEP_CONSULTA_ATIVA', 3),
        ('CEP_URL_PRINCIPAL', 4),
        ('CEP_URL_RESERVA', 5),
        ('CIDADE_PADRAO', 6),
        ('CNPJ_CONSULTA_ATIVA', 7),
        ('CNPJ_URL', 8),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', 9),
        ('COBRANCA_APTO_EXIGE_EMAIL', 10),
        ('COBRANCA_APTO_EXIGE_ENDERECO', 11),
        ('COBRANCA_APTO_EXIGE_TELEFONE', 12),
        ('CONSULTA_TEMPO_LIMITE_SEG', 13),
        ('PARCEIRO_ROTULO', 14),
        ('PARCEIRO_ROTULO_PLURAL', 15),
        ('SELETOR_LIMITE', 16),
        -- Financeiro e bancos
        ('AGENDA_ATUALIZAR_MIN', 17),
        ('AGENDA_PERIODO_MAX_DIAS', 18),
        ('BANCO_CONCILIA_ATRASO_DIAS', 19),
        ('BANCO_CONCILIA_AUTOMATICA', 20),
        ('BANCO_CONCILIA_BAIXA_AUTO', 21),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', 22),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', 23),
        ('BANCO_CONCILIA_BAIXA_DIAS', 24),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', 25),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', 26),
        ('BANCO_EXTRATO_MAX_DIAS', 27),
        ('BANCO_LIQUIDACAO_TEXTOS', 28),
        ('BANCO_OFX_PREFERE_CORRENTE', 29),
        ('BANCO_OFX_TAMANHO_MAX_KB', 30),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', 31),
        ('BANCO_SALDO_INICIAL_AVISO_GRUPO', 32),
        ('FIN_APLIC_INTEGRACAO', 33),
        ('FIN_APLIC_PLANO_IRRF', 34),
        ('FIN_APLIC_PLANO_RENDIMENTO', 35),
        ('FIN_BAIXA_CALCULA_PAGAR', 36),
        ('FIN_BAIXA_CARENCIA_DIAS', 37),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', 38),
        ('FIN_BAIXA_DIAS_FUTURO', 39),
        ('FIN_BAIXA_FORMA_PADRAO', 40),
        ('FIN_BAIXA_JUROS_MES_PERC', 41),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', 42),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', 43),
        ('FIN_BAIXA_MULTA_PERC', 44),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', 45),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', 46),
        ('FIN_COMPETENCIA_MESES', 47),
        ('FIN_CUSTO_MAX_DIAS', 48),
        ('FIN_CUSTO_MIGRADO_ATE', 49),
        ('FIN_CUSTO_PERMUTA_CONTAS', 50),
        ('FIN_DATA_AVISO_DIAS', 51),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', 52),
        ('FIN_DUPLIC_VALOR_DIAS', 53),
        ('FIN_EMISSAO_DIAS_FUTURO', 54),
        ('FIN_LISTA_DIAS_A_VENCER', 55),
        ('FIN_LISTA_OCULTA_CANCELADAS', 56),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', 57),
        ('FIN_LISTA_POR_PAGINA', 58),
        ('FIN_LISTA_SITUACAO_INICIAL', 59),
        ('FIN_LISTA_VISAO_INICIAL', 60),
        ('FIN_LIVRO_AUTO_DESDE', 61),
        ('FIN_LIVRO_AVISO_GRUPO', 62),
        ('FIN_LIVRO_CAIXA_CONTABIL', 63),
        ('FIN_LIVRO_CONFERIR_MESES', 64),
        ('FIN_LIVRO_CONTRAPARTIDA', 65),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', 66),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', 67),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', 68),
        ('FIN_LIVRO_ENTREGA_GRUPO', 69),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', 70),
        ('FIN_LIVRO_MAX_DIAS', 71),
        ('FIN_LIVRO_MIGRADO_ATE', 72),
        ('FIN_LIVRO_MODO', 73),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', 74),
        ('FIN_LIVRO_PLANILHA_COLUNAS', 75),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', 76),
        ('FIN_LIVRO_SUPRIMENTO', 77),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', 78),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', 79),
        ('FIN_NF_MAX_DIAS', 80),
        ('FIN_NF_MIGRADO_ATE', 81),
        ('FIN_OCORRENCIA_AUTO_ATIVA', 82),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', 83),
        ('FIN_OCORRENCIA_AUTO_GRUPO', 84),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', 85),
        ('FIN_PEND_A_PARTIR_DE', 86),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', 87),
        ('FIN_PEND_RECEBER_NAO_APTO', 88),
        ('FIN_PEND_SEM_CENTRO', 89),
        ('FIN_PEND_SEM_DOCUMENTO', 90),
        ('FIN_PEND_SEM_PLANO', 91),
        ('FIN_PEND_VENCIDA_DIAS', 92),
        ('FIN_REAJUSTE_CASAS_FATOR', 93),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', 94),
        ('FIN_REAJUSTE_TIPO_PARCELA', 95),
        ('FIN_REAJUSTE_VENCIDAS', 96),
        ('FIN_RECEITAS_INTEGRACOES', 97),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', 98),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', 99),
        ('FIN_REGRA_DUPLIC_VALOR', 100),
        ('FIN_REGRA_TIPO_CONTA', 101),
        ('FIN_REGRA_TIPO_PARCEIRO', 102),
        ('FIN_REGRA_VALOR_FORA_PADRAO', 103),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', 104),
        ('FIN_TRANSF_ENTRE_EMPRESAS', 105),
        ('FIN_TRAVA_DATAS_ATIVA', 106),
        ('FIN_VALOR_FORA_PADRAO_MESES', 107),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', 108),
        ('FIN_VALOR_FORA_PADRAO_VEZES', 109),
        ('FIN_VENC_NAO_UTIL_PAGAR', 110),
        ('FIN_VENC_NAO_UTIL_RECEBER', 111),
        ('FIN_VENCIMENTO_ANOS_FUTURO', 112),
        ('INICIO_ANOS_PADRAO', 113),
        ('INICIO_INCLUI_PROJECAO_PADRAO', 114),
        ('INICIO_INCLUI_REALIZADO_PADRAO', 115),
        ('INICIO_PERIODO_PADRAO', 116),
        ('INICIO_SALDO_ACUMULADO_PADRAO', 117),
        ('INICIO_VISAO_PADRAO', 118),
        -- Sistema
        ('AMBIENTE', 119),
        ('AMBIENTE_TESTE_DICAS', 120),
        ('AMBIENTE_TESTE_EMAILS', 121),
        ('ANEXO_PASTA_RAIZ', 122),
        ('ANEXO_TAMANHO_MAX_MB', 123),
        ('ATUALIZACAO_PASTA', 124),
        ('BACKUP_DIAS_ALERTA_TESTE', 125),
        ('BACKUP_DIAS_MANTER', 126),
        ('BACKUP_HORAS_ALERTA_COMPLETO', 127),
        ('BACKUP_HORAS_ALERTA_LOG', 128),
        ('BACKUP_NUVEM_LOGS', 129),
        ('BACKUP_NUVEM_MANTER', 130),
        ('BACKUP_NUVEM_SUBPASTA', 131),
        ('BACKUP_PASTA', 132),
        ('BACKUP_PASTA_EXTERNA', 133),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', 134),
        ('CALENDARIO_ANO_INICIAL', 135),
        ('CALENDARIO_ANOS_FRENTE', 136),
        ('CALENDARIO_AVISO_ANOS', 137),
        ('CALENDARIO_AVISO_GRUPO', 138),
        ('CALENDARIO_SABADO_EMPRESA', 139),
        ('EMAIL_ADMIN_ALERTA', 140),
        ('EMAIL_COR_ALERTA', 141),
        ('EMAIL_COR_SUCESSO', 142),
        ('EMAIL_DOMINIO_INTERNO', 143),
        ('EMAIL_LOCAL_LIBERADOS', 144),
        ('EMAIL_LOGO_ENDERECO', 145),
        ('EMAIL_LOGO_MODO', 146),
        ('EMAIL_LOGO_NOME_ARQUIVO', 147),
        ('EMAIL_MINUTOS_PRESO', 148),
        ('EMAIL_RODAPE_CNPJ', 149),
        ('EMAIL_TENTATIVAS_MAX', 150),
        ('EMAIL_TESTE', 151),
        ('EMPRESA_COR_PRINCIPAL', 152),
        ('EMPRESA_COR_SECUNDARIA', 153),
        ('EMPRESA_LOGO', 154),
        ('EMPRESA_LOGO_EMAIL', 155),
        ('EMPRESA_LOGO_HORIZONTAL', 156),
        ('EMPRESA_LOGO_SIMBOLO', 157),
        ('ENTER_PROXIMO_CAMPO_PADRAO', 158),
        ('FILTRO_SALVO_MAX', 159),
        ('FONTE_TAMANHO_PADRAO', 160),
        ('IDENTIDADE_PASTA', 161),
        ('LIXEIRA_ATIVA', 162),
        ('LIXEIRA_AVISO_DIAS', 163),
        ('LIXEIRA_AVISO_GRUPO', 164),
        ('LIXEIRA_DIAS_GUARDA', 165),
        ('LIXEIRA_LIMPEZA_ATIVA', 166),
        ('LOG_PASSO_DIAS_RETENCAO', 167),
        ('LOGIN_COMPUTADOR_MINUTOS', 168),
        ('LOGIN_COMPUTADOR_TENTATIVAS', 169),
        ('MODULOS_AVISO_TELAS_NOVAS', 170),
        ('MODULOS_MOTIVO_OBRIGATORIO', 171),
        ('NOVIDADES_AVISO_ATIVO', 172),
        ('NOVIDADES_VERSOES_MAX', 173),
        ('SAIDA_EMAIL_CONTA', 174),
        ('SAIDA_EMAIL_MAX_DESTINATARIOS', 175),
        ('SAIDA_PDF_MAX_LINHAS', 176),
        ('SAUDE_DIARIA_GRUPO', 177),
        ('SAUDE_DIARIA_SEM_NOVIDADE', 178),
        ('SENHA_PBKDF2_ITERACOES', 179),
        ('SENHA_PROVISORIA_HORAS', 180),
        ('SENHA_PROVISORIA_PADRAO', 181),
        ('SENHA_TAMANHO_MINIMO', 182),
        ('SENHA_TENTATIVAS_BLOQUEIO', 183),
        ('SESSAO_MINUTOS_INATIVIDADE', 184),
        ('SISTEMA_NOME', 185),
        ('TEMA_PADRAO', 186),
        ('VERSAO_AVISO_EMAIL_ATIVO', 187),
        ('VERSAO_AVISO_GRUPO', 188),
        -- Incluídos depois da P50 (na ordem em que nasceram)
        ('FIN_ARQ_MORTO_MAX_EXPORTAR', 189),
        ('FIN_ARQ_MORTO_MAX_RETORNAR', 190),
        ('FIN_PEND_SEM_NF_DIAS', 191),
        ('FIN_DOCS_VALIDADE_DIAS', 192),
        ('FIN_DOCS_AVISO_GRUPO', 193),
        ('FIN_RECIBO_RESSALVA', 194),
        ('FIN_RECIBO_CHEQUE_TEXTO', 195),
        ('FIN_RECIBO_ASSINANTE', 196),
        ('FIN_RECIBO_EMAIL_ASSUNTO', 197),
        ('FIN_RECIBO_EMAIL_TEXTO', 198),
        ('COBR_BOLETO_AVISO_GOLPE', 199),
        ('COBR_BOLETO_PDF_MAX', 200),
        ('COBR_REMESSA_HORA_LIMITE', 201)
     ) v (CHAVE, NUMERO);

DECLARE @Erro NVARCHAR(2000) = N'';

-- 1. A própria lista: nem chave nem número repetido.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), n.CHAVE + ' = ' + CONVERT(VARCHAR(10), n.NUMERO)), N', '), N'')
FROM #Numero n
WHERE n.NUMERO <= 0
   OR EXISTS (SELECT 1 FROM #Numero d WHERE d.NUMERO = n.NUMERO AND d.CHAVE <> n.CHAVE)
   OR (SELECT COUNT(*) FROM #Numero d WHERE d.CHAVE = n.CHAVE) > 1;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número ou parâmetro repetido na carga: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 2. Número já dado é fixo.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), p.CHAVE + ' (' + CONVERT(VARCHAR(10), p.NUMERO) + ' no banco, ' + CONVERT(VARCHAR(10), n.NUMERO) + ' na carga)'), N', '), N'')
FROM #Numero n
INNER JOIN SIS.Parametro p ON p.CHAVE = n.CHAVE
WHERE p.NUMERO <> 0 AND p.NUMERO <> n.NUMERO;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número já dado é fixo e não pode mudar: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 3. Preenche só o que está vazio.
UPDATE p
   SET p.NUMERO = n.NUMERO
FROM SIS.Parametro p
INNER JOIN #Numero n ON n.CHAVE = p.CHAVE
WHERE p.NUMERO = 0;

DROP TABLE IF EXISTS #Numero;

-- 4. Ninguém sem número.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), p.CHAVE), N', '), N'')
FROM SIS.Parametro p
WHERE p.NUMERO = 0;
IF @Erro <> N''
BEGIN
    SET @Erro = N'Carga_SIS_Parametro_Numero: parâmetro sem número (incluir no fim da carga): ' + @Erro;
    THROW 50001, @Erro, 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros que cada tela usa (P50b-2a)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do quadro "Parâmetros que esta tela usa" da ajuda
                (SIS.Tela_Parametro). Uma linha por tela ou ficha: o código
                curto e as chaves dos parâmetros, separadas por espaço.
                Regras:
                  - tela, ficha ou parâmetro novo: acrescentar AQUI, no mesmo
                    pacote. O teste das telas acusa a chave que está num campo
                    (data-parametro) e falta no quadro da tela;
                  - entram também os parâmetros sem campo próprio e os das
                    rotinas ligadas à tela (ex.: aviso do livro caixa);
                  - o número não é escrito aqui: vem de SIS.Parametro.NUMERO;
                  - a carga deixa a tabela igual à lista (inclui o que falta e
                    tira o que saiu) e PARA com erro se houver código de tela
                    ou parâmetro que não existe.
                No MASTER, vai depois das cargas do código das telas e do
                número dos parâmetros (montar_master, ESPECIAL 9.87).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).
    v1.1 (21/12/2026) - AM-a: FIN-0010 (Arquivo morto).
    v1.2 (21/12/2026) - AM-b: FIN-0010 com os parâmetros do menu Saídas.
    v1.3 (21/12/2026) - AM-c1: FIN-0010 com FIN_ARQ_MORTO_MAX_RETORNAR.
    v1.4 (22/12/2026) - B2b: COB-0001 (Boletos).
    v1.5 (22/12/2026) - B2c: COB-0001 com COBR_BOLETO_PDF_MAX.
    v1.6 (23/12/2026) - B3c: COB-0001 com COBR_REMESSA_HORA_LIMITE.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Uso;
SELECT DISTINCT v.CODIGO_CURTO, CAST(LTRIM(RTRIM(s.value)) AS VARCHAR(60)) AS CHAVE
INTO #Uso
FROM (VALUES
        -- Cadastros
        (CAST('CAD-0001' AS VARCHAR(10)), CAST('SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS' AS VARCHAR(MAX))),   -- Empresas
        ('CAD-0002', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da empresa
        ('CAD-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE PARCEIRO_ROTULO_PLURAL SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Parceiros
        ('CAD-0004', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE CONSULTA_TEMPO_LIMITE_SEG PARCEIRO_ROTULO SELETOR_LIMITE '
            + 'FIN_LISTA_OCULTA_SO_CONTABIL ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ficha do parceiro
        ('CAD-0006', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Centros de custo
        ('CAD-0007', 'CENTRO_ENCERRADO_BLOQUEIA SELETOR_LIMITE ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do centro de custo
        ('CAD-0008', 'FIN_PEND_SEM_NF_DIAS LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Plano de contas
        ('CAD-0009', 'CALENDARIO_ANO_INICIAL CALENDARIO_ANOS_FRENTE CALENDARIO_AVISO_ANOS CALENDARIO_AVISO_GRUPO '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Feriados
        ('CAD-0010', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Índices
        -- Cobrança
        ('COB-0001', 'COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_PDF_MAX COBR_REMESSA_HORA_LIMITE FIN_LISTA_POR_PAGINA'),   -- Boletos
        -- Financeiro
        ('FIN-0001', 'AGENDA_ATUALIZAR_MIN AGENDA_PERIODO_MAX_DIAS FIN_DOCS_AVISO_GRUPO FIN_DOCS_VALIDADE_DIAS FIN_PEND_SEM_NF_DIAS FIN_LISTA_POR_PAGINA INICIO_ANOS_PADRAO '
            + 'INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Agenda (tela inicial)
        ('FIN-0002', 'SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DIAS_FUTURO '
            + 'FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a pagar
        ('FIN-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
        ('FIN-0008', 'FIN_LIVRO_AUTO_DESDE FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CAIXA_CONTABIL FIN_LIVRO_CONFERIR_MESES '
            + 'FIN_LIVRO_CONTRAPARTIDA FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO FIN_LIVRO_CONTRAPARTIDA_TEXTO '
            + 'FIN_LIVRO_ENTREGA_DIA_LIMITE FIN_LIVRO_ENTREGA_GRUPO FIN_LIVRO_INCLUI_SO_CONTABIL FIN_LIVRO_MAX_DIAS '
            + 'FIN_LIVRO_MIGRADO_ATE FIN_LIVRO_MODO FIN_LIVRO_PLANILHA_ARQUIVO FIN_LIVRO_PLANILHA_COLUNAS '
            + 'FIN_LIVRO_SO_CENTRO_CONTABIL FIN_LIVRO_SUPRIMENTO FIN_LIVRO_SUPRIMENTO_FORMAS FIN_LIVRO_SUPRIMENTO_TEXTO'),   -- Livro caixa contábil
        ('FIN-0009', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tipos de pendência
        ('FIN-0010', 'FIN_ARQ_MORTO_MAX_EXPORTAR FIN_ARQ_MORTO_MAX_RETORNAR FIN_LISTA_POR_PAGINA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Arquivo morto
        ('FIN-0011', 'FIN_CUSTO_MAX_DIAS FIN_CUSTO_MIGRADO_ATE FIN_CUSTO_PERMUTA_CONTAS SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Custo por empresa/obra
        ('FIN-0012', 'FIN_NF_MAX_DIAS FIN_NF_MIGRADO_ATE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Notas fiscais recebidas
        ('FIN-0013', 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CASAS_FATOR '
            + 'FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Valor atualizado
        ('FIN-0014', 'FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Receitas recebidas
        ('FIN-0015', 'SELETOR_LIMITE FIN_APLIC_INTEGRACAO FIN_APLIC_PLANO_IRRF FIN_APLIC_PLANO_RENDIMENTO SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Aplicações financeiras
        -- Bancos
        ('BCO-0001', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas bancárias
        ('BCO-0002', 'SELETOR_LIMITE BANCO_SALDO_INICIAL_AVISO_GRUPO ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da conta
        ('BCO-0003', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Bancos
        ('BCO-0004', 'SELETOR_LIMITE FIN_BAIXA_DIAS_FUTURO FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_LISTA_POR_PAGINA '
            + 'FIN_TRANSF_ENTRE_EMPRESAS FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Transferências
        ('BCO-0005', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_EXTRATO_MAX_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS '
            + 'FIN_CAIXA_FECHAMENTO_TIPOS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Extrato e saldos
        ('BCO-0006', 'BANCO_CONCILIA_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_TIPOS '
            + 'FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Fechamento de caixa
        ('BCO-0007', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_CONCILIA_AUTOMATICA BANCO_CONCILIA_BAIXA_AUTO '
            + 'BANCO_CONCILIA_BAIXA_AUTO_DIAS BANCO_CONCILIA_BAIXA_AUTO_TIPOS BANCO_CONCILIA_BAIXA_DIAS '
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_EXTRATO_MAX_DIAS '
            + 'BANCO_LIQUIDACAO_TEXTOS BANCO_OFX_PREFERE_CORRENTE BANCO_OFX_TAMANHO_MAX_KB BANCO_REGRA_LANCAR_AUTOMATICO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conciliação
        -- Sistema
        ('SIS-0004', 'MODULOS_AVISO_TELAS_NOVAS MODULOS_MOTIVO_OBRIGATORIO'),   -- Módulos e telas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0014', 'EMAIL_RODAPE_CNPJ EMPRESA_COR_PRINCIPAL EMPRESA_LOGO_EMAIL SISTEMA_NOME'),   -- Comunicados
        ('SIS-0018', 'LIXEIRA_ATIVA LIXEIRA_AVISO_DIAS LIXEIRA_AVISO_GRUPO LIXEIRA_DIAS_GUARDA LIXEIRA_LIMPEZA_ATIVA'),   -- Lixeira
        ('SIS-0019', 'NOVIDADES_AVISO_ATIVO NOVIDADES_VERSOES_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS VERSAO_AVISO_EMAIL_ATIVO VERSAO_AVISO_GRUPO'),   -- Versões
        ('SIS-0020', 'BACKUP_DIAS_ALERTA_TESTE BACKUP_DIAS_MANTER BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG '
            + 'BACKUP_NUVEM_LOGS BACKUP_NUVEM_MANTER BACKUP_NUVEM_SUBPASTA BACKUP_PASTA BACKUP_PASTA_EXTERNA '
            + 'BACKUP_RESTAURACAO_MOTIVO_MINIMO EMAIL_ADMIN_ALERTA'),   -- Backups
        ('SIS-0022', 'INICIO_ANOS_PADRAO INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO ENTER_PROXIMO_CAMPO_PADRAO FONTE_TAMANHO_PADRAO '
            + 'TEMA_PADRAO')    -- Minhas preferências
     ) v (CODIGO_CURTO, CHAVES)
CROSS APPLY STRING_SPLIT(v.CHAVES, ' ') s
WHERE LTRIM(RTRIM(s.value)) <> '';

DECLARE @Erro NVARCHAR(2000) = N'';

SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), x.NOME), N', '), N'')
FROM (SELECT DISTINCT u.CODIGO_CURTO AS NOME FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO_CURTO = u.CODIGO_CURTO)
        AND NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CODIGO_CURTO = u.CODIGO_CURTO)
      UNION
      SELECT DISTINCT u.CHAVE FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = u.CHAVE)) x;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Uso;
    SET @Erro = N'Carga_SIS_Tela_Parametro: tela ou parâmetro que não existe: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

BEGIN TRANSACTION;

DELETE t
FROM SIS.Tela_Parametro t
INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO
WHERE NOT EXISTS (SELECT 1 FROM #Uso u WHERE u.CODIGO_CURTO = t.CODIGO_CURTO AND u.CHAVE = p.CHAVE);

INSERT INTO SIS.Tela_Parametro (CODIGO_CURTO, ID_PARAMETRO, USUARIO_CRIACAO)
SELECT u.CODIGO_CURTO, p.ID_PARAMETRO, N'carga P50b'
FROM #Uso u
INNER JOIN SIS.Parametro p ON p.CHAVE = u.CHAVE
WHERE NOT EXISTS (SELECT 1 FROM SIS.Tela_Parametro t WHERE t.CODIGO_CURTO = u.CODIGO_CURTO AND t.ID_PARAMETRO = p.ID_PARAMETRO);

COMMIT TRANSACTION;

DROP TABLE IF EXISTS #Uso;
GO

PRINT N'Pacote b3c concluído sem erro.';
GO

SET NOEXEC OFF;
GO
