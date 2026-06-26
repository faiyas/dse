import React, { useContext, useState } from 'react';
import { AppContext } from '../context/AppContext';
import { Settings, Plus, Trash2, X, Edit, Save, BookMarked } from 'lucide-react';
import { api } from '../services/endpoints';
import ExcelImportExport from '../components/ExcelImportExport';

const NotebookConfiguration = ({ fixedCurriculum }) => {
  const {
    notebookItems, notebookConfigurations, saveNotebookConfiguration,
    classLevels, genders, refreshData, selectedYearId
  } = useContext(AppContext);

  // active curriculum filter if passed as prop
  const [curriculum, setCurriculum] = useState(fixedCurriculum || 'NCERT');

  // Editor Modal state
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [editClass, setEditClass] = useState('');
  const [editGender, setEditGender] = useState('Boys');
  const [editCurriculum, setEditCurriculum] = useState(curriculum);
  const [rows, setRows] = useState([]);
  const [error, setError] = useState('');

  const activeNotebookItems = (notebookItems || []).filter(i => i.status !== 'Inactive');

  // Open editor
  const openEditor = (classId, gender, curric) => {
    setEditClass(classId);
    setEditGender(gender);
    setEditCurriculum(curric);
    setError('');

    const existing = (notebookConfigurations || []).find(
      c => c.classId === classId && c.gender === gender && c.curriculum === curric
    );

    if (existing && existing.items) {
      setRows(existing.items.map(i => ({ notebookItemId: i.notebookItemId, quantity: i.quantity })));
    } else {
      setRows([]);
    }

    setIsModalOpen(true);
  };

  const addRow = () => {
    const unusedItem = activeNotebookItems.find(item => !rows.some(r => r.notebookItemId === item.id));
    setRows([...rows, { notebookItemId: unusedItem ? unusedItem.id : (activeNotebookItems[0]?.id || ''), quantity: 1 }]);
  };

  const deleteRow = (index) => {
    setRows(rows.filter((_, idx) => idx !== index));
  };

  const handleRowChange = (index, field, value) => {
    const updated = [...rows];
    if (field === 'quantity') {
      updated[index][field] = Math.max(1, parseInt(value) || 1);
    } else {
      updated[index][field] = value;
    }
    setRows(updated);
  };

  const handleSave = async (e) => {
    e.preventDefault();
    if (rows.length > 0) {
      const ids = rows.map(r => r.notebookItemId);
      if (new Set(ids).size !== ids.length) {
        setError('Duplicate notebook items found. Each row must have a unique item.');
        return;
      }
      if (rows.some(r => !r.notebookItemId)) {
        setError('Please select a valid notebook item for all rows.');
        return;
      }
    }

    try {
      await saveNotebookConfiguration(editCurriculum, editClass, editGender, rows);
      setIsModalOpen(false);
    } catch (err) {
      setError(err.message || 'Error saving configuration.');
    }
  };

  // Helper: display config for a class + gender cell
  const getConfigDisplay = (classId, gender, curric) => {
    const config = (notebookConfigurations || []).find(
      c => c.classId === classId && c.gender === gender && c.curriculum === curric
    );
    if (!config || !config.items || config.items.length === 0) {
      return <span style={{ color: 'var(--text-muted)', fontSize: '0.8rem', fontStyle: 'italic' }}>Not Configured</span>;
    }
    return (
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: '6px', marginTop: '4px' }}>
        {config.items.map(cItem => {
          const item = notebookItems.find(i => i.id === cItem.notebookItemId);
          if (!item) return null;
          return (
            <span key={cItem.notebookItemId} style={{
              backgroundColor: 'rgba(79,70,229,0.06)', border: '1px solid rgba(79,70,229,0.2)',
              padding: '2px 8px', borderRadius: '6px', fontSize: '0.75rem',
              display: 'inline-flex', alignItems: 'center', gap: '4px'
            }}>
              <strong>{item.name}</strong>: {cItem.quantity} pcs
            </span>
          );
        })}
      </div>
    );
  };

  const curriculumColor = curriculum === 'NCERT' ? '#4f46e5' : '#0d9488';
  const curriculumBg = curriculum === 'NCERT' ? 'rgba(79,70,229,0.04)' : 'rgba(13,148,136,0.04)';
  const curriculumBorder = curriculum === 'NCERT' ? 'rgba(79,70,229,0.25)' : 'rgba(13,148,136,0.25)';

  return (
    <div>
      <div className="page-header">
        <div className="page-title-group">
          <h1>Notebook Configuration</h1>
          <p>Set the required quantity of each notebook type for each class and gender combination, by curriculum.</p>
        </div>
        {!fixedCurriculum && (
          <div style={{ display: 'flex', gap: '8px' }}>
            <button
              className={`btn ${curriculum === 'NCERT' ? 'btn-primary' : 'btn-secondary'}`}
              onClick={() => setCurriculum('NCERT')}
            >
              NCERT
            </button>
            <button
              className={`btn ${curriculum === 'SAMACHEER' ? 'btn-teal' : 'btn-secondary'}`}
              onClick={() => setCurriculum('SAMACHEER')}
            >
              Samacheer
            </button>
          </div>
        )}
      </div>

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName="Notebook Configurations"
        onDownloadTemplate={api.downloadNotebookConfigTemplate}
        onUpload={api.uploadNotebookConfigs}
        onSuccess={refreshData}
      />

      {/* Curriculum Banner */}
      <div style={{
        background: curriculumBg, border: `1px solid ${curriculumBorder}`,
        borderRadius: '10px', padding: '12px 20px', marginBottom: '20px',
        display: 'flex', alignItems: 'center', gap: '12px'
      }}>
        <BookMarked size={20} color={curriculumColor} />
        <span style={{ fontWeight: '600', color: curriculumColor, fontSize: '0.95rem' }}>
          Configuring: {curriculum === 'SAMACHEER' ? 'Samacheer Kalvi' : 'NCERT'} Notebook Quantities
        </span>
        <span style={{ fontSize: '0.8rem', color: 'var(--text-muted)', marginLeft: '8px' }}>
          {(notebookConfigurations || []).filter(c => c.curriculum === curriculum).length} configurations set
        </span>
      </div>

      {activeNotebookItems.length === 0 && (
        <div className="alert alert-danger" style={{ marginBottom: '16px' }}>
          <strong>No active notebook items found.</strong> Please add notebook items in the Item Master first.
        </div>
      )}

      {/* Grid of Classes */}
      <div style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
        {classLevels.map(classLvl => {
          const classId = classLvl.name;
          return (
            <div key={classLvl.id} className="card" style={{ padding: '20px', marginBottom: 0 }}>
              <h2 className="card-title" style={{ borderBottom: '1px solid var(--border-color)', paddingBottom: '10px', fontSize: '1.1rem' }}>
                {classId}
              </h2>
              <div style={{
                display: 'grid',
                gridTemplateColumns: `repeat(${genders.filter(g => g.name !== 'Both').length}, 1fr)`,
                gap: '24px', marginTop: '12px'
              }}>
                {genders.filter(g => g.name !== 'Both').map(gender => (
                  <div key={gender.name} style={{
                    background: gender.name === 'Boys' ? 'rgba(59,130,246,0.04)' : 'rgba(236,72,153,0.04)',
                    padding: '16px', borderRadius: '10px',
                    border: gender.name === 'Boys' ? '1px dashed rgba(59,130,246,0.3)' : '1px dashed rgba(236,72,153,0.3)'
                  }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                      <span style={{ fontWeight: '600', color: gender.name === 'Boys' ? '#1d4ed8' : '#be185d', fontSize: '0.9rem' }}>
                        {gender.name} Notebook Config
                      </span>
                      <button
                        className="btn btn-secondary"
                        style={{ padding: '4px 10px', fontSize: '0.75rem' }}
                        type="button"
                        onClick={() => openEditor(classId, gender.name, curriculum)}
                      >
                        <Edit size={12} /> Configure
                      </button>
                    </div>
                    <div style={{ marginTop: '8px' }}>
                      {getConfigDisplay(classId, gender.name, curriculum)}
                    </div>
                  </div>
                ))}
              </div>
            </div>
          );
        })}
      </div>

      {/* Editor Modal */}
      {isModalOpen && (
        <div className="modal-overlay">
          <div className="modal-content" style={{ maxWidth: '600px' }}>
            <div className="modal-header">
              <h2 className="modal-title" style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
                <Settings size={20} />
                {editCurriculum} Notebooks: {editClass} ({editGender})
              </h2>
              <button className="modal-close" onClick={() => setIsModalOpen(false)}><X size={20} /></button>
            </div>
            <form onSubmit={handleSave}>
              <div className="modal-body" style={{ maxHeight: '60vh' }}>
                {error && <div className="alert alert-danger"><span>{error}</span></div>}
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px' }}>
                  <span style={{ fontSize: '0.85rem', color: 'var(--text-muted)' }}>
                    Add notebook items and their required quantities for this class.
                  </span>
                  <button type="button" className="btn btn-secondary" style={{ padding: '6px 12px', fontSize: '0.8rem' }} onClick={addRow}>
                    <Plus size={14} /> Add Row
                  </button>
                </div>
                {rows.length === 0 ? (
                  <div className="empty-state" style={{ padding: '24px' }}>
                    No items configured. Click "Add Row" to set notebook requirements.
                  </div>
                ) : (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: '12px' }}>
                    {rows.map((row, idx) => (
                      <div key={idx} className="config-row">
                        <div>
                          <label className="form-label" style={{ fontSize: '0.75rem' }}>Notebook Item</label>
                          <select
                            className="form-control"
                            value={row.notebookItemId}
                            onChange={(e) => handleRowChange(idx, 'notebookItemId', e.target.value)}
                            required
                          >
                            <option value="">-- Choose Notebook Type --</option>
                            {activeNotebookItems.map(item => (
                              <option key={item.id} value={item.id}>{item.name}</option>
                            ))}
                          </select>
                        </div>
                        <div>
                          <label className="form-label" style={{ fontSize: '0.75rem' }}>Quantity (pieces)</label>
                          <input
                            type="number"
                            className="form-control"
                            step="1"
                            min="1"
                            placeholder="1"
                            value={row.quantity}
                            onChange={(e) => handleRowChange(idx, 'quantity', e.target.value)}
                            required
                          />
                        </div>
                        <button type="button" className="btn-action delete" style={{ marginBottom: '4px' }} onClick={() => deleteRow(idx)}>
                          <Trash2 size={16} />
                        </button>
                      </div>
                    ))}
                  </div>
                )}
              </div>
              <div className="modal-footer">
                <button type="button" className="btn btn-secondary" onClick={() => setIsModalOpen(false)}>Cancel</button>
                <button type="submit" className="btn btn-primary">
                  <Save size={16} /> Save Configuration
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

export default NotebookConfiguration;
