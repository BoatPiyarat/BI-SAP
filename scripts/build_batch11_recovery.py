from __future__ import annotations

import csv, hashlib, io, json, subprocess
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'outputs'/'batch11_shadow_20261201'; OUT.mkdir(parents=True,exist_ok=True)
BASH=r'C:\Program Files\Git\bin\bash.exe'; PROJECT='pacific-plating-282708'

def run(cmd,input_bytes=None):
    return subprocess.run(cmd,cwd=ROOT,input=input_bytes,check=True,capture_output=True).stdout
def query(sql,csv_out=False):
    cmd=[BASH,'scripts/bq_safe_query.sh','--project',PROJECT,sql]
    if csv_out: cmd += ['--','--format=csv','--max_rows=100000','--location=asia-southeast1']
    return run(cmd)
def qfile(p): return run([BASH,'scripts/bq_safe_query.sh','--project',PROJECT,'-f',str(p),'--','--location=asia-southeast1'])
def view(name): return json.loads(run(['bq.cmd','show','--format=json',f'{PROJECT}:{name}']))['view']['query']
def rows(sql): return list(csv.DictReader(io.StringIO(query(sql,True).decode())))

target_sql="""
CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch11_target`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
WITH base AS (
 SELECT m.charge_id,m.order_id,i.human_id order_item,m.period,m.amount_thb,m.charge_date_ict,
   IF(i.motor_item_type IS NULL,'NONMOTOR','MOTOR') route
 FROM `pacific-plating-282708.sap_integration_v3.recon_charge_sap_match_v2` m
 JOIN `pacific-plating-282708.careos.careos_orders` o ON o.human_id=m.order_id
 JOIN `pacific-plating-282708.careos.careos_order_items` i ON i.order_id=o.id
 WHERE m.match_status='NO_SAP_DOC' AND m.payment_option='RABBIT_CARE_INSTALLMENT'
 AND m.charge_date_ict BETWEEN DATE '2026-01-01' AND DATE '2026-10-31'
 AND EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
   WHERE s.U_OrderItem=i.human_id AND s.U_Period=m.period AND LOWER(s.TransactionStatus)='pending'
   AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#'))
 AND NOT EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
   WHERE s.U_OrderItem=i.human_id AND s.U_Period=m.period AND LOWER(s.TransactionStatus)='paid'
   AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#'))
)
SELECT b.*,
 EXISTS(SELECT 1 FROM `pacific-plating-282708.careos.cancelled_change_orders` c WHERE c.current_human_id=b.order_id) cancelled_change,
 EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_integration_v2.SAP_LIVE_FULL` s
   WHERE s.U_OrderItem=b.order_item AND s.U_Period>b.period AND LOWER(s.TransactionStatus)='paid'
   AND NOT STARTS_WITH(IFNULL(s.U_OrderID,''),'C#')) skipped_period
FROM base b;

CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch11_classification`
OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS
SELECT t.*,
 CASE WHEN skipped_period THEN 'D_SKIPPED_PERIOD'
      WHEN cancelled_change AND route='NONMOTOR' THEN 'A_CANCELLED_CHANGE_NONMOTOR'
      WHEN cancelled_change AND route='MOTOR' THEN 'A_CANCELLED_CHANGE_MOTOR'
      WHEN route='MOTOR' THEN 'B_MOTOR_ROUTE'
      WHEN EXISTS(SELECT 1 FROM `pacific-plating-282708.sap_view.RCL_NonMotor_process_2_newpayment` v WHERE v.OrderItem=t.order_item) THEN 'E_OTHER'
      ELSE 'C_OTHER_LIVE_GATE' END root_class
FROM `pacific-plating-282708.sap_integration_v3.r2b_batch11_target` t;
"""
p=OUT/'batch11_target_classification.sql'; p.write_text(target_sql,encoding='utf-8',newline='\n')
# The first statement may have completed before a transient failure. Never
# replace/drop the immutable target; continue with classification when present.
try:
    qfile(p)
except subprocess.CalledProcessError as exc:
    stderr=exc.stderr.decode(errors='replace')
    if 'Already Exists: Table' not in stderr or 'r2b_batch11_target' not in stderr:
        raise
    classification_sql=target_sql[target_sql.index('CREATE TABLE `pacific-plating-282708.sap_integration_v3.r2b_batch11_classification`'):]
    cp=OUT/'batch11_classification_only.sql'
    cp.write_text(classification_sql,encoding='utf-8',newline='\n')
    try:
        qfile(cp)
    except subprocess.CalledProcessError as classification_exc:
        classification_stderr=classification_exc.stderr.decode(errors='replace')
        if 'Already Exists: Table' not in classification_stderr or 'r2b_batch11_classification' not in classification_stderr:
            raise

manifest={}
for route,src,prod in [('nonmotor','sap_data_engineer.RCL_HEALTH','sap_view.RCL_NonMotor_process_2_newpayment'),('motor','sap_data_engineer.RCL_MOTOR','sap_view.RCL_Motor_process_2_newpayment')]:
    ids=[r['order_id'] for r in rows(f"SELECT DISTINCT order_id FROM `{PROJECT}.sap_integration_v3.r2b_batch11_classification` WHERE root_class='A_CANCELLED_CHANGE_{route.upper()}' AND NOT skipped_period ORDER BY 1")]
    live=view(src); old='WHERE human_id NOT IN (SELECT human_id FROM change)'
    if ids and live.count(old)==1:
        allow=','.join("'"+x.replace("'","''")+"'" for x in ids)
        replay=live.replace(old,f'WHERE human_id IN ({allow})',1)
        src_table=f'r2b_batch11_{route}_src'
        ssql=f"CREATE TABLE `{PROJECT}.sap_integration_v3.{src_table}` OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS\n{replay}\n"
        sp=OUT/f'batch11_{route}_source.sql'; sp.write_text(ssql,encoding='utf-8',newline='\n'); qfile(sp)
        plive=view(prod); oldref=f'`{PROJECT}.{src}`'; newref=f'`{PROJECT}.sap_integration_v3.{src_table}`'
        if plive.count(oldref)!=1: raise RuntimeError(f'{prod}: source reference count')
        preplay=plive.replace(oldref,newref,1); payload=f'r2b_batch11_{route}_payload'
        psql=f"CREATE TABLE `{PROJECT}.sap_integration_v3.{payload}` OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS SELECT * FROM (\n{preplay}\n) WHERE OrderItem IN (SELECT order_item FROM `{PROJECT}.sap_integration_v3.r2b_batch11_classification` WHERE root_class='A_CANCELLED_CHANGE_{route.upper()}' AND NOT skipped_period)\n"
        pp=OUT/f'batch11_{route}_newpayment.sql'; pp.write_text(psql,encoding='utf-8',newline='\n'); qfile(pp)
        manifest[route]={'orders':len(ids),'source_live_sha256':hashlib.sha256(live.encode()).hexdigest(),'source_replay_sha256':hashlib.sha256(replay.encode()).hexdigest(),'payment_live_sha256':hashlib.sha256(plive.encode()).hexdigest(),'payment_replay_sha256':hashlib.sha256(preplay.encode()).hexdigest()}
    else: manifest[route]={'orders':len(ids),'not_replayed':True,'predicate_occurrences':live.count(old)}
(OUT/'batch11_source_hashes.json').write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8',newline='\n')
print(json.dumps(manifest,sort_keys=True))
