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