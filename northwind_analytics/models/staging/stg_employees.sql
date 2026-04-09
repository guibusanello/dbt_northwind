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