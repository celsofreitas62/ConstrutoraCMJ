/*******************************************************************************
  Script      : cadastra as 4 obras com parcelas em aberto (Maui, Orion, Opera e Music)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 26/12/2026 (I6a)
  Descrição   : Antes da carga das unidades. Só cria a obra que ainda não existe, em preparação,
                com o que já se sabe (contrato da Opera e respostas da Renata); o resto entra na
                ficha. Pode rodar de novo. Serve no LOCAL e, quando o Celso avisar, na CMJ (o
                módulo Imóveis tem de estar ligado).
                Os dias da entrega são o fim do mês informado.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @CC INT, @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, PENDENTE BIT, AVISOS NVARCHAR(MAX));

SET @CC = (SELECT c.ID_CENTRO_CUSTO FROM CAD.Centro_Custo c WHERE c.CODIGO = '63' AND c.TIPO = 'OBRA');
IF @CC IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_CENTRO_CUSTO = @CC)
    INSERT @g EXEC IMOB.IMOB_Empreendimento_Gravar @IdUsuario = @Geral, @IdCentroCusto = @CC, @Nome = N'Maui', @Tipo = 'RESIDENCIAL';

SET @CC = (SELECT c.ID_CENTRO_CUSTO FROM CAD.Centro_Custo c WHERE c.CODIGO = '67' AND c.TIPO = 'OBRA');
IF @CC IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_CENTRO_CUSTO = @CC)
    INSERT @g EXEC IMOB.IMOB_Empreendimento_Gravar @IdUsuario = @Geral, @IdCentroCusto = @CC, @Nome = N'Orion', @Tipo = 'COMERCIAL', @DtEntregaPrevista = '2027-05-31', @Observacao = N'Entrega informada pela CMJ: maio de 2027 (dia a confirmar).';

SET @CC = (SELECT c.ID_CENTRO_CUSTO FROM CAD.Centro_Custo c WHERE c.CODIGO = '68' AND c.TIPO = 'OBRA');
IF @CC IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_CENTRO_CUSTO = @CC)
    INSERT @g EXEC IMOB.IMOB_Empreendimento_Gravar @IdUsuario = @Geral, @IdCentroCusto = @CC, @Nome = N'Opera Residences', @Tipo = 'RESIDENCIAL', @Logradouro = N'Rua Oliveira', @Numero = N's/n', @Bairro = N'Jardim dos Estados', @Cidade = N'Poços de Caldas', @Uf = 'MG', @DtInicio = '2025-05-01', @DtEntregaPrevista = '2028-05-31', @CarenciaDias = 180, @QtdUnidadesPrevista = 29, @AreaConstruida = 4531.52, @Observacao = N'Do contrato: 36 meses a partir de maio de 2025, com carência de 180 dias (dias a confirmar).';

SET @CC = (SELECT c.ID_CENTRO_CUSTO FROM CAD.Centro_Custo c WHERE c.CODIGO = '69' AND c.TIPO = 'OBRA');
IF @CC IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_CENTRO_CUSTO = @CC)
    INSERT @g EXEC IMOB.IMOB_Empreendimento_Gravar @IdUsuario = @Geral, @IdCentroCusto = @CC, @Nome = N'Music', @Tipo = 'RESIDENCIAL';

SELECT * FROM @g;
SELECT c.CODIGO, e.ID_EMPREENDIMENTO, e.NOME, e.TIPO, e.SITUACAO, e.QTD_UNIDADES_PREVISTA FROM IMOB.Empreendimento e JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO ORDER BY 1;
