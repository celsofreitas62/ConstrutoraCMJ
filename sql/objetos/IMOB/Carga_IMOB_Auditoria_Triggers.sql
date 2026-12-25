/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do IMOB
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas do módulo Imóveis. A
                IMOB.Unidade_Situacao já é um histórico: não é auditada.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Empreendimento', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Bloco', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Unidade', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Vaga', @Criar = 1;
GO
