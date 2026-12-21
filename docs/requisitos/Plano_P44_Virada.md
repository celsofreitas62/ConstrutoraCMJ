# Plano P44 – Relatórios da Renata e preparação da virada (13/12/2026)

Origem: respostas da Renata ao roteiro 3.2 (todos os itens OK) e o documento "Duvidas 13-12-2026"
(texto original na leva 25 de `Pedidos_Futuros.md`). **Decisão do Celso (13/12/2026): não gerar versão nem
publicar até ele avisar que é a versão da virada; a Renata estuda o sistema na semana de 14/12.** O pacote 3.3
já publicado fica guardado (não instalar na CMJ sem aviso). O desenvolvimento segue só no LOCAL, com commit.

**Plano APROVADO pelo Celso em 13/12/2026, 13h08.** Pacote da Renata entregue em `Documentos_SisCMJ/Historico/2026-12/14-12-2026/` (respostas, perguntas, inventário dos relatórios do Access, roteiro do que é novo e cópias dos documentos que valem); aguardando as respostas dela.

## Módulos propostos (cada um com commit; nada vai para a CMJ)
| Módulo | O quê | Base |
|---|---|---|
| P44a | **P45 – Custo por plano de contas com receitas e saldo** ("Relatório Custos Empresa" do Access): quadros Receitas / Despesas / Saldo atual (acumulada, no período, total, total sem permuta) e lista grupo › conta › parceiro com % do grupo. Migração passa a trazer também as receitas (Plano1 = 1, créditos pagos) e o saldo inicial de receitas; permuta = Plano1 25 (despesa) e Plano3 410 (receita). Aba nova na tela FIN-0011. Conferir a Orion nov/2026 com a captura da Renata. | consultas `Custos Empresa*`, `Custos Permuta*` |
| P44b | **P46 – Relação das notas fiscais recebidas** (tela nova no Financeiro): empresa/obra, período pela data do movimento; colunas movimento, data, vencimento, nº da NF, parceiro, valor; total; Saídas (PDF para o contador, e-mail). Regra do Access: integrados (não "Não integra"), débitos, parceiro <> 1. Conferir a Orion nov/2026 (R$ 63.134,07). Ver se o nº da NF é o Documento ou campo próprio (no Access recente fica no NumDoc; o campo ReferenteNotaFiscal foi para a observação na migração). | consulta `~sq_rNotas Fiscais Periodo` |
| P44c | **P47 – colunas da tela do livro caixa**: Data, Documento, Complemento, Parceiro, Entrada, Saída (sem Conta). Perguntar se o Saldo continua no fim. | pedido da Renata |
| P44d | **P48 – reajuste com crédito abatido** (Orival e Vanessa): a baixa só de abatimento não deve tirar a parcela do reajuste; reajusta o valor do contrato e o crédito continua abatendo. Confirmar a regra com a Renata antes. | 03f2 (ABATER) |
| P44e | **P41 – valor atualizado da parcela judicial (Maui)**: simulação só de consulta (reajuste + juros até a data), sem mudar a parcela, com PDF pelas Saídas para o advogado. | P41 |
| P44f | Inventário dos relatórios do Access que a Renata usa (lista para ela marcar: essencial na virada / depois / não usa), para não aparecer outro só na virada. | menu do Access (Switchboard) |
| P44g | Roteiro do dia da virada (fase 8), os 139 casos, tela de primeiro acesso (mensagens em cima dos campos). | lembrete do projeto |

## Respostas sugeridas à Renata (a confirmar com o Celso)
- **Venda da Music sem contrato (2.4)**: manter a reserva recebida como está e marcar o lançamento com a pendência
  **"Aguardando contrato"**; as parcelas futuras sem data-base não entram no reajuste. Quando o cliente assinar,
  ajustar os vencimentos na ficha e informar a data-base (ou lançar a venda de novo pelo contrato).
- **P40 (sala 207, renegociação)**: raro → por enquanto manual (cancelar o saldo da parcela anual e lançar as 3
  parcelas novas + juros em parcela separada que não reajusta). Ferramenta "Renegociar parcela" depois da virada.
- **P41 (Maui)**: não alterar a parcela; usar a simulação do P44e.

## Perguntas para a Renata (documento em CashBookCMJ, quando o Celso liberar)
1. Livro caixa: a coluna Saldo continua no fim da tela?
2. Orival e Vanessa: o crédito abatido é um valor fixo (não corrige) e o reajuste é sobre a parcela inteira do contrato? Um exemplo com números ajuda.
3. Relação de notas fiscais: o contador recebe por obra (EmpVinculada) ou por empresa? Vai impresso, PDF ou e-mail?
4. Custo por plano de contas: precisa da lista por parceiro em todos os grupos ou só do total por conta?
