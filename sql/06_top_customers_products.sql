-- Top 10 klientów
SELECT 
    customer_id,
    COUNT(*) AS line_item,
    SUM(CASE
        WHEN cancel = 0 THEN quantity * price
        ELSE 0
    END) AS gross_revenue,
    SUM(CASE
        WHEN cancel = 1 THEN quantity * price
        ELSE 0
    END) AS returns,
    SUM(quantity * price) AS net_revenue
FROM
    retail_clean
WHERE
    dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0
		AND guest = 0
GROUP BY customer_id
ORDER BY net_revenue desc
limit 10;

-- Top 10 produktów
SELECT 
    stock_code, MAX(description) as description,
    COUNT(*) AS line_item,
    SUM(CASE
        WHEN cancel = 0 THEN quantity * price
        ELSE 0
    END) AS gross_revenue,
    SUM(CASE
        WHEN cancel = 1 THEN quantity * price
        ELSE 0
    END) AS returns,
    SUM(quantity * price) AS net_revenue
FROM
    retail_clean
WHERE
    dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0
GROUP BY stock_code
ORDER BY net_revenue desc
limit 10;