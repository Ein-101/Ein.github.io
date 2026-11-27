
USE olist_analytics;

-- =====================================================
-- 1. 月度订单量
-- =====================================================

SELECT
    DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS 订单月份,
    COUNT(*) AS 订单数量
FROM olist_orders_dataset
WHERE order_purchase_timestamp IS NOT NULL
GROUP BY DATE_FORMAT(order_purchase_timestamp, '%Y-%m')
ORDER BY 订单月份;


-- =====================================================
-- 2. 月度商品交易金额及运费
-- =====================================================

SELECT
    DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS 订单月份,
    COUNT(DISTINCT o.order_id) AS 订单数量,
    ROUND(SUM(oi.price), 2) AS 商品交易金额,
    ROUND(SUM(oi.freight_value), 2) AS 运费总额,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS 商品及运费总额
FROM olist_orders_dataset o
JOIN olist_order_items_dataset oi
    ON o.order_id = oi.order_id
WHERE o.order_purchase_timestamp IS NOT NULL
GROUP BY DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m')
ORDER BY 订单月份;


-- =====================================================
-- 3. 月度支付金额
-- 先按订单汇总支付记录，避免重复计算
-- =====================================================

WITH order_payment AS (
    SELECT
        order_id,
        SUM(payment_value) AS order_payment_amount
    FROM olist_order_payments_dataset
    GROUP BY order_id
)
SELECT
    DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS 订单月份,
    COUNT(DISTINCT o.order_id) AS 有支付记录的订单数,
    ROUND(SUM(op.order_payment_amount), 2) AS 支付总金额,
    ROUND(AVG(op.order_payment_amount), 2) AS 平均订单支付金额
FROM olist_orders_dataset o
JOIN order_payment op
    ON o.order_id = op.order_id
WHERE o.order_purchase_timestamp IS NOT NULL
GROUP BY DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m')
ORDER BY 订单月份;


-- =====================================================
-- 4. 月度订单量环比增长率
-- =====================================================

WITH monthly_orders AS (
    SELECT
        DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS order_month,
        COUNT(*) AS order_count
    FROM olist_orders_dataset
    WHERE order_purchase_timestamp IS NOT NULL
    GROUP BY DATE_FORMAT(order_purchase_timestamp, '%Y-%m')
),
growth AS (
    SELECT
        order_month,
        order_count,
        LAG(order_count) OVER (ORDER BY order_month) AS previous_count
    FROM monthly_orders
)
SELECT
    order_month AS 订单月份,
    order_count AS 当月订单量,
    previous_count AS 上月订单量,
    ROUND(
        (order_count - previous_count) * 100.0
        / NULLIF(previous_count, 0),
        2
    ) AS 环比增长率百分比
FROM growth
ORDER BY order_month;
