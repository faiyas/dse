import React, { useState, useId } from 'react';
import { Download, Upload, FileSpreadsheet, CheckCircle, XCircle, AlertCircle, X } from 'lucide-react';

const ExcelImportExport = ({ moduleName, onDownloadTemplate, onUpload, onSuccess, downloadLabel }) => {
  const uid = useId(); // unique per instance — avoids duplicate id= collisions
  const inputId = `excel-file-input-${uid}`;

  const [selectedFile, setSelectedFile] = useState(null);
  const [downloading, setDownloading] = useState(false);
  const [uploading, setUploading] = useState(false);
  const [result, setResult] = useState(null); // null | { status, ... }

  /* ── file selection ────────────────────────────────────────────── */
  const handleFileChange = (e) => {
    const file = e.target.files[0];
    if (!file) return;

    const ok = file.name.endsWith('.xlsx') || file.name.endsWith('.xls') ||
      file.type === 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' ||
      file.type === 'application/vnd.ms-excel';

    if (!ok) {
      alert('Please select a valid Excel file (.xlsx or .xls)');
      e.target.value = '';
      return;
    }
    setSelectedFile(file);
    setResult(null);
  };

  /* ── download ──────────────────────────────────────────────────── */
  const handleDownload = async () => {
    setDownloading(true);
    try {
      await onDownloadTemplate();
    } catch (err) {
      alert('Download failed: ' + (err.message || 'Unknown error'));
    } finally {
      setDownloading(false);
    }
  };

  /* ── upload ────────────────────────────────────────────────────── */
  const handleUpload = async () => {
    if (!selectedFile) { alert('Please select a file first'); return; }
    setUploading(true);
    setResult(null);
    try {
      const data = await onUpload(selectedFile);
      setResult(data);
      if (data?.status === 'success') {
        setSelectedFile(null);
        document.getElementById(inputId).value = '';
        if (onSuccess) setTimeout(onSuccess, 1500);
      }
    } catch (err) {
      setResult({ status: 'error', error: err.message || 'Upload failed' });
    } finally {
      setUploading(false);
    }
  };

  /* ── dismiss result ────────────────────────────────────────────── */
  const dismiss = () => setResult(null);

  return (
    <div style={styles.container}>
      {/* ── toolbar ── */}
      <div style={styles.toolbar}>
        {/* download */}
        <button style={styles.btnOutline} onClick={handleDownload} disabled={downloading} type="button">
          <Download size={16} />
          {downloading ? 'Downloading…' : `Download ${moduleName} Template`}
        </button>

        {/* file picker + upload */}
        <div style={styles.uploadGroup}>
          <label htmlFor={inputId} style={styles.fileLabel}>
            <FileSpreadsheet size={16} />
            <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', maxWidth: 220 }}>
              {selectedFile ? selectedFile.name : 'Choose Excel file…'}
            </span>
          </label>
          <input id={inputId} type="file" accept=".xlsx,.xls" onChange={handleFileChange} style={{ display: 'none' }} />

          {selectedFile && (
            <button style={styles.btnPrimary} onClick={handleUpload} disabled={uploading} type="button">
              <Upload size={16} />
              {uploading ? 'Uploading…' : `Import ${moduleName}`}
            </button>
          )}
        </div>
      </div>

      {/* ── result banner ── */}
      {result && (
        <div style={{
          ...styles.resultBanner,
          borderColor: result.status === 'success' ? '#28a745' : result.status === 'validation_failed' ? '#ffc107' : '#dc3545',
          background: result.status === 'success' ? '#f0fff4' : result.status === 'validation_failed' ? '#fffbf0' : '#fff5f5',
        }}>
          <div style={styles.resultHeader}>
            {result.status === 'success' && <CheckCircle size={20} color="#28a745" />}
            {result.status === 'validation_failed' && <AlertCircle size={20} color="#ffc107" />}
            {result.status === 'error' && <XCircle size={20} color="#dc3545" />}

            <span style={styles.resultTitle}>
              {result.status === 'success' && `Import successful — ${result.created || 0} created, ${result.updated || 0} updated`}
              {result.status === 'validation_failed' && `Validation failed — ${result.error_count} error(s) in ${result.total_rows} row(s)`}
              {result.status === 'error' && `Error: ${result.error}`}
            </span>

            <button onClick={dismiss} style={styles.dismissBtn} type="button"><X size={16} /></button>
          </div>

          {/* error table */}
          {result.status === 'validation_failed' && result.errors?.length > 0 && (
            <div style={styles.errorTable}>
              <table style={{ width: '100%', borderCollapse: 'collapse', fontSize: 13 }}>
                <thead>
                  <tr style={{ background: '#fff3cd' }}>
                    <th style={styles.th}>Row</th>
                    <th style={styles.th}>Field</th>
                    <th style={styles.th}>Value</th>
                    <th style={styles.th}>Error</th>
                  </tr>
                </thead>
                <tbody>
                  {result.errors.slice(0, 20).map((err, i) => (
                    <tr key={i} style={{ background: i % 2 === 0 ? 'white' : '#fffdf0' }}>
                      <td style={styles.td}>{err.row}</td>
                      <td style={styles.td}><strong>{err.field}</strong></td>
                      <td style={styles.td}><code>{String(err.value ?? '—')}</code></td>
                      <td style={{ ...styles.td, color: '#c0392b' }}>{err.message}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
              {result.errors.length > 20 && (
                <p style={{ margin: '8px 0 0', fontSize: 12, color: '#666', textAlign: 'center' }}>
                  …and {result.errors.length - 20} more errors. Fix the file and re-upload.
                </p>
              )}
            </div>
          )}
        </div>
      )}
    </div>
  );
};

/* ── inline styles (no styled-jsx / no external CSS dependency) ── */
const styles = {
  container: {
    margin: '16px 0',
    padding: '16px 20px',
    background: '#f8f9fa',
    borderRadius: 8,
    border: '2px dashed #c9d4e0',
  },
  toolbar: {
    display: 'flex',
    flexWrap: 'wrap',
    gap: 12,
    alignItems: 'center',
  },
  uploadGroup: {
    display: 'flex',
    flexWrap: 'wrap',
    gap: 10,
    alignItems: 'center',
    flex: 1,
  },
  fileLabel: {
    display: 'flex',
    alignItems: 'center',
    gap: 8,
    padding: '8px 14px',
    background: 'white',
    border: '1px solid #ced4da',
    borderRadius: 6,
    cursor: 'pointer',
    fontSize: 14,
    flex: 1,
    minWidth: 0,
  },
  btnPrimary: {
    display: 'flex',
    alignItems: 'center',
    gap: 6,
    padding: '8px 16px',
    background: '#366092',
    color: 'white',
    border: 'none',
    borderRadius: 6,
    fontSize: 14,
    fontWeight: 600,
    cursor: 'pointer',
    whiteSpace: 'nowrap',
  },
  btnOutline: {
    display: 'flex',
    alignItems: 'center',
    gap: 6,
    padding: '8px 16px',
    background: 'white',
    color: '#366092',
    border: '1.5px solid #366092',
    borderRadius: 6,
    fontSize: 14,
    fontWeight: 600,
    cursor: 'pointer',
    whiteSpace: 'nowrap',
  },
  resultBanner: {
    marginTop: 14,
    border: '1.5px solid',
    borderRadius: 8,
    overflow: 'hidden',
  },
  resultHeader: {
    display: 'flex',
    alignItems: 'center',
    gap: 10,
    padding: '10px 14px',
  },
  resultTitle: {
    flex: 1,
    fontSize: 14,
    fontWeight: 600,
  },
  dismissBtn: {
    background: 'none',
    border: 'none',
    cursor: 'pointer',
    padding: 4,
    display: 'flex',
    alignItems: 'center',
    color: '#666',
  },
  errorTable: {
    borderTop: '1px solid #e9ecef',
    maxHeight: 300,
    overflowY: 'auto',
    padding: 12,
  },
  th: {
    padding: '6px 10px',
    textAlign: 'left',
    fontWeight: 700,
    fontSize: 12,
    borderBottom: '1px solid #e0b800',
  },
  td: {
    padding: '6px 10px',
    borderBottom: '1px solid #f0e0a0',
    verticalAlign: 'top',
  },
};

export default ExcelImportExport;
