# Reguły czyszczenia i klasyfikacji danych (Data Cleaning Rules)

Projekt: Audyt jakości danych i analiza sprzedaży – Online Retail II
Tabela źródłowa: `retail_raw` (1 067 371 wierszy)
Tabela docelowa: `retail_clean` (1 067 371 wierszy)

## 1. Główna zasada (Non-destructive Cleaning)
Z tabeli `retail_clean` nie usunięto fizycznie żadnego rekordu z surowego importu. Zamiast tego w skrypcie `03_cleaning.sql` wdrożono 7 flag jakości danych (`TINYINT`: `0` = brak problemu, `1` = wykryta anomalia), a w kolejnym etapie (`04_reconciliation.sql`) dodano 8. flagę (`matched`) oznaczającą korekty sparowane z wcześniejszą sprzedażą. Dzięki temu zachowujemy pełną ścieżkę audytową (Audit Trail) i możemy dowolnie filtrować dane pod konkretny raport.

## 2. Transformacje techniczne (Data Standardization)
Przed nałożeniem flag w skrypcie `03_cleaning.sql` przygotowano typy i format danych:
- **Rzutowanie typów danych:** kolumnę `invoice_date` przekonwertowano z tekstu na `DATETIME` (`STR_TO_DATE`), `price` na `DECIMAL(10,2)` (porównano z `DECIMAL(10,4)` – brak utraty precyzji i zaokrągleń do zera), a `quantity` na typ całkowity `BIGINT` (`CAST(... AS SIGNED)`).
- **Czyszczenie białych znaków:** zastosowano funkcję `TRIM` na polach tekstowych (usuwając zbędne spacje na początku i końcu tekstu w 213 035 opisach produktów oraz 1 kodzie towaru).
- **Ujednolicenie braków danych:** puste ciągi znaków (`''`) w kolumnie `customer_id` zamieniono na wartość `NULL` przy użyciu `NULLIF`.

## 3. Bilans jakości zbioru (Podsumowanie ilościowe)
- **Całkowita liczba rekordów w tabeli:** 1 067 371 (100,00%)
- **Rekordy zakwalifikowane do analizy sprzedaży (po filtrze bazowym):** 1 021 255 (95,68%)
- **Rekordy odrzucone przez filtr bazowy (błędy techniczne, duplikaty i pozycje nietowarowe):** 46 116 (4,32%)
- **Rekordy z co najmniej jedną z 7 aktywnych flag:** 290 792 (27,24%) — *uwaga: większość tej grupy stanowią zakupy niezarejestrowanych klientów (`guest = 1`), a poszczególne flagi mogą występować jednocześnie w tym samym wierszu.*

## 4. Definicje flag i założenia biznesowe

- **guest** (243 007 wierszy | 22,77% zbioru)
  - *Definicja techniczna:* Transakcje bez przypisanego numeru konta klienta (`customer_id IS NULL`).
  - *Założenie i decyzja biznesowa:* Prawdopodobnie są to zrealizowane zamówienia detaliczne składane bez rejestracji konta (zakupy jako gość).
    - *Całkowity obrót i przychód ze sprzedaży towarowej:* **Włączone.** Ich wykluczenie zaniżyłoby przychody firmy o ponad jedną piątą.
    - *Ranking Top 10 klientów i retencja:* **Wiersze z flagą `guest = 1` są wyłączone; w filtrze wymagamy `guest = 0`**, aby uniknąć grupowania anonimowych zakupów pod wspólnym kluczem `NULL`.

- **overlap** (22 202 wiersze | 2,08% zbioru | 376 266,82 GBP)
  - *Definicja techniczna:* Powtórzenia identycznych rekordów między arkuszami `2009-2010` a `2010-2011` wynikające z nakładania się okien eksportu (1–9.12.2010), bez duplikatów wewnątrz tego samego arkusza (`dupli = 0`).
  - *Decyzja biznesowa:* **Wiersze z flagą `overlap = 1` są wyłączone; w filtrze analitycznym wymagamy `overlap = 0`.** Zachowujemy wyłącznie pierwszy zapis z arkusza `2009-2010`, aby zapobiec podwójnemu naliczaniu sprzedaży z przełomu grudnia 2010.

- **cancel** (19 494 wiersze | 1,83% zbioru)
  - *Definicja techniczna:* Faktury korygujące / anulowania o numerach zaczynających się od litery `'C'` (posiadające ujemną wartość `quantity`).
  - *Decyzja biznesowa:* **Uwzględniane w przychodzie netto oraz analizowane osobno.** Włączamy je do wyliczenia realnego przychodu netto (`Przychód brutto - Zwroty`) oraz wykorzystujemy do obliczenia stopy zwrotów (Return Rate).

- **dupli** (12 133 wiersze | 1,14% zbioru | 55 450,05 GBP)
  - *Definicja techniczna:* Identyczne kopie rekordów wewnątrz tego samego arkusza źródłowego (`source_sheet`), wyznaczone przez `ROW_NUMBER() > 1`.
  - *Założenie i decyzja biznesowa:* **Wiersze z flagą `dupli = 1` są wyłączone; w filtrze analitycznym wymagamy `dupli = 0`.** Choć identyczna pozycja na fakturze może sporadycznie zdarzyć się przy wpisywaniu zamówienia, przy skali 1,14% zbioru przyjmujemy, że to duplikaty systemowe, które zawyżają sprzedaż.

- **badprice** (6 225 wierszy | 0,58% zbioru)
  - *Definicja techniczna:* Pozycje z ceną jednostkową zerową lub ujemną (`price <= 0`).
  - *Decyzja biznesowa:* **Wiersze z flagą `badprice = 1` są wyłączone; w filtrze analitycznym wymagamy `badprice = 0`.** Audyt opisów pokazał, że w większości są to techniczne korekty i odpisy strat (*lost*, *damages*, *short*), odpisy złych długów (faktury z prefiksem `'A'`) lub wydania o zerowej wartości handlowej, które zaniżałyby średnią cenę sprzedaży.

- **nonprod** (5 913 wierszy | 0,55% zbioru | -96 374,46 GBP netto — przewaga opłat, rabatów i odpisów nad refakturą wysyłki)
  - *Definicja techniczna:* Pozycje nietowarowe zidentyfikowane na bazie kodów niezaczynających się od cyfry (pierwotnie 6 093 wiersze), po wyłączeniu zwykłych produktów z prefiksem literowym: serii `DCGS...`, `PADS` oraz `SP1002` (łącznie 180 wierszy). Wykluczone kody operacyjne obejmują: koszty wysyłki i przewozu (`POST`, `DOT`, `C2`, `C3`), opłaty i prowizje (`BANK CHARGES`, `AMAZONFEE`, `CRUK`), rabaty (`D`), odpisy złych długów (`B` – powiązane z 6 fakturami o prefiksie `'A'`), korekty ręczne (`M`, `ADJUST`, `ADJUST2`), próbki towarowe (`S`), pozycje testowe (`TEST001`, `TEST002`) oraz karty podarunkowe (`GIFT`, `gift_%`).
  - *Decyzja biznesowa:* **Wiersze z flagą `nonprod = 1` są wyłączone przy badaniu sprzedaży towarowej (`nonprod = 0`).** W analizie finansowej rozróżniamy dwie miary: **Przychód ze sprzedaży towarowej netto** (z wyłączeniem `nonprod = 1`, ponieważ zbiór nie zawiera pełnych kosztów operacyjnych umożliwiających wyliczenie dochodu) oraz **Całkowite obroty** (z uwzględnieniem refaktury usług transportowych `POST`/`DOT`).

- **badqty** (3 457 wierszy | 0,32% zbioru)
  - *Definicja techniczna:* Pozycje z zerową lub ujemną ilością (`quantity <= 0`) na standardowych dokumentach (poza fakturami korygującymi `'C'`).
  - *Założenie i decyzja biznesowa:* **Wiersze z flagą `badqty = 1` są wyłączone; w filtrze analitycznym wymagamy `badqty = 0`.** Przypuszczalnie stanowią techniczne korekty stanów lub błędy wprowadzania danych bez dokumentu zwrotu.

- **matched** (15 859 wierszy | 88,52% czystych korekt towarowych; dodana w etapie `04_reconciliation.sql`)
  - *Definicja techniczna:* Flaga (`TINYINT`, domyślnie `0`) oznaczająca korekty towarowe (`cancel = 1` po filtrze bazowym), dla których znaleziono wcześniejszą sprzedaż tego samego produktu u tego samego klienta (`s.invoice_date < k.invoice_date` oraz `s.quantity >= ABS(k.quantity)`). Spośród 17 915 czystych korekt udało się powiązać ze sprzedażą 15 859 wierszy (88,52% wszystkich korekt oraz 90,17% korekt z przypisanym `customer_id`).
  - *Założenie i decyzja biznesowa:* **Czytać zawsze w parze z `cancel = 1`** (`cancel = 1 AND matched = 1` = korekta sparowana; `cancel = 1 AND matched = 0` = korekta bez pary, np. zakup sprzed okna danych `01.12.2009`, zwrot zbiorczy z kilku faktur lub zakup jako `guest`). Służy do analizy jakości i kompletności zwrotów, nie wyklucza rekordów z przychodu netto.

## 5. Standardowy filtr bazowy do analiz
Dla wszystkich zapytań badających czystą sprzedaż towarową netto przyjmujemy stały filtr:
`WHERE dupli = 0 AND overlap = 0 AND badprice = 0 AND badqty = 0 AND nonprod = 0`