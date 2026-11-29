// W4 source only. Install under Boat's mailbox; do not deploy from this repository.
const W4_BUCKET = 'rcb-bronze-zone';
const W4_PREFIX = 'SAP/import_logs';
const W4_SENDER = 'rcare_sap_b1@rabbitcare.com';
function forwardSapImportLogs() {
  const props = PropertiesService.getScriptProperties();
  const done = JSON.parse(props.getProperty('processedMessageIds') || '{}');
  GmailApp.search(`from:${W4_SENDER} "Upload LogID:" newer_than:45d has:attachment`).forEach(thread =>
    thread.getMessages().forEach(message => {
      if (done[message.getId()]) return;
      const match = message.getSubject().match(/Upload\s+LogID\s*:\s*(\d+)/i) || message.getPlainBody().match(/Upload\s+LogID\s*:\s*(\d+)/i);
      if (!match) return;
      const day = Utilities.formatDate(message.getDate(), 'Asia/Bangkok', 'yyyy-MM-dd');
      message.getAttachments({includeInlineImages:false,includeAttachments:true}).forEach(a => {
        if (!/\.(txt|xlsx)$/i.test(a.getName())) return;
        const object = `${W4_PREFIX}/${day}/${match[1]}_${a.getName().replace(/[^A-Za-z0-9._-]/g, '_')}`;
        const url = `https://storage.googleapis.com/upload/storage/v1/b/${W4_BUCKET}/o?uploadType=media&name=${encodeURIComponent(object)}&ifGenerationMatch=0`;
        const response = UrlFetchApp.fetch(url, {method:'post',contentType:a.getContentType(),payload:a.getBytes(),headers:{Authorization:'Bearer '+ScriptApp.getOAuthToken()},muteHttpExceptions:true});
        if (![200,201,412].includes(response.getResponseCode())) throw new Error(`GCS upload failed (${response.getResponseCode()}) for LogID ${match[1]}`);
      });
      done[message.getId()] = new Date().toISOString();
    }));
  props.setProperty('processedMessageIds', JSON.stringify(done));
}
