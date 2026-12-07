/*******************************************************************************
  Pacote      : P36 - Enter passa para o proximo campo: preferencia ENTER_PROXIMO_CAMPO (grupo Digitacao) e parametro ENTER_PROXIMO_CAMPO_PADRAO = S; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 07/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes anteriores ja rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : nada (o Enter e da tela; conferido pelos testes das telas, secao 25).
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
-- Arquivo: sql/objetos/SIS/Carga_SIS_Preferencia.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Preferencia] e dos parâmetros dos padrões
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Preferências que cada usuário escolhe para si (P03 tela
                inicial e P06 tema, aprovados pelo Celso em 27/11/2026, etapa
                04h) e os parâmetros com o padrão de cada uma (nível 1: os dois
                administradores mudam pela tela Parâmetros de uso). Também o
                período máximo da agenda (AGENDA_PERIODO_MAX_DIAS) e de quanto
                em quanto tempo a tela inicial se atualiza sozinha
                (AGENDA_ATUALIZAR_MIN).
                Parâmetros: só insere o que falta (regra 39); NIVEL_MINIMO,
                OPCOES e DESCRICAO são da instalação e são acertados sempre.
                Catálogo: insere o que falta e acerta nome, descrição, grupo,
                tipo, opções, faixa e ordem (é da instalação, nunca do
                usuário); as escolhas dos usuários ficam intocadas.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04h1).
    v1.1 (27/11/2026) - AGENDA_ATUALIZAR_MIN (sugestão aprovada na 04h2).
    v1.2 (27/11/2026) - FONTE_TAMANHO e FONTE_TAMANHO_PADRAO (tamanho das letras
                        em todas as telas; pedido do Celso, 04h2e).
    v1.3 (06/12/2026) - P02e2: INICIO_INCLUI_PROJECAO (mostrar na tela inicial
                        os meses ainda não gerados das ocorrências mensais
                        como projeção; padrão S, pedido P03 do Celso).
    v1.4 (07/12/2026) - P36: ENTER_PROXIMO_CAMPO (Enter passa para o próximo
                        campo em todas as telas; padrão S, aprovado pelo Celso)
                        e ENTER_PROXIMO_CAMPO_PADRAO; grupo "Digitação".
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;
CREATE TABLE #CargaParametro
(
    CHAVE      VARCHAR(60)    NOT NULL,
    VALOR      NVARCHAR(400)  NOT NULL,
    TIPO       VARCHAR(10)    NOT NULL,
    DESCRICAO  NVARCHAR(400)  NOT NULL,
    MODULO     VARCHAR(10)    NOT NULL,
    OPCOES     NVARCHAR(400)  NOT NULL
);

INSERT INTO #CargaParametro (CHAVE, VALOR, TIPO, DESCRICAO, MODULO, OPCOES)
VALUES
    ('INICIO_VISAO_PADRAO', N'CALENDARIO', 'TEXTO',
     N'Tela inicial: como abre para quem não escolheu nas Preferências (lista dos lançamentos ou calendário).', 'FIN', N'CALENDARIO;LISTA'),
    ('INICIO_PERIODO_PADRAO', N'MES', 'TEXTO',
     N'Tela inicial: período que abre para quem não escolheu nas Preferências.', 'FIN', N'SEMANA;QUINZENA;MES;BIMESTRE;TRIMESTRE;QUADRIMESTRE;ANO;ANOS'),
    ('INICIO_ANOS_PADRAO', N'2', 'INTEIRO',
     N'Tela inicial: quantos anos mostra quando o período é "Vários anos" (de 2 a 10).', 'FIN', N''),
    ('INICIO_INCLUI_REALIZADO_PADRAO', N'N', 'SN',
     N'Tela inicial: além do que está em aberto, mostra também o que já foi pago ou recebido (pelo vencimento).', 'FIN', N''),
    ('INICIO_SALDO_ACUMULADO_PADRAO', N'S', 'SN',
     N'Tela inicial: mostra o saldo previsto acumulado (saldo de hoje nas contas mais o que vence até cada dia). Só para quem pode ver os totais.', 'FIN', N''),
    ('INICIO_INCLUI_PROJECAO_PADRAO', N'S', 'SN',
     N'Tela inicial: os meses das ocorrências mensais ainda não gerados entram como projeção (linha travada, cor própria) nos totais, no saldo previsto e na lista.', 'FIN', N''),
    ('AGENDA_PERIODO_MAX_DIAS', N'3700', 'INTEIRO',
     N'Tela inicial: período mais longo que a agenda aceita, em dias (3700 = cerca de 10 anos).', 'FIN', N''),
    ('AGENDA_ATUALIZAR_MIN', N'5', 'INTEIRO',
     N'Tela inicial: de quantos em quantos minutos ela se atualiza sozinha enquanto está aberta (0 = não atualiza sozinha).', 'FIN', N''),
    ('TEMA_PADRAO', N'SISTEMA', 'TEXTO',
     N'Tema das telas para quem não escolheu nas Preferências: seguir o Windows (claro ou escuro), sempre claro ou sempre escuro.', 'SIS', N'SISTEMA;CLARO;ESCURO'),
    ('FONTE_TAMANHO_PADRAO', N'NORMAL', 'TEXTO',
     N'Tamanho das letras das telas para quem não escolheu nas Preferências.', 'SIS', N'PEQUENA;NORMAL;GRANDE;MUITO_GRANDE'),
    ('ENTER_PROXIMO_CAMPO_PADRAO', N'S', 'SN',
     N'Digitação: o Enter passa para o próximo campo (como o Tab) nas fichas e janelas de digitação, para quem não escolheu nas Preferências. No último campo vai ao botão Gravar, sem gravar.', 'SIS', N'');

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, 1, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = c.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = 1, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> 1 OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

DROP TABLE IF EXISTS #CargaParametro;
GO

DROP TABLE IF EXISTS #CargaPreferencia;
CREATE TABLE #CargaPreferencia
(
    CODIGO           VARCHAR(40)    NOT NULL,
    NOME             NVARCHAR(80)   NOT NULL,
    DESCRICAO        NVARCHAR(400)  NOT NULL,
    GRUPO            NVARCHAR(60)   NOT NULL,
    TIPO             VARCHAR(10)    NOT NULL,
    OPCOES           NVARCHAR(400)  NOT NULL,
    VALOR_MINIMO     INT            NULL,
    VALOR_MAXIMO     INT            NULL,
    CHAVE_PARAMETRO  VARCHAR(60)    NOT NULL,
    ORDEM            SMALLINT       NOT NULL
);

INSERT INTO #CargaPreferencia (CODIGO, NOME, DESCRICAO, GRUPO, TIPO, OPCOES, VALOR_MINIMO, VALOR_MAXIMO, CHAVE_PARAMETRO, ORDEM)
VALUES
    ('INICIO_VISAO', N'Abrir a tela inicial em', N'Lista dos lançamentos, linha a linha, ou calendário com os totais de cada dia ou mês.',
     N'Tela inicial', 'TEXTO', N'CALENDARIO;LISTA', NULL, NULL, 'INICIO_VISAO_PADRAO', 10),
    ('INICIO_PERIODO', N'Período ao abrir', N'Período que a tela inicial mostra ao abrir. Dá para trocar na hora, na própria tela.',
     N'Tela inicial', 'TEXTO', N'SEMANA;QUINZENA;MES;BIMESTRE;TRIMESTRE;QUADRIMESTRE;ANO;ANOS', NULL, NULL, 'INICIO_PERIODO_PADRAO', 20),
    ('INICIO_ANOS', N'Quantos anos em "Vários anos"', N'Usado quando o período é "Vários anos".',
     N'Tela inicial', 'INTEIRO', N'', 2, 10, 'INICIO_ANOS_PADRAO', 30),
    ('INICIO_INCLUI_REALIZADO', N'Mostrar também o que já foi pago ou recebido', N'Sem esta opção, a agenda mostra só o que está em aberto (o saldo de cada parcela).',
     N'Tela inicial', 'SN', N'', NULL, NULL, 'INICIO_INCLUI_REALIZADO_PADRAO', 40),
    ('INICIO_SALDO_ACUMULADO', N'Mostrar o saldo previsto acumulado', N'Saldo de hoje nas contas mais o que vence até cada dia. Aparece só para quem pode ver os totais.',
     N'Tela inicial', 'SN', N'', NULL, NULL, 'INICIO_SALDO_ACUMULADO_PADRAO', 50),
    ('INICIO_INCLUI_PROJECAO', N'Mostrar a projeção das ocorrências mensais', N'Os meses das contas que se repetem (energia, internet, aluguel...) ainda não lançados aparecem como previsão, travados e com cor própria, e entram nos totais.',
     N'Tela inicial', 'SN', N'', NULL, NULL, 'INICIO_INCLUI_PROJECAO_PADRAO', 45),
    ('TEMA', N'Tema das telas', N'Seguir o Windows (claro ou escuro), sempre claro ou sempre escuro.',
     N'Aparência', 'TEXTO', N'SISTEMA;CLARO;ESCURO', NULL, NULL, 'TEMA_PADRAO', 10),
    ('FONTE_TAMANHO', N'Tamanho das letras', N'Aumenta ou diminui as letras (e o resto da tela junto) em todas as telas do sistema, só para você.',
     N'Aparência', 'TEXTO', N'PEQUENA;NORMAL;GRANDE;MUITO_GRANDE', NULL, NULL, 'FONTE_TAMANHO_PADRAO', 20),
    ('ENTER_PROXIMO_CAMPO', N'Enter passa para o próximo campo', N'Nas fichas e janelas de digitação, o Enter vai para o próximo campo, como o Tab. No último campo, vai para o botão Gravar (um segundo Enter grava, com a confirmação de sempre). Na Observação, o Enter continua mudando de linha.',
     N'Digitação', 'SN', N'', NULL, NULL, 'ENTER_PROXIMO_CAMPO_PADRAO', 10);

INSERT INTO SIS.Preferencia (CODIGO, NOME, DESCRICAO, GRUPO, TIPO, OPCOES, VALOR_MINIMO, VALOR_MAXIMO, CHAVE_PARAMETRO, ORDEM, USUARIO_CRIACAO)
SELECT c.CODIGO, c.NOME, c.DESCRICAO, c.GRUPO, c.TIPO, c.OPCOES, c.VALOR_MINIMO, c.VALOR_MAXIMO, c.CHAVE_PARAMETRO, c.ORDEM, N'instalacao'
FROM #CargaPreferencia c
WHERE NOT EXISTS (SELECT 1 FROM SIS.Preferencia p WHERE p.CODIGO = c.CODIGO);

UPDATE p
   SET p.NOME = c.NOME, p.DESCRICAO = c.DESCRICAO, p.GRUPO = c.GRUPO, p.TIPO = c.TIPO, p.OPCOES = c.OPCOES,
       p.VALOR_MINIMO = c.VALOR_MINIMO, p.VALOR_MAXIMO = c.VALOR_MAXIMO, p.CHAVE_PARAMETRO = c.CHAVE_PARAMETRO, p.ORDEM = c.ORDEM,
       p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Preferencia p
INNER JOIN #CargaPreferencia c ON c.CODIGO = p.CODIGO
WHERE p.NOME <> c.NOME OR p.DESCRICAO <> c.DESCRICAO OR p.GRUPO <> c.GRUPO OR p.TIPO <> c.TIPO OR p.OPCOES <> c.OPCOES
   OR ISNULL(p.VALOR_MINIMO, -1) <> ISNULL(c.VALOR_MINIMO, -1) OR ISNULL(p.VALOR_MAXIMO, -1) <> ISNULL(c.VALOR_MAXIMO, -1)
   OR p.CHAVE_PARAMETRO <> c.CHAVE_PARAMETRO OR p.ORDEM <> c.ORDEM;

DROP TABLE IF EXISTS #CargaPreferencia;
GO

PRINT N'Pacote p36 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
