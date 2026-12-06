/*******************************************************************************
  Objeto      : carga do livro caixa contábil (grupo de e-mail da contabilidade)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Grupo de e-mail CONTABILIDADE (P33b2): nasce sem destinatário;
                a administradora cadastra o contador em Sistema › E-mails ›
                Grupos de e-mail (é o grupo do parâmetro
                FIN_LIVRO_ENTREGA_GRUPO). Só insere o que falta.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'CONTABILIDADE', N'Contabilidade',
       N'Contador(es) que recebem o livro caixa contábil do mês enviado pelo sistema (Financeiro › Livro caixa contábil).', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'CONTABILIDADE');
GO
