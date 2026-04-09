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