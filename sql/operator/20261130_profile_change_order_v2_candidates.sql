-- Batch 6 Step B: read-only intersection of November missing chains with live V2 producers.
WITH target AS (
  SELECT old_order_item,new_order_item
  FROM `pacific-plating-282708.sap_integration_v3.recon_change_order_sap_state`
  WHERE change_month='2026-11' AND NOT in_transit AND new_sap_state='NOT_IN_SAP'
),
hits AS (
  SELECT 'RCB_MOTOR_02_CANCEL_CHANGE' source_view, COUNT(*) row_count, COUNT(DISTINCT v.OrderItem) items
  FROM `pacific-plating-282708.sap_view.RCB_Motor_process_2_cancel_new` v JOIN target t ON t.old_order_item=v.OrderItem
  UNION ALL
  SELECT 'RCL_MOTOR_03_CANCEL_CHANGE',COUNT(*),COUNT(DISTINCT v.OrderItem)
  FROM `pacific-plating-282708.sap_view.RCL_Motor_process_3_cancel` v JOIN target t ON t.old_order_item=v.OrderItem
  UNION ALL
  SELECT 'RCB_MOTOR_03_CHANGE',COUNT(*),COUNT(DISTINCT v.OrderItem)
  FROM `pacific-plating-282708.sap_view.RCB_Motor_process_3_change` v JOIN target t ON t.new_order_item=v.OrderItem
  UNION ALL
  SELECT 'RCB_MOTOR_04_CREDITSHELL',COUNT(*),COUNT(DISTINCT v.OrderItem)
  FROM `pacific-plating-282708.sap_view.RCB_Motor_process_4_creditshell` v JOIN target t ON t.new_order_item=v.OrderItem
  UNION ALL
  SELECT 'RCL_MOTOR_04_CREDITSHELL',COUNT(*),COUNT(DISTINCT v.OrderItem)
  FROM `pacific-plating-282708.sap_view.RCL_Motor_process_4_creditshell` v JOIN target t ON t.new_order_item=v.OrderItem
  UNION ALL
  SELECT 'RCB_NONMOTOR_02_CHANGE',COUNT(*),COUNT(DISTINCT v.OrderItem)
  FROM `pacific-plating-282708.sap_view.RCB_NonMotor_process_2_cancel` v JOIN target t ON t.new_order_item=v.OrderItem
  UNION ALL
  SELECT 'RCL_NONMOTOR_02_NEWPAYMENT',COUNT(*),COUNT(DISTINCT v.OrderItem)
  FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_2_newpayment` v JOIN target t ON t.new_order_item=v.OrderItem
)
SELECT * FROM hits ORDER BY source_view;
