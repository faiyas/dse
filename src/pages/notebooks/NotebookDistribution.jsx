import React, { useContext, useState, useEffect, useMemo } from 'react';
import { AppContext } from '../../context/AppContext';
import { Check, Save, BookOpen } from 'lucide-react';
import { api } from '../../services/endpoints';
import ExcelImportExport from '../../components/ExcelImportExport';

const NotebookDistribution = ({ curriculum = null }) => {
  const { 
    schools, notebookItems, studentCounts, 
    notebookDistributions, saveNotebookDistribution, casteCategories, schoolBenefitSettings, regions, zones, classLevels
  } = useContext(AppContext);

  // Selected school
  const [selectedSchoolId, setSelectedSchoolId] = useState('');

  // curriculum Filter
  const [curriculumFilter, setcurriculumFilter] = useState(curriculum || 'NCERT');

  // Form distribution states: { [notebookItemId]: { oldStock: '', boys: '', girls: '' } }
  const [distributionValues, setDistributionValues] = useState({});
  const [savedLogs, setSavedLogs] = useState({});

  // Filters
  const [regionFilter, setRegionFilter] = useState('');
  const [zoneFilter, setZoneFilter] = useState('');
  const [searchFilter, setSearchFilter] = useState('');

  // Filter eligible schools based on benefit settings
  // Filter eligible schools based on benefit settings and filters
  const eligibleSchools = useMemo(() => {
    const activecurriculum = curriculum || curriculumFilter;
    
    // Check if school is eligible for notebook benefits and the active curriculum
    const eligibleSchoolIds = new Set(
      (schoolBenefitSettings || [])
        .filter(s => {
          if (!s.notebookEnabled || !s.notebookStartClassId || !s.notebookEndClassId) return false;
          
          let ncertValid = s.ncertEnabled && s.ncertStartClassId && s.ncertEndClassId;
          let samacheerValid = s.samacheerEnabled && s.samacheerStartClassId && s.samacheerEndClassId;
          
          if (activecurriculum === 'NCERT' && !ncertValid) return false;
          if (activecurriculum === 'Samacheer' && !samacheerValid) return false;
          if (activecurriculum === 'All' && !ncertValid && !samacheerValid) return false;
          
          return true;
        })
        .map(s => s.schoolId)
    );

    // Get zones belonging to the selected region
    let validZoneIds = null;
    if (regionFilter) {
      validZoneIds = new Set((zones || []).filter(z => z.regionId.toString() === regionFilter).map(z => z.id));
    }

    return schools.filter(s => {
      // Benefit eligibility check
      if (!eligibleSchoolIds.has(s.id)) return false;
      
      // Region/Zone filter check
      if (regionFilter && (!validZoneIds || !validZoneIds.has(s.zoneId))) return false;
      if (zoneFilter && s.zoneId?.toString() !== zoneFilter) return false;
      
      // Search filter check
      if (searchFilter) {
        const search = searchFilter.toLowerCase();
        const sname = (s.name || '').toLowerCase();
        const scode = (s.code || '').toLowerCase();
        if (!sname.includes(search) && !scode.includes(search)) return false;
      }
      
      return true;
    });
  }, [schools, schoolBenefitSettings, curriculum, curriculumFilter, regionFilter, zoneFilter, searchFilter, zones]);

  // We do not filter notebookItems by curriculum because items are independent of curriculum.
  // We just use all notebookItems.
  const filterednotebookItems = notebookItems;

  // Sync selection when schools change
  useEffect(() => {
    if (eligibleSchools.length > 0 && (!selectedSchoolId || !eligibleSchools.find(s => s.id === selectedSchoolId))) {
      setSelectedSchoolId(eligibleSchools[0].id);
    }
  }, [eligibleSchools, selectedSchoolId]);

  // Load school distributions into local inputs
  useEffect(() => {
    if (!selectedSchoolId) return;

    const initialFormState = {};
    notebookItems.forEach(tb => {
      const existing = notebookDistributions.find(
        td => td.schoolId === selectedSchoolId && td.notebookItemId === tb.id
      );
      initialFormState[tb.id] = {
        oldStock: existing?.oldStock !== undefined ? existing.oldStock : '',
        sc: existing?.scCount !== undefined ? existing.scCount : '',
        oebc: existing?.oebcCount !== undefined ? existing.oebcCount : ''
      };
    });

    setDistributionValues(initialFormState);
    setSavedLogs({});
  }, [selectedSchoolId, notebookItems, notebookDistributions]);

  // Handle count updates
  const handleInputChange = (notebookItemId, field, value) => {
    const numeric = value === '' ? '' : Math.max(0, parseInt(value) || 0);
    setDistributionValues(prev => ({
      ...prev,
      [notebookItemId]: {
        ...prev[notebookItemId],
        [field]: numeric
      }
    }));

    if (savedLogs[notebookItemId]) {
      setSavedLogs(prev => ({ ...prev, [notebookItemId]: false }));
    }
  };

  // Find student count targets for a school & class (SC and OEBC only)
  const getSchoolStudentTarget = (schoolId, classId) => {
    const counts = studentCounts.find(sc => sc.schoolId === schoolId && sc.classId === classId);
    let scCount = 0;
    let oebcCount = 0;
    
    if (counts && counts.casteCounts) {
      Object.keys(counts.casteCounts).forEach(casteId => {
        const casteName = casteCategories?.find(c => c.id === parseInt(casteId))?.name?.toUpperCase() || '';
        const casteData = counts.casteCounts[casteId];
        const casteTotal = (casteData.boysCount || 0) + (casteData.girlsCount || 0);
        if (casteName.includes('SC')) {
          scCount += casteTotal;
        } else if (casteName.includes('OEBC')) {
          oebcCount += casteTotal;
        }
      });
    }

    return {
      sc: scCount,
      oebc: oebcCount,
      total: scCount + oebcCount
    };
  };

  // Save specific book distribution
  const handleSaveDistribution = (tb) => {
    const values = distributionValues[tb.id];
    if (!values) return;

    const oldStock = parseInt(values.oldStock) || 0;
    const scDist = parseInt(values.sc) || 0;
    const oebcDist = parseInt(values.oebc) || 0;

    const distributedOtherSchools = notebookDistributions
      .filter(d => d.notebookItemId === tb.id && d.schoolId !== selectedSchoolId)
      .reduce((sum, d) => sum + (d.scCount || 0) + (d.oebcCount || 0), 0);
    const remainingStock = (tb.totalStock || 0) - distributedOtherSchools;

    if (scDist + oebcDist > remainingStock) {
      alert(`Cannot save. Insufficient central stock. Available remaining stock is ${remainingStock} copies.`);
      return;
    }

    // Save distribution via API
    saveNotebookDistribution({
      schoolId: selectedSchoolId,
      classId: tb.classId,
      notebookItemId: tb.id,
      oldStock,
      scCount: scDist,
      oebcCount: oebcDist
    });

    // Mark as saved
    setSavedLogs(prev => ({ ...prev, [tb.id]: true }));
    setTimeout(() => {
      setSavedLogs(prev => ({ ...prev, [tb.id]: false }));
    }, 2000);
  };

  // Active School selector object
  const activeSchool = schools.find(s => s.id === selectedSchoolId);

  return (
    <div>
      <div className="page-header">
        <div className="page-title-group">
          <h1>{curriculum ? `${curriculum} Notebook Distribution Ledger` : 'Notebook Distribution Ledger'}</h1>
          <p>Record delivered notebook counts class-wise against school enrollment requirements.</p>
        </div>
      </div>
      
      <div style={{ marginBottom: '24px' }}>
        <ExcelImportExport 
          moduleName="Notebook Distributions"
          downloadLabel="Export Current Data"
              onDownloadTemplate={() => {
              const params = new URLSearchParams();
              if (regionFilter) params.append('region', regionFilter);
              if (zoneFilter) params.append('zone', zoneFilter);
              if (searchFilter) params.append('search', searchFilter);
              return api.downloadNotebookDistributionTemplate(params);
            }}
          onUpload={api.uploadNotebookDistributions}
          onSuccess={() => window.location.reload()}
        />
      </div>

      {eligibleSchools.length === 0 ? (
        <div className="alert alert-info">
          <span>Please create a <strong>School</strong> before recording notebook distributions, or ensure schools are eligible for notebooks.</span>
        </div>
      ) : (
        <div className="student-collection-grid">
          {/* School Selector Card */}
          <div className="card" style={{ position: 'sticky', top: '100px' }}>
            <h2 className="card-title" style={{ fontSize: '1.05rem', marginBottom: '16px' }}>Select Target School</h2>
            
            {/* Filters */}
            <div style={{ display: 'flex', gap: '10px', marginBottom: '16px', flexWrap: 'wrap' }}>
              <div className="form-group" style={{ flex: '1', minWidth: '150px', marginBottom: 0 }}>
                <label className="form-label" style={{ fontSize: '0.75rem', fontWeight: 'bold' }}>Search School</label>
                <input 
                  type="text" 
                  className="form-control" 
                  placeholder="Name or Code..." 
                  value={searchFilter}
                  onChange={(e) => setSearchFilter(e.target.value)}
                />
              </div>
              <div className="form-group" style={{ flex: '1', minWidth: '150px', marginBottom: 0 }}>
                <label className="form-label" style={{ fontSize: '0.75rem', fontWeight: 'bold' }}>Region</label>
                <select className="form-control" value={regionFilter} onChange={(e) => { setRegionFilter(e.target.value); setZoneFilter(''); }}>
                  <option value="">All Regions</option>
                  {(regions || []).map(r => <option key={r.id} value={r.id}>{r.name}</option>)}
                </select>
              </div>
              <div className="form-group" style={{ flex: '1', minWidth: '150px', marginBottom: 0 }}>
                <label className="form-label" style={{ fontSize: '0.75rem', fontWeight: 'bold' }}>Zone</label>
                <select className="form-control" value={zoneFilter} onChange={(e) => setZoneFilter(e.target.value)}>
                  <option value="">All Zones</option>
                  {(zones || []).filter(z => !regionFilter || z.regionId.toString() === regionFilter).map(z => (
                    <option key={z.id} value={z.id}>{z.name}</option>
                  ))}
                </select>
              </div>
            </div>

            <div className="form-group">
              <label className="form-label" style={{ fontSize: '0.75rem', fontWeight: 'bold' }}>Choose School *</label>
              <select 
                className="form-control"
                value={selectedSchoolId}
                onChange={(e) => setSelectedSchoolId(e.target.value)}
              >
                {eligibleSchools.map(s => (
                  <option key={s.id} value={s.id}>{s.name} ({s.code})</option>
                ))}
              </select>
            </div>

            {!curriculum && (
              <div className="form-group" style={{ marginTop: '16px' }}>
                <label className="form-label" style={{ fontSize: '0.75rem', fontWeight: 'bold' }}>Notebook Database</label>
                <select 
                  className="form-control"
                  value={curriculumFilter}
                  onChange={(e) => setcurriculumFilter(e.target.value)}
                >
                  <option value="NCERT">Cursive</option>
                  <option value="Samacheer">Exercise</option>
                  <option value="All">Combined View</option>
                </select>
              </div>
            )}

            {activeSchool && (
              <div style={{ fontSize: '0.85rem', color: 'var(--text-muted)', display: 'flex', flexDirection: 'column', gap: '8px', marginTop: '16px' }}>
                <div><strong>School details:</strong></div>
                <div>Code: {activeSchool.code}</div>
                <div>Village: {activeSchool.village || 'N/A'}</div>
                <div>District: {activeSchool.district || 'N/A'}</div>
                <div>Contact: {activeSchool.contactPerson || 'N/A'}</div>
              </div>
            )}
          </div>

          {/* Distribution list */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
            {filterednotebookItems.length === 0 ? (
              <div className="card empty-state">
                <BookOpen className="empty-state-icon" />
                <p>No notebookItems matching the filter criteria were found.</p>
              </div>
            ) : (
              filterednotebookItems.map(tb => {
                const targets = getSchoolStudentTarget(selectedSchoolId, tb.classId);
                const values = distributionValues[tb.id] || { oldStock: '', sc: '', oebc: '' };
                
                const oldStock = parseInt(values.oldStock) || 0;
                const scDist = parseInt(values.sc) || 0;
                const oebcDist = parseInt(values.oebc) || 0;
                const totalDist = scDist + oebcDist;
                const availableTotal = oldStock + totalDist;
                const netRequirement = Math.max(0, targets.total - oldStock);
                
                const distributedOtherSchools = notebookDistributions
                  .filter(d => d.notebookItemId === tb.id && d.schoolId !== selectedSchoolId)
                  .reduce((sum, d) => sum + (d.scCount || 0) + (d.oebcCount || 0), 0);
                const remainingStock = (tb.totalStock || 0) - distributedOtherSchools;
                const isOverStock = totalDist > remainingStock;

                // Calculate completion percentage
                const completionPct = targets.total > 0 
                  ? Math.min(100, Math.round((availableTotal / targets.total) * 100))
                  : 0;

                // Color of progress bar
                let barColor = 'var(--accent-rose)';
                if (completionPct >= 100) barColor = 'var(--accent-teal)';
                else if (completionPct > 50) barColor = 'var(--accent-amber)';

                return (
                  <div key={tb.id} className="card" style={{ padding: '20px', marginBottom: 0 }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', flexWrap: 'wrap', gap: '12px' }}>
                      <div>
                        <span style={{ 
                          fontSize: '0.75rem', 
                          backgroundColor: tb.curriculum === 'NCERT' ? 'rgba(79, 70, 229, 0.08)' : 'rgba(13, 148, 136, 0.08)', 
                          color: tb.curriculum === 'NCERT' ? '#4f46e5' : '#0d9488', 
                          padding: '2px 8px', 
                          borderRadius: '6px',
                          fontWeight: 'bold',
                          marginRight: '6px'
                        }}>
                          {tb.curriculum === 'NCERT' ? 'Cursive' : 'Exercise'}
                        </span>
                        <span style={{ 
                          fontSize: '0.75rem', 
                          backgroundColor: 'rgba(0, 0, 0, 0.04)', 
                          color: 'var(--text-muted)', 
                          padding: '2px 8px', 
                          borderRadius: '6px',
                          fontWeight: 'bold',
                          marginRight: '6px'
                        }}>
                          {tb.classId} • {tb.subject}
                        </span>
                        <span style={{ 
                          fontSize: '0.75rem', 
                          backgroundColor: isOverStock ? 'rgba(225, 29, 72, 0.08)' : 'rgba(79, 70, 229, 0.08)', 
                          color: isOverStock ? 'var(--accent-rose)' : 'var(--primary)', 
                          padding: '2px 8px', 
                          borderRadius: '6px',
                          fontWeight: 'bold'
                        }}>
                          Warehouse Stock: {remainingStock - totalDist} / {tb.totalStock || 0} Available
                        </span>
                        <h3 style={{ fontSize: '1.1rem', marginTop: '6px', fontWeight: '700' }}>{tb.name}</h3>
                      </div>
                      
                      <button
                        className="btn btn-primary"
                        style={{ padding: '6px 14px', fontSize: '0.8rem' }}
                        onClick={() => handleSaveDistribution(tb)}
                        disabled={isOverStock}
                      >
                        {savedLogs[tb.id] ? (
                          <span style={{ display: 'flex', alignItems: 'center', gap: '4px' }}>
                            <Check size={14} /> Saved
                          </span>
                        ) : (
                          <span style={{ display: 'flex', alignItems: 'center', gap: '4px' }}>
                            <Save size={14} /> Save Ledger
                          </span>
                        )}
                      </button>
                    </div>

                    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: '20px', marginTop: '16px' }}>
                      {/* Targets overview */}
                      <div style={{ background: '#f8fafc', border: '1px solid var(--border-color)', borderRadius: '8px', padding: '12px' }}>
                        <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', textTransform: 'uppercase', fontWeight: 'bold' }}>Required Student Target</div>
                        <div style={{ display: 'flex', justifyContent: 'space-between', marginTop: '6px', fontSize: '0.9rem' }}>
                          <span>SC: <strong>{targets.sc}</strong></span>
                          <span>OEBC: <strong>{targets.oebc}</strong></span>
                          <span>Total: <strong>{targets.total}</strong></span>
                        </div>
                        <div style={{ marginTop: '8px', fontSize: '0.82rem', color: 'var(--text-muted)' }}>
                          Net requirement after old stock: <strong>{netRequirement}</strong>
                        </div>
                      </div>

                      {/* Input ledger entries */}
                      <div style={{ display: 'flex', gap: '12px' }}>
                        <div className="form-group" style={{ marginBottom: 0, flex: 1 }}>
                          <label className="form-label" style={{ fontSize: '0.7rem' }}>Old Stock</label>
                          <input
                            type="number"
                            className="form-control"
                            style={{ padding: '6px 10px', fontSize: '0.85rem' }}
                            placeholder="0"
                            min="0"
                            value={values.oldStock}
                            onChange={(e) => handleInputChange(tb.id, 'oldStock', e.target.value)}
                          />
                        </div>
                        <div className="form-group" style={{ marginBottom: 0, flex: 1 }}>
                          <label className="form-label" style={{ fontSize: '0.7rem' }}>SC Distributed</label>
                          <input
                            type="number"
                            className="form-control"
                            style={{ padding: '6px 10px', fontSize: '0.85rem' }}
                            placeholder="0"
                            min="0"
                            max={targets.sc}
                            value={values.sc}
                            onChange={(e) => handleInputChange(tb.id, 'sc', e.target.value)}
                          />
                        </div>
                        <div className="form-group" style={{ marginBottom: 0, flex: 1 }}>
                          <label className="form-label" style={{ fontSize: '0.7rem' }}>OEBC Distributed</label>
                          <input
                            type="number"
                            className="form-control"
                            style={{ padding: '6px 10px', fontSize: '0.85rem' }}
                            placeholder="0"
                            min="0"
                            max={targets.oebc}
                            value={values.oebc}
                            onChange={(e) => handleInputChange(tb.id, 'oebc', e.target.value)}
                          />
                        </div>
                      </div>
                    </div>

                    {/* Central Stock Exceeded Warning */}
                    {isOverStock && (
                      <div style={{ background: 'rgba(225, 29, 72, 0.05)', color: 'var(--accent-rose)', border: '1px solid rgba(225, 29, 72, 0.15)', padding: '10px 14px', borderRadius: '8px', fontSize: '0.8rem', fontWeight: '600', marginTop: '14px' }}>
                        ⚠️ Warning: Requested distribution ({totalDist} copies) exceeds remaining central warehouse stock ({remainingStock} copies available). Please adjust values.
                      </div>
                    )}

                    {/* Completion bar */}
                    {targets.total > 0 && (
                      <div style={{ marginTop: '16px' }}>
                        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.8rem', color: 'var(--text-muted)', marginBottom: '4px' }}>
                          <span>Distribution Completion Status</span>
                          <span style={{ color: barColor, fontWeight: 'bold' }}>{completionPct}% ({availableTotal} / {targets.total} Books)</span>
                        </div>
                        <div className="bar-chart-track" style={{ height: '8px', margin: 0 }}>
                          <div className="bar-chart-fill" style={{ width: `${completionPct}%`, background: barColor }}></div>
                        </div>
                      </div>
                    )}
                  </div>
                );
              })
            )}
          </div>
        </div>
      )}
    </div>
  );
};

export default NotebookDistribution;
