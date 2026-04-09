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