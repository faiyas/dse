import React, { useContext, useEffect, useMemo, useState } from 'react';
import { AppContext } from '../../context/AppContext';
import { Check, Save, Shirt } from 'lucide-react';
import { api } from '../../services/endpoints';
import ExcelImportExport from '../../components/ExcelImportExport';

const todayIso = () => new Date().toISOString().slice(0, 10);

const UniformDistribution = () => {
  const {
    schools,
    uniformItems,
    uniformConfigurations,
    uniformDistributions,
    saveUniformDistribution,
    schoolBenefitSettings,
    studentCounts,
    regions,
    zones,
    clothStocks
  } = useContext(AppContext);

  const [selectedSchoolId, setSelectedSchoolId] = useState('');
  const [distributionValues, setDistributionValues] = useState({});
  const [savedLogs, setSavedLogs] = useState({});
  const [regionFilter, setRegionFilter] = useState('');
  const [zoneFilter, setZoneFilter] = useState('');
  const [searchFilter, setSearchFilter] = useState('');

  const eligibleSchools = useMemo(() => {
    const eligibleSchoolIds = new Set(
      (schoolBenefitSettings || [])
        .filter(setting => setting.uniformEnabled)
        .map(setting => setting.schoolId)
    );

    const validZoneIds = regionFilter
      ? new Set((zones || []).filter(zone => String(zone.regionId) === regionFilter).map(zone => zone.id))
      : null;

    return (schools || []).filter(school => {
      if (!eligibleSchoolIds.has(school.id)) return false;
      if (regionFilter && (!validZoneIds || !validZoneIds.has(school.zoneId))) return false;
      if (zoneFilter && String(school.zoneId) !== zoneFilter) return false;

      if (searchFilter) {
        const search = searchFilter.toLowerCase();
        const name = (school.name || '').toLowerCase();
        const code = (school.code || '').toLowerCase();
        if (!name.includes(search) && !code.includes(search)) return false;
      }

      return true;
    });
  }, [schoolBenefitSettings, schools, regionFilter, zoneFilter, searchFilter, zones]);

  const distributionRows = useMemo(() => {
    const rows = new Map();

    (uniformConfigurations || []).forEach(config => {
      (config.items || []).forEach(configItem => {
        const item = (uniformItems || []).find(uniformItem => uniformItem.id === configItem.itemId);
        if (!item || item.status === 'Inactive') return;

        const key = `${config.classId}-${configItem.itemId}`;
        const existing = rows.get(key) || {
          key,
          classId: config.classId,
          itemId: configItem.itemId,
          itemName: item.name,
          genderType: item.genderType,
          boysMeter: 0,
          girlsMeter: 0
        };

        const meter = parseFloat(configItem.meter) || 0;
        if (config.gender === 'Boys') existing.boysMeter = meter;
        if (config.gender === 'Girls') existing.girlsMeter = meter;
        rows.set(key, existing);
      });
    });

    return Array.from(rows.values()).sort((a, b) => {
      const classSort = String(a.classId).localeCompare(String(b.classId), undefined, { numeric: true });
      return classSort || a.itemName.localeCompare(b.itemName);
    });
  }, [uniformConfigurations, uniformItems]);

  useEffect(() => {
    if (eligibleSchools.length > 0 && !eligibleSchools.some(school => school.id === selectedSchoolId)) {
      setSelectedSchoolId(eligibleSchools[0].id);
    }
  }, [eligibleSchools, selectedSchoolId]);

  useEffect(() => {
    if (!selectedSchoolId) return;

    const initialState = {};
    distributionRows.forEach(row => {
      const existing = (uniformDistributions || []).find(distribution =>
        distribution.schoolId === selectedSchoolId &&
        distribution.itemId === row.itemId &&
        distribution.classId === row.classId
      );

      initialState[row.key] = {
        boys: existing?.boysCount ?? '',
        girls: existing?.girlsCount ?? '',
        distributionDate: existing?.distributionDate || todayIso()
      };
    });

    setDistributionValues(initialState);
    setSavedLogs({});
  }, [selectedSchoolId, distributionRows, uniformDistributions]);

  const activeSchool = (schools || []).find(school => school.id === selectedSchoolId);

  const getStudentTarget = (classId) => {
    const count = (studentCounts || []).find(sc => sc.schoolId === selectedSchoolId && sc.classId === classId);
    return {
      boys: count?.boysCount || 0,
      girls: count?.girlsCount || 0
    };
  };

  const getAvailableMeter = (itemId) => {
    return (clothStocks || [])
      .filter(stock => stock.itemId === itemId)
      .reduce((sum, stock) => sum + (parseFloat(stock.available_meter) || 0), 0);
  };

  const handleInputChange = (rowKey, field, value) => {
    const nextValue = field === 'distributionDate'
      ? value
      : (value === '' ? '' : Math.max(0, parseInt(value, 10) || 0));

    setDistributionValues(prev => ({
      ...prev,
      [rowKey]: {
        ...prev[rowKey],
        [field]: nextValue
      }
    }));

    if (savedLogs[rowKey]) {
      setSavedLogs(prev => ({ ...prev, [rowKey]: false }));
    }
  };

  const handleSaveDistribution = async (row) => {
    const values = distributionValues[row.key];
    if (!selectedSchoolId || !values) return;

    const boysCount = parseInt(values.boys, 10) || 0;
    const girlsCount = parseInt(values.girls, 10) || 0;
    const distributionDate = values.distributionDate || todayIso();

    const success = await saveUniformDistribution({
      schoolId: selectedSchoolId,
      classId: row.classId,
      itemId: row.itemId,
      boysCount,
      girlsCount,
      distributedQuantity: boysCount + girlsCount,
      distributionDate
    });

    if (!success) return;

    setSavedLogs(prev => ({ ...prev, [row.key]: true }));
    setTimeout(() => {
      setSavedLogs(prev => ({ ...prev, [row.key]: false }));
    }, 2000);
  };

  return (
    <div>
      <div className="page-header">
        <div className="page-title-group">
          <h1>Uniform Distribution Ledger</h1>
          <p>Record delivered uniform counts class-wise and gender-wise against configured requirements.</p>
        </div>
      </div>

      <div style={{ marginBottom: '24px' }}>
        <ExcelImportExport
          moduleName="Uniform Distributions"
          downloadLabel="Export Current Data"
          onDownloadTemplate={() => {
            const params = new URLSearchParams();
            if (regionFilter) params.append('region', regionFilter);
            if (zoneFilter) params.append('zone', zoneFilter);
            if (searchFilter) params.append('search', searchFilter);
            return api.downloadUniformDistributionTemplate(params);
          }}
          onUpload={api.uploadUniformDistributions}
          onSuccess={() => window.location.reload()}
        />
      </div>

      {eligibleSchools.length === 0 ? (
        <div className="alert alert-info">
          <span>Please create an eligible school before recording uniform distributions.</span>
        </div>
      ) : (
        <div className="student-collection-grid">
          <div className="card" style={{ position: 'sticky', top: '100px' }}>
            <h2 className="card-title" style={{ fontSize: '1.05rem', marginBottom: '16px' }}>Select Target School</h2>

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
                  {(regions || []).map(region => <option key={region.id} value={region.id}>{region.name}</option>)}
                </select>
              </div>

              <div className="form-group" style={{ flex: '1', minWidth: '150px', marginBottom: 0 }}>
                <label className="form-label" style={{ fontSize: '0.75rem', fontWeight: 'bold' }}>Zone</label>
                <select className="form-control" value={zoneFilter} onChange={(e) => setZoneFilter(e.target.value)}>
                  <option value="">All Zones</option>
                  {(zones || [])
                    .filter(zone => !regionFilter || String(zone.regionId) === regionFilter)
                    .map(zone => <option key={zone.id} value={zone.id}>{zone.name}</option>)}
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
                {eligibleSchools.map(school => (
                  <option key={school.id} value={school.id}>{school.name} ({school.code})</option>
                ))}
              </select>
            </div>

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

          <div style={{ display: 'flex', flexDirection: 'column', gap: '20px' }}>
            {distributionRows.length === 0 ? (
              <div className="card empty-state">
                <Shirt className="empty-state-icon" />
                <p>No uniform configurations are available. Configure uniforms before recording distributions.</p>
              </div>
            ) : (
              distributionRows.map(row => {
                const targets = getStudentTarget(row.classId);
                const values = distributionValues[row.key] || { boys: '', girls: '', distributionDate: todayIso() };
                const boysCount = parseInt(values.boys, 10) || 0;
                const girlsCount = parseInt(values.girls, 10) || 0;
                const totalCount = boysCount + girlsCount;
                const targetTotal = (row.boysMeter > 0 ? targets.boys : 0) + (row.girlsMeter > 0 ? targets.girls : 0);
                const requiredMeter = (boysCount * row.boysMeter) + (girlsCount * row.girlsMeter);
                const completionPct = targetTotal > 0 ? Math.min(100, Math.round((totalCount / targetTotal) * 100)) : 0;
                const availableMeter = getAvailableMeter(row.itemId);
                const barColor = completionPct >= 100 ? 'var(--accent-teal)' : completionPct > 50 ? 'var(--accent-amber)' : 'var(--accent-rose)';

                return (
                  <div key={row.key} className="card" style={{ padding: '20px', marginBottom: 0 }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', flexWrap: 'wrap', gap: '12px' }}>
                      <div>
                        <span style={{ fontSize: '0.75rem', backgroundColor: 'rgba(79, 70, 229, 0.08)', color: 'var(--primary)', padding: '2px 8px', borderRadius: '6px', fontWeight: 'bold', marginRight: '6px' }}>
                          {row.classId}
                        </span>
                        <span style={{ fontSize: '0.75rem', backgroundColor: 'rgba(13, 148, 136, 0.08)', color: '#0d9488', padding: '2px 8px', borderRadius: '6px', fontWeight: 'bold', marginRight: '6px' }}>
                          {row.genderType}
                        </span>
                        <span style={{ fontSize: '0.75rem', backgroundColor: 'rgba(0, 0, 0, 0.04)', color: 'var(--text-muted)', padding: '2px 8px', borderRadius: '6px', fontWeight: 'bold' }}>
                          Stock: {availableMeter.toFixed(2)} m
                        </span>
                        <h3 style={{ fontSize: '1.1rem', marginTop: '6px', fontWeight: '700' }}>{row.itemName}</h3>
                      </div>

                      <button
                        className="btn btn-primary"
                        style={{ padding: '6px 14px', fontSize: '0.8rem' }}
                        onClick={() => handleSaveDistribution(row)}
                      >
                        {savedLogs[row.key] ? (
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
                      <div style={{ background: '#f8fafc', border: '1px solid var(--border-color)', borderRadius: '8px', padding: '12px' }}>
                        <div style={{ fontSize: '0.75rem', color: 'var(--text-muted)', textTransform: 'uppercase', fontWeight: 'bold' }}>Student Target</div>
                        <div style={{ display: 'flex', justifyContent: 'space-between', marginTop: '6px', fontSize: '0.9rem' }}>
                          <span>Boys: <strong>{row.boysMeter > 0 ? targets.boys : 0}</strong></span>
                          <span>Girls: <strong>{row.girlsMeter > 0 ? targets.girls : 0}</strong></span>
                          <span>Total: <strong>{targetTotal}</strong></span>
                        </div>
                        <div style={{ marginTop: '8px', fontSize: '0.82rem', color: 'var(--text-muted)' }}>
                          Meter per student: Boys <strong>{row.boysMeter.toFixed(2)}</strong>, Girls <strong>{row.girlsMeter.toFixed(2)}</strong>
                        </div>
                      </div>

                      <div style={{ display: 'flex', gap: '12px', flexWrap: 'wrap' }}>
                        <div className="form-group" style={{ marginBottom: 0, flex: 1, minWidth: '110px' }}>
                          <label className="form-label" style={{ fontSize: '0.7rem' }}>Boys Distributed</label>
                          <input
                            type="number"
                            className="form-control"
                            style={{ padding: '6px 10px', fontSize: '0.85rem' }}
                            min="0"
                            max={targets.boys}
                            value={values.boys}
                            disabled={row.boysMeter <= 0}
                            onChange={(e) => handleInputChange(row.key, 'boys', e.target.value)}
                          />
                        </div>

                        <div className="form-group" style={{ marginBottom: 0, flex: 1, minWidth: '110px' }}>
                          <label className="form-label" style={{ fontSize: '0.7rem' }}>Girls Distributed</label>
                          <input
                            type="number"
                            className="form-control"
                            style={{ padding: '6px 10px', fontSize: '0.85rem' }}
                            min="0"
                            max={targets.girls}
                            value={values.girls}
                            disabled={row.girlsMeter <= 0}
                            onChange={(e) => handleInputChange(row.key, 'girls', e.target.value)}
                          />
                        </div>

                        <div className="form-group" style={{ marginBottom: 0, flex: 1, minWidth: '130px' }}>
                          <label className="form-label" style={{ fontSize: '0.7rem' }}>Distribution Date</label>
                          <input
                            type="date"
                            className="form-control"
                            style={{ padding: '6px 10px', fontSize: '0.85rem' }}
                            value={values.distributionDate}
                            onChange={(e) => handleInputChange(row.key, 'distributionDate', e.target.value)}
                          />
                        </div>
                      </div>
                    </div>

                    <div style={{ marginTop: '16px' }}>
                      <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '0.8rem', color: 'var(--text-muted)', marginBottom: '4px' }}>
                        <span>Distribution Completion</span>
                        <span style={{ color: barColor, fontWeight: 'bold' }}>
                          {completionPct}% ({totalCount} / {targetTotal}) - {requiredMeter.toFixed(2)} m required
                        </span>
                      </div>
                      <div className="bar-chart-track" style={{ height: '8px', margin: 0 }}>
                        <div className="bar-chart-fill" style={{ width: `${completionPct}%`, background: barColor }} />
                      </div>
                    </div>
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

export default UniformDistribution;
