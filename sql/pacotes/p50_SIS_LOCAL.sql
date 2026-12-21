/*******************************************************************************
  Pacote      : P50 - numero unico dos parametros (SIS.Parametro.NUMERO, Carga_SIS_Parametro_Numero, fn_SIS_Parametro_Numerar, SIS_Parametro_Listar v1.3, e-mails com o numero); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 21/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p49 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/P50_Homologacao_Numero_Parametro.sql, 04f2d_Homologacao_Parametros.sql, 02d_Homologacao_SIS.sql e os testes das telas.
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
-- Arquivo: sql/objetos/SIS/SIS.Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Parâmetros do sistema (seção 3.4 do CLAUDE.md, PADRAO_SQL
                regra 33): nada de valor de negócio fixo no código.
                - CHAVE: maiúsculas, dígitos e "_", no formato MODULO_ASSUNTO.
                - VALOR: sempre gravado no formato canônico do TIPO
                  (INTEIRO "15", DECIMAL "2.5" com ponto, DATA "2026-11-15",
                  SN "S"/"N", EMAIL um endereço só, ARQUIVO nome do arquivo
                  sem pasta (ex.: logo.png; a pasta vem de outro parâmetro),
                  COR "#RRGGBB"; vazio = não configurado).
                - VALOR_PADRAO: valor de fábrica, para "restaurar padrão".
                - EDITAVEL_ADMIN = 0: só o instalador altera (por script).
                A auditoria (antes/depois) entra com a trigger da etapa 02c.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (15/11/2026) - Tipos ARQUIVO e COR (identidade visual por cliente:
                        logomarca e cores sem mexer no sistema).
    v1.2 (25/11/2026) - Etapa 04f: NIVEL_MINIMO (1 = os dois administradores
                        alteram pela tela "Parâmetros de uso"; 2 = só o
                        administrador geral; decisão do Celso de 18/11/2026) e
                        OPCOES (valores aceitos separados por ";", ex.:
                        AVISO;BLOQUEIO;NAO; vazio = livre conforme o TIPO).
                        As duas colunas só mudam pela carga da instalação.
    v1.3 (26/11/2026) - Etapa 04f2d: MOTIVO_ALTERACAO (por que a última
                        alteração foi feita; obrigatório quando afrouxa uma
                        regra de bloqueio ou a trava de datas, sugestão (c));
                        vai para a auditoria junto com o valor.
    v1.4 (21/12/2026) - P50: NUMERO, número único e fixo do parâmetro (0 = ainda
                        sem número), dado só pela Carga_SIS_Parametro_Numero.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Parametro]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Parametro]
    (
        ID_PARAMETRO       INT            IDENTITY(1,1) NOT NULL,
        CHAVE              VARCHAR(60)    NOT NULL,
        VALOR              NVARCHAR(4000) NOT NULL CONSTRAINT DF_Parametro_VALOR           DEFAULT (N''),
        VALOR_PADRAO       NVARCHAR(4000) NOT NULL CONSTRAINT DF_Parametro_VALOR_PADRAO    DEFAULT (N''),
        TIPO               VARCHAR(10)    NOT NULL CONSTRAINT DF_Parametro_TIPO            DEFAULT ('TEXTO'),
        DESCRICAO          NVARCHAR(400)  NOT NULL CONSTRAINT DF_Parametro_DESCRICAO       DEFAULT (N''),
        ID_MODULO          INT            NOT NULL,
        EDITAVEL_ADMIN     BIT            NOT NULL CONSTRAINT DF_Parametro_EDITAVEL_ADMIN  DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Parametro_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Parametro_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Parametro        PRIMARY KEY CLUSTERED (ID_PARAMETRO),
        CONSTRAINT UQ_Parametro_CHAVE  UNIQUE (CHAVE),
        CONSTRAINT FK_Parametro_Modulo FOREIGN KEY (ID_MODULO) REFERENCES [SIS].[Modulo] (ID_MODULO),
        CONSTRAINT CK_Parametro_CHAVE  CHECK (CHAVE <> '' AND CHAVE NOT LIKE '%[^A-Z0-9_]%'),
        CONSTRAINT CK_Parametro_TIPO   CHECK (TIPO IN ('TEXTO', 'INTEIRO', 'DECIMAL', 'DATA', 'SN', 'EMAIL', 'ARQUIVO', 'COR'))
    );
END;
GO

-- Ajuste de banco criado com a v1.0 (CHECK sem ARQUIVO e COR)
IF EXISTS (SELECT 1 FROM sys.check_constraints c
           WHERE c.name = N'CK_Parametro_TIPO' AND c.parent_object_id = OBJECT_ID(N'[SIS].[Parametro]')
             AND c.definition NOT LIKE N'%ARQUIVO%')
BEGIN
    ALTER TABLE [SIS].[Parametro] DROP CONSTRAINT CK_Parametro_TIPO;
    ALTER TABLE [SIS].[Parametro] ADD CONSTRAINT CK_Parametro_TIPO CHECK (TIPO IN ('TEXTO', 'INTEIRO', 'DECIMAL', 'DATA', 'SN', 'EMAIL', 'ARQUIVO', 'COR'));
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[SIS].[Parametro]') AND i.name = N'IX_Parametro_ID_MODULO')
    CREATE NONCLUSTERED INDEX IX_Parametro_ID_MODULO ON [SIS].[Parametro] (ID_MODULO);
GO

IF COL_LENGTH(N'SIS.Parametro', N'NIVEL_MINIMO') IS NULL
    ALTER TABLE [SIS].[Parametro] ADD NIVEL_MINIMO TINYINT NOT NULL CONSTRAINT DF_Parametro_NIVEL_MINIMO DEFAULT (2)
        CONSTRAINT CK_Parametro_NIVEL_MINIMO CHECK (NIVEL_MINIMO IN (1, 2));
GO
IF COL_LENGTH(N'SIS.Parametro', N'OPCOES') IS NULL
    ALTER TABLE [SIS].[Parametro] ADD OPCOES NVARCHAR(200) NOT NULL CONSTRAINT DF_Parametro_OPCOES DEFAULT (N'');
GO
IF COL_LENGTH(N'SIS.Parametro', N'MOTIVO_ALTERACAO') IS NULL
    ALTER TABLE [SIS].[Parametro] ADD MOTIVO_ALTERACAO NVARCHAR(400) NOT NULL CONSTRAINT DF_Parametro_MOTIVO_ALTERACAO DEFAULT (N'');
GO
IF COL_LENGTH(N'SIS.Parametro', N'NUMERO') IS NULL
    ALTER TABLE [SIS].[Parametro] ADD NUMERO INT NOT NULL CONSTRAINT DF_Parametro_NUMERO DEFAULT (0)
        CONSTRAINT CK_Parametro_NUMERO CHECK (NUMERO >= 0);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[SIS].[Parametro]') AND i.name = N'UX_Parametro_NUMERO')
    CREATE UNIQUE NONCLUSTERED INDEX UX_Parametro_NUMERO ON [SIS].[Parametro] (NUMERO) WHERE NUMERO > 0;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Parametro_Numerar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Parametro_Numerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Põe o número único (P50) na frente de cada parâmetro citado num
                texto: "parâmetro LIXEIRA_AVISO_DIAS" vira "parâmetro
                nº 163 – LIXEIRA_AVISO_DIAS". Usada nos e-mails (dicas de
                configuração e avisos), para ninguém escrever o número à mão.
                Só troca a palavra inteira, em maiúsculas, igual ao nome do
                parâmetro (pode ter pontuação ou parêntese colado). Passar
                texto puro, sem HTML colado no nome. Nunca NULL.

  Changelog:
    v1.0 (21/12/2026) - Criação (P50).

  Homologação:
    -- SELECT SIS.fn_SIS_Parametro_Numerar(N'Quem recebe: parâmetro LIXEIRA_AVISO_GRUPO (Sistema).');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Parametro_Numerar] (@Texto NVARCHAR(MAX))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @Saida NVARCHAR(MAX) = N'';

    IF ISNULL(@Texto, N'') = N'' RETURN N'';

    SELECT @Saida = STRING_AGG(CONVERT(NVARCHAR(MAX),
                        CASE WHEN p.NUMERO IS NULL THEN s.value
                             ELSE REPLACE(s.value, t.PALAVRA, N'nº ' + CONVERT(NVARCHAR(10), p.NUMERO) + N' – ' + t.PALAVRA) END), N' ')
                    WITHIN GROUP (ORDER BY s.ordinal)
    FROM STRING_SPLIT(@Texto, N' ', 1) s
    CROSS APPLY (SELECT TRIM(N'.,;:()"' FROM s.value) AS PALAVRA) t
    LEFT JOIN SIS.Parametro p WITH (NOLOCK)
           ON p.CHAVE = CONVERT(VARCHAR(60), LEFT(t.PALAVRA, 60))
          AND t.PALAVRA = CONVERT(NVARCHAR(60), p.CHAVE) COLLATE Latin1_General_BIN2
          AND p.NUMERO > 0;

    RETURN ISNULL(@Saida, N'');
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Email_Aviso_Teste.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Email_Aviso_Teste]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026
  Descrição   : Quadro em HTML que vai no topo de todo e-mail desviado pelo
                modo teste (banco _LOCAL ou AMBIENTE = TESTE): avisa que é
                teste e mostra para quem o e-mail iria em produção. Texto do
                destinatário escapado (fn_SIS_Texto_HTML). Estilo inline
                (e-mail não usa folha de estilo). Nunca NULL.
                No AMBIENTE = TESTE com AMBIENTE_TESTE_DICAS = S, acrescenta
                as dicas de configuração do tipo e as que valem para todos
                (SIS.Email_Tipo_Dica). Usada só pelo SIS_Email_Enfileirar.

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28b1).
    v1.1 (28/11/2026) - Etapa P28b2: dicas de configuração do tipo de e-mail.
    v1.2 (21/12/2026) - P50: as dicas citam o número de cada parâmetro.

  Homologação:
    -- SELECT SIS.fn_SIS_Email_Aviso_Teste(N'a@b.com.br', 'COMUNICADO', 'VERSAO_AVISO');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Email_Aviso_Teste] (@ParaOriginal NVARCHAR(4000), @Tipo VARCHAR(30), @Grupo VARCHAR(30))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @Ambiente NVARCHAR(20) = UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N''))));
    DECLARE @Onde     NVARCHAR(200) = CASE WHEN @Ambiente = N'TESTE' THEN N'ambiente de teste (homologação)' ELSE N'banco de desenvolvimento' END;
    DECLARE @Dicas    NVARCHAR(MAX) = N'';

    IF @Ambiente = N'TESTE' AND SIS.fn_SIS_Parametro_SN('AMBIENTE_TESTE_DICAS') = 1
        SELECT @Dicas = ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), N'<li>' + SIS.fn_SIS_Texto_HTML(SIS.fn_SIS_Parametro_Numerar(LTRIM(RTRIM(x.value)))) + N'</li>'), N'')
                               WITHIN GROUP (ORDER BY CASE WHEN d.TIPO = '*' THEN 1 ELSE 0 END, x.ordinal), N'')
        FROM SIS.Email_Tipo_Dica d
        CROSS APPLY STRING_SPLIT(d.DICAS, N'|', 1) x
        WHERE d.ATIVO = 1 AND d.TIPO IN ('*', UPPER(ISNULL(@Tipo, ''))) AND LTRIM(RTRIM(x.value)) <> N'';

    RETURN CONVERT(NVARCHAR(MAX), N'<div style="border:2px solid #B7791F;background:#FFF8E1;color:#5C3D00;padding:10px 14px;margin:0 0 16px 0;font-family:Arial,Helvetica,sans-serif;font-size:13px;line-height:1.5">')
         + N'<b>E-MAIL DE TESTE</b> do ' + SIS.fn_SIS_Texto_HTML(ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'sistema')) + N' (' + @Onde + N'). Nada aqui tem valor oficial.<br>'
         + N'Em produção iria para: <b>' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(@ParaOriginal, N''), N'(sem destinatário)')) + N'</b><br>'
         + N'Tipo do e-mail: ' + SIS.fn_SIS_Texto_HTML(ISNULL(@Tipo, '')) + CASE WHEN ISNULL(@Grupo, '') <> '' THEN N' · grupo de e-mail: ' + SIS.fn_SIS_Texto_HTML(@Grupo) ELSE N'' END
         + CASE WHEN @Dicas <> N'' THEN N'<div style="margin-top:8px"><b>Dicas: o que pode ser configurado neste e-mail</b><ul style="margin:4px 0 0 18px;padding:0">' + @Dicas + N'</ul></div>' ELSE N'' END
         + N'</div>';
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Parametro_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Parametro_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Lista dos parâmetros para a tela do administrador, com o módulo
                de cada um. Filtros opcionais: módulo e texto (procura na chave
                e na descrição). Os não editáveis (EDITAVEL_ADMIN = 0) também
                aparecem, só para consulta.
                Padrão "Listar": THROW 50001 com mensagem amigável em erro.
                Permissão: SIS_PARAMETRO / VER.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (15/11/2026) - Etapa 02b: recebe @IdUsuario e confere a permissão
                        SIS_PARAMETRO / VER.
    v1.2 (25/11/2026) - Etapa 04f: @SoUso = 1 (tela "Parâmetros de uso"):
                        administrador (nível 1 ou 2) com VER em
                        SIS_PARAMETRO_USO vê só os de NIVEL_MINIMO 1. Sem
                        SIS_PARAMETRO (exclusivo do geral), também só os de uso.
                        Devolve NIVEL_MINIMO e OPCOES.
    v1.3 (21/12/2026) - P50: devolve NUMERO (número único do parâmetro); lista
                        na ordem do módulo e do número; @Texto só com
                        algarismos também acha pelo número.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Parametro_Listar @IdUsuario = 2;
    -- EXEC SIS.SIS_Parametro_Listar @IdUsuario = 2, @Texto = N'senha';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Parametro_Listar]
    @IdUsuario INT,
    @IdModulo  INT            = NULL,
    @Texto     NVARCHAR(100)  = NULL,
    @SoUso     BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Parametro_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @VeTodos    BIT           = 0;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_PARAMETRO', 'VER') = 1 AND ISNULL(@SoUso, 0) = 0
            SET @VeTodos = 1;
        IF @VeTodos = 0
           AND (SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_PARAMETRO_USO', 'VER') = 0 OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1)
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_PARAMETRO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os parâmetros.', 1;

        SET @EtapaAtual = 'Consulta';
        SET @Texto = NULLIF(LTRIM(RTRIM(@Texto)), N'');

        SELECT p.ID_PARAMETRO,
               p.NUMERO,
               p.CHAVE,
               p.VALOR,
               p.VALOR_PADRAO,
               p.TIPO,
               p.DESCRICAO,
               p.ID_MODULO,
               m.CODIGO                         AS MODULO_CODIGO,
               m.NOME                           AS MODULO_NOME,
               p.EDITAVEL_ADMIN,
               p.NIVEL_MINIMO,
               p.OPCOES,
               p.DT_ALTERACAO,
               ISNULL(p.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM SIS.Parametro p WITH (NOLOCK)
        INNER JOIN SIS.Modulo m WITH (NOLOCK) ON m.ID_MODULO = p.ID_MODULO
        WHERE (@IdModulo IS NULL OR p.ID_MODULO = @IdModulo)
          AND (@VeTodos = 1 OR p.NIVEL_MINIMO = 1)
          AND (@Texto IS NULL OR p.CHAVE LIKE N'%' + @Texto + N'%' OR p.DESCRICAO LIKE N'%' + @Texto + N'%'
               OR (p.NUMERO > 0 AND p.NUMERO = TRY_CONVERT(INT, @Texto)))
        ORDER BY m.ORDEM_MENU, CASE WHEN p.NUMERO = 0 THEN 1 ELSE 0 END, p.NUMERO, p.CHAVE
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os parâmetros. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Calendario_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Calendario_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Rotina agendada CALENDARIO_ESTENDER (todo dia 1º do mês; P01b,
                aprovado pelo Celso em 05/12/2026): (1) refaz o SIS.Calendario,
                que assim anda sozinho um ano a cada virada de ano (faixa = ano
                atual + CALENDARIO_ANOS_FRENTE); (2) se a geração falhar ou a
                faixa ficar com menos de CALENDARIO_AVISO_ANOS anos à frente,
                manda um e-mail de ALERTA para o grupo do parâmetro
                CALENDARIO_AVISO_GRUPO (fábrica: SISTEMA_AVISO = administração
                da CMJ e o Celso), no máximo um por mês. Blocos independentes
                (regra 13): o aviso sai mesmo se a geração falhar; no fim
                relança erro agregado para o agendador marcar a rotina com erro.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01b).
    v1.1 (21/12/2026) - P50: o e-mail cita o número do parâmetro.

  Homologação:
    -- EXEC SIS.SIS_Calendario_Processar @bRunLocal = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Calendario_Processar]
    @bRunLocal  BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    -- Sem XACT_ABORT: blocos independentes (regras 2 e 13).
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Calendario_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Geração';
    DECLARE @Falhou     BIT           = 0;
    DECLARE @Qtd        INT           = 0;
    DECLARE @Fim        DATE;
    DECLARE @Minimo     INT, @Frente INT;
    DECLARE @Grupo      VARCHAR(30), @Para NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;
    DECLARE @Texto      NVARCHAR(MAX);
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');

    -- 1) Geração (estende a faixa)
    BEGIN TRY
        EXEC SIS.SIS_Calendario_Gerar @QtdAlterados = @Qtd OUTPUT;
    END TRY
    BEGIN CATCH
        SET @Falhou = 1;   -- o erro já foi registrado em SIS.Log_Erro pela geração
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    END CATCH;

    -- 2) Aviso
    BEGIN TRY
        SET @EtapaAtual = 'Aviso';
        SET @Minimo = SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_AVISO_ANOS');
        SELECT @Fim = MAX(c.DT) FROM SIS.Calendario c;
        SET @Frente = ISNULL(YEAR(@Fim) - YEAR(SYSDATETIME()), 0);

        IF @Falhou = 1 OR @Fim IS NULL OR (@Minimo > 0 AND @Frente < @Minimo)
        BEGIN
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('CALENDARIO_AVISO_GRUPO'), N''))));
            SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;

            IF @Para = N''
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso do calendário não enviado: o grupo de e-mail do parâmetro CALENDARIO_AVISO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());

            IF @Para <> N''
            BEGIN
                SET @Texto = CASE WHEN @Falhou = 1
                                  THEN N'<p>A rotina mensal <b>Calendário: estender</b> <b>falhou</b> ao refazer o calendário de dias úteis. O erro está em <b>Sistema › Log de erros</b>.</p>'
                                  ELSE N'' END
                           + N'<p>O calendário de dias úteis pronto vai '
                           + CASE WHEN @Fim IS NULL THEN N'<b>vazio</b>' ELSE N'só até <b>' + CONVERT(NVARCHAR(10), @Fim, 103) + N'</b> (' + CAST(@Frente AS NVARCHAR(5)) + N' ano(s) à frente)' END
                           + N'. O mínimo combinado é de ' + CAST(@Minimo AS NVARCHAR(5)) + N' anos (' + SIS.fn_SIS_Parametro_Numerar(N'parâmetro CALENDARIO_AVISO_ANOS') + N').</p>'
                           + N'<p><b>Nada parou:</b> as datas fora do calendário pronto continuam certas, só são calculadas na hora (um pouco mais devagar).</p>'
                           + N'<p>O que fazer: abra <b>Cadastros › Feriados</b> e clique em <b>Refazer calendário</b>. Se o aviso voltar, confira a rotina '
                           + N'<b>Calendário: estender</b> (agenda das rotinas) e o log de erros.</p>';
                SET @Corpo = SIS.fn_SIS_Email_HTML(N'Calendário de dias úteis precisa de atenção', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
                SET @Assunto = LEFT(@Sistema + N' - Calendário de dias úteis precisa de atenção', 400);
                SET @Chave = N'CALENDARIO_AVISO_' + CONVERT(NVARCHAR(6), SYSDATETIME(), 112)
                           + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;

                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'CALENDARIO_AVISO',
                     @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
            END;
        END;
    END TRY
    BEGIN CATCH
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Falhou = 1;
    END CATCH;

    IF @Falhou = 1
        THROW 50002, N'Rotina do calendário terminou com falha (ver o log de erros).', 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Entrega_Conferir_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Entrega_Conferir_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Rotina agendada LIVRO_ENTREGA_CONFERIR (todo dia; P33b2,
                sugestão aprovada pelo Celso em 06/12/2026): refaz a assinatura
                das entregas ativas do livro caixa dos últimos
                FIN_LIVRO_CONFERIR_MESES meses (com as regras gravadas em cada
                uma) que ainda não foram avisadas; as que mudaram depois de
                entregues vão num e-mail de ALERTA para o grupo
                FIN_LIVRO_AVISO_GRUPO (fábrica SISTEMA_AVISO: administradora e
                administrador geral, regra do Celso de 05/12/2026), com o que
                mudou (linhas e saldo final). Cada entrega é avisada uma vez
                (DT_AVISO_DESATUALIZADA); em modo teste (@bRunLocal = 1)
                avisa mas não marca (regra 36). Sem nada mudado, não manda nada.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
    v1.1 (08/12/2026) - P02f5: aviso do livro do mês anterior ainda não entregue, no dia
                        FIN_LIVRO_ENTREGA_DIA_LIMITE (padrão 7; 0 = não avisa), só empresas com
                        LIVRO_CONTABIL = 1 (entrega ENTREGUE da empresa ou de todas cobrindo o mês).
    v1.2 (21/12/2026) - P50: o e-mail cita o número do parâmetro.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Entrega_Conferir_Processar @bRunLocal = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Entrega_Conferir_Processar]
    @bRunLocal  BIT  = NULL,
    @Hoje       DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);
    SET @Hoje      = ISNULL(@Hoje, CAST(SYSDATETIME() AS DATE));

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Livro_Entrega_Conferir_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Conferência';
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @Meses      INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_CONFERIR_MESES'), 12);
    DECLARE @Grupo VARCHAR(30), @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;
    DECLARE @Qtd INT = 0;

    DROP TABLE IF EXISTS #Mudou;

    BEGIN TRY
        SELECT e.ID_LIVRO_ENTREGA, e.ID_EMPRESA,
               CAST(CASE WHEN e.ID_EMPRESA IS NULL THEN N'Todas as empresas' ELSE ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL) END AS NVARCHAR(120)) AS EMPRESA,
               e.DT_DE, e.DT_ATE, e.DT_HORA_ENTREGA, e.DESTINATARIO, e.EMAIL_DESTINO,
               e.QTD_LINHAS, e.SALDO_FINAL, a.QTD_LINHAS AS QTD_ATUAL, a.SALDO_FINAL AS SALDO_ATUAL
        INTO #Mudou
        FROM FIN.Livro_Entrega e
        LEFT JOIN CAD.Empresa em ON em.ID_EMPRESA = e.ID_EMPRESA
        CROSS APPLY FIN.fn_FIN_Livro_Assinatura(e.ID_EMPRESA, e.DT_DE, e.DT_ATE, e.MODO, e.CAIXA_CONTABIL, e.SO_CENTRO_CONTABIL, e.INCLUI_SO_CONTABIL) a
        WHERE e.SITUACAO = 'ENTREGUE'
          AND e.DT_AVISO_DESATUALIZADA IS NULL
          AND e.DT_ATE >= DATEADD(MONTH, -@Meses, @Hoje)
          AND a.ASSINATURA <> e.ASSINATURA;
        SET @Qtd = @@ROWCOUNT;

        IF @Qtd > 0
        BEGIN
            SET @EtapaAtual = 'Aviso';
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_AVISO_GRUPO'), N''))));
            SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;

            IF @Para = N''
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso de livro caixa desatualizado não enviado: o grupo de e-mail do parâmetro FIN_LIVRO_AVISO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
            ELSE
            BEGIN
                SET @Texto = N'<p><b>' + CAST(@Qtd AS NVARCHAR(10)) + N' entrega(s) do livro caixa contábil</b> tiveram lançamentos alterados depois de entregues '
                           + N'(baixa, estorno, valor, data, conta, plano ou histórico do período, ou de antes dele, que muda o saldo anterior). '
                           + N'A contabilidade está com um livro que não bate mais com o sistema:</p>'
                           + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Empresa</th><th>Período</th><th>Entregue em</th><th>Para</th>'
                           + N'<th>Linhas (entregue / hoje)</th><th>Saldo final (entregue / hoje)</th></tr>'
                           + (SELECT STRING_AGG(CAST(N'<tr><td>' + SIS.fn_SIS_Texto_HTML(m.EMPRESA) + N'</td><td>' + CONVERT(NVARCHAR(10), m.DT_DE, 103) + N' a ' + CONVERT(NVARCHAR(10), m.DT_ATE, 103)
                                                + N'</td><td>' + CONVERT(NVARCHAR(16), m.DT_HORA_ENTREGA, 103) + N' ' + LEFT(CONVERT(NVARCHAR(8), m.DT_HORA_ENTREGA, 108), 5)
                                                + N'</td><td>' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(m.DESTINATARIO, N''), m.EMAIL_DESTINO))
                                                + N'</td><td align="right">' + CAST(m.QTD_LINHAS AS NVARCHAR(10)) + N' / ' + CAST(m.QTD_ATUAL AS NVARCHAR(10))
                                                + N'</td><td align="right">' + FORMAT(m.SALDO_FINAL, 'N2', 'pt-BR') + N' / ' + FORMAT(m.SALDO_ATUAL, 'N2', 'pt-BR') + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                                     WITHIN GROUP (ORDER BY m.DT_ATE, m.EMPRESA)
                              FROM #Mudou m)
                           + N'</table><p>O que fazer: confira em <b>Financeiro › Livro caixa contábil</b> (aba Entregas) e, se for o caso, '
                           + N'gere de novo e reenvie o livro do período ao contador. Cada entrega é avisada uma vez só.</p>';
                SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Livro caixa contábil mudou depois de entregue', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
                SET @Assunto = LEFT(@Sistema + N' - Livro caixa contábil mudou depois de entregue (' + CAST(@Qtd AS NVARCHAR(10)) + N')', 400);
                SET @Chave   = N'LIVRO_ENTREGA_' + CONVERT(NVARCHAR(8), @Hoje, 112)
                             + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'LIVRO_ENTREGA_AVISO',
                     @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;

                IF @bRunLocal = 0
                    UPDATE e SET e.DT_AVISO_DESATUALIZADA = SYSDATETIME()
                    FROM FIN.Livro_Entrega e INNER JOIN #Mudou m ON m.ID_LIVRO_ENTREGA = e.ID_LIVRO_ENTREGA
                    WHERE e.DT_AVISO_DESATUALIZADA IS NULL;
            END;
        END;

        -- P02f5: livro do mês anterior ainda não entregue, no dia limite (uma vez: a rotina roda uma vez por dia)
        SET @EtapaAtual = 'Pendentes';
        DECLARE @DiaLimite INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_ENTREGA_DIA_LIMITE'), 7);
        DECLARE @MesDe DATE = DATEADD(MONTH, -1, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1));
        DECLARE @MesAte DATE = EOMONTH(@MesDe);
        DECLARE @Pendentes NVARCHAR(MAX);
        IF @DiaLimite > 0 AND DAY(@Hoje) = @DiaLimite
        BEGIN
            SELECT @Pendentes = STRING_AGG(CAST(N'<li>' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL)) + N'</li>' AS NVARCHAR(MAX)), N'')
                                WITHIN GROUP (ORDER BY ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL))
            FROM CAD.Empresa em
            WHERE em.ATIVO = 1 AND em.LIVRO_CONTABIL = 1
              AND NOT EXISTS (SELECT 1 FROM FIN.Livro_Entrega e
                              WHERE e.SITUACAO = 'ENTREGUE' AND (e.ID_EMPRESA = em.ID_EMPRESA OR e.ID_EMPRESA IS NULL)
                                AND e.DT_DE <= @MesDe AND e.DT_ATE >= @MesAte);
            IF @Pendentes IS NOT NULL
            BEGIN
                SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_AVISO_GRUPO'), N''))));
                SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;
                IF @Para = N''
                    INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                    VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso de livro caixa não entregue não enviado: o grupo de e-mail do parâmetro FIN_LIVRO_AVISO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
                ELSE
                BEGIN
                    SET @Texto = N'<p>Hoje é dia ' + CAST(@DiaLimite AS NVARCHAR(2)) + N' e o <b>livro caixa contábil de '
                               + RIGHT(CONVERT(NVARCHAR(10), @MesDe, 103), 7) + N'</b> ainda não foi registrado como entregue ao contador para:</p><ul>'
                               + @Pendentes + N'</ul><p>O que fazer: em <b>Financeiro › Livro caixa contábil</b>, mostre o mês, confira e use a aba '
                               + N'<b>Entregas › Registrar / enviar ao contador</b> (em mãos ou por e-mail). O dia do aviso fica no ' + SIS.fn_SIS_Parametro_Numerar(N'parâmetro FIN_LIVRO_ENTREGA_DIA_LIMITE') + N'.</p>';
                    SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Livro caixa contábil ainda não entregue', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
                    SET @Assunto = LEFT(@Sistema + N' - Livro caixa de ' + RIGHT(CONVERT(NVARCHAR(10), @MesDe, 103), 7) + N' ainda não entregue', 400);
                    SET @Chave   = N'LIVRO_PENDENTE_' + CONVERT(NVARCHAR(6), @MesDe, 112)
                                 + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
                    EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'LIVRO_ENTREGA_AVISO',
                         @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
                END;
            END;
        END;

        DROP TABLE IF EXISTS #Mudou;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Mudou;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do SIS
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas de configuração e
                segurança do SIS, gerando cada trigger com
                SIS.SIS_Auditoria_Trigger_Gerar (@Criar = 1). Pode rodar de
                novo: recria as triggers com a estrutura atual das tabelas.
                No MASTER fica na parte 8 (triggers). Cada etapa seguinte
                acrescenta aqui (ou na carga do seu bloco) as suas tabelas.
                Não auditadas (são registros, não cadastros): Log_Erro,
                Log_Passo, Login_Log, Sessao, Lote e a própria Auditoria.
                SIS.Usuario: não registra contador de tentativas nem último
                login (mudam a cada acesso); hash e salt da senha saem "***".

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (16/11/2026) - Etapa 02d: grupos de e-mail, rotinas (sem as colunas
                        de execução) e comandos. Filas e logs não são
                        auditados (têm histórico próprio).
    v1.2 (22/11/2026) - Etapa 04b (P20): SIS.Lixeira e SIS.Tabela_Config.
    v1.3 (05/12/2026) - P30: SIS.Modulo_Dependencia; SIS.Modulo, SIS.Item e
                        SIS.Usuario regeradas com as colunas novas
                        (habilitação, só teste, usuário de teste).
    v1.4 (05/12/2026) - P01: SIS.Feriado (o SIS.Calendario não é auditado:
                        é refeito a partir dos feriados).
    v1.5 (21/12/2026) - P50: SIS.Parametro ignora NUMERO (fixo, dado só pela
                        carga; não é alteração de ninguém).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Parametro',         @Criar = 1,
     @CamposIgnorados = N'NUMERO';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Modulo',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Item',              @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Acao',              @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Item_Acao',         @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Perfil',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Perfil_Permissao',  @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Usuario',           @Criar = 1,
     @CamposIgnorados = N'TENTATIVAS_ERRADAS,DT_ULTIMO_LOGIN', @CamposSigilosos = N'SENHA_HASH,SENHA_SALT';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Usuario_Permissao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Licenca',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Licenca_Empresa',   @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Anexo_Tipo',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Anexo',             @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Grupo_Email',       @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Grupo_Email_Destinatario', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Rotina',            @Criar = 1,
     @CamposIgnorados = N'PROXIMA_EXECUCAO,SOLICITADA_POR,EM_EXECUCAO,DT_INICIO_EXECUCAO,ULTIMA_EXECUCAO,ULTIMO_RESULTADO,ULTIMA_MENSAGEM';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Comando',           @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Lixeira',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Tabela_Config',     @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Modulo_Dependencia', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Feriado',          @Criar = 1;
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
        ('VERSAO_AVISO_GRUPO', 188)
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

PRINT N'Pacote p50 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
