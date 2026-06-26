import React, { useContext, useState, useEffect, useMemo } from 'react';
import { AppContext } from '../context/AppContext';
import { Users, Plus, Edit, Trash2, X, Check, Save, Settings } from 'lucide-react';
import ExcelImportExport from '../components/ExcelImportExport';
import { api } from '../services/endpoints';

const StudentCountCollection = () => {
  const { 
    schools, zones, regions, casteCategories, studentCounts, 
    addCasteCategory, updateCasteCategory, deleteCasteCategory, 
    saveStudentCount, classLevels, refreshData
  } = useContext(AppContext);

  // Active School selection
  const [selectedSchoolId, setSelectedSchoolId] = useState('');
  
  // School filters state
  const [schoolSearch, setSchoolSearch] = useState('');
  const [schoolRegionFilter, setSchoolRegionFilter] = useState('All');
  const [schoolZoneFilter, setSchoolZoneFilter] = useState('All');
  
  // Dynamic filter lists memoized
  const availableZonesForSchoolFilter = useMemo(() => {
    return schoolRegionFilter === 'All'
      ? zones
      : zones.filter(z => z.regionId === schoolRegionFilter);
  }, [zones, schoolRegionFilter]);

  const filteredSchools = useMemo(() => {
    return schools.filter(s => {
      const matchesSearch = s.name.toLowerCase().includes(schoolSearch.toLowerCase()) ||
                            s.code.toLowerCase().includes(schoolSearch.toLowerCase());
      
      const zone = zones.find(z => z.id === s.zoneId);
      const matchesRegion = schoolRegionFilter === 'All' || (zone && zone.regionId === schoolRegionFilter);
      const matchesZone = schoolZoneFilter === 'All' || s.zoneId === schoolZoneFilter;

      return matchesSearch && matchesRegion && matchesZone;
    });
  }, [schools, zones, schoolSearch, schoolRegionFilter, schoolZoneFilter]);

  // Sync selected school selection when filtered list changes
  useEffect(() => {
    if (filteredSchools.length > 0) {
      const exists = filteredSchools.some(s => s.id === selectedSchoolId);
      if (!exists) {
        setSelectedSchoolId(filteredSchools[0].id);
      }
    } else {
      setSelectedSchoolId('');
    }
  }, [filteredSchools, selectedSchoolId]);

  // Caste management modal state
  const [isCasteModalOpen, setIsCasteModalOpen] = useState(false);
  const [newCasteName, setNewCasteName] = useState('');
  const [editingCasteId, setEditingCasteId] = useState(null);
  const [editingCasteName, setEditingCasteName] = useState('');

  // Class form data states
  const [classFormValues, setClassFormValues] = useState({});
  // Structure: { [classId]: { boys: '', girls: '', castes: { [casteId]: { boys: '', girls: '' } } } }

  // Status logs per class e.g., error, success
  const [classStatuses, setClassStatuses] = useState({});

  // Load school data into form when selected school changes or categories change
  useEffect(() => {
    if (!selectedSchoolId) return;

    const initialFormState = {};
    
    classLevels.forEach(classLvl => {
      const classId = classLvl.name;
      // Find existing student count for this school + class
      const existing = studentCounts.find(
        sc => sc.schoolId === selectedSchoolId && sc.classId === classId
      );

      const casteMap = {};
      casteCategories.forEach(c => {
        const existingCasteVal = existing?.casteCounts?.[c.id] || { boysCount: 0, girlsCount: 0 };
        casteMap[c.id] = {
          boys: existingCasteVal.boysCount || '',
          girls: existingCasteVal.girlsCount || ''
        };
      });

      initialFormState[classId] = {
        boys: existing?.boysCount || '',
        girls: existing?.girlsCount || '',
        castes: casteMap
      };
    });

    setClassFormValues(initialFormState);
    setClassStatuses({});
  }, [selectedSchoolId, studentCounts, casteCategories, classLevels]);

  // Handle class level inputs
  const handleClassTotalChange = (classId, gender, value) => {
    const numeric = value === '' ? '' : Math.max(0, parseInt(value) || 0);
    setClassFormValues(prev => {
      const currentClass = prev[classId] || {};
      const currentCastes = currentClass.castes || {};
      let newCastes = { ...currentCastes };

      if (casteCategories.length > 1 && numeric !== '') {
        const lastCaste = casteCategories[casteCategories.length - 1];
        let sumOthers = 0;
        casteCategories.slice(0, -1).forEach(c => {
          sumOthers += parseInt(currentCastes[c.id]?.[gender]) || 0;
        });
        const remainder = Math.max(0, numeric - sumOthers);
        newCastes[lastCaste.id] = {
          ...(currentCastes[lastCaste.id] || { boys: '', girls: '' }),
          [gender]: remainder
        };
      }

      return {
        ...prev,
        [classId]: {
          ...currentClass,
          [gender]: numeric,
          castes: newCastes
        }
      };
    });
    
    // Clear status when typing
    if (classStatuses[classId]) {
      setClassStatuses(prev => ({ ...prev, [classId]: null }));
    }
  };

  // Handle caste level inputs
  const handleCasteChange = (classId, casteId, gender, value) => {
    const numeric = value === '' ? '' : Math.max(0, parseInt(value) || 0);
    setClassFormValues(prev => {
      const currentClass = prev[classId] || {};
      const totalGender = parseInt(currentClass[gender]) || 0;
      const currentCastes = currentClass.castes || {};
      const targetCaste = currentCastes[casteId] || { boys: '', girls: '' };

      let newCastes = {
        ...currentCastes,
        [casteId]: {
          ...targetCaste,
          [gender]: numeric
        }
      };

      if (casteCategories.length > 1) {
        const lastCaste = casteCategories[casteCategories.length - 1];
        // Only auto-fill if the user is NOT currently editing the last caste category
        if (casteId !== lastCaste.id) {
          let sumOthers = 0;
          casteCategories.slice(0, -1).forEach(c => {
            sumOthers += parseInt(newCastes[c.id]?.[gender]) || 0;
          });
          const remainder = Math.max(0, totalGender - sumOthers);
          newCastes[lastCaste.id] = {
            ...(currentCastes[lastCaste.id] || { boys: '', girls: '' }),
            [gender]: remainder
          };
        }
      }

      return {
        ...prev,
        [classId]: {
          ...currentClass,
          castes: newCastes
        }
      };
    });

    if (classStatuses[classId]) {
      setClassStatuses(prev => ({ ...prev, [classId]: null }));
    }
  };

  // Save class data
  const handleSaveClass = (classId) => {
    const classData = classFormValues[classId];
    if (!classData) return;

    const boysTotal = parseInt(classData.boys) || 0;
    const girlsTotal = parseInt(classData.girls) || 0;

    // Validate caste totals
    let casteBoysSum = 0;
    let casteGirlsSum = 0;
    
    const formattedCastes = {};
    
    casteCategories.forEach(c => {
      const val = classData.castes?.[c.id] || { boys: 0, girls: 0 };
      const casteBoys = parseInt(val.boys) || 0;
      const casteGirls = parseInt(val.girls) || 0;
      
      casteBoysSum += casteBoys;
      casteGirlsSum += casteGirls;

      formattedCastes[c.id] = {
        boysCount: casteBoys,
        girlsCount: casteGirls
      };
    });

    if (casteBoysSum > boysTotal) {
      setClassStatuses(prev => ({
        ...prev,
        [classId]: { 
          type: 'danger', 
          message: `Validation Error: Sum of caste boys (${casteBoysSum}) exceeds class boys total (${boysTotal}).` 
        }
      }));
      return;
    }

    if (casteGirlsSum > girlsTotal) {
      setClassStatuses(prev => ({
        ...prev,
        [classId]: { 
          type: 'danger', 
          message: `Validation Error: Sum of caste girls (${casteGirlsSum}) exceeds class girls total (${girlsTotal}).` 
        }
      }));
      return;
    }

    // Save
    saveStudentCount(selectedSchoolId, classId, {
      boysCount: boysTotal,
      girlsCount: girlsTotal,
      casteCounts: formattedCastes
    });

    setClassStatuses(prev => ({
      ...prev,
      [classId]: { type: 'success', message: 'Saved successfully!' }
    }));

    // Auto-clear success message after 3 seconds
    setTimeout(() => {
      setClassStatuses(prev => {
        if (prev[classId]?.type === 'success') {
          return { ...prev, [classId]: null };
        }
        return prev;
      });
    }, 3000);
  };

  // Caste category actions
  const handleAddCaste = (e) => {
    e.preventDefault();
    if (newCasteName.trim()) {
      addCasteCategory(newCasteName.trim());
      setNewCasteName('');
    }
  };

  const startEditCaste = (caste) => {
    setEditingCasteId(caste.id);
    setEditingCasteName(caste.name);
  };

  const handleUpdateCaste = (e) => {
    e.preventDefault();
    if (editingCasteName.trim() && editingCasteId) {
      updateCasteCategory(editingCasteId, editingCasteName.trim());
      setEditingCasteId(null);
      setEditingCasteName('');
    }
  };

  return (
    <div>
      <div className="page-header">
        <div className="page-title-group">
          <h1>Student Count Collection</h1>
          <p>Collect class-wise student enrollment metrics and caste breakdowns per school.</p>
        </div>
        <div style={{ display: 'flex', gap: '10px' }}>
          <button className="btn btn-secondary" onClick={() => setIsCasteModalOpen(true)}>
            <Plus size={16} /> Manage Caste Categories
          </button>
        </div>
      </div>

      {/* Excel Import/Export */}
      <ExcelImportExport
        moduleName="Student Counts"
        onDownloadTemplate={api.downloadStudentCountTemplate}
        onUpload={api.uploadStudentCounts}
        onSuccess={refreshData}
      />

      {schools.length === 0 ? (
        <div className="alert alert-info">
          <span>You must create at least one <strong>School</strong> before you can record student counts.</span>
        </div>
      ) : (
        <div className="student-collection-grid">
          {/* School Selector sidebar */}
          <div className="card" style={{ position: 'sticky', top: '100px', maxHeight: '85vh', overflowY: 'auto', background: '#ffffff', borderRadius: '16px', border: '1px solid var(--border-color)', padding: 0 }}>
            <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--border-color)', display: 'flex', alignItems: 'center', gap: '8px', background: '#f8fafc' }}>
              <Settings size={18} style={{ color: 'var(--text-muted)' }} />
              <h4 style={{ fontSize: '1.05rem', fontWeight: '700', margin: 0 }}>School Selector</h4>
            </div>
            
            <div style={{ padding: '20px 24px', display: 'flex', flexDirection: 'column', gap: '16px' }}>
            
            {/* Search Input */}
            <div className="form-group">
              <label className="form-label" style={{ fontSize: '0.75rem' }}>Search School Name</label>
              <input 
                type="text" 
                className="form-control" 
                placeholder="Search by name or code..."
                value={schoolSearch}
                onChange={(e) => setSchoolSearch(e.target.value)}
              />
            </div>

            {/* Region Filter */}
            <div className="form-group">
              <label className="form-label" style={{ fontSize: '0.75rem' }}>Filter by Region</label>
              <select 
                className="form-control"
                value={schoolRegionFilter}
                onChange={(e) => {
                  setSchoolRegionFilter(e.target.value);
                  setSchoolZoneFilter('All');
                }}
              >
                <option value="All">All Regions</option>
                {regions.map(r => (
                  <option key={r.id} value={r.id}>{r.name}</option>
                ))}
              </select>
            </div>

            {/* Zone Filter */}
            <div className="form-group">
              <label className="form-label" style={{ fontSize: '0.75rem' }}>Filter by Zone</label>
              <select 
                className="form-control"
                value={schoolZoneFilter}
                onChange={(e) => setSchoolZoneFilter(e.target.value)}
              >
                <option value="All">All Zones</option>
                {availableZonesForSchoolFilter.map(z => (
                  <option key={z.id} value={z.id}>{z.name}</option>
                ))}
              </select>
            </div>

            <hr style={{ border: 'none', borderTop: '1px solid var(--border-color)', margin: '16px 0' }} />

            {/* School Selector Dropdown */}
            <div className="form-group">
              <label className="form-label" style={{ fontSize: '0.75rem', fontWeight: 'bold' }}>Choose School *</label>
              <select 
                className="form-control"
                value={selectedSchoolId}
                onChange={(e) => setSelectedSchoolId(e.target.value)}
                disabled={filteredSchools.length === 0}
              >
                {filteredSchools.length === 0 ? (
                  <option value="">No matching schools</option>
                ) : (
                  filteredSchools.map(s => (
                    <option key={s.id} value={s.id}>{s.name} ({s.code})</option>
                  ))
                )}
              </select>
            </div>
            
            {selectedSchoolId && (
              <div style={{ fontSize: '0.85rem', color: 'var(--text-muted)', display: 'flex', flexDirection: 'column', gap: '8px', marginTop: '16px', padding: '16px', background: '#f8fafc', borderRadius: '8px', border: '1px solid var(--border-color)' }}>
                <div><strong style={{ color: 'var(--text-color)' }}>Selected School Details:</strong></div>
                {(() => {
                  const s = schools.find(sch => sch.id === selectedSchoolId);
                  if (!s) return null;
                  return (
                    <>
                      <div>Code: {s.code}</div>
                      <div>Village: {s.village || 'N/A'}</div>
                      <div>District: {s.district || 'N/A'}</div>
                      <div>Contact: {s.contactPerson || 'N/A'}</div>
                    </>
                  );
                })()}
              </div>
            )}
            </div>
          </div>

          {/* Class List */}
          <div className="matrix-container">
            {selectedSchoolId && classLevels.map(classLvl => {
              const classId = classLvl.name;
              const currentVal = classFormValues[classId] || { boys: '', girls: '', castes: {} };
              const status = classStatuses[classId];

              return (
                <div key={classId} className="class-row-card">
                  <div className="class-header-row">
                    <span className="class-title">{classId}</span>
                    <button 
                      className="btn btn-primary" 
                      style={{ padding: '6px 12px', fontSize: '0.8rem' }}
                      onClick={() => handleSaveClass(classId)}
                    >
                      <Save size={14} /> Save Class
                    </button>
                  </div>

                  {status && (
                    <div className={`alert alert-${status.type}`} style={{ padding: '8px 12px', marginBottom: '12px' }}>
                      <span style={{ fontSize: '0.825rem' }}>{status.message}</span>
                    </div>
                  )}

                  {/* Totals Input */}
                  <div className="inputs-row">
                    <div className="form-group" style={{ marginBottom: 0 }}>
                      <label className="form-label" style={{ fontSize: '0.75rem' }}>Boys Count</label>
                      <input 
                        type="number" 
                        className="form-control" 
                        min="0"
                        placeholder="0"
                        value={currentVal.boys}
                        onChange={(e) => handleClassTotalChange(classId, 'boys', e.target.value)}
                      />
                    </div>
                    <div className="form-group" style={{ marginBottom: 0 }}>
                      <label className="form-label" style={{ fontSize: '0.75rem' }}>Girls Count</label>
                      <input 
                        type="number" 
                        className="form-control" 
                        min="0"
                        placeholder="0"
                        value={currentVal.girls}
                        onChange={(e) => handleClassTotalChange(classId, 'girls', e.target.value)}
                      />
                    </div>
                  </div>

                  {/* Caste Breakdown */}
                  {casteCategories.length > 0 && (
                    <div className="castes-container">
                      <div className="castes-title-row">
                        <span className="castes-title">Caste Category Breakdowns</span>
                      </div>
                      
                      <div className="caste-inputs-grid">
                        {casteCategories.map(caste => {
                          const casteVal = currentVal.castes?.[caste.id] || { boys: '', girls: '' };
                          return (
                            <div key={caste.id} className="caste-box">
                              <div className="caste-name">{caste.name}</div>
                              <div className="caste-inputs">
                                <label>
                                  Boys
                                  <input 
                                    type="number" 
                                    min="0"
                                    placeholder="0"
                                    value={casteVal.boys}
                                    onChange={(e) => handleCasteChange(classId, caste.id, 'boys', e.target.value)}
                                  />
                                </label>
                                <label>
                                  Girls
                                  <input 
                                    type="number" 
                                    min="0"
                                    placeholder="0"
                                    value={casteVal.girls}
                                    onChange={(e) => handleCasteChange(classId, caste.id, 'girls', e.target.value)}
                                  />
                                </label>
                              </div>
                            </div>
                          );
                        })}
                      </div>
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </div>
      )}

      {/* Caste Categories Management Modal */}
      {isCasteModalOpen && (
        <div className="modal-overlay">
          <div className="modal-content" style={{ maxWidth: '500px' }}>
            <div className="modal-header">
              <h2 className="modal-title">Caste Categories Master</h2>
              <button className="modal-close" onClick={() => setIsCasteModalOpen(false)}>
                <X size={20} />
              </button>
            </div>
            <div className="modal-body">
              {/* Add Caste Form */}
              <form onSubmit={handleAddCaste} style={{ display: 'flex', gap: '8px', marginBottom: '20px' }}>
                <input 
                  type="text" 
                  className="form-control" 
                  placeholder="New Caste (e.g. ST, General, EWS)"
                  value={newCasteName}
                  onChange={(e) => setNewCasteName(e.target.value)}
                  required
                />
                <button type="submit" className="btn btn-primary" style={{ padding: '0 16px' }}>
                  Add
                </button>
              </form>

              {/* Caste List */}
              <div className="table-container">
                <table className="data-table" style={{ fontSize: '0.85rem' }}>
                  <thead>
                    <tr>
                      <th>Caste Name</th>
                      <th style={{ width: '80px' }}>Actions</th>
                    </tr>
                  </thead>
                  <tbody>
                    {casteCategories.length === 0 ? (
                      <tr>
                        <td colSpan="2" className="empty-state">No categories configured.</td>
                      </tr>
                    ) : (
                      casteCategories.map(caste => (
                        <tr key={caste.id}>
                          <td>
                            {editingCasteId === caste.id ? (
                              <form onSubmit={handleUpdateCaste} style={{ display: 'flex', gap: '8px' }}>
                                <input 
                                  type="text" 
                                  className="form-control"
                                  style={{ padding: '4px 8px', fontSize: '0.85rem' }}
                                  value={editingCasteName}
                                  onChange={(e) => setEditingCasteName(e.target.value)}
                                  required
                                />
                                <button type="submit" className="btn-action edit" style={{ color: '#10b981' }}>
                                  <Check size={14} />
                                </button>
                                <button type="button" className="btn-action delete" onClick={() => setEditingCasteId(null)}>
                                  <X size={14} />
                                </button>
                              </form>
                            ) : (
                              <strong>{caste.name}</strong>
                            )}
                          </td>
                          <td>
                            {editingCasteId !== caste.id && (
                              <div className="actions-cell">
                                <button 
                                  className="btn-action edit" 
                                  onClick={() => startEditCaste(caste)}
                                  title="Edit Name"
                                >
                                  <Edit size={14} />
                                </button>
                                <button 
                                  className="btn-action delete" 
                                  onClick={() => deleteCasteCategory(caste.id)}
                                  title="Delete Category"
                                >
                                  <Trash2 size={14} />
                                </button>
                              </div>
                            )}
                          </td>
                        </tr>
                      ))
                    )}
                  </tbody>
                </table>
              </div>
            </div>
            <div className="modal-footer">
              <button className="btn btn-secondary" onClick={() => setIsCasteModalOpen(false)}>
                Close
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default StudentCountCollection;