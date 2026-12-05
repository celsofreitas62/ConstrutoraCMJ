/*******************************************************************************
  Objeto      : carga de dependências entre módulos e revisão das telas (P30)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : (1) SIS.Modulo_Dependencia: de quais módulos cada módulo
                precisa (só inclui o que falta; nunca apaga o que já existe).
                (2) Telas e módulos que já estão ligados e nunca tiveram a
                decisão registrada (DT_HABILITACAO vazia) contam como
                revisados: não entram no aviso de telas novas. Roda depois de
                todas as cargas de itens (fim do MASTER), então o que nasce
                desligado numa versão nova continua no aviso.
                Pode rodar de novo sem efeito.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Modulo_Dependencia (ID_MODULO, ID_MODULO_REQUERIDO, USUARIO_CRIACAO)
SELECT m.ID_MODULO, r.ID_MODULO, N'instalacao'
FROM (VALUES
        (CAST('IMOB' AS VARCHAR(10)), CAST('CAD' AS VARCHAR(10))),
        ('FIN',   'CAD'),
        ('VENDA', 'IMOB'),
        ('VENDA', 'FIN'),
        ('COMP',  'FIN'),
        ('BANCO', 'FIN'),
        ('COBR',  'FIN'),
        ('COBR',  'BANCO'),
        ('OBRA',  'FIN'),
        ('GER',   'FIN')
     ) v (MODULO, REQUERIDO)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
INNER JOIN SIS.Modulo r ON r.CODIGO = v.REQUERIDO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Modulo_Dependencia d WHERE d.ID_MODULO = m.ID_MODULO AND d.ID_MODULO_REQUERIDO = r.ID_MODULO);
GO

UPDATE m
   SET m.DT_HABILITACAO = ISNULL(m.DT_ALTERACAO, m.DT_CRIACAO), m.USUARIO_HABILITACAO = N'instalacao'
FROM SIS.Modulo m
WHERE m.HABILITADO = 1
  AND m.DT_HABILITACAO IS NULL;
GO

UPDATE i
   SET i.DT_HABILITACAO = ISNULL(i.DT_ALTERACAO, i.DT_CRIACAO), i.USUARIO_HABILITACAO = N'instalacao'
FROM SIS.Item i
WHERE i.TIPO = 'TELA'
  AND i.HABILITADO = 1
  AND i.DT_HABILITACAO IS NULL;
GO
