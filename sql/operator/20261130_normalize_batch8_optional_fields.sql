UPDATE `pacific-plating-282708.sap_integration_v3.r2b_recovery_candidate_snapshot`
SET LastName=IFNULL(LastName,''),EndorsementNo=IFNULL(EndorsementNo,''),RefOrder=IFNULL(RefOrder,''),
 payload_hash=TO_HEX(SHA256(CONCAT(payload_hash,'|OPTIONAL_NULL_TO_EMPTY'))),built_at=CURRENT_TIMESTAMP()
WHERE snapshot_id='R2B-20261130-BATCH8-CREATE-V1'
 AND (LastName IS NULL OR EndorsementNo IS NULL OR RefOrder IS NULL);
ASSERT @@row_count=4 AS 'expected four normalized rows';
