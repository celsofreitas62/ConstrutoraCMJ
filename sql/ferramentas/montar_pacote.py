import os, sys
BASE = os.environ.get('SISTEMACMJ_SQL', '/mnt/user-data/outputs/sql')

ORDEM_02A = [
    'objetos/_GERAL/Schemas.sql',
    'objetos/SIS/SIS.Modulo.sql',
    'objetos/SIS/SIS.Log_Erro.sql',
    'objetos/SIS/SIS.Log_Passo.sql',
    'objetos/SIS/SIS.Parametro.sql',
    'objetos/SIS/SIS.fn_SIS_Usuario_Atual.sql',
    'objetos/SIS/SIS.fn_SIS_Parametro.sql',
    'objetos/SIS/SIS.fn_SIS_Parametro_Inteiro.sql',
    'objetos/SIS/SIS.fn_SIS_Parametro_Decimal.sql',
    'objetos/SIS/SIS.fn_SIS_Parametro_SN.sql',
    'objetos/SIS/SIS.fn_SIS_Texto_HTML.sql',
    'objetos/SIS/SIS.fn_SIS_Formatar_Moeda.sql',
    'objetos/SIS/SIS.fn_SIS_Formatar_Data.sql',
    'objetos/SIS/SIS.fn_SIS_Formatar_Data_Hora.sql',
    'objetos/SIS/SIS.fn_SIS_Mascarar_CPF_CNPJ.sql',
    'objetos/SIS/SIS.SIS_Log_Erro_Gravar.sql',
    'objetos/SIS/SIS.SIS_Log_Erro_Listar.sql',
    'objetos/SIS/SIS.SIS_Parametro_Listar.sql',
    'objetos/SIS/SIS.SIS_Parametro_Gravar.sql',
    'objetos/SIS/SIS.SIS_Log_Limpar_Processar.sql',
    'objetos/SIS/Carga_SIS_Modulo.sql',
    'objetos/SIS/Carga_SIS_Parametro.sql',
]

def ler(p):
    t = open(os.path.join(BASE, p), encoding='utf-8-sig').read()
    return t.replace('\r\n', '\n')

def gravar(p, texto):
    texto = texto.replace('\r\n', '\n').rstrip('\n') + '\n'
    texto = texto.replace('\n', '\r\n')
    ascii_puro = all(ord(c) < 128 for c in texto)
    dados = texto.encode('utf-8')
    if not ascii_puro:
        dados = b'\xef\xbb\xbf' + dados
    open(os.path.join(BASE, p), 'wb').write(dados)

ORDEM_02B = [
    'objetos/SIS/SIS.Licenca.sql', 'objetos/SIS/SIS.Licenca_Empresa.sql', 'objetos/SIS/SIS.Item.sql', 'objetos/SIS/SIS.Acao.sql',
    'objetos/SIS/SIS.Item_Acao.sql', 'objetos/SIS/SIS.Perfil.sql', 'objetos/SIS/SIS.Perfil_Permissao.sql', 'objetos/SIS/SIS.Usuario.sql',
    'objetos/SIS/SIS.Usuario_Permissao.sql', 'objetos/SIS/SIS.Sessao.sql', 'objetos/SIS/SIS.Login_Log.sql',
    'objetos/SIS/SIS.vw_SIS_Permissao_Efetiva.sql',
    'objetos/SIS/SIS.fn_SIS_Usuario_Login.sql', 'objetos/SIS/SIS.fn_SIS_Usuario_Nivel_Admin.sql', 'objetos/SIS/SIS.fn_SIS_Tem_Permissao.sql',
    'objetos/SIS/SIS.fn_SIS_Empresa_Razao_Social.sql', 'objetos/SIS/SIS.fn_SIS_Empresa_CNPJ.sql',
    'objetos/SIS/SIS.SIS_Licenca_Modulos_Aplicar.sql', 'objetos/SIS/SIS.SIS_Licenca_Gravar.sql', 'objetos/SIS/SIS.SIS_Licenca_Obter.sql',
    'objetos/SIS/SIS.SIS_Usuario_Login_Obter.sql', 'objetos/SIS/SIS.SIS_Usuario_Login_Processar.sql',
    'objetos/SIS/SIS.SIS_Sessao_Validar.sql', 'objetos/SIS/SIS.SIS_Sessao_Encerrar.sql',
    'objetos/SIS/SIS.SIS_Usuario_Listar.sql', 'objetos/SIS/SIS.SIS_Usuario_Obter.sql', 'objetos/SIS/SIS.SIS_Usuario_Gravar.sql',
    'objetos/SIS/SIS.SIS_Usuario_Senha_Gravar.sql', 'objetos/SIS/SIS.SIS_Usuario_Desbloquear.sql',
    'objetos/SIS/SIS.SIS_Perfil_Listar.sql', 'objetos/SIS/SIS.SIS_Perfil_Gravar.sql',
    'objetos/SIS/SIS.SIS_Permissao_Listar.sql', 'objetos/SIS/SIS.SIS_Permissao_Gravar.sql', 'objetos/SIS/SIS.SIS_Menu_Listar.sql',
    'objetos/SIS/SIS.SIS_Log_Erro_Listar.sql', 'objetos/SIS/SIS.SIS_Parametro_Listar.sql', 'objetos/SIS/SIS.SIS_Parametro_Gravar.sql',
    'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/Carga_SIS_Acao.sql', 'objetos/SIS/Carga_SIS_Item.sql',
    'objetos/SIS/Carga_SIS_Perfil_Usuario.sql', 'objetos/SIS/Carga_SIS_Finalizar.sql',
]
ORDEM_02B2 = ['objetos/SIS/SIS.Parametro.sql', 'objetos/SIS/SIS.Usuario.sql', 'objetos/SIS/SIS.fn_SIS_Parametro_Cor.sql',
              'objetos/SIS/SIS.SIS_Parametro_Gravar.sql', 'objetos/SIS/SIS.SIS_Usuario_Gravar.sql', 'objetos/SIS/Carga_SIS_Parametro.sql']
ORDEM_02C = [
    'objetos/SIS/SIS.Modulo.sql', 'objetos/SIS/SIS.Item.sql',
    'objetos/SIS/SIS.Auditoria.sql', 'objetos/SIS/SIS.Lote.sql', 'objetos/SIS/SIS.Anexo_Tipo.sql', 'objetos/SIS/SIS.Anexo.sql',
    'objetos/SIS/SIS.vw_SIS_Permissao_Efetiva.sql',
    'objetos/SIS/SIS.fn_SIS_Item_Tem_Tabela.sql',
    'objetos/SIS/SIS.SIS_Contexto_Gravar.sql', 'objetos/SIS/SIS.SIS_Auditoria_Trigger_Gerar.sql',
    'objetos/SIS/SIS.SIS_Auditoria_Registro_Listar.sql', 'objetos/SIS/SIS.SIS_Auditoria_Listar.sql',
    'objetos/SIS/SIS.SIS_Lote_Gerar.sql', 'objetos/SIS/SIS.SIS_Lote_Concluir.sql', 'objetos/SIS/SIS.SIS_Lote_Listar.sql',
    'objetos/SIS/SIS.SIS_Anexo_Gravar.sql', 'objetos/SIS/SIS.SIS_Anexo_Listar.sql', 'objetos/SIS/SIS.SIS_Anexo_Obter.sql', 'objetos/SIS/SIS.SIS_Anexo_Excluir.sql',
    'objetos/SIS/SIS.SIS_Modulo_Listar.sql', 'objetos/SIS/SIS.SIS_Habilitacao_Gravar.sql',
    'objetos/SIS/SIS.tg_SIS_Auditoria_Protecao.sql',
    'objetos/SIS/Carga_SIS_Modulo.sql', 'objetos/SIS/Carga_SIS_Item.sql', 'objetos/SIS/Carga_SIS_Anexo_Tipo.sql',
    'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql',
]
ORDEM_02D = [
    'objetos/_GERAL/Schemas.sql',
    'objetos/SIS/Carga_SIS_Modulo.sql', 'objetos/SIS/Carga_SIS_Acao.sql', 'objetos/SIS/Carga_SIS_Parametro.sql',
    'objetos/SIS/SIS.Grupo_Email.sql', 'objetos/SIS/SIS.Grupo_Email_Destinatario.sql',
    'objetos/SIS/SIS.Email_Fila.sql', 'objetos/SIS/SIS.Email_Fila_Anexo.sql', 'objetos/SIS/SIS.Email_Log.sql',
    'objetos/SIS/SIS.Rotina.sql', 'objetos/SIS/SIS.Rotina_Execucao.sql',
    'objetos/SIS/SIS.Comando.sql', 'objetos/SIS/SIS.Comando_Fila.sql',
    'objetos/SIS/SIS.fn_SIS_Email_Valido.sql', 'objetos/SIS/SIS.fn_SIS_Emails_Do_Grupo.sql',
    'objetos/SIS/SIS.fn_SIS_Filtrar_Emails_Por_Dominio.sql', 'objetos/SIS/SIS.fn_SIS_Email_HTML.sql',
    'objetos/SIS/SIS.fn_SIS_Rotina_Proxima.sql',
    'objetos/SIS/SIS.SIS_Email_Enfileirar.sql', 'objetos/SIS/SIS.SIS_Email_Capturar.sql', 'objetos/SIS/SIS.SIS_Email_Resultado_Gravar.sql',
    'objetos/SIS/SIS.SIS_Email_Presos_Liberar.sql', 'objetos/SIS/SIS.SIS_Email_Listar.sql', 'objetos/SIS/SIS.SIS_Email_Obter.sql',
    'objetos/SIS/SIS.SIS_Email_Situacao_Gravar.sql',
    'objetos/SIS/SIS.SIS_Grupo_Email_Listar.sql', 'objetos/SIS/SIS.SIS_Grupo_Email_Gravar.sql',
    'objetos/SIS/SIS.SIS_Rotina_Processar.sql', 'objetos/SIS/SIS.SIS_Rotina_Listar.sql', 'objetos/SIS/SIS.SIS_Rotina_Gravar.sql',
    'objetos/SIS/SIS.SIS_Rotina_Executar_Agora.sql', 'objetos/SIS/SIS.SIS_Rotina_Execucao_Listar.sql',
    'objetos/SIS/SIS.SIS_Comando_Listar.sql', 'objetos/SIS/SIS.SIS_Comando_Solicitar.sql', 'objetos/SIS/SIS.SIS_Comando_Cancelar.sql',
    'objetos/SIS/SIS.SIS_Comando_Fila_Listar.sql', 'objetos/SIS/SIS.SIS_Comando_Capturar.sql', 'objetos/SIS/SIS.SIS_Comando_Resultado_Gravar.sql',
    'objetos/SIS/Carga_SIS_Item.sql', 'objetos/SIS/Carga_SIS_Rotina.sql', 'objetos/SIS/Carga_SIS_Comando.sql',
    'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql',
    'objetos/SIS/SIS.rl_sistemacmj_api.sql',
]
ORDEM_03A = [
    'objetos/BANCO/BANCO.Banco.sql', 'objetos/CAD/CAD.Empresa.sql', 'objetos/BANCO/BANCO.Conta.sql', 'objetos/CAD/CAD.FK_Conta_Padrao.sql',
    'objetos/CAD/CAD.Centro_Custo.sql', 'objetos/CAD/CAD.Pessoa.sql', 'objetos/CAD/CAD.Pessoa_Contato.sql', 'objetos/CAD/CAD.Pessoa_Vinculo.sql',
    'objetos/CAD/CAD.Pessoa_Dado_Bancario.sql', 'objetos/CAD/CAD.Plano_Grupo.sql', 'objetos/CAD/CAD.Plano_Subgrupo.sql', 'objetos/CAD/CAD.Plano_Conta.sql',
    'objetos/CAD/CAD.fn_CAD_Somente_Digitos.sql', 'objetos/CAD/CAD.fn_CAD_Documento_Limpo.sql', 'objetos/CAD/CAD.fn_CAD_Documento_Valido.sql',
    'objetos/CAD/CAD.vw_CAD_Plano_Conta.sql',
    'objetos/BANCO/BANCO.BANCO_Banco_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Banco_Gravar.sql',
    'objetos/BANCO/BANCO.BANCO_Conta_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Conta_Gravar.sql', 'objetos/BANCO/BANCO.BANCO_Conta_Excluir.sql',
    'objetos/CAD/CAD.CAD_Empresa_Listar.sql', 'objetos/CAD/CAD.CAD_Empresa_Gravar.sql', 'objetos/CAD/CAD.CAD_Empresa_Excluir.sql',
    'objetos/CAD/CAD.CAD_Centro_Custo_Listar.sql', 'objetos/CAD/CAD.CAD_Centro_Custo_Gravar.sql', 'objetos/CAD/CAD.CAD_Centro_Custo_Excluir.sql',
    'objetos/CAD/CAD.CAD_Pessoa_Listar.sql', 'objetos/CAD/CAD.CAD_Consulta_Config_Obter.sql', 'objetos/CAD/CAD.CAD_Cep_Cache_Gravar.sql', 'objetos/SIS/SIS.SIS_Anexo_Gravar.sql', 'objetos/SIS/SIS.SIS_Anexo_Listar.sql', 'objetos/CAD/CAD.CAD_Pessoa_Obter.sql', 'objetos/CAD/CAD.CAD_Pessoa_Gravar.sql', 'objetos/CAD/CAD.CAD_Pessoa_Obter.sql', 'objetos/CAD/CAD.CAD_Pessoa_Listar.sql', 'objetos/CAD/CAD.CAD_Pessoa_Excluir.sql',
    'objetos/CAD/CAD.CAD_Plano_Conta_Listar.sql', 'objetos/CAD/CAD.CAD_Plano_Grupo_Gravar.sql', 'objetos/CAD/CAD.CAD_Plano_Subgrupo_Gravar.sql',
    'objetos/CAD/CAD.CAD_Plano_Conta_Gravar.sql', 'objetos/CAD/CAD.CAD_Plano_Excluir.sql',
    'objetos/SIS/SIS.SIS_Rotina_Executar_Agora.sql',
    'objetos/BANCO/Carga_BANCO_Banco.sql', 'objetos/CAD/Carga_CAD_Item.sql', 'objetos/CAD/Carga_CAD_Auditoria_Triggers.sql',
]
ORDEM_03C = [
    'objetos/CAD/CAD.Empresa_Pasta_OFX.sql',
    'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/SIS.SIS_Email_Enfileirar.sql',
    'objetos/SIS/SIS.fn_SIS_Email_HTML.sql', 'objetos/SIS/SIS.SIS_Email_Resultado_Gravar.sql',
    'objetos/FIN/FIN.Historico_Padrao.sql', 'objetos/FIN/FIN.Mes_Fechado.sql',
    'objetos/BANCO/BANCO.Extrato_Arquivo.sql', 'objetos/BANCO/BANCO.Extrato_Linha.sql',
    'objetos/FIN/FIN.Transferencia.sql', 'objetos/BANCO/BANCO.Movimento.sql',
    'objetos/FIN/FIN.Lancamento.sql', 'objetos/FIN/FIN.Parcela.sql', 'objetos/FIN/FIN.Baixa.sql',
    'objetos/FIN/FIN.Arquivo_Morto.sql',
    'objetos/SIS/SIS.Comunicado.sql', 'objetos/SIS/SIS.Comunicado_Item.sql', 'objetos/SIS/SIS.Comunicado_Edicao.sql',
    'objetos/SIS/SIS.fn_SIS_Comunicado_Conteudo.sql',
    'objetos/FIN/FIN.FIN_Arquivo_Morto_Listar.sql',
    'objetos/SIS/SIS.SIS_Comunicado_Previa_Gerar.sql', 'objetos/SIS/SIS.SIS_Comunicado_Previa_Processar.sql',
    'objetos/SIS/SIS.SIS_Comunicado_Obter.sql', 'objetos/SIS/SIS.SIS_Comunicado_Edicao_Obter.sql',
    'objetos/SIS/SIS.SIS_Comunicado_Gravar.sql', 'objetos/SIS/SIS.SIS_Comunicado_Edicao_Aprovar.sql',
    'objetos/SIS/SIS.SIS_Comunicado_Edicao_Descartar.sql',
    'objetos/FIN/FIN.tg_FIN_Baixa_Saldo.sql',
    'objetos/FIN/Carga_FIN_Item.sql', 'objetos/SIS/Carga_SIS_Comunicado.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql',
]
ORDEM_03C_MIG = [
    'objetos/MIG/MIG.Tabelas_Access.sql', 'objetos/MIG/MIG.MIG_Carga_Processar.sql',
    'objetos/MIG/MIG.MIG_Movimento_Preparar.sql', 'objetos/MIG/MIG.MIG_Arquivo_Morto_Processar.sql',
    'objetos/MIG/MIG.MIG_Conferencia_Listar.sql',
]
ORDEM_03C2 = [
    'objetos/CAD/CAD.Empresa.sql', 'objetos/CAD/CAD.CAD_Empresa_Listar.sql', 'objetos/CAD/CAD.CAD_Empresa_Gravar.sql',
    'objetos/CAD/Carga_CAD_Auditoria_Triggers.sql',
    'objetos/MIG/MIG.Tabelas_Cadastros.sql', 'objetos/MIG/MIG.fn_MIG_Plano_Desmontar.sql',
    'objetos/MIG/MIG.MIG_Cadastros_Processar.sql', 'objetos/MIG/MIG.MIG_Cadastros_Conferencia_Listar.sql',
    'objetos/MIG/Carga_MIG_Classificacao.sql',
]
ORDEM_03C2B = [
    'objetos/SIS/SIS.SIS_Auditoria_Trigger_Gerar.sql', 'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql', 'objetos/SIS/Carga_SIS_Comunicado.sql',
    'objetos/CAD/Carga_CAD_Auditoria_Triggers.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql',
    'objetos/MIG/MIG.Tabelas_Transformacao.sql', 'objetos/MIG/MIG.fn_MIG_Hash_Unidade.sql', 'objetos/MIG/MIG.vw_MIG_Linha_Unidade.sql', 'objetos/MIG/MIG.fn_MIG_Linhas_Documento.sql', 'objetos/MIG/MIG.MIG_Movimento_Transformar.sql',
    'objetos/MIG/MIG.MIG_Movimento_Conferencia_Listar.sql',
    'objetos/MIG/MIG.MIG_Caso_Listar.sql', 'objetos/MIG/MIG.MIG_Caso_Obter.sql', 'objetos/MIG/MIG.MIG_Caso_Opcoes.sql',
    'objetos/MIG/MIG.MIG_Caso_Gravar.sql', 'objetos/MIG/MIG.MIG_Caso_Conferir.sql', 'objetos/MIG/MIG.MIG_Caso_Lote_Gravar.sql', 'objetos/MIG/MIG.MIG_Caso_Correcao_Exportar.sql', 'objetos/MIG/Carga_MIG_Tela_Casos.sql',
    'objetos/MIG/MIG.MIG_Arquivo_Morto_Processar.sql',
]
ORDEM_03D = ['objetos/SIS/SIS.fn_SIS_Email_HTML.sql', 'objetos/SIS/Carga_SIS_Parametro.sql',
             'objetos/SIS/SIS.Login_Log.sql', 'objetos/SIS/SIS.SIS_Usuario_Login_Processar.sql',
             'objetos/SIS/SIS.Versao_Banco.sql', 'objetos/SIS/SIS.fn_SIS_Versao_Banco.sql',
             'objetos/SIS/SIS.SIS_Instalacao_Situacao.sql', 'objetos/SIS/SIS.SIS_Instalacao_Senha_Gravar.sql',
             'objetos/SIS/SIS.SIS_Registro_Existe.sql', 'objetos/SIS/SIS.SIS_Anexo_Gravar.sql',
             'objetos/SIS/SIS.fn_SIS_Usuario_Id.sql',
             'objetos/SIS/SIS.Backup_Execucao.sql', 'objetos/SIS/SIS.SIS_Backup_Registrar.sql', 'objetos/SIS/SIS.SIS_Backup_Conferir_Processar.sql',
             'objetos/SIS/SIS.Backup_Restauracao.sql', 'objetos/SIS/SIS.fn_SIS_Backup_Plano.sql', 'objetos/SIS/SIS.fn_SIS_Backup_Limite_Versao.sql',
             'objetos/SIS/SIS.SIS_Backup_Listar.sql', 'objetos/SIS/SIS.SIS_Backup_Situacao_Obter.sql', 'objetos/SIS/SIS.SIS_Backup_Restauracao_Listar.sql',
             'objetos/SIS/SIS.SIS_Backup_Restauracao_Solicitar.sql', 'objetos/SIS/SIS.SIS_Backup_Restauracao_Cancelar.sql',
             'objetos/SIS/SIS.SIS_Backup_Restauracao_Resultado.sql', 'objetos/SIS/SIS.SIS_Backup_Restauracao_Capturar.sql',
             'objetos/SIS/Carga_SIS_Acao.sql',
             'objetos/SIS/Carga_SIS_Backup.sql',
             'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_03G = ['objetos/SIS/SIS.SIS_Ajuda_Geral_Obter.sql', 'objetos/SIS/Carga_SIS_Ajuda_Geral.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_03H = ['objetos/SIS/SIS.Atualizacao.sql', 'objetos/SIS/SIS.SIS_Atualizacao_Registrar.sql', 'objetos/SIS/SIS.rl_sistemacmj_api.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04A = ['objetos/SIS/SIS.Login_Log.sql', 'objetos/SIS/SIS.SIS_Usuario_Login_Processar.sql', 'objetos/SIS/SIS.SIS_Usuario_Listar.sql',
             'objetos/SIS/SIS.SIS_Usuario_Obter.sql', 'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/Carga_SIS_Perfil_Padrao.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04B = ['objetos/SIS/SIS.Auditoria.sql', 'objetos/SIS/SIS.Tabela_Config.sql', 'objetos/SIS/SIS.Lixeira.sql', 'objetos/SIS/SIS.Desfazer.sql',
             'objetos/CAD/CAD.Pessoa.sql', 'objetos/CAD/CAD.Empresa.sql', 'objetos/CAD/CAD.Centro_Custo.sql', 'objetos/CAD/CAD.Plano_Grupo.sql',
             'objetos/CAD/CAD.Plano_Subgrupo.sql', 'objetos/CAD/CAD.Plano_Conta.sql', 'objetos/BANCO/BANCO.Conta.sql',
             'objetos/SIS/SIS.fn_SIS_Tabela_PK.sql', 'objetos/SIS/SIS.fn_SIS_Coluna_Tipo.sql', 'objetos/SIS/SIS.fn_SIS_Item_Da_Tabela.sql',
             'objetos/SIS/SIS.fn_SIS_Na_Lixeira.sql', 'objetos/SIS/SIS.fn_SIS_Lixeira_Dias.sql',
             'objetos/SIS/SIS.SIS_Tabela_Trava_Conferir.sql', 'objetos/SIS/SIS.SIS_Lixeira_Referencias.sql', 'objetos/SIS/SIS.SIS_Lixeira_Marcar.sql',
             'objetos/SIS/SIS.SIS_Lixeira_Apagar.sql', 'objetos/SIS/SIS.SIS_Lixeira_Excluir.sql', 'objetos/SIS/SIS.SIS_Lixeira_Recuperar.sql',
             'objetos/SIS/SIS.SIS_Lixeira_Manter.sql', 'objetos/SIS/SIS.SIS_Lixeira_Esvaziar.sql', 'objetos/SIS/SIS.SIS_Lixeira_Listar.sql',
             'objetos/SIS/SIS.SIS_Lixeira_Prazo_Listar.sql', 'objetos/SIS/SIS.SIS_Lixeira_Prazo_Gravar.sql', 'objetos/SIS/SIS.SIS_Lixeira_Processar.sql',
             'objetos/SIS/SIS.SIS_Historico_Desfazer_Montar.sql', 'objetos/SIS/SIS.SIS_Historico_Desfazer_Previa.sql', 'objetos/SIS/SIS.SIS_Historico_Desfazer.sql',
             'objetos/CAD/CAD.CAD_Pessoa_Excluir.sql', 'objetos/CAD/CAD.CAD_Empresa_Excluir.sql', 'objetos/CAD/CAD.CAD_Centro_Custo_Excluir.sql',
             'objetos/CAD/CAD.CAD_Plano_Excluir.sql', 'objetos/BANCO/BANCO.BANCO_Conta_Excluir.sql',
             'objetos/CAD/CAD.CAD_Pessoa_Listar.sql', 'objetos/CAD/CAD.CAD_Consulta_Config_Obter.sql', 'objetos/CAD/CAD.CAD_Cep_Cache_Gravar.sql', 'objetos/SIS/SIS.SIS_Anexo_Gravar.sql', 'objetos/SIS/SIS.SIS_Anexo_Listar.sql', 'objetos/CAD/CAD.CAD_Pessoa_Obter.sql', 'objetos/CAD/CAD.CAD_Empresa_Listar.sql',
             'objetos/CAD/CAD.CAD_Centro_Custo_Listar.sql', 'objetos/CAD/CAD.CAD_Plano_Conta_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Conta_Listar.sql',
             'objetos/CAD/CAD.CAD_Pessoa_Gravar.sql', 'objetos/CAD/CAD.CAD_Pessoa_Obter.sql', 'objetos/CAD/CAD.CAD_Pessoa_Listar.sql', 'objetos/CAD/CAD.CAD_Consulta_Config_Obter.sql', 'objetos/CAD/CAD.CAD_Cep_Cache_Gravar.sql', 'objetos/SIS/SIS.SIS_Anexo_Gravar.sql', 'objetos/SIS/SIS.SIS_Anexo_Listar.sql', 'objetos/CAD/CAD.CAD_Empresa_Gravar.sql', 'objetos/CAD/CAD.CAD_Centro_Custo_Gravar.sql',
             'objetos/CAD/CAD.CAD_Plano_Grupo_Gravar.sql', 'objetos/CAD/CAD.CAD_Plano_Subgrupo_Gravar.sql', 'objetos/CAD/CAD.CAD_Plano_Conta_Gravar.sql',
             'objetos/BANCO/BANCO.BANCO_Conta_Gravar.sql',
             'objetos/SIS/SIS.rl_sistemacmj_api.sql',
             'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/Carga_SIS_Acao.sql', 'objetos/SIS/Carga_SIS_Item.sql', 'objetos/CAD/Carga_CAD_Item.sql',
             'objetos/SIS/Carga_SIS_Perfil_Padrao.sql', 'objetos/SIS/Carga_SIS_Rotina.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql',
             'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql', 'objetos/CAD/Carga_CAD_Auditoria_Triggers.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04B2 = ['objetos/SIS/SIS.SIS_Auditoria_Registro_Listar.sql', 'objetos/SIS/SIS.SIS_Auditoria_Listar.sql', 'objetos/SIS/SIS.SIS_Historico_Listar.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04C = ['objetos/SIS/SIS.fn_SIS_Versao_Numero.sql', 'objetos/SIS/SIS.Versao_Nota.sql', 'objetos/SIS/SIS.Usuario_Novidade.sql',
             'objetos/SIS/SIS.SIS_Versao_Nota_Listar.sql', 'objetos/SIS/SIS.SIS_Versao_Listar.sql', 'objetos/SIS/SIS.SIS_Novidades_Obter.sql',
             'objetos/SIS/SIS.SIS_Novidades_Marcar_Vista.sql', 'objetos/SIS/SIS.SIS_Atualizacao_Registrar.sql',
             'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/Carga_SIS_Item.sql', 'objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Novidades.sql']
ORDEM_04C2 = ['objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04D = ['objetos/CAD/CAD.Parceiro_Tipo.sql', 'objetos/CAD/CAD.Pessoa_Tipo.sql', 'objetos/CAD/CAD.Cep_Cache.sql',
             'objetos/CAD/CAD.Pessoa.sql', 'objetos/CAD/CAD.Pessoa_Contato.sql', 'objetos/SIS/SIS.Anexo.sql',
             'objetos/CAD/Carga_CAD_Parceiro_Tipo.sql', 'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/CAD/CAD.fn_CAD_Pessoa_Pendencia_Cobranca.sql', 'objetos/CAD/CAD.CAD_Parceiro_Tipo_Listar.sql', 'objetos/CAD/CAD.CAD_Parceiro_Tipo_Gravar.sql', 'objetos/CAD/CAD.CAD_Pessoa_Gravar.sql', 'objetos/CAD/CAD.CAD_Pessoa_Obter.sql', 'objetos/CAD/CAD.CAD_Pessoa_Listar.sql', 'objetos/CAD/CAD.CAD_Consulta_Config_Obter.sql', 'objetos/CAD/CAD.CAD_Cep_Cache_Gravar.sql', 'objetos/SIS/SIS.SIS_Anexo_Gravar.sql', 'objetos/SIS/SIS.SIS_Anexo_Listar.sql', 'objetos/CAD/Carga_CAD_Item.sql', 'objetos/CAD/Carga_CAD_Auditoria_Triggers.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql']
ORDEM_04D2 = ['objetos/SIS/SIS.SIS_Anexo_Tipo_Listar.sql', 'objetos/MIG/MIG.fn_MIG_Endereco_Separar.sql', 'objetos/MIG/MIG.MIG_Cadastros_Processar.sql',
              'objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04E = ['objetos/CAD/CAD.Empresa.sql', 'objetos/CAD/CAD.Centro_Custo.sql', 'objetos/SIS/Carga_SIS_Anexo_Tipo.sql', 'objetos/SIS/Carga_SIS_Parametro.sql',
             'objetos/CAD/CAD.CAD_Centro_Custo_Listar.sql', 'objetos/CAD/CAD.CAD_Centro_Custo_Obter.sql', 'objetos/CAD/CAD.CAD_Centro_Custo_Gravar.sql',
             'objetos/CAD/CAD.CAD_Seletor_Listar.sql', 'objetos/CAD/CAD.CAD_Plano_Conta_Listar.sql', 'objetos/CAD/CAD.CAD_Plano_Subgrupo_Gravar.sql',
             'objetos/CAD/CAD.CAD_Plano_Conta_Gravar.sql',
             'objetos/CAD/CAD.CAD_Empresa_Listar.sql', 'objetos/CAD/CAD.CAD_Empresa_Obter.sql', 'objetos/CAD/CAD.CAD_Empresa_Gravar.sql',
             'objetos/BANCO/BANCO.BANCO_Conta_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Conta_Obter.sql', 'objetos/BANCO/BANCO.BANCO_Conta_Gravar.sql',
             'objetos/CAD/Carga_CAD_Auditoria_Triggers.sql', 'objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04F = ['objetos/SIS/SIS.Parametro.sql', 'objetos/SIS/SIS.Aviso_Confirmado.sql', 'objetos/FIN/FIN.Lancamento.sql',
             'objetos/FIN/FIN.fn_FIN_Data_Recusa.sql', 'objetos/FIN/FIN.fn_FIN_Regra_Nivel.sql',
             'objetos/SIS/SIS.SIS_Parametro_Listar.sql', 'objetos/SIS/SIS.SIS_Parametro_Gravar.sql', 'objetos/CAD/CAD.CAD_Seletor_Listar.sql',
             'objetos/FIN/FIN.FIN_Lancamento_Trava_Conferir.sql', 'objetos/FIN/FIN.FIN_Lancamento_Gravar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Conferir.sql',
             'objetos/FIN/FIN.FIN_Lancamento_Listar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Obter.sql', 'objetos/FIN/FIN.FIN_Lancamento_Cancelar.sql',
             'objetos/FIN/FIN.FIN_Lancamento_Padroes_Obter.sql', 'objetos/SIS/SIS.rl_sistemacmj_api.sql',
             'objetos/SIS/Carga_SIS_Acao.sql', 'objetos/SIS/Carga_SIS_Item.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/FIN/Carga_FIN_Parametro.sql',
             'objetos/SIS/Carga_SIS_Perfil_Padrao.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql',
             'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql']
ORDEM_04F2A = ['objetos/SIS/SIS.Filtro_Salvo.sql', 'objetos/FIN/FIN.FIN_Lancamento_Listar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Resumo.sql',
               'objetos/SIS/SIS.SIS_Filtro_Salvo_Listar.sql', 'objetos/SIS/SIS.SIS_Filtro_Salvo_Gravar.sql', 'objetos/SIS/SIS.SIS_Filtro_Salvo_Excluir.sql',
               'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/FIN/Carga_FIN_Parametro.sql']
ORDEM_04F2C = ['objetos/FIN/FIN.Pendencia_Tipo.sql', 'objetos/FIN/FIN.Lancamento_Pendencia.sql',
               'objetos/SIS/Carga_SIS_Acao.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/FIN/Carga_FIN_Parametro.sql',
               'objetos/FIN/Carga_FIN_Pendencia_Tipo.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql',
               'objetos/CAD/CAD.fn_CAD_Documento_Checar.sql', 'objetos/CAD/CAD.fn_CAD_Documento_Valido.sql', 'objetos/CAD/CAD.fn_CAD_Pessoa_Pendencia_Cobranca.sql',
               'objetos/FIN/FIN.fn_FIN_Lancamento_Pendencias.sql', 'objetos/FIN/FIN.fn_FIN_Pendencia_Bloqueia.sql',
               'objetos/FIN/FIN.FIN_Pendencia_Tipo_Listar.sql', 'objetos/FIN/FIN.FIN_Pendencia_Tipo_Gravar.sql',
               'objetos/FIN/FIN.FIN_Lancamento_Pendencia_Listar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Pendencia_Gravar.sql',
               'objetos/FIN/FIN.FIN_Lancamento_Pendencia_Resolver.sql', 'objetos/FIN/FIN.FIN_Lancamento_Pendencia_Reabrir.sql', 'objetos/FIN/FIN.FIN_Pendencia_Responsavel_Listar.sql',
               'objetos/FIN/FIN.FIN_Lancamento_Listar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Resumo.sql', 'objetos/FIN/FIN.FIN_Lancamento_Obter.sql']
ORDEM_04F2D = ['objetos/SIS/SIS.Parametro.sql', 'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql',
               'objetos/SIS/SIS.fn_SIS_Parametro_Afrouxa.sql', 'objetos/SIS/SIS.SIS_Parametro_Gravar.sql',
               'objetos/FIN/FIN.fn_FIN_Lancamento_Pendencias_Simular.sql', 'objetos/FIN/FIN.fn_FIN_Lancamento_Pendencias.sql',
               'objetos/SIS/SIS.SIS_Parametro_Conferir.sql', 'objetos/FIN/FIN.FIN_Parceiro_Movimento_Resumo.sql']
ORDEM_04F2E = ['objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04G = ['objetos/SIS/Carga_SIS_Acao.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/Carga_FIN_Item.sql',
             'objetos/BANCO/BANCO.Caixa_Fechamento.sql', 'objetos/FIN/FIN.Transferencia.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql',
             'objetos/BANCO/BANCO.fn_BANCO_Caixa_Recusa.sql', 'objetos/BANCO/BANCO.fn_BANCO_Conta_Saldo.sql', 'objetos/FIN/FIN.fn_FIN_Baixa_Sugerir.sql',
             'objetos/FIN/FIN.FIN_Baixa_Gravar.sql', 'objetos/FIN/FIN.FIN_Baixa_Estornar.sql', 'objetos/FIN/FIN.FIN_Baixa_Preparar.sql',
             'objetos/FIN/FIN.FIN_Transferencia_Gravar.sql', 'objetos/FIN/FIN.FIN_Transferencia_Estornar.sql', 'objetos/FIN/FIN.FIN_Transferencia_Listar.sql',
             'objetos/BANCO/BANCO.BANCO_Extrato_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Saldo_Listar.sql',
             'objetos/BANCO/BANCO.BANCO_Caixa_Fechar.sql', 'objetos/BANCO/BANCO.BANCO_Caixa_Reabrir.sql', 'objetos/BANCO/BANCO.BANCO_Caixa_Listar.sql',
             'objetos/FIN/FIN.fn_FIN_Parcela_Baixa_Viva.sql', 'objetos/FIN/FIN.FIN_Lancamento_Gravar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Cancelar.sql',
             'objetos/FIN/FIN.FIN_Lancamento_Obter.sql']
ORDEM_04G5 = ['objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04H = ['objetos/SIS/Carga_SIS_Acao.sql', 'objetos/SIS/SIS.Preferencia.sql', 'objetos/SIS/SIS.Usuario_Preferencia.sql',
             'objetos/SIS/SIS.fn_SIS_Preferencia_Valor.sql', 'objetos/SIS/SIS.SIS_Preferencia_Listar.sql', 'objetos/SIS/SIS.SIS_Preferencia_Gravar.sql',
             'objetos/SIS/Carga_SIS_Preferencia.sql', 'objetos/FIN/Carga_FIN_Item.sql',
             'objetos/FIN/FIN.fn_FIN_Agenda_Base.sql', 'objetos/FIN/FIN.FIN_Agenda_Resumo.sql', 'objetos/FIN/FIN.FIN_Agenda_Periodos.sql',
             'objetos/FIN/FIN.FIN_Agenda_Listar.sql']
ORDEM_04H4 = ['objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_P28B = ['objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/SIS.Email_Tipo_Dica.sql', 'objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql', 'objetos/SIS/SIS.fn_SIS_Email_Aviso_Teste.sql', 'objetos/SIS/SIS.SIS_Email_Enfileirar.sql']
ORDEM_P28C = ['objetos/FIN/FIN.Lancamento_Venda_Access.sql', 'objetos/FIN/FIN.FIN_Lancamento_Obter.sql']
ORDEM_P28D = ['objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_04I = ['objetos/BANCO/BANCO.Extrato_Arquivo.sql', 'objetos/BANCO/BANCO.Extrato_Linha.sql',
             'objetos/BANCO/BANCO.Conta.sql', 'objetos/CAD/Carga_CAD_Auditoria_Triggers.sql',
             'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/Carga_FIN_Item.sql',
             'objetos/BANCO/BANCO.fn_BANCO_Conta_Identificar.sql', 'objetos/BANCO/BANCO.fn_BANCO_Conciliacao_Candidatos.sql',
             'objetos/BANCO/BANCO.BANCO_Conciliacao_Auto_Aplicar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Automatica.sql',
             'objetos/BANCO/BANCO.BANCO_Extrato_Importar.sql', 'objetos/BANCO/BANCO.fn_BANCO_Conciliacao_Devolucoes.sql',
             'objetos/BANCO/BANCO.BANCO_Conciliacao_Confirmar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Situacao_Gravar.sql',
             'objetos/BANCO/BANCO.BANCO_Conciliacao_Aceitar_Altas.sql', 'objetos/FIN/FIN.FIN_Baixa_Estornar.sql',
             'objetos/BANCO/BANCO.BANCO_Conciliacao_Resumo.sql',
             'objetos/BANCO/BANCO.BANCO_Conciliacao_Movimentos_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Saldo_Listar.sql',
             'objetos/BANCO/BANCO.BANCO_Conta_Gravar.sql', 'objetos/BANCO/BANCO.BANCO_Conta_Obter.sql',
             'objetos/BANCO/BANCO.fn_BANCO_Linha_Sugestao.sql',
             'objetos/BANCO/BANCO.fn_BANCO_Texto_Chave.sql', 'objetos/BANCO/BANCO.Regra_Classificacao.sql',
             'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql', 'objetos/BANCO/BANCO.fn_BANCO_Regra_Escolher.sql',
             'objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar_Obter.sql',
             'objetos/BANCO/BANCO.BANCO_Conciliacao_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Regras_Aplicar.sql',
             'objetos/BANCO/BANCO.BANCO_Regra_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Regra_Gravar.sql', 'objetos/BANCO/BANCO.BANCO_Regra_Excluir.sql',
             'objetos/SIS/SIS.rl_sistemacmj_api.sql']
ORDEM_04I5 = ['objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_P30 = ['objetos/SIS/SIS.Modulo.sql', 'objetos/SIS/SIS.Item.sql', 'objetos/SIS/SIS.Usuario.sql', 'objetos/SIS/SIS.Modulo_Dependencia.sql', 'objetos/SIS/SIS.Habilitacao_Historico.sql',
             'objetos/SIS/SIS.vw_SIS_Permissao_Efetiva.sql',
             'objetos/SIS/SIS.SIS_Habilitacao_Gravar.sql', 'objetos/SIS/SIS.SIS_Modulo_Listar.sql', 'objetos/SIS/SIS.SIS_Habilitacao_Historico_Listar.sql',
             'objetos/SIS/SIS.SIS_Testador_Listar.sql', 'objetos/SIS/SIS.SIS_Testador_Gravar.sql', 'objetos/SIS/SIS.SIS_Habilitacao_Pendentes_Listar.sql',
             'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/Carga_SIS_Habilitacao.sql', 'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql']
ORDEM_P30D = ['objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_P02D = ['objetos/FIN/FIN.fn_FIN_Ocorrencia_Serie.sql', 'objetos/FIN/FIN.fn_FIN_Ocorrencia_Datas.sql', 'objetos/FIN/FIN.FIN_Ocorrencia_Listar.sql']
ORDEM_P02E1 = ['objetos/FIN/FIN.FIN_Ocorrencia_Gerar.sql', 'objetos/FIN/FIN.FIN_Ocorrencia_Automatica_Processar.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Rotina.sql', 'objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql']
ORDEM_P02E2 = ['objetos/FIN/FIN.fn_FIN_Agenda_Base.sql', 'objetos/FIN/FIN.FIN_Agenda_Listar.sql', 'objetos/FIN/FIN.FIN_Agenda_Periodos.sql', 'objetos/FIN/FIN.FIN_Agenda_Resumo.sql', 'objetos/SIS/Carga_SIS_Preferencia.sql']
ORDEM_P02C2 = ['objetos/MIG/MIG.Ocorrencia_Resposta.sql', 'objetos/MIG/Carga_MIG_Ocorrencia_Resposta.sql', 'objetos/MIG/MIG.MIG_Ocorrencias_Processar.sql']
ORDEM_P02E2B = ['objetos/FIN/FIN.fn_FIN_Ocorrencia_Serie.sql']
ORDEM_P33A1 = ['objetos/CAD/CAD.Indice.sql', 'objetos/FIN/FIN.Parcela_Reajuste.sql', 'objetos/CAD/CAD.fn_CAD_Indice_Numero.sql', 'objetos/CAD/CAD.CAD_Indice_Valor_Gravar.sql', 'objetos/CAD/CAD.CAD_Indice_Valor_Listar.sql', 'objetos/CAD/Carga_CAD_Indice.sql', 'objetos/CAD/Carga_CAD_Item.sql', 'objetos/CAD/Carga_CAD_Auditoria_Triggers.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql']
ORDEM_P33A1_MIG = ['objetos/MIG/MIG.DePara_Reajuste_Grupo.sql', 'objetos/MIG/Carga_MIG_DePara_Reajuste_Grupo.sql', 'objetos/MIG/MIG.MIG_Reajuste_Processar.sql']
ORDEM_P33A2 = ['objetos/FIN/FIN.Reajuste.sql', 'objetos/FIN/FIN.fn_FIN_Tipo_Parcela_Nome.sql', 'objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql', 'objetos/FIN/FIN.FIN_Reajuste_Desfazer.sql', 'objetos/FIN/FIN.FIN_Reajuste_Listar.sql', 'objetos/FIN/FIN.FIN_Reajuste_Planilha_Listar.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql']
ORDEM_P33A3 = ['objetos/CAD/CAD.CAD_Indice_Listar.sql']
ORDEM_P33B = ['objetos/FIN/FIN.Livro_Abertura.sql', 'objetos/FIN/FIN.Livro_Entrega.sql', 'objetos/FIN/FIN.fn_FIN_Livro_Regras.sql', 'objetos/FIN/FIN.fn_FIN_Livro_Linhas.sql', 'objetos/FIN/FIN.fn_FIN_Livro_Aberturas.sql', 'objetos/FIN/FIN.fn_FIN_Livro_Assinatura.sql', 'objetos/FIN/FIN.FIN_Livro_Caixa_Listar.sql', 'objetos/FIN/FIN.FIN_Livro_Caixa_Resumo.sql', 'objetos/FIN/FIN.FIN_Livro_Entrega_Gravar.sql', 'objetos/FIN/FIN.FIN_Livro_Entrega_Cancelar.sql', 'objetos/FIN/FIN.FIN_Livro_Entrega_Listar.sql', 'objetos/FIN/FIN.FIN_Livro_Entrega_Conferir_Processar.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/FIN/Carga_FIN_Livro.sql', 'objetos/SIS/Carga_SIS_Rotina.sql', 'objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql']
ORDEM_P33B3 = ['objetos/FIN/FIN.FIN_Livro_Entrega_Gravar.sql', 'objetos/SIS/Carga_SIS_Anexo_Tipo.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/FIN.FIN_Livro_Abertura_Listar.sql', 'objetos/FIN/FIN.FIN_Livro_Abertura_Gravar.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/BANCO/BANCO.BANCO_Caixa_Fechar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Aceitar_Altas.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Confirmar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Regras_Aplicar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Situacao_Gravar.sql', 'objetos/BANCO/BANCO.BANCO_Extrato_Importar.sql', 'objetos/BANCO/BANCO.BANCO_Extrato_Listar.sql', 'objetos/FIN/FIN.FIN_Baixa_Estornar.sql', 'objetos/FIN/FIN.FIN_Baixa_Gravar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Gravar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Listar.sql', 'objetos/FIN/FIN.FIN_Ocorrencia_Gerar.sql', 'objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql', 'objetos/FIN/FIN.FIN_Transferencia_Estornar.sql', 'objetos/FIN/FIN.FIN_Transferencia_Gravar.sql', 'objetos/SIS/SIS.SIS_Habilitacao_Gravar.sql']
ORDEM_P33B4 = ['objetos/FIN/FIN.FIN_Livro_Caixa_Resumo.sql']
ORDEM_P36 = ['objetos/SIS/Carga_SIS_Preferencia.sql']
ORDEM_P02F6A = ['objetos/SIS/Carga_SIS_Parametro.sql']
ORDEM_P02F4 = ['objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_P02G_MIG = ['objetos/MIG/Carga_MIG_DePara_Livro.sql', 'objetos/MIG/MIG.MIG_Livro_Processar.sql']
ORDEM_P02G = ['objetos/FIN/FIN.Livro_Linha_Migrada.sql', 'objetos/FIN/FIN.fn_FIN_Livro_Linhas.sql', 'objetos/FIN/FIN.FIN_Livro_Caixa_Listar.sql', 'objetos/FIN/FIN.FIN_Vencimento_Conferir.sql', 'objetos/FIN/Carga_FIN_Parametro.sql']
ORDEM_P02F3E_MIG = ['objetos/MIG/Carga_MIG_Empresa_Livro_Contabil.sql']
ORDEM_P02F3 = ['objetos/CAD/CAD.Empresa.sql', 'objetos/CAD/CAD.CAD_Empresa_Gravar.sql', 'objetos/CAD/CAD.CAD_Empresa_Obter.sql', 'objetos/FIN/FIN.fn_FIN_Livro_Aberturas.sql', 'objetos/CAD/CAD.CAD_Indice_Gravar.sql', 'objetos/FIN/FIN.fn_FIN_Livro_Linhas.sql', 'objetos/FIN/FIN.FIN_Livro_Caixa_Listar.sql', 'objetos/FIN/FIN.FIN_Livro_Entrega_Conferir_Processar.sql', 'objetos/CAD/Carga_CAD_Indice.sql', 'objetos/FIN/Carga_FIN_Parametro.sql']
ORDEM_P34A = ['objetos/SIS/SIS.Modulo.sql', 'objetos/SIS/SIS.Item.sql', 'objetos/SIS/SIS.Item_Ficha.sql',
              'objetos/SIS/SIS.SIS_Menu_Listar.sql', 'objetos/SIS/SIS.SIS_Ficha_Listar.sql',
              'objetos/SIS/SIS.SIS_Modulo_Listar.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql']
ORDEM_P33B3_MIG = ['objetos/MIG/MIG.MIG_Cadastros_Processar.sql', 'objetos/MIG/MIG.MIG_Movimento_Preparar.sql', 'objetos/MIG/MIG.MIG_Movimento_Transformar.sql']
ORDEM_P02C = ['objetos/MIG/MIG.Tabelas_Access.sql', 'objetos/MIG/MIG.MIG_Carga_Processar.sql', 'objetos/MIG/MIG.MIG_Ocorrencias_Processar.sql']
ORDEM_P02B = ['objetos/FIN/FIN.Ocorrencia.sql', 'objetos/FIN/FIN.Ocorrencia_Geracao.sql', 'objetos/FIN/FIN.fn_FIN_Ocorrencia_Datas.sql',
              'objetos/FIN/FIN.FIN_Lancamento_Cancelar.sql',
              'objetos/FIN/FIN.FIN_Ocorrencia_Gerar.sql', 'objetos/FIN/FIN.FIN_Ocorrencia_Lote_Listar.sql', 'objetos/FIN/FIN.FIN_Ocorrencia_Lote_Desfazer.sql',
              'objetos/FIN/FIN.FIN_Lancamento_Gravar.sql', 'objetos/FIN/FIN.tg_FIN_Baixa_Ocorrencia.sql',
              'objetos/SIS/Carga_SIS_Acao.sql', 'objetos/FIN/Carga_FIN_Item.sql']
ORDEM_P02A = ['objetos/FIN/FIN.Ocorrencia.sql', 'objetos/FIN/FIN.fn_FIN_Ocorrencia_Serie.sql', 'objetos/FIN/FIN.fn_FIN_Ocorrencia_Datas.sql',
              'objetos/FIN/FIN.FIN_Ocorrencia_Listar.sql', 'objetos/FIN/FIN.FIN_Ocorrencia_Obter.sql', 'objetos/FIN/FIN.FIN_Ocorrencia_Previa_Listar.sql',
              'objetos/FIN/FIN.FIN_Ocorrencia_Gravar.sql',
              'objetos/FIN/Carga_FIN_Item.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql']
ORDEM_P01B = ['objetos/SIS/SIS.SIS_Feriado_Listar.sql', 'objetos/SIS/SIS.SIS_Feriado_Gravar.sql',
              'objetos/SIS/SIS.SIS_Calendario_Situacao_Obter.sql', 'objetos/SIS/SIS.SIS_Calendario_Refazer.sql', 'objetos/SIS/SIS.SIS_Calendario_Processar.sql',
              'objetos/SIS/SIS.SIS_Parametro_Gravar.sql',
              'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/Carga_SIS_Feriado.sql', 'objetos/SIS/Carga_SIS_Rotina.sql', 'objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql',
              'objetos/CAD/Carga_CAD_Item.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql']
ORDEM_P01A = ['objetos/SIS/SIS.Feriado.sql', 'objetos/SIS/SIS.Calendario.sql',
              'objetos/SIS/SIS.fn_SIS_Pascoa.sql', 'objetos/SIS/SIS.fn_SIS_Feriado_Datas.sql', 'objetos/SIS/SIS.fn_SIS_Dia_Util.sql',
              'objetos/SIS/SIS.fn_SIS_Dia_Util_Ajustar.sql', 'objetos/SIS/SIS.fn_SIS_Dia_Util_Somar.sql', 'objetos/FIN/FIN.fn_FIN_Vencimento_Ajustar.sql',
              'objetos/SIS/SIS.SIS_Calendario_Gerar.sql', 'objetos/SIS/SIS.tg_SIS_Feriado_Calendario.sql',
              'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Feriado.sql',
              'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql']
ORDEM_P39A = ['objetos/SIS/SIS.Saida.sql', 'objetos/SIS/SIS.SIS_Saida_Obter.sql', 'objetos/SIS/SIS.SIS_Saida_Gravar.sql',
              'objetos/SIS/SIS.SIS_Saida_Destinatarios_Listar.sql', 'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/Carga_SIS_Acao.sql',
              'objetos/SIS/Carga_SIS_Saida_Acoes.sql']
ORDEM_P39B = ['objetos/FIN/FIN.Custo_Linha_Migrada.sql', 'objetos/FIN/FIN.fn_FIN_Custo_Linhas.sql', 'objetos/FIN/FIN.FIN_Custo_Resumo.sql',
              'objetos/FIN/FIN.FIN_Custo_Listar.sql', 'objetos/FIN/FIN.FIN_Custo_Alvos_Listar.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/Carga_FIN_Item.sql',
              'objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Saida_Acoes.sql']
ORDEM_P39B_MIG = ['objetos/MIG/MIG.MIG_Custo_Processar.sql']
ORDEM_P44A = ['objetos/FIN/FIN.Custo_Linha_Migrada.sql', 'objetos/FIN/FIN.fn_FIN_Custo_Linhas.sql', 'objetos/FIN/FIN.FIN_Custo_Resumo.sql',
              'objetos/FIN/FIN.FIN_Custo_Listar.sql', 'objetos/FIN/Carga_FIN_Parametro.sql']
ORDEM_P44A2 = ['objetos/FIN/FIN.FIN_Custo_Plano_Resumo.sql', 'objetos/FIN/FIN.FIN_Custo_Plano_Listar.sql']
ORDEM_P44B = ['objetos/FIN/FIN.Nota_Fiscal_Migrada.sql', 'objetos/FIN/FIN.fn_FIN_Nota_Fiscal_Linhas.sql', 'objetos/FIN/FIN.FIN_Nota_Fiscal_Listar.sql', 'objetos/FIN/FIN.FIN_Custo_Alvos_Listar.sql',
              'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Saida_Acoes.sql']
ORDEM_P44B_MIG = ['objetos/MIG/MIG.MIG_Nota_Fiscal_Processar.sql']
ORDEM_P44E = ['objetos/FIN/FIN.FIN_Valor_Atualizado_Listar.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql']
ORDEM_P44F_MIG = ['objetos/MIG/MIG.MIG_Saldo_Contrato_Conferencia_Listar.sql']
ORDEM_P44H = ['objetos/FIN/FIN.FIN_Lancamento_Listar.sql', 'objetos/FIN/FIN.FIN_Parceiro_Movimento_Resumo.sql', 'objetos/FIN/Carga_FIN_Parametro.sql']
ORDEM_P44D = ['objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql', 'objetos/FIN/FIN.FIN_Reajuste_Desfazer.sql']
ORDEM_P44A_MIG = ['objetos/MIG/MIG.MIG_Custo_Processar.sql']
ORDEM_P39E = ['objetos/SIS/Carga_SIS_Versao_Nota.sql', 'objetos/SIS/Carga_SIS_Versao.sql']
ORDEM_P44V = list(ORDEM_P39E)
ORDEM_R18 = ['objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/FIN.fn_FIN_Livro_Linhas.sql']
ORDEM_R16A = ['objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Saida_Acoes.sql', 'objetos/FIN/FIN.FIN_Receitas_Recebidas_Listar.sql', 'objetos/FIN/FIN.FIN_Custo_Alvos_Listar.sql']
ORDEM_R05A = ['objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/FIN.FIN_Baixa_Gravar.sql', 'objetos/FIN/FIN.FIN_Baixa_Estornar.sql']
ORDEM_R05B = ['objetos/BANCO/BANCO.Extrato_Linha.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Confirmar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Situacao_Gravar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Listar.sql']
ORDEM_R06 = ['objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/BANCO/BANCO.fn_BANCO_Linha_Parcelas.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Parcelas_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Baixar.sql']
ORDEM_R09A = ['objetos/BANCO/BANCO.BANCO_Conciliacao_Transferir.sql']
ORDEM_R09B = ['objetos/BANCO/BANCO.Regra_Classificacao.sql', 'objetos/BANCO/BANCO.fn_BANCO_Regra_Escolher.sql', 'objetos/BANCO/BANCO.BANCO_Regra_Gravar.sql', 'objetos/BANCO/BANCO.BANCO_Regra_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar_Obter.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Transferir.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Regras_Aplicar.sql']
ORDEM_R10A = ['objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Saida_Acoes.sql', 'objetos/FIN/FIN.FIN_Aplicacao_Contas_Listar.sql', 'objetos/FIN/FIN.FIN_Aplicacao_Resgate_Gravar.sql', 'objetos/FIN/FIN.FIN_Aplicacao_Rendimentos_Listar.sql']
ORDEM_BA_A = ['objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/BANCO/BANCO.Extrato_Linha.sql', 'objetos/BANCO/BANCO.fn_BANCO_Baixa_Auto_Candidatas.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Baixa_Auto.sql']
ORDEM_BA_C = ['objetos/BANCO/BANCO.BANCO_Conciliacao_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Baixa_Auto_Estornar.sql']
ORDEM_V35A = ['objetos/SIS/SIS.SIS_Rotina_Processar.sql', 'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/SIS.SIS_Saude_Diaria_Processar.sql', 'objetos/SIS/Carga_SIS_Rotina.sql']
ORDEM_V35V = list(ORDEM_P39E)
ORDEM_V36V = list(ORDEM_P39E)
ORDEM_R11 = ['objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/BANCO/BANCO.BANCO_Extrato_Importar.sql']
ORDEM_P49 = ['objetos/SIS/Carga_SIS_Acao.sql', 'objetos/SIS/Carga_SIS_Perfil_Padrao.sql', 'objetos/CAD/Carga_CAD_Item.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql', 'objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql', 'objetos/BANCO/BANCO.BANCO_Conta_Gravar.sql', 'objetos/BANCO/BANCO.BANCO_Conta_Saldo_Inicial_Gravar.sql']
ORDEM_P50 = ['objetos/SIS/SIS.Parametro.sql', 'objetos/SIS/SIS.fn_SIS_Parametro_Numerar.sql', 'objetos/SIS/SIS.fn_SIS_Email_Aviso_Teste.sql',
             'objetos/SIS/SIS.SIS_Parametro_Listar.sql', 'objetos/SIS/SIS.SIS_Calendario_Processar.sql',
             'objetos/FIN/FIN.FIN_Livro_Entrega_Conferir_Processar.sql', 'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql',
             'objetos/SIS/Carga_SIS_Parametro_Numero.sql']
ORDEM_P50B = ['objetos/SIS/SIS.SIS_Parametro_Numero_Listar.sql']
ORDEM_P50B2A = ['objetos/SIS/SIS.Tela_Parametro.sql', 'objetos/SIS/SIS.SIS_Tela_Parametro_Listar.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_P50B2B = ['objetos/SIS/SIS.Email_Tipo_Dica.sql', 'objetos/SIS/SIS.fn_SIS_Email_Rodape_Parametros.sql', 'objetos/SIS/SIS.fn_SIS_Email_HTML.sql',
                'objetos/SIS/SIS.SIS_Email_Enfileirar.sql', 'objetos/SIS/SIS.SIS_Backup_Conferir_Processar.sql', 'objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql']
ORDEM_AMA = ['objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql',
             'objetos/FIN/FIN.FIN_Arquivo_Morto_Listar.sql', 'objetos/FIN/FIN.FIN_Arquivo_Morto_Filtros_Listar.sql']
ORDEM_AMB = ['objetos/SIS/Carga_SIS_Tela_Parametro.sql', 'objetos/FIN/FIN.FIN_Arquivo_Morto_Listar.sql']
ORDEM_AMC1 = ['objetos/SIS/Carga_SIS_Acao.sql', 'objetos/SIS/Carga_SIS_Perfil_Padrao.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/FIN/Carga_FIN_Parametro.sql',
              'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql', 'objetos/FIN/FIN.Arquivo_Morto.sql', 'objetos/FIN/FIN.Arquivo_Morto_Retorno.sql',
              'objetos/FIN/FIN.FIN_Arquivo_Morto_Listar.sql', 'objetos/FIN/FIN.FIN_Arquivo_Morto_Retornar.sql', 'objetos/FIN/FIN.FIN_Arquivo_Morto_Retorno_Desfazer.sql',
              'objetos/FIN/Carga_FIN_Arquivo_Morto_DePara.sql']
ORDEM_P11 = ['objetos/SIS/SIS.fn_SIS_Email_Rodape_Contato.sql', 'objetos/SIS/SIS.fn_SIS_Email_HTML.sql', 'objetos/SIS/SIS.SIS_Email_Enfileirar.sql',
             'objetos/SIS/SIS.SIS_Comunicado_Previa_Gerar.sql', 'objetos/SIS/SIS.SIS_Saida_Gravar.sql', 'objetos/FIN/FIN.FIN_Livro_Entrega_Gravar.sql']
ORDEM_P37 = ['objetos/CAD/CAD.Plano_Conta.sql', 'objetos/CAD/Carga_CAD_Auditoria_Triggers.sql', 'objetos/CAD/CAD.CAD_Plano_Conta_Gravar.sql', 'objetos/CAD/CAD.CAD_Plano_Conta_Listar.sql',
             'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql', 'objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql',
             'objetos/FIN/FIN.fn_FIN_Lancamento_Pendencias_Simular.sql', 'objetos/FIN/FIN.fn_FIN_Lancamento_Pendencias.sql', 'objetos/SIS/SIS.SIS_Parametro_Conferir.sql',
             'objetos/FIN/FIN.fn_FIN_Documento_Aviso.sql', 'objetos/FIN/FIN.FIN_Documento_Aviso_Listar.sql', 'objetos/FIN/FIN.FIN_Documento_Aviso_Processar.sql', 'objetos/SIS/Carga_SIS_Rotina.sql']
ORDEM_R1 = ['objetos/SIS/Carga_SIS_Acao.sql', 'objetos/SIS/Carga_SIS_Perfil_Padrao.sql', 'objetos/FIN/Carga_FIN_Item.sql',
            'objetos/FIN/FIN.FIN_Lancamento_Parceiro_Corrigir.sql', 'objetos/FIN/FIN.FIN_Lancamento_Obter.sql']
ORDEM_P29A = ['objetos/SIS/SIS.fn_SIS_Valor_Extenso.sql', 'objetos/FIN/FIN.Recibo_Numeracao.sql', 'objetos/FIN/FIN.Recibo.sql', 'objetos/FIN/FIN.Recibo_Item.sql',
              'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql', 'objetos/FIN/FIN.tg_FIN_Baixa_Recibo.sql', 'objetos/FIN/Carga_FIN_Parametro.sql',
              'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql', 'objetos/FIN/FIN.FIN_Recibo_Emitir.sql']
ORDEM_P29D = ['objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql',
              'objetos/SIS/SIS.SIS_Saida_Gravar.sql', 'objetos/FIN/FIN.FIN_Recibo_Emitir.sql']
ORDEM_B1A = ['objetos/COBR/COBR.Convenio.sql', 'objetos/COBR/COBR.Nosso_Numero.sql',
             'objetos/COBR/COBR.fn_COBR_Modulo11.sql', 'objetos/COBR/COBR.fn_COBR_Modulo10.sql', 'objetos/COBR/COBR.fn_COBR_Nosso_Numero.sql',
             'objetos/COBR/COBR.fn_COBR_Boleto_Codigo.sql', 'objetos/COBR/COBR.COBR_Convenio_Listar.sql', 'objetos/COBR/COBR.COBR_Convenio_Gravar.sql',
             'objetos/COBR/COBR.COBR_Nosso_Numero_Ajustar.sql', 'objetos/COBR/Carga_COBR_Item.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql',
             'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql']
ORDEM_B1B = ['objetos/COBR/COBR.Boleto.sql', 'objetos/COBR/COBR.Boleto_Historico.sql', 'objetos/COBR/COBR.tg_COBR_Boleto_Historico.sql',
             'objetos/COBR/COBR.fn_COBR_Lancamento_Boletos.sql', 'objetos/COBR/COBR.COBR_Boleto_Emitir.sql', 'objetos/COBR/COBR.COBR_Boleto_Cancelar.sql',
             'objetos/COBR/COBR.COBR_Boleto_Obter.sql', 'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql']
ORDEM_B1C = ['objetos/FIN/FIN.tg_FIN_Parcela_Boleto.sql', 'objetos/FIN/FIN.tg_FIN_Lancamento_Boleto.sql', 'objetos/FIN/FIN.tg_FIN_Baixa_Boleto.sql',
             'objetos/FIN/FIN.tg_FIN_Baixa_Ocorrencia.sql', 'objetos/FIN/FIN.FIN_Lancamento_Trava_Conferir.sql', 'objetos/FIN/FIN.FIN_Lancamento_Gravar.sql',
             'objetos/FIN/FIN.FIN_Lancamento_Cancelar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Parceiro_Corrigir.sql', 'objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql',
             'objetos/FIN/FIN.FIN_Reajuste_Desfazer.sql', 'objetos/FIN/FIN.FIN_Baixa_Gravar.sql']
ORDEM_R24 = ['objetos/BANCO/BANCO.Movimento.sql', 'objetos/BANCO/BANCO.fn_BANCO_Conta_Saldo.sql', 'objetos/BANCO/BANCO.fn_BANCO_Conciliacao_Candidatos.sql',
             'objetos/BANCO/BANCO.BANCO_Movimento_Transito_Gravar.sql', 'objetos/BANCO/BANCO.BANCO_Extrato_Listar.sql', 'objetos/BANCO/BANCO.BANCO_Saldo_Listar.sql',
             'objetos/BANCO/BANCO.BANCO_Conta_Saldo_Inicial_Gravar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Movimentos_Listar.sql',
             'objetos/BANCO/BANCO.BANCO_Conciliacao_Confirmar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Resumo.sql',
             'objetos/FIN/FIN.FIN_Baixa_Estornar.sql', 'objetos/FIN/FIN.FIN_Transferencia_Estornar.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql']
ORDEM_B2B = ['objetos/COBR/Carga_COBR_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql',
             'objetos/COBR/COBR.COBR_Boleto_Obter.sql']
ORDEM_B2C = ['objetos/COBR/COBR.Boleto_Saida.sql', 'objetos/COBR/COBR.fn_COBR_Boleto_Impressao.sql', 'objetos/COBR/COBR.vw_COBR_Boleto_Documento.sql',
             'objetos/COBR/COBR.COBR_Boleto_Obter.sql', 'objetos/COBR/COBR.COBR_Boleto_Impressao_Listar.sql', 'objetos/COBR/COBR.COBR_Boleto_Saida_Gravar.sql',
             'objetos/COBR/Carga_COBR_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_B3A = ['objetos/COBR/COBR.Convenio.sql', 'objetos/COBR/COBR.Remessa_Numero.sql', 'objetos/COBR/COBR.Remessa.sql', 'objetos/COBR/COBR.Remessa_Arquivo.sql',
             'objetos/COBR/COBR.Remessa_Item.sql', 'objetos/COBR/COBR.fn_COBR_Texto_Cnab.sql', 'objetos/COBR/COBR.fn_COBR_Remessa_Boletos.sql',
             'objetos/COBR/COBR.fn_COBR_Remessa_Recusa.sql', 'objetos/COBR/COBR.COBR_Remessa_Previa_Listar.sql', 'objetos/COBR/COBR.COBR_Remessa_Numero_Ajustar.sql',
             'objetos/COBR/COBR.COBR_Convenio_Listar.sql', 'objetos/COBR/COBR.COBR_Convenio_Gravar.sql', 'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql']
ORDEM_B3B = ['objetos/COBR/COBR.fn_COBR_Remessa_Boletos.sql', 'objetos/COBR/COBR.fn_COBR_Remessa_Linhas.sql', 'objetos/COBR/COBR.fn_COBR_Remessa_Conferir.sql',
             'objetos/COBR/COBR.COBR_Remessa_Gerar.sql']
ORDEM_B3C = ['objetos/COBR/COBR.Remessa_Download.sql', 'objetos/COBR/COBR.fn_COBR_Remessa_Regras.sql', 'objetos/COBR/COBR.COBR_Remessa_Listar.sql',
             'objetos/COBR/COBR.COBR_Remessa_Arquivo_Obter.sql', 'objetos/COBR/COBR.COBR_Remessa_Enviada_Gravar.sql', 'objetos/COBR/COBR.COBR_Remessa_Desfazer.sql',
             'objetos/COBR/Carga_COBR_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_B4A = ['objetos/COBR/COBR.Retorno.sql', 'objetos/COBR/COBR.Retorno_Arquivo.sql', 'objetos/COBR/COBR.Retorno_Item.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Linhas.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Movimentos.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Motivo.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Ler.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Abrir.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql', 'objetos/COBR/COBR.COBR_Retorno_Previa_Listar.sql', 'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql']
ORDEM_B4B = ['objetos/COBR/COBR.Retorno.sql', 'objetos/COBR/COBR.Retorno_Item.sql', 'objetos/COBR/COBR.fn_COBR_Pix_Copia_Cola.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Prova_Envio.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql', 'objetos/COBR/COBR.COBR_Retorno_Previa_Listar.sql', 'objetos/COBR/COBR.COBR_Retorno_Processar.sql', 'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql']
ORDEM_B4C = ['objetos/COBR/COBR.Retorno_Item.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Parcela.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql', 'objetos/FIN/FIN.tg_FIN_Baixa_Boleto.sql', 'objetos/COBR/COBR.COBR_Retorno_Processar.sql', 'objetos/COBR/COBR.COBR_Retorno_Baixar.sql', 'objetos/COBR/COBR.COBR_Retorno_Credito_Processar.sql', 'objetos/SIS/Carga_SIS_Rotina.sql', 'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql']
ORDEM_B4D1 = ['objetos/COBR/COBR.Retorno_Item.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Parcela.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_De_Fora_Item.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_De_Fora_Parcelas.sql', 'objetos/FIN/FIN.tg_FIN_Baixa_Boleto.sql', 'objetos/COBR/COBR.COBR_Retorno_De_Fora_Listar.sql', 'objetos/COBR/COBR.COBR_Retorno_De_Fora_Baixar.sql', 'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql']
ORDEM_B4D2A = ['objetos/BANCO/BANCO.fn_BANCO_Conciliacao_Conjuntos.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Resumo.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Listar.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_B4D2B = ['objetos/BANCO/BANCO.fn_BANCO_Conciliacao_Conjuntos.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Auto_Aplicar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Regras_Aplicar.sql']
ORDEM_R27A = ['objetos/FIN/FIN.Reajuste_Dados.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql', 'objetos/FIN/FIN.FIN_Reajuste_Dados_Gravar.sql',
              'objetos/FIN/FIN.FIN_Reajuste_Dados_Desfazer.sql', 'objetos/FIN/FIN.FIN_Reajuste_Dados_Listar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Gravar.sql']
ORDEM_R27C = ['objetos/FIN/FIN.fn_FIN_Reajuste_Sem_Dados.sql', 'objetos/FIN/FIN.FIN_Reajuste_Sem_Dados_Listar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Obter.sql', 'objetos/FIN/FIN.FIN_Lancamento_Gravar.sql',
              'objetos/FIN/Carga_FIN_Item.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_B5A = ['objetos/COBR/COBR.Boleto_Site.sql', 'objetos/COBR/COBR.fn_COBR_Boleto_Site_Recusa.sql', 'objetos/COBR/COBR.COBR_Boleto_Site_Listar.sql', 'objetos/COBR/COBR.COBR_Boleto_Site_Gravar.sql',
             'objetos/COBR/COBR.COBR_Boleto_Emitir.sql', 'objetos/FIN/FIN.FIN_Lancamento_Obter.sql', 'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql']
ORDEM_B5B = ['objetos/COBR/COBR.fn_COBR_Parcelas_Sem_Boleto.sql', 'objetos/COBR/COBR.COBR_Convenio_Sem_Boleto_Listar.sql', 'objetos/COBR/COBR.COBR_Convenio_Conta_Listar.sql',
             'objetos/COBR/COBR.COBR_Convenio_Boleto_Site_Marcar.sql', 'objetos/COBR/COBR.COBR_Convenio_Listar.sql', 'objetos/COBR/COBR.COBR_Convenio_Gravar.sql',
             'objetos/FIN/FIN.FIN_Lancamento_Gravar.sql', 'objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql', 'objetos/FIN/FIN.FIN_Reajuste_Dados_Gravar.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_B5C1 = ['objetos/COBR/COBR.fn_COBR_Boleto_Pago_Pendente.sql', 'objetos/COBR/COBR.fn_COBR_Boleto_Filtro.sql', 'objetos/COBR/COBR.COBR_Boleto_Listar.sql', 'objetos/COBR/COBR.COBR_Boleto_Resumo.sql',
              'objetos/COBR/COBR.COBR_Boleto_Obter.sql', 'objetos/FIN/FIN.FIN_Lancamento_Gravar.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_B5C2 = ['objetos/COBR/COBR.fn_COBR_Lancamento_Boletos_Site.sql', 'objetos/COBR/COBR.COBR_Boleto_A_Emitir_Listar.sql', 'objetos/COBR/COBR.COBR_Boleto_Emitir.sql', 'objetos/COBR/COBR.COBR_Boleto_Cancelar.sql',
              'objetos/COBR/COBR.COBR_Boleto_Impressao_Listar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Cancelar.sql', 'objetos/SIS/SIS.SIS_Lixeira_Excluir.sql', 'objetos/FIN/FIN.FIN_Ocorrencia_Lote_Desfazer.sql']
ORDEM_B5D = ['objetos/COBR/COBR.COBR_Remessa_Convenio_Listar.sql', 'objetos/COBR/COBR.COBR_Remessa_Listar.sql']
ORDEM_B5E = ['objetos/COBR/COBR.Retorno_Item.sql',
             'objetos/COBR/COBR.fn_COBR_Boleto_Pago_Pendente.sql',
             'objetos/COBR/COBR.fn_COBR_Retorno_De_Fora_Parcelas.sql',
             'objetos/COBR/COBR.fn_COBR_Retorno_Item_Regras.sql',
             'objetos/COBR/COBR.COBR_Retorno_De_Fora_Listar.sql',
             'objetos/COBR/COBR.COBR_Retorno_De_Fora_Buscar.sql',
             'objetos/COBR/COBR.COBR_Retorno_Listar.sql',
             'objetos/COBR/COBR.COBR_Retorno_Item_Listar.sql',
             'objetos/COBR/COBR.COBR_Retorno_Item_Resolver.sql',
             'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql',
             'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_B5F = ['objetos/COBR/COBR.fn_COBR_Parcela_Boleto.sql',
             'objetos/FIN/FIN.FIN_Lancamento_Listar.sql',
             'objetos/FIN/FIN.FIN_Lancamento_Obter.sql']
ORDEM_B6A = ['objetos/COBR/Carga_COBR_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql',
             'objetos/CAD/CAD.fn_CAD_Pessoa_Emails_Cobranca.sql', 'objetos/COBR/COBR.fn_COBR_Boleto_Encargos.sql', 'objetos/COBR/COBR.fn_COBR_Boleto_Saida_Regra.sql',
             'objetos/SIS/SIS.SIS_Saida_Gravar.sql', 'objetos/FIN/FIN.FIN_Recibo_Emitir.sql', 'objetos/COBR/COBR.COBR_Boleto_Emitir.sql',
             'objetos/COBR/COBR.COBR_Boleto_Impressao_Listar.sql', 'objetos/COBR/COBR.COBR_Boleto_Saida_Gravar.sql', 'objetos/COBR/COBR.COBR_Boleto_Email_Listar.sql']
ORDEM_R31 = ['objetos/FIN/FIN.FIN_Aplicacao_Resgate_Gravar.sql']
ORDEM_B6B = ['objetos/SIS/SIS.SIS_Saida_Gravar.sql', 'objetos/COBR/COBR.COBR_Boleto_Email_Enviar.sql']
ORDEM_B6C = ['objetos/COBR/COBR.fn_COBR_Segunda_Via_Data_Recusa.sql', 'objetos/COBR/COBR.fn_COBR_Boleto_Segunda_Via.sql', 'objetos/COBR/COBR.COBR_Boleto_Obter.sql',
             'objetos/COBR/COBR.COBR_Boleto_Impressao_Listar.sql', 'objetos/COBR/COBR.COBR_Boleto_Email_Listar.sql']
ORDEM_B7A = ['objetos/COBR/COBR.Api_Pedido.sql',
             'objetos/COBR/COBR.Api_Pedido_Log.sql',
             'objetos/COBR/Carga_COBR_Parametro.sql',
             'objetos/SIS/Carga_SIS_Parametro_Numero.sql',
             'objetos/SIS/Carga_SIS_Tela_Parametro.sql',
             'objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql',
             'objetos/COBR/COBR.fn_COBR_Api_Ambiente.sql',
             'objetos/COBR/COBR.tg_COBR_Boleto_Api.sql',
             'objetos/COBR/COBR.COBR_Api_Pedido_Capturar.sql',
             'objetos/COBR/COBR.COBR_Api_Pedido_Avisar.sql',
             'objetos/COBR/COBR.COBR_Api_Pedido_Resultado_Gravar.sql',
             'objetos/COBR/COBR.COBR_Api_Pedido_Reenviar.sql',
             'objetos/COBR/COBR.COBR_Boleto_Cancelar.sql',
             'objetos/COBR/COBR.COBR_Convenio_Gravar.sql']

ORDEM_B7B3 = ['objetos/COBR/COBR.COBR_Convenio_Listar.sql',
              'objetos/COBR/COBR.COBR_Convenio_Conexao_Obter.sql']
ORDEM_B7C1 = ['objetos/COBR/Carga_COBR_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql',
              'objetos/COBR/COBR.COBR_Api_Registro_Obter.sql']
ORDEM_B7C2 = ['objetos/COBR/COBR.COBR_Api_Pedido_Avisar.sql', 'objetos/COBR/COBR.COBR_Api_Pedido_Capturar.sql', 'objetos/COBR/COBR.COBR_Api_Pedido_Resultado_Gravar.sql']
ORDEM_B7D = ['objetos/COBR/COBR.fn_COBR_Remessa_Boletos.sql', 'objetos/COBR/COBR.fn_COBR_Remessa_Recusa.sql']
ORDEM_B7E = ['objetos/COBR/COBR.Retorno.sql', 'objetos/COBR/COBR.Api_Pagos.sql',
             'objetos/COBR/Carga_COBR_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql',
             'objetos/COBR/COBR.fn_COBR_Retorno_Outro_Caminho.sql',
             'objetos/COBR/COBR.fn_COBR_Retorno_Pagamento.sql',
             'objetos/COBR/COBR.fn_COBR_Retorno_Abrir.sql',
             'objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql',
             'objetos/COBR/COBR.fn_COBR_Retorno_De_Fora_Item.sql',
             'objetos/COBR/COBR.fn_COBR_Api_Pagos_Ler.sql',
             'objetos/COBR/COBR.COBR_Retorno_Baixar.sql',
             'objetos/COBR/COBR.COBR_Retorno_De_Fora_Listar.sql',
             'objetos/COBR/COBR.COBR_Retorno_De_Fora_Baixar.sql',
             'objetos/COBR/COBR.COBR_Retorno_Item_Resolver.sql',
             'objetos/COBR/COBR.COBR_Retorno_Item_Listar.sql',
             'objetos/COBR/COBR.COBR_Retorno_Listar.sql',
             'objetos/COBR/COBR.COBR_Api_Pagos_Avisar.sql',
             'objetos/COBR/COBR.COBR_Api_Pagos_Capturar.sql',
             'objetos/COBR/COBR.COBR_Api_Pagos_Novos.sql',
             'objetos/COBR/COBR.COBR_Api_Pagos_Gravar.sql',
             'objetos/COBR/COBR.COBR_Api_Pagos_Concluir.sql',
             'objetos/COBR/Carga_COBR_Auditoria_Triggers.sql']
ORDEM_B7F = ['objetos/COBR/COBR.fn_COBR_Api_Pagos_Convenios.sql', 'objetos/COBR/COBR.COBR_Api_Pagos_Capturar.sql', 'objetos/COBR/COBR.COBR_Api_Pagos_Listar.sql',
             'objetos/COBR/COBR.COBR_Api_Pagos_Agora.sql', 'objetos/COBR/COBR.COBR_Api_Pedido_Listar.sql', 'objetos/COBR/COBR.COBR_Boleto_Emitir.sql']
ORDEM_P52A = ['objetos/SIS/SIS.Rotina.sql', 'objetos/SIS/SIS.SIS_Rotina_Listar.sql', 'objetos/SIS/Carga_SIS_Auditoria_Triggers.sql',
              'objetos/SIS/Carga_SIS_Rotina.sql', 'objetos/SIS/Carga_SIS_Backup.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_P52B = ['objetos/SIS/SIS.SIS_Rotina_Gravar.sql', 'objetos/SIS/SIS.SIS_Rotina_Execucao_Listar.sql']
ORDEM_B7G2 = ['objetos/COBR/Carga_COBR_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql',
              'objetos/COBR/COBR.vw_COBR_Boleto_Documento.sql', 'objetos/COBR/COBR.COBR_Boleto_Impressao_Listar.sql',
              'objetos/COBR/COBR.COBR_Boleto_Email_Listar.sql', 'objetos/COBR/COBR.COBR_Api_Registro_Obter.sql']
ORDEM_B7G4 = ['objetos/SIS/SIS.SIS_Log_Limpar_Processar.sql', 'objetos/SIS/Carga_SIS_Rotina.sql']
ORDEM_P53 = ['objetos/SIS/SIS.SIS_Grupo_Email_Listar.sql', 'objetos/SIS/SIS.SIS_Grupo_Email_Gravar.sql', 'objetos/SIS/Carga_SIS_Comunicado.sql',
             'objetos/SIS/Carga_SIS_Tabela_Config.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_PF1 = ['objetos/FIN/FIN.fn_FIN_Livro_Linhas.sql', 'objetos/FIN/FIN.fn_FIN_Baixa_Sugerir.sql', 'objetos/FIN/FIN.FIN_Valor_Atualizado_Listar.sql',
             'objetos/FIN/FIN.FIN_Baixa_Estornar.sql', 'objetos/FIN/FIN.FIN_Transferencia_Estornar.sql', 'objetos/FIN/FIN.FIN_Aplicacao_Resgate_Gravar.sql']
ORDEM_PF2 = ['objetos/SIS/SIS.SIS_Registro_Conflito_Obter.sql', 'objetos/FIN/FIN.FIN_Baixa_Gravar.sql', 'objetos/FIN/FIN.FIN_Transferencia_Gravar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Cancelar.sql',
             'objetos/COBR/COBR.COBR_Retorno_Baixar.sql', 'objetos/COBR/COBR.COBR_Retorno_De_Fora_Baixar.sql']
ORDEM_PF3 = ['objetos/SIS/SIS.fn_SIS_Item_Tem_Registro.sql', 'objetos/SIS/SIS.SIS_Anexo_Listar.sql', 'objetos/SIS/SIS.SIS_Anexo_Obter.sql', 'objetos/SIS/SIS.SIS_Anexo_Excluir.sql', 'objetos/SIS/SIS.SIS_Anexo_Gravar.sql',
             'objetos/SIS/SIS.SIS_Historico_Listar.sql', 'objetos/SIS/SIS.SIS_Historico_Desfazer_Previa.sql', 'objetos/SIS/SIS.SIS_Historico_Desfazer.sql', 'objetos/SIS/SIS.SIS_Lixeira_Excluir.sql']
ORDEM_PF4 = ['objetos/FIN/FIN.FIN_Livro_Caixa_Listar.sql', 'objetos/FIN/FIN.FIN_Livro_Caixa_Resumo.sql']
ORDEM_P31A = ['objetos/FIN/FIN.Mes_Fechado.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql',
              'objetos/SIS/Carga_SIS_Saida_Acoes.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql', 'objetos/FIN/FIN.fn_FIN_Fechamento_Conferencia.sql', 'objetos/FIN/FIN.FIN_Fechamento_Listar.sql',
              'objetos/FIN/FIN.FIN_Fechamento_Conferencia_Listar.sql', 'objetos/FIN/FIN.FIN_Fechamento_Documento_Listar.sql', 'objetos/FIN/FIN.FIN_Fechamento_Extrato_Listar.sql', 'objetos/FIN/FIN.FIN_Fechamento_Gravar.sql']
ORDEM_P25A = ['objetos/FIN/FIN.Conferencia_Caso.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Saida_Acoes.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql',
              'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql', 'objetos/FIN/FIN.fn_FIN_Conferencia_Regras.sql',
              'objetos/FIN/FIN.fn_FIN_Conferencia_Achados.sql', 'objetos/FIN/FIN.FIN_Conferencia_Executar.sql', 'objetos/FIN/FIN.FIN_Conferencia_Processar.sql', 'objetos/FIN/FIN.FIN_Conferencia_Listar.sql',
              'objetos/FIN/FIN.FIN_Conferencia_Situacao_Obter.sql', 'objetos/FIN/FIN.FIN_Conferencia_Gravar.sql', 'objetos/SIS/Carga_SIS_Rotina.sql', 'objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql']
ORDEM_P09A = ['objetos/FIN/FIN.Lancamento.sql', 'objetos/FIN/FIN.Credito.sql', 'objetos/FIN/FIN.vw_FIN_Credito.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Saida_Acoes.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql', 'objetos/FIN/FIN.FIN_Baixa_Gravar.sql', 'objetos/FIN/FIN.FIN_Baixa_Estornar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Parceiro_Corrigir.sql', 'objetos/FIN/FIN.FIN_Credito_Listar.sql', 'objetos/FIN/FIN.FIN_Credito_Uso_Listar.sql', 'objetos/FIN/FIN.FIN_Credito_Parcela_Listar.sql', 'objetos/FIN/FIN.FIN_Credito_Usar.sql']
ORDEM_P09C = ['objetos/FIN/FIN.fn_FIN_Conferencia_Regras.sql', 'objetos/FIN/FIN.fn_FIN_Conferencia_Achados.sql', 'objetos/COBR/COBR.fn_COBR_Retorno_Item_Regras.sql', 'objetos/COBR/COBR.COBR_Retorno_Item_Listar.sql', 'objetos/COBR/COBR.COBR_Retorno_A_Maior_Baixar.sql', 'objetos/BANCO/BANCO.BANCO_Conciliacao_Baixar.sql']
ORDEM_P40A = ['objetos/FIN/FIN.Renegociacao.sql', 'objetos/FIN/FIN.fn_FIN_Baixa_Encargo_Acordo.sql', 'objetos/FIN/Carga_FIN_Auditoria_Triggers.sql', 'objetos/SIS/Carga_SIS_Acao.sql', 'objetos/FIN/Carga_FIN_Item.sql', 'objetos/SIS/Carga_SIS_Perfil_Padrao.sql', 'objetos/FIN/Carga_FIN_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql', 'objetos/FIN/FIN.FIN_Baixa_Estornar.sql', 'objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql', 'objetos/FIN/FIN.FIN_Reajuste_Dados_Gravar.sql', 'objetos/FIN/FIN.FIN_Reajuste_Planilha_Listar.sql', 'objetos/FIN/FIN.FIN_Valor_Atualizado_Listar.sql', 'objetos/FIN/FIN.FIN_Receitas_Recebidas_Listar.sql', 'objetos/FIN/FIN.FIN_Lancamento_Obter.sql', 'objetos/FIN/FIN.FIN_Lancamento_Parceiro_Corrigir.sql', 'objetos/FIN/FIN.FIN_Renegociacao_Parcela_Listar.sql', 'objetos/FIN/FIN.FIN_Renegociacao_Listar.sql', 'objetos/FIN/FIN.FIN_Renegociacao_Gravar.sql', 'objetos/FIN/FIN.FIN_Renegociacao_Desfazer.sql']
ORDEM_I2 = ['objetos/IMOB/IMOB.Empreendimento.sql', 'objetos/IMOB/IMOB.Bloco.sql', 'objetos/IMOB/IMOB.Unidade.sql',
            'objetos/IMOB/IMOB.Vaga.sql', 'objetos/IMOB/IMOB.Unidade_Situacao.sql', 'objetos/IMOB/IMOB.fn_IMOB_Unidade_Nome.sql',
            'objetos/IMOB/IMOB.fn_IMOB_Pavimento_Nome.sql', 'objetos/IMOB/IMOB.fn_IMOB_Situacao_Nome.sql', 'objetos/IMOB/IMOB.fn_IMOB_Empreendimento_Conferencia.sql',
            'objetos/IMOB/IMOB.vw_IMOB_Unidade.sql', 'objetos/IMOB/IMOB.IMOB_Bloco_Excluir.sql', 'objetos/IMOB/IMOB.IMOB_Bloco_Gravar.sql',
            'objetos/IMOB/IMOB.IMOB_Bloco_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Empreendimento_Conferencia_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Empreendimento_Excluir.sql',
            'objetos/IMOB/IMOB.IMOB_Empreendimento_Gravar.sql', 'objetos/IMOB/IMOB.IMOB_Empreendimento_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Empreendimento_Obter.sql',
            'objetos/IMOB/IMOB.IMOB_Unidade_Excluir.sql', 'objetos/IMOB/IMOB.IMOB_Unidade_Gravar.sql', 'objetos/IMOB/IMOB.IMOB_Unidade_Listar.sql',
            'objetos/IMOB/IMOB.IMOB_Unidade_Lote_Gravar.sql', 'objetos/IMOB/IMOB.IMOB_Unidade_Obter.sql', 'objetos/IMOB/IMOB.IMOB_Unidade_Situacao_Gravar.sql',
            'objetos/IMOB/IMOB.IMOB_Unidade_Situacao_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Unidade_Trava_Conferir.sql', 'objetos/IMOB/IMOB.IMOB_Vaga_Excluir.sql',
            'objetos/IMOB/IMOB.IMOB_Vaga_Gravar.sql', 'objetos/IMOB/IMOB.IMOB_Vaga_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Vaga_Lote_Gravar.sql',
            'objetos/SIS/SIS.SIS_Registro_Conflito_Obter.sql', 'objetos/CAD/CAD.CAD_Centro_Custo_Gravar.sql', 'objetos/IMOB/Carga_IMOB_Auditoria_Triggers.sql',
            'objetos/SIS/SIS.rl_sistemacmj_api.sql', 'objetos/SIS/Carga_SIS_Acao.sql', 'objetos/IMOB/Carga_IMOB_Item.sql',
            'objetos/SIS/Carga_SIS_Saida_Acoes.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Tabela_Config.sql',
            'objetos/IMOB/Carga_IMOB_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_I3A = ['objetos/CAD/CAD.CAD_Seletor_Listar.sql', 'objetos/CAD/CAD.CAD_Indice_Listar.sql', 'objetos/CAD/CAD.CAD_Consulta_Config_Obter.sql',
             'objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_I3B = ['objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_I4A = ['objetos/IMOB/IMOB.Tabela_Preco.sql', 'objetos/IMOB/IMOB.Tabela_Preco_Item.sql', 'objetos/IMOB/IMOB.Condicao.sql',
             'objetos/IMOB/IMOB.Condicao_Item.sql', 'objetos/IMOB/IMOB.fn_IMOB_Condicao_Tipo_Nome.sql', 'objetos/IMOB/IMOB.fn_IMOB_Preco_Arredondar.sql',
             'objetos/IMOB/IMOB.fn_IMOB_Preco_Plano.sql', 'objetos/IMOB/IMOB.fn_IMOB_Tabela_Preco_Conferencia.sql', 'objetos/IMOB/IMOB.vw_IMOB_Preco_Vigente.sql',
             'objetos/IMOB/IMOB.IMOB_Condicao_Gravar.sql', 'objetos/IMOB/IMOB.IMOB_Condicao_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Preco_Plano_Listar.sql',
             'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Cancelar.sql', 'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Conferencia_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Gravar.sql',
             'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Item_Gravar.sql', 'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Item_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Listar.sql',
             'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Obter.sql', 'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Reajustar.sql', 'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Vigorar.sql',
             'objetos/IMOB/IMOB.tg_IMOB_Tabela_Preco_Item_Trava.sql', 'objetos/IMOB/IMOB.tg_IMOB_Condicao_Trava.sql', 'objetos/IMOB/IMOB.tg_IMOB_Condicao_Item_Trava.sql',
             'objetos/SIS/SIS.SIS_Registro_Conflito_Obter.sql', 'objetos/IMOB/Carga_IMOB_Auditoria_Triggers.sql', 'objetos/SIS/SIS.rl_sistemacmj_api.sql',
             'objetos/IMOB/Carga_IMOB_Item.sql', 'objetos/SIS/Carga_SIS_Saida_Acoes.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql',
             'objetos/SIS/Carga_SIS_Tabela_Config.sql', 'objetos/IMOB/Carga_IMOB_Parametro.sql', 'objetos/SIS/Carga_SIS_Parametro_Numero.sql',
             'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_I4B = ['objetos/IMOB/IMOB.IMOB_Empreendimento_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Unidade_Obter.sql', 'objetos/IMOB/IMOB.IMOB_Preco_Plano_Listar.sql',
             'objetos/IMOB/IMOB.IMOB_Tabela_Preco_Reajustar.sql', 'objetos/CAD/CAD.CAD_Seletor_Listar.sql', 'objetos/CAD/CAD.CAD_Indice_Listar.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql',
             'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_I5 = ['objetos/IMOB/IMOB.IMOB_Espelho_Listar.sql', 'objetos/IMOB/IMOB.IMOB_Empreendimento_Listar.sql', 'objetos/SIS/SIS.rl_sistemacmj_api.sql',
            'objetos/IMOB/Carga_IMOB_Item.sql', 'objetos/SIS/Carga_SIS_Saida_Acoes.sql', 'objetos/SIS/Carga_SIS_Tela_Codigo.sql', 'objetos/SIS/Carga_SIS_Tela_Parametro.sql']
ORDEM_I6A = ['objetos/IMOB/IMOB.IMOB_Unidade_Carga_Gravar.sql', 'objetos/SIS/SIS.rl_sistemacmj_api.sql']
ORDEM_I6B = ['objetos/IMOB/IMOB.IMOB_Unidade_Planilha_Listar.sql', 'objetos/SIS/SIS.rl_sistemacmj_api.sql']
# Os pacotes novos (ORDEM_...) entram ACIMA da linha do PARTE: o montar_master.py le so ate ela.
PARTE = sys.argv[1] if len(sys.argv) > 1 else '02a'
ORDEM = {'i6b': ORDEM_I6B, 'i6a': ORDEM_I6A, 'i5': ORDEM_I5, 'i4b': ORDEM_I4B, 'i4a': ORDEM_I4A, 'i3b': ORDEM_I3B, 'i3a': ORDEM_I3A, 'i2': ORDEM_I2, 'v36v': ORDEM_V36V, 'p40a': ORDEM_P40A, 'p09c': ORDEM_P09C, 'p09a': ORDEM_P09A, 'p25a': ORDEM_P25A, 'p31a': ORDEM_P31A, 'pf4': ORDEM_PF4, 'pf3': ORDEM_PF3, 'pf2': ORDEM_PF2, 'pf1': ORDEM_PF1, 'p53': ORDEM_P53, 'b7g4': ORDEM_B7G4, 'b7g2': ORDEM_B7G2, 'p52b': ORDEM_P52B, 'p52a': ORDEM_P52A, 'b7f': ORDEM_B7F, 'b7e': ORDEM_B7E, 'b7d': ORDEM_B7D, 'b7c2': ORDEM_B7C2, 'b7c1': ORDEM_B7C1, 'b7b3': ORDEM_B7B3, 'b7a': ORDEM_B7A, 'b6c': ORDEM_B6C, 'b6b': ORDEM_B6B, 'r31': ORDEM_R31, 'b6a': ORDEM_B6A, 'b5f': ORDEM_B5F, 'b5e': ORDEM_B5E, 'b5d': ORDEM_B5D, 'b5c2': ORDEM_B5C2, 'b5c1': ORDEM_B5C1, 'b5b': ORDEM_B5B, 'b5a': ORDEM_B5A, 'r27c': ORDEM_R27C, 'r27a': ORDEM_R27A, 'b4d2b': ORDEM_B4D2B, 'b4d2a': ORDEM_B4D2A, 'b4d1': ORDEM_B4D1, 'b4c': ORDEM_B4C, 'b4b': ORDEM_B4B, 'b4a': ORDEM_B4A, 'b3c': ORDEM_B3C, 'b3b': ORDEM_B3B, 'b3a': ORDEM_B3A, 'b2c': ORDEM_B2C, 'b2b': ORDEM_B2B, 'r24': ORDEM_R24, 'b1c': ORDEM_B1C, 'b1b': ORDEM_B1B, 'b1a': ORDEM_B1A, 'p29d': ORDEM_P29D, 'p29a': ORDEM_P29A, 'p37': ORDEM_P37, 'p11': ORDEM_P11, 'r1': ORDEM_R1, 'am_c1': ORDEM_AMC1, 'am_b': ORDEM_AMB, 'am_a': ORDEM_AMA, 'p50b2b': ORDEM_P50B2B, 'p50b2a': ORDEM_P50B2A, 'p50b': ORDEM_P50B, 'p50': ORDEM_P50, 'p49': ORDEM_P49, 'v35v': ORDEM_V35V, 'v35a': ORDEM_V35A, 'ba_c': ORDEM_BA_C, 'ba_a': ORDEM_BA_A, '02a': ORDEM_02A, '02b': ORDEM_02B, '02b2': ORDEM_02B2, '02c': ORDEM_02C, '02d': ORDEM_02D, '03a': ORDEM_03A, '03c': ORDEM_03C, '03c_mig': ORDEM_03C_MIG, '03c2': ORDEM_03C2, '03c2b': ORDEM_03C2B, '03d': ORDEM_03D, '03g': ORDEM_03G, '03h': ORDEM_03H, '04a': ORDEM_04A, '04b': ORDEM_04B, '04b2': ORDEM_04B2, '04c': ORDEM_04C, '04c2': ORDEM_04C2, '04d': ORDEM_04D, '04d2': ORDEM_04D2, 'r10a': ORDEM_R10A, 'r09b': ORDEM_R09B, 'r09a': ORDEM_R09A, 'r06': ORDEM_R06, 'r05b': ORDEM_R05B, 'r05a': ORDEM_R05A, 'r16a': ORDEM_R16A, 'r11': ORDEM_R11, '04e': ORDEM_04E, '04f': ORDEM_04F, '04f2a': ORDEM_04F2A, '04f2c': ORDEM_04F2C, '04f2d': ORDEM_04F2D, '04f2e': ORDEM_04F2E, '04g': ORDEM_04G, '04g5': ORDEM_04G5, '04h': ORDEM_04H, '04h4': ORDEM_04H4, 'p28b': ORDEM_P28B, 'p28c': ORDEM_P28C, 'p28d': ORDEM_P28D, '04i': ORDEM_04I, '04i5': ORDEM_04I5, 'p30': ORDEM_P30, 'p30d': ORDEM_P30D, 'p01a': ORDEM_P01A, 'p01b': ORDEM_P01B, 'p02a': ORDEM_P02A, 'p02b': ORDEM_P02B, 'p02c': ORDEM_P02C, 'p02d': ORDEM_P02D, 'p02e1': ORDEM_P02E1, 'p02e2': ORDEM_P02E2, 'p02c2': ORDEM_P02C2, 'p02e2b': ORDEM_P02E2B, 'p33a1': ORDEM_P33A1, 'p33a1_mig': ORDEM_P33A1_MIG, 'p33a2': ORDEM_P33A2, 'p33a3': ORDEM_P33A3, 'p33b': ORDEM_P33B, 'p33b3': ORDEM_P33B3, 'p33b3_mig': ORDEM_P33B3_MIG, 'p33b4': ORDEM_P33B4, 'p34a': ORDEM_P34A, 'p36': ORDEM_P36, 'p02f6a': ORDEM_P02F6A, 'p02f3': ORDEM_P02F3, 'p02f3e_mig': ORDEM_P02F3E_MIG, 'p02f4': ORDEM_P02F4, 'p02g': ORDEM_P02G, 'p02g_mig': ORDEM_P02G_MIG, 'p39a': ORDEM_P39A, 'p39b': ORDEM_P39B, 'p39b_mig': ORDEM_P39B_MIG, 'p39e': ORDEM_P39E, 'p44a': ORDEM_P44A, 'p44a_mig': ORDEM_P44A_MIG, 'p44a2': ORDEM_P44A2, 'p44b': ORDEM_P44B, 'p44b_mig': ORDEM_P44B_MIG, 'p44e': ORDEM_P44E, 'p44f_mig': ORDEM_P44F_MIG, 'p44h': ORDEM_P44H, 'p44d': ORDEM_P44D, 'p44v': ORDEM_P44V, 'r18': ORDEM_R18}[PARTE]
TITULO = {'i6b': 'I6b - planilha de unidades pela tela Unidades: baixar a obra como esta no sistema (IMOB_Unidade_Planilha_Listar); banco continua 3.6', 'i6a': 'I6a - carga das unidades e vagas pela planilha (IMOB_Unidade_Carga_Gravar), com previa; banco continua 3.6', 'i5': 'I5 - espelho de vendas e posicao das vendas (tela IMB-0007, nasce desligada); banco continua 3.6', 'i4b': 'I4b - tela da tabela de precos: ficha IMB-0006, preco em vigor na ficha da unidade, plano de todas as unidades, escolhas e indices para quem usa a tabela; banco continua 3.6', 'i4a': 'I4a - tabela de precos: precos por unidade, condicao de pagamento, reajuste com previa e entrada em vigor (tela IMB-0005 desligada, parametros 238 a 241); banco continua 3.6', 'i3b': 'I3b - tela de Unidades e vagas: ficha IMB-0004 e parametros das telas; banco continua 3.6', 'i3a': 'I3a - tela de Empreendimentos: ficha IMB-0002, escolhas de centro do tipo obra, indices e CEP para quem usa Imoveis; banco continua 3.6', 'i2': 'I2 - modulo Imoveis, banco: empreendimentos, blocos, unidades e vagas (schema IMOB, telas IMB-0001 e IMB-0003 desligadas, parametros 234 a 237); banco continua 3.6', 'v36v': 'V36v - nota da versao 3.6 e registro da versao do banco; banco 3.6', 'p40a': 'P40a - renegociacao de parcelas a receber, com juros (FIN.Renegociacao): gravar, desfazer, encargos fixos no reajuste e nas receitas recebidas, parametros 231 e 232; banco continua 3.5', 'p09c': 'P09c - pagamento a maior pela linha do extrato e pelo boleto, regra CREDITO_CLIENTE na conferencia diaria; banco continua 3.5', 'p09a': 'P09a - pagamento a maior: a sobra vira credito do cliente (FIN.Credito), uso e desfazer, tela FIN-0018 (nasce desligada), parametro 230; banco continua 3.5', 'p25a': 'P25a - conferencia diaria dos lancamentos (tela FIN-0017, nasce desligada): regras, casos guardados, rotina das 07:10 com e-mail so do que e novo, parametros 220 a 229; banco continua 3.5', 'p31a': 'P31a - fechamento contabil do mes (tela FIN-0016, nasce desligada): conferencia, fechar e reabrir, documentos e extrato para o pacote; banco continua 3.5', 'pf4': 'PF4 - livro caixa mais rapido (FIN_Livro_Caixa_Listar e FIN_Livro_Caixa_Resumo); banco continua 3.5', 'pf3': 'PF3 - permissoes: anexo, historico, desfazer e exclusao de lancamento so pela tela dele (contas a pagar ou a receber), fn_SIS_Item_Tem_Registro; banco continua 3.5', 'pf2': 'PF2 - uso real: ficha alterada por outra pessoa no meio (SIS_Registro_Conflito_Obter), avisos de baixa e transferencia repetidas ou antes do saldo inicial, cancelar lancamento com as parcelas travadas; banco continua 3.5', 'pf1': 'PF1 - pente fino do dinheiro: estorno de baixa e de transferencia anteriores ao saldo inicial nao mexe mais no saldo, data do estorno nunca antes do original, vencimento em dia sem banco sem multa ate o proximo dia util, resgate com linha ja conciliada; banco continua 3.5', 'p53': 'P53 - tela Grupos de e-mail (SIS-0012): SIS_Grupo_Email_Listar v1.1 (onde o grupo e usado), SIS_Grupo_Email_Gravar v1.1, historico com os enderecos; banco continua 3.5', 'b7g4': 'B7g4 - historico das execucoes das rotinas guardado por ROTINA_HISTORICO_DIAS (no 219): SIS_Log_Limpar_Processar v1.1; banco continua 3.5', 'b7g2': 'B7g2 - boleto vencido sem PIX (vw_COBR_Boleto_Documento v1.1, _Impressao_Listar v1.4, _Email_Listar v1.2, COBR_Api_Registro_Obter v1.1); parametro 214 aposentado e 219 novo; banco continua 3.5', 'p52b': 'P52b - tela Rotinas automaticas: Executar agora e historico das execucoes (SIS_Rotina_Gravar v1.1, SIS_Rotina_Execucao_Listar v1.1); banco continua 3.5', 'p52a': 'P52a - tela Rotinas automaticas (SIS-0005), com quem recebe o e-mail de cada uma (P19): SIS.Rotina v1.1 (AVISO_PARAMETRO), SIS_Rotina_Listar v1.1; banco continua 3.5', 'b7f': 'B7f - boleto pela API do Sicredi: pedidos parados, situacao da consulta dos pagos e Consultar agora na tela Boletos (COBR_Api_Pedido_Listar, COBR_Api_Pagos_Listar, _Agora, fn_COBR_Api_Pagos_Convenios, COBR_Boleto_Emitir v1.4); banco continua 3.5', 'b7e': 'B7e - boleto pela API do Sicredi: consulta dos pagos, gravados pelo caminho do retorno (COBR.Api_Pagos, COBR_Api_Pagos_*, fn_COBR_Retorno_Pagamento, COBR.Retorno v1.1); parametros 215 a 218; banco continua 3.5', 'b7d': 'B7d - boleto pela API do Sicredi: baixa; no convenio que passou para a API, remessa so com as baixas dos boletos antigos (fn_COBR_Remessa_Boletos v1.2, fn_COBR_Remessa_Recusa v1.1); banco continua 3.5', 'b7c2': 'B7c2 - boleto pela API do Sicredi: servico da fila (COBR_Api_Pedido_Capturar, _Resultado_Gravar e _Avisar v1.1, login recusado); banco continua 3.5', 'b7c1': 'B7c1 - boleto pela API do Sicredi: corpo do pedido de registro (COBR_Api_Registro_Obter, parametro 214); banco continua 3.5', 'b7b3': 'B7b3 - boleto pela API do Sicredi: botao Testar conexao em Convenios (COBR_Convenio_Conexao_Obter, COBR_Convenio_Listar v1.3); banco continua 3.5', 'b7a': 'B7a - boleto pela API do Sicredi: fila de pedidos, captura, resposta e avisos (COBR.Api_Pedido, tg_COBR_Boleto_Api, COBR_Api_Pedido_*, COBR_Boleto_Cancelar v1.2, COBR_Convenio_Gravar v1.3, parametros 209 a 213); banco continua 3.5', 'b6c': 'B6c - segunda via atualizada do boleto vencido: multa e juros do dia na janela, no PDF e no e-mail (fn_COBR_Boleto_Segunda_Via, fn_COBR_Segunda_Via_Data_Recusa, COBR_Boleto_Obter v1.4, COBR_Boleto_Impressao_Listar v1.3, COBR_Boleto_Email_Listar v1.1); banco continua 3.5', 'b6b': 'B6b - boleto por e-mail: envio (COBR_Boleto_Email_Enviar, SIS_Saida_Gravar v1.4); banco continua 3.5', 'r31': 'R31 - resgate de aplicacao pelo valor creditado (FIN_Aplicacao_Resgate_Gravar v1.1); banco continua 3.5', 'b6a': 'B6a - boleto por e-mail: textos em parametros (204 a 208), COBR_Boleto_Email_Listar, fn_COBR_Boleto_Encargos, fn_COBR_Boleto_Saida_Regra, fn_CAD_Pessoa_Emails_Cobranca, SIS_Saida_Gravar v1.3, FIN_Recibo_Emitir v1.2, COBR_Boleto_Emitir v1.3, COBR_Boleto_Impressao_Listar v1.2, COBR_Boleto_Saida_Gravar v1.1; banco continua 3.5', 'b5f': 'B5f - boleto na movimentacao, P14 (fn_COBR_Parcela_Boleto, FIN_Lancamento_Listar v1.5, FIN_Lancamento_Obter v1.8); banco continua 3.5', 'b5e': 'B5e - tela Boletos: janela Retorno (Retorno_Item v1.4, fn_COBR_Retorno_Item_Regras, COBR_Retorno_Listar, COBR_Retorno_Item_Listar, COBR_Retorno_Item_Resolver, COBR_Retorno_De_Fora_Buscar, COBR_Retorno_De_Fora_Listar v1.1, fn_COBR_Retorno_De_Fora_Parcelas v1.1, fn_COBR_Boleto_Pago_Pendente v1.1); banco continua 3.5', 'b5d': 'B5d - tela Boletos: janela Remessa (COBR_Remessa_Convenio_Listar, COBR_Remessa_Listar v1.1); banco continua 3.5', 'b5c2': 'B5c2 - tela Boletos: emitir com previa, cancelar e imprimir (COBR_Boleto_A_Emitir_Listar, COBR_Boleto_Emitir v1.2, COBR_Boleto_Cancelar v1.1, COBR_Boleto_Impressao_Listar v1.1) e aviso ao cancelar ou excluir lancamento com boleto do site (fn_COBR_Lancamento_Boletos_Site, FIN_Lancamento_Cancelar v1.4, SIS_Lixeira_Excluir v1.1, FIN_Ocorrencia_Lote_Desfazer v1.1); banco continua 3.5', 'b5c1': 'B5c1 - tela Boletos (COB-0001): lista, quadros e linha do tempo (fn_COBR_Boleto_Filtro, fn_COBR_Boleto_Pago_Pendente, COBR_Boleto_Listar, COBR_Boleto_Resumo, COBR_Boleto_Obter v1.3) e aviso de vencimento mudado ou parcela retirada com boleto do site (FIN_Lancamento_Gravar v1.9); banco continua 3.5', 'b5b': 'B5b - tela Convenios de cobranca (COB-0002): conferencia das parcelas sem boleto antes de ligar (fn_COBR_Parcelas_Sem_Boleto, COBR_Convenio_Gravar v1.2, _Listar v1.2) e aviso de valor mudado em parcela com boleto do site (FIN_Lancamento_Gravar v1.8, FIN_Reajuste_Aplicar v1.4, FIN_Reajuste_Dados_Gravar v1.1); banco continua 3.5', 'b5a': 'B5a - boleto feito no site do Sicredi: COBR.Boleto_Site, COBR_Boleto_Site_Listar e _Gravar, trava na COBR_Boleto_Emitir v1.1 e FIN_Lancamento_Obter v1.7; banco continua 3.5', 'r27c': 'R27c - vendas sem os dados de reajuste: aviso na ficha e lista (fn_FIN_Reajuste_Sem_Dados, FIN_Reajuste_Sem_Dados_Listar, FIN_Lancamento_Obter v1.6, parametro 203) e aviso ao mudar o valor de parcela ja reajustada (FIN_Lancamento_Gravar v1.7); banco continua 3.5', 'r27a': 'R27a - dados de reajuste na venda nova: FIN.Reajuste_Dados, FIN_Reajuste_Dados_Gravar, _Desfazer e _Listar, FIN_Lancamento_Gravar v1.6 (os dados acompanham a parcela); banco continua 3.5', 'b4d2b': 'B4d2b - conciliacao: linha que soma varios recebimentos conta como sugestao na importacao e na automatica, e fica fora do lancamento automatico pelas regras (BANCO_Conciliacao_Auto_Aplicar v1.1, BANCO_Conciliacao_Regras_Aplicar v1.3); banco continua 3.5', 'b4d2a': 'B4d2a - conciliacao: linha do extrato que soma varios recebimentos, conjunto sugerido (fn_BANCO_Conciliacao_Conjuntos, BANCO_Conciliacao_Listar v1.5, BANCO_Conciliacao_Resumo v1.2, parametro 202); banco continua 3.5', 'b4d1': 'B4d1 - boleto Sicredi, retorno CNAB 240: pagamento de boleto emitido fora do SisCMJ, com sugestao da parcela (COBR_Retorno_De_Fora_Listar, COBR_Retorno_De_Fora_Baixar); banco continua 3.5', 'b4c': 'B4c - boleto Sicredi, retorno CNAB 240: baixa dos pagos no contas a receber, na data do credito (COBR_Retorno_Baixar, fn_COBR_Retorno_Parcela, rotina BOLETO_CREDITO_BAIXAR); banco continua 3.5', 'b4b': 'B4b - boleto Sicredi, retorno CNAB 240: gravar registro, recusa, baixa pelo banco e codigo PIX (COBR_Retorno_Processar, fn_COBR_Pix_Copia_Cola); banco continua 3.5', 'b4a': 'B4a - boleto Sicredi, retorno CNAB 240: leitura do arquivo e previa, sem gravar (COBR.Retorno, fn_COBR_Retorno_Abrir, fn_COBR_Retorno_Titulos); banco continua 3.5', 'b3c': 'B3c - boleto Sicredi, remessa CNAB 240: Ja enviei, desfazer, baixar de novo e lembrete (parametro 201); banco continua 3.5', 'b3b': 'B3b - boleto Sicredi, remessa CNAB 240: geracao do arquivo e conferidor (COBR_Remessa_Gerar, fn_COBR_Remessa_Linhas, fn_COBR_Remessa_Conferir, fn_COBR_Remessa_Boletos v1.1); banco continua 3.5', 'b3a': 'B3a - boleto Sicredi, remessa CNAB 240: tabelas, numeracao por convenio, chave PIX e previa do que vai ao banco (COBR.Remessa); banco continua 3.5', 'b2c': 'B2c - boleto Sicredi: regras do que pode imprimir, varios num PDF e registro de cada saida (parametro 200, COBR_Boleto_Obter v1.2); banco continua 3.5', 'b2b': 'B2b - boleto Sicredi: aviso contra golpe no recibo do pagador (parametro 199, COBR_Boleto_Obter v1.1); banco continua 3.5', 'r24': 'R24 - cheque em transito: emitido antes do saldo inicial e ainda nao descontado conta no saldo e entra na conciliacao (BANCO.Movimento.EM_TRANSITO); banco continua 3.5', 'b1c': 'B1c - boleto Sicredi: travas do P16 (parcela, lancamento, reajuste, baixa por fora); banco continua 3.5', 'b1b': 'B1b - boleto Sicredi: emissao com previa, cancelamento ou pedido de baixa, ficha e linha do tempo (COBR.Boleto); banco continua 3.5', 'b1a': 'B1a - boleto Sicredi: convenio, nosso numero, codigo de barras e linha digitavel (schema COBR, telas COB-0001 e COB-0002 desligadas); banco continua 3.5', 'p29d': 'P29d - recibo por e-mail ao cliente (FIN_Recibo_Emitir v1.1, SIS_Saida_Gravar v1.2, parametros 197 e 198); banco continua 3.5', 'p29a': 'P29a - recibo de recebimento, banco (FIN.Recibo, FIN.Recibo_Item, FIN.Recibo_Numeracao, FIN_Recibo_Emitir, tg_FIN_Baixa_Recibo, fn_SIS_Valor_Extenso, parametros 194 a 196); banco continua 3.5', 'p37': 'P37 e P38 - falta de nota fiscal e anexos que vencem (pendencia SEM_NF, quadro Documentos, rotina DOCUMENTO_AVISO, Plano_Conta.DISPENSA_NF, parametros 191 a 193); banco continua 3.5', 'p11': 'P11 - contatos da empresa no fim dos e-mails a clientes e terceiros (fn_SIS_Email_Rodape_Contato, fn_SIS_Email_HTML v1.5, SIS_Email_Enfileirar v1.4, SIS_Saida_Gravar v1.1); banco continua 3.5', 'r1': 'R1 - corrigir o parceiro de lancamento com baixa (FIN_Lancamento_Parceiro_Corrigir, FIN_Lancamento_Obter v1.4, acao CORRIGIR_PARCEIRO); banco continua 3.5', 'am_c1': 'AM-c1 - arquivo morto: Retornar ao movimento, banco (FIN.Arquivo_Morto_Retorno, FIN_Arquivo_Morto_Retornar, FIN_Arquivo_Morto_Retorno_Desfazer, acao RETORNAR, parametro n. 190, de-para); banco continua 3.5', 'am_b': 'AM-b - arquivo morto: menu Saidas (PDF, Excel e e-mail), limite proprio do PDF (FIN_Arquivo_Morto_Listar v2.1) e parametros da FIN-0010; banco continua 3.5', 'am_a': 'AM-a - arquivo morto: consulta com filtros, paginas e totais (FIN_Arquivo_Morto_Listar v2.0, FIN_Arquivo_Morto_Filtros_Listar, FIN_ARQ_MORTO_MAX_EXPORTAR n. 189); banco continua 3.5', 'p50b2b': 'P50b-2b - numero dos parametros no rodape dos e-mails internos (Email_Tipo_Dica v1.1 PARAMETROS, fn_SIS_Email_Rodape_Parametros, fn_SIS_Email_HTML v1.4, SIS_Email_Enfileirar v1.3); banco continua 3.5', 'p50b2a': 'P50b-2a - quadro Parametros que esta tela usa na ajuda (SIS.Tela_Parametro, SIS_Tela_Parametro_Listar, Carga_SIS_Tela_Parametro); banco continua 3.5', 'p50b': 'P50b - numero do parametro nos campos e telas (SIS_Parametro_Numero_Listar); banco continua 3.5', 'p50': 'P50 - numero unico dos parametros (SIS.Parametro.NUMERO, Carga_SIS_Parametro_Numero, fn_SIS_Parametro_Numerar, SIS_Parametro_Listar v1.3, e-mails com o numero); banco continua 3.5', 'p49': 'P49 - corrigir o saldo inicial de conta com movimento (BANCO_Conta_Saldo_Inicial_Gravar, acao SALDO_INICIAL, BANCO_SALDO_INICIAL_AVISO_GRUPO, BANCO_Conta_Gravar v1.4); banco continua 3.5', 'v35v': 'V35v - nota da versao 3.5 (virada) e registro da versao do banco; banco 3.5', 'v35a': 'V35a - rotinas com os parametros opcionais de teste (@bRunLocal, @Hoje) passam a rodar (SIS_Rotina_Processar v1.1) e resumo diario por e-mail (SIS_Saude_Diaria_Processar, rotina SAUDE_DIARIA, SAUDE_DIARIA_*); banco continua 3.4', 'ba_c': 'BA-c - lista e estorno da baixa automatica: BANCO_Conciliacao_Listar v1.4 (BAIXA_AUTO), BANCO_Conciliacao_Baixa_Auto_Estornar; banco continua 3.4', 'ba_a': 'BA-a - baixa automatica na conciliacao: Extrato_Linha v1.3 (BAIXA_AUTO), fn_BANCO_Baixa_Auto_Candidatas, BANCO_Conciliacao_Baixa_Auto, BANCO_CONCILIA_BAIXA_AUTO*; banco continua 3.4', 'r10a': 'R10a - aplicacoes financeiras: resgate numa gravacao, contas e demonstrativo do trimestre (FIN_Aplicacao_*, tela FIN_APLICACOES FIN-0015, FIN_APLIC_*); banco continua 3.4', 'r09b': 'R09b - regra de classificacao do tipo transferencia (Regra_Classificacao v1.1, Regra_Escolher/Gravar/Listar, Lancar_Obter, Lancar, Listar, Transferir v1.1, Regras_Aplicar v1.2); banco continua 3.4', 'r09a': 'R09a - transferencia pela linha do extrato (BANCO_Conciliacao_Transferir); banco continua 3.4', 'r06': 'R06 - baixar pela linha do extrato a conta em aberto (fn_BANCO_Linha_Parcelas, BANCO_Conciliacao_Parcelas_Listar, BANCO_Conciliacao_Baixar, BANCO_CONCILIA_BAIXA_DIAS); banco continua 3.4', 'r05b': 'R05b - varias linhas do extrato conciliadas com um movimento (Extrato_Linha v1.2 ID_LINHA_PRINCIPAL, Conciliacao_Confirmar v1.2, Situacao_Gravar v1.2, Listar v1.2); banco continua 3.4', 'r05a': 'R05a - baixa de varias parcelas com uma saida do banco por parcela (FIN_Baixa_Gravar v1.2, FIN_Baixa_Estornar v1.3, FIN_BAIXA_MOVIMENTO_POR_PARCELA); banco continua 3.4', 'r16a': 'R16a - receitas recebidas no mes por empresa e cliente (FIN_Receitas_Recebidas_Listar, tela FIN_RECEITAS_RECEBIDAS FIN-0014, FIN_RECEITAS_INTEGRACOES); banco continua 3.4', 'r11': 'R11 - importacao do OFX prefere a conta corrente quando a aplicacao tem o mesmo numero (BANCO_Extrato_Importar v1.3, BANCO_OFX_PREFERE_CORRENTE); banco continua 3.4', 'r18': 'R18 - livro caixa: contrapartida so pela conta padrao da empresa do lancamento (fn_FIN_Livro_Linhas v1.4, FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO); banco continua 3.4', 'p44v': 'P44v - nota da versao 3.4 (virada) e registro da versao do banco; banco 3.4', 'p44d': 'P44d - reajuste da parcela com credito abatido (P48, Orival e Vanessa): FIN_Reajuste_Aplicar v1.2 e FIN_Reajuste_Desfazer v1.1; banco continua 3.3', 'p44h': 'P44h - achado 01 da Renata: so contabil fora das listas de contas a pagar/receber e da movimentacao do parceiro (FIN_Lancamento_Listar v1.4, FIN_Parceiro_Movimento_Resumo v1.1, FIN_LISTA_OCULTA_SO_CONTABIL); banco continua 3.3', 'p44f_mig': 'P44f - conferencia do saldo devedor por contrato de venda, Access x SisCMJ (fase 8, item 1); so migracao', 'p44e': 'P44e - valor atualizado das parcelas a receber (P41, simulacao: correcao pelo indice, multa e juros): FIN_Valor_Atualizado_Listar, ficha FIN-0013; banco continua 3.3', 'p44b': 'P44b - relacao das notas fiscais recebidas (P46): FIN.Nota_Fiscal_Migrada, fn_FIN_Nota_Fiscal_Linhas, FIN_Nota_Fiscal_Listar, parametros FIN_NF_*, tela FIN_NOTAS_FISCAIS (FIN-0012, nasce desligada) com as saidas; banco continua 3.3', 'p44b_mig': 'P44b - notas fiscais recebidas do Access na migracao (MIG_Nota_Fiscal_Processar); so migracao', 'p44a2': 'P44a2 - custo por plano de contas com receitas e saldo (P45): FIN_Custo_Plano_Resumo e FIN_Custo_Plano_Listar (aba nova na tela FIN-0011); banco continua 3.3', 'p44a': 'P44a - custo por plano com receitas e saldo (P45): receitas e permuta em FIN.Custo_Linha_Migrada (v1.1) e na fn_FIN_Custo_Linhas (v1.1), parametro FIN_CUSTO_PERMUTA_CONTAS; banco continua 3.3', 'p44a_mig': 'P44a - receitas, saldo inicial de receitas e permuta na migracao do custo (MIG_Custo_Processar v1.1); so migracao', 'p39e': 'P39e - nota da versao 3.3 e registro da versao do banco; banco 3.3', 'p39b': 'P39b - custo por empresa/obra (o Custo empresa fornec. do Access): FIN.Custo_Linha_Migrada, fn_FIN_Custo_Linhas, FIN_Custo_Resumo e FIN_Custo_Listar (analitico e sintetico), parametros FIN_CUSTO_*, tela FIN_CUSTO (FIN-0011, nasce desligada) com as saidas; banco continua 3.2', 'p39b_mig': 'P39b - custo por empresa/obra na migracao (MIG_Custo_Processar: despesas pagas do Access ate o corte); so migracao', 'p39a': 'P39a - menu Saidas (P42): registro das saidas SIS.Saida, preparar, gravar (com envio por e-mail e anexo) e destinatarios; acao IMPRIMIR; IMPRIMIR e ENVIAR nas telas com EXPORTAR; parametros SAIDA_*; banco continua 3.2', 'p02f4': 'P02f4 - nota da versao 3.1 e registro da versao do banco; banco 3.1',
          'p02f3e_mig': 'P02f3e - empresas da CMJ no livro caixa contabil (LIVRO_CONTABIL pelo CNPJ); so migracao',
          'p02f3': 'P02f3 - respostas da Renata: CAD.Empresa v1.4 (LIVRO_CONTABIL) com Gravar e Obter, CAD_Indice_Gravar (casas do indice pela tela), fn_FIN_Livro_Aberturas v1.1, fn_FIN_Livro_Linhas v1.1 (contrapartida e suprimento automaticos), FIN_Livro_Caixa_Listar v1.1 (HISTORICO_PADRAO), Carga_CAD_Indice v1.1, Carga_FIN_Parametro v2.6; banco continua 3.0',
          'p02f6a': 'P02f6a - backup copiado para a nuvem por periodo: parametros BACKUP_NUVEM_SUBPASTA (AAAA_MM) e BACKUP_NUVEM_LOGS (N); retencao editavel pela empresa, BACKUP_NUVEM_MANTER padrao 31 (o ultimo mes); banco continua 3.0',
          'p36': 'P36 - Enter passa para o proximo campo: preferencia ENTER_PROXIMO_CAMPO (grupo Digitacao) e parametro ENTER_PROXIMO_CAMPO_PADRAO = S; banco continua 3.0',
          'p34a': 'P34a - codigo curto das telas: SIS.Modulo.PREFIXO_TELA, SIS.Item.CODIGO_CURTO, SIS.Item_Ficha (fichas), SIS_Menu_Listar v1.1, SIS_Ficha_Listar, SIS_Modulo_Listar v1.3 e a carga central Carga_SIS_Tela_Codigo; banco continua 3.0',
          'p33b4': 'P33b4 - FIN_Livro_Caixa_Resumo v1.1: @Acao (VER, EXPORTAR, ENVIAR) para conferir no banco a permissao da planilha e da entrega do livro caixa; banco continua 3.0',
          'p33b3': 'P33b3 - entrega do livro com a planilha como anexo e envio por e-mail ao contador (FIN_Livro_Entrega_Gravar v1.1, tipo de anexo LIVRO_CAIXA, parametro FIN_LIVRO_PLANILHA_ARQUIVO); saldos de abertura do livro (listar, gravar; acao ALTERAR em FIN_LIVRO_CAIXA) e regra 19: DROP das #temp no CATCH so com XACT_STATE() <> -1 em 17 procedures (transacao condenada nao aceita escrita); banco continua 3.0',
          'p33b3_mig': 'P33b3 - regra 19 nas procedures da migracao (DROP das #temp no CATCH so com XACT_STATE() <> -1); so migracao',
          'p33b': 'P33b - livro caixa contabil: abertura, linhas (fonte unica), listar e resumo; entregas (assinatura, gravar, cancelar, listar, rotina de conferencia e aviso); grupo CONTABILIDADE; parametros FIN_LIVRO_*; tela FIN_LIVRO_CAIXA desligada; banco continua 3.0',
          'p33a3': 'P33a3 - telas Indices de reajuste e Reajuste das parcelas de venda: CAD_Indice_Listar; banco continua 3.0',
          'p33a2': 'P33a2 - reajuste das parcelas de venda: FIN.Reajuste e itens, aplicar (previa, lote), desfazer, historico, planilha do mes; parametros FIN_REAJUSTE_*; tela FIN_REAJUSTE desligada; banco continua 3.0',
          'p33a1': 'P33a1 - indices de reajuste (CAD.Indice, CAD.Indice_Valor, INCC-M 2026), dados de reajuste das parcelas de venda (FIN.Parcela_Reajuste), tela CAD_INDICE desligada; banco continua 3.0',
          'p33a1_mig': 'P33a1 - migracao dos dados de reajuste das parcelas de venda do Access (MIG.DePara_Reajuste_Grupo, MIG_Reajuste_Processar); so migracao',
          'p02c2': 'P02c2 - respostas da Renata a conferencia das ocorrencias mensais (MIG.Ocorrencia_Resposta, MIG_Ocorrencias_Processar v1.2); so migracao',
          'p02e2b': 'P02e2b - fn_FIN_Ocorrencia_Serie v1.2: ajuste do dia util pelo calendario pronto (mesmo resultado, sem uma funcao por linha); banco continua 3.0',
          'p02e2': 'P02e2 - projecao das ocorrencias mensais na agenda (fn_FIN_Agenda_Base v1.1, Listar, Periodos e Resumo; preferencia INICIO_INCLUI_PROJECAO); banco continua 3.0',
          'p02e1': 'P02e1 - geracao automatica das ocorrencias mensais: rotina diaria OCORRENCIA_GERAR, parametros FIN_OCORRENCIA_AUTO_* (nasce desligada), gera as que passaram e avisa as recusadas por e-mail; banco continua 3.0',
          'p02d': 'P02d - telas das ocorrencias mensais: serie de meses do tamanho exato (fn_FIN_Ocorrencia_Serie v1.1) e proximo vencimento mais rapido (FIN_Ocorrencia_Listar v1.1); banco continua 3.0',
          'p02c': 'P02c - migracao das ocorrencias mensais do Access (schema MIG: Access_Ocorrencias, Access_Ocorrencias_AnoMes, carga com @Somente, MIG_Ocorrencias_Processar). NAO vai para o MASTER',
          'p02b': 'P02b - geracao das ocorrencias mensais (P02b1) e atualiza valor na baixa (P02b2, tg_FIN_Baixa_Ocorrencia; lancamento RECORRENTE alteravel na ficha): FIN.Ocorrencia_Geracao, gerar com previa e tudo-ou-nada (lote do mes), lotes, desfazer lote, acao GERAR; lancamento RECORRENTE pode ser cancelado; banco continua 3.0',
          'p02a': 'P02a - ocorrencias mensais: modelo FIN.Ocorrencia, regra de repeticao (fn_FIN_Ocorrencia_Serie e _Datas), listar, obter, previa e gravar, tela FIN_OCORRENCIA; banco continua 3.0',
          'p01b': 'P01b - tela Cadastros > Feriados (listar por ano, gravar, situacao e refazer do calendario), rotina mensal CALENDARIO_ESTENDER com aviso por e-mail (grupo SISTEMA_AVISO), parametro CALENDARIO_* refaz o calendario; banco continua 3.0',
          'p01a': 'P01a - feriados e dias uteis: SIS.Feriado (fixos, moveis pela Pascoa, data unica; banco fecha e empresa fecha), SIS.Calendario, funcoes de dia util (ajustar, somar), vencimento em dia nao util (FIN_VENC_NAO_UTIL_*); banco continua 3.0',
          'p30d': 'P30d - nota da versao 3.0 e registro da versao do banco; banco 3.0',
          'p30': 'P30 - Sistema > Modulos e telas: motivo e historico, dependencias entre modulos (cascata), licenca ao ligar, tela so para usuarios de teste (SIS.Usuario.TESTADOR), aviso de telas novas esperando liberacao; banco continua 2.9 ate a P30d',
          '04i5': '04i5 - nota da versao 2.9 e registro da versao do banco; banco 2.9',
          '04i': '04i - conciliacao pelo OFX: importacao do extrato (conta identificada pelo arquivo, arquivo e linhas repetidos recusados), conciliacao automatica (par unico dos dois lados), confirmar/desfazer/ignorar, aceitar as de alta confianca, devolucao em par, estorno de baixa conciliada travado, lancar pela linha (04i4), tela BANCO_CONCILIACAO e parametros; banco continua 2.8 ate a publicacao',
          'p28d': 'P28d - nota da versao 2.8 e registro da versao do banco; banco 2.8',
          'p28c': 'P28c - referencia da venda do Access em cada lancamento migrado (FIN.Lancamento_Venda_Access) e na ficha do lancamento; banco continua 2.7 ate a P28d',
          'p28b': 'P28b - ambiente de teste (homologacao na CMJ): parametros AMBIENTE, AMBIENTE_TESTE_EMAILS e AMBIENTE_TESTE_DICAS, e-mails desviados com aviso no topo e dicas de configuracao por tipo (SIS.Email_Tipo_Dica); banco continua 2.7 ate a P28d',
          '04h4': '04h4 - nota da versao 2.7 e registro da versao do banco; banco 2.7',
          '04h': '04h - agenda financeira e tela inicial: preferencias do usuario (P03, P06), acao VER_TOTAIS (P04), tela FIN_AGENDA, agenda (resumo, calendario, lista); banco continua 2.6 ate a publicacao',
          '04g': '04g - baixa, caixa e transferencia: baixa e estorno (04g1), transferencia, extrato e fechamento de caixa (04g2), acoes, parametros, baixa estornada nao trava o lancamento (04g4); banco continua 2.5 ate a 04g5',
          '04g5': '04g5 - nota da versao 2.6 e registro da versao do banco; banco 2.6',
          '04f2e': '04f2e - nota da versao 2.5 e registro da versao do banco; banco 2.5',
          '04f2d': '04f2d - movimentacao do Parceiro (resumo por tipo com media mensal) e parametros de uso; banco continua 2.4 ate a 04f2e',
          '04f2c': '04f2c - pendencias dos lancamentos (P27): tipos, pendencias manuais, regras automaticas e parametros; banco continua 2.4 ate a 04f2e',
          '04f2a': '04f2a - lista de contas a pagar e a receber: contadores, situacoes hoje e a vencer, periodo por emissao ou competencia, filtros salvos; banco continua 2.4 ate a 04f2d',
          '04f': '04f - contas a pagar e a receber (banco): lancamento com parcelas, protecoes contra erro de digitacao (P17), trava de datas, parametros de uso; banco continua 2.4 ate a 04f2',
          '04e': '04e - empresas, centros de custo, plano de contas e contas bancarias (telas): rodape dos e-mails (P11), fichas de empresa e conta, travas; banco 2.4',
          '04d2': '04d2 - telas dos Parceiros: tipos de anexo para a aba Anexos, separacao de numero e complemento do endereco na migracao; banco 2.3',
          '04d': '04d - Parceiros (P12, P10): tipos de parceiro, finalidade e principal unico nos contatos, validade do anexo, conta/centro padrao, cache de CEP',
          '04c2': '04c2 - telas das versoes e do O que ha de novo (P22): nota da 2.2; banco 2.2',
          '04c': '04c - versoes e notas da versao (SIS.Versao_Nota, aviso O que ha de novo, e-mail da nota; P22); banco continua 2.1 ate a 04c2',
          '04b2': '04b2 - historico padrao das fichas (SIS_Historico_Listar) e TRANSACAO na auditoria; banco 2.1',
          '04b': '04b - historico padrao: desfazer pela auditoria e lixeira (P20); banco 2.0',
          '04a': '04a - telas de Usuarios e Perfis (senha provisoria que vence, perfis de fabrica Financeiro e Consulta); banco 1.9',
          '03h': '03h - atualizacao em um clique (historico SIS.Atualizacao, registro pelo atualizar.cmd); banco 1.8',
          '03g': '03g - ajuda exclusiva do administrador geral (procedure de acesso com registro, tela SIS_AJUDA_GERAL); banco 1.7',
          '03d': '03d - ajustes da base SIS na etapa 03d (rodapé dos e-mails sem CNPJ, limite de login por computador, versão do banco)',
          '02a': '02a - base SIS (schemas, logs, parâmetros, functions de formatação)',
          '02b': '02b - base SIS (licença, usuários, perfis, permissões, sessão, menu, dois níveis de administrador)',
          '02b2': '02b2 - ajuste da base SIS: identidade visual por cliente (logomarcas e cores) e correção de nomes com "_"',
          '02c': '02c - base SIS (habilitação de módulo e tela, contexto, auditoria, lote, anexo)',
          '02d': '02d - base SIS (e-mail, agenda das rotinas, comandos de instalação, papel da API, módulo Compras)',
          '03a': '03a - cadastros (CAD: empresas, pessoas, centros de custo, plano de contas) e cadastro do BANCO (bancos e contas)',
          '03c2': '03c2 - migração dos cadastros: CNPJ para notas de compra e DDA na empresa (CAD, vai para o MASTER) e classificação, de-paras e carga dos cadastros do Access (schema MIG, NÃO vai para o MASTER)',
          '03c2b': '03c2 parte B - auditoria rápida em carga grande (SIS_Auditoria_Trigger_Gerar v1.1, vai para o MASTER) e transformação, tela de casos do movimento do Access em lançamento, parcela, baixa, movimento e transferência; casos e correções (schema MIG, NÃO vai para o MASTER)',
          '03c_mig': '03c - ensaio da migração do movimento (schema MIG: carga crua do Access, classificação, arquivo morto, conferência). NÃO vai para o MASTER',
          '03c': '03c - financeiro (FIN: lançamento, parcela, baixa, transferência, fechamento de mês, arquivo morto), movimento e extrato do BANCO, boletim semanal (comunicados)'}[PARTE]
# pacote
cab = """/*******************************************************************************
  Pacote      : """ + TITULO + """
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : """ + __import__('datetime').date.today().strftime('%d/%m/%Y') + """ pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: """ + {'i6b': 'pacote i6a ja rodado (banco 3.6).', 'i6a': 'pacote i5 ja rodado (banco 3.6).', 'i5': 'pacote i4b ja rodado (banco 3.6).', 'i4b': 'pacote i4a ja rodado (banco 3.6).', 'i4a': 'pacote i3b ja rodado (banco 3.6).', 'i3b': 'pacote i3a ja rodado (banco 3.6).', 'i3a': 'pacote i2 ja rodado (banco 3.6).', 'i2': 'pacote v36v ja rodado (banco 3.6).', 'v36v': 'pacote p40a ja rodado (banco 3.5).', 'p40a': 'pacote p09c ja rodado (banco 3.5).', 'p09c': 'pacote p09a ja rodado (banco 3.5).', 'p09a': 'pacote p25a ja rodado (banco 3.5).', 'p25a': 'pacote p31a ja rodado (banco 3.5).', 'p31a': 'pacote pf4 ja rodado (banco 3.5).', 'pf4': 'pacote pf3 ja rodado (banco 3.5).', 'pf3': 'pacote pf2 ja rodado (banco 3.5).', 'pf2': 'pacote pf1 ja rodado (banco 3.5).', 'pf1': 'pacote p53 ja rodado (banco 3.5).', 'p53': 'pacote b7g4 ja rodado (banco 3.5).', 'b7g4': 'pacote b7g2 ja rodado (banco 3.5).', 'b7g2': 'pacote p52b ja rodado (banco 3.5).', 'p52b': 'pacote p52a ja rodado (banco 3.5).', 'p52a': 'pacote b7f ja rodado (banco 3.5).', 'b7f': 'pacote b7e ja rodado (banco 3.5).', 'b7e': 'pacote b7d ja rodado (banco 3.5).', 'b7d': 'pacote b7c2 ja rodado (banco 3.5).', 'b7c2': 'pacote b7c1 ja rodado (banco 3.5).', 'b7c1': 'pacote b7b3 ja rodado (banco 3.5).', 'b7b3': 'pacote b7a ja rodado (banco 3.5).', 'b7a': 'pacote b6c ja rodado (banco 3.5).', 'b6c': 'pacote b6b ja rodado (banco 3.5).', 'b6b': 'pacote r31 ja rodado (banco 3.5).', 'r31': 'pacote b6a ja rodado (banco 3.5).', 'b6a': 'pacote b5f ja rodado (banco 3.5).', 'b5f': 'pacote b5e ja rodado (banco 3.5).', 'b5e': 'pacote b5d ja rodado (banco 3.5).', 'b5d': 'pacote b5c2 ja rodado (banco 3.5).', 'b5c2': 'pacote b5c1 ja rodado (banco 3.5).', 'b5c1': 'pacote b5b ja rodado (banco 3.5).', 'b5b': 'pacote b5a ja rodado (banco 3.5).', 'b5a': 'pacote r27c ja rodado (banco 3.5).', 'r27c': 'pacote r27a ja rodado (banco 3.5).', 'r27a': 'pacote b4d2b ja rodado (banco 3.5).', 'b4d2b': 'pacote b4d2a ja rodado (banco 3.5).', 'b4d2a': 'pacote b4d1 ja rodado (banco 3.5).', 'b4d1': 'pacote b4c ja rodado (banco 3.5).', 'b4c': 'pacote b4b ja rodado (banco 3.5).', 'b4b': 'pacote b4a ja rodado (banco 3.5).', 'b4a': 'pacote b3c ja rodado (banco 3.5).', 'b3c': 'pacote b3b ja rodado (banco 3.5).', 'b3b': 'pacote b3a ja rodado (banco 3.5).', 'b3a': 'pacote b2c ja rodado (banco 3.5).', 'b2c': 'pacote b2b ja rodado (banco 3.5).', 'b2b': 'pacote r24 ja rodado (banco 3.5).', 'r24': 'pacote b1c ja rodado (banco 3.5).', 'b1c': 'pacote b1b ja rodado (banco 3.5).', 'b1b': 'pacote b1a ja rodado (banco 3.5).', 'b1a': 'pacote p29d ja rodado (banco 3.5).', 'p29d': 'pacote p29a ja rodado (banco 3.5).', 'p29a': 'pacote p37 ja rodado (banco 3.5).', 'p37': 'pacote p11 ja rodado (banco 3.5).', 'p11': 'pacote r1 ja rodado (banco 3.5).', 'r1': 'pacote am_c1 ja rodado (banco 3.5).', 'am_c1': 'pacote am_b ja rodado (banco 3.5).', 'am_b': 'pacote am_a ja rodado (banco 3.5).', 'am_a': 'pacotes p50b2a e p50b2b ja rodados (banco 3.5).', 'p50b2b': 'pacote p50b2a ja rodado (banco 3.5).', 'p50b2a': 'pacotes p50 e p50b ja rodados (banco 3.5).', 'p50b': 'pacote p50 ja rodado (banco 3.5).', 'p50': 'pacote p49 ja rodado (banco 3.5).', 'p49': 'pacote v35v ja rodado (banco 3.5).', 'v35v': 'pacotes ba_a, ba_c e v35a ja rodados (banco 3.4).', 'v35a': 'pacotes ba_a e ba_c ja rodados (banco 3.4).', 'ba_c': 'pacote ba_a ja rodado (banco 3.4).', 'ba_a': 'pacotes r05a a r10a ja rodados (banco 3.4).', 'r10a': 'pacotes r09a e r09b ja rodados (banco 3.4).', 'r09b': 'pacote r09a ja rodado (banco 3.4).', 'r09a': 'pacote r06 ja rodado (banco 3.4).', 'r06': 'pacotes r05a e r05b ja rodados (banco 3.4).', 'r05b': 'pacote r05a ja rodado (banco 3.4).', 'r05a': 'pacotes r18, r11 e r16a ja rodados (banco 3.4).', 'r16a': 'pacotes r18 e r11 ja rodados (banco 3.4).', 'r11': 'pacotes do P44 e r18 ja rodados (banco 3.4).', 'r18': 'pacotes do P44 ja rodados (banco 3.4).', 'p44v': 'pacotes do P44 ja rodados (banco 3.3).', 'p44d': 'pacotes do P44 ja rodados.', 'p44h': 'pacotes do P44 ja rodados.', 'p44f_mig': 'migracao rodada (MIG.Linha_Destino e FIN.Lancamento_Venda_Access).', 'p44e': 'pacotes p44a a p44b ja rodados.', 'p44b': 'pacotes p44a e p44a2 ja rodados.', 'p44b_mig': 'pacote p44b ja rodado.', 'p44a2': 'pacotes p44a e p44a_mig ja rodados.', 'p44a': 'pacotes p39a, p39b e p39e ja rodados (banco 3.3).', 'p44a_mig': 'pacote p44a ja rodado.', 'p39e': 'pacotes p39a e p39b ja rodados.', 'p39b': 'pacote p39a ja rodado.', 'p39b_mig': 'pacote p39b ja rodado.', 'p39a': 'pacotes anteriores ja rodados (banco 3.2).', 'p02f4': 'pacotes anteriores ja rodados (p02f3).', 'p02f3e_mig': 'pacote p02f3 ja rodado.', 'p02f3': 'pacotes anteriores ja rodados.', 'p02f6a': 'pacotes anteriores ja rodados.', 'p36': 'pacotes anteriores ja rodados.', 'p34a': 'pacotes anteriores ja rodados (P30 em diante).', '02a': 'sql/local/00_SISTEMACMJ_LOCAL_Criar_Banco.sql já rodado.', '02b': 'pacote 02a já rodado.', '02b2': 'pacotes 02a e 02b já rodados.', '02c': 'pacotes 02a, 02b e 02b2 já rodados.', '02d': 'pacotes 02a, 02b, 02b2 e 02c já rodados.', '03a': 'pacotes 02a a 02d já rodados.', '03c': 'pacotes 02a a 02d e 03a já rodados.', '03c_mig': 'pacote 03c já rodado; CSV do Access na pasta legado/dados_brutos.', '03c2': 'pacotes 03c e 03c_mig já rodados.', '03c2b': 'pacote 03c2 e sql/local/03c2_Migracao_Cadastros_LOCAL.sql já rodados.', '03d': 'pacotes 02a a 03c2b já rodados.', '03g': 'pacotes 02a a 03d já rodados.', '03h': 'pacotes 02a a 03g já rodados.', '04a': 'pacotes 02a a 03h já rodados.', '04b': 'pacotes 02a a 04a já rodados.', '04b2': 'pacotes 02a a 04b já rodados.', '04c': 'pacotes 02a a 04b2 já rodados.', '04c2': 'pacotes 02a a 04c já rodados.', '04d': 'pacotes 02a a 04c2 já rodados.', '04d2': 'pacotes 02a a 04d já rodados.', '04e': 'pacotes 02a a 04d2 já rodados.', '04f': 'pacotes 02a a 04e já rodados.', '04f2a': 'pacotes 02a a 04f já rodados.', '04f2c': 'pacotes 02a a 04f2a já rodados.', '04f2d': 'pacotes 02a a 04f2c já rodados.', '04f2e': 'pacotes 02a a 04f2d já rodados.', '04g': 'pacotes 02a a 04f2e já rodados.', '04g5': 'pacotes 02a a 04g já rodados.', '04h': 'pacotes 02a a 04g5 já rodados.', '04h4': 'pacotes 02a a 04h já rodados.', 'p28b': 'pacotes 02a a 04h4 já rodados (banco 2.7).', 'p28c': 'pacote p28b já rodado.', 'p28d': 'pacotes p28b e p28c já rodados.', '04i': 'pacotes 02a a p28d já rodados (banco 2.8).', '04i5': 'pacote 04i já rodado.', 'p30': 'pacotes 02a a 04i5 já rodados (banco 2.9).', 'p30d': 'pacote p30 já rodado.', 'p01a': 'pacotes 02a a p30d já rodados (banco 3.0).', 'p01b': 'pacote p01a já rodado.', 'p02a': 'pacotes p01a e p01b já rodados.', 'p02b': 'pacote p02a já rodado.', 'p02c': 'pacotes p02a e p02b já rodados.', 'p02d': 'pacotes p02a a p02c já rodados.', 'p02e1': 'pacotes p02a a p02d já rodados.', 'p02e2': 'pacotes p02a a p02e1 já rodados.', 'p02c2': 'pacote p02c já rodado.', 'p33a1': 'pacotes p01a a p02e2b já rodados.', 'p33a1_mig': 'pacote p33a1 já rodado.', 'p33a2': 'pacotes p33a1 e p33a1_mig já rodados.', 'p33a3': 'pacote p33a2 já rodado.', 'p33b': 'pacotes p33a1 a p33a3 já rodados.', 'p33b3': 'pacote p33b já rodado.', 'p33b3_mig': 'pacote p33b3 já rodado.', 'p33b4': 'pacotes p33b e p33b3 já rodados.', 'p02e2b': 'pacote p02e2 já rodado.'}[PARTE] + """
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : """ + {'i6b': 'rodar sql/testes/IMOB/I6b_Homologacao_Planilha.sql, I2, I6a e as telas (com o rodar.cmd reaberto).', 'i6a': 'rodar sql/testes/IMOB/I6a_Homologacao_Carga.sql, I2 e PF3.', 'i5': 'rodar sql/testes/IMOB/I5_Homologacao_Espelho.sql, I2, I3a, I3b, I4a, I4b, 02b, 02c, 02d, P30, P34a, P50, P50b2a, PF3, sql/local/Ligar_Todas_As_Telas_LOCAL.sql e as telas (com o rodar.cmd reaberto).', 'i4b': 'rodar sql/testes/IMOB/I4b_Homologacao_Tela_Preco.sql, I4a, I2, I3a, I3b, 04e, 04f, P34a, P50b2a, P30, PF3, sql/local/Ligar_Todas_As_Telas_LOCAL.sql e as telas (com o rodar.cmd reaberto).', 'i4a': 'rodar sql/testes/IMOB/I4a_Homologacao_Tabela_Preco.sql, I2, I3a, I3b, 02a, 02b, 02c, 02d, 04b, P30, P34a, P50, P50b2a e PF3.', 'i3b': 'rodar sql/testes/IMOB/I3b_Homologacao_Unidades.sql, I2, I3a, P34a, P50b2a, P30, PF3, sql/local/Ligar_Todas_As_Telas_LOCAL.sql e as telas (com o rodar.cmd reaberto).', 'i3a': 'rodar sql/testes/IMOB/I3a_Homologacao_Escolhas.sql, I2, P34a, P50b2a, PF3, 04e, P30, sql/local/Ligar_Todas_As_Telas_LOCAL.sql e as telas (com o rodar.cmd reaberto).', 'i2': 'rodar sql/testes/IMOB/I2_Homologacao_Imoveis.sql, 02a, 02b, 02c, 02d, 03a, 04b, P34a, P50, P50b2a, PF2 e PF3.', 'v36v': 'reabrir o rodar.cmd (programa 3.6) e rodar os testes das telas.', 'p40a': 'rodar sql/testes/FIN/P40a_Homologacao_Renegociacao.sql, P09a, P33a2, R27a, R16, P44e, R1, 04g, 03c, 04f, P50, P50b2a e as telas (com o rodar.cmd reaberto).', 'p09c': 'rodar sql/testes/FIN/P09c_Homologacao_Extrato_Boleto.sql, P25, R06, B5e, B7e, B4c e as telas (com o rodar.cmd reaberto).', 'p09a': 'rodar sql/testes/FIN/P09a_Homologacao_Credito_Cliente.sql, 04g, R1, PF1, PF2, P29a, 03c, P50 e P50b2a.', 'p25a': 'rodar sql/testes/FIN/P25_Homologacao_Conferencia_Diaria.sql, P52a, P53, P50, P50b2a e as telas.', 'p31a': 'rodar sql/testes/FIN/P31_Homologacao_Fechamento.sql.', 'pf4': 'rodar sql/testes/FIN/P33b_Homologacao_Livro_Caixa.sql, P33b3, P33b4 e R18.', 'pf3': 'rodar sql/testes/SIS/PF3_Homologacao_Permissoes.sql, 02c, 04b, 04b2, 03d_Registro_Existe, 04f e B5c2.', 'pf2': 'rodar sql/testes/FIN/PF2_Homologacao_Uso_Real.sql, 04g, 04g2, R05, R10, 04i2, BA, B4c, B4d, B7e e as telas (com o rodar.cmd reaberto).', 'pf1': 'rodar sql/testes/FIN/PF1_Homologacao_Dinheiro.sql, 04g, 04g2, R05, R10, R24, P33b, P44e e as telas (com o rodar.cmd reaberto).', 'p53': 'rodar sql/testes/SIS/P53_Homologacao_Grupos_Email_Tela.sql, 02d, 04b, P50b2a e as telas (com o rodar.cmd reaberto).', 'b7g4': 'rodar sql/testes/SIS/B7g4_Homologacao_Limpeza_Historico.sql, 02a, 02d, P52a e P52b.', 'b7g2': 'rodar sql/testes/COBR/B6c_Homologacao_Segunda_Via.sql, B2b, B2c, B6a, B6b, B7c1, P50, P50b2a e as telas (com o rodar.cmd reaberto).', 'p52b': 'rodar sql/testes/SIS/P52b_Homologacao_Rotinas_Executar.sql, P52a, 02d e as telas (com o rodar.cmd reaberto).', 'p52a': 'rodar sql/testes/SIS/P52a_Homologacao_Rotinas_Tela.sql, 02d, V35, P50b2a e as telas (com o rodar.cmd reaberto).', 'b7f': 'rodar sql/testes/COBR/B7f_Homologacao_Api_Tela.sql, B1b, B5c2, B7a, B7e e as telas (com o rodar.cmd reaberto).', 'b7e': 'rodar sql/testes/COBR/B7e_Homologacao_Api_Pagos.sql, B4a a B4d1, B5e, B7a, P50, P50b2a e, com o rodar.cmd reaberto, sql/local/B7e_Pagos_Do_Comeco_Ao_Fim_LOCAL.sql.', 'b7d': 'rodar sql/testes/COBR/B7d_Homologacao_Api_Baixa.sql, B3a, B3b, B3c, B5d, B7a, B7c2 e, com o rodar.cmd reaberto, sql/local/B7c2_Fila_Do_Comeco_Ao_Fim_LOCAL.sql.', 'b7c2': 'rodar sql/testes/COBR/B7c2_Homologacao_Api_Login.sql, B7a, B7c1 e, com o rodar.cmd reaberto, sql/local/B7c2_Fila_Do_Comeco_Ao_Fim_LOCAL.sql.', 'b7c1': 'rodar sql/testes/COBR/B7c1_Homologacao_Api_Registro.sql, B7a, P50 e P50b2a.', 'b7b3': 'rodar sql/testes/COBR/B7b3_Homologacao_Testar_Conexao.sql, B1a, B3a, B5b e as telas (com o rodar.cmd reaberto).', 'b7a': 'rodar sql/testes/COBR/B7a_Homologacao_Api_Fila.sql, B1a a B1c, B3a, B5b, B5c2, B5d, P50, P50b2a, P50b2b e as telas.', 'b6c': 'rodar sql/testes/COBR/B6c_Homologacao_Segunda_Via.sql, B6a, B6b, B2b, B2c, B1b, B5c1, B5c2 e as telas (com o rodar.cmd reaberto).', 'b6b': 'rodar sql/testes/COBR/B6b_Homologacao_Boleto_Email_Enviar.sql, B6a, B2c, B5c2, P29a, P29d, P39a, P11 e as telas (com o rodar.cmd reaberto).', 'r31': 'rodar sql/testes/FIN/R10_Homologacao_Aplicacoes.sql e as telas (com o rodar.cmd reaberto).', 'b6a': 'rodar sql/testes/COBR/B6a_Homologacao_Boleto_Email.sql, B1b, B2b, B2c, B5a, B5c2, P29a, P29d, P39a, P50, P50b2a e as telas (com o rodar.cmd reaberto).', 'b5f': 'rodar sql/testes/COBR/B5f_Homologacao_Boleto_Movimentacao.sql, 04f, 04f2a, 04f2c, 04g4, P44h, R1, R27c, B5a, B5c1 e as telas (com o rodar.cmd reaberto).', 'b5e': 'rodar sql/testes/COBR/B5e_Homologacao_Retorno_Tela.sql, B4a a B4d1, B5c1, B5c2, P50b2a e as telas (com o rodar.cmd reaberto).', 'b5d': 'rodar sql/testes/COBR/B5d_Homologacao_Remessa_Tela.sql, B3a, B3b, B3c, B5c2, 04b e as telas (com o rodar.cmd reaberto).', 'b5c2': 'rodar sql/testes/COBR/B5c2_Homologacao_Boleto_Emitir_Tela.sql, B5c1, B1b, B1c, B2c, B5a, 04b, 04f, 04g4, P02b e as telas (com o rodar.cmd reaberto).', 'b5c1': 'rodar sql/testes/COBR/B5c1_Homologacao_Boleto_Lista.sql, B5b, B5a, B1b, B1c, B2b, B2c, 04f, 04f2c, R27a, R27c, P50b2a e as telas (com o rodar.cmd reaberto).', 'b5b': 'rodar sql/testes/COBR/B5b_Homologacao_Convenio_Tela.sql, B1a, B1c, B3a, B5a, 04f, 04f2c, P33a2, P44d, R27a, R27c, P50b2a e as telas (com o rodar.cmd reaberto).', 'b5a': 'rodar sql/testes/COBR/B5a_Homologacao_Boleto_Site.sql, B1a a B1c, 04f, 04f2c, R27c e as telas (com o rodar.cmd reaberto).', 'r27c': 'rodar sql/testes/FIN/R27c_Homologacao_Sem_Dados.sql, R27a, P33a2, P44d, 04f, 04f2c, 04g4, R1, P50, P50b2a e as telas (com o rodar.cmd reaberto).', 'r27a': 'rodar sql/testes/FIN/R27a_Homologacao_Dados_Reajuste.sql, P33a2, P44d, B1c, 04f e os do lancamento.', 'b4d2b': 'rodar sql/testes/BANCO/B4d2b_Homologacao_Contagem_Regras.sql, B4d2a, 04i1, 04i2, 04i4, R05b, R06, R09, R24, BA e as telas (com o rodar.cmd reaberto).', 'b4d2a': 'rodar sql/testes/BANCO/B4d2a_Homologacao_Conjuntos.sql, 04i2, 04i1, 04i4, R05b, R06, R09, R24, BA, P50, P50b2a e as telas.', 'b4d1': 'rodar sql/testes/COBR/B4d1_Homologacao_Retorno_De_Fora.sql, B4c, B4b, B4a, B1c e 04g4.', 'b4c': 'rodar sql/testes/COBR/B4c_Homologacao_Retorno_Baixar.sql, B4b, B4a, B3a a B3c, B1b, B1c, 04g, V35 e 02d.', 'b4b': 'rodar sql/testes/COBR/B4b_Homologacao_Retorno_Gravar.sql, B4a, B3a a B3c, B2c, B1b e B1c.', 'b4a': 'rodar sql/testes/COBR/B4a_Homologacao_Retorno_Previa.sql, B3c, B3b e B1c.', 'b3c': 'rodar sql/testes/COBR/B3c_Homologacao_Remessa_Envio.sql, B3b, B3a, B1b, B1c, B2c, P50, P50b2a e as telas (com o rodar.cmd reaberto).', 'b3b': 'rodar sql/testes/COBR/B3b_Homologacao_Remessa_Gerar.sql, testes/remessa/conferir_remessa.py na saida dele, B3a, B1b e B2c.', 'b3a': 'rodar sql/testes/COBR/B3a_Homologacao_Remessa_Previa.sql, B1a, B1b, B1c, B2b e B2c.', 'b2c': 'rodar sql/testes/COBR/B2c_Homologacao_Impressao.sql, B2b, B1a, B1b, B1c, P50, P50b2a e as telas (com o rodar.cmd reaberto).', 'b2b': 'rodar sql/testes/COBR/B2b_Homologacao_Aviso.sql, B1a, B1b, P50, P50b2a e as telas.', 'r24': 'rodar sql/testes/BANCO/R24_Homologacao_Cheque_Transito.sql, P49, 04i1, 04i2, 04i4, R05b, R06, R09, BA, 04g, 04g2, 04g4 e as telas (com o rodar.cmd reaberto).', 'b1c': 'rodar sql/testes/COBR/B1c_Homologacao_Travas.sql, 04f, 04g, 04g4, P02b, P02b2, P33a2, P44d, R1, R05, BA, P29a, 04b e as telas.', 'b1b': 'rodar sql/testes/COBR/B1b_Homologacao_Boleto.sql e B1a.', 'b1a': 'rodar sql/local/B1_Convenios_CMJ.sql, sql/testes/COBR/B1a_Homologacao_Convenio.sql, P34a, P30 e 02d.', 'p29d': 'rodar sql/testes/FIN/P29d_Homologacao_Recibo_Email.sql, P29a, P39a, P11, P50, P50b2a e os testes das telas (com o rodar.cmd reaberto).', 'p29a': 'rodar sql/testes/FIN/P29a_Homologacao_Recibo.sql, 04g, P50, P50b2a, 02d e AMc.', 'p37': 'rodar sql/testes/FIN/P37_Homologacao_Documentos.sql, 04f2c, P50, P50b2a, P50b2b, 02d e os testes das telas (com o rodar.cmd reaberto).', 'p11': 'rodar sql/testes/SIS/P11_Homologacao_Contato_No_Email.sql, P50b2b, 03d (rodape), 02d, P39a e P33b3.', 'r1': 'rodar sql/testes/FIN/R1_Homologacao_Corrigir_Parceiro.sql, 04f, 04f2c, 04g4 e os testes das telas (com o rodar.cmd reaberto).', 'am_c1': 'rodar sql/testes/FIN/AMc_Homologacao_Retornar.sql, AMa, P50, P50b2a e 02d.', 'am_b': 'rodar sql/testes/FIN/AMa_Homologacao_Arquivo_Morto.sql, P50b2a e os testes das telas (com o rodar.cmd reaberto).', 'am_a': 'rodar sql/local/AMa_Habilitar_Arquivo_Morto_LOCAL.sql, sql/testes/FIN/AMa_Homologacao_Arquivo_Morto.sql, 03c, P50, P50b2a e os testes das telas (com o rodar.cmd reaberto).', 'p50b2b': 'rodar sql/testes/SIS/P50b2b_Homologacao_Parametros_No_Email.sql, 02d, 03d (rodape), P28b e V35.', 'p50b2a': 'rodar sql/testes/SIS/P50b2a_Homologacao_Parametros_Da_Tela.sql e os testes das telas (com o rodar.cmd reaberto).', 'p50b': 'rodar sql/testes/SIS/P50b_Homologacao_Numero_Nas_Telas.sql e os testes das telas (com o rodar.cmd reaberto).', 'p50': 'rodar sql/testes/SIS/P50_Homologacao_Numero_Parametro.sql, 04f2d_Homologacao_Parametros.sql, 02d_Homologacao_SIS.sql e os testes das telas.', 'p49': 'rodar sql/testes/BANCO/P49_Homologacao_Saldo_Inicial.sql, CAD/04e_Homologacao_Cadastros_Base.sql e os testes das telas.', 'v35v': 'reabrir o rodar.cmd (programa 3.5) e rodar os testes das telas.', 'v35a': 'rodar sql/testes/SIS/02d_Homologacao_SIS.sql e V35_Homologacao_Saude_Diaria.sql.', 'ba_c': 'rodar sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql e 04i2_Homologacao_Conciliacao.sql.', 'ba_a': 'rodar sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql, R06_Homologacao_Baixar_Pela_Linha.sql e 04i2_Homologacao_Conciliacao.sql.', 'r10a': 'rodar sql/local/R10_Plano_IRRF.sql, sql/local/R10_Habilitar_Aplicacoes_LOCAL.sql e sql/testes/FIN/R10_Homologacao_Aplicacoes.sql.', 'r09b': 'rodar sql/testes/BANCO/R09_Homologacao_Transferir_Pela_Linha.sql, 04i4_Homologacao_Lancar_Regras.sql e 04i2_Homologacao_Conciliacao.sql.', 'r09a': 'rodar sql/testes/BANCO/R09_Homologacao_Transferir_Pela_Linha.sql.', 'r06': 'rodar sql/testes/BANCO/R06_Homologacao_Baixar_Pela_Linha.sql.', 'r05b': 'rodar sql/testes/BANCO/R05b_Homologacao_Juntar_Linhas.sql e 04i2_Homologacao_Conciliacao.sql.', 'r05a': 'rodar sql/testes/FIN/R05_Homologacao_Baixa_Por_Parcela.sql, 04g_Homologacao_Baixa.sql e 04g4_Homologacao_Baixa_Estornada.sql.', 'r16a': 'rodar sql/local/R16_Habilitar_Receitas_Recebidas_LOCAL.sql e sql/testes/FIN/R16_Homologacao_Receitas_Recebidas.sql.', 'r11': 'rodar sql/testes/BANCO/R11_Homologacao_OFX_Conta_Preferida.sql e 04i1_Homologacao_Importar_OFX.sql.', 'r18': 'rodar sql/testes/FIN/P33b_Homologacao_Livro_Caixa.sql e R18_Homologacao_Contrapartida.sql.', 'p44v': 'reabrir o rodar.cmd (programa 3.4) e rodar os testes das telas.', 'p44d': 'rodar sql/testes/FIN/P44d_Homologacao_Reajuste_Credito.sql (ensaio) e P33a2_Homologacao_Reajuste.sql.', 'p44h': 'rodar sql/testes/FIN/P44h_Homologacao_So_Contabil.sql, 04f2a e 04f2d, e os testes das telas.', 'p44f_mig': 'EXEC MIG.MIG_Saldo_Contrato_Conferencia_Listar @SoDiferencas = 1; teste sql/testes/MIG/P44_Homologacao_Migracao_Virada.sql.', 'p44e': 'rodar sql/testes/FIN/P44e_Homologacao_Valor_Atualizado.sql e os testes das telas.', 'p44b': 'rodar o p44b_mig, MIG.MIG_Nota_Fiscal_Processar e sql/local/P44b_Habilitar_Notas_Fiscais_LOCAL.sql; teste sql/testes/FIN/P44b_Homologacao_Notas_Fiscais.sql.', 'p44b_mig': 'EXEC MIG.MIG_Nota_Fiscal_Processar (conferencia por obra).', 'p44a2': 'rodar sql/testes/FIN/P44a_Homologacao_Custo_Receitas.sql (no ensaio) e os testes das telas.', 'p44a': 'rodar o p44a_mig e MIG.MIG_Custo_Processar; depois sql/testes/FIN/P39b_Homologacao_Custo.sql e P44a_Homologacao_Custo_Receitas.sql.', 'p44a_mig': 'EXEC MIG.MIG_Custo_Processar (conferencia por obra, despesas e receitas).', 'p39e': 'reabrir o rodar.cmd (programa 3.3) e rodar os testes das telas.', 'p39b': 'rodar o p39b_mig e MIG.MIG_Custo_Processar; depois sql/testes/FIN/P39b_Homologacao_Custo.sql.', 'p39b_mig': 'EXEC MIG.MIG_Custo_Processar (conferencia por obra).', 'p39a': 'conferir SIS.Item_Acao (IMPRIMIR e ENVIAR nas telas com EXPORTAR) e testar as saidas pela tela.', 'p02f4': 'reabrir o rodar.cmd (programa 3.1) e rodar os testes das telas.', 'p02f3e_mig': 'conferir CAD.Empresa.LIVRO_CONTABIL (5 empresas = 1).', 'p02f3': 'testes das telas (indices e livro caixa).', 'p02f6a': 'conferir os 3 parametros BACKUP_NUVEM_* em SIS.Parametro (o script do servidor usa na P02f6b).', 'p36': 'nada (o Enter e da tela; conferido pelos testes das telas, secao 25).', 'p34a': 'rodar sql/testes/SIS/P34a_Homologacao_Codigo_Tela.sql e sql/testes/SIS/P30_Homologacao_Modulos.sql.', 'p33b4': 'rodar sql/testes/FIN/P33b_Homologacao_Livro_Caixa.sql e P33b3_Homologacao_Livro_Abertura.sql; testes de permissao EXPORTAR/ENVIAR no P33b4.', 'p33b3': 'rodar os testes 04f, 04f2a, 04g, 04g2, 04i2, 04i4, P02b, P33a2, P30 e P33b.', 'p33b3_mig': 'nada (sem mudanca de regra).', 'p33b': 'rodar sql/local/P33b_Habilitar_Livro_Caixa_LOCAL.sql e sql/testes/FIN/P33b_Homologacao_Livro_Caixa.sql.', 'p33a3': 'rodar sql/local/P33a3_Habilitar_Indices_Reajuste_LOCAL.sql e os testes das telas.', 'p33a2': 'rodar sql/testes/FIN/P33a2_Homologacao_Reajuste.sql, CAD/P33a1 e FIN/04f.', 'p33a1': 'rodar sql/testes/CAD/P33a1_Homologacao_Indices_Reajuste.sql.', 'p33a1_mig': 'rodar sql/local/P33a1_Migracao_Reajuste_LOCAL.sql (prévia; depois com @Executar = 1) e o teste P33a1.', 'p02c2': 'rodar sql/local/P02c_Migracao_Ocorrencias_LOCAL.sql com @Executar = 1 e sql/testes/MIG/P02c_Homologacao_Migracao_Ocorrencias.sql.', 'p02e2b': 'rodar sql/testes/FIN/P02a, P02b, P02e2 e SIS/P01a.', 'p02e2': 'rodar sql/testes/FIN/P02e2_Homologacao_Projecao_Agenda.sql e 04h_Homologacao_Agenda.sql.', 'p02e1': 'rodar sql/testes/FIN/P02e1_Homologacao_Geracao_Automatica.sql, P02b, P02b2, P02a e 04f.', 'p02d': 'rodar sql/testes/FIN/P02a, P02b, P02b2 e MIG/P02c.', 'p02c': 'rodar sql/local/P02c_Migracao_Ocorrencias_LOCAL.sql (prévia; depois com @Executar = 1).', 'p02b': 'rodar sql/testes/FIN/P02b_Homologacao_Geracao.sql, P02b2_Homologacao_Atualiza_Valor.sql, P02a, 04f e 04g.', 'p02a': 'rodar sql/local/P02a_Habilitar_Ocorrencias_LOCAL.sql e sql/testes/FIN/P02a_Homologacao_Ocorrencias.sql.', 'p01b': 'rodar sql/local/P01b_Habilitar_Feriados_LOCAL.sql e sql/testes/SIS/P01b_Homologacao_Feriados_Tela.sql, P01a e 04f2d.', 'p01a': 'rodar sql/testes/SIS/P01a_Homologacao_Feriados.sql e 02a_Homologacao_SIS.sql.', 'p30d': 'rodar sql/testes/SIS/04c_Homologacao_Versoes.sql e 03h_Homologacao_Atualizacao.sql.', 'p30': 'rodar sql/testes/SIS/P30_Homologacao_Modulos.sql, 02c_Homologacao_SIS.sql e 02d.', '04i5': 'rodar sql/testes/SIS/04c_Homologacao_Versoes.sql e 03h_Homologacao_Atualizacao.sql.', '04i': 'rodar sql/local/04i_Habilitar_Conciliacao_LOCAL.sql, sql/testes/BANCO/04i1_Homologacao_Importar_OFX.sql, 04i2_Homologacao_Conciliacao.sql e 04i4_Homologacao_Lancar_Regras.sql.', 'p28d': 'rodar sql/testes/SIS/04c_Homologacao_Versoes.sql e 03h_Homologacao_Atualizacao.sql.', 'p28c': 'rodar MIG.MIG_Movimento_Transformar novo (sql/objetos/MIG) e sql/local/03c2b_Migracao_Movimento_LOCAL.sql; teste sql/testes/MIG/P28c_Homologacao_Venda_Access.sql.', 'p28b': 'rodar sql/testes/SIS/P28b_Homologacao_Ambiente.sql, 02d e 03d_Homologacao_Rodape_Email.', '04h4': 'rodar sql/testes/SIS/04c_Homologacao_Versoes.sql e 03h_Homologacao_Atualizacao.sql.', '04h': 'rodar sql/local/04h1_Habilitar_Agenda_LOCAL.sql e sql/testes/FIN/04h_Homologacao_Agenda.sql.', '04g5': 'rodar sql/testes/SIS/04c_Homologacao_Versoes.sql e 03h_Homologacao_Atualizacao.sql.', '04g': 'rodar sql/testes/FIN/04g_Homologacao_Baixa.sql e 04g2_Homologacao_Caixa.sql.', '04f2e': 'rodar sql/testes/SIS/04c_Homologacao_Versoes.sql e 03h_Homologacao_Atualizacao.sql.', '04f2d': 'rodar sql/testes/FIN/04f2d_Homologacao_Movimentacao.sql, SIS/04f2d_Homologacao_Parametros.sql, 04f2c, 04f2a e 02a.', '04f2c': 'rodar sql/testes/FIN/04f2c_Homologacao_Pendencias.sql, 04f e 04b.', '04f2a': 'rodar sql/testes/FIN/04f2a_Homologacao_Lista.sql e 04f.', '04f': 'rodar sql/testes/FIN/04f_Homologacao_Lancamentos.sql, 03c, 04b e 04e.', '04e': 'rodar sql/testes/CAD/04e_Homologacao_Cadastros_Base.sql, 03a e 04b.', '04d2': 'rodar sql/testes/MIG/04d2_Homologacao_Endereco.sql, CAD/04d_Homologacao_Parceiros.sql e SIS/04c_Homologacao_Versoes.sql.', '04d': 'rodar sql/testes/CAD/04d_Homologacao_Parceiros.sql, 03a e 04b.', '04c2': 'rodar sql/testes/SIS/04c_Homologacao_Versoes.sql e 03h_Homologacao_Atualizacao.sql.', '04c': 'rodar sql/testes/SIS/04c_Homologacao_Versoes.sql e 03h_Homologacao_Atualizacao.sql.', '04b2': 'rodar sql/testes/SIS/04b2_Homologacao_Historico.sql e 04b_Homologacao_Lixeira_Desfazer.sql.', '04b': 'rodar sql/testes/SIS/04b_Homologacao_Lixeira_Desfazer.sql, 04a, 03a e 02b.', '04a': 'rodar sql/testes/SIS/04a_Homologacao_Usuarios.sql e 02b_Homologacao_SIS.sql.', '03h': 'rodar sql/testes/SIS/03h_Homologacao_Atualizacao.sql.', '03g': 'rodar sql/testes/SIS/03g_Homologacao_Ajuda_Geral.sql.', '03d': 'enviar um comunicado de teste e conferir o rodapé sem CNPJ.', '02a': 'rodar sql/testes/SIS/02a_Homologacao_SIS.sql.', '02b': 'rodar sql/testes/SIS/02b_Homologacao_SIS.sql e depois\n                sql/testes/SIS/02a_Homologacao_SIS.sql (v1.1).', '02b2': 'rodar sql/testes/SIS/02b2_Homologacao_SIS.sql.', '02c': 'rodar sql/testes/SIS/02c_Homologacao_SIS.sql e depois\n                02b_Homologacao_SIS.sql (v1.2), para conferir que nada quebrou.',
          '02d': 'rodar sql/testes/SIS/02d_Homologacao_SIS.sql e depois\n                02c_Homologacao_SIS.sql (v1.3) e 02b_Homologacao_SIS.sql.',
          '03a': 'rodar sql/testes/CAD/03a_Homologacao_CAD.sql e depois\n                02d, 02c e 02b, para conferir que nada quebrou.',
          '03c_mig': 'rodar sql/local/03c_Ensaio_Migracao_LOCAL.sql.',
          '03c2b': 'rodar sql/local/03c2b_Migracao_Movimento_LOCAL.sql.',
          '03c2': 'rodar sql/testes/CAD/03c2_Homologacao_CAD.sql e 03a_Homologacao_CAD.sql;\n                depois sql/local/03c2_Migracao_Cadastros_LOCAL.sql.',
          '03c': 'rodar sql/testes/FIN/03c_Homologacao_FIN.sql e depois\n                03a e 02d, para conferir que nada quebrou.'}[PARTE] + """
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO
"""
partes = [cab]
for p in ORDEM:
    partes.append('\n-- =============================================================================\n-- Arquivo: sql/' + p + '\n-- =============================================================================\n')
    partes.append(ler(p).rstrip('\n') + '\n')
partes.append("\nPRINT N'Pacote " + PARTE + " concluído sem erro.';\nGO\n\nSET NOEXEC OFF;\nGO\n")

for root, _, files in os.walk(BASE):
    for f in files:
        if f.endswith('.sql'):
            rel = os.path.relpath(os.path.join(root, f), BASE)
            if rel.startswith('pacotes'): continue
            gravar(rel, ler(rel))
gravar('pacotes/' + PARTE + ('_IMOB' if PARTE in ('i2', 'i3a', 'i3b', 'i4a', 'i4b', 'i5', 'i6a', 'i6b') else '_COBR' if PARTE in ('b1a', 'b1b', 'b1c', 'b2b', 'b2c', 'b3a', 'b3b', 'b3c', 'b4a', 'b4b', 'b4c', 'b4d1', 'b5a', 'b5b', 'b5c1', 'b5c2', 'b5d', 'b5e', 'b5f', 'b6a', 'b6b', 'b6c', 'b7a', 'b7b3', 'b7c1', 'b7c2', 'b7d', 'b7e', 'b7f', 'b7g2') else '_BANCO' if PARTE in ('04i', 'ba_a', 'ba_c', 'p49', 'r24', 'b4d2a', 'b4d2b') else ('_SIS' if (PARTE.startswith('02') or PARTE in ('pf3', 'p53', 'b7g4', 'p52b', 'p52a', 'p11', 'p50b2b', 'p50b2a', 'p50b', 'p50', 'v36v', 'v35v', 'v35a', '03d', '03g', '03h', '04a', '04b', '04b2', '04c', '04c2', '04f2e', '04g5', '04h4', 'p39a', 'p28b', 'p28d', '04i5', 'p30', 'p30d', 'p01a', 'p01b', 'p34a', 'p36', 'p02f6a', 'p02f4', 'p39e', 'p44v')) else ('_FIN' if PARTE == '03c' else ('' if PARTE == '03c_mig' else ('_mig' if PARTE in ('03c2', '03c2b', 'p02c', 'p02c2', 'p33a1_mig', 'p33b3_mig', 'p02f3e_mig', 'p39b_mig', 'p44a_mig', 'p44b_mig', 'p44f_mig') else ('_FIN' if PARTE in ('04f', '04f2a', '04f2c', '04f2d', '04g', '04h', 'p28c', 'p02a', 'p02b', 'p02d', 'p02e1', 'p02e2', 'p02e2b', 'p33a1', 'p33a2', 'p33a3', 'p33b', 'p33b3', 'p33b4', 'p02f3', 'p39b', 'p44a', 'p44a2', 'p44b', 'p44e', 'p44h', 'p44d', 'r18', 'am_a', 'am_b', 'am_c1', 'r1', 'p37', 'p29a', 'p29d', 'r27a', 'r27c', 'pf1', 'pf2', 'p40a', 'p09a', 'p09b', 'p09c', 'p25a', 'p31a', 'pf4', 'r31') else '_CAD')))))) + '_LOCAL.sql', ''.join(partes))

# conferência
for root, _, files in os.walk(BASE):
    for f in sorted(files):
        if not f.endswith('.sql'): continue
        b = open(os.path.join(root, f), 'rb').read()
        bom = b.startswith(b'\xef\xbb\xbf')
        lf_solto = b.replace(b'\r\n', b'').count(b'\n')
        cr_solto = b.replace(b'\r\n', b'').count(b'\r')
        asc = all(x < 128 for x in b[3:] if bom) if bom else all(x < 128 for x in b)
        ok = lf_solto == 0 and cr_solto == 0 and (bom != asc or (not bom and asc))
        print(('OK ' if ok else 'ERRO ') + os.path.relpath(os.path.join(root, f), BASE), 'BOM' if bom else 'sem BOM', len(b))
