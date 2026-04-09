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