from pathlib import Path

s = Path('sql/ddl/119_v3lite_cancel_sap_reconciliation.sql').read_text(encoding='utf-8')
required = ['careos_orders.is_cancelled', 'gs://interface-file', 'CREATE OR REPLACE VIEW `pacific-plating-282708.sap_view']
assert all(x not in s for x in required)
assert 'd.is_cancelled_effective' in s and "REGEXP_REPLACE(U_OrderID" not in s
assert "REGEXP_CONTAINS(c.order_item" not in s
assert "UPPER(IFNULL(r.payment_option" not in s
assert "careos.cancelled_change_orders" in s
assert "vw_creditshell_flow_classification" in s
print('PASS: W7 static guard')
