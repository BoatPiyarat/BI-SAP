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


route='motor'; src_name='sap_data_engineer.RCL_MOTOR'; prod='sap_view.RCL_Motor_process_2_newpayment'
ids=[r['order_id'] for r in rows(f"SELECT DISTINCT order_id FROM `{PROJECT}.sap_integration_v3.r2b_batch11_classification` WHERE root_class='A_CANCELLED_CHANGE_MOTOR' AND NOT skipped_period ORDER BY 1")]
live=view(src_name); old='WHERE human_id NOT IN (SELECT human_id FROM change)'
result={'orders':len(ids),'predicate_occurrences':live.count(old)}
if ids and live.count(old)==1:
    allow=','.join("'"+x.replace("'","''")+"'" for x in ids)
    replay=live.replace(old,f'WHERE human_id IN ({allow})',1)
    src_table='r2b_batch11_motor_src'
    sp=OUT/'batch11_motor_source.sql'; sp.write_text(f"CREATE TABLE `{PROJECT}.sap_integration_v3.{src_table}` OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS\n{replay}\n",encoding='utf-8',newline='\n'); qfile(sp)
    plive=view(prod); oldref=f'`{PROJECT}.{src_name}`'; newref=f'`{PROJECT}.sap_integration_v3.{src_table}`'
    if plive.count(oldref)!=1: raise RuntimeError(f'{prod}: source reference count={plive.count(oldref)}')
    preplay=plive.replace(oldref,newref,1)
    pp=OUT/'batch11_motor_newpayment.sql'; pp.write_text(f"CREATE TABLE `{PROJECT}.sap_integration_v3.r2b_batch11_motor_payload` OPTIONS(expiration_timestamp=TIMESTAMP_ADD(CURRENT_TIMESTAMP(),INTERVAL 14 DAY)) AS SELECT * FROM (\n{preplay}\n) WHERE OrderItem IN (SELECT order_item FROM `{PROJECT}.sap_integration_v3.r2b_batch11_classification` WHERE root_class='A_CANCELLED_CHANGE_MOTOR' AND NOT skipped_period)\n",encoding='utf-8',newline='\n'); qfile(pp)
    result.update(source_live_sha256=hashlib.sha256(live.encode()).hexdigest(),source_replay_sha256=hashlib.sha256(replay.encode()).hexdigest(),payment_live_sha256=hashlib.sha256(plive.encode()).hexdigest(),payment_replay_sha256=hashlib.sha256(preplay.encode()).hexdigest())
(OUT/'batch11_motor_hashes.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8',newline='\n')
print(json.dumps(result,sort_keys=True))
