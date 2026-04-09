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