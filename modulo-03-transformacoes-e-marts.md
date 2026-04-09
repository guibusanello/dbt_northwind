# Módulo 3 — Transformações e Marts

## Conceito

Com a camada de staging pronta, agora vamos criar os **marts** — as tabelas finais
que respondem perguntas de negócio. Aqui é onde o dbt brilha: você escreve SQL modular,
referenciando staging models via `{{ ref() }}`, e o dbt monta o grafo de dependências
automaticamente.

| Camada | Prefixo | Materialização | Função |
|--------|---------|---------------|--------|
| Staging | `stg_` | view | Limpeza dos dados raw |
| **Intermediate** | `int_` | view | Joins e lógica intermediária |
| **Marts** | `fct_` / `dim_` | table | Tabelas finais para consumo |

### Nomenclatura dos Marts

- **`fct_`** (fact) → tabelas de fatos/eventos: pedidos, transações, métricas
- **`dim_`** (dimension) → tabelas de dimensões: clientes, produtos, funcionários

Essa convenção vem do dimensional modeling (Star Schema) e ajuda qualquer pessoa
a entender o que cada tabela contém só pelo nome.

### O que é `{{ ref() }}`?

A função `ref()` é o coração do dbt. Quando você escreve `{{ ref('stg_orders') }}`,
o dbt faz duas coisas:

1. **Resolve o nome** → traduz para `analytics.stg_orders` (schema + nome)
2. **Registra a dependência** → sabe que esse model depende de `stg_orders` e
   executa na ordem correta

Isso permite que o dbt monte um **DAG** (Directed Acyclic Graph) — o grafo de
dependências que determina a ordem de execução.

---

## Passo 1 — Criar a estrutura

```bash
mkdir -p models/intermediate
mkdir -p models/marts
```

---

## Passo 2 — Model Intermediário: Pedidos com detalhes

Este model junta `stg_orders` com `stg_order_details` para criar uma visão
consolidada de cada pedido com seus totais.

### `models/intermediate/int_orders_with_details.sql`

```sql
with orders as (

    select * from {{ ref('stg_orders') }}

),

order_details as (

    select * from {{ ref('stg_order_details') }}

),

order_totals as (

    select
        order_id,
        sum(gross_amount)  as gross_total,
        sum(net_amount)    as net_total,
        sum(quantity)      as total_items,
        count(*)           as total_lines

    from order_details
    group by order_id

)

select
    o.order_id,
    o.customer_id,
    o.employee_id,
    o.order_date,
    o.required_date,
    o.shipped_date,
    o.shipper_id,
    o.freight,
    o.ship_country,
    o.days_to_ship,
    ot.gross_total,
    ot.net_total,
    ot.total_items,
    ot.total_lines

from orders o
left join order_totals ot
    on o.order_id = ot.order_id
```

---

## Passo 3 — Marts: Fact e Dimensions

### `models/marts/dim_customers.sql`

Dimensão de clientes enriquecida com métricas agregadas de pedidos.

```sql
with customers as (

    select * from {{ ref('stg_customers') }}

),

orders as (

    select * from {{ ref('int_orders_with_details') }}

),

customer_metrics as (

    select
        customer_id,
        count(*)                    as total_orders,
        sum(net_total)              as lifetime_revenue,
        avg(net_total)::numeric(10,2)  as avg_order_value,
        min(order_date)             as first_order_date,
        max(order_date)             as last_order_date

    from orders
    group by customer_id

)

select
    c.customer_id,
    c.company_name,
    c.contact_name,
    c.contact_title,
    c.city,
    c.region,
    c.country,
    c.phone,

    coalesce(m.total_orders, 0)        as total_orders,
    coalesce(m.lifetime_revenue, 0)    as lifetime_revenue,
    coalesce(m.avg_order_value, 0)     as avg_order_value,
    m.first_order_date,
    m.last_order_date

from customers c
left join customer_metrics m
    on c.customer_id = m.customer_id

order by lifetime_revenue desc
```

### `models/marts/dim_products.sql`

Dimensão de produtos com dados de categoria, fornecedor e métricas de vendas.

```sql
with products as (

    select * from {{ ref('stg_products') }}

),

categories as (

    select
        category_id,
        category_name,
        description as category_description

    from {{ source('northwind', 'categories') }}

),

suppliers as (

    select * from {{ ref('stg_suppliers') }}

),

order_details as (

    select * from {{ ref('stg_order_details') }}

),

product_metrics as (

    select
        product_id,
        sum(quantity)                      as total_units_sold,
        sum(net_amount)                    as total_revenue,
        count(distinct order_id)           as times_ordered,
        avg(unit_price)::numeric(10,2)     as avg_selling_price

    from order_details
    group by product_id

)

select
    p.product_id,
    p.product_name,
    p.unit_price                as current_price,
    p.units_in_stock,
    p.units_on_order,
    p.reorder_level,
    p.is_discontinued,

    c.category_name,
    c.category_description,

    s.company_name              as supplier_name,
    s.country                   as supplier_country,

    coalesce(pm.total_units_sold, 0)  as total_units_sold,
    coalesce(pm.total_revenue, 0)     as total_revenue,
    coalesce(pm.times_ordered, 0)     as times_ordered,
    pm.avg_selling_price

from products p
left join categories c
    on p.category_id = c.category_id
left join suppliers s
    on p.supplier_id = s.supplier_id
left join product_metrics pm
    on p.product_id = pm.product_id

order by total_revenue desc
```

### `models/marts/dim_employees.sql`

Dimensão de vendedores com métricas de desempenho.

```sql
with employees as (

    select * from {{ ref('stg_employees') }}

),

orders as (

    select * from {{ ref('int_orders_with_details') }}

),

employee_metrics as (

    select
        employee_id,
        count(*)                           as total_orders,
        sum(net_total)                     as total_revenue,
        avg(net_total)::numeric(10,2)      as avg_order_value,
        avg(days_to_ship)::numeric(10,1)   as avg_days_to_ship,
        count(distinct customer_id)        as unique_customers

    from orders
    group by employee_id

)

select
    e.employee_id,
    e.full_name,
    e.title,
    e.city,
    e.country,
    e.hire_date,
    e.reports_to,

    coalesce(m.total_orders, 0)     as total_orders,
    coalesce(m.total_revenue, 0)    as total_revenue,
    coalesce(m.avg_order_value, 0)  as avg_order_value,
    m.avg_days_to_ship,
    coalesce(m.unique_customers, 0) as unique_customers

from employees e
left join employee_metrics m
    on e.employee_id = m.employee_id

order by total_revenue desc
```

### `models/marts/fct_orders.sql`

Fact table central — cada linha é um pedido com todas as dimensões resolvidas.

```sql
with orders as (

    select * from {{ ref('int_orders_with_details') }}

),

customers as (

    select
        customer_id,
        company_name,
        country as customer_country

    from {{ ref('stg_customers') }}

),

employees as (

    select
        employee_id,
        full_name as employee_name

    from {{ ref('stg_employees') }}

),

shippers as (

    select
        shipper_id,
        company_name as shipper_name

    from {{ source('northwind', 'shippers') }}

)

select
    o.order_id,
    o.order_date,
    o.required_date,
    o.shipped_date,
    o.days_to_ship,

    -- dimensões desnormalizadas
    o.customer_id,
    c.company_name       as customer_name,
    c.customer_country,

    o.employee_id,
    e.employee_name,

    o.shipper_id,
    s.shipper_name,

    o.ship_country,
    o.freight,

    -- métricas do pedido
    o.gross_total,
    o.net_total,
    o.total_items,
    o.total_lines,

    -- campos derivados
    o.net_total + o.freight  as total_with_freight,
    extract(year from o.order_date)   as order_year,
    extract(month from o.order_date)  as order_month

from orders o
left join customers c
    on o.customer_id = c.customer_id
left join employees e
    on o.employee_id = e.employee_id
left join shippers s
    on o.shipper_id = s.shipper_id
```

---

## Passo 4 — Atualizar o `dbt_project.yml`

Adicione a configuração da camada `intermediate`:

```yaml
models:
  northwind_analytics:
    staging:
      +materialized: view
    intermediate:
      +materialized: view
    marts:
      +materialized: table
```

---

## Passo 5 — Executar

### Rodar tudo

```bash
dbt run
```

Saída esperada:

```
Found 11 models, 8 sources, 465 macros

1 of 11 START sql view model analytics.stg_customers .................. [RUN]
2 of 11 START sql view model analytics.stg_employees .................. [RUN]
...
7 of 11 START sql view model analytics.int_orders_with_details ........ [RUN]
...
8 of 11 START sql table model analytics.dim_customers ................. [RUN]
9 of 11 START sql table model analytics.dim_products .................. [RUN]
10 of 11 START sql table model analytics.dim_employees ................ [RUN]
11 of 11 START sql table model analytics.fct_orders ................... [RUN]
...
Done. PASS=11 WARN=0 ERROR=0 SKIP=0 TOTAL=11
```

Note que o dbt executa automaticamente na ordem certa:
1. Primeiro os staging (não dependem de nada)
2. Depois o intermediate (depende dos staging)
3. Por último os marts (dependem do intermediate e staging)

### Rodar apenas os marts

```bash
dbt run --select marts
```

### Rodar um model e tudo que ele depende

```bash
dbt run --select +fct_orders
```

O `+` antes do nome significa "rode este model **e todos os seus ancestrais**".

### Rodar um model e tudo que depende dele

```bash
dbt run --select stg_orders+
```

O `+` depois do nome significa "rode este model **e todos os seus descendentes**".

---

## Passo 6 — Validar os resultados

### Top 5 clientes por receita

```bash
docker exec -it northwind_db psql -U dbt_user -d northwind -c "
  SELECT company_name, total_orders, lifetime_revenue
  FROM analytics.dim_customers
  ORDER BY lifetime_revenue DESC
  LIMIT 5;
"
```

### Top 5 produtos mais vendidos

```bash
docker exec -it northwind_db psql -U dbt_user -d northwind -c "
  SELECT product_name, category_name, total_units_sold, total_revenue
  FROM analytics.dim_products
  ORDER BY total_revenue DESC
  LIMIT 5;
"
```

### Desempenho dos vendedores

```bash
docker exec -it northwind_db psql -U dbt_user -d northwind -c "
  SELECT full_name, total_orders, total_revenue, unique_customers
  FROM analytics.dim_employees
  ORDER BY total_revenue DESC;
"
```

### Pedidos com todas as dimensões

```bash
docker exec -it northwind_db psql -U dbt_user -d northwind -c "
  SELECT order_id, order_date, customer_name, employee_name,
         net_total, total_items
  FROM analytics.fct_orders
  ORDER BY order_date DESC
  LIMIT 10;
"
```

---

## Passo 7 — Visualizar o Lineage (DAG)

O dbt gera documentação automática com um grafo interativo:

```bash
dbt docs generate
dbt docs serve
```

Isso abre um browser com a documentação. Clique no ícone de **lineage graph**
(canto inferior direito) para ver o DAG completo do projeto — como cada model
se conecta com os outros.

---

## Resumo dos novos comandos dbt

| Comando | O que faz |
|---------|-----------|
| `dbt run --select marts` | Roda todos os models de uma pasta |
| `dbt run --select +fct_orders` | Roda um model + todos os seus ancestrais |
| `dbt run --select stg_orders+` | Roda um model + todos os seus descendentes |
| `dbt docs generate` | Gera documentação do projeto |
| `dbt docs serve` | Serve a documentação em um browser local |

---

## Conceitos-chave deste módulo

- **`{{ ref('model_name') }}`** → referencia outro model dbt, cria dependência no DAG
- **Intermediate models** → camada de joins/lógica que não é consumida diretamente
- **Fact tables (`fct_`)** → eventos/transações com métricas numéricas
- **Dimension tables (`dim_`)** → entidades enriquecidas com atributos descritivos
- **DAG** → o dbt calcula a ordem de execução automaticamente pelas dependências
- **Node selection** → `+model` (ancestrais), `model+` (descendentes), `+model+` (ambos)

---

## Diagrama do DAG até agora

```
sources (public.*)
    │
    ▼
staging (views)
    stg_customers
    stg_employees
    stg_orders
    stg_order_details
    stg_products
    stg_suppliers
    │
    ▼
intermediate (views)
    int_orders_with_details  ← join de stg_orders + stg_order_details
    │
    ▼
marts (tables)
    dim_customers   ← stg_customers + int_orders_with_details
    dim_products    ← stg_products + categories + stg_suppliers + stg_order_details
    dim_employees   ← stg_employees + int_orders_with_details
    fct_orders      ← int_orders_with_details + stg_customers + stg_employees + shippers
```

---

## Próximo passo

Com os marts criados, vamos para o **Módulo 4: Testes e Documentação** 🚀

Lá vamos garantir a qualidade dos dados com testes automáticos e gerar
documentação navegável para todo o projeto.
