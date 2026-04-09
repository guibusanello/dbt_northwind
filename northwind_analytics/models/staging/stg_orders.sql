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