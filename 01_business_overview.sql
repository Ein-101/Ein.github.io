
-- ============================================================
-- Olist 巴西电商经营分析项目
-- 模块一：经营大盘分析
-- 数据库：olist_analytics
-- MySQL：8.0
-- ============================================================

USE olist_analytics;


-- ============================================================
-- 1. 订单总量及订单状态分布
-- ============================================================

SELECT
    order_status AS 订单状态,
    COUNT(*) AS 订单数量,
    ROUND(
        COUNT(*) * 100.0 / (SELECT COUNT(*) FROM olist_orders_dataset),
        2
    ) AS 订单占比百分比
FROM olist_orders_dataset
GROUP BY order_status
ORDER BY 订单数量 DESC;


-- ============================================================
-- 2. 订单核心指标
-- ============================================================

SELECT
    COUNT(*) AS 订单总数,
    COUNT(DISTINCT customer_id) AS 下单客户数,
    SUM(order_status = 'delivered') AS 已送达订单数,
    SUM(order_status = 'canceled') AS 已取消订单数,
    ROUND(
        SUM(order_status = 'delivered') * 100.0 / COUNT(*),
        2
    ) AS 已送达订单占比百分比
FROM olist_orders_dataset;


-- ============================================================
-- 3. 商品交易金额及运费统计
-- 注意：商品金额和运费分别统计，不代表平台利润
-- ============================================================

SELECT
    ROUND(SUM(price), 2) AS 商品交易金额,
    ROUND(SUM(freight_value), 2) AS 运费总额,
    ROUND(SUM(price + freight_value), 2) AS 商品及运费总额,
    COUNT(*) AS 商品订单明细数
FROM olist_order_items_dataset;


-- ============================================================
-- 4. 支付金额统计
-- ============================================================

SELECT
    ROUND(SUM(payment_value), 2) AS 订单支付总金额,
    COUNT(*) AS 支付记录数,
    COUNT(DISTINCT order_id) AS 有支付记录的订单数,
    ROUND(AVG(payment_value), 2) AS 平均单条支付金额
FROM olist_order_payments_dataset;


-- ============================================================
-- 5. 按订单汇总支付金额
-- 先汇总支付表，避免多条支付记录重复计算
-- ============================================================

SELECT
    order_id,
    ROUND(SUM(payment_value), 2) AS 订单支付金额,
    COUNT(*) AS 支付次数
FROM olist_order_payments_dataset
GROUP BY order_id
ORDER BY 订单支付金额 DESC
LIMIT 20;


-- ============================================================
-- 6. 平均客单价
-- 口径：有支付记录的订单，支付总金额 / 有支付记录的订单数
-- ============================================================

WITH order_payment AS (
    SELECT
        order_id,
        SUM(payment_value) AS order_payment_amount
    FROM olist_order_payments_dataset
    GROUP BY order_id
)
SELECT
    COUNT(*) AS 有支付记录的订单数,
    ROUND(SUM(order_payment_amount), 2) AS 支付总金额,
    ROUND(AVG(order_payment_amount), 2) AS 平均订单支付金额
FROM order_payment;


-- ============================================================
-- 7. 月度订单量趋势
-- ============================================================

SELECT
    DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS 订单月份,
    COUNT(*) AS 订单数量
FROM olist_orders_dataset
WHERE order_purchase_timestamp IS NOT NULL
GROUP BY DATE_FORMAT(order_purchase_timestamp, '%Y-%m')
ORDER BY 订单月份;


-- ============================================================
-- 8. 月度商品交易金额趋势
-- ============================================================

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


-- ============================================================
-- 9. 月度支付金额趋势
-- 先在订单层面汇总支付，防止支付记录重复
-- ============================================================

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
    ROUND(SUM(op.order_payment_amount), 2) AS 月度支付金额
FROM olist_orders_dataset o
JOIN order_payment op
    ON o.order_id = op.order_id
WHERE o.order_purchase_timestamp IS NOT NULL
GROUP BY DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m')
ORDER BY 订单月份;


-- ============================================================
-- 10. 不同订单状态的支付金额
-- ============================================================

WITH order_payment AS (
    SELECT
        order_id,
        SUM(payment_value) AS order_payment_amount
    FROM olist_order_payments_dataset
    GROUP BY order_id
)
SELECT
    o.order_status AS 订单状态,
    COUNT(DISTINCT o.order_id) AS 订单数量,
    ROUND(SUM(op.order_payment_amount), 2) AS 支付金额
FROM olist_orders_dataset o
LEFT JOIN order_payment op
    ON o.order_id = op.order_id
GROUP BY o.order_status
ORDER BY 支付金额 DESC;


-- ============================================================
-- 11. 商品交易金额最高的订单 TOP 20
-- ============================================================

SELECT
    order_id,
    COUNT(*) AS 商品种类明细数,
    ROUND(SUM(price), 2) AS 商品交易金额,
    ROUND(SUM(freight_value), 2) AS 运费金额
FROM olist_order_items_dataset
GROUP BY order_id
ORDER BY 商品交易金额 DESC
LIMIT 20;


-- ============================================================
-- 12. 每月订单增长率
-- ============================================================

WITH monthly_orders AS (
    SELECT
        DATE_FORMAT(order_purchase_timestamp, '%Y-%m') AS order_month,
        COUNT(*) AS order_count
    FROM olist_orders_dataset
    WHERE order_purchase_timestamp IS NOT NULL
    GROUP BY DATE_FORMAT(order_purchase_timestamp, '%Y-%m')
),
monthly_growth AS (
    SELECT
        order_month,
        order_count,
        LAG(order_count) OVER (ORDER BY order_month) AS previous_month_count
    FROM monthly_orders
)
SELECT
    order_month AS 订单月份,
    order_count AS 当月订单量,
    previous_month_count AS 上月订单量,
    ROUND(
        (order_count - previous_month_count) * 100.0
        / NULLIF(previous_month_count, 0),
        2
    ) AS 环比增长率百分比
FROM monthly_growth
ORDER BY order_month;


-- ============================================================
-- 13. 订单商品数量分析
-- ============================================================

SELECT
    COUNT(DISTINCT order_id) AS 涉及商品明细的订单数,
    SUM(order_item_id) AS 商品明细编号之和,
    COUNT(*) AS 商品明细行数,
    ROUND(AVG(price), 2) AS 平均商品明细价格
FROM olist_order_items_dataset;


-- ============================================================
-- 14. 经营大盘综合指标
-- 注意：GMV采用商品明细 price 之和，不包含运费
-- 支付金额采用 payment_value 之和
-- ============================================================

SELECT
    (SELECT COUNT(*)
     FROM olist_orders_dataset) AS 订单总量,

    (SELECT COUNT(*)
     FROM olist_orders_dataset
     WHERE order_status = 'delivered') AS 已送达订单量,

    (SELECT ROUND(SUM(price), 2)
     FROM olist_order_items_dataset) AS 商品交易金额_GMV,

    (SELECT ROUND(SUM(freight_value), 2)
     FROM olist_order_items_dataset) AS 运费总额,

    (SELECT ROUND(SUM(payment_value), 2)
     FROM olist_order_payments_dataset) AS 支付总金额,

    (SELECT COUNT(DISTINCT customer_unique_id)
     FROM olist_customers_dataset) AS 客户总数;
