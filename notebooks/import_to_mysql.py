
from pathlib import Path
from getpass import getpass
import time

import pandas as pd
from sqlalchemy import create_engine, text, inspect
from sqlalchemy.engine import URL


# =====================================
# 1. 项目配置
# =====================================

BASE_DIR = Path(__file__).resolve().parent
CSV_DIR = BASE_DIR / "data" / "processed_v2"

DATABASE = "olist_analytics"

# 按照外键依赖顺序导入
TABLES = [
    ("olist_customers_dataset.csv", "olist_customers_dataset"),
    ("olist_products_dataset.csv", "olist_products_dataset"),
    ("olist_sellers_dataset.csv", "olist_sellers_dataset"),
    ("olist_orders_dataset.csv", "olist_orders_dataset"),
    ("olist_order_items_dataset.csv", "olist_order_items_dataset"),
    ("olist_order_payments_dataset.csv", "olist_order_payments_dataset"),
    ("olist_order_reviews_dataset.csv", "olist_order_reviews_dataset"),
    ("olist_geolocation_dataset.csv", "olist_geolocation_dataset"),
    ("product_category_name_translation.csv",
     "product_category_name_translation"),
]

# 清空顺序：先清理子表，再清理父表
DELETE_ORDER = [
    "olist_order_items_dataset",
    "olist_order_payments_dataset",
    "olist_order_reviews_dataset",
    "olist_orders_dataset",
    "olist_products_dataset",
    "olist_sellers_dataset",
    "olist_customers_dataset",
    "olist_geolocation_dataset",
    "product_category_name_translation",
]

READ_CHUNK_SIZE = 10000
INSERT_CHUNK_SIZE = 1000


# =====================================
# 2. 连接MySQL
# =====================================

print("=" * 60)
print("Olist 电商数据自动导入程序")
print("=" * 60)

username = input("MySQL用户名 [root]: ").strip() or "root"
password = getpass("MySQL密码: ")

url = URL.create(
    "mysql+pymysql",
    username=username,
    password=password,
    host="127.0.0.1",
    port=3306,
    database=DATABASE
)

engine = create_engine(
    url,
    pool_pre_ping=True,
    connect_args={"connect_timeout": 10}
)


# =====================================
# 3. 检查CSV文件和数据库字段
# =====================================

def precheck():

    print("\n开始检查CSV文件和数据库表结构……")

    inspector = inspect(engine)

    for csv_name, table_name in TABLES:

        file_path = CSV_DIR / csv_name

        if not file_path.exists():
            raise FileNotFoundError(f"找不到文件：{file_path}")

        if not inspector.has_table(table_name):
            raise RuntimeError(f"MySQL中不存在表：{table_name}")

        # 读取CSV表头
        csv_columns = list(
            pd.read_csv(
                file_path,
                encoding="utf-8-sig",
                nrows=0
            ).columns
        )

        # 获取MySQL字段
        mysql_columns = [
            column["name"]
            for column in inspector.get_columns(table_name)
        ]

        if set(csv_columns) != set(mysql_columns):
            missing = set(mysql_columns) - set(csv_columns)
            extra = set(csv_columns) - set(mysql_columns)

            raise RuntimeError(
                f"\n表结构不匹配：{table_name}"
                f"\nCSV缺少字段：{missing}"
                f"\nCSV多出字段：{extra}"
            )

        print(f"检查通过：{table_name}")

    print("\n所有文件和表结构检查通过！")


# =====================================
# 4. 查看当前数据库记录数
# =====================================

def show_current_counts():

    print("\n当前MySQL数据量：")

    with engine.connect() as conn:

        for _, table_name in TABLES:

            count = conn.execute(
                text(f"SELECT COUNT(*) FROM `{table_name}`")
            ).scalar()

            print(f"{table_name:42s} {count:>12,}")


# =====================================
# 5. 清理旧数据
# =====================================

def clear_old_data():

    print("\n准备清理9张表中的旧数据……")

    # 使用事务，全部清理成功后才提交
    with engine.begin() as conn:

        for table_name in DELETE_ORDER:

            conn.execute(
                text(f"DELETE FROM `{table_name}`")
            )

            print(f"已清理：{table_name}")

    print("旧数据清理完成！")


# =====================================
# 6. 批量导入CSV
# =====================================

def import_table(csv_name, table_name):

    file_path = CSV_DIR / csv_name

    print("\n" + "=" * 60)
    print(f"开始导入：{table_name}")
    print("=" * 60)

    start_time = time.time()
    total_rows = 0

    for chunk in pd.read_csv(
        file_path,
        encoding="utf-8-sig",
        chunksize=READ_CHUNK_SIZE
    ):

        chunk.to_sql(
            name=table_name,
            con=engine,
            if_exists="append",
            index=False,
            method="multi",
            chunksize=INSERT_CHUNK_SIZE
        )

        total_rows += len(chunk)

        print(
            f"{table_name}："
            f"已导入 {total_rows:,} 条记录"
        )

    elapsed = time.time() - start_time

    print(f"导入完成：{table_name}")
    print(f"本次导入：{total_rows:,} 条")
    print(f"耗时：{elapsed:.2f} 秒")

    return total_rows, elapsed


# =====================================
# 7. 导入结果检查
# =====================================

def verify_results(expected_counts):

    print("\n" + "=" * 60)
    print("最终数据校验")
    print("=" * 60)

    success = True

    with engine.connect() as conn:

        for _, table_name in TABLES:

            actual = conn.execute(
                text(f"SELECT COUNT(*) FROM `{table_name}`")
            ).scalar()

            expected = expected_counts[table_name]

            status = "通过" if actual == expected else "不一致"

            if actual != expected:
                success = False

            print(
                f"{table_name:42s}"
                f"预期：{expected:>10,} "
                f"实际：{actual:>10,} "
                f"{status}"
            )

    print("\n最终检查结果：",
          "全部通过！" if success else "存在数据量不一致，请检查日志。")


# =====================================
# 8. 主程序
# =====================================

def main():

    try:

        # 检查MySQL连接
        with engine.connect() as conn:
            version = conn.execute(
                text("SELECT VERSION()")
            ).scalar()

        print(f"\nMySQL连接成功，版本：{version}")

        # 检查文件、表和字段
        precheck()

        # 显示当前数据
        show_current_counts()

        # 计算CSV预期记录数
        expected_counts = {}

        print("\n正在统计CSV文件记录数……")

        for csv_name, table_name in TABLES:

            file_path = CSV_DIR / csv_name

            count = sum(
                len(chunk)
                for chunk in pd.read_csv(
                    file_path,
                    encoding="utf-8-sig",
                    chunksize=READ_CHUNK_SIZE
                )
            )

            expected_counts[table_name] = count

            print(f"{table_name}: {count:,}")

        print("\n警告：接下来会删除这9张表中的现有数据，")
        print("不会删除数据库和表结构。")

        confirm = input(
            "\n确认清理并重新导入全部9张表？请输入 YES："
        ).strip()

        if confirm != "YES":
            print("已取消操作，数据库没有被修改。")
            return

        # 清理旧数据
        clear_old_data()

        # 批量导入
        total_rows = 0
        total_time = 0

        for csv_name, table_name in TABLES:

            rows, elapsed = import_table(
                csv_name,
                table_name
            )

            total_rows += rows
            total_time += elapsed

        # 检查数据量
        verify_results(expected_counts)

        print("\n" + "=" * 60)
        print("全部导入任务执行完毕！")
        print(f"累计导入：{total_rows:,} 条记录")
        print(f"累计导入耗时：{total_time:.2f} 秒")
        print("=" * 60)

    except Exception as e:

        print("\n程序执行失败！")
        print("错误信息：", repr(e))
        print("\n请保留错误信息，不要手动重复导入。")

    finally:
        engine.dispose()


if __name__ == "__main__":
    main()
