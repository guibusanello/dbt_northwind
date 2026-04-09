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