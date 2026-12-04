-- Udział przychodu netto: klienci z ID (guest = 0) vs faktury bez ID klienta (guest = 1)
WITH procent AS (
	SELECT guest, count(*) AS line_item,
    SUM(quantity * price) AS net_revenue
    FROM retail_clean
    WHERE dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0
	GROUP BY guest
    )
SELECT guest, line_item, net_revenue,
ROUND(net_revenue/SUM(net_revenue) over() * 100, 2) AS revenue_share_pct
FROM procent;