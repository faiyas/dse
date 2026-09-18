import React, { useContext, useState } from 'react';
import { AppContext } from '../../context/AppContext';
import { Settings, Plus, Trash2, X, Edit, Save } from 'lucide-react';
import ExcelImportExport from '../../components/ExcelImportExport';
import { api } from '../../services/endpoints';

const UniformConfiguration = () => {
  const { 
    uniformItems, uniformConfigurations, saveUniformConfiguration, classLevels, genders, refreshData
  } = useContext(AppContext);

  // Editor Modal state
  const [isModalOpen, setIsModalOpen] = useState(false);
  const [editClass, setEditClass] = useState('');
  const [editGender, setEditGender] = useState('Boys');
  const [rows, setRows] = useState([]); // [{ itemId: string, meter: number }]
  const [error, setError] = useState('');

  // Open editor
  const openEditor = (classId, gender) => {
    setEditClass(classId);
    setEditGender(gender);
    setError('');

    // Load existing items
    const existing = uniformConfigurations.find(
      c => c.classId === classId && c.gender === gender
    );

    if (existing && existing.items) {
      setRows(existing.items.map(i => ({ itemId: i.itemId, meter: i.meter })));
    } else {
      setRows([]);
    }

    setIsModalOpen(true);
  };

  // Add row
  const addRow = () => {
    // Try to find the first item that matches gender compatibility and is not already added
    const compatibleItems = getCompatibleItems(editGender);
    const unusedItem = compatibleItems.find(item => !rows.some(r => r.itemId === item.id));
    
    setRows([...rows, { 
      itemId: unusedItem ? unusedItem.id : (compatibleItems[0]?.id || ''), 
      meter: 1.0 
    }]);
  };

  // Delete row
  const deleteRow = (index) => {
    setRows(rows.filter((_, idx) => idx !== index));
  };

  // Row input change
  const handleRowChange = (index, field, value) => {
    const updated = [...rows];
    if (field === 'meter') {
      // Must be a positive number
      updated[index][field] = Math.max(0.01, parseFloat(value) || 0);
    } else {
      updated[index][field] = value;
    }
    setRows(updated);
  };

  // Filter uniform items based on gender target and active status
  const getCompatibleItems = (gender) => {
    return uniformItems.filter(item => 
      item.status !== 'Inactive' && 
      (item.genderType === 'Both' || item.genderType === gender)
    );
  };

  // Save Configuration
  const handleSave = (e) => {
    e.preventDefault();

    // Check for empty rows or duplicate items
    if (rows.length > 0) {
      const itemIds = rows.map(r => r.itemId);
      const uniqueIds = new Set(itemIds);
      if (uniqueIds.size !== itemIds.length) {
        setError('Duplicate items found. Please select a unique uniform item for each row.');
        return;
      }

      if (rows.some(r => !r.itemId)) {
        setError('Please select a valid uniform item for all rows.');
        return;
      }
    }

    saveUniformConfiguration(editClass, editGender, rows);
    setIsModalOpen(false);
  };

  // Helper: Find configuration for class + gender
  const getConfigItemsForDisplay = (classId, gender) => {
    const config = uniformConfigurations.find(
      c => c.classId === classId && c.gender === gender
    );
    if (!config || !config.items || config.items.length === 0) {
      return <span style={{ color: 'var(--text-muted)', fontSize: '0.8rem', fontStyle: 'italic' }}>Not Configured</span>;
    }

    return (
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: '6px', marginTop: '4px' }}>
        {config.items.map(cItem => {
          const item = uniformItems.find(i => i.id === cItem.itemId);
          if (!item) return null;
          return (
            <span key={cItem.itemId} style={{
              backgroundColor: 'rgba(0,0,0,0.03)',
              border: '1px solid var(--border-color)',
              padding: '2px 8px',
              borderRadius: '6px',
              fontSize: '0.75rem',
              display: 'inline-flex',
              alignItems: 'center',
              gap: '4px'
            }}>
              <strong>{item.name}</strong>: {parseFloat(cItem.meter).toFixed(2)}m
            </span>
          );
        })}
      </div>
    );
  };

  return (
    <div>
      <div className="page-header">
        <div className="page-title-group">
          <h1>Uniform Configuration</h1>
          <p>Set up required cloth measurements (meters) class-wise and gender-wise.</p>
        </div>
      </div>

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName="Uniform Configurations"
        onDownloadTemplate={api.downloadUniformConfigTemplate}
        onUpload={api.uploadUniformConfigs}
        onSuccess={refreshData}
      />

      {/* Grid of Classes */}
      <div style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
        {classLevels.map(classLvl => {
          const classId = classLvl.name;
          return (
            <div key={classLvl.id} className="card" style={{ padding: '20px', marginBottom: 0 }}>
              <h2 className="card-title" style={{ borderBottom: '1px solid var(--border-color)', paddingBottom: '10px', fontSize: '1.1rem' }}>
                {classId}
              </h2>
              
              <div style={{ display: 'grid', gridTemplateColumns: `repeat(${genders.filter(g => g.name !== 'Both').length}, 1fr)`, gap: '24px', marginTop: '12px' }}>
                {genders.filter(g => g.name !== 'Both').map(gender => (
                  <div key={gender.name} style={{
                    background: gender.name === 'Boys' ? 'rgba(59, 130, 246, 0.04)' : 'rgba(236, 72, 153, 0.04)',
                    padding: '16px',
                    borderRadius: '10px',
                    border: gender.name === 'Boys' ? '1px dashed rgba(59, 130, 246, 0.3)' : '1px dashed rgba(236, 72, 153, 0.3)'
                  }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                      <span style={{ fontWeight: '600', color: gender.name === 'Boys' ? '#1d4ed8' : '#be185d', fontSize: '0.9rem' }}>
                        {gender.name} Uniform Configuration
                      </span>
                      <button 
                        className="btn btn-secondary" 
                        style={{ padding: '4px 10px', fontSize: '0.75rem' }}
                        type="button"
                        onClick={() => openEditor(classId, gender.name)}
                      >
                        <Edit size={12} /> Configure
                      </button>
                    </div>
                    <div style={{ marginTop: '8px' }}>
                      {getConfigItemsForDisplay(classId, gender.name)}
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
                Configure Uniform: {editClass} ({editGender})
              </h2>
              <button className="modal-close" onClick={() => setIsModalOpen(false)}>
                <X size={20} />
              </button>
            </div>
            <form onSubmit={handleSave}>
              <div className="modal-body" style={{ maxHeight: '60vh' }}>
                {error && (
                  <div className="alert alert-danger">
                    <span>{error}</span>
                  </div>
                )}

                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px' }}>
                  <span style={{ fontSize: '0.85rem', color: 'var(--text-muted)' }}>
                    Add uniform items and their cloth requirements in meters for this class.
                  </span>
                  <button type="button" className="btn btn-secondary" style={{ padding: '6px 12px', fontSize: '0.8rem' }} onClick={addRow}>
                    <Plus size={14} /> Add Row
                  </button>
                </div>

                {rows.length === 0 ? (
                  <div className="empty-state" style={{ padding: '24px' }}>
                    No items configured. Click "Add Row" to start adding uniform configurations.
                  </div>
                ) : (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: '12px' }}>
                    {rows.map((row, idx) => (
                      <div key={idx} className="config-row">
                        <div>
                          <label className="form-label" style={{ fontSize: '0.75rem' }}>Select Uniform Item</label>
                          <select 
                            className="form-control"
                            value={row.itemId}
                            onChange={(e) => handleRowChange(idx, 'itemId', e.target.value)}
                            required
                          >
                            <option value="">-- Choose Item --</option>
                            {getCompatibleItems(editGender).map(item => (
                              <option key={item.id} value={item.id}>{item.name}</option>
                            ))}
                          </select>
                        </div>
                        
                        <div>
                          <label className="form-label" style={{ fontSize: '0.75rem' }}>Required Meter</label>
                          <input 
                            type="number" 
                            className="form-control" 
                            step="0.01"
                            min="0.01"
                            placeholder="1.00"
                            value={row.meter}
                            onChange={(e) => handleRowChange(idx, 'meter', e.target.value)}
                            required
                          />
                        </div>

                        <button 
                          type="button" 
                          className="btn-action delete" 
                          style={{ marginBottom: '4px' }}
                          onClick={() => deleteRow(idx)}
                        >
                          <Trash2 size={16} />
                        </button>
                      </div>
                    ))}
                  </div>
                )}
              </div>
              <div className="modal-footer">
                <button type="button" className="btn btn-secondary" onClick={() => setIsModalOpen(false)}>
                  Cancel
                </button>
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

export default UniformConfiguration;
