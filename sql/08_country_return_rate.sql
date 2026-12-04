-- Wskaźnik zwrotów (%) per kraj dla rynków ze sprzedażą brutto >= 10 000
With revenue as(
SELECT country, sum(quantity*price) as sale
FROM retail_clean
Where  dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0
        AND cancel = 0
        group by country
        HAVING SUM(quantity * price) >= 10000
        ),
returns_country AS(
SELECT country, ABS(sum(quantity*price)) as returns_amount
FROM retail_clean
Where  dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0
        AND cancel = 1
	group by country
    )
SELECT 
    r.country,
    sale,
    COALESCE(returns_amount, 0) AS returns,
    ROUND(COALESCE(returns_amount, 0) / sale * 100,
            2) AS return_rate_pct
FROM
    revenue AS r
        LEFT JOIN
    returns_country AS c ON r.country = c.country
ORDER BY return_rate_pct DESC;