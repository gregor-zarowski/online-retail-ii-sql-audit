# Dziennik projektu: Online Retail II

Źródło: UCI Machine Learning Repository, Online Retail II (Chen, D., 2012), licencja CC BY 4.0.

## Import

- Excel: arkusz `2009-2010` = 525 461 wierszy, arkusz `2010-2011` = 541 910 wierszy
- Baza: 1 067 371 wierszy (525 461 + 541 910, zgodne)
- Ustawienia importu: separator `,`, ceny z kropką, data `dd/mm/rrrr`, koniec linii `\r\n`
- Kontrola: `United Kingdom` ma `LENGTH = 14` (brak niewidocznych znaków)
- Format daty potwierdzony jako `dd/mm/rrrr` (np. `13/12/2009 09:58`), do konwersji: `STR_TO_DATE(invoice_date, '%d/%m/%Y %H:%i')`

## Znaleziska wstępne

- Opisy produktów ze spacją na początku (np. wiersz 3).

---

## 02_audyt

Wszystkie daty konwertują się poprawnie (brak wartości `NULL` i pustych wierszy w kolumnie `invoice_date`).
Zakres dat: arkusz `2009-2010` obejmuje okres od `01.12.2009` do `09.12.2010`, natomiast arkusz `2010-2011` obejmuje okres od `01.12.2010` do `09.12.2011`.
Weryfikacja nakładania się arkuszy: 1 088 faktur występujących w obu arkuszach posiada identyczną liczbę wierszy, co wynika z nakładających się okien eksportu w okresie `01.12.2010 – 09.12.2010`.

- **Anulowania (faktury zaczynające się na `'C'`):** stanowią 1,94% w arkuszu `2009-2010` i 1,71% w arkuszu `2010-2011`. Łączna liczba wierszy korekt w obu arkuszach wynosi **19 494** (1,83% całego zbioru). Weryfikacja całej populacji (`invoice LIKE 'C%' AND quantity >= 0`) wykazała dokładnie **1 wyjątek** z dodatnią ilością (`C496350`, `stock_code = 'M'`, *Manual*, `quantity = 1`, `price = 373.57`) — jest to ręczna korekta nietowarowa, a nie zwrot produktu. Wszystkie pozostałe korekty (100% korekt towarowych) mają ściśle ujemne wartości `quantity`.
- **Anomalie w numeracji faktur:** wykryto 6 wierszy z prefiksem 'A'. Są to techniczne operacje księgowe (odpisy Adjust bad debt), a nie faktyczne transakcje detaliczne. 5 z nich ma ujemną cenę (badprice = 1), a 1 dodatnią — natomiast wszystkie 6 posiada stock_code = 'B', dzięki czemu w fazie czyszczenia w całości wyklucza je flaga nonprod = 1.
- **Analiza braków (`customer_id`):** baza zapisuje brak klienta jako pusty tekst (`''`). Stanowi to **22,77%** (22,8%) całego wolumenu (**243 007** wierszy), z czego zaledwie 750 wierszy to korekty (`'C'`). Brak ID to prawdopodobnie standardowa sprzedaż realizowana bez rejestracji konta.
- **Anomalie ilości i cen (Data Quality):** wykryto **3 457** wierszy z niedodatnią ilością (`quantity <= 0`) na standardowych dokumentach sprzedaży (poza korektami `'C'`) oraz **6 225** wierszy z ceną zerową lub ujemną (`price <= 0`). Weryfikacja opisów dla cen `<= 0` wykazała, że w większości są to techniczne korekty magazynowe (odpisy strat, zniszczeń i braków – opisy typu *lost*, *damages*, *short*), które nie stanowią rzeczywistych transakcji handlowych.
- **Analiza kodów produktów (Data Quality):** pierwotnie wykryto łącznie **6 093** wiersze posiadające kody (`stock_code`) niezaczynające się od cyfry (0,57% zbioru), obejmujące koszty wysyłki (`POST`, `DOT`, `C2`, `C3`), opłaty finansowe (`BANK CHARGES`, `AMAZONFEE`, `CRUK`), rabaty (`D`), odpisy długów (`B`), wpisy ręczne (`M`, `ADJUST`, `ADJUST2`), próbki i testy (`S`, `TEST001`, `TEST002`) oraz vouchery (`GIFT`, `gift_%`). Po kontroli opisów z reguły tej wyłączono 180 wierszy regularnych towarów z prefiksem literowym (`DCGS...`, `PADS`, `SP1002`), ustalając finalnie **5 913** pozycji nietowarowych (`nonprod`).
- **Duplikaty:** zidentyfikowano 11 297 unikalnych grup wierszy zdublowanych wewnątrz poszczególnych arkuszy źródłowych (6 418 w `2009-2010` oraz 4 879 w `2010-2011`), dających łącznie **12 133** nadmiarowe wiersze. Różnica względem analizy bez podziału na arkusze (34 335 wierszy) potwierdza istnienie **22 202** wierszy wynikających z nakładania się eksportów z 1–9 grudnia 2010. Na etapie czyszczenia oba typy powtórzeń zostały osobno oflagowane (`dupli` oraz `overlap`).
- **Niewidoczne spacje (Białe znaki):** wykryto **213 035** wierszy z ukrytymi spacjami na początku lub końcu opisu (`description`) oraz **1** wiersz z wiodącą spacją w kodzie produktu (`stock_code`). W fazie czyszczenia zastosowano funkcję `TRIM`, aby uniknąć rozbicia danych przy grupowaniu (`GROUP BY`).
- **Struktura danych (Rozjazd z dokumentacją):** poza 6 numerami faktur z prefiksem `'A'` (*Adjust bad debt*), zidentyfikowano **134 986** wierszy z kodami produktów różnymi od 5 cyfr (stosowanie 6- i 7-znakowych kodów np. `85123A`, oraz kodów operacyjnych), co pokazuje, że pierwotna dokumentacja opisuje uproszczony format kodów.

### Podsumowanie audytu
Wyniki sprzedaży najbardziej przekłamują dwie rzeczy: duplikaty (`dupli` w obrębie jednego arkusza i `overlap` między arkuszami), które zawyżają przychód, oraz zapisy z zerową lub ujemną ceną, ujemną ilością i różne opłaty czy rabaty, które nie są normalną sprzedażą towaru ani zwrotami.

---

## 03_cleaning

Utworzono tabelę `retail_clean` (1 067 371 wierszy) z poprawionymi typami danych (`invoice_date` jako `DATETIME`, `price` jako `DECIMAL(10,2)`, `quantity` jako `BIGINT` przez `CAST(... AS SIGNED)`) oraz kolumnami `id` i `source_sheet` do powiązania z arkuszami źródłowymi. Puste pola w `customer_id` zamieniono na `NULL` (`NULLIF`), a z tekstów usunięto zbędne spacje (`TRIM`). Zamiast usuwać błędne wiersze, dodano 7 flag (`TINYINT`):

- **guest**: 243 007 wierszy (22,77%) — brak przypisanego `customer_id` (`IS NULL`)
- **overlap**: 22 202 wiersze (2,08%) — powtórzenia wynikające z nakładania się arkuszy w okresie 1–9.12.2010
- **cancel**: 19 494 wiersze (1,83%) — faktury korygujące / anulowania (prefiks `'C'`)
- **dupli**: 12 133 wiersze (1,14%) — wewnątrzarkuszowe duplikaty transakcji (`ROW_NUMBER() > 1`)
- **badprice**: 6 225 wierszy (0,58%) — cena zerowa lub ujemna (`price <= 0`); zweryfikowano na `retail_raw`, że konwersja do `DECIMAL(10,2)` nie zaokrągliła żadnej ceny do zera (`0` różnic względem `DECIMAL(10,4)`)
- **nonprod**: 5 913 wierszy (0,55%) — pozycje nietowarowe (wysyłka, prowizje, rabaty, odpisy długów, wpisy ręczne, próbki, testy, vouchery; po wyłączeniu z reguły 180 wierszy regularnego asortymentu z prefiksem literowym: `DCGS...`, `PADS`, `SP1002`)
- **badqty**: 3 457 wierszy (0,32%) — zerowa lub ujemna ilość (`quantity <= 0`) na standardowych fakturach

Bilans jakości zbioru:
- Rekordy odrzucone przez filtr bazowy (`dupli = 1 OR overlap = 1 OR badprice = 1 OR badqty = 1 OR nonprod = 1`): **46 116** (4,32% zbioru).
- Rekordy zakwalifikowane do analizy sprzedaży po filtrze bazowym (`dupli = 0 AND overlap = 0 AND badprice = 0 AND badqty = 0 AND nonprod = 0`): **1 021 255** (95,68% zbioru).
- Rekordy posiadające co najmniej jedną z 7 aktywnych flag: **290 792** (27,24% zbioru — flagi częściowo się nakładają, a większość tej grupy stanowi `guest = 1`).

PUNKT KONTROLNY 1 osiągnięty: tabela `retail_clean` z 7 flagami, skrypt `sql/03_cleaning.sql` oraz dokument reguł `docs/Cleaning.md` są gotowe.
Kontrole dodatkowe (na `retail_clean`):
- **Puste opisy (`description = ''`):** 4 382 wiersze — 100% z nich ma `price = 0` (`badprice = 1`), więc dokładnie **0** przechodzi przez filtr bazowy do analizy (nie wymagało konwersji na `NULL`).
- **Korekty `C%` z `quantity >= 0`:** potwierdzono, że jedyny wyjątek z audytu (`C496350`, `stock_code = 'M'`, *Manual*, `quantity = 1`) otrzymał flagę `nonprod = 1` i jest wykluczony z raportów.
- **Wyjątek `SP%`:** zweryfikowano, że jedyny kod pasujący do wzorca to `SP1002` (3 wiersze).
Wartość finansowa głównych flag (osobno dla każdej flagi):
- `overlap = 1`: **376 266,82 GBP** (~1,99% przychodu netto) — uniknięto istotnego podwójnego naliczenia sprzedaży.
- `dupli = 1`: **55 450,05 GBP** (~0,29% przychodu netto) — niewielki udział w przychodzie, więc wykluczenie tych wierszy nie zniekształca wyników (nawet jeśli część z nich to prawdziwe powtórzone pozycje).
- `nonprod = 1`: **-96 374,46 GBP** — ujemne saldo wynikające z przewagi prowizji, rabatów i odpisów nad kosztami transportu.

## 04_reconciliation (cz. 1 — inwentaryzacja i test przed indeksami)

Rozpoczęto Etap 3 (parowanie anulowań i indeksy) na tabeli `retail_clean` w skrypcie `04_reconciliation.sql`.

- **Stan techniczny tabeli przed dodaniem indeksów:** potwierdzono (`SHOW CREATE TABLE`, `SHOW INDEX`), że `retail_clean` nie posiada obecnie klucza głównego (`PRIMARY KEY`) ani żadnych indeksów (efekt utworzenia tabeli przez `CREATE TABLE AS SELECT`).
- **Czyste korekty towarowe (`cancel = 1` po filtrze bazowym):** z 19 494 surowych korekt po odfiltrowaniu duplikatów, zakładek, błędnych cen/ilości i kodów nietowarowych pozostało **17 915** czystych korekt:
  - z przypisanym klientem (`guest = 0`): **17 587** wierszy (zakres `quantity`: od `-80 995` do `-1`),
  - bez przypisanego klienta (`guest = 1`): **328** wierszy (zakres `quantity`: od `-144` do `-1`) — niemożliwe do sparowania z powodu braku `customer_id`,
  - potwierdzono, że 100% czystych korekt ma ujemną ilość (`MAX(quantity) = -1`).
- **Logika parowania korekt ze sprzedażą (`EXISTS`):** utworzono testowe zapytanie `SELECT COUNT(*)` z podzapytaniem `EXISTS (SELECT 1 ...)`, aby uniknąć mnożenia wierszy przy relacji jeden-do-wielu. Warunki dopasowania czystej korekty (`k`) do wcześniejszej czystej sprzedaży (`s`, `cancel = 0`): ten sam `customer_id`, ten sam `stock_code`, wcześniejsza data (`s.invoice_date < k.invoice_date`) oraz ilość sprzedana była co najmniej równa zwracanej (s.quantity >= ABS(k.quantity)). Filtr bazowy zastosowano zarówno dla korekt, jak i dla sprzedaży.
- **Plan wykonania (`EXPLAIN`) i czas BEZ indeksów (punkt odniesienia):**
  - `type = ALL` dla obu aliasów tabeli (`k` i `s`), `key = NULL` (*Full Table Scan*, szacunkowo `1 018 327` wierszy po obu stronach),
  - czas wykonania zapytania: **~2 sekundy**.
- **Wstępny bilans parowania (test `SELECT`):**
  - Korekty sparowane (występujące we wcześniejszej sprzedaży): **15 859** — tj. **90,17%** czystych korekt z ID klienta (`15 859 / 17 587`) oraz **88,52%** wszystkich czystych korekt towarowych (`15 859 / 17 915`).
  - Korekty niesparowane: łącznie **2 056** (**11,48%** wszystkich czystych korekt), w tym **1 728** z ID klienta (**9,83%** grupy `guest = 0`) oraz **328** bez ID klienta (`guest = 1`).
  - Przyczyny braku pary dla 1 728 rekordów z klientem: zakupy sprzed `01.12.2009` (spoza zakresu danych), zwrot zbiorczy z kilku wcześniejszych faktur, ta sama data i godzina zakupu oraz korekty, albo pierwotna sprzedaż odrzucona wcześniej przez flagi jakości.

Status: pomiar „przed indeksami” domknięty. Następny krok: dodanie indeksów (`customer_id`, `stock_code`, `invoice_date`), ponowny test `EXPLAIN` i czasu wykonania oraz dodanie i wypełnienie flagi `has_source_invoice` w `retail_clean`.

### 04_reconciliation (cz. 2 — indeksy, pomiar po indeksacji i flaga `matched`)

- **Dodane indeksy w `retail_clean`:**
  - `PRIMARY KEY (id)` (utworzenie: `4,954 s`),
  - indeks złożony `idx_cust_stock_date (customer_id, stock_code, invoice_date)` (utworzenie: `2,641 s`).
- **Porównanie wydajności (`EXPLAIN` i czas wykonania `EXISTS`):**
  - Przed indeksami: pełny skan tabeli (`type = ALL`, `key = NULL`, `rows = 1 018 327`, hash join), czas: ~`2 s`.
  - Po indeksach (dla sprzedaży `s`): wyszukiwanie po indeksie (`type = ref`, `key = idx_cust_stock_date`, `rows = 2`, `Using index condition; FirstMatch(k)`), czas: **`0,687 s`** — ok. 3x szybciej przy takim samym wyniku (`15 859`).
- **Dodanie flagi `matched`:** utworzono kolumnę `matched TINYINT DEFAULT 0` i uzupełniono ją zapytaniem `UPDATE ... INNER JOIN` (obejście błędu MySQL `1093`).
- **Sprawdzenie (`SELECT SUM(matched) FROM retail_clean`):** wynik **`15 859`**, zgadza się z wcześniejszym testem `EXISTS` (90,17% korekt z ID klienta i 88,52% wszystkich czystych korekt).
- **Jak używać flagi:** zawsze w parze z `cancel = 1` (`cancel = 1 AND matched = 1` oznacza korektę powiązaną ze sprzedażą, a `cancel = 1 AND matched = 0` — korektę bez pary).

**Finalna kontrola (`GROUP BY guest, matched` na czystych korektach):** potwierdzono pełny rozkład 17 915 czystych korekt towarowych w jednym zapytaniu kontrolnym na końcu `04_reconciliation.sql`:
  - `guest = 0, matched = 1`: **15 859** (88,52% wszystkich czystych korekt / 90,17% korekt z ID klienta),
  - `guest = 0, matched = 0`: **1 728** (korekty z ID klienta bez pary),
  - `guest = 1, matched = 0`: **328** (korekty bez ID klienta — niemożliwe do sparowania).

## Etap 4: Zapytania analityczne

**Cel etapu:** Odpowiedź na 4 pytania biznesowe w 4 osobnych plikach `.sql` (z wykorzystaniem m.in. `GROUP BY`, `CASE WHEN`, `JOIN` oraz funkcji okna).

### Pytanie 1: Przychód brutto, zwroty i netto miesiąc po miesiącu (`05_monthly_revenue.sql`)
- **Logika:** Filtr bazowy na 5 flag technicznych (`dupli`, `overlap`, `badprice`, `badqty`, `nonprod = 0`), bez odfiltrowywania `guest` i `cancel`. Grupowanie po `DATE_FORMAT(invoice_date, '%Y-%m')` z `ROLLUP` (wiersz podsumowania dla całego okresu), rozdzielenie brutto/zwrotów przez agregację warunkową (`SUM(CASE WHEN cancel = ...)`), netto jako `SUM(quantity * price)`.
- **Wyniki ogólne (cały okres, 1 021 255 czystych wierszy):**
  - Przychód brutto (`gross_revenue`): **19 643 861.62**
  - Zwroty (`returns`): **-716 462.57** (~3,65% przychodu brutto)
  - Przychód netto (`net_revenue`): **18 927 399.05**
- **Weryfikacja i obserwacje:** Wartości spójne (`gross_revenue + returns = net_revenue`). Wiersz `NULL` z `ROLLUP` pojawia się na górze tabeli z powodu domyślnego sortowania `NULL` w MySQL przy `ORDER BY ... ASC`. Widoczna wyraźna sezonowość (skok w `2010-11` do `1,43 mln` brutto).
- Status: ukończone (`05_monthly_revenue.sql`).

### Pytanie 2: Top 10 klientów i produktów (`06_top_customers_products.sql`)
- **Top 10 klientów:** Filtr bazowy (5 flag technicznych = 0) + `guest = 0` (wykluczenie transakcji bez ID klienta). Sortowanie po `net_revenue DESC`, obok kolumny `gross_revenue` i `returns` dla pełnego obrazu.
  - Liderzy: `18102` (**578 408.64** netto przy 1 044 pozycjach) oraz `14646` (**523 202.74** netto przy 3 848 pozycjach) — niemal 2x więcej niż 3. miejsce (`14156`: **297 775.01**).
- **Top 10 produktów:** Filtr bazowy (5 flag technicznych = 0), **bez** wykluczania `guest` (transakcje anonimowe również generują sprzedaż produktu).
  - **Kluczowa poprawka (grupowanie produktów):** Grupowanie wyłącznie po `stock_code` z `MAX(description)` zamiast `GROUP BY stock_code, description`. Rozbicie po nazwie zaniżało wyniki produktów o zmienianych opisach (np. `85099B` zyskał **+34,5 tys.** netto i awansował z 4. na 3. miejsce; do Top 10 weszły nowe SKU: `22197` i `22386`).
  - Lider produktów: `22423` (*REGENCY CAKESTAND 3 TIER*) — **314 045.02** netto.
- Status: ukończone (`06_top_customers_products.sql`).

### Pytanie 3: Udział przychodu z faktur bez ID klienta (`07_guest_revenue_share.sql`)
- **Logika:** CTE agregujące czyste dane (5 flag technicznych = 0, bez filtrowania `guest` i `cancel`) po kolumnie `guest`, a następnie funkcja okna `SUM(net_revenue) OVER ()` w zapytaniu zewnętrznym do wyliczenia udziału procentowego w całości bez utraty podziału na grupy.
- **Wyniki (1 021 255 czystych pozycji, 18 927 399.05 przychodu netto):**
  - Klienci z ID (`guest = 0`): **794 166** pozycji, **16 358 592.69** netto (**86,43%** przychodu).
  - Transakcje bez ID (`guest = 1`): **227 089** pozycji (~22,24% wolumenu), **2 568 806.36** netto (**13,57%** przychodu).
- **Weryfikacja i obserwacje:** Łączna liczba wierszy i przychód netto zgadzają się z Pytaniem 1. Zakupy bez ID klienta mają niemal 2x niższą średnią wartość wiersza (~11,31 vs ~20,60), ale odpowiadają za sporą część przychodu (13,57%) — usunięcie ich na etapie czyszczenia mocno zaniżyłoby wyniki sprzedaży.
- Status: ukończone (`07_guest_revenue_share.sql`).

### Pytanie 4: Kraje z największym udziałem zwrotów (`08_country_return_rate.sql`)
- **Logika:** Dwa CTE rozdzielające sprzedaż brutto (`cancel = 0`, próg `HAVING >= 10000` dla odfiltrowania małych rynków) oraz zwroty (`cancel = 1`, bez progu `HAVING`), połączone przez `LEFT JOIN` po `country`. Zastosowanie `COALESCE(..., 0)` chroni przed `NULL` dla krajów bez zwrotów (np. Singapore: 0,00%), a `ABS(SUM(...))` daje dodatni wskaźnik procentowy.
- **Wyniki (kraje ze sprzedażą brutto >= 10 000):**
  - Najwyższy wskaźnik zwrotów: **Spain** (**13,25%**; 12 955.19 / 97 766.75), **Japan** (**7,62%**), **United Arab Emirates** (**6,28%**), **Denmark** (**6,03%**), **France** (**5,68%** przy 311,1 tys. sprzedaży).
  - Rynek główny (**United Kingdom**): **3,76%** (632,1 tys. zwrotów przy 16,80 mln sprzedaży).
  - Najniższe zwroty wśród dużych rynków: **Netherlands** (**0,67%** przy 549,8 tys. sprzedaży); **Singapore** (**0,00%** przy 13,2 tys. sprzedaży).
- Status: ukończone (`08_country_return_rate.sql`). Etap 4 (Analiza biznesowa — wszystkie 4 pytania + `GROUP BY`, `CASE WHEN`, `JOIN`, funkcje okna) w pełni zamknięty.

---

## Etap 5 — przygotowanie danych pod Power BI

W skrypcie `09_powerbi_views.sql` powstały trzy widoki (`VIEW`) na bazie `retail_clean`, żeby nie powtarzać warunków wszystkich flag w każdej mierze DAX i nie obciążać Power BI kolumnami obliczeniowymi:

- **`v_fact_sales` (tabela faktów):** pełny zbiór transakcji (czyste i oflagowane), data bez godziny (`DATE(invoice_date)` pod kalendarz), `stock_code`, wartość transakcji (`line_amount = quantity * price`), wszystkie flagi oraz zbiorcza flaga `in_base` (`1` dla wierszy wchodzących do bazy). Zostawienie pełnych danych pozwala porównać w Power BI liczby surowe z liczbami po audycie.
- **`v_dim_product` (wymiar produktów):** unikalne `stock_code` (`GROUP BY stock_code`) z jedną nazwą produktu (`MAX(description) AS product_name`), odfiltrowane przez filtr bazowy (5 flag technicznych = 0). Filtr dodano po weryfikacji wykresu Top 10 w Power BI — bez niego `MAX(description)` zaciągało z błędnych wierszy robocze notatki magazynowe (np. `wonky bottom/broken` zamiast `REGENCY CAKESTAND 3 TIER`).
- **`v_flag_summary` (podsumowanie flag):** zlicza wiersze dla każdej z 7 flag z oznaczeniem, czy wchodzą do analizy (`Included`), czy są z niej wykluczone (`Excluded`). Kwoty w GBP celowo pominięto w SQL, żeby policzyć je po stronie Power BI w DAX.

### Dashboard Power BI (`powerbi/retail_audit_dashboard.pbix`)

- **Model i higiena:** wyłączono `Auto date/time`, dodano tabelę kalendarza `DimDate` (DAX) spiętą relacją `1:*` z `FactSales[invoice_date]` oraz relację `1:*` z `DimProduct[stock_code]`.
- **Miary DAX:** utworzono podstawowe miary finansowe i audytowe (m.in. `Gross Revenue`, `Returns`, `Net Revenue`, `Return Rate %`, `Guest Share %`, `Raw Net Revenue`, `Audit Difference GBP`, `Matched Returns %`, `Flag Impact GBP`) i zweryfikowano zgodność wyników co do grosza ze skryptami SQL (`05`–`08`).
- **Raport (2 strony):**
  - **Sales & Returns Overview:** KPI, miesięczny trend przychodu netto i stopy zwrotów (z adnotacją o niepełnym grudniu 2011), rankingi Top 10 produktów i klientów, stopa zwrotów per kraj (`≥ £10k`) oraz filtry kraju i lat z przyciskiem `Reset`.
  - **Data Quality & Audit:** uzgodnienie surowego przychodu z przychodem netto po audycie, tabela i wykresy wpływu 7 flag jakości danych (`Included` vs `Excluded`) oraz notatki metodologiczne.

Status: projekt (SQL + Power BI) ukończony.