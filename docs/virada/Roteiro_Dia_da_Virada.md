# Roteiro do dia da virada (fase 8) – SisCMJ na CMJ

Versão 1.0 (13/12/2026, P44). Para: Celso. **Aprovado pelo Celso em 13/12/2026, 15h03** ("sobre o roteiro tudo bem"): os scripts e o pacote da virada são gerados quando o Celso avisar que é a versão da virada (decisão de 13/12/2026). O que a Renata faz e confere está no guia dela (`docs/virada/Guia_Renata_Virada.md`); a decisão de virar segue os **Critérios de aprovação da virada** (`Documentos_SisCMJ/Historico/2026-12/14-12-2026/03_Criterios_de_Aprovacao_da_Virada.docx`).

**Ideia geral** (a mesma do "ensaio limpo" de 12/12/2026, que já foi feito e conferido): o banco de teste é **trocado** por um banco novo, montado no notebook a partir do Access do último dia (MASTER do zero + migração completa), conferido, levado ao servidor e ligado como **definitivo** (sem a faixa TESTE). O Access fica guardado, só para consulta.

## 0. Antes (semana anterior)

- [ ] Critérios de aprovação assinados (todos "Sim" ou aceitos por escrito) e **data da virada** combinada com a CMJ: de preferência **sexta à tarde ou sábado**, logo depois de um fechamento de mês, para o livro caixa e o custo começarem num mês inteiro.
- [ ] Respostas da Renata do pacote de 14/12 aplicadas (P44c colunas do livro, P44d reajuste com crédito abatido, venda da Music sem data-base, P40).
- [ ] Índices de reajuste (INCC-M) cadastrados até o mês da virada; para a parcela judicial do Maui, os meses desde a data-base, se o advogado pedir a correção.
- [ ] **Versão da virada** gerada no notebook (o Celso avisa): banco e programa novos, nota da versão, `montar_master.py` (já com os pacotes do P44) e `montar_migracao.py`, testes SQL e das telas, `publicar`. Ensaio do MASTER **do zero e por cima** no banco `SISTEMACMJ` do notebook.
- [ ] Script `Virada_Ligar_Definitivo.sql` (a gerar com a versão): ambiente definitivo (`AMBIENTE` ≠ TESTE, sem desvio de e-mail para teste), parâmetros da virada (abaixo), todas as telas da versão 1 ligadas (custo, notas fiscais, livro caixa, reajuste...), sem `EXEC` de teste. Substitui os `*_Habilitar_*_Teste.sql` (o `P39_Habilitar_3_3_Teste.sql` tem a migração do custo antiga).
- [ ] Avisar os usuários do dia e da hora em que o Access para de receber lançamentos.

## 1. Último dia no Access (D-0, de manhã)

- [ ] A Renata termina os lançamentos do dia no Access e **avisa que parou** (ninguém lança mais no Access).
- [ ] Cópia do `CashBookCMJ_be.mdb` para o Google Drive (como em 12/12) e para o notebook do Celso (`CashBookCMJ\`).
- [ ] Guardar também uma cópia do `.mdb` com a data no nome, **somente leitura**: é o registro oficial do que havia no Access no dia.

## 2. Rodada final da migração no notebook (cerca de 1h30)

- [ ] Extração do Access pelo executor (`entrada\extrair_access.pedido`, cerca de 20 min).
- [ ] Banco `SISTEMACMJ` do notebook **recriado** (`sql\local\P02g_M1c_Recriar_Banco_Ensaio.sql`) → MASTER da versão da virada → MIGRACAO.
- [ ] Correções dos casos copiadas do LOCAL (`MIG_Caso_Correcao_Exportar`).
- [ ] Rodada na **ordem certa** (diário de 12/12/2026): `MIG_Carga_Processar` → `MIG_Movimento_Preparar @Corte = '2022-01-01'` → `MIG_Cadastros_Processar` → `MIG_Arquivo_Morto_Processar` → `MIG_Movimento_Transformar @Executar = 1` → `MIG_Ocorrencias_Processar @Executar = 1` → `MIG_Reajuste_Processar @Executar = 1` → `Carga_MIG_Empresa_Livro_Contabil` → `MIG_Livro_Processar` → `MIG_Custo_Processar` → `MIG_Nota_Fiscal_Processar`.
- [ ] **Conferências (todas têm de passar; se uma falhar, PARAR e a virada é adiada, o Access continua)**:
  - títulos a pagar e a receber por ano: Access × SisCMJ com **diferença 0**;
  - casos da migração: nenhum com valor em aberto pendente;
  - ocorrências mensais: nenhuma sem migrar;
  - livro caixa: mês da virada e o anterior iguais ao Access em todas as empresas;
  - custo por empresa/obra e receitas: conferência da `MIG_Custo_Processar` sem diferença;
  - notas fiscais: conferência da `MIG_Nota_Fiscal_Processar` sem diferença;
  - **saldo devedor por cliente/contrato**, Access × SisCMJ: `EXEC MIG.MIG_Saldo_Contrato_Conferencia_Listar @SoDiferencas = 1` (só diferenças explicadas pelo abatimento);
  - **teste automático da migração** `sql/testes/MIG/P44_Homologacao_Migracao_Virada.sql` (títulos por ano, casos com valor em aberto, saldo por contrato, custo e notas fiscais): tudo OK;
  - testes SQL de homologação no ensaio (P44a, P44b, P44e).
- [ ] Backup do banco conferido: `SISTEMACMJ_VIRADA_<data>.bak` em `C:\SisCMJ_Publicacao`.

## 3. No servidor da CMJ (cerca de 1h)

Mesmo caminho da implantação da 3.2 (`instalacao\teste_cmj\Implantacao_3.2_CMJ.txt`), com o banco da virada:

- [ ] Pacote da versão e o `.bak` da virada pelo AnyViewer (sem zip), para `C:\SisCMJ_Instalacao\`.
- [ ] `atualizar.cmd` da versão nova (o programa sobe de versão; o banco de teste ainda está lá).
- [ ] **Backup do banco de teste** antes da troca (o script de restauração faz em `D:\SisCMJ_Backup\Atualizacao\`).
- [ ] `Stop-Service SisCMJ` → restaurar o banco da virada → `P28e_Pos_Restauracao` (dono `sa`, papel da API) → `Virada_Ligar_Definitivo.sql` → `Start-Service SisCMJ`.
- [ ] `https://localhost:5443/instalacao.html`: senhas dos administradores (agora com as regras na tela, P44g1).
- [ ] Conferir: **sem a faixa AMBIENTE DE TESTE**, versão nova, "O que há de novo".

## 4. Parâmetros e cadastros do dia (Celso e Renata, cerca de 1h)

- [ ] `FIN_LIVRO_AUTO_DESDE` = dia da virada; `FIN_OCORRENCIA_AUTO_ATIVA` = S; `FIN_PEND_A_PARTIR_DE` (decisão do guia da Renata); backup na nuvem (`BACKUP_PASTA_EXTERNA` = `C:\SisCMJ\Backup`, `BACKUP_NUVEM_MANTER` = 31 ou o que a CMJ decidir).
- [ ] Usuários: Renata (Administrador), a funcionária auxiliar e os proprietários, cada um com o seu; conta `admin` de reserva com a senha guardada com a CMJ.
- [ ] **Saldo de cada conta bancária e de cada caixa no dia** = extrato (Bancos › Contas bancárias).
- [ ] Grupos de e-mail: CONTABILIDADE (contador), SISTEMA_AVISO, LIXEIRA_AVISO, VERSAO_AVISO.
- [ ] Permissão do reajuste só para a Renata e a Danielle.
- [ ] Atalhos nos computadores da CMJ e NetBird da Renata apontando para o sistema (não muda o endereço).

## 5. Primeiro dia de uso (D+1)

- [ ] Backup das 23h em `C:\SisCMJ\Backup\<ano_mês>\` e no Google Drive; nenhum e-mail de alerta.
- [ ] A Renata faz os primeiros lançamentos do dia e uma baixa; o Celso acompanha pelo AnyDesk.
- [ ] Primeiro e-mail das ocorrências mensais (quando houver) conferido.
- [ ] Seguir a parte "Na primeira semana depois da virada" do guia da Renata.

## 6. Se der errado (plano de volta)

- **Antes de ligar o definitivo** (seções 2 e 3): qualquer conferência que falhe → **parar**; a CMJ continua no Access (nada mudou lá) e marca outra data.
- **Depois de ligado, no mesmo dia**: restaurar o banco de teste guardado no passo 3 e voltar ao Access; os lançamentos feitos no SisCMJ nesse dia são refeitos no Access pela Renata (por isso a virada no fim da semana).
- **Depois do primeiro dia**: não se volta ao Access; erros são corrigidos no SisCMJ (lixeira, desfazer, estorno) e, se preciso, pela restauração de um ponto do backup (Sistema › Backup, aba Restaurar).

## Pendências deste roteiro

- ~~Gerar `Virada_Ligar_Definitivo.sql` e o passo a passo em .txt~~ **feito em 15/12/2026 (versão 3.4)**: `instalacao/virada/Virada_Ligar_Definitivo.sql` (testado no ensaio em transação desfeita) e `instalacao/virada/Virada_Passo_a_Passo.txt`. No dia, falta só o script de restauração com o nome do `.bak` da virada (modelo: `instalacao/teste_cmj/P44_Restaurar_Ensaio_3_4.sql`, sem a exigência de ambiente TESTE).
- Caso da migração V:13514 (chaves da Loja 3 da Orion): **resolvido no Access pela Renata em 15/12** (linha nº 271407, Sicredi Orion, de 47.838,45 para **R$ 65.931,98**, igual à linha nº 271408). Nada a registrar na tela de casos. Na rodada da virada, conferir que o teste automático da migração não aponta mais esse caso.
- **19/12/2026 (versão 3.5, virada em 21/12/2026)**: `Virada_Ligar_Definitivo.sql` v1.1 (exige 3.5; parte 5 confere a conta do IRRF das aplicações, a baixa automática, o grupo SISTEMA_AVISO e as rotinas automáticas). No passo a passo: `R10_Plano_IRRF.sql` no B3 (depois do plano migrado), atualizar.cmd 3.4 → 3.5 no C2, resumo diário (E4), primeira semana da baixa automática só com prévia (E5) e **critério para voltar ao Access no próprio dia** (decidir até as 14h do primeiro dia: sistema não abre ou não grava, saldo de conta diferente do extrato sem explicação, conferência do C7/C10 errada).
