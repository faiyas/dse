import React, { useContext, useState, useMemo } from 'react';
import { AppContext } from '../context/AppContext';
import { getConfigForClassGender } from '../utils/calculations';

const GovtAnnexureMatrix = ({ defaultTab = 'cloth', hideTabs = false }) => {
  const {
    schools, studentCounts, uniformConfigurations, uniformItems,
    textbooks, notebookItems, notebookConfigurations, casteCategories
  } = useContext(AppContext);

  const [activeTab, setActiveTab] = useState(defaultTab);
  const [selectedRegion, setSelectedRegion] = useState('Puducherry');
  const [additionalStudentsPct, setAdditionalStudentsPct] = useState(0);
  const [uniformPairsMultiplier, setUniformPairsMultiplier] = useState(2);

  const getRegionKey = (regionName) => {
    if (!regionName) return 'PDY';
    const rn = regionName.toLowerCase();
    if (rn.includes('karaikal')) return 'KKL';
    if (rn.includes('mahe')) return 'MAHE';
    if (rn.includes('yanam')) return 'YANAM';
    return 'PDY';
  };

  const t2Columns = ['LKG', 'UKG', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'Total 1 to VIII', 'IX', 'X', 'XI', 'XII', 'Total', 'Grand Total'];
  const stdMap = {
    '1': 'I', '2': 'II', '3': 'III', '4': 'IV', '5': 'V', '6': 'VI', '7': 'VII', '8': 'VIII',
    'Class 1': 'I', 'Class 2': 'II', 'Class 3': 'III', 'Class 4': 'IV', 'Class 5': 'V', 'Class 6': 'VI', 'Class 7': 'VII', 'Class 8': 'VIII',
    'LKG': 'LKG', 'UKG': 'UKG',
    '9': 'IX', '10': 'X', '11': 'XI', '12': 'XII',
    'Class 9': 'IX', 'Class 10': 'X', 'Class 11': 'XI', 'Class 12': 'XII'
  };

  const buildEmptyRow = () => {
    let r = {};
    t2Columns.forEach(c => r[c] = 0);
    return r;
  };

  const generateMatrixData = (type) => {
    const targetRegionKey = getRegionKey(selectedRegion);

    let matRowsList = [];
    const matDataMap = {};

    if (type === 'cloth') {
      matRowsList = [
        'Shirt material for 2 nos', 'Pant material for 2 nos', 'Skirt for 2 nos',
        'Chudi pant for 2 nos', 'Overcoat material for 2 nos'
      ];
    } else if (type === 'ncert' || type === 'samacheer') {
      const syl = type === 'ncert' ? 'NCERT' : 'Samacheer';
      const bks = textbooks.filter(t => t.syllabus === syl);
      matRowsList = [...new Set(bks.map(t => t.name))];
      bks.forEach(bk => {
        if (!matDataMap[bk.name]) matDataMap[bk.name] = { oldStock: 0, cost: Number(bk.rate) || 0 };
        matDataMap[bk.name].oldStock += (bk.oldStock || 0);
      });
    } else if (type === 'notebook') {
      matRowsList = notebookItems.map(n => n.name);
      notebookItems.forEach(n => {
        matDataMap[n.name] = { oldStock: n.oldStock || 0, cost: Number(n.cost) || 0 };
      });
    }

    const groups = [
      { key: 'BOYS_OEBC', title: 'BOYS (OEBC)', gender: 'Boys', cat: 'OEBC', matRows: type === 'cloth' ? ['Shirt material for 2 nos', 'Pant material for 2 nos'] : matRowsList },
      { key: 'GIRLS_OEBC', title: 'GIRLS (OEBC)', gender: 'Girls', cat: 'OEBC', matRows: type === 'cloth' ? ['Shirt material for 2 nos', 'Skirt for 2 nos', 'Chudi pant for 2 nos', 'Overcoat material for 2 nos'] : matRowsList },
      { key: 'BOYS_SC', title: 'BOYS (SC)', gender: 'Boys', cat: 'SC', matRows: type === 'cloth' ? ['Shirt material for 2 nos', 'Pant material for 2 nos'] : matRowsList },
      { key: 'GIRLS_SC', title: 'GIRLS (SC)', gender: 'Girls', cat: 'SC', matRows: type === 'cloth' ? ['Shirt material for 2 nos', 'Skirt for 2 nos', 'Chudi pant for 2 nos', 'Overcoat material for 2 nos'] : matRowsList }
    ];

    const result = {};
    groups.forEach(g => {
      result[g.key] = { govt: buildEmptyRow(), aided: buildEmptyRow(), totalBen: buildEmptyRow(), materials: {} };
      g.matRows.forEach(mr => result[g.key].materials[mr] = buildEmptyRow());
    });

    const fs = schools.filter(s => getRegionKey(s.region) === targetRegionKey);
    fs.forEach(school => {
      const isGovt = school.schoolType === 'GOVT';
      const scs = studentCounts.filter(c => c.schoolId === school.id);

      scs.forEach(sc => {
        const cLvl = stdMap[sc.classId];
        if (!cLvl) return;

        groups.forEach(g => {
          let count = 0;
          if (sc.casteCounts && Object.keys(sc.casteCounts).length > 0) {
            const mappedCasteCounts = {};
            Object.keys(sc.casteCounts).forEach(id => {
              const casteObj = casteCategories.find(c => String(c.id) === String(id));
              if (casteObj) mappedCasteCounts[casteObj.name] = sc.casteCounts[id];
            });

            if (g.cat === 'SC') count = g.gender === 'Boys' ? (mappedCasteCounts['SC']?.boysCount || 0) : (mappedCasteCounts['SC']?.girlsCount || 0);
            else ['General', 'OBC', 'MBC', 'EBC', 'BCM', 'BT'].forEach(cc => { count += g.gender === 'Boys' ? (mappedCasteCounts[cc]?.boysCount || 0) : (mappedCasteCounts[cc]?.girlsCount || 0); });
          } else {
            if (g.cat === 'OEBC') {
              count = g.gender === 'Boys' ? (sc.boysCount || 0) : (sc.girlsCount || 0);
            }
          }

          if (additionalStudentsPct > 0) count = Math.ceil(count * (1 + additionalStudentsPct / 100));

          if (count > 0) {
            if (isGovt) result[g.key].govt[cLvl] += count;
            else result[g.key].aided[cLvl] += count;
            result[g.key].totalBen[cLvl] += count;

            if (type === 'cloth') {
              const uConf = getConfigForClassGender(uniformConfigurations, sc.classId, g.gender);
              if (uConf && uConf.items) {
                uConf.items.forEach(ci => {
                  const uItem = uniformItems.find(i => i.id === ci.itemId);
                  if (uItem) {
                    const met = count * uniformPairsMultiplier * Number(ci.meter || 0);
                    const iName = uItem.name.toLowerCase();
                    if (iName.includes('shirt')) result[g.key].materials['Shirt material for 2 nos'][cLvl] += met;
                    else if (iName.includes('pant') && !iName.includes('chudi')) result[g.key].materials['Pant material for 2 nos'][cLvl] += met;
                    else if (iName.includes('skirt')) result[g.key].materials['Skirt for 2 nos'][cLvl] += met;
                    else if (iName.includes('chudi')) result[g.key].materials['Chudi pant for 2 nos'][cLvl] += met;
                    else if (iName.includes('overcoat')) result[g.key].materials['Overcoat material for 2 nos'][cLvl] += met;
                  }
                });
              }
            } else if (type === 'ncert' || type === 'samacheer') {
              const bks = textbooks.filter(t => t.syllabus === (type === 'ncert' ? 'NCERT' : 'Samacheer') && String(t.classId) === String(sc.classId));
              bks.forEach(bk => {
                if (result[g.key].materials[bk.name] !== undefined) {
                  result[g.key].materials[bk.name][cLvl] += count;
                }
              });
            } else if (type === 'notebook') {
              const configs = notebookConfigurations.filter(c => String(c.classId) === String(sc.classId));
              configs.forEach(config => {
                if (config.gender === 'Both' || config.gender === g.gender) {
                  config.items?.forEach(ci => {
                    const nbItem = notebookItems.find(i => i.id === ci.notebookItemId);
                    if (nbItem && result[g.key].materials[nbItem.name] !== undefined) {
                      result[g.key].materials[nbItem.name][cLvl] += count * ci.quantity;
                    }
                  });
                }
              });
            }
          }
        });
      });
    });

    const calcSubtotals = (row) => {
      row['Total 1 to VIII'] = ['I','II','III','IV','V','VI','VII','VIII'].reduce((acc, c) => acc + row[c], 0);
      row['Total'] = row['LKG'] + row['UKG'] + row['IX'] + row['X'] + row['XI'] + row['XII'];
      row['Grand Total'] = row['Total 1 to VIII'] + row['Total'];
    };

    Object.keys(result).forEach(k => {
      calcSubtotals(result[k].govt);
      calcSubtotals(result[k].aided);
      calcSubtotals(result[k].totalBen);
      Object.keys(result[k].materials).forEach(mk => calcSubtotals(result[k].materials[mk]));
    });

    return { groups, data: result, type, matDataMap };
  };

  const matrixData = useMemo(() => generateMatrixData(activeTab), [
    activeTab, schools, studentCounts, uniformConfigurations, uniformItems, textbooks, notebookItems, notebookConfigurations, casteCategories, selectedRegion, additionalStudentsPct, uniformPairsMultiplier
  ]);

  const renderT2Cell = (val, isMet) => {
    if (!val || val === 0) return '';
    if (isMet && activeTab === 'cloth') return val.toFixed(2);
    return val;
  };

  const extendedCols = ['Old Stock', 'Net Requirement', 'Unit Cost', 'Total Cost'];
  const cols = activeTab === 'cloth' ? t2Columns : [...t2Columns, ...extendedCols];

  return (
    <div className="card" style={{ padding: '16px' }}>
      <style>{`
        @media print {
          .controls-panel, .tabs-container { display: none !important; }
          .card { border: none; box-shadow: none; padding: 0 !important; }
          .data-table th, .data-table td { padding: 4px; font-size: 8pt; border: 1px solid #000; }
          .data-table { border-collapse: collapse; width: 100%; page-break-after: always; }
          @page { size: landscape; margin: 10mm; }
        }
      `}</style>
      
      <div className="controls-panel" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px', flexWrap: 'wrap', gap: '16px' }}>
        <h2 style={{ fontSize: '1.1rem', fontWeight: 'bold' }}>
          Requirement Details for {selectedRegion} Region (2026-27)
        </h2>
        
        <div style={{ display: 'flex', alignItems: 'center', gap: '16px', flexWrap: 'wrap' }}>
          {activeTab === 'cloth' && (
            <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
              <span style={{ fontSize: '0.85rem', fontWeight: 'bold' }}>Pairs:</span>
              <select className="select-filter" value={uniformPairsMultiplier} onChange={e => setUniformPairsMultiplier(Number(e.target.value))}>
                <option value={1}>1 Pair</option>
                <option value={2}>2 Pairs</option>
                <option value={3}>3 Pairs</option>
              </select>
            </div>
          )}
          <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <span style={{ fontSize: '0.85rem', fontWeight: 'bold' }}>Extra Students (%):</span>
            <input type="number" className="select-filter" style={{ width: '80px' }} value={additionalStudentsPct} onChange={e => setAdditionalStudentsPct(Number(e.target.value))} />
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <span style={{ fontSize: '0.85rem', fontWeight: 'bold' }}>Target Region:</span>
            <select className="select-filter" value={selectedRegion} onChange={e => setSelectedRegion(e.target.value)}>
              <option value="Puducherry">Puducherry</option>
              <option value="Karaikal">Karaikal</option>
              <option value="Mahe">Mahe</option>
              <option value="Yanam">Yanam</option>
            </select>
          </div>
        </div>
      </div>

      {!hideTabs && (
        <div className="tabs-container" style={{ display: 'flex', gap: '8px', marginBottom: '16px' }}>
          <button className={`btn ${activeTab === 'cloth' ? 'btn-primary' : 'btn-secondary'}`} onClick={() => setActiveTab('cloth')}>Cloth Materials</button>
          <button className={`btn ${activeTab === 'ncert' ? 'btn-primary' : 'btn-secondary'}`} onClick={() => setActiveTab('ncert')}>NCERT Textbooks</button>
          <button className={`btn ${activeTab === 'samacheer' ? 'btn-primary' : 'btn-secondary'}`} onClick={() => setActiveTab('samacheer')}>Samacheer Textbooks</button>
          <button className={`btn ${activeTab === 'notebook' ? 'btn-primary' : 'btn-secondary'}`} onClick={() => setActiveTab('notebook')}>Notebooks</button>
        </div>
      )}

      <div className="table-container" style={{ overflowX: 'auto' }}>
        <table className="data-table" style={{ borderCollapse: 'collapse', width: '100%', fontSize: '0.8rem' }}>
          <thead>
            <tr>
              <th style={{ border: '1px solid #000' }}>Standard / Category</th>
              {cols.map(c => <th key={c} style={{ border: '1px solid #000', textAlign: 'center' }}>{c}</th>)}
            </tr>
          </thead>
          <tbody>
            {matrixData.groups.map(g => {
              const grpData = matrixData.data[g.key];
              return (
                <React.Fragment key={g.key}>
                  <tr>
                    <td colSpan={cols.length + 1} style={{ border: '1px solid #000', textAlign: 'center', fontWeight: 'bold', background: '#f1f5f9' }}>{g.title}</td>
                  </tr>
                  <tr>
                    <td style={{ border: '1px solid #000' }}>Govt. Schools 2026-27</td>
                    {cols.map(c => <td key={`g_${c}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{extendedCols.includes(c) ? '' : renderT2Cell(grpData.govt[c], false)}</td>)}
                  </tr>
                  <tr>
                    <td style={{ border: '1px solid #000' }}>Aided Schools 2026-27</td>
                    {cols.map(c => <td key={`a_${c}`} style={{ border: '1px solid #000', textAlign: 'right' }}>{extendedCols.includes(c) ? '' : renderT2Cell(grpData.aided[c], false)}</td>)}
                  </tr>
                  <tr>
                    <td style={{ border: '1px solid #000', fontWeight: 'bold' }}>Total Beneficiaries</td>
                    {cols.map(c => <td key={`t_${c}`} style={{ border: '1px solid #000', textAlign: 'right', fontWeight: 'bold' }}>{extendedCols.includes(c) ? '' : renderT2Cell(grpData.totalBen[c], false)}</td>)}
                  </tr>
                  {g.matRows.map(mr => (
                    <tr key={mr}>
                      <td style={{ border: '1px solid #000' }}>{mr}</td>
                      {cols.map(c => (
                        <td key={`m_${mr}_${c}`} style={{ border: '1px solid #000', textAlign: 'right', fontWeight: c.includes('Total')?'bold':'normal' }}>
                          {(() => {
                            if (c === 'Old Stock') return matrixData.matDataMap[mr]?.oldStock || 0;
                            if (c === 'Net Requirement') return Math.max(0, (grpData.materials[mr]['Grand Total'] || 0) - (matrixData.matDataMap[mr]?.oldStock || 0));
                            if (c === 'Unit Cost') return (matrixData.matDataMap[mr]?.cost || 0).toFixed(2);
                            if (c === 'Total Cost') {
                               const netReq = Math.max(0, (grpData.materials[mr]['Grand Total'] || 0) - (matrixData.matDataMap[mr]?.oldStock || 0));
                               return (netReq * (matrixData.matDataMap[mr]?.cost || 0)).toFixed(2);
                            }
                            return renderT2Cell(grpData.materials[mr][c], matrixData.type === 'cloth');
                          })()}
                        </td>
                      ))}
                    </tr>
                  ))}
                </React.Fragment>
              );
            })}
          </tbody>
        </table>
      </div>
    </div>
  );
};

export default GovtAnnexureMatrix;
