
USE olist_analytics;

/*
=========================================================
05_product_analysis.sql
Olist 巴西电商商品品类经营分析
数据库：olist_analytics
统计范围：已送达订单（delivered）
GMV口径：商品金额 price，不含运费
=========================================================
*/


/* =====================================================
01. 商品品类整体销售表现
分析：销售件数、订单数、成交商品数、GMV、运费、均价
===================================================== */

WITH category_summary AS (
    SELECT
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        ) AS category_name,

        COUNT(*) AS item_count,

        COUNT(DISTINCT oi.order_id) AS order_count,

        COUNT(DISTINCT oi.product_id) AS product_count,

        SUM(oi.price) AS gmv,

        SUM(oi.freight_value) AS freight_total,

        AVG(oi.price) AS avg_price,

        AVG(oi.freight_value) AS avg_freight

    FROM olist_order_items_dataset oi

    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id

    LEFT JOIN olist_products_dataset p
        ON oi.product_id = p.product_id

    LEFT JOIN product_category_name_translation t
        ON p.product_category_name =
           t.product_category_name

    WHERE o.order_status = 'delivered'

    GROUP BY
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        )
)

SELECT
    category_name AS 商品品类,

    item_count AS 商品销售件数,

    order_count AS 订单数量,

    product_count AS 成交商品种类数,

    ROUND(gmv, 2) AS 商品GMV,

    ROUND(
        gmv * 100.0 / SUM(gmv) OVER (),
        2
    ) AS GMV贡献占比,

    ROUND(freight_total, 2) AS 运费总额,

    ROUND(avg_price, 2) AS 平均商品单价,

    ROUND(avg_freight, 2) AS 平均单件运费,

    ROUND(
        freight_total * 100.0 /
        NULLIF(gmv, 0),
        2
    ) AS 运费相对GMV比例

FROM category_summary

ORDER BY gmv DESC;


/* =====================================================
02. 商品品类GMV帕累托分析
分析：各品类GMV排名、单品类贡献率、累计贡献率
===================================================== */

WITH category_gmv AS (
    SELECT
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        ) AS category_name,

        SUM(oi.price) AS gmv

    FROM olist_order_items_dataset oi

    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id

    LEFT JOIN olist_products_dataset p
        ON oi.product_id = p.product_id

    LEFT JOIN product_category_name_translation t
        ON p.product_category_name =
           t.product_category_name

    WHERE o.order_status = 'delivered'

    GROUP BY
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        )
),

category_rank AS (
    SELECT
        category_name,
        gmv,

        ROW_NUMBER() OVER (
            ORDER BY gmv DESC
        ) AS gmv_rank,

        SUM(gmv) OVER (
            ORDER BY gmv DESC
            ROWS BETWEEN UNBOUNDED PRECEDING
            AND CURRENT ROW
        ) AS cumulative_gmv

    FROM category_gmv
)

SELECT
    gmv_rank AS GMV排名,

    category_name AS 商品品类,

    ROUND(gmv, 2) AS 商品GMV,

    ROUND(
        gmv * 100.0 / SUM(gmv) OVER (),
        2
    ) AS 单品类GMV占比,

    ROUND(
        cumulative_gmv * 100.0 /
        SUM(gmv) OVER (),
        2
    ) AS 累计GMV占比

FROM category_rank

ORDER BY gmv_rank;


/* =====================================================
03. 销售件数排名与GMV排名对比
分析：识别高销量品类、高金额品类
===================================================== */

WITH category_sales AS (
    SELECT
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        ) AS category_name,

        COUNT(*) AS item_count,

        COUNT(DISTINCT oi.order_id) AS order_count,

        SUM(oi.price) AS gmv

    FROM olist_order_items_dataset oi

    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id

    LEFT JOIN olist_products_dataset p
        ON oi.product_id = p.product_id

    LEFT JOIN product_category_name_translation t
        ON p.product_category_name =
           t.product_category_name

    WHERE o.order_status = 'delivered'

    GROUP BY
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        )
),

ranked AS (
    SELECT
        category_name,
        item_count,
        order_count,
        gmv,

        RANK() OVER (
            ORDER BY item_count DESC
        ) AS quantity_rank,

        RANK() OVER (
            ORDER BY gmv DESC
        ) AS gmv_rank

    FROM category_sales
)

SELECT
    category_name AS 商品品类,

    item_count AS 商品销售件数,

    order_count AS 订单数量,

    ROUND(gmv, 2) AS 商品GMV,

    quantity_rank AS 销售件数排名,

    gmv_rank AS GMV排名,

    quantity_rank - gmv_rank AS 排名差异

FROM ranked

ORDER BY gmv_rank;


/* =====================================================
04. 商品价格区间分析
分析：不同价格区间的商品销售件数、GMV贡献
注意：这里按照订单商品明细中的 price 划分
===================================================== */

WITH price_band AS (
    SELECT
        CASE
            WHEN oi.price < 50
                THEN '01. 50 BRL以下'

            WHEN oi.price < 100
                THEN '02. 50-100 BRL'

            WHEN oi.price < 200
                THEN '03. 100-200 BRL'

            WHEN oi.price < 500
                THEN '04. 200-500 BRL'

            WHEN oi.price < 1000
                THEN '05. 500-1000 BRL'

            ELSE '06. 1000 BRL及以上'
        END AS price_range,

        oi.price

    FROM olist_order_items_dataset oi

    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id

    WHERE o.order_status = 'delivered'
),

price_summary AS (
    SELECT
        price_range,

        COUNT(*) AS item_count,

        SUM(price) AS gmv,

        AVG(price) AS avg_price

    FROM price_band

    GROUP BY price_range
)

SELECT
    price_range AS 商品价格区间,

    item_count AS 商品销售件数,

    ROUND(gmv, 2) AS 商品GMV,

    ROUND(
        item_count * 100.0 /
        SUM(item_count) OVER (),
        2
    ) AS 销售件数占比,

    ROUND(
        gmv * 100.0 /
        SUM(gmv) OVER (),
        2
    ) AS GMV贡献占比,

    ROUND(avg_price, 2) AS 平均商品单价

FROM price_summary

ORDER BY price_range;


/* =====================================================
05. 商品品类运费分析
分析：各品类运费总额、平均运费、运费相对GMV比例
===================================================== */

WITH freight_summary AS (
    SELECT
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        ) AS category_name,

        COUNT(*) AS item_count,

        SUM(oi.price) AS gmv,

        SUM(oi.freight_value) AS freight_total,

        AVG(oi.freight_value) AS avg_freight

    FROM olist_order_items_dataset oi

    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id

    LEFT JOIN olist_products_dataset p
        ON oi.product_id = p.product_id

    LEFT JOIN product_category_name_translation t
        ON p.product_category_name =
           t.product_category_name

    WHERE o.order_status = 'delivered'

    GROUP BY
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        )
)

SELECT
    category_name AS 商品品类,

    item_count AS 商品销售件数,

    ROUND(gmv, 2) AS 商品GMV,

    ROUND(freight_total, 2) AS 运费总额,

    ROUND(avg_freight, 2) AS 平均单件运费,

    ROUND(
        freight_total * 100.0 /
        NULLIF(gmv, 0),
        2
    ) AS 运费相对GMV比例

FROM freight_summary

ORDER BY freight_total DESC;


/* =====================================================
06. 商品品类月度销售趋势
分析：GMV前10名品类的月度GMV和销售件数变化
===================================================== */

WITH category_gmv AS (
    SELECT
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        ) AS category_name,

        SUM(oi.price) AS total_gmv

    FROM olist_order_items_dataset oi

    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id

    LEFT JOIN olist_products_dataset p
        ON oi.product_id = p.product_id

    LEFT JOIN product_category_name_translation t
        ON p.product_category_name =
           t.product_category_name

    WHERE o.order_status = 'delivered'

    GROUP BY
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        )
),

top_categories AS (
    SELECT
        category_name

    FROM category_gmv

    ORDER BY total_gmv DESC

    LIMIT 10
),

monthly_category AS (
    SELECT
        DATE_FORMAT(
            o.order_purchase_timestamp,
            '%Y-%m'
        ) AS order_month,

        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        ) AS category_name,

        COUNT(*) AS item_count,

        COUNT(DISTINCT oi.order_id) AS order_count,

        SUM(oi.price) AS gmv

    FROM olist_order_items_dataset oi

    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id

    LEFT JOIN olist_products_dataset p
        ON oi.product_id = p.product_id

    LEFT JOIN product_category_name_translation t
        ON p.product_category_name =
           t.product_category_name

    WHERE o.order_status = 'delivered'

    GROUP BY
        DATE_FORMAT(
            o.order_purchase_timestamp,
            '%Y-%m'
        ),

        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        )
)

SELECT
    m.order_month AS 订单月份,

    m.category_name AS 商品品类,

    m.item_count AS 商品销售件数,

    m.order_count AS 订单数量,

    ROUND(m.gmv, 2) AS 商品GMV

FROM monthly_category m

JOIN top_categories t
    ON m.category_name = t.category_name

ORDER BY
    m.order_month,
    m.gmv DESC;


/* =====================================================
07. 商品品类订单覆盖率与整体数据核对
分析：
- 各品类覆盖多少已送达订单
- 各品类成交商品种类数
- 品类GMV合计是否与整体GMV一致
===================================================== */

WITH category_summary AS (
    SELECT
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        ) AS category_name,

        COUNT(DISTINCT oi.order_id) AS order_count,

        COUNT(DISTINCT oi.product_id) AS product_count,

        SUM(oi.price) AS gmv

    FROM olist_order_items_dataset oi

    JOIN olist_orders_dataset o
        ON oi.order_id = o.order_id

    LEFT JOIN olist_products_dataset p
        ON oi.product_id = p.product_id

    LEFT JOIN product_category_name_translation t
        ON p.product_category_name =
           t.product_category_name

    WHERE o.order_status = 'delivered'

    GROUP BY
        COALESCE(
            t.product_category_name_english,
            p.product_category_name,
            'unknown'
        )
),

delivered_orders AS (
    SELECT
        COUNT(*) AS total_orders

    FROM olist_orders_dataset

    WHERE order_status = 'delivered'
)

SELECT
    c.category_name AS 商品品类,

    c.order_count AS 品类订单数,

    ROUND(
        c.order_count * 100.0 /
        d.total_orders,
        2
    ) AS 已送达订单覆盖率,

    c.product_count AS 成交商品种类数,

    ROUND(c.gmv, 2) AS 商品GMV

FROM category_summary c

CROSS JOIN delivered_orders d

ORDER BY c.gmv DESC;


/* =====================================================
08. 商品GMV整体核对
检查商品品类分析的GMV是否与订单明细整体GMV一致
===================================================== */

SELECT
    COUNT(*) AS 已送达商品明细数,

    COUNT(DISTINCT oi.order_id) AS 已送达订单数,

    COUNT(DISTINCT oi.product_id) AS 成交商品种类数,

    ROUND(SUM(oi.price), 2) AS 商品GMV总额,

    ROUND(SUM(oi.freight_value), 2) AS 运费总额,

    ROUND(
        SUM(oi.price + oi.freight_value),
        2
    ) AS 商品及运费总额

FROM olist_order_items_dataset oi

JOIN olist_orders_dataset o
    ON oi.order_id = o.order_id

WHERE o.order_status = 'delivered';
