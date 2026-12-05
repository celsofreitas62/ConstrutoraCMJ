/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Feriado] e do [SIS].[Calendario]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Feriados de fábrica (P01, aprovado pelo Celso em 05/12/2026).
                Só insere o que falta, pelo CODIGO (PADRAO_SQL regra 39): o
                que o administrador mudou ou desativou nunca é sobrescrito.
                  - Nacionais fixos (SISTEMA = 1), 20/11 só a partir de 2024
                    (Lei 14.759/2023).
                  - Móveis pela Páscoa (SISTEMA = 1): Carnaval segunda e
                    terça, Sexta-feira da Paixão e Corpus Christi.
                    Quarta-feira de Cinzas é dia útil (decisão do Celso).
                  - 31/12: sem expediente bancário ao público (regra da
                    Febraban); a empresa trabalha (EMPRESA_FECHA = 0).
                  - Municipais da instalação da CMJ, Poços de Caldas/MG
                    (SISTEMA = 0, alteráveis): 13/05 e 06/11. Outra
                    instalação desativa ou troca pela tela de Feriados.
                No fim, garante o SIS.Calendario (a trigger já gera na
                inclusão; a chamada cobre o banco em que nada foi incluído).
                Depende de Carga_SIS_Parametro (CALENDARIO_*).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).
    v1.1 (05/12/2026) - P01b: grupo de e-mail SISTEMA_AVISO (avisos de
                        configuração do sistema; fábrica: administração da
                        CMJ e o Celso, pedido do Celso em 05/12/2026; os
                        próximos avisos usam o mesmo grupo).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Feriado (CODIGO, DESCRICAO, TIPO, DIA, MES, DIAS_PASCOA, ABRANGENCIA, UF, MUNICIPIO,
                         BANCO_FECHA, EMPRESA_FECHA, ANO_INICIO, OBSERVACAO, SISTEMA)
SELECT v.CODIGO, v.DESCRICAO, v.TIPO, v.DIA, v.MES, v.DIAS_PASCOA, v.ABRANGENCIA, v.UF, v.MUNICIPIO,
       v.BANCO_FECHA, v.EMPRESA_FECHA, v.ANO_INICIO, v.OBSERVACAO, v.SISTEMA
FROM (VALUES
        (CAST('CONFRATERNIZACAO' AS VARCHAR(30)), CAST(N'Confraternização Universal' AS NVARCHAR(80)), CAST('FIXO' AS VARCHAR(6)),
         CAST(1 AS TINYINT), CAST(1 AS TINYINT), CAST(NULL AS SMALLINT), CAST('NACIONAL' AS VARCHAR(10)), CAST('' AS CHAR(2)), CAST(N'' AS NVARCHAR(60)),
         CAST(1 AS BIT), CAST(1 AS BIT), CAST(NULL AS SMALLINT), CAST(N'' AS NVARCHAR(400)), CAST(1 AS BIT)),
        ('TIRADENTES',       N'Tiradentes',                                  'FIXO',   21,   4,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('TRABALHO',         N'Dia do Trabalho',                             'FIXO',    1,   5,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('INDEPENDENCIA',    N'Independência do Brasil',                     'FIXO',    7,   9,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('APARECIDA',        N'Nossa Senhora Aparecida',                     'FIXO',   12,  10,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('FINADOS',          N'Finados',                                     'FIXO',    2,  11,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('REPUBLICA',        N'Proclamação da República',                    'FIXO',   15,  11,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('CONSCIENCIA_NEGRA',N'Dia Nacional de Zumbi e da Consciência Negra','FIXO',   20,  11,    NULL, 'NACIONAL',  '',   N'',                1, 1, 2024, N'Feriado nacional a partir de 2024 (Lei 14.759/2023).', 1),
        ('NATAL',            N'Natal',                                       'FIXO',   25,  12,    NULL, 'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('FIM_ANO_BANCOS',   N'Último dia do ano (sem expediente bancário)', 'FIXO',   31,  12,    NULL, 'NACIONAL',  '',   N'',                1, 0, NULL, N'Bancos sem atendimento ao público (Febraban); a empresa trabalha.', 1),
        ('CARNAVAL_SEGUNDA', N'Carnaval (segunda-feira)',                    'PASCOA', NULL, NULL, -48,  'NACIONAL',  '',   N'',                1, 1, NULL, N'Ponto facultativo; bancos sem expediente.', 1),
        ('CARNAVAL_TERCA',   N'Carnaval (terça-feira)',                      'PASCOA', NULL, NULL, -47,  'NACIONAL',  '',   N'',                1, 1, NULL, N'Ponto facultativo; bancos sem expediente.', 1),
        ('PAIXAO',           N'Sexta-feira da Paixão',                       'PASCOA', NULL, NULL, -2,   'NACIONAL',  '',   N'',                1, 1, NULL, N'', 1),
        ('CORPUS_CHRISTI',   N'Corpus Christi',                              'PASCOA', NULL, NULL, 60,   'NACIONAL',  '',   N'',                1, 1, NULL, N'Ponto facultativo; bancos sem expediente.', 1),
        ('POCOS_PADROEIRO',  N'Padroeiro da cidade',                         'FIXO',   13,   5,    NULL, 'MUNICIPAL', 'MG', N'Poços de Caldas', 1, 1, NULL, N'', 0),
        ('POCOS_ANIVERSARIO',N'Aniversário da cidade',                       'FIXO',    6,  11,    NULL, 'MUNICIPAL', 'MG', N'Poços de Caldas', 1, 1, NULL, N'', 0)
     ) v (CODIGO, DESCRICAO, TIPO, DIA, MES, DIAS_PASCOA, ABRANGENCIA, UF, MUNICIPIO, BANCO_FECHA, EMPRESA_FECHA, ANO_INICIO, OBSERVACAO, SISTEMA)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Feriado f WHERE f.CODIGO = v.CODIGO);
GO

EXEC SIS.SIS_Calendario_Gerar;
GO

INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'SISTEMA_AVISO', N'Avisos do sistema',
       N'Recebem os avisos de configuração e funcionamento do sistema (ex.: calendário de dias úteis curto ou rotina com falha): administradora do sistema e administrador geral.', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'SISTEMA_AVISO');

INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
SELECT g.ID_GRUPO_EMAIL, v.EMAIL, v.NOME, N'instalacao'
FROM SIS.Grupo_Email g
CROSS JOIN (VALUES (CAST(N'construtora.m.judice@gmail.com' AS NVARCHAR(200)), CAST(N'Administração do sistema' AS NVARCHAR(100))),
                   (N'celsofreitas62@gmail.com', N'Celso de Freitas (administrador geral)')) v (EMAIL, NOME)
WHERE g.CODIGO = 'SISTEMA_AVISO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email_Destinatario d WHERE d.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL);
GO
