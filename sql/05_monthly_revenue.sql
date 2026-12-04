-- Przychód brutto, zwroty i przychód netto miesiąc po miesiącu
SELECT 
    DATE_FORMAT(invoice_date, '%Y-%m') AS sales_month,
    COUNT(*) AS line_item,
    SUM(CASE
        WHEN cancel = 0 THEN quantity * price
        ELSE 0
    END) AS gross_revenue,
    SUM(CASE
        WHEN cancel = 1 THEN quantity * price
        ELSE 0
    END) AS Returns,
    SUM(quantity * price) AS net_revenue
FROM
    retail_clean
WHERE
    dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0
GROUP BY DATE_FORMAT(invoice_date, '%Y-%m') WITH ROLLUP
ORDER BY sales_month;
