# ChatCodex

## Programa `ZSD_CREATE_SALES_FROM_INVOICE`

O report `src/zsd_create_sales_from_invoice.abap` cria ordens de venda em massa com referência a faturas, usando a função `SD_SALESDOCUMENT_CREATE`.

### Entrada

A entrada é uma planilha `.xlsx` carregada da máquina do usuário no selection screen. A primeira aba deve conter uma linha de cabeçalho com, no mínimo, as colunas abaixo:

| Coluna | Descrição |
| --- | --- |
| `REFOBJKEY` | Número da fatura de referência. Também são aceitos os títulos `Numero da fatura` e `Número da fatura`. |
| `PARTN_NUMB` | Parceiro emissor da ordem. Também é aceito o título `Parceiro`. |

As linhas seguintes representam as faturas que serão processadas. Linhas totalmente em branco são ignoradas.

### Mapeamento fixo da criação da ordem

O programa preenche os demais campos diretamente no código:

- `SALES_HEADER_IN-REFOBJTYPE = VBRK`
- `SALES_HEADER_IN-DOC_TYPE = ZNC4`
- `SALES_HEADER_IN-SALES_ORG = CO10`
- `SALES_HEADER_IN-DISTR_CHAN = 99`
- `SALES_HEADER_IN-DIVISION = 20`
- `SALES_HEADER_IN-ORD_REASON = 103`
- `SALES_HEADER_INX-UPDATEFLAG = I`
- `SALES_HEADER_INX-DOC_TYPE = X`
- `SALES_HEADER_INX-SALES_ORG = X`
- `SALES_HEADER_INX-DISTR_CHAN = X`
- `SALES_HEADER_INX-DIVISION = X`
- `SALES_HEADER_INX-ORD_REASON = X`
- `SALES_PARTNERS-PARTN_ROLE = AG`

### Execução segura

Por padrão, o checkbox de simulação (`p_test`) vem marcado. Nessa modalidade, cada chamada é executada e revertida via `BAPI_TRANSACTION_ROLLBACK`, permitindo validar a planilha antes da execução efetiva.

Para gravar as ordens, desmarque a simulação. O programa executa `BAPI_TRANSACTION_COMMIT` por fatura criada e mostra um ALV com status, número da ordem e mensagens retornadas.
