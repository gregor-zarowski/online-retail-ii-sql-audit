describe retail_clean;

show create table retail_clean;

show index from retail_clean;

-- Liczba czystych korekt (z klientem i bez) i kontrola ujemnych ilości
SELECT 
    guest, COUNT(*), MIN(quantity), MAX(quantity)
FROM
    retail_clean
WHERE
    dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0
        AND cancel = 1
GROUP BY guest;

-- Test parowania korekt z wcześniejszą sprzedażą (EXISTS) + EXPLAIN bez indeksów
explain
Select count(*)
from retail_clean as k
where k.cancel = 1 and k.dupli = 0 and k.overlap = 0 and k.badprice = 0 and k.badqty = 0 and k.nonprod = 0
and k.guest = 0
	and exists (
				Select 1
                from retail_clean as s
                where s.cancel = 0 and s.dupli = 0 and s.overlap = 0 and s.badprice = 0 and s.badqty = 0 and s.nonprod = 0
                and s.guest = 0
                and k.customer_id = s.customer_id
                and k.stock_code = s.stock_code
                and s.invoice_date < k.invoice_date
                and s.quantity >= ABS(k.quantity)
                );
               
Select count(*)
from retail_clean as k
where k.cancel = 1 and k.dupli = 0 and k.overlap = 0 and k.badprice = 0 and k.badqty = 0 and k.nonprod = 0
and k.guest = 0
	and exists (
				Select 1
                from retail_clean as s
                where s.cancel = 0 and s.dupli = 0 and s.overlap = 0 and s.badprice = 0 and s.badqty = 0 and s.nonprod = 0
                and s.guest = 0
                and k.customer_id = s.customer_id
                and k.stock_code = s.stock_code
                and s.invoice_date < k.invoice_date
                and s.quantity >= ABS(k.quantity)
                );
 
-- Tworzenie primary key na kolumnie id pod index
alter table retail_clean
add primary key (id);

-- Tworzenie indeksu
Create Index idx_cust_stock_date
on retail_clean (customer_id, stock_code, invoice_date);

SHOW INDEX FROM retail_clean;

-- Dodanie i wypełnienie flagi matched (1 = korekta sparowana z wcześniejszą sprzedażą)
ALTER TABLE retail_clean
ADD COLUMN matched TINYINT DEFAULT 0;

UPDATE retail_clean as k
inner join retail_clean as s
on s.cancel = 0 and s.dupli = 0 and s.overlap = 0 and s.badprice = 0 and s.badqty = 0 and s.nonprod = 0
                and s.guest = 0
                and k.customer_id = s.customer_id
                and k.stock_code = s.stock_code
                and s.invoice_date < k.invoice_date
                and s.quantity >= ABS(k.quantity)
SET 
    k.matched = 1
WHERE
k.cancel = 1 and k.dupli = 0 and k.overlap = 0 and k.badprice = 0 and k.badqty = 0 and k.nonprod = 0
and k.guest = 0;

SELECT SUM(matched) FROM retail_clean;

-- Kontrola wyniku 
Select guest, matched, count(*)
from retail_clean
WHERE
    dupli = 0 AND overlap = 0
        AND badprice = 0
        AND badqty = 0
        AND nonprod = 0
        AND cancel = 1
group by guest, matched;