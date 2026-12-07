# Respostas da Renata aos 3 questionários (07/12/2026) e o que muda no SisCMJ

Arquivos: `CashBookCMJ/Reajuste_INCC/Perguntas_Reajuste_INCC_CMJ_P33a RESPONDIDO.docx`,
`CashBookCMJ/Livro_Caixa/Perguntas_Livro_Caixa_CMJ_P33b RESPONDIDO.docx`,
`CashBookCMJ/Caixa_Obra/Perguntas_Caixa_Obra_Dinheiro_CMJ_P35 RESPONDIDO.docx`.

## P33a – Reajuste INCC-M
| Pergunta | Resposta | O que muda |
|---|---|---|
| 1 data-base | grupos 16 e 61 = **10/2023**; demais OK; "número-índice com **4 casas** para todos" | data-base dos grupos 16/61; as 4 casas são só do índice que ela calcula à mão (não há tabela com 4 casas): os números da data-base ficam como estão |
| 2 casas do calculado | **4 casas** | `CAD.Indice.CASAS_CALCULO` = 4 |
| 3 número oficial da FGV | mantém o calculado | nada no código; o oficial não substitui (orientação no guia) |
| 4 vencidas | **todas as não pagas**, vencidas e a vencer | `FIN_REAJUSTE_VENCIDAS` = S |
| 5 arredondamento | fator 8 casas, valor 2 casas: confirma | nada |
| 6 grupo 54 (Guilherme, 5 parcelas) | reajustadas a partir de dez/26 | entram no reajuste normal (tirar o aviso) |
| 7 grupo 41 (Maui, Vinicius) | em aberto, **só reajusta quando pedem** (processo judicial) | parcela fora do reajuste automático |
| 8 grupo 16, fator menor | Access já com o reajuste de dez (índice de nov) | nada (com vencidas = S o sistema recalcula) |
| 9 IGP-M | Orion entrega maio/27; IGP-M só para parcelas depois da entrega | fase 5 |
| 10 tipo da parcela | nome arrumado | `FIN_REAJUSTE_TIPO_PARCELA` = ARRUMADO |
| 11 planilha | **um arquivo por obra/empresa** (conta Sicredi de cada uma) | planilha por empresa (a API já filtra por empresa) |
| 12 parcelas sem reajuste | aparecem se não quitadas | conferir a planilha |
| 13 quem reajusta | **Renata e Danielle** | perfil/permissão na virada |

## P33b – Livro caixa contábil
| Pergunta | Resposta | O que muda |
|---|---|---|
| 1 empresas | **S**: Construtora, Holding, Orion, Opera, Music; **N**: Ilha das Galès, La Sante, Villagio, Res. Square, Maui. Contador: **Camilo Contabilidade** (contabil6@ e contabil1@camilocontabilidade.com.br; conferir o 1º endereço) | marcar as empresas do livro; grupo CONTABILIDADE |
| 2 o que vai | **só os integrados** (como o Access) | `FIN_LIVRO_MODO` = INTEGRADOS (já é) |
| 3 só contábil | servem para a relação de NFs (valor integral); o livro mostra as parcelas quando pagas | `FIN_LIVRO_INCLUI_SO_CONTABIL` = N |
| 4 lote / contrapartida | livro é o caixa da empresa: pagamento pelo banco leva **contrapartida** do mesmo valor; cheque sem NF = **suprimento de caixa**; NF de permuta só no livro | regra da contrapartida e do suprimento (ver P35) |
| 5 arquivo | **um arquivo por empresa** (vai impresso com os documentos) | `FIN_LIVRO_PLANILHA_ARQUIVO` = POR_EMPRESA |
| 6 linhas | conferência simples: entradas e saídas do banco e do livro | planilha simples |
| 7 colunas | **Data pagamento, Histórico, Nº documento, Complemento, Parceiro, Valor débito, Valor crédito** | colunas da planilha como o Access (parâmetro) |
| 8 código do contador | não usam | nada |
| 9 saldo de abertura | **igual ao do Access hoje** (confere com o contador todo mês) | conferir saldos do livro × Access por empresa |
| 10 entrega | **pessoalmente**, dias **5 a 7** do mês | entrega MANUAL; aviso até o dia 7 (sugestão) |
| 11 transferências entre contas | **sim** | conferir a regra |
| 12 outros documentos | documentos impressos; extratos, OFX e investimentos por e-mail | fechamento contábil (P31) |

## P35 – Pagamentos sem NF e dinheiro em espécie
- Cheque sem NF: exemplos de out–nov/26 (Orion 447–454 = R$ 27.500, mão de obra); quem paga é a **proprietária**, com recibos; o sistema registra **só o cheque** (resposta a); despesa classificada normalmente no custo da obra; sempre **cheque ou saque com cartão**; o contador não recebe nada.
  → no Access: lançamento **sem integrar** + no livro caixa **suprimento de caixa** por cheque.
- Dinheiro: 1–2 recebimentos por mês; **um caixa só** no escritório (cofre); **Danielle** autoriza a retirada, **Renata** lança e decide se integra; a sobra fica no cofre até a Danielle decidir; **usar o Fechamento de caixa do SisCMJ** para a contagem.
- Migração: os **3.785 créditos soltos** são a **contrapartida das baixas** de pagamentos (banco e cheque), suprimentos com cheque e saques com cartão.

## Aplicado
- **P02f3a (07/12/2026)**: `CAD.Indice.CASAS_CALCULO` = 4 (INCC-M e IGP-M; `Carga_CAD_Indice` v1.1); `FIN_REAJUSTE_VENCIDAS` = S e `FIN_REAJUSTE_TIPO_PARCELA` = ARRUMADO (`Carga_FIN_Parametro` v2.4); grupos 16 e 61 com data-base 10/2023 e todos conferidos (`Carga_MIG_DePara_Reajuste_Grupo` v1.1); grupo 41 fora do reajuste automático. No LOCAL: `MIG_Reajuste_Processar` refeito (16: 79, 61: 12, 54: 26 parcelas no reajuste; 41: 1 fora). Os avisos que sobram (Guilherme, grupo 54; Aline e Pedro, grupo 16) são os casos respondidos nas perguntas 6 e 8 e se acertam no próximo reajuste (vencidas = S).
- **P02f3b (07/12/2026)**: `FIN_LIVRO_INCLUI_SO_CONTABIL` = N, `FIN_LIVRO_PLANILHA_ARQUIVO` = POR_EMPRESA e `FIN_LIVRO_PLANILHA_COLUNAS` (novo; padrão = as do Access: Data pagamento, Histórico = histórico padrão, Número documento, Complemento = texto do lançamento, Parceiro, Valor débito = saída, Valor crédito = entrada; o saldo anterior só aparece se a coluna SALDO estiver na lista) (`Carga_FIN_Parametro` v2.5; corrigida a vírgula que faltava depois do FIN_LIVRO_PLANILHA_ARQUIVO); `FIN_Livro_Caixa_Listar` v1.1 com `HISTORICO_PADRAO`; API com o catálogo de colunas (compila sem aviso). Empresas do livro (só as 5): fica para depois; com um arquivo por empresa, a Renata imprime só as 5.

## Saldos do livro caixa no Access em 31/10/2026 (Renata, 07/12/2026; conferidos com o contador)
| Empresa | Competência | Data do caixa | Saldo final |
|---|---|---|---|
| Construtora Marcilio Judice S/E Ltda | out/26 | 31/10/2026 | 1.259.769,69 |
| Judice e Filhos Administradora de Bens Ltda (Holding) | out/26 | 31/10/2026 | 178.210,07 |
| Orion Inc. SPE Ltda | out/26 | 31/10/2026 | 1.993.227,48 |
| Opera Residence Inc. SPE Ltda | out/26 | 31/10/2026 | 1.709.872,97 |

Novembro o contador ainda não confirmou: será conferido com o SisCMJ rodando. **Music: saldo zero em 31/10/2026** (Celso, 07/12/2026); aparece só no envio do mês que vem, já pelo SisCMJ. Usar na **P02f3d** (conferência do saldo do livro × Access em 31/10/2026; diferença vira saldo de abertura ou correção de regra).

## Decisão do Celso (07/12/2026): empresas do livro caixa no cadastro
As empresas que **vão para a contabilidade (livro caixa contábil) e controlam saldo contábil** passam a ser um campo do **cadastro da empresa** (não parâmetro geral). As 5 já conhecidas vêm marcadas **SIM**: Construtora Marcilio Judice, Holding Judice e Filhos, Orion, Opera e Music; as demais **NÃO** (Ilha das Galès, La Sante, Villagio Allegro, Res. Square, Maui). O livro, o resumo, a planilha e as entregas consideram só as marcadas. Módulo **P02f3e** (depois da P02f3c).
