import React, { useContext, useState, useEffect, useMemo } from 'react';
import { AppContext } from '../context/AppContext';
import { Check, Save, BookOpen } from 'lucide-react';

const TextbookDistribution = ({ fixedSyllabus = null }) => {
  const { 
    schools, textbooks, studentCounts, 
    textbookDistributions, saveTextbookDistribution 
  } = useContext(AppContext);

  // Selected school
  const [selectedSchoolId, setSelectedSchoolId] = useState(schools[0]?.id || '');

  // Syllabus Filter
  const [syllabusFilter, setSyllabusFilter] = useState(fixedSyllabus || 'NCERT');

  // Form distribution states: { [textbookId]: { oldStock: '', boys: '', girls: '' } }
  const [distributionValues, setDistributionValues] = useState({});
  const [savedLogs, setSavedLogs] = useState({});

  // Filter textbooks dynamically
  const filteredTextbooks = useMemo(() => {
    const activeSyllabus = fixedSyllabus || syllabusFilter;
    return textbooks.filter(tb => activeSyllabus === 'All' || tb.syllabus === activeSyllabus);
  }, [textbooks, syllabusFilter, fixedSyllabus]);

  // Sync selection when schools change
  useEffect(() => {
    if (schools.length > 0 && !selectedSchoolId) {
      setSelectedSchoolId(schools[0].id);
    }
  }, [schools, selectedSchoolId]);

  // Load school distributions into local inputs
  useEffect(() => {
    if (!selectedSchoolId) return;

    const initialFormState = {};
    textbooks.forEach(tb => {
      const existing = textbookDistributions.find(
        td => td.schoolId === selectedSchoolId && td.textbookId === tb.id
      );
      initialFormState[tb.id] = {
        oldStock: existing?.oldStock !== undefined ? existing.oldStock : '',
        boys: existing?.boysCount !== undefined ? existing.boysCount : '',
        girls: existing?.girlsCount !== undefined ? existing.girlsCount : ''
      };
    });

    setDistributionValues(initialFormState);
    setSavedLogs({});
  }, [selectedSchoolId, textbooks, textbookDistributions]);

  // Handle count updates
  const handleInputChange = (textbookId, field, value) => {
    const numeric = value === '' ? '' : Math.max(0, parseInt(value) || 0);
    setDistributionValues(prev => ({
      ...prev,
      [textbookId]: {
        ...prev[textbookId],
        [field]: numeric
      }
    }));

    if (savedLogs[textbookId]) {
      setSavedLogs(prev => ({ ...prev, [textbookId]: false }));
    }
  };

  // Find student count targets for a school & class
  const getSchoolStudentTarget = (schoolId, classId) => {
    const counts = studentCounts.find(sc => sc.schoolId === schoolId && sc.classId === classId);
    return {
      boys: counts?.boysCount || 0,
      girls: counts?.girlsCount || 0,
      total: (counts?.boysCount || 0) + (counts?.girlsCount || 0)
    };
  };

  // Save specific book distribution
  const handleSaveDistribution = (tb) => {
    const values = distributionValues[tb.id];
    if (!values) return;

    const oldStock = parseInt(values.oldStock) || 0;
    const boysDist = parseInt(values.boys) || 0;
    const girlsDist = parseInt(values.girls) || 0;

    const distributedOtherSchools = textbookDistributions
      .filter(d => d.textbookId === tb.id && d.schoolId !== selectedSchoolId)
      .reduce((sum, d) => sum + (d.boysCount || 0) + (d.girlsCount || 0), 0);
    const remainingStock = (tb.totalStock || 0) - distributedOtherSchools;

    if (boysDist + girlsDist > remainingStock) {
      alert(`Cannot save. Insufficient central stock. Available remaining stock is ${remainingStock} copies.`);
      return;
    }

    // Save distribution via API
    saveTextbookDistribution(selectedSchoolId, tb.classId, tb.id, {
      oldStock,
      boysCount: boysDist,
      girlsCount: girlsDist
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
          <h1>{fixedSyllabus ? `${fixedSyllabus} Distribution Ledger` : 'Textbook Distribution Ledger'}</h1>
          <p>Record delivered textbook counts class-wise against school enrollment requirements.</p>
        </div>
      </div>

      {schools.length === 0 ? (
        <div className="alert alert-info">
          <span>Please create a <strong>School</strong> before recording textbook distributions.</span>
        </div>
      ) : (
        <div className="student-collection-grid">
          {/* School Selector Card */}
          <div className="card" style={{ position: 'sticky', top: '100px' }}>
            <h2 className="card-title" style={{ fontSize: '1.05rem', marginBottom: '16px' }}>Select Target School</h2>
            
            <div className="form-group">
              <label className="form-label" style={{ fontSize: '0.75rem', fontWeight: 'bold' }}>Choose School *</label>
              <select 
                className="form-control"
                value={selectedSchoolId}
                onChange={(e) => setSelectedSchoolId(e.target.value)}
              >
                {schools.map(s => (
                  <option key={s.id} value={s.id}>{s.name} ({s.code})</option>
                ))}
              </select>
            </div>

            {!fixedSyllabus && (
              <div className="form-group" style={{ marginTop: '16px' }}>
                <label className="form-label" style={{ fontSize: '0.75rem', fontWeight: 'bold' }}>Textbook Database</label>
                <select 
                  className="form-control"
                  value={syllabusFilter}
                  onChange={(e) => setSyllabusFilter(e.target.value)}
                >
                  <option value="NCERT">NCERT</option>
                  <option value="Samacheer">Samacheer</option>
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
            {filteredTextbooks.length === 0 ? (
              <div className="card empty-state">
                <BookOpen className="empty-state-icon" />
                <p>No textbooks matching the filter criteria were found.</p>
              </div>
            ) : (
              filteredTextbooks.map(tb => {
                const targets = getSchoolStudentTarget(selectedSchoolId, tb.classId);
                const values = distributionValues[tb.id] || { oldStock: '', boys: '', girls: '' };
                
                const oldStock = parseInt(values.oldStock) || 0;
                const boysDist = parseInt(values.boys) || 0;
                const girlsDist = parseInt(values.girls) || 0;
                const totalDist = boysDist + girlsDist;
                const availableTotal = oldStock + totalDist;
                const netRequirement = Math.max(0, targets.total - oldStock);
                
                const distributedOtherSchools = textbookDistributions
                  .filter(d => d.textbookId === tb.id && d.schoolId !== selectedSchoolId)
                  .reduce((sum, d) => sum + (d.boysCount || 0) + (d.girlsCount || 0), 0);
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
                          backgroundColor: tb.syllabus === 'NCERT' ? 'rgba(79, 70, 229, 0.08)' : 'rgba(13, 148, 136, 0.08)', 
                          color: tb.syllabus === 'NCERT' ? '#4f46e5' : '#0d9488', 
                          padding: '2px 8px', 
                          borderRadius: '6px',
                          fontWeight: 'bold',
                          marginRight: '6px'
                        }}>
                          {tb.syllabus}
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
                          <span>Boys: <strong>{targets.boys}</strong></span>
                          <span>Girls: <strong>{targets.girls}</strong></span>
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
                          <label className="form-label" style={{ fontSize: '0.7rem' }}>Boys Distributed</label>
                          <input
                            type="number"
                            className="form-control"
                            style={{ padding: '6px 10px', fontSize: '0.85rem' }}
                            placeholder="0"
                            min="0"
                            max={targets.boys}
                            value={values.boys}
                            onChange={(e) => handleInputChange(tb.id, 'boys', e.target.value)}
                          />
                        </div>
                        <div className="form-group" style={{ marginBottom: 0, flex: 1 }}>
                          <label className="form-label" style={{ fontSize: '0.7rem' }}>Girls Distributed</label>
                          <input
                            type="number"
                            className="form-control"
                            style={{ padding: '6px 10px', fontSize: '0.85rem' }}
                            placeholder="0"
                            min="0"
                            max={targets.girls}
                            value={values.girls}
                            onChange={(e) => handleInputChange(tb.id, 'girls', e.target.value)}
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

export default TextbookDistribution;
