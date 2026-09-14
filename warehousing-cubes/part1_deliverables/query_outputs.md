# Query outputs (Task 3)

Captured from the executed `Part1.ipynb`. Long result sets appear as pandas rendered
them, so some tables are elided in the middle with `...`.

## Q1. Total revenue per year, drilled down to quarter and month.

```
    year  quarter  month month_name     revenue  g_year  g_quarter  g_month
0   2016        3      9  September      354.75       0          0        0
1   2016        3   <NA>       None      354.75       0          0        1
2   2016        4     10    October    56808.84       0          0        0
3   2016        4     12   December       19.62       0          0        0
4   2016        4   <NA>       None    56828.46       0          0        1
5   2016     <NA>   <NA>       None    57183.21       0          1        1
6   2017        1      1    January   137188.49       0          0        0
7   2017        1      2   February   286280.62       0          0        0
8   2017        1      3      March   432048.59       0          0        0
9   2017        1   <NA>       None   855517.70       0          0        1
10  2017        2      4      April   412422.24       0          0        0
11  2017        2      5        May   586190.95       0          0        0
12  2017        2      6       June   502963.04       0          0        0
13  2017        2   <NA>       None  1501576.23       0          0        1
14  2017        3      7       July   584971.62       0          0        0
15  2017        3      8     August   668204.60       0          0        0
16  2017        3      9  September   720398.91       0          0        0
17  2017        3   <NA>       None  1973575.13       0          0        1
18  2017        4     10    October   769312.37       0          0        0
19  2017        4     11   November  1179143.77       0          0        0
20  2017        4     12   December   863547.23       0          0        0
21  2017        4   <NA>       None  2812003.37       0          0        1
22  2017     <NA>   <NA>       None  7142672.43       0          1        1
23  2018        1      1    January  1107301.89       0          0        0
24  2018        1      2   February   986908.96       0          0        0
25  2018        1      3      March  1155126.82       0          0        0
26  2018        1   <NA>       None  3249337.67       0          0        1
27  2018        2      4      April  1159698.04       0          0        0
28  2018        2      5        May  1149781.82       0          0        0
29  2018        2      6       June  1022677.11       0          0        0
30  2018        2   <NA>       None  3332156.97       0          0        1
31  2018        3      7       July  1058728.03       0          0        0
32  2018        3      8     August  1003308.47       0          0        0
33  2018        3      9  September      166.46       0          0        0
34  2018        3   <NA>       None  2062202.96       0          0        1
35  2018     <NA>   <NA>       None  8643697.60       0          1        1
```

## Q2. Month with the highest revenue in each year.

```
   year  month month_name     revenue
0  2016     10    October    56808.84
1  2017     11   November  1179143.77
2  2018      4      April  1159698.04
```

## Q3. Product categories that generate the most revenue.

```
                 category     revenue  items_sold
0           health_beauty  1441248.07        9670
1           watches_gifts  1305541.61        5991
2          bed_bath_table  1241681.72       11115
3          sports_leisure  1156656.48        8641
4   computers_accessories  1059272.40        7827
5         furniture_decor   902511.79        8334
6              housewares   778397.77        6964
7              cool_stuff   719329.95        3796
8                    auto   685384.32        4235
9            garden_tools   584219.21        4347
10                   toys   561372.55        4117
11                   baby   480118.00        3065
12              perfumery   453338.71        3419
13              telephony   394883.32        4545
14       office_furniture   342532.65        1691
```

## Q4. Drill down category -> product.

```
                category     revenue
0          health_beauty  1441248.07
1          watches_gifts  1305541.61
2         bed_bath_table  1241681.72
3         sports_leisure  1156656.48
4  computers_accessories  1059272.40
5        furniture_decor   902511.79
6             housewares   778397.77
7             cool_stuff   719329.95
8                   auto   685384.32
9           garden_tools   584219.21
            category                        product_id   revenue
0     bed_bath_table  99a4788cb24856965c36a24e339b6058  51071.60
1     bed_bath_table  f1c7f353075ce59d8a6f3cf58f419c9c  33316.76
2     bed_bath_table  84f456958365164420cfc80fbe4c7fab  12160.45
3     bed_bath_table  2a2d22ae30e026f1893083c8405ca522  11725.86
4     bed_bath_table  25f86162fee18735fffdb762dcb10d7c  10963.80
...              ...                               ...       ...
6797   watches_gifts  20126b44913d3e4d5102e915f2558a7d     33.71
6798   watches_gifts  22dcd61aae0f6d1acc992914bc67a0e5     31.75
6799   watches_gifts  e27a738cbbcf6c8878c713af56835a19     31.33
6800   watches_gifts  ebadaf46edd2849cbc47c97f99543604     27.22
6801   watches_gifts  f194a56fe15513535bd5b51e2f7086c3     26.78

[6802 rows x 3 columns]
```

## Q5. Roll up geography from city -> state -> region to find best-selling regions.

```
     region_name        state_name       city_name      revenue  g_region  g_state  g_city
0      Southeast         Sao Paulo       sao paulo   2170227.12         0        0       0
1      Southeast    Rio de Janeiro  rio de janeiro   1153230.21         0        0       0
2      Southeast      Minas Gerais  belo horizonte    416733.39         0        0       0
3        Midwest  Distrito Federal        brasilia    341441.29         0        0       0
4          South            Parana        curitiba    244739.87         0        0       0
...          ...               ...             ...          ...       ...      ...     ...
4302       South              None            None   2296975.80         0        1       1
4303   Northeast              None            None   1880799.54         0        1       1
4304     Midwest              None            None   1023062.00         0        1       1
4305       North              None            None    410392.40         0        1       1
4306        None              None            None  15843553.24         1        1       1

[4307 rows x 7 columns]
```

## Q5b. Explicit region-level subtotal (cleaner than reading the ROLLUP tail).

```
  region_name      revenue  pct_of_total
0   Southeast  10232323.50         64.58
1       South   2296975.80         14.50
2   Northeast   1880799.54         11.87
3     Midwest   1023062.00          6.46
4       North    410392.40          2.59
```

## Q5c. Top-selling city within each region (backing query for the report's "Top City" claim)

```
  region_name  city_name     revenue
0   Southeast  sao paulo  2170227.12
1     Midwest   brasilia   341441.29
2       South   curitiba   244739.87
3   Northeast   salvador   216772.40
4       North      belem    95622.12
```

## Q6. Top 5 customers by total purchase amount.

```
                 customer_unique_id  total_purchase  n_orders
0  0a0a92112bd4c708ca5fde585afaa872        13664.08         1
1  da122df9eeddfedc1dc1f5349a1a690c         7571.63         2
2  763c8b1c9c68a0229c42c9fc6f662b93         7274.88         1
3  dc4802a71eae9be1dd28f5d788ceb526         6929.31         1
4  459bef486812aa25204be022145caa62         6922.21         1
```

## Q7. Sellers generating the highest revenue in their state.

```
           state_name                         seller_id    revenue
0           Sao Paulo  4869f7a5dfa277a7dca6462dcf3b52b2  249640.70
1               Bahia  53243585a1d6dc2643021fd1853d8905  235856.68
2      Rio de Janeiro  46dc3b2cc0980fb8ec44634e21d2718e  139909.69
3        Minas Gerais  a1043bafd471dff536d0c462352beb48  133745.25
4              Parana  ccc4bbb5f32a6ab2b7066a4130f114e3   79261.60
5          Pernambuco  de722cd6dad950a92b7d4f82673f8833   65112.75
6      Santa Catarina  04308b1ee57b6625f47df1d56f00eedf   63184.99
7            Maranhao  06a2c3af7b3aee5d69171b0e14f0ee87   48550.24
8   Rio Grande do Sul  87142160b41353c4e5fca2360caf6f92   38314.31
9      Espirito Santo  001cca7ae9ae17fb1caed9dfb1094831   33934.17
10   Distrito Federal  44073f8b7e41514de3b7815dd0237f4f   21901.93
11            Paraiba  a6bd7d1ccdac48c6b33b28596b7eb122   15046.63
12              Goias  9d5a9018aee56acb367ba9c3f05d1d6a   11982.21
13        Mato Grosso  2dee2ce60de9709b1a24083217181a1f    9844.56
14              Ceara  bbf9ad41dca6603e614efcdad7aab8c4    8622.26
```

## Q8. CUBE operation: total revenue aggregated by (Region, Category, Year).

```
Full cube: 1,320 rows across all 8 grouping-set combinations.

=== Grand total ===

  region_name category  year      revenue  g_region  g_category  g_year
0        None     None  <NA>  15843553.24         1           1       1
=== By Region only ===

   region_name category  year      revenue  g_region  g_category  g_year
3    Southeast     None  <NA>  10232323.50         0           1       1
1        South     None  <NA>   2296975.80         0           1       1
4    Northeast     None  <NA>   1880799.54         0           1       1
2      Midwest     None  <NA>   1023062.00         0           1       1
20       North     None  <NA>    410392.40         0           1       1
=== By Category only (top 10) ===

     region_name               category  year     revenue  g_region  g_category  g_year
972         None          health_beauty  <NA>  1441248.07         1           0       1
1162        None          watches_gifts  <NA>  1305541.61         1           0       1
1199        None         bed_bath_table  <NA>  1241681.72         1           0       1
1131        None         sports_leisure  <NA>  1156656.48         1           0       1
1097        None  computers_accessories  <NA>  1059272.40         1           0       1
971         None        furniture_decor  <NA>   902511.79         1           0       1
1077        None             housewares  <NA>   778397.77         1           0       1
1160        None             cool_stuff  <NA>   719329.95         1           0       1
1195        None                   auto  <NA>   685384.32         1           0       1
1161        None           garden_tools  <NA>   584219.21         1           0       1
=== By Year only ===

     region_name category  year     revenue  g_region  g_category  g_year
1317        None     None  2018  8643697.60         1           1       0
1318        None     None  2017  7142672.43         1           1       0
1319        None     None  2016    57183.21         1           1       0
=== Top 5 detailed cells OUTSIDE Southeast ===

     region_name        category  year    revenue  g_region  g_category  g_year
610    Northeast   health_beauty  2018  133825.41         0           0       0
1038   Northeast   watches_gifts  2018  118713.79         0           0       0
708    Northeast   health_beauty  2017  102586.52         0           0       0
760        South  sports_leisure  2018   95877.31         0           0       0
922        South   health_beauty  2018   95493.26         0           0       0
=== Top 15 fully-detailed (Region x Category x Year) cells ===

    region_name               category  year    revenue  g_region  g_category  g_year
979   Southeast          health_beauty  2018  562843.75         0           0       0
547   Southeast         bed_bath_table  2018  494305.41         0           0       0
601   Southeast          watches_gifts  2018  485125.95         0           0       0
983   Southeast         bed_bath_table  2017  426466.21         0           0       0
699   Southeast  computers_accessories  2018  403449.95         0           0       0
758   Southeast         sports_leisure  2018  402516.44         0           0       0
703   Southeast          watches_gifts  2017  341471.73         0           0       0
158   Southeast             housewares  2018  340842.73         0           0       0
453   Southeast         sports_leisure  2017  339435.79         0           0       0
551   Southeast          health_beauty  2017  320092.55         0           0       0
403   Southeast        furniture_decor  2018  301693.20         0           0       0
599   Southeast  computers_accessories  2017  281493.37         0           0       0
495   Southeast        furniture_decor  2017  276389.80         0           0       0
545   Southeast             cool_stuff  2017  264162.68         0           0       0
873   Southeast                   auto  2018  241426.86         0           0       0
```

## Q9. Compare the average review score for orders delivered early, on time, and late.

```
  delivery_status  n_orders  avg_review_score  pct_of_orders
0           Early     88649             4.296          89.85
1         On time      1292             4.045           1.31
2            Late      6535             2.272           6.62
3   Not delivered      2190             1.765           2.22
```

## Q10. Which lead origin (marketing channel) recruited the sellers

```
      lead_origin  n_sellers    revenue
0         Unknown         85  240160.89
1  Organic Search        113  235956.58
2     Paid Search        101  182000.06
3          Social         31   51363.47
4  Direct Traffic         31   27549.80
5        Referral          9   19687.84
6           Email          6    9122.41
7           Other          2    8766.63
8         Display          2    1207.95
```

## Q10 coverage disclosure: how much of the platform does this table actually represent?

```
Sellers with a marketing-funnel record : 380 / 3,095 (12.3%)
Sellers with NO funnel record (true organic, excluded from Q10): 2,715
Revenue covered by Q10                 : R$ 775,815.63 / R$ 15,843,553.24 (4.9% of platform revenue)
```
