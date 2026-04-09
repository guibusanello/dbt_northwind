# Módulo 2 — Sources e Staging

## Conceito

No dbt, **nunca** fazemos `SELECT * FROM public.orders` diretamente nos modelos de negócio.
Em vez disso, criamos duas camadas de abstração:

| Camada | O que faz | Por quê |
|--------|-----------|---------|
| **Sources** | Declaram quais tabelas raw existem no banco | Se o nome de uma tabela mudar, você altera em um lugar só |
| **Staging** | Primeira transformação: renomear colunas, cast de tipos, padronização | Todo model downstream parte daqui — é a "camada de limpeza" |

A ideia é que as **sources** funcionam como um contrato com os dados brutos, e os **staging models** são a primeira (e única) camada que toca nas tabelas raw. Todo o resto do projeto referencia os staging models via `{{ ref() }}`.

---

## Passo 1 — Criar a estrutura de pastas

```bash
cd northwind_analytics
mkdir -p models/staging
mkdir -p models/marts
```

A estrutura ficará assim:

```
northwind_analytics/
├── dbt_project.yml
└── models/
    ├── staging/          ← limpeza e padronização (views)
    │   ├── _sources.yml  ← declaração das tabelas raw
    │   ├── stg_customers.sql
    │   ├── stg_orders.sql
    │   ├── stg_order_details.sql
    │   ├── stg_products.sql
    │   ├── stg_employees.sql
    │   └── stg_suppliers.sql
    └── marts/            ← tabelas finais para consumo (tables)
```

---

## Passo 2 — Declarar os Sources

Crie o arquivo **`models/staging/_sources.yml`**:

```yaml
version: 2

sources:
  - name: northwind
    description: "Banco de dados Northwind — sistema de vendas"
    database: northwind
    schema: public
    tables:
      - name: categories
        description: "Categorias de produtos (Beverages, Condiments, etc.)"
      - name: customers
        description: "Clientes da empresa"
      - name: employees
        description: "Funcionários / vendedores"
      - name: orders
        description: "Pedidos de venda (cabeçalho)"
      - name: order_details
        description: "Itens de cada pedido (linhas do pedido)"
      - name: products
        description: "Catálogo de produtos"
      - name: shippers
        description: "Transportadoras"
      - name: suppliers
        description: "Fornecedores de produtos"
```

### O que esse arquivo faz?

- Define o **nome lógico** `northwind` para o grupo de tabelas
- Aponta para o schema `public` do database `northwind`
- Lista cada tabela com uma descrição
- A partir de agora, nos SQLs, usamos `{{ source('northwind', 'orders') }}` em vez de `public.orders`

### Por que usar `source()` em vez de escrever o nome da tabela direto?

1. **Rastreabilidade**: o dbt monta um grafo de dependências (lineage) — com `source()` ele sabe de onde vêm os dados
2. **Manutenção**: se o schema mudar de `public` para `raw`, você altera em **um arquivo só**
3. **Testes**: você pode adicionar testes de freshness e quality diretamente nos sources
4. **Documentação**: `dbt docs generate` gera docs automáticos com as descrições

---

## Passo 3 — Criar os Staging Models

Cada staging model segue o mesmo padrão:
1. Um CTE chamado `source` que puxa os dados raw via `{{ source() }}`
2. Um `SELECT` final que renomeia, faz cast, e padroniza

### `models/staging/stg_customers.sql`

```sql
with source as (

    select * from {{ source('northwind', 'customers') }}

)

select
    customer_id,
    company_name,
    contact_name,
    contact_title,
    address,
    city,
    region,
    postal_code,
    country,
    phone,
    fax

from source
```

### `models/staging/stg_employees.sql`

```sql
with source as (

    select * from {{ source('northwind', 'employees') }}

)

select
    employee_id,
    first_name,
    last_name,
    first_name || ' ' || last_name  as full_name,
    title,
    title_of_courtesy,
    birth_date,
    hire_date,
    address,
    city,
    region,
    postal_code,
    country,
    home_phone,
    reports_to

from source
```

### `models/staging/stg_products.sql`

```sql
with source as (

    select * from {{ source('northwind', 'products') }}

)

select
    product_id,
    product_name,
    supplier_id,
    category_id,
    quantity_per_unit,
    unit_price,
    units_in_stock,
    units_on_order,
    reorder_level,
    case
        when discontinued = 1 then true
        else false
    end as is_discontinued

from source
```

### `models/staging/stg_suppliers.sql`

```sql
with source as (

    select * from {{ source('northwind', 'suppliers') }}

)

select
    supplier_id,
    company_name,
    contact_name,
    contact_title,
    address,
    city,
    region,
    postal_code,
    country,
    phone,
    fax

from source
```

### `models/staging/stg_orders.sql`

```sql
with source as (

    select * from {{ source('northwind', 'orders') }}

)

select
    order_id,
    customer_id,
    employee_id,
    order_date,
    required_date,
    shipped_date,
    ship_via              as shipper_id,
    freight,
    ship_name,
    ship_address,
    ship_city,
    ship_region,
    ship_postal_code,
    ship_country,

    -- campo calculado: dias entre pedido e envio
    shipped_date - order_date  as days_to_ship

from source
```

### `models/staging/stg_order_details.sql`

```sql
with source as (

    select * from {{ source('northwind', 'order_details') }}

)

select
    order_id,
    product_id,
    unit_price,
    quantity,
    discount,

    -- campo calculado: valor total da linha
    (unit_price * quantity)::numeric(10,2)                    as gross_amount,
    (unit_price * quantity * (1 - discount))::numeric(10,2)   as net_amount

from source
```

---

## Passo 4 — Configurar as materializações

Abra o **`dbt_project.yml`** e ajuste a seção `models`:

```yaml
# dbt_project.yml

name: 'northwind_analytics'
version: '1.0.0'
config-version: 2

profile: 'northwind_analytics'

model-paths: ["models"]
analysis-paths: ["analyses"]
test-paths: ["tests"]
seed-paths: ["seeds"]
macro-paths: ["macros"]
snapshot-paths: ["snapshots"]

clean-targets:
  - "target"
  - "dbt_packages"

models:
  northwind_analytics:
    staging:
      +materialized: view
    marts:
      +materialized: table
```

### O que são materializações?

| Tipo | O que cria | Quando usar |
|------|-----------|-------------|
| `view` | Uma VIEW no banco | Staging models (leves, sempre atualizados) |
| `table` | Uma TABLE no banco | Marts (pré-computados, mais rápidos para consulta) |
| `incremental` | TABLE que só insere linhas novas | Tabelas muito grandes, com dados append-only |
| `ephemeral` | Nada (vira CTE inline) | Models auxiliares que não precisam existir no banco |

---

## Passo 5 — Executar

### Rodar todos os models

```bash
dbt run
```

Saída esperada:

```
18:20:00  Running with dbt=1.11.8
18:20:01  Found 6 models, 0 sources, 0 tests ...
18:20:01
18:20:01  Concurrency: 4 threads (target='dev')
18:20:01
18:20:01  1 of 6 START sql view model analytics.stg_customers .............. [RUN]
18:20:01  2 of 6 START sql view model analytics.stg_employees .............. [RUN]
18:20:01  3 of 6 START sql view model analytics.stg_products ............... [RUN]
18:20:01  4 of 6 START sql view model analytics.stg_suppliers .............. [RUN]
18:20:01  1 of 6 OK created sql view model analytics.stg_customers ......... [CREATE VIEW in 0.08s]
18:20:01  2 of 6 OK created sql view model analytics.stg_employees ......... [CREATE VIEW in 0.08s]
18:20:01  3 of 6 OK created sql view model analytics.stg_products .......... [CREATE VIEW in 0.08s]
18:20:01  4 of 6 OK created sql view model analytics.stg_suppliers ......... [CREATE VIEW in 0.08s]
18:20:01  5 of 6 START sql view model analytics.stg_orders ................. [RUN]
18:20:01  6 of 6 START sql view model analytics.stg_order_details .......... [RUN]
18:20:01  5 of 6 OK created sql view model analytics.stg_orders ............ [CREATE VIEW in 0.05s]
18:20:01  6 of 6 OK created sql view model analytics.stg_order_details ..... [CREATE VIEW in 0.05s]
18:20:01
18:20:01  Finished running 6 view models in 0 hours 0 minutes and 0.50 seconds.
18:20:01
18:20:01  Completed successfully
18:20:01
18:20:01  Done. PASS=6 WARN=0 ERROR=0 SKIP=0 TOTAL=6
```

### Rodar apenas um model específico

```bash
dbt run --select stg_orders
```

### Verificar no Postgres

```bash
docker exec -it northwind_db psql -U dbt_user -d northwind -c "\dv analytics.*"
```

Deve mostrar as 6 views criadas no schema `analytics`.

### Testar uma query

```bash
docker exec -it northwind_db psql -U dbt_user -d northwind \
  -c "SELECT * FROM analytics.stg_orders LIMIT 5;"
```

---

## Resumo dos comandos dbt aprendidos

| Comando | O que faz |
|---------|-----------|
| `dbt debug` | Testa conexão e valida configuração |
| `dbt run` | Executa todos os models |
| `dbt run --select stg_orders` | Executa um model específico |
| `dbt run --select staging.*` | Executa todos os models de uma pasta |

---

## Conceitos-chave deste módulo

- **`{{ source('nome', 'tabela') }}`** → referencia tabelas raw declaradas em `_sources.yml`
- **`{{ ref('nome_do_model') }}`** → referencia outro model dbt (veremos no Módulo 3)
- **CTE pattern** → todo staging model usa `with source as (select * from {{ source(...) }})` como padrão
- **Naming convention** → staging models sempre começam com `stg_` seguido do nome da entidade
- **Uma source, um staging model** → cada tabela raw tem exatamente um staging model correspondente

---

## Próximo passo

Com a camada de staging pronta, vamos para o **Módulo 3: Transformações e Marts** 🚀

Lá vamos criar joins entre os staging models para responder perguntas de negócio:
- Qual a receita total por cliente?
- Quais são os produtos mais vendidos?
- Qual o desempenho de cada vendedor?
