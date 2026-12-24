# P25 – Conferência diária dos lançamentos (desenho, 24/12/2026)

**Situação: APROVADO pelo Celso (24/12, 16h58) e FEITO no LOCAL (24/12).** O que ficou diferente do desenho está na seção 0 do CLAUDE.md. Pedido original: linha P25 do `Pedidos_Futuros.md`.

## O que faz
De madrugada o sistema procura erros nos lançamentos e guarda cada caso achado. A Renata recebe um e-mail só com os casos novos e resolve na tela. Não corrige nada sozinho e não repete o que já existe: pendências do lançamento (P27), notas que faltam (P37), fechamento contábil (P31) e resumo do sistema (SAUDE_DIARIA).

## Regras (cada uma liga e desliga por parâmetro)
| Regra | Gravidade | Casos na prévia (total / de 21/12/2026 em diante) |
|---|---|---|
| Pagamento ou recebimento com data futura | Erro | 28 / 28 |
| Vencimento em aberto antes da emissão | Atenção | 20 / 19 |
| Vencimento longe demais (mais de 15 anos) | Atenção | 0 |
| Conta em aberto repetida (parceiro, documento, valor, vencimento) | Atenção | 10 / 6 |
| Pagamento repetido (parceiro, documento, conta, dia, valor) | Atenção | 267 / 2 |
| Baixa sem movimento na conta | Erro | 2.070 / 25 |
| Transferência igual à soma dos recebimentos ou pagamentos do dia (caso R35) | Atenção | 1.057 / 6 |
| Soma das parcelas diferente do total; baixado maior que a parcela; situação que não bate com o saldo; transferência sem os dois movimentos; empresa diferente da do centro | Erro | 0 |

Prévia só de leitura no `SISTEMACMJ_LOCAL` (24/12, 16h53; `executor_sql/saida/P25_Previa_So_Leitura.txt`). O LOCAL tem registros de teste e não é o banco da CMJ. Os casos não foram analisados um a um: antes de fechar cada regra, ver quais são normais (ex.: baixa sem movimento vinda da migração).

## Como não reanalisar o antigo
1. Só entra o que é de 21/12/2026 (virada) em diante, ou ainda está em aberto. Data em parâmetro.
2. Todo dia: o que mudou desde a última conferência e o que está em aberto. Aos domingos: tudo dentro da data de corte. Mês fechado fica fora.
3. Caso corrigido vira Resolvido sozinho; caso normal a Renata marca Ignorar, com motivo, e não volta.

## E-mail e tela
- E-mail às 07h10, grupo próprio em parâmetro, só para a Renata, e só quando houver caso novo. O Celso recebe apenas se a rotina falhar (resumo do sistema).
- Tela Financeiro › Conferência diária (FIN-0017): casos, filtros, abrir o lançamento, Ignorar, Conferir agora e Saídas.

## Módulos
- **P25a**: banco (regras, casos guardados, rotina e parâmetros a partir do nº 220) e teste.
- **P25b**: API e tela.
- **P25c**: e-mail, ajuda e testes finais.
